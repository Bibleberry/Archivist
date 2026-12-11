class_name EncounterDemo
extends Control
## Build 025 demonstration host: a stand-in study and two places in town, where
## ordinary people are met face to face without bringing an inquiry. It shows the
## host's side of the encounter contract: it decides eligibility, supplies location
## and known facts, offers meetings by occurrence id, starts them only at a
## boundary, returns to the exact study or place, records information handed over
## and applies each outcome exactly once.
##
##   godot --path . res://scenes/encounter/encounter_demo.tscn
##   godot --path . res://scenes/encounter/encounter_demo.tscn -- --encounter-save=user://encounter_demo/other.json
##
## It saves only to its own isolated file (default user://encounter_demo/demo_save.json),
## never to the game's save slot, and does not touch GameSession, the office, the
## consultation lifecycle or the save codec. Its day counter, locations, facts and
## "things heard" list are its own stand-ins for what Builds 015, 016 and 020 own.

const CONTENT_DIR := "res://content/encounters"
const PEOPLE_DIR := "res://content/encounters/people"
## The recurring acquaintance is an existing demonstration character: the same person
## who may separately bring an inquiry to the office.
const SHARED_PEOPLE: PackedStringArray = ["res://content/characters/char_demo_mabel_hurst.json"]
const BROKEN_EXAMPLE := "res://tests/fixtures/encounter_broken.json"
const DEFAULT_SAVE := "user://encounter_demo/demo_save.json"
const SAVE_VERSION := 1

const OFFICE := &"office"
const MARKET := &"place_demo_market_square"
const RIVER := &"place_demo_river_path"
const LOCATIONS := {
	&"office": "The study (office)",
	&"place_demo_market_square": "The market square",
	&"place_demo_river_path": "The river path",
}

const LAMPLIGHTER := &"encounter_demo_lamplighter_at_door"
const WALKER := &"encounter_demo_riverside_walker"
const STALL := &"encounter_demo_apple_stall"
const MABEL := &"encounter_demo_mabel_in_the_square"
## The host's own occurrence ids: one per particular meeting in its world.
const OCC_DOOR := &"occ_demo_lamplighter_evening"
const OCC_RIVER := &"occ_demo_river_afternoon"
const OCC_STALL := &"occ_demo_apple_stall"
const OCC_MABEL := [&"occ_demo_mabel_first", &"occ_demo_mabel_second"]
const FACT_MILL := "fact_demo_heard_of_mill"

const DOCUMENTS: Array[String] = ["A survey of the river crossing", "A market ledger", "Notes on old maps"]

## Tests set this: an isolated save path.
static var save_path_override := ""

var encounters: Dictionary[StringName, EncounterData] = {}
var people: Dictionary = {}
var load_errors: PackedStringArray = []
var state: EncounterState
var save_path := ""

# The host's own context, which a meeting must hand back unchanged.
var location: StringName = OFFICE
var document := 0
var note := ""
var day := 1
var facts: PackedStringArray = []
## Information received, in order (dictionaries from EncounterState.take_information).
var heard: Array[Dictionary] = []
## Outcomes applied by acknowledgement: occurrence -> outcome. At most once each.
var outcomes := {}
var writing_note := false
var notices: PackedStringArray = []

var view: EncounterView
var location_label: Label
var study_panel: VBoxContainer
var place_panel: VBoxContainer
var place_text: Label
var document_list: ItemList
var reading: RichTextLabel
var note_button: Button
var go_office: Button
var go_market: Button
var go_river: Button
var knock_button: Button
var meet_stall: Button
var meet_mabel: Button
var meet_walker: Button
var next_day_button: Button
var broken_button: Button
var reload_button: Button
var reset_button: Button
var heard_text: Label
var people_text: Label
var status_label: Label
var note_editor: PanelContainer
var note_field: TextEdit
var diagnostics: PanelContainer
var diagnostics_text: Label
var _restoring := false


func _ready() -> void:
	save_path = save_path_override if not save_path_override.is_empty() else _save_path_from_args()
	_load_content()
	_build()
	await load_from_save()


