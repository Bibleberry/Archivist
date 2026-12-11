class_name CampaignTests
extends RefCounted
## Build 029 (the great reconciliation): the integrated demonstration campaign
## (content/campaign/library.json) played through one GameSession, the authoritative
## state. Checks every cross-system transition the commission names, at the session
## level, with the game's own rules and save: chapters that govern the story while
## inquiries stay open across them; a telephone call whose outcome conditions a later
## event; a knock at night with a conversation at the door and the exact context
## restored; letters written and replies arriving one or seven mornings later, sealed
## until opened, with effects applied once; an illustrated interlude played as an
## occurrence; a call that rings out and is not lost; the town plan learning places
## from authored predicates; ordinary encounters at places; the weather derived from
## authored rules; the completed-investigation archive; and save, restart and
## migration at every step. Office presentation is checked separately (office suites).

const CAMPAIGN := "res://content/campaign/library.json"
const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"
const ARTHUR := &"case_demo_road_from_egypt"
const ONE := &"chapter_campaign_one"
const TWO := &"chapter_campaign_two"
const THREE := &"chapter_campaign_three"
const CARROW_RINGS := &"occurrence_campaign_carrow_rings"
const LAMPLIGHTER := &"occurrence_campaign_lamplighter"
const SECOND_LETTER := &"occurrence_campaign_second_letter"
const EVENING_ROAD := &"occurrence_campaign_evening_road"
const NIGHT_STATION := &"occurrence_campaign_night_station"
const NIGHT_SOUND := &"occurrence_campaign_night_sound"
const CARROW_CALL := &"call_demo_carrow_followup"
const STATION_CALL := &"call_demo_night_station"
const ASHDOWN_CALL := &"call_demo_outgoing_ashdown"
const ARCHIVE_LETTER := &"req_campaign_survey_notebooks"
const UNIVERSITY_LETTER := &"req_campaign_university_query"
const ARCHIVE_REPLY := &"delivery_campaign_archive_reply"
const UNIVERSITY_REPLY := &"delivery_campaign_university_reply"
const PARISH_NOTE := &"event_campaign_parish_note"
const RECORD := &"loc_demo_record_office"
const HALL := &"loc_demo_market_hall"
const RIVER := &"loc_campaign_river_path"

var t
var _library: LibraryLoader.Result


func _init(runner) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(CAMPAIGN)
	t._check(_library.is_ok(), "the integrated campaign loads with the game's own loader: %s" % "; ".join(_library.errors))
	if not _library.is_ok():
		return
	_test_manifest()
	_test_reachability_credits_integrated_sources()
	_test_walkthrough()
	_test_missed_call_and_callback()
	_test_place_conversation()
	_test_older_save_migrates()
	_test_classic_saves_continue()
	_test_playtest_scenarios()
	_test_private_material_stays_out()
	_test_bookmaker_letter_in_the_campaign()


## Plays a visitor case to resolution with its first solution.
func _solve(session: GameSession, case_id: StringName) -> bool:
	if session.visit_stage(case_id) == GameSession.VISIT_ARRIVING:
		session.announce_arrival(case_id)
	if session.is_at_door(case_id):
		session.seat_visitor(case_id)
	if not session.is_received(case_id):
		session.receive_case(case_id)
	var inquiry := _library.inquiry(case_id)
	var solution: CaseData.Solution = inquiry.solutions[0]
	for evidence_id in solution.required_evidence:
		var book_id := _library.book_of_page(evidence_id)
		if session.in_drop_box(book_id):
			session.open_parcel(_library.delivery_of(book_id).id)
			session.take_from_drop_box(book_id, true)
		session.record_page_viewed(book_id, evidence_id)
		session.collect_evidence(case_id, evidence_id)
	if solution.map_id != &"":
		session.record_map_viewed(solution.map_id)
		session.inspect_pin(solution.map_id, solution.pin_id)
		session.propose_location(case_id, solution.map_id, solution.pin_id)
	# The visitor went home with the question: they are asked back to hear the answer.
	if session.seated_case_id() != case_id:
		session.request_return(case_id)
		session.announce_arrival(case_id)
		session.seat_visitor(case_id)
	return session.submit_findings(case_id).is_resolved()


