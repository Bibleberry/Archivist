class_name InterludeDemo
extends Control
## Build 018 demonstration host: a stand-in research desk that starts illustrated
## interludes from explicit triggers, interrupts only at a suitable boundary, returns
## to the exact prior context and applies each sequence's consequence exactly once.
##
##   godot --path . res://scenes/interlude/interlude_demo.tscn
##   godot --path . res://scenes/interlude/interlude_demo.tscn -- --interlude-save=user://interlude_demo/other.json
##
## It saves only to its own isolated file (default user://interlude_demo/demo_save.json),
## never to the game's save slot, and does not touch GameSession or the save codec. The
## consequences here (a "letter" document, a remembered flag) are the host's own
## stand-ins: in the game, Build 015's story occurrences would own them.

const CONTENT_DIR := "res://content/interludes"
const BROKEN_EXAMPLE := "res://tests/fixtures/interlude_missing_asset.json"
const DEFAULT_SAVE := "user://interlude_demo/demo_save.json"
const SAVE_VERSION := 1
const RECOLLECTION := &"interlude_demo_evening_road"
const KNOCK := &"interlude_demo_knock_at_night"
const DOCUMENTS: Array[Dictionary] = [
	{"title": "Survey of a river crossing", "body": "An invented survey, written to give the demonstration something to read and scroll."},
	{"title": "Ledger of a small market", "body": "Entries of an invented market, in a plain hand."},
	{"title": "Notes on old maps", "body": "How an invented mapmaker drew roads, rivers and boundary stones."},
]
const LETTER_DOCUMENT := {"title": "A sealed letter (unopened)", "body": "Left on the step during the knock at night. The seal is unbroken; the demonstration never opens it."}

## Tests set these: an isolated save path, and whether a missing file starts afresh.
static var save_path_override := ""

var sequences: Dictionary[StringName, InterludeData] = {}
var load_errors: PackedStringArray = []
var interludes: InterludeState
var save_path := ""
## The host's own context, which an interlude must hand back unchanged.
var document := 0
var note := ""
var phase := &"night"
## Effects applied by acknowledgement, at most once each: effect key -> true.
var effects := {}
var writing_note := false
var notices: PackedStringArray = []

var player: InterludePlayer
var document_list: ItemList
var reading: RichTextLabel
var note_button: Button
var phase_button: Button
var recollection_button: Button
var knock_button: Button
var broken_button: Button
var reload_button: Button
var reset_button: Button
var status_label: Label
var note_editor: PanelContainer
var note_field: TextEdit
var note_done: Button
var diagnostics: PanelContainer
var diagnostics_text: Label
var diagnostics_close: Button
var _restoring := false


func _ready() -> void:
	save_path = save_path_override if not save_path_override.is_empty() else _save_path_from_args()
	var loaded := InterludeLoader.load_directory(CONTENT_DIR)
	sequences = loaded.sequences
	load_errors = loaded.errors
	_build()
	load_from_save()


func _save_path_from_args() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--interlude-save="):
			return arg.trim_prefix("--interlude-save=")
	return DEFAULT_SAVE


# --- Host contract -------------------------------------------------------------------

## The explicit authored trigger. Queues the sequence and starts it at once if this
## is a suitable boundary; otherwise it waits (and is saved as waiting).
func trigger(id: StringName) -> String:
	if id == KNOCK and phase != &"night":
		return _say("The knock belongs to the night in this demonstration; it was not started.")
	var refusal := interludes.request(id)
	if not refusal.is_empty():
		return _say("Not started: %s." % refusal)
	save()
	if not at_boundary():
		return _say("Waiting for a suitable moment: %s." % sequences[id].title)
	_begin_queued()
	return ""


## A suitable boundary: no interlude showing and no half-finished action (here, a
## note being written). The game would add: no visitor mid-conversation, no transition.
func at_boundary() -> bool:
	return not writing_note and not interludes.is_active()


func context_snapshot() -> Dictionary:
	return {"document": document, "scroll": reading.get_v_scroll_bar().value if reading else 0.0, "note": note, "phase": String(phase)}


func restore_context(snapshot: Dictionary) -> void:
	_restoring = true
	if snapshot.get("document") is float or snapshot.get("document") is int:
		document = clampi(int(snapshot["document"]), 0, _documents().size() - 1)
	if snapshot.get("note") is String:
		note = snapshot["note"]
	if snapshot.get("phase") in ["day", "night"]:
		phase = StringName(snapshot["phase"])
	_refresh_desk()
	var scroll := float(snapshot.get("scroll", 0.0)) if (snapshot.get("scroll") is float or snapshot.get("scroll") is int) else 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	reading.get_v_scroll_bar().value = scroll
	_restoring = false


func _begin_queued() -> void:
	var id := interludes.begin_next(context_snapshot())
	if id == &"":
		return
	_say("Interlude: %s." % sequences[id].title)
	save()
	player.open(interludes)
	_refresh_buttons()


