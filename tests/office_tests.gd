class_name WorkingOfficeTests
extends RefCounted
## Checks for the working office (issue #13): resource storage and return, the
## correspondence tray, fixed views and their return context, the visitor lifecycle
## and arrivals, telephone return consultations, save version 3 with the Build 004
## and Build 003 migrations, restarts at every visit stage, and the narrowed
## reachability check. Run from tests/run_tests.gd, whose helpers (`t`) push input,
## count checks and provide isolated save slots under user://test_runs.

const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"
const EDITH_VISITOR := &"char_demo_edith_carrow"
const HENRY_VISITOR := &"char_demo_henry_ashdown"
const HANDLING := &"book_demo_handling_old_books"
const MAPS_BOOK := &"book_demo_reading_old_maps"
const SURVEY := &"book_demo_valley_survey_notebook"
const DAYBOOK := &"book_demo_market_daybook"
const CARROW_LETTER := &"book_demo_carrow_letter"
const LETTER := &"book_demo_professor_letter"
const HANDBOOK := &"book_demo_herodian_handbook"
const BIBLE := &"book_asv_1901"
const MARKS := &"book_demo_valley_marks"
const MAP_ID := &"map_demo_valley"
const P_SPRING := &"page_demo_daybook_spring_rains"
const P_FIRST_DAY := &"page_demo_survey_first_day"
const P_RETURN := &"page_demo_survey_return"
const P_LAKE := &"page_demo_survey_lake"
const P_FAIR := &"page_demo_daybook_autumn_fair"
const P_ODDMENTS := &"page_demo_professor_letter_oddments"
const P_THANKS := &"page_demo_carrow_letter_thanks"
const FORD := &"loc_demo_north_ford"
const TOWER := &"loc_demo_watchtower"
const HARBOUR := &"loc_demo_lake_harbour"
const SHELF := BookData.STORAGE_BOOKSHELF
const TRAY := BookData.STORAGE_CORRESPONDENCE
const BUILD004_TWO_OPEN := "res://tests/fixtures/save_build004_two_open.json"
const BUILD004_RESOLVED := "res://tests/fixtures/save_build004_resolved_and_arriving.json"
const BUILD004_WAITING := "res://tests/fixtures/save_build004_visitor_waiting.json"
const BUILD003_IN_PROGRESS := "res://tests/fixtures/save_build003_in_progress.json"
const NO_CONTACT_LIBRARY := "res://tests/fixtures/library_no_contact.json"
const PHONE_LANDSCAPE := Vector2i(800, 360)

var t
var _library: LibraryLoader.Result


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(t.LIBRARY)
	_test_storage_metadata()
	_test_contacts_content()
	_test_storage_rules()
	_test_visit_lifecycle_rules()
	_test_telephone_rules()
	_test_both_inquiries_through_the_lifecycle()
	_test_restart_at_every_stage()
	_test_build004_migration()
	_test_version3_validation()
	_test_reachability_limitation()
	await _test_desk_is_unobstructed()
	await _test_put_away_keeps_research()
	for size: Vector2i in [t.BASE_SIZE, PHONE_LANDSCAPE]:
		await _test_tray_in_office(size)
	await _test_view_return_context()
	await _test_arrivals_wait_for_the_desk()
	await _test_duplicate_input_in_consultations()
	await _test_restarts_in_office()
	await _test_build004_saves_in_office()


# --- Content: storage and contacts ----------------------------------------------

func _test_storage_metadata() -> void:
	for book in _library.books:
		# The office notice (Build 010) is a letter kept in a desk drawer.
		var expected := DeskData.STORAGE if book.drawer != &"" else TRAY if book.type == "letter" else SHELF
		t._check(book.storage == expected and book.is_correspondence() == (expected == TRAY),
			"%s (%s) is kept in %s" % [book.id, book.type, expected])
	t._check(_library.book(HANDLING).starts_on_desk() and not _library.book(DAYBOOK).starts_on_desk()
		and not _library.book(LETTER).starts_on_desk(), "only the authored starting book begins on the desk")
	t._check(_library.books_in_storage(TRAY) == [CARROW_LETTER, LETTER, &"book_demo_night_note", &"book_demo_notes_town_plan", &"book_demo_notes_hall_stone"]
		and _library.books_in_storage(SHELF) == [HANDLING, MAPS_BOOK, SURVEY, DAYBOOK, HANDBOOK, MARKS, BIBLE], "storage lists its resources in manifest order")

	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/books/book_demo_professor_letter.json"))
	var cases := {
		"a letter on the bookshelf": [{"storage": "bookshelf"}, "storage \"bookshelf\" is not allowed for a letter"],
		"an unknown storage": [{"storage": "drawer"}, "storage \"drawer\" is not allowed"],
		"a reference book in correspondence": [{"type": "reference_book", "storage": "correspondence"}, "not allowed for a reference_book"],
		"correspondence with a shelf place": [{"shelf_location": "top shelf"}, "correspondence"],
		"a later letter on the desk": [{"shelf_location": "desk"}, "desk"],
	}
	for label: String in cases:
		var data := base.duplicate(true)
		data.merge(cases[label][0], true)
		var result := BookLoader.parse_dictionary(data, "letter.json")
		t._check(not result.is_ok() and t._any_contains(result.errors, cases[label][1]),
			"%s is refused: %s" % [label, "; ".join(result.errors)])
	var clipping := base.duplicate(true)
	clipping["type"] = "newspaper_clipping"
	clipping.erase("storage")
	var shelved := BookLoader.parse_dictionary(clipping, "clipping.json")
	clipping["storage"] = "correspondence"
	var posted := BookLoader.parse_dictionary(clipping, "clipping.json")
	t._check(shelved.is_ok() and shelved.book.storage == SHELF and posted.is_ok() and posted.book.storage == TRAY,
		"a clipping is shelved by default and may be authored as correspondence")


func _test_contacts_content() -> void:
	var edith := _library.character(EDITH_VISITOR)
	var henry := _library.character(HENRY_VISITOR)
	t._check(edith.contact != null and henry.contact != null, "both visitors have authored contact records")
	if edith.contact == null or henry.contact == null:
		return
	t._check(edith.contact.via != henry.contact.via and edith.contact.number != henry.contact.number
		and edith.contact.via.contains("school") and henry.contact.via.contains("post office"),
		"the two contacts are distinct, and neither is a personal telephone")
	t._check(not edith.contact.instructions.is_empty() and not henry.contact.instructions.is_empty(), "each contact says how to send word")
	var digits := RegEx.create_from_string("\\d{5,}")
	t._check(digits.search(edith.contact.number) == null and digits.search(henry.contact.number) == null,
		"the numbers are period exchange names, not real-looking telephone numbers")

	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/characters/char_demo_henry_ashdown.json"))
	data["contact"] = {"via": "", "instructions": 3, "fax": "x"}
	var broken := CharacterLoader.parse_dictionary(data, "henry.json")
	for expected: String in ["contact.via", "contact.instructions", "contact.fax is not supported"]:
		t._check(not broken.is_ok() and t._any_contains(broken.errors, expected), "a malformed contact is reported: %s" % expected)
	data.erase("contact")
	t._check(CharacterLoader.parse_dictionary(data, "henry.json").is_ok(), "a character may have no contact (not every character is a visitor)")
	var without := LibraryLoader.load_file(NO_CONTACT_LIBRARY)
	t._check(not without.is_ok() and t._any_contains(without.errors, "\"char_test_no_contact\" has no contact")
		and without.inquiry(&"case_test_no_contact") == null, "a visitor's inquiry whose visitor has no contact is reported and not loaded")


# --- Session: storage --------------------------------------------------------------

