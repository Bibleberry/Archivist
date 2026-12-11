class_name TownMapCanvas
extends Control
## The town plan, with pan, zoom and fit, and the player's marks over it (Build 020).
##
## One transform for everything: the artwork is fitted inside the control
## (zoom 1), magnified by `zoom` about `center` (the normalized plan point at the
## middle of the view). map_to_canvas() and canvas_to_map() are exact inverses and
## are recomputed on every resize, so markers and marks stay on their spot of the plan
## at any window size, zoom or pan.
##
## Spoiler rule: only *established* places get a marker. Each is a real Button child
## (focusable, with an accessible name) and only then. Places that are merely heard
## of, and every acceptance region, have no node, drawing, tooltip or accessible name
## here. Streets and landmarks are part of the artwork.
##
## Input (pointer, touch and keyboard do the same things):
## - tap/click the plan: `point_picked` there (the owner decides what a pick means);
## - drag (mouse or one finger): pan; wheel, two-finger pinch, trackpad magnify: zoom;
## - keyboard with focus: arrows move the crosshair, Shift+arrows pan, +/- zoom,
##   0 or Home fits, Enter or Space picks at the crosshair.

signal point_picked(map_point: Vector2)
signal place_pressed(place_id: StringName)
signal view_changed

const ZOOM_STEP := 1.5
const WHEEL_STEP := 1.15
const MAX_ZOOM := 6.0
const TAP_TRAVEL := 10.0
const CURSOR_STEP := 0.01
const KEY_PAN := 0.15
const MARKER_SIZE := Vector2(64, 64)

const PAPER := Color(0.93, 0.89, 0.78)
const INK := Color(0.25, 0.19, 0.12)
const STREET := Color(0.98, 0.96, 0.9)
const WATER := Color(0.55, 0.68, 0.74)
const PENCIL := Color(0.35, 0.35, 0.38)
const ESTABLISHED := Color(0.62, 0.12, 0.1)

var town: TownMap
var knowledge: TownKnowledge
var zoom := 1.0
var center := Vector2(0.5, 0.5)
## Keyboard crosshair, normalized; shown while the canvas has focus.
var cursor := Vector2(0.5, 0.5)
## A pending pick (the owner's current pencil point), normalized, or null.
var pending: Variant = null
var _texture: Texture2D
var _markers: Dictionary[StringName, Button] = {}
var _touches: Dictionary[int, Vector2] = {}
var _pressed := false
var _dragging := false
var _pinching := false
var _pinched := false
var _press_position := Vector2.ZERO
var _last_position := Vector2.ZERO
var _font: Font


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	accessibility_name = "Town plan. Arrow keys move the crosshair, Enter marks it, Shift with arrows pans, plus and minus zoom, 0 fits."
	_font = get_theme_default_font()
	resized.connect(_on_resized)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func show_town(map: TownMap, state: TownKnowledge) -> void:
	town = map
	if knowledge and knowledge.changed.is_connected(refresh):
		knowledge.changed.disconnect(refresh)
	knowledge = state
	knowledge.changed.connect(refresh)
	_texture = load(map.art.image) as Texture2D if not map.art.image.is_empty() else null
	refresh()


## Rebuilds the markers from the knowledge (established places only).
func refresh() -> void:
	if knowledge == null:
		return
	var wanted := knowledge.established_places()
	for place_id: StringName in _markers.keys():
		if not wanted.has(place_id):
			_markers[place_id].queue_free()
			_markers.erase(place_id)
	for place_id in wanted:
		if _markers.has(place_id):
			continue
		var place := town.place(place_id)
		var button := Button.new()
		button.name = "Marker_%s" % place_id
		button.custom_minimum_size = MARKER_SIZE
		button.size = MARKER_SIZE
		button.flat = true
		button.focus_mode = Control.FOCUS_ALL
		button.tooltip_text = place.name
		button.accessibility_name = "%s, on the plan" % place.name
		button.draw.connect(_draw_marker.bind(button, place_id))
		button.pressed.connect(func() -> void: place_pressed.emit(place_id))
		add_child(button)
		_markers[place_id] = button
	_layout()


func marker(place_id: StringName) -> Button:
	return _markers.get(place_id)


func marker_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(_markers.keys())
	return result


# --- Transform -----------------------------------------------------------------

func image_size() -> Vector2:
	return _texture.get_size() if _texture else (town.aspect() if town else Vector2(3, 2))


