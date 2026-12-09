class_name DeskSurface
extends Control
## The desk as the seated view shows it (Build 012): the actual things lying on it, in
## perspective, where and in the order they lie (DeskProjection). It is a picture of the
## one desk record, not a second desk: the office hands it the session's arrangement
## after every change, and nothing here can move, open or put anything away.
##
## The whole surface is one clear work zone. Pressing it (anywhere, or on one of the
## things lying there, with a mouse, a finger, or Enter when focused) asks to work at the
## desk: the office then opens the working board, with the thing pressed in focus there.
## A drag does nothing more than a press. Placeholder drawing only.

signal work_requested(resource_id: StringName)

const WOOD := Color(0.36, 0.23, 0.14)
const WOOD_FAR := Color(0.3, 0.19, 0.11)
const EDGE := Color(0.25, 0.15, 0.08)
const SHADOW := Color(0, 0, 0, 0.3)
const FELT := Color(0.2, 0.26, 0.22)
const FELT_EDGE := Color(0.1, 0.13, 0.11)
const PAPER_FOLD := Color(0.78, 0.7, 0.56)
const BADGE := Color(1, 0.86, 0.4)
const BADGE_INK := Color(0.2, 0.1, 0.02)
const HINT_INK := Color(0.95, 0.86, 0.68, 0.75)
const FOCUS := Color(0.9, 0.9, 1.0, 0.85)


## What one thing on the desk looks like, from its desk object: kind (`book`, `letter` or
## `artifact`), the cover's colours or the thumbnail, its title, whether it is new, and
## where it lies (its normalized position, its size on the board and the part of it to
## draw, such as a book's cover without its buttons).
class Item:
	extends RefCounted
	var resource_id: StringName
	var kind: StringName = &"book"
	var title := ""
	var cloth := Color.WHITE
	var edge := Color.BLACK
	var ink := Color.BLACK
	var texture: Texture2D
	var new := false
	var position := Vector2(0.5, 0.5)
	var object_size := Vector2(200, 270)
	var footprint := Rect2(0, 0, 200, 200)


var _items: Array[Item] = []
var _pressed := false


func _ready() -> void:
	focus_mode = FOCUS_ALL
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	resized.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	_update_name()


## The desk's arrangement, back to front (the session's order).
func show_desk(items: Array[Item]) -> void:
	_items = items.duplicate()
	_update_name()
	queue_redraw()


## What is shown, back to front.
func item_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for item in _items:
		ids.append(item.resource_id)
	return ids


## Where a thing is drawn, in this control's coordinates (its cover, sheet or tray as a
## quadrilateral: far left, far right, near right, near left); empty if it is not shown.
func outline_of(resource_id: StringName) -> PackedVector2Array:
	for item in _items:
		if item.resource_id == resource_id:
			return DeskProjection.project_rect(_footprint(item), size)
	return PackedVector2Array()


## The thing drawn on top at a point (local coordinates), or &"" for the bare desk.
func item_at(point: Vector2) -> StringName:
	for i in range(_items.size() - 1, -1, -1):
		if Geometry2D.is_point_in_polygon(point, outline_of(_items[i].resource_id)):
			return _items[i].resource_id
	return &""


func _gui_input(event: InputEvent) -> void:
	# Touch reaches this control through the default touch-to-mouse emulation only, so
	# one touch is never handled twice.
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed = true
		elif _pressed:
			_pressed = false
			work_requested.emit(item_at(event.position))
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		work_requested.emit(&"")
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_pressed = false


func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return
	var top := DeskProjection.desktop(size)
	draw_colored_polygon(top, WOOD)
	# A darker band towards the far edge, and the edge itself, for depth.
	var far_band := DeskProjection.project_rect(Rect2(0, 0, 1, 0.08), size)
	draw_colored_polygon(far_band, WOOD_FAR)
	draw_polyline(PackedVector2Array([top[3], top[0], top[1], top[2]]), EDGE, 4.0)
	for item in _items:
		_draw_item(item)
	var font := get_theme_default_font()
	if _items.is_empty():
		draw_string(font, Vector2(0, size.y * 0.55), "Your desk is clear. Press it to work at it.",
			HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, HINT_INK)
	if has_focus(true):
		var ring := top.duplicate()
		ring.append(top[0])
		draw_polyline(ring, FOCUS, 4.0)


