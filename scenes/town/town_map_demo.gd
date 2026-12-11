class_name TownMapDemo
extends Control
## Build 020 (issue #57) standalone demonstration: finding the way on the town plan.
##
##   godot --path . res://scenes/town/town_map_demo.tscn
##
## Left, the town plan (TownMapCanvas). Right, the notebook: where you are (the mock
## destination host, with what can be asked or taken there), the directions you hold
## (verbatim, consultable while looking at the plan), the places you have heard of and
## may try to locate, and travel to the places you have established.
##
## Locating is the player's work: choose a place heard of, tap the plan (or move the
## crosshair and press Enter), then "Establish here". The answer for a wrong spot is
## the same wherever it is; it leaves a pencil mark and nothing is used up. A map whose
## author allows it can instead be copied across ("Copy onto your plan").
##
## State is TownKnowledge, saved in its own slot (TownSave), never the game's save.
## Options after `--`: --town-save=user://x.json, --town-no-save,
## --town-map=res://..., --town-host=res://...

const MAP_PATH := "res://content/town/town_demo.json"
const HOST_PATH := "res://content/town/demo_host.json"
const NARROW_WIDTH := 820.0
## The mock host's one fact used by the demo's availability predicate.
const FLAG_READING_ROOM := &"demo_reading_room_open"

## Tests set these before adding the scene.
static var save_path_override := ""
static var no_save_override := false

var town: TownMap
var host: TownHost
var knowledge: TownKnowledge
var host_flags: Dictionary = {}
var save_path := TownSave.DEFAULT_PATH
var saving := true
var load_errors: PackedStringArray = []
## The place the player is trying to locate (&"" for none).
var locating: StringName = &""
## The pending pencil point, or null.
var pending_point: Variant = null
## The source shown in the directions panel (&"" for none).
var consulting: StringName = &""
var last_message := ""

var canvas: TownMapCanvas
var _layout: BoxContainer
var _panel: VBoxContainer
var _here_box: VBoxContainer
var _directions_box: VBoxContainer
var _locate_box: VBoxContainer
var _travel_box: VBoxContainer
var _status: Label
var _sketch: SketchView
var _establish_button: Button
var _flag_toggle: CheckButton
var _diagnostics: Label
var _buttons: Dictionary[String, Button] = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = load("res://scenes/ui/archivist_theme.tres") as Theme
	var map_path := MAP_PATH
	var host_path := HOST_PATH
	saving = not no_save_override
	if not save_path_override.is_empty():
		save_path = save_path_override
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--town-save="):
			save_path = argument.trim_prefix("--town-save=")
		elif argument == "--town-no-save":
			saving = false
		elif argument.begins_with("--town-map="):
			map_path = argument.trim_prefix("--town-map=")
		elif argument.begins_with("--town-host="):
			host_path = argument.trim_prefix("--town-host=")
	if has_meta(&"test_map_path"):
		map_path = get_meta(&"test_map_path")
	var result := TownLoader.load_files(map_path, host_path)
	if not result.ok():
		_show_diagnostics(result.errors)
		return
	town = result.town
	host = result.host
	_build()
	_load_state()


func _notification(what: int) -> void:
	# The sketch is only in the tree while a sketch is consulted.
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_sketch) and _sketch.get_parent() == null:
		_sketch.free()


func _show_diagnostics(errors: PackedStringArray) -> void:
	var background := ColorRect.new()
	background.color = Color(0.15, 0.13, 0.11)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	_diagnostics = Label.new()
	_diagnostics.name = "Diagnostics"
	_diagnostics.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diagnostics.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_KEEP_SIZE, 24)
	_diagnostics.text = "The town plan could not be loaded:\n\n- " + "\n- ".join(errors)
	add_child(_diagnostics)
	push_warning(_diagnostics.text)


func diagnostics() -> String:
	return _diagnostics.text if _diagnostics else ""


func _load_state() -> void:
	if saving:
		var loaded := TownSave.read(save_path, town)
		knowledge = loaded.knowledge
		host_flags = loaded.host_flags
		load_errors = loaded.errors
	else:
		knowledge = TownKnowledge.new(town)
	knowledge.changed.connect(_on_knowledge_changed)
	canvas.show_town(town, knowledge)
	locating = &""
	pending_point = null
	consulting = &""
	last_message = ("The saved plan could not be used, so it starts afresh: " + " ".join(load_errors)) if not load_errors.is_empty() else ""
	_refresh()


func _on_knowledge_changed() -> void:
	_save()


func _save() -> void:
	if saving and knowledge:
		TownSave.write(save_path, knowledge, host_flags)


# --- Layout --------------------------------------------------------------------

