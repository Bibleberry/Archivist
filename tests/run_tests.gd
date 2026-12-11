extends SceneTree
## Headless checks for the playable archive prototype. No test framework required:
##
##   godot --headless --path . --script res://tests/run_tests.gd
##
## Exits 0 when every check passes, 1 otherwise. Scene checks drive the real office
## scene with synthesized pointer events pushed through the viewport, so they cover
## GUI routing (what receives a click), not just method calls. They cannot prove how
## it looks or feels; that still needs a person at the screen.

const OFFICE_SCENE := "res://scenes/office/historian_office.tscn"
const LIBRARY := "res://content/library.json"
const BROKEN_LIBRARY := "res://tests/fixtures/library_broken.json"
const DEMO_BOOK := "res://content/books/book_demo_handling_old_books.json"
const MAP_FILE := "res://content/maps/map_demo_valley.json"
const BOOK_A := &"book_demo_handling_old_books"
const BOOK_B := &"book_demo_reading_old_maps"
const BOOK_C := &"book_demo_valley_survey_notebook"
const BOOK_D := &"book_demo_market_daybook"
const LETTER := &"book_demo_carrow_letter"
const PROFESSOR_LETTER := &"book_demo_professor_letter"
const HANDBOOK := &"book_demo_herodian_handbook"
const BIBLE := &"book_asv_1901"
const MARKS := &"book_demo_valley_marks"
const MAP_ID := &"map_demo_valley"
const BASE_SIZE := Vector2i(1152, 648)
## Every suite, in the order the full run takes them; `--only=` names them.
var SUITES := [
	["campaign", CampaignTests], ["campaign_office", CampaignOfficeTests], ["investigation", InvestigationTests], ["archive", ArchiveTests], ["office", WorkingOfficeTests],
	["encounter", HumanEncounterTests], ["scripture", ScriptureTests], ["visual", VisualObjectTests],
	["completed", CompletedWorkTests], ["comparison", ComparisonTests], ["drawers", DeskDrawerTests],
	["room", RoomTests], ["telephone", TelephoneTests], ["working", WorkingDesktopTests],
	["desk_comparison", DeskComparisonTests], ["story", StoryTests], ["archive014", WorkingArchiveTests],
	["travel", TravelTests], ["day_night", DayNightTests], ["preferences", PreferencesTests],
	["title", TitleTests], ["town_map", TownMapTests], ["interludes", InterludeTests],
	["town", TownEncounterTests], ["filing_cabinet", FilingCabinetTests], ["journal", JournalTests],
	["audio", AudioTests],
]
## Isolated persistence location for tests; removed at the end of the run.
const TEST_SAVE_ROOT := "user://test_runs"

var _checks := 0
var _failures: PackedStringArray = []
var _activations := 0
var _ordinary_slot_before := {}


func _initialize() -> void:
	# No test may touch the player's ordinary save slot: offices refuse it outright,
	# and the slot's files are compared before and after the run.
	HistorianOffice.ordinary_slot_allowed = false
	# Nor the player's preferences (Build 022): offices and workshops use a test file.
	PlayerPreferences.default_path = TEST_SAVE_ROOT + "/preferences/preferences.cfg"
	# Arrivals advance only when a test says so (ArrivalDirector.advance), so timing
	# never depends on how fast the machine runs the frames.
	ArrivalDirector.automatic_default = false
	OfficeLight.reduced_motion_default = true
	# Fades show the result at once; the fade itself is checked by the encounter tests.
	HistorianOffice.transition_seconds = 0.0
	# Turning in the room shows the new perspective at once (the slide is presentation).
	HistorianOffice.turn_seconds = 0.0
	_ordinary_slot_before = _ordinary_slot_state()
	_run.call_deferred()


func _run() -> void:
	# The headless window starts tiny; give it the project's base size so pushed
	# window coordinates and canvas coordinates coincide.
	await process_frame
	root.size = BASE_SIZE
	# `-- --only=<suite>[,<suite>…]` runs some suites (while working on them, e.g.
	# `--only=travel` or `--only=core,integration`); the full run is the check.
	var only := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.substr(7).split(",", false)
	if only.is_empty() or only.has("core"):
		_test_demo_book_loads()
		_test_missing_and_malformed_files()
		_test_schema_violations_are_all_reported()
		_test_pages_ordered_by_page_number()
		_test_touch_emulation_setting()
		_test_library_loads()
		_test_library_diagnostics()
		_test_map_validation()
		_test_workspace_state()
		_test_fit_rect()
		await _test_office_interactions()
		await _test_resize_keeps_book_reachable()
		await _test_missing_content_diagnostic()
		await _test_shelf_and_multiple_books()
		await _test_independent_positions_and_switching()
		await _test_map_view()
		await _test_map_pins_follow_resize()
		await _test_broken_library_in_office()
	for suite: Array in SUITES:
		if only.is_empty() or only.has(suite[0]):
			# Held in a variable: a temporary RefCounted would be freed at its first await.
			var tests: RefCounted = (suite[1] as GDScript).new(self)
			await tests.run()
	_finish()


func _finish() -> void:
	_check(_ordinary_slot_state() == _ordinary_slot_before, "the test run left the ordinary save slot and preferences untouched")
	_remove_tree(TEST_SAVE_ROOT)

	print("")
	if _failures.is_empty():
		print("PASS: %d checks" % _checks)
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL: " + failure)
		print("FAILED: %d of %d checks" % [_failures.size(), _checks])
		quit(1)


# --- Content loading -------------------------------------------------------------

func _test_demo_book_loads() -> void:
	var result := BookLoader.load_file(DEMO_BOOK)
	_check(result.is_ok(), "demo book loads without errors: %s" % "; ".join(result.errors))
	if not result.is_ok():
		return
	var book := result.book
	_check(book.id == &"book_demo_handling_old_books", "demo book has its stable ID")
	_check(book.page_count() == 5, "demo book has five pages")
	_check(book.pages[0].id == &"page_demo_handling_welcome", "first page is the welcome page")
	_check(book.index_of_page(&"page_demo_handling_shelving") == 4, "page index resolves by stable ID")
	_check(book.index_of_page(&"page_missing") == -1, "unknown page ID resolves to -1")
	_check(book.shelf_location == "desk", "shelf_location is read from the book")


func _test_missing_and_malformed_files() -> void:
	var missing := BookLoader.load_file("res://content/books/does_not_exist.json")
	_check(not missing.is_ok() and _any_contains(missing.errors, "not found"), "missing file is diagnosed")
	var malformed := BookLoader.parse_text("{\n  \"id\": \"book_x\",\n  oops\n}", "fixture.json")
	_check(not malformed.is_ok() and _any_contains(malformed.errors, "malformed JSON at line"),
		"malformed JSON reports a line: %s" % "; ".join(malformed.errors))
	var not_object := BookLoader.parse_text("[1, 2]", "fixture.json")
	_check(not not_object.is_ok() and _any_contains(not_object.errors, "root must be a JSON object"),
		"non-object root is diagnosed")


