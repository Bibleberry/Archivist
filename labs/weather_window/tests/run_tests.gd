extends SceneTree
## Checks for the A World Beyond the Window laboratory. From labs/weather_window:
##
##   godot --headless --path . --script res://tests/run_tests.gd
##   xvfb-run -a -s "-screen 0 1400x900x24" godot --path . --rendering-driver opengl3 --script res://tests/run_tests.gd
##
## Exit code 0 when every check passes. Headless covers the weather state and its
## looks, the director's transitions and ambience requests, independence from the hour,
## the rain model's bounds, profiles and missing-asset diagnostics, layer structure
## (window clipping, input-ignoring effects), motion modes, input through the viewport
## in every weather, layouts and plates. With a display it also renders and compares
## pixels: rain only inside the window opening and never over its mullions, and the
## reading panel identical in every weather. Headless, those are reported as skipped.

const WORKSHOP := "res://workshop.tscn"

var _checks := 0
var _failures: PackedStringArray = []
var _skipped: PackedStringArray = []


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, what: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(what)
		printerr("FAIL: " + what)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 800)
	await process_frame
	var user_before := _list_user()
	_test_state()
	_test_director()
	_test_rain_field()
	_test_profiles()
	await _test_workshop_structure()
	await _test_orthogonal_and_shared()
	await _test_motion_modes()
	await _test_input_every_weather()
	await _test_layouts()
	await _test_plates_and_diagnostics()
	await _test_pixels()
	check(_list_user() == user_before, "the laboratory writes nothing that stays in user://")
	check(FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../.gdignore")),
		"labs/.gdignore keeps the game project from importing the laboratory")
	print("%d checks, %d failed%s" % [_checks, _failures.size(), (", skipped: " + "; ".join(_skipped)) if not _skipped.is_empty() else ""])
	quit(1 if not _failures.is_empty() else 0)


func _list_user() -> PackedStringArray:
	var d := DirAccess.open("user://")
	if d == null:
		return PackedStringArray()
	var all := d.get_files()
	all.append_array(d.get_directories())
	all.sort()
	return all


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _workshop() -> Control:
	var w: Control = load(WORKSHOP).instantiate()
	root.add_child(w)
	await _frames(2)
	return w


func _free(w: Node) -> void:
	w.queue_free()
	await _frames(2)


# --- State and director -----------------------------------------------------------

func _test_state() -> void:
	for name: StringName in WeatherState.PRESET_ORDER:
		var s := WeatherState.preset(name)
		check(s != null and s.is_valid(), "preset %s is valid" % name)
		var look := s.look()
		for k: StringName in WeatherState.LOOK_KEYS:
			var v := float(look.get(k, -1.0))
			check(v >= 0.0 and v <= 1.0, "preset %s look %s within 0..1" % [name, k])
		var errors := PackedStringArray()
		var back := WeatherState.from_dict(s.to_dict(), errors)
		check(errors.is_empty() and back != null and back.equals(s), "preset %s survives a round trip" % name)
	check(WeatherState.PRESET_ORDER.size() == WeatherState.PRESETS.size(), "every preset is offered")
	check(WeatherState.preset(&"blizzard") == null, "an unknown preset is refused")
	var errors := PackedStringArray()
	check(WeatherState.from_dict({"condition": "hail"}, errors) == null and errors.size() == 1, "an unknown condition is refused")
	check(WeatherState.from_dict({"condition": "rain", "intensity": 3.0}, errors) == null, "an out-of-range intensity is refused")
	check(WeatherState.preset(&"clear").look()[&"rain"] == 0.0, "clear weather has no rain")
	check(WeatherState.preset(&"heavy_rain").look()[&"rain"] > WeatherState.preset(&"light_rain").look()[&"rain"], "heavy rain is heavier than light rain")
	check(WeatherState.preset(&"still").look()[&"motion"] == 0.0 and WeatherState.preset(&"still").look()[&"wind"] == 0.0,
		"authored stillness stops decorative motion")
	check(WeatherState.preset(&"mist").look()[&"mist"] > 0.5, "mist has mist")
	var half := WeatherState.blend_looks(WeatherState.preset(&"clear").look(), WeatherState.preset(&"heavy_rain").look(), 0.5)
	check(is_equal_approx(float(half[&"rain"]), 0.45), "looks blend linearly")
	check(WeatherState.preset(&"heavy_rain").describe() == "Heavy rain", "the condition is described in words")


