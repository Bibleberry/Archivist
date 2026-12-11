class_name TownMapTests
extends RefCounted
## Build 020 (issue #57): finding the way on the town plan.
##
## Rules: heard of / established / visitable kept apart; nothing about an unestablished
## place in the UI; directions consultable verbatim; wrong positions answered alike,
## leaving only a pencil mark and costing nothing; established markers at the authored
## spot, not the click; transfer only where the author allows; closed places known but
## not visitable; home always reachable; idempotent actions; saves round-trip and
## impossible saves refused; content validation. Scene checks push real mouse, touch
## and key events through the viewport at the base size and at 800x360. They cannot
## prove how the plan looks or feels on a device.

const MAP := "res://content/town/town_demo.json"
const HOST := "res://content/town/demo_host.json"
const FIXTURES := "res://tests/fixtures/town/"
const OFFICE := &"loc_town_office"
const COURTHOUSE := &"loc_town_courthouse"
const COOPERAGE := &"loc_town_cooper_shop"
const SPRING := &"loc_town_spring_house"
const READING := &"loc_town_reading_room"
const WREN := &"dir_demo_wren_spoken"
const SKETCH := &"dir_demo_survey_sketch"
const PLAN := &"dir_demo_lyceum_plan"
const HIDDEN_WORDS: PackedStringArray = ["cooperage", "Ware", "spring house", "Spring", "reading room", "Lyceum"]
const FLAGS_OPEN := {&"demo_reading_room_open": true}

var t
var town: TownMap
var host: TownHost


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	var result := TownLoader.load_files(MAP, HOST)
	t._check(result.ok(), "the demo town plan and host load without errors: %s" % "; ".join(result.errors))
	if not result.ok():
		return
	town = result.town
	host = result.host
	_test_initial_knowledge()
	_test_heard_of_is_not_located()
	_test_sources_idempotent_and_prerequisites()
	_test_attempts()
	_test_transfer_policy()
	_test_eligibility_and_home()
	_test_save_round_trip()
	_test_impossible_saves()
	_test_save_file()
	_test_validation()
	_test_distance_uses_aspect()
	await _test_scene_walkthrough()
	await _test_markers_follow_view()
	await _test_touch_and_keyboard()
	await _test_malformed_content_in_scene()