## Receives a visitor case and sends the visitor home with it open.
func _receive(session: GameSession, case_id: StringName) -> void:
	if session.visit_stage(case_id) == GameSession.VISIT_ARRIVING:
		session.announce_arrival(case_id)
	session.seat_visitor(case_id)
	session.receive_case(case_id)


func _round_trip(session: GameSession) -> GameSession:
	var encoded := SaveCodec.encode(session)
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(encoded)), _library)
	if not decoded.is_ok():
		t._check(false, "a campaign save decodes: %s" % "; ".join(decoded.errors))
		return session
	var restored := GameSession.new(_library, decoded.progress, decoded.workspace)
	t._check(JSON.stringify(SaveCodec.encode(restored)) == JSON.stringify(encoded),
		"day %d %s: the restored session is exactly what was saved" % [session.progress.day, session.phase()])
	return restored


func _night(session: GameSession) -> void:
	session.begin_night(session.progress.day)


func _morning(session: GameSession) -> void:
	session.advance_day(session.progress.day)


func _talk_through(session: GameSession) -> EncounterState.Exit:
	for _step in 40:
		var choices := session.progress.encounters.available_choices()
		var exit: EncounterState.Exit = session.progress.encounters.choose(0) if not choices.is_empty() \
			else session.progress.encounters.advance()
		if exit != null:
			return exit
	return null


func _test_manifest() -> void:
	var lib := _library
	t._check(lib.story != null and lib.story.chapters.size() == 3 and lib.calls.size() == 3 and lib.encounters.size() == 4
		and lib.interludes.size() == 2 and lib.town != null and lib.correspondence != null and lib.weather != null
		and lib.atlas != null and lib.atlas.locations.size() == 3,
		"one manifest carries the story, calls, encounters, interludes, town plan, correspondence, weather and atlas")
	t._check(lib.character(&"char_demo_wilfred_nye") != null and lib.encounter(&"encounter_demo_lamplighter_at_door").person == &"char_demo_wilfred_nye",
		"people met in conversation are library characters: one identity across channels")
	var ids: Array[StringName] = []
	for delivery in lib.deliveries():
		ids.append(delivery.id)
	t._check(ids.has(ARCHIVE_REPLY) and ids.has(UNIVERSITY_REPLY) and ids.has(&"delivery_campaign_chapter_two_letter")
		and ids.has(&"delivery_campaign_parish_note") and ids.has(&"delivery_demo_token_parcel"),
		"event, reply and story packages all come through the one drop box")


func _test_reachability_credits_integrated_sources() -> void:
	# The same campaign without its story, calls and correspondence: the letters only
	# they deliver, and the event only a call's outcome makes possible, are reported.
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CAMPAIGN))
	for key in ["story", "calls", "correspondence"]:
		raw.erase(key)
	var stripped := LibraryLoader.parse_dictionary(raw, "campaign without story")
	t._check(not stripped.is_ok() and t._any_contains(stripped.errors, "book_campaign_archive_reply")
		and t._any_contains(stripped.errors, "nothing sets flag carrow_note_by_post"),
		"without the integrated sources, their letters and the call-conditioned event are reported unreachable")