func _test_director() -> void:
	var d := WeatherDirector.new()
	var changes: Array = []
	var cues: Array = []
	d.weather_changed.connect(func(s: WeatherState) -> void: changes.append(s.condition))
	d.ambience_requested.connect(func(c: Dictionary) -> void: cues.append(c))
	check(d.state.condition == WeatherState.CLEAR and not d.is_transitioning(), "the director starts clear and settled")
	check(not d.set_weather(null) and not d.set_weather(WeatherState.make(&"hail")), "invalid weather is refused")
	check(d.state.condition == WeatherState.CLEAR and changes.is_empty(), "a refused change changes nothing")
	check(d.set_preset(&"heavy_rain"), "a host sets rain")
	check(changes.size() == 1 and d.is_transitioning() and is_equal_approx(d.progress(), 0.0), "the change begins a transition")
	check(float(d.current_look()[&"rain"]) == 0.0, "at its start the look is still the old weather")
	var last := -1.0
	var monotone := true
	for i in 8:
		d.advance(0.5)
		var r := float(d.current_look()[&"rain"])
		monotone = monotone and r >= last
		last = r
		if i == 3:
			check(r > 0.1 and r < 0.8, "half way through, the rain is part way in (%.2f)" % r)
	check(monotone, "the transition only moves towards the new weather")
	check(not d.is_transitioning() and is_equal_approx(float(d.current_look()[&"rain"]), 0.9), "after 4 s the new weather is complete")
	check(d.set_preset(&"heavy_rain") and changes.size() == 1, "setting the same weather again emits nothing")
	d.set_preset(&"mist")
	d.advance(1.0)
	var mid := d.current_look()
	d.set_preset(&"clear")
	check(is_equal_approx(float(d.current_look()[&"mist"]), float(mid[&"mist"])), "an interrupted change continues from where it was, without a jump")
	d.reduced_motion = true
	d.advance(1.0)
	check(not d.is_transitioning(), "reduced motion shortens the change to a 1 s fade")
	d.set_preset(&"overcast", true)
	check(not d.is_transitioning(), "an instant change is complete at once")
	# Ambience requests.
	var rain := WeatherDirector.ambience_for(WeatherState.preset(&"heavy_rain"))
	check(rain.has(&"ambience.rain") and float(rain[&"ambience.rain"]) > float(WeatherDirector.ambience_for(WeatherState.preset(&"light_rain"))[&"ambience.rain"]),
		"heavier rain asks for louder rain ambience")
	check(WeatherDirector.ambience_for(WeatherState.preset(&"still")) == {&"ambience.silence": 1.0}, "stillness asks for authored silence")
	check(WeatherDirector.ambience_for(WeatherState.preset(&"wind_rain")).has(&"ambience.wind"), "wind asks for wind ambience")
	check(not WeatherDirector.ambience_for(WeatherState.preset(&"clear")).has(&"ambience.rain"), "clear weather asks for no rain")
	var n := cues.size()
	d.set_preset(&"still")
	d.set_weather(WeatherState.make(WeatherState.CLEAR, 0.2, 0.0, true))
	check(cues.size() == n + 1, "the same ambience is requested once, not again for an equivalent change")
	d.free()


func _test_rain_field() -> void:
	var f := RainField.new(300, 9)
	var g := RainField.new(300, 9)
	var rect := Rect2(760, 110, 340, 430)
	check(f.segments(rect, 1.0, 2.5, 0.4, 40.0) == g.segments(rect, 1.0, 2.5, 0.4, 40.0), "the same seed and time give the same rain")
	check(f.segments(rect, 1.0, 2.5, 0.4, 40.0) != f.segments(rect, 1.0, 2.6, 0.4, 40.0), "rain moves with time")
	check(f.segments(rect, 0.0, 1.0, 0.4, 40.0).is_empty(), "no rain at amount 0")
	check(f.segments(rect, 0.3, 1.0, 0.0, 40.0).size() < f.segments(rect, 1.0, 1.0, 0.0, 40.0).size(), "less rain at a lower amount")
	var inside := true
	var grown := rect.grow(0.01)
	for t in 60:
		for wind: float in [0.0, 0.5, 1.0]:
			for p in f.segments(rect, 1.0, t * 0.37, wind, 42.0):
				inside = inside and grown.has_point(p)
	check(inside, "every rain segment lies inside its rect, at every time and wind")


