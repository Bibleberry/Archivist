class_name DayNightTests
extends RefCounted
## Build 013 (the living day): the phase of the day as an authoritative session fact.
## Rules: the evening and the morning as the only transitions, refused when stale,
## repeated or with a visitor seated, never requiring an inquiry; nobody received at
## night; visitors at the door asked back for the morning in their order; telephoned
## and deferred visitors coming in the morning; arrivals neither dropped nor doubled;
## workspace state kept across phases; phase predicates; the demo night event exactly
## once, also across restarts; repeated transitions. Saves: version 12, the pure
## migration of version 10, refusal of impossible night saves. Reachability with phase
## predicates. Office: the calendar's evening and morning, the room's light (daylight,
## late afternoon, lamplight) beneath every reader, no arrival at night, a restart at
## night, reduced motion. Office checks use real clicks; they cannot prove how the light
## looks or feels on a device.

const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"
const HANDLING := &"book_demo_handling_old_books"
const DAYBOOK := &"book_demo_market_daybook"
const NIGHT_NOTE := &"book_demo_night_note"
const NIGHT_EVENT := &"event_demo_night_note"
const DAY := ProgressState.PHASE_DAY
const NIGHT := ProgressState.PHASE_NIGHT

var t
var _library: LibraryLoader.Result


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(t.LIBRARY)
	_test_lifecycle()
	_test_consultation_not_interrupted()
	_test_door_at_evening()
	_test_telephone_at_night()
	_test_workspace_kept()
	_test_night_event_once()
	_test_phase_predicates()
	_test_repeated_transitions()
	_test_saves()
	_test_reachability()
	await _test_office_evening_and_morning()
	await _test_office_restart_at_night()


func _fresh() -> GameSession:
	return GameSession.new(_library)


## Day `day`, in daytime, by the ordinary route (through each evening).
func _to_day(session: GameSession, day: int) -> void:
	while session.progress.day < day:
		if not session.is_night():
			session.begin_night(session.progress.day)
		session.advance_day(session.progress.day)


# --- Rules -------------------------------------------------------------------------------

func _test_lifecycle() -> void:
	var session := _fresh()
	t._check(session.phase() == DAY and not session.is_night() and session.progress.day == 1, "a new game starts on day 1, in daytime")
	var changes: Array[StringName] = []
	session.phase_changed.connect(func(phase: StringName) -> void: changes.append(phase))
	t._check(not session.begin_night(0).ok and not session.begin_night(2).ok and session.phase() == DAY,
		"the evening of a day that is not today is refused")
	var open_before := session.open_case_ids()
	var evening := session.begin_night(1)
	t._check(evening.ok and evening.day == 1 and evening.phase == NIGHT and session.is_night() and session.progress.day == 1,
		"the evening begins on the same day, whatever the inquiries (none received yet)")
	t._check(not session.begin_night(1).ok and session.is_night(), "a repeated evening request changes nothing")
	t._check(session.next_arrival() == &"" and not session.announce_arrival(EDITH) and session.visit_stage(EDITH) == ProgressState.VISIT_ARRIVING,
		"at night nobody is announced; the expected visitor stays expected")
	var morning := session.advance_day(1)
	t._check(morning.ok and morning.day == 2 and morning.phase == DAY and not session.is_night(), "the morning begins the next day, in daytime")
	t._check(not session.advance_day(1).ok and session.progress.day == 2, "a stale morning request changes nothing")
	t._check(changes == [NIGHT, DAY], "the phase change is signalled once each way")
	t._check(session.next_arrival() == EDITH and session.expected_arrivals() == [EDITH, HENRY],
		"in the morning the visitor expected overnight comes first, then the new one")
	t._check(session.open_case_ids() == open_before, "no inquiry changed")
	# The legacy direct advance from daytime still works (skipping the night).
	var direct := session.advance_day(2)
	t._check(direct.ok and session.progress.day == 3 and session.phase() == DAY and not session.is_event_applied(NIGHT_EVENT),
		"advancing straight from daytime passes no night, so no night event")


