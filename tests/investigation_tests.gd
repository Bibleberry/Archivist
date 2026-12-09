class_name InvestigationTests
extends RefCounted
## Checks for the first complete investigation (issue #8): visitor and inquiry
## content, the inquiry validator, session rules, save encoding and recovery, and
## the real office scene driven with synthesized mouse and touch input at desktop
## and phone-landscape sizes. Run from tests/run_tests.gd, whose helpers (`t`) push
## input, count checks and provide isolated save slots under user://test_runs.

const CASE_ID := &"case_demo_kells_crossing"
const VISITOR_ID := &"char_demo_edith_carrow"
const HANDLING := &"book_demo_handling_old_books"
const MAPS_BOOK := &"book_demo_reading_old_maps"
const SURVEY := &"book_demo_valley_survey_notebook"
const DAYBOOK := &"book_demo_market_daybook"
const LETTER := &"book_demo_carrow_letter"
const MAP_ID := &"map_demo_valley"
const P_SPRING := &"page_demo_daybook_spring_rains"
const P_FIRST_DAY := &"page_demo_survey_first_day"
const P_RETURN := &"page_demo_survey_return"
const P_LAKE := &"page_demo_survey_lake"
const P_NAMES := &"page_demo_maps_names"
const P_LETTER := &"page_demo_carrow_letter_thanks"
const FORD := &"loc_demo_north_ford"
const TOWER := &"loc_demo_watchtower"
const HARBOUR := &"loc_demo_lake_harbour"
const CONNECTION_KELLS := &"connection_demo_kells_crossing_is_north_ford"
const CONNECTION_RAIN := &"connection_demo_north_ford_closes_after_rain"
const CONNECTION_STONES := &"connection_demo_water_over_the_stones"
const FLAG := "demo_helped_edith_carrow"
const BROKEN_INQUIRY_LIBRARY := "res://tests/fixtures/library_inquiry_broken.json"
const PHONE_LANDSCAPE := Vector2i(800, 360)
const WIDE := Vector2i(2400, 1080)
const NO_LOCATION := {}

var t
var _library: LibraryLoader.Result
var _ford := {"map_id": MAP_ID, "pin_id": FORD}


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(t.LIBRARY)
	_test_inquiry_content()
	_test_demo_inquiry_reasoning()
	_test_case_and_character_validation()
	_test_library_cross_references()
	_test_validator()
	_test_session_rules()
	_test_save_codec()
	_test_save_store()
	_test_save_store_reset()
	await _test_door_and_receipt()
	await _test_collecting_evidence()
	await _test_map_answer_versus_inspection()
	await _test_submission_flow()
	await _test_modal_isolation()
	await _test_restart_unfinished_and_resolved()
	await _test_recovery_in_office()
	await _test_failed_autosave_in_office()
	await _test_failed_reset_in_office()
	for size: Vector2i in [t.BASE_SIZE, PHONE_LANDSCAPE, WIDE]:
		await _test_loop_at_size(size)


# --- Content ----------------------------------------------------------------------

func _test_inquiry_content() -> void:
	t._check(_library.is_ok(), "the demo library with its visitor and inquiry loads cleanly: %s" % "; ".join(_library.errors))
	t._check(_library.library_id == &"library_demo_office" and _library.content_version == "demo-7",
		"the library declares its ID and content version")
	var visitor := _library.character(VISITOR_ID)
	t._check(_library.characters.size() == 4 and visitor != null, "the library lists Edith Carrow among its four visitors")
	if visitor:
		t._check(visitor.name == "Edith Carrow" and visitor.role.contains("Schoolteacher") and visitor.initials() == "EC",
			"the visitor has a name, role and placeholder initials")
		t._check(visitor.portrait().is_empty(), "the visitor's portrait is placeholder art")
	var inquiry := _library.inquiry(CASE_ID)
	t._check(_library.cases.size() == 4 and inquiry != null, "the library lists Edith Carrow's inquiry among its four")
	if inquiry == null:
		return
	t._check(inquiry.visitor_id == VISITOR_ID and inquiry.delivery_method == "visitor" and inquiry.availability != null
		and inquiry.availability.min_day == 1, "the inquiry arrives through its visitor on day 1")
	t._check(inquiry.solutions.size() == 2 and inquiry.hints.size() == 2, "the inquiry has two authored solutions and two hints")
	t._check(inquiry.effects.unlock_items == [LETTER] and inquiry.effects.set_flags == {FLAG: true} and inquiry.effects.unlock_cases.is_empty(),
		"success unlocks the visitor's letter and sets one flag")
	t._check(not inquiry.success_dialogue.is_empty() and not inquiry.failure_dialogue.is_empty()
		and not inquiry.waiting_dialogue.is_empty(), "success, failure and waiting dialogue are authored")
	t._check(_library.book(DAYBOOK).unlocked_by_default and not _library.book(LETTER).unlocked_by_default,
		"the daybook is available from the start; the letter is not")
	t._check(not _library.default_resources().has(LETTER) and _library.default_resources().has(MAP_ID),
		"default resources are the unlocked_by_default books and map")
	t._check(_library.book_of_page(P_SPRING) == DAYBOOK and _library.book_of_page(&"page_none") == &"",
		"pages resolve to the book that holds them")
	t._check(_library.book(SURVEY).index_of_page(P_FIRST_DAY) == 1, "existing page IDs and order are kept")


## Guards the authored reasoning described in docs/demo_inquiry.md: the answer
## needs two independent books and the map, and is not copied from any one source.
func _test_demo_inquiry_reasoning() -> void:
	var inquiry := _library.inquiry(CASE_ID)
	if inquiry == null:
		return
	for i in inquiry.solutions.size():
		var solution := inquiry.solutions[i]
		var books := {}
		for page_id in solution.required_evidence:
			books[_library.book_of_page(page_id)] = true
		t._check(books.size() >= 2, "solution %d cites pages from at least two different books" % i)
		t._check(solution.map_id == MAP_ID and solution.pin_id == FORD, "solution %d answers with a map pin" % i)
	var player_text := " ".join([inquiry.title, inquiry.task_summary, inquiry.opening_dialogue,
		inquiry.waiting_dialogue, " ".join(inquiry.hints), inquiry.failure_dialogue]).to_lower()
	t._check(not player_text.contains("ford") and not player_text.contains("north"),
		"nothing the player sees before resolving names the answer")
	# Who used Kell's Crossing comes only from the daybook; how long the ford stays
	# flooded only from the survey notebook.
	t._check(_books_mentioning("Kell's") == [DAYBOOK], "only the daybook names Kell's Crossing among the starting books")
	t._check(_books_mentioning("impassable") == [SURVEY] and _books_mentioning("five days") == [SURVEY],
		"only the survey notebook says how long the ford stays closed")
	var everything := _all_default_pages()
	var available := _default_available()
	for book in _library.books:
		if book.unlocked_by_default:
			var pages: Array = book.pages.map(func(page: BookPage) -> StringName: return page.id)
			t._check(InquiryValidator.evaluate(inquiry, pages, _ford, _library, available).outcome == InquiryValidator.Outcome.INCORRECT,
				"every page of %s alone, with the right place, does not resolve the inquiry" % book.id)
	var all := InquiryValidator.evaluate(inquiry, everything, _ford, _library, available)
	t._check(all.is_resolved() and all.solution_index == 0, "every accessible page plus the right place resolves it")
	t._check(InquiryValidator.evaluate(inquiry, everything, {"map_id": MAP_ID, "pin_id": HARBOUR}, _library, available).outcome
		== InquiryValidator.Outcome.INCORRECT, "the family's guess, the lake harbour, is not accepted even with every page")


func _test_case_and_character_validation() -> void:
	var header := {
		"schema_version": 1, "id": "Case One", "visitor_id": "thomas", "delivery_method": "letter",
		"title": "", "task_summary": "T", "opening_dialogue": "O",
		"validation": {"type": "artifact_identification"},
		"on_success": {"dialogue": "S"}, "on_failure": {"dialogue": "F"}, "on_receive": {},
	}
	var first := CaseLoader.parse_dictionary(header, "case.json")
	t._check(not first.is_ok() and first.inquiry == null, "an invalid case is rejected")
	for expected: String in [
		"id must be a lowercase snake_case string starting with \"case_\"", "visitor_id must be",
		"delivery_method \"letter\" is not supported", "title must be",
		"validation.type \"artifact_identification\" is not supported", "on_receive is not supported",
	]:
		t._check(t._any_contains(first.errors, expected), "case diagnostic reported: %s" % expected)
	t._check(t._any_contains(first.errors, "case.json: "), "case diagnostics name their source")

	var second := CaseLoader.parse_dictionary({
		"schema_version": 1, "id": "case_x", "visitor_id": "char_x", "delivery_method": "visitor",
		"title": "X", "task_summary": "T", "opening_dialogue": "O",
		"availability": {"min_day": 0, "weather": "rain", "required_flags": {"Bad Flag": true}},
		"validation": {"type": "evidence_and_location", "solutions": [
			{"required_evidence": ["asv_Matthew_2_22", "page_a", "page_a", "Book Title"],
				"location": {"map_id": "map_x"}, "establish_connections": ["link_x"], "weight": 2},
			"nope",
		]},
		"hints": [{"tier": 1, "text": "a"}, {"tier": 1, "text": "b"}, {"tier": 0, "text": ""}],
		"on_success": {"dialogue": "", "unlock_items": ["case_x"], "unlock_cases": ["case_x", "Case Y"],
			"set_flags": {"ok_flag": [1]}, "award_xp": 10},
		"on_failure": {},
	}, "case.json")
	for expected: String in [
		"min_day must be a positive integer", "availability.weather is not supported", "flag name \"Bad Flag\"",
		"is not a canonical Scripture reference", "lists \"page_a\" twice", "entry \"Book Title\" must be a page ID",
		"location.pin_id must be", "starting with \"connection_\"", "weight is not supported",
		"solutions[1] must be an object", "tier 1 is duplicated", "tier must be a positive integer",
		"on_success.dialogue must be", "unlock_items entry \"case_x\"", "unlock_cases names the case itself",
		"unlock_cases entry must be a lowercase snake_case string starting with \"case_\"",
		"set_flags.ok_flag must be a boolean", "award_xp is not supported", "on_failure.dialogue must be",
	]:
		t._check(t._any_contains(second.errors, expected), "case diagnostic reported: %s" % expected)

	var minimal := CaseLoader.parse_dictionary({
		"schema_version": 1, "id": "case_x", "visitor_id": "char_x", "delivery_method": "visitor",
		"title": "X", "task_summary": "T", "opening_dialogue": "O", "availability": {},
		"validation": {"type": "evidence_and_location", "solutions": [
			{"required_evidence": ["page_a"], "location": {"map_id": "map_x", "pin_id": "loc_y"}}]},
		"hints": [{"tier": 2, "text": "second"}, {"tier": 1, "text": "first"}],
		"on_success": {"dialogue": "S", "unlock_cases": []}, "on_failure": {"dialogue": "F"},
	}, "case.json")
	t._check(minimal.is_ok(), "a minimal case with an explicitly empty predicate and empty unlock_cases loads: %s" % "; ".join(minimal.errors))
	if minimal.is_ok():
		t._check(minimal.inquiry.hints == PackedStringArray(["first", "second"]), "hints are ordered by tier")

	var character := CharacterLoader.parse_dictionary({"schema_version": 1, "id": "edith", "name": " ",
		"role": 4, "portraits": {"neutral": "res://assets/missing.png"}}, "char.json")
	for expected: String in ["starting with \"char_\"", "name must be", "role has the wrong type",
			"portraits.neutral must be an imported Texture2D"]:
		t._check(t._any_contains(character.errors, expected), "character diagnostic reported: %s" % expected)
	t._check(t._any_contains(CharacterLoader.load_file("res://content/characters/nobody.json").errors, "Character file not found"),
		"a missing character file is diagnosed")