func _test_schema_violations_are_all_reported() -> void:
	var data := {
		"schema_version": 2,
		"id": "Book Title",
		"type": "concordance",
		"title": "",
		"cover_artwork": "res://assets/missing_cover.png",
		"pages": [
			{"id": "page_a", "page_number": 1, "heading": "A", "body": "Text",
				"linked_scripture": ["Matthew 2:22"]},
			{"id": "page_a", "page_number": 1, "heading": "B", "body": "  "},
			{"id": "not_a_page", "page_number": 0, "body": "Text"},
			"not an object",
		],
	}
	var result := BookLoader.parse_dictionary(data, "fixture.json")
	_check(not result.is_ok() and result.book == null, "invalid book is rejected")
	for expected: String in [
		"Unsupported schema_version 2", "id must be", "is not a document type",
		"title must be", "missing asset", "not a canonical reference", "\"page_a\" is duplicated",
		"page_number 1 is duplicated", "body must be", "positive integer", "pages[3] must be an object",
	]:
		_check(_any_contains(result.errors, expected), "diagnostic reported: %s" % expected)
	_check(_any_contains(result.errors, "fixture.json: "), "diagnostics name their source")
	var volume := BookLoader.parse_dictionary({"schema_version": 1, "id": "book_x", "type": "scripture_volume",
		"title": "X", "edition": "res://content/scripture/asv_1901.json",
		"pages": [{"id": "page_a", "page_number": 1, "body": "Text"}]}, "fixture.json")
	_check(_any_contains(volume.errors, "has no pages"), "a scripture volume carrying pages is rejected")
	var no_edition := BookLoader.parse_dictionary({"schema_version": 1, "id": "book_x", "type": "scripture_volume",
		"title": "X", "edition": "res://content/scripture/missing.json"}, "fixture.json")
	_check(not no_edition.is_ok() and _any_contains(no_edition.errors, "could not be used"),
		"a scripture volume whose dataset is missing is rejected, not shown empty")
	var empty := BookLoader.parse_dictionary({"schema_version": 1, "id": "book_x", "type": "letter",
		"title": "X", "pages": []}, "fixture.json")
	_check(_any_contains(empty.errors, "pages must be a non-empty array"), "empty pages rejected")


func _test_pages_ordered_by_page_number() -> void:
	var result := BookLoader.parse_dictionary({"schema_version": 1, "id": "book_x", "type": "letter",
		"title": "X", "pages": [
			{"id": "page_second", "page_number": 2.0, "heading": "", "body": "Two"},
			{"id": "page_first", "page_number": 1, "heading": "", "body": "One"},
		]}, "fixture.json")
	_check(result.is_ok(), "out-of-order pages load")
	if result.is_ok():
		_check(result.book.pages[0].id == &"page_first", "pages are displayed by page_number")


func _test_touch_emulation_setting() -> void:
	_check(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch") == true,
		"touch reaches desk objects through mouse emulation (project setting enabled)")


func _test_library_loads() -> void:
	var library := LibraryLoader.load_file(LIBRARY)
	_check(library.is_ok(), "demo library loads without errors: %s" % "; ".join(library.errors))
	_check(library.books.size() == 14, "library lists fourteen books including the night note and travel discoveries")
	var ids := {}
	var titles := {}
	for book in library.books:
		ids[book.id] = true
		titles[book.title] = true
		if book.is_scripture():
			_check(book.scripture != null and book.scripture.total_verses() == 31102, "%s holds the whole edition" % book.id)
		else:
			_check(book.page_count() >= 2, "%s has readable pages" % book.id)
	for original in [BOOK_A, BOOK_B, BOOK_C]:
		_check(library.book(original).page_count() >= 3, "%s keeps at least three pages" % original)
	_check(ids.size() == 14 and titles.size() == 14, "the library's books have distinct IDs and titles")
	_check(library.book(BOOK_A) != null and library.book(BOOK_B) != null and library.book(BOOK_C) != null
		and library.book(BOOK_D) != null and library.book(LETTER) != null,
		"books are indexed by their stable IDs, including the original demonstration book")
	_check(library.maps.size() == 2 and library.map(MAP_ID) != null and library.maps[0].id == MAP_ID,
		"library lists the demo valley map first, then the Herodian sketch map")
	var map := library.map(MAP_ID)
	if map == null:
		return
	_check(map.pins.size() >= 3, "map has at least three locations")
	_check(map.is_synthetic(), "demo map is marked as synthetic geography")
	_check(not map.artwork.is_empty() and load(map.artwork) is Texture2D, "map artwork loads as a texture")
	var pin_ids := {}
	for pin in map.pins:
		pin_ids[pin.id] = true
		_check(pin.coordinates.x >= 0.0 and pin.coordinates.x <= 1.0 and pin.coordinates.y >= 0.0
			and pin.coordinates.y <= 1.0, "%s coordinates are normalized" % pin.id)
		_check(not pin.label.is_empty() and not pin.details.is_empty(), "%s has a label and details" % pin.id)
	_check(pin_ids.size() == map.pins.size(), "pin IDs are unique within the map")
	_check(map.pin(&"loc_demo_market_town").coordinates.is_equal_approx(Vector2(0.44, 0.56)),
		"pins resolve by stable ID with their authored coordinates")


func _test_library_diagnostics() -> void:
	var broken := LibraryLoader.load_file(BROKEN_LIBRARY)
	_check(not broken.is_ok(), "broken library reports errors")
	for expected: String in [
		"Book file not found: res://content/books/book_test_missing.json",
		"lists book \"book_test_wrong_file\"", "declares \"book_demo_reading_old_maps\"",
		"lists map \"map_test_wrong_file\"", "books[3].path must be a res:// path",
	]:
		_check(_any_contains(broken.errors, expected), "library diagnostic reported: %s" % expected)
	_check(broken.books.size() == 1 and broken.book(BOOK_A) != null,
		"valid entries still load alongside broken ones")
	_check(broken.book(BOOK_B) == null and broken.book(&"book_test_wrong_file") == null and broken.maps.is_empty(),
		"a file declaring a different ID is not substituted for the listed resource")

	var manifest := LibraryLoader.parse_dictionary({"schema_version": 2, "id": "Library",
		"books": [{"id": "book_x", "path": DEMO_BOOK}, {"id": "book_x", "path": DEMO_BOOK}, "nope",
			{"id": "map_wrong_kind", "path": MAP_FILE}]}, "manifest.json")
	for expected: String in [
		"Unsupported schema_version 2", "id must be a lowercase snake_case string starting with \"library_\"",
		"\"book_x\" is listed more than once", "books[2] must be an object",
		"books[3].id must be a lowercase snake_case string starting with \"book_\"",
		"maps must be an array",
	]:
		_check(_any_contains(manifest.errors, expected), "manifest diagnostic reported: %s" % expected)
	_check(_any_contains(manifest.errors, "manifest.json: "), "manifest diagnostics name their source")
	var missing := LibraryLoader.load_file("res://content/no_library.json")
	_check(_any_contains(missing.errors, "Library file not found"), "missing library file is diagnosed")


func _test_map_validation() -> void:
	var data := {
		"schema_version": 1,
		"id": "Valley",
		"title": " ",
		"artwork": "res://assets/maps/missing.png",
		"provenance": {"editorial_status": 3},
		"pins": [
			{"id": "loc_a", "label": "A", "coordinates": {"x": 0.5, "y": 0.5}},
			{"id": "loc_a", "label": "Again", "coordinates": {"x": 0.1, "y": 0.1}},
			{"id": "pin_b", "label": "", "coordinates": {"x": 1.5, "y": -0.1}},
			{"id": "loc_c", "label": "C", "coordinates": {"x": "0.2", "y": true}},
			{"id": "loc_d", "label": "D", "details": 7},
			"not an object",
		],
	}
	var result := MapLoader.parse_dictionary(data, "map.json")
	_check(not result.is_ok() and result.map == null, "invalid map is rejected")
	for expected: String in [
		"id must be a lowercase snake_case string starting with \"map_\"", "title must be",
		"artwork must be an imported Texture2D resource", "editorial_status must be a string",
		"\"loc_a\" is duplicated within this map", "starting with \"loc_\"", "label must be",
		"coordinates.x must be a number from 0 to 1 (found 1.5)", "coordinates.y must be a number from 0 to 1 (found -0.1)",
		"coordinates.x must be a number from 0 to 1 (found \"0.2\")", "coordinates.y must be a number from 0 to 1 (found true)",
		"pin \"loc_d\": coordinates must be an object", "details must be a string", "pins[5] must be an object",
	]:
		_check(_any_contains(result.errors, expected), "map diagnostic reported: %s" % expected)
	_check(_any_contains(result.errors, "map.json: "), "map diagnostics name their source")
	var not_assets := MapLoader.parse_dictionary({"schema_version": 1, "id": "map_x", "title": "X",
		"artwork": "res://icon.svg", "pins": []}, "map.json")
	_check(_any_contains(not_assets.errors, "artwork must be null or a res://assets/ path"), "artwork outside assets is rejected")
	_check(_any_contains(not_assets.errors, "pins must be a non-empty array"), "empty pins rejected")
	var malformed := MapLoader.parse_text("{\"id\": }", "map.json")
	_check(_any_contains(malformed.errors, "malformed JSON at line"), "malformed map JSON reports a line")
	_check(_any_contains(MapLoader.load_file("res://content/maps/nope.json").errors, "Map file not found"),
		"missing map file is diagnosed")
	var placeholder := MapLoader.parse_dictionary({"schema_version": 1, "id": "map_x", "title": "X",
		"artwork": null, "pins": [{"id": "loc_corner", "label": "Corner", "coordinates": {"x": 0, "y": 1}}]}, "map.json")
	_check(placeholder.is_ok() and placeholder.map.artwork.is_empty() and not placeholder.map.is_synthetic(),
		"a map with null artwork loads for placeholder presentation")


