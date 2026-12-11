class_name WorkingArchiveTests
extends RefCounted
## Build 014 (the working archive): snap-to stacking on the desk and the post's drop box
## by the door. The rules (DeskStacking's kinds and geometry, snapping, piles taken
## apart, reordered and moved, deterministically; the drop box's packages, parcels
## opened, things taken out once to their home or the desk; nothing read or collected
## by either); content and save checks (packages in events, save version 12, the pure
## migration of version 10 saves, impossible piles and post refused); and the office:
## a pile made by dragging on the board, the same pile in the seated view, the pile's
## list by click, touch and keyboard, the drop box by the door, and a restart keeping
## all of it exactly. Office checks use real clicks, keys and synthetic touch; they
## cannot prove how it looks or feels on a device.

const HANDLING := &"book_demo_handling_old_books"
const MAPS_BOOK := &"book_demo_reading_old_maps"
const DAYBOOK := &"book_demo_market_daybook"
const SURVEY := &"book_demo_valley_survey_notebook"
const BIBLE := &"book_asv_1901"
const LETTER := &"book_demo_professor_letter"
const PHOTO := &"artifact_demo_mounted_photograph"
const TOKEN := &"artifact_demo_wooden_token"
const POST := &"event_demo_day_3_post"
const PARCEL := &"event_demo_day_5_parcel"
const LETTER_PACKAGE := &"delivery_demo_professor_letter"
const TOKEN_PARCEL := &"delivery_demo_token_parcel"
const P_ODDMENTS := &"page_demo_professor_letter_oddments"
const T_FRONT := &"view_demo_wooden_token_front"
const PLAYTEST012 := "res://tests/fixtures/playtest_build012.json"
const PLAYTEST014 := "res://tests/fixtures/playtest_build014.json"
const PHONE_LANDSCAPE := Vector2i(800, 360)

var t
var _library: LibraryLoader.Result


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(t.LIBRARY)
	_test_geometry_matches_the_board()
	_test_kinds()
	_test_snapping()
	_test_pile_operations()
	_test_piles_are_deterministic_and_saved()
	_test_impossible_piles_refused()
	_test_post_rules()
	_test_post_content_checks()
	_test_post_saves()
	_test_playtest_fixture()
	await _test_pile_on_the_board()
	for size: Vector2i in [t.BASE_SIZE, PHONE_LANDSCAPE]:
		await _test_drop_box_in_office(size)
	await _test_restart_continuity()


# --- Rules: stacking ---------------------------------------------------------------------

func _test_geometry_matches_the_board() -> void:
	t._check(DeskStacking.DESK == DeskProjection.REFERENCE_BOARD, "the stacking rule's desk is the working board's reference desk")
	var book: BookObject = load("res://scenes/objects/book_object.tscn").instantiate()
	var artifact := ArtifactObject.new()
	t.root.add_child(book)
	t.root.add_child(artifact)
	t._check(book.size == DeskStacking.BOOK_SIZE and book.footprint().size == DeskStacking.BOOK_FOOTPRINT,
		"a book's size and cover on the board are the rule's (%s, %s)" % [book.size, book.footprint()])
	t._check(artifact.size == DeskStacking.ARTIFACT_SIZE and artifact.footprint().size == DeskStacking.ARTIFACT_FOOTPRINT,
		"an artifact's size and tray on the board are the rule's (%s, %s)" % [artifact.size, artifact.footprint()])
	book.free()
	artifact.free()


func _test_kinds() -> void:
	t._check(DeskStacking.kind_of(HANDLING, _library) == DeskStacking.BOUND and DeskStacking.kind_of(BIBLE, _library) == DeskStacking.BOUND,
		"closed books, the Bible among them, are bound")
	t._check(DeskStacking.kind_of(LETTER, _library) == DeskStacking.SHEET and DeskStacking.kind_of(PHOTO, _library) == DeskStacking.SHEET,
		"letters and mounted photographs are sheets")
	t._check(DeskStacking.kind_of(TOKEN, _library) == DeskStacking.OBJECT, "a dimensional object is an object")
	var bound := DeskStacking.BOUND
	var sheet := DeskStacking.SHEET
	var object := DeskStacking.OBJECT
	t._check(DeskStacking.may_rest_on(bound, bound) and DeskStacking.may_rest_on(sheet, bound) and DeskStacking.may_rest_on(sheet, sheet)
		and not DeskStacking.may_rest_on(bound, sheet), "books on books, sheets on books or sheets; never a book on a sheet")
	t._check(not DeskStacking.may_rest_on(object, bound) and not DeskStacking.may_rest_on(bound, object)
		and not DeskStacking.may_rest_on(sheet, object) and not DeskStacking.may_rest_on(object, object),
		"an object neither rests on anything nor takes anything")