func _test_library_cross_references() -> void:
	var broken := LibraryLoader.load_file(BROKEN_INQUIRY_LIBRARY)
	for expected: String in [
		"page \"page_demo_handling_welcome\" is already a page of book_demo_handling_old_books",
		"visitor_id \"char_test_nobody\" is not a character", "evidence page \"page_test_missing\" is not a page",
		"map \"map_demo_valley\" has no pin \"loc_test_nowhere\"", "\"book_test_absent\" is not a book, map or artifact",
		"\"case_test_unknown\" is not a case", "This case was not loaded",
		"no solution of case_test_unreachable can be reached",
		"book_test_orphan is not unlocked_by_default and nothing in this library unlocks it",
		"lists character \"char_test_wrong_file\"",
	]:
		t._check(t._any_contains(broken.errors, expected), "cross-reference diagnostic reported: %s" % expected)
	t._check(broken.book(&"book_test_duplicate_page") == null, "a book reusing another book's page ID is not loaded")
	t._check(broken.inquiry(&"case_test_bad_refs") == null, "a case with broken references is not loaded")
	t._check(broken.inquiry(CASE_ID) != null and broken.character(VISITOR_ID) != null,
		"valid cases and characters still load beside broken ones")
	var manifest := LibraryLoader.parse_dictionary({"schema_version": 1, "id": "library_x", "books": [], "maps": [],
		"content_version": 3, "cases": [{"id": "char_x", "path": "res://x.json"}], "characters": "nope"}, "manifest.json")
	for expected: String in ["content_version has the wrong type", "cases[0].id must be a lowercase snake_case string starting with \"case_\"",
			"characters must be an array"]:
		t._check(t._any_contains(manifest.errors, expected), "manifest diagnostic reported: %s" % expected)


# --- Inquiry validator ----------------------------------------------------------------

func _test_validator() -> void:
	var inquiry := _library.inquiry(CASE_ID)
	if inquiry == null:
		return
	var available := _default_available()
	var solution_a: Array = [P_SPRING, P_FIRST_DAY]
	var solution_b: Array = [P_SPRING, P_RETURN]
	var a := _evaluate(solution_a, _ford)
	t._check(a.is_resolved() and a.solution_index == 0, "the first authored solution resolves")
	var b := _evaluate(solution_b, _ford)
	t._check(b.is_resolved() and b.solution_index == 1, "the alternative authored solution resolves")
	t._check(_evaluate([P_FIRST_DAY, P_SPRING], _ford).solution_index == 0
		and _evaluate([P_RETURN, P_SPRING], _ford).solution_index == 1, "evidence order does not matter")
	var extra := _evaluate([P_NAMES, P_SPRING, P_LAKE, P_FIRST_DAY, &"page_demo_handling_margins"], _ford)
	t._check(extra.is_resolved() and extra.solution_index == 0, "harmless extra accessible evidence is allowed")
	t._check(_evaluate([P_RETURN, P_SPRING, P_FIRST_DAY], _ford).solution_index == 0,
		"evidence satisfying both solutions matches the first in authored order")
	t._check(_evaluate([P_SPRING], _ford).outcome == InquiryValidator.Outcome.INCORRECT, "missing evidence is incorrect")
	t._check(_evaluate([P_FIRST_DAY, P_RETURN], _ford).outcome == InquiryValidator.Outcome.INCORRECT,
		"a single book's evidence is incorrect")
	t._check(_evaluate(solution_a, {"map_id": MAP_ID, "pin_id": TOWER}).outcome == InquiryValidator.Outcome.INCORRECT,
		"the right evidence with the wrong place is incorrect")
	t._check(_evaluate(solution_a, NO_LOCATION).outcome == InquiryValidator.Outcome.INCORRECT, "the right evidence without a place is incorrect")
	t._check(_evaluate([], NO_LOCATION).outcome == InquiryValidator.Outcome.INCORRECT, "empty findings are incorrect")

	var unknown := _evaluate(solution_a + [&"page_test_unknown"], _ford)
	t._check(unknown.outcome == InquiryValidator.Outcome.REJECTED and t._any_contains(unknown.problems, "not a page in this archive"),
		"an unknown page is rejected even beside the correct evidence")
	var malformed := _evaluate(solution_a + [42, "Book Title", ""], _ford)
	t._check(malformed.outcome == InquiryValidator.Outcome.REJECTED and malformed.problems.size() == 3,
		"malformed references are rejected, each diagnosed")
	var scripture := _evaluate(solution_a + ["asv_matthew_2_22"], _ford)
	t._check(scripture.is_resolved(), "an extra, valid Scripture passage beside the right evidence is allowed")
	var reversed := _evaluate(solution_a + ["asv_matthew_2_23-22"], _ford)
	t._check(reversed.outcome == InquiryValidator.Outcome.REJECTED and t._any_contains(reversed.problems, "reversed range"),
		"a reversed Scripture range is rejected even beside the correct evidence")
	var facts := ProgressState.new()
	for page_id: StringName in solution_a:
		facts.encountered_evidence[page_id] = true
	var unread := InquiryValidator.evaluate(inquiry, solution_a + [&"asv_matthew_2_22"], _ford, _library, available, facts)
	t._check(unread.outcome == InquiryValidator.Outcome.REJECTED and t._any_contains(unread.problems, "never read"),
		"a passage from a chapter never opened is rejected when the player's record is given")
	var locked := _evaluate(solution_a + [P_LETTER], _ford)
	t._check(locked.outcome == InquiryValidator.Outcome.REJECTED and t._any_contains(locked.problems, "not accessible"),
		"a page in an inaccessible book is rejected even beside the correct evidence")
	var with_letter := available.duplicate()
	with_letter[LETTER] = true
	t._check(InquiryValidator.evaluate(inquiry, solution_a + [P_LETTER], _ford, _library, with_letter).is_resolved(),
		"the same page is harmless extra evidence once its book is available")
	for bad_location: Dictionary in [{"map_id": MAP_ID, "pin_id": &"loc_test_nowhere"}, {"map_id": &"map_test_other", "pin_id": FORD},
			{"map_id": MAP_ID}, {"map_id": 7, "pin_id": FORD}, {"map_id": MAP_ID, "pin_id": FORD, "extra": 1}]:
		t._check(_evaluate(solution_a, bad_location).outcome == InquiryValidator.Outcome.REJECTED,
			"location %s is rejected" % bad_location)
	var without_map := available.duplicate()
	without_map.erase(MAP_ID)
	t._check(InquiryValidator.evaluate(inquiry, solution_a, _ford, _library, without_map).outcome == InquiryValidator.Outcome.REJECTED,
		"a place on an inaccessible map is rejected")
	var evidence: Array = solution_b.duplicate()
	var again := _evaluate(evidence, _ford)
	t._check(again.solution_index == b.solution_index and evidence == solution_b, "evaluation is deterministic and changes nothing")


# --- Session rules ------------------------------------------------------------------

