class_name CampaignPlaytest
extends RefCounted
## Build 029: prepared moments of the integrated demonstration campaign
## (content/campaign/), each a valid current-version save built only through
## GameSession rules and SaveCodec. tools/make_playtest_campaign.gd writes them into
## their own folder (user://playtest_campaign/), never into the title's slots, and
## tests/campaign_tests.gd builds every one, so they cannot drift from the content.
##
## Open one with a developer launch, which bypasses the title and its slots:
##   godot --path . -- --library=res://content/campaign/library.json --save=user://playtest_campaign/<name>.json

const LIBRARY := "res://content/campaign/library.json"
const FOLDER := "user://playtest_campaign/"
const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"

## name -> what the player finds on opening it (spoiler-free).
const SCENARIOS := {
	"first_morning": "The first morning, as a new game begins: nothing taken on yet.",
	"telephone": "Monday, one inquiry taken on: the telephone is about to ring.",
	"evening_knock": "Tuesday evening, nothing pending: someone is about to knock.",
	"second_chapter": "Wednesday, the first inquiry resolved: the second chapter, a letter waiting in the drop box, the second inquiry still open.",
	"evening_interlude": "Wednesday evening in the second chapter, its letter read: the knock left unanswered on Tuesday comes first, then an interlude.",
	"town": "Wednesday in the second chapter, at the record office: the clerk can be spoken to, and the town plan is in hand.",
}


static func library() -> LibraryLoader.Result:
	return LibraryLoader.load_file(LIBRARY)


static func path_for(scenario: String) -> String:
	return FOLDER + scenario + ".json"


## The session for `scenario`, or null with the reason in `problems`.
static func build(scenario: String, content: LibraryLoader.Result, problems: PackedStringArray) -> GameSession:
	if content == null or not content.is_ok():
		problems.append("the campaign did not load")
		return null
	var session := GameSession.new(content)
	var ok := true
	match scenario:
		"first_morning":
			pass
		"telephone":
			ok = _take_on(session, EDITH)
		"evening_knock":
			ok = _next_morning(session) and session.begin_night(session.progress.day).ok
		"second_chapter":
			ok = _second_chapter(session)
		"evening_interlude":
			ok = _second_chapter(session) and _read_chapter_letter(session) and session.begin_night(session.progress.day).ok
		"town":
			ok = _second_chapter(session) and _read_chapter_letter(session) and session.travel_to(&"loc_demo_record_office")
		_:
			problems.append("no scenario named %s (%s)" % [scenario, ", ".join(SCENARIOS.keys())])
			return null
	if not ok:
		problems.append("%s could not be prepared through the rules" % scenario)
		return null
	return session


static func _take_on(session: GameSession, case_id: StringName) -> bool:
	if session.visit_stage(case_id) == GameSession.VISIT_ARRIVING and not session.announce_arrival(case_id):
		return false
	return session.seat_visitor(case_id) and session.receive_case(case_id) and session.select_case(case_id)


static func _next_morning(session: GameSession) -> bool:
	var day := session.progress.day
	return session.begin_night(day).ok and session.advance_day(day).ok


## Both inquiries taken on; the first call answered (the note asked for by post);
## the first inquiry resolved on Wednesday: the second chapter.
static func _second_chapter(session: GameSession) -> bool:
	if not _take_on(session, EDITH):
		return false
	var ring := session.next_occurrence(false)
	if ring == null or not session.present_occurrence(ring.id) or not session.complete_call(ring.call, &"carrow_post_arranged"):
		return false
	# Tuesday: the second visitor's inquiry is taken on.
	if not (_next_morning(session) and _take_on(session, HENRY) and _next_morning(session)):
		return false
	# The lamplighter's knock (Tuesday evening) was not answered: it is still to come.
	return _resolve(session, EDITH) and session.story.current_chapter().id == &"chapter_campaign_two"


static func _read_chapter_letter(session: GameSession) -> bool:
	var letter := &"book_campaign_chapter_two_letter"
	return session.take_from_drop_box(letter, false) \
		and session.record_page_viewed(letter, session.content.book(letter).pages[0].id)


static func _resolve(session: GameSession, case_id: StringName) -> bool:
	var content := session.content
	var solution: CaseData.Solution = content.inquiry(case_id).solutions[0]
	for evidence_id in solution.required_evidence:
		var book_id := content.book_of_page(evidence_id)
		if session.in_drop_box(book_id):
			var delivery := content.delivery_of(book_id)
			if delivery != null:
				session.open_parcel(delivery.id)
			session.take_from_drop_box(book_id, false)
		session.record_page_viewed(book_id, evidence_id)
		session.collect_evidence(case_id, evidence_id)
	session.record_map_viewed(solution.map_id)
	session.inspect_pin(solution.map_id, solution.pin_id)
	session.propose_location(case_id, solution.map_id, solution.pin_id)
	if session.is_visitor_away(case_id):
		session.request_return(case_id)
	session.announce_arrival(case_id)
	session.seat_visitor(case_id)
	var submission := session.submit_findings(case_id)
	return submission != null and submission.is_resolved()
