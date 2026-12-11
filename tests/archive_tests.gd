class_name ArchiveTests
extends RefCounted
## Checks for the evolving archive (issue #11): explicit days, one-shot events,
## explicit case unlocks, two independent inquiries, the reachability check, save
## format version 2 and the Build 003 migration, and the real office scene driven by
## synthesized mouse and touch input at desktop and phone-landscape sizes. Run from
## tests/run_tests.gd, whose helpers (`t`) push input, count checks and provide
## isolated save slots under user://test_runs.

const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"
const HENRY_VISITOR := &"char_demo_henry_ashdown"
const EDITH_VISITOR := &"char_demo_edith_carrow"
const POST := &"event_demo_day_3_post"
const PARCEL := &"event_demo_day_5_parcel"
const TOKEN := &"artifact_demo_wooden_token"
const DAYBOOK := &"book_demo_market_daybook"
const SURVEY := &"book_demo_valley_survey_notebook"
const HANDLING := &"book_demo_handling_old_books"
const CARROW_LETTER := &"book_demo_carrow_letter"
const LETTER := &"book_demo_professor_letter"
const MAP_ID := &"map_demo_valley"
const P_SPRING := &"page_demo_daybook_spring_rains"
const P_FIRST_DAY := &"page_demo_survey_first_day"
const P_RETURN := &"page_demo_survey_return"
const P_FAIR := &"page_demo_daybook_autumn_fair"
const P_WEIGHTS := &"page_demo_daybook_new_weights"
const P_ODDMENTS := &"page_demo_professor_letter_oddments"
const P_DIG := &"page_demo_professor_letter_dig"
const FORD := &"loc_demo_north_ford"
const TOWER := &"loc_demo_watchtower"
const MARKET := &"loc_demo_market_town"
const HENRY_FLAG := "demo_helped_henry_ashdown"
const BUILD003_IN_PROGRESS := "res://tests/fixtures/save_build003_in_progress.json"
const BUILD003_RESOLVED := "res://tests/fixtures/save_build003_resolved.json"
const PHONE_LANDSCAPE := Vector2i(800, 360)

var t
var _library: LibraryLoader.Result


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(t.LIBRARY)
	_test_second_inquiry_content()
	_test_second_inquiry_reasoning()
	_test_event_and_case_validation()
	_test_reachability_check()
	_test_days_and_eligibility()
	_test_delivery_and_events()
	_test_chained_events_and_explicit_unlocks()
	_test_independent_inquiries()
	_test_solving_in_either_order()
	_test_current_save_version()
	_test_build003_migration()
	_test_store_with_new_state()
	await _test_calendar_in_office()
	await _test_two_visitors_in_office()
	await _test_switching_inquiries_in_office()
	await _test_letter_arrives_in_office()
	await _test_restart_with_two_inquiries()
	await _test_build003_save_in_office()
	await _test_recovery_and_reset_with_new_state()
	for size: Vector2i in [t.BASE_SIZE, PHONE_LANDSCAPE]:
		await _test_two_inquiry_loop_at_size(size)


# --- Content ------------------------------------------------------------------------

func _test_second_inquiry_content() -> void:
	t._check(_library.is_ok() and ProgressionCheck.run(_library).is_empty(),
		"the demo content, with two inquiries and the day 3 post, loads and passes the reachability check: %s" % "; ".join(_library.errors))
	var henry := _library.inquiry(HENRY)
	var visitor := _library.character(HENRY_VISITOR)
	var post := _library.event(POST)
	if henry == null or visitor == null or post == null:
		t._check(false, "the second inquiry, its visitor and the post event are in the library")
		return
	t._check(visitor.name == "Henry Ashdown" and visitor.initials() == "HA" and visitor.portrait().is_empty(),
		"the second visitor has a name, placeholder initials and no portrait art")
	t._check(henry.visitor_id == HENRY_VISITOR and henry.delivery_method == "visitor" and henry.availability != null
		and henry.availability.min_day == 2 and henry.availability.required_resolved_cases.is_empty()
		and henry.availability.required_flags.is_empty(), "the second inquiry becomes eligible on day 2, whatever happened to the first")
	t._check(henry.solutions.size() >= 1 and henry.hints.size() == 2 and not henry.waiting_dialogue.is_empty(),
		"the second inquiry has an authored solution, two hints and waiting dialogue")
	t._check(post.availability.min_day == 3 and post.availability.required_resolved_cases.is_empty()
		and post.availability.required_flags.is_empty() and post.effects.unlock_items == [LETTER],
		"the post arrives on day 3 and depends on no inquiry")
	t._check(not _library.book(LETTER).unlocked_by_default and _library.book(LETTER).is_correspondence()
		and _library.book(LETTER).type == "letter", "the professor's letter is correspondence that is not available at the start")
	var unlocked_by_case := false
	for inquiry in _library.cases:
		unlocked_by_case = unlocked_by_case or inquiry.effects.unlock_items.has(LETTER)
	t._check(not unlocked_by_case, "no inquiry has to be solved for the letter to arrive")
	var provenance_ok := true
	for path: String in ["res://content/cases/case_demo_honest_measure.json", "res://content/books/book_demo_professor_letter.json",
			"res://content/characters/char_demo_henry_ashdown.json", "res://content/events/event_demo_day_3_post.json"]:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		provenance_ok = provenance_ok and data is Dictionary and data.get("provenance", {}).get("editorial_status") == "synthetic_demo"
	t._check(provenance_ok, "the new visitor, inquiry, letter and event are marked as synthetic demonstration material")


## Guards the reasoning in docs/demo_inquiry_honest_measure.md: a page from the first
## archive, read in a new relationship, plus the later letter and the map.
func _test_second_inquiry_reasoning() -> void:
	var henry := _library.inquiry(HENRY)
	if henry == null:
		return
	var available := _default_available()
	available[LETTER] = true
	var tower := {"map_id": MAP_ID, "pin_id": TOWER}
	for solution in henry.solutions:
		var books := {}
		for page_id in solution.required_evidence:
			books[_library.book_of_page(page_id)] = true
		t._check(books.has(DAYBOOK) and books.has(LETTER) and books.size() == 2 and solution.map_id == MAP_ID,
			"each solution combines a page from the starting daybook with the later letter, and a map place")
	t._check(_library.book(DAYBOOK).unlocked_by_default and _library.book_of_page(P_FAIR) == DAYBOOK,
		"the reused page belongs to the first archive and is accessible from day 1")
	var evaluate := func(evidence: Array, location: Dictionary, resources: Dictionary = available) -> InquiryValidator.Verdict:
		return InquiryValidator.evaluate(henry, evidence, location, _library, resources)
	t._check((evaluate.call([P_FAIR, P_ODDMENTS], tower) as InquiryValidator.Verdict).is_resolved(),
		"the fair page, the letter's box of oddments and the watchtower resolve it")
	t._check((evaluate.call([P_ODDMENTS, P_WEIGHTS, P_FAIR, P_SPRING, P_DIG], tower) as InquiryValidator.Verdict).is_resolved(),
		"harmless extra accessible pages, in any order, are allowed")
	t._check((evaluate.call([P_FAIR], tower) as InquiryValidator.Verdict).outcome == InquiryValidator.Outcome.INCORRECT
		and (evaluate.call([P_ODDMENTS], tower) as InquiryValidator.Verdict).outcome == InquiryValidator.Outcome.INCORRECT
		and (evaluate.call([P_FAIR, P_WEIGHTS], tower) as InquiryValidator.Verdict).outcome == InquiryValidator.Outcome.INCORRECT,
		"neither the daybook alone nor the letter alone is enough")
	t._check((evaluate.call([P_FAIR, P_ODDMENTS], {"map_id": MAP_ID, "pin_id": MARKET}) as InquiryValidator.Verdict).outcome
		== InquiryValidator.Outcome.INCORRECT, "the market town, where the weight used to be kept, is not the answer")
	var everything: Array = []
	for book in _library.books:
		if book.drawer != &"" or book.id == &"book_demo_night_note" or String(book.id).begins_with("book_demo_notes_"):
			continue  # kept in a drawer, delivered at night, or discovered away
		for page in book.pages:
			everything.append(page.id)
	var all_available := available.duplicate()
	all_available[CARROW_LETTER] = true
	t._check(InquiryValidator.evaluate(henry, everything, {"map_id": MAP_ID, "pin_id": FORD}, _library, all_available).outcome
		== InquiryValidator.Outcome.INCORRECT, "every page with Edith's answer, the ford, is not accepted")
	t._check((evaluate.call([P_FAIR, P_ODDMENTS], tower, _default_available()) as InquiryValidator.Verdict).outcome
		== InquiryValidator.Outcome.REJECTED, "before the letter arrives its page is rejected, even beside the right evidence")
	# Only the daybook and the letter share the "quietly lost" phrase that links them;
	# nothing available at the start ties the weight to the tower.
	var echo: Array[StringName] = []
	var weight_and_tower: Array[StringName] = []
	for book in _library.books:
		for page in book.pages:
			if page.body.contains("quietly lost") and not echo.has(book.id):
				echo.append(book.id)
			if book.unlocked_by_default and page.body.contains("weight") and page.body.contains("tower"):
				weight_and_tower.append(book.id)
	t._check(echo == [DAYBOOK, LETTER], "only the daybook and the professor's letter share the phrase that connects them: %s" % [echo])
	t._check(weight_and_tower.is_empty(), "no starting book connects the weight to the tower")
	t._check(_library.page(P_FAIR).body.contains("light") and _library.page(P_ODDMENTS).body.contains("watchtower"),
		"the fair page says the office weight was light; the letter says where it went")
	var told := " ".join([henry.title, henry.task_summary, henry.opening_dialogue, henry.waiting_dialogue,
		" ".join(henry.hints), henry.failure_dialogue]).to_lower()
	var leaked: Array = ["tower", "light", "drawer", "professor", "letter", "weight", "oddments"].filter(
		func(word: String) -> bool: return told.contains(word))
	t._check(leaked.is_empty(), "nothing the player sees before resolving names the answer or its sources: %s" % [leaked])
	var notice := _library.event(POST).arrival_notice.to_lower()
	t._check(not notice.is_empty() and not notice.contains("ashdown") and not notice.contains("measure") and not notice.contains("weight"),
		"the arrival notice says what came, not why it matters")