func _test_session_rules() -> void:
	var session := GameSession.new(_library)
	var changes: Array[int] = [0]
	var unlocks: Array[int] = [0]
	session.changed.connect(func() -> void: changes[0] += 1)
	session.availability_changed.connect(func() -> void: unlocks[0] += 1)

	t._check(session.is_available(DAYBOOK) and session.is_available(MAP_ID) and not session.is_available(LETTER),
		"a new session has the default resources and not the letter")
	t._check(session.expected_arrivals() == [CASE_ID] and session.visitor_case() == null and session.is_awaiting_receipt(CASE_ID)
		and session.active_case_id() == &"", "the visitor is expected, with an unreceived inquiry")
	t._check(session.record_page_viewed(DAYBOOK, P_SPRING) and session.progress.encountered_evidence.has(P_SPRING)
		and session.progress.encountered_resources.has(DAYBOOK), "viewing a page records the book and page as encountered")
	t._check(not session.collect_evidence(CASE_ID, P_SPRING), "nothing can be collected before the inquiry is received")
	var encountered := session.progress.encountered_evidence.size()
	t._check(not session.receive_case(CASE_ID) and not session.seat_visitor(CASE_ID), "nobody is received or seated before they arrive")
	t._check(session.announce_arrival(CASE_ID) and session.seat_visitor(CASE_ID) and session.receive_case(CASE_ID)
		and session.is_open(CASE_ID) and session.active_case_id() == CASE_ID, "the visitor arrives, is seated, and the inquiry is received")
	t._check(session.progress.encountered_evidence.size() == encountered, "receiving an inquiry records no encounters")
	t._check(not session.receive_case(CASE_ID) and session.progress.received_cases.size() == 1, "an inquiry is received only once")
	t._check(session.visitor_case() == null and session.is_visitor_away(CASE_ID) and not session.is_awaiting_receipt(CASE_ID)
		and session.knows_contact(VISITOR_ID), "after receipt the visitor goes home, leaving a contact")

	var before := changes[0]
	t._check(not session.collect_evidence(CASE_ID, P_RETURN), "a page that was never viewed cannot be collected")
	t._check(not session.record_page_viewed(LETTER, P_LETTER) and not session.collect_evidence(CASE_ID, P_LETTER),
		"a page of an unavailable book can be neither viewed nor collected")
	t._check(not session.record_page_viewed(DAYBOOK, P_RETURN), "a page is only viewed in its own book")
	t._check(changes[0] == before, "refused actions change nothing")
	t._check(session.collect_evidence(CASE_ID, P_SPRING) and session.is_collected(CASE_ID, P_SPRING) and changes[0] == before + 1,
		"a viewed page is collected, once")
	t._check(not session.collect_evidence(CASE_ID, P_SPRING) and session.findings(CASE_ID).evidence == [P_SPRING],
		"collecting the same page twice keeps one entry")
	t._check(session.release_evidence(CASE_ID, P_SPRING) and not session.is_collected(CASE_ID, P_SPRING), "a collected page can be removed")
	t._check(not session.release_evidence(CASE_ID, P_SPRING), "removing an absent page is refused")
	session.findings(CASE_ID).evidence.append(P_LAKE)
	t._check(session.findings(CASE_ID).evidence.is_empty(), "findings are returned as copies")

	t._check(not session.propose_location(CASE_ID, MAP_ID, FORD), "a place that was never inspected cannot be proposed")
	t._check(session.inspect_pin(MAP_ID, FORD) and session.workspace.last_location() == _ford and not session.findings(CASE_ID).has_location(),
		"inspecting a pin does not put it in the findings")
	t._check(session.propose_location(CASE_ID, MAP_ID, FORD) and session.findings(CASE_ID).location() == _ford,
		"an inspected place can be proposed")
	session.inspect_pin(MAP_ID, TOWER)
	t._check(session.workspace.last_location()["pin_id"] == TOWER and session.findings(CASE_ID).pin_id == FORD,
		"inspecting another pin leaves the proposed place unchanged")
	t._check(not session.propose_location(CASE_ID, MAP_ID, HARBOUR) and not session.propose_location(CASE_ID, MAP_ID, &"loc_test_nowhere")
		and not session.propose_location(CASE_ID, &"map_test_other", FORD), "unknown or uninspected places are refused")
	session.inspect_pin(MAP_ID, HARBOUR)
	t._check(session.propose_location(CASE_ID, MAP_ID, HARBOUR) and session.findings(CASE_ID).pin_id == HARBOUR,
		"proposing another place replaces the first")
	t._check(session.clear_location(CASE_ID) and not session.findings(CASE_ID).has_location() and not session.clear_location(CASE_ID),
		"the proposed place can be cleared")

	t._check(session.revealed_hints(CASE_ID).is_empty() and session.has_more_hints(CASE_ID), "no hint is shown until asked for")
	var first_hint := session.reveal_next_hint(CASE_ID)
	t._check(first_hint == _library.inquiry(CASE_ID).hints[0] and session.revealed_hints(CASE_ID).size() == 1, "hints come one at a time, in tier order")
	session.reveal_next_hint(CASE_ID)
	t._check(session.reveal_next_hint(CASE_ID).is_empty() and not session.has_more_hints(CASE_ID) and session.revealed_hints(CASE_ID).size() == 2,
		"hints run out after the last authored tier")

	# Wrong: the lake theory, with the market page and the lake shore.
	session.record_page_viewed(SURVEY, P_LAKE)
	session.collect_evidence(CASE_ID, P_SPRING)
	session.collect_evidence(CASE_ID, P_LAKE)
	session.propose_location(CASE_ID, MAP_ID, HARBOUR)
	t._check(session.submit_findings(CASE_ID).outcome == GameSession.SubmitOutcome.NOT_SEATED and session.is_open(CASE_ID),
		"findings are presented only to the seated visitor")
	var wrong: GameSession.Submission = t.present(session, CASE_ID)
	t._check(wrong.outcome == GameSession.SubmitOutcome.INCORRECT and wrong.dialogue == _library.inquiry(CASE_ID).failure_dialogue,
		"an incorrect submission gives the authored failure dialogue")
	t._check(session.is_open(CASE_ID) and session.findings(CASE_ID).evidence == [P_SPRING, P_LAKE] and session.findings(CASE_ID).pin_id == HARBOUR,
		"an incorrect submission leaves the inquiry open and the findings intact")
	t._check(session.progress.demonstrated_connections.is_empty() and session.progress.story_flags.is_empty() and not session.is_available(LETTER),
		"an incorrect submission applies no effects")
	session.workspace.findings_for(CASE_ID).evidence.append(P_LETTER)
	var rejected: GameSession.Submission = t.present(session, CASE_ID)
	t._check(rejected.outcome == GameSession.SubmitOutcome.REJECTED and session.is_open(CASE_ID) and not session.is_available(LETTER),
		"findings naming inaccessible material are rejected without effects")
	session.workspace.findings_for(CASE_ID).evidence.erase(P_LETTER)

	# Right: the alternative solution, keeping the lake page as harmless extra.
	session.record_page_viewed(SURVEY, P_RETURN)
	session.collect_evidence(CASE_ID, P_RETURN)
	session.inspect_pin(MAP_ID, FORD)
	session.propose_location(CASE_ID, MAP_ID, FORD)
	var right: GameSession.Submission = t.present(session, CASE_ID)
	t._check(right.is_resolved() and right.verdict.solution_index == 1 and right.dialogue == _library.inquiry(CASE_ID).success_dialogue,
		"a valid submission resolves the inquiry with the success dialogue")
	t._check(session.is_resolved(CASE_ID) and not session.is_open(CASE_ID) and session.active_case_id() == &"", "the inquiry is resolved")
	t._check(session.progress.demonstrated_connections == [CONNECTION_KELLS, CONNECTION_STONES],
		"only the selected solution's connections are recorded")
	t._check(session.is_available(LETTER) and unlocks[0] == 1 and session.progress.story_flags == {FLAG: true}, "success effects apply once")
	var after := changes[0]
	var repeat: GameSession.Submission = t.present(session, CASE_ID)
	t._check(repeat.outcome == GameSession.SubmitOutcome.NOT_OPEN and changes[0] == after and unlocks[0] == 1
		and session.progress.resolved_cases.size() == 1 and session.progress.demonstrated_connections.size() == 2,
		"submitting again changes nothing and applies nothing twice")
	t._check(not session.collect_evidence(CASE_ID, P_FIRST_DAY) and not session.release_evidence(CASE_ID, P_LAKE)
		and not session.clear_location(CASE_ID) and session.reveal_next_hint(CASE_ID).is_empty() and not session.receive_case(CASE_ID),
		"a resolved inquiry's findings are closed")
	t._check(session.visitor_case() == null, "nobody waits at the door once the inquiry is resolved")

	var other := GameSession.new(_library)
	t.take_on(other, CASE_ID)
	for page: StringName in [P_SPRING, P_FIRST_DAY]:
		other.record_page_viewed(_library.book_of_page(page), page)
		other.collect_evidence(CASE_ID, page)
	other.inspect_pin(MAP_ID, FORD)
	other.propose_location(CASE_ID, MAP_ID, FORD)
	t._check(t.present(other, CASE_ID).verdict.solution_index == 0
		and other.progress.demonstrated_connections == [CONNECTION_KELLS, CONNECTION_RAIN],
		"the first solution records its own connections instead")

	var gated := CaseData.new()
	gated.availability = Availability.new()
	gated.availability.required_flags = {FLAG: true}
	gated.availability.required_resolved_cases = [CASE_ID]
	t._check(session.is_eligible(gated) and not GameSession.new(_library).is_eligible(gated),
		"availability predicates use resolved cases and flags")

	var layout: Array[WorkspaceState.DeskEntry] = [WorkspaceState.DeskEntry.new(HANDLING, true, Vector2(0.2, 0.3))]
	var fresh := GameSession.new(_library)
	var fresh_changes: Array[int] = [0]
	fresh.changed.connect(func() -> void: fresh_changes[0] += 1)
	t._check(fresh.set_desk_layout(layout) and fresh_changes[0] == 1 and fresh.set_desk_layout(layout) and fresh_changes[0] == 1,
		"recording the same desk layout twice saves once")
	var duplicate: Array[WorkspaceState.DeskEntry] = [layout[0], layout[0]]
	var locked_book: Array[WorkspaceState.DeskEntry] = [WorkspaceState.DeskEntry.new(LETTER, true)]
	t._check(not fresh.set_desk_layout(duplicate) and not fresh.set_desk_layout(locked_book), "desk layouts with duplicate or unavailable books are refused")
	t._check(not fresh.set_open_view(WorkspaceState.VIEW_BOOK, LETTER) and not fresh.set_open_view(&"drawer")
		and fresh.set_open_view(WorkspaceState.VIEW_NOTEBOOK), "only available views can be remembered")


# --- Save encoding ------------------------------------------------------------------

func _test_save_codec() -> void:
	var session := _session_in_progress()
	var encoded := SaveCodec.encode(session)
	t._check(encoded["save_version"] == SaveCodec.SAVE_VERSION and encoded["library_id"] == "library_demo_office" and encoded["content_version"] == "demo-7",
		"a save records its version, content ID and content version")
	t._check(encoded.has("progress") and encoded.has("workspace") and not JSON.stringify(encoded).contains("/root"),
		"progress and workspace are separate records with no node paths")
	var parsed: Variant = JSON.parse_string(JSON.stringify(encoded))
	var decoded := SaveCodec.decode(parsed, _library)
	t._check(decoded.is_ok(), "a written save decodes: %s" % "; ".join(decoded.errors))
	if decoded.is_ok():
		var restored := GameSession.new(_library, decoded.progress, decoded.workspace)
		t._check(JSON.stringify(SaveCodec.encode(restored)) == JSON.stringify(encoded), "decoding and re-encoding gives the same save")
		t._check(restored.findings(CASE_ID).evidence == [P_SPRING, P_FIRST_DAY] and restored.findings(CASE_ID).pin_id == FORD
			and restored.workspace.pin_for(MAP_ID) == TOWER, "unfinished findings and the inspected pin survive separately")
		t._check(restored.workspace.desk.size() == 2 and restored.workspace.desk[1].resource_id == HANDLING
			and restored.workspace.desk[1].position.is_equal_approx(Vector2(0.25, 0.75)), "desk placements and order survive")

	var resolved := _session_in_progress()
	t.present(resolved, CASE_ID)
	t._check(SaveCodec.decode(JSON.parse_string(JSON.stringify(SaveCodec.encode(resolved))), _library).is_ok(),
		"a save with a resolved inquiry decodes")

	t._check(SaveCodec.decode([1, 2], _library).status == SaveCodec.Status.INVALID, "a save that is not an object is invalid")
	var cases := {
		"a newer save_version": [SaveCodec.Status.NEWER_VERSION, func(d: Dictionary) -> void: d["save_version"] = SaveCodec.SAVE_VERSION + 1],
		"save_version text": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["save_version"] = "one"],
		"other content": [SaveCodec.Status.OTHER_CONTENT, func(d: Dictionary) -> void: d["library_id"] = "library_other"],
		"no progress": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d.erase("progress")],
		"unknown page": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["progress"]["encountered_evidence"].append("page_test_unknown")],
		"malformed ID": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["progress"]["received_cases"].append("Kell's Crossing")],
		"resolved unreceived": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["progress"]["resolved_cases"] = ["case_test_other"]],
		"unearned letter": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["progress"]["available_resources"].append(String(LETTER))],
		"unexplained connection": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["progress"]["demonstrated_connections"] = [String(CONNECTION_KELLS)]],
		"unviewed evidence": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["workspace"]["findings"][String(CASE_ID)]["evidence"].append(String(P_RETURN))],
		"uninspected place": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["workspace"]["findings"][String(CASE_ID)]["location"] = {"map_id": String(MAP_ID), "pin_id": String(HARBOUR)}],
		"unreceived findings": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["workspace"]["findings"]["case_test_other"] = {"evidence": []}],
		"desk out of range": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["workspace"]["desk"][0]["x"] = 1.5],
		"desk duplicate": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["workspace"]["desk"].append(d["workspace"]["desk"][0])],
		"desk locked book": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["workspace"]["desk"][0]["resource_id"] = String(LETTER)],
		"desk pixels": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["workspace"]["desk"][0]["x"] = 640],
		"wrong book's page": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["workspace"]["reading_positions"][String(DAYBOOK)] = String(P_FIRST_DAY)],
		"too many hints": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["progress"]["hints_revealed"][String(CASE_ID)] = 9],
		"unknown view": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["workspace"]["open_view"] = {"kind": "drawer", "id": ""}],
		"bad flag": [SaveCodec.Status.INVALID, func(d: Dictionary) -> void: d["progress"]["story_flags"] = {"Bad Flag": {}}],
	}
	for label: String in cases:
		var mutated: Dictionary = JSON.parse_string(JSON.stringify(encoded))
		(cases[label][1] as Callable).call(mutated)
		var result := SaveCodec.decode(mutated, _library)
		t._check(result.status == cases[label][0] and not result.errors.is_empty() and result.progress == null,
			"a save with %s is refused (%s)" % [label, "; ".join(result.errors)])

	var renamed: Dictionary = JSON.parse_string(JSON.stringify(encoded))
	renamed["content_version"] = "demo-0"
	var older := SaveCodec.decode(renamed, _library)
	t._check(older.is_ok() and older.saved_content_version == "demo-0",
		"a save from another content version loads when every ID still resolves")
	var before_daybook: Dictionary = JSON.parse_string(JSON.stringify(encoded))
	before_daybook["progress"]["available_resources"].erase(String(MAPS_BOOK))
	var merged := SaveCodec.decode(before_daybook, _library)
	t._check(merged.is_ok() and GameSession.new(_library, merged.progress, merged.workspace).is_available(MAPS_BOOK),
		"resources that became available by default after a save are added on load")


# --- Save store -----------------------------------------------------------------------