func _test_storage_rules() -> void:
	var session := GameSession.new(_library)
	t._check(session.desk_resources() == [HANDLING] and session.stored_resources(SHELF) == [MAPS_BOOK, SURVEY, DAYBOOK, HANDBOOK, MARKS, BIBLE]
		and session.stored_resources(TRAY).is_empty(), "a new game has the starting book on the desk, the rest on the shelf, an empty tray")
	t._check(session.home_storage(DAYBOOK) == SHELF and session.home_storage(LETTER) == TRAY, "each resource has its home storage")
	t._check(session.retrieve_to_desk(DAYBOOK) and session.desk_resources() == [HANDLING, DAYBOOK] and not session.stored_resources(SHELF).has(DAYBOOK),
		"retrieving takes a book from the shelf to the top of the desk")
	t._check(session.retrieve_to_desk(DAYBOOK) and session.desk_resources() == [HANDLING, DAYBOOK], "retrieving it again changes nothing")
	t._check(session.retrieve_to_desk(HANDLING) and session.desk_resources() == [DAYBOOK, HANDLING], "retrieving a book on the desk brings it to the front")
	t._check(not session.retrieve_to_desk(LETTER) and not session.retrieve_to_desk(&"book_test_unknown"),
		"an unavailable or unknown resource cannot be retrieved")
	t.take_on(session, EDITH)
	session.record_page_viewed(DAYBOOK, P_SPRING)
	session.collect_evidence(EDITH, P_SPRING)
	t._check(session.move_on_desk(DAYBOOK, Vector2(0.9, 1.4)) and session.workspace.desk_entry(DAYBOOK).position == Vector2(0.9, 1.0)
		and session.desk_resources().back() == DAYBOOK, "moving a book clamps it to the desk and lays it on top")
	t._check(session.return_to_storage(DAYBOOK) and not session.is_on_desk(DAYBOOK) and session.stored_resources(SHELF).has(DAYBOOK)
		and not session.return_to_storage(DAYBOOK), "a book is returned to the shelf once")
	t._check(session.is_available(DAYBOOK) and session.workspace.page_for(DAYBOOK) == P_SPRING and session.is_collected(EDITH, P_SPRING)
		and session.progress.encountered_resources.has(DAYBOOK), "a returned book keeps its reading position, its encounters and the evidence taken from it")
	t._check(not session.move_on_desk(DAYBOOK, Vector2(0.1, 0.1)), "a book on the shelf cannot be moved on the desk")
	session.retrieve_to_desk(DAYBOOK)
	t._check(session.workspace.desk_entry(DAYBOOK).position == Vector2(0.9, 1.0) and session.workspace.desk.filter(
		func(entry: WorkspaceState.DeskEntry) -> bool: return entry.resource_id == DAYBOOK).size() == 1,
		"retrieved again, it lies where it was left: one entry, no duplicate")
	var twice: Array[WorkspaceState.DeskEntry] = [WorkspaceState.DeskEntry.new(DAYBOOK, true, Vector2.ZERO), WorkspaceState.DeskEntry.new(DAYBOOK, false, Vector2.ONE)]
	t._check(not session.set_desk_layout(twice), "a desk layout with the same resource twice is refused")

	# Correspondence: unread is a state of the letter, not of where it lies.
	session.advance_day(1)
	var day3 := session.advance_day(2)
	t._check(day3.events.size() == 1 and session.in_drop_box(LETTER) and session.stored_resources(TRAY).is_empty()
		and not session.retrieve_to_desk(LETTER) and session.is_unread(LETTER),
		"the post leaves the professor's letter in the drop box, unread; nothing takes it to the desk from its tray")
	t._check(session.take_from_drop_box(LETTER, false) and session.stored_resources(TRAY) == [LETTER] and not session.is_on_desk(LETTER)
		and session.is_unread(LETTER), "put in the tray from the drop box, it is there, still unread")
	session.retrieve_to_desk(LETTER)
	t._check(session.is_on_desk(LETTER) and session.is_unread(LETTER), "on the desk it is still unread")
	session.return_to_storage(LETTER)
	session.record_page_viewed(LETTER, P_ODDMENTS)
	t._check(not session.is_unread(LETTER) and session.stored_resources(TRAY) == [LETTER], "read in the tray, it is read, and stays in the tray")
	t._check(not session.is_unread(HANDLING) and session.is_unread(MAPS_BOOK) == false, "the starting books are never marked unread")
	var restored := _round_trip(session)
	t._check(restored != null and restored.stored_resources(TRAY) == [LETTER] and not restored.is_unread(LETTER)
		and restored.desk_resources() == session.desk_resources() and restored.workspace.desk_entry(DAYBOOK).position == Vector2(0.9, 1.0),
		"storage, stacking and read state survive a restart")


# --- Session: the visitor lifecycle ------------------------------------------------

func _test_visit_lifecycle_rules() -> void:
	var session := GameSession.new(_library)
	var changes: Array[int] = [0]
	session.changed.connect(func() -> void: changes[0] += 1)
	t._check(session.visit_stage(EDITH) == ProgressState.VISIT_ARRIVING and session.next_arrival() == EDITH and session.visitors_at_door().is_empty(),
		"pending initial arrival: Edith is expected, nobody is at the door")
	t._check(not session.seat_visitor(EDITH) and not session.receive_case(EDITH) and not session.knows_contact(EDITH_VISITOR),
		"she cannot be seated or received before she arrives")
	t._check(session.announce_arrival(EDITH) and session.is_at_door(EDITH) and not session.announce_arrival(EDITH) and session.next_arrival() == &"",
		"announced: she knocks once and waits at the door")
	t._check(session.seat_visitor(EDITH) and session.seated_case_id() == EDITH and session.seat_visitor(EDITH) and session.visitors_at_door().is_empty(),
		"invited in for the initial consultation (inviting again is harmless)")
	t._check(not session.knows_contact(EDITH_VISITOR) and session.known_contacts().is_empty() and not session.is_received(EDITH),
		"being seated is not receipt, and does not yet give her contact")
	t._check(session.defer_consultation(EDITH) and not session.is_at_door(EDITH) and not session.is_received(EDITH)
		and session.is_deferred_away(EDITH) and session.knows_contact(EDITH_VISITOR) and session.visit_stage(EDITH) == &"",
		"deferring an initial consultation: she leaves her contact and goes home, her question unreceived")
	session.advance_day(1)
	t._check(session.visit_stage(EDITH) == &"" and session.expected_arrivals() == [HENRY] and session.is_deferred_away(EDITH),
		"a day later she does not come back on her own; Henry is now expected")
	t._check(session.announce_arrival(HENRY) and session.defer_at_door(HENRY) and session.is_deferred_away(HENRY)
		and session.knows_contact(HENRY_VISITOR) and not session.is_received(HENRY) and session.visitors_at_door().is_empty(),
		"asked at the door to come another time, Henry leaves his contact and goes home, unreceived")
	t._check(session.progress.received_cases.is_empty() and session.open_case_ids().is_empty() and session.deferred_away_cases() == [EDITH, HENRY],
		"knowing their contacts receives nothing: both questions are deferred, none open")
	t._check(session.request_initial_consultation(HENRY) == GameSession.ReturnRequest.REQUESTED
		and session.request_initial_consultation(HENRY) == GameSession.ReturnRequest.ALREADY_EXPECTED
		and session.request_return(HENRY) == GameSession.ReturnRequest.NOT_OPEN and session.expected_arrivals() == [HENRY]
		and not session.is_received(HENRY) and session.is_deferred(HENRY), "a call arranges one first consultation, and receives nothing")
	session.request_visit(EDITH)
	t._check(session.announce_arrival(HENRY) and session.announce_arrival(EDITH) and _ids(session.visitors_at_door()) == [HENRY, EDITH],
		"they come back and wait in the order called")
	t._check(session.seat_visitor(HENRY) and not session.seat_visitor(EDITH) and session.seated_case_id() == HENRY,
		"one visitor sits across the desk at a time, whoever the player chooses")
	t._check(not session.dismiss_visitor(HENRY) and session.seated_case_id() == HENRY, "an initial consultation cannot be dismissed as a return visit")
	t._check(session.receive_case(HENRY) and session.is_visitor_away(HENRY) and session.seated_case_id() == &"" and not session.is_deferred(HENRY)
		and session.progress.deferred_cases == [EDITH], "receipt: Henry's inquiry is open, no longer deferred, and he goes home")
	t._check(not session.receive_case(HENRY) and session.progress.received_cases == [HENRY], "an inquiry is received once")
	t._check(session.seat_visitor(EDITH) and session.receive_case(EDITH) and session.known_contacts() == [EDITH_VISITOR, HENRY_VISITOR]
		and session.progress.deferred_cases.is_empty(), "Edith is seen and received in her turn; contacts are kept in the order they were given")
	for day in [2, 3, 4]:
		session.advance_day(day)
	# (A new visitor, with the Bible inquiry, is expected from day 4; that is a first visit.)
	t._check(session.is_visitor_away(EDITH) and session.is_visitor_away(HENRY) and not session.expected_arrivals().has(EDITH)
		and not session.expected_arrivals().has(HENRY) and session.visitors_at_door().is_empty(), "days pass while both are at home: nobody returns on their own")
	t._check(session.submit_findings(EDITH).outcome == GameSession.SubmitOutcome.NOT_SEATED, "findings cannot be presented to someone at home")
	var before := changes[0]
	t._check(not session.announce_arrival(EDITH) and not session.seat_visitor(EDITH) and not session.dismiss_visitor(EDITH)
		and not session.defer_consultation(EDITH) and changes[0] == before, "lifecycle steps out of order change nothing")