# --- Profiles -----------------------------------------------------------------------

func _test_profiles() -> void:
	for path: String in ["res://profiles/interior_study.json", "res://profiles/exterior_court.json"]:
		var p := WeatherProfile.load_file(path)
		check(p.ok() and p.warnings.is_empty(), "%s loads cleanly: %s" % [path, p.summary()])
		check(p.test_material, "%s is marked as test material" % path)
		for a: Dictionary in p.assets:
			check(a.found, "%s: %s is present" % [path, a.path])
		check(not p.hotspots.is_empty(), "%s has hotspots" % path)
	var interior := WeatherProfile.load_file("res://profiles/interior_study.json")
	check(interior.mask != null and Vector2i(interior.mask.get_size()) == Vector2i(interior.window_rect.size), "the window mask matches the opening")
	check(interior.plate_for(WeatherState.RAIN) != null and interior.plate_for(WeatherState.MIST) == null, "plates are per condition")
	var broken := WeatherProfile.load_file("res://tests/fixtures/broken_interior.json")
	var text := broken.summary()
	check(broken.mask == null and text.contains("window mask missing"), "a missing mask is reported, with its fallback")
	check(text.contains("plate for rain missing"), "a missing plate is reported, with its fallback")
	check(text.contains("unknown condition 'hail'"), "a plate for an unknown condition is reported")
	check(text.contains("unknown layer 'sparkles'") and text.contains("unknown layer 'lightning'"), "unknown layers are reported")
	check(text.contains("smaller than a 44-unit touch target"), "a small hotspot is reported")
	check(text.contains("repeated") and not broken.ok(), "a repeated hotspot id is an error")
	check(text.contains("not marked test_material"), "material not marked as test material is reported")
	check(is_equal_approx(broken.scale_of(&"rain"), 0.5) and broken.scale_of(&"mist") == 1.0, "layer intensities are read, others default to 1")
	var missing_assets := 0
	for a: Dictionary in broken.assets:
		if not a.found:
			missing_assets += 1
	check(missing_assets == 2, "the diagnostics list each missing asset")
	var invalid := WeatherProfile.load_file("res://tests/fixtures/invalid_window.json")
	check(not invalid.ok() and invalid.summary().contains("outside the view"), "a window outside the view is an error")
	check(not WeatherProfile.load_file("res://tests/fixtures/none.json").ok(), "a missing profile file is an error")
	# An author can drop in a plain, unimported image.
	var dir := "user://weather_lab_tests"
	DirAccess.make_dir_recursive_absolute(dir)
	var img := Image.create(64, 40, false, Image.FORMAT_RGB8)
	img.fill(Color(0.2, 0.3, 0.4))
	img.save_png(dir.path_join("plate.png"))
	var f := FileAccess.open(dir.path_join("p.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "drop_in", "kind": "exterior", "test_material": true,
		"plates": {"mist": dir.path_join("plate.png")}}))
	f.close()
	var dropped := WeatherProfile.load_file(dir.path_join("p.json"))
	check(dropped.ok() and dropped.plate_for(WeatherState.MIST) != null, "an unimported image dropped in by an author is used")
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


# --- Workshop ---------------------------------------------------------------------

func _test_workshop_structure() -> void:
	var w := await _workshop()
	var iv: WeatherView = w.interior
	var ev: WeatherView = w.exterior
	var clip := iv.window_clip()
	check(clip != null and clip.clip_children == CanvasItem.CLIP_CHILDREN_ONLY, "the window opening clips what is behind it")
	var names := PackedStringArray()
	for c in clip.get_children():
		names.append(c.name)
	check(names == PackedStringArray(["Outside", "Glass"]), "the courtyard, its rain and the drops are all inside the window clip")
	var order := PackedStringArray()
	for c in iv.stage().get_children():
		order.append(c.name)
	check(order.find("Frame") > order.find("WindowClip"), "the frame and mullions are drawn over the glass")
	check(order[0] == "Room", "the room is drawn first, never over by an effect")
	for v: WeatherView in [iv, ev]:
		var ok := true
		for l in v.layers():
			ok = ok and l.mouse_filter == Control.MOUSE_FILTER_IGNORE
		check(ok and v.mouse_filter == Control.MOUSE_FILTER_IGNORE and v.stage().mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"%s: every effect layer ignores input" % v.name)
		for id in v.hotspot_ids():
			check(v.hotspot(id).size.x >= 44 and v.hotspot(id).size.y >= 44, "%s hotspot %s is a 44-unit target" % [v.name, id])
	check(w.get_children().find(w.reader()) > w.get_children().find(w.get_node("Column")) and w.interior.get_parent().get_parent() == w.get_node("Column"), "the reading panel lies above the views")
	await _free(w)