func _test_consultation_not_interrupted() -> void:
	var session := _fresh()
	session.announce_arrival(EDITH)
	session.seat_visitor(EDITH)
	t._check(not session.can_begin_night() and not session.begin_night(1).ok and session.visit_stage(EDITH) == ProgressState.VISIT_SEATED
		and session.phase() == DAY, "the evening never interrupts a consultation")
	session.receive_case(EDITH)
	t._check(session.can_begin_night() and session.begin_night(1).ok and session.is_open(EDITH),
		"once the visitor has gone, the evening begins with the inquiry still open")
	t._check(session.request_return(EDITH) == GameSession.ReturnRequest.REQUESTED and session.next_arrival() == &"",
		"a visitor telephoned at night is expected, not announced")
	session.advance_day(1)
	t._check(session.next_arrival() == EDITH and session.announce_arrival(EDITH) and session.seat_visitor(EDITH),
		"and comes in the morning, to be seated as usual")


func _test_door_at_evening() -> void:
	var session := _fresh()
	session.advance_day(1)  # day 2: Edith and Henry expected (straight, as before Build 013)
	session.announce_arrival(EDITH)
	session.announce_arrival(HENRY)
	session.workspace.open_view = WorkspaceState.VIEW_DOORWAY
	session.workspace.open_view_id = HENRY
	var contacts := session.known_contacts()
	var evening := session.begin_night(2)
	var asked: Array[StringName] = []
	for inquiry in evening.asked_back_in_morning:
		asked.append(inquiry.id)
	t._check(evening.ok and asked == [EDITH, HENRY] and session.visitors_at_door().is_empty()
		and session.expected_arrivals() == [EDITH, HENRY], "visitors at the door are asked back for the morning, in their order")
	t._check(session.known_contacts() == contacts and session.progress.deferred_cases.is_empty() and not session.is_received(EDITH),
		"being asked back is not a deferral: no contact or inquiry changes")
	t._check(session.workspace.open_view == WorkspaceState.VIEW_NONE, "a doorway view of them is closed")
	session.advance_day(2)
	var knocked: Array[StringName] = []
	while session.next_arrival() != &"":
		var next := session.next_arrival()
		t._check(session.announce_arrival(next) and not session.announce_arrival(next), "each knocks once (%s)" % next)
		knocked.append(next)
	t._check(knocked == [EDITH, HENRY] and session.visitors_at_door().size() == 2, "in the morning both knock again, once each, none lost")

	# A deferred visitor telephoned at night comes in the morning, still unreceived.
	var other := _fresh()
	other.announce_arrival(EDITH)
	other.defer_at_door(EDITH)
	other.begin_night(1)
	t._check(other.request_visit(EDITH) == GameSession.ReturnRequest.REQUESTED and other.request_visit(EDITH) == GameSession.ReturnRequest.ALREADY_EXPECTED
		and other.next_arrival() == &"" and other.is_deferred(EDITH), "a deferred visitor telephoned at night is expected once, not yet heard")
	other.advance_day(1)
	t._check(other.next_arrival() == EDITH, "and comes in the morning")


func _test_telephone_at_night() -> void:
	var session := _fresh()
	t.take_on(session, EDITH)
	session.begin_night(1)
	t._check(session.request_return(EDITH) == GameSession.ReturnRequest.REQUESTED
		and session.request_return(EDITH) == GameSession.ReturnRequest.ALREADY_EXPECTED, "a repeated call at night is harmless")
	var encoded := SaveCodec.encode(session)
	var restored := SaveCodec.decode(JSON.parse_string(JSON.stringify(encoded)), _library)
	t._check(restored.is_ok() and restored.progress.phase == NIGHT and restored.progress.visits.get(EDITH) == ProgressState.VISIT_ARRIVING,
		"the callback survives a save at night: %s" % "; ".join(restored.errors))


func _test_workspace_kept() -> void:
	var session := _fresh()
	session.turn_to(OfficeRoom.BOARD)
	session.move_on_desk(HANDLING, Vector2(0.3, 0.6))
	session.set_open_view(WorkspaceState.VIEW_BOOK, HANDLING)
	var workspace_before := JSON.stringify(SaveCodec.encode(session)["workspace"])
	t._check(session.begin_night(1).ok, "the evening may begin with a book open at the board (from the session's side)")
	t._check(JSON.stringify(SaveCodec.encode(session)["workspace"]) == workspace_before,
		"the desk, open view, facing, reading positions and findings are unchanged by the evening")
	session.advance_day(1)
	t._check(JSON.stringify(SaveCodec.encode(session)["workspace"]) == workspace_before, "and by the morning")