func _test_snapping() -> void:
	var session := _desk_session([HANDLING, MAPS_BOOK, DAYBOOK, LETTER, PHOTO, TOKEN])
	session.move_on_desk(HANDLING, Vector2(0.2, 0.2))
	var base := session.workspace.desk_entry(HANDLING).position
	t._check(session.move_on_desk(MAPS_BOOK, Vector2(0.21, 0.22)) and session.pile_of(HANDLING) == [HANDLING, MAPS_BOOK]
		and session.rests_on(MAPS_BOOK) == HANDLING, "a book dropped mostly over another snaps onto it")
	var expected := DeskStacking.level_position(HANDLING, base, 1, MAPS_BOOK, _library)
	t._check(session.workspace.desk_entry(MAPS_BOOK).position.is_equal_approx(expected)
		and session.workspace.desk_entry(HANDLING).position == base, "neatly: one step from the base, which does not move")
	t._check(session.desk_resources().slice(-2) == [HANDLING, MAPS_BOOK], "the pile lies on top, base first")
	# A small overlap is free arrangement.
	var near := Vector2(0.2 + 150.0 / (DeskStacking.DESK.x - 200.0), 0.2)
	t._check(session.move_on_desk(DAYBOOK, near) and session.rests_on(DAYBOOK) == &"" and not session.is_piled(DAYBOOK)
		and session.workspace.desk_entry(DAYBOOK).position.is_equal_approx(near), "a small overlap does not stack: it lies exactly where dropped")
	t._check(session.move_on_desk(LETTER, Vector2(0.2, 0.21)) and session.pile_of(HANDLING) == [HANDLING, MAPS_BOOK, LETTER],
		"a letter dropped on the pile snaps onto its top")
	t._check(session.move_on_desk(DAYBOOK, Vector2(0.2, 0.2)) and not session.is_piled(DAYBOOK) and session.pile_of(HANDLING).size() == 3,
		"a book dropped on a pile topped by a letter is not laid on the letter: it lies free")
	t._check(session.move_on_desk(TOKEN, Vector2(0.8, 0.8)) and session.move_on_desk(PHOTO, Vector2(0.8, 0.8)) and not session.is_piled(PHOTO),
		"nothing stacks on an object")
	t._check(session.move_on_desk(TOKEN, Vector2(0.8, 0.2)) and session.move_on_desk(MAPS_BOOK, Vector2(0.8, 0.2))
		and not session.is_piled(MAPS_BOOK) and session.pile_of(HANDLING) == [HANDLING, LETTER],
		"a book dragged out of a pile onto an object lies free; what was above it comes down")
	t._check(session.workspace.desk_entry(LETTER).position.is_equal_approx(DeskStacking.level_position(HANDLING, base, 1, LETTER, _library)),
		"the letter came down a level, aligned")
	# The frontmost thing covered decides.
	var front := _desk_session([HANDLING, MAPS_BOOK, TOKEN])
	front.move_on_desk(HANDLING, Vector2(0.5, 0.5))
	front.move_on_desk(TOKEN, Vector2(0.5, 0.5))
	t._check(front.move_on_desk(MAPS_BOOK, Vector2(0.5, 0.5)) and not front.is_piled(MAPS_BOOK) and not front.is_piled(HANDLING),
		"a book never snaps onto a book hidden beneath an object")
	# A pile has a height limit.
	var tall := _desk_session([HANDLING, MAPS_BOOK, DAYBOOK, SURVEY, BIBLE, &"book_demo_valley_marks", &"book_demo_herodian_handbook"])
	var ids := tall.desk_resources()
	for id in ids:
		tall.move_on_desk(id, Vector2(0.4, 0.3))
	t._check(tall.pile_of(ids[0]).size() == DeskStacking.MAX_PILE and not tall.is_piled(ids.back()),
		"a pile holds at most %d; the next lies free" % DeskStacking.MAX_PILE)
	t._check(not tall.stack_on(ids.back(), ids[0]), "and none can be stacked on it from the list")