func _test_workspace_state() -> void:
	var state := WorkspaceState.new()
	_check(state.page_for(BOOK_A) == &"" and state.pin_for(MAP_ID) == &"" and state.last_location().is_empty(),
		"fresh workspace state has no positions")
	state.remember_page(BOOK_A, &"page_a3")
	state.remember_page(BOOK_B, &"page_b2")
	state.select_pin(MAP_ID, &"loc_one")
	state.select_pin(&"map_other", &"loc_two")
	state.remember_page(BOOK_A, &"page_a4")
	_check(state.page_for(BOOK_A) == &"page_a4" and state.page_for(BOOK_B) == &"page_b2",
		"each book keeps its own page")
	_check(state.pin_for(MAP_ID) == &"loc_one" and state.pin_for(&"map_other") == &"loc_two",
		"each map keeps its own pin")
	_check(state.last_location() == {"map_id": &"map_other", "pin_id": &"loc_two"},
		"last location exposes the map and pin pair")
	state.last_location()["pin_id"] = &"tampered"
	_check(state.last_location()["pin_id"] == &"loc_two", "last location is returned as a copy")


func _test_fit_rect() -> void:
	_check(MapCanvas.fit_rect(Vector2(1000, 500), Vector2(1200, 800)).is_equal_approx(Rect2(125, 0, 750, 500)),
		"artwork is fitted by height and centred in a wide area")
	_check(MapCanvas.fit_rect(Vector2(600, 900), Vector2(1200, 800)).is_equal_approx(Rect2(0, 250, 600, 400)),
		"artwork is fitted by width and centred in a tall area")
	_check(MapCanvas.fit_rect(Vector2(0, 0), Vector2(3, 2)).size == Vector2.ZERO, "zero area yields an empty rect")


# --- Office scene: original single-book interactions (from #4) -------------------

func _test_office_interactions() -> void:
	var office := await _new_office()
	await open_board(office)
	var book := office.book_object_for(BOOK_A)
	var reader := office.reader
	var workspace := office.workspace
	_activations = 0
	book.activated.connect(func() -> void: _activations += 1)

	_check(book.visible and not reader.visible, "office starts with a visible closed book")
	_check(_inside(book.get_global_rect(), workspace.get_global_rect()), "book starts on the desk")

	# Click opens on the first page with Previous unavailable.
	_click(_centre(book))
	await _frames(1)
	_check(reader.is_open(), "click on the book opens the reader")
	_check(reader.current_page_index() == 0, "reader starts on the first page")
	_check(office.reader.get_node("%PreviousButton").disabled, "Previous is disabled on the first page")
	_check(not reader.previous_page(), "cannot go before the first page")

	# Navigate to the last page through the real buttons.
	var next_button: Button = reader.get_node("%NextButton")
	for i in 4:
		_click(_centre(next_button))
	_check(reader.current_page_index() == 4, "Next reaches the last page")
	_check(next_button.disabled, "Next is disabled on the last page")
	_click(_centre(next_button))
	_check(reader.current_page_index() == 4, "clicking disabled Next stays on the last page")
	_check(not reader.next_page(), "cannot go past the last page")
	_click(_centre(reader.get_node("%PreviousButton")))
	_check(reader.current_page_index() == 3, "Previous goes back one page")

	# Reader input must not reach the desk: dragging across where the book sits.
	var book_position := book.position
	var under_reader := _centre(book)
	_press(under_reader)
	_motion(under_reader + Vector2(150, 60))
	_release(under_reader + Vector2(150, 60))
	_check(book.position == book_position and reader.is_open(), "pointer input over the reader does not move the book")
	_check(_activations == 1, "pointer input over the reader does not activate the book")

	# Explicit Close control, then reopen at the last viewed page.
	_click(_centre(reader.get_node("%CloseButton")))
	_check(not reader.visible, "Close button closes the reader")
	_check(office.last_viewed_page_id(BOOK_A) == &"page_demo_handling_margins",
		"closing remembers the last viewed page by ID")
	_click(_centre(book))
	await _frames(1)
	_check(reader.is_open() and reader.current_page_index() == 3, "reopening returns to the last viewed page")
	_key(KEY_ESCAPE)
	_check(not reader.visible, "Escape also closes the reader")

	# Dragging moves without opening; a small wobble still counts as a tap.
	_activations = 0
	var start := book.position
	var grip := _centre(book) + Vector2(0, -40)
	_press(grip)
	_motion(grip + Vector2(60, 0))
	_motion(grip + Vector2(120, 30))
	_release(grip + Vector2(120, 30))
	_check(book.position.distance_to(start + Vector2(120, 30)) < 0.5, "dragging moves the book with the pointer")
	_check(_activations == 0 and not reader.visible, "dragging does not open the book")
	_click(_centre(book), Vector2(5, 4))
	_check(_activations == 1 and reader.is_open(), "a slightly wobbly tap still opens the book")
	reader.close()

	# Dragging can never take the book off the desk.
	var corner := _centre(book) + Vector2(0, -40)
	_press(corner)
	_motion(corner + Vector2(5000, 5000))
	_release(corner + Vector2(5000, 5000))
	_check(_inside(book.get_global_rect(), workspace.get_global_rect()), "dragging is clamped to the desk")

	# Tap/select/place alternative, then cancelling it.
	_activations = 0
	_click(_centre(book.get_node("%MoveButton")))
	await _frames(1)
	_check(workspace.is_placing(), "Move selects the book for placement")
	var target := workspace.get_global_rect().position + Vector2(300, 160)
	_click(target)
	_check(not workspace.is_placing(), "tapping the desk finishes placement")
	_check(_centre(book).distance_to(target) < 0.5, "the book is placed centred on the tapped spot")
	_check(_activations == 0 and not reader.visible, "placing does not open the book")
	var placed := book.position
	_click(_centre(book.get_node("%MoveButton")))
	await _frames(1)
	_click(_centre(workspace.get_node("%CancelPlacementButton")))
	_check(not workspace.is_placing() and book.position == placed, "Cancel leaves the book where it was")
	_click(_centre(book.get_node("%MoveButton")))
	_click(_centre(book))
	_check(not reader.visible and not workspace.is_placing(), "tapping on the book while placing places it rather than opening it")

	# One touch is handled once. Godot 4.7 delivers both the raw touch event and an
	# emulated mouse event to the control; feed real touch through Input so the
	# engine's own emulation produces the mouse events.
	_activations = 0
	_touch(_centre(book), true)
	_touch(_centre(book), false)
	_check(_activations == 1 and reader.is_open(), "a touch tap opens the book exactly once")
	reader.close()
	var touch_start := book.position
	var finger := _centre(book) + Vector2(0, -40)
	_touch(finger, true)
	_touch_drag(finger, finger + Vector2(-80, -20))
	_touch(finger + Vector2(-80, -20), false)
	_check(book.position.distance_to(touch_start + Vector2(-80, -20)) < 0.5, "a touch drag moves the book")
	_check(_activations == 1 and not reader.visible, "a touch drag does not open the book")

	# Keyboard path: focus the book and press Enter.
	book.grab_focus()
	_key(KEY_ENTER)
	_check(reader.is_open(), "Enter on the focused book opens it")
	_check(not book.has_focus(), "focus moves into the reader")
	reader.close()
	_check(book.has_focus(), "closing returns focus to the book")

	await _free(office)


