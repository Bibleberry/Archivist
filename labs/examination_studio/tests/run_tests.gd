extends SceneTree
## Checks for the Examination Studio laboratory. From labs/examination_studio:
##
##   godot --headless --path . --script res://tests/run_tests.gd
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/run_tests.gd
##
## Exit code 0 when every check passes. The headless run covers the specimen files and
## validator, frame arithmetic, reading and disclosure rules, the texture budget,
## comparison and the return to the prior view, and pointer, touch and key input pushed
## through the viewport. With a display (the second command) it also renders the studio
## and compares screen pixels with the authored image at one screen pixel per image
## pixel, in every treatment; headless, that check is reported as skipped.

const STUDIO := "res://studio.tscn"
const SCRATCH := "user://lab_tests"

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
	# A headless window is 64 × 64; give the tests a laptop-sized one.
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 800)
	await process_frame
	var user_before := _list_user()
	_test_specimens_validate()
	_test_validator_catches_problems()
	_test_stroke_font()
	_test_cache_budget()
	await _test_canvas_frame()
	await _test_reading_and_disclosure()
	await _test_studio_comparison_and_context()
	await _test_input()
	await _test_layouts()
	await _test_pixels()
	_remove_dir(SCRATCH)
	check(_list_user() == user_before, "the laboratory writes nothing that stays in user://")
	check(FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../.gdignore")),
		"labs/.gdignore keeps the game project from importing the laboratory")
	print("%d checks, %d failed%s" % [_checks, _failures.size(), (", skipped: " + "; ".join(_skipped)) if not _skipped.is_empty() else ""])
	quit(1 if not _failures.is_empty() else 0)


# --- Files ------------------------------------------------------------------------

func _test_specimens_validate() -> void:
	var errors := PackedStringArray()
	var all := ExamSpecimen.load_all("res://specimens", errors)
	check(errors.is_empty(), "every specimen folder loads: %s" % ", ".join(errors))
	var kinds := {}
	for s in all:
		var report := ExamSpecimenValidator.validate_folder(s.folder)
		check(report.ok(), "specimen %s validates: %s" % [s.id, report.summary()])
		kinds[s.kind] = true
		check(s.test_material, "%s is marked as test material" % s.id)
	for kind: String in ["coin", "fragment", "photograph", "document", "map"]:
		check(kinds.has(kind), "a %s is among the test objects" % kind)
	var coin := ExamSpecimen.load_folder("res://specimens/test_coin")
	check(coin.faces.size() == 2 and not coin.faces[0].relief.is_empty(), "the coin has two faces and a relief map")
	var fragment := ExamSpecimen.load_folder("res://specimens/test_fragment")
	check(fragment.faces[0].alpha and fragment.faces[1].alpha, "the fragment's faces have a transparent surround")