func _save_path_from_args() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--encounter-save="):
			return arg.trim_prefix("--encounter-save=")
	return DEFAULT_SAVE


func _load_content() -> void:
	var paths: Array[String] = []
	for file in DirAccess.get_files_at(PEOPLE_DIR):
		if file.ends_with(".json"):
			paths.append(PEOPLE_DIR.path_join(file))
	paths.append_array(SHARED_PEOPLE)
	for path in paths:
		var loaded := CharacterLoader.load_file(path)
		if loaded.is_ok():
			people[loaded.character.id] = loaded.character
		else:
			load_errors.append_array(loaded.errors)
	var loaded := EncounterLoader.load_directory(CONTENT_DIR, people)
	encounters = loaded.encounters
	load_errors.append_array(loaded.errors)


# --- Host contract -------------------------------------------------------------------

## The host's eligibility and context for one occurrence. Location and known facts
## are the host's; the encounter only reads them.
func context_for(occurrence: StringName) -> Dictionary:
	var where := location
	var eligible := true
	var reason := ""
	if occurrence == OCC_DOOR:
		eligible = location == OFFICE
		reason = "No one knocks at a door you are not behind."
	elif occurrence == OCC_RIVER:
		eligible = location == RIVER
		reason = "The walker is on the river path."
	elif occurrence == OCC_STALL or OCC_MABEL.has(occurrence):
		eligible = location == MARKET
		reason = "That meeting is on the market square."
		if occurrence == OCC_MABEL[1] and outcomes.has(OCC_MABEL[0]) and day <= int(outcomes.get("mabel_day", 0)):
			eligible = false
			reason = "Miss Hurst has been met today already; try another day."
	return {"location": String(where), "facts": facts, "eligible": eligible, "reason": reason}


## Offers a meeting and starts it at once if this is a suitable boundary; otherwise
## it waits (and is saved as waiting).
func offer(occurrence: StringName, encounter_id: StringName) -> String:
	var refusal := state.offer(occurrence, encounter_id, context_for(occurrence))
	if not refusal.is_empty():
		return _say("Not now: %s" % refusal)
	save()
	if not at_boundary():
		return _say("Waiting for a suitable moment: %s." % encounters[encounter_id].title)
	_begin_queued()
	return ""


func knock() -> String:
	return offer(OCC_DOOR, LAMPLIGHTER)


func meet_acquaintance() -> String:
	var occurrence: StringName = OCC_MABEL[0]
	var first := state.record(OCC_MABEL[0])
	if first != null and first.stage == EncounterState.STAGE_COMPLETED:
		occurrence = OCC_MABEL[1]
	return offer(occurrence, MABEL)


## A suitable boundary: no meeting showing and no half-finished action (here, a note
## being written). The game would add: no visitor seated, no transition, no call.
func at_boundary() -> bool:
	return not writing_note and not state.is_active()


func context_snapshot() -> Dictionary:
	return {"location": String(location), "document": document,
		"scroll": reading.get_v_scroll_bar().value if reading else 0.0, "note": note, "day": day}


func restore_context(snapshot: Dictionary) -> void:
	_restoring = true
	var where := StringName(str(snapshot.get("location", "office")))
	location = where if LOCATIONS.has(where) else OFFICE
	if ContentChecks.is_number(snapshot.get("document")):
		document = clampi(int(snapshot["document"]), 0, DOCUMENTS.size() - 1)
	if snapshot.get("note") is String:
		note = snapshot["note"]
	if ContentChecks.is_number(snapshot.get("day")):
		day = maxi(1, int(snapshot["day"]))
	_refresh_all()
	var scroll := float(snapshot["scroll"]) if ContentChecks.is_number(snapshot.get("scroll")) else 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	reading.get_v_scroll_bar().value = scroll
	_restoring = false


func _begin_queued() -> void:
	var occurrence := state.begin_next(context_snapshot())
	if occurrence == &"":
		return
	var title := String(LOCATIONS.get(StringName(state.record(occurrence).location), ""))
	if not view.open(state, people, title):
		_say("The meeting could not be presented; it was set aside.")
		state.step_away()
	else:
		_say("Meeting: %s." % state.active_encounter().title)
	save()
	_refresh_buttons()


