class_name TelephoneDemo
extends Control
## Build 019 demonstration entry: the real office with the telephone prototype attached
## (docs/telephone.md). It never touches the ordinary save slot: the office and the
## telephone keep their own isolated files under user://telephone_demo/.
##
##   godot --path . res://scenes/telephone/telephone_demo.tscn
##
## On first start (or after "Reset") the office save is seeded through ordinary
## GameSession rules: day 1, Edith Carrow's inquiry already taken on and Miss Carrow
## gone home, so her contact is in the directory. Other visitors arrive as usual.
##
## Host triggers (a small panel at the top left, or keys): calls happen only when a
## host offers them; there is no scheduler here (Build 015 owns that).
##   F6  offer the daytime call       F7  offer the late call (night only)
##   F8  reset the demonstration
## Command line (after `--`):
##   --ring-after=N   offer the daytime call N seconds after starting (once)
##   --save-dir=user://somewhere   use another directory for both saves
##   --no-save        keep nothing between runs
##   --reduced-motion, --text-scale=1.25

const OFFICE_SCENE := preload("res://scenes/office/historian_office.tscn")
const CALLS_PATH := "res://content/telephone/calls_demo.json"
const LIBRARY_PATH := "res://content/library.json"
const DEFAULT_DIR := "user://telephone_demo"
const SEED_CASE := &"case_demo_kells_crossing"
const DAY_CALL := &"call_demo_record_office"
const NIGHT_CALL := &"call_demo_late_call"

## Set by tests before adding to the tree.
var save_dir := ""
var no_save := false
var ring_after := -1.0

var office: HistorianOffice
var line: TelephoneLine
var layer: TelephoneCallLayer
var host: OfficeTelephoneHost
var store: TelephoneStore
var load_problems: PackedStringArray = []
var _status: Label
var _phase: Label
var _panel: PanelContainer
var _clock := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var args := OS.get_cmdline_user_args()
	if save_dir.is_empty():
		save_dir = _arg("--save-dir=", DEFAULT_DIR)
	no_save = no_save or args.has("--no-save")
	if ring_after < 0.0:
		ring_after = float(_arg("--ring-after=", "-1"))
	if args.has("--reduced-motion"):
		TelephoneCallLayer.reduced_motion_default = true
	var scale_arg := _arg("--text-scale=", "")
	if not scale_arg.is_empty():
		TelephoneCallLayer.text_scale_default = float(scale_arg)

	var office_path := "" if no_save else save_dir.path_join("office.json")
	if not office_path.is_empty() and not FileAccess.file_exists(office_path):
		_seed_office_save(office_path)
	office = OFFICE_SCENE.instantiate()
	office.save_path = office_path
	add_child(office)

	var calls := CallLoader.load_file(CALLS_PATH)
	if calls.is_ok():
		var library := LibraryLoader.load_file(LIBRARY_PATH)
		load_problems.append_array(CallLoader.check_links(calls.calls, library))
	else:
		load_problems.append_array(calls.errors)
	_build_panel()
	if not calls.is_ok():
		_status.text = "The calls could not be loaded:\n" + "\n".join(load_problems)
		return
	host = OfficeTelephoneHost.new(office)
	line = TelephoneLine.new(calls.calls, host)
	store = TelephoneStore.new("" if no_save else save_dir.path_join("telephone.json"))
	var restored := store.load_into(line)
	if not restored.is_empty():
		load_problems.append_array(restored)
		_status.text = "The telephone save could not be used and was set aside; starting afresh."
	layer = TelephoneCallLayer.new()
	layer.name = "TelephoneCallLayer"
	layer.fixture = office.telephone
	layer.fixture.reduced_motion = TelephoneCallLayer.reduced_motion_default
	layer.describe_activity = describe_activity
	add_child(layer)
	layer.attach(line)
	office.overlay_open = layer.is_conversation_open
	office.telephone_view.extras = directory_extras
	office.telephone_view.call_requested.connect(func(call_id: StringName) -> void: layer.place(call_id))
	line.state_changed.connect(_save)
	line.call_ended.connect(_on_call_ended)
	layer.back_to_activity.connect(_refresh_directory)
	_refresh_panel()


func _process(delta: float) -> void:
	if line == null:
		return
	_refresh_panel()
	if ring_after >= 0.0:
		_clock += minf(delta, 0.25)
		if _clock >= ring_after:
			ring_after = -1.0
			offer(DAY_CALL)


## A host trigger: offers an incoming call and says what happened.
func offer(call_id: StringName) -> TelephoneLine.Offer:
	var result := line.offer(call_id)
	match result:
		TelephoneLine.Offer.OFFERED:
			_status.text = "Offered: the telephone rings."
		TelephoneLine.Offer.HELD:
			_status.text = "Offered, held: it will ring when the consultation, doorway or notice is over."
		TelephoneLine.Offer.BUSY:
			_status.text = "Offered: it will ring after the current call."
		TelephoneLine.Offer.ALREADY_DONE:
			_status.text = "Not offered: that call has already been offered (%s)." % line.outcome_of(call_id) if line.outcome_of(call_id) != &"" else "Not offered: that call is already under way."
		TelephoneLine.Offer.WRONG_PHASE:
			_status.text = "Not offered: that call is for the %s." % ("night" if line.calls.call_data(call_id).phase == CallData.PHASE_NIGHT else "day")
		_:
			_status.text = "Not offered."
	return result