func _test_orthogonal_and_shared() -> void:
	var w := await _workshop()
	var d: WeatherDirector = w.director
	w.set_weather_preset(&"heavy_rain", true)
	await _frames(2)
	var look: Dictionary = d.current_look()
	for p: StringName in AmbientPhase.PHASES:
		check(w.set_phase(p), "the host sets the hour to %s" % p)
		await _frames(1)
		check(d.state.condition == WeatherState.RAIN and d.current_look() == look, "%s leaves the weather unchanged" % p)
		check(w.interior.phase == p and w.exterior.phase == p, "%s reaches both views" % p)
	for name: StringName in WeatherState.PRESET_ORDER:
		w.set_weather_preset(name, true)
		await _frames(1)
		check(w.interior.phase == AmbientPhase.NIGHT, "weather %s leaves the hour unchanged" % name)
		check(w.interior.look() == w.exterior.look() and w.interior.look() == d.current_look(), "both views show the same weather (%s)" % name)
	check(not w.set_phase(&"noon") and w.interior.phase == AmbientPhase.NIGHT, "an unknown hour is refused")
	check(AmbientPhase.from_office_look(&"lamplight") == AmbientPhase.NIGHT and AmbientPhase.from_office_look(&"late_afternoon") == AmbientPhase.DAY,
		"the game's office looks map onto the hours")
	# A smooth change is visible in both views as it happens.
	w.set_weather_preset(&"clear", true)
	await _frames(1)
	w.set_weather_preset(&"heavy_rain")
	await _frames(3)
	var r := float(w.interior.look()[&"rain"])
	check(d.is_transitioning() and r >= 0.0 and r < 0.9 and w.exterior.look() == w.interior.look(), "a change passes gradually, in step in both views")
	check(w.ambience_log.size() >= 2 and (w.ambience_log.back() as Dictionary).has(&"ambience.rain"), "the audio host receives the ambience request")
	await _free(w)


func _test_motion_modes() -> void:
	var w := await _workshop()
	var iv: WeatherView = w.interior
	var ev: WeatherView = w.exterior
	w.set_weather_preset(&"heavy_rain", true)
	w.set_motion(&"full")
	await _frames(1)
	var t0 := iv.time()
	await _frames(10)
	check(iv.time() > t0, "with full motion, the rain moves")
	await _frames(2)
	check(int(ev.stats.get(&"rain_segments", 0)) > 100 and int(iv.stats.get(&"droplets", 0)) > 20, "with full motion, rain and drops are drawn")
	check(int(ev.stats.get(&"ripples", 0)) > 0, "with full motion, drops ripple in puddles")
	w.set_motion(&"reduced")
	await _frames(3)
	var t1 := iv.time()
	await _frames(10)
	check(iv.time() == t1 and t1 == 0.0, "with reduced motion, nothing decorative moves")
	check(int(ev.stats.get(&"rain_segments", 0)) > 0 and int(ev.stats.get(&"ripples", 0)) == 0, "with reduced motion the rain is still shown, still")
	check(w.director.reduced_motion, "reduced motion also shortens weather changes")
	w.set_motion(&"off")
	await _frames(3)
	for v: WeatherView in [iv, ev]:
		check(int(v.stats.get(&"rain_segments", -1)) == 0 and int(v.stats.get(&"clouds", -1)) == 0 and int(v.stats.get(&"mist_bands", -1)) == 0,
			"%s: with effects off, no rain, cloud or mist layer is drawn" % v.name)
	check(int(iv.stats.get(&"droplets", -1)) == 0, "with effects off, no drops on the glass")
	var status_text := ""
	for n in w.find_children("Status", "Label", true, false):
		status_text = (n as Label).text
	check(status_text.contains("Heavy rain"), "with effects off, the weather is still stated")
	check(float(iv.look()[&"wet"]) > 0.5, "with effects off, the weather's state (wet, dim) is unchanged")
	check(not w.set_motion(&"wild"), "an unknown motion mode is refused")
	w.set_motion(&"full")
	w.set_weather_preset(&"still", true)
	await _frames(3)
	var t2 := ev.time()
	await _frames(10)
	check(ev.time() == t2, "authored stillness holds everything still")
	await _free(w)