func _test_resize_keeps_book_reachable() -> void:
	var office := await _new_office()
	var workspace := office.workspace
	await lay_on_desk(office, [BOOK_B, BOOK_C])
	await open_board(office)
	# Park the books in different corners (and one on top of another), then
	# shrink and reshape the window.
	var a := office.book_object_for(BOOK_A)
	var b := office.book_object_for(BOOK_B)
	var c := office.book_object_for(BOOK_C)
	_drag(_centre(a) + Vector2(0, -40), Vector2(5000, 5000))
	_drag(_centre(b) + Vector2(0, -40), Vector2(-5000, -5000))
	_drag(_centre(c) + Vector2(0, -40), _centre(a) - _centre(c))
	for window_size: Vector2i in [Vector2i(800, 360), Vector2i(2400, 1080), Vector2i(1280, 960), Vector2i(960, 432), BASE_SIZE]:
		root.size = window_size
		await _frames(2)
		for book: BookObject in [a, b, c]:
			_check(_inside(book.get_global_rect(), workspace.get_global_rect()),
				"%s stays on the desk at window size %s" % [book.content_id, window_size])
		_check(_inside(workspace.get_global_rect(), office.get_global_rect()),
			"desk stays on screen at window size %s" % window_size)
		var fixtures: Array[Control] = [office.office_window, office.wall_map, office.calendar, office.notebook_button,
			office.door, office.desk_front, office.turn_left_button, office.turn_right_button,
			office.turn_around_button]
		var all_placed := true
		var desk_clear := true
		for fixture in fixtures:
			all_placed = all_placed and fixture.visible and _inside(fixture.get_global_rect(), office.get_global_rect())
			desk_clear = desk_clear and not fixture.get_global_rect().grow(-0.5).intersects(office.desk_surface.get_global_rect())
		for button in office.board.header_buttons():
			all_placed = all_placed and _inside(button.get_global_rect(), office.get_global_rect())
			desk_clear = desk_clear and not button.get_global_rect().grow(-0.5).intersects(workspace.get_global_rect())
		_check(all_placed, "every office fixture and the board's header stay on screen at window size %s" % window_size)
		_check(desk_clear, "no fixture lies on the seated desk, and nothing of the board's header on its desk, at window size %s" % window_size)
	_check(a.get_global_rect().intersects(c.get_global_rect()), "the overlapping books still overlap after resizing")
	# The covered book is still reachable on the board: by keyboard focus, or by moving
	# what lies on top of it.
	a.grab_focus()
	_key(KEY_ENTER)
	await _frames(1)
	_check(office.reader.is_open() and office.reader.current_page().id.begins_with("page_demo_handling"),
		"after resizing, the covered book is reachable by keyboard")
	office.reader.close()
	_drag(_centre(c) + Vector2(0, -40), Vector2(-5000, 0))
	_click(_centre(a))
	await _frames(1)
	_check(office.reader.is_open() and office.reader.current_page().id.begins_with("page_demo_handling"),
		"moving the book on top uncovers the other, which then opens")
	office.reader.close()
	await _free(office)


func _test_missing_content_diagnostic() -> void:
	print("(expected 'not found' errors follow)")
	var office: HistorianOffice = load(OFFICE_SCENE).instantiate()
	office.book_path = "res://content/books/does_not_exist.json"
	root.add_child(office)
	await _frames(1)
	var diagnostics: Label = office.get_node("%DiagnosticsText")
	_check(office.get_node("%Diagnostics").visible and office.book_ids().is_empty(),
		"missing content shows a diagnostic instead of a book")
	_check(diagnostics.text.contains("does_not_exist.json"), "diagnostic names the missing file")
	_check(not office.open_book(&"book_demo_handling_old_books") and not office.reader.visible,
		"no reader opens without content")
	_check(not office.wall_map.visible and not office.open_map(), "the single-book override hangs no map")
	_click(_centre(office.get_node("%DismissDiagnosticsButton")))
	_check(not office.get_node("%Diagnostics").visible, "Continue dismisses the diagnostic")
	await _free(office)


# --- Office scene: library, shelf and several books --------------------------------