func _test_save_store() -> void:
	var path: String = t.save_slot("store")
	var store := SaveStore.new(path, SaveCodec.decode.bind(_library))
	var first := SaveCodec.encode(_session_in_progress())
	var second_session := _session_in_progress()
	second_session.reveal_next_hint(CASE_ID)
	var second := SaveCodec.encode(second_session)

	t._check(store.load_slot().status == SaveStore.LoadStatus.FRESH, "an empty slot starts fresh")
	t._check(store.write(first) == OK and store.load_slot().status == SaveStore.LoadStatus.LOADED, "a written save loads")
	t._check(not FileAccess.file_exists(store.temp_path) and not FileAccess.file_exists(store.backup_path),
		"the first write leaves no temporary file and no backup yet")
	t._check(store.write(second) == OK, "a second save is written")
	t._check(_hints_in(store.backup_path) == 0 and _hints_in(path) == 1, "the backup is the previous known-good save")

	_write_text(path, "{\"save_version\": 1, \"progress\": ")
	var truncated := _load_unchanged(store, "a truncated primary")
	t._check(truncated.status == SaveStore.LoadStatus.RECOVERED and _hints_of(truncated) == 0
		and t._any_contains(truncated.problems, "truncated"), "a truncated primary is recovered from the backup")
	_write_text(path, "{\n  \"save_version\": 1,\n  not json at all")
	var corrupt := _load_unchanged(store, "a corrupt primary")
	t._check(corrupt.status == SaveStore.LoadStatus.RECOVERED, "a corrupt primary is recovered from the backup")
	t._check(t._any_contains(corrupt.problems, "at line 3"), "the problem names the line, counting from 1")
	DirAccess.remove_absolute(path)
	t._check(store.load_slot().status == SaveStore.LoadStatus.RECOVERED, "a missing primary is recovered from the backup")

	_write_text(path, "garbage")
	t._check(store.write(second) == OK and _hints_in(path) == 1, "writing over an unreadable primary succeeds")
	var unreadable := path.get_basename() + ".unreadable.json"
	t._check(FileAccess.get_file_as_string(unreadable) == "garbage" and _hints_in(store.backup_path) == 0,
		"the unreadable primary is kept aside, not copied over the known-good backup")

	_write_text(path, "garbage")
	_write_text(store.backup_path, "{}")
	var both := _load_unchanged(store, "two unreadable files")
	t._check(both.status == SaveStore.LoadStatus.UNREADABLE and both.problems.size() >= 2, "with no valid file the slot is unreadable, with reasons")

	var newer := second.duplicate(true)
	newer["save_version"] = 99
	_write_json(path, newer)
	_write_json(store.backup_path, first)
	var blocked := _load_unchanged(store, "a newer save")
	t._check(blocked.status == SaveStore.LoadStatus.BLOCKED and blocked.blocked_status == SaveCodec.Status.NEWER_VERSION,
		"a newer save is blocked, and the valid backup is not used in its place")
	_write_json(path, first)
	_write_json(store.backup_path, newer)
	t._check(store.load_slot().status == SaveStore.LoadStatus.LOADED, "a valid primary loads whatever the backup holds")
	_write_text(path, "garbage")
	t._check(_load_unchanged(store, "a corrupt primary and a newer backup").status == SaveStore.LoadStatus.BLOCKED,
		"a corrupt primary with a newer backup is blocked")
	var foreign := first.duplicate(true)
	foreign["library_id"] = "library_other"
	_write_json(path, foreign)
	var other := _load_unchanged(store, "a save for other content")
	t._check(other.status == SaveStore.LoadStatus.BLOCKED and other.blocked_status == SaveCodec.Status.OTHER_CONTENT,
		"a save for different content is blocked")
	var stale := first.duplicate(true)
	stale["progress"]["encountered_evidence"].append("page_removed_from_content")
	_write_json(path, stale)
	_write_json(store.backup_path, second)
	var incompatible := store.load_slot()
	t._check(incompatible.status == SaveStore.LoadStatus.RECOVERED and t._any_contains(incompatible.problems, "page_removed_from_content"),
		"a primary with IDs the content no longer has falls back to a compatible backup")

	_write_json(path, first)
	DirAccess.remove_absolute(store.backup_path)
	var good := FileAccess.get_md5(path)
	DirAccess.make_dir_recursive_absolute(store.temp_path)
	t._check(store.write(second) != OK and FileAccess.get_md5(path) == good and store.load_slot().status == SaveStore.LoadStatus.LOADED,
		"a failed temporary write leaves the previous save intact and loadable")
	DirAccess.remove_absolute(store.temp_path)
	for step: StringName in [&"temp", &"backup", &"replace"]:
		store.fail_step = step
		var error := store.write(second)
		store.fail_step = &""
		var after := store.load_slot()
		t._check(error != OK and FileAccess.get_md5(path) == good and after.status == SaveStore.LoadStatus.LOADED
			and _hints_of(after) == 0 and not FileAccess.file_exists(store.temp_path),
			"a write failing at the %s step reports an error and keeps the previous progress" % step)
	var invalid := {"save_version": 1, "library_id": "library_demo_office", "progress": "broken", "workspace": {}}
	t._check(store.write(invalid) == ERR_FILE_CORRUPT and FileAccess.get_md5(path) == good, "a save that fails validation is never installed")

	var reset := store.reset()
	var kept := reset.kept
	t._check(reset.ok and reset.problems.is_empty() and kept.size() == 2 and not FileAccess.file_exists(path)
		and not FileAccess.file_exists(store.backup_path) and store.load_slot().status == SaveStore.LoadStatus.FRESH,
		"an explicit reset moves the files aside")
	t._check(FileAccess.get_md5(kept[0]) == good and reset.locations[path] == kept[0] and reset.locations[store.backup_path] == kept[1],
		"reset keeps the old save's contents and says where each file went")
	_write_text(path, "again")
	t._check(store.set_aside(path, "unreadable").ends_with("slot.unreadable-2.json"), "setting aside never overwrites an earlier copy")


## Reset is all or nothing: a fresh save may follow only if every existing file was
## moved aside. Failed and partial resets leave every file recoverable, and say where.
func _test_save_store_reset() -> void:
	var path: String = t.save_slot("reset")
	var store := SaveStore.new(path, SaveCodec.decode.bind(_library))
	var directory := path.get_base_dir()
	var empty := store.reset()
	t._check(empty.ok and empty.kept.is_empty() and empty.locations.is_empty(), "resetting an empty slot succeeds and moves nothing")

	# Each failure case starts from the same two files.
	var prepare := func() -> Array:
		_remove_set_aside(directory)
		_write_json(path, SaveCodec.encode(_session_in_progress()))
		_write_text(store.backup_path, "an older backup")
		return [FileAccess.get_md5(path), FileAccess.get_md5(store.backup_path)]

	var hashes: Array = prepare.call()
	store.fail_step = &"reset_primary"
	var first := store.reset()
	store.fail_step = &""
	t._check(not first.ok and t._any_contains(first.problems, "slot.json could not be moved aside"), "a reset that cannot move the primary fails")
	t._check(_slot_hashes(store) == hashes and _set_aside_files(directory).is_empty() and first.kept.is_empty()
		and first.locations == {path: path, store.backup_path: store.backup_path}, "nothing was moved, and the result says so")

	hashes = prepare.call()
	store.fail_step = &"reset_primary,reset_rollback"
	var stopped := store.reset()
	store.fail_step = &""
	t._check(not stopped.ok and _slot_hashes(store) == hashes and _set_aside_files(directory).is_empty(),
		"a reset stops at the first file it cannot move, so no other file is disturbed")

	hashes = prepare.call()
	store.fail_step = &"reset_backup"
	var partial := store.reset()
	store.fail_step = &""
	t._check(not partial.ok and t._any_contains(partial.problems, "slot.backup.json could not be moved aside"),
		"a reset that moves the primary but not the backup fails")
	t._check(_slot_hashes(store) == hashes and _set_aside_files(directory).is_empty() and partial.kept.is_empty()
		and partial.locations[path] == path, "the primary already moved is put back, so the slot is exactly as before")
	t._check(store.load_slot().status == SaveStore.LoadStatus.LOADED, "the save still loads after the failed reset")

	hashes = prepare.call()
	store.fail_step = &"reset_backup,reset_rollback"
	var stuck := store.reset()
	store.fail_step = &""
	var kept_at := path.get_basename() + ".reset.json"
	t._check(not stuck.ok and stuck.kept == PackedStringArray([kept_at]) and stuck.locations[path] == kept_at
		and stuck.locations[store.backup_path] == store.backup_path, "if the primary cannot be put back, the result says where it is")
	t._check(t._any_contains(stuck.problems, "could not be put back; it is kept, unchanged, at " + kept_at)
		and FileAccess.get_md5(kept_at) == hashes[0] and FileAccess.get_md5(store.backup_path) == hashes[1],
		"both files are intact: the primary at its set-aside path, the backup in place")
	var retry := store.reset()
	t._check(retry.ok and FileAccess.get_md5(kept_at) == hashes[0] and FileAccess.get_md5(retry.kept[0]) == hashes[1]
		and store.load_slot().status == SaveStore.LoadStatus.FRESH, "a later successful reset keeps the earlier set-aside file too")

	hashes = prepare.call()
	DirAccess.remove_absolute(path)
	store.fail_step = &"reset_backup"
	var backup_only := store.reset()
	store.fail_step = &""
	t._check(not backup_only.ok and FileAccess.get_md5(store.backup_path) == hashes[1] and _set_aside_files(directory).is_empty(),
		"with only a backup, a failed reset leaves it in place")

	# A real failure: the slot's folder is read-only, so nothing can be renamed.
	hashes = prepare.call()
	FileAccess.set_unix_permissions(directory, 365)
	var probe_target := directory.path_join("probe.json")
	var enforced := DirAccess.rename_absolute(store.backup_path, probe_target) != OK
	if not enforced:
		DirAccess.rename_absolute(probe_target, store.backup_path)
	var refused := store.reset()
	FileAccess.set_unix_permissions(directory, 493)
	if enforced:
		t._check(not refused.ok and _slot_hashes(store) == hashes and _set_aside_files(directory).is_empty(),
			"a reset in a read-only folder fails and leaves both files untouched")
	else:
		print("SKIP: folder permissions are not enforced for this user, so the read-only reset case cannot run")
	_remove_set_aside(directory)


# --- Office scene: receiving the inquiry -----------------------------------------------