func _test_pile_operations() -> void:
	var session := _desk_session([HANDLING, MAPS_BOOK, DAYBOOK, LETTER])
	for id: StringName in [HANDLING, MAPS_BOOK, DAYBOOK]:
		session.move_on_desk(id, Vector2(0.3, 0.3))
	var base := session.workspace.desk_entry(HANDLING).position
	t._check(session.pile_of(DAYBOOK) == [HANDLING, MAPS_BOOK, DAYBOOK], "three books laid on one another make one pile")
	t._check(session.raise_in_pile(MAPS_BOOK) and session.pile_of(HANDLING) == [HANDLING, DAYBOOK, MAPS_BOOK],
		"To the top moves one to the top; the others keep their order")
	t._check(_aligned(session, HANDLING), "and the pile stays aligned from its base")
	t._check(session.raise_in_pile(HANDLING) and session.pile_of(DAYBOOK) == [DAYBOOK, MAPS_BOOK, HANDLING]
		and session.workspace.desk_entry(DAYBOOK).position.is_equal_approx(DeskStacking.level_position(HANDLING, base, 1, DAYBOOK, _library)),
		"the base raised to the top: the next one is the base now, where it lay")
	session.move_on_desk(LETTER, Vector2(0.3, 0.3))
	t._check(session.pile_of(LETTER) == [DAYBOOK, MAPS_BOOK, HANDLING, LETTER] and not session.can_raise(MAPS_BOOK),
		"a letter on top: no book may be raised onto it")
	t._check(not session.stack_on(MAPS_BOOK, LETTER) or session.pile_of(DAYBOOK).back() == MAPS_BOOK, "stacking within the pile only moves it up")
	var before_off := session.pile_of(DAYBOOK)
	t._check(session.take_off_pile(LETTER) and not session.is_piled(LETTER) and session.desk_resources().back() == LETTER,
		"Take off lays it beside the pile, on top of everything")
	var pile_base := session.workspace.desk_entry(DAYBOOK)
	var corner := DeskStacking.corner(pile_base.position, DeskStacking.BOOK_SIZE)
	var letter_corner := DeskStacking.corner(session.workspace.desk_entry(LETTER).position, DeskStacking.BOOK_SIZE)
	t._check(is_equal_approx(letter_corner.x, corner.x + DeskStacking.BOOK_SIZE.x + DeskStacking.BESIDE_GAP) and is_equal_approx(letter_corner.y, corner.y),
		"beside it: to its right, at its depth")
	t._check(session.pile_of(DAYBOOK) == before_off.filter(func(id: StringName) -> bool: return id != LETTER) and _aligned(session, DAYBOOK),
		"what was above it came down a level, in order")
	t._check(not session.take_off_pile(LETTER) and not session.raise_in_pile(LETTER), "a thing on its own is not in a pile")
	session.move_on_desk(DAYBOOK, Vector2(0.05, 0.05))
	t._check(session.pile_of(MAPS_BOOK) == [MAPS_BOOK, HANDLING], "dragging out the base leaves the rest, which keeps its place")
	t._check(session.move_pile(HANDLING, Vector2(0.9, 0.9)) and session.workspace.desk_entry(MAPS_BOOK).position == Vector2(0.9, 0.9)
		and _aligned(session, MAPS_BOOK) and session.desk_resources().slice(-2) == [MAPS_BOOK, HANDLING],
		"Move the whole pile moves its base there, the rest aligned, on top")
	var lying := session.workspace.desk_entry(HANDLING).position
	t._check(session.return_to_storage(MAPS_BOOK) and not session.is_piled(HANDLING) and session.workspace.desk_entry(HANDLING).position == lying,
		"putting away the base leaves what lay on it exactly where it was, on the desk")
	t._check(session.retrieve_to_desk(MAPS_BOOK) and not session.is_piled(MAPS_BOOK) and session.workspace.desk_entry(MAPS_BOOK).position == Vector2(0.9, 0.9),
		"taken out again it lies where it last lay, on the desk itself, never into a pile")
	t._check(session.stack_on(MAPS_BOOK, HANDLING) and session.pile_of(HANDLING) == [HANDLING, MAPS_BOOK], "Stack on lays one on another")
	t._check(not session.stack_on(HANDLING, LETTER) and not session.is_piled(LETTER), "but never a book on a letter")


func _test_piles_are_deterministic_and_saved() -> void:
	var runs: Array[String] = []
	for i in 2:
		var session := _desk_session([HANDLING, MAPS_BOOK, DAYBOOK, LETTER, PHOTO])
		session.move_on_desk(HANDLING, Vector2(0.3, 0.4))
		session.move_on_desk(MAPS_BOOK, Vector2(0.31, 0.42))
		session.move_on_desk(LETTER, Vector2(0.3, 0.4))
		session.move_on_desk(PHOTO, Vector2(0.29, 0.38))
		if i == 0:
			t._check(not session.raise_in_pile(MAPS_BOOK) and not session.can_raise(MAPS_BOOK) and session.pile_of(HANDLING).back() == PHOTO,
				"To the top never lays a book on a photograph")
		session.raise_in_pile(LETTER)
		session.take_off_pile(PHOTO)
		runs.append(JSON.stringify(SaveCodec.encode(session)["workspace"]["desk"]))
		if i == 1:
			var restored := _round_trip(session)
			t._check(restored != null and JSON.stringify(SaveCodec.encode(restored)["workspace"]["desk"]) == runs[1]
				and restored.pile_of(HANDLING) == session.pile_of(HANDLING), "a pile is saved and restored exactly: members, order, places")
	t._check(runs[0] == runs[1], "the same drops give exactly the same desk")
	# Positions are the rule's: a record whose stacked places drifted is made exact.
	var session := _desk_session([HANDLING, MAPS_BOOK])
	session.move_on_desk(HANDLING, Vector2(0.5, 0.5))
	session.move_on_desk(MAPS_BOOK, Vector2(0.5, 0.5))
	var encoded := SaveCodec.encode(session)
	for entry: Dictionary in encoded["workspace"]["desk"]:
		if entry["resource_id"] == String(MAPS_BOOK):
			entry["x"] = 0.9
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(encoded)), _library)
	var settled := GameSession.new(_library, decoded.progress, decoded.workspace) if decoded.is_ok() else null
	t._check(settled != null and settled.workspace.desk_entry(MAPS_BOOK).position.is_equal_approx(session.workspace.desk_entry(MAPS_BOOK).position),
		"a stacked place that drifted is aligned again on loading")