func _ids(values: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(values)
	return result


func _knowledge() -> TownKnowledge:
	return TownKnowledge.new(town)


func _region_center(place_id: StringName) -> Vector2:
	return town.place(place_id).accept_center


# --- Rules ---------------------------------------------------------------------

func _test_initial_knowledge() -> void:
	var k := _knowledge()
	t._check(k.established_places() == _ids([OFFICE, COURTHOUSE]), "only the places known from the start are established at first")
	t._check(k.places_to_locate().is_empty(), "nothing is waiting to be located before anything is heard")
	t._check(k.location == OFFICE, "the player starts at the office")
	t._check(k.established_position(COOPERAGE) == null, "an unknown place has no position to read")
	t._check(k.travel_eligibility(COOPERAGE)["reason"] == TownKnowledge.UNKNOWN and k.travel_eligibility(COOPERAGE)["message"] == "",
		"asking about an unheard place reveals nothing, not even that it exists")


func _test_heard_of_is_not_located() -> void:
	var k := _knowledge()
	t._check(k.hear_of(COOPERAGE), "hearing a name is news once")
	t._check(not k.hear_of(COOPERAGE), "hearing it again changes nothing")
	t._check(k.is_heard_of(COOPERAGE) and not k.is_established(COOPERAGE), "a heard name is not an established position")
	t._check(k.travel_eligibility(COOPERAGE)["reason"] == TownKnowledge.NOT_ESTABLISHED, "a heard-of place cannot be travelled to")
	t._check(k.attempt(COOPERAGE, _region_center(COOPERAGE)) == TownKnowledge.Attempt.NO_DIRECTIONS,
		"even the right spot is refused without directions: a name is not the way")
	t._check(not k.is_established(COOPERAGE), "and nothing was established")
	t._check(k.attempt(SPRING, _region_center(SPRING)) == TownKnowledge.Attempt.NOT_HEARD_OF, "an unheard place cannot be attempted")


func _test_sources_idempotent_and_prerequisites() -> void:
	var k := _knowledge()
	t._check(not k.can_obtain(PLAN), "the Lyceum plan cannot be had before the cooperage is established")
	t._check(not k.obtain_source(PLAN), "and obtaining it is refused")
	t._check(k.obtain_source(WREN), "spoken directions are obtained")
	t._check(not k.obtain_source(WREN), "obtaining the same directions twice changes nothing")
	t._check(k.sources == _ids([WREN]), "the source is held once")
	t._check(k.is_heard_of(COOPERAGE) and not k.is_established(COOPERAGE), "directions make the place heard of, not established")
	t._check(k.held_sources_for(COOPERAGE) == _ids([WREN]), "the directions are found for the place")


func _test_attempts() -> void:
	var k := _knowledge()
	k.obtain_source(WREN)
	var center := _region_center(COOPERAGE)
	var far := k.attempt(COOPERAGE, Vector2(0.1, 0.9))
	var near := k.attempt(COOPERAGE, center + Vector2(0.09, 0.0))
	t._check(far == TownKnowledge.Attempt.NOT_HERE and near == TownKnowledge.Attempt.NOT_HERE,
		"a wrong spot gets the same answer near or far (no hotter or colder)")
	t._check(k.marks.size() == 2, "each wrong attempt leaves a pencil mark")
	t._check(not k.is_established(COOPERAGE), "wrong attempts establish nothing")
	t._check(k.attempt(COOPERAGE, Vector2(1.5, 0.2)) == TownKnowledge.Attempt.OUTSIDE_MAP, "a point off the plan is refused")
	for i in 20:
		k.attempt(COOPERAGE, Vector2(0.05, 0.05))
	var clicked := center + Vector2(0.02, 0.01)
	t._check(k.attempt(COOPERAGE, clicked) == TownKnowledge.Attempt.ESTABLISHED, "after many wrong tries the right spot still works: nothing was used up")
	t._check(k.established_position(COOPERAGE) == center, "the inked marker sits at the authored place, not at the player's click")
	t._check(k.established[COOPERAGE] == WREN, "the knowledge records which directions established it")
	t._check(k.attempt(COOPERAGE, clicked) == TownKnowledge.Attempt.ALREADY_ESTABLISHED, "establishing again changes nothing")
	var near_marks := k.marks.filter(func(m: Dictionary) -> bool: return TownMap.distance(m["point"], center, town.aspect()) <= town.place(COOPERAGE).accept_radius)
	t._check(near_marks.is_empty(), "pencil marks on the established spot are inked over")
	var mark_id := k.add_mark(Vector2(0.4, 0.4), "maybe")
	t._check(k.remove_mark(mark_id) and not k.remove_mark(mark_id), "a pencil mark can be rubbed out once")


func _test_transfer_policy() -> void:
	var k := _knowledge()
	k.obtain_source(WREN)
	t._check(k.transfer(WREN).is_empty(), "spoken directions cannot be copied across: they must be interpreted")
	k.obtain_source(SKETCH)
	t._check(k.transfer(SKETCH).is_empty(), "a sketch whose author asks for deduction cannot be copied across")
	t._check(k.transfer(PLAN).is_empty(), "a map not held cannot be copied")
	k.attempt(COOPERAGE, _region_center(COOPERAGE))
	t._check(k.obtain_source(PLAN), "with the cooperage established, the Lyceum plan can be had")
	t._check(k.transfer(PLAN) == _ids([READING]), "a registered map transfers its place directly, as authored")
	t._check(k.transfer(PLAN).is_empty(), "transferring twice changes nothing")
	t._check(k.attempt(SPRING, Vector2(0.9, 0.9)) == TownKnowledge.Attempt.NOT_HERE, "the sketch's place still has to be found")


func _test_eligibility_and_home() -> void:
	var k := _knowledge()
	k.obtain_source(WREN)
	k.attempt(COOPERAGE, _region_center(COOPERAGE))
	k.obtain_source(PLAN)
	k.transfer(PLAN)
	var closed := k.travel_eligibility(READING)
	t._check(not closed["eligible"] and closed["reason"] == TownKnowledge.CLOSED, "a known but closed place cannot be visited")
	t._check(closed["message"] == town.place(READING).closed_note, "the closed note is the authored one")
	t._check(k.is_established(READING), "it stays known while closed")
	t._check(not k.travel(READING), "travel to it is refused")
	t._check(k.travel_eligibility(READING, 1, [], FLAGS_OPEN)["eligible"], "when the host says it is open, it can be visited")
	t._check(k.travel(COURTHOUSE) and k.location == COURTHOUSE, "travel to an established, open place")
	t._check(k.travel_eligibility(COURTHOUSE)["reason"] == TownKnowledge.ALREADY_THERE, "no travel to where you are")
	k.return_home()
	t._check(k.location == OFFICE, "home is always reachable")
	t._check(k.travel_eligibility(OFFICE)["reason"] == TownKnowledge.ALREADY_THERE, "the office is home")


func _test_save_round_trip() -> void:
	var k := _knowledge()
	k.obtain_source(WREN)
	k.attempt(COOPERAGE, Vector2(0.9, 0.9))
	k.attempt(COOPERAGE, _region_center(COOPERAGE))
	k.obtain_source(SKETCH)
	k.add_mark(Vector2(0.3, 0.3), "spring?")
	k.travel(COOPERAGE)
	var record := k.to_dict()
	var errors: PackedStringArray = []
	var back := TownKnowledge.from_dict(town, JSON.parse_string(JSON.stringify(record)), errors)
	t._check(back != null and errors.is_empty(), "a save round-trips through JSON: %s" % "; ".join(errors))
	if back == null:
		return
	t._check(JSON.stringify(back.to_dict(), "", true) == JSON.stringify(record, "", true), "the restored knowledge saves identically:\n%s\n%s" % [JSON.stringify(back.to_dict(), "", true), JSON.stringify(record, "", true)])
	t._check(back.is_established(COOPERAGE) and back.is_established(OFFICE), "established places survive, as do places known from the start")
	t._check(back.places_to_locate() == _ids([SPRING]), "the place still to find survives")
	t._check(back.marks.size() == 1 and back.marks[0]["note"] == "spring?" and back.location == COOPERAGE, "pencil marks and the location survive")
	t._check(back.add_mark(Vector2(0.1, 0.1)) > 2, "new marks do not reuse saved IDs")


func _test_impossible_saves() -> void:
	var good := _knowledge()
	good.obtain_source(WREN)
	good.attempt(COOPERAGE, _region_center(COOPERAGE))
	var base := JSON.parse_string(JSON.stringify(good.to_dict())) as Dictionary
	var cases := {
		"another town": func(d: Dictionary) -> void: d["town"] = "townmap_other",
		"another version": func(d: Dictionary) -> void: d["version"] = 99,
		"an unknown source": func(d: Dictionary) -> void: d["sources"].append("dir_demo_nothing"),
		"established without its directions": func(d: Dictionary) -> void: d["sources"] = [],
		"established by directions that do not show it": func(d: Dictionary) -> void: d["established"] = {"loc_town_spring_house": "dir_demo_wren_spoken"},
		"a source whose requirement is not established": func(d: Dictionary) -> void: d["sources"].append("dir_demo_lyceum_plan"); d["established"] = {},
		"standing somewhere not established": func(d: Dictionary) -> void: d["location"] = "loc_town_reading_room",
		"a malformed mark": func(d: Dictionary) -> void: d["marks"] = [{"x": "left"}],
		"re-establishing a starting place": func(d: Dictionary) -> void: d["established"]["loc_town_office"] = "dir_demo_wren_spoken",
	}
	for label: String in cases:
		var data := base.duplicate(true)
		(cases[label] as Callable).call(data)
		var errors: PackedStringArray = []
		t._check(TownKnowledge.from_dict(town, data, errors) == null and not errors.is_empty(), "an impossible save is refused: %s" % label)
	var errors: PackedStringArray = []
	t._check(TownKnowledge.from_dict(town, "nonsense", errors) == null, "a save that is not an object is refused")


func _test_save_file() -> void:
	var path: String = t.save_slot("town_save")
	var k := _knowledge()
	k.obtain_source(WREN)
	t._check(TownSave.write(path, k, {&"demo_reading_room_open": true}) == OK, "the town save is written")
	var loaded := TownSave.read(path, town)
	t._check(loaded.existed and loaded.errors.is_empty() and loaded.knowledge.has_source(WREN), "and read back")
	t._check(loaded.host_flags.get("demo_reading_room_open") == true, "with the host's flags")
	t._check(not FileAccess.file_exists(path + ".tmp"), "no temporary file is left behind")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{ broken")
	file.close()
	var broken := TownSave.read(path, town)
	t._check(not broken.errors.is_empty() and broken.knowledge.sources.is_empty(), "a damaged save starts afresh and says why")
	TownSave.erase(path)
	var fresh := TownSave.read(path, town)
	t._check(not fresh.existed and fresh.errors.is_empty(), "no save is a fresh start, not an error")


func _test_validation() -> void:
	var malformed := TownLoader.load_files(FIXTURES + "town_malformed.json")
	t._check(not malformed.ok() and t._any_contains(malformed.errors, "malformed JSON"), "malformed JSON is reported")
	var missing := TownLoader.load_files(FIXTURES + "no_such_town.json")
	t._check(not missing.ok() and t._any_contains(missing.errors, "file not found"), "a missing file is reported")
	var broken := TownLoader.load_files(FIXTURES + "town_broken.json")
	var expected := {
		"Duplicate place ID loc_test_dup": "duplicate place IDs",
		"Duplicate ID dir_test_a": "duplicate source IDs",
		"Duplicate artwork feature ID street_one": "duplicate artwork IDs",
		"loc_test_outside.accept.center must lie within the map": "a region off the plan",
		"has a point outside the map": "a street off the plan",
		"Texture2D": "missing artwork image",
		"needs a label": "a nameless landmark",
		"loc_test_untaught is not known from the start and no source teaches": "a place nobody gives directions to",
		"loc_test_ghost, which is not a place": "a source bound to a missing place",
		"already known from the start": "a source teaching a starting place",
		"only a map can transfer": "transfer from spoken directions",
		"kind must be one of": "an unknown source kind",
		"overlap": "overlapping regions",
		"accept.radius must be": "a zero radius",
		"destination must be": "a malformed destination",
		"colour is not supported": "an unknown key",
	}
	t._check(not broken.ok(), "the broken plan is refused")
	for fragment: String in expected:
		t._check(t._any_contains(broken.errors, fragment) or t._any_contains(broken.errors, fragment.to_lower()),
			"validation reports %s (%s)" % [expected[fragment], fragment])
	t._check(t._any_contains(broken.errors, FIXTURES + "town_broken.json:"), "messages name their file")
	var cycle := TownLoader.load_files(FIXTURES + "town_cycle.json")
	t._check(t._any_contains(cycle.errors, "loc_test_a can never be established") and t._any_contains(cycle.errors, "loc_test_b can never be established"),
		"places whose directions require each other are reported as impossible")
	var unbound := TownLoader.load_files(FIXTURES + "town_cycle.json", FIXTURES + "host_unbound.json")
	for fragment in ["dir_test_missing, which is not a source", "loc_test_nowhere, which is not a place", "Duplicate destination ID dest_test_a",
			"travels to dest_test_b, which the host does not provide", "dir_test_a is never offered"]:
		t._check(t._any_contains(unbound.errors, fragment), "host bindings are checked: %s" % fragment)


func _test_distance_uses_aspect() -> void:
	var aspect := Vector2(3, 2)
	t._check(is_equal_approx(TownMap.distance(Vector2(0, 0), Vector2(0, 0.1), aspect), 0.1), "vertical distance in plan heights")
	t._check(is_equal_approx(TownMap.distance(Vector2(0, 0), Vector2(0.1, 0), aspect), 0.15), "horizontal distance scaled by the aspect, so regions are round")


# --- Scene ---------------------------------------------------------------------

func _demo(slot: String) -> TownMapDemo:
	TownMapDemo.save_path_override = t.save_slot(slot)
	TownMapDemo.no_save_override = false
	var demo: TownMapDemo = load("res://scenes/town/town_map_demo.tscn").instantiate()
	t.root.add_child(demo)
	await t._frames(3)
	return demo


func _free_demo(demo: TownMapDemo) -> void:
	demo.queue_free()
	TownMapDemo.save_path_override = ""
	t.root.size = t.BASE_SIZE
	await t._frames(2)


## Everything a player could read or hear in the demo: texts, tooltips, accessible names.
func _visible_words(node: Node) -> PackedStringArray:
	var words: PackedStringArray = []
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():
		return words
	for property in ["text", "tooltip_text", "accessibility_name", "accessibility_description"]:
		var value: Variant = node.get(property)
		if value is String and not (value as String).is_empty():
			words.append(value)
	for child in node.get_children():
		words.append_array(_visible_words(child))
	return words


func _spoiler_free(demo: TownMapDemo, hidden: PackedStringArray, label: String) -> void:
	var words := "\n".join(_visible_words(demo))
	var leaks: PackedStringArray = []
	for word in hidden:
		if words.contains(word):
			leaks.append(word)
	t._check(leaks.is_empty(), "%s: nothing in the UI names an unestablished place (found %s)" % [label, ", ".join(leaks)])


func _click_plan(demo: TownMapDemo, point: Vector2) -> void:
	t._click(t._to_window(demo.canvas.get_global_transform() * demo.canvas.map_to_canvas(point)))
	await t._frames(2)


func _press(demo: TownMapDemo, key: String) -> void:
	await t._frames(1)
	var found := demo.button(key)
	await t.click_visible(found)
	await t._frames(2)


func _test_scene_walkthrough() -> void:
	var demo := await _demo("town_walkthrough")
	t._check(demo.knowledge != null and demo.diagnostics().is_empty(), "the demo opens on the town plan")
	t._check(demo.canvas.marker_ids() == _ids([OFFICE, COURTHOUSE]), "only the office and courthouse have markers at first")
	_spoiler_free(demo, HIDDEN_WORDS, "at the start")
	# A click on the plan before choosing a place does nothing but say so.
	await _click_plan(demo, _region_center(COOPERAGE))
	t._check(demo.pending_point == null and demo.knowledge.marks.is_empty(), "tapping the plan with nothing to find marks nothing")

	# Spoken directions, at the courthouse.
	await _press(demo, "travel_%s" % COURTHOUSE)
	t._check(demo.knowledge.location == COURTHOUSE, "travel to the courthouse through the host adapter (real click)")
	t._check(demo.knowledge.is_heard_of(COOPERAGE) and not demo.knowledge.is_established(COOPERAGE), "the cooperage is mentioned there: heard of, not located")
	t._check(not demo.canvas.marker_ids().has(COOPERAGE), "being mentioned puts nothing on the plan")
	_spoiler_free(demo, ["spring house", "Spring", "reading room", "Lyceum"], "at the courthouse")
	await _press(demo, "obtain_%s" % WREN)
	t._check(demo.knowledge.has_source(WREN), "Mr Wren's directions are taken down")
	t._check(demo.button("obtain_%s" % WREN) == null, "they are not offered again")
	var verbatim := demo.find_child("Verbatim", true, false) as Label
	t._check(verbatim != null and verbatim.text == town.source(WREN).text, "the directions are shown in their original words")
	await _press(demo, "return_home")
	t._check(demo.knowledge.location == OFFICE, "back at the office")

	# Locate: choose, consult, try a wrong spot, recover.
	await _press(demo, "locate_%s" % COOPERAGE)
	t._check(demo.locating == COOPERAGE and demo.consulting == WREN, "choosing the place brings its directions up beside the plan")
	t._check(demo.button("establish").disabled, "nothing to establish until a spot is marked")
	await _click_plan(demo, Vector2(0.4, 0.85))
	t._check(demo.pending_point != null and demo.pending_point.distance_to(Vector2(0.4, 0.85)) < 0.01, "a click on the plan picks that spot")
	await _press(demo, "establish")
	var wrong_message: String = demo.last_message
	t._check(not demo.knowledge.is_established(COOPERAGE) and demo.knowledge.marks.size() == 1, "a wrong spot establishes nothing and leaves a pencil mark")
	t._check(not demo.canvas.marker_ids().has(COOPERAGE), "and puts no marker on the plan")
	_spoiler_free(demo, ["spring house", "reading room"], "after a wrong guess")
	await _click_plan(demo, _region_center(COOPERAGE) + Vector2(0.06, 0.06))
	await _press(demo, "establish")
	t._check(demo.last_message == wrong_message, "a near miss reads exactly like a far one")
	await _click_plan(demo, _region_center(COOPERAGE) + Vector2(0.01, 0.015))
	await _press(demo, "establish")
	t._check(demo.knowledge.is_established(COOPERAGE), "the right spot, interpreted from the directions, establishes the cooperage")
	t._check(demo.canvas.marker(COOPERAGE) != null, "the cooperage is inked on the plan")
	t._check(demo.button("locate_%s" % COOPERAGE) == null, "and is not offered for finding again")
	t._check(demo.knowledge.marks.is_empty(), "the pencilled guesses for it are rubbed out once it is found")
	demo.knowledge.add_mark(Vector2(0.9, 0.9), "picnic")
	await t._frames(1)
	demo._refresh()
	await _press(demo, "clear_marks")
	t._check(demo.knowledge.marks.is_empty(), "the player can rub out their own pencil marks")

	# Secondary map (deduce): the sketch in the office tray.
	await _press(demo, "obtain_%s" % SKETCH)
	t._check(demo.knowledge.is_heard_of(SPRING) and not demo.knowledge.is_established(SPRING), "the sketch names the spring house without placing it")
	t._check(demo.find_child("Sketch", true, false) != null, "the sketch is shown to compare with the plan")
	t._check(demo.button("transfer_%s" % SKETCH) == null, "a sketch to be interpreted offers no copying")
	await _press(demo, "locate_%s" % SPRING)
	await _click_plan(demo, _region_center(SPRING))
	await _press(demo, "establish")
	t._check(demo.knowledge.is_established(SPRING), "the spring house is established by comparing the sketch with the plan")

	# Secondary map (transfer), from the cooperage; closed place.
	await _press(demo, "travel_%s" % COOPERAGE)
	t._check(demo.knowledge.location == COOPERAGE, "travel to the newly established cooperage")
	await _press(demo, "obtain_%s" % PLAN)
	t._check(demo.knowledge.has_source(PLAN), "the Lyceum card is taken")
	await _press(demo, "transfer_%s" % PLAN)
	t._check(demo.knowledge.is_established(READING), "a registered map's place is copied onto the plan, as its author allows")
	t._check(demo.knowledge.established[READING] == PLAN, "recorded as transferred from that map")
	var go := demo.button("travel_%s" % READING)
	t._check(go != null and go.disabled and go.text.contains("closed"), "the reading room is known but closed: its travel button is disabled")
	t._check(go.tooltip_text == town.place(READING).closed_note, "and says why")
	demo.travel(READING)
	t._check(demo.knowledge.location == COOPERAGE, "travel to a closed place does not happen")

	# Restart: nothing repeated.
	var before: Dictionary = demo.knowledge.to_dict()
	await _press(demo, "restart")
	t._check(demo.knowledge.to_dict() == before, "after a restart the plan, sources, marks and location are as they were")
	t._check(demo.canvas.marker_ids().size() == 5, "all five established places are marked again")
	t._check(demo.knowledge.places_to_locate().is_empty() and demo.knowledge.sources.size() == 3, "established directions need not be repeated")
	t._check(demo.load_errors.is_empty(), "the save loaded without complaint")
	# Open the reading room (host fact), which persists too.
	await t.click_visible(demo._flag_toggle)
	await t._frames(2)
	t._check(not demo.button("travel_%s" % READING).disabled, "once open, the reading room can be visited")
	await _press(demo, "restart")
	t._check(not demo.button("travel_%s" % READING).disabled, "the host fact survives a restart")
	await _press(demo, "travel_%s" % READING)
	t._check(demo.knowledge.location == READING, "travel to the reading room")
	await _press(demo, "return_home")
	t._check(demo.knowledge.location == OFFICE, "and home again")
	await _free_demo(demo)
	# A new demo instance on the same slot is a real restart.
	var again := await _demo_on_existing("town_walkthrough")
	t._check(again.knowledge.established_places().size() == 5 and again.knowledge.location == OFFICE, "a fresh scene on the same save finds everything as it was")
	await _press(again, "reset")
	t._check(again.knowledge.established_places() == _ids([OFFICE, COURTHOUSE]), "forgetting everything restores the opening state")
	await _free_demo(again)


func _demo_on_existing(slot: String) -> TownMapDemo:
	TownMapDemo.save_path_override = "%s/%s/slot.json" % [t.TEST_SAVE_ROOT, slot]
	var demo: TownMapDemo = load("res://scenes/town/town_map_demo.tscn").instantiate()
	t.root.add_child(demo)
	await t._frames(3)
	return demo


func _marker_on_spot(demo: TownMapDemo, place_id: StringName) -> bool:
	var button := demo.canvas.marker(place_id)
	var expected := demo.canvas.map_to_canvas(town.place(place_id).position)
	return button != null and (button.position + button.size / 2.0).distance_to(expected) < 0.75


func _test_markers_follow_view() -> void:
	var demo := await _demo("town_view")
	var canvas := demo.canvas
	t._check(_marker_on_spot(demo, COURTHOUSE), "the courthouse marker sits on its spot at the fitted view")
	# Wheel zoom at a point. While the plan is smaller than the view it stays centred;
	# once it fills the view, the plan point under the pointer stays put.
	var at := canvas.map_to_canvas(Vector2(0.55, 0.45))
	_wheel(canvas, at, 6)
	await t._frames(2)
	t._check(canvas.zoom > 2.0, "the wheel zooms in (zoom %.2f)" % canvas.zoom)
	at = canvas.map_to_canvas(Vector2(0.55, 0.45))
	_wheel(canvas, at, 2)
	await t._frames(2)
	t._check(canvas.canvas_to_map(at).distance_to(Vector2(0.55, 0.45)) < 0.002, "the plan point under the pointer stays put while zooming")
	t._check(_marker_on_spot(demo, COURTHOUSE), "the marker follows the zoom")
	var before := canvas.center
	t._drag(t._to_window(canvas.get_global_transform() * (canvas.size / 2.0)), Vector2(-120, 40))
	await t._frames(2)
	t._check(canvas.center.distance_to(before) > 0.01, "dragging pans the plan")
	t._check(demo.pending_point == null, "a drag is not a pick")
	t._check(_marker_on_spot(demo, COURTHOUSE), "the marker follows the pan")
	for size: Vector2i in [Vector2i(800, 360), Vector2i(1600, 900), Vector2i(640, 900)]:
		t.root.size = size
		await t._frames(3)
		t._check(_marker_on_spot(demo, COURTHOUSE) and _marker_on_spot(demo, OFFICE), "markers stay on their spots at %s" % size)
		var round_trip := canvas.canvas_to_map(canvas.map_to_canvas(Vector2(0.3, 0.7)))
		t._check(round_trip.distance_to(Vector2(0.3, 0.7)) < 0.0001, "plan and screen coordinates invert exactly at %s" % size)
	t._check(demo._layout.vertical, "at a tall narrow window the notebook goes under the plan")
	t.root.size = Vector2i(800, 360)
	await t._frames(3)
	await t.click_visible(demo.button("fit"))
	await t._frames(2)
	t._check(is_equal_approx(canvas.zoom, 1.0), "Fit returns to the fitted zoom (%.2f)" % canvas.zoom)
	t._check(is_equal_approx(canvas.zoom, 1.0) and canvas.image_rect().size.x <= canvas.size.x + 0.5, "Fit shows the whole plan")
	await t.click_visible(demo.button("zoom_in"))
	t._check(canvas.zoom > 1.0, "the zoom-in button zooms")
	await t.click_visible(demo.button("zoom_out"))
	t._check(is_equal_approx(canvas.zoom, 1.0), "the zoom-out button zooms back")
	# A pick at a zoomed view lands on the same plan point.
	canvas.zoom_at(3.0, canvas.map_to_canvas(Vector2(0.2, 0.3)))
	await t._frames(2)
	demo.knowledge.obtain_source(WREN)
	demo.choose_place(COOPERAGE)
	await t._frames(1)
	await _click_plan(demo, Vector2(0.21, 0.31))
	t._check(demo.pending_point != null and demo.pending_point.distance_to(Vector2(0.21, 0.31)) < 0.003, "a pick while zoomed lands on the plan point under it")
	await _free_demo(demo)


func _test_touch_and_keyboard() -> void:
	var demo := await _demo("town_touch")
	demo.knowledge.obtain_source(WREN)
	demo.choose_place(COOPERAGE)
	await t._frames(2)
	var canvas := demo.canvas
	var target := Vector2(0.45, 0.7)
	var at: Vector2 = t._to_window(canvas.get_global_transform() * canvas.map_to_canvas(target))
	t._touch(at, true)
	t._touch(at, false)
	await t._frames(2)
	t._check(demo.pending_point != null and demo.pending_point.distance_to(target) < 0.01, "a finger tap picks the same spot a click does")
	# Pinch with two fingers.
	# A blank stretch of the plan (a pinch on a marker would press the marker).
	var middle: Vector2 = t._to_window(canvas.get_global_transform() * canvas.map_to_canvas(Vector2(0.22, 0.88)))
	var zoom_before := canvas.zoom
	_finger(0, middle - Vector2(40, 0), true)
	_finger(1, middle + Vector2(40, 0), true)
	_finger_drag(1, middle + Vector2(40, 0), middle + Vector2(120, 0))
	_finger(1, middle + Vector2(120, 0), false)
	_finger(0, middle - Vector2(40, 0), false)
	await t._frames(2)
	t._check(canvas.zoom > zoom_before * 1.5, "two fingers pinch to zoom (%.2f to %.2f)" % [zoom_before, canvas.zoom])
	t._check(demo.pending_point.distance_to(target) < 0.01, "a pinch is not a pick")
	t._check(_marker_on_spot(demo, OFFICE), "markers follow a pinch")
	# Keyboard: crosshair, Enter picks, Shift+arrows pan, 0 fits.
	canvas.grab_focus()
	canvas.cursor = Vector2(0.5, 0.5)
	for i in 5:
		t._key(KEY_RIGHT)
	t._key(KEY_ENTER)
	await t._frames(2)
	t._check(demo.pending_point != null and demo.pending_point.x > 0.5 and is_equal_approx(demo.pending_point.y, 0.5), "arrow keys move the crosshair and Enter picks there")
	t._key(KEY_0)
	await t._frames(1)
	t._check(is_equal_approx(canvas.zoom, 1.0), "0 fits the plan")
	t._key(KEY_EQUAL)
	t._check(canvas.zoom > 1.0, "= zooms in")
	t._key(KEY_MINUS)
	t._check(is_equal_approx(canvas.zoom, 1.0), "- zooms out")
	var marker := canvas.marker(COURTHOUSE)
	t._check(marker.focus_mode == Control.FOCUS_ALL and marker.accessibility_name.contains("Courthouse"), "an established marker is focusable and named")
	await _free_demo(demo)


func _wheel(canvas: TownMapCanvas, at: Vector2, steps: int) -> void:
	var window_at: Vector2 = t._to_window(canvas.get_global_transform() * at)
	for i in steps:
		for pressed: bool in [true, false]:
			var wheel := InputEventMouseButton.new()
			wheel.button_index = MOUSE_BUTTON_WHEEL_UP
			wheel.pressed = pressed
			wheel.factor = 1.0
			wheel.position = window_at
			wheel.global_position = window_at
			t.root.push_input(wheel)


func _finger(index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = at
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _finger_drag(index: int, from: Vector2, to: Vector2) -> void:
	for step in 4:
		var event := InputEventScreenDrag.new()
		event.index = index
		event.position = from.lerp(to, (step + 1) / 4.0)
		event.relative = (to - from) / 4.0
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _test_malformed_content_in_scene() -> void:
	TownMapDemo.no_save_override = true
	var demo: TownMapDemo = load("res://scenes/town/town_map_demo.tscn").instantiate()
	# The scene reads its content paths from the command line; point it at a broken plan.
	demo.set_meta(&"test_map_path", FIXTURES + "town_broken.json")
	t.root.add_child(demo)
	await t._frames(2)
	t._check(demo.diagnostics().contains("Duplicate place ID"), "a broken plan shows its problems instead of a half-working map")
	t._check(demo.knowledge == null, "and no knowledge is created from it")
	TownMapDemo.no_save_override = false
	demo.queue_free()
	await t._frames(1)
