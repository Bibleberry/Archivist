class_name ExamCanvas
extends Control
## Close examination of one face, on a presentation surround. Learned from the game's
## InspectionCanvas (scenes/workspace/inspection_canvas.gd) and kept compatible with
## its rules: the frame is `zoom` (1 = the whole face fitted) and `center` (the point of
## the face, normalized, at the middle), so it means the same at any size; zoom stops
## at MAX_SCREEN_PIXELS_PER_TEXEL so enlarging never just magnifies a blur; every way
## of looking closer works without hover or a precise drag (tap, drag, wheel, pinch,
## buttons, keys).
##
## Added for the laboratory:
## - layers: the surround (treatment, never over the object), the object's shadow and
##   image (drawn with no material unless a comparison is switched on), the magnifier,
##   and an overlay for the scale bar, text regions and the focus ring;
## - quarter turns (authored orientation plus the viewer's own turns);
## - Fit remembers the frame it left, and Restore returns to it;
## - a magnifier showing real texels, moved by pointer hover, or by pressing and
##   dragging (touch and mouse alike);
## - raking light from an authored relief map, and an over-zoom/texel diagnostic to
##   compare genuine resolution with interpolation;
## - focus on a transcription region (zoom and pan to fit it, outlined briefly).
##
## The image may first be a thumbnail: frames are computed on the face's real pixel
## size (`full_size`), so swapping in the full texture moves nothing.

signal frame_settled
## Any change of frame, as it happens (buttons and reveal checks follow it).
signal frame_changed

const ZOOM_STEP := 1.6
const WHEEL_STEP := 1.15
const MAX_SCREEN_PIXELS_PER_TEXEL := 2.0
## With over-zoom allowed (a diagnostic), how far past real resolution it may go.
const OVERZOOM_SCREEN_PIXELS_PER_TEXEL := 10.0
const MIN_MAX_ZOOM := 2.0
const ABSOLUTE_MAX_ZOOM := 64.0
const TAP_TRAVEL := 14.0
const KEY_PAN := 0.12
const SETTLE_SECONDS := 0.4
const MARGIN := 28.0
const LOUPE_RADIUS := 110.0
## The magnifier shows this many screen pixels per texel (real detail, not mipmaps).
const LOUPE_PIXELS_PER_TEXEL := 2.5
const HIGHLIGHT_SECONDS := 2.5

var texture: Texture2D
var relief: Texture2D
var full_size := Vector2(1, 1)
var alpha := false
## Quarter turns clockwise: authored orientation plus the viewer's turns.
var quarter := 0
var zoom := 1.0
var center := Vector2(0.5, 0.5)
var treatment: ExamTreatment = ExamTreatment.presets()[0]

var raking := false
var light_angle := 2.4
var wash := false
var show_texels := false
var allow_overzoom := false
var loupe_on := false
## Where the magnifier is, in canvas coordinates.
var loupe_at := Vector2(-1, -1)
var show_scale := true
var mm_per_pixel := 0.0
## Regions (texture-normalized) outlined when `show_regions` is on.
var regions: Array[Rect2] = []
var show_regions := false
var highlight := Rect2()
var _highlight_until := 0.0

var _saved_frame := {}
var _pressed := false
var _dragging := false
var _moving_loupe := false
var _press_position := Vector2.ZERO
var _last_position := Vector2.ZERO
var _touches: Dictionary[int, Vector2] = {}
var _pinching := false
var _pinched := false
var _settle_timer: Timer

var _surround: ColorRect
var _image_layer: Control
var _loupe: Control
var _overlay: Control
var _evidence_material: ShaderMaterial
var _loupe_material: ShaderMaterial