func _test_impossible_piles_refused() -> void:
	var session := _desk_session([HANDLING, MAPS_BOOK, LETTER])
	session.move_on_desk(HANDLING, Vector2(0.5, 0.5))
	session.move_on_desk(LETTER, Vector2(0.5, 0.5))
	var good := SaveCodec.encode(session)
	var cases := {
		"a book on a letter": func(desk: Array) -> void:
			_entry(desk, MAPS_BOOK)["on"] = String(LETTER)
			desk.erase(_entry(desk, MAPS_BOOK))
			desk.append(_entry_of(good, MAPS_BOOK, String(LETTER))),
		"something resting on what does not lie just beneath it": func(desk: Array) -> void:
			_entry(desk, MAPS_BOOK)["on"] = String(HANDLING),
		"a put-away thing resting on another": func(desk: Array) -> void:
			_entry(desk, MAPS_BOOK)["on_desk"] = false
			_entry(desk, MAPS_BOOK)["on"] = String(LETTER),
		"a pile entry without its resting place": func(desk: Array) -> void:
			_entry(desk, LETTER).erase("on"),
	}
	for label: String in cases:
		var bad: Dictionary = JSON.parse_string(JSON.stringify(good))
		(cases[label] as Callable).call(bad["workspace"]["desk"])
		var result := SaveCodec.decode(bad, _library)
		t._check(result.status == SaveCodec.Status.INVALID and not result.errors.is_empty(), "a save with %s is refused (%s)" % [label, "; ".join(result.errors)])
	var layout: Array[WorkspaceState.DeskEntry] = [WorkspaceState.DeskEntry.new(LETTER, true, Vector2(0.5, 0.5)),
		WorkspaceState.DeskEntry.new(HANDLING, true, Vector2(0.5, 0.5), LETTER)]
	t._check(not session.set_desk_layout(layout) and session.pile_of(HANDLING) == [HANDLING, LETTER], "an impossible layout is refused whole")


# --- Rules: the post ---------------------------------------------------------------------

func _test_post_rules() -> void:
	var session := GameSession.new(_library)
	t._check(session.drop_box_packages().is_empty() and not session.has_post_waiting(), "a new game has nothing in the drop box")
	session.advance_day(1)
	var day3 := session.advance_day(2)
	t._check(day3.events.size() == 1 and session.is_available(LETTER) and session.in_drop_box(LETTER)
		and session.drop_box_packages().map(func(d: DeliveryData) -> StringName: return d.id) == [LETTER_PACKAGE],
		"the day 3 post is a letter in the drop box")
	t._check(not session.kept_in(BookData.STORAGE_CORRESPONDENCE).has(LETTER) and session.stored_resources(BookData.STORAGE_CORRESPONDENCE).is_empty()
		and not session.retrieve_to_desk(LETTER) and not session.is_valid_view(WorkspaceState.VIEW_BOOK, LETTER, WorkspaceState.VIEW_INBOX)
		and not session.record_page_viewed(LETTER, P_ODDMENTS), "until it is taken out it is nowhere else: not in the tray, not on the desk, not read")
	t._check(session.is_package_open(session.content.delivery(LETTER_PACKAGE)) and not session.open_parcel(LETTER_PACKAGE),
		"a letter needs no opening, and is not a parcel")
	var flags := session.progress.story_flags.duplicate()
	t._check(session.take_from_drop_box(LETTER, true) and session.is_on_desk(LETTER) and session.desk_resources().back() == LETTER
		and session.is_unread(LETTER) and not session.progress.encountered_resources.has(LETTER) and session.progress.story_flags == flags,
		"Take to desk lays it on top of the desk, still unread; nothing is read, found or flagged")
	t._check(not session.take_from_drop_box(LETTER, false) and not session.take_from_drop_box(LETTER, true)
		and session.desk_resources().count(LETTER) == 1 and not session.has_post_waiting(), "it leaves the box once: there is one letter, on the desk")
	for day in [3, 4]:
		session.advance_day(day)
	var parcel := session.content.delivery(TOKEN_PARCEL)
	t._check(session.in_drop_box(TOKEN) and not session.is_package_open(parcel) and session.package_contents(parcel) == [TOKEN],
		"on day 5 a wrapped parcel waits in the box")
	t._check(not session.take_from_drop_box(TOKEN, false) and not session.take_from_drop_box(TOKEN, true) and not session.record_face_viewed(TOKEN, T_FRONT),
		"what is inside cannot be taken out, or looked at, until it is opened")
	t._check(session.open_parcel(TOKEN_PARCEL) and session.is_package_open(parcel) and session.open_parcel(TOKEN_PARCEL)
		and session.progress.opened_parcels == [TOKEN_PARCEL] and session.in_drop_box(TOKEN) and session.is_unread(TOKEN)
		and session.workspace.faces().is_empty(), "opening it reveals the token, once, and looks at nothing")
	t._check(session.take_from_drop_box(TOKEN, false) and session.stored_resources(ArtifactData.STORAGE_CABINET) == [PHOTO, TOKEN]
		and session.drop_box_packages().is_empty() and not session.open_parcel(TOKEN_PARCEL), "put in the cabinet, the box is empty and the wrapping gone")
	t._check(session.progress.unpacked_resources == [LETTER, TOKEN] and session.progress.applied_events == [POST, PARCEL],
		"each delivery happened once, and each thing was taken out once")
	var restored := _round_trip(session)
	t._check(restored != null and restored.initial_events.is_empty() and not restored.has_post_waiting() and restored.is_on_desk(LETTER)
		and restored.stored_resources(ArtifactData.STORAGE_CABINET) == [PHOTO, TOKEN], "a restart delivers nothing again and loses nothing")
	# Something already in the office when its package comes is not delivered twice.
	var early := GameSession.new(_library)
	early.progress.available_resources[TOKEN] = true
	for day in [1, 2, 3, 4]:
		early.advance_day(day)
	t._check(early.is_available(TOKEN) and not early.in_drop_box(TOKEN) and early.progress.unpacked_resources.has(TOKEN)
		and early.stored_resources(ArtifactData.STORAGE_CABINET) == [PHOTO, TOKEN], "a thing already in the office is not delivered a second time")