func _test_door_and_receipt() -> void:
	var office: HistorianOffice = await t._new_office()
	var door := office.door
	var session := office.session
	t._check(door.state == OfficeDoor.State.QUIET and not (door.get_node("%Badge") as Control).visible
		and session.expected_arrivals() == [CASE_ID] and session.visitors_at_door().is_empty(),
		"a new game expects the first visitor, but nobody has knocked yet")
	t._check(t._inside(door.get_global_rect(), office.get_global_rect()) and t._inside(office.office_window.get_global_rect(), office.get_global_rect()),
		"the door and the window are on screen")

	# The arrival: a profile passes the window, then a knock.
	office.arrivals.advance(1.0)
	t._check(office.office_window.is_passer_visible() and office.arrivals.current_arrival() == CASE_ID and door.state == OfficeDoor.State.QUIET,
		"at the desk, the visitor's profile passes the window first")
	office.open_notebook()
	office.arrivals.advance(1000.0)
	t._check(not office.office_window.is_passer_visible() and session.visit_stage(CASE_ID) == ProgressState.VISIT_ARRIVING
		and door.state == OfficeDoor.State.QUIET, "away from the desk, the arrival waits: no knock while the notebook is open")
	office.notebook.close()
	office.arrivals.advance(ArrivalDirector.POST_PASS_SECONDS - 0.5)
	t._check(door.state == OfficeDoor.State.QUIET and not office.office_window.is_passer_visible() and office.arrivals.current_arrival() == CASE_ID,
		"back at the desk the profile does not pass again; the wait after it resumes")
	office.arrivals.advance(1.0)
	await t._frames(1)
	t._check(door.state == OfficeDoor.State.KNOCKING and (door.get_node("%Badge") as Control).visible and door.knock_count == 1
		and (door.get_node("%BadgeLabel") as Label).text.contains("Knock") and not (door.get_node("%BadgeLabel") as Label).text.contains("Edith"),
		"then a knock shows at the door, with a visible pulse, and does not say who it is")
	t._check(session.visit_stage(CASE_ID) == ProgressState.VISIT_AT_DOOR and office.arrivals.advance(1000.0) == &"" and door.knock_count == 1,
		"the visitor waits at the door; nobody knocks twice")

	# Explore before receiving anything.
	await t.take_out(office, DAYBOOK)
	await t.open_board(office)
	t._click(t._centre(office.book_object_for(DAYBOOK)))
	await t._frames(1)
	t._check(office.reader.is_open() and not office.reader.is_collect_shown(), "books can be read before the inquiry, with nothing to collect")
	t._check(session.progress.encountered_evidence.has(&"page_demo_daybook_about"), "reading before receipt is still recorded as an encounter")
	office.reader.close()
	t._click(t._centre(office.board.notebook_button()))
	await t._frames(1)
	t._check(office.notebook.is_open() and office.notebook.displayed_text() == ResearchNotebook.EMPTY_TEXT,
		"the notebook, opened at the board, says no inquiry has been received yet")
	t._key(KEY_ESCAPE)
	t._check(not office.notebook.is_open() and office.board.notebook_button().has_focus() and office.is_at_board(),
		"Escape closes the notebook and returns to the board, focus on its Notebook")
	await t.back_to_chair(office)

	# The visitor: met at the door, asked to wait, then invited in; take the inquiry.
	t._click(t._centre(door))
	await t._frames(1)
	var doorway := office.doorway_view
	var view := office.visitor_view
	t._check(doorway.is_open() and doorway.mode == DoorwayView.Mode.DOORWAY and not view.is_open()
		and session.is_at_door(CASE_ID) and session.seated_case_id() == &"" and office.visitor_chair.is_empty(),
		"answering the door opens the doorway; the visitor is not yet seated")
	t._check(doorway.speech_text() == _library.inquiry(CASE_ID).doorway_dialogue and doorway.portrait().character_id() == VISITOR_ID
		and doorway.displayed_text().contains("Edith Carrow"), "the doorway shows her portrait, name and brief request")
	t._click(t._centre(doorway.close_button()))
	t._check(not doorway.is_open() and door.state == OfficeDoor.State.KNOCKING and not session.is_received(CASE_ID) and door.has_focus()
		and session.visit_stage(CASE_ID) == ProgressState.VISIT_AT_DOOR, "\"Ask them to wait\" leaves the visitor at the door, receiving nothing")
	t._click(t._centre(door))
	await t._frames(1)
	t._click(t._centre(doorway.invite_button()))
	await t._frames(1)
	t._check(view.is_open() and view.mode == VisitorView.Mode.ARRIVAL and office.seated_figure_id() == VISITOR_ID
		and session.seated_case_id() == CASE_ID and not session.is_received(CASE_ID) and not doorway.is_open(),
		"inviting her in seats her across the desk, without receiving her inquiry")
	t._check(view.dialogue_text() == _library.inquiry(CASE_ID).opening_dialogue
		and (view.get_node("%VisitorName") as Label).text == "Edith Carrow",
		"seated, she introduces herself and sets out her question")
	t._click(t._centre(view.primary_button()))
	await t._frames(1)
	var contact := _library.character(VISITOR_ID).contact
	t._check(session.is_received(CASE_ID) and view.mode == VisitorView.Mode.DEPARTING, "taking on the inquiry receives it, and the visitor gets up to leave")
	t._check(view.dialogue_text().contains(contact.via) and view.dialogue_text().contains(contact.instructions)
		and session.known_contacts() == [VISITOR_ID], "before leaving, she leaves her contact details, which the office keeps")
	t._check(view.note_text().contains("research notebook") and view.note_text().contains("telephone"),
		"the office says the inquiry is in the notebook and how to ask her back")
	t._click(t._centre(view.close_button()))
	t._check(door.state == OfficeDoor.State.QUIET and session.is_visitor_away(CASE_ID) and session.seated_case_id() == &""
		and office.arrivals.advance(1000.0) == &"", "she goes home; nobody comes back until telephoned")

	# The notebook records the inquiry without revealing its solution.
	var opened: Array[int] = [0]
	office.notebook_button.pressed.connect(func() -> void: opened[0] += 1)
	t._touch(t._centre(office.notebook_button), true)
	t._touch(t._centre(office.notebook_button), false)
	await t._frames(1)
	t._check(office.notebook.is_open() and opened[0] == 1, "a touch tap opens the notebook exactly once")
	var text := office.notebook.displayed_text()
	t._check(text.contains("Kell's Crossing (open)") and text.contains(_library.inquiry(CASE_ID).task_summary) and text.contains("Asked by Edith Carrow"),
		"the notebook records the received inquiry, who asked and what they asked")
	t._check(office.notebook.presence_text(CASE_ID).contains("gone home") and office.notebook.presence_text(CASE_ID).contains("telephone"),
		"the notebook says where the visitor is, and how to ask her back")
	var leaked := ["Market Office Daybook", "Survey Notebook", "North Ford", "Third Week", "Going Back North", "First Day",
		"connection", _library.inquiry(CASE_ID).hints[0], _library.inquiry(CASE_ID).success_dialogue.left(30)].filter(
		func(fragment: String) -> bool: return text.contains(fragment))
	t._check(leaked.is_empty(), "the notebook reveals no required evidence, answer, hint or outcome: %s" % ", ".join(leaked))
	await _press_visible(office.notebook.hint_button(CASE_ID))
	t._check(office.notebook.displayed_text().contains(_library.inquiry(CASE_ID).hints[0]), "a hint appears only when asked for")
	await _press_visible(office.notebook.hint_button(CASE_ID))
	t._check(office.notebook.displayed_text().contains(_library.inquiry(CASE_ID).hints[1]) and office.notebook.hint_button(CASE_ID) == null
		and office.notebook.displayed_text().contains("No more hints"), "the second hint is the last")
	office.notebook.close()
	t._check(not office.session.receive_case(CASE_ID) and office.session.progress.received_cases.size() == 1, "the inquiry was received once")
	await t._free(office)


# --- Office scene: collecting pages ---------------------------------------------------

func _test_collecting_evidence() -> void:
	var office: HistorianOffice = await t._new_office()
	await _receive_through_door(office)
	var reader := office.reader
	var collect: Button = reader.get_node("%CollectButton")
	await t.take_out(office, DAYBOOK)
	await t.open_board(office)
	t._click(t._centre(office.book_object_for(DAYBOOK)))
	await t._frames(1)
	t._check(reader.is_collect_shown() and not reader.is_collect_selected() and collect.text == BookReader.COLLECT_TEXT,
		"while the inquiry is open the reader offers to add the page")
	t._check(office.session.findings(CASE_ID).evidence.is_empty(), "opening a book collects nothing")
	for i in 2:
		t._click(t._centre(reader.get_node("%NextButton")))
	t._check(reader.current_page().id == P_SPRING, "the reader reaches the spring market page")
	t._click(t._centre(collect))
	t._check(office.session.is_collected(CASE_ID, P_SPRING) and reader.is_collect_selected() and collect.text == BookReader.COLLECTED_TEXT,
		"pressing it adds the page and shows it as selected")
	t._click(t._centre(reader.get_node("%NextButton")))
	t._check(not reader.is_collect_selected(), "the next page shows as not selected")
	t._touch(t._centre(collect), true)
	t._touch(t._centre(collect), false)
	t._check(office.session.is_collected(CASE_ID, &"page_demo_daybook_new_weights") and reader.is_collect_selected(),
		"a touch tap adds a page exactly once")
	t._touch(t._centre(collect), true)
	t._touch(t._centre(collect), false)
	t._check(not office.session.is_collected(CASE_ID, &"page_demo_daybook_new_weights"), "a second tap removes it again")
	t._click(t._centre(reader.get_node("%PreviousButton")))
	t._check(reader.is_collect_selected(), "returning to a collected page shows it selected")
	t._click(t._centre(reader.get_node("%CloseButton")))

	await t.take_out(office, SURVEY)
	await t.open_board(office)
	t._click(t._centre(office.book_object_for(SURVEY)))
	await t._frames(1)
	t._click(t._centre(reader.get_node("%NextButton")))
	t._click(t._centre(collect))
	for i in 2:
		t._click(t._centre(reader.get_node("%NextButton")))
	t._click(t._centre(collect))
	t._key(KEY_ESCAPE)
	t._click(t._centre(office.book_object_for(DAYBOOK)))
	await t._frames(1)
	t._check(reader.current_page().id == P_SPRING and reader.is_collect_selected(),
		"switching books keeps both the reading position and the selection")
	reader.close()
	t._check(office.session.findings(CASE_ID).evidence == [P_SPRING, P_FIRST_DAY, P_LAKE],
		"pages from different books are collected in the order chosen")

	office.open_notebook()
	var summary := office.notebook.summary_for(CASE_ID)
	var text := summary.displayed_text()
	t._check(text.contains("Market Office Daybook: Third Week of Spring (page 3)") and text.contains("Survey Notebook: The Valley: First Day (page 2)")
		and text.contains("Rain every day since the last market."), "the findings show book titles, page headings and a preview")
	await _press_visible(summary.remove_button(P_LAKE))
	t._check(office.session.findings(CASE_ID).evidence == [P_SPRING, P_FIRST_DAY], "a page can be removed from the notebook")
	t._check(not office.notebook.displayed_text().contains("The Lake Shore"), "the notebook shows the removal at once")
	office.notebook.close()
	await t._free(office)


# --- Office scene: the map's answer versus the inspected place -----------------------

func _test_map_answer_versus_inspection() -> void:
	var fresh: HistorianOffice = await t._new_office()
	fresh.open_map()
	t._check(not (fresh.map_view.get_node("%FindingsBox") as Control).visible, "before an inquiry the map offers no findings control")
	fresh.map_view.close()
	await t._free(fresh)

	var office: HistorianOffice = await t._new_office()
	await _receive_through_door(office)
	var map_view := office.map_view
	var canvas := map_view.canvas()
	var button := map_view.findings_button()
	var label: Label = map_view.get_node("%FindingsLabel")
	t._click(t._centre(office.wall_map))
	await t._frames(2)
	t._check((map_view.get_node("%FindingsBox") as Control).visible and label.text == "Findings: no place yet" and button.disabled,
		"with nothing inspected yet, there is nothing to choose")
	t._click(t._centre(canvas.marker(FORD)))
	t._check(map_view.selected_pin().id == FORD and not canvas.marker(FORD).chosen and not office.session.findings(CASE_ID).has_location(),
		"inspecting a place does not choose it")
	t._click(t._centre(button))
	t._check(office.session.findings(CASE_ID).location() == _ford and canvas.marker(FORD).chosen and label.text.ends_with("North Ford")
		and button.text == "Remove from findings", "pressing \"Use in findings\" proposes it, marked on the map")
	t._click(t._centre(canvas.marker(TOWER)))
	t._check(office.selected_location()["pin_id"] == TOWER and office.session.findings(CASE_ID).pin_id == FORD
		and canvas.marker(FORD).chosen and canvas.marker(TOWER).selected and not canvas.marker(TOWER).chosen,
		"inspecting another place keeps the proposed one, and both are shown")
	t._click(t._centre(button))
	t._check(office.session.findings(CASE_ID).pin_id == TOWER and not canvas.marker(FORD).chosen, "choosing another place replaces it")
	t._touch(t._centre(canvas.marker(HARBOUR)), true)
	t._touch(t._centre(canvas.marker(HARBOUR)), false)
	t._touch(t._centre(button), true)
	t._touch(t._centre(button), false)
	t._check(office.session.findings(CASE_ID).pin_id == HARBOUR and canvas.marker(HARBOUR).chosen, "touch can inspect and choose a place")
	t._click(t._centre(map_view.get_node("%CloseButton")))
	t._click(t._centre(office.wall_map))
	await t._frames(2)
	t._check(map_view.selected_pin().id == HARBOUR and canvas.marker(HARBOUR).chosen, "the map reopens with both the inspected and the chosen place")
	t._click(t._centre(button))
	t._check(not office.session.findings(CASE_ID).has_location() and not canvas.marker(HARBOUR).chosen, "\"Remove from findings\" clears the place")
	t._click(t._centre(button))
	map_view.close()
	office.open_notebook()
	await _press_visible(office.notebook.summary_for(CASE_ID).clear_button())
	t._check(not office.session.findings(CASE_ID).has_location(), "the notebook can clear the place too")
	office.notebook.close()
	await t._free(office)