func _ready() -> void:
	clip_contents = true
	focus_mode = FOCUS_ALL
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_CROSS
	accessibility_name = "The object. Tap to look closer; drag to move it."
	_settle_timer = Timer.new()
	_settle_timer.one_shot = true
	_settle_timer.wait_time = SETTLE_SECONDS
	_settle_timer.timeout.connect(func() -> void: frame_settled.emit())
	add_child(_settle_timer)

	_surround = ColorRect.new()
	_surround.name = "Surround"
	_surround.mouse_filter = MOUSE_FILTER_IGNORE
	_surround.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/surround.gdshader")
	_surround.material = sm
	add_child(_surround)

	_image_layer = Control.new()
	_image_layer.name = "Image"
	_image_layer.mouse_filter = MOUSE_FILTER_IGNORE
	_image_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_image_layer.draw.connect(_draw_image)
	add_child(_image_layer)
	_evidence_material = ShaderMaterial.new()
	_evidence_material.shader = preload("res://shaders/evidence.gdshader")

	_loupe = Control.new()
	_loupe.name = "Loupe"
	_loupe.mouse_filter = MOUSE_FILTER_IGNORE
	_loupe.draw.connect(_draw_loupe)
	_loupe_material = ShaderMaterial.new()
	_loupe_material.shader = preload("res://shaders/loupe.gdshader")
	_loupe.material = _loupe_material
	_loupe.hide()
	add_child(_loupe)

	_overlay = Control.new()
	_overlay.name = "Overlay"
	_overlay.mouse_filter = MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

	resized.connect(_on_resized)
	focus_entered.connect(_overlay.queue_redraw)
	focus_exited.connect(_overlay.queue_redraw)
	set_treatment(treatment)


func _process(_delta: float) -> void:
	if _highlight_until > 0.0 and Time.get_ticks_msec() / 1000.0 > _highlight_until:
		_highlight_until = 0.0
		highlight = Rect2()
		_overlay.queue_redraw()


# --- Showing ----------------------------------------------------------------------

## Shows a face: `image` (perhaps a thumbnail for now) of real size `pixel_size`, turned
## `quarter_turns` clockwise, framed as given. A pending pause is dropped (it belongs to
## the face shown before): flush it first to keep it.
func show_face(image: Texture2D, pixel_size: Vector2, quarter_turns := 0, at_zoom := 1.0,
		at_center := Vector2(0.5, 0.5), relief_map: Texture2D = null, has_alpha := false) -> void:
	cancel_settle()
	texture = image
	full_size = pixel_size if pixel_size.x > 0 and pixel_size.y > 0 else (Vector2(image.get_size()) if image else Vector2.ONE)
	quarter = posmod(quarter_turns, 4)
	zoom = at_zoom
	center = at_center
	relief = relief_map
	alpha = has_alpha
	_saved_frame = {}
	highlight = Rect2()
	if relief == null:
		raking = false
	_cancel_gestures()
	_clamp()
	_update_material()
	_redraw()


## Replaces the texture (thumbnail -> full) without moving the frame.
func swap_texture(image: Texture2D) -> void:
	texture = image
	_update_material()
	_redraw()


func set_relief(map: Texture2D) -> void:
	relief = map
	if relief == null:
		raking = false
	_update_material()
	_redraw()


func set_treatment(t: ExamTreatment) -> void:
	treatment = t
	if _surround == null:
		return
	var m := _surround.material as ShaderMaterial
	m.set_shader_parameter("top_color", t.top)
	m.set_shader_parameter("bottom_color", t.bottom)
	m.set_shader_parameter("style", t.style)
	m.set_shader_parameter("vignette", t.vignette)
	m.set_shader_parameter("lamp", t.lamp)
	_redraw()


func set_raking(on: bool, angle := light_angle) -> void:
	raking = on and relief != null
	light_angle = angle
	_update_material()
	_redraw()
	frame_changed.emit()


func set_wash(on: bool) -> void:
	wash = on
	_update_material()
	_redraw()


func set_show_texels(on: bool) -> void:
	show_texels = on
	_image_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if on else CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_redraw()


func set_allow_overzoom(on: bool) -> void:
	allow_overzoom = on
	_clamp()
	_redraw()
	frame_settled.emit()


