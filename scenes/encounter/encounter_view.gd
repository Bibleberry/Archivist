class_name EncounterView
extends Control
## Presents the active meeting of an EncounterState (Build 025): the person, drawn
## from their one character definition (CharacterPortrait, as in the doorway and
## the notebook), in a doorway or at a place, with the line being said, who says it,
## and Continue or the author's explicit actions. Presentation only: every move goes
## through the state, so the view can be freed, rebuilt from a save and reopened on
## the same beat.
##
## Input: buttons (mouse or touch); Enter or Space to continue; 1–3 for the actions
## shown; Escape to step away where the encounter allows it. Nothing advances on a
## timer. "Earlier" shows only lines already reached in this meeting.

## Emitted once per exit the state accepted. The host restores `exit.origin`.
signal exited(exit: EncounterState.Exit)
signal position_changed

const INK := Color(0.93, 0.89, 0.8)
const SOFT_INK := Color(0.78, 0.72, 0.62)
const PANEL := Color(0.12, 0.105, 0.1, 0.96)
const DOOR_WOOD := Color(0.3, 0.2, 0.12)
const DOOR_DARK := Color(0.08, 0.07, 0.07)
const NARROW_WIDTH := 760.0

var state: EncounterState
var people: Dictionary = {}
var place_title := ""

var portrait: CharacterPortrait
var place_label: Label
var speaker_label: Label
var body_scroll: ScrollContainer
var body_label: Label
var actions: VBoxContainer
var continue_button: Button
var step_away_button: Button
var earlier_button: Button
var earlier_panel: PanelContainer
var earlier_label: Label
var text_panel: PanelContainer
var choice_buttons: Array[Button] = []


func _init() -> void:
	name = "EncounterView"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	resized.connect(_layout)
	hide()


## Shows the state's active meeting at its current beat. Returns false, and stays
## hidden, when nothing is active or the person cannot be presented (the host keeps
## its own view; the meeting is not started behind a blank screen).
func open(encounter_state: EncounterState, known_people: Dictionary, location_title := "") -> bool:
	state = encounter_state
	people = known_people
	place_title = location_title
	if state == null or not state.is_active() or not people.has(state.active_encounter().person):
		hide()
		return false
	show()
	earlier_panel.hide()
	_refresh()
	continue_button.grab_focus.call_deferred()
	return true


func person() -> CharacterData:
	return people.get(state.active_encounter().person) if state and state.is_active() else null


func press_continue() -> void:
	if state == null or not state.is_active():
		return
	_after(state.advance())


func press_choice(index: int) -> void:
	if state == null or not state.is_active():
		return
	_after(state.choose(index))


func press_step_away() -> void:
	if state == null or not state.can_step_away():
		return
	_after(state.step_away())


func toggle_earlier() -> void:
	earlier_panel.visible = not earlier_panel.visible
	_refresh_earlier()
	_layout()


func _after(exit: EncounterState.Exit) -> void:
	if exit != null:
		hide()
		exited.emit(exit)
		return
	_refresh()
	position_changed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	match key:
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if state.can_continue():
				press_continue()
				accept_event()
		KEY_ESCAPE:
			if earlier_panel.visible:
				toggle_earlier()
			else:
				press_step_away()
			accept_event()
		KEY_1, KEY_2, KEY_3:
			if not state.can_continue():
				press_choice(key - KEY_1)
				accept_event()


func _refresh() -> void:
	var beat := state.current_beat()
	if beat == null:
		hide()
		return
	var who := person()
	var encounter := state.active_encounter()
	portrait.set_character(who)
	var label := state.speaker_label(who)
	speaker_label.text = label
	speaker_label.visible = not label.is_empty()
	body_label.text = beat.text
	body_label.add_theme_color_override("font_color", SOFT_INK if beat.speaker == EncounterData.SPEAKER_NARRATION else INK)
	var where := place_title
	if encounter.presentation == EncounterData.PRESENTATION_DOOR and where.is_empty():
		where = "At the office door"
	place_label.text = where
	var shown_name := who.name if state.is_named(state.active) else encounter.stranger_label
	_set_accessible(self, "%s: %s" % [encounter.title, shown_name])
	_set_accessible(portrait, shown_name)
	_set_accessible(body_label, ("%s says: " % label if not label.is_empty() else "") + beat.text)
	var choices := state.available_choices()
	continue_button.visible = state.can_continue()
	continue_button.text = "Continue" if encounter.following(beat) != &"" else "End the conversation"
	for i in choice_buttons.size():
		var button := choice_buttons[i]
		button.visible = i < choices.size()
		if button.visible:
			button.text = "%d. %s" % [i + 1, choices[i].label]
			_set_accessible(button, choices[i].label)
	step_away_button.visible = state.can_step_away()
	earlier_button.disabled = state.active_record().history.size() < 2
	_refresh_earlier()
	_layout()
	body_scroll.scroll_vertical = 0
	var first: Button = continue_button if continue_button.visible else (choice_buttons[0] if not choices.is_empty() else step_away_button)
	if first.visible and is_inside_tree():
		first.grab_focus.call_deferred()