func _test_event_and_case_validation() -> void:
	var bad := EventLoader.parse_dictionary({
		"schema_version": 1, "id": "Event One", "delay_days": 2, "repeat": true,
		"availability": {"min_day": 0, "weather": "rain"},
		"effects": {"unlock_items": ["case_x"], "unlock_cases": ["Case Y"], "set_flags": {"Bad": 1}, "play_sound": "knock"},
		"arrival_notice": 4,
	}, "event.json")
	t._check(not bad.is_ok() and bad.event == null, "an invalid event is rejected")
	for expected: String in [
		"id must be a lowercase snake_case string starting with \"event_\"", "delay_days is not supported",
		"repeat is not supported", "availability.min_day must be a positive integer", "availability.weather is not supported",
		"effects.unlock_items entry \"case_x\"", "unlock_cases entry must be", "flag name \"Bad\"",
		"effects.play_sound is not supported", "arrival_notice has the wrong type",
	]:
		t._check(t._any_contains(bad.errors, expected), "event diagnostic reported: %s" % expected)
	t._check(t._any_contains(bad.errors, "event.json: "), "event diagnostics name their source")
	var empty := EventLoader.parse_dictionary({"schema_version": 1, "id": "event_x", "effects": {}}, "event.json")
	t._check(t._any_contains(empty.errors, "availability is required") and t._any_contains(empty.errors, "effects is empty"),
		"an event needs a predicate and at least one effect")
	t._check(t._any_contains(EventLoader.load_file("res://content/events/nothing.json").errors, "Event file not found"),
		"a missing event file is diagnosed")
	var minimal := EventLoader.parse_dictionary({"schema_version": 1, "id": "event_x", "availability": {},
		"effects": {"set_flags": {"x": true}}}, "event.json")
	t._check(minimal.is_ok() and minimal.event.availability.holds_for(1, [], {}), "an event with an empty predicate is eligible at once")

	var explicit_only := CaseLoader.parse_dictionary(_case("case_x", null, [P_SPRING], FORD), "case.json")
	t._check(explicit_only.is_ok() and explicit_only.inquiry.availability == null,
		"a case without a predicate loads, eligible only through an explicit unlock: %s" % "; ".join(explicit_only.errors))
	var unlocking := CaseLoader.parse_dictionary(_case("case_x", {}, [P_SPRING], FORD, {"unlock_cases": ["case_y"]}), "case.json")
	t._check(unlocking.is_ok() and unlocking.inquiry.effects.unlock_cases == [&"case_y"], "a case can unlock another case on success")

	var references := LibraryLoader.Result.new()
	_fill_resources(references)
	var listed: Dictionary[StringName, bool] = {}
	var problems: PackedStringArray = []
	var effects := Effects.parse({"unlock_items": ["book_test_absent"], "unlock_cases": ["case_test_absent"]}, "effects", problems)
	LibraryLoader._check_effect_references(references, effects, "effects", listed, problems)
	t._check(t._any_contains(problems, "\"book_test_absent\" is not a book, map or artifact") and t._any_contains(problems, "\"case_test_absent\" is not a case"),
		"unknown items and cases named by effects are diagnosed")


## The reachability check (schema §9) simulates days, events and resolutions.
func _test_reachability_check() -> void:
	# A delivery that waits for the case that needs it.
	var circular := _fixture([_case("case_test_needs_post", {}, [&"page_demo_carrow_letter_thanks"], TOWER)],
		[_event("event_test_post", {"required_resolved_cases": ["case_test_needs_post"]}, {"unlock_items": [String(CARROW_LETTER)]})])
	var errors := ProgressionCheck.run(circular)
	t._check(t._any_contains(errors, "no solution of case_test_needs_post can be reached")
		and t._any_contains(errors, "book_demo_carrow_letter, which never becomes available (unlocked by event_test_post)"),
		"a required delivery that depends on solving its own inquiry is reported: %s" % "; ".join(errors))
	t._check(t._any_contains(errors, "event_test_post can never happen"), "the event that can never happen is reported")

	var self_unlock := _fixture([_case("case_test_self", {}, [&"page_demo_carrow_letter_thanks"], TOWER, {"unlock_items": [String(CARROW_LETTER)]})], [])
	t._check(t._any_contains(ProgressionCheck.run(self_unlock), "book_demo_carrow_letter, which only this case unlocks"),
		"a case whose evidence only it unlocks is reported")

	var flagged := _fixture([_case("case_test_flag", {"required_flags": {"never_set": true}}, [P_SPRING], FORD)], [])
	var flag_errors := ProgressionCheck.run(flagged)
	t._check(t._any_contains(flag_errors, "case_test_flag can never become eligible") and t._any_contains(flag_errors, "nothing sets flag never_set"),
		"a case waiting for a flag nothing sets is reported: %s" % "; ".join(flag_errors))
	var orphan := _fixture([_case("case_test_orphan", null, [P_SPRING], FORD)], [])
	t._check(t._any_contains(ProgressionCheck.run(orphan), "no explicit unlock_cases effect names it"),
		"a case with no predicate that nothing unlocks is reported")

	# A chain of events on later days makes the evidence available: no problem.
	var chained := _fixture([_case("case_test_chain", {"min_day": 2}, [&"page_demo_carrow_letter_thanks"], TOWER)], [
		_event("event_test_second", {"required_flags": {"first_done": true}}, {"unlock_items": [String(CARROW_LETTER)]}),
		_event("event_test_first", {"min_day": 3}, {"set_flags": {"first_done": true}}),
		_event("event_test_other", {"min_day": 1}, {"unlock_items": [String(LETTER)]}),
	])
	t._check(ProgressionCheck.run(chained).is_empty(), "evidence reached through chained events on later days is accepted: %s" % "; ".join(ProgressionCheck.run(chained)))

	# Two cases that wait for each other: broken alone, fine with an independent unlock.
	var deadlock := [_case("case_test_a", {"required_resolved_cases": ["case_test_b"]}, [P_SPRING], FORD),
		_case("case_test_b", {"required_resolved_cases": ["case_test_a"]}, [P_FIRST_DAY], FORD)]
	var stuck := ProgressionCheck.run(_fixture(deadlock, []))
	t._check(t._any_contains(stuck, "case_test_a can never become eligible") and t._any_contains(stuck, "case_test_b can never become eligible"),
		"two cases that only wait for each other are reported")
	var broken_cycle := ProgressionCheck.run(_fixture(deadlock, [_event("event_test_open_a", {"min_day": 2}, {"unlock_cases": ["case_test_a"]})]))
	t._check(not t._any_contains(broken_cycle, "case_test_"),
		"a cycle with an independent way in is not reported: %s" % "; ".join(broken_cycle))

	# One unreachable solution beside a reachable alternative is legitimate.
	var alternative := _case("case_test_alt", {}, [&"page_demo_carrow_letter_thanks"], TOWER)
	alternative["validation"]["solutions"].append({"required_evidence": [String(P_SPRING)], "location": {"map_id": String(MAP_ID), "pin_id": String(FORD)}})
	var alt_errors := ProgressionCheck.run(_fixture([alternative], []))
	t._check(not t._any_contains(alt_errors, "case_test_alt"), "an alternative accessible solution makes the case reachable")


# --- Session: days, events, eligibility -----------------------------------------------

func _test_days_and_eligibility() -> void:
	var session := GameSession.new(_library)
	var changes: Array[int] = [0]
	session.changed.connect(func() -> void: changes[0] += 1)
	t._check(session.progress.day == 1 and session.initial_events.is_empty() and session.initial_arrivals.size() == 1
		and session.initial_arrivals[0].id == EDITH, "a new game starts on day 1 with no events, expecting its first visitor")
	t._check(session.expected_arrivals() == [EDITH] and _door(session).is_empty() and not session.is_eligible(_library.inquiry(HENRY)),
		"on day 1 only Edith Carrow is expected; the second inquiry is not yet eligible")
	var day2 := session.advance_day(1)
	t._check(day2.ok and day2.day == 2 and session.progress.day == 2 and changes[0] == 1, "advancing is one logical change to day 2")
	t._check(day2.new_arrivals.size() == 1 and day2.new_arrivals[0].id == HENRY and day2.events.is_empty(),
		"day 2 brings the second visitor and no post")
	var repeat := session.advance_day(1)
	t._check(not repeat.ok and session.progress.day == 2 and changes[0] == 1, "a repeated advance from the same day changes nothing")
	t._check(not session.advance_day(5).ok and session.progress.day == 2, "an advance from a day that is not today is refused")
	t._check(session.is_eligible(_library.inquiry(HENRY)) and not session.is_received(HENRY) and session.is_awaiting_receipt(HENRY),
		"eligible is not received: the second visitor is expected")
	t._check(session.expected_arrivals() == [EDITH, HENRY] and _door(session).is_empty(),
		"both visitors are expected, in a stable order; nobody has knocked yet")
	t._check(t.take_on(session, HENRY) and session.is_open(HENRY) and not session.is_received(EDITH) and session.is_awaiting_receipt(EDITH),
		"the second inquiry can be taken on while the first is still declined")
	t._check(session.selected_case_id() == HENRY, "with nothing else open, the received inquiry is selected for research")
	for day in [2, 3, 4, 5]:
		session.advance_day(day)
	t._check(session.progress.day == 6 and session.is_awaiting_receipt(EDITH) and session.is_open(HENRY) and session.progress.resolved_cases.is_empty(),
		"days pass with an inquiry declined and another open: nothing expires, closes or is forced")
	t._check(t.take_on(session, EDITH) and session.selected_case_id() == HENRY and session.is_visitor_away(HENRY) and session.is_visitor_away(EDITH),
		"taking on another inquiry later keeps the current selection; both visitors are at home until telephoned")


