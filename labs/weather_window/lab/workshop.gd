extends Control
## The workshop: two fixed views sharing one WeatherDirector, with the controls a host
## would otherwise drive. The weather menu stands in for a story host choosing a
## condition; the hour menu stands in for Build 013's phase; the motion menu for Build
## 022's options; the ambience line for Build 021's audio host. None of these is a
## system of its own: they only call the small API.
##
## Options (after --): --weather=PRESET --phase=day|twilight|night --view=interior|
## exterior|both --motion=full|reduced|off --plates --diagnostics --instant
## --interior=res://profile.json --exterior=res://profile.json --tour=DIR

const INTERIOR_PROFILE := "res://profiles/interior_study.json"
const EXTERIOR_PROFILE := "res://profiles/exterior_court.json"
const VIEWS: Array[StringName] = [&"interior", &"exterior", &"both"]

var director: WeatherDirector
var interior: WeatherView
var exterior: WeatherView
var view_mode: StringName = &"both"
var ambience_log: Array[Dictionary] = []

var _bar: HFlowContainer
var _views_box: BoxContainer
var _weather_menu: OptionButton
var _phase_menu: OptionButton
var _view_menu: OptionButton
var _motion_menu: OptionButton
var _plates_box: CheckBox
var _diag_box: CheckBox
var _status: Label
var _reader: PanelContainer
var _reader_text: Label
var _diag: Label
var _frame_ms := PackedFloat32Array()
var _last_tick := 0


func _ready() -> void:
	var args := _args()
	director = WeatherDirector.new()
	director.name = "WeatherDirector"
	add_child(director)
	director.ambience_requested.connect(_on_ambience)
	director.weather_changed.connect(func(_s: WeatherState) -> void: _update_status())
	_build_ui()
	interior = _make_view(_load_profile(str(args.get("interior", INTERIOR_PROFILE)), &"interior"))
	exterior = _make_view(_load_profile(str(args.get("exterior", EXTERIOR_PROFILE)), &"exterior"))
	_views_box.add_child(interior)
	_views_box.add_child(exterior)
	set_weather_preset(StringName(str(args.get("weather", "clear"))), true)
	set_phase(StringName(str(args.get("phase", "day"))))
	set_motion(StringName(str(args.get("motion", "full"))))
	set_view_mode(StringName(str(args.get("view", "both"))))
	set_plates(args.has("plates"))
	_diag_box.button_pressed = args.has("diagnostics")
	_diag.visible = args.has("diagnostics")
	resized.connect(_on_resized)
	_on_resized()
	_update_status()
	if args.has("tour"):
		_tour.call_deferred(str(args["tour"]))


func _args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else true
	return out


func _load_profile(path: String, kind: StringName) -> WeatherProfile:
	var p := WeatherProfile.load_file(path)
	if not p.ok() or p.kind != kind:
		push_warning("profile %s unusable (%s); using the built-in %s" % [path, p.summary(), kind])
		var b := WeatherProfile.builtin(kind)
		for e in p.errors:
			b.warnings.append("profile error: " + e)
		b.warnings.append_array(p.warnings)
		b.warnings.append("profile unusable, built-in %s shown" % kind)
		return b
	return p