func _test_telephone_rules() -> void:
	var session := GameSession.new(_library)
	t._check(session.request_return(EDITH) == GameSession.ReturnRequest.NOT_OPEN and not session.can_request_return(EDITH)
		and session.visit_stage(EDITH) == ProgressState.VISIT_ARRIVING, "an inquiry not yet received cannot be the subject of a call")
	t.take_on(session, EDITH)
	t._check(session.can_request_return(EDITH) and _ids(session.cases_of_contact(EDITH_VISITOR)) == [EDITH], "after receipt her contact offers her open inquiry")
	# Empty findings: the call checks nothing.
	t._check(session.request_return(EDITH) == GameSession.ReturnRequest.REQUESTED and session.expected_arrivals() == [EDITH]
		and session.findings(EDITH).evidence.is_empty(), "a return can be requested with no findings at all")
	t._check(session.request_return(EDITH) == GameSession.ReturnRequest.ALREADY_EXPECTED and session.expected_arrivals() == [EDITH]
		and not session.can_request_return(EDITH), "asking twice queues one visit")
	session.announce_arrival(EDITH)
	t._check(session.request_return(EDITH) == GameSession.ReturnRequest.ALREADY_EXPECTED and _ids(session.visitors_at_door()) == [EDITH],
		"asking while she is at the door changes nothing")
	session.seat_visitor(EDITH)
	var empty := session.submit_findings(EDITH)
	t._check(empty.outcome == GameSession.SubmitOutcome.INCORRECT and session.is_open(EDITH) and session.is_visitor_away(EDITH),
		"an empty presentation is allowed: wrong, the inquiry stays open, and she goes home")
	t._check(session.can_request_return(EDITH), "after a wrong presentation she can be asked back again")
	# Wrong findings, then a repeat call, then the right ones.
	_view_and_collect(session, EDITH, [P_SPRING, P_LAKE])
	session.inspect_pin(MAP_ID, HARBOUR)
	session.propose_location(EDITH, MAP_ID, HARBOUR)
	var wrong: GameSession.Submission = t.present(session, EDITH)
	t._check(wrong.outcome == GameSession.SubmitOutcome.INCORRECT and session.findings(EDITH).evidence == [P_SPRING, P_LAKE]
		and session.progress.story_flags.is_empty(), "wrong findings: no effects, findings intact")
	_view_and_collect(session, EDITH, [P_FIRST_DAY])
	session.inspect_pin(MAP_ID, FORD)
	session.propose_location(EDITH, MAP_ID, FORD)
	t._check(session.request_return(EDITH) == GameSession.ReturnRequest.REQUESTED, "a new call after she left")
	var unlocks: Array[int] = [0]
	session.availability_changed.connect(func() -> void: unlocks[0] += 1)
	var right: GameSession.Submission = t.present(session, EDITH)
	t._check(right.is_resolved() and session.is_resolved(EDITH) and unlocks[0] == 1 and session.stored_resources(TRAY) == [CARROW_LETTER]
		and session.is_unread(CARROW_LETTER), "the right findings resolve it, and her letter is delivered to the tray, unread")
	t._check(session.visit_stage(EDITH) == &"" and not session.is_visitor_away(EDITH) and session.seated_case_id() == &"", "she leaves for good")
	t._check(session.request_return(EDITH) == GameSession.ReturnRequest.NOT_OPEN and session.knows_contact(EDITH_VISITOR)
		and _ids(session.cases_of_contact(EDITH_VISITOR)) == [EDITH] and not session.can_request_return(EDITH),
		"a resolved inquiry is not offered for a return; the contact stays in the directory")
	t._check(t.present(session, EDITH).outcome == GameSession.SubmitOutcome.NOT_OPEN and unlocks[0] == 1
		and session.progress.demonstrated_connections.size() == 2, "nothing is applied twice")

	# Dismissal: a returning visitor can be seen out without presenting anything.
	var other := GameSession.new(_library)
	t.take_on(other, EDITH)
	other.request_return(EDITH)
	other.announce_arrival(EDITH)
	other.seat_visitor(EDITH)
	t._check(not other.defer_consultation(EDITH) and other.dismiss_visitor(EDITH) and other.is_visitor_away(EDITH) and other.is_open(EDITH),
		"\"Not yet\" sends a returning visitor home without presenting; the inquiry is unchanged")


## Both inquiries, through the lifecycle, resolved in either order with restarts
## between every step.
func _test_both_inquiries_through_the_lifecycle() -> void:
	for order: Array in [[EDITH, HENRY], [HENRY, EDITH]]:
		var label := "%s first" % ("Edith" if order[0] == EDITH else "Henry")
		var session := GameSession.new(_library)
		session.advance_day(1)
		session = _round_trip(session)
		for case_id: StringName in [HENRY, EDITH]:
			t.take_on(session, case_id)
			session = _round_trip(session)
		session.advance_day(2)
		t.collect_post(session)
		session = _round_trip(session)
		_view_and_collect(session, EDITH, [P_SPRING, P_RETURN])
		_view_and_collect(session, HENRY, [P_FAIR, P_ODDMENTS])
		session.inspect_pin(MAP_ID, FORD)
		session.propose_location(EDITH, MAP_ID, FORD)
		session.inspect_pin(MAP_ID, TOWER)
		session.propose_location(HENRY, MAP_ID, TOWER)
		for case_id: StringName in order:
			session.request_return(case_id)
			session = _round_trip(session)
			session.announce_arrival(case_id)
			session = _round_trip(session)
			session.seat_visitor(case_id)
			session = _round_trip(session)
			t._check(session != null and session.submit_findings(case_id).is_resolved(), "%s: %s resolves after a call and restarts" % [label, case_id])
			session = _round_trip(session)
			if session == null:
				return
		t._check(session.progress.resolved_cases == order and session.progress.received_cases.size() == 2
			and session.progress.demonstrated_connections.size() == 4 and session.progress.applied_events == [&"event_demo_day_3_post"]
			and session.stored_resources(TRAY) == [CARROW_LETTER, LETTER] and session.progress.visits.is_empty(),
			"%s: both resolved once, every delivery once, nobody left visiting" % label)


## Encodes, decodes and re-encodes at every visit stage: nothing duplicates.
func _test_restart_at_every_stage() -> void:
	var session := GameSession.new(_library)
	var steps: Array[Array] = [
		["pending arrival", func(_s: GameSession) -> void: pass],
		["at the door", func(s: GameSession) -> void: s.announce_arrival(EDITH)],
		["seated for the first time", func(s: GameSession) -> void: s.seat_visitor(EDITH)],
		["away after receipt", func(s: GameSession) -> void: s.receive_case(EDITH)],
		["return requested", func(s: GameSession) -> void: s.request_return(EDITH)],
		["back at the door", func(s: GameSession) -> void: s.announce_arrival(EDITH)],
		["seated for a return", func(s: GameSession) -> void: s.seat_visitor(EDITH)],
		["away after a wrong presentation", func(s: GameSession) -> void: s.submit_findings(EDITH)],
	]
	var expected_stages: Array[StringName] = [ProgressState.VISIT_ARRIVING, ProgressState.VISIT_AT_DOOR, ProgressState.VISIT_SEATED, &"",
		ProgressState.VISIT_ARRIVING, ProgressState.VISIT_AT_DOOR, ProgressState.VISIT_SEATED, &""]
	for i in steps.size():
		var step := steps[i]
		(step[1] as Callable).call(session)
		var encoded := JSON.stringify(SaveCodec.encode(session))
		var restored := _round_trip(session)
		t._check(restored != null and JSON.stringify(SaveCodec.encode(restored)) == encoded and not restored.started_with_changes()
			and restored.visit_stage(EDITH) == expected_stages[i], "restarting %s restores exactly that state, applying nothing" % step[0])
		if restored == null:
			return
		t._check(restored.progress.received_cases.size() <= 1 and restored.expected_arrivals().size() <= 1
			and restored.visitors_at_door().size() <= 1, "restarting %s duplicates no receipt or visit" % step[0])
		session = restored
	t._check(session.is_visitor_away(EDITH) and session.is_open(EDITH) and session.progress.received_cases == [EDITH],
		"after every stage, Edith is at home with her inquiry open, received once")


