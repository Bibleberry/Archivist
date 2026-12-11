class_name JournalDemo
extends Control
## Build 024 demonstration host: a stand-in research desk over a real GameSession and
## the demonstration library, with the intern's journal on top.
##
##   godot --path . res://scenes/journal/journal_demo.tscn
##   godot --path . res://scenes/journal/journal_demo.tscn -- --journal-save=user://journal_demo/other.json
##
## Reading something at the stand-in desk is a real encounter (GameSession.record_*),
## so the journal's picker offers exactly what was read, looked at or met. The journal
## itself never calls GameSession. Saves only to its own slot (default
## user://journal_demo/demo_save.json, with the ordinary SaveStore backup and atomic
## replace), never to the game's save slot. The production save is not changed.

const LIBRARY := "res://content/library.json"
const DEFAULT_SAVE := "user://journal_demo/demo_save.json"
const DEMO_VERSION := 1
## A few chapters of the Bible offered at the stand-in desk (any could be).
const CHAPTERS: Array[String] = ["asv_genesis_1_1", "asv_psalms_23_1", "asv_matthew_2_1", "asv_luke_2_1"]
## How long typing may pause before it is written (it is also written on every kept
## change, on leaving the journal and when the window closes or loses focus).
static var autosave_delay := 0.8
static var save_path_override := ""
## Tests: never wait for the debounce.
static var immediate_saves := false

var content: LibraryLoader.Result
var session: GameSession
var journal: JournalState
var references: JournalReferences
var store: SaveStore
var save_path := ""
var save_status := ""
var notices: PackedStringArray = []
## What the stand-in desk is showing: {"kind": ..., "target": ...} or {}.
var reading := {}
var _sources: Array[Dictionary] = []
var _save_pending := false
var _loading := false

var panel: JournalPanel
var source_list: ItemList
var reading_text: RichTextLabel
var note_this_button: Button
var open_journal_button: Button
var phase_button: Button
var visitor_button: Button
var reload_button: Button
var reset_button: Button
var status_label: Label
var facts_label: Label
var reference_view: PanelContainer
var reference_title: Label
var reference_text: RichTextLabel
var reference_back: Button


func _ready() -> void:
	save_path = save_path_override if not save_path_override.is_empty() else _save_path_from_args()
	content = LibraryLoader.load_file(LIBRARY)
	store = SaveStore.new(save_path, _validate)
	_build()
	load_from_save()


func _save_path_from_args() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--journal-save="):
			return arg.trim_prefix("--journal-save=")
	return DEFAULT_SAVE


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if journal != null:
			if panel and panel.visible and journal.is_editing():
				panel._remember_place()
			save_now()


# --- Persistence (isolated) ------------------------------------------------------------

func _validate(data: Variant) -> SaveCodec.Decoded:
	var decoded := SaveCodec.Decoded.new()
	if not data is Dictionary or data.get("demo_version") != float(DEMO_VERSION) and data.get("demo_version") != DEMO_VERSION:
		decoded.errors.append("not a journal demonstration save of version %d" % DEMO_VERSION)
		return decoded
	var session_part := SaveCodec.decode(data.get("session"), content)
	if not session_part.is_ok():
		return session_part
	var journal_part := JournalState.from_dict(data.get("journal"))
	if journal_part.state == null:
		decoded.status = SaveCodec.Status.NEWER_VERSION if journal_part.newer else SaveCodec.Status.INVALID
		decoded.errors.append(journal_part.problem)
		return decoded
	return session_part


func _encode() -> Dictionary:
	return {"demo_version": DEMO_VERSION, "session": SaveCodec.encode(session), "journal": journal.to_dict(),
		"host": {"reading": reading.duplicate(), "journal_open": panel.visible or reference_view.visible,
			"reference_open": reference_view.visible, "scroll": reading_text.get_v_scroll_bar().value}}


func save_soon() -> void:
	if _loading:
		return
	if immediate_saves:
		save_now()
		return
	save_status = "Saving…"
	_show_status()
	if _save_pending:
		return
	_save_pending = true
	await get_tree().create_timer(autosave_delay).timeout
	_save_pending = false
	save_now()