func set_loupe(on: bool) -> void:
	loupe_on = on and texture != null
	if loupe_on and not Rect2(Vector2.ZERO, size).has_point(loupe_at):
		loupe_at = size / 2.0
	_loupe.visible = loupe_on
	_place_loupe()


## The material is attached only while a comparison needs it, so ordinarily the
## evidence is drawn exactly as authored.
func _update_material() -> void:
	if _image_layer == null:
		return
	var needed := (raking and relief != null) or wash
	_image_layer.material = _evidence_material if needed else null
	if needed:
		_evidence_material.set_shader_parameter("relief", relief)
		_evidence_material.set_shader_parameter("relief_strength", 1.0 if raking and relief != null else 0.0)
		if relief:
			_evidence_material.set_shader_parameter("relief_texel", Vector2(1.5 / relief.get_width(), 1.5 / relief.get_height()))
		# The light's angle is given in the turned view; the relief is sampled unturned.
		_evidence_material.set_shader_parameter("light_angle", light_angle - quarter * PI / 2.0)
		_evidence_material.set_shader_parameter("wash", 0.85 if wash else 0.0)


func evidence_material_active() -> bool:
	return _image_layer.material != null


# --- Frame ------------------------------------------------------------------------

## The face's size as it stands (turned).
func view_size() -> Vector2:
	return Vector2(full_size.y, full_size.x) if quarter % 2 == 1 else full_size


func fit_scale() -> float:
	var vs := view_size()
	var avail := size - Vector2(MARGIN, MARGIN) * 2.0
	if vs.x <= 0 or vs.y <= 0 or avail.x <= 0 or avail.y <= 0:
		return 1.0
	return minf(avail.x / vs.x, avail.y / vs.y)


func _screen_per_canvas() -> float:
	if not is_inside_tree():
		return 1.0
	return maxf((get_viewport().get_final_transform() * get_global_transform_with_canvas()).get_scale().x, 0.01)


func screen_pixels_per_texel() -> float:
	return fit_scale() * zoom * _screen_per_canvas()


func max_zoom() -> float:
	if texture == null or size.x <= 0.0 or size.y <= 0.0:
		return 1.0
	var limit := OVERZOOM_SCREEN_PIXELS_PER_TEXEL if allow_overzoom else MAX_SCREEN_PIXELS_PER_TEXEL
	var fitted := fit_scale() * _screen_per_canvas()
	return clampf(limit / fitted, MIN_MAX_ZOOM, ABSOLUTE_MAX_ZOOM)


func image_rect() -> Rect2:
	var shown := view_size() * fit_scale() * zoom
	return Rect2(size / 2.0 - center * shown, shown)


func can_zoom_in() -> bool:
	return texture != null and zoom < max_zoom() - 0.001


func can_zoom_out() -> bool:
	return zoom > 1.001


func can_restore() -> bool:
	return not _saved_frame.is_empty()


func zoom_at(factor: float, canvas_at: Vector2) -> void:
	if texture == null:
		return
	var before := image_rect()
	if before.size.x <= 0.0 or before.size.y <= 0.0:
		return
	var image_point := (canvas_at - before.position) / before.size
	zoom = clampf(zoom * factor, 1.0, max_zoom())
	var shown := view_size() * fit_scale() * zoom
	var origin := canvas_at - image_point * shown
	center = (size / 2.0 - origin) / shown
	_clamp()
	_redraw()


func pan_by(canvas_delta: Vector2) -> void:
	var rect := image_rect()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	center -= canvas_delta / rect.size
	_clamp()
	_redraw()


func zoom_in() -> void:
	zoom_at(ZOOM_STEP, size / 2.0)
	frame_settled.emit()


func zoom_out() -> void:
	zoom_at(1.0 / ZOOM_STEP, size / 2.0)
	frame_settled.emit()


