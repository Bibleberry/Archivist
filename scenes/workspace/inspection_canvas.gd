class_name InspectionCanvas
extends Control
## Shows one image (a face of an artifact, or a page's illustration) for close
## inspection: fitted whole at first, then enlarged and moved about.
##
## The frame is `zoom` (1 = the whole image fitted to the canvas; larger is closer)
## and `center` (the point of the image, normalized 0..1, at the middle of the
## canvas), so it means the same at any window size or orientation.
##
## Every way of looking closer works without hover or a precise drag:
## - tap or click: one step closer, keeping the point under the finger where it is
##   (at the closest zoom, a tap brings that point to the middle);
## - the inspection view's −, Fit and + buttons, and the + − 0 keys;
## - drag (mouse, or one finger through touch-to-mouse emulation) moves the image;
##   the arrow keys move it too, while the canvas has focus;
## - the mouse wheel zooms at the pointer; two fingers pinch to zoom (raw touch
##   events, counted per finger, so a pinch is never also a drag or a tap);
##   trackpad magnify and pan gestures work too.
##
## How close it may go depends on the image: at most MAX_SCREEN_PIXELS_PER_TEXEL
## screen pixels for each pixel of the artwork, so enlarging never just magnifies a
## blur; never less than MIN_MAX_ZOOM. The artwork is drawn with mipmaps, so it stays
## smooth when shown smaller than its own size.
##
## `frame_settled` is emitted when a gesture or command finishes (a release, a
## button, a key, a pause after wheel turns), never during a drag or pinch, so the
## owner can record the frame without saving on every movement. Only the wheel and
## trackpad gestures wait for a pause; before the image changes or the view closes
## the owner calls `flush_settle()`, so that pause never ends against another image.

signal frame_settled

const ZOOM_STEP := 1.6
const WHEEL_STEP := 1.15
const MAX_SCREEN_PIXELS_PER_TEXEL := 2.0
const MIN_MAX_ZOOM := 2.0
## Travel (canvas units) separating a tap from a drag; generous for fingers.
const TAP_TRAVEL := 14.0
## Fraction of the visible width or height moved by an arrow key.
const KEY_PAN := 0.12
## The pause after a wheel turn or trackpad gesture that settles its frame.
const SETTLE_SECONDS := 0.4
const BACKDROP := Color(0.11, 0.1, 0.09)
const PLACEHOLDER_INK := Color(0.75, 0.7, 0.62)

var texture: Texture2D
var zoom := 1.0
var center := Vector2(0.5, 0.5)

var _pressed := false
var _dragging := false
var _press_position := Vector2.ZERO
var _last_position := Vector2.ZERO
## Fingers down, by touch index: their latest positions (raw touch events).
var _touches: Dictionary[int, Vector2] = {}
var _pinching := false
## A pinch happened during this press: its release is neither a tap nor a drag.
var _pinched := false
var _settle_timer: Timer


func _ready() -> void:
	clip_contents = true
	focus_mode = FOCUS_ALL
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_CROSS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	accessibility_name = "The image. Tap to look closer; drag to move it."
	_settle_timer = Timer.new()
	_settle_timer.one_shot = true
	_settle_timer.wait_time = SETTLE_SECONDS
	_settle_timer.timeout.connect(_on_settle_timeout)
	add_child(_settle_timer)
	resized.connect(_on_resized)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


## Shows `image` (or a placeholder for null) framed as given. A pause still pending
## belongs to the image shown before, so it is dropped: flush it first to keep it.
func show_image(image: Texture2D, at_zoom := 1.0, at_center := Vector2(0.5, 0.5)) -> void:
	cancel_settle()
	texture = image
	zoom = at_zoom
	center = at_center
	_cancel_gestures()
	_clamp()
	queue_redraw()


func fit() -> void:
	zoom = 1.0
	center = Vector2(0.5, 0.5)
	_clamp()
	queue_redraw()
	frame_settled.emit()


func zoom_in() -> void:
	zoom_at(ZOOM_STEP, size / 2.0)
	frame_settled.emit()