# --- Saves: Build 004 migration and version 3 validation ------------------------------

func _test_build004_migration() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(BUILD004_TWO_OPEN))
	t._check(raw is Dictionary and raw["save_version"] == 2 and not raw["progress"].has("visits") and not raw["progress"].has("known_contacts"),
		"the fixture is a real Build 004 save, written by the Build 004 encoder")
	if not raw is Dictionary:
		return
	var original := JSON.stringify(raw)
	var migrated := SaveCodec.migrate_v2(raw, _library)
	t._check(JSON.stringify(raw) == original, "migration does not modify its input")
	t._check(JSON.stringify(SaveCodec.migrate_v2(raw, _library)) == JSON.stringify(migrated), "migration is deterministic")
	t._check(migrated["save_version"] == 3 and migrated["progress"]["visits"] == []
		and migrated["progress"]["known_contacts"] == [String(EDITH_VISITOR), String(HENRY_VISITOR)]
		and migrated["workspace"]["open_view"] == {"kind": "book", "id": String(SURVEY), "from": ""},
		"open inquiries become visitors at home with known contacts; the open book keeps its view")
	var decoded := SaveCodec.decode(raw, _library)
	t._check(decoded.is_ok() and decoded.migrated_from == 2 and decoded.saved_content_version == "demo-2",
		"a Build 004 save loads with the new content: %s" % "; ".join(decoded.errors))
	if decoded.is_ok():
		var session := GameSession.new(_library, decoded.progress, decoded.workspace)
		t._check(session.progress.day == 3 and session.is_open(EDITH) and session.is_open(HENRY) and session.selected_case_id() == HENRY
			and session.findings(EDITH).evidence == [P_SPRING, P_FIRST_DAY] and session.findings(HENRY).pin_id == TOWER,
			"day, both open inquiries, their findings and the selection come through")
		t._check(session.is_visitor_away(EDITH) and session.is_visitor_away(HENRY) and session.can_request_return(EDITH) and session.can_request_return(HENRY),
			"both visitors are at home and can be telephoned")
		t._check(session.is_on_desk(LETTER) and session.is_unread(LETTER) and session.is_on_desk(SURVEY) and not session.is_on_desk(DAYBOOK)
			and session.stored_resources(SHELF) == [MAPS_BOOK, DAYBOOK, HANDBOOK, MARKS, BIBLE], "the letter stays on the desk, unread; a shelved book stays shelved (the new Bible, handbook and book of marks join it)")
		t._check(not session.started_with_changes() and session.progress.applied_events == [&"event_demo_day_3_post"],
			"loading applies and delivers nothing again")

	var resolved := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(BUILD004_RESOLVED)), _library)
	t._check(resolved.is_ok() and resolved.migrated_from == 2, "a Build 004 save with a resolved inquiry and a new visitor loads: %s" % "; ".join(resolved.errors))
	if resolved.is_ok():
		var session := GameSession.new(_library, resolved.progress, resolved.workspace)
		t._check(session.is_resolved(EDITH) and session.is_on_desk(CARROW_LETTER) and not session.is_unread(CARROW_LETTER)
			and session.known_contacts() == [EDITH_VISITOR], "the resolved inquiry stays resolved, its letter where it was, read")
		t._check(session.seated_case_id() == HENRY and not session.is_received(HENRY) and session.workspace.open_view == WorkspaceState.VIEW_VISITOR,
			"the visitor who was in the chair is seated for his first consultation")
		t._check(not session.knows_contact(HENRY_VISITOR), "his contact is not known before his inquiry is received")
	var waiting := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(BUILD004_WAITING)), _library)
	t._check(waiting.is_ok() and waiting.progress.visits == {EDITH: ProgressState.VISIT_SEATED} and waiting.progress.known_contacts == [EDITH_VISITOR],
		"a Build 004 save open at a waiting visitor seats her for a return consultation: %s" % "; ".join(waiting.errors))

	# Build 003 goes through both migrations.
	var v1: Variant = JSON.parse_string(FileAccess.get_file_as_string(BUILD003_IN_PROGRESS))
	var chained := SaveCodec.migrate_v2(SaveCodec.migrate_v1(v1), _library)
	t._check(chained["save_version"] == 3 and chained["progress"]["visits"] == [] and chained["progress"]["known_contacts"] == [String(EDITH_VISITOR)],
		"a Build 003 save migrates through version 2 to version 3, its visitor at home with her contact known")

	# An unplaceable visitor view (Build 004 never wrote one) is normalized to the desk.
	var odd: Dictionary = JSON.parse_string(original)
	odd["workspace"]["open_view"] = {"kind": "visitor", "id": String(EDITH)}
	odd["progress"]["resolved_cases"] = []
	var normalized := SaveCodec.migrate_v2(odd, _library)
	t._check(normalized["workspace"]["open_view"] == {"kind": "visitor", "id": String(EDITH), "from": ""}
		and normalized["progress"]["visits"] == [{"case_id": String(EDITH), "stage": "seated"}], "a visitor view of an open inquiry seats that visitor")
	odd["workspace"]["open_view"] = {"kind": "visitor", "id": "case_test_unknown"}
	t._check(SaveCodec.migrate_v2(odd, _library)["workspace"]["open_view"] == {"kind": "", "id": "", "from": ""},
		"a visitor view that cannot be placed returns to the desk")
	odd["workspace"]["open_view"] = {}
	t._check(SaveCodec.migrate_v2(odd, _library)["workspace"]["open_view"] == {"kind": "", "id": "", "from": ""}, "an empty view becomes no view")