func _test_night_event_once() -> void:
	var session := _fresh()
	_to_day(session, 2)
	var evening2 := session.begin_night(2)
	t._check(evening2.events.is_empty() and not session.is_available(NIGHT_NOTE), "the demo night event does not happen before day 3")
	session.advance_day(2)
	t._check(not session.is_event_applied(NIGHT_EVENT), "nor on the morning of day 3")
	var evening3 := session.begin_night(3)
	t._check(evening3.events.size() == 1 and evening3.events[0].id == NIGHT_EVENT and session.is_available(NIGHT_NOTE)
		and session.is_unread(NIGHT_NOTE) and session.home_storage(NIGHT_NOTE) == BookData.STORAGE_CORRESPONDENCE
		and not session.is_on_desk(NIGHT_NOTE) and session.progress.story_flags.get("demo_night_note_arrived") == true,
		"on the evening of day 3 a note arrives: unread, in the tray, once")
	var restored := SaveCodec.decode(JSON.parse_string(JSON.stringify(SaveCodec.encode(session))), _library)
	var again := GameSession.new(_library, restored.progress, restored.workspace)
	t._check(restored.is_ok() and again.initial_events.is_empty() and again.is_night()
		and again.progress.applied_events.count(NIGHT_EVENT) == 1 and not again.started_with_changes(),
		"a restart at night neither repeats nor loses it")
	again.advance_day(3)
	var evening4 := again.begin_night(4)
	t._check(evening4.ok and evening4.events.is_empty() and again.progress.applied_events.count(NIGHT_EVENT) == 1,
		"later evenings are quiet: it happens exactly once")
	# Skipping the evening of day 3 does not lose it: the next evening brings it.
	var skipper := _fresh()
	_to_day(skipper, 3)
	skipper.advance_day(3)
	t._check(not skipper.is_event_applied(NIGHT_EVENT) and skipper.begin_night(4).events.size() == 1,
		"if an evening is skipped, the next evening brings it")
	# Unresolved inquiries never hold the night back.
	t._check(skipper.open_case_ids().is_empty() and skipper.is_night(), "no inquiry needs to be received or resolved for any of this")


func _test_phase_predicates() -> void:
	var errors: PackedStringArray = []
	var night := Availability.parse({"min_day": 2, "phase": "night"}, "availability", errors)
	t._check(errors.is_empty() and night.phase == NIGHT and night.describe().contains("at night"), "a predicate may name the night")
	var progress := ProgressState.new()
	progress.day = 2
	t._check(not night.holds(progress), "a night predicate does not hold in daytime")
	progress.phase = NIGHT
	t._check(night.holds(progress) and night.could_have_held(2, []), "it holds at night, and saved history is checked without the phase")
	for bad: Variant in ["dusk", 1, null, ""]:
		var problems: PackedStringArray = []
		t._check(Availability.parse({"phase": bad}, "availability", problems) == null and problems.size() == 1,
			"phase %s is refused" % JSON.stringify(bad))
	var day_only := Availability.parse({"phase": "day"}, "availability", errors)
	t._check(day_only.holds_for(1, [], {}, DAY) and not day_only.holds_for(1, [], {}, NIGHT) and day_only.holds_for(1, [], {}),
		"a daytime predicate, and an unknown phase matching either")


func _test_repeated_transitions() -> void:
	var session := _fresh()
	var saves: Array[int] = [0]
	session.changed.connect(func() -> void: saves[0] += 1)
	for i in 12:
		t._check(session.begin_night(session.progress.day).ok and not session.begin_night(session.progress.day).ok, "evening %d once" % (i + 1))
		var day := session.progress.day
		t._check(session.advance_day(day).ok and not session.advance_day(day).ok and session.progress.day == day + 1, "morning %d once" % (i + 1))
	t._check(session.progress.day == 13 and saves[0] == 24 and session.progress.applied_events.count(NIGHT_EVENT) == 1,
		"twelve days and nights: one change each, every event at most once")
	var ids: Array[StringName] = []
	for case_id: StringName in session.progress.visits:
		ids.append(case_id)
	var unique := {}
	for case_id in ids:
		unique[case_id] = true
	t._check(unique.size() == ids.size() and session.visitors_at_door().is_empty(), "no visit is doubled, and nobody was left at a door overnight")


# --- Saves -------------------------------------------------------------------------------