func _test_post_content_checks() -> void:
	var base := {"schema_version": 1, "id": "event_test_post", "availability": {"min_day": 2},
		"effects": {"unlock_items": ["book_demo_professor_letter", "artifact_demo_wooden_token"]}}
	var cases := {
		"a content not among the event's unlocks": [{"id": "delivery_test_a", "kind": "parcel", "label": "A box", "contents": ["book_demo_market_daybook"]}],
		"a letter holding two things": [{"id": "delivery_test_a", "kind": "letter", "label": "An envelope", "contents": ["book_demo_professor_letter", "artifact_demo_wooden_token"]}],
		"an unknown kind": [{"id": "delivery_test_a", "kind": "crate", "label": "A crate", "contents": ["artifact_demo_wooden_token"]}],
		"an empty label": [{"id": "delivery_test_a", "kind": "parcel", "label": " ", "contents": ["artifact_demo_wooden_token"]}],
		"an unknown key": [{"id": "delivery_test_a", "kind": "parcel", "label": "A box", "contents": ["artifact_demo_wooden_token"], "delay": 2}],
		"a thing in two packages": [{"id": "delivery_test_a", "kind": "parcel", "label": "A box", "contents": ["artifact_demo_wooden_token"]},
			{"id": "delivery_test_b", "kind": "parcel", "label": "A tin", "contents": ["artifact_demo_wooden_token"]}],
		"the same package twice": [{"id": "delivery_test_a", "kind": "parcel", "label": "A box", "contents": ["artifact_demo_wooden_token"]},
			{"id": "delivery_test_a", "kind": "letter", "label": "An envelope", "contents": ["book_demo_professor_letter"]}],
		"a bad ID": [{"id": "parcel_a", "kind": "parcel", "label": "A box", "contents": ["artifact_demo_wooden_token"]}],
	}
	for label: String in cases:
		var data: Dictionary = base.duplicate(true)
		data["deliveries"] = cases[label]
		var result := EventLoader.parse_dictionary(data, "test")
		t._check(not result.is_ok() and not result.errors.is_empty(), "an event with %s is refused (%s)" % [label, "; ".join(result.errors)])
	var fine: Dictionary = base.duplicate(true)
	fine["deliveries"] = [{"id": "delivery_test_a", "kind": "parcel", "label": "A box", "contents": ["book_demo_professor_letter", "artifact_demo_wooden_token"]}]
	var ok := EventLoader.parse_dictionary(fine, "test")
	t._check(ok.is_ok() and ok.event.deliveries.size() == 1 and ok.event.deliveries[0].event_id == &"event_test_post",
		"a parcel may hold a letter and an object")
	t._check(_library.is_ok() and _library.deliveries().size() == 2 and _library.delivery_of(LETTER).id == LETTER_PACKAGE
		and _library.delivery_of(TOKEN).is_parcel() and _library.delivery_of(PHOTO) == null, "the demo library posts the letter and the token")


func _test_post_saves() -> void:
	t._check(SaveCodec.SAVE_VERSION == 13, "save version 13 retains Build 014 piles and post")
	# A version 10 save made before the parcel came: it is delivered to the box later.
	var session := GameSession.new(_library)
	for day in [1, 2]:
		session.advance_day(day)
	t.collect_post(session)
	session.retrieve_to_desk(HANDLING)
	var v10 := _as_version10(SaveCodec.encode(session))
	var original := JSON.stringify(v10)
	var after_v10 := SaveCodec.migrate_v10(v10)
	var migrated := SaveCodec.migrate_v11(after_v10, _library)
	t._check(JSON.stringify(v10) == original and JSON.stringify(SaveCodec.migrate_v11(SaveCodec.migrate_v10(v10), _library)) == JSON.stringify(migrated),
		"migration from version 10 is pure and deterministic")
	t._check(migrated["save_version"] == 12 and migrated["progress"]["phase"] == "day"
		and migrated["progress"]["opened_parcels"] == [] and migrated["progress"]["unpacked_resources"] == [String(LETTER)]
		and (migrated["workspace"]["desk"] as Array).all(func(e: Dictionary) -> bool: return e["on"] == ""),
		"the letter that came before is taken out already; nothing rests on anything")
	var decoded := SaveCodec.decode(v10, _library)
	t._check(decoded.is_ok() and decoded.migrated_from == 10, "a version 10 save decodes: %s" % "; ".join(decoded.errors))
	if decoded.is_ok():
		var loaded := GameSession.new(_library, decoded.progress, decoded.workspace)
		t._check(not loaded.has_post_waiting() and loaded.stored_resources(BookData.STORAGE_CORRESPONDENCE) == [LETTER]
			and not loaded.started_with_changes(), "the old letter stays in the tray; nothing appears in the box; loading writes nothing")
		loaded.advance_day(3)
		loaded.advance_day(4)
		t._check(loaded.in_drop_box(TOKEN) and loaded.drop_box_packages().size() == 1, "the parcel still to come is left in the drop box")
	# Records about the post that cannot be.
	var later := GameSession.new(_library)
	for day in [1, 2, 3, 4]:
		later.advance_day(day)
	var good := SaveCodec.encode(later)
	var cases := {
		"a parcel opened that never came": func(p: Dictionary) -> void: p["opened_parcels"] = ["delivery_demo_nothing"],
		"a letter 'opened' as a parcel": func(p: Dictionary) -> void: p["opened_parcels"] = [String(LETTER_PACKAGE)],
		"a parcel opened twice": func(p: Dictionary) -> void: p["opened_parcels"] = [String(TOKEN_PARCEL), String(TOKEN_PARCEL)],
		"a thing taken out that never came by post": func(p: Dictionary) -> void: p["unpacked_resources"] = [String(DAYBOOK)],
		"a thing taken out twice": func(p: Dictionary) -> void: p["unpacked_resources"] = [String(LETTER), String(LETTER)],
		"no record of the post": func(p: Dictionary) -> void: p.erase("unpacked_resources"),
	}
	for label: String in cases:
		var bad: Dictionary = JSON.parse_string(JSON.stringify(good))
		(cases[label] as Callable).call(bad["progress"])
		var result := SaveCodec.decode(bad, _library)
		t._check(result.status == SaveCodec.Status.INVALID, "a save with %s is refused (%s)" % [label, "; ".join(result.errors)])
	var round := SaveCodec.decode(JSON.parse_string(JSON.stringify(good)), _library)
	t._check(round.is_ok() and GameSession.is_in_drop_box(TOKEN, _library, round.progress) and GameSession.is_in_drop_box(LETTER, _library, round.progress),
		"post left in the box stays in the box over a restart")