func _on_exited(exit: EncounterState.Exit) -> void:
	_apply_handoffs()
	save()
	await restore_context(exit.origin)
	var title := encounters[state.record(exit.occurrence).encounter].title
	match exit.kind:
		EncounterState.EXIT_DEFERRED:
			_say("Set aside for another time: %s. Nothing was lost; it can happen again." % title)
		EncounterState.EXIT_STEPPED_AWAY:
			_say("Stepped away from %s; it will resume where it was." % title)
		_:
			_say("Finished: %s (%s)." % [title, exit.outcome])
	_refresh_all()
	if at_boundary() and not state.queue.is_empty():
		_begin_queued()


## Takes each piece of information and each completed outcome exactly once. Saved in
## the same write as the encounter state, so a restart can neither lose nor repeat
## them.
func _apply_handoffs() -> void:
	for info in state.take_information():
		heard.append(info)
		if info.get("subject") == "place_demo_old_fulling_mill" and not facts.has(FACT_MILL):
			facts.append(FACT_MILL)
	for occurrence in state.pending_acknowledgements():
		var outcome := state.acknowledge(occurrence)
		if outcome.is_empty() or outcomes.has(String(occurrence)):
			continue
		outcomes[String(occurrence)] = outcome["outcome"]
		if occurrence == OCC_MABEL[0]:
			outcomes["mabel_day"] = day


func on_view_moved() -> void:
	_apply_handoffs()
	save()
	_refresh_side()


# --- Persistence (isolated) ----------------------------------------------------------

func save() -> void:
	if _restoring or state == null:
		return
	var data := {"version": SAVE_VERSION, "host": context_snapshot(), "facts": Array(facts),
		"heard": heard, "outcomes": outcomes, "encounters": state.to_dict()}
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
	facts = PackedStringArray()
	heard.clear()
	outcomes.clear()
	var data: Variant = null
	if FileAccess.file_exists(save_path):
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(save_path)) == OK:
			data = json.data
		if not data is Dictionary or data.get("version") != float(SAVE_VERSION):
			notices.append("The demonstration save could not be read; starting afresh.")
			data = null
	view.hide()
	if data == null:
		state = EncounterState.new(encounters)
		document = 0
		note = ""
		day = 1
		await restore_context({})
	else:
		state = EncounterState.from_dict(data.get("encounters"), encounters, notices)
		if data.get("facts") is Array:
			for fact: Variant in data["facts"]:
				facts.append(str(fact))
		if data.get("heard") is Array:
			for entry: Variant in data["heard"]:
				if entry is Dictionary:
					heard.append(entry)
		if data.get("outcomes") is Dictionary:
			outcomes = data["outcomes"]
		var host: Variant = data.get("host")
		await restore_context(host if host is Dictionary else {})
	_apply_handoffs()
	if state.is_active():
		var title := String(LOCATIONS.get(StringName(state.active_record().location), ""))
		view.open(state, people, title)
		notices.append("Resumed %s." % state.active_encounter().title)
	elif at_boundary() and not state.queue.is_empty():
		_begin_queued()
	_refresh_all()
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


# --- Study and places ----------------------------------------------------------------

func go_to(where: StringName) -> void:
	if state.is_active() or writing_note or not LOCATIONS.has(where):
		return
	location = where
	# A meeting waiting for a place no longer reached is withdrawn, not forced.
	for occurrence in state.queue.duplicate():
		if context_for(occurrence).get("eligible") != true:
			state.withdraw(occurrence)
	_refresh_all()
	save()


func next_day() -> void:
	if state.is_active() or writing_note:
		return
	day += 1
	_refresh_all()
	save()
	_say("Day %d." % day)


func open_note() -> void:
	writing_note = true
	note_field.text = note
	note_editor.show()
	_centre_modals()
	note_field.grab_focus.call_deferred()


func close_note() -> void:
	note = note_field.text.strip_edges()
	writing_note = false
	note_editor.hide()
	_refresh_all()
	save()
	if at_boundary() and not state.queue.is_empty():
		_begin_queued()