func _click(at: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = at
	down.global_position = at
	root.push_input(down)
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	root.push_input(up)


func _test_input_every_weather() -> void:
	var w := await _workshop()
	w.set_view_mode(&"both")
	await _frames(2)
	var all := true
	for motion: StringName in WeatherView.MOTIONS:
		w.set_motion(motion)
		for name: StringName in WeatherState.PRESET_ORDER:
			w.set_weather_preset(name, true)
			for v: WeatherView in [w.interior, w.exterior]:
				for id in v.hotspot_ids():
					await _frames(1)
					_click(v.hotspot(id).get_global_rect().get_center())
					await _frames(1)
					var opened: bool = w.reader_open()
					all = all and opened
					if not opened:
						printerr("  hotspot %s did not open in %s / %s" % [id, name, motion])
					w.close_reader()
	check(all, "every hotspot takes a click in every weather and motion mode")
	# Mid-transition too.
	w.set_weather_preset(&"clear", true)
	w.set_motion(&"full")
	w.set_weather_preset(&"heavy_rain")
	await _frames(2)
	_click(w.interior.hotspot("letter").get_global_rect().get_center())
	await _frames(1)
	check(w.reader_open(), "a hotspot takes a click while the weather changes")
	_click(w.reader().get_node("Body/Close").get_global_rect().get_center())
	await _frames(1)
	check(not w.reader_open(), "the reading panel closes")
	await _free(w)


func _test_layouts() -> void:
	var w := await _workshop()
	for size: Vector2i in [Vector2i(1280, 800), Vector2i(844, 390), Vector2i(2340, 1080), Vector2i(700, 1000), Vector2i(1920, 1080)]:
		w.size = Vector2(size)
		await _frames(2)
		for v: WeatherView in [w.interior, w.exterior]:
			var stage := v.design_to_local(Rect2(Vector2.ZERO, WeatherView.DESIGN))
			check(Rect2(Vector2.ZERO, v.size).grow(1.0).encloses(stage), "%s fits inside %s at %s" % [WeatherView.DESIGN, v.name, size])
			check(stage.size.x > 0.0 and is_equal_approx(stage.size.x / stage.size.y, 1.6), "%s keeps its proportions at %s" % [v.name, size])
		check(w._views_box.vertical == (size.x < size.y * 1.1), "views are side by side when wide, stacked when tall (%s)" % size)
	w.size = Vector2(root.size)
	for mode: StringName in [&"interior", &"exterior", &"both"]:
		check(w.set_view_mode(mode), "view %s can be chosen" % mode)
	await _frames(1)
	check(w.interior.visible and w.exterior.visible, "both views can be shown together")
	await _free(w)


func _test_plates_and_diagnostics() -> void:
	var w := await _workshop()
	w.set_weather_preset(&"heavy_rain", true)
	w.set_plates(true)
	await _frames(3)
	check(bool(w.exterior.stats.get(&"plate", false)) and int(w.exterior.stats.get(&"clouds", -1)) == 0, "with a plate, the painted plate replaces the layered sky and clouds")
	check(int(w.exterior.stats.get(&"rain_segments", 0)) > 0, "with a plate, the falling rain is still a runtime layer")
	check(bool(w.interior.stats.get(&"plate", false)), "the window shows the same plate")
	w.set_weather_preset(&"mist", true)
	await _frames(3)
	check(not bool(w.exterior.stats.get(&"plate", true)) and int(w.exterior.stats.get(&"mist_bands", 0)) > 0, "a condition without a plate falls back to layered effects")
	w.set_plates(false)
	w.set_weather_preset(&"heavy_rain", true)
	await _frames(3)
	check(not bool(w.exterior.stats.get(&"plate", true)) and int(w.exterior.stats.get(&"clouds", 0)) > 0, "without plates, layered effects are shown")
	var text: String = w.diagnostics_text()
	check(text.contains("texture memory") and text.contains("ok   window mask res://assets/study_window_mask.png"), "diagnostics list resources and assets")
	var fallback: WeatherProfile = w._load_profile("res://tests/fixtures/invalid_window.json", &"interior")
	check(fallback.ok() and fallback.path == "(built in)" and fallback.summary().contains("outside the view"), "an unusable profile falls back to the built-in view, and says why")
	await _free(w)


# --- Pixels (needs a display) -----------------------------------------------------

func _grab() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _to_screen(v: Control, design: Rect2) -> Rect2:
	var local: Rect2 = v.design_to_local(design)
	var xf := v.get_global_transform_with_canvas()
	return Rect2(xf * local.position, xf.basis_xform(local.size))


## Count of pixels that differ by more than tol (0..1) inside rect, and outside it.
func _diff(a: Image, b: Image, rect: Rect2, tol: float, region := Rect2()) -> Vector2i:
	var inside := 0
	var outside := 0
	if region.size == Vector2.ZERO:
		region = Rect2(0, 0, a.get_width(), a.get_height())
	region = region.intersection(Rect2(0, 0, a.get_width(), a.get_height()))
	for y in range(int(region.position.y), int(region.end.y), 2):
		for x in range(int(region.position.x), int(region.end.x), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) > tol or absf(ca.g - cb.g) > tol or absf(ca.b - cb.b) > tol:
				if rect.has_point(Vector2(x, y)):
					inside += 1
				else:
					outside += 1
	return Vector2i(inside, outside)


func _test_pixels() -> void:
	if DisplayServer.get_name() == "headless":
		_skipped.append("pixel checks need a display")
		return
	var w := await _workshop()
	w.set_view_mode(&"interior")
	w.set_phase(&"night")
	w.set_weather_preset(&"heavy_rain", true)
	w.set_motion(&"full")
	await _frames(4)
	w.interior.step_time(2.0)
	var rain := await _grab()
	w.set_motion(&"off")
	await _frames(2)
	var off := await _grab()
	var iv: WeatherView = w.interior
	var glass := _to_screen(iv, iv.profile.window_rect)
	var view_rect := _to_screen(iv, Rect2(Vector2.ZERO, WeatherView.DESIGN))
	var d := _diff(rain, off, glass, 3.0 / 255.0, view_rect)
	check(d.x > 200, "rain and drops are visible through the window (%d pixels)" % d.x)
	check(d.y == 0, "nothing of the rain falls outside the window opening (%d pixels)" % d.y)
	# Mullions and the arch's corners occlude it too.
	var r := iv.profile.window_rect
	var mull_ok := true
	for i in 20:
		var p := _to_screen(iv, Rect2(Vector2(r.get_center().x, r.position.y + r.size.y * (0.3 + 0.035 * i)), Vector2.ZERO)).position
		var corner := _to_screen(iv, Rect2(r.position + Vector2(4 + i, 4 + i), Vector2.ZERO)).position
		for q: Vector2 in [p, corner]:
			var qi := Vector2i(q)
			mull_ok = mull_ok and rain.get_pixelv(qi).is_equal_approx(off.get_pixelv(qi))
	check(mull_ok, "the mullion and the corners outside the arch hide the rain")
	# The reading panel is identical in every weather and motion.
	w.set_view_mode(&"both")
	w.set_phase(&"day")
	w.set_motion(&"full")
	w.set_weather_preset(&"clear", true)
	w.open_reader("letter")
	await _frames(3)
	var clear := await _grab()
	var panel: Rect2 = w.reader().get_global_rect()
	var panel_ok := true
	for name: StringName in [&"heavy_rain", &"wind_rain", &"mist", &"overcast"]:
		w.set_weather_preset(name, true)
		await _frames(3)
		var img := await _grab()
		var dd := _diff(clear, img, panel.grow(-2), 1.0 / 255.0)
		panel_ok = panel_ok and dd.x == 0
		if dd.x != 0:
			printerr("  reading panel changed in %s: %d pixels" % [name, dd.x])
	check(panel_ok, "the reading panel is untouched by every weather")
	w.close_reader()
	await _free(w)