func _test_playtest_fixture() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLAYTEST014))
	var decoded := SaveCodec.decode(raw, _library) if raw is Dictionary else null
	t._check(decoded != null and decoded.is_ok() and decoded.migrated_from == 12, "the Build 014 playtest save migrates from version 12")
	if decoded == null or not decoded.is_ok():
		return
	var session := GameSession.new(_library, decoded.progress, decoded.workspace)
	t._check(session.progress.day == 5 and session.workspace.facing == OfficeRoom.DESK and session.workspace.open_view == WorkspaceState.VIEW_NONE
		and session.seated_case_id() == &"" and not session.started_with_changes(), "it is day 5, seated, nothing open, nobody across the desk")
	t._check(session.in_drop_box(LETTER) and session.in_drop_box(TOKEN) and session.progress.opened_parcels.is_empty(),
		"the letter and the wrapped parcel wait in the drop box")
	t._check(session.is_piled(HANDLING) and session.pile_of(HANDLING).size() == 3 and session.desk_resources().size() >= 5,
		"the desk has a pile of three and some things lying free")
	var pre_merge: Dictionary = raw.duplicate(true)
	pre_merge["save_version"] = 11
	pre_merge["progress"].erase("phase")
	var upgraded := SaveCodec.decode(pre_merge, _library)
	t._check(upgraded.is_ok() and upgraded.migrated_from == 11 and upgraded.progress.phase == ProgressState.PHASE_DAY
		and upgraded.progress.opened_parcels == decoded.progress.opened_parcels
		and upgraded.progress.unpacked_resources == decoded.progress.unpacked_resources
		and upgraded.workspace.desk.map(func(entry: WorkspaceState.DeskEntry) -> String: return String(entry.under))
			== decoded.workspace.desk.map(func(entry: WorkspaceState.DeskEntry) -> String: return String(entry.under)),
		"a pre-merge Build 014 version 11 save gains daytime without losing its pile or post state")


# --- Office --------------------------------------------------------------------------------