func zoom_out() -> void:
	zoom_at(1.0 / ZOOM_STEP, size / 2.0)
	frame_settled.emit()


## Moves the view by a fraction of what is visible (positive: towards the right or
## the bottom of the image).
func pan_steps(direction: Vector2) -> void:
	if texture == null:
		return
	pan_by(-direction * size * KEY_PAN)
	frame_settled.emit()


## The closest zoom this image supports here, relative to the fitted view.
func max_zoom() -> float:
	if texture == null or size.x <= 0.0 or size.y <= 0.0:
		return 1.0
	if not is_inside_tree():
		# Leaving the tree (a pending frame settled as the office closes): no screen to
		# measure against, so the zoom already reached stands.
		return maxf(zoom, 1.0)
	var screen_per_canvas := (get_viewport().get_final_transform() * get_global_transform_with_canvas()).get_scale().x
	var fitted_screen_per_texel := fit_scale() * maxf(screen_per_canvas, 0.01)
	return clampf(MAX_SCREEN_PIXELS_PER_TEXEL / fitted_screen_per_texel, MIN_MAX_ZOOM, WorkspaceState.MAX_SAVED_ZOOM)


## A wheel turn or trackpad gesture has moved the image and not yet settled.
func is_settle_pending() -> bool:
	return _settle_timer != null and not _settle_timer.is_stopped()


## Settles a pending wheel or trackpad frame now, for the image still shown.
func flush_settle() -> void:
	if is_settle_pending():
		_settle_timer.stop()
		frame_settled.emit()


## Drops a pending wheel or trackpad frame without settling it.
func cancel_settle() -> void:
	if _settle_timer:
		_settle_timer.stop()


func can_zoom_in() -> bool:
	return texture != null and zoom < max_zoom() - 0.001


func can_zoom_out() -> bool:
	return zoom > 1.001


## Canvas units per pixel of the artwork with the whole image fitted.
func fit_scale() -> float:
	if texture == null or texture.get_width() == 0 or texture.get_height() == 0:
		return 1.0
	return minf(size.x / texture.get_width(), size.y / texture.get_height())


## Screen pixels drawn for each pixel of the artwork at the current zoom.
func screen_pixels_per_texel() -> float:
	var screen_per_canvas := (get_viewport().get_final_transform() * get_global_transform_with_canvas()).get_scale().x
	return fit_scale() * zoom * screen_per_canvas


## Where the image is drawn, in canvas coordinates.
func image_rect() -> Rect2:
	if texture == null:
		return Rect2()
	var shown := Vector2(texture.get_size()) * fit_scale() * zoom
	return Rect2(size / 2.0 - center * shown, shown)


## The canvas point where a normalized point of the image is drawn.
func canvas_point(image_point: Vector2) -> Vector2:
	var rect := image_rect()
	return rect.position + image_point * rect.size


## Zooms by `factor`, keeping the image point under `canvas_at` where it is.
func zoom_at(factor: float, canvas_at: Vector2) -> void:
	if texture == null:
		return
	var before := image_rect()
	if before.size.x <= 0.0 or before.size.y <= 0.0:
		return
	var image_point := (canvas_at - before.position) / before.size
	zoom = clampf(zoom * factor, 1.0, max_zoom())
	var shown := Vector2(texture.get_size()) * fit_scale() * zoom
	var origin := canvas_at - image_point * shown
	center = (size / 2.0 - origin) / shown
	_clamp()
	queue_redraw()


func pan_by(canvas_delta: Vector2) -> void:
	var rect := image_rect()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	center -= canvas_delta / rect.size
	_clamp()
	queue_redraw()