func show_broken_example() -> void:
	var result := EncounterLoader.load_file(BROKEN_EXAMPLE, people)
	var lines: PackedStringArray = ["The broken encounter was refused before it could start; play is not interrupted.", ""]
	lines.append_array(result.errors)
	if not load_errors.is_empty():
		lines.append("")
		lines.append("Problems in content/encounters:")
		lines.append_array(load_errors)
	diagnostics_text.text = "\n".join(lines)
	diagnostics.show()
	_centre_modals()
	_say("Broken encounter refused: %d problems reported." % result.errors.size())


func _refresh_all() -> void:
	location_label.text = "Day %d · %s" % [day, LOCATIONS[location]]
	study_panel.visible = location == OFFICE
	place_panel.visible = location != OFFICE
	place_text.text = {
		MARKET: "Stalls, a draper's shop and a great deal of opinion.",
		RIVER: "A towpath, a few benches and the old ferry steps.",
	}.get(location, "")
	if document_list.item_count != DOCUMENTS.size():
		document_list.clear()
		for title in DOCUMENTS:
			document_list.add_item(title)
	document_list.select(document)
	var paragraphs: PackedStringArray = [DOCUMENTS[document] + " (an invented document)."]
	for i in 14:
		paragraphs.append("Paragraph %d of an invented text, here so the reading pane has somewhere to scroll to and a meeting can be seen to return to the place you had reached." % (i + 2))
	reading.text = "\n\n".join(paragraphs)
	note_button.text = "Write a note…" if note.is_empty() else "Note: %s" % note.left(18)
	_refresh_side()
	_refresh_buttons()


func _refresh_side() -> void:
	var lines: PackedStringArray = []
	for info in heard:
		var source: Dictionary = info.get("source", {})
		var who: CharacterData = people.get(StringName(str(source.get("person", ""))))
		var line := "• %s — %s" % [info.get("summary", ""), who.name if who else "someone"]
		if info.get("kind") == "direction":
			line += "\n   A direction (%s): heard of, not located. “%s”" % [info.get("certainty", ""), info.get("detail", "")]
		lines.append(line)
	heard_text.text = "\n".join(lines) if not lines.is_empty() else "Nothing yet."
	var met: PackedStringArray = []
	var ids: Array = people.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for id: StringName in ids:
		var meetings := state.occurrences_with(id) if state else []
		if meetings.is_empty():
			continue
		var person: CharacterData = people[id]
		var known_as := person.name
		for occurrence in meetings:
			if not state.is_named(occurrence):
				known_as = encounters[state.record(occurrence).encounter].stranger_label
		met.append("• %s: %d %s" % [known_as, meetings.size(), "meeting" if meetings.size() == 1 else "meetings"])
	people_text.text = "\n".join(met) if not met.is_empty() else "No one yet."


func _refresh_buttons() -> void:
	var busy := state.is_active() or writing_note
	for button: Button in [go_office, go_market, go_river, next_day_button]:
		button.disabled = state.is_active() or writing_note
	go_office.disabled = go_office.disabled or location == OFFICE
	go_market.disabled = go_market.disabled or location == MARKET
	go_river.disabled = go_river.disabled or location == RIVER
	knock_button.visible = location == OFFICE
	knock_button.disabled = state.is_active()
	var door := state.record(OCC_DOOR)
	knock_button.text = "A knock at the door" if door == null or door.stage == EncounterState.STAGE_NEW else (
		"He calls again" if door.stage != EncounterState.STAGE_COMPLETED else "A knock at the door (already met)")
	meet_stall.visible = location == MARKET
	meet_mabel.visible = location == MARKET
	meet_walker.visible = location == RIVER
	for button: Button in [meet_stall, meet_mabel, meet_walker]:
		button.disabled = busy
	note_button.disabled = state.is_active()


func _say(message: String) -> String:
	status_label.text = message
	return message