func _test_version3_validation() -> void:
	var session := GameSession.new(_library)
	t.take_on(session, EDITH)
	session.advance_day(1)
	session.announce_arrival(HENRY)
	session.seat_visitor(HENRY)
	session.set_open_view(WorkspaceState.VIEW_VISITOR, HENRY)
	var encoded := SaveCodec.encode(session)
	t._check(SaveCodec.decode(JSON.parse_string(JSON.stringify(encoded)), _library).is_ok(), "the base version 3 save decodes")
	var cases := {
		"an unknown visit stage": func(d: Dictionary) -> void: d["progress"]["visits"][0]["stage"] = "lounging",
		"a duplicated visit": func(d: Dictionary) -> void: d["progress"]["visits"].append(d["progress"]["visits"][0]),
		"two seated visitors": func(d: Dictionary) -> void: d["progress"]["visits"].append({"case_id": String(EDITH), "stage": "seated"}),
		"a visit for an unknown case": func(d: Dictionary) -> void: d["progress"]["visits"].append({"case_id": "case_test_unknown", "stage": "arriving"}),
		"a visitor who could not yet be expected": func(d: Dictionary) -> void:
			d["progress"]["day"] = 1
			d["workspace"]["open_view"] = {"kind": "", "id": "", "from": ""},
		"a malformed visit": func(d: Dictionary) -> void: d["progress"]["visits"].append({"case_id": String(EDITH)}),
		"visits that are not a list": func(d: Dictionary) -> void: d["progress"]["visits"] = {},
		"no visits": func(d: Dictionary) -> void: d["progress"].erase("visits"),
		"a forgotten contact": func(d: Dictionary) -> void: d["progress"]["known_contacts"] = [],
		"a contact never given": func(d: Dictionary) -> void: d["progress"]["known_contacts"].append(String(HENRY_VISITOR)),
		"no contacts": func(d: Dictionary) -> void: d["progress"].erase("known_contacts"),
		"a visitor view of someone not seated": func(d: Dictionary) -> void: d["workspace"]["open_view"]["id"] = String(EDITH),
		"a view with no origin": func(d: Dictionary) -> void: d["workspace"]["open_view"].erase("from"),
		"a book read from the wrong storage": func(d: Dictionary) -> void:
			d["workspace"]["open_view"] = {"kind": "book", "id": String(DAYBOOK), "from": "inbox"},
		"the notebook from a visitor nobody is": func(d: Dictionary) -> void:
			d["progress"]["visits"] = []
			d["workspace"]["open_view"] = {"kind": "notebook", "id": "", "from": "visitor"},
		"an unknown origin": func(d: Dictionary) -> void: d["workspace"]["open_view"] = {"kind": "shelf", "id": "", "from": "garden"},
	}
	for label: String in cases:
		var mutated: Dictionary = JSON.parse_string(JSON.stringify(encoded))
		(cases[label] as Callable).call(mutated)
		var result := SaveCodec.decode(mutated, _library)
		t._check(result.status == SaveCodec.Status.INVALID and not result.errors.is_empty() and result.progress == null,
			"a save with %s is refused, never treated as a fresh game (%s)" % [label, "; ".join(result.errors)])
	var valid_views := {
		"the shelf": {"kind": "shelf", "id": "", "from": ""},
		"the tray": {"kind": "inbox", "id": "", "from": ""},
		"the telephone": {"kind": "telephone", "id": "", "from": ""},
		"a book read at the shelf": {"kind": "book", "id": String(MAPS_BOOK), "from": "shelf"},
		"the notebook during a consultation": {"kind": "notebook", "id": "", "from": "visitor"},
	}
	for label: String in valid_views:
		var mutated: Dictionary = JSON.parse_string(JSON.stringify(encoded))
		var view: Dictionary = valid_views[label]
		mutated["workspace"]["open_view"] = view
		# Facing the wall where that view is reached (Build 011).
		var required := OfficeRoom.facing_for(StringName(view["kind"]), StringName(view["from"]))
		mutated["workspace"]["facing"] = String(OfficeRoom.DESK if required == OfficeRoom.ANY else required)
		if required != OfficeRoom.DESK and required != OfficeRoom.ANY:
			# Standing at a wall, nobody can be seated across the desk: Henry waits at the door.
			for visit: Dictionary in mutated["progress"]["visits"]:
				if visit["stage"] == String(ProgressState.VISIT_SEATED):
					visit["stage"] = String(ProgressState.VISIT_AT_DOOR)
		var result := SaveCodec.decode(mutated, _library)
		t._check(result.is_ok(), "a save open at %s decodes: %s" % [label, "; ".join(result.errors)])


## The Build 004 check assumed a case stays eligible until it is resolved. Example:
## a case eligible only while a flag is set; a day 1 event sets it and a day 2 event
## clears it; the solution's book arrives on day 3. Its visitor came on day 1 and stays
## expected, so the case is reachable; the check now agrees.
func _test_reachability_limitation() -> void:
	var archive := ArchiveTests.new(t)
	archive._library = _library
	var narrowing := archive._fixture(
		[archive._case("case_test_window", {"required_flags": {"test_window_open": true}}, [P_THANKS], TOWER)],
		[archive._event("event_test_window_opens", {}, {"set_flags": {"test_window_open": true}}),
			archive._event("event_test_window_closes", {"min_day": 2}, {"set_flags": {"test_window_open": false}}),
			archive._event("event_test_book_arrives", {"min_day": 3}, {"unlock_items": [String(CARROW_LETTER)]})])
	var problems := ProgressionCheck.run(narrowing)
	t._check(not t._any_contains(problems, "case_test_window"),
		"a case whose predicate stops holding after its visitor was expected is still reachable: %s" % "; ".join(problems))
	var session := GameSession.new(narrowing)
	t._check(session.expected_arrivals() == [&"case_test_window"], "the session expects its visitor on day 1, as the check assumes")
	session.advance_day(1)
	session.advance_day(2)
	t._check(not session.is_eligible(narrowing.inquiry(&"case_test_window")) and session.expected_arrivals() == [&"case_test_window"]
		and session.is_available(CARROW_LETTER), "on day 3 the predicate no longer holds, yet the visitor is still expected and the book has come")
	t.take_on(session, &"case_test_window")
	_view_and_collect(session, &"case_test_window", [P_THANKS])
	session.inspect_pin(MAP_ID, TOWER)
	session.propose_location(&"case_test_window", MAP_ID, TOWER)
	t._check(t.present(session, &"case_test_window").is_resolved(), "and the case can be resolved")
	var never := archive._fixture(
		[archive._case("case_test_closed", {"min_day": 2, "required_flags": {"test_window_open": true}}, [P_SPRING], FORD)],
		[archive._event("event_test_window_opens", {}, {"set_flags": {"test_window_open": true}}),
			archive._event("event_test_window_closes", {"min_day": 2}, {"set_flags": {"test_window_open": false}})])
	t._check(t._any_contains(ProgressionCheck.run(never), "case_test_closed can never become eligible"),
		"a case whose window closes before any checkpoint sees it is still reported")


# --- Office scene ------------------------------------------------------------------

## Nothing fixed lies on the desk: a book placed anywhere on it can be used.
func _test_desk_is_unobstructed() -> void:
	var office: HistorianOffice = await t._new_office()
	var seated_desk := office.desk_surface.get_global_rect()
	for fixture: Control in [office.door, office.calendar, office.notebook_button, office.wall_map, office.office_window,
			office.desk_front, office.turn_left_button, office.turn_right_button, office.turn_around_button]:
		t._check(not office.desk_surface.is_ancestor_of(fixture) and not fixture.get_global_rect().grow(-0.5).intersects(seated_desk),
			"%s is outside the seated view's desktop" % fixture.name)
	await t.open_board(office)
	var desk := office.workspace.get_global_rect()
	for control: Control in office.board.header_buttons():
		t._check(not office.workspace.is_ancestor_of(control) and not control.get_global_rect().grow(-0.5).intersects(desk),
			"the board's %s is outside its desk" % control.name)
	var book := office.book_object_for(HANDLING)
	for corner: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1), Vector2.ONE, Vector2(0.5, 0.5)]:
		book.normalized_position = corner
		book.apply_normalized_position()
		await t._frames(1)
		t._click(t._centre(book))
		await t._frames(1)
		t._check(office.reader.is_open() and t._reader_title(office) == "Notes on Handling Old Books",
			"a book at desk position %s is reached by a click: nothing intercepts it" % corner)
		office.reader.close()
	# Moving or opening a book never navigates anywhere else.
	t._drag(t._centre(book) + Vector2(0, -40), Vector2(-4000, 3000))
	t._check(office.is_at_board() and t._inside(book.get_global_rect(), desk), "dragging into the desk's corner navigates nowhere")
	await t._free(office)


## Putting a book away keeps everything learned from it; taking it out again
## restores the reading context.
func _test_put_away_keeps_research() -> void:
	var path: String = t.save_slot("put_away")
	var office: HistorianOffice = await t._new_office(path)
	var session := office.session
	await t.arrive_all(office)
	await t.answer_and_invite(office, EDITH)
	t._click(t._centre(office.visitor_view.primary_button()))
	office.visitor_view.close()
	t._check(session.is_open(EDITH), "the inquiry is taken on before research")
	await t.take_out(office, DAYBOOK)
	await t.open_board(office)
	office.open_book(DAYBOOK)
	await t._frames(1)
	while office.reader.current_page().id != P_SPRING:
		t._click(t._centre(office.reader.get_node("%NextButton")))
	t._click(t._centre(office.reader.get_node("%CollectButton")))
	office.reader.close()
	var daybook := office.book_object_for(DAYBOOK)
	var put_presses: Array[int] = [0]
	daybook.put_away_requested.connect(func() -> void: put_presses[0] += 1)
	t._touch(t._centre(daybook.put_away_button()), true)
	t._touch(t._centre(daybook.put_away_button()), false)
	t._check(put_presses[0] == 1 and not daybook.visible and not session.is_on_desk(DAYBOOK) and not office.turn_left_button.has_focus()
		and office.is_at_board(), "a touch tap on Put away returns the book to the shelf exactly once; the player stays at the board")
	t._check(session.is_collected(EDITH, P_SPRING) and session.workspace.page_for(DAYBOOK) == P_SPRING,
		"the evidence taken from it and its reading position are kept")
	office.open_notebook()
	t._check(office.notebook.summary_for(EDITH).displayed_text().contains("Third Week of Spring"), "the notebook still lists the page")
	office.notebook.close()
	await t._free(office)
	var again: HistorianOffice = await t._new_office(path)
	t._check(not again.is_on_desk(DAYBOOK) and again.session.stored_resources(SHELF).has(DAYBOOK), "after a restart the book is still on the shelf")
	await t.go_to(again, again.bookcase)
	t._click(t._centre(again.bookcase))
	await t._frames(2)
	await t.click_visible(again.shelf_view.spine_for(DAYBOOK))
	await t._frames(1)
	t._check(again.reader.is_open() and again.reader.current_page().id == P_SPRING and again.reader.is_collect_selected(),
		"read from the shelf, it opens at its page, shown as collected")
	again.reader.close()
	await t.click_visible(again.shelf_view.take_button(DAYBOOK))
	t._check(again.is_on_desk(DAYBOOK) and again.session.desk_resources().count(DAYBOOK) == 1, "taken to the desk once")
	await t._free(again)


