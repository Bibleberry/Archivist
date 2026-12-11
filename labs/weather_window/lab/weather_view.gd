class_name WeatherView
extends Control
## One fixed perspective — the interior study with its window, or the courtyard
## outside — showing the weather of a shared WeatherDirector under the hour a host
## supplies. Content is laid out in a 1280 × 800 design space and fitted (contained)
## to whatever size the view is given, so it survives resize and narrow landscape.
##
## Layers, back to front (all ignore input; only hotspots take it):
##   interior: room → window clip (the mask; clips the courtyard, far rain, mist and the
##             drops on the glass) → frame and mullions → light spill and lamp → hotspots
##   exterior: courtyard → clouds → tree → mist → rain and ripples → hotspots
## The room and the painted courtyard are never made translucent, blurred or tinted by
## an effect; effects are drawn over or behind them, inside their own regions.

signal hotspot_pressed(id: String)

const DESIGN := WeatherProfile.DESIGN_SIZE
const MOTION_FULL := &"full"
const MOTION_REDUCED := &"reduced"
const MOTION_OFF := &"off"
const MOTIONS: Array[StringName] = [MOTION_FULL, MOTION_REDUCED, MOTION_OFF]

## The courtyard region seen through the interior window, in courtyard coordinates.
const WINDOW_VIEW_SCALE := 1.55

const WALL := Color(0.72, 0.64, 0.52)
const WALL_LOW := Color(0.55, 0.45, 0.34)
const FLOOR := Color(0.42, 0.31, 0.22)
const WOOD := Color(0.38, 0.25, 0.15)
const FRAME := Color(0.3, 0.2, 0.12)
const PAPER := Color(0.93, 0.9, 0.82)

var profile: WeatherProfile
var director: WeatherDirector
var phase: StringName = AmbientPhase.DAY
var motion: StringName = MOTION_FULL
var use_plates := false
## Primitives drawn by the last frame of each effect layer, for tests and diagnostics.
var stats: Dictionary = {}

var _time := 0.0
var _look: Dictionary = {}
var _stage: Control
var _layers: Array[Control] = []
var _animated: Array[Control] = []
var _window_clip: Control
var _hotspots: Dictionary = {}
var _far_rain: RainField
var _near_rain: RainField
var _glass_rain: RainField
var _drops := PackedVector3Array()


class Layer extends Control:
	var paint: Callable

	func _init(fn: Callable, layer_name: String) -> void:
		paint = fn
		name = layer_name
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = WeatherProfile.DESIGN_SIZE

	func _draw() -> void:
		paint.call(self)


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_fit)


func setup(p_profile: WeatherProfile, p_director: WeatherDirector) -> void:
	profile = p_profile
	director = p_director
	var s := profile.seed_value
	_far_rain = RainField.new(profile.rain_density, s)
	_near_rain = RainField.new(maxi(1, profile.rain_density / 2), s + 1)
	_glass_rain = RainField.new(maxi(1, profile.rain_density / 3), s + 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = s + 3
	_drops.clear()
	for i in 70:
		_drops.append(Vector3(rng.randf(), rng.randf(), rng.randf_range(1.5, 4.5)))
	_look = director.current_look()
	_build()
	_fit()


func _build() -> void:
	if _stage != null:
		_stage.queue_free()
	_layers.clear()
	_animated.clear()
	_hotspots.clear()
	_stage = Control.new()
	_stage.name = "Stage"
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.size = DESIGN
	add_child(_stage)
	if profile.kind == &"interior":
		_add(Layer.new(_draw_room, "Room"), false)
		_window_clip = Layer.new(_draw_mask, "WindowClip")
		_window_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		_stage.add_child(_window_clip)
		_layers.append(_window_clip)
		var outside := Layer.new(_draw_outside_window, "Outside")
		_window_clip.add_child(outside)
		_layers.append(outside)
		_animated.append(outside)
		var glass := Layer.new(_draw_glass, "Glass")
		_window_clip.add_child(glass)
		_layers.append(glass)
		_animated.append(glass)
		_add(Layer.new(_draw_frame, "Frame"), false)
		_add(Layer.new(_draw_spill, "Light"), false)
	else:
		_window_clip = null
		_add(Layer.new(_draw_court, "Court"), true)
		_add(Layer.new(_draw_court_weather, "Weather"), true)
	for h: Dictionary in profile.hotspots:
		var b := Button.new()
		b.name = "Hotspot_" + str(h.id)
		b.text = str(h.label)
		b.tooltip_text = str(h.label)
		b.position = (h.rect as Rect2).position
		b.size = (h.rect as Rect2).size
		b.focus_mode = Control.FOCUS_ALL
		b.add_theme_stylebox_override("normal", _hotspot_style(0.0))
		b.add_theme_stylebox_override("hover", _hotspot_style(0.25))
		b.add_theme_stylebox_override("pressed", _hotspot_style(0.35))
		b.add_theme_stylebox_override("focus", _hotspot_style(0.35))
		b.add_theme_color_override("font_color", Color(1, 0.97, 0.9))
		b.add_theme_font_size_override("font_size", 20)
		var hid := str(h.id)
		b.pressed.connect(func() -> void: hotspot_pressed.emit(hid))
		_stage.add_child(b)
		_hotspots[hid] = b


func _hotspot_style(extra: float) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.08, 0.06, 0.05, 0.5 + extra)
	st.border_color = Color(1, 0.92, 0.75, 0.7 + extra)
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	return st