func _test_shelf_and_multiple_books() -> void:
	var office := await _new_office()
	var workspace := office.workspace
	var a := office.book_object_for(BOOK_A)
	var b := office.book_object_for(BOOK_B)
	var c := office.book_object_for(BOOK_C)
	_check(office.book_ids() == [BOOK_A, BOOK_B, BOOK_C, BOOK_D, LETTER, PROFESSOR_LETTER, HANDBOOK, MARKS, BIBLE, &"book_demo_office_notice",
		&"book_demo_night_note",
		&"book_demo_notes_town_plan", &"book_demo_notes_hall_stone", &"book_demo_mason_receipt"], "office loads the library's books in manifest order")
	_check(office.available_book_ids() == [BOOK_A, BOOK_B, BOOK_C, BOOK_D, HANDBOOK, MARKS, BIBLE],
		"the seven books available from the start (the Bible among them) are presented in order; the letter is not")
	_check(a.visible and not b.visible and not c.visible and not office.book_object_for(BOOK_D).visible,
		"only the book authored for the desk starts there")
	_check(office.spine_for(BOOK_A) == null, "no titles are shown on the wall: spines exist only in the shelf close-up")
	_check(office.bookcase.book_count() == 6 and office.bookcase.text.is_empty(),
		"the bookcase on the wall shows the six shelved books without titles")
	var cover_titles := {}
	for book: BookObject in [a, b, c]:
		cover_titles[(book.get_node("%TitleLabel") as Label).text] = true
	_check(cover_titles.size() == 3, "each book shows its own title on its cover")
	_check((a.get_node("%Cover") as Panel).get_theme_stylebox("panel") != (b.get_node("%Cover") as Panel).get_theme_stylebox("panel"),
		"books have their own cover styles")

	# The shelf close-up: every shelved book, with an outline for the one on the desk.
	await go_to(office, office.bookcase)
	_click(_centre(office.bookcase))
	await _frames(2)
	var shelf := office.shelf_view
	_check(shelf.is_open() and office.session.workspace.open_view == WorkspaceState.VIEW_SHELF,
		"pressing the bookcase opens the shelf close-up")
	_check(shelf.shown_books() == [BOOK_A, BOOK_B, BOOK_C, BOOK_D, HANDBOOK, MARKS, BIBLE], "the shelf shows every available book, the Bible included, and no letter")
	_check(office.spine_for(BOOK_A).is_on_desk() and not office.spine_for(BOOK_B).is_on_desk(),
		"spines show which books are on the desk")
	_check(shelf.spine_for(LETTER) == null and shelf.take_button(BOOK_A) == null and shelf.take_button(BOOK_B) != null,
		"a book on the desk offers no Take; a shelved book does")
	_check(_inside(shelf.close_button().get_global_rect(), office.get_global_rect()), "the shelf's way back is on screen")
	# Beside the sheet, over the wall (the sheet itself is full of the shelf's own buttons).
	_click(_centre(office.left_wall.turn_button(TurnButton.Way.LEFT)))
	_check(not b.visible and not office.reader.visible and shelf.is_open() and office.facing() == OfficeRoom.LEFT,
		"the wall beneath the shelf close-up does not react")

	# Taking books to the desk (mouse, then touch): the player stays at the shelf.
	await click_visible(shelf.take_button(BOOK_B))
	await _frames(2)
	_check(shelf.is_open() and office.facing() == OfficeRoom.LEFT and b.visible and office.session.is_on_desk(BOOK_B)
		and _inside(b.get_global_rect(), workspace.get_global_rect()),
		"Take to desk lays the book on the desk and leaves the player at the shelf")
	_check(shelf.take_button(BOOK_B) == null and office.spine_for(BOOK_B).is_on_desk() and office.spine_for(BOOK_B).disabled
		and not office.reader.visible and shelf.subtitle_text().contains("on your desk"),
		"its row now says it is on the desk, offers nothing, and taking it does not open it")
	_check(shelf.take_button(BOOK_C).has_focus(), "focus moves on to the next book that can be taken")
	var take_presses: Array[int] = [0]  # an array, because lambdas capture ints by value
	shelf.take_button(BOOK_C).pressed.connect(func() -> void: take_presses[0] += 1)
	_touch(_centre(shelf.take_button(BOOK_C)), true)
	_touch(_centre(shelf.take_button(BOOK_C)), false)
	_check(c.visible and take_presses[0] == 1 and shelf.is_open(), "a touch tap on Take retrieves its book exactly once, still at the shelf")
	_check(not a.get_global_rect().intersects(b.get_global_rect()) and not b.get_global_rect().intersects(c.get_global_rect()),
		"books come down to their own places on the desk")
	_check(office.session.desk_resources() == [BOOK_A, BOOK_B, BOOK_C], "each book lies on the desk once, the latest on top")

	# Reading from the shelf: the reader returns to the shelf, not the desk.
	await go_to(office, office.bookcase)
	_click(_centre(office.bookcase))
	await _frames(2)
	await click_visible(shelf.spine_for(BOOK_D))
	await _frames(1)
	_check(office.reader.is_open() and _reader_title(office) == "Market Office Daybook" and not shelf.visible,
		"pressing a shelved spine opens the book from the shelf")
	_check(office.reader.close_button().text == "Back to shelf" and not office.book_object_for(BOOK_D).visible,
		"a book read from the shelf stays on the shelf, and the reader says where it returns")
	_click(_centre(office.reader.close_button()))
	_check(shelf.is_open() and not office.reader.visible and office.session.workspace.open_view == WorkspaceState.VIEW_SHELF,
		"closing the reader returns to the shelf")
	_key(KEY_ESCAPE)
	_check(not office.is_at_desk() and office.facing() == OfficeRoom.LEFT and office.bookcase.has_focus(),
		"Escape leaves the shelf for the wall it stands against, focus on the bookcase")
	_key(KEY_ESCAPE)
	_check(office.is_at_desk() and office.turn_left_button.has_focus(), "Escape again returns to the chair, focus on the way back there")

	# Moving one book never moves another (on the working board).
	await open_board(office)
	var before := [a.position, b.position, c.position]
	_drag(_centre(b) + Vector2(0, -40), Vector2(-30, 20))
	_check(b.position.distance_to(before[1] + Vector2(-30, 20)) < 0.5, "a second book can be dragged")
	_check(a.position == before[0] and c.position == before[2], "dragging one book leaves the others in place")
	before = [a.position, b.position, c.position]
	_click(_centre(c.get_node("%MoveButton")))
	await _frames(1)
	_click(workspace.get_global_rect().position + Vector2(500, 150))
	_check(c.position != before[2] and a.position == before[0] and b.position == before[1],
		"placing one book with Move leaves the others in place")

	# Overlap: put C exactly on top of A, so A cannot be clicked any more.
	_click(_centre(c.get_node("%MoveButton")))
	await _frames(1)
	_click(_centre(a))
	_check(c.get_global_rect().position.is_equal_approx(a.get_global_rect().position + DeskStacking.STEP)
		and office.session.pile_of(BOOK_A) == [BOOK_A, BOOK_C], "a book placed over another snaps neatly onto it (Build 014), one step off")
	_check(office.session.desk_resources().back() == BOOK_C, "a placed book lies on top of the stack")
	_click(_centre(a))
	await _frames(1)
	_check(office.reader.is_open() and _reader_title(office) == "Survey Notebook: The Valley",
		"a click on a pile opens the book on top")
	office.reader.close()
	var pile := [a.position, c.position]
	var order := office.session.desk_resources()
	a.grab_focus()
	_key(KEY_ENTER)
	await _frames(1)
	_check(office.reader.is_open() and _reader_title(office) == "Notes on Handling Old Books",
		"the buried book can still be opened from the keyboard")
	office.reader.close()
	_check([a.position, c.position] == pile and office.session.desk_resources() == order,
		"opening the buried book moves neither book nor changes the pile")

	# Putting a book away: it leaves the desk for the shelf, and comes back where it lay.
	var b_position := b.position
	_click(_centre(b.put_away_button()))
	_check(not b.visible and not office.session.is_on_desk(BOOK_B) and office.bookcase.book_count() == 5,
		"Put away returns a book to the shelf")
	_check(office.is_at_board() and office.facing() == OfficeRoom.BOARD and not office.turn_left_button.has_focus()
		and office.board.status_text().contains("on the bookshelf"),
		"after putting a book away the player stays at the board, told where it went")
	_check(a.visible and c.visible and [a.position, c.position] == pile, "putting one book away leaves the others where they lie")
	_check(not office.retrieve_book(BOOK_B), "nothing is taken to the desk from the board: only where it is kept")
	await lay_on_desk(office, [BOOK_B])
	_check(b.visible and b.position.is_equal_approx(b_position) and office.session.desk_resources().count(BOOK_B) == 1,
		"a book taken out again returns to where it lay, once")
	await _free(office)


func _test_independent_positions_and_switching() -> void:
	var office := await _new_office()
	var reader := office.reader
	await lay_on_desk(office, [BOOK_B, BOOK_C])
	await open_board(office)
	var objects := [office.book_object_for(BOOK_A), office.book_object_for(BOOK_B), office.book_object_for(BOOK_C)]
	var positions := objects.map(func(o: BookObject) -> Vector2: return o.position)

	# Book A to its third page (via clicks), book B to its second, book C untouched.
	_click(_centre(objects[0]))
	await _frames(1)
	_click(_centre(reader.get_node("%NextButton")))
	_click(_centre(reader.get_node("%NextButton")))
	_click(_centre(reader.get_node("%CloseButton")))
	_click(_centre(objects[1]))
	await _frames(1)
	_check(_reader_title(office) == "On Reading Old Maps" and reader.current_page_index() == 0,
		"a second book opens at its own first page, not the first book's position")
	_click(_centre(reader.get_node("%NextButton")))
	_key(KEY_ESCAPE)

	# Visit the map (in the seated view) in between and choose a location.
	await back_to_chair(office)
	_click(_centre(office.wall_map))
	await _frames(2)
	_click(_centre(office.map_view.canvas().marker(&"loc_demo_north_ford")))
	_click(_centre(office.map_view.get_node("%CloseButton")))
	await _frames(1)

	_check(office.last_viewed_page_id(BOOK_A) == &"page_demo_handling_turning", "book A remembers its own page")
	_check(office.last_viewed_page_id(BOOK_B) == &"page_demo_maps_orientation", "book B remembers its own page")
	_check(office.last_viewed_page_id(BOOK_C) == &"", "an unopened book has no remembered page")
	await open_board(office)
	_click(_centre(objects[2]))
	await _frames(1)
	_check(reader.current_page_index() == 0, "an unopened book starts at its first page")
	reader.close()
	_click(_centre(objects[0]))
	await _frames(1)
	_check(_reader_title(office) == "Notes on Handling Old Books" and reader.current_page().id == &"page_demo_handling_turning",
		"after visiting another book and the map, book A reopens at its page")
	reader.close()
	_click(_centre(objects[1]))
	await _frames(1)
	_check(reader.current_page().id == &"page_demo_maps_orientation", "book B reopens at its page")
	reader.close()
	await back_to_chair(office)
	_click(_centre(office.wall_map))
	await _frames(1)
	_check(office.map_view.selected_pin() != null and office.map_view.selected_pin().id == &"loc_demo_north_ford",
		"the map reopens with its selected location")
	_check(office.map_view.canvas().marker(&"loc_demo_north_ford").selected, "the reopened map highlights that location")
	office.map_view.close()
	_check(objects.map(func(o: BookObject) -> Vector2: return o.position) == positions,
		"opening and closing books and the map moves no book")
	await _free(office)