func _make_view(p: WeatherProfile) -> WeatherView:
	var v := WeatherView.new()
	v.name = "Interior" if p.kind == &"interior" else "Exterior"
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.setup(p, director)
	v.hotspot_pressed.connect(_on_hotspot)
	return v


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.08, 0.08)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var col := VBoxContainer.new()
	col.name = "Column"
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	_bar = HFlowContainer.new()
	_bar.name = "Bar"
	col.add_child(_bar)
	_weather_menu = _menu("Weather", WeatherState.PRESET_ORDER, func(i: int) -> void:
		set_weather_preset(WeatherState.PRESET_ORDER[i]))
	_phase_menu = _menu("Hour (host)", AmbientPhase.PHASES, func(i: int) -> void: set_phase(AmbientPhase.PHASES[i]))
	_view_menu = _menu("View", VIEWS, func(i: int) -> void: set_view_mode(VIEWS[i]))
	_motion_menu = _menu("Motion", WeatherView.MOTIONS, func(i: int) -> void: set_motion(WeatherView.MOTIONS[i]))
	_plates_box = CheckBox.new()
	_plates_box.text = "Authored plates"
	_plates_box.toggled.connect(set_plates)
	_bar.add_child(_plates_box)
	_diag_box = CheckBox.new()
	_diag_box.text = "Diagnostics"
	_diag_box.toggled.connect(func(on: bool) -> void: _diag.visible = on)
	_bar.add_child(_diag_box)
	_views_box = BoxContainer.new()
	_views_box.name = "Views"
	_views_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_views_box.add_theme_constant_override("separation", 6)
	col.add_child(_views_box)
	_status = Label.new()
	_status.name = "Status"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_status)
	# The reading panel: above every view, so no weather layer can ever reach it.
	_reader = PanelContainer.new()
	_reader.name = "Reader"
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.96, 0.94, 0.88)
	st.set_content_margin_all(24)
	st.set_corner_radius_all(4)
	_reader.add_theme_stylebox_override("panel", st)
	_reader.set_anchors_preset(Control.PRESET_CENTER)
	_reader.custom_minimum_size = Vector2(420, 220)
	var rcol := VBoxContainer.new()
	rcol.name = "Body"
	_reader.add_child(rcol)
	_reader_text = Label.new()
	_reader_text.add_theme_color_override("font_color", Color(0.12, 0.1, 0.08))
	_reader_text.add_theme_font_size_override("font_size", 20)
	_reader_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reader_text.custom_minimum_size = Vector2(380, 0)
	rcol.add_child(_reader_text)
	var close := Button.new()
	close.text = "Close"
	close.name = "Close"
	close.pressed.connect(close_reader)
	rcol.add_child(close)
	_reader.visible = false
	add_child(_reader)
	_diag = Label.new()
	_diag.name = "Diagnostics"
	_diag.add_theme_color_override("font_color", Color(0.85, 1, 0.85))
	_diag.add_theme_color_override("font_outline_color", Color.BLACK)
	_diag.add_theme_constant_override("outline_size", 4)
	_diag.add_theme_font_size_override("font_size", 13)
	_diag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_diag.position = Vector2(12, 60)
	_diag.visible = false
	add_child(_diag)


func _menu(label: String, items: Array[StringName], on_pick: Callable) -> OptionButton:
	var l := Label.new()
	l.text = label
	_bar.add_child(l)
	var m := OptionButton.new()
	m.name = label.split(" ")[0] + "Menu"
	for it in items:
		m.add_item(String(it).capitalize())
	m.item_selected.connect(on_pick)
	_bar.add_child(m)
	return m


# --- The host API (what a story host, the phase owner and options would call) ------

func set_weather_preset(name: StringName, instant := false) -> bool:
	var ok := director.set_preset(name, instant)
	if ok:
		_weather_menu.select(WeatherState.PRESET_ORDER.find(name))
	return ok


func set_phase(p: StringName) -> bool:
	if not AmbientPhase.is_phase(p):
		return false
	interior.set_phase(p)
	exterior.set_phase(p)
	_phase_menu.select(AmbientPhase.PHASES.find(p))
	_update_status()
	return true


func set_motion(m: StringName) -> bool:
	if not WeatherView.MOTIONS.has(m):
		return false
	interior.set_motion(m)
	exterior.set_motion(m)
	director.reduced_motion = m != WeatherView.MOTION_FULL
	_motion_menu.select(WeatherView.MOTIONS.find(m))
	_update_status()
	return true


func set_view_mode(mode: StringName) -> bool:
	if not VIEWS.has(mode):
		return false
	view_mode = mode
	interior.visible = mode != &"exterior"
	exterior.visible = mode != &"interior"
	_view_menu.select(VIEWS.find(mode))
	return true


func set_plates(on: bool) -> void:
	interior.set_use_plates(on)
	exterior.set_use_plates(on)
	_plates_box.set_pressed_no_signal(on)


func open_reader(id: String) -> void:
	var texts := {
		"letter": "Test letter (synthetic).\n\nThe reading panel sits above both views: rain, mist and drops never cross it, and it keeps its colours at every hour.",
		"notice": "Test notice (synthetic).\n\nPosted in the courtyard. Weather layers are drawn beneath this panel and ignore input.",
		"window": "The window.\n\nThe weather outside is chosen by a host; this lab never picks it on its own.",
		"door": "The door.\n\nA hotspot: it stays pressable in every weather and in every motion mode.",
	}
	_reader_text.text = texts.get(id, id)
	_reader.visible = true
	_reader.reset_size()
	_reader.position = ((size - _reader.size) * 0.5).floor()


func close_reader() -> void:
	_reader.visible = false


