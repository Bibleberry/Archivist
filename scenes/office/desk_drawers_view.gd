class_name DeskDrawersView
extends Control
## The professor's desk seen from the player's side (Build 010): a fixed perspective of
## its own, reached from the seated view by the desk's front edge. The whole desk is in
## view: its top, the two pedestals with their drawers in authored order (top first)
## and relative sizes, the knee space, and the pull-out drawer above it. Every drawer
## is a DrawerFront that can be pressed, tapped or chosen with the keyboard (arrows or
## Tab, then Enter/Space). "Back to your chair" or Escape returns to the seated view.
##
## The view only presents and requests: pressing a drawer emits `drawer_pressed`; the
## office asks the session whether it opens. A locked drawer is answered plainly
## (show_locked): a rattle and one line naming the drawer, nothing about why or what
## is inside. Layout is computed from DeskData (bank, order, size), never from IDs, on
## a stage scaled to fit any window: thin drawers stay at least 56 logical pixels tall,
## enough to press at phone-landscape size.

signal drawer_pressed(drawer_id: StringName)
signal closed

## The composition in stage units (scaled to fit). Provisional placeholder geometry.
const STAGE := Vector2(1050, 565)
const TOP_HEIGHT := 26.0
const OVERHANG := 16.0
const PEDESTAL_WIDTH := 330.0
const FRAME := 10.0
const GAP := 8.0
const THIN_HEIGHT := 60.0
const PLINTH := 10.0
const HEADER_HEIGHT := 78.0
const MARGIN := 12.0
const WALL := Color(0.55, 0.47, 0.36)
const FLOOR := Color(0.27, 0.2, 0.14)
const CARCASS := Color(0.33, 0.21, 0.12)
const DARK := Color(0.12, 0.08, 0.05)
const INK := Color(0.97, 0.91, 0.78)
const HINT := "Choose a drawer to open it."

var _desk: DeskData
var _fronts: Dictionary[StringName, DrawerFront] = {}
var _stage: Control
var _title: Label
var _status: Label
var _back: Button
var _scale := 1.0
var _origin := Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_stage = Control.new()
	_stage.name = "Stage"
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.draw.connect(_draw_desk)
	add_child(_stage)
	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 16)
	header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header.offset_left = MARGIN + 8
	header.offset_right = -MARGIN
	header.offset_top = MARGIN
	header.offset_bottom = MARGIN + 64
	add_child(header)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 2)
	header.add_child(titles)
	_title = Label.new()
	_title.name = "Title"
	_title.add_theme_font_size_override("font_size", 28)
	_title.add_theme_color_override("font_color", INK)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titles.add_child(_title)
	_status = Label.new()
	_status.name = "Status"
	_status.add_theme_font_size_override("font_size", 19)
	_status.add_theme_color_override("font_color", INK.darkened(0.12))
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titles.add_child(_status)
	_back = Button.new()
	_back.name = "BackButton"
	_back.text = "Back to your chair"
	_back.custom_minimum_size = Vector2(240, 64)
	_back.pressed.connect(close)
	header.add_child(_back)
	resized.connect(_layout)
	hide()


## Shows the whole desk. Every drawer starts untried; focus goes to the first drawer
## (or `focus_id`), shown only once the player navigates with the keyboard.
func show_desk(desk: DeskData, focus_id: StringName = &"") -> void:
	if _desk != desk:
		_build(desk)
	_title.text = desk.title
	_status.text = HINT
	for front: DrawerFront in _fronts.values():
		front.clear_tried()
	set_covered(false)
	show()
	_layout()
	focus_drawer(focus_id if _fronts.has(focus_id) else desk.drawers[0].id)


func is_open() -> bool:
	return visible


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


## While an open drawer (or anything opened from it) is in front, nothing here takes
## pointer or keyboard input.
func set_covered(covered: bool) -> void:
	focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED if covered else FOCUS_BEHAVIOR_INHERITED
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED if covered else MOUSE_BEHAVIOR_INHERITED


func is_covered() -> bool:
	return focus_behavior_recursive == FOCUS_BEHAVIOR_DISABLED


func drawer_button(drawer_id: StringName) -> DrawerFront:
	return _fronts.get(drawer_id) if visible else null


func back_button() -> Button:
	return _back


func status_text() -> String:
	return _status.text


func focus_drawer(drawer_id: StringName) -> void:
	var front: DrawerFront = _fronts.get(drawer_id)
	if front:
		front.grab_focus(true)


## The plain answer to trying a locked drawer.
func show_locked(drawer_id: StringName) -> void:
	var front: DrawerFront = _fronts.get(drawer_id)
	if front == null:
		return
	front.show_locked()
	front.grab_focus(true)
	_status.text = "%s: locked." % front.label_text