# --- Office scene: the map ---------------------------------------------------------

func _test_map_view() -> void:
	var office := await _new_office()
	var map_view := office.map_view
	var canvas := map_view.canvas()
	var map := office.current_map()
	var selections: Array[Array] = []
	office.location_selected.connect(func(map_id: StringName, pin_id: StringName) -> void: selections.append([map_id, pin_id]))

	_check(office.wall_map.visible and office.wall_map.map_id == MAP_ID, "the library's map hangs on the wall")
	_click(_centre(office.wall_map))
	await _frames(2)
	_check(map_view.is_open(), "clicking the wall map opens the map view")
	_check((map_view.get_node("%Notice") as Label).text.contains("Invented"), "the map view marks the geography as invented")
	_check((map_view.get_node("%Details") as Label).text == MapView.EMPTY_DETAILS, "no location is selected at first")

	var labels := {}
	var image := canvas.image_rect()
	image.position += canvas.global_position
	for pin in map.pins:
		var marker := canvas.marker(pin.id)
		labels[(marker.get_node("%PinLabel") as Label).text] = true
		var expected := image.position + pin.coordinates * image.size
		_check(_centre(marker).distance_to(expected) < 0.5, "%s marker sits at its normalized coordinates" % pin.id)
		_check(marker.size.x >= 64 and marker.size.y >= 64, "%s marker is a 64-unit touch target" % pin.id)
	_check(labels.size() == map.pins.size() and labels.size() >= 3, "every location has its own visible label")

	# Selecting with the mouse.
	var market := canvas.marker(&"loc_demo_market_town")
	_click(_centre(market))
	_check(map_view.selected_pin().id == &"loc_demo_market_town" and market.selected, "clicking a location selects it")
	_check((map_view.get_node("%LocationName") as Label).text == "Market Town"
		and (map_view.get_node("%Region") as Label).text == "Valley floor"
		and (map_view.get_node("%Details") as Label).text.begins_with("The largest settlement"),
		"the selected location shows its authored label, region and details")
	_check(office.selected_location() == {"map_id": MAP_ID, "pin_id": &"loc_demo_market_town"},
		"the selection is exposed as a map and pin ID pair")
	_check(selections == [[MAP_ID, &"loc_demo_market_town"]], "location_selected reports the map and pin IDs once")
	_click(_centre(canvas.marker(&"loc_demo_watchtower")))
	_check(not market.selected and canvas.marker(&"loc_demo_watchtower").selected, "selecting another location moves the highlight")

	# Selecting with touch: handled once even though Godot also emulates a mouse click.
	selections.clear()
	var harbour := canvas.marker(&"loc_demo_lake_harbour")
	_touch(_centre(harbour), true)
	_touch(_centre(harbour), false)
	_check(selections == [[MAP_ID, &"loc_demo_lake_harbour"]], "a touch tap selects a location exactly once")

	# Nothing beneath the map reacts while it is open.
	var book := office.book_object_for(BOOK_A)
	var book_position := book.position
	_drag(_centre(office.desk_surface), Vector2(150, 60))
	_click(_centre(office.desk_surface))
	_click(_centre(office.turn_left_button))
	await _frames(2)
	_click(_centre(office.wall_map))
	_check(book.position == book_position and office.facing() == OfficeRoom.DESK and not office.board.visible
		and not office.reader.visible, "pointer input over the map view reaches nothing in the office")
	print("(two expected \"can't grab focus\" warnings follow)")
	office.turn_left_button.grab_focus()
	office.desk_surface.grab_focus()
	_check(not office.turn_left_button.has_focus() and not office.desk_surface.has_focus(), "office objects cannot take keyboard focus under the map")
	_check(not office.open_book(BOOK_A) and not office.retrieve_book(BOOK_B), "books cannot be opened or retrieved while the map is open")

	# Closing: Escape, the Close button (by touch), and focus returning to the wall map.
	_key(KEY_ESCAPE)
	_check(not map_view.visible and office.wall_map.has_focus(), "Escape closes the map and returns focus to the wall map")
	var map_presses: Array[int] = [0]
	office.wall_map.pressed.connect(func() -> void: map_presses[0] += 1)
	_touch(_centre(office.wall_map), true)
	_touch(_centre(office.wall_map), false)
	await _frames(1)
	_check(map_view.is_open() and map_presses[0] == 1, "a touch tap on the wall map opens it exactly once")
	_check(map_view.selected_pin().id == &"loc_demo_lake_harbour", "reopening keeps the last selected location")
	var close_button: Button = map_view.get_node("%CloseButton")
	_touch(_centre(close_button), true)
	_touch(_centre(close_button), false)
	_check(not map_view.visible, "the Close button closes the map by touch")
	_click(_centre(office.desk_surface))
	await _frames(1)
	_check(office.is_at_board(), "the office works normally after the map closes")
	office.reader.close()
	_check(not map_view.select_pin(&"loc_demo_north_ford"), "a closed map view accepts no selection")
	_check(office.selected_location()["pin_id"] == &"loc_demo_lake_harbour", "a refused selection changes nothing")
	await _free(office)


func _test_map_pins_follow_resize() -> void:
	var office := await _new_office()
	office.open_map()
	var canvas := office.map_view.canvas()
	var map := office.current_map()
	for window_size: Vector2i in [Vector2i(800, 360), Vector2i(2400, 1080), Vector2i(1280, 960), Vector2i(960, 432), Vector2i(800, 600), BASE_SIZE]:
		root.size = window_size
		await _frames(2)
		var image := canvas.image_rect()
		image.position += canvas.global_position
		_check(_inside(image, canvas.get_global_rect()), "map artwork fits its area at %s" % window_size)
		_check(is_equal_approx(image.size.aspect(), 1.5), "map artwork keeps its aspect ratio at %s" % window_size)
		var all_tracked := true
		for pin in map.pins:
			var expected := image.position + pin.coordinates * image.size
			all_tracked = all_tracked and _centre(canvas.marker(pin.id)).distance_to(expected) < 0.5
		_check(all_tracked, "every pin follows the artwork's transform at %s" % window_size)
		_check(_inside(office.map_view.get_node("%CloseButton").get_global_rect(), office.get_global_rect()),
			"the Close control stays on screen at %s" % window_size)
		# A real click (converted to window coordinates) still lands on the right pin.
		var target := map.pins[window_size.x % map.pins.size()]
		_click(_to_window(_centre(canvas.marker(target.id))))
		_check(office.map_view.selected_pin() != null and office.map_view.selected_pin().id == target.id,
			"clicking %s selects it at %s" % [target.id, window_size])
	office.map_view.close()
	await _free(office)


func _test_broken_library_in_office() -> void:
	print("(expected library errors follow)")
	var office: HistorianOffice = load(OFFICE_SCENE).instantiate()
	office.library_path = BROKEN_LIBRARY
	root.add_child(office)
	await _frames(2)
	var text := (office.get_node("%DiagnosticsText") as Label).text
	_check(office.get_node("%Diagnostics").visible, "a partly broken library shows a diagnostic")
	_check(text.contains("book_test_missing.json") and text.contains("book_test_wrong_file")
		and text.contains("map_test_wrong_file") and text.contains("books[3].path"),
		"the diagnostic lists every broken entry")
	_check(text.contains("nothing has been put in its place"), "the diagnostic says nothing was substituted")
	_check(office.book_ids() == [BOOK_A], "only the valid book is presented")
	_check(not office.wall_map.visible and office.current_map() == null, "a map with the wrong ID is not hung")
	_check(not office.open_book(BOOK_A), "the office stays inert while the diagnostic is shown")
	_click(_centre(office.get_node("%DismissDiagnosticsButton")))
	await open_board(office)
	_click(_centre(office.book_object_for(BOOK_A)))
	await _frames(1)
	_check(office.reader.is_open(), "after Continue, the valid book can be read")
	office.reader.close()
	await _free(office)