func _on_finished(id: StringName, origin: Dictionary) -> void:
	_apply_acknowledgements()
	save()
	await restore_context(origin)
	_say("Returned from %s (read %d %s)." % [sequences[id].title, interludes.record(id).completions,
		"time" if interludes.record(id).completions == 1 else "times"])
	_refresh_buttons()
	if at_boundary() and not interludes.queue.is_empty():
		_begin_queued()


## Applies each pending acknowledgement's consequence once. Saved in the same write
## as the interlude state, so a restart can neither lose nor repeat it.
func _apply_acknowledgements() -> void:
	for id in interludes.pending_acknowledgements():
		if not interludes.acknowledge(id):
			continue
		var key := "letter_on_desk" if id == KNOCK else "remembered_" + String(id)
		if not effects.has(key):
			effects[key] = true
	_refresh_desk()


# --- Persistence (isolated) ----------------------------------------------------------

func save() -> void:
	if _restoring:
		return
	var host := context_snapshot()
	var data := {"version": SAVE_VERSION, "host": host, "effects": effects.keys(), "interludes": interludes.to_dict()}
	DirAccess.make_dir_recursive_absolute(save_path.get_base_dir())
	var temp := save_path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		_say("Could not save the demonstration: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	DirAccess.rename_absolute(temp, save_path)


func load_from_save() -> void:
	notices.clear()
	effects.clear()
	var data: Variant = null
	if FileAccess.file_exists(save_path):
		data = JSON.parse_string(FileAccess.get_file_as_string(save_path))
		if not data is Dictionary or data.get("version") != float(SAVE_VERSION):
			notices.append("The demonstration save could not be read; starting afresh.")
			data = null
	if data == null:
		interludes = InterludeState.new(sequences)
		document = 0
		note = ""
		phase = &"night"
		await restore_context({})
	else:
		interludes = InterludeState.from_dict(data.get("interludes"), sequences, notices)
		if data.get("effects") is Array:
			for key: Variant in data["effects"]:
				effects[str(key)] = true
		var host: Variant = data.get("host")
		await restore_context(host if host is Dictionary else {})
	player.hide()
	_apply_acknowledgements()
	_refresh_buttons()
	if interludes.is_active():
		player.open(interludes)
		notices.append("Resumed %s at page %d." % [interludes.active_sequence().title, interludes.position() + 1])
	elif at_boundary() and not interludes.queue.is_empty():
		_begin_queued()
	_say(" ".join(notices) if not notices.is_empty() else "Ready. Save: %s" % save_path)


func reset_demo() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
	writing_note = false
	note_editor.hide()
	await load_from_save()
	_say("The demonstration was reset.")


## Discards everything in memory and reads the save again: a restart without
## closing the window.
func reload() -> void:
	writing_note = false
	note_editor.hide()
	await load_from_save()


# --- Desk ----------------------------------------------------------------------------

func _documents() -> Array[Dictionary]:
	var list: Array[Dictionary] = DOCUMENTS.duplicate()
	if effects.has("letter_on_desk"):
		list.append(LETTER_DOCUMENT)
	return list


func _refresh_desk() -> void:
	var docs := _documents()
	document = clampi(document, 0, docs.size() - 1)
	document_list.clear()
	for doc in docs:
		document_list.add_item(doc["title"])
	document_list.select(document)
	var doc := docs[document]
	var paragraphs: PackedStringArray = [doc["body"]]
	for i in 14:
		paragraphs.append("Paragraph %d of an invented text. It is here so the reading pane has somewhere to scroll to, so that returning from an interlude can be seen to keep the place you had reached." % (i + 2))
	if effects.has("remembered_" + String(RECOLLECTION)):
		paragraphs.append("(Margin note: the evening road was remembered here.)")
	reading.text = "\n\n".join(paragraphs)
	phase_button.text = "It is night (make it day)" if phase == &"night" else "It is day (make it night)"
	note_button.text = "Write a note…" if note.is_empty() else "Note: %s" % note.left(18)


func _refresh_buttons() -> void:
	var active := interludes.is_active()
	for button: Button in [recollection_button, knock_button, phase_button, note_button]:
		button.disabled = active
	knock_button.disabled = active or phase != &"night"
	knock_button.tooltip_text = "" if phase == &"night" else "Only at night in this demonstration."


func _say(message: String) -> String:
	status_label.text = message
	return message


func _on_document_selected(index: int) -> void:
	if _restoring:
		return
	document = index
	_refresh_desk()
	reading.get_v_scroll_bar().value = 0
	save()


func _toggle_phase() -> void:
	phase = &"day" if phase == &"night" else &"night"
	_refresh_desk()
	_refresh_buttons()
	save()


func open_note() -> void:
	writing_note = true
	note_field.text = note
	note_editor.show()
	note_field.grab_focus.call_deferred()


func close_note() -> void:
	note = note_field.text.strip_edges()
	writing_note = false
	note_editor.hide()
	_refresh_desk()
	save()
	if at_boundary() and not interludes.queue.is_empty():
		_begin_queued()


# --- Construction --------------------------------------------------------------------

func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.2, 0.16, 0.13)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var outer := VBoxContainer.new()
	margin.add_child(outer)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	outer.add_child(row)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.8
	row.add_child(left)
	var heading := Label.new()
	heading.text = "Demonstration desk"
	left.add_child(heading)
	document_list = ItemList.new()
	document_list.name = "Documents"
	document_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	document_list.item_selected.connect(_on_document_selected)
	left.add_child(document_list)
	note_button = _button(left, "NoteButton", "Write a note…", open_note)
	phase_button = _button(left, "PhaseButton", "", _toggle_phase)

	reading = RichTextLabel.new()
	reading.name = "Reading"
	reading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reading.size_flags_stretch_ratio = 1.4
	reading.scroll_active = true
	reading.add_theme_color_override("default_color", Color(0.93, 0.89, 0.8))
	reading.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void:
		if not _restoring and interludes and not interludes.is_active():
			_save_soon())
	row.add_child(reading)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 0.8
	row.add_child(right)
	var triggers := Label.new()
	triggers.text = "Host triggers"
	right.add_child(triggers)
	recollection_button = _button(right, "RecollectionButton", "Recall the evening road", func() -> void: trigger(RECOLLECTION))
	knock_button = _button(right, "KnockButton", "A knock at night", func() -> void: trigger(KNOCK))
	broken_button = _button(right, "BrokenButton", "Try a broken sequence", show_broken_example)
	reload_button = _button(right, "ReloadButton", "Reload from save", reload)
	reset_button = _button(right, "ResetButton", "Reset demonstration", reset_demo)

	status_label = Label.new()
	status_label.name = "Status"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 17)
	outer.add_child(status_label)

	player = InterludePlayer.new()
	player.finished.connect(_on_finished)
	player.position_changed.connect(save)
	add_child(player)
	# Modals after the player, so a diagnostic is never hidden behind a sequence.
	note_editor = _modal("NoteEditor")
	var note_column := VBoxContainer.new()
	note_editor.add_child(note_column)
	var note_label := Label.new()
	note_label.text = "A note in progress. An interlude waits until it is put down."
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_label.custom_minimum_size.x = 360
	note_column.add_child(note_label)
	note_field = TextEdit.new()
	note_field.custom_minimum_size = Vector2(360, 90)
	note_column.add_child(note_field)
	note_done = _button(note_column, "NoteDone", "Put the note down", close_note)

	diagnostics = _modal("Diagnostics")
	var diag_column := VBoxContainer.new()
	diagnostics.add_child(diag_column)
	var diag_scroll := ScrollContainer.new()
	diag_scroll.custom_minimum_size = Vector2(520, 200)
	diag_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	diag_column.add_child(diag_scroll)
	diagnostics_text = Label.new()
	diagnostics_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	diagnostics_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diagnostics_text.add_theme_font_size_override("font_size", 16)
	diag_scroll.add_child(diagnostics_text)
	diagnostics_close = _button(diag_column, "DiagnosticsClose", "Close", func() -> void: diagnostics.hide())

	resized.connect(_centre_modals)