func _add(layer: Control, animated: bool) -> void:
	_stage.add_child(layer)
	_layers.append(layer)
	if animated:
		_animated.append(layer)


func _fit() -> void:
	if _stage == null:
		return
	var s := minf(size.x / DESIGN.x, size.y / DESIGN.y)
	if s <= 0.0:
		s = 0.01
	_stage.scale = Vector2(s, s)
	_stage.position = ((size - DESIGN * s) * 0.5).floor()


func set_phase(p: StringName) -> bool:
	if not AmbientPhase.is_phase(p):
		return false
	phase = p
	_redraw_all()
	return true


func set_motion(m: StringName) -> bool:
	if not MOTIONS.has(m):
		return false
	motion = m
	if m != MOTION_FULL:
		_time = 0.0
	_redraw_all()
	return true


func set_use_plates(on: bool) -> void:
	use_plates = on
	_redraw_all()


func hotspot(id: String) -> Button:
	return _hotspots.get(id)


func hotspot_ids() -> PackedStringArray:
	return PackedStringArray(_hotspots.keys())


func layers() -> Array[Control]:
	return _layers


func window_clip() -> Control:
	return _window_clip


func stage() -> Control:
	return _stage


## Where a design-space rect is, in this view's own coordinates.
func design_to_local(r: Rect2) -> Rect2:
	return Rect2(_stage.position + r.position * _stage.scale, r.size * _stage.scale)


func time() -> float:
	return _time


func look() -> Dictionary:
	return _look


func _process(delta: float) -> void:
	if director == null:
		return
	var new_look := director.current_look()
	var changed := new_look != _look
	_look = new_look
	var moving := motion == MOTION_FULL and float(_look[&"motion"]) > 0.001 and _has_moving_effects()
	if moving:
		_time += delta * float(_look[&"motion"])
	if changed:
		_redraw_all()
	elif moving:
		for l in _animated:
			l.queue_redraw()


func _has_moving_effects() -> bool:
	return float(_look[&"rain"]) > 0.0 or float(_look[&"cloud"]) >= 0.15 or float(_look[&"mist"]) > 0.02 \
		or float(_look[&"wind"]) > 0.0 or float(_look[&"wet"]) > 0.05


func _redraw_all() -> void:
	for l in _layers:
		l.queue_redraw()


## Advances decorative time by hand (tests, screenshots).
func step_time(seconds: float) -> void:
	if motion == MOTION_FULL:
		_time += seconds * float(_look.get(&"motion", 1.0))
	_redraw_all()


func _palette() -> Dictionary:
	return AmbientPhase.palette(phase)


func _plate() -> Texture2D:
	if not use_plates or director == null:
		return null
	return profile.plate_for(director.state.condition)


func _effects_on() -> bool:
	return motion != MOTION_OFF


func _reduced() -> bool:
	return motion == MOTION_REDUCED


# --- Exterior ---------------------------------------------------------------------

func _draw_court(ci: CanvasItem) -> void:
	var pal := _palette()
	var plate := _plate()
	CourtPainter.draw_court(ci, pal, _look, plate)
	stats[&"plate"] = plate != null
	var clouds := 0
	if _effects_on() and not (plate != null and profile.plate_suppresses.has(&"clouds")):
		clouds = CourtPainter.draw_clouds(ci, pal, _look, _time, profile.scale_of(&"clouds"))
	stats[&"clouds"] = clouds
	# The tree is painted; only its movement is an effect. A plate that paints it wins.
	if not (plate != null and profile.plate_suppresses.has(&"foliage")):
		CourtPainter.draw_tree(ci, pal, _look, _time, profile.scale_of(&"foliage") if _effects_on() and not _reduced() else 0.0)


