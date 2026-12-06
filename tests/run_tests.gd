extends SceneTree
## Headless checks for the interactive book prototype. No test framework required:
##
##   godot --headless --path . --script res://tests/run_tests.gd
##
## Exits 0 when every check passes, 1 otherwise. Scene checks drive the real office
## scene with synthesized pointer events pushed through the viewport, so they cover
## GUI routing (what receives a click), not just method calls. They cannot prove how
## it looks or feels; that still needs a person at the screen.

const OFFICE_SCENE := "res://scenes/office/historian_office.tscn"
const DEMO_BOOK := "res://content/books/book_demo_handling_old_books.json"

var _checks := 0
var _failures: PackedStringArray = []
var _activations := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# The headless window starts tiny; give it the project's base size so pushed
	# window coordinates and canvas coordinates coincide.
	await process_frame
	root.size = Vector2i(1152, 648)
	_test_demo_book_loads()
	_test_missing_and_malformed_files()
	_test_schema_violations_are_all_reported()
	_test_pages_ordered_by_page_number()
	_test_touch_emulation_setting()
	await _test_office_interactions()
	await _test_resize_keeps_book_reachable()
	await _test_missing_content_diagnostic()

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
		"type": "scripture_volume",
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
		"Unsupported schema_version 2", "id must be", "not a paged document type",
		"title must be", "missing asset", "not a canonical reference", "\"page_a\" is duplicated",
		"page_number 1 is duplicated", "body must be", "positive integer", "pages[3] must be an object",
	]:
		_check(_any_contains(result.errors, expected), "diagnostic reported: %s" % expected)
	_check(_any_contains(result.errors, "fixture.json: "), "diagnostics name their source")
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


# --- Office scene -----------------------------------------------------------------

func _test_office_interactions() -> void:
	var office: HistorianOffice = load(OFFICE_SCENE).instantiate()
	root.add_child(office)
	await _frames(3)
	var book := office.book_object
	var reader := office.reader
	var workspace := office.workspace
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
	_check(office.last_viewed_page_id(&"book_demo_handling_old_books") == &"page_demo_handling_margins",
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
	var target := workspace.get_global_rect().position + Vector2(300, 200)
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

	office.queue_free()
	await _frames(1)


func _test_resize_keeps_book_reachable() -> void:
	var office: HistorianOffice = load(OFFICE_SCENE).instantiate()
	root.add_child(office)
	await _frames(2)
	var book := office.book_object
	var workspace := office.workspace
	# Park the book in the bottom-right corner, then shrink and reshape the window.
	_press(_centre(book))
	_motion(_centre(book) + Vector2(5000, 5000))
	_release(_centre(book) + Vector2(5000, 5000))
	for window_size: Vector2i in [Vector2i(800, 360), Vector2i(2400, 1080), Vector2i(1280, 960), Vector2i(1152, 648)]:
		root.size = window_size
		await _frames(2)
		_check(_inside(book.get_global_rect(), workspace.get_global_rect()),
			"book stays on the desk at window size %s" % window_size)
		_check(_inside(workspace.get_global_rect(), office.get_global_rect()),
			"desk stays on screen at window size %s" % window_size)
	office.queue_free()
	await _frames(1)


func _test_missing_content_diagnostic() -> void:
	print("(an expected 'Book file not found' error follows)")
	var office: HistorianOffice = load(OFFICE_SCENE).instantiate()
	office.book_path = "res://content/books/does_not_exist.json"
	root.add_child(office)
	await _frames(1)
	var diagnostics: Label = office.get_node("%DiagnosticsText")
	_check(office.get_node("%Diagnostics").visible and not office.book_object.visible,
		"missing content shows a diagnostic instead of a book")
	_check(diagnostics.text.contains("does_not_exist.json"), "diagnostic names the missing file")
	office.open_book()
	_check(not office.reader.visible, "no reader opens without content")
	office.queue_free()
	await _frames(1)


# --- Helpers ----------------------------------------------------------------------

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