func _test_saves() -> void:
	var session := _fresh()
	session.begin_night(1)
	var encoded := SaveCodec.encode(session)
	t._check(SaveCodec.SAVE_VERSION == 12 and encoded["save_version"] == 12 and encoded["progress"]["phase"] == "night",
		"version 12 records the phase")
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(encoded)), _library)
	t._check(decoded.is_ok() and decoded.progress.phase == NIGHT and decoded.migrated_from == 0, "and reads it back")

	var v10: Dictionary = JSON.parse_string(JSON.stringify(SaveCodec.encode(_fresh())))
	v10 = t.without_build014(v10)
	v10["save_version"] = 10
	v10["progress"].erase("phase")
	var original := JSON.stringify(v10)
	var migrated := SaveCodec.migrate_v10(v10)
	t._check(JSON.stringify(v10) == original and JSON.stringify(SaveCodec.migrate_v10(v10)) == JSON.stringify(migrated)
		and migrated["save_version"] == 11 and migrated["progress"]["phase"] == "day", "migration from version 10 is pure, deterministic, and adds daytime")
	var expected: Dictionary = JSON.parse_string(original)
	expected["save_version"] = 11
	expected["progress"]["phase"] = "day"
	t._check(migrated == expected, "and changes nothing else")
	var from10 := SaveCodec.decode(JSON.parse_string(original), _library)
	t._check(from10.is_ok() and from10.migrated_from == 10 and from10.progress.phase == DAY, "a version 10 save loads in daytime")
	var playtest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/playtest_build012.json"))
	var from_playtest := SaveCodec.decode(playtest, _library)
	t._check(from_playtest.is_ok() and from_playtest.progress.phase == DAY, "the real Build 012 playtest save loads in daytime")
	var build013: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/playtest_build013.json"))
	var from_build013 := SaveCodec.decode(build013, _library) if build013 is Dictionary else null
	t._check(from_build013 != null and from_build013.is_ok() and from_build013.migrated_from == 11
		and from_build013.progress.phase == DAY and from_build013.workspace.desk.all(func(entry: WorkspaceState.DeskEntry) -> bool:
			return entry.under == &""),
		"the real Build 013 version 11 save gains empty pile links and keeps daytime")

	var cases := {
		"an unknown phase": func(data: Dictionary) -> void: data["progress"]["phase"] = "dusk",
		"no phase in a version 12 save": func(data: Dictionary) -> void: data["progress"].erase("phase"),
		"a visitor at the door at night": func(data: Dictionary) -> void:
			data["progress"]["phase"] = "night"
			data["progress"]["visits"] = [{"case_id": String(EDITH), "stage": "at_door"}],
		"a visitor seated at night": func(data: Dictionary) -> void:
			data["progress"]["phase"] = "night"
			data["progress"]["visits"] = [{"case_id": String(EDITH), "stage": "seated"}],
	}
	for label: String in cases:
		var mutated: Dictionary = JSON.parse_string(JSON.stringify(SaveCodec.encode(_fresh())))
		(cases[label] as Callable).call(mutated)
		var result := SaveCodec.decode(mutated, _library)
		t._check(result.status == SaveCodec.Status.INVALID and result.progress == null, "a save with %s is refused (%s)" % [label, "; ".join(result.errors)])


func _test_reachability() -> void:
	t._check(_library.is_ok() and ProgressionCheck.run(_library).is_empty(), "the demo library, with its night event, is fully reachable")
	var library := LibraryLoader.Result.new()
	library.library_id = &"library_test_night"
	for book in _library.books:
		library.books.append(book)
		library._index_book(book)
	library.maps.append_array(_library.maps)
	library.characters.append_array(_library.characters)
	for data: Dictionary in [
		{"schema_version": 1, "id": "event_test_dusk", "availability": {"phase": "night"}, "effects": {"set_flags": {"dusk": true}}},
		{"schema_version": 1, "id": "event_test_after", "availability": {"required_flags": {"dusk": true}, "phase": "day"},
			"effects": {"unlock_items": [String(NIGHT_NOTE)]}},
	]:
		var loaded := EventLoader.parse_dictionary(data, "fixture.json")
		t._check(loaded.is_ok(), "a phase event loads: %s" % "; ".join(loaded.errors))
		if loaded.is_ok():
			library.events.append(loaded.event)
	var errors := ProgressionCheck.run(library)
	t._check(not "\n".join(errors).contains("event_test"),
		"a night event, and a day event that needs it, are reachable: %s" % "; ".join(errors))


# --- Office ------------------------------------------------------------------------------