func pan_steps(direction: Vector2) -> void:
	if texture == null:
		return
	pan_by(-direction * size * KEY_PAN)
	frame_settled.emit()


## Shows the whole face; the frame it leaves can be restored.
func fit() -> void:
	if zoom > 1.001:
		_saved_frame = {"zoom": zoom, "center": center}
	zoom = 1.0
	center = Vector2(0.5, 0.5)
	_clamp()
	_redraw()
	frame_settled.emit()


## Returns to the frame left by the last Fit (or by a region focus).
func restore() -> void:
	if _saved_frame.is_empty():
		return
	zoom = _saved_frame.zoom
	center = _saved_frame.center
	_saved_frame = {}
	_clamp()
	_redraw()
	frame_settled.emit()


## Turns the view a quarter clockwise (or back), keeping the same point in the middle.
func turn(steps := 1) -> void:
	var tex_center := view_to_texture(center)
	quarter = posmod(quarter + steps, 4)
	center = texture_to_view(tex_center)
	_clamp()
	_update_material()
	_redraw()
	frame_settled.emit()


## Zooms and pans so a texture-normalized region fills the view (with room around it),
## outlines it for a moment, and keeps the frame it left for Restore.
func focus_region(region: Rect2) -> void:
	if texture == null:
		return
	_saved_frame = {"zoom": zoom, "center": center}
	var v := texture_rect_to_view(region)
	var vs := view_size() * fit_scale()
	var wanted := minf(size.x * 0.8 / maxf(v.size.x * vs.x, 1.0), size.y * 0.6 / maxf(v.size.y * vs.y, 1.0))
	zoom = clampf(wanted, 1.0, max_zoom())
	center = v.get_center()
	_clamp()
	highlight = region
	_highlight_until = Time.get_ticks_msec() / 1000.0 + HIGHLIGHT_SECONDS
	_redraw()
	frame_settled.emit()


func tap_at(canvas_at: Vector2) -> void:
	if texture == null:
		return
	if can_zoom_in():
		zoom_at(ZOOM_STEP, canvas_at)
	else:
		pan_by(size / 2.0 - canvas_at)
	frame_settled.emit()


# --- Coordinates -------------------------------------------------------------------

func texture_to_view(p: Vector2) -> Vector2:
	match quarter:
		1: return Vector2(1.0 - p.y, p.x)
		2: return Vector2(1.0 - p.x, 1.0 - p.y)
		3: return Vector2(p.y, 1.0 - p.x)
	return p


func view_to_texture(v: Vector2) -> Vector2:
	match quarter:
		1: return Vector2(v.y, 1.0 - v.x)
		2: return Vector2(1.0 - v.x, 1.0 - v.y)
		3: return Vector2(1.0 - v.y, v.x)
	return v


func texture_rect_to_view(r: Rect2) -> Rect2:
	var a := texture_to_view(r.position)
	var b := texture_to_view(r.end)
	return Rect2(a.min(b), (a - b).abs())


## A texture-normalized region drawn on the canvas.
func region_on_canvas(r: Rect2) -> Rect2:
	var v := texture_rect_to_view(r)
	var rect := image_rect()
	return Rect2(rect.position + v.position * rect.size, v.size * rect.size)


## The part of the face visible now (texture-normalized).
func visible_region() -> Rect2:
	var rect := image_rect()
	if rect.size.x <= 0 or rect.size.y <= 0:
		return Rect2()
	var seen := rect.intersection(Rect2(Vector2.ZERO, size))
	var v := Rect2((seen.position - rect.position) / rect.size, seen.size / rect.size)
	var a := view_to_texture(v.position)
	var b := view_to_texture(v.end)
	return Rect2(a.min(b), (a - b).abs())


## The canvas point over a texture-normalized point, or null outside the face.
func texture_point_at(canvas_at: Vector2) -> Variant:
	var rect := image_rect()
	if not rect.has_point(canvas_at):
		return null
	return view_to_texture((canvas_at - rect.position) / rect.size)