func _build(desk: DeskData) -> void:
	for front: DrawerFront in _fronts.values():
		front.queue_free()
	_fronts.clear()
	_desk = desk
	for drawer in desk.drawers:
		var front := DrawerFront.new()
		front.set_drawer(drawer)
		front.pressed.connect(func() -> void: drawer_pressed.emit(drawer.id))
		add_child(front)
		_fronts[drawer.id] = front
	# The header stays above the drawers for focus order and drawing.
	move_child(get_node("Header"), -1)


## Places every drawer front on the scaled stage and redraws the carcass.
func _layout() -> void:
	if _desk == null or size.x < 40.0 or size.y < 40.0:
		return
	var area := Rect2(MARGIN, HEADER_HEIGHT + MARGIN, size.x - MARGIN * 2.0, size.y - HEADER_HEIGHT - MARGIN * 2.0)
	_scale = minf(area.size.x / STAGE.x, area.size.y / STAGE.y)
	_origin = area.position + (area.size - STAGE * _scale) / 2.0
	for drawer in _desk.drawers:
		var front: DrawerFront = _fronts[drawer.id]
		var rect := _drawer_rect(drawer)
		front.position = _origin + rect.position * _scale
		front.size = rect.size * _scale
	queue_redraw()
	_stage.queue_redraw()


## A drawer's front in stage units: pedestal drawers stacked top to bottom with their
## relative heights; the centre drawer under the top, across the knee space.
func _drawer_rect(drawer: DeskData.Drawer) -> Rect2:
	var knee := _knee_rect()
	if drawer.bank == DeskData.BANK_CENTRE:
		return Rect2(knee.position.x + FRAME, TOP_HEIGHT + FRAME, knee.size.x - FRAME * 2.0, THIN_HEIGHT)
	var x := OVERHANG + FRAME if drawer.bank == DeskData.BANK_LEFT else STAGE.x - OVERHANG - PEDESTAL_WIDTH + FRAME
	var y := TOP_HEIGHT + FRAME
	for above in _desk.bank(drawer.bank):
		if above == drawer:
			break
		y += THIN_HEIGHT * DeskData.SIZE_HEIGHTS[above.size] + GAP
	return Rect2(x, y, PEDESTAL_WIDTH - FRAME * 2.0, THIN_HEIGHT * DeskData.SIZE_HEIGHTS[drawer.size])


## The opening between the pedestals, under the top (stage units).
func _knee_rect() -> Rect2:
	var left := OVERHANG + PEDESTAL_WIDTH
	return Rect2(left, TOP_HEIGHT, STAGE.x - OVERHANG * 2.0 - PEDESTAL_WIDTH * 2.0, STAGE.y - TOP_HEIGHT - PLINTH)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), WALL)
	var floor_top := _origin.y + (STAGE.y - PLINTH * 3.0) * _scale
	draw_rect(Rect2(0, floor_top, size.x, size.y - floor_top), FLOOR)


func _draw_desk() -> void:
	if _desk == null:
		return
	var s := _scale
	var o := _origin
	var stage_rect := func(r: Rect2) -> Rect2: return Rect2(o + r.position * s, r.size * s)
	# Pedestals.
	for x: float in [OVERHANG, STAGE.x - OVERHANG - PEDESTAL_WIDTH]:
		var pedestal: Rect2 = stage_rect.call(Rect2(x, TOP_HEIGHT, PEDESTAL_WIDTH, STAGE.y - TOP_HEIGHT - PLINTH))
		_stage.draw_rect(pedestal, CARCASS)
		_stage.draw_rect(pedestal, DARK, false, 2.0)
	# Knee space: a dark opening, with the centre drawer's rail across its top.
	var knee: Rect2 = stage_rect.call(_knee_rect())
	_stage.draw_rect(knee, DARK)
	var rail: Rect2 = stage_rect.call(Rect2(_knee_rect().position.x, TOP_HEIGHT, _knee_rect().size.x, THIN_HEIGHT + FRAME * 2.0))
	_stage.draw_rect(rail, CARCASS)
	_stage.draw_rect(rail, DARK, false, 2.0)
	# Plinth and top.
	_stage.draw_rect(stage_rect.call(Rect2(OVERHANG, STAGE.y - PLINTH, PEDESTAL_WIDTH, PLINTH)), DARK)
	_stage.draw_rect(stage_rect.call(Rect2(STAGE.x - OVERHANG - PEDESTAL_WIDTH, STAGE.y - PLINTH, PEDESTAL_WIDTH, PLINTH)), DARK)
	var top: Rect2 = stage_rect.call(Rect2(0, 0, STAGE.x, TOP_HEIGHT))
	_stage.draw_rect(top, CARCASS.lightened(0.12))
	_stage.draw_rect(Rect2(top.position.x, top.end.y - 4.0 * s, top.size.x, 4.0 * s), DARK)


func _unhandled_key_input(event: InputEvent) -> void:
	if is_open() and not is_covered() and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