func _build() -> void:
	var background := ColorRect.new()
	background.color = Color(0.22, 0.19, 0.15)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	_layout = BoxContainer.new()
	_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	_layout.add_theme_constant_override("separation", 8)
	add_child(_layout)
	var map_column := VBoxContainer.new()
	map_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_column.size_flags_stretch_ratio = 1.6
	_layout.add_child(map_column)
	var toolbar := HBoxContainer.new()
	map_column.add_child(toolbar)
	var title := Label.new()
	title.text = town.title
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_color_override("font_color", Color(0.95, 0.9, 0.8))
	toolbar.add_child(title)
	_add_button(toolbar, "zoom_in", "+", "Zoom in", func() -> void: canvas.zoom_in())
	_add_button(toolbar, "zoom_out", "−", "Zoom out", func() -> void: canvas.zoom_out())
	_add_button(toolbar, "fit", "Fit", "Fit the whole plan", func() -> void: canvas.fit())
	canvas = TownMapCanvas.new()
	canvas.name = "TownMapCanvas"
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.custom_minimum_size = Vector2(240, 180)
	canvas.point_picked.connect(_on_point_picked)
	canvas.place_pressed.connect(_on_place_pressed)
	map_column.add_child(canvas)
	var notice := Label.new()
	notice.text = "Invented demonstration town. Streets, places and directions are placeholders."
	notice.add_theme_font_size_override("font_size", 14)
	notice.add_theme_color_override("font_color", Color(0.85, 0.8, 0.7))
	notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	map_column.add_child(notice)

	var scroll := ScrollContainer.new()
	scroll.name = "Notebook"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_layout.add_child(scroll)
	var sheet := PanelContainer.new()
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(0.94, 0.91, 0.83)
	paper.set_content_margin_all(12)
	paper.set_corner_radius_all(4)
	sheet.add_theme_stylebox_override("panel", paper)
	scroll.add_child(sheet)
	_panel = VBoxContainer.new()
	_panel.add_theme_constant_override("separation", 6)
	sheet.add_child(_panel)
	_status = Label.new()
	_status.name = "Status"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color(0.45, 0.15, 0.1))
	_panel.add_child(_status)
	_here_box = _section("Where you are")
	_directions_box = _section("Directions you hold")
	_sketch = SketchView.new()
	_sketch.name = "Sketch"
	_locate_box = _section("Places to find on the plan")
	_travel_box = _section("Travel")
	var demo_box := _section("Demonstration controls (mock host)")
	_flag_toggle = CheckButton.new()
	_flag_toggle.name = "ReadingRoomOpen"
	_flag_toggle.text = "Host fact: places shut for the day are open"
	_flag_toggle.custom_minimum_size = Vector2(0, 60)
	_flag_toggle.toggled.connect(_on_flag_toggled)
	demo_box.add_child(_flag_toggle)
	_add_button(demo_box, "restart", "Save and restart", "Save, then load everything again from disk", restart)
	_add_button(demo_box, "reset", "Forget everything (new demo)", "Erase the demo save and start again", reset_demo)
	resized.connect(_on_resized)
	_on_resized()


func _section(heading: String) -> VBoxContainer:
	var label := Label.new()
	label.text = heading
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(0.3, 0.2, 0.1))
	_panel.add_child(HSeparator.new())
	_panel.add_child(label)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_panel.add_child(box)
	return box