func _test_walkthrough() -> void:
	var session := GameSession.new(_library)
	t._check(session.story != null and session.story.current_chapter().id == ONE and session.chapter_label() == "The first days",
		"a new game begins in the first chapter")
	t._check(session.expected_arrivals() == [EDITH] and session.next_occurrence() == null,
		"day one: the first visitor is expected; nothing of the story is due yet")
	t._check(session.weather().preset_id == &"clear", "no weather rule holds on the first morning: clear")

	# The first visitor's question is received; the inquiry is open, and the story
	# responds to it (an open-inquiry condition).
	_receive(session, EDITH)
	var ring := session.next_occurrence()
	t._check(ring != null and ring.id == CARROW_RINGS and ring.call == CARROW_CALL,
		"once the inquiry is open the telephone rings with the authored call")
	t._check(session.present_occurrence(CARROW_RINGS) and session.occurrence_showing().id == CARROW_RINGS,
		"the ringing is presented (and would be shown again after a restart)")
	session = _round_trip(session)
	t._check(session.occurrence_showing() != null and session.occurrence_showing().id == CARROW_RINGS,
		"a restart keeps the telephone ringing, not lost and not doubled")
	t._check(session.complete_call(CARROW_CALL, &"carrow_post_arranged") and session.progress.story_flags.get("carrow_note_by_post") == true
		and session.story.state.state_of(CARROW_RINGS) == StoryState.ACKNOWLEDGED and session.is_call_completed(CARROW_CALL),
		"answering and asking for the note by post records the outcome, applies its effect and acknowledges the ring")
	var flags_after := session.progress.story_flags.duplicate()
	t._check(not session.complete_call(CARROW_CALL, &"carrow_visit_arranged") and session.progress.story_flags == flags_after,
		"a call's effects apply once; it cannot be completed again with another outcome")

	# Correspondence: one recipient is known from the start; the other only in chapter two.
	var known: Array[StringName] = []
	for recipient in session.known_recipients():
		known.append(recipient.id)
	t._check(known == [&"rcp_campaign_county_archive"], "only the county archive can be written to in the first chapter")
	t._check(session.draft_letter(ARCHIVE_LETTER) and session.send_letter(ARCHIVE_LETTER)
		and session.awaiting_replies() == [ARCHIVE_LETTER] and not session.send_letter(ARCHIVE_LETTER),
		"a letter is drafted and sent once; it awaits its reply")
	t._check(session.letter_problem(UNIVERSITY_LETTER) != "", "a letter to someone not yet known is refused with a reason")

	# Evening of day one: nothing due (the lamplighter calls from the second evening).
	_night(session)
	t._check(session.next_occurrence() == null and session.drop_box_packages().is_empty(),
		"the first evening is quiet; the reply has not come at once")
	_morning(session)
	session = _round_trip(session)
	var box: Array[StringName] = []
	for delivery in session.drop_box_packages():
		box.append(delivery.id)
	t._check(session.progress.day == 2 and box.has(ARCHIVE_REPLY) and session.letter_status(ARCHIVE_LETTER) == CorrespondenceState.DELIVERED,
		"the next morning the reply is in the drop box, sealed")
	t._check(session.weather().preset_id == &"overcast", "an authored rule makes the second morning overcast")
	t._check(session.take_from_drop_box(&"book_campaign_archive_reply", true)
		and session.record_page_viewed(&"book_campaign_archive_reply", &"page_campaign_archive_reply_1")
		and session.letter_status(ARCHIVE_LETTER) == CorrespondenceState.OPENED and session.progress.story_flags.get("campaign_archive_replied") == true,
		"reading the reply opens it and applies its effect")
	t._check(session.progress.opened_post.count(ARCHIVE_REPLY) == 1
		and session.record_page_viewed(&"book_campaign_archive_reply", &"page_campaign_archive_reply_1")
		and session.progress.opened_post.count(ARCHIVE_REPLY) == 1, "reading it again opens nothing twice")

	# The second inquiry arrives; it stays open across the chapter change.
	_receive(session, HENRY)
	t._check(session.is_open(HENRY), "the second inquiry is open in the first chapter")
	# The second evening: the lamplighter knocks, the player answers from a book.
	_night(session)
	var knock := session.next_occurrence()
	t._check(knock != null and knock.id == LAMPLIGHTER and knock.encounter == &"encounter_demo_lamplighter_at_door",
		"the second evening, someone knocks: the authored door conversation")
	var origin := {"facing": "desk", "open_view": "book", "id": "book_demo_market_daybook", "page": "page_demo_daybook_spring_rains"}
	t._check(session.present_occurrence(LAMPLIGHTER) and session.begin_door_conversation(LAMPLIGHTER, origin) and session.in_conversation(),
		"answering the knock begins the conversation at the door")
	t._check(session.next_occurrence() == null, "nothing else is presented during a conversation")
	session = _round_trip(session)
	t._check(session.in_conversation(), "a restart in the middle of the conversation resumes it")
	var exit := _talk_through(session)
	var back := session.finish_conversation(exit)
	t._check(exit != null and exit.kind == EncounterState.EXIT_ENDED and back == origin
		and session.story.state.state_of(LAMPLIGHTER) == StoryState.ACKNOWLEDGED,
		"the conversation ends, the knock is acknowledged once and the exact reading context is handed back")
	t._check(session.knows_person(&"char_demo_wilfred_nye"), "the lamplighter named himself: the office knows him now")

	# Day three: the first inquiry resolved yesterday? Not yet: the chapter waits for it.
	_morning(session)
	t._check(session.story.current_chapter().id == ONE, "the chapter does not move on by elapsed days alone")
	t._check(_solve(session, EDITH), "the first inquiry is resolved with the authored evidence")
	t._check(session.story.current_chapter().id == TWO and session.progress.story_flags.get("campaign_second_chapter") == true
		and session.is_open(HENRY),
		"its resolution brings the second chapter, from the third day; the second inquiry is still open across it")
	t._check(session.progress.archive_records.has(EDITH) and not session.archive_dossiers().is_empty(),
		"the resolved inquiry is filed in the archive with a snapshot taken at resolution")
	box.clear()
	for delivery in session.drop_box_packages():
		box.append(delivery.id)
	t._check(session.is_event_applied(PARISH_NOTE) and box.has(&"delivery_campaign_parish_note") and box.has(&"delivery_campaign_chapter_two_letter"),
		"the conditional event (asked for by post, and in chapter two) and the chapter's letter both arrive in the drop box")
	t._check(session.take_from_drop_box(&"book_campaign_chapter_two_letter", true)
		and session.record_page_viewed(&"book_campaign_chapter_two_letter", &"page_campaign_chapter_two_letter_1")
		and session.story.state.state_of(SECOND_LETTER) == StoryState.ACKNOWLEDGED,
		"reading the chapter's letter acknowledges its occurrence")
	t._check(session.known_recipients().size() == 2, "the university can be written to in the second chapter")
	t._check(session.draft_letter(UNIVERSITY_LETTER) and session.send_letter(UNIVERSITY_LETTER), "a slow letter goes to the university")
	var sent_on := session.progress.day
	t._check(session.progress.town.is_established(&"loc_town_river_path") == false and session.progress.town.has_source(&"dir_campaign_river_plan"),
		"chapter two hands over a plan that marks the river path")
	t._check(session.transfer_from_plan(&"dir_campaign_river_plan") == [&"loc_town_river_path"] and session.travel_destinations().has(RIVER),
		"copying the mark establishes the river path: it is now a destination")
	t._check(not session.travel_destinations().has(HALL) and session.travel_problem(HALL) != "",
		"the market hall is not yet heard of, so it cannot be visited")

	# The evening of day three: the interlude.
	_night(session)
	var road := session.next_occurrence()
	t._check(road != null and road.id == EVENING_ROAD and road.interlude == &"interlude_demo_evening_road",
		"the second chapter's first evening plays an illustrated interlude")
	var context := {"facing": "desk", "open_view": "", "id": ""}
	t._check(session.present_occurrence(EVENING_ROAD) and session.begin_interlude(road.interlude, context) and session.in_interlude(),
		"the interlude begins, keeping the context")
	session = _round_trip(session)
	t._check(session.in_interlude(), "a restart mid-interlude resumes it")
	for _beat in 40:
		if session.progress.interludes.is_at_last_beat() or not session.progress.interludes.advance():
			break
	t._check(session.finish_interlude() == context and session.story.state.state_of(EVENING_ROAD) == StoryState.ACKNOWLEDGED
		and not session.in_interlude(), "finishing it restores the exact context and acknowledges it once")
	t._check(session.weather().preset_id == &"light_rain", "the second chapter's nights are rainy (authored, independent of the phase rule)")

	# Day four: the night call rings late; nobody answers. Recoverable false: no callback.
	_morning(session)
	_night(session)
	var late := session.next_occurrence()
	t._check(late != null and late.id == NIGHT_STATION, "a day after the interlude, the telephone rings late")
	session.present_occurrence(NIGHT_STATION)
	t._check(session.miss_call(STATION_CALL) and not session.outgoing_calls().any(func(c: TelephoneCallData) -> bool: return c.id == STATION_CALL)
		and session.story.is_held(NIGHT_STATION),
		"the call rings out; it cannot be returned, but it is held to ring again")
	t._check(session.next_occurrence() == null, "it does not ring again in the same evening")
	_morning(session)
	_night(session)
	t._check(session.next_occurrence() != null and session.next_occurrence().id == NIGHT_STATION,
		"the next evening it rings again: an essential call is never lost")
	session.present_occurrence(NIGHT_STATION)
	t._check(session.complete_call(STATION_CALL, &""), "answered the second time")

	# Day six: resolve the second inquiry; the third chapter begins after a day in the second.
	_morning(session)
	t._check(_solve(session, HENRY) and session.story.current_chapter().id == THREE,
		"resolving the second inquiry moves the story to the open-ended third chapter")
	t._check(session.weather().preset_id == &"wind_rain", "the third chapter's office weather is authored")
	_night(session)
	var sound := session.next_occurrence()
	t._check(sound != null and sound.id == NIGHT_SOUND and sound.audio == &"cue_sfx_door_latch" and sound.optional,
		"at night in the third chapter an optional sound is offered with its cue")
	session.present_occurrence(NIGHT_SOUND)
	t._check(session.let_occurrence_pass(NIGHT_SOUND), "an optional sound may be let pass")

	# The university replies seven mornings after the letter was sent.
	for _day in 10:
		if session.progress.day >= sent_on + 6:
			break
		_morning(session)
	t._check(session.letter_status(UNIVERSITY_LETTER) == CorrespondenceState.SENT, "six mornings on, the slow reply has not come")
	_morning(session)
	t._check(session.letter_status(UNIVERSITY_LETTER) == CorrespondenceState.DELIVERED
		and session.drop_box_packages().any(func(d: DeliveryData) -> bool: return d.id == UNIVERSITY_REPLY),
		"on the seventh morning it arrives, as a sealed parcel")
	t._check(session.open_parcel(UNIVERSITY_REPLY) and session.letter_status(UNIVERSITY_LETTER) == CorrespondenceState.OPENED,
		"opening the parcel opens the reply")
	var final := _round_trip(session)
	t._check(final.story.current_chapter().id == THREE and final.is_resolved(EDITH) and final.is_resolved(HENRY),
		"the whole campaign state survives a restart")