## The whole plan's rect in this control's coordinates at the current zoom and pan.
func image_rect() -> Rect2:
	var fitted := MapCanvas.fit_rect(size, image_size())
	var shown := fitted.size * zoom
	return Rect2(size / 2.0 - center * shown, shown)


func map_to_canvas(point: Vector2) -> Vector2:
	var rect := image_rect()
	return rect.position + point * rect.size


func canvas_to_map(at: Vector2) -> Vector2:
	var rect := image_rect()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return Vector2(-1, -1)
	return (at - rect.position) / rect.size


func fit() -> void:
	zoom = 1.0
	center = Vector2(0.5, 0.5)
	_changed()


func zoom_at(factor: float, canvas_at: Vector2) -> void:
	var anchor := canvas_to_map(canvas_at)
	zoom = clampf(zoom * factor, 1.0, MAX_ZOOM)
	# Keep the plan point under canvas_at where it was.
	var shown := MapCanvas.fit_rect(size, image_size()).size * zoom
	if shown.x > 0.0 and shown.y > 0.0:
		center = anchor - (canvas_at - size / 2.0) / shown
	_changed()


func zoom_in() -> void:
	zoom_at(ZOOM_STEP, size / 2.0)


func zoom_out() -> void:
	zoom_at(1.0 / ZOOM_STEP, size / 2.0)


func pan_by(canvas_delta: Vector2) -> void:
	var shown := image_rect().size
	if shown.x > 0.0 and shown.y > 0.0:
		center -= canvas_delta / shown
	_changed()


## Centres the view on a plan point (e.g. a marker reached by keyboard).
func look_at_point(point: Vector2) -> void:
	center = point
	_changed()


func _clamp() -> void:
	# At zoom 1 the plan is centred; closer in, the view may not leave the plan.
	var half := Vector2(0.5, 0.5) / zoom
	var fitted := MapCanvas.fit_rect(size, image_size())
	if fitted.size.x > 0.0:
		# Extra room where the control is wider/taller than the fitted plan.
		var slack := (size - fitted.size * zoom) / (2.0 * fitted.size * zoom)
		half += slack.max(Vector2.ZERO)
	center = Vector2(clampf(center.x, minf(half.x, 0.5), maxf(1.0 - half.x, 0.5)),
		clampf(center.y, minf(half.y, 0.5), maxf(1.0 - half.y, 0.5)))


func _changed() -> void:
	_clamp()
	_layout()
	view_changed.emit()


func _layout() -> void:
	for place_id: StringName in _markers:
		var button := _markers[place_id]
		var at := map_to_canvas(town.place(place_id).position)
		button.position = at - MARKER_SIZE / 2.0
		button.visible = Rect2(Vector2.ZERO, size).grow(MARKER_SIZE.x).has_point(at)
		button.queue_redraw()
	queue_redraw()


func _on_resized() -> void:
	_clamp()
	_layout()


# --- Input ---------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_on_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_on_touch_drag(event as InputEventScreenDrag)
	elif event is InputEventMouseButton:
		_on_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_on_mouse_motion(event as InputEventMouseMotion)
	elif event is InputEventMagnifyGesture:
		var magnify := event as InputEventMagnifyGesture
		zoom_at(magnify.factor, magnify.position)
		accept_event()
	elif event is InputEventPanGesture:
		pan_by(-(event as InputEventPanGesture).delta * 12.0)
		accept_event()
	elif event is InputEventKey and event.is_pressed():
		_on_key(event as InputEventKey)


func _on_key(key: InputEventKey) -> void:
	var direction := Vector2.ZERO
	match key.keycode:
		KEY_LEFT: direction = Vector2.LEFT
		KEY_RIGHT: direction = Vector2.RIGHT
		KEY_UP: direction = Vector2.UP
		KEY_DOWN: direction = Vector2.DOWN
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD:
			zoom_at(ZOOM_STEP, map_to_canvas(cursor))
		KEY_MINUS, KEY_KP_SUBTRACT:
			zoom_at(1.0 / ZOOM_STEP, map_to_canvas(cursor))
		KEY_0, KEY_KP_0, KEY_HOME:
			fit()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			point_picked.emit(cursor)
		_:
			return
	if direction != Vector2.ZERO:
		if key.shift_pressed:
			pan_by(-direction * size * KEY_PAN)
		else:
			cursor = (cursor + direction * CURSOR_STEP / zoom).clamp(Vector2.ZERO, Vector2.ONE)
			# Keep the crosshair in view.
			var at := map_to_canvas(cursor)
			if not Rect2(Vector2.ZERO, size).grow(-24).has_point(at):
				look_at_point(cursor)
			queue_redraw()
	accept_event()