func _add_button(parent: Control, key: String, text: String, accessible: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = key.to_pascal_case() + "Button"
	button.text = text
	button.accessibility_name = accessible
	button.tooltip_text = accessible
	button.custom_minimum_size = Vector2(80, 60)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.pressed.connect(action)
	parent.add_child(button)
	_buttons[key] = button
	return button


func _text(parent: Control, text: String, colour := Color(0.2, 0.16, 0.12), size := 17) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(160, 0)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	parent.add_child(label)
	return label


func _on_resized() -> void:
	if _layout:
		_layout.vertical = size.x < NARROW_WIDTH or size.x < size.y


## Button for a dynamic action, looked up by tests with button().
func button(key: String) -> Button:
	var found: Variant = _buttons.get(key)
	return found as Button if is_instance_valid(found) and (found as Button).is_inside_tree() else null


# --- Refresh -------------------------------------------------------------------

func _clear(box: Control) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _refresh() -> void:
	_status.text = last_message
	_status.visible = not last_message.is_empty()
	_flag_toggle.set_pressed_no_signal(host_flags.get(FLAG_READING_ROOM, false) == true)
	canvas.pending = pending_point
	canvas.queue_redraw()
	_refresh_here()
	_refresh_directions()
	_refresh_locate()
	_refresh_travel()


func _refresh_here() -> void:
	_clear(_here_box)
	var stop := current_stop()
	_text(_here_box, stop.title, Color(0.15, 0.1, 0.05), 19)
	_text(_here_box, stop.description)
	for mention: Dictionary in stop.mentions:
		_text(_here_box, mention["line"], Color(0.3, 0.25, 0.2), 16)
	for offer: Dictionary in stop.offers:
		var source_id: StringName = offer["source"]
		if knowledge.has_source(source_id):
			continue
		var offered := _add_button(_here_box, "obtain_%s" % source_id, offer["action"], offer["action"], obtain.bind(source_id))
		offered.disabled = not knowledge.can_obtain(source_id)
		if offered.disabled:
			offered.tooltip_text = "Not yet."
	if knowledge.location != town.home:
		_add_button(_here_box, "return_home", "Return to the office", "Return to your office", return_home)


func _refresh_directions() -> void:
	_clear(_directions_box)
	if knowledge.sources.is_empty():
		_text(_directions_box, "None yet. Knowing a name is not knowing the way.", Color(0.35, 0.3, 0.25), 16)
		return
	for source_id in knowledge.sources:
		var source := town.source(source_id)
		var toggle := _add_button(_directions_box, "consult_%s" % source_id, source.title, "Read again: %s" % source.title, consult.bind(source_id))
		toggle.toggle_mode = true
		toggle.set_pressed_no_signal(consulting == source_id)
		toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if consulting == &"":
		return
	var source := town.source(consulting)
	var page := VBoxContainer.new()
	page.name = "SourceText"
	_directions_box.add_child(page)
	if not source.speaker.is_empty():
		_text(page, source.speaker + ":", Color(0.3, 0.25, 0.2), 15)
	# The original clue text, verbatim.
	var verbatim := _text(page, source.text, Color(0.12, 0.1, 0.08), 17)
	verbatim.name = "Verbatim"
	if not source.sketch.is_empty():
		if _sketch.get_parent():
			_sketch.get_parent().remove_child(_sketch)
		page.add_child(_sketch)
		_sketch.show_sketch(source.sketch)
	if source.policy == TownMap.POLICY_TRANSFER:
		var pending := source.teaches.filter(func(place_id: StringName) -> bool: return not knowledge.is_established(place_id))
		if not pending.is_empty():
			_add_button(page, "transfer_%s" % source.id, "Copy the ringed place onto your plan", "Copy the position from this map onto your town plan", transfer.bind(source.id))


func _refresh_locate() -> void:
	_clear(_locate_box)
	var open := knowledge.places_to_locate()
	if open.is_empty():
		_text(_locate_box, "Nothing you have heard of is left to find.", Color(0.35, 0.3, 0.25), 16)
		locating = &""
		if not knowledge.marks.is_empty():
			_add_button(_locate_box, "clear_marks", "Rub out pencil marks (%d)" % knowledge.marks.size(), "Rub out your pencil marks", clear_marks)
		return
	for place_id in open:
		var place := town.place(place_id)
		var choose := _add_button(_locate_box, "locate_%s" % place_id, place.name, "Try to find %s on the plan" % place.name, choose_place.bind(place_id))
		choose.toggle_mode = true
		choose.set_pressed_no_signal(locating == place_id)
		choose.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if not knowledge.marks.is_empty():
		_add_button(_locate_box, "clear_marks", "Rub out pencil marks (%d)" % knowledge.marks.size(), "Rub out your pencil marks", clear_marks)
	if locating == &"":
		_text(_locate_box, "Choose a place, then tap the plan where your directions lead.", Color(0.35, 0.3, 0.25), 16)
		return
	if knowledge.held_sources_for(locating).is_empty():
		_text(_locate_box, "You have heard of it, but nobody has told you the way.", Color(0.35, 0.3, 0.25), 16)
		return
	_text(_locate_box, "Tap the plan (or move the crosshair with the arrow keys and press Enter) where you think it is.", Color(0.35, 0.3, 0.25), 16)
	_establish_button = _add_button(_locate_box, "establish", "Establish here", "Establish %s at the point you marked" % town.place(locating).name, establish_pending)
	_establish_button.disabled = pending_point == null


func _refresh_travel() -> void:
	_clear(_travel_box)
	for place_id in knowledge.established_places():
		var place := town.place(place_id)
		var verdict := eligibility(place_id)
		var row := HBoxContainer.new()
		_travel_box.add_child(row)
		var go := _add_button(row, "travel_%s" % place_id, "Go to %s" % place.name, "Travel to %s" % place.name, travel.bind(place_id))
		go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		go.alignment = HORIZONTAL_ALIGNMENT_LEFT
		go.disabled = not verdict["eligible"]
		if verdict["reason"] == TownKnowledge.ALREADY_THERE:
			go.text = "%s (you are here)" % place.name
		elif verdict["reason"] == TownKnowledge.CLOSED:
			go.text = "%s (closed)" % place.name
			go.tooltip_text = verdict["message"]
		var show := _add_button(row, "show_%s" % place_id, "Show", "Show %s on the plan" % place.name, show_place.bind(place_id))
		show.custom_minimum_size = Vector2(88, 60)


# --- Actions (also used by tests) ----------------------------------------------

func current_stop() -> TownHost.Stop:
	var place := town.place(knowledge.location)
	return host.destination(place.destination) if place else host.home


func eligibility(place_id: StringName) -> Dictionary:
	return knowledge.travel_eligibility(place_id, 1, [], host_flags)


func obtain(source_id: StringName) -> void:
	if knowledge.obtain_source(source_id):
		consulting = source_id
		var source := town.source(source_id)
		last_message = "Noted: %s." % source.title
	else:
		last_message = "You already have that."
	_refresh()


func consult(source_id: StringName) -> void:
	consulting = &"" if consulting == source_id else source_id
	last_message = ""
	_refresh()


func choose_place(place_id: StringName) -> void:
	locating = &"" if locating == place_id else place_id
	pending_point = null
	last_message = ""
	# Bring up the directions that concern it, so they can be read beside the plan.
	var held := knowledge.held_sources_for(place_id)
	if locating != &"" and not held.is_empty():
		consulting = held[0]
	_refresh()


func _on_point_picked(point: Vector2) -> void:
	if locating == &"" or knowledge.held_sources_for(locating).is_empty():
		last_message = "Choose a place to find first (under \"Places to find on the plan\")."
		pending_point = null
	else:
		pending_point = point
		last_message = ""
	_refresh()


## Proposes the pending point for the place being located.
func establish_pending() -> TownKnowledge.Attempt:
	if locating == &"" or pending_point == null:
		return TownKnowledge.Attempt.UNKNOWN_PLACE
	var place := town.place(locating)
	var outcome := knowledge.attempt(locating, pending_point)
	match outcome:
		TownKnowledge.Attempt.ESTABLISHED:
			last_message = "Established: %s is marked in ink on your plan." % place.name
			locating = &""
		TownKnowledge.Attempt.NOT_HERE:
			last_message = "That does not fit the directions. Your pencil mark stays; try again."
		TownKnowledge.Attempt.ALREADY_ESTABLISHED:
			last_message = "%s is already on your plan." % place.name
		_:
			last_message = "That cannot be marked yet."
	pending_point = null
	_refresh()
	return outcome


func clear_marks() -> void:
	knowledge.clear_marks()
	last_message = "Pencil marks rubbed out."
	_refresh()


func transfer(source_id: StringName) -> void:
	var placed := knowledge.transfer(source_id)
	var names: PackedStringArray = []
	for place_id in placed:
		names.append(town.place(place_id).name)
	last_message = ("Copied onto your plan: %s." % ", ".join(names)) if not names.is_empty() else "Nothing new to copy."
	_refresh()


func travel(place_id: StringName) -> void:
	var verdict := eligibility(place_id)
	if not knowledge.travel(place_id, 1, [], host_flags):
		last_message = verdict["message"]
		_refresh()
		return
	locating = &""
	pending_point = null
	var stop := current_stop()
	for mention: Dictionary in stop.mentions:
		knowledge.hear_of(mention["place"])
	last_message = "You go to %s." % town.place(place_id).name
	_refresh()


func return_home() -> void:
	knowledge.return_home()
	last_message = "You are back at the office."
	_refresh()


func show_place(place_id: StringName) -> void:
	var position: Variant = knowledge.established_position(place_id)
	if position != null:
		canvas.look_at_point(position)
		var focus := canvas.marker(place_id)
		if focus:
			focus.grab_focus()


func _on_place_pressed(place_id: StringName) -> void:
	var verdict := eligibility(place_id)
	last_message = "%s. %s" % [town.place(place_id).name, verdict["message"] if not verdict["eligible"] else "Use \"Go to\" under Travel to go there."]
	_refresh()


func _on_flag_toggled(on: bool) -> void:
	host_flags[FLAG_READING_ROOM] = on
	_save()
	_refresh()


## Saves, discards all in-memory state and loads again from disk, as a restart would.
func restart() -> void:
	_save()
	if knowledge.changed.is_connected(_on_knowledge_changed):
		knowledge.changed.disconnect(_on_knowledge_changed)
	_load_state()
	if load_errors.is_empty():
		last_message = "Restarted from the saved plan."
		_refresh()


func reset_demo() -> void:
	if saving:
		TownSave.erase(save_path)
	if knowledge.changed.is_connected(_on_knowledge_changed):
		knowledge.changed.disconnect(_on_knowledge_changed)
	host_flags = {}
	_load_state()
	canvas.fit()