func save_now() -> void:
	if _loading or session == null:
		return
	var error := store.write(_encode())
	save_status = "Saved." if error == OK else "Not saved: %s. Your writing is still here; it will be tried again." % error_string(error)
	_show_status()


func load_from_save() -> void:
	_loading = true
	notices.clear()
	var loaded := store.load_slot()
	var host := {}
	journal = null
	match loaded.status:
		SaveStore.LoadStatus.LOADED, SaveStore.LoadStatus.RECOVERED:
			var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(
				store.primary_path if loaded.status == SaveStore.LoadStatus.LOADED else store.backup_path))
			session = GameSession.new(content, loaded.decoded.progress, loaded.decoded.workspace)
			var journal_part := JournalState.from_dict(raw.get("journal") if raw is Dictionary else null)
			journal = journal_part.state
			notices.append_array(journal_part.notices)
			host = raw.get("host", {}) if raw is Dictionary and raw.get("host") is Dictionary else {}
			if loaded.status == SaveStore.LoadStatus.RECOVERED:
				notices.append("The save could not be read; the previous one was restored.")
		SaveStore.LoadStatus.FRESH:
			_fresh_session()
		_:
			notices.append("The demonstration save cannot be used (%s). Playing without changing it: use Reset to start over." % "; ".join(loaded.problems))
			store = SaveStore.new(save_path + ".unused", _validate)
			store.fail_step = &"temp"
			_fresh_session()
	if journal == null:
		journal = JournalState.new()
	references = JournalReferences.for_session(session)
	journal.changed.connect(save_soon)
	session.changed.connect(save_soon)
	reading = host.get("reading", {}) if host.get("reading") is Dictionary else {}
	_refresh_sources()
	_show_reading()
	panel.hide()
	reference_view.hide()
	_loading = false
	var scroll: Variant = host.get("scroll", 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	reading_text.get_v_scroll_bar().value = float(scroll) if (scroll is float or scroll is int) else 0.0
	if host.get("journal_open") == true or journal.is_editing():
		await open_journal()
	# A reference preview open at the relaunch is not restored: the journal reopens at
	# the note it was opened from instead (journal_open is saved true while it shows).
	_say(" ".join(notices) if not notices.is_empty() else "Ready. Demonstration save: %s" % save_path)


func _fresh_session() -> void:
	session = GameSession.new(content)
	# The demonstration starts with one inquiry already received, through the ordinary
	# rules (the visitor knocks, is seated, the inquiry is taken on).
	var first := session.next_arrival()
	if first != &"" and session.announce_arrival(first) and session.seat_visitor(first):
		session.receive_case(first)
	journal = JournalState.new()


func reset_demo() -> void:
	var reset := store.reset()
	if not reset.ok:
		_say("Could not reset: %s" % "; ".join(reset.problems))
		return
	store = SaveStore.new(save_path, _validate)
	await load_from_save()
	_say("The demonstration was reset (earlier files kept beside it as *.reset.json).")


## Discards everything in memory and reads the save again: a relaunch without closing.
func reload() -> void:
	save_now()
	await load_from_save()


# --- The stand-in desk -----------------------------------------------------------------

func _refresh_sources() -> void:
	_sources.clear()
	for book in content.books:
		if book.is_scripture() or not session.is_available(book.id):
			continue
		for page in book.pages:
			_sources.append({"kind": JournalState.KIND_PAGE, "target": page.id, "book": book.id,
				"label": "%s, p. %d" % [book.title, page.page_number]})
	if session.is_available(content.scripture_volume_id):
		for verse_id in CHAPTERS:
			var passage := content.scripture().resolve(verse_id)
			if passage.is_valid():
				_sources.append({"kind": JournalState.KIND_PASSAGE, "target": StringName(verse_id),
					"label": "Bible: %s %d" % [passage.book.chapter_label, passage.chapter]})
	for artifact in content.artifacts:
		if session.is_available(artifact.id):
			for face in artifact.views:
				_sources.append({"kind": JournalState.KIND_FACE, "target": face.id, "artifact": artifact.id,
					"label": "%s — %s" % [artifact.title, face.label]})
	for map in content.maps:
		if session.is_available(map.id):
			for pin in map.pins:
				_sources.append({"kind": JournalState.KIND_PLACE, "target": StringName("%s/%s" % [map.id, pin.id]),
					"label": "Map: %s" % pin.label})
	source_list.clear()
	for source in _sources:
		source_list.add_item(source["label"])
	_refresh_buttons()


func read_source(index: int) -> void:
	if index < 0 or index >= _sources.size():
		return
	var source := _sources[index]
	var kind: StringName = source["kind"]
	var target: StringName = source["target"]
	match kind:
		JournalState.KIND_PAGE:
			session.record_page_viewed(source["book"], target)
		JournalState.KIND_PASSAGE:
			session.record_scripture_viewed(content.scripture_volume_id, target)
			target = content.scripture().resolve(target).chapter_id()
		JournalState.KIND_FACE:
			session.record_face_viewed(source["artifact"], target)
		JournalState.KIND_PLACE:
			var parts := String(target).split("/")
			session.record_map_viewed(StringName(parts[0]))
			session.inspect_pin(StringName(parts[0]), StringName(parts[1]))
	reading = {"kind": String(kind), "target": String(target)}
	_show_reading()
	reading_text.get_v_scroll_bar().value = 0
	save_soon()


func _show_reading() -> void:
	if reading.is_empty():
		reading_text.text = "Choose something on the left to read it. Reading here counts as having read it; the journal can then refer to it.\n\nOpen journal, or Note this while reading."
	else:
		var resolution := references.resolve(_reading_reference())
		reading_text.text = "%s\n\n%s" % [resolution.label, resolution.detail if resolution.is_available() else resolution.reason]
	_refresh_buttons()


func _reading_reference() -> JournalState.Reference:
	return JournalState.Reference.new(StringName(str(reading.get("kind", ""))), StringName(str(reading.get("target", ""))))


func inquiries() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for case_id in session.progress.received_cases:
		var inquiry := content.inquiry(case_id)
		if inquiry:
			list.append({"id": case_id, "label": inquiry.title})
	return list


func open_journal(cite_current := false) -> void:
	var cite: JournalState.Reference = _reading_reference() if cite_current and not reading.is_empty() else null
	_refresh_facts()
	await panel.open(journal, references, session.progress.day, inquiries(), cite, session.selected_case_id() if cite else &"")
	save_soon()


func _on_journal_closed() -> void:
	save_now()
	_say("Back at the desk, where you were.")
	_refresh_buttons()
	var focus := note_this_button if not reading.is_empty() and not note_this_button.disabled else open_journal_button
	focus.grab_focus.call_deferred()


func _on_reference_requested(reference: JournalState.Reference) -> void:
	var resolution := references.resolve(reference)
	if not resolution.is_available():
		return
	# Read-only: nothing is recorded, moved to the desk or offered for comparison.
	reference_title.text = resolution.label
	reference_text.text = resolution.detail
	panel.hide()
	reference_view.show()
	save_now()
	reference_back.grab_focus.call_deferred()


func back_to_journal() -> void:
	reference_view.hide()
	await panel.reopen()
	save_now()


func toggle_phase() -> void:
	if session.is_night():
		session.advance_day(session.progress.day)
	elif session.can_begin_night():
		session.begin_night(session.progress.day)
	_refresh_sources()
	save_now()


## Receives the next expected visitor's inquiry through the ordinary rules, so more
## than one inquiry can be filed under.
func receive_next_visitor() -> void:
	var next := session.next_arrival()
	if next != &"" and session.announce_arrival(next) and session.seat_visitor(next) and session.receive_case(next):
		_say("Received: %s." % content.inquiry(next).title)
	_refresh_sources()
	save_now()


func _refresh_buttons() -> void:
	if session == null:
		return
	note_this_button.disabled = reading.is_empty() or not references.resolve(_reading_reference()).is_available()
	phase_button.text = "Turn to day %d" % (session.progress.day + 1) if session.is_night() else "Close for the evening"
	phase_button.disabled = not session.is_night() and not session.can_begin_night()
	visitor_button.disabled = session.next_arrival() == &""
	_refresh_facts()


func _refresh_facts() -> void:
	var findings := 0
	for case_id in session.open_case_ids():
		findings += session.findings(case_id).evidence.size()
	facts_label.text = "Day %d, %s  ·  Open inquiries: %d  ·  Items in findings: %d  ·  Journal notes: %d" % [
		session.progress.day, "night" if session.is_night() else "daytime", session.open_case_ids().size(), findings,
		journal.kept_count() if journal else 0]


func _show_status() -> void:
	if status_label:
		status_label.text = "%s  %s" % [save_status, status_label.get_meta("message", "")]


func _say(message: String) -> void:
	status_label.set_meta("message", message)
	_show_status()


# --- Construction ----------------------------------------------------------------------

func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.2, 0.16, 0.13)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	add_child(margin)
	var outer := VBoxContainer.new()
	margin.add_child(outer)
	facts_label = Label.new()
	facts_label.name = "Facts"
	facts_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(facts_label)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 10)
	outer.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.7
	row.add_child(left)
	var heading := Label.new()
	heading.text = "Stand-in research desk"
	left.add_child(heading)
	source_list = ItemList.new()
	source_list.name = "Sources"
	source_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	source_list.item_selected.connect(read_source)
	left.add_child(source_list)
	reading_text = RichTextLabel.new()
	reading_text.name = "Reading"
	reading_text.bbcode_enabled = false
	reading_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reading_text.scroll_active = true
	reading_text.add_theme_color_override("default_color", Color(0.93, 0.89, 0.8))
	reading_text.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: save_soon())
	row.add_child(reading_text)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 0.5
	row.add_child(right)
	open_journal_button = _button(right, "OpenJournal", "Open journal", func() -> void: open_journal())
	note_this_button = _button(right, "NoteThis", "Note this in the journal", func() -> void: open_journal(true))
	phase_button = _button(right, "Phase", "", toggle_phase)
	visitor_button = _button(right, "NextVisitor", "Receive the next visitor", receive_next_visitor)
	reload_button = _button(right, "Reload", "Reload from save", reload)
	reset_button = _button(right, "Reset", "Reset demonstration", reset_demo)
	status_label = Label.new()
	status_label.name = "Status"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(status_label)

	panel = JournalPanel.new()
	panel.name = "Journal"
	panel.closed.connect(_on_journal_closed)
	panel.open_requested.connect(_on_reference_requested)
	add_child(panel)

	reference_view = PanelContainer.new()
	reference_view.name = "ReferenceView"
	reference_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.14, 0.12, 0.1)
	style.set_content_margin_all(16)
	reference_view.add_theme_stylebox_override("panel", style)
	reference_view.hide()
	add_child(reference_view)
	var ref_column := VBoxContainer.new()
	reference_view.add_child(ref_column)
	reference_back = _button(ref_column, "BackToJournal", "◂ Back to the journal", back_to_journal)
	reference_back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reference_title = Label.new()
	reference_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reference_title.add_theme_font_size_override("font_size", 22)
	ref_column.add_child(reference_title)
	reference_text = RichTextLabel.new()
	reference_text.bbcode_enabled = false
	reference_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	reference_text.add_theme_color_override("default_color", Color(0.93, 0.89, 0.8))
	ref_column.add_child(reference_text)
	var note := Label.new()
	note.text = "Opened from the journal: read-only here. Nothing is moved to the desk or recorded."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ref_column.add_child(note)


func _unhandled_input(event: InputEvent) -> void:
	if reference_view.visible and event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		back_to_journal()


func _button(parent: Control, node_name: String, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = label
	button.custom_minimum_size.y = 46
	button.clip_text = true
	button.pressed.connect(action)
	parent.add_child(button)
	return button