func _test_delivery_and_events() -> void:
	var session := GameSession.new(_library)
	var unlocks: Array[int] = [0]
	session.availability_changed.connect(func() -> void: unlocks[0] += 1)
	t._check(not session.is_available(LETTER) and not session.record_page_viewed(LETTER, P_ODDMENTS),
		"before the post the letter cannot be read")
	session.advance_day(1)
	t._check(not session.is_available(LETTER) and not session.is_event_applied(POST), "on day 2 the post has not come")
	var day3 := session.advance_day(2)
	t._check(day3.events.size() == 1 and day3.events[0].id == POST and session.is_available(LETTER) and unlocks[0] == 1,
		"on day 3 the post delivers the letter, with no inquiry received or resolved")
	t._check(session.progress.applied_events == [POST] and session.progress.story_flags.get("demo_professor_letter_arrived") == true,
		"the event is recorded once with its flag")
	t._check(not session.record_page_viewed(LETTER, P_ODDMENTS) and session.in_drop_box(LETTER),
		"delivered, the letter is in the drop box by the door, not yet readable")
	t._check(session.take_from_drop_box(LETTER, false) and session.record_page_viewed(LETTER, P_ODDMENTS)
		and session.progress.encountered_evidence.has(P_ODDMENTS), "taken out of the drop box, the letter can be read")
	t._check(session.advance_day(3).events.is_empty(), "day 4 applies nothing again")
	var day5 := session.advance_day(4)
	t._check(day5.events.size() == 1 and day5.events[0].id == PARCEL and session.is_available(TOKEN) and unlocks[0] == 2,
		"day 5 brings only its own delivery (the parcel); the post is not repeated")
	t._check(session.advance_day(5).events.is_empty(), "day 6 applies nothing again")
	t._check(session.progress.applied_events == [POST, PARCEL] and unlocks[0] == 2, "later days never repeat a delivery or its effects")
	var restored := _round_trip(session)
	t._check(restored != null and restored.initial_events.is_empty() and restored.progress.applied_events == [POST, PARCEL]
		and restored.is_available(LETTER) and restored.is_available(TOKEN), "a restart after the deliveries neither repeats nor loses them")
	t.take_on(session, HENRY)
	session.record_page_viewed(DAYBOOK, P_FAIR)
	t._check(session.collect_evidence(HENRY, P_FAIR) and session.collect_evidence(HENRY, P_ODDMENTS),
		"the delivered page can be collected like any other")


func _test_chained_events_and_explicit_unlocks() -> void:
	var cases := [
		_case("case_test_unlocked", null, [P_SPRING], FORD, {"set_flags": {"unlocked_solved": true}}),
		_case("case_test_after", {"required_resolved_cases": ["case_test_unlocked"]}, [P_FIRST_DAY], FORD),
	]
	var events := [
		# Listed before the event it depends on: processing order still settles it.
		_event("event_test_second", {"required_flags": {"first_done": true}}, {"unlock_cases": ["case_test_unlocked"]}),
		_event("event_test_first", {"min_day": 2}, {"set_flags": {"first_done": true}}),
		_event("event_test_after_resolution", {"required_resolved_cases": ["case_test_unlocked"]}, {"unlock_items": [String(CARROW_LETTER)]}),
		_event("event_test_start", {}, {"set_flags": {"started": true}}),
	]
	var library := _fixture(cases, events)
	var session := GameSession.new(library)
	t._check(session.initial_events.size() == 1 and session.initial_events[0].id == &"event_test_start" and session.started_with_changes(),
		"an event eligible at the start is applied when the session starts")
	t._check(not session.is_eligible(library.inquiry(&"case_test_unlocked")), "a case with no predicate is not eligible on its own")
	var day2 := session.advance_day(1)
	t._check(day2.events.map(func(event: EventData) -> StringName: return event.id) == [&"event_test_first", &"event_test_second"],
		"chained events are applied in dependency order, whatever their manifest order")
	t._check(session.progress.explicitly_unlocked_cases == [&"case_test_unlocked"] and session.is_awaiting_receipt(&"case_test_unlocked")
		and not session.is_received(&"case_test_unlocked"), "an explicit unlock makes a case eligible, not received")
	var again := GameSession.new(library)
	again.advance_day(1)
	t._check(again.progress.applied_events == session.progress.applied_events, "the same progression applies the same events in the same order")
	var restored := _round_trip(session, library)
	t._check(restored != null and restored.progress.explicitly_unlocked_cases == [&"case_test_unlocked"] and restored.initial_events.is_empty()
		and restored.is_awaiting_receipt(&"case_test_unlocked"), "an explicit unlock survives a restart until the case is received")
	t.take_on(session, &"case_test_unlocked")
	session.record_page_viewed(DAYBOOK, P_SPRING)
	session.collect_evidence(&"case_test_unlocked", P_SPRING)
	session.inspect_pin(MAP_ID, FORD)
	session.propose_location(&"case_test_unlocked", MAP_ID, FORD)
	var result: GameSession.Submission = t.present(session, &"case_test_unlocked")
	t._check(result.is_resolved() and result.events.size() == 1 and result.events[0].id == &"event_test_after_resolution"
		and session.is_available(CARROW_LETTER), "resolving a case processes the events it makes eligible, in the same transition")
	t._check(session.is_awaiting_receipt(&"case_test_after"), "a case waiting for that resolution becomes eligible")
	var before := session.progress.applied_events.size()
	session.advance_day(2)
	t._check(session.progress.applied_events.size() == before, "nothing is applied twice afterwards")


# --- Session: two inquiries ------------------------------------------------------------

func _test_independent_inquiries() -> void:
	var session := _two_open_on_day_3()
	t._check(session.open_case_ids() == [EDITH, HENRY] and session.selected_case_id() == EDITH,
		"both inquiries are open; the first received stays selected")
	t._check(not session.select_case(&"case_test_none") and not session.select_case(&"") and session.selected_case_id() == EDITH,
		"only an open inquiry can be selected")
	for page: StringName in [P_SPRING, P_FAIR, P_ODDMENTS, P_FIRST_DAY]:
		session.record_page_viewed(_library.book_of_page(page), page)
	session.collect_evidence(session.selected_case_id(), P_SPRING)
	var changes: Array[int] = [0]
	session.changed.connect(func() -> void: changes[0] += 1)
	t._check(session.select_case(HENRY) and changes[0] == 1 and session.select_case(HENRY) and changes[0] == 1,
		"selecting another inquiry is one change; selecting it again is none")
	t._check(session.findings(EDITH).evidence == [P_SPRING] and session.findings(HENRY).evidence.is_empty(),
		"switching moves, copies and discards nothing")
	session.collect_evidence(session.selected_case_id(), P_FAIR)
	session.collect_evidence(session.selected_case_id(), P_SPRING)
	t._check(session.findings(HENRY).evidence == [P_FAIR, P_SPRING] and session.findings(EDITH).evidence == [P_SPRING],
		"the same page can be deliberately collected for both inquiries")
	session.release_evidence(HENRY, P_SPRING)
	t._check(session.is_collected(EDITH, P_SPRING) and not session.is_collected(HENRY, P_SPRING),
		"removing a page from one inquiry leaves the other's findings alone")
	session.inspect_pin(MAP_ID, FORD)
	session.propose_location(EDITH, MAP_ID, FORD)
	session.inspect_pin(MAP_ID, MARKET)
	session.propose_location(HENRY, MAP_ID, MARKET)
	t._check(session.findings(EDITH).pin_id == FORD and session.findings(HENRY).pin_id == MARKET, "each inquiry keeps its own place")
	session.reveal_next_hint(HENRY)
	t._check(session.revealed_hints(HENRY).size() == 1 and session.revealed_hints(EDITH).is_empty(), "hints are counted per inquiry")
	t._check(session.select_next_case() and session.selected_case_id() == EDITH and session.select_next_case() and session.selected_case_id() == HENRY,
		"switching cycles through the open inquiries")

	# Edith's correct findings submitted for Henry's inquiry are judged by Henry's case.
	var crossed := _two_open_on_day_3()
	_view_and_collect(crossed, HENRY, [P_SPRING, P_FIRST_DAY])
	crossed.inspect_pin(MAP_ID, FORD)
	crossed.propose_location(HENRY, MAP_ID, FORD)
	t._check(t.present(crossed, HENRY).outcome == GameSession.SubmitOutcome.INCORRECT and crossed.is_open(EDITH) and crossed.is_open(HENRY),
		"findings are validated by their own inquiry, never by another or by the selection")
	var wrong := _two_open_on_day_3()
	_view_and_collect(wrong, HENRY, [P_FAIR, P_ODDMENTS])
	wrong.inspect_pin(MAP_ID, MARKET)
	wrong.propose_location(HENRY, MAP_ID, MARKET)
	var reply: GameSession.Submission = t.present(wrong, HENRY)
	t._check(reply.outcome == GameSession.SubmitOutcome.INCORRECT and reply.dialogue == _library.inquiry(HENRY).failure_dialogue
		and wrong.findings(HENRY).evidence == [P_FAIR, P_ODDMENTS] and wrong.findings(HENRY).pin_id == MARKET,
		"a wrong answer keeps the second inquiry open with its findings")


func _test_solving_in_either_order() -> void:
	for order: Array in [[EDITH, HENRY], [HENRY, EDITH]]:
		var session := _two_open_on_day_3()
		_view_and_collect(session, EDITH, [P_SPRING, P_RETURN])
		_view_and_collect(session, HENRY, [P_FAIR, P_ODDMENTS, P_WEIGHTS])
		session.inspect_pin(MAP_ID, FORD)
		session.propose_location(EDITH, MAP_ID, FORD)
		session.inspect_pin(MAP_ID, TOWER)
		session.propose_location(HENRY, MAP_ID, TOWER)
		session.select_case(order[1])
		var first: GameSession.Submission = t.present(session, order[0])
		var label := "%s first" % ("Edith" if order[0] == EDITH else "Henry")
		t._check(first.is_resolved() and session.is_open(order[1]) and session.findings(order[1]).has_location(),
			"%s: resolving one inquiry leaves the other open with its findings" % label)
		t._check(session.selected_case_id() == order[1], "%s: the other inquiry stays (or becomes) selected" % label)
		t._check(session.is_available(CARROW_LETTER) == (order[0] == EDITH) and session.progress.story_flags.has(HENRY_FLAG) == (order[0] == HENRY),
			"%s: only the resolved inquiry's effects apply" % label)
		var restored := _round_trip(session)
		t._check(restored != null and restored.is_resolved(order[0]) and restored.is_open(order[1]) and restored.selected_case_id() == order[1],
			"%s: a restart after one resolution keeps the other open and selected" % label)
		var second: GameSession.Submission = t.present(session, order[1])
		t._check(second.is_resolved() and session.progress.resolved_cases == [order[0], order[1]] and session.selected_case_id() == &""
			and session.is_available(CARROW_LETTER) and session.progress.story_flags.get(HENRY_FLAG) == true,
			"%s: then the other resolves too, each with its own effects once" % label)
		t._check(session.progress.demonstrated_connections.size() == 4 and session.visitors_at_door().is_empty(),
			"%s: each resolution records its own connections and both visitors leave" % label)


