class_name DeskObject
extends Control
## A movable object resting on a desk surface (its parent Control).
##
## Tap/click (press and release without travelling) emits `activated`; pressing and
## travelling past DRAG_THRESHOLD drags the object instead, so moving never opens it.
## `move_requested` begins the tap/select/place alternative, handled by DeskWorkspace.
##
## Touch input reaches this control only through Godot's default touch-to-mouse
## emulation (input_devices/pointing/emulate_mouse_from_touch). Raw touch events are
## ignored so one touch is never handled twice, and emulation follows only the first
## finger, so a second finger cannot start a competing drag.
##
## Placement is stored as a normalized position within the parent's free travel
## area, so the object stays fully on the desk, in the same relative place, after
## any resize.

signal activated
signal move_requested
signal moved
## The pile button on the top of a pile (Build 014): list what is in the pile.
signal pile_requested

## Travel (in canvas units) separating a tap from a drag; generous for fingers.
const DRAG_THRESHOLD := 14.0

## Stable content ID of what this object represents (for example a book ID).
@export var content_id: StringName
## 0..1 on each axis across the parent's free travel area (parent size minus own size).
@export var normalized_position := Vector2(0.5, 0.5)

var _pressed := false
var _dragging := false
var _press_global := Vector2.ZERO
var _grab_offset := Vector2.ZERO
var _highlighted := false
var _pile_button: Button
var _pile_level := 0
var _pile_height := 1


func _ready() -> void:
	focus_mode = FOCUS_ALL
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	resized.connect(apply_normalized_position)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	var parent := get_parent() as Control
	if parent:
		parent.resized.connect(apply_normalized_position)
	apply_normalized_position()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var button := event as InputEventMouseButton
		if button.pressed:
			_pressed = true
			_dragging = false
			_press_global = button.global_position
			_grab_offset = button.position
		elif _pressed:
			var was_dragging := _dragging
			cancel_press()
			if was_dragging:
				moved.emit()
			else:
				activated.emit()
		accept_event()
	elif event is InputEventMouseMotion and _pressed:
		var motion := event as InputEventMouseMotion
		if not (motion.button_mask & MOUSE_BUTTON_MASK_LEFT):
			# The release was lost (input was disabled or the window lost focus mid-press).
			cancel_press()
			return
		if not _dragging and motion.global_position.distance_to(_press_global) >= DRAG_THRESHOLD:
			_dragging = true
			mouse_default_cursor_shape = CURSOR_DRAG
			move_to_front()
		if _dragging:
			_set_clamped_position(position + motion.position - _grab_offset)
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		activated.emit()
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		cancel_press()


func _draw() -> void:
	if _highlighted or has_focus(true):
		var outline := Rect2(Vector2(-6, -6), size + Vector2(12, 12))
		var colour := Color(1.0, 0.85, 0.35) if _highlighted else Color(0.9, 0.9, 1.0, 0.85)
		draw_rect(outline, colour, false, 4.0)


## The part of the object that lies on the desk (in its own coordinates), as the seated
## view draws it: the whole object unless a subclass says otherwise (a book's cover
## without the buttons beneath it).
func footprint() -> Rect2:
	return Rect2(Vector2.ZERO, size)


## Where it lies in a pile (Build 014): `level` from the pile's base (0), in a pile of
## `height` (1: it lies on its own). Only the top of a pile offers its own buttons (Move,
## Put away) and the pile's list ("Pile: n"); what lies beneath shows its edges and can
## still be pressed or dragged out where it shows.
func set_pile_state(level: int, height: int) -> void:
	_pile_level = maxi(level, 0)
	_pile_height = maxi(height, 1)
	var top := _pile_level == _pile_height - 1
	var actions := get_node_or_null("Actions") as Control
	if actions:
		actions.visible = top
	if _pile_height > 1 and top and _pile_button == null:
		_pile_button = Button.new()
		_pile_button.name = "PileButton"
		_pile_button.add_theme_font_size_override("font_size", 17)
		_pile_button.custom_minimum_size = Vector2(84, 44)
		_pile_button.pressed.connect(pile_requested.emit)
		add_child(_pile_button)
		_pile_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		_pile_button.position = Vector2(18, 6)
	if _pile_button:
		_pile_button.visible = _pile_height > 1 and top
		_pile_button.text = "Pile: %d" % _pile_height
		_pile_button.accessibility_name = "A pile of %d: list what is in it" % _pile_height
	queue_redraw()


func pile_button() -> Button:
	return _pile_button if _pile_button and _pile_button.visible else null


func pile_level() -> int:
	return _pile_level


func pile_height() -> int:
	return _pile_height


## Marks the object as selected for placement (tap/select/place mode).
func set_highlighted(highlighted: bool) -> void:
	_highlighted = highlighted
	queue_redraw()


## Centres the object on a point in its parent's coordinates, kept fully on the desk.
## Like a drag, placing puts it on top of anything already there. `announce` false
## places it without emitting `moved` (a whole pile is being placed; the workspace says so).
func place_centered_at(parent_point: Vector2, announce := true) -> void:
	move_to_front()
	_set_clamped_position(parent_point - size / 2.0)
	if announce:
		moved.emit()


func apply_normalized_position() -> void:
	var travel := _travel()
	position = Vector2(travel.x * normalized_position.x, travel.y * normalized_position.y)


func _set_clamped_position(target: Vector2) -> void:
	var travel := _travel()
	position = target.clamp(Vector2.ZERO, travel)
	normalized_position = Vector2(
		position.x / travel.x if travel.x > 0.0 else 0.5,
		position.y / travel.y if travel.y > 0.0 else 0.5)


func _travel() -> Vector2:
	var parent := get_parent() as Control
	if parent == null:
		return Vector2.ZERO
	return (parent.size - size).max(Vector2.ZERO)


## Abandons any press or drag in progress without activating the object.
func cancel_press() -> void:
	_pressed = false
	_dragging = false
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