## One tap: a step closer around that point; at the closest zoom, centre on it.
func tap_at(canvas_at: Vector2) -> void:
	if texture == null:
		return
	if can_zoom_in():
		zoom_at(ZOOM_STEP, canvas_at)
	else:
		pan_by(size / 2.0 - canvas_at)
	frame_settled.emit()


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
		_settle_timer.start()
		accept_event()
	elif event is InputEventPanGesture:
		var pan := event as InputEventPanGesture
		pan_by(-pan.delta * 12.0)
		_settle_timer.start()
		accept_event()
	elif has_focus():
		var direction := Vector2.ZERO
		if event.is_action_pressed("ui_left", true):
			direction = Vector2.LEFT
		elif event.is_action_pressed("ui_right", true):
			direction = Vector2.RIGHT
		elif event.is_action_pressed("ui_up", true):
			direction = Vector2.UP
		elif event.is_action_pressed("ui_down", true):
			direction = Vector2.DOWN
		elif event.is_action_pressed("ui_accept"):
			zoom_in()
			accept_event()
			return
		if direction != Vector2.ZERO:
			pan_steps(direction)
			accept_event()


func _on_touch(touch: InputEventScreenTouch) -> void:
	if touch.pressed:
		_touches[touch.index] = touch.position
	else:
		_touches.erase(touch.index)
	if _touches.size() >= 2 and not _pinching:
		_pinching = true
		_pinched = true
		# The first finger's emulated mouse press is not a drag any more.
		_pressed = false
		_dragging = false
	elif _touches.size() < 2 and _pinching:
		_pinching = false
		frame_settled.emit()
	if _touches.is_empty():
		_pinched = false
	accept_event()


func _on_touch_drag(drag: InputEventScreenDrag) -> void:
	if not _touches.has(drag.index):
		_touches[drag.index] = drag.position
	if not _pinching or _touches.size() < 2:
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
				var steps := maxf(button.factor, 1.0) if button.factor > 0.0 else 1.0
				var factor := pow(WHEEL_STEP, steps)
				zoom_at(factor if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / factor, button.position)
				_settle_timer.start()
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
				mouse_default_cursor_shape = CURSOR_CROSS
				if was_dragging:
					frame_settled.emit()
				elif not _pinched:
					tap_at(button.position)
			accept_event()


func _on_mouse_motion(motion: InputEventMouseMotion) -> void:
	if not _pressed or _pinching:
		return
	if not (motion.button_mask & MOUSE_BUTTON_MASK_LEFT):
		# The release was lost (input was disabled, or the window lost focus).
		_pressed = false
		_dragging = false
		return
	if not _dragging and motion.position.distance_to(_press_position) >= TAP_TRAVEL:
		_dragging = true
		mouse_default_cursor_shape = CURSOR_DRAG
	if _dragging:
		pan_by(motion.position - _last_position)
	_last_position = motion.position
	accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_cancel_gestures()


func _cancel_gestures() -> void:
	_pressed = false
	_dragging = false
	_pinching = false
	_pinched = false
	_touches.clear()
	mouse_default_cursor_shape = CURSOR_CROSS


func _on_settle_timeout() -> void:
	frame_settled.emit()


func _on_resized() -> void:
	_clamp()
	queue_redraw()


## Keeps the zoom within what the image supports and the image over the canvas: an
## axis that fits is centred; one larger than the canvas never shows a gap.
func _clamp() -> void:
	if texture == null:
		zoom = 1.0
		center = Vector2(0.5, 0.5)
		return
	if size.x <= 0.0 or size.y <= 0.0:
		# Not laid out yet (a view restored at start-up): keep the frame as given until
		# the canvas has a size.
		return
	zoom = clampf(zoom, 1.0, max_zoom())
	var shown := Vector2(texture.get_size()) * fit_scale() * zoom
	for axis in 2:
		if shown[axis] <= size[axis] + 0.5:
			center[axis] = 0.5
		else:
			var half := size[axis] / 2.0 / shown[axis]
			center[axis] = clampf(center[axis], half, 1.0 - half)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKDROP)
	if texture:
		draw_texture_rect(texture, image_rect(), false)
	else:
		var font := get_theme_default_font()
		var text := "No picture of this yet"
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		draw_string(font, Vector2((size.x - width) / 2.0, size.y / 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, PLACEHOLDER_INK)
	if has_focus(true):
		draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(0.9, 0.9, 1.0, 0.85), false, 3.0)
