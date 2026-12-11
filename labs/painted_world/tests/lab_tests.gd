extends SceneTree
## Headless checks for Production Laboratory 001. No test framework:
##
##   godot --headless --path labs/painted_world --script res://tests/lab_tests.gd
##
## Exit code 0 when every check passes. Input checks push synthesized mouse and touch
## events through the window, so they cover routing (what receives a press), not just
## method calls. They cannot judge how anything looks; that needs a person at a screen.

const ROOM := "res://room/room.json"
const BASE_SIZE := Vector2i(1600, 1000)

var _checks := 0
var _failures: PackedStringArray = []
var lab: PwLab


func _initialize() -> void:
	PwLab.walk_seconds = 0.0
	_run.call_deferred()


func check(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(what)
		printerr("FAIL: ", what)


func _run() -> void:
	await process_frame
	root.size = BASE_SIZE
	_test_contract()
	_test_validator_catches_mistakes()
	await _start_lab()
	await _test_alpha_input_and_overlap()
	await _test_occlusion_and_visitor()
	await _test_touch()
	_test_lighting()
	_test_viewpoints_share_state()
	await _test_swap_without_code()
	await _test_compare_and_overlays()
	_test_isolation()
	print("%d checks, %d failed" % [_checks, _failures.size()])
	quit(0 if _failures.is_empty() else 1)


func _test_contract() -> void:
	var c := PwRoomContract.load_room(ROOM)
	check(c.ok(), "room contract validates:\n" + c.report())
	check(c.view_ids().size() >= 2, "at least two viewpoints")
	check(c.conditions() == ["day", "twilight", "night"], "three lighting conditions")
	check(c.plate_path("seated", "night", false).ends_with("plate_night_lamp_off.png"), "lamp-specific night plate chosen when the lamp is off")
	check(c.plate_path("seated", "night", true).ends_with("plate_night.png"), "ordinary night plate when the lamp is on")
	var broken := PwRoomContract.load_room(ROOM, "res://room/swap_broken_example.json")
	check(broken.error_count() == 2, "broken swap: two errors, got\n" + broken.report())
	check(broken.report().contains("is 180x300, the contract says 200x280"), "wrong-size art is named with both sizes")
	check(broken.report().contains("file not found: art/alternates/no_such_letter.png"), "missing art is named")


## Each mistake an artist or integrator could make, applied to a copy of the room data.
func _test_validator_catches_mistakes() -> void:
	var cases := {
		"no plate for 'twilight'": func(d: Dictionary) -> void: d.views.seated.plates.erase("twilight"),
		"no variant for state 'open'": func(d: Dictionary) -> void: _layer(d, "seated", "book").variants.erase("open"),
		"is meant to hide slot 'chair' but its z 31": func(d: Dictionary) -> void: _layer(d, "seated", "chair_arms").z = 31,
		"z 42 already used": func(d: Dictionary) -> void: _layer(d, "seated", "letter").z = 42,
		"route slot 'threshold' not declared": func(d: Dictionary) -> void: d.views.door.slots.erase("threshold"),
		"anchor (3000.0, 690.0) outside the canvas": func(d: Dictionary) -> void: d.views.seated.slots.chair.anchor = [3000, 690],
		"has an action but no hit region": func(d: Dictionary) -> void: _layer(d, "seated", "inkwell").hit = "none",
		"pivot (130.0, 900.0) lies outside": func(d: Dictionary) -> void: d.characters.visitor.poses.seated.pivot = [130, 900],
		"object 'globe' is not in the objects table": func(d: Dictionary) -> void: _layer(d, "seated", "inkwell").object = "globe",
		"requires 'lamp:bright' names no object state": func(d: Dictionary) -> void: d.views.seated.masks[1].requires = "lamp:bright",
	}
	var base := PwRoomContract.load_room(ROOM)
	for expected: String in cases:
		var c := PwRoomContract.new()
		c.root_dir = base.root_dir
		c.data = base.data.duplicate(true)
		cases[expected].call(c.data)
		c._validate()
		check(c.report().contains(expected), "validator reports '%s'; got:\n%s" % [expected, c.report()])


func _layer(d: Dictionary, view_id: String, id: String) -> Dictionary:
	for l: Dictionary in d.views[view_id].layers:
		if l.id == id:
			return l
	return {}


func _start_lab() -> void:
	lab = load("res://lab/lab_main.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	check(lab.contract.ok(), "lab loads a valid room")
	check(lab.views.size() == 1, "one view in single mode")


func _rv() -> PwRoomView:
	return lab.views[0]


func _screen(canvas_pt: Vector2, view_index := 0) -> Vector2:
	var svc := lab.views[view_index].get_viewport().get_parent() as SubViewportContainer
	var r := svc.get_global_rect()
	return r.position + canvas_pt * r.size / lab.contract.canvas()


func _click(canvas_pt: Vector2, view_index := 0) -> void:
	var p := _screen(canvas_pt, view_index)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = p
		e.global_position = p
		root.push_input(e)
	await process_frame


func _tap(canvas_pt: Vector2) -> void:
	var p := _screen(canvas_pt)
	for pressed in [true, false]:
		var e := InputEventScreenTouch.new()
		e.pressed = pressed
		e.position = p
		root.push_input(e)
	await process_frame


## A canvas point inside layer a's bounds where a is transparent and layer b is opaque.
func _see_through(rv: PwRoomView, a: String, b: String) -> Vector2:
	var na := rv.layer_node(a)
	var nb := rv.layer_node(b)
	var ia := na.texture.get_image()
	var ib := nb.texture.get_image()
	for y in range(0, ia.get_height(), 2):
		for x in range(0, ia.get_width(), 2):
			if ia.get_pixel(x, y).a > 0.1:
				continue
			var p := na.position + Vector2(x, y)
			var q := Vector2i(p - nb.position)
			if Rect2i(Vector2i.ZERO, ib.get_size()).has_point(q) and ib.get_pixelv(q).a > 0.9:
				return p
	return Vector2(-1, -1)


func _test_alpha_input_and_overlap() -> void:
	var rv := _rv()
	var letter := rv.layer_node("letter")
	var book := rv.layer_node("book")
	check(letter.z_index > book.z_index, "the letter lies over the book")
	check(Rect2(letter.position, letter.texture.get_size()).intersects(Rect2(book.position, book.texture.get_size())), "letter and book overlap on the desk")
	# Opaque middle of the letter, by mouse through the real window.
	await _click(letter.position + Vector2(120, 60))
	check(lab.reading_open == "letter", "clicking the letter opens it for reading")
	lab.close_panel()
	# A transparent corner of the letter's rectangle over the book reaches the book.
	var through := _see_through(rv, "letter", "book")
	check(through.x >= 0, "found a transparent corner of the letter over the book")
	await _click(through)
	check(lab.last_hit.get("id") == "book", "a click through the letter's transparent corner reaches the book, got %s" % [lab.last_hit])
	check(lab.state.state_of("book") == "open", "the book opened")
	lab.close_panel()
	await _click(rv.layer_node("book").position + Vector2(90, 100))
	check(lab.state.state_of("book") == "closed", "clicking the open book closes it")
	# Drawer: a variant with a different picture under the same object.
	var drawer_tex := rv.layer_node("drawer").texture
	await _click(rv.layer_node("drawer").position + Vector2(210, 80))
	check(lab.state.state_of("desk") == "open", "the drawer opens")
	check(rv.layer_node("drawer").texture != drawer_tex, "the open drawer shows its open variant")
	await _click(rv.layer_node("drawer").position + Vector2(210, 80))
	check(lab.state.state_of("desk") == "closed", "the drawer closes")
	# Plain wall: nothing.
	await _click(Vector2(1700, 300))
	check(lab.last_hit.is_empty(), "the wall is not interactive")


func _test_occlusion_and_visitor() -> void:
	var rv := _rv()
	var slots: Dictionary = lab.contract.view("seated").slots
	# Outside, the closed door hides the visitor (door leaf z 10 over slot z 8).
	lab.state.set_visitor(0.0)
	check(rv.visitor_node().visible and rv.visitor_node().z_index < rv.layer_node("door_leaf").z_index, "a visitor outside is drawn behind the door leaf")
	check(rv.hit_at(Vector2(slots.outside.anchor[0], slots.outside.anchor[1] - 150)).get("id") == "door", "the closed door, not the visitor behind it, takes the press")
	lab.state.set_visitor(-1.0)
	lab.bring_visitor_in()
	await process_frame
	check(lab.state.visitor_progress == 3.0 and lab.state.state_of("door") == "closed", "the visitor arrives at the chair and the door closes behind them")
	var v := rv.visitor_node()
	check(v.visible and v.texture.get_size() == Vector2(260, 470), "seated pose in the chair")
	check(v.z_index > rv.layer_node("chair_back").z_index and v.z_index < rv.layer_node("chair_arms").z_index and v.z_index < rv.layer_node("desk").z_index, "seated visitor between chair back and arms/desk")
	var anchor := Vector2(slots.chair.anchor[0], slots.chair.anchor[1])
	# A point where the visitor's art is opaque but only the (inert) desk is in front.
	var lower := Vector2(-1, -1)
	var vimg := v.texture.get_image()
	var desk_top: float = rv.layer_node("desk").position.y
	for y in range(vimg.get_height() - 1, 0, -3):
		for x in range(0, vimg.get_width(), 3):
			var p: Vector2 = v.position + (Vector2(x, y) + v.offset) * v.scale
			if p.y > desk_top + 4 and vimg.get_pixel(x, y).a > 0.9 and _alpha_at(rv, "letter", p) < 0.1 and _alpha_at(rv, "book", p) < 0.1:
				lower = p
				break
		if lower.x >= 0:
			break
	check(lower.x >= 0, "part of the seated visitor lies behind the desk")
	check(rv.hit_at(lower).is_empty(), "the desk hides that part of the visitor from input too")
	await _click(anchor + Vector2(0, -240))  # the face
	check(lab.reading_open == "visitor", "pressing the seated visitor's face opens the portrait")
	check(lab.state.view == "seated", "the portrait is an overlay, the view is unchanged")
	lab.send_visitor_out()
	await process_frame
	check(not lab.state.visitor_present() and lab.state.state_of("door") == "closed" and lab.reading_open == "", "the visitor leaves, the door closes, the portrait closes")
	# Mid-arrival: in the doorway the frame cut from the plate overlaps the figure.
	lab.state.set_visitor(1.0)
	check(rv.visitor_node().z_index < rv.layer_node("door_frame_cut").z_index, "in the doorway the visitor is behind the door frame occluder")
	lab.state.set_visitor(2.0)
	check(rv.visitor_node().z_index > rv.layer_node("door_frame_cut").z_index, "over the threshold they are in front of it")
	lab.state.set_visitor(-1.0)


func _alpha_at(rv: PwRoomView, layer: String, p: Vector2) -> float:
	var n := rv.layer_node(layer)
	var q := Vector2i(p - n.position)
	var img := n.texture.get_image()
	return img.get_pixelv(q).a if Rect2i(Vector2i.ZERO, img.get_size()).has_point(q) else 0.0


func _test_touch() -> void:
	var rv := _rv()
	var ink := rv.layer_node("inkwell")
	var beside := ink.position + Vector2(ink.texture.get_width() + 8, ink.texture.get_height() * 0.7)
	check(rv.hit_at(beside).is_empty(), "the point beside the inkwell misses by mouse")
	lab.close_panel()
	await _tap(beside)
	check(lab.last_hit.get("id") == "inkwell" and lab.reading_open == "inkwell", "a touch just beside the inkwell reaches it (touch slop)")
	lab.close_panel()
	await _tap(rv.layer_node("lamp").position + Vector2(100, 60))
	check(lab.state.lamp_on(), "a tap on the lamp lights it")
	await _tap(rv.layer_node("lamp").position + Vector2(100, 60))
	check(not lab.state.lamp_on(), "a second tap puts it out")


func _lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


func _test_lighting() -> void:
	var rv := _rv()
	var s := lab.state
	s.set_treatment(PwRoomState.TREATMENT_PLATES)
	s.set_condition("day")
	var day_plate := rv.plate_texture()
	s.set_condition("night")
	check(rv.plate_texture() != day_plate, "A: night swaps in another painted plate")
	check(rv.mask_node("lamp_pool").modulate.a == 0.0, "A: no compositing masks; light is painted")
	var dark_plate := rv.plate_texture()
	s.set_state("lamp", "on")
	check(rv.plate_texture() != dark_plate, "A: lighting the lamp at night needs (and gets) the lamp-lit plate")
	s.set_treatment(PwRoomState.TREATMENT_COMPOSITE)
	check(rv.plate_texture() == day_plate, "B: the day plate is the only plate")
	check(_lum(rv.layer_node("door_leaf").modulate) < 0.5, "B: the room is tinted down at night")
	check(rv.mask_node("lamp_pool").modulate.a > 0.3, "B: the lamp's light mask is on with the lamp")
	s.set_state("lamp", "off")
	check(rv.mask_node("lamp_pool").modulate.a == 0.0, "B: and off without it")
	var floor_v: float = lab.contract.data.lighting.evidence_floor
	for t in [PwRoomState.TREATMENT_PLATES, PwRoomState.TREATMENT_COMPOSITE]:
		s.set_treatment(t)
		for c in ["day", "twilight", "night"]:
			s.set_condition(c)
			var m := rv.layer_node("letter").modulate
			check(minf(m.r, minf(m.g, m.b)) >= floor_v - 0.001, "%s/%s: the letter keeps the legibility floor" % [t, c])
	lab.show_reading("letter")
	check(lab._panel.modulate == Color.WHITE and lab._panel.get_parent() == lab, "the reading panel is outside the lit room, never darkened")
	lab.close_panel()
	s.set_condition("day")
	s.set_treatment(PwRoomState.TREATMENT_PLATES)


func _test_viewpoints_share_state() -> void:
	var rv := _rv()
	var s := lab.state
	s.set_state("lamp", "on")
	s.set_view("door")
	check(rv.layer_node("lamp").texture.get_size() == Vector2(150, 210), "the door view draws its own art for the lamp")
	check(rv.layer_node("lamp").texture == rv.texture("art/props/lamp_side_on.png"), "and shows it lit, as it was left at the desk")
	check(rv.layer_node("letter") == null, "the letter is not in the door view")
	s.set_visitor(1.0)
	check(rv.visitor_node().visible and rv.visitor_node().scale.x > 1.0, "a visitor in the doorway is seen, larger, from the door view")
	s.set_visitor(3.0)
	check(not rv.visitor_node().visible, "the seated visitor is off-picture from the door view (declared null)")
	s.set_visitor(-1.0)
	s.set_state("lamp", "off")
	s.set_view("seated")


func _test_swap_without_code() -> void:
	var rv := _rv()
	var before := rv.layer_node("lamp").texture.get_image().get_pixel(100, 40)
	var plate_before := rv.plate_texture().get_image().get_pixel(100, 100)
	lab.toggle_swap()
	await process_frame
	rv = _rv()
	check(lab.contract.ok() and lab.contract.replaced.size() == 3, "the supplied swap validates")
	check(rv.layer_node("lamp").texture.get_image().get_pixel(100, 40) != before, "the swapped lamp art is drawn")
	check(rv.plate_texture().get_image().get_pixel(100, 100) != plate_before, "the swapped day plate is drawn")
	await _click(rv.layer_node("lamp").position + Vector2(100, 60))
	check(lab.state.lamp_on(), "the swapped lamp is interactive with no code change")
	lab.state.set_state("lamp", "off")
	lab.toggle_swap()
	await process_frame


func _test_compare_and_overlays() -> void:
	lab.set_compare(true)
	await process_frame
	check(lab.views.size() == 2, "comparison shows two views")
	check(lab.views[0].treatment() != lab.views[1].treatment(), "with different treatments")
	check(lab.views[0].state == lab.views[1].state, "sharing one state")
	await _click(lab.views[1].layer_node("lamp").position + Vector2(100, 60), 1)
	check(lab.views[0].layer_node("lamp").texture == lab.views[0].texture("art/props/lamp_on.png"), "lighting the lamp in B lights it in A")
	lab.state.set_state("lamp", "off")
	for f in ["safe", "anchors", "hits", "order"]:
		(lab.button("overlay_" + f) as CheckButton).button_pressed = true  # the real toggles
	await process_frame
	check(lab.views[0].show_hits and lab.views[1].show_order, "overlays reach both views")
	lab.set_compare(false)


func _test_isolation() -> void:
	var lab_dir := ProjectSettings.globalize_path("res://")
	check(FileAccess.file_exists(lab_dir.path_join("../.gdignore")), "labs/.gdignore keeps the game project from importing the lab")
	check(FileAccess.file_exists("res://art/.gdignore"), "art is read raw, not imported")