func _on_document_selected(index: int) -> void:
	if _restoring:
		return
	document = index
	_refresh_all()
	reading.get_v_scroll_bar().value = 0
	save()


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
	location_label = Label.new()
	location_label.name = "Location"
	outer.add_child(location_label)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	outer.add_child(row)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.5
	row.add_child(left)
	study_panel = VBoxContainer.new()
	study_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(study_panel)
	var study_row := HBoxContainer.new()
	study_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	study_panel.add_child(study_row)
	document_list = ItemList.new()
	document_list.name = "Documents"
	document_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	document_list.size_flags_stretch_ratio = 0.6
	document_list.item_selected.connect(_on_document_selected)
	study_row.add_child(document_list)
	reading = RichTextLabel.new()
	reading.name = "Reading"
	reading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reading.scroll_active = true
	reading.add_theme_color_override("default_color", Color(0.93, 0.89, 0.8))
	study_row.add_child(reading)
	note_button = _button(study_panel, "NoteButton", "Write a note…", open_note)
	knock_button = _button(study_panel, "KnockButton", "A knock at the door", knock)
	place_panel = VBoxContainer.new()
	place_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(place_panel)
	place_text = Label.new()
	place_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	place_panel.add_child(place_text)
	meet_stall = _button(place_panel, "MeetStall", "Stop at the apple stall", func() -> void: offer(OCC_STALL, STALL))
	meet_mabel = _button(place_panel, "MeetMabel", "Pass the draper's shop", meet_acquaintance)
	meet_walker = _button(place_panel, "MeetWalker", "Walk along the path", func() -> void: offer(OCC_RIVER, WALKER))

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	var travel := HBoxContainer.new()
	right.add_child(travel)
	go_office = _button(travel, "GoOffice", "Study", func() -> void: go_to(OFFICE))
	go_market = _button(travel, "GoMarket", "Market", func() -> void: go_to(MARKET))
	go_river = _button(travel, "GoRiver", "River", func() -> void: go_to(RIVER))
	for button: Button in [go_office, go_market, go_river]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_day_button = _button(right, "NextDay", "Next day", next_day)
	right.add_child(_heading("Things heard"))
	var heard_scroll := ScrollContainer.new()
	heard_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	heard_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(heard_scroll)
	heard_text = Label.new()
	heard_text.name = "Heard"
	heard_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heard_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heard_scroll.add_child(heard_text)
	right.add_child(_heading("People met"))
	people_text = Label.new()
	people_text.name = "People"
	people_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(people_text)
	var tools := HBoxContainer.new()
	right.add_child(tools)
	broken_button = _button(tools, "BrokenButton", "Broken example", show_broken_example)
	reload_button = _button(tools, "ReloadButton", "Reload", reload)
	reset_button = _button(tools, "ResetButton", "Reset", reset_demo)
	for button: Button in [broken_button, reload_button, reset_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	status_label = Label.new()
	status_label.name = "Status"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(status_label)

	view = EncounterView.new()
	view.exited.connect(_on_exited)
	view.position_changed.connect(on_view_moved)
	add_child(view)

	note_editor = _modal("NoteEditor")
	var note_column := VBoxContainer.new()
	note_editor.add_child(note_column)
	var note_label := Label.new()
	note_label.text = "A note in progress. A knock waits until it is put down."
	note_column.add_child(note_label)
	note_field = TextEdit.new()
	note_field.custom_minimum_size = Vector2(360, 90)
	note_column.add_child(note_field)
	_button(note_column, "NoteDone", "Put the note down", close_note)
	diagnostics = _modal("Diagnostics")
	var diag_column := VBoxContainer.new()
	diagnostics.add_child(diag_column)
	var diag_scroll := ScrollContainer.new()
	diag_scroll.custom_minimum_size = Vector2(560, 240)
	diag_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	diag_column.add_child(diag_scroll)
	diagnostics_text = Label.new()
	diagnostics_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	diagnostics_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diagnostics_text.add_theme_font_size_override("font_size", 15)
	diag_scroll.add_child(diagnostics_text)
	_button(diag_column, "DiagnosticsClose", "Close", func() -> void: diagnostics.hide())
	resized.connect(_centre_modals)


func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color(0.92, 0.78, 0.5))
	return label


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
	button.custom_minimum_size.y = 44
	button.clip_text = true
	button.pressed.connect(action)
	parent.add_child(button)
	return button
