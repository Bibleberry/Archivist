class_name WorkingBoard
extends Control
## The working board (Build 012): the professor's desktop seen from above, from the
## chair. It is the desk itself, not an inventory: the books, letters and artifacts lying
## on the desk, where they lie, in the order they lie (the session's one desk record,
## also shown in perspective by the seated view). Here they are arranged (drag, or Move
## then a tap), opened (a reader or close inspection that comes back here) and put back
## in their homes ("Put away", which leaves the player here and the rest of the desk as
## it was). Nothing forces tidying, and the desk holds whatever the player lays on it.
##
## The desk area is the DeskWorkspace child placed in the scene, always laid out at
## exactly DeskProjection.REFERENCE_BOARD (the canvas is never smaller than the base
## size), centred, so a thing covers the same part of the desk at every window size and
## the seated view's projection of it is exact. This view adds a header above the desk,
## outside it: the title and a status line, **Notebook** and
## **Compare** (the research notebook, and the comparison of what lies on the desk, both
## returning here), and **Back
## to your chair** (also Escape, unless a placement is under way, which Escape cancels
## first). Like the walls it only presents and requests; the office decides what happens.
## While something opened from here is in front, nothing here takes input.

signal back_requested
signal notebook_requested
signal compare_requested

const HEADER_HEIGHT := 64.0
const MARGIN := 12.0
const BACKGROUND := Color(0.16, 0.12, 0.09)
const INK := Color(0.97, 0.91, 0.78)
const HINT := "Drag or Move to arrange. Press a thing to read it."

var workspace: DeskWorkspace
var _header: HBoxContainer
var _title: Label
var _status: Label
var _notebook: Button
var _compare: Button
var _back: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	workspace = get_node("Workspace") as DeskWorkspace
	var header := HBoxContainer.new()
	header.name = "Header"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 16)
	add_child(header)
	_header = header
	var titles := VBoxContainer.new()
	titles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 2)
	header.add_child(titles)
	_title = Label.new()
	_title.name = "Title"
	_title.text = OfficeRoom.label_of(OfficeRoom.BOARD)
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
	_notebook = _header_button(header, "NotebookButton", "Notebook", 180.0, "Open the research notebook")
	_notebook.pressed.connect(func() -> void: notebook_requested.emit())
	_compare = _header_button(header, "CompareButton", "Compare", 180.0, "Compare two sources side by side")
	_compare.pressed.connect(func() -> void: compare_requested.emit())
	_back = _header_button(header, "BackButton", "Back to your chair", 240.0)
	_back.pressed.connect(func() -> void: back_requested.emit())
	set_status("")
	resized.connect(_layout)
	_layout()
	hide()


func is_open() -> bool:
	return visible


## A short note in the header (what just happened, such as something put away), or
## the usual hint when `text` is empty.
func set_status(text: String) -> void:
	_status.text = HINT if text.is_empty() else text


func status_text() -> String:
	return _status.text


## While something opened from the board is in front, nothing here takes pointer or
## keyboard input.
func set_covered(covered: bool) -> void:
	focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED if covered else FOCUS_BEHAVIOR_INHERITED
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED if covered else MOUSE_BEHAVIOR_INHERITED
	workspace.set_interactive(not covered)


func is_covered() -> bool:
	return focus_behavior_recursive == FOCUS_BEHAVIOR_DISABLED


func back_button() -> Button:
	return _back


func notebook_button() -> Button:
	return _notebook


func compare_button() -> Button:
	return _compare


## The header's controls (everything on the board that is not the desk).
func header_buttons() -> Array[Button]:
	return [_notebook, _compare, _back]


func _header_button(parent: Control, node_name: String, text: String, width: float, accessible := "") -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(width, 64)
	if not accessible.is_empty():
		button.accessibility_name = accessible
	parent.add_child(button)
	return button


## The desk at its reference size, centred, with the header just above it; together they
## fill the base size exactly (header MARGIN + HEADER_HEIGHT + MARGIN, desk, MARGIN).
func _layout() -> void:
	var desk_size := DeskProjection.REFERENCE_BOARD
	var group := Vector2(desk_size.x + MARGIN * 2.0, desk_size.y + HEADER_HEIGHT + MARGIN * 4.0)
	var origin := ((size - group) / 2.0).max(Vector2.ZERO).floor()
	var desk := Rect2(origin + Vector2(MARGIN, HEADER_HEIGHT + MARGIN * 3.0), desk_size)
	_place(workspace, desk)
	_place(_header, Rect2(Vector2(desk.position.x + 8.0, origin.y + MARGIN), Vector2(desk.size.x - 8.0, HEADER_HEIGHT)))
	queue_redraw()


func _place(control: Control, rect: Rect2) -> void:
	control.set_anchors_preset(Control.PRESET_TOP_LEFT)
	control.offset_left = rect.position.x
	control.offset_top = rect.position.y
	control.offset_right = rect.end.x
	control.offset_bottom = rect.end.y


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)


func _unhandled_key_input(event: InputEvent) -> void:
	if is_open() and not is_covered() and not workspace.is_placing() and event.is_action_pressed("ui_cancel"):
		back_requested.emit()
		get_viewport().set_input_as_handled()