## A pile made by dragging on the board; the seated view agrees; the pile's list by
## click, touch and keyboard; an underlying thing opened where its edge shows.
func _test_pile_on_the_board() -> void:
	var office: HistorianOffice = await t._new_office(t.save_slot("pile_board"))
	await t.lay_on_desk(office, [MAPS_BOOK, DAYBOOK])
	await t.open_board(office)
	var session := office.session
	var a := office.desk_object_for(HANDLING)
	var b := office.desk_object_for(MAPS_BOOK)
	var c := office.desk_object_for(DAYBOOK)
	# Drag B by its cover so it lies over A.
	t._drag(t._centre(b) + Vector2(0, -40), a.global_position - b.global_position + Vector2(10, 8))
	await t._frames(1)
	t._check(session.pile_of(HANDLING) == [HANDLING, MAPS_BOOK] and b.global_position.is_equal_approx(a.global_position + DeskStacking.STEP),
		"dragged over another book, it snaps neatly onto it, one step off")
	t._check(office.board.status_text().contains("pile of 2"), "the board says it is on a pile: %s" % office.board.status_text())
	t._check(not (a.get_node("Actions") as Control).visible and (b.get_node("Actions") as Control).visible and a.pile_button() == null
		and b.pile_button() != null, "only the top offers Move, Put away and the pile's list")
	# Move then tap: C onto the pile.
	t._click(t._centre(c.get_node("%MoveButton")))
	await t._frames(1)
	t._click(t._centre(a) + Vector2(0, -30))
	await t._frames(1)
	t._check(session.pile_of(HANDLING) == [HANDLING, MAPS_BOOK, DAYBOOK] and c.pile_button() != null and b.pile_button() == null,
		"Move then a tap on the pile lays the third on top")
	_check_views_agree(office, "with a pile of three")
	# The edge of the base shows above the rest: pressing it opens the base.
	t._click(a.global_position + Vector2(100, 6))
	await t._frames(1)
	t._check(office.reader.is_open() and t._reader_title(office) == "Notes on Handling Old Books", "pressing the edge of the base opens it")
	office.reader.close()
	await t._frames(1)
	t._check(session.pile_of(HANDLING) == [HANDLING, MAPS_BOOK, DAYBOOK], "reading takes nothing out of the pile")
	# The pile's list by click.
	t._click(t._centre(c.pile_button()))
	await t._frames(1)
	var panel := office.pile_panel
	t._check(panel.is_open() and panel.members() == [HANDLING, MAPS_BOOK, DAYBOOK] and panel.button(DAYBOOK, "raise").disabled,
		"the pile's list shows all three, the top one already on top")
	t._click(t._centre(panel.button(HANDLING, "raise")))
	await t._frames(1)
	t._check(session.pile_of(MAPS_BOOK) == [MAPS_BOOK, DAYBOOK, HANDLING] and a.pile_button() != null and panel.is_open(),
		"To the top puts the base on top; the list stays open")
	# By touch: Take off.
	t._touch(t._centre(panel.button(DAYBOOK, "off")), true)
	t._touch(t._centre(panel.button(DAYBOOK, "off")), false)
	await t._frames(2)
	t._check(not session.is_piled(DAYBOOK) and session.pile_of(MAPS_BOOK) == [MAPS_BOOK, HANDLING], "a touch on Take off lays it beside the pile")
	_check_views_agree(office, "after taking one off")
	# By keyboard: Escape closes the list, back to the board.
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(not panel.is_open() and office.is_at_board(), "Escape closes the list and stays at the board")
	# Move the whole pile.
	t._click(t._centre(a.pile_button()))
	await t._frames(1)
	t._click(t._centre(panel.move_button()))
	await t._frames(1)
	var spot := office.workspace.get_global_rect().position + Vector2(800, 250)
	t._click(spot)
	await t._frames(1)
	var base := office.desk_object_for(MAPS_BOOK)
	t._check(base.get_global_rect().get_center().distance_to(spot) < 1.0 and session.pile_of(MAPS_BOOK) == [MAPS_BOOK, HANDLING]
		and a.global_position.is_equal_approx(base.global_position + DeskStacking.STEP), "the whole pile goes where it was tapped, aligned")
	# Put away from the list.
	t._click(t._centre(a.pile_button()))
	await t._frames(1)
	t._click(t._centre(panel.button(MAPS_BOOK, "away")))
	await t._frames(1)
	t._check(not session.is_on_desk(MAPS_BOOK) and not panel.is_open() and session.is_on_desk(HANDLING) and not session.is_piled(HANDLING)
		and office.board.status_text().contains("bookshelf"), "Put away from the list sends it home; what lay on it stays")
	_check_views_agree(office, "after putting the base away")
	await t._free(office)


func _test_drop_box_in_office(window_size: Vector2i) -> void:
	var path: String = t.save_slot("drop_box_%d" % window_size.x)
	DirAccess.copy_absolute(ProjectSettings.globalize_path(PLAYTEST014), ProjectSettings.globalize_path(path))
	var office: HistorianOffice = await t._new_office(path)
	t.root.size = window_size
	await t._frames(3)
	var screen := office.get_global_rect()
	var box := office.drop_box
	t._check(box.is_visible_in_tree() and t._inside(box.get_global_rect(), screen) and box.badge_text() == "Post"
		and box.get_global_rect().size.x * t.root.get_final_transform().get_scale().x >= 44.0, "the drop box by the door shows post at %s" % window_size)
	t._check(not office.desk_surface.get_global_rect().intersects(box.get_global_rect()),
		"it is beside the door, off the desk, at %s" % window_size)
	t._touch(t._to_window(t._centre(box)), true)
	t._touch(t._to_window(t._centre(box)), false)
	await t._frames(2)
	var view := office.drop_box_view
	t._check(view.is_open() and view.displayed_text().contains("professor's hand") and view.displayed_text().contains("parcel")
		and not view.displayed_text().contains("Wooden token") and view.open_button(TOKEN_PARCEL) != null,
		"a touch opens it: an envelope and a wrapped parcel, nothing inside shown, at %s" % window_size)
	t._check(view.take_button(TOKEN) == null and view.home_button(TOKEN) == null, "nothing in the parcel can be taken while it is wrapped")
	await t.click_visible(view.open_button(TOKEN_PARCEL))
	await t._frames(1)
	t._check(view.displayed_text().contains("Wooden token") and view.home_button(TOKEN) != null and office.session.is_unread(TOKEN)
		and office.session.workspace.faces().is_empty(), "opened, it shows what is inside, looked at by nobody, at %s" % window_size)
	await t.click_visible(view.take_button(LETTER))
	await t._frames(1)
	t._check(view.is_open() and office.session.is_on_desk(LETTER) and office.session.is_unread(LETTER) and view.take_button(LETTER) == null
		and view.subtitle_text().contains("on your desk"), "Take to desk lays the letter on the desk; the player stays at the box, told so")
	await t.click_visible(view.home_button(TOKEN))
	await t._frames(1)
	t._check(office.session.stored_resources(ArtifactData.STORAGE_CABINET).has(TOKEN) and view.displayed_text().contains("empty")
		and box.badge_text().is_empty() and office.specimen_cabinet.badge_text() == "New", "Put in the cabinet: the box is empty; the cabinet has something new")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(not view.is_open() and office.is_at_desk() and box.has_focus(), "Escape closes the box, back in the chair, the box in focus")
	await t._free(office)