func reader_open() -> bool:
	return _reader.visible


func reader() -> Control:
	return _reader


# ----------------------------------------------------------------------------------

func _on_hotspot(id: String) -> void:
	open_reader(id)


func _on_ambience(cues: Dictionary) -> void:
	ambience_log.append(cues)
	_update_status()


func _on_resized() -> void:
	# Side by side when wide, stacked when tall.
	_views_box.vertical = size.x < size.y * 1.1
	if _reader.visible:
		_reader.position = ((size - _reader.size) * 0.5).floor()


func _update_status() -> void:
	if _status == null or director == null:
		return
	var cues := director.last_ambience()
	var parts := PackedStringArray()
	for k: StringName in cues:
		parts.append("%s %.2f" % [k, cues[k]])
	# The condition is always stated in words: meaningful state survives motion off.
	_status.text = "Weather: %s · Hour: %s · Motion: %s · Ambience request: %s" % [
		director.state.describe(), String(interior.phase).capitalize(), String(interior.motion).capitalize(),
		", ".join(parts) if not parts.is_empty() else "none"]


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_tick != 0:
		_frame_ms.append((now - _last_tick) / 1000.0)
		if _frame_ms.size() > 120:
			_frame_ms.remove_at(0)
	_last_tick = now
	if _diag.visible and Engine.get_process_frames() % 10 == 0:
		_diag.text = diagnostics_text()


func diagnostics_text() -> String:
	var avg := 0.0
	for f in _frame_ms:
		avg += f
	avg = avg / maxf(1.0, _frame_ms.size())
	var lines := PackedStringArray([
		"frame %.1f ms avg (%d frames) · fps %d" % [avg, _frame_ms.size(), Engine.get_frames_per_second()],
		"texture memory %.1f MB · draw calls %d · objects %d" % [
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)],
		"transition %.0f%%" % (director.progress() * 100.0),
	])
	for v: WeatherView in [interior, exterior]:
		lines.append("%s (%s): %s" % [v.name, v.profile.path, v.profile.summary()])
		for a: Dictionary in v.profile.assets:
			lines.append("  %s %s %s" % ["ok  " if a.found else "MISSING", a.what, a.path])
		lines.append("  drawn: %s" % JSON.stringify(v.stats))
	return "\n".join(lines)


# --- Tour: a scripted screenshot walk-through (needs a display) -------------------

const TOUR := [
	["01_both_day_clear", "both", "clear", "day", "full", false],
	["02_both_day_heavy_rain", "both", "heavy_rain", "day", "full", false],
	["03_both_twilight_heavy_rain", "both", "heavy_rain", "twilight", "full", false],
	["04_both_night_heavy_rain", "both", "heavy_rain", "night", "full", false],
	["05_interior_night_wind_rain", "interior", "wind_rain", "night", "full", false],
	["06_exterior_day_mist", "exterior", "mist", "day", "full", false],
	["07_exterior_twilight_overcast", "exterior", "overcast", "twilight", "full", false],
	["08_exterior_day_rain_layered", "exterior", "heavy_rain", "day", "full", false],
	["09_exterior_day_rain_plate", "exterior", "heavy_rain", "day", "full", true],
	["10_both_day_rain_reduced", "both", "heavy_rain", "day", "reduced", false],
	["11_both_day_rain_effects_off", "both", "heavy_rain", "day", "off", false],
	["12_both_day_still", "both", "still", "day", "full", false],
]


func _tour(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	for step: Array in TOUR:
		set_view_mode(StringName(step[1]))
		set_weather_preset(StringName(step[2]), true)
		set_phase(StringName(step[3]))
		set_motion(StringName(step[4]))
		set_plates(bool(step[5]))
		close_reader()
		for i in 4:
			await get_tree().process_frame
		interior.step_time(3.7)
		exterior.step_time(3.7)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join(str(step[0]) + ".png"))
	# A reading panel open over heavy rain, and a narrow phone landscape.
	set_view_mode(&"interior")
	set_weather_preset(&"heavy_rain", true)
	set_phase(&"night")
	set_motion(&"full")
	set_plates(false)
	open_reader("letter")
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("13_interior_night_rain_reading.png"))
	close_reader()
	get_window().size = Vector2i(844, 390)
	set_view_mode(&"both")
	set_phase(&"day")
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("14_narrow_landscape_both.png"))
	print("tour: wrote %d screenshots to %s" % [TOUR.size() + 2, dir])
	get_tree().quit()