## Letters live in the tray on the rear wall, at desktop and phone-landscape sizes.
func _test_tray_in_office(window_size: Vector2i) -> void:
	t.root.size = window_size
	var office: HistorianOffice = load(t.OFFICE_SCENE).instantiate()
	office.save_path = ""
	t.root.add_child(office)
	await t._frames(3)
	var screen := office.get_global_rect()
	for i in 4:  # two days, each through its evening (Build 013)
		office.open_calendar()
		await t._frames(1)
		office.calendar_view.advance_button().pressed.emit()
		office.calendar_view.close()
	await t._frames(1)
	t._check(t._inside(office.drop_box.get_global_rect(), screen) and office.drop_box.badge_text() == "Post"
		and office.turn_around_button.badge_text().is_empty(), "on day 3 the drop box by the door says post has come at %s" % window_size)
	await t.fetch_post(office)
	var tray := office.correspondence_tray
	t._check(office.turn_around_button.badge_text() == "New", "on day 3 the way to the rear wall says something new is there at %s" % window_size)
	await t.go_to(office, tray)
	t._check(t._inside(tray.get_global_rect(), screen) and tray.badge_text().contains("1 unread"),
		"on day 3 the tray shows one unread letter at %s" % window_size)
	var opens: Array[int] = [0]
	tray.pressed.connect(func() -> void: opens[0] += 1)
	t._touch(t._to_window(t._centre(tray)), true)
	t._touch(t._to_window(t._centre(tray)), false)
	await t._frames(2)
	var inbox := office.inbox_view
	t._check(inbox.is_open() and opens[0] == 1, "a touch tap opens the tray close-up once at %s" % window_size)
	t._check(inbox.letter_button(LETTER) != null and t._inside(inbox.close_button().get_global_rect(), screen)
		and not inbox.displayed_text().contains("Notes on Handling"), "it lists the letter, and no book, at %s" % window_size)
	await t.click_visible(inbox.letter_button(LETTER))
	await t._frames(1)
	t._check(office.reader.is_open() and t._reader_title(office) == "A Letter from the Professor"
		and office.reader.close_button().text == "Back to tray" and not office.is_on_desk(LETTER),
		"the letter is read from the tray, which the reader returns to, at %s" % window_size)
	t._check(t._inside(office.reader.close_button().get_global_rect(), screen), "the way back is on screen at %s" % window_size)
	t._click(t._to_window(t._centre(office.reader.close_button())))
	await t._frames(1)
	t._check(inbox.is_open() and not office.session.is_unread(LETTER) and inbox.letter_button(LETTER).text.begins_with("Unread") == false
		and tray.badge_text().is_empty(), "back at the tray, the letter is read at %s" % window_size)
	t._check(office.turn_around_button.badge_text().is_empty(), "with the letter read, the way to the rear wall is no longer marked at %s" % window_size)
	await t.click_visible(inbox.take_button(LETTER))
	await t._frames(2)
	var letter := office.book_object_for(LETTER)
	t._check(inbox.is_open() and office.facing() == OfficeRoom.REAR and inbox.take_button(LETTER) == null
		and inbox.letter_button(LETTER).disabled and inbox.displayed_text().contains("On the desk"),
		"taking the letter leaves the player at the tray, its row now saying it is on the desk, at %s" % window_size)
	t._check(letter.visible and letter.is_letter and t._inside(letter.get_global_rect(), office.workspace.get_global_rect())
		and office.shelf_view.spine_for(LETTER) == null, "taken out, it lies on the desk as a letter, never as a spine, at %s" % window_size)
	t._click(t._to_window(t._centre(inbox.close_button())))
	await t.open_board(office, LETTER)
	t._click(t._to_window(t._centre(letter.put_away_button())))
	t._check(not letter.visible and office.session.stored_resources(TRAY) == [LETTER] and office.is_at_board()
		and office.board.status_text().contains("correspondence tray"), "Put away returns it to the tray, not the shelf, at %s" % window_size)
	t._check(office.bookcase.book_count() == 6, "the shelf never holds a letter at %s" % window_size)
	await t._free(office)


## Each close-up and the reader return to where they were opened from.
func _test_view_return_context() -> void:
	var office: HistorianOffice = await t._new_office()
	t._check(not office.open_book(HANDLING), "from the chair a book on the desk is not opened past the board")
	office.open_board()
	office.open_book(HANDLING)
	t._check(office.reader.close_button().text == "Back to desk" and office.session.workspace.open_view_from == &"",
		"a book opened on the desk returns to the desk")
	office.reader.close()
	t._check(office.is_at_board() and office.book_object_for(HANDLING).has_focus(), "and focus comes back to it, on the board")
	t._check(not office.open_shelf() and not office.open_telephone() and not office.turn_to(OfficeRoom.LEFT),
		"from the board the walls are out of reach")
	office.return_to_chair()
	t._check(not office.open_shelf() and not office.open_telephone(), "from the chair the shelf and telephone are out of reach")
	office.turn_to(OfficeRoom.LEFT)
	office.open_shelf()
	await t._frames(1)
	t._check(not office.open_book(LETTER, WorkspaceState.VIEW_SHELF) and not office.open_book(HANDLING, WorkspaceState.VIEW_INBOX),
		"a resource opens only from its own storage")
	t._check(office.open_book(MAPS_BOOK, WorkspaceState.VIEW_SHELF) and office.session.workspace.open_view_from == WorkspaceState.VIEW_SHELF,
		"a book opens from the shelf")
	t._key(KEY_ESCAPE)
	t._check(office.shelf_view.is_open() and office.session.workspace.open_view == WorkspaceState.VIEW_SHELF, "Escape in the reader returns to the shelf")
	t._key(KEY_ESCAPE)
	t._check(office.facing() == OfficeRoom.LEFT and office.session.workspace.open_view == &"" and office.bookcase.has_focus(),
		"a second Escape returns to the wall the shelf stands against")
	t._key(KEY_ESCAPE)
	t._check(office.is_at_desk(), "a third returns to the chair")
	office.turn_to(OfficeRoom.REAR)
	office.open_telephone()
	await t._frames(1)
	t._check(office.telephone_view.displayed_text().contains(TelephoneView.EMPTY_TEXT) and office.telephone_view.request_button(EDITH) == null,
		"before anyone has left their details the directory is empty: no cast list in advance")
	t._click(t._centre(office.telephone_view.close_button()))
	t._check(office.facing() == OfficeRoom.REAR and not office.is_modal_open() and office.telephone.has_focus(),
		"the telephone close-up returns to the rear wall")
	await t._free(office)