func show_broken_example() -> void:
	var result := InterludeLoader.load_file(BROKEN_EXAMPLE)
	var lines: PackedStringArray = ["The broken example was refused before it could start; play is not interrupted.", ""]
	lines.append_array(result.errors)
	if not load_errors.is_empty():
		lines.append("")
		lines.append("Problems in content/interludes:")
		lines.append_array(load_errors)
	diagnostics_text.text = "\n".join(lines)
	diagnostics.show()
	_centre_modals()
	_say("Broken sequence refused: %d problems reported." % result.errors.size())


var _save_pending := false


func _save_soon() -> void:
	if _save_pending:
		return
	_save_pending = true
	await get_tree().create_timer(0.3).timeout
	_save_pending = false
	save()


func _modal(node_name: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.11, 0.12, 0.98)
	style.set_border_width_all(2)
	style.border_color = Color(0.78, 0.72, 0.62)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	panel.hide()
	panel.visibility_changed.connect(_centre_modals)
	add_child(panel)
	return panel


func _centre_modals() -> void:
	for panel: PanelContainer in [note_editor, diagnostics]:
		if panel == null:
			continue
		panel.size = panel.get_combined_minimum_size()
		panel.size.x = minf(panel.size.x, size.x - 24.0)
		panel.position = (size - panel.size) / 2.0


func _button(parent: Control, node_name: String, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = label
	button.custom_minimum_size.y = 46
	button.clip_text = true
	button.pressed.connect(action)
	parent.add_child(button)
	return button