func _on_touch(touch: InputEventScreenTouch) -> void:
	if touch.pressed:
		_touches[touch.index] = touch.position
	else:
		_touches.erase(touch.index)
	if _touches.size() >= 2 and not _pinching:
		_pinching = true
		_pinched = true
		_pressed = false
		_dragging = false
	elif _touches.size() < 2 and _pinching:
		_pinching = false
	if _touches.is_empty():
		_pinched = false
	accept_event()


func _on_touch_drag(drag: InputEventScreenDrag) -> void:
	if not _touches.has(drag.index) or not _pinching or _touches.size() < 2:
		_touches[drag.index] = drag.position
		return
	var fingers := _touches.keys()
	var other: int = fingers[0] if fingers[0] != drag.index else fingers[1]
	var before := _touches[drag.index].distance_to(_touches[other])
	_touches[drag.index] = drag.position
	var after := drag.position.distance_to(_touches[other])
	if before > 1.0 and after > 1.0:
		zoom_at(after / before, (drag.position + _touches[other]) / 2.0)
	accept_event()


func _on_mouse_button(button: InputEventMouseButton) -> void:
	match button.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if button.pressed:
				var factor := pow(WHEEL_STEP, maxf(button.factor, 1.0))
				zoom_at(factor if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / factor, button.position)
			accept_event()
		MOUSE_BUTTON_LEFT:
			if button.pressed:
				grab_focus(true)
				if _pinching:
					return
				_pressed = true
				_dragging = false
				_press_position = button.position
				_last_position = button.position
			elif _pressed:
				var was_dragging := _dragging
				_pressed = false
				_dragging = false
				mouse_default_cursor_shape = Control.CURSOR_CROSS
				if not was_dragging and not _pinched:
					var point := canvas_to_map(button.position)
					if point.x >= 0.0 and point.x <= 1.0 and point.y >= 0.0 and point.y <= 1.0:
						cursor = point
						point_picked.emit(point)
						queue_redraw()
			accept_event()


func _on_mouse_motion(motion: InputEventMouseMotion) -> void:
	if not _pressed or _pinching:
		return
	if not (motion.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_pressed = false
		_dragging = false
		return
	if not _dragging and motion.position.distance_to(_press_position) >= TAP_TRAVEL:
		_dragging = true
		mouse_default_cursor_shape = Control.CURSOR_DRAG
	if _dragging:
		pan_by(motion.position - _last_position)
	_last_position = motion.position
	accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_pressed = false
		_dragging = false
		_pinching = false
		_pinched = false
		_touches.clear()


# --- Drawing -------------------------------------------------------------------

func _draw() -> void:
	if town == null:
		return
	var rect := image_rect()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.18, 0.16, 0.13))
	if _texture:
		draw_texture_rect(_texture, rect, false)
	else:
		_draw_procedural(rect)
	draw_rect(rect, INK, false, 3.0)
	# Player's pencil marks: never validated knowledge.
	for mark in knowledge.marks:
		var at := map_to_canvas(mark["point"])
		draw_line(at + Vector2(-9, -9), at + Vector2(9, 9), PENCIL, 2.5)
		draw_line(at + Vector2(-9, 9), at + Vector2(9, -9), PENCIL, 2.5)
		if not String(mark["note"]).is_empty():
			draw_string(_font, at + Vector2(12, -6), mark["note"], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, PENCIL)
	if pending != null:
		var at := map_to_canvas(pending)
		draw_circle(at, 14, Color(PENCIL, 0.18))
		draw_arc(at, 14, 0, TAU, 32, PENCIL, 2.0)
		draw_circle(at, 3, PENCIL)
	if has_focus():
		var at := map_to_canvas(cursor)
		var tone := Color(0.1, 0.3, 0.55)
		draw_line(at + Vector2(-18, 0), at + Vector2(-5, 0), tone, 2.0)
		draw_line(at + Vector2(5, 0), at + Vector2(18, 0), tone, 2.0)
		draw_line(at + Vector2(0, -18), at + Vector2(0, -5), tone, 2.0)
		draw_line(at + Vector2(0, 5), at + Vector2(0, 18), tone, 2.0)


func _to(rect: Rect2, point: Vector2) -> Vector2:
	return rect.position + point * rect.size