func _draw_item(item: Item) -> void:
	var rect := _footprint(item)
	var quad := DeskProjection.project_rect(rect, size)
	var depth := rect.get_center().y
	var shift := Vector2(3, 4) * DeskProjection.scale_at(depth)
	var shadow := PackedVector2Array()
	for point in quad:
		shadow.append(point + shift)
	draw_colored_polygon(shadow, SHADOW)
	match item.kind:
		&"artifact":
			draw_colored_polygon(quad, FELT)
			_outline(quad, FELT_EDGE, 2.0)
			if item.texture:
				_draw_picture(item, rect)
		&"letter":
			draw_colored_polygon(quad, item.cloth)
			_outline(quad, item.edge, 1.5)
			var fold := DeskProjection.project_rect(Rect2(rect.position + Vector2(0.03, 0.36) * rect.size,
				Vector2(0.94, 0.01) * rect.size), size)
			draw_colored_polygon(fold, PAPER_FOLD)
		_:
			draw_colored_polygon(quad, item.cloth)
			var spine := DeskProjection.project_rect(Rect2(rect.position, Vector2(rect.size.x * 0.07, rect.size.y)), size)
			draw_colored_polygon(spine, item.edge)
			_outline(quad, item.edge, 2.0)
	_draw_title(item, quad, depth)
	if item.new:
		_draw_badge(quad, depth)


## The thumbnail, fitted inside the tray with its aspect kept, in perspective.
func _draw_picture(item: Item, rect: Rect2) -> void:
	var inner := Rect2(rect.position + rect.size * Vector2(0.06, 0.06), rect.size * Vector2(0.88, 0.7))
	var picture := Vector2(item.texture.get_width(), item.texture.get_height())
	if picture.x <= 0 or picture.y <= 0:
		return
	# Fit in reference pixels, where the board's proportions are true.
	var box := inner.size * DeskProjection.REFERENCE_BOARD
	var fit := minf(box.x / picture.x, box.y / picture.y)
	var shown := picture * fit / DeskProjection.REFERENCE_BOARD
	var placed := Rect2(inner.position + (inner.size - shown) / 2.0, shown)
	var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	draw_colored_polygon(DeskProjection.project_rect(placed, size), Color.WHITE, uvs, item.texture)


func _draw_title(item: Item, quad: PackedVector2Array, depth: float) -> void:
	var font := get_theme_default_font()
	var width := (quad[2].x - quad[3].x) * 0.84
	var font_size := int(clampf(15.0 * DeskProjection.scale_at(depth) * size.x / 840.0, 11.0, 18.0))
	if width < 30.0:
		return
	var text := item.title
	var lines := 1 if item.kind == &"artifact" else 3
	var middle := (quad[0] + quad[1] + quad[2] + quad[3]) / 4.0
	var height := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, lines).y
	var at := Vector2(middle.x - width / 2.0, middle.y - height / 2.0 + font.get_ascent(font_size))
	if item.kind == &"artifact":
		at.y = lerpf(quad[0].y, quad[3].y, 0.88) + font.get_ascent(font_size) / 2.0
	draw_multiline_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, lines, item.ink)


func _draw_badge(quad: PackedVector2Array, depth: float) -> void:
	var font := get_theme_default_font()
	var font_size := int(roundf(12.0 * DeskProjection.scale_at(depth)))
	var text_size := font.get_string_size("New", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var box := Rect2(quad[1] + Vector2(-text_size.x - 10, 2), text_size + Vector2(8, 2))
	draw_rect(box, BADGE)
	draw_string(font, box.position + Vector2(4, font.get_ascent(font_size) + 1), "New", HORIZONTAL_ALIGNMENT_LEFT, -1,
		font_size, BADGE_INK)


func _outline(quad: PackedVector2Array, colour: Color, width: float) -> void:
	var ring := quad.duplicate()
	ring.append(quad[0])
	draw_polyline(ring, colour, width)


func _footprint(item: Item) -> Rect2:
	return DeskProjection.board_part(item.position, item.object_size, item.footprint)


func _update_name() -> void:
	match _items.size():
		0:
			accessibility_name = "Work at your desk (it is clear)"
		1:
			accessibility_name = "Work at your desk: one thing is lying on it"
		_:
			accessibility_name = "Work at your desk: %d things are lying on it" % _items.size()
	tooltip_text = "Work at your desk"