func _test_missed_call_and_callback() -> void:
	var session := GameSession.new(_library)
	_receive(session, EDITH)
	session.present_occurrence(CARROW_RINGS)
	t._check(session.miss_call(CARROW_CALL) and session.outgoing_calls().any(func(c: TelephoneCallData) -> bool: return c.id == CARROW_CALL),
		"a missed call that may be returned is offered in the directory")
	session = _round_trip(session)
	t._check(session.progress.calls_missed == [CARROW_CALL], "the missed call survives a restart")
	t._check(session.complete_call(CARROW_CALL, &"carrow_visit_arranged") and session.story.state.state_of(CARROW_RINGS) == StoryState.ACKNOWLEDGED
		and not session.progress.story_flags.has("carrow_note_by_post") and session.progress.calls_missed.is_empty(),
		"returning it completes it; the other outcome's effect does not apply")
	_night(session)
	_morning(session)
	_night(session)
	_morning(session)
	t._check(not session.is_event_applied(PARISH_NOTE), "the conditional event does not happen when its condition never held")
	var ashdown := session.outgoing_calls().any(func(c: TelephoneCallData) -> bool: return c.id == ASHDOWN_CALL)
	t._check(not ashdown, "an outgoing call to someone not yet known is not offered")


func _test_place_conversation() -> void:
	var session := GameSession.new(_library)
	session.progress.story_flags["travel_market_hall_known"] = true
	session._act()
	t._check(session.progress.town.is_heard_of(&"loc_town_market_hall") and session.progress.town.has_source(&"dir_campaign_clerk_spoken"),
		"hearing of the market hall (an authored flag) brings the clerk's directions")
	t._check(not session.travel_destinations().has(HALL), "heard of, but not yet located: not a destination")
	t._check(session.locate_on_plan(&"loc_town_market_hall", Vector2(0.765, 0.27)) == TownKnowledge.Attempt.ESTABLISHED
		and session.travel_destinations().has(HALL), "found on the plan, it can be visited")
	t._check(session.travel_to(HALL) and session.weather().preset_id == &"clear", "at the market hall: its own weather")
	var origin := {"location": String(HALL), "viewpoint": "vp_demo_market_hall_square"}
	t._check(session.feature_encounter(&"feat_campaign_apple_stall") != null
		and session.begin_place_conversation(&"feat_campaign_apple_stall", origin), "an ordinary person at a place can be spoken with")
	var exit := _talk_through(session)
	t._check(session.finish_conversation(exit) == origin and not session.progress.heard_information.is_empty(),
		"the conversation ends where it began, and what was heard is kept for the journal")
	t._check(session.is_conversation_over(&"feat_campaign_apple_stall") and not session.begin_place_conversation(&"feat_campaign_apple_stall", origin),
		"a conversation that is not repeatable is not begun again")
	session.travel_to(AtlasLoader.HOME_ID)
	t._check(session.travel_to(RIVER) == false, "the river path is not known yet")