# --- Saves ----------------------------------------------------------------------------

func _test_current_save_version() -> void:
	var session := _two_open_on_day_3()
	_view_and_collect(session, EDITH, [P_SPRING])
	_view_and_collect(session, HENRY, [P_FAIR, P_SPRING])
	session.select_case(HENRY)
	session.reveal_next_hint(HENRY)
	t._check(session.request_return(HENRY) == GameSession.ReturnRequest.REQUESTED and session.announce_arrival(HENRY) and session.seat_visitor(HENRY),
		"Henry is telephoned, arrives and is seated")
	session.set_open_view(WorkspaceState.VIEW_VISITOR, HENRY)
	var encoded := SaveCodec.encode(session)
	var progress: Dictionary = encoded["progress"]
	t._check(encoded["save_version"] == SaveCodec.SAVE_VERSION and progress["day"] == 3 and progress["applied_events"] == ["event_demo_day_3_post"]
		and progress["explicitly_unlocked_cases"] == [] and encoded["workspace"]["selected_case"] == String(HENRY),
		"a current save records the day, applied events, explicit unlocks and the selected inquiry")
	t._check(progress["visits"] == [{"case_id": String(HENRY), "stage": "seated"}]
		and progress["known_contacts"] == [String(_library.inquiry(EDITH).visitor_id), String(HENRY_VISITOR)],
		"it records who is visiting, at what stage, and whose contacts are known")
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(encoded)), _library)
	t._check(decoded.is_ok() and decoded.migrated_from == 0, "a current save decodes without migration: %s" % "; ".join(decoded.errors))
	if decoded.is_ok():
		var restored := GameSession.new(_library, decoded.progress, decoded.workspace)
		t._check(JSON.stringify(SaveCodec.encode(restored)) == JSON.stringify(encoded), "decoding and re-encoding gives the same save")
		t._check(restored.findings(EDITH).evidence == [P_SPRING] and restored.findings(HENRY).evidence == [P_FAIR, P_SPRING]
			and restored.revealed_hints(HENRY).size() == 1 and restored.workspace.open_view == WorkspaceState.VIEW_VISITOR
			and restored.seated_case_id() == HENRY and restored.is_visitor_away(EDITH),
			"per-inquiry findings, hints and the visitor in the chair survive")
	var cases := {
		"day 0": func(d: Dictionary) -> void: d["progress"]["day"] = 0,
		"no day": func(d: Dictionary) -> void: d["progress"].erase("day"),
		"no applied events": func(d: Dictionary) -> void: d["progress"].erase("applied_events"),
		"no selected case": func(d: Dictionary) -> void: d["workspace"].erase("selected_case"),
		"an unknown event": func(d: Dictionary) -> void: d["progress"]["applied_events"].append("event_test_unknown"),
		"the post on day 2": func(d: Dictionary) -> void: d["progress"]["day"] = 2,
		"the letter without the post": func(d: Dictionary) -> void: d["progress"]["applied_events"] = [],
		"an unexplained unlock": func(d: Dictionary) -> void: d["progress"]["explicitly_unlocked_cases"] = [String(HENRY)],
		"an unknown unlocked case": func(d: Dictionary) -> void: d["progress"]["explicitly_unlocked_cases"] = ["case_test_unknown"],
		"Henry received on day 1": func(d: Dictionary) -> void:
			d["progress"]["day"] = 1
			d["progress"]["applied_events"] = []
			d["progress"]["available_resources"].erase(String(LETTER))
			d["progress"]["story_flags"] = {},
		"a resolved selection": func(d: Dictionary) -> void: d["workspace"]["selected_case"] = "case_test_other",
		"a visitor who left": func(d: Dictionary) -> void:
			d["progress"]["resolved_cases"] = [String(EDITH)],
	}
	for label: String in cases:
		var mutated: Dictionary = JSON.parse_string(JSON.stringify(encoded))
		(cases[label] as Callable).call(mutated)
		var result := SaveCodec.decode(mutated, _library)
		t._check(result.status == SaveCodec.Status.INVALID and not result.errors.is_empty() and result.progress == null,
			"a save with %s is refused, never treated as a fresh game (%s)" % [label, "; ".join(result.errors)])


func _test_build003_migration() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(BUILD003_IN_PROGRESS))
	t._check(raw is Dictionary and raw["save_version"] == 1 and not raw["progress"].has("day") and not raw["workspace"].has("selected_case"),
		"the fixture is a real Build 003 save, written by the Build 003 encoder")
	if not raw is Dictionary:
		return
	var original := JSON.stringify(raw)
	var migrated := SaveCodec.migrate_v1(raw)
	t._check(JSON.stringify(raw) == original, "migration does not modify its input")
	t._check(JSON.stringify(SaveCodec.migrate_v1(raw)) == JSON.stringify(migrated), "migration is deterministic")
	t._check(migrated["save_version"] == 2 and migrated["progress"]["day"] == 1 and migrated["progress"]["applied_events"] == []
		and migrated["progress"]["explicitly_unlocked_cases"] == [] and migrated["workspace"]["selected_case"] == String(EDITH),
		"a Build 003 save becomes day 1, no events or unlocks, with its open inquiry selected")
	var unchanged := true
	for key: String in raw["progress"]:
		unchanged = unchanged and JSON.stringify(raw["progress"][key]) == JSON.stringify(migrated["progress"][key])
	for key: String in raw["workspace"]:
		unchanged = unchanged and JSON.stringify(raw["workspace"][key]) == JSON.stringify(migrated["workspace"][key])
	t._check(unchanged and migrated["library_id"] == raw["library_id"] and migrated["content_version"] == raw["content_version"],
		"every Build 003 field, ID, finding and desk position is kept as it was")
	var decoded := SaveCodec.decode(raw, _library)
	t._check(decoded.is_ok() and decoded.migrated_from == 1 and decoded.saved_content_version == "demo-1",
		"a Build 003 save loads with the new content: %s" % "; ".join(decoded.errors))
	if decoded.is_ok():
		var session := GameSession.new(_library, decoded.progress, decoded.workspace)
		t._check(session.progress.day == 1 and session.is_open(EDITH) and session.selected_case_id() == EDITH
			and session.findings(EDITH).evidence == [P_SPRING, P_RETURN] and session.findings(EDITH).pin_id == FORD
			and session.revealed_hints(EDITH).size() == 1 and session.workspace.pin_for(MAP_ID) == TOWER
			and session.workspace.desk.size() == 2 and session.workspace.open_view_id == DAYBOOK,
			"Day 1 progress, findings, hints, map selection, desk and open book all come through")
		t._check(not session.started_with_changes() and session.is_visitor_away(EDITH) and session.knows_contact(_library.inquiry(EDITH).visitor_id)
			and session.expected_arrivals().is_empty(), "nothing is applied or delivered by loading it; Edith is at home, her contact known")
		session.advance_day(1)
		t._check(session.expected_arrivals() == [HENRY] and session.is_visitor_away(EDITH), "the migrated game carries on into day 2 with the new visitor")
	var resolved := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(BUILD003_RESOLVED)), _library)
	t._check(resolved.is_ok() and resolved.progress.resolved_cases == [EDITH] and resolved.progress.available_resources.has(CARROW_LETTER)
		and resolved.workspace.selected_case_id == &"", "a resolved Build 003 game loads with its letter and no selection")
	var missing: Dictionary = JSON.parse_string(original)
	missing["progress"].erase("received_cases")
	var refused := SaveCodec.decode(missing, _library)
	t._check(refused.status == SaveCodec.Status.INVALID and t._any_contains(refused.errors, "progress.received_cases is missing"),
		"a Build 003 save missing a field is refused rather than read as a fresh game")
	var tampered: Dictionary = JSON.parse_string(original)
	tampered["progress"]["received_cases"].append(String(HENRY))
	t._check(SaveCodec.decode(tampered, _library).status == SaveCodec.Status.INVALID,
		"a Build 003 save cannot have received an inquiry that only exists from day 2")


func _test_store_with_new_state() -> void:
	var path: String = t.save_slot("archive_store")
	var store := SaveStore.new(path, SaveCodec.decode.bind(_library))
	_write_text(path, FileAccess.get_file_as_string(BUILD003_IN_PROGRESS))
	var v1_hash := FileAccess.get_md5(path)
	var loaded := store.load_slot()
	t._check(loaded.status == SaveStore.LoadStatus.LOADED and loaded.decoded.migrated_from == 1 and FileAccess.get_md5(path) == v1_hash,
		"a Build 003 save in the slot loads without being modified")
	var session := GameSession.new(_library, loaded.decoded.progress, loaded.decoded.workspace)
	session.advance_day(1)
	session.advance_day(2)
	t._check(store.write(SaveCodec.encode(session)) == OK and FileAccess.get_md5(store.backup_path) == v1_hash,
		"the first new save keeps the Build 003 file, unchanged, as the backup")
	var day3 := store.load_slot()
	t._check(day3.status == SaveStore.LoadStatus.LOADED and day3.decoded.migrated_from == 0 and day3.decoded.progress.day == 3
		and day3.decoded.progress.applied_events == [POST], "the primary is now a version 2 save on day 3")
	var good := FileAccess.get_md5(path)
	session.advance_day(3)
	for step: StringName in [&"temp", &"backup", &"replace"]:
		store.fail_step = step
		var error := store.write(SaveCodec.encode(session))
		store.fail_step = &""
		t._check(error != OK and FileAccess.get_md5(path) == good and store.load_slot().decoded.progress.day == 3,
			"a write failing at the %s step keeps day 3 on disk" % step)
	t._check(store.write(SaveCodec.encode(session)) == OK, "the next write succeeds")
	_write_text(path, "{\"save_version\": 2, \"progress\": ")
	var recovered := store.load_slot()
	t._check(recovered.status == SaveStore.LoadStatus.RECOVERED and recovered.decoded.progress.day == 3
		and recovered.decoded.progress.applied_events == [POST], "a truncated primary is recovered from a day 3 backup, delivery included")