func _draw_procedural(rect: Rect2) -> void:
	draw_rect(rect, PAPER)
	var unit := rect.size.y
	var art := town.art
	for feature in art.water:
		_polyline(rect, feature.points, WATER, maxf(feature.width * unit, 2.0))
	for feature in art.streets:
		_polyline(rect, feature.points, INK, maxf(feature.width * unit, 2.0) + 3.0)
		_polyline(rect, feature.points, STREET, maxf(feature.width * unit, 2.0))
	for feature in art.fences:
		var points := feature.points
		for index in points.size() - 1:
			var a := _to(rect, points[index])
			var b := _to(rect, points[index + 1])
			draw_dashed_line(a, b, INK, 2.0, 8.0)
	for feature in art.bridges:
		var at := _to(rect, feature.points[0])
		var half := maxf(unit * 0.012, 5.0)
		draw_rect(Rect2(at - Vector2(half, half * 1.6), Vector2(half * 2, half * 3.2)), INK, false, 2.0)
	for feature in art.landmarks:
		_landmark(rect, feature)
	# Labels last, so streets never cover them.
	var label_size := clampi(int(unit * 0.026), 11, 26)
	for group: Array[TownArt.Feature] in [art.water, art.streets, art.fences]:
		for feature in group:
			if feature.label.is_empty():
				continue
			var mid := feature.points.size() / 2
			var a := _to(rect, feature.points[mid - 1 if mid > 0 else 0])
			var b := _to(rect, feature.points[mid])
			var at := (a + b) / 2.0
			var angle := (b - a).angle()
			if angle > PI / 2.0 or angle < -PI / 2.0:
				angle += PI
			draw_set_transform(at, angle)
			var width := _font.get_string_size(feature.label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
			draw_string(_font, Vector2(-width / 2.0, -6), feature.label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, INK)
			draw_set_transform(Vector2.ZERO)


func _polyline(rect: Rect2, points: PackedVector2Array, color: Color, width: float) -> void:
	var mapped := PackedVector2Array()
	for point in points:
		mapped.append(_to(rect, point))
	draw_polyline(mapped, color, width, true)


func _landmark(rect: Rect2, feature: TownArt.Feature) -> void:
	var at := _to(rect, feature.points[0])
	var s := maxf(rect.size.y * 0.018, 6.0)
	match feature.shape:
		&"chapel":
			draw_rect(Rect2(at - Vector2(s, s * 0.6), Vector2(s * 2, s * 1.4)), INK)
			draw_line(at + Vector2(0, -s * 0.6), at + Vector2(0, -s * 1.8), INK, 2.0)
			draw_line(at + Vector2(-s * 0.4, -s * 1.4), at + Vector2(s * 0.4, -s * 1.4), INK, 2.0)
		&"round":
			draw_arc(at, s, 0, TAU, 24, INK, 2.0)
		&"house":
			draw_colored_polygon(PackedVector2Array([at + Vector2(-s, 0), at + Vector2(0, -s), at + Vector2(s, 0),
				at + Vector2(s, s), at + Vector2(-s, s)]), INK)
		_:
			draw_rect(Rect2(at - Vector2(s, s * 0.7), Vector2(s * 2, s * 1.4)), INK)
	var label_size := clampi(int(rect.size.y * 0.024), 11, 24)
	draw_string(_font, at + Vector2(s + 4, s * 0.3), feature.label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, INK)


func _draw_marker(button: Button, place_id: StringName) -> void:
	var middle := button.size / 2.0
	var place := town.place(place_id)
	var colour := ESTABLISHED
	if knowledge.location == place_id:
		colour = Color(0.12, 0.35, 0.2)
	button.draw_circle(middle + Vector2(0, -6), 12, colour)
	button.draw_colored_polygon(PackedVector2Array([middle + Vector2(-9, -1), middle + Vector2(9, -1), middle + Vector2(0, 16)]), colour)
	button.draw_circle(middle + Vector2(0, -6), 4.5, PAPER)
	if button.has_focus():
		button.draw_rect(Rect2(Vector2.ZERO, button.size), Color(0.1, 0.3, 0.55), false, 2.0)
	# The established place's name, written beside it in ink.
	var label_size := 17
	var width := _font.get_string_size(place.name, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
	var at := Vector2(middle.x - width / 2.0, 0)
	button.draw_rect(Rect2(at + Vector2(-3, -label_size), Vector2(width + 6, label_size + 5)), Color(PAPER, 0.85))
	button.draw_string(_font, at, place.name, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, colour)