## Everything (piles, the post, what was opened) survives a restart exactly, including
## the drop box left open.
func _test_restart_continuity() -> void:
	var path: String = t.save_slot("archive_restart")
	DirAccess.copy_absolute(ProjectSettings.globalize_path(PLAYTEST014), ProjectSettings.globalize_path(path))
	var first: HistorianOffice = await t._new_office(path)
	first.open_drop_box()
	first.open_parcel(TOKEN_PARCEL)
	first.take_from_drop_box(TOKEN, true)
	first.drop_box_view.close()
	await t._frames(1)
	await t.open_board(first)
	first.session.stack_on(TOKEN, HANDLING)
	first.session.move_on_desk(TOKEN, Vector2(0.9, 0.1))
	first.session.take_off_pile(PHOTO)
	first.session.raise_in_pile(HANDLING)
	await t.back_to_chair(first)
	first.open_drop_box()
	await t._frames(2)
	var before := JSON.stringify(SaveCodec.encode(first.session))
	var surface_before := first.desk_surface.item_ids()
	await t._free(first)
	var second: HistorianOffice = await t._new_office(path)
	var after := JSON.stringify(SaveCodec.encode(second.session))
	t._check(after == before and second.save_notice_text().is_empty(),
		"after a restart everything is exactly as saved (%s)" % ("" if after == before else "%s\n---\n%s / %s" % [before, after, second.save_notice_text()]))
	t._check(second.drop_box_view.is_open() and second.drop_box_view.home_button(LETTER) != null and second.session.in_drop_box(LETTER)
		and not second.session.in_drop_box(TOKEN), "the drop box reopens with the letter still in it; the token is where it was put")
	t._check(second.desk_surface.item_ids() == surface_before and second.session.pile_of(HANDLING).back() == HANDLING,
		"the desk is drawn in the same order, the pile as it was left")
	second.drop_box_view.close()
	await t.open_board(second)
	_check_views_agree(second, "after a restart")
	await t._free(second)


# --- Helpers --------------------------------------------------------------------------------

## The seated view draws exactly what the board shows: the same things, in the same
## order, each outline the projection of its footprint on the board.
func _check_views_agree(office: HistorianOffice, label: String) -> void:
	var ids := office.session.desk_resources()
	var surface := office.desk_surface
	var same := surface.item_ids() == ids
	for id in ids:
		var object := office.desk_object_for(id)
		var expected := DeskProjection.project_rect(DeskProjection.board_part(office.session.workspace.desk_entry(id).position,
			object.size, object.footprint()), surface.size)
		var outline := surface.outline_of(id)
		for i in 4:
			same = same and outline.size() == 4 and outline[i].distance_to(expected[i]) < 0.5
		var on_board := (object.position / DeskProjection.REFERENCE_BOARD)
		same = same and on_board.is_equal_approx(DeskProjection.board_rect(office.session.workspace.desk_entry(id).position, object.size).position)
	t._check(same, "the seated view and the board show the same desk %s" % label)


func _desk_session(ids: Array) -> GameSession:
	var session := GameSession.new(_library)
	for day in [1, 2, 3, 4]:
		session.advance_day(day)
	t.collect_post(session)
	for id: StringName in ids:
		session.retrieve_to_desk(id)
	# Spread along the near edge first, so later drops meet only what they are dropped on.
	for i in ids.size():
		session.move_on_desk(ids[i], Vector2(float(i) / maxf(ids.size() - 1, 1), 1.0))
	return session


func _aligned(session: GameSession, member: StringName) -> bool:
	var pile := session.pile_of(member)
	var base := session.workspace.desk_entry(pile[0])
	for level in range(1, pile.size()):
		if not session.workspace.desk_entry(pile[level]).position.is_equal_approx(
				DeskStacking.level_position(pile[0], base.position, level, pile[level], _library)):
			return false
	return true


func _round_trip(session: GameSession) -> GameSession:
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(SaveCodec.encode(session))), _library)
	if not decoded.is_ok():
		t._check(false, "round trip decodes: %s" % "; ".join(decoded.errors))
		return null
	return GameSession.new(_library, decoded.progress, decoded.workspace)


## What Build 012 would have written for this state (no piles, no record of the post).
func _as_version10(encoded: Dictionary) -> Dictionary:
	var data: Dictionary = t.without_build014(encoded)
	data["progress"].erase("phase")
	data["save_version"] = 10
	return JSON.parse_string(JSON.stringify(data))


static func _entry(desk: Array, id: StringName) -> Dictionary:
	for entry: Dictionary in desk:
		if entry["resource_id"] == String(id):
			return entry
	return {}


static func _entry_of(encoded: Dictionary, id: StringName, on: String) -> Dictionary:
	var entry: Dictionary = _entry(encoded["workspace"]["desk"], id).duplicate()
	entry["on"] = on
	entry["on_desk"] = true
	return entry