# --- Office scene: the calendar -----------------------------------------------------------

func _test_calendar_in_office() -> void:
	var office: HistorianOffice = await t._new_office()
	var calendar := office.calendar
	var view := office.calendar_view
	t._check(calendar.text == "Monday" and t._inside(calendar.get_global_rect(), office.get_global_rect()), "the calendar on the wall shows the weekday, Monday (never a day number)")
	t._click(t._centre(calendar))
	await t._frames(2)
	t._check(view.is_open() and view.title() == "Monday" and view.text().contains("Close the office for the evening") and view.text().contains("Tuesday")
		and view.text().contains("Nothing is lost") and view.advance_button().text == "Close for the evening",
		"in daytime the calendar offers the evening first, and says what stopping means")
	t._click(t._centre(view.close_button()))
	t._check(not view.is_open() and office.session.progress.day == 1 and calendar.has_focus(), "\"Not yet\" changes nothing")

	# Modal isolation under the calendar.
	t._click(t._centre(calendar))
	await t._frames(2)
	var spot := office.session.workspace.desk_entry(HANDLING).position
	t._drag(t._centre(office.desk_surface), Vector2(100, 30))
	t._click(t._centre(office.door))
	t._click(t._centre(office.notebook_button))
	t._check(office.session.workspace.desk_entry(HANDLING).position == spot and not office.board.visible and not office.visitor_view.is_open()
		and not office.notebook.is_open() and view.is_open(), "pointer input over the calendar reaches nothing in the office")
	t._check(not office.open_visitor() and not office.open_notebook() and not office.open_map() and not office.open_calendar(),
		"nothing else opens while the calendar is open")

	# One press, then a duplicate press where the button was: the evening, only once.
	var spot_of_advance: Vector2 = t._centre(view.advance_button())
	t._click(spot_of_advance)
	await t._frames(1)
	t._click(spot_of_advance)
	await t._frames(1)
	t._check(office.session.progress.day == 1 and office.session.is_night() and view.is_open() and view.mode == CalendarView.Mode.RESULT
		and view.title() == "Monday evening" and not view.advance_button().visible, "one confirmation begins the evening, once, on the same day")
	view.close()
	t._click(t._centre(calendar))
	await t._frames(2)
	t._check(view.is_night_confirm() and view.advance_button().text == "Turn to Tuesday" and view.text().contains("the night does not end on its own"),
		"at night the calendar offers the next day, with no hurry")
	spot_of_advance = t._centre(view.advance_button())
	t._click(spot_of_advance)
	await t._frames(1)
	t._click(spot_of_advance)
	await t._frames(1)
	t._check(office.session.progress.day == 2 and calendar.text == "Tuesday" and view.is_open() and view.mode == CalendarView.Mode.RESULT,
		"one confirmation advances exactly one day, even with a second press on the same spot")
	t._check(view.text().contains("Someone will call at the office today") and not view.advance_button().visible
		and not view.text().contains("Henry") and not view.text().contains("Honest"), "the result says a visitor will come, without who or why")
	t._check(office.door.state == OfficeDoor.State.QUIET and office.session.expected_arrivals() == [EDITH, HENRY],
		"nobody knocks while the calendar is open; both visitors are expected")
	t._key(KEY_ESCAPE)
	t._check(not view.is_open() and not office.is_modal_open(), "Escape closes the calendar")

	# A touch tap advances exactly once too.
	var advances: Array[int] = [0]
	view.advance_requested.connect(func(_day: int) -> void: advances[0] += 1)
	for i in 2:  # the evening of day 2, then day 3
		t._touch(t._centre(calendar), true)
		t._touch(t._centre(calendar), false)
		await t._frames(2)
		t._touch(t._centre(view.advance_button()), true)
		t._touch(t._centre(view.advance_button()), false)
		await t._frames(1)
		if i == 0:
			view.close()
	t._check(advances[0] == 1 and office.session.progress.day == 3, "a touch tap confirms exactly once")
	t._check(view.text().contains("letter from the professor") and view.text().contains("drop box by the door") and not office.is_on_desk(LETTER)
		and office.session.in_drop_box(LETTER) and office.session.stored_resources(BookData.STORAGE_CORRESPONDENCE).is_empty(),
		"day 3 says the post came and where it is: in the drop box by the door, not yet in the tray or on the desk")
	view.close()
	office.open_board()
	office.open_book(HANDLING)
	t._click(t._centre(calendar))
	t._check(not view.is_open() and not office.open_calendar(), "the calendar does not react under a reader opened at the board")
	office.reader.close()
	await t._free(office)


# --- Office scene: two visitors ---------------------------------------------------------

func _test_two_visitors_in_office() -> void:
	var office: HistorianOffice = await t._new_office()
	var session := office.session
	await _advance(office)
	t._check(await t.arrive_all(office) == 2 and _door(session) == [EDITH, HENRY],
		"at the desk both expected visitors arrive, one at a time, first come first served")
	t._check(office.door.visitor_count == 2 and (office.door.get_node("%BadgeLabel") as Label).text.contains("2 visitors"), "the door shows two visitors")
	var view := office.visitor_view
	var doorway := office.doorway_view
	t._click(t._centre(office.door))
	await t._frames(2)
	t._check(doorway.is_open() and doorway.mode == DoorwayView.Mode.CHOOSER and doorway.choice_button(EDITH) != null
		and doorway.choice_button(HENRY) != null and session.seated_case_id() == &"" and not view.is_open(),
		"with two visitors the door asks whom to see; nobody is seated yet")
	t._check(doorway.choice_button(HENRY).text.contains("Henry Ashdown") and doorway.choice_button(HENRY).text.contains("has a question")
		and doorway.choice_portrait(HENRY).character_id() == HENRY_VISITOR and doorway.choice_portrait(EDITH).character_id() == EDITH_VISITOR,
		"each visitor is named, with their portrait and what they are there for")
	await _press_visible(doorway.choice_button(HENRY), true)
	await t._frames(1)
	t._check(doorway.mode == DoorwayView.Mode.DOORWAY and doorway.case_id() == HENRY and doorway.portrait().character_id() == HENRY_VISITOR
		and doorway.speech_text() == _library.inquiry(HENRY).doorway_dialogue and session.is_at_door(HENRY) and session.seated_case_id() == &"",
		"a touch tap opens the door to Henry Ashdown: his portrait and brief request, not yet seated")
	t._check(doorway.others_button() != null and doorway.invite_button() != null and doorway.defer_button() != null,
		"he can be invited in or asked to come another time, and someone else can be seen instead")
	await _press_visible(doorway.others_button())
	t._check(doorway.mode == DoorwayView.Mode.CHOOSER and _door(session) == [EDITH, HENRY], "\"Someone else\" returns to the choice; both wait")
	await _press_visible(doorway.choice_button(HENRY))
	await _press_visible(doorway.invite_button())
	await t._frames(2)
	t._check(view.is_open() and view.mode == VisitorView.Mode.ARRIVAL and view.case_id() == HENRY and session.seated_case_id() == HENRY
		and office.seated_figure_id() == HENRY_VISITOR and view.dialogue_text() == _library.inquiry(HENRY).opening_dialogue
		and not session.is_received(HENRY), "invited in, Henry sits across the desk and sets out his question; nothing is received")
	t._check(not office.answer_door_for(EDITH) and session.seated_case_id() == HENRY, "only one visitor sits across the desk at a time")
	t._click(t._centre(view.close_button()))
	await t._frames(1)
	t._check(view.mode == VisitorView.Mode.DEPARTING and not session.is_received(HENRY) and session.is_deferred_away(HENRY)
		and session.knows_contact(HENRY_VISITOR) and view.dialogue_text().contains(_library.character(HENRY_VISITOR).contact.via)
		and view.note_text().contains("telephone"), "\"Not now\": he leaves word of how to reach him and goes home, unreceived")
	t._click(t._centre(view.close_button()))
	t._check(not view.is_open() and office.visitor_chair.is_empty() and office.door.state == OfficeDoor.State.KNOCKING
		and _door(session) == [EDITH], "the chair is empty again; Edith still waits at the door")
	t._click(t._centre(office.door))
	await t._frames(2)
	t._check(doorway.mode == DoorwayView.Mode.DOORWAY and doorway.case_id() == EDITH, "with one visitor left, the door opens on her")
	await _press_visible(doorway.invite_button())
	await t._frames(2)
	t._click(t._centre(view.primary_button()))
	await t._frames(1)
	t._check(session.is_received(EDITH) and not session.is_received(HENRY) and view.mode == VisitorView.Mode.DEPARTING,
		"Edith's inquiry is received on its own, and she leaves")
	t._click(t._centre(view.close_button()))

	# Henry was never received, but left a way to reach him: a first consultation.
	await t.go_to(office, office.telephone)
	t._click(t._centre(office.telephone))
	await t._frames(1)
	var phone := office.telephone_view
	t._check(phone.request_button(HENRY) != null and phone.request_button(HENRY).text.contains("tell you about it")
		and phone.request_button(EDITH) != null and phone.request_button(EDITH).text.contains("come back about")
		and phone.displayed_text().contains("not yet taken on"), "the telephone tells a first consultation from a return visit")
	await t.click_visible(phone.request_button(HENRY))
	t._check(session.visit_stage(HENRY) == ProgressState.VISIT_ARRIVING and not session.is_received(HENRY)
		and session.request_visit(HENRY) == GameSession.ReturnRequest.ALREADY_EXPECTED, "the call makes an appointment, once; nothing is received")
	t._click(t._centre(phone.close_button()))
	await t._frames(1)
	await t.back_to_chair(office)
	await t.arrive_all(office)
	await t.answer_and_invite(office, HENRY)
	t._click(t._centre(view.primary_button()))
	await t._frames(1)
	t._check(session.is_received(HENRY) and session.selected_case_id() == EDITH and view.note_text().contains("still going to Kell's Crossing"),
		"taking on the second inquiry says research still goes to the first")
	view.close()
	t._check(office.door.state == OfficeDoor.State.QUIET and session.is_visitor_away(EDITH) and session.is_visitor_away(HENRY)
		and session.progress.deferred_cases.is_empty() and session.known_contacts() == [HENRY_VISITOR, EDITH_VISITOR],
		"both have gone home, leaving their contacts")

	office.open_notebook()
	await t._frames(1)
	var notebook := office.notebook
	var text := notebook.displayed_text()
	t._check(text.contains("Kell's Crossing (open)") and text.contains("An Honest Measure (open)") and text.contains("Research is going to: Kell's Crossing")
		and text.contains(ResearchNotebook.SELECTED_TEXT), "the notebook lists both open inquiries and says which one research goes to")
	var leaked := ["Watchtower", "Autumn Fair", "Box of Oddments", "professor", _library.inquiry(HENRY).hints[0], "light"].filter(
		func(fragment: String) -> bool: return text.contains(fragment))
	t._check(leaked.is_empty(), "the notebook reveals nothing of the second inquiry's answer: %s" % [leaked])
	t._check(notebook.select_button(HENRY) != null and notebook.select_button(EDITH) == null, "only the unselected inquiry offers to be selected")
	t._check(notebook.presence_text(HENRY).contains("gone home") and notebook.presence_text(EDITH).contains("gone home"),
		"the notebook says both visitors are at home")
	notebook.close()

	# The telephone: asking Henry back (twice: once is enough), then Edith.
	await t.go_to(office, office.telephone)
	t._click(t._centre(office.telephone))
	await t._frames(1)
	t._check(phone.is_open() and phone.request_button(EDITH) != null and phone.request_button(HENRY) != null,
		"the telephone lists both contacts, each with their open inquiry")
	await t.click_visible(phone.request_button(HENRY))
	t._check(phone.confirmation_text().contains("Henry Ashdown") and session.visit_stage(HENRY) == ProgressState.VISIT_ARRIVING
		and phone.request_button(HENRY) == null and phone.displayed_text().contains("expected"),
		"asking Henry back is confirmed, and he is expected")
	t._check(session.request_return(HENRY) == GameSession.ReturnRequest.ALREADY_EXPECTED and session.expected_arrivals() == [HENRY],
		"asking again changes nothing")
	await t.click_visible(phone.request_button(EDITH))
	t._click(t._centre(phone.close_button()))
	t._check(session.expected_arrivals() == [HENRY, EDITH], "both are expected, in the order asked")
	await t._frames(1)
	await t.back_to_chair(office)
	await t.arrive_all(office)
	t._click(t._centre(office.door))
	await t._frames(2)
	t._check(doorway.mode == DoorwayView.Mode.CHOOSER and doorway.choice_button(HENRY).text.contains("has come back about"),
		"returning visitors are offered by what they came back about")
	await _press_visible(doorway.choice_button(HENRY))
	t._check(doorway.speech_text().contains("An Honest Measure") and session.is_at_door(HENRY), "at the door, Henry says what he has come back about")
	await _press_visible(doorway.invite_button())
	await t._frames(1)
	t._check(view.is_open() and view.mode == VisitorView.Mode.OPEN and view.case_id() == HENRY and session.seated_case_id() == HENRY,
		"choosing Henry seats Henry, for his own inquiry, not whoever is first at the door")
	view.close()
	t._check(session.is_visitor_away(HENRY) and _door(session) == [EDITH], "\"Not yet\" sends him home; Edith still waits")
	await t._free(office)