func _test_older_save_migrates() -> void:
	# A version 13 save of the campaign (written before the integrated sections)
	# migrates deliberately: empty integrated sections, then the story's first checkpoint.
	var session := GameSession.new(_library)
	var encoded := SaveCodec.encode(session)
	encoded["save_version"] = 13
	for key in ["story", "delivered_packages", "opened_post", "correspondence", "calls", "encounters", "interludes", "town",
			"archive_records", "heard_information"]:
		(encoded["progress"] as Dictionary).erase(key)
	encoded.erase("journal")
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(encoded)), _library)
	t._check(decoded.is_ok(), "a version 13 campaign save migrates: %s" % "; ".join(decoded.errors))
	if decoded.is_ok():
		var restored := GameSession.new(_library, decoded.progress, decoded.workspace)
		t._check(restored.story.current_chapter().id == ONE and restored.progress.town != null,
			"after migration the story begins and the town is known as authored")


func _test_classic_saves_continue() -> void:
	# The game's title plays the campaign; it declares that it continues the classic
	# demonstration library, so a player's earlier slots open in it (any accepted save
	# version: here the Build 013 playtest fixture, save version 11 era).
	t._check(_library.succeeds == [&"library_demo_office"] and ArchivistApp.game_library_path == CAMPAIGN,
		"the title plays the campaign, which continues the classic library")
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/playtest_build013.json"))
	var decoded := SaveCodec.decode(raw, _library)
	t._check(decoded.is_ok() and decoded.migrated_from_library == &"library_demo_office" and decoded.migrated_from > 0,
		"a classic save opens in the campaign, migrated deliberately: %s" % "; ".join(decoded.errors))
	if decoded.is_ok():
		var session := GameSession.new(_library, decoded.progress, decoded.workspace)
		var encoded := SaveCodec.encode(session)
		t._check(encoded["library_id"] == "library_campaign_demo" and session.story != null and session.progress.town != null
			and session.progress.day == decoded.progress.day,
			"it is written back as a campaign save, its progress kept, the story and town begun")
	var classic := LibraryLoader.load_file("res://content/library.json")
	var tried := 0
	var refused: PackedStringArray = []
	for file in DirAccess.get_files_at("res://tests/fixtures"):
		if not (file.begins_with("save_build") or file.begins_with("playtest_build")) or not file.ends_with(".json"):
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/" + file))
		if not data is Dictionary or not SaveCodec.decode((data as Dictionary).duplicate(true), classic).is_ok():
			continue  # a fixture the classic library itself refuses (by design) is not a carried-over save
		tried += 1
		var carried := SaveCodec.decode(data, _library)
		if not carried.is_ok():
			refused.append("%s: %s" % [file, "; ".join(carried.errors)])
	t._check(tried >= 20 and refused.is_empty(),
		"every accepted historical save fixture (%d) opens in the campaign: %s" % [tried, " | ".join(refused)])
	var other: Dictionary = (raw as Dictionary).duplicate(true)
	other["library_id"] = "library_somebody_else"
	t._check(SaveCodec.decode(other, _library).status == SaveCodec.Status.OTHER_CONTENT,
		"a save of unrelated content is still refused")
	var bad := LibraryLoader.parse_dictionary({"schema_version": 1, "id": "library_x", "succeeds": ["library_x", 3], "books": [], "maps": []}, "inline")
	t._check(bad.errors.size() >= 2, "succeeds must name other libraries")