# --- Office scene: submitting -----------------------------------------------------------

func _test_submission_flow() -> void:
	var path: String = t.save_slot("submission")
	var office: HistorianOffice = await t._new_office(path)
	var session := office.session
	await _receive_through_door(office)
	await _collect(office, DAYBOOK, P_SPRING)
	await _collect(office, SURVEY, P_LAKE)
	await _choose_place(office, HARBOUR)

	# Asking her back reveals nothing, and checks nothing.
	office.turn_to(OfficeRoom.REAR)
	office.open_telephone()
	t._check(office.telephone_view.request_button(CASE_ID) != null and not office.telephone_view.displayed_text().contains("Harbour")
		and not office.telephone_view.displayed_text().contains("Third Week"), "the telephone offers to ask her back, without judging the findings")
	office.telephone_view.close()
	office.return_to_chair()
	await t.call_back(office, CASE_ID)
	var view := office.visitor_view
	t._check(view.mode == VisitorView.Mode.OPEN and view.dialogue_text() == _library.inquiry(CASE_ID).waiting_dialogue
		and session.seated_case_id() == CASE_ID, "telephoned, she comes back, knocks, and sits down for a return consultation")
	t._check(view.summary().displayed_text().contains("Third Week of Spring") and view.summary().displayed_text().contains("Lake Harbour"),
		"the visitor sees the findings before they are submitted")
	t._check(view.summary().remove_button(P_SPRING) == null, "the visitor's summary is read-only")

	# The notebook from a consultation returns to it.
	t._click(t._centre(view.secondary_button()))
	await t._frames(1)
	t._check(not view.is_open() and office.notebook.is_open() and office.notebook.close_button().text == "Back to Edith Carrow"
		and session.seated_case_id() == CASE_ID, "the consultation leads to the notebook, and she stays seated")
	await _press_visible(office.notebook.summary_for(CASE_ID).remove_button(P_LAKE))
	t._click(t._centre(office.notebook.close_button()))
	await t._frames(1)
	t._check(view.is_open() and view.mode == VisitorView.Mode.OPEN and not office.notebook.is_open()
		and not view.summary().displayed_text().contains("Lake Shore"), "closing the notebook returns to her, with the findings as now edited")

	# A wrong presentation: she leaves, the inquiry stays open.
	t._click(t._centre(view.primary_button()))
	await t._frames(1)
	t._check(view.mode == VisitorView.Mode.DEPARTING and view.dialogue_text() == _library.inquiry(CASE_ID).failure_dialogue
		and view.note_text().contains("still open") and view.note_text().contains("Telephone"),
		"a wrong submission gets the authored, non-revealing reply, and says how to try again")
	t._check(session.is_open(CASE_ID) and session.findings(CASE_ID).evidence == [P_SPRING] and session.findings(CASE_ID).pin_id == HARBOUR
		and not session.is_available(LETTER) and session.is_visitor_away(CASE_ID), "after a wrong submission the inquiry stays open with the findings intact")
	t._click(t._centre(view.close_button()))
	t._check(office.door.state == OfficeDoor.State.QUIET and not office.is_modal_open(), "she leaves")

	# "Not yet": a return visit can end without presenting anything.
	await t.call_back(office, CASE_ID)
	t._click(t._centre(view.close_button()))
	t._check(session.is_visitor_away(CASE_ID) and session.is_open(CASE_ID) and session.findings(CASE_ID).evidence == [P_SPRING],
		"\"Not yet\" sees her out without presenting anything")

	await _collect(office, SURVEY, P_FIRST_DAY)
	await _choose_place(office, FORD)
	await t.call_back(office, CASE_ID)
	t._click(t._centre(view.primary_button()))
	await t._frames(1)
	t._check(session.is_resolved(CASE_ID) and view.mode == VisitorView.Mode.RESOLVED
		and view.dialogue_text() == _library.inquiry(CASE_ID).success_dialogue, "the right findings resolve the inquiry with the success reply")
	t._check(not view.primary_button().visible and view.note_text().contains("left something for you")
		and view.note_text().contains("tray on the rear wall"), "there is nothing more to submit, and the office says what changed and where it is")
	t._check(session.progress.demonstrated_connections == [CONNECTION_KELLS, CONNECTION_RAIN], "the matched solution's connections are recorded")
	t._click(t._centre(view.close_button()))
	t._check(office.door.state == OfficeDoor.State.QUIET and session.seated_case_id() == &"", "the visitor has gone")
	t._check(not office.is_on_desk(LETTER) and session.stored_resources(BookData.STORAGE_CORRESPONDENCE) == [LETTER]
		and office.correspondence_tray.badge_text().contains("1 unread"), "the visitor's letter waits, unread, in the correspondence tray")
	await t.take_out(office, LETTER)
	await t.open_board(office)
	var letter := office.book_object_for(LETTER)
	t._check(letter.visible and letter.is_letter and letter.is_new() and t._inside(letter.get_global_rect(), office.workspace.get_global_rect()),
		"taken out, the letter lies on the desk as a letter, still unread")
	t._click(t._centre(letter))
	await t._frames(1)
	t._check(office.reader.is_open() and t._reader_title(office) == "A Letter from Edith Carrow" and not office.reader.is_collect_shown(),
		"the letter can be read, with nothing left to collect")
	office.reader.close()
	t._check(not letter.is_new() and office.correspondence_tray.badge_text().is_empty(), "once read, it is no longer marked unread")
	office.turn_to(OfficeRoom.REAR)
	office.open_telephone()
	t._check(office.telephone_view.request_button(CASE_ID) == null and office.telephone_view.displayed_text().contains("Edith Carrow"),
		"the telephone keeps her number, but no longer offers a resolved inquiry")
	office.telephone_view.close()
	office.return_to_chair()
	office.open_map()
	t._check(not (office.map_view.get_node("%FindingsBox") as Control).visible, "the map no longer offers a findings control")
	office.map_view.close()
	t._click(t._centre(office.door))
	await t._frames(1)
	t._check(office.doorway_view.mode == DoorwayView.Mode.EMPTY and office.doorway_view.invite_button() == null and not view.is_open(),
		"the door now opens on an empty corridor")
	office.doorway_view.close()
	office.open_notebook()
	t._check(not office.notebook.displayed_text().contains("Kell's Crossing") and office.notebook.archive_button() != null,
		"the resolved inquiry leaves the working list for the completed-inquiries archive")
	office.notebook.show_archive(true)
	var text := office.notebook.displayed_text()
	t._check(text.contains("Kell's Crossing (resolved)") and text.contains("The findings you presented")
		and office.notebook.summary_for(CASE_ID).remove_button(P_SPRING) == null and office.notebook.presence_text(CASE_ID).is_empty(),
		"the notebook keeps the resolved inquiry and its findings, read-only")
	office.notebook.close()
	await t._frames(1)
	var saved := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(path)), _library)
	t._check(saved.is_ok() and saved.progress.resolved_cases == [CASE_ID] and saved.progress.available_resources.has(LETTER),
		"the resolution was saved straight away")
	t._check(office.autosaver.last_error == OK and office.save_status_text().is_empty(), "every autosave succeeded")
	await t._free(office)


# --- Office scene: modal isolation ----------------------------------------------------

func _test_modal_isolation() -> void:
	var office: HistorianOffice = await t._new_office()
	var book := office.book_object_for(HANDLING)
	var spot := book.position
	for opener: Callable in [office.open_visitor, office.open_notebook]:
		opener.call()
		await t._frames(1)
		var which := "doorway" if office.doorway_view.is_open() else "notebook"
		t._drag(t._centre(book), Vector2(120, 40))
		t._click(t._centre(office.turn_left_button))
		t._click(t._centre(office.wall_map))
		var open_count := int(office.doorway_view.is_open()) + int(office.notebook.is_open()) + int(office.visitor_view.is_open())
		t._check(book.position == spot and office.facing() == OfficeRoom.DESK and not office.map_view.is_open() and not office.reader.is_open()
			and open_count == 1, "pointer input over the %s reaches nothing in the office" % which)
		t._check(not office.open_book(HANDLING) and not office.open_map() and not office.open_visitor() and not office.open_notebook()
			and not office.retrieve_book(MAPS_BOOK), "nothing else opens while the %s is open" % which)
		print("(expected \"can't grab focus\" warnings follow)")
		office.door.grab_focus()
		office.notebook_button.grab_focus()
		t._check(not office.door.has_focus() and not office.notebook_button.has_focus(), "office objects cannot take focus under the %s" % which)
		t._key(KEY_ESCAPE)
		t._check(not office.is_modal_open(), "Escape closes the %s" % which)
	t._check((office.door.has_focus() or office.notebook_button.has_focus()), "focus returns to the object that opened the view")
	# The close-ups: the shelf, the tray and the telephone.
	for pair: Array in [[office.open_shelf, office.bookcase, "shelf"], [office.open_inbox, office.correspondence_tray, "tray"],
			[office.open_telephone, office.telephone, "telephone"]]:
		var wall := office.wall_of_fixture(pair[1])
		t._check(office.turn_to(wall) and (pair[0] as Callable).call() and office.is_modal_open() and not office.is_at_desk(), "the %s close-up opens" % pair[2])
		t._check(not office.turn_to(OfficeRoom.DESK) and not office.turn_to(OfficeRoom.turn_left(wall)) and office.facing() == wall,
			"the player cannot turn away while the %s close-up is open" % pair[2])
		t._check(not office.open_book(HANDLING) and not office.open_map() and not office.open_visitor() and not office.open_notebook()
			and not office.open_shelf() and not office.open_inbox() and not office.open_telephone() and not office.put_away(HANDLING),
			"nothing else opens, and nothing is put away, while the %s close-up is open" % pair[2])
		print("(expected \"can't grab focus\" warning follows)")
		book.grab_focus()
		t._check(not book.has_focus(), "desk objects cannot take focus under the %s close-up" % pair[2])
		t._key(KEY_ESCAPE)
		t._check(office.facing() == wall and not office.is_modal_open() and (pair[1] as Control).has_focus(),
			"Escape returns from the %s to its wall, focus on its fixture" % pair[2])
		t._key(KEY_ESCAPE)
		t._check(office.is_at_desk(), "Escape again returns from the wall to the chair")
	t._check(office.open_board() and office.open_book(HANDLING), "a book on the desk opens over the board")
	for control: Control in office.board.header_buttons():
		t._click(t._centre(control))
	t._check(not office.notebook.is_open() and not office.comparison_view.is_open() and office.facing() == OfficeRoom.BOARD
		and office.reader.is_open(), "the board's notebook, comparison and way back do not react under the reader")
	office.reader.close()
	await t._free(office)


# --- Office scene: restart --------------------------------------------------------------