func _test_switching_inquiries_in_office() -> void:
	var office: HistorianOffice = await t._new_office()
	await _two_received(office)
	var session := office.session
	await t.open_board(office)
	office.open_book(DAYBOOK)
	await t._frames(1)
	var reader := office.reader
	_turn_to(office, DAYBOOK, P_SPRING)
	t._check(reader.inquiry_text() == "Findings for: Kell's Crossing" and reader.switch_button().visible, "the reader names the inquiry a page would go to")
	t._click(t._centre(reader.get_node("%CollectButton")))
	t._check(session.is_collected(EDITH, P_SPRING) and not session.is_collected(HENRY, P_SPRING), "adding a page goes to the selected inquiry only")
	t._click(t._centre(reader.switch_button()))
	t._check(session.selected_case_id() == HENRY and reader.inquiry_text().begins_with("Findings for: An Honest Measure")
		and reader.inquiry_text().contains("also in Kell's Crossing") and not reader.is_collect_selected(),
		"switching in the reader shows the other inquiry's state for the same page, and where else it is")
	t._touch(t._centre(reader.get_node("%CollectButton")), true)
	t._touch(t._centre(reader.get_node("%CollectButton")), false)
	t._check(session.is_collected(HENRY, P_SPRING) and session.findings(EDITH).evidence == [P_SPRING],
		"the same page is deliberately added to the second inquiry by touch, leaving the first unchanged")
	_turn_to(office, DAYBOOK, P_FAIR)
	t._click(t._centre(reader.get_node("%CollectButton")))
	reader.close()
	t._check(session.findings(HENRY).evidence == [P_SPRING, P_FAIR], "pages go to the inquiry selected at the time")

	await t.back_to_chair(office)
	office.open_map()
	await t._frames(2)
	var map_view := office.map_view
	t._check(map_view.inquiry_text() == "For: An Honest Measure" and map_view.switch_button().visible, "the map names the inquiry too")
	t._click(t._centre(map_view.canvas().marker(MARKET)))
	t._click(t._centre(map_view.findings_button()))
	t._click(t._centre(map_view.switch_button()))
	t._check(session.selected_case_id() == EDITH and map_view.inquiry_text() == "For: Kell's Crossing" and map_view.chosen_pin() == &"",
		"switching on the map shows the other inquiry's place (none yet)")
	t._click(t._centre(map_view.canvas().marker(FORD)))
	t._click(t._centre(map_view.findings_button()))
	map_view.close()
	t._check(session.findings(HENRY).pin_id == MARKET and session.findings(EDITH).pin_id == FORD, "each inquiry keeps the place chosen for it")

	office.open_notebook()
	await t._frames(1)
	await _press_visible(office.notebook.select_button(HENRY))
	t._check(session.selected_case_id() == HENRY and office.notebook.displayed_text().contains("Research is going to: An Honest Measure"),
		"\"Work on this inquiry\" in the notebook selects it")
	await _press_visible(office.notebook.summary_for(HENRY).remove_button(P_SPRING))
	t._check(session.findings(HENRY).evidence == [P_FAIR] and session.findings(EDITH).evidence == [P_SPRING],
		"removing a page in one inquiry's notebook entry leaves the other's")
	await _press_visible(office.notebook.hint_button(HENRY))
	t._check(session.revealed_hints(HENRY).size() == 1 and session.revealed_hints(EDITH).is_empty(), "hints are asked for per inquiry")
	office.notebook.close()

	# Submitting at Edith's chair submits Edith's findings, whatever is selected.
	await _collect_selected(office, EDITH, SURVEY, P_RETURN)
	t._check(session.selected_case_id() == EDITH, "the reader's switch selected Edith's inquiry for that page")
	session.select_case(HENRY)
	await t.call_back(office, EDITH)
	t._check(office.visitor_view.case_id() == EDITH and office.visitor_view.mode == VisitorView.Mode.OPEN,
		"telephoned, Edith comes back while Henry's inquiry is selected")
	t._click(t._centre(office.visitor_view.primary_button()))
	await t._frames(1)
	t._check(session.is_resolved(EDITH) and session.is_open(HENRY) and session.findings(HENRY).evidence == [P_FAIR] and session.findings(HENRY).pin_id == MARKET,
		"submitting to Edith resolves her inquiry and leaves Henry's findings untouched")
	t._check(office.visitor_view.note_text().contains("left something for you") and office.visitor_view.note_text().contains("tray on the rear wall"),
		"her letter is mentioned, with where to find it")
	office.visitor_view.close()
	await t._free(office)