# --- Helpers ----------------------------------------------------------------------

## An office on the demo library. `save` is an isolated slot path (see save_slot());
## empty plays without saving, so earlier tests never leak into later ones.
func _new_office(save := "") -> HistorianOffice:
	root.size = BASE_SIZE
	var office: HistorianOffice = load(OFFICE_SCENE).instantiate()
	office.save_path = save
	root.add_child(office)
	await _frames(3)
	return office


## Rule-level shortcut for what happens through the office when a visitor is seen
## and their inquiry taken on: they arrive, are seated, and leave their question.
func take_on(session: GameSession, case_id: StringName) -> bool:
	session.announce_arrival(case_id)
	session.seat_visitor(case_id)
	return session.receive_case(case_id)


## Rule-level shortcut for a return consultation: the visitor is telephoned (if they
## are at home), arrives, is seated, and is shown the findings.
func present(session: GameSession, case_id: StringName) -> GameSession.Submission:
	if session.is_visitor_away(case_id):
		session.request_return(case_id)
	session.announce_arrival(case_id)
	session.seat_visitor(case_id)
	return session.submit_findings(case_id)


## Lets every expected visitor arrive (the office must be at the desk; from the working
## board the player first sits back, with a click). Returns how many knocked. Real time
## never runs in tests: arrivals advance only here.
func arrive_all(office: HistorianOffice) -> int:
	if office.facing() == OfficeRoom.BOARD and not office.is_modal_open():
		await back_to_chair(office)
	var count := 0
	for i in 8:
		if office.arrivals.advance(1000.0) != &"":
			count += 1
		elif office.session.next_arrival() == &"" or not office.is_at_desk():
			break
	await _frames(1)
	return count


## Turns to face the wall a fixture stands against (Build 011), with real clicks in
## window coordinates: "Back to your chair" from another wall, then the seated view's
## tab towards that wall. Nothing happens when the player already faces it.
func go_to(office: HistorianOffice, fixture: Control) -> void:
	var wall := office.wall_of_fixture(fixture)
	if office.facing() == wall:
		return
	await back_to_chair(office)
	if wall != OfficeRoom.DESK:
		_click(_to_window(_centre(office.turn_button_toward(wall))))
		await _frames(1)
	_check(office.facing() == wall and fixture.is_visible_in_tree(), "turned to %s to reach %s" % [OfficeRoom.name_of(wall), fixture.name])


## From a wall or the working board, "Back to your chair" (a real click); nothing when
## already seated.
## An encoded save as a build before travel (Build 016) would have written it: without
## the places visited, features seen, discoveries and the player's location, and with the
## content version the older save recorded (the demo content gained the travel notes).
func before_travel(encoded: Dictionary, content_version: String) -> void:
	before_world(encoded)
	for key in ["visited_locations", "seen_features", "discoveries"]:
		encoded["progress"].erase(key)
	encoded["workspace"].erase("location")
	encoded["progress"].erase("phase")
	encoded["content_version"] = content_version


func back_to_chair(office: HistorianOffice) -> void:
	if office.facing() == OfficeRoom.DESK:
		return
	var back: Button = office.board.back_button() if office.facing() == OfficeRoom.BOARD \
		else office.wall_view(office.facing()).back_button()
	_click(_to_window(_centre(back)))
	await _frames(1)
	_check(office.facing() == OfficeRoom.DESK, "\"Back to your chair\" returns to the seated view")


## Opens the working board (Build 012) with a real click on the seated view's desk:
## on `item` as drawn there when given (it is then focused on the board), else on the
## desk's near edge. Back to the chair first, from a wall.
func open_board(office: HistorianOffice, item: StringName = &"") -> void:
	if office.facing() == OfficeRoom.BOARD:
		return
	await back_to_chair(office)
	var surface := office.desk_surface
	var at := surface.get_global_rect().position + Vector2(surface.size.x * 0.5, surface.size.y - 6)
	if item != &"":
		var outline := surface.outline_of(item)
		_check(not outline.is_empty(), "%s is drawn on the seated desk" % item)
		if not outline.is_empty():
			at = surface.get_global_transform() * ((outline[0] + outline[1] + outline[2] + outline[3]) / 4.0)
	_click(_to_window(at))
	await _frames(1)
	_check(office.facing() == OfficeRoom.BOARD and office.board.is_open(), "pressing the desk opens the working board")


## Takes a book or letter to the desk through its storage close-up, with real clicks
## (converted to window coordinates): the bookcase or tray (turning to its wall first),
## then "Take to desk" (nothing if it is already on the desk). Taking moves nothing but
## the book (Build 012): the close-up stays open on its wall. Then, as the player would,
## closes it and goes back to the chair.
func take_out(office: HistorianOffice, book_id: StringName) -> void:
	var letter := office.session.home_storage(book_id) == BookData.STORAGE_CORRESPONDENCE
	await go_to(office, office.correspondence_tray if letter else office.bookcase)
	_click(_to_window(_centre(office.correspondence_tray if letter else office.bookcase)))
	await _frames(1)
	if not (office.inbox_view.is_open() if letter else office.shelf_view.is_open()):
		_check(false, "the %s close-up opens to take out %s (open: reader %s, map %s, visitor %s, notebook %s, placing %s, doorway %s)" % [
			"tray" if letter else "shelf", book_id, office.reader.is_open(), office.map_view.is_open(),
			office.visitor_view.is_open(), office.notebook.is_open(), office.workspace.is_placing(), office.doorway_view.is_open()])
		return
	var view: OfficeSheet = office.inbox_view if letter else office.shelf_view
	if not office.session.is_on_desk(book_id):
		await click_visible(view.take_button(book_id))
		await _frames(1)
		_check(office.session.is_on_desk(book_id) and view.is_open(), "Take to desk lays %s on the desk and stays at the %s" % [
			book_id, "tray" if letter else "shelf"])
	_click(_to_window(_centre(view.close_button())))
	await _frames(1)
	await back_to_chair(office)


## Lays resources on the desk for a test's setup through the office's own actions: at
## each one's storage (turning to its wall, or opening its drawer), "Take to desk", then
## back to the chair. Method calls, not clicks; the take itself is checked elsewhere.
func lay_on_desk(office: HistorianOffice, ids: Array) -> void:
	for id: StringName in ids:
		if office.session.is_on_desk(id):
			continue
		office.return_to_chair()
		match office.session.home_storage(id):
			BookData.STORAGE_BOOKSHELF:
				office.turn_to(OfficeRoom.LEFT)
				office.open_shelf()
			BookData.STORAGE_CORRESPONDENCE:
				office.turn_to(OfficeRoom.REAR)
				office.open_inbox()
			ArtifactData.STORAGE_CABINET:
				office.turn_to(OfficeRoom.RIGHT)
				office.open_cabinet()
			DeskData.STORAGE:
				office.open_desk_drawers()
				office.open_drawer(office.session.home_drawer(id))
		_check(office.retrieve_book(id), "%s is taken to the desk from where it is kept" % id)
		for view: OfficeSheet in [office.shelf_view, office.inbox_view, office.cabinet_view, office.drawer_view]:
			view.close()
		if office.drawers_view.is_open():
			office.drawers_view.close()
		office.return_to_chair()
	await _frames(1)


## Takes everything waiting in the drop box (Build 014) to its own home, opening any
## parcel first: the session's own rules, for tests whose subject is not the post.
func collect_post(session: GameSession) -> void:
	for delivery in session.drop_box_packages():
		if delivery.is_parcel():
			session.open_parcel(delivery.id)
		for resource_id in session.package_contents(delivery):
			session.take_from_drop_box(resource_id, false)