func _test_office_evening_and_morning() -> void:
	var path: String = t.save_slot("day_night")
	var office: HistorianOffice = await t._new_office(path)
	var session := office.session
	t._check(office.light_look() == OfficeLight.DAYLIGHT and office.office_window.light == &"daylight", "the first morning is in daylight")
	var light := office.office_light
	t._check(light.mouse_filter == Control.MOUSE_FILTER_IGNORE and light.get_index() < office.reader.get_index()
		and light.get_index() < office.calendar_view.get_index() and light.get_index() > office.board.get_index(),
		"the light lies over the room and board, beneath every view, and takes no input")
	# Edith arrives, is seen and her question taken on; nobody else comes on day 1.
	t._check(await t.arrive_all(office) == 1, "Edith knocks")
	session.seat_visitor(EDITH)
	session.receive_case(EDITH)
	office._render_room()
	await t._frames(1)
	t._check(session.is_day_quiet() and office.light_look() == OfficeLight.LATE_AFTERNOON and office.office_window.light == &"late_afternoon",
		"with nobody left to come, the light turns to late afternoon")
	t._click(t._centre(office.calendar))
	await t._frames(2)
	var view := office.calendar_view
	t._check(view.is_open() and view.text().contains("The day's callers have come and gone") and view.text().contains("open inquiry stay open"),
		"the calendar suggests the evening, and says the open inquiry stays open")
	t._click(t._centre(view.advance_button()))
	await t._frames(1)
	t._check(session.is_night() and view.text().contains("lamp is lit") and view.text().contains("Nobody will knock tonight")
		and office.light_look() == OfficeLight.LAMPLIGHT and light.is_lamp_lit() and office.office_window.light == &"lamplight"
		and light.shade_color().a > 0.3, "the evening: lamplight, at once with reduced motion")
	view.close()
	await t._frames(1)
	# Study at night: the board is lit by the lamp; readers keep their own look.
	await t._frames(1)
	office.open_board()
	await t._frames(1)
	t._check(light.shade_color() == OfficeLight.BOARD_SHADE, "at the board the lamp is overhead: darkened least")
	office.open_book(HANDLING)
	await t._frames(1)
	t._check(office.reader.is_open() and office.reader.modulate == Color.WHITE and office.reader.get_index() > light.get_index(),
		"a book opened at night is drawn above the light, unchanged")
	office.reader.close()
	await t.back_to_chair(office)
	# Nobody is presented at night, even when telephoned.
	session.request_return(EDITH)
	t._check(office.arrivals.advance(1000.0) == &"" and not office.office_window.is_passer_visible() and session.visitors_at_door().is_empty(),
		"at night nobody passes the window or knocks, even when telephoned")
	t._check(office.calendar.tooltip_text.contains("evening"), "the calendar says it is evening")
	# The morning.
	t._click(t._centre(office.calendar))
	await t._frames(2)
	t._check(view.is_night_confirm(), "at night the calendar offers the next day")
	t._click(t._centre(view.advance_button()))
	await t._frames(1)
	view.close()
	await t._frames(1)
	t._check(session.progress.day == 2 and not session.is_night() and office.light_look() == OfficeLight.DAYLIGHT and not light.is_lamp_lit(),
		"day 2 begins in daylight")
	t._check(await t.arrive_all(office) == 2 and _ids(session.visitors_at_door()) == [EDITH, HENRY],
		"in the morning arrivals resume: the visitor telephoned overnight first, then the new one")
	await t._free(office)


func _test_office_restart_at_night() -> void:
	var path: String = t.save_slot("night_restart")
	var session := _fresh()
	_to_day(session, 3)
	session.begin_night(3)
	session.retrieve_to_desk(NIGHT_NOTE)
	session.turn_to(OfficeRoom.BOARD)
	t._check(session.set_open_view(WorkspaceState.VIEW_BOOK, NIGHT_NOTE), "the night's note can be read at the board")
	_write(path, JSON.stringify(SaveCodec.encode(session)))
	var office: HistorianOffice = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.session.is_night() and office.reader.is_open()
		and office.light_look() == OfficeLight.LAMPLIGHT and office.office_light.shade_color() == OfficeLight.BOARD_SHADE,
		"a restart at night reopens the note being read over the lamplit board")
	t._check(office.session.progress.applied_events.count(NIGHT_EVENT) == 1 and office.arrivals.advance(1000.0) == &"",
		"nothing is delivered again, and nobody arrives")
	office.reader.close()
	await t._frames(2)
	var written: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	t._check(written is Dictionary and written["progress"]["phase"] == "night", "the next save is still at night")
	await t._free(office)


func _ids(cases: Array[CaseData]) -> Array[StringName]:
	var ids: Array[StringName] = []
	for inquiry in cases:
		ids.append(inquiry.id)
	return ids


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