func _test_letter_arrives_in_office() -> void:
	var path: String = t.save_slot("letter")
	var office: HistorianOffice = await t._new_office(path)
	t._check(not office.session.is_available(LETTER) and office.session.stored_resources(BookData.STORAGE_CORRESPONDENCE).is_empty()
		and office.correspondence_tray.badge_text().is_empty(), "the professor's letter is not in the office on day 1; the tray is empty")
	await _advance(office, false)
	await _advance(office, false)
	t._check(office.session.in_drop_box(LETTER) and office.drop_box.badge_text() == "Post"
		and office.session.stored_resources(BookData.STORAGE_CORRESPONDENCE).is_empty() and office.correspondence_tray.badge_text().is_empty()
		and office.turn_around_button.badge_text().is_empty(), "on day 3 the post is in the drop box by the door; the tray, and the way to it, say nothing yet")
	await t.fetch_post(office)
	t._check(not office.is_on_desk(LETTER) and office.session.stored_resources(BookData.STORAGE_CORRESPONDENCE) == [LETTER]
		and office.correspondence_tray.badge_text().contains("1 unread") and office.drop_box.badge_text().is_empty(),
		"put in the tray from the drop box, the letter is there, unread, with no inquiry received")
	t._check(office.is_marked_new(LETTER) and office.session.is_unread(LETTER) and not office.is_marked_new(DAYBOOK),
		"the letter is unread; the starting books are not new")
	t._check(office.turn_around_button.badge_text() == "New" and office.turn_left_button.badge_text().is_empty()
		and office.turn_right_button.badge_text().is_empty(), "only the way to the rear wall says something new is there, not what")
	await t.go_to(office, office.correspondence_tray)
	t._click(t._centre(office.correspondence_tray))
	await t._frames(1)
	t._check(office.inbox_view.is_open() and office.inbox_view.letter_button(LETTER) != null
		and office.inbox_view.letter_button(LETTER).text.begins_with("Unread"), "the tray close-up lists it as unread")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	await t._free(office)
	var again: HistorianOffice = await t._new_office(path)
	t._check(not again.is_on_desk(LETTER) and again.session.is_unread(LETTER) and again.session.progress.applied_events == [POST]
		and again.correspondence_tray.badge_text().contains("1 unread"), "after a restart the unopened letter is still unread in the tray, delivered once")
	await t.take_out(again, LETTER)
	await t.open_board(again, LETTER)
	var letter := again.book_object_for(LETTER)
	t._check(letter.visible and letter.is_letter and again.is_marked_new(LETTER) and again.session.is_unread(LETTER),
		"taken to the desk it is still unread: unread is not where it lies")
	t._check(again.correspondence_tray.badge_text().is_empty(), "the tray's mark counts only what is in the tray")
	t._click(t._centre(letter))
	await t._frames(1)
	t._check(again.reader.is_open() and t._reader_title(again) == "A Letter from the Professor" and not again.reader.is_collect_shown(),
		"the letter can be read, with nothing to collect while no inquiry is open")
	again.reader.close()
	t._check(not again.is_marked_new(LETTER) and not letter.is_new() and again.correspondence_tray.badge_text().is_empty(),
		"once opened it is no longer unread, on the desk or at the tray")
	await t._free(again)


# --- Office scene: restarts -------------------------------------------------------------

func _test_restart_with_two_inquiries() -> void:
	var path: String = t.save_slot("two_inquiries")
	var first: HistorianOffice = await t._new_office(path)
	await _two_received(first)
	await _advance(first)
	await _collect_selected(first, EDITH, DAYBOOK, P_SPRING)
	await _collect_selected(first, HENRY, DAYBOOK, P_FAIR)
	await _collect_selected(first, HENRY, LETTER, P_ODDMENTS)
	first.session.select_case(HENRY)
	await _choose(first, TOWER)
	await t.call_back(first, HENRY)
	await t._frames(2)
	t._check(first.visitor_view.mode == VisitorView.Mode.OPEN and first.session.seated_case_id() == HENRY, "Henry is seated for his return visit")
	var before := SaveCodec.encode(first.session)
	await t._free(first)

	var second: HistorianOffice = await t._new_office(path)
	var session := second.session
	t._check(second.save_notice_text().is_empty() and session.progress.day == 3 and second.calendar.text == "Wednesday",
		"after a restart it is still day 3")
	t._check(session.is_open(EDITH) and session.is_open(HENRY) and session.selected_case_id() == HENRY
		and session.findings(EDITH).evidence == [P_SPRING] and session.findings(HENRY).evidence == [P_FAIR, P_ODDMENTS],
		"both inquiries come back open, with their own findings and the same selection")
	t._check(second.visitor_view.is_open() and second.visitor_view.case_id() == HENRY and second.visitor_view.mode == VisitorView.Mode.OPEN
		and session.seated_case_id() == HENRY and second.door.knock_count == 0, "the visitor who was in the chair is seated again, without knocking again")
	t._check(session.progress.applied_events == [POST] and session.initial_events.is_empty() and second.is_on_desk(LETTER),
		"the delivery is neither repeated nor lost, and the letter is where it was left")
	t._check(JSON.stringify(SaveCodec.encode(session)) == JSON.stringify(before), "the restored state is exactly what was saved")
	t._click(t._centre(second.visitor_view.primary_button()))
	await t._frames(1)
	t._check(session.is_resolved(HENRY) and session.is_open(EDITH) and session.selected_case_id() == EDITH,
		"the second inquiry resolves first; the first becomes the selected one")
	second.visitor_view.close()
	await t._free(second)

	var third: HistorianOffice = await t._new_office(path)
	t._check(third.session.is_resolved(HENRY) and third.session.is_open(EDITH) and third.session.findings(EDITH).evidence == [P_SPRING]
		and third.door.state == OfficeDoor.State.QUIET and third.session.is_visitor_away(EDITH) and third.session.expected_arrivals().is_empty(),
		"after a restart Henry has gone, and Edith is at home with her findings kept")
	var flags_before := third.session.progress.story_flags.duplicate()
	t._check(third.session.submit_findings(HENRY).outcome == GameSession.SubmitOutcome.NOT_OPEN and third.session.progress.story_flags == flags_before
		and third.session.request_return(HENRY) == GameSession.ReturnRequest.NOT_OPEN, "a restart never repeats a resolution, nor offers it again")
	await t._free(third)


func _test_build003_save_in_office() -> void:
	var path: String = t.save_slot("build003")
	_write_text(path, FileAccess.get_file_as_string(BUILD003_IN_PROGRESS))
	var v1_hash := FileAccess.get_md5(path)
	var office: HistorianOffice = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.session.progress.day == 1 and office.session.is_open(EDITH)
		and office.door.state == OfficeDoor.State.QUIET and office.session.is_visitor_away(EDITH)
		and office.session.knows_contact(_library.inquiry(EDITH).visitor_id),
		"a Build 003 save opens on day 1 with Edith's inquiry open, Edith at home and her contact known, without a notice")
	t._check(office.reader.is_open() and office.reader.current_page().id == office.session.workspace.page_for(DAYBOOK)
		and office.reader.inquiry_text() == "Findings for: Kell's Crossing", "the open book comes back, naming the inquiry")
	t._check(FileAccess.get_md5(path) == v1_hash, "opening it writes nothing until there is something new to save")
	office.reader.close()
	await t._frames(1)
	t._check(office.autosaver.write_count == 1 and FileAccess.get_md5(office.save_store.backup_path) == v1_hash
		and office.save_store.load_slot().decoded.migrated_from == 0,
		"the first save writes the current version and keeps the Build 003 file, unchanged, as the backup")
	await _advance(office)
	await t._frames(1)
	t._check(office.save_store.load_slot().decoded.progress.day == 2, "the migrated game saves its next day like any other")
	await t._free(office)


func _test_recovery_and_reset_with_new_state() -> void:
	var path: String = t.save_slot("archive_recovery")
	var store := SaveStore.new(path, SaveCodec.decode.bind(_library))
	var first: HistorianOffice = await t._new_office(path)
	await _advance(first)
	await _advance(first)
	await t._frames(1)
	await t._free(first)
	_write_text(path, "{\"save_version\": 2, \"libr")
	var recovered: HistorianOffice = await t._new_office(path)
	t._check(recovered.save_notice_text().contains("restored from its backup") and recovered.session.progress.day >= 2,
		"an unreadable day 3 save falls back to its backup, with a notice")
	t._click(t._centre(recovered.save_notice_button(0)))
	await t._free(recovered)

	_write_text(path, "garbage")
	_write_text(store.backup_path, "{}")
	var hashes := [FileAccess.get_md5(path), FileAccess.get_md5(store.backup_path)]
	var office: HistorianOffice = await t._new_office(path)
	office.save_store.fail_step = &"reset_backup"
	t._click(t._centre(office.save_notice_button(1)))
	await t._frames(1)
	t._click(t._centre(office.save_notice_button(0)))
	await _advance(office)
	await t._frames(1)
	t._check([FileAccess.get_md5(path), FileAccess.get_md5(store.backup_path)] == hashes and office.autosaver.write_count == 0
		and office.session.progress.day == 2, "after a failed Start over, advancing the day plays on but never writes")
	await t._free(office)


# --- Office scene: the whole two-inquiry loop at a window size ----------------------------