func _test_restart_unfinished_and_resolved() -> void:
	var path: String = t.save_slot("restart")
	var first: HistorianOffice = await t._new_office(path)
	await _receive_through_door(first)
	await _collect(first, DAYBOOK, P_SPRING)
	await _choose_place(first, FORD)
	first.open_map()
	t._click(t._centre(first.map_view.canvas().marker(TOWER)))
	first.map_view.close()
	first.open_notebook()
	await _press_visible(first.notebook.hint_button(CASE_ID))
	first.notebook.close()
	await t.take_out(first, MAPS_BOOK)
	await t.open_board(first)
	t._drag(t._centre(first.book_object_for(MAPS_BOOK)) + Vector2(0, -40), Vector2(-60, 50))
	# Put the daybook on top of the handling notes, so stacking order matters.
	t._click(t._centre(first.book_object_for(DAYBOOK).get_node("%MoveButton")))
	await t._frames(1)
	t._click(t._centre(first.book_object_for(HANDLING)))
	# Leave the survey notebook open at its return journey, already collected.
	await _collect(first, SURVEY, P_RETURN, false)
	var desk_before := _desk_snapshot(first)
	var pages_before := first.session.workspace.pages()
	var findings_before := first.session.findings(CASE_ID)
	await t._free(first)

	var second: HistorianOffice = await t._new_office(path)
	t._check(second.save_notice_text().is_empty() and second.session.is_open(CASE_ID) and second.door.state == OfficeDoor.State.QUIET
		and second.session.is_visitor_away(CASE_ID) and second.session.knows_contact(VISITOR_ID),
		"after a restart the inquiry is still open, the visitor at home and her contact known")
	t._check(second.session.findings(CASE_ID).evidence == findings_before.evidence and second.session.findings(CASE_ID).pin_id == FORD,
		"unfinished findings survive a restart")
	t._check(second.session.workspace.pin_for(MAP_ID) == TOWER and second.session.workspace.pages() == pages_before,
		"the inspected place and every reading position survive a restart")
	t._check(_same_desk(_desk_snapshot(second), desk_before), "the desk layout survives: which books are out, where, and in what order")
	t._check(second.session.revealed_hints(CASE_ID).size() == 1, "requested hints survive a restart")
	t._check(second.reader.is_open() and second.reader.current_page().id == P_RETURN and second.reader.is_collect_selected(),
		"the book that was open reopens at its page, showing it collected")
	second.reader.close()
	await t.call_back(second, CASE_ID)
	t._click(t._centre(second.visitor_view.primary_button()))
	await t._frames(1)
	t._check(second.session.is_resolved(CASE_ID), "the restored findings resolve the inquiry")
	second.visitor_view.close()
	await t._free(second)

	t.root.size = PHONE_LANDSCAPE
	var third: HistorianOffice = load(t.OFFICE_SCENE).instantiate()
	third.save_path = path
	t.root.add_child(third)
	await t._frames(3)
	var progress := third.session.progress
	t._check(progress.resolved_cases == [CASE_ID] and progress.demonstrated_connections == [CONNECTION_KELLS, CONNECTION_STONES]
		and progress.story_flags == {FLAG: true}, "the resolution survives a restart")
	t._check(third.door.state == OfficeDoor.State.QUIET and not third.is_on_desk(LETTER)
		and third.session.stored_resources(BookData.STORAGE_CORRESPONDENCE) == [LETTER] and third.session.is_unread(LETTER),
		"after a restart the visitor is gone and her letter is still unread in the tray")
	t._check(third.session.expected_arrivals().is_empty() and third.arrivals.advance(1000.0) == &"",
		"after a restart nobody arrives for a resolved inquiry")
	var unlocks: Array[int] = [0]
	third.session.availability_changed.connect(func() -> void: unlocks[0] += 1)
	t._check(third.session.submit_findings(CASE_ID).outcome == GameSession.SubmitOutcome.NOT_OPEN and unlocks[0] == 0
		and progress.resolved_cases.size() == 1 and progress.demonstrated_connections.size() == 2,
		"a restart never repeats the resolution or its effects")
	var all_inside := true
	for book_id in third.available_book_ids():
		if third.is_on_desk(book_id):
			all_inside = all_inside and t._inside(third.book_object_for(book_id).get_global_rect(), third.workspace.get_global_rect())
	t._check(all_inside, "restored books sit on the desk at a phone-landscape size")
	await t._free(third)


# --- Office scene: recovery ---------------------------------------------------------------

func _test_recovery_in_office() -> void:
	var path: String = t.save_slot("recovery")
	var store := SaveStore.new(path, SaveCodec.decode.bind(_library))
	var first: HistorianOffice = await t._new_office(path)
	await _receive_through_door(first)
	await _collect(first, DAYBOOK, P_SPRING)
	await t._free(first)
	t._check(FileAccess.file_exists(store.backup_path), "playing leaves a known-good backup")

	_write_text(path, "{\"save_version\": 1, \"libr")
	var recovered: HistorianOffice = await t._new_office(path)
	t._check(recovered.save_notice_text().contains("restored from its backup") and recovered.save_notice_text().contains("slot.unreadable.json"),
		"an unreadable save is replaced by its backup, with a clear notice")
	t._check(recovered.is_modal_open() and not recovered.open_book(HANDLING), "the office waits until the notice is acknowledged")
	t._check(recovered.session.is_received(CASE_ID), "the backup's progress is restored")
	t._check(FileAccess.get_file_as_string(path.get_basename() + ".unreadable.json") == "{\"save_version\": 1, \"libr"
		and store.load_slot().status == SaveStore.LoadStatus.LOADED, "the unreadable file is kept and a valid primary written")
	t._click(t._centre(recovered.save_notice_button(0)))
	t._check(not recovered.is_modal_open() and recovered.open_book(HANDLING), "Continue returns to the office")
	recovered.reader.close()
	await t._free(recovered)

	for choice in ["Play without saving", "Start over"]:
		_write_text(path, "garbage")
		_write_text(store.backup_path, "{}")
		var hashes := [FileAccess.get_md5(path), FileAccess.get_md5(store.backup_path)]
		var office: HistorianOffice = await t._new_office(path)
		t._check(office.save_notice_text().contains("could not be read") and office.save_notice_button(0).text == "Play without saving"
			and office.save_notice_button(1).text == "Start over", "with no usable save the player is offered a choice")
		t._check([FileAccess.get_md5(path), FileAccess.get_md5(store.backup_path)] == hashes, "nothing is overwritten before the player chooses")
		if choice == "Play without saving":
			t._click(t._centre(office.save_notice_button(0)))
			await _receive_through_door(office)
			await t._frames(1)
			t._check([FileAccess.get_md5(path), FileAccess.get_md5(store.backup_path)] == hashes and office.save_status_text().begins_with("Not saving"),
				"playing without saving leaves the files untouched, and says so")
		else:
			t._click(t._centre(office.save_notice_button(1)))
			t._check(store.load_slot().status == SaveStore.LoadStatus.LOADED and FileAccess.get_file_as_string(path.get_basename() + ".reset.json") == "garbage",
				"starting over writes a fresh save and keeps the old files aside")
		await t._free(office)

	var newer := SaveCodec.encode(GameSession.new(_library))
	newer["save_version"] = SaveCodec.SAVE_VERSION + 1
	_write_json(path, newer)
	_write_json(store.backup_path, SaveCodec.encode(GameSession.new(_library)))
	var hash := FileAccess.get_md5(path)
	var blocked: HistorianOffice = await t._new_office(path)
	t._check(blocked.save_notice_text().contains("newer version") and FileAccess.get_md5(path) == hash,
		"a newer save is explained, and not replaced by the backup")
	t._click(t._centre(blocked.save_notice_button(0)))
	await _receive_through_door(blocked)
	await t._frames(1)
	t._check(FileAccess.get_md5(path) == hash, "playing on without saving never touches the newer save")
	await t._free(blocked)


## "Start over" must not write a fresh save unless every old file was moved aside.
func _test_failed_reset_in_office() -> void:
	var path: String = t.save_slot("failed_reset")
	var store := SaveStore.new(path, SaveCodec.decode.bind(_library))
	var title := func(office: HistorianOffice) -> String:
		return (office.get_node("%SaveNoticeTitle") as Label).text if not office.save_notice_text().is_empty() else ""

	# Partial reset of an unreadable save: the primary is put back, nothing is written.
	_write_text(path, "garbage")
	_write_text(store.backup_path, "{}")
	var hashes := _slot_hashes(store)
	var office: HistorianOffice = await t._new_office(path)
	office.save_store.fail_step = &"reset_backup"
	t._click(t._centre(office.save_notice_button(1)))
	await t._frames(1)
	t._check(title.call(office) == "Could not start over" and office.save_notice_text().contains("Nothing new has been saved")
		and office.save_notice_text().contains("slot.json: unchanged, still at " + path)
		and office.save_notice_text().contains("slot.backup.json: unchanged, still at " + store.backup_path),
		"a failed Start over says so, and where each file is")
	t._check(_slot_hashes(store) == hashes and _set_aside_files(path.get_base_dir()).is_empty()
		and not office.autosaver.enabled and office.autosaver.write_count == 0, "no fresh save is written after a partial reset")
	t._check(office.save_status_text().begins_with("Not saving") and office.save_notice_button(0).text == "Play without saving"
		and office.save_notice_button(1).text == "Try again" and office.is_modal_open(), "saving stays off, and the player chooses what next")
	t._click(t._centre(office.save_notice_button(0)))
	await _receive_through_door(office)
	await t._frames(1)
	t._check(_slot_hashes(store) == hashes and office.autosaver.write_count == 0
		and office.save_status_text() == "Not saving this session. Your save files were not changed.",
		"playing on after a failed reset never writes, and says the files were not changed")
	await t._free(office)

	# The primary cannot be put back: the player is told where it is, then Try again succeeds.
	office = await t._new_office(path)
	office.save_store.fail_step = &"reset_backup,reset_rollback"
	t._click(t._centre(office.save_notice_button(1)))
	await t._frames(1)
	var kept_at := path.get_basename() + ".reset.json"
	t._check(office.save_notice_text().contains("slot.json: moved to " + kept_at) and office.save_notice_text().contains("could not be put back")
		and FileAccess.get_md5(kept_at) == hashes[0] and FileAccess.get_md5(store.backup_path) == hashes[1]
		and not FileAccess.file_exists(path) and office.autosaver.write_count == 0,
		"when a file stays at its set-aside path the notice gives that path, and nothing is written")
	office.save_store.fail_step = &""
	t._click(t._centre(office.save_notice_button(1)))
	await t._frames(1)
	var backup_kept := store.backup_path.get_basename() + ".reset.json"
	t._check(not office.is_modal_open() and office.autosaver.enabled and store.load_slot().status == SaveStore.LoadStatus.LOADED,
		"Try again succeeds once every file can be moved, and a fresh save is written")
	t._check(FileAccess.get_md5(kept_at) == hashes[0] and FileAccess.get_md5(backup_kept) == hashes[1]
		and office.save_status_text().contains(kept_at) and office.save_status_text().contains(backup_kept),
		"both old files are kept, and the status lists them")
	await t._free(office)

	# A newer save is never replaced by a failed Start over.
	_remove_set_aside(path.get_base_dir())
	var newer := SaveCodec.encode(GameSession.new(_library))
	newer["save_version"] = SaveCodec.SAVE_VERSION + 1
	_write_json(path, newer)
	_write_json(store.backup_path, SaveCodec.encode(GameSession.new(_library)))
	hashes = _slot_hashes(store)
	office = await t._new_office(path)
	office.save_store.fail_step = &"reset_backup"
	t._click(t._centre(office.save_notice_button(1)))
	await t._frames(1)
	t._click(t._centre(office.save_notice_button(0)))
	await _receive_through_door(office)
	await t._frames(1)
	t._check(_slot_hashes(store) == hashes and office.autosaver.write_count == 0 and store.load_slot().status == SaveStore.LoadStatus.BLOCKED,
		"a failed Start over leaves a newer save exactly as it was")
	await t._free(office)