## Arrivals begin only at the desk; leaving it suspends the presentation (one profile
## per visit, never replayed), never the visitor.
func _test_arrivals_wait_for_the_desk() -> void:
	var office: HistorianOffice = await t._new_office()
	var session := office.session
	var arrivals := office.arrivals
	var openers := {
		"the board": office.open_board,
		"a book": func() -> bool: return office.open_board() and office.open_book(HANDLING),
		"the map": office.open_map,
		"the left wall": func() -> bool: return office.turn_to(OfficeRoom.LEFT),
		"the shelf": func() -> bool: return office.turn_to(OfficeRoom.LEFT) and office.open_shelf(),
		"the tray": func() -> bool: return office.turn_to(OfficeRoom.REAR) and office.open_inbox(),
		"the telephone": func() -> bool: return office.turn_to(OfficeRoom.REAR) and office.open_telephone(),
		"the right wall": func() -> bool: return office.turn_to(OfficeRoom.RIGHT),
		"the notebook": office.open_notebook,
		"the calendar": office.open_calendar,
	}
	var closers := {
		"the board": office.return_to_chair,
		"a book": func() -> void: office.reader.close(); office.return_to_chair(),
		"the map": office.map_view.close,
		"the left wall": office.return_to_chair, "the right wall": office.return_to_chair,
		"the shelf": func() -> void: office.shelf_view.close(); office.return_to_chair(),
		"the tray": func() -> void: office.inbox_view.close(); office.return_to_chair(),
		"the telephone": func() -> void: office.telephone_view.close(); office.return_to_chair(),
		"the notebook": office.notebook.close, "the calendar": office.calendar_view.close,
	}
	var started: Array[StringName] = []
	arrivals.arrival_started.connect(func(case_id: StringName) -> void: started.append(case_id))
	var first := true
	for label: String in openers:
		t._check((openers[label] as Callable).call(), "%s opens" % label)
		t._check(arrivals.advance(1000.0) == &"" and not office.office_window.is_passer_visible()
			and session.visit_stage(EDITH) == ProgressState.VISIT_ARRIVING and office.door.state == OfficeDoor.State.QUIET,
			"no profile and no knock while %s is open" % label)
		if first:
			t._check(not arrivals.is_presenting(), "nothing begins while %s is open" % label)
		(closers[label] as Callable).call()
		await t._frames(1)
		# Each interruption after the pass keeps the full wait still to come; a short
		# step at the desk each time stays well inside it.
		arrivals.advance(0.25)
		t._check(office.office_window.is_passer_visible() == first and arrivals.current_arrival() == EDITH,
			("back at the desk, the profile passes the window (after %s)" if first
				else "back at the desk (after %s), the profile already seen does not pass again") % label)
		first = false
	t._check(started == [EDITH] and arrivals.profile_presented() and arrivals.seconds_to_knock() > 0.0,
		"one arrival started across all those interruptions, its profile shown once")
	await t._free(office)

	office = await t._new_office()
	session = office.session
	arrivals = office.arrivals
	started.clear()
	arrivals.arrival_started.connect(func(case_id: StringName) -> void: started.append(case_id))
	arrivals.arrival_seconds = ArrivalDirector.FAST_ARRIVAL_SECONDS
	arrivals.advance(1.0)
	t._check(office.office_window.is_passer_visible() and office.door.state == OfficeDoor.State.QUIET, "the window comes before the knock")
	t._check(arrivals.advance(1.5) == EDITH and office.door.state == OfficeDoor.State.KNOCKING and office.door.knock_count == 1
		and not office.office_window.is_passer_visible(), "then the knock, after the adjustable delay")
	t._check(started == [EDITH] and arrivals.advance(1000.0) == &"" and office.door.knock_count == 1, "one arrival, one knock")
	t._check(session.visit_stage(EDITH) == ProgressState.VISIT_AT_DOOR and office.is_at_desk(),
		"the announced visitor waits; nothing interrupts the player")

	# No starvation: a visitor expected while another waits at the door still arrives.
	# (Straight to the next day, as the session allows: through the evening, Edith
	# would be asked back for the morning; that is tested in day_night_tests.gd.)
	session.advance_day(session.progress.day)
	office._render_room()
	await t._frames(1)
	t._check(arrivals.advance(1000.0) == HENRY and _ids(session.visitors_at_door()) == [EDITH, HENRY]
		and office.door.visitor_count == 2, "the next visitor arrives while the first still waits")
	await t._free(office)
	t._check(ArrivalDirector.DEFAULT_ARRIVAL_SECONDS == 7.5 and ArrivalDirector.PASSING_SECONDS == 3.5 and ArrivalDirector.POST_PASS_SECONDS == 4.0
		and ArrivalDirector.FAST_ARRIVAL_SECONDS < ArrivalDirector.DEFAULT_ARRIVAL_SECONDS,
		"the default arrival is a pass of 3.5 seconds then 4 seconds to the knock, with a faster setting for playtests")


## Repeated presses (double click, touch plus emulated mouse) act once.
func _test_duplicate_input_in_consultations() -> void:
	var office: HistorianOffice = await t._new_office()
	var session := office.session
	await t.arrive_all(office)
	t._click(t._centre(office.door))
	t._click(t._centre(office.door))
	await t._frames(1)
	t._check(office.doorway_view.is_open() and office.doorway_view.mode == DoorwayView.Mode.DOORWAY and session.seated_case_id() == &""
		and session.is_at_door(EDITH), "a double press on the door answers it once, seating nobody")
	var invite_spot: Vector2 = t._centre(office.doorway_view.invite_button())
	t._touch(invite_spot, true)
	t._touch(invite_spot, false)
	t._click(invite_spot)
	await t._frames(1)
	t._check(office.visitor_view.is_open() and session.seated_case_id() == EDITH and session.visitors_at_door().is_empty()
		and not office.doorway_view.is_open() and not session.is_received(EDITH), "a touch and a click on Invite seat her once, receiving nothing")
	var take := office.visitor_view.primary_button()
	var spot: Vector2 = t._centre(take)
	t._touch(spot, true)
	t._touch(spot, false)
	t._click(spot)
	await t._frames(1)
	t._check(session.progress.received_cases == [EDITH] and session.known_contacts() == [EDITH_VISITOR] and office.visitor_view.mode == VisitorView.Mode.DEPARTING,
		"a touch and a click on Take on receive the inquiry once")
	office.visitor_view.close()
	office.turn_to(OfficeRoom.REAR)
	office.open_telephone()
	await t._frames(1)
	var call := office.telephone_view.request_button(EDITH)
	var call_spot: Vector2 = t._centre(call)
	t._click(call_spot)
	t._click(call_spot)
	t._check(session.expected_arrivals() == [EDITH] and office.telephone_view.confirmation_text().contains("Edith Carrow"),
		"a double press on the call queues one return")
	office.telephone_view.close()
	office.return_to_chair()
	await t.arrive_all(office)
	await t.answer_and_invite(office, EDITH)
	var present_spot: Vector2 = t._centre(office.visitor_view.primary_button())
	t._click(present_spot)
	t._click(present_spot)
	await t._frames(1)
	t._check(office.visitor_view.mode == VisitorView.Mode.DEPARTING and session.is_visitor_away(EDITH) and session.is_open(EDITH)
		and session.expected_arrivals().is_empty(), "a double press on Present presents once; she leaves; nothing else is queued")
	office.visitor_view.close()
	await t._free(office)