# --- Input ------------------------------------------------------------------------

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
			if loupe_on:
				loupe_at = (loupe_at + direction * 40.0).clamp(Vector2.ZERO, size)
				_place_loupe()
			else:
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
		_pressed = false
		_dragging = false
		_moving_loupe = false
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
				# With the magnifier on, pressing puts it under the finger and a drag
				# carries it: the same on a touch screen as with a mouse.
				_moving_loupe = loupe_on
				if _moving_loupe:
					loupe_at = button.position
					_place_loupe()
			elif _pressed:
				var was_dragging := _dragging
				_pressed = false
				_dragging = false
				mouse_default_cursor_shape = CURSOR_CROSS
				if _moving_loupe:
					_moving_loupe = false
				elif was_dragging:
					frame_settled.emit()
				elif not _pinched:
					tap_at(button.position)
			accept_event()


func _on_mouse_motion(motion: InputEventMouseMotion) -> void:
	if loupe_on and (not _pressed or _moving_loupe) and not _pinching:
		loupe_at = motion.position
		_place_loupe()
		if not _pressed:
			return
	if not _pressed or _pinching:
		return
	if not (motion.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_pressed = false
		_dragging = false
		_moving_loupe = false
		return
	if _moving_loupe:
		accept_event()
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
	_moving_loupe = false
	_pinching = false
	_pinched = false
	_touches.clear()
	mouse_default_cursor_shape = CURSOR_CROSS


func is_settle_pending() -> bool:
	return _settle_timer != null and not _settle_timer.is_stopped()


func flush_settle() -> void:
	if is_settle_pending():
		_settle_timer.stop()
		frame_settled.emit()


func cancel_settle() -> void:
	if _settle_timer:
		_settle_timer.stop()


func _on_resized() -> void:
	_clamp()
	if _surround:
		(_surround.material as ShaderMaterial).set_shader_parameter("pixel_size", size)
	if loupe_on:
		loupe_at = loupe_at.clamp(Vector2.ZERO, size)
	_redraw()


func _clamp() -> void:
	if texture == null:
		zoom = 1.0
		center = Vector2(0.5, 0.5)
		return
	if size.x <= 0.0 or size.y <= 0.0:
		return
	zoom = clampf(zoom, 1.0, max_zoom())
	var shown := view_size() * fit_scale() * zoom
	for axis in 2:
		if shown[axis] <= size[axis] - 2.0 * MARGIN + 0.5:
			center[axis] = 0.5
		else:
			# Let the edge come in as far as the margin, so the object's edge can be seen
			# against its surround.
			var half := (size[axis] / 2.0 - MARGIN) / shown[axis]
			center[axis] = clampf(center[axis], half, 1.0 - half)


# --- Drawing ----------------------------------------------------------------------

func _redraw() -> void:
	if _image_layer == null:
		return
	_image_layer.queue_redraw()
	_overlay.queue_redraw()
	_place_loupe()
	frame_changed.emit()


func _draw_image() -> void:
	var rect := image_rect()
	if texture == null:
		var font := get_theme_default_font()
		var text := "Nothing to show"
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		_image_layer.draw_string(font, Vector2((size.x - w) / 2.0, size.y / 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, treatment.overlay)
		return
	var t := treatment
	var angle := quarter * PI / 2.0
	var unturned := Vector2(rect.size.y, rect.size.x) if quarter % 2 == 1 else rect.size
	var local := Rect2(-unturned / 2.0, unturned)
	# The shadow: the object's own silhouette (alpha) or its rectangle, offset and
	# softened by stacking, in the treatment's colour. Never over the object.
	if t.shadow.a > 0.0:
		var steps := 6
		for i in steps:
			var spread := t.shadow_blur * float(i) / steps
			var c := Color(t.shadow.r, t.shadow.g, t.shadow.b, t.shadow.a / steps)
			var off := t.shadow_offset * (zoom ** 0.25)
			_image_layer.draw_set_transform(rect.get_center() + off, angle, Vector2.ONE)
			if alpha:
				_image_layer.draw_texture_rect(texture, local.grow(spread), false, c)
			else:
				_image_layer.draw_rect(local.grow(spread), c)
	_image_layer.draw_set_transform(rect.get_center(), angle, Vector2.ONE)
	_image_layer.draw_texture_rect(texture, local, false)
	if t.keyline.a > 0.0 and not alpha:
		_image_layer.draw_rect(local, t.keyline, false, 1.0)
	_image_layer.draw_set_transform_matrix(Transform2D.IDENTITY)


func _place_loupe() -> void:
	if _loupe == null:
		return
	_loupe.visible = loupe_on and texture != null
	if not _loupe.visible:
		return
	var r := LOUPE_RADIUS
	_loupe.position = loupe_at - Vector2(r, r)
	_loupe.size = Vector2(r, r) * 2.0
	var rect := image_rect()
	# Texels across the loupe: its diameter at LOUPE_PIXELS_PER_TEXEL, or the current
	# view's own scale if that is already closer.
	var spc := _screen_per_canvas()
	var px_per_texel := maxf(LOUPE_PIXELS_PER_TEXEL, screen_pixels_per_texel() * 1.5)
	var span_texels := (2.0 * r * spc) / px_per_texel
	var vs := view_size()
	var span := Vector2(span_texels / vs.x, span_texels / vs.y)
	var at := (loupe_at - rect.position) / rect.size
	_loupe_material.set_shader_parameter("src", Rect2(at - span / 2.0, span))
	_loupe_material.set_shader_parameter("image", texture)
	_loupe_material.set_shader_parameter("quarter", quarter)
	_loupe_material.set_shader_parameter("rim", treatment.overlay)
	_loupe_material.set_shader_parameter("beyond", treatment.bottom)
	_loupe.queue_redraw()


func _draw_loupe() -> void:
	if texture:
		_loupe.draw_texture_rect(texture, Rect2(Vector2.ZERO, _loupe.size), false)


func _draw_overlay() -> void:
	var t := treatment
	if texture and (show_regions or highlight != Rect2()):
		if show_regions:
			for r in regions:
				_overlay.draw_rect(region_on_canvas(r), Color(t.accent, 0.8), false, 2.0)
		if highlight != Rect2():
			_overlay.draw_rect(region_on_canvas(highlight).grow(4), Color(t.accent, 0.95), false, 3.0)
	if texture and show_scale and mm_per_pixel > 0.0:
		_draw_scale_bar()
	if has_focus(true):
		_overlay.draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(t.accent, 0.9), false, 3.0)


## A scale bar in millimetres, of a round length that is 60–160 canvas units long.
func _draw_scale_bar() -> void:
	var canvas_per_mm := fit_scale() * zoom / mm_per_pixel
	if canvas_per_mm <= 0.0:
		return
	var length_mm := 1.0
	for candidate: float in [0.5, 1.0, 2.0, 5.0, 10.0, 20.0, 50.0, 100.0, 200.0]:
		length_mm = candidate
		if candidate * canvas_per_mm >= 60.0:
			break
	var w := length_mm * canvas_per_mm
	var origin := Vector2(16, size.y - 22)
	var c := treatment.overlay
	_overlay.draw_line(origin, origin + Vector2(w, 0), c, 3.0)
	_overlay.draw_line(origin + Vector2(0, -6), origin + Vector2(0, 6), c, 2.0)
	_overlay.draw_line(origin + Vector2(w, -6), origin + Vector2(w, 6), c, 2.0)
	var label := (_num(length_mm) + " mm") if length_mm < 10.0 else (_num(length_mm / 10.0) + " cm")
	_overlay.draw_string(get_theme_default_font(), origin + Vector2(w + 8, 6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, c)


static func _num(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else String.num(v, 1)
