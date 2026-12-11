class_name TownPlanSheet
extends Control
## Build 029: the town plan, reached from "Go out…" (the travel list's "Town plan").
## Left, the plan (TownMapCanvas): places already established are inked in and can be
## pressed to go there. Right, what the player knows: places heard of but not yet found
## on the plan, each with the directions or plans the player holds for it, and the
## ways to find it (mark a point that fits the directions; copy from a printed plan the
## author allows to be copied). Nothing unheard of is ever listed. The session is the
## authority (GameSession.locate_on_plan / transfer_from_plan); this is presentation.

signal go_requested(location_id: StringName)
signal closed

const PAPER := Color(0.95, 0.92, 0.84)
const INK := Color(0.2, 0.15, 0.1)
const MUTED := Color(0.42, 0.36, 0.3)

var session: GameSession
var canvas: TownMapCanvas
var locating: StringName = &""
var last_message := ""
var _notes: VBoxContainer
var _buttons: Dictionary[String, Button] = {}
var _close: Button


func _ready() -> void:
	name = "TownPlanSheet"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.04, 0.03, 0.82)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PAPER
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	margin.add_child(panel)
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 12)
	panel.add_child(split)
	canvas = TownMapCanvas.new()
	canvas.name = "TownMapCanvas"
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.size_flags_stretch_ratio = 1.6
	canvas.custom_minimum_size = Vector2(240, 180)
	canvas.point_picked.connect(_on_point_picked)
	canvas.place_pressed.connect(_on_place_pressed)
	split.add_child(canvas)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.custom_minimum_size.x = 250
	split.add_child(side)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	_notes = VBoxContainer.new()
	_notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notes.add_theme_constant_override("separation", 8)
	scroll.add_child(_notes)
	_close = Button.new()
	_close.name = "ClosePlan"
	_close.text = "Fold the plan away"
	_close.custom_minimum_size = Vector2(0, 44)
	_close.pressed.connect(close)
	side.add_child(_close)
	hide()


func open(p_session: GameSession) -> bool:
	session = p_session
	if session == null or session.progress.town == null:
		return false
	locating = &""
	last_message = ""
	show()
	canvas.show_town(session.content.town, session.progress.town)
	canvas.fit.call_deferred()
	_refresh()
	_close.grab_focus.call_deferred()
	return true


func is_open() -> bool:
	return visible


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


## "find:<place>", "copy:<source>" or "go:<place>", while the plan is open.
func button(key: String) -> Button:
	return _buttons.get(key) if visible else null


func notes_text() -> String:
	var parts: PackedStringArray = []
	for child in _notes.get_children():
		if child is Label:
			parts.append((child as Label).text)
		elif child is Button:
			parts.append((child as Button).text)
	return "\n".join(parts)


func choose(place_id: StringName) -> void:
	locating = place_id
	var place := session.content.town.place(place_id)
	last_message = "Mark on the plan where you think %s is." % place.name
	_refresh()


func _on_point_picked(point: Vector2) -> void:
	if locating == &"":
		last_message = "Choose a place to find first."
		_refresh()
		return
	var place := session.content.town.place(locating)
	match session.locate_on_plan(locating, point):
		TownKnowledge.Attempt.ESTABLISHED:
			last_message = "%s is marked on your plan. You can go there." % place.name
			locating = &""
		TownKnowledge.Attempt.NOT_HERE:
			last_message = "That does not fit what you know. Try again."
		TownKnowledge.Attempt.NO_DIRECTIONS:
			last_message = "You have nothing to go on for %s yet." % place.name
		_:
			last_message = "That cannot be marked yet."
	_refresh()


func _on_place_pressed(place_id: StringName) -> void:
	var place := session.content.town.place(place_id)
	if place != null:
		go_requested.emit(GameSession.destination_of(place))


func _copy(source_id: StringName) -> void:
	var placed := session.transfer_from_plan(source_id)
	var names: PackedStringArray = []
	for place_id in placed:
		names.append(session.content.town.place(place_id).name)
	last_message = ("Copied onto your plan: %s." % ", ".join(names)) if not names.is_empty() else "Nothing new to copy."
	_refresh()


func _refresh() -> void:
	for child in _notes.get_children():
		_notes.remove_child(child)
		child.queue_free()
	_buttons.clear()
	var town := session.content.town
	var knowledge := session.progress.town
	_label("Town plan", 24, INK)
	if not last_message.is_empty():
		_label(last_message, 18, Color(0.15, 0.32, 0.2))
	_label("On your plan", 20, INK)
	for place_id in knowledge.established_places():
		var place := town.place(place_id)
		var to := GameSession.destination_of(place)
		if to == session.location_id():
			_label("%s (you are here)" % place.name, 17, MUTED)
			continue
		var problem := session.travel_problem(to)
		if problem != "":
			_label("%s: %s" % [place.name, problem], 17, MUTED)
			continue
		var go := _button("Go to %s" % place.name, "go:%s" % place_id)
		go.pressed.connect(go_requested.emit.bind(to))
	var to_find := knowledge.places_to_locate()
	if not to_find.is_empty():
		_label("Heard of, not yet found", 20, INK)
	for place_id in to_find:
		var place := town.place(place_id)
		var find := _button(("Finding %s…" if locating == place_id else "Find %s on the plan") % place.name, "find:%s" % place_id)
		find.pressed.connect(choose.bind(place_id))
		for source in town.sources_teaching(place_id):
			if not knowledge.has_source(source.id):
				continue
			_label(source.title + (" (%s)" % source.speaker if not source.speaker.is_empty() else ""), 17, INK)
			_label(source.text, 16, MUTED)
			if source.policy == TownMap.POLICY_TRANSFER:
				var copy := _button("Copy from %s" % source.title, "copy:%s" % source.id)
				copy.pressed.connect(_copy.bind(source.id))


func _label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 220
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	_notes.add_child(label)
	return label


func _button(text: String, key: String) -> Button:
	var b := Button.new()
	b.text = text
	b.name = key.replace(":", "_")
	b.accessibility_name = text
	b.custom_minimum_size = Vector2(0, 44)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notes.add_child(b)
	_buttons[key] = b
	return b