## What "Back to …" names in the call summary: what was open when the call began.
func describe_activity() -> String:
	if office.scripture_reader.is_open():
		return "the Bible"
	if office.reader.is_open():
		return "your reading"
	if office.inspection_view.is_open():
		return "the object"
	if office.comparison_view.is_open():
		return "the comparison"
	if office.map_view.is_open():
		return "the map"
	if office.notebook.is_open():
		return "the notebook"
	if office.telephone_view.is_open():
		return "the directory"
	if office.facing() == OfficeRoom.BOARD:
		return "the desk"
	if office.facing() != OfficeRoom.DESK:
		return "the room"
	return "your desk"


## The directory's extra lines: calls that can be placed, and the telephone pad.
func directory_extras() -> Dictionary:
	var calls: Array = []
	for call_id in line.available_outgoing():
		var call := line.calls.call_data(call_id)
		var party := line.calls.party(call.party_id)
		var detail := ""
		if party and not party.number.is_empty():
			detail = "Ask the operator for %s." % party.number
		calls.append({"id": call_id, "label": call.label, "detail": detail})
	var notes := PackedStringArray()
	for note in line.notes:
		notes.append(str(note["text"]))
	return {"calls": calls, "notes": notes}


func reset_demo() -> void:
	if store:
		store.remove()
	if not no_save:
		var dir := DirAccess.open(save_dir)
		if dir:
			for file in dir.get_files():
				dir.remove(file)
	get_tree().reload_current_scene()


func _save() -> void:
	if store:
		store.save(line)


func _on_call_ended(_call_id: StringName, _outcome: StringName) -> void:
	_refresh_directory()


func _refresh_directory() -> void:
	if office.telephone_view.is_open() and not layer.is_conversation_open():
		office.telephone_view.show_directory(office.session)


func _seed_office_save(path: String) -> void:
	var library := LibraryLoader.load_file(LIBRARY_PATH)
	if not library.is_ok():
		return
	var session := GameSession.new(library)
	if session.announce_arrival(SEED_CASE) and session.seat_visitor(SEED_CASE) and session.receive_case(SEED_CASE):
		session.select_case(SEED_CASE)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	SaveStore.new(path, SaveCodec.decode.bind(library)).write(SaveCodec.encode(session))


func _unhandled_key_input(event: InputEvent) -> void:
	if line == null or not (event is InputEventKey and event.pressed and not event.echo):
		return
	match (event as InputEventKey).keycode:
		KEY_F6:
			offer(DAY_CALL)
		KEY_F7:
			offer(NIGHT_CALL)
		KEY_F8:
			reset_demo()
		_:
			return
	get_viewport().set_input_as_handled()


func _refresh_panel() -> void:
	if _phase == null or office.session == null:
		return
	var state: String = ["idle", "held", "ringing", "in conversation"][line.state] if line else "-"
	_phase.text = "Day %d, %s. Telephone: %s." % [office.session.progress.day, "night" if office.session.is_night() else "daytime", state]


## The host triggers: a small "Demo" tab at the bottom left that opens a panel (kept
## out of the way of the office's own controls).
func _build_panel() -> void:
	var toggle := Button.new()
	toggle.name = "DemoToggle"
	toggle.text = "Demo ▸"
	toggle.toggle_mode = true
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.add_theme_font_size_override("font_size", 14)
	toggle.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	toggle.offset_left = 6
	toggle.offset_top = -40
	toggle.offset_right = 96
	toggle.offset_bottom = -6
	add_child(toggle)
	_panel = PanelContainer.new()
	_panel.name = "DemoTriggers"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.12, 0.16, 0.92)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_left = 6
	_panel.offset_bottom = -46
	_panel.offset_top = -46
	_panel.offset_right = 330
	_panel.visible = false
	add_child(_panel)
	toggle.toggled.connect(func(on: bool) -> void:
		_panel.visible = on
		toggle.text = "Demo ▾" if on else "Demo ▸")
	var box := VBoxContainer.new()
	_panel.add_child(box)
	var title := Label.new()
	title.text = "Telephone demo: host triggers"
	title.add_theme_font_size_override("font_size", 15)
	box.add_child(title)
	_phase = Label.new()
	_phase.add_theme_font_size_override("font_size", 14)
	box.add_child(_phase)
	for entry: Array in [["Ring: daytime call (F6)", func() -> void: offer(DAY_CALL)],
			["Ring: late call, night only (F7)", func() -> void: offer(NIGHT_CALL)],
			["Reset the demonstration (F8)", reset_demo]]:
		var button := Button.new()
		button.text = entry[0]
		button.add_theme_font_size_override("font_size", 14)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(entry[1])
		box.add_child(button)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 14)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(300, 0)
	box.add_child(_status)


func trigger_panel() -> PanelContainer:
	return _panel


static func _arg(prefix: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.substr(prefix.length())
	return fallback