func _test_playtest_scenarios() -> void:
	# The prepared moments (tools/make_playtest_campaign.gd) are built by the rules and
	# survive a save round trip; each opens on what it promises.
	var expected := {
		"first_morning": [&"", ONE],
		"telephone": [&"occurrence_campaign_carrow_rings", ONE],
		"evening_knock": [&"occurrence_campaign_lamplighter", ONE],
		"second_chapter": [&"", TWO],
		"evening_interlude": [&"occurrence_campaign_lamplighter", TWO],
		"town": [&"", TWO],
	}
	t._check(expected.keys() == CampaignPlaytest.SCENARIOS.keys(), "every prepared moment is checked")
	for scenario: String in CampaignPlaytest.SCENARIOS:
		var problems: PackedStringArray = []
		var built := CampaignPlaytest.build(scenario, _library, problems)
		t._check(built != null, "%s is prepared through the rules: %s" % [scenario, "; ".join(problems)])
		if built == null:
			continue
		var session := _round_trip(built)
		var next := session.next_occurrence(false) if session != null else null
		t._check(session != null and (next.id if next else &"") == expected[scenario][0]
			and session.story.current_chapter().id == expected[scenario][1],
			"%s opens on what it promises (next: %s)" % [scenario, next.id if next else &"nothing"])
		t._check(CampaignPlaytest.path_for(scenario).begins_with("user://playtest_campaign/")
			and not CampaignPlaytest.path_for(scenario).contains("save_slot"), "%s is written outside the title's slots" % scenario)
	var session := _round_trip(CampaignPlaytest.build("evening_interlude", _library, PackedStringArray()))
	session.present_occurrence(&"occurrence_campaign_lamplighter")
	session.story.hold(&"occurrence_campaign_lamplighter")
	var road := session.next_occurrence(false)
	t._check(road != null and road.id == EVENING_ROAD, "with the knock put off, the interlude comes next")
	var town := _round_trip(CampaignPlaytest.build("town", _library, PackedStringArray()))
	t._check(town.location_id() == &"loc_demo_record_office" and town.progress.town.has_source(&"dir_campaign_river_plan"),
		"the town moment is at the record office with the river plan in hand")