func _draw_court_weather(ci: CanvasItem) -> void:
	var pal := _palette()
	var counts := {&"mist_bands": 0, &"rain_segments": 0, &"ripples": 0}
	if _effects_on():
		counts[&"mist_bands"] = CourtPainter.draw_mist(ci, pal, _look, _time, profile.scale_of(&"mist"))
		counts[&"rain_segments"] = CourtPainter.draw_rain(ci, _far_rain, _near_rain, Rect2(Vector2.ZERO, DESIGN), pal, _look,
			_time, profile.scale_of(&"rain"), _reduced())
		if not _reduced():
			counts[&"ripples"] = CourtPainter.draw_ripples(ci, pal, _look, _time)
	stats.merge(counts, true)


# --- Interior ---------------------------------------------------------------------

func _room_light() -> Color:
	var pal := _palette()
	return pal[&"ambient"]


func _draw_room(ci: CanvasItem) -> void:
	var light := _room_light()
	var lit := func(c: Color) -> Color: return CourtPainter.lit(c, light)
	CourtPainter.vgradient(ci, Rect2(0, 0, DESIGN.x, 620), lit.call(WALL), lit.call(WALL_LOW))
	ci.draw_rect(Rect2(0, 600, DESIGN.x, 20), lit.call(WOOD))
	ci.draw_rect(Rect2(0, 620, DESIGN.x, DESIGN.y - 620), lit.call(FLOOR))
	for i in 7:
		ci.draw_line(Vector2(0, 640 + i * i * 4 + i * 6), Vector2(DESIGN.x, 640 + i * i * 4 + i * 6), lit.call(FLOOR.darkened(0.2)), 1.0)
	# Shelf of books.
	ci.draw_rect(Rect2(40, 150, 200, 330), lit.call(WOOD.darkened(0.2)))
	for shelf in 3:
		var y := 170.0 + shelf * 100.0
		for b in 8:
			var hue := Color.from_hsv(0.05 + 0.08 * ((b * 3 + shelf) % 5), 0.45, 0.55)
			ci.draw_rect(Rect2(52 + b * 22, y + (b % 3) * 6, 18, 80 - (b % 3) * 6), lit.call(hue))
		ci.draw_rect(Rect2(40, y + 80, 200, 8), lit.call(WOOD))
	# Desk, with the letter on it (the letter is a hotspot: it must stay legible).
	ci.draw_rect(Rect2(120, 520, 600, 26), lit.call(WOOD))
	ci.draw_rect(Rect2(140, 546, 24, 160), lit.call(WOOD.darkened(0.25)))
	ci.draw_rect(Rect2(676, 546, 24, 160), lit.call(WOOD.darkened(0.25)))
	ci.draw_rect(Rect2(262, 470, 126, 48), lit.call(PAPER))
	# Lamp.
	ci.draw_rect(Rect2(586, 440, 8, 80), lit.call(Color(0.25, 0.22, 0.2)))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(550, 450), Vector2(630, 450), Vector2(610, 404), Vector2(570, 404)]),
		lit.call(Color(0.42, 0.5, 0.36)))


func _window_rect() -> Rect2:
	return profile.window_rect


static func arch_points(r: Rect2, segments := 24) -> PackedVector2Array:
	var radius := r.size.x * 0.5
	var spring := r.position.y + radius
	var pts := PackedVector2Array()
	pts.append(Vector2(r.position.x, r.end.y))
	for i in segments + 1:
		var a := PI + PI * float(i) / segments
		pts.append(Vector2(r.position.x + radius + cos(a) * radius, spring + sin(a) * radius))
	pts.append(r.end)
	return pts


func _draw_mask(ci: CanvasItem) -> void:
	var r := _window_rect()
	if profile.mask != null:
		ci.draw_texture_rect(profile.mask, r, false)
	else:
		ci.draw_colored_polygon(arch_points(r), Color.WHITE)


## The courtyard as seen through the window: the same painter, cropped and scaled.
func window_view_transform() -> Transform2D:
	var r := _window_rect()
	var s := 1.0 / WINDOW_VIEW_SCALE
	var src_size := r.size * WINDOW_VIEW_SCALE
	var src_origin := Vector2(CourtPainter.DOOR.get_center().x - src_size.x * 0.5, CourtPainter.GROUND - src_size.y * 0.78)
	return Transform2D(0.0, Vector2(s, s), 0.0, r.position - src_origin * s)