## Restarts at every visit stage, in an isolated slot: nothing repeats or is lost.
func _test_restarts_in_office() -> void:
	var path: String = t.save_slot("visit_stages")
	var office: HistorianOffice = await t._new_office(path)
	office.arrivals.advance(1.0)
	t._check(office.office_window.is_passer_visible(), "an arrival is under way when the game is closed")
	await t._free(office)
	office = await t._new_office(path)
	t._check(office.session.visit_stage(EDITH) == ProgressState.VISIT_ARRIVING and not office.office_window.is_passer_visible()
		and office.door.state == OfficeDoor.State.QUIET, "after a restart the arrival has not happened: it starts again at the desk")
	t._check(await t.arrive_all(office) == 1 and office.door.knock_count == 1, "she then arrives once")
	await t._free(office)

	office = await t._new_office(path)
	t._check(office.door.state == OfficeDoor.State.KNOCKING and office.door.knock_count == 0 and office.arrivals.advance(1000.0) == &"",
		"restarted with her at the door: the door shows it, without knocking again")
	office.open_visitor()
	await t._frames(1)
	await t._free(office)
	office = await t._new_office(path)
	t._check(office.doorway_view.is_open() and office.doorway_view.case_id() == EDITH and office.session.is_at_door(EDITH)
		and office.session.seated_case_id() == &"" and office.door.knock_count == 0 and office.visitor_chair.is_empty(),
		"restarted with the door answered: she is still at the door, in the doorway, not seated")
	t._click(t._centre(office.doorway_view.invite_button()))
	await t._frames(1)
	await t._free(office)
	office = await t._new_office(path)
	t._check(office.visitor_view.is_open() and office.visitor_view.mode == VisitorView.Mode.ARRIVAL and office.session.seated_case_id() == EDITH
		and office.seated_figure_id() == EDITH_VISITOR and not office.doorway_view.is_open() and not office.session.is_received(EDITH),
		"restarted during her first consultation: she is seated in the chair, with her question, not yet received")
	t._click(t._centre(office.visitor_view.primary_button()))
	await t._frames(1)
	await t._free(office)

	office = await t._new_office(path)
	t._check(office.session.is_visitor_away(EDITH) and office.session.progress.received_cases == [EDITH] and not office.visitor_view.is_open()
		and office.session.known_contacts() == [EDITH_VISITOR], "restarted after receipt: she is at home, received once, contact kept")
	office.turn_to(OfficeRoom.REAR)
	office.open_telephone()
	await t._frames(1)
	office.telephone_view.request_button(EDITH).pressed.emit()
	await t._free(office)

	office = await t._new_office(path)
	t._check(office.session.expected_arrivals() == [EDITH] and office.telephone_view.is_open()
		and office.telephone_view.request_button(EDITH) == null and office.facing() == OfficeRoom.REAR,
		"restarted after the call: she is expected, once, at the telephone on the rear wall")
	office.telephone_view.close()
	t._check(office.facing() == OfficeRoom.REAR and office.rear_wall.is_visible_in_tree(), "closing the telephone leaves the player at the rear wall")
	t._check(office.arrivals.advance(1000.0) == &"" and office.session.visit_stage(EDITH) == ProgressState.VISIT_ARRIVING,
		"away from the chair she does not arrive")
	office.return_to_chair()
	await t.arrive_all(office)
	await t.answer_and_invite(office, EDITH)
	t._click(t._centre(office.visitor_view.secondary_button()))
	await t._frames(1)
	await t._free(office)

	office = await t._new_office(path)
	t._check(office.notebook.is_open() and office.notebook.close_button().text == "Back to Edith Carrow" and office.session.seated_case_id() == EDITH,
		"restarted in the notebook during a return consultation: still there, and she is still seated")
	t._click(t._centre(office.notebook.close_button()))
	await t._frames(1)
	t._click(t._centre(office.visitor_view.primary_button()))
	await t._frames(1)
	await t._free(office)

	office = await t._new_office(path)
	t._check(office.session.is_visitor_away(EDITH) and office.session.is_open(EDITH) and office.session.can_request_return(EDITH)
		and not office.visitor_view.is_open(), "restarted after a wrong presentation: she is at home and can be called again")
	var session := office.session
	session.record_page_viewed(DAYBOOK, P_SPRING)
	session.collect_evidence(EDITH, P_SPRING)
	session.record_page_viewed(SURVEY, P_RETURN)
	session.collect_evidence(EDITH, P_RETURN)
	session.inspect_pin(MAP_ID, FORD)
	session.propose_location(EDITH, MAP_ID, FORD)
	await t.call_back(office, EDITH)
	t._click(t._centre(office.visitor_view.primary_button()))
	await t._frames(1)
	office.visitor_view.close()
	await t.take_out(office, CARROW_LETTER)
	office.open_board()
	office.put_away(HANDLING)
	await t._frames(1)
	await t._free(office)

	office = await t._new_office(path)
	session = office.session
	t._check(session.is_resolved(EDITH) and session.progress.resolved_cases == [EDITH] and session.progress.demonstrated_connections.size() == 2
		and session.progress.story_flags.size() == 1 and session.expected_arrivals().is_empty(), "restarted after resolution: resolved once, nobody expected")
	t._check(office.is_on_desk(CARROW_LETTER) and session.is_unread(CARROW_LETTER) and not office.is_on_desk(HANDLING)
		and session.stored_resources(SHELF).has(HANDLING), "the delivered letter and the returned book are where they were left")
	await t._free(office)


## Real Build 004 saves open in the office without a notice, and the first save keeps
## the old file as the backup.
func _test_build004_saves_in_office() -> void:
	var path: String = t.save_slot("build004")
	_write_text(path, FileAccess.get_file_as_string(BUILD004_TWO_OPEN))
	var v2_hash := FileAccess.get_md5(path)
	var office: HistorianOffice = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.session.progress.day == 3 and office.calendar.text == "Wednesday"
		and office.door.state == OfficeDoor.State.QUIET, "a Build 004 save opens on day 3 with both visitors at home, without a notice")
	t._check(office.reader.is_open() and t._reader_title(office) == "Survey Notebook: The Valley" and office.reader.close_button().text == "Back to desk",
		"the open book comes back, returning to the desk")
	t._check(FileAccess.get_md5(path) == v2_hash, "opening it writes nothing until there is something new to save")
	office.reader.close()
	await t._frames(1)
	t._check(office.autosaver.write_count == 1 and FileAccess.get_md5(office.save_store.backup_path) == v2_hash
		and office.save_store.load_slot().decoded.migrated_from == 0, "the first save writes version 3 and keeps the Build 004 file as the backup")
	t._check(office.is_on_desk(LETTER) and office.is_marked_new(LETTER) and office.is_at_board(),
		"the letter that was on the desk is still there, unread; closing the book leaves the player at the board")
	office.return_to_chair()
	office.turn_to(OfficeRoom.REAR)
	office.open_telephone()
	await t._frames(1)
	t._check(office.telephone_view.request_button(EDITH) != null and office.telephone_view.request_button(HENRY) != null,
		"both visitors can be telephoned")
	office.telephone_view.close()
	office.return_to_chair()
	await t._free(office)

	_write_text(path, FileAccess.get_file_as_string(BUILD004_RESOLVED))
	office = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.visitor_view.is_open() and office.visitor_view.mode == VisitorView.Mode.ARRIVAL
		and office.visitor_view.case_id() == HENRY, "a Build 004 save open at a new visitor seats him with his question")
	t._check(office.session.is_resolved(EDITH) and office.is_on_desk(CARROW_LETTER), "the resolved inquiry and its letter are kept")
	await t._free(office)

	_write_text(path, FileAccess.get_file_as_string(BUILD004_WAITING))
	office = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.visitor_view.is_open() and office.visitor_view.mode == VisitorView.Mode.OPEN
		and office.visitor_view.case_id() == EDITH, "a Build 004 save open at a waiting visitor seats her for a return consultation")
	office.visitor_view.close()
	t._check(office.session.is_visitor_away(EDITH) and office.session.is_open(EDITH), "seen out, she goes home with her inquiry open")
	await t._free(office)

	# Restored from a backup with a visitor seated: after the notice, she is shown.
	var seated_save := FileAccess.get_file_as_string(BUILD004_WAITING)
	_write_text(path, "{\"save_version\": 2, \"libr")
	_write_text(path.get_basename() + ".backup.json", seated_save)
	office = await t._new_office(path)
	t._check(office.save_notice_text().contains("restored from its backup") and not office.visitor_view.is_open(),
		"a damaged save falls back to a backup with a seated visitor, notice first")
	t._click(t._centre(office.save_notice_button(0)))
	await t._frames(1)
	t._check(office.visitor_view.is_open() and office.visitor_view.case_id() == EDITH and office.session.seated_case_id() == EDITH,
		"after Continue, the seated visitor is across the desk again")
	office.visitor_view.close()
	await t._free(office)


# --- Helpers ------------------------------------------------------------------------

func _ids(cases: Array[CaseData]) -> Array[StringName]:
	var ids: Array[StringName] = []
	for inquiry in cases:
		ids.append(inquiry.id)
	return ids


func _view_and_collect(session: GameSession, case_id: StringName, pages: Array) -> void:
	for page: StringName in pages:
		session.record_page_viewed(session.content.book_of_page(page), page)
		session.collect_evidence(case_id, page)


func _round_trip(session: GameSession) -> GameSession:
	if session == null:
		return null
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(SaveCodec.encode(session))), session.content)
	if not decoded.is_ok():
		t._check(false, "round trip decodes: %s" % "; ".join(decoded.errors))
		return null
	return GameSession.new(session.content, decoded.progress, decoded.workspace)


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