func _test_private_material_stays_out() -> void:
	# Private workspaces and studio exports are never tracked and never shipped.
	var ignored := FileAccess.get_file_as_string("res://.gitignore")
	t._check(ignored.contains("/private/") and ignored.contains("/studio_playtest/") and ignored.contains("/assets/bookmaker_trial/"),
		"Git ignores the private workspace, studio exports and Bookmaker trials")
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	var excluded := true
	for section in presets.split("[preset."):
		if section.contains("exclude_filter="):
			var line := section.substr(section.find("exclude_filter="))
			line = line.substr(0, line.find("\n"))
			excluded = excluded and line.contains("private/*") and line.contains("studio_playtest/*") and line.contains("tests/*")
	t._check(excluded, "every export preset excludes the private workspace, studio exports and tests")


func _test_bookmaker_letter_in_the_campaign() -> void:
	# Authoring to game: a letter written with the Bookmaker's own draft model, exported
	# as the game reads it, joins the campaign's library and is delivered by a story
	# occurrence; the game delivers it, sealed, and reading it takes the occurrence in.
	# Staged where authoring tools stage for the game: studio_playtest/ (ignored by Git,
	# by the editor's import (.gdignore) and by exports), removed afterwards.
	var folder := "res://studio_playtest/test_bookmaker_campaign/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	FileAccess.open(folder + ".gdignore", FileAccess.WRITE).close()
	var draft := BookmakerDraft.create("letter", "campaign_bookmaker_note", "A note from the lending library")
	draft.set_field("author", "The lending library (synthetic)")
	draft.set_field("unlocked_by_default", false)
	draft.set_page_field(0, "heading", "Overdue")
	draft.set_page_field(0, "body", "A synthetic placeholder letter written in the Bookmaker for the integrated campaign.")
	var book_path := folder + "book_campaign_bookmaker_note.json"
	var file := FileAccess.open(book_path, FileAccess.WRITE)
	file.store_string(draft.export_text())
	file.close()
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CAMPAIGN))
	(manifest["books"] as Array).append({"id": draft.doc_id(), "path": book_path})
	var story: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(String(manifest["story"]["path"])))
	(story["occurrences"] as Array).append({
		"id": "occurrence_campaign_bookmaker_note", "chapter": "chapter_campaign_one", "condition": {"min_day": 2},
		"presentation": {"kind": "correspondence", "cue": "A letter is in the drop box.",
			"delivery": {"id": "delivery_campaign_bookmaker_note", "kind": "letter", "label": "A letter from the lending library",
				"contents": [draft.doc_id()]}},
		"text": {"heading": "A letter from the lending library", "body": "Synthetic placeholder."},
	})
	var story_path := folder + "story_campaign_demo.json"
	file = FileAccess.open(story_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(story, "\t"))
	file.close()
	manifest["story"]["path"] = story_path
	var library := LibraryLoader.parse_dictionary(manifest, "bookmaker campaign")
	for name in [".gdignore", "book_campaign_bookmaker_note.json", "story_campaign_demo.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder + name))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
	t._check(library.is_ok() and library.book(draft.doc_id()) != null,
		"the Bookmaker's letter joins the campaign library, checked by the game's loaders: %s" % "; ".join(library.errors))
	if not library.is_ok():
		return
	var session := GameSession.new(library)
	t._check(not session.is_available(draft.doc_id()), "on the first day it has not come")
	session.begin_night(1)
	session.advance_day(1)
	var page_id: StringName = library.book(draft.doc_id()).pages[0].id
	t._check(session.in_drop_box(draft.doc_id()) and session.take_from_drop_box(draft.doc_id(), false)
		and session.record_page_viewed(draft.doc_id(), page_id)
		and session.story.state.state_of(&"occurrence_campaign_bookmaker_note") == StoryState.ACKNOWLEDGED,
		"the next morning it is in the drop box; reading it takes the occurrence in")