func _draw_outside_window(ci: CanvasItem) -> void:
	var pal := _palette()
	var plate := _plate()
	ci.draw_set_transform_matrix(window_view_transform())
	CourtPainter.draw_court(ci, pal, _look, plate)
	var clouds := 0
	var mist := 0
	if _effects_on():
		if not (plate != null and profile.plate_suppresses.has(&"clouds")):
			clouds = CourtPainter.draw_clouds(ci, pal, _look, _time, profile.scale_of(&"clouds"))
	if not (plate != null and profile.plate_suppresses.has(&"foliage")):
		CourtPainter.draw_tree(ci, pal, _look, _time, profile.scale_of(&"foliage") if _effects_on() and not _reduced() else 0.0)
	if _effects_on():
		mist = CourtPainter.draw_mist(ci, pal, _look, _time, profile.scale_of(&"mist"))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	var rain := 0
	if _effects_on():
		# Rain beyond the glass, in window space: the mask clips it to the opening.
		rain = CourtPainter.draw_rain(ci, _far_rain, _near_rain, _window_rect(), pal, _look, _time * 0.9,
			profile.scale_of(&"rain"), _reduced())
	stats[&"plate"] = plate != null
	stats[&"clouds"] = clouds
	stats[&"mist_bands"] = mist
	stats[&"rain_segments"] = rain


## Drops on the glass, and a few running down it.
func _draw_glass(ci: CanvasItem) -> void:
	var wet := float(_look[&"wet"]) * profile.scale_of(&"droplets")
	var drawn := 0
	if _effects_on() and wet > 0.05:
		var r := _window_rect()
		var pal := _palette()
		var col: Color = (pal[&"rain"] as Color).lerp(Color(1, 0.9, 0.7), 0.4 * float(pal[&"lamp"]))
		var n := int(round(_drops.size() * clampf(wet, 0.0, 1.0)))
		for i in n:
			var d := _drops[i]
			var y := d.y
			var runner := (i % 9 == 0) and not _reduced() and float(_look[&"rain"]) > 0.3
			if runner:
				y = fposmod(d.y + _time * 0.06 * d.z, 1.0)
			var p := r.position + Vector2(d.x * r.size.x, y * r.size.y)
			ci.draw_circle(p, d.z, Color(col, 0.35))
			ci.draw_circle(p + Vector2(-d.z * 0.3, -d.z * 0.3), d.z * 0.35, Color(1, 1, 1, 0.35))
			if runner:
				ci.draw_line(p - Vector2(0, 24), p, Color(col, 0.18), d.z * 0.6)
			drawn += 1
	stats[&"droplets"] = drawn


func _draw_frame(ci: CanvasItem) -> void:
	var light := _room_light()
	var wood := CourtPainter.lit(FRAME, light)
	var r := _window_rect()
	var outline := arch_points(r)
	ci.draw_polyline(outline, wood, 18.0, true)
	var radius := r.size.x * 0.5
	var spring := r.position.y + radius
	for i in profile.mullions.x:
		var x := r.position.x + r.size.x * float(i + 1) / (profile.mullions.x + 1)
		var dx := absf(x - (r.position.x + radius))
		var top := spring - sqrt(maxf(radius * radius - dx * dx, 0.0))
		ci.draw_rect(Rect2(x - 5, top, 10, r.end.y - top), wood)
	for j in profile.mullions.y:
		var y := spring + (r.end.y - spring) * float(j + 1) / (profile.mullions.y + 1)
		ci.draw_rect(Rect2(r.position.x, y - 4, r.size.x, 8), wood)
	# Sill.
	ci.draw_rect(Rect2(r.position.x - 26, r.end.y + 4, r.size.x + 52, 18), CourtPainter.lit(WOOD, light))


## Daylight from the window falling on the floor, softened by weather; the lamp at night.
func _draw_spill(ci: CanvasItem) -> void:
	var pal := _palette()
	var r := _window_rect()
	var day := float(pal[&"daylight"]) * (1.0 - 0.75 * float(_look[&"dim"])) * profile.scale_of(&"spill")
	if day > 0.01:
		var warm := Color(1.0, 0.96, 0.85).lerp(Color(0.85, 0.9, 1.0), float(_look[&"cloud"]))
		var a := 0.16 * day
		ci.draw_polygon(PackedVector2Array([Vector2(r.position.x, r.end.y + 22), Vector2(r.end.x, r.end.y + 22),
			Vector2(r.end.x - 120, 800), Vector2(r.position.x - 300, 800)]),
			PackedColorArray([Color(warm, a), Color(warm, a), Color(warm, 0.0), Color(warm, 0.0)]))
	var lamp := float(pal[&"lamp"])
	if lamp > 0.0:
		for i in 16:
			ci.draw_circle(Vector2(590, 470), 300.0 - i * 16.0, Color(1.0, 0.8, 0.5, 0.018 * lamp))
	stats[&"spill"] = day