func _test_validator_catches_problems() -> void:
	var dir := SCRATCH.path_join("broken")
	DirAccess.make_dir_recursive_absolute(dir)
	var small := Image.create(600, 400, false, Image.FORMAT_RGBA8)
	small.fill(Color(0.5, 0.4, 0.3, 1.0))
	small.save_png(dir.path_join("face.png"))
	var big_thumb := Image.create(700, 300, false, Image.FORMAT_RGB8)
	big_thumb.save_png(dir.path_join("face_thumb.png"))
	var data := {
		"format": ExamSpecimen.FORMAT, "version": 1, "id": "Broken One", "title": "", "kind": "statue",
		"test_material": false, "provenance": {"made_by": "test"},
		"faces": [{"id": "a", "label": "A", "image": "face.png", "thumbnail": "face_thumb.png", "pixel_size": [10, 10],
			"alpha": true, "orientation_deg": 45, "transcription": [
				{"text": "", "region": [0.9, 0.9, 0.5, 0.5]},
				{"text": "x", "region": [0.1, 0.1, 0.1, 0.1], "reveal": "raking"}]},
			{"id": "a", "label": "", "image": "missing.png", "thumbnail": "face_thumb.png"}],
	}
	var f := FileAccess.open(dir.path_join("specimen.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	var report := ExamSpecimenValidator.validate_folder(dir)
	var all := "\n".join(report.errors)
	check(not report.ok(), "a broken specimen fails validation")
	for expected: String in ["must be lower-case", "match its folder", "title is empty", "kind", "test_material",
			"provenance.method", "pixel_size", "at least 1024", "no transparency", "thumbnail is 700", "proportions",
			"orientation_deg", "text is empty", "region must lie", "needs a relief map", "repeated", "does not exist", "label is empty"]:
		check(expected in all, "the validator reports \"%s\"" % expected)


func _test_stroke_font() -> void:
	for c in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.,-':/?·—&":
		check(StrokeFont.GLYPHS.has(c), "the stroke font draws %s" % c)
	check(StrokeFont.width("AB", 12.0) > StrokeFont.width("A", 12.0), "text width grows with letters")
	check(StrokeFont.path_data("A", 0, 10, 6).begins_with("M"), "glyphs become SVG path data")


func _test_cache_budget() -> void:
	var cache := ExamTextureCache.new()
	root.add_child(cache)
	cache.set_budget_mb(60)
	var a := "res://specimens/test_coin/obverse.png"
	var b := "res://specimens/test_coin/reverse.png"
	var c := "res://specimens/test_map/front.png"
	cache.load_now(a)
	cache.pin(&"pane", PackedStringArray([a]))
	cache.load_now(b)
	cache.load_now(c)
	check(cache.has_texture(a), "a pinned texture is kept over the budget")
	check(not cache.has_texture(b) or not cache.has_texture(c), "the least recently used unpinned texture is dropped")
	check(cache.has_texture(c), "the newest texture is kept")
	check(cache.evictions >= 1, "drops are counted")
	cache.unpin(&"pane")
	cache.set_budget_mb(1)
	check(cache.entry_count() <= 1, "with nothing pinned, all but the texture just used are released over budget")
	cache.queue_free()


# --- Canvas -----------------------------------------------------------------------

func _make_canvas(size := Vector2(800, 600)) -> ExamCanvas:
	var c := ExamCanvas.new()
	root.add_child(c)
	c.position = Vector2.ZERO
	c.size = size
	return c


func _test_canvas_frame() -> void:
	var c := _make_canvas()
	await process_frame
	var tex := load("res://specimens/test_letter/page.png") as Texture2D
	c.show_face(tex, Vector2(2400, 3200))
	check(is_equal_approx(c.zoom, 1.0), "a face opens fitted")
	var spc := c._screen_per_canvas()
	c.zoom_at(1000.0, c.size / 2.0)
	check(absf(c.screen_pixels_per_texel() - ExamCanvas.MAX_SCREEN_PIXELS_PER_TEXEL) < 0.01,
		"zoom stops at %.1f screen pixels per image pixel (got %.3f)" % [ExamCanvas.MAX_SCREEN_PIXELS_PER_TEXEL, c.screen_pixels_per_texel()])
	c.set_allow_overzoom(true)
	c.zoom_at(1000.0, c.size / 2.0)
	check(c.screen_pixels_per_texel() > 5.0, "over-zoom, a diagnostic, goes past real resolution")
	c.set_allow_overzoom(false)
	check(c.screen_pixels_per_texel() <= ExamCanvas.MAX_SCREEN_PIXELS_PER_TEXEL + 0.01, "turning over-zoom off clamps back")
	# Fit and Restore.
	c.zoom = 3.0
	c.center = Vector2(0.3, 0.4)
	c._clamp()
	var before := [c.zoom, c.center]
	c.fit()
	check(is_equal_approx(c.zoom, 1.0) and c.can_restore(), "Fit shows the whole face and offers Restore")
	c.restore()
	check(is_equal_approx(c.zoom, before[0]) and c.center.is_equal_approx(before[1]), "Restore returns to the frame Fit left")
	check(not c.can_restore(), "Restore is used once")
	# Quarter turns.
	for q in 4:
		c.quarter = q
		var p := Vector2(0.21, 0.73)
		check(c.view_to_texture(c.texture_to_view(p)).is_equal_approx(p), "turning %d quarters maps points both ways" % q)
	c.quarter = 0
	c.zoom = 2.0
	c.center = Vector2(0.4, 0.4)
	c._clamp()
	var mid := c.view_to_texture(c.center)
	c.turn(1)
	check(c.view_to_texture(c.center).distance_to(mid) < 0.02, "turning keeps the same point in the middle")
	check(is_equal_approx(c.view_size().x, 3200.0), "a quarter turn swaps the face's width and height")
	c.turn(-1)
	# Region focus.
	var region := Rect2(0.1, 0.2, 0.3, 0.03)
	c.focus_region(region)
	var shown := c.region_on_canvas(region)
	check(Rect2(Vector2.ZERO, c.size).encloses(shown.grow(-1)), "focusing a region brings all of it into view")
	check(shown.size.x > c.size.x * 0.5, "focusing a region enlarges it")
	check(c.highlight == region and c.can_restore(), "a focused region is outlined and its prior frame kept")
	check(c.visible_region().encloses(region), "the visible part of the face contains the focused region")
	# The evidence is drawn with no material unless a comparison is on.
	check(not c.evidence_material_active(), "the image is drawn with no material by default")
	for t in ExamTreatment.presets():
		c.set_treatment(t)
		check(not c.evidence_material_active(), "treatment %s adds nothing over the evidence" % t.name)
	c.set_raking(true)
	check(not c.raking and not c.evidence_material_active(), "raking light needs a relief map")
	c.set_relief(load("res://specimens/test_coin/obverse_relief.png"))
	c.set_raking(true)
	check(c.evidence_material_active(), "raking light uses the relief map")
	c.set_raking(false)
	c.set_wash(true)
	check(c.evidence_material_active(), "the atmospheric filter is a material over the image")
	c.set_wash(false)
	check(not c.evidence_material_active(), "switching comparisons off restores the plain image")
	check(spc > 0.0, "the canvas measures screen pixels")
	c.queue_free()
	await process_frame


# --- Reading ----------------------------------------------------------------------

func _all_text(n: Node) -> String:
	var out := PackedStringArray()
	if n is Label:
		out.append((n as Label).text)
	if n is Button:
		out.append((n as Button).text)
	if n is Control:
		out.append(str((n as Control).accessibility_name))
		out.append((n as Control).tooltip_text)
	for c in n.get_children():
		out.append(_all_text(c))
	return "\n".join(out)


func _test_reading_and_disclosure() -> void:
	var cache := ExamTextureCache.new()
	root.add_child(cache)
	var pane := ExamPane.new()
	pane.set_cache(cache)
	pane.size = Vector2(1200, 760)
	root.add_child(pane)
	await process_frame
	var coin := ExamSpecimen.load_folder("res://specimens/test_coin")
	pane.open(coin, &"obverse")
	await process_frame
	var face := coin.faces[0]
	var hidden: Array[String] = []
	for line in face.lines:
		if line.reveal != "always":
			hidden.append(line.text)
	check(hidden.size() >= 2, "the coin has writing that must be looked for")
	var text := _all_text(pane)
	for h in hidden:
		check(not h in text, "\"%s\" is not offered as text, label or accessible name before it is read" % h)
	check(face.lines[0].text in text, "writing legible at a glance is transcribed at once")
	pane.check_reading()
	check(not pane.is_line_revealed(1), "fine marks are not read at the fitted view")
	pane.canvas.focus_region(face.lines[1].region)
	pane.check_reading()
	check(pane.is_line_revealed(1), "looking closely at a fine mark reads it")
	check(face.lines[1].text in _all_text(pane), "once read, it is listed in the notes")
	var raking_index := -1
	for i in face.lines.size():
		if face.lines[i].reveal == "raking":
			raking_index = i
	pane.canvas.focus_region(face.lines[raking_index].region)
	pane.check_reading()
	check(not pane.is_line_revealed(raking_index), "worn letters are not read in flat light, however close")
	for i in 300:
		if pane.canvas.relief != null:
			break
		await process_frame
	pane.tool_button("raking").button_pressed = true
	pane.check_reading()
	check(pane.is_line_revealed(raking_index), "raking light reads the worn letters")
	pane.tool_button("raking").button_pressed = false
	# A face without a relief map offers no raking light.
	pane.select_face(&"reverse")
	check(not pane.tool_button("raking").disabled, "the coin's back has a relief map")
	var letter := ExamSpecimen.load_folder("res://specimens/test_letter")
	pane.open(letter, &"page")
	check(pane.tool_button("raking").disabled, "raking light is unavailable without authored relief")
	# Text size.
	pane.set_text_size(30)
	var line_button := pane.find_child("Line_0", true, false) as Button
	check(line_button != null and line_button.get_theme_font_size("font_size") == 30, "the transcription's text size can be changed")
	pane.set_text_size(100)
	check(pane.text_size == 40, "text size has a ceiling")
	# Pressing a line finds it.
	line_button = pane.find_child("Line_3", true, false) as Button
	line_button.pressed.emit()
	check(pane.canvas.highlight == letter.faces[0].lines[3].region, "pressing a transcribed line shows where it is written")
	# Frames are kept per face.
	pane.canvas.zoom_at(2.0, pane.canvas.size / 2.0)
	var z := pane.canvas.zoom
	pane.select_face(&"outside")
	check(is_equal_approx(pane.canvas.zoom, 1.0), "another face opens at its own frame")
	pane.select_face(&"page")
	check(is_equal_approx(pane.canvas.zoom, z), "turning back returns to the same detail")
	pane.release()
	pane.queue_free()
	cache.queue_free()
	await process_frame


# --- Studio -----------------------------------------------------------------------

func _studio() -> ExamStudio:
	var studio := (load(STUDIO) as PackedScene).instantiate() as ExamStudio
	root.add_child(studio)
	await process_frame
	await process_frame
	return studio


func _test_studio_comparison_and_context() -> void:
	var studio: ExamStudio = await _studio()
	check(studio.specimens.size() >= 6, "the studio lists every specimen")
	studio.show_specimen(&"test_map", &"front")
	studio.single.canvas.zoom_at(2.5, studio.single.canvas.size * 0.4)
	studio.single.canvas.frame_settled.emit()
	var ctx := studio.single.get_context()
	var zoom := studio.single.canvas.zoom
	var center := studio.single.canvas.center
	studio.open_comparison()
	await process_frame
	check(studio.comparing and studio.left.visible and studio.right.visible, "Compare shows two sides")
	check(studio.left.specimen.id == &"test_map" and is_equal_approx(studio.left.canvas.zoom, zoom),
		"the left side starts with what was being examined, as it was")
	check(studio.right.specimen != null and studio.right.specimen.id != &"test_map", "the right side starts with another source")
	# Sides are independent.
	var right_zoom := studio.right.canvas.zoom
	studio.left.canvas.zoom_in()
	check(is_equal_approx(studio.right.canvas.zoom, right_zoom), "zooming one side leaves the other alone")
	studio.open_picker(studio.right)
	var pick := studio.find_child("Pick_test_photograph_back", true, false) as Button
	check(pick != null, "the picker offers each face of each source")
	pick.pressed.emit()
	check(studio.right.specimen.id == &"test_photograph" and studio.right.face_id == &"back", "choosing a source changes only that side")
	check(studio.left.specimen.id == &"test_map", "the other side keeps its source")
	# The same source twice.
	studio.open_picker(studio.right)
	(studio.find_child("Pick_test_map_back", true, false) as Button).pressed.emit()
	check(studio.right.specimen.id == &"test_map" and studio.left.specimen.id == &"test_map", "a source can be compared with itself")
	studio.open_picker(studio.right)
	(studio.find_child("KeepButton", true, false) as Button).pressed.emit()
	check(studio.right.face_id == &"back" and not studio._picker.visible, "Keep closes the picker without a change")
	# F6 switches the active side.
	studio.set_active(studio.left)
	var f6 := InputEventKey.new()
	f6.keycode = KEY_F6
	f6.pressed = true
	studio._unhandled_input(f6)
	check(studio.active == studio.right, "F6 switches the active side")
	studio.close_comparison()
	await process_frame
	check(not studio.comparing and studio.single.visible, "closing the comparison returns to one view")
	check(studio.single.specimen.id == ctx.specimen and studio.single.face_id == ctx.face, "the same object and face are shown again")
	check(is_equal_approx(studio.single.canvas.zoom, zoom) and studio.single.canvas.center.is_equal_approx(center), "at the same frame")
	studio.open_comparison()
	check(studio.right.specimen.id == &"test_map" and studio.right.face_id == &"back", "comparing again, the right side is as it was left")
	var esc := InputEventAction.new()
	esc.action = &"ui_cancel"
	esc.pressed = true
	studio._unhandled_input(esc)
	check(not studio.comparing, "Escape closes the comparison")
	# Treatments change the surround, never the image.
	for t in studio.treatments:
		studio.set_treatment(t.key)
		check(not studio.single.canvas.evidence_material_active(), "%s leaves the object unfiltered" % t.name)
	check(not studio.diagnostics_text().is_empty(), "diagnostics describe the view")
	studio.queue_free()
	await process_frame


func _click(at: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = at
	e.global_position = at
	if pressed:
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else 0
	root.push_input(e)


func _move(at: Vector2, held := true) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(e)


func _touch(index: int, at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = at
	e.pressed = pressed
	root.push_input(e)


func _touch_drag(index: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = at
	root.push_input(e)


func _test_input() -> void:
	var studio: ExamStudio = await _studio()
	studio.show_specimen(&"test_letter", &"page")
	await process_frame
	var c := studio.single.canvas
	var mid := c.get_global_rect().get_center()
	# A tap (press and release in place) looks closer.
	_click(mid, true)
	_click(mid, false)
	check(c.zoom > 1.2, "a tap on the object looks closer")
	check(c.has_focus(), "pressing the object gives it keyboard focus")
	# A drag moves the image.
	var before := c.center
	_click(mid, true)
	for i in 6:
		_move(mid + Vector2(-20 * (i + 1), -10 * (i + 1)))
	_click(mid + Vector2(-120, -60), false)
	check(not c.center.is_equal_approx(before), "dragging moves the object")
	# The wheel zooms at the pointer.
	var z := c.zoom
	_click(mid, true, MOUSE_BUTTON_WHEEL_UP)
	check(c.zoom > z, "the wheel zooms in")
	# Two fingers pinch; the release is not a tap.
	c.fit()
	_touch(0, mid - Vector2(40, 0), true)
	_touch(1, mid + Vector2(40, 0), true)
	for i in 5:
		_touch_drag(1, mid + Vector2(40 + 30 * (i + 1), 0))
	var pinched := c.zoom
	_touch(1, mid + Vector2(190, 0), false)
	_touch(0, mid - Vector2(40, 0), false)
	check(pinched > 1.5, "spreading two fingers zooms in (got %.2f)" % pinched)
	check(is_equal_approx(c.zoom, pinched), "ending a pinch does not also tap")
	# Keys: + - 0 and the arrows, on the active pane.
	c.fit()
	for key: Key in [KEY_EQUAL]:
		var e := InputEventKey.new()
		e.keycode = key
		e.pressed = true
		root.push_input(e)
	check(c.zoom > 1.0, "the + key looks closer")
	var k0 := InputEventKey.new()
	k0.keycode = KEY_0
	k0.pressed = true
	root.push_input(k0)
	check(is_equal_approx(c.zoom, 1.0), "0 fits the whole face")
	var kr := InputEventKey.new()
	kr.keycode = KEY_R
	kr.pressed = true
	root.push_input(kr)
	check(c.zoom > 1.0, "R restores the frame before fitting")
	# The magnifier: pressing puts it under the pointer, dragging carries it, the image
	# stays still (the same for a finger as for a mouse).
	studio.single.tool_button("loupe").button_pressed = true
	check(c.loupe_on, "the magnifier switches on")
	var frame := [c.zoom, c.center]
	_click(mid, true)
	_move(mid + Vector2(80, 40))
	_click(mid + Vector2(80, 40), false)
	check(c.loupe_at.distance_to(c.get_global_transform().affine_inverse() * (mid + Vector2(80, 40))) < 1.0, "dragging carries the magnifier")
	check(is_equal_approx(c.zoom, frame[0]) and c.center.is_equal_approx(frame[1]), "moving the magnifier leaves the object where it is")
	_move(mid + Vector2(-50, 0), false)
	check(c.loupe_at.distance_to(c.get_global_transform().affine_inverse() * (mid + Vector2(-50, 0))) < 1.0, "the magnifier follows a hovering mouse")
	studio.single.tool_button("loupe").button_pressed = false
	# Buttons are large enough to touch.
	for b: Button in [studio.single.tool_button("fit"), studio.single.tool_button("zoom_in"), studio.single.tool_button("loupe"),
			studio.single.face_button(&"page")]:
		check(b.get_combined_minimum_size().y >= ExamPane.MIN_TOUCH and b.get_combined_minimum_size().x >= ExamPane.MIN_TOUCH,
			"%s is at least %d units square" % [b.text, ExamPane.MIN_TOUCH])
	# Face buttons turn the object over.
	studio.single.face_button(&"outside").pressed.emit()
	check(studio.single.face_id == &"outside", "a face button turns the object over")
	studio.queue_free()
	await process_frame


func _test_layouts() -> void:
	var studio: ExamStudio = await _studio()
	studio.forced_layout = "compact"
	studio._update_layout()
	await process_frame
	check(studio.compact and not studio._sidebar.visible and studio._specimen_menu.visible, "compact: the list becomes a menu")
	check(not studio.single.notes_docked and studio.single.tool_button("text").visible, "compact: notes become a drawer opened with Text")
	studio.single.tool_button("text").button_pressed = true
	check(studio.single.notes_panel().visible, "the Text drawer opens")
	studio.open_comparison()
	studio.set_compare_focus(2)
	check(not studio.left.visible and studio.right.visible and studio.active == studio.right, "compact comparison can focus one side")
	studio.set_compare_focus(0)
	check(studio.left.visible and studio.right.visible, "and show both again")
	studio.close_comparison()
	studio.forced_layout = "wide"
	studio._update_layout()
	check(not studio.compact and studio._sidebar.visible and studio.single.notes_docked, "wide: list and notes beside the object")
	get_root().content_scale_factor = 1.0
	studio.queue_free()
	await process_frame


# --- Pixels (needs a display) --------------------------------------------------------

func _test_pixels() -> void:
	if DisplayServer.get_name() == "headless":
		_skipped.append("pixel integrity (needs a display: run under xvfb-run)")
		return
	var studio: ExamStudio = await _studio()
	studio.forced_layout = "wide"
	studio._update_layout()
	for case: Array in [[&"test_letter", &"page", "res://specimens/test_letter/page.png"],
			[&"test_photograph", &"front", "res://specimens/test_photograph/front.jpg"],
			[&"test_coin", &"obverse", "res://specimens/test_coin/obverse.png"]]:
		studio.show_specimen(case[0], case[1])
		for i in 200:
			if studio.single.is_showing_full_texture():
				break
			await process_frame
		var source := Image.load_from_file(ProjectSettings.globalize_path(case[2]))
		source.convert(Image.FORMAT_RGB8)
		for t in studio.treatments:
			studio.set_treatment(t.key)
			var diff: float = await _screen_vs_source(studio.single.canvas, source)
			check(diff < 2.0, "%s/%s under %s: screen matches the image at 1:1 (mean difference %.2f of 255)" % [case[0], case[1], t.name, diff])
		studio.single.canvas.set_wash(true)
		var washed: float = await _screen_vs_source(studio.single.canvas, source)
		check(washed > 8.0, "the atmospheric filter visibly alters the evidence (mean difference %.2f)" % washed)
		studio.single.canvas.set_wash(false)
	studio.queue_free()
	await process_frame


## Frames the canvas at exactly one screen pixel per image pixel on whole pixels, then
## compares a block of the screen with the same block of the image.
func _screen_vs_source(c: ExamCanvas, source: Image) -> float:
	var spc := c._screen_per_canvas()
	c.zoom = 1.0 / (c.fit_scale() * spc)
	c.center = Vector2(0.5, 0.5)
	c._clamp()
	var rect := c.image_rect()
	var origin := (rect.position * spc).floor() / spc
	c.center = (c.size / 2.0 - origin) / rect.size
	c._redraw()
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	shot.convert(Image.FORMAT_RGB8)
	var screen_origin := (c.get_global_transform_with_canvas() * c.image_rect().position) * root.get_final_transform().get_scale().x
	var block := Rect2i(Vector2i(c.get_global_rect().get_center() * root.get_final_transform().get_scale().x) - Vector2i(48, 48), Vector2i(96, 96))
	var total := 0.0
	for y in range(block.position.y, block.end.y):
		for x in range(block.position.x, block.end.x):
			var sp := Vector2i(roundi(x - screen_origin.x), roundi(y - screen_origin.y))
			var a := shot.get_pixel(x, y)
			var b := source.get_pixelv(sp)
			total += (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) / 3.0
	return total / (block.size.x * block.size.y) * 255.0


# --- Helpers ----------------------------------------------------------------------

func _list_user() -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open("user://")
	if d:
		for f in d.get_files():
			out.append(f)
		for f in d.get_directories():
			if "user://".path_join(f) != SCRATCH:
				out.append(f + "/")
	out.sort()
	return out


func _remove_dir(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	for sub in d.get_directories():
		_remove_dir(path.path_join(sub))
	DirAccess.remove_absolute(path)