func _test_two_inquiry_loop_at_size(window_size: Vector2i) -> void:
	t.root.size = window_size
	var office: HistorianOffice = load(t.OFFICE_SCENE).instantiate()
	office.save_path = ""
	t.root.add_child(office)
	await t._frames(3)
	var screen := office.get_global_rect()
	t._check(t._inside(office.calendar.get_global_rect(), screen) and office.calendar.size.y >= 44.0 * office.get_global_transform().get_scale().y,
		"the calendar is on screen and large enough to tap at %s" % window_size)
	for i in 4:  # two days, each through its evening (Build 013)
		t._touch(t._to_window(t._centre(office.calendar)), true)
		t._touch(t._to_window(t._centre(office.calendar)), false)
		await t._frames(2)
		var advance := office.calendar_view.advance_button()
		t._check(t._inside(advance.get_global_rect(), screen) and t._inside(office.calendar_view.close_button().get_global_rect(), screen),
			"the calendar's buttons are on screen at %s" % window_size)
		t._click(t._to_window(t._centre(advance)))
		await t._frames(1)
		t._click(t._to_window(t._centre(office.calendar_view.close_button())))
	await t._frames(1)
	await t.fetch_post(office)
	t._check(office.session.progress.day == 3 and office.session.stored_resources(BookData.STORAGE_CORRESPONDENCE) == [LETTER],
		"two days pass by touch and click at %s, and the post is fetched from the drop box" % window_size)

	await t.arrive_all(office)
	for case_id: StringName in [HENRY, EDITH]:
		t._click(t._to_window(t._centre(office.door)))
		await t._frames(2)
		var doorway := office.doorway_view
		var chose := doorway.mode == DoorwayView.Mode.CHOOSER
		if chose:
			await _press_visible(doorway.choice_button(case_id), false, true)
			await t._frames(1)
		var invite := doorway.invite_button()
		t._check(doorway.case_id() == case_id and invite != null and t._inside(invite.get_global_rect(), screen)
			and t._inside(doorway.defer_button().get_global_rect(), screen) and t._inside(doorway.close_button().get_global_rect(), screen)
			and t._inside(doorway.portrait().get_global_rect(), screen)
			and (not chose or t._inside(doorway.others_button().get_global_rect(), screen)),
			"the doorway's portrait and choices are on screen at %s" % window_size)
		if invite == null:
			return
		t._click(t._to_window(t._centre(invite)))
		await t._frames(2)
		var take := office.visitor_view.primary_button()
		var chair := office.visitor_chair.get_global_rect()
		t._check(office.visitor_view.case_id() == case_id and t._inside(take.get_global_rect(), screen)
			and t._inside(office.visitor_view.close_button().get_global_rect(), screen) and t._inside(chair, screen)
			and not office.visitor_view.panel().get_global_rect().intersects(chair) and office.seated_figure_id() != &"",
			"seated, the visitor stays in view beside the consultation, whose buttons are on screen at %s" % window_size)
		t._click(t._to_window(t._centre(take)))
		await t._frames(1)
		t._click(t._to_window(t._centre(office.visitor_view.close_button())))
	t._check(office.session.open_case_ids() == [HENRY, EDITH] and office.session.selected_case_id() == HENRY,
		"both inquiries are taken on at %s" % window_size)

	for step: Array in [[DAYBOOK, P_FAIR], [LETTER, P_ODDMENTS]]:
		if not office.is_on_desk(step[0]):
			await t.take_out(office, step[0])
			await t._frames(1)
		await t.open_board(office, step[0])
		t._click(t._to_window(t._centre(office.book_object_for(step[0]))))
		await t._frames(2)
		t._check(office.reader.is_open(), "%s opens at %s" % [step[0], window_size])
		while office.reader.is_open() and office.reader.current_page().id != step[1]:
			t._click(t._to_window(t._centre(office.reader.get_node("%NextButton"))))
		var switch := office.reader.switch_button()
		t._check(t._inside(switch.get_global_rect(), screen) and t._inside((office.reader.get_node("%CollectButton") as Control).get_global_rect(), screen),
			"the reader's switch and collect controls are on screen at %s" % window_size)
		t._click(t._to_window(t._centre(office.reader.get_node("%CollectButton"))))
		t._click(t._to_window(t._centre(office.reader.get_node("%CloseButton"))))
	await t.back_to_chair(office)
	t._click(t._to_window(t._centre(office.wall_map)))
	await t._frames(3)
	t._click(t._to_window(t._centre(office.map_view.canvas().marker(TOWER))))
	await t._frames(1)
	var map_switch := office.map_view.switch_button()
	t._check(t._inside(map_switch.get_global_rect(), screen) and t._inside(office.map_view.findings_button().get_global_rect(), screen),
		"the map's switch and findings controls are on screen at %s" % window_size)
	t._click(t._to_window(t._centre(office.map_view.findings_button())))
	t._click(t._to_window(t._centre(office.map_view.get_node("%CloseButton"))))
	t._check(office.session.findings(HENRY).evidence == [P_FAIR, P_ODDMENTS] and office.session.findings(HENRY).pin_id == TOWER
		and office.session.findings(EDITH).evidence.is_empty(), "the second inquiry's findings are gathered with clicks at %s" % window_size)

	await t.call_back(office, HENRY)
	t._check(office.visitor_view.case_id() == HENRY and t._inside(office.visitor_view.primary_button().get_global_rect(), screen),
		"Henry is telephoned back with clicks at %s" % window_size)
	t._click(t._to_window(t._centre(office.visitor_view.primary_button())))
	await t._frames(1)
	t._check(office.session.is_resolved(HENRY) and office.session.is_open(EDITH) and office.visitor_view.mode == VisitorView.Mode.RESOLVED,
		"the second inquiry is resolved with clicks at %s, the first still open" % window_size)
	t._check(t._inside(office.visitor_view.close_button().get_global_rect(), screen), "the resolved view can be closed at %s" % window_size)
	t._click(t._to_window(t._centre(office.visitor_view.close_button())))
	t._check(not office.is_modal_open() and office.door.state == OfficeDoor.State.QUIET and office.session.is_visitor_away(EDITH),
		"Edith is at home, her inquiry open, at %s" % window_size)
	await t._free(office)


# --- Helpers ------------------------------------------------------------------------

func _door(session: GameSession) -> Array[StringName]:
	var ids: Array[StringName] = []
	for inquiry in session.visitors_at_door():
		ids.append(inquiry.id)
	return ids


func _default_available() -> Dictionary:
	var available := {}
	for resource_id in _library.default_resources():
		available[resource_id] = true
	return available


## Day 3, Edith then Henry received (Edith selected), letter delivered.
func _two_open_on_day_3() -> GameSession:
	var session := GameSession.new(_library)
	t.take_on(session, EDITH)
	session.advance_day(1)
	t.take_on(session, HENRY)
	session.advance_day(2)
	t.collect_post(session)
	return session


func _view_and_collect(session: GameSession, case_id: StringName, pages: Array) -> void:
	for page: StringName in pages:
		session.record_page_viewed(_library.book_of_page(page), page)
		session.collect_evidence(case_id, page)


func _round_trip(session: GameSession, library: LibraryLoader.Result = _library) -> GameSession:
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(SaveCodec.encode(session))), library)
	if not decoded.is_ok():
		t._check(false, "round trip decodes: %s" % "; ".join(decoded.errors))
		return null
	return GameSession.new(library, decoded.progress, decoded.workspace)


func _case(id: String, availability: Variant, pages: Array, pin: StringName, effects := {}) -> Dictionary:
	var evidence: Array = []
	for page: StringName in pages:
		evidence.append(String(page))
	var success := {"dialogue": "Solved."}
	success.merge(effects)
	var data := {
		"schema_version": 1, "id": id, "title": id, "visitor_id": "char_demo_edith_carrow", "delivery_method": "visitor",
		"task_summary": "Test.", "opening_dialogue": "Test.",
		"validation": {"type": "evidence_and_location", "solutions": [
			{"required_evidence": evidence, "location": {"map_id": String(MAP_ID), "pin_id": String(pin)}}]},
		"on_success": success, "on_failure": {"dialogue": "No."},
	}
	if availability != null:
		data["availability"] = availability
	return data


func _event(id: String, availability: Dictionary, effects: Dictionary) -> Dictionary:
	return {"schema_version": 1, "id": id, "availability": availability, "effects": effects}


func _fill_resources(library: LibraryLoader.Result) -> void:
	library.library_id = &"library_test_fixture"
	for book in _library.books:
		if book.id == &"book_demo_night_note":
			continue  # delivered only by the night event (Build 013), which fixtures leave out
		library.books.append(book)
		library._index_book(book)
	library.maps.append_array(_library.maps)
	library.characters.append_array(_library.characters)
	library.desk = _library.desk
	library.atlas = _library.atlas


## A library with the demo books, map and characters, and these cases and events.
func _fixture(cases: Array, events: Array) -> LibraryLoader.Result:
	var library := LibraryLoader.Result.new()
	_fill_resources(library)
	for data: Dictionary in cases:
		var loaded := CaseLoader.parse_dictionary(data, "fixture_%s.json" % data["id"])
		if loaded.is_ok():
			library.cases.append(loaded.inquiry)
		else:
			t._check(false, "fixture case loads: %s" % "; ".join(loaded.errors))
	for data: Dictionary in events:
		var loaded := EventLoader.parse_dictionary(data, "fixture_%s.json" % data["id"])
		if loaded.is_ok():
			library.events.append(loaded.event)
		else:
			t._check(false, "fixture event loads: %s" % "; ".join(loaded.errors))
	return library


## Ends the day through the calendar, then begins the next day; unless `fetch` is false,
## takes any post from the drop box to where it is kept (Build 014), as a player would.
func _advance(office: HistorianOffice, fetch := true) -> void:
	await t.advance_calendar(office)
	await t._frames(1)
	if fetch and office.session.has_post_waiting():
		await t.fetch_post(office)


## Day 2: Edith, then Henry, received through the door (Edith stays selected).
func _two_received(office: HistorianOffice) -> void:
	await _advance(office)
	await t.arrive_all(office)
	for case_id: StringName in [EDITH, HENRY]:
		await t.answer_and_invite(office, case_id)
		t._click(t._centre(office.visitor_view.primary_button()))
		await t._frames(1)
		office.visitor_view.close()


func _turn_to(office: HistorianOffice, book_id: StringName, page_id: StringName) -> void:
	if not office.reader.is_open():
		t._check(false, "%s is open to turn to %s" % [book_id, page_id])
		return
	var index := office.session.content.book(book_id).index_of_page(page_id)
	while office.reader.current_page_index() < index:
		t._click(t._centre(office.reader.get_node("%NextButton")))
	while office.reader.current_page_index() > index:
		t._click(t._centre(office.reader.get_node("%PreviousButton")))


## Selects the inquiry with the reader's switch, then adds the page.
func _collect_selected(office: HistorianOffice, case_id: StringName, book_id: StringName, page_id: StringName) -> void:
	if not office.is_on_desk(book_id):
		await t.take_out(office, book_id)
	await t.open_board(office)
	office.open_book(book_id)
	await t._frames(1)
	var guard := 0
	while office.session.selected_case_id() != case_id and guard < 4:
		t._click(t._centre(office.reader.switch_button()))
		guard += 1
	_turn_to(office, book_id, page_id)
	if not office.reader.is_collect_selected():
		t._click(t._centre(office.reader.get_node("%CollectButton")))
	office.reader.close()


## Proposes a place for the selected inquiry on the map.
func _choose(office: HistorianOffice, pin_id: StringName) -> void:
	await t.back_to_chair(office)
	office.open_map()
	await t._frames(2)
	t._click(t._centre(office.map_view.canvas().marker(pin_id)))
	if office.map_view.chosen_pin() != pin_id:
		t._click(t._centre(office.map_view.findings_button()))
	office.map_view.close()
	await t._frames(1)


## Scrolls a control inside a scrolling view into sight, then presses it.
func _press_visible(control: Control, touch := false, window := false) -> void:
	var scroll := control.get_parent()
	while scroll and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll:
		await t._frames(1)
		(scroll as ScrollContainer).ensure_control_visible(control)
	await t._frames(2)
	var at: Vector2 = t._centre(control)
	if window:
		at = t._to_window(at)
	if touch:
		t._touch(at, true)
		t._touch(at, false)
	else:
		t._click(at)


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