## The same through the office, with real clicks (in window coordinates): the drop box
## by the door, "Open the parcel", "Put in …" for each thing, and back to the chair.
func fetch_post(office: HistorianOffice) -> void:
	if office.facing() == OfficeRoom.BOARD:
		await back_to_chair(office)
	_click(_to_window(_centre(office.drop_box)))
	await _frames(1)
	_check(office.drop_box_view.is_open(), "the drop box by the door opens from the chair")
	for delivery in office.session.drop_box_packages():
		if delivery.is_parcel() and not office.session.is_package_open(delivery):
			await click_visible(office.drop_box_view.open_button(delivery.id))
			await _frames(1)
		for resource_id in office.session.package_contents(delivery):
			await click_visible(office.drop_box_view.home_button(resource_id))
			await _frames(1)
	_check(office.session.drop_box_packages().is_empty(), "everything in the drop box is taken to where it is kept")
	_click(_to_window(_centre(office.drop_box_view.close_button())))
	await _frames(1)


## An encoded save less what Build 014 added (save version 12): parcels opened, things
## taken out of the drop box, and what each desk entry rests on (checked to rest on
## nothing). For comparing an older save, re-encoded, with the original. Returns a copy.
## Removes what version 14 (Build 029) added to an encoded save, after checking that it
## is exactly what migrate_v13 adds to a save that had none of it: so an older save,
## migrated and written again, can be compared with its original.
func before_world(encoded: Dictionary) -> void:
	var progress: Dictionary = encoded["progress"]
	var added := SaveCodec.migrate_v13({"save_version": 13, "progress": {"applied_events": []}}, LibraryLoader.Result.new())
	for key in ["story", "opened_post", "correspondence", "calls", "encounters", "interludes", "town", "archive_records", "heard_information"]:
		if progress.has(key) and JSON.stringify(progress[key]) != JSON.stringify(added["progress"][key]):
			_check(false, "nothing of the one world is invented for an older save (%s: %s)" % [key, JSON.stringify(progress[key])])
		progress.erase(key)
	progress.erase("delivered_packages")
	encoded.erase("journal")


func without_build014(encoded: Dictionary) -> Dictionary:
	var data: Dictionary = encoded.duplicate(true)
	if data.get("progress") is Dictionary:
		data["progress"].erase("opened_parcels")
		data["progress"].erase("unpacked_resources")
	if data.get("workspace") is Dictionary and data["workspace"].get("desk") is Array:
		for entry: Variant in data["workspace"]["desk"]:
			if entry is Dictionary and entry.get("on", "") == "":
				entry.erase("on")
	return data


## Asks the visitor of `case_id` back by telephone (real clicks: to the telephone's
## wall and back to the chair), lets them arrive, answers the door and invites them in,
## so they are seated for a return consultation (or a first consultation, for a visitor
## asked to come another time).
func call_back(office: HistorianOffice, case_id: StringName) -> void:
	await go_to(office, office.telephone)
	_click(_to_window(_centre(office.telephone)))
	await _frames(1)
	await click_visible(office.telephone_view.request_button(case_id))
	_click(_to_window(_centre(office.telephone_view.close_button())))
	await _frames(1)
	await back_to_chair(office)
	await arrive_all(office)
	await answer_and_invite(office, case_id)


## Ends the day through the calendar with clicks (in window coordinates when
## `window`): closes the office for the evening (Build 013), unless it is already
## night, then begins the next day; closes the result unless `close` is false.
func advance_calendar(office: HistorianOffice, window := false, close := true) -> void:
	if office.facing() == OfficeRoom.BOARD:
		await back_to_chair(office)
	var at := func(control: Control) -> Vector2: return _to_window(_centre(control)) if window else _centre(control)
	if not office.session.is_night():
		_click(at.call(office.calendar))
		await _frames(2)
		_click(at.call(office.calendar_view.advance_button()))
		await _frames(1)
		_click(at.call(office.calendar_view.close_button()))
		await _frames(1)
	_click(at.call(office.calendar))
	await _frames(2)
	_click(at.call(office.calendar_view.advance_button()))
	await _frames(1)
	if close:
		_click(at.call(office.calendar_view.close_button()))
		await _frames(1)


## Answers the door (real clicks), chooses `case_id` if several are waiting, and
## leaves the doorway open on them.
func answer_door(office: HistorianOffice, case_id: StringName) -> void:
	if office.facing() == OfficeRoom.BOARD:
		await back_to_chair(office)
	_click(_to_window(_centre(office.door)))
	await _frames(1)
	if office.doorway_view.mode == DoorwayView.Mode.CHOOSER:
		await click_visible(office.doorway_view.choice_button(case_id))
		await _frames(1)


## Answers the door and invites `case_id` in (real clicks): they are seated across
## the desk with their consultation open.
func answer_and_invite(office: HistorianOffice, case_id: StringName) -> void:
	await answer_door(office, case_id)
	await click_visible(office.doorway_view.invite_button())
	await _frames(2)


## Scrolls a control inside a scrolling view into sight, then clicks it.
func click_visible(control: Control) -> void:
	if control == null:
		# A failed check rather than a script error, which would stall the awaiting test.
		_check(false, "the control to press exists (see the stack of the calling test)")
		print_stack()
		return
	var scroll := control.get_parent()
	while scroll and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll:
		await _frames(1)
		(scroll as ScrollContainer).ensure_control_visible(control)
	await _frames(2)
	# A control too small to see or press is a layout fault, even if a click lands.
	var canvas_scale := root.get_final_transform().get_scale()
	_check(control.size.x * canvas_scale.x >= 44.0 and control.size.y * canvas_scale.y >= 30.0,
		"%s is large enough to see and press (%s)" % [control.name, control.size])
	_click(_to_window(_centre(control)))


## A fresh, empty, isolated save slot path for one test.
func save_slot(name: String) -> String:
	var directory := "%s/%s" % [TEST_SAVE_ROOT, name]
	_remove_tree(directory)
	DirAccess.make_dir_recursive_absolute(directory)
	return directory + "/slot.json"


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	for directory in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(directory))
	DirAccess.remove_absolute(path)


## Existence, modification time and MD5 of the ordinary slot's files.
func _ordinary_slot_state() -> Dictionary:
	var state := {}
	var store := SaveStore.new(HistorianOffice.DEFAULT_SAVE_PATH, Callable())
	for path in [store.primary_path, store.backup_path, store.temp_path, PreferencesStore.DEFAULT_PATH]:
		state[path] = [FileAccess.get_modified_time(path), FileAccess.get_md5(path)] if FileAccess.file_exists(path) else null
	return state


func _free(office: HistorianOffice) -> void:
	office.queue_free()
	root.size = BASE_SIZE
	await _frames(1)


func _reader_title(office: HistorianOffice) -> String:
	return (office.reader.get_node("%BookTitle") as Label).text


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(description)


func _any_contains(messages: PackedStringArray, fragment: String) -> bool:
	for message in messages:
		if message.contains(fragment):
			return true
	return false


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _centre(control: Control) -> Vector2:
	return control.get_global_rect().get_center()


## Canvas position -> window position, for pushing input when the window is not at
## the base size (canvas_items stretch scales the canvas).
func _to_window(canvas_point: Vector2) -> Vector2:
	return root.get_final_transform() * canvas_point


func _inside(inner: Rect2, outer: Rect2) -> bool:
	return outer.grow(0.5).encloses(inner)


func _mouse_button(at: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.position = at
	event.global_position = at
	return event


func _press(at: Vector2) -> void:
	root.push_input(_mouse_button(at, true))


func _release(at: Vector2) -> void:
	root.push_input(_mouse_button(at, false))


func _motion(to: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = to
	event.global_position = to
	root.push_input(event)


func _click(at: Vector2, wobble := Vector2.ZERO) -> void:
	_press(at)
	if wobble != Vector2.ZERO:
		_motion(at + wobble)
	_release(at + wobble)


func _drag(from: Vector2, by: Vector2) -> void:
	_press(from)
	_motion(from + by / 2.0)
	_motion(from + by)
	_release(from + by)


func _touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.pressed = pressed
	event.position = at
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _touch_drag(from: Vector2, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 0
	event.position = to
	event.relative = to - from
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		root.push_input(event)