func _test_failed_autosave_in_office() -> void:
	var path: String = t.save_slot("failing")
	var office: HistorianOffice = await t._new_office(path)
	await _receive_through_door(office)
	await t._frames(1)
	var good := FileAccess.get_md5(path)
	office.save_store.fail_step = &"replace"
	await _collect(office, DAYBOOK, P_SPRING)
	await t._frames(1)
	t._check(office.save_status_text().begins_with("Could not save") and FileAccess.get_md5(path) == good,
		"a failed autosave is reported and the previous save is left as it was")
	var store := SaveStore.new(path, SaveCodec.decode.bind(_library))
	t._check(store.load_slot().status == SaveStore.LoadStatus.LOADED, "the previous progress is still loadable after the failure")
	office.save_store.fail_step = &""
	await _collect(office, DAYBOOK, &"page_demo_daybook_new_weights")
	await t._frames(1)
	var saved := store.load_slot()
	t._check(office.save_status_text().is_empty() and saved.status == SaveStore.LoadStatus.LOADED
		and saved.decoded.workspace.findings_for(CASE_ID).evidence.size() == 2, "the next action saves everything, including what failed before")
	await t._free(office)


# --- Office scene: the whole loop at several window sizes -------------------------------

## Receives, collects, chooses and submits using real clicks converted to window
## coordinates (and touch for the door), at desktop and phone-landscape sizes.
func _test_loop_at_size(window_size: Vector2i) -> void:
	t.root.size = window_size
	var office: HistorianOffice = load(t.OFFICE_SCENE).instantiate()
	office.save_path = ""
	t.root.add_child(office)
	await t._frames(3)
	var screen := office.get_global_rect()
	for control: Control in [office.door, office.notebook_button, office.wall_map, office.calendar, office.office_window,
			office.turn_left_button, office.turn_right_button, office.turn_around_button]:
		t._check(t._inside(control.get_global_rect(), screen), "%s is on screen at %s" % [control.name, window_size])
	await t.arrive_all(office)
	t._touch(t._to_window(t._centre(office.door)), true)
	t._touch(t._to_window(t._centre(office.door)), false)
	await t._frames(2)
	var doorway := office.doorway_view
	t._check(doorway.is_open() and doorway.invite_button() != null and t._inside(doorway.invite_button().get_global_rect(), screen)
		and t._inside(doorway.defer_button().get_global_rect(), screen) and t._inside(doorway.portrait().get_global_rect(), screen),
		"the door opens by touch, with her portrait and both choices on screen at %s" % window_size)
	if doorway.invite_button() == null:
		await t._free(office)
		return
	t._touch(t._to_window(t._centre(doorway.invite_button())), true)
	t._touch(t._to_window(t._centre(doorway.invite_button())), false)
	await t._frames(2)
	var view := office.visitor_view
	t._check(view.is_open() and t._inside(view.primary_button().get_global_rect(), screen) and t._inside(view.close_button().get_global_rect(), screen)
		and office.seated_figure_id() == VISITOR_ID and not view.panel().get_global_rect().intersects(office.visitor_chair.get_global_rect()),
		"invited in by touch, she sits in view beside the consultation, whose buttons are on screen at %s" % window_size)
	t._click(t._to_window(t._centre(view.primary_button())))
	await t._frames(2)
	t._check(office.session.is_received(CASE_ID) and t._inside(view.close_button().get_global_rect(), screen), "the inquiry is taken by touch at %s" % window_size)
	t._click(t._to_window(t._centre(view.close_button())))

	for step: Array in [[DAYBOOK, 2], [SURVEY, 1]]:
		await t.take_out(office, step[0])
		await t._frames(1)
		t._check(office.is_on_desk(step[0]), "%s is taken to the desk with clicks at %s" % [step[0], window_size])
		await t.open_board(office, step[0])
		t._check(office.book_object_for(step[0]).has_focus(), "the book pressed in the seated view is in focus on the board at %s" % window_size)
		t._click(t._to_window(t._centre(office.book_object_for(step[0]))))
		await t._frames(2)
		for i in step[1]:
			t._click(t._to_window(t._centre(office.reader.get_node("%NextButton"))))
		var collect: Button = office.reader.get_node("%CollectButton")
		await t._frames(1)
		t._check(t._inside(collect.get_global_rect(), screen), "the collect control is on screen at %s" % window_size)
		t._click(t._to_window(t._centre(collect)))
		t._click(t._to_window(t._centre(office.reader.get_node("%CloseButton"))))
	await t.back_to_chair(office)
	t._click(t._to_window(t._centre(office.wall_map)))
	await t._frames(1)
	await t._frames(2)
	t._click(t._to_window(t._centre(office.map_view.canvas().marker(FORD))))
	await t._frames(1)
	var button := office.map_view.findings_button()
	t._check(t._inside(button.get_global_rect(), screen), "the map's findings control is on screen at %s" % window_size)
	t._click(t._to_window(t._centre(button)))
	t._click(t._to_window(t._centre(office.map_view.get_node("%CloseButton"))))
	t._check(office.session.findings(CASE_ID).evidence == [P_SPRING, P_FIRST_DAY] and office.session.findings(CASE_ID).pin_id == FORD,
		"pages and a place are chosen with clicks at %s" % window_size)

	t._click(t._to_window(t._centre(office.notebook_button)))
	await t._frames(2)
	var close: Button = office.notebook.close_button()
	t._check(t._inside(close.get_global_rect(), screen), "the notebook's Close is on screen at %s" % window_size)
	t._click(t._to_window(t._centre(close)))
	await t.call_back(office, CASE_ID)
	t._check(view.mode == VisitorView.Mode.OPEN and t._inside(view.primary_button().get_global_rect(), screen),
		"she is telephoned back with clicks, and Present is on screen at %s" % window_size)
	t._click(t._to_window(t._centre(view.primary_button())))
	await t._frames(1)
	t._check(office.session.is_resolved(CASE_ID) and view.mode == VisitorView.Mode.RESOLVED, "the inquiry is resolved with clicks at %s" % window_size)
	t._check(t._inside(view.close_button().get_global_rect(), screen), "the resolved view can be closed at %s" % window_size)
	t._click(t._to_window(t._centre(view.close_button())))
	await t.take_out(office, LETTER)
	t._check(not office.is_modal_open() and t._inside(office.book_object_for(LETTER).get_global_rect(), office.workspace.get_global_rect()),
		"the letter is taken from the tray to the desk at %s" % window_size)
	await t._free(office)


# --- Helpers ------------------------------------------------------------------------

func _evaluate(evidence: Array, location: Dictionary) -> InquiryValidator.Verdict:
	return InquiryValidator.evaluate(_library.inquiry(CASE_ID), evidence, location, _library, _default_available())


func _default_available() -> Dictionary:
	var available := {}
	for resource_id in _library.default_resources():
		available[resource_id] = true
	return available


func _all_default_pages() -> Array:
	var pages: Array = []
	for book in _library.books:
		if book.unlocked_by_default:
			for page in book.pages:
				pages.append(page.id)
	return pages


func _books_mentioning(fragment: String) -> Array[StringName]:
	var ids: Array[StringName] = []
	for book in _library.books:
		if not book.unlocked_by_default:
			continue
		for page in book.pages:
			if page.body.contains(fragment) or page.heading.contains(fragment):
				ids.append(book.id)
				break
	return ids


## Received, two pages collected, the ford proposed, the tower inspected last, the
## handling notes moved and the daybook out on the shelf side, one book open.
func _session_in_progress() -> GameSession:
	var session := GameSession.new(_library)
	t.take_on(session, CASE_ID)
	for page: StringName in [P_SPRING, P_FIRST_DAY]:
		session.record_page_viewed(_library.book_of_page(page), page)
		session.collect_evidence(CASE_ID, page)
	session.inspect_pin(MAP_ID, FORD)
	session.propose_location(CASE_ID, MAP_ID, FORD)
	session.inspect_pin(MAP_ID, TOWER)
	var layout: Array[WorkspaceState.DeskEntry] = [
		WorkspaceState.DeskEntry.new(DAYBOOK, false, Vector2(0.5, 0.45)),
		WorkspaceState.DeskEntry.new(HANDLING, true, Vector2(0.25, 0.75)),
	]
	session.set_desk_layout(layout)
	session.set_open_view(WorkspaceState.VIEW_BOOK, SURVEY)
	return session


## Lets the visitor arrive, answers the door, takes on the inquiry and sees her out.
func _receive_through_door(office: HistorianOffice) -> void:
	await t.arrive_all(office)
	await t.answer_and_invite(office, CASE_ID)
	t._click(t._centre(office.visitor_view.primary_button()))
	await t._frames(1)
	t._click(t._centre(office.visitor_view.close_button()))


## Opens a book (taking it down if needed), turns to the page and adds it to the findings.
func _collect(office: HistorianOffice, book_id: StringName, page_id: StringName, close := true) -> void:
	if not office.is_on_desk(book_id):
		await t.take_out(office, book_id)
	await t.open_board(office)
	if not office.open_book(book_id):
		t._check(false, "%s opens to collect %s" % [book_id, page_id])
		return
	await t._frames(1)
	var index := office.session.content.book(book_id).index_of_page(page_id)
	while office.reader.current_page_index() < index:
		t._click(t._centre(office.reader.get_node("%NextButton")))
	while office.reader.current_page_index() > index:
		t._click(t._centre(office.reader.get_node("%PreviousButton")))
	if not office.reader.is_collect_selected():
		t._click(t._centre(office.reader.get_node("%CollectButton")))
	if close:
		office.reader.close()


func _choose_place(office: HistorianOffice, pin_id: StringName) -> void:
	await t.back_to_chair(office)
	office.open_map()
	await t._frames(2)
	t._click(t._centre(office.map_view.canvas().marker(pin_id)))
	if office.map_view.chosen_pin() != pin_id:
		t._click(t._centre(office.map_view.findings_button()))
	office.map_view.close()


## [book_id, visible, normalized position] for each available book, back to front.
func _desk_snapshot(office: HistorianOffice) -> Array:
	var snapshot: Array = []
	for child in office.workspace.get_children():
		var book := child as BookObject
		if book and office.session.is_available(book.content_id):
			snapshot.append([book.content_id, book.visible, book.normalized_position])
	return snapshot


func _same_desk(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i][0] != b[i][0] or a[i][1] != b[i][1] or (a[i][2] as Vector2).distance_to(b[i][2]) > 0.001:
			return false
	return true


## Scrolls a control inside a scrolling view into sight, then clicks it.
func _press_visible(control: Control) -> void:
	var scroll := control.get_parent()
	while scroll and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll:
		await t._frames(1)
		(scroll as ScrollContainer).ensure_control_visible(control)
	await t._frames(2)
	t._click(t._centre(control))


func _slot_hashes(store: SaveStore) -> Array:
	return [store.primary_path, store.backup_path].map(
		func(p: String) -> String: return FileAccess.get_md5(p) if FileAccess.file_exists(p) else "")


## Files that reset or recovery moved aside in a slot's folder.
func _set_aside_files(directory: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for file in DirAccess.get_files_at(directory):
		if file.contains(".reset") or file.contains(".unreadable"):
			found.append(file)
	return found


func _remove_set_aside(directory: String) -> void:
	for file in _set_aside_files(directory):
		DirAccess.remove_absolute(directory.path_join(file))


func _load_unchanged(store: SaveStore, what: String) -> SaveStore.LoadResult:
	var paths := [store.primary_path, store.backup_path]
	var before := paths.map(func(p: String) -> String: return FileAccess.get_md5(p) if FileAccess.file_exists(p) else "")
	var result := store.load_slot()
	var after := paths.map(func(p: String) -> String: return FileAccess.get_md5(p) if FileAccess.file_exists(p) else "")
	t._check(before == after, "loading %s modifies no file" % what)
	return result


func _hints_in(path: String) -> int:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return int(data["progress"]["hints_revealed"].get(String(CASE_ID), 0)) if data is Dictionary else -1


func _hints_of(result: SaveStore.LoadResult) -> int:
	return result.decoded.progress.hints_revealed.get(CASE_ID, 0) if result.decoded else -1


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _write_json(path: String, data: Dictionary) -> void:
	_write_text(path, JSON.stringify(data))