func _refresh_earlier() -> void:
	if not earlier_panel.visible or state == null or not state.is_active():
		return
	var encounter := state.active_encounter()
	var lines: PackedStringArray = []
	var rec := state.active_record()
	for beat_id in rec.history:
		if beat_id == rec.position:
			break
		var beat := encounter.beat(beat_id)
		lines.append(beat.text if beat.speaker == EncounterData.SPEAKER_NARRATION else "“%s”" % beat.text)
	earlier_label.text = "\n\n".join(lines) if not lines.is_empty() else "Nothing earlier."


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.065, 0.07))
	if state == null or not state.is_active():
		return
	var frame := _portrait_frame()
	if state.active_encounter().presentation == EncounterData.PRESENTATION_DOOR:
		# The open office door: jambs and lintel around the darker landing.
		var door := frame.grow(26.0)
		draw_rect(door, DOOR_WOOD)
		draw_rect(door.grow(-12.0), DOOR_DARK)
		draw_rect(Rect2(door.position.x - 30.0, door.position.y + 10.0, 22.0, door.size.y - 10.0), DOOR_WOOD.darkened(0.25))
	else:
		# A place away from home: a plain ground and sky behind the person.
		var sky := Rect2(frame.position - Vector2(26, 26), frame.size + Vector2(52, 52))
		draw_rect(sky, Color(0.42, 0.47, 0.5))
		draw_rect(Rect2(sky.position + Vector2(0, sky.size.y * 0.68), Vector2(sky.size.x, sky.size.y * 0.32)), Color(0.36, 0.32, 0.25))


func _portrait_frame() -> Rect2:
	return Rect2(portrait.position, portrait.size)


func _layout() -> void:
	if portrait == null:
		return
	var narrow := size.x < NARROW_WIDTH or size.y < 420.0
	var margin := 16.0 if narrow else 40.0
	var portrait_h := clampf(size.y * (0.62 if narrow else 0.55), 120.0, 420.0)
	var portrait_size := Vector2(portrait_h * 0.84, portrait_h)
	place_label.position = Vector2(margin, 8.0)
	place_label.size = Vector2(size.x - margin * 2.0, 28.0)
	if narrow:
		portrait_size = Vector2(minf(portrait_size.x, size.x * 0.3), minf(portrait_h, size.y - 90.0))
		portrait.position = Vector2(margin + 26.0, 48.0 + 26.0)
		portrait.size = portrait_size
		var left := portrait.position.x + portrait_size.x + 40.0
		text_panel.position = Vector2(left, 40.0)
		text_panel.size = Vector2(size.x - left - margin, size.y - 56.0)
	else:
		portrait.size = portrait_size
		portrait.position = Vector2(margin + 40.0, maxf(56.0, (size.y - portrait_size.y) * 0.4))
		var left := portrait.position.x + portrait_size.x + 70.0
		var width := minf(size.x - left - margin, 680.0)
		text_panel.position = Vector2(left, maxf(48.0, portrait.position.y - 10.0))
		text_panel.size = Vector2(width, minf(size.y - text_panel.position.y - margin, 460.0))
	body_scroll.custom_minimum_size.y = 0
	earlier_panel.position = text_panel.position
	earlier_panel.size = text_panel.size
	queue_redraw()


func _build() -> void:
	place_label = Label.new()
	place_label.name = "Place"
	place_label.add_theme_color_override("font_color", SOFT_INK)
	add_child(place_label)
	portrait = CharacterPortrait.new(null, Vector2(96, 112))
	portrait.name = "Portrait"
	add_child(portrait)

	text_panel = PanelContainer.new()
	text_panel.name = "Conversation"
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.set_border_width_all(2)
	style.border_color = SOFT_INK.darkened(0.3)
	style.set_content_margin_all(18)
	text_panel.add_theme_stylebox_override("panel", style)
	add_child(text_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	text_panel.add_child(column)
	speaker_label = Label.new()
	speaker_label.name = "Speaker"
	speaker_label.add_theme_color_override("font_color", Color(0.92, 0.78, 0.5))
	speaker_label.add_theme_font_size_override("font_size", 20)
	column.add_child(speaker_label)
	body_scroll = ScrollContainer.new()
	body_scroll.name = "LineScroll"
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(body_scroll)
	body_label = Label.new()
	body_label.name = "Line"
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_label.add_theme_font_size_override("font_size", 20)
	body_scroll.add_child(body_label)

	actions = VBoxContainer.new()
	actions.name = "Actions"
	actions.add_theme_constant_override("separation", 6)
	column.add_child(actions)
	for i in EncounterData.MAX_CHOICES:
		var button := _button(actions, "Choice%d" % (i + 1), "", press_choice.bind(i))
		choice_buttons.append(button)
	continue_button = _button(actions, "Continue", "Continue", press_continue)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	earlier_button = _button(row, "Earlier", "Earlier", toggle_earlier)
	earlier_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	step_away_button = _button(row, "StepAway", "Step away for now", press_step_away)
	step_away_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	earlier_panel = PanelContainer.new()
	earlier_panel.name = "EarlierPanel"
	earlier_panel.add_theme_stylebox_override("panel", style)
	earlier_panel.hide()
	add_child(earlier_panel)
	var earlier_column := VBoxContainer.new()
	earlier_panel.add_child(earlier_column)
	var heading := Label.new()
	heading.text = "Earlier in this conversation"
	heading.add_theme_color_override("font_color", SOFT_INK)
	earlier_column.add_child(heading)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	earlier_column.add_child(scroll)
	earlier_label = Label.new()
	earlier_label.name = "EarlierText"
	earlier_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	earlier_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	earlier_label.add_theme_color_override("font_color", INK)
	scroll.add_child(earlier_label)
	_button(earlier_column, "EarlierClose", "Back to the conversation", toggle_earlier)


func _button(parent: Control, node_name: String, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = label
	button.custom_minimum_size.y = 56
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _set_accessible(control: Control, description: String) -> void:
	if "accessibility_name" in control:
		control.set("accessibility_name", description)
