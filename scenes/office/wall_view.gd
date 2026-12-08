class_name WallView
extends Control
## One wall of the office, seen standing (Build 011): the left, rear or right wall of the
## same room the seated view faces. A fixed perspective, not a close-up: the wall, its
## floor and skirting, the corners where it meets its neighbours, and the fixtures that
## stand against it, each opening its ordinary close-up.
##
## The fixtures and any furniture under them are children placed in the scene
## (historian_office.tscn), so they can be rearranged around future artwork; which wall
## a fixture belongs to is OfficeRoom's logical placement, checked against the scene by
## the tests. The view adds the way around: a tab at each side edge turning a quarter
## left or right (to the next wall, or back to the chair), at the same place on screen
## in every view including the seated one (the left edge always turns left, so the
## opposite tab undoes a turn), and "Back to your chair" at the top right, as in the
## drawers view. Escape also returns to the chair.
##
## Like the drawers view it only presents and requests: `turn_requested` and
## `back_requested`; the office asks the session to turn and shows the result. While a
## close-up (or anything opened from it) is in front, nothing here takes input.

signal turn_requested(facing: StringName)
signal back_requested

## The side tabs' anchors (left, top, right, bottom), shared with the seated view's.
const LEFT_TAB := Rect2(0.008, 0.44, 0.114, 0.24)
const RIGHT_TAB := Rect2(0.878, 0.44, 0.114, 0.24)
const HEADER_HEIGHT := 64.0
const MARGIN := 12.0
## Where the floor meets the wall, and the corners, as fractions of the view.
const FLOOR_LINE := 0.9
const CORNER := 0.13
const WALL := Color(0.22, 0.27, 0.22)
const NEIGHBOUR := Color(0.17, 0.21, 0.17)
const RAIL := Color(0.3, 0.2, 0.12)
const FLOOR := Color(0.27, 0.2, 0.14)
const INK := Color(0.97, 0.91, 0.78)
const HINT := "Turn with the arrows at either side, or go back to your chair."

## Which wall this is (OfficeRoom.LEFT, REAR or RIGHT).
@export var facing: StringName = OfficeRoom.LEFT

var _title: Label
var _status: Label
var _back: Button
var _left: TurnButton
var _right: TurnButton


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var header := HBoxContainer.new()
	header.name = "Header"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 16)
	header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header.offset_left = MARGIN + 8
	header.offset_right = -MARGIN
	header.offset_top = MARGIN
	header.offset_bottom = MARGIN + HEADER_HEIGHT
	add_child(header)
	var titles := VBoxContainer.new()
	titles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 2)
	header.add_child(titles)
	_title = Label.new()
	_title.name = "Title"
	_title.add_theme_font_size_override("font_size", 28)
	_title.add_theme_color_override("font_color", INK)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.text = OfficeRoom.label_of(facing)
	titles.add_child(_title)
	_status = Label.new()
	_status.name = "Status"
	_status.add_theme_font_size_override("font_size", 19)
	_status.add_theme_color_override("font_color", INK.darkened(0.12))
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.text = HINT
	titles.add_child(_status)
	_back = Button.new()
	_back.name = "BackButton"
	_back.text = "Back to your chair"
	_back.custom_minimum_size = Vector2(240, 64)
	_back.pressed.connect(func() -> void: back_requested.emit())
	header.add_child(_back)
	_left = _tab("TurnLeft", TurnButton.Way.LEFT, LEFT_TAB)
	_right = _tab("TurnRight", TurnButton.Way.RIGHT, RIGHT_TAB)
	set_marks({})
	resized.connect(queue_redraw)
	hide()


func is_open() -> bool:
	return visible


## Marks each side tab with whether the facing it leads to holds something new
## ({facing: bool}; missing means nothing new).
func set_marks(new_at: Dictionary) -> void:
	var to_left := OfficeRoom.turn_left(facing)
	var to_right := OfficeRoom.turn_right(facing)
	_left.set_destination(to_left, new_at.get(to_left, false))
	_right.set_destination(to_right, new_at.get(to_right, false))


## While a close-up opened here (or anything opened from it) is in front, nothing here
## takes pointer or keyboard input.
func set_covered(covered: bool) -> void:
	focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED if covered else FOCUS_BEHAVIOR_INHERITED
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED if covered else MOUSE_BEHAVIOR_INHERITED


func is_covered() -> bool:
	return focus_behavior_recursive == FOCUS_BEHAVIOR_DISABLED


func back_button() -> Button:
	return _back


## The tab turning a quarter to the left (Way.LEFT) or right (Way.RIGHT).
func turn_button(way: TurnButton.Way) -> TurnButton:
	return _left if way == TurnButton.Way.LEFT else _right


## The control that leads to `to` from here: a side tab, or "Back to your chair".
func way_to(to: StringName) -> Control:
	if to == OfficeRoom.turn_left(facing):
		return _left
	if to == OfficeRoom.turn_right(facing):
		return _right
	return _back


func title_text() -> String:
	return _title.text


## The fixtures standing against this wall (the buttons the scene placed here).
func fixtures() -> Array[Button]:
	var found: Array[Button] = []
	for child in get_children():
		if child is Button and child != _left and child != _right:
			found.append(child)
	return found


func _tab(tab_name: String, way: TurnButton.Way, anchors: Rect2) -> TurnButton:
	var tab := TurnButton.new()
	tab.name = tab_name
	tab.way = way
	add_child(tab)
	tab.anchor_left = anchors.position.x
	tab.anchor_top = anchors.position.y
	tab.anchor_right = anchors.end.x
	tab.anchor_bottom = anchors.end.y
	tab.offset_left = 0
	tab.offset_top = 0
	tab.offset_right = 0
	tab.offset_bottom = 0
	tab.pressed.connect(func() -> void: turn_requested.emit(tab.destination))
	return tab


## The wall, its rail and skirting, the floor, and at each side the corner where the
## neighbouring wall begins (placeholder drawing).
func _draw() -> void:
	var w := size.x
	var h := size.y
	var floor_y := h * FLOOR_LINE
	draw_rect(Rect2(Vector2.ZERO, size), WALL)
	var inner_left := w * CORNER * 0.35
	var inner_right := w - inner_left
	# The neighbouring walls, receding at the corners.
	draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(inner_left, h * 0.05), Vector2(inner_left, floor_y),
		Vector2(0, h)]), NEIGHBOUR)
	draw_colored_polygon(PackedVector2Array([Vector2(w, 0), Vector2(inner_right, h * 0.05), Vector2(inner_right, floor_y),
		Vector2(w, h)]), NEIGHBOUR)
	draw_line(Vector2(inner_left, h * 0.05), Vector2(inner_left, floor_y), NEIGHBOUR.darkened(0.3), 3.0)
	draw_line(Vector2(inner_right, h * 0.05), Vector2(inner_right, floor_y), NEIGHBOUR.darkened(0.3), 3.0)
	# Picture rail, skirting and floor.
	draw_rect(Rect2(inner_left, h * 0.16, inner_right - inner_left, 5), RAIL)
	draw_colored_polygon(PackedVector2Array([Vector2(0, h), Vector2(inner_left, floor_y), Vector2(inner_right, floor_y),
		Vector2(w, h)]), FLOOR)
	draw_rect(Rect2(inner_left, floor_y - 10, inner_right - inner_left, 10), RAIL)


func _unhandled_key_input(event: InputEvent) -> void:
	if is_open() and not is_covered() and event.is_action_pressed("ui_cancel"):
		back_requested.emit()
		get_viewport().set_input_as_handled()
