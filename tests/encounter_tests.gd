class_name HumanEncounterTests
extends RefCounted
## Checks for the human encounter (issue #16): the doorway (answering is not inviting,
## inviting is not receiving), deferral before receipt with a contact left behind,
## first consultations arranged by telephone, the visitor seated in the office's own
## chair beside the consultation, one character definition drawn in every view, the
## gentle fade (presentation only), save version 4 with the Build 005 migration, and
## restarts in the new states. Run from tests/run_tests.gd, whose helpers (`t`) push
## input, count checks and provide isolated save slots under user://test_runs.

const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"
const EDITH_VISITOR := &"char_demo_edith_carrow"
const HENRY_VISITOR := &"char_demo_henry_ashdown"
## The Bible inquiry's visitor, first expected on day 4.
const ARTHUR := &"case_demo_road_from_egypt"
const DAYBOOK := &"book_demo_market_daybook"
const SURVEY := &"book_demo_valley_survey_notebook"
const MAPS_BOOK := &"book_demo_reading_old_maps"
const HANDLING := &"book_demo_handling_old_books"
const LETTER := &"book_demo_professor_letter"
const CARROW_LETTER := &"book_demo_carrow_letter"
const MAP_ID := &"map_demo_valley"
const P_SPRING := &"page_demo_daybook_spring_rains"
const P_RETURN := &"page_demo_survey_return"
const P_LAKE := &"page_demo_survey_lake"
const P_FAIR := &"page_demo_daybook_autumn_fair"
const P_ODDMENTS := &"page_demo_professor_letter_oddments"
const FORD := &"loc_demo_north_ford"
const TOWER := &"loc_demo_watchtower"
const HARBOUR := &"loc_demo_lake_harbour"
const BUILD005_DOOR := "res://tests/fixtures/save_build005_door_and_open.json"
const BUILD005_SEATED := "res://tests/fixtures/save_build005_seated_first.json"
const BUILD005_NOTEBOOK := "res://tests/fixtures/save_build005_return_notebook.json"
const BUILD004_TWO_OPEN := "res://tests/fixtures/save_build004_two_open.json"
const BUILD003_IN_PROGRESS := "res://tests/fixtures/save_build003_in_progress.json"
const PHONE_LANDSCAPE := Vector2i(800, 360)

var t
var _library: LibraryLoader.Result


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(t.LIBRARY)
	_test_character_definitions()
	_test_doorway_rules()
	_test_deferral_and_first_consultations()
	_test_deferred_inquiries_resolve_once()
	_test_build005_migration()
	_test_version4_validation()
	_test_restart_in_new_states()
	await _test_empty_chair_and_doorway()
	await _test_invitation_keeps_the_desk()
	await _test_fade_is_presentation_only()
	await _test_invitation_fade_isolates_input()
	await _test_one_silhouette_per_visit()
	await _test_arrival_timing()
	await _test_two_calls_two_arrivals()
	for size: Vector2i in [t.BASE_SIZE, PHONE_LANDSCAPE]:
		await _test_defer_everyone_then_telephone(size)
	await _test_identity_across_views()
	await _test_return_deferred_at_the_door()
	await _test_build005_saves_in_office()


# --- Content: one definition per person -------------------------------------------

func _test_character_definitions() -> void:
	var edith := _library.character(EDITH_VISITOR)
	var henry := _library.character(HENRY_VISITOR)
	t._check(edith.appearance.authored and henry.appearance.authored, "both demo visitors have an authored appearance")
	t._check(edith.appearance.headwear == "cloche" and edith.appearance.hair_style == "bun" and edith.appearance.spectacles
		and edith.appearance.build == "slight", "Edith's appearance is read from her definition")
	t._check(henry.appearance.headwear == "flat_cap" and henry.appearance.facial_hair == "moustache" and not henry.appearance.spectacles
		and henry.appearance.build == "broad", "Henry's appearance is read from his definition")
	t._check(edith.appearance.headwear != henry.appearance.headwear and edith.appearance.build != henry.appearance.build
		and not edith.appearance.coat.is_equal_approx(henry.appearance.coat), "the two differ in silhouette and colour")
	t._check(not _library.inquiry(EDITH).doorway_dialogue.is_empty() and not _library.inquiry(HENRY).doorway_dialogue.is_empty()
		and _library.inquiry(EDITH).doorway_dialogue != _library.inquiry(EDITH).opening_dialogue,
		"each inquiry has a brief doorway greeting, separate from the question told when seated")

	var base := {"schema_version": 1, "id": "char_test_look", "name": "Test Person"}
	var plain := CharacterLoader.parse_dictionary(base, "test")
	t._check(plain.is_ok() and not plain.character.appearance.authored, "without an appearance a person is drawn as the neutral placeholder")
	var good := base.duplicate(true)
	good["appearance"] = {"skin": "#e0c0a0", "hair": "#202020", "coat": "#334455"}
	var parsed := CharacterLoader.parse_dictionary(good, "test")
	t._check(parsed.is_ok() and parsed.character.appearance.authored and parsed.character.appearance.headwear == "none"
		and parsed.character.appearance.build == "medium", "only skin, hair and coat are required; the rest has defaults")
	var bad := {
		"a colour that is not #rrggbb": [{"skin": "pink", "hair": "#202020", "coat": "#334455"}, "appearance.skin"],
		"a missing coat": [{"skin": "#e0c0a0", "hair": "#202020"}, "appearance.coat"],
		"an unknown field": [{"skin": "#e0c0a0", "hair": "#202020", "coat": "#334455", "wings": true}, "wings"],
		"an unknown hat": [{"skin": "#e0c0a0", "hair": "#202020", "coat": "#334455", "headwear": "crown"}, "appearance.headwear"],
		"spectacles that are not true or false": [{"skin": "#e0c0a0", "hair": "#202020", "coat": "#334455", "spectacles": "yes"}, "spectacles"],
		"an appearance that is not an object": ["tall", "appearance must be an object"],
	}
	for label: String in bad:
		var data := base.duplicate(true)
		data["appearance"] = bad[label][0]
		var result := CharacterLoader.parse_dictionary(data, "test")
		t._check(not result.is_ok() and t._any_contains(result.errors, bad[label][1]),
			"an appearance with %s is reported: %s" % [label, "; ".join(result.errors)])
	var case_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/cases/case_demo_kells_crossing.json"))
	case_data["doorway_dialogue"] = 3
	t._check(t._any_contains(CaseLoader.parse_dictionary(case_data, "test").errors, "doorway_dialogue"), "a doorway greeting must be text")


# --- Rules: the doorway --------------------------------------------------------------

func _test_doorway_rules() -> void:
	var session := GameSession.new(_library)
	t._check(not session.set_open_view(WorkspaceState.VIEW_DOORWAY, EDITH), "the door cannot be answered to someone still on the way")
	session.announce_arrival(EDITH)
	var before := _progress_json(session)
	t._check(session.set_open_view(WorkspaceState.VIEW_DOORWAY, EDITH) and _progress_json(session) == before
		and session.is_at_door(EDITH) and session.seated_case_id() == &"",
		"answering the door changes no fact: she is still at the door, nothing received, encountered or seated")
	t._check(session.invite_in(EDITH) and session.seated_case_id() == EDITH and not session.is_received(EDITH)
		and session.workspace.open_view == WorkspaceState.VIEW_VISITOR and session.workspace.open_view_id == EDITH
		and session.progress.encountered_evidence.is_empty() and session.known_contacts().is_empty(),
		"inviting her in seats her and turns the doorway into her consultation, receiving nothing")
	t._check(session.invite_in(EDITH) and session.seated_case_id() == EDITH, "inviting again is harmless")
	t._check(GameSession.view_problem(WorkspaceState.VIEW_DOORWAY, EDITH, &"", _library, session.progress) != "",
		"the doorway cannot show someone already seated")
	t._check(not session.defer_at_door(EDITH), "someone seated is not deferred at the door")
	session.receive_case(EDITH)
	session.advance_day(1)
	session.announce_arrival(HENRY)
	session.request_return(EDITH)
	session.announce_arrival(EDITH)
	session.invite_in(HENRY)
	t._check(GameSession.view_problem(WorkspaceState.VIEW_DOORWAY, EDITH, &"", _library, session.progress) != ""
		and not session.set_open_view(WorkspaceState.VIEW_DOORWAY, EDITH), "the door is not answered while a visitor is seated")
	t._check(not session.invite_in(EDITH) and session.is_at_door(EDITH), "nor can a second visitor be invited in")


func _test_deferral_and_first_consultations() -> void:
	var session := GameSession.new(_library)
	var changes: Array[int] = [0]
	session.changed.connect(func() -> void: changes[0] += 1)
	session.announce_arrival(EDITH)
	session.set_open_view(WorkspaceState.VIEW_DOORWAY, EDITH)
	t._check(session.defer_at_door(EDITH) and session.is_deferred_away(EDITH) and not session.is_received(EDITH)
		and session.known_contacts() == [EDITH_VISITOR] and session.workspace.open_view == &"" and session.visitors_at_door().is_empty(),
		"\"Another time\" at the door: she leaves her contact and goes home; the doorway closes; nothing is received")
	t._check(session.open_case_ids().is_empty() and session.selected_case_id() == &"" and not session.is_open(EDITH)
		and not session.workspace.has_findings(EDITH) and not session.can_collect(EDITH, P_SPRING),
		"a deferred question is not an open inquiry: nothing can be collected for it")
	var count := changes[0]
	t._check(not session.defer_at_door(EDITH) and not session.defer_consultation(EDITH) and changes[0] == count, "deferring twice does nothing")
	t._check(session.cases_of_contact(EDITH_VISITOR).size() == 1 and session.can_request_initial_consultation(EDITH)
		and not session.can_request_return(EDITH) and session.request_return(EDITH) == GameSession.ReturnRequest.NOT_OPEN,
		"her contact offers a first consultation, not a return")
	for day in [1, 2, 3]:
		session.advance_day(day)
	t._check(session.visit_stage(EDITH) == &"" and _without_arthur(session.expected_arrivals()) == [HENRY] and session.is_deferred_away(EDITH),
		"days pass: she does not come back on her own (no automatic reoffer), while Henry is expected as usual")
	t._check(session.request_initial_consultation(HENRY) == GameSession.ReturnRequest.NOT_DEFERRED,
		"a visitor who was never deferred cannot be called before they have come")
	t._check(session.request_visit(EDITH) == GameSession.ReturnRequest.REQUESTED and session.request_visit(EDITH) == GameSession.ReturnRequest.ALREADY_EXPECTED
		and _without_arthur(session.expected_arrivals()) == [HENRY, EDITH] and session.is_deferred(EDITH) and not session.is_deferred_away(EDITH),
		"a call arranges one first consultation; she is expected after Henry, still unreceived")
	session.announce_arrival(HENRY)
	session.announce_arrival(EDITH)
	t._check(session.request_visit(EDITH) == GameSession.ReturnRequest.ALREADY_EXPECTED and not session.can_request_initial_consultation(EDITH),
		"calling while she waits at the door changes nothing")
	session.invite_in(EDITH)
	t._check(session.defer_consultation(EDITH) and session.is_deferred_away(EDITH) and session.progress.deferred_cases == [EDITH]
		and session.known_contacts() == [EDITH_VISITOR], "deferred again in the chair: still recoverable, listed once, one contact")
	session.request_visit(EDITH)
	session.announce_arrival(EDITH)
	session.invite_in(EDITH)
	t._check(session.receive_case(EDITH) and session.is_open(EDITH) and session.progress.deferred_cases.is_empty()
		and session.progress.received_cases == [EDITH] and session.selected_case_id() == EDITH,
		"taken on at last: received once, no longer deferred, selected for research")
	t._check(session.can_request_return(EDITH) and not session.can_request_initial_consultation(EDITH),
		"from now on the telephone offers a return consultation")
	# Henry, deferred at the door on his first visit, then the inquiry never closes.
	session.defer_at_door(HENRY)
	t._check(session.deferred_away_cases() == [HENRY] and session.known_contacts() == [EDITH_VISITOR, HENRY_VISITOR],
		"Henry deferred at the door leaves his contact in turn")


## A question deferred, then heard and taken on, resolves once with its reward once,
## in either order, alongside an inquiry received the ordinary way.
func _test_deferred_inquiries_resolve_once() -> void:
	for order: Array in [[EDITH, HENRY], [HENRY, EDITH]]:
		var label := "%s first" % ("Edith" if order[0] == EDITH else "Henry")
		var session := GameSession.new(_library)
		session.advance_day(1)
		session.announce_arrival(EDITH)
		session.announce_arrival(HENRY)
		session.defer_at_door(HENRY)
		session.invite_in(EDITH)
		session.defer_consultation(EDITH)
		session = _round_trip(session)
		for case_id: StringName in [HENRY, EDITH]:
			session.request_visit(case_id)
			session.announce_arrival(case_id)
			session.invite_in(case_id)
			session.receive_case(case_id)
			session = _round_trip(session)
		session.advance_day(2)
		t.collect_post(session)
		_view_and_collect(session, EDITH, [P_SPRING, P_RETURN])
		_view_and_collect(session, HENRY, [P_FAIR, P_ODDMENTS])
		session.inspect_pin(MAP_ID, FORD)
		session.propose_location(EDITH, MAP_ID, FORD)
		session.inspect_pin(MAP_ID, TOWER)
		session.propose_location(HENRY, MAP_ID, TOWER)
		var first: GameSession.Submission = t.present(session, order[0])
		t._check(first.outcome == GameSession.SubmitOutcome.RESOLVED, "%s: %s resolves" % [label, order[0]])
		session = _round_trip(session)
		t._check(t.present(session, order[0]).outcome == GameSession.SubmitOutcome.NOT_OPEN, "%s: it cannot be presented again" % label)
		t._check(t.present(session, order[1]).is_resolved(), "%s: %s resolves after it" % [label, order[1]])
		session = _round_trip(session)
		t._check(session.progress.resolved_cases == order and session.progress.demonstrated_connections.size() == 4
			and session.stored_resources(BookData.STORAGE_CORRESPONDENCE) == [CARROW_LETTER, LETTER] and session.progress.deferred_cases.is_empty()
			and session.progress.visits.is_empty() and session.progress.applied_events == [&"event_demo_day_3_post"],
			"%s: both deferred questions, once heard, resolve once with every reward once" % label)


# --- Saves: Build 005 migration and version 4 ------------------------------------------

func _test_build005_migration() -> void:
	for path: String in [BUILD005_DOOR, BUILD005_SEATED, BUILD005_NOTEBOOK]:
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		t._check(raw is Dictionary and raw["save_version"] == 3 and raw["content_version"] == "demo-3" and not raw["progress"].has("deferred_cases"),
			"%s is a real Build 005 save, written by the Build 005 encoder" % path.get_file())
		if not raw is Dictionary:
			return
		var original := JSON.stringify(raw)
		var migrated := SaveCodec.migrate_v3(raw)
		t._check(JSON.stringify(raw) == original and JSON.stringify(SaveCodec.migrate_v3(raw)) == JSON.stringify(migrated)
			and migrated["save_version"] == 4 and migrated["progress"]["deferred_cases"] == []
			and migrated["progress"]["visits"] == raw["progress"]["visits"] and migrated["workspace"] == raw["workspace"],
			"%s: migration is pure and deterministic, adds no deferral and keeps visits and views" % path.get_file())

	var door := _decode_file(BUILD005_DOOR)
	if door:
		var session := GameSession.new(_library, door.progress, door.workspace)
		t._check(door.migrated_from == 3 and session.is_open(EDITH) and session.is_visitor_away(EDITH) and session.knows_contact(EDITH_VISITOR)
			and session.findings(EDITH).evidence == [P_SPRING] and session.findings(EDITH).pin_id == FORD,
			"Build 005: the open inquiry, its visitor at home and her findings come through")
		t._check(session.is_at_door(HENRY) and not session.is_deferred(HENRY) and not session.knows_contact(HENRY_VISITOR),
			"Build 005: a visitor waiting at the door is still at the door, to be met in the doorway")
		t._check(session.is_on_desk(MAPS_BOOK) and session.workspace.desk_entry(MAPS_BOOK).position.is_equal_approx(Vector2(0.3, 0.6))
			and session.workspace.open_view == WorkspaceState.VIEW_BOOK and session.workspace.open_view_from == WorkspaceState.VIEW_SHELF
			and session.workspace.page_for(DAYBOOK) == P_SPRING and not session.started_with_changes(),
			"Build 005: desk, reading positions and the open view are kept; loading changes nothing")
	var seated := _decode_file(BUILD005_SEATED)
	if seated:
		var session := GameSession.new(_library, seated.progress, seated.workspace)
		t._check(session.seated_case_id() == HENRY and not session.is_received(HENRY) and session.workspace.open_view == WorkspaceState.VIEW_VISITOR
			and session.is_at_door(EDITH) and session.is_open(EDITH), "Build 005: a visitor seated for a first consultation stays seated; the one at the door waits")
	var notebook := _decode_file(BUILD005_NOTEBOOK)
	if notebook:
		t._check(notebook.progress.visits == {EDITH: ProgressState.VISIT_SEATED} and notebook.workspace.open_view == WorkspaceState.VIEW_NOTEBOOK
			and notebook.workspace.open_view_from == WorkspaceState.VIEW_VISITOR, "Build 005: the notebook open during a return consultation is kept")
	# Older saves go through every step to version 4.
	for path: String in [BUILD004_TWO_OPEN, BUILD003_IN_PROGRESS]:
		var decoded := _decode_file(path)
		t._check(decoded != null and decoded.progress.deferred_cases.is_empty(), "%s migrates through to version 4" % path.get_file())


func _test_version4_validation() -> void:
	var session := GameSession.new(_library)
	session.advance_day(1)
	session.announce_arrival(EDITH)
	session.defer_at_door(EDITH)
	session.announce_arrival(HENRY)
	session.set_open_view(WorkspaceState.VIEW_DOORWAY, HENRY)
	var encoded := SaveCodec.encode(session)
	t._check(encoded["save_version"] == SaveCodec.SAVE_VERSION and encoded["progress"]["deferred_cases"] == [String(EDITH)]
		and encoded["workspace"]["open_view"] == {"kind": "doorway", "id": String(HENRY), "from": ""}, "the save records deferral and the doorway")
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(encoded)), _library)
	t._check(decoded.is_ok() and decoded.progress.deferred_cases == [EDITH] and decoded.progress.known_contacts == [EDITH_VISITOR]
		and decoded.workspace.open_view == WorkspaceState.VIEW_DOORWAY, "the base version 4 save decodes: %s" % "; ".join(decoded.errors))
	var cases := {
		"no deferred list": func(d: Dictionary) -> void: d["progress"].erase("deferred_cases"),
		"a deferred list that is not a list": func(d: Dictionary) -> void: d["progress"]["deferred_cases"] = String(EDITH),
		"a deferred case listed twice": func(d: Dictionary) -> void: d["progress"]["deferred_cases"].append(String(EDITH)),
		"a deferred case that is unknown": func(d: Dictionary) -> void: d["progress"]["deferred_cases"].append("case_test_unknown"),
		"a deferred case already received": func(d: Dictionary) -> void:
			d["progress"]["received_cases"] = [String(EDITH)],
		"a deferred visitor who could not yet have called": func(d: Dictionary) -> void:
			d["progress"]["deferred_cases"] = [String(HENRY)]
			d["progress"]["known_contacts"] = [String(HENRY_VISITOR)]
			d["progress"]["day"] = 1
			d["progress"]["visits"] = []
			d["workspace"]["open_view"] = {"kind": "", "id": "", "from": ""},
		"a deferred visitor's contact forgotten": func(d: Dictionary) -> void: d["progress"]["known_contacts"] = [],
		"a contact nobody left": func(d: Dictionary) -> void: d["progress"]["known_contacts"].append(String(HENRY_VISITOR)),
		"a doorway with nobody at the door": func(d: Dictionary) -> void: d["workspace"]["open_view"]["id"] = String(EDITH),
		"a doorway with no visitor": func(d: Dictionary) -> void: d["workspace"]["open_view"]["id"] = "",
		"a doorway returning elsewhere": func(d: Dictionary) -> void: d["workspace"]["open_view"]["from"] = "shelf",
		"a doorway while someone is seated": func(d: Dictionary) -> void:
			d["progress"]["visits"] = [{"case_id": String(HENRY), "stage": "at_door"}, {"case_id": String(EDITH), "stage": "seated"}],
	}
	for label: String in cases:
		var mutated: Dictionary = JSON.parse_string(JSON.stringify(encoded))
		(cases[label] as Callable).call(mutated)
		var result := SaveCodec.decode(mutated, _library)
		t._check(result.status == SaveCodec.Status.INVALID and not result.errors.is_empty() and result.progress == null,
			"a save with %s is refused, never treated as a fresh game (%s)" % [label, "; ".join(result.errors)])
	var newer: Dictionary = JSON.parse_string(JSON.stringify(encoded))
	newer["save_version"] = SaveCodec.SAVE_VERSION + 1
	t._check(SaveCodec.decode(newer, _library).status == SaveCodec.Status.NEWER_VERSION, "a save from a newer build is not read")


## Encodes, decodes and re-encodes at each new stage: nothing duplicates.
func _test_restart_in_new_states() -> void:
	var session := GameSession.new(_library)
	var steps: Array[Array] = [
		["with the door answered", func(s: GameSession) -> void:
			s.announce_arrival(EDITH)
			s.set_open_view(WorkspaceState.VIEW_DOORWAY, EDITH)],
		["after deferral at the door", func(s: GameSession) -> void: s.defer_at_door(EDITH)],
		["after a call for a first consultation", func(s: GameSession) -> void: s.request_visit(EDITH)],
		["back at the door", func(s: GameSession) -> void: s.announce_arrival(EDITH)],
		["seated for the first consultation", func(s: GameSession) -> void: s.invite_in(EDITH)],
		["deferred again from the chair", func(s: GameSession) -> void: s.defer_consultation(EDITH)],
		["called again", func(s: GameSession) -> void:
			s.request_visit(EDITH)
			s.announce_arrival(EDITH)
			s.invite_in(EDITH)],
		["after receipt", func(s: GameSession) -> void: s.receive_case(EDITH)],
	]
	var expected: Array = [
		[ProgressState.VISIT_AT_DOOR, false, false], [&"", true, false], [ProgressState.VISIT_ARRIVING, true, false],
		[ProgressState.VISIT_AT_DOOR, true, false], [ProgressState.VISIT_SEATED, true, false], [&"", true, false],
		[ProgressState.VISIT_SEATED, true, false], [&"", false, true],
	]
	for i in steps.size():
		(steps[i][1] as Callable).call(session)
		var encoded := JSON.stringify(SaveCodec.encode(session))
		var restored := _round_trip(session)
		t._check(restored != null and JSON.stringify(SaveCodec.encode(restored)) == encoded and not restored.started_with_changes()
			and restored.visit_stage(EDITH) == expected[i][0] and restored.is_deferred(EDITH) == expected[i][1]
			and restored.is_received(EDITH) == expected[i][2], "restarting %s restores exactly that state, applying nothing" % steps[i][0])
		if restored == null:
			return
		t._check(restored.progress.received_cases.size() <= 1 and restored.progress.deferred_cases.size() <= 1
			and restored.progress.visits.size() <= 1 and restored.known_contacts() == [EDITH_VISITOR] or i == 0,
			"restarting %s duplicates no receipt, deferral, visit or contact" % steps[i][0])
		session = restored


# --- Office scene ------------------------------------------------------------------

## The empty chair stands across the desk in front of the window; the right profile
## passes; answering the door changes nothing and no arrival interrupts it.
func _test_empty_chair_and_doorway() -> void:
	var office: HistorianOffice = await t._new_office()
	var session := office.session
	var chair := office.visitor_chair.get_global_rect()
	var window := office.office_window.get_global_rect()
	var desk := office.desk_surface.get_global_rect()
	t._check(office.visitor_chair.is_visible_in_tree() and office.visitor_chair.is_empty() and office.seated_figure_id() == &"",
		"an empty visitor's chair stands across the desk")
	t._check(chair.intersects(window) and absf(chair.end.y - desk.position.y) < 2.0 and not chair.grow(-0.5).intersects(desk)
		and not office.desk_surface.is_ancestor_of(office.visitor_chair) and office.visitor_chair.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"it stands in front of the window, behind the desk's edge, off the desktop and taking no input")
	office.session.move_on_desk(HANDLING, Vector2(0.2, 0.0))
	office._render_room()
	await t._frames(1)
	var far := office.desk_surface.outline_of(HANDLING)
	t._click(office.desk_surface.get_global_transform() * ((far[0] + far[1]) / 2.0 + Vector2(0, 6)))
	await t._frames(1)
	t._check(office.is_at_board() and office.book_object_for(HANDLING).has_focus(),
		"a book at the far edge of the seated desk, under the chair, is still reached by a click")
	await t.back_to_chair(office)

	office.arrivals.advance(1.0)
	t._check(office.office_window.is_passer_visible() and office.office_window.is_passer_individual()
		and office.office_window.passer == session.content.character(EDITH_VISITOR).appearance, "Edith's own profile passes the window")
	office.arrivals.advance(1000.0)
	await t.advance_calendar(office)
	# Asked back for the morning when the evening began (Build 013), Edith knocks again.
	office.arrivals.advance(1000.0)
	var before := _progress_json(session)
	t._click(t._centre(office.door))
	await t._frames(1)
	t._check(office.doorway_view.is_open() and office.doorway_view.case_id() == EDITH and office.visitor_chair.is_empty()
		and _progress_json(session) == before, "answering the door opens the doorway and changes no fact")
	t._check(session.expected_arrivals() == [HENRY] and office.arrivals.advance(1000.0) == &"" and not office.office_window.is_passer_visible()
		and session.expected_arrivals() == [HENRY], "while the door is answered, the next visitor does not arrive")
	await t.click_visible(office.doorway_view.invite_button())
	await t._frames(1)
	t._check(office.arrivals.advance(1000.0) == &"" and session.expected_arrivals() == [HENRY], "nor during the consultation")
	t._click(t._centre(office.visitor_view.close_button()))
	await t._frames(1)
	t._check(office.arrivals.advance(1000.0) == &"", "nor while she says goodbye")
	t._click(t._centre(office.visitor_view.close_button()))
	await t._frames(1)
	office.arrivals.advance(1.0)
	t._check(office.office_window.passer == session.content.character(HENRY_VISITOR).appearance and office.visitor_chair.is_empty(),
		"back at the desk with the chair empty, Henry's own profile passes")
	await t._free(office)


## Desk positions and stacking survive invitation, consultation, the notebook and
## departure; the reader's context too.
func _test_invitation_keeps_the_desk() -> void:
	var office: HistorianOffice = await t._new_office()
	var session := office.session
	await t.arrive_all(office)
	await t.answer_and_invite(office, EDITH)
	t._click(t._centre(office.visitor_view.primary_button()))
	t._click(t._centre(office.visitor_view.close_button()))
	await t.take_out(office, DAYBOOK)
	await t.take_out(office, SURVEY)
	await t.open_board(office)
	t._drag(t._centre(office.book_object_for(SURVEY)) + Vector2(0, -40), Vector2(-150, 30))
	office.open_book(DAYBOOK)
	office.reader.close()
	await t.back_to_chair(office)
	var desk := _desk_snapshot(office)
	var pages := session.workspace.pages()
	await t.call_back(office, EDITH)
	t._check(office.visitor_view.is_open() and _desk_snapshot(office) == desk, "the desk is untouched with a visitor seated across it")
	t._click(t._centre(office.visitor_view.secondary_button()))
	await t._frames(1)
	t._check(office.notebook.is_open() and _desk_snapshot(office) == desk and office.seated_figure_id() == EDITH_VISITOR,
		"consulting the notebook keeps her in the chair and the desk as it was")
	t._click(t._centre(office.notebook.close_button()))
	await t._frames(1)
	t._click(t._centre(office.visitor_view.close_button()))
	await t._frames(1)
	t._check(office.is_at_desk() and office.visitor_chair.is_empty() and _desk_snapshot(office) == desk and session.workspace.pages() == pages,
		"when she leaves the chair is empty and the desk, its stacking and every reading position are as they were")
	t._check(office.open_board() and office.open_book(DAYBOOK) and office.reader.current_page().id == pages[DAYBOOK],
		"a book reopens where it was left")
	office.reader.close()
	await t._free(office)


## The fade from the doorway to the seated visitor is presentation only.
func _test_fade_is_presentation_only() -> void:
	var path: String = t.save_slot("fade")
	HistorianOffice.transition_seconds = 0.4
	var office: HistorianOffice = await t._new_office(path)
	var session := office.session
	await t.arrive_all(office)
	await t.answer_door(office, EDITH)
	var invite := office.doorway_view.invite_button()
	t._click(t._centre(invite))
	t._click(t._centre(invite))
	t._check(session.seated_case_id() == EDITH and office.is_transitioning() and not office.is_at_desk() and office.doorway_view.case_id() == EDITH,
		"inviting her in seats her at once; the fade then begins")
	t._check(not office.open_notebook() and not office.open_visitor() and not office.turn_to(OfficeRoom.LEFT) and office.arrivals.advance(1000.0) == &"",
		"nothing else opens, the player cannot turn away, and nobody arrives during the fade")
	await t._frames(3)
	t._check(office.seated_figure_id() == EDITH_VISITOR, "she appears in the chair while the doorway fades")
	# Closing the game mid-fade: the visitor is simply seated after a restart.
	await t._free(office)
	office = await t._new_office(path)
	t._check(office.session.seated_case_id() == EDITH and office.visitor_view.is_open() and office.visitor_view.mode == VisitorView.Mode.ARRIVAL
		and not office.doorway_view.is_open() and not office.is_transitioning() and office.seated_figure_id() == EDITH_VISITOR
		and office.visitor_view.modulate.a == 1.0 and office.session.progress.received_cases.is_empty(),
		"restarted mid-fade: she is seated with her question; nothing is repeated or lost")
	await t.click_visible(office.visitor_view.close_button())
	await t._frames(1)
	t._click(t._centre(office.visitor_view.close_button()))
	t._check(office.is_transitioning() and office.seated_figure_id() == EDITH_VISITOR and office.session.seated_case_id() == &"",
		"she has gone as far as the rules are concerned; her figure fades from the chair")
	await t.create_timer(0.7).timeout
	t._check(not office.is_transitioning() and office.visitor_chair.is_empty() and office.is_at_desk(), "then the chair is empty and the desk is back")
	HistorianOffice.transition_seconds = 0.0
	await t._free(office)


## Deferring every first visitor never loses an inquiry: the notebook, the calendar
## and the telephone show the way back, and a call brings each one to the door again.
func _test_defer_everyone_then_telephone(window_size: Vector2i) -> void:
	t.root.size = window_size
	var path: String = t.save_slot("defer_all_%d" % window_size.x)
	var office: HistorianOffice = load(t.OFFICE_SCENE).instantiate()
	office.save_path = path
	t.root.add_child(office)
	await t._frames(3)
	var session := office.session
	var screen := office.get_global_rect()
	await t.advance_calendar(office, true)
	await t.arrive_all(office)
	# Edith: "Another time" at the door.
	await _answer(office, EDITH)
	t._check(office.doorway_view.mode == DoorwayView.Mode.DOORWAY and t._inside(office.doorway_view.defer_button().get_global_rect(), screen),
		"Edith's doorway and its choices are on screen at %s" % window_size)
	t._click(t._to_window(t._centre(office.doorway_view.defer_button())))
	await t._frames(2)
	t._check(office.doorway_view.mode == DoorwayView.Mode.DEPARTING and office.doorway_view.speech_text().contains(_library.character(EDITH_VISITOR).contact.via)
		and office.doorway_view.note_text().contains("telephone") and session.is_deferred_away(EDITH) and not session.is_received(EDITH)
		and t._inside(office.doorway_view.close_button().get_global_rect(), screen),
		"she leaves word of how to reach her, and the office says how to ask her back, at %s" % window_size)
	t._click(t._to_window(t._centre(office.doorway_view.close_button())))
	await t._frames(1)
	# Henry: invited in, then "Not now".
	await _answer(office, HENRY)
	t._click(t._to_window(t._centre(office.doorway_view.invite_button())))
	await t._frames(2)
	var panel := office.visitor_view.panel().get_global_rect()
	t._check(office.visitor_view.mode == VisitorView.Mode.ARRIVAL and t._inside(panel, screen) and not panel.intersects(office.visitor_chair.get_global_rect())
		and t._inside(office.visitor_view.close_button().get_global_rect(), screen), "seated, Henry's consultation fits beside him at %s" % window_size)
	t._click(t._to_window(t._centre(office.visitor_view.close_button())))
	await t._frames(2)
	t._check(office.visitor_view.mode == VisitorView.Mode.DEPARTING and session.is_deferred_away(HENRY)
		and t._inside(office.visitor_view.close_button().get_global_rect(), screen), "\"Not now\": he leaves word too, at %s" % window_size)
	t._click(t._to_window(t._centre(office.visitor_view.close_button())))
	await t._frames(1)
	t._check(office.is_at_desk() and office.door.state == OfficeDoor.State.QUIET and session.open_case_ids().is_empty()
		and session.deferred_away_cases() == [EDITH, HENRY] and session.known_contacts() == [EDITH_VISITOR, HENRY_VISITOR],
		"everyone has been asked to come another time: nothing is open, both contacts are known")
	await t._free(office)

	# A restart keeps them deferred, not at the door and not lost.
	t.root.size = window_size
	office = load(t.OFFICE_SCENE).instantiate()
	office.save_path = path
	t.root.add_child(office)
	await t._frames(3)
	session = office.session
	t._check(office.save_notice_text().is_empty() and session.deferred_away_cases() == [EDITH, HENRY] and session.expected_arrivals().is_empty()
		and office.arrivals.advance(1000.0) == &"", "after a restart both are still at home, unreceived; nobody arrives on their own")
	t._click(t._to_window(t._centre(office.notebook_button)))
	await t._frames(2)
	var text := office.notebook.displayed_text()
	t._check(text.contains("Not yet heard") and text.contains("Edith Carrow") and text.contains("telephone")
		and office.notebook.portrait_for(EDITH).character_id() == EDITH_VISITOR and office.notebook.portrait_for(HENRY).character_id() == HENRY_VISITOR
		and not text.contains(_library.inquiry(EDITH).task_summary) and office.notebook.hint_button(EDITH) == null,
		"the notebook lists them apart, with portraits and how to reach them, revealing nothing of their questions")
	t._click(t._to_window(t._centre(office.notebook.close_button())))
	await t.advance_calendar(office, true, false)
	t._check(office.calendar_view.is_open() and office.calendar_view.text().contains("waiting to hear from you"),
		"ending a day reminds the player that the telephone can reach them")
	t._click(t._to_window(t._centre(office.calendar_view.close_button())))
	await t._frames(1)
	t._check(session.deferred_away_cases() == [EDITH, HENRY] and session.expected_arrivals().is_empty(), "a new day brings nobody back unasked")
	await t.go_to(office, office.telephone)
	t._click(t._to_window(t._centre(office.telephone)))
	await t._frames(2)
	var phone := office.telephone_view
	t._check(phone.portrait_for(EDITH_VISITOR) != null and phone.portrait_for(HENRY_VISITOR).character_id() == HENRY_VISITOR
		and phone.request_button(EDITH) != null and phone.request_button(HENRY) != null and phone.displayed_text().contains("not yet taken on"),
		"the telephone lists both, with portraits, offering first consultations")
	await t.click_visible(phone.request_button(HENRY))
	var again := session.request_visit(HENRY)
	await t.click_visible(phone.request_button(EDITH))
	t._check(again == GameSession.ReturnRequest.ALREADY_EXPECTED and session.expected_arrivals() == [HENRY, EDITH]
		and phone.confirmation_text().contains("Edith Carrow") and session.progress.received_cases.is_empty(),
		"each call makes one appointment; nothing is received")
	t._click(t._to_window(t._centre(phone.close_button())))
	await t._frames(1)
	await t.back_to_chair(office)
	await t.arrive_all(office)
	for case_id: StringName in [EDITH, HENRY]:
		await _answer(office, case_id)
		t._check(office.doorway_view.speech_text().contains("come back"), "%s says they have come back to be heard" % case_id)
		t._click(t._to_window(t._centre(office.doorway_view.invite_button())))
		await t._frames(2)
		t._check(office.visitor_view.mode == VisitorView.Mode.ARRIVAL and office.visitor_view.dialogue_text() == _library.inquiry(case_id).opening_dialogue,
			"seated, %s sets out the question" % case_id)
		t._click(t._to_window(t._centre(office.visitor_view.primary_button())))
		await t._frames(1)
		t._click(t._to_window(t._centre(office.visitor_view.close_button())))
		await t._frames(1)
	t._check(session.open_case_ids() == [EDITH, HENRY] and session.progress.deferred_cases.is_empty()
		and session.known_contacts() == [EDITH_VISITOR, HENRY_VISITOR] and office.visitor_chair.is_empty(),
		"both inquiries are received once, recovered entirely through the telephone at %s" % window_size)
	await t._free(office)


## One definition per person, the same in every view.
func _test_identity_across_views() -> void:
	var office: HistorianOffice = await t._new_office()
	var session := office.session
	await t.advance_calendar(office)
	office.arrivals.advance(1.0)
	var first_profile := office.office_window.passer
	await t.arrive_all(office)
	t._click(t._centre(office.door))
	await t._frames(2)
	var chooser := office.doorway_view
	t._check(first_profile == session.content.character(EDITH_VISITOR).appearance and chooser.choice_portrait(EDITH).character == session.content.character(EDITH_VISITOR)
		and chooser.choice_portrait(HENRY).character == session.content.character(HENRY_VISITOR), "the chooser shows each visitor's own portrait")
	for case_id: StringName in [EDITH, HENRY]:
		var person := session.content.character(session.content.inquiry(case_id).visitor_id)
		if chooser.mode == DoorwayView.Mode.CHOOSER:
			await t.click_visible(chooser.choice_button(case_id))
		else:
			t._click(t._centre(office.door))
			await t._frames(1)
		t._check(chooser.portrait().character == person, "the doorway shows %s's portrait" % person.name)
		await t.click_visible(chooser.invite_button())
		await t._frames(1)
		t._check(office.visitor_chair.seated().character == person and office.visitor_chair.seated().character.appearance == person.appearance,
			"the seated figure is %s, drawn from the same definition" % person.name)
		t._click(t._centre(office.visitor_view.primary_button()))
		t._click(t._centre(office.visitor_view.close_button()))
		await t._frames(1)
	office.open_notebook()
	await t._frames(1)
	t._check(office.notebook.portrait_for(EDITH).character == session.content.character(EDITH_VISITOR)
		and office.notebook.portrait_for(HENRY).character == session.content.character(HENRY_VISITOR), "the notebook shows each visitor's portrait")
	office.notebook.close()
	office.turn_to(OfficeRoom.REAR)
	office.open_telephone()
	await t._frames(1)
	t._check(office.telephone_view.portrait_for(EDITH_VISITOR).character == session.content.character(EDITH_VISITOR)
		and office.telephone_view.portrait_for(HENRY_VISITOR).character == session.content.character(HENRY_VISITOR), "the telephone shows each contact's portrait")
	await t.click_visible(office.telephone_view.request_button(HENRY))
	office.telephone_view.close()
	office.return_to_chair()
	office.arrivals.advance(1.0)
	t._check(office.office_window.passer == session.content.character(HENRY_VISITOR).appearance, "asked back, Henry's own profile passes the window")
	t._check(session.open_case_ids().size() == 2, "both were received along the way")
	await t._free(office)


## A returning visitor asked at the door to come another time goes home with the
## inquiry open; a wrong and then a right presentation behave as before.
func _test_return_deferred_at_the_door() -> void:
	var office: HistorianOffice = await t._new_office()
	var session := office.session
	await t.arrive_all(office)
	await t.answer_and_invite(office, EDITH)
	t._click(t._centre(office.visitor_view.primary_button()))
	t._click(t._centre(office.visitor_view.close_button()))
	_view_and_collect(session, EDITH, [P_SPRING, P_LAKE])
	session.inspect_pin(MAP_ID, HARBOUR)
	session.propose_location(EDITH, MAP_ID, HARBOUR)
	office.turn_to(OfficeRoom.REAR)
	office.open_telephone()
	await t.click_visible(office.telephone_view.request_button(EDITH))
	office.telephone_view.close()
	office.return_to_chair()
	await t.arrive_all(office)
	await t.answer_door(office, EDITH)
	t._check(office.doorway_view.speech_text().contains("Kell's Crossing") and office.doorway_view.mode == DoorwayView.Mode.DOORWAY,
		"back at the door, she says what she has come about; no findings are judged at the door")
	t._click(t._centre(office.doorway_view.defer_button()))
	await t._frames(1)
	t._check(session.is_visitor_away(EDITH) and session.is_open(EDITH) and session.can_request_return(EDITH) and not session.is_deferred(EDITH)
		and session.findings(EDITH).evidence == [P_SPRING, P_LAKE] and office.doorway_view.note_text().contains("still open"),
		"\"Another time\" at the door: she goes home, the inquiry open, findings unchanged, callable again")
	office.doorway_view.close()
	await t.call_back(office, EDITH)
	t._click(t._centre(office.visitor_view.primary_button()))
	await t._frames(1)
	t._check(office.visitor_view.mode == VisitorView.Mode.DEPARTING and session.is_open(EDITH) and session.progress.story_flags.is_empty(),
		"a wrong presentation leaves the inquiry open, with no reward")
	t._click(t._centre(office.visitor_view.close_button()))
	_view_and_collect(session, EDITH, [P_RETURN])
	session.release_evidence(EDITH, P_LAKE)
	session.inspect_pin(MAP_ID, FORD)
	session.propose_location(EDITH, MAP_ID, FORD)
	await t.call_back(office, EDITH)
	t._click(t._centre(office.visitor_view.primary_button()))
	t._click(t._centre(office.visitor_view.primary_button()))
	await t._frames(1)
	t._check(session.is_resolved(EDITH) and office.visitor_view.mode == VisitorView.Mode.RESOLVED
		and session.stored_resources(BookData.STORAGE_CORRESPONDENCE) == [CARROW_LETTER] and session.progress.story_flags.size() == 1,
		"the right findings resolve it once, with its reward once")
	t._click(t._centre(office.visitor_view.close_button()))
	await t._frames(1)
	t._check(office.visitor_chair.is_empty() and office.is_at_desk(), "she leaves for good; the chair is empty")
	await t._free(office)


## Real Build 005 saves open in the office: a visitor at the door is met in the
## doorway; one who was seated is still in the chair.
func _test_build005_saves_in_office() -> void:
	var path: String = t.save_slot("build005")
	_copy(BUILD005_SEATED, path)
	var office: HistorianOffice = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.visitor_view.is_open() and office.visitor_view.mode == VisitorView.Mode.ARRIVAL
		and office.visitor_view.case_id() == HENRY and office.seated_figure_id() == HENRY_VISITOR and office.door.state == OfficeDoor.State.KNOCKING,
		"a Build 005 save with Henry seated reopens with him in the chair, Edith still knocking")
	t._click(t._centre(office.visitor_view.close_button()))
	await t._frames(1)
	t._check(office.session.is_deferred_away(HENRY) and office.session.knows_contact(HENRY_VISITOR), "\"Not now\" now lets him go home with his contact left")
	await t._frames(2)
	var first_save: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var backup: Variant = JSON.parse_string(FileAccess.get_file_as_string(path.get_basename() + ".backup.json"))
	t._check(first_save is Dictionary and first_save["save_version"] == SaveCodec.SAVE_VERSION and first_save["progress"]["deferred_cases"] == [String(HENRY)]
		and backup is Dictionary and backup["save_version"] == 3, "the first save writes the current version and keeps the Build 005 file as the backup")
	t._click(t._centre(office.visitor_view.close_button()))
	await t._frames(1)
	await t.answer_door(office, EDITH)
	t._check(office.doorway_view.mode == DoorwayView.Mode.DOORWAY and office.doorway_view.case_id() == EDITH,
		"Edith, who was waiting at the door in Build 005, is met in the doorway")
	await t._frames(2)
	await t._free(office)
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	t._check(saved is Dictionary and saved["workspace"]["open_view"] == {"kind": "doorway", "id": String(EDITH), "from": ""},
		"the answered door is saved as the doorway view")


# --- Acceptance corrections (PR #17 playtest) ----------------------------------------

## The latter half of a real (nonzero) invitation fade: the consultation is on screen
## but nothing in it can be pressed, tapped, keyed or escaped until the fade ends.
func _test_invitation_fade_isolates_input() -> void:
	HistorianOffice.transition_seconds = 1.0
	var office: HistorianOffice = await t._new_office()
	var session := office.session
	await t.arrive_all(office)
	await t.answer_door(office, EDITH)
	var invite := office.doorway_view.invite_button()
	for i in 3:
		t._click(t._centre(invite))
	t._touch(t._centre(invite), true)
	t._touch(t._centre(invite), false)
	await _until_consultation_shows(office)
	var view := office.visitor_view
	t._check(office.is_transitioning() and view.is_open() and view.is_busy() and not office.doorway_view.is_open(),
		"in the second half of the fade the consultation is shown, but busy")
	var focus := office.get_viewport().gui_get_focus_owner()
	t._check(focus == null or not view.is_ancestor_of(focus), "nothing in the consultation has keyboard focus during the fade")
	for i in 3:
		t._click(t._centre(view.primary_button()))
		t._click(t._centre(view.close_button()))
	t._touch(t._centre(view.primary_button()), true)
	t._touch(t._centre(view.primary_button()), false)
	t._touch(t._centre(view.close_button()), true)
	t._touch(t._centre(view.close_button()), false)
	for key: Key in [KEY_TAB, KEY_ENTER, KEY_SPACE, KEY_KP_ENTER, KEY_ESCAPE, KEY_ESCAPE]:
		t._key(key)
	view.close()
	t._check(office.is_transitioning(), "the inputs above all landed during the fade")
	t._check(session.seated_case_id() == EDITH and not session.is_received(EDITH) and not session.is_deferred(EDITH)
		and session.known_contacts().is_empty() and view.is_open() and view.mode == VisitorView.Mode.ARRIVAL,
		"mouse, touch, keys and Escape during the fade neither receive, defer nor close the consultation")
	await _until_fade_ends(office)
	t._check(not office.is_transitioning() and not view.is_busy() and not view.primary_button().disabled
		and view.primary_button().has_focus() and office.doorway_view.modulate.a == 1.0 and view.modulate.a == 1.0,
		"when the fade ends the consultation is usable, with its first choice focused")
	t._click(t._centre(view.primary_button()))
	await t._frames(1)
	t._check(session.is_received(EDITH) and view.mode == VisitorView.Mode.DEPARTING, "then taking on the inquiry works as usual, once")
	t._click(t._centre(view.close_button()))
	await _until_fade_ends(office)
	t._check(office.is_at_desk() and office.visitor_chair.is_empty(), "she is seen out after the departure fade")

	# A return consultation: present, notebook and "Not yet" are inert during the fade.
	office.turn_to(OfficeRoom.REAR)
	office.open_telephone()
	await t.click_visible(office.telephone_view.request_button(EDITH))
	office.telephone_view.close()
	office.return_to_chair()
	await t.arrive_all(office)
	await t.answer_door(office, EDITH)
	t._key(KEY_ENTER)
	t._check(session.seated_case_id() == EDITH and office.is_transitioning(), "Enter on the focused invitation starts the fade")
	t._key(KEY_ENTER)
	await _until_consultation_shows(office)
	t._check(view.mode == VisitorView.Mode.OPEN and view.is_busy(), "the return consultation shows, busy")
	t._click(t._centre(view.primary_button()))
	t._click(t._centre(view.secondary_button()))
	t._touch(t._centre(view.secondary_button()), true)
	t._touch(t._centre(view.secondary_button()), false)
	t._click(t._centre(view.close_button()))
	t._key(KEY_ESCAPE)
	t._check(office.is_transitioning() and session.seated_case_id() == EDITH and session.is_open(EDITH) and not office.notebook.is_open()
		and view.is_open() and session.progress.resolved_cases.is_empty(),
		"during the fade nothing is presented, the notebook does not open and she is not seen out")
	await _until_fade_ends(office)
	t._click(t._centre(view.secondary_button()))
	await t._frames(1)
	t._check(office.notebook.is_open() and session.seated_case_id() == EDITH, "afterwards the notebook opens from the consultation")
	t._click(t._centre(office.notebook.close_button()))
	await t._frames(1)
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(not view.is_open() or view.mode != VisitorView.Mode.OPEN, "and Escape sees her out (\"Not yet\")")
	await _until_fade_ends(office)
	t._check(session.is_visitor_away(EDITH) and session.is_open(EDITH) and office.is_at_desk(), "she has gone home with the inquiry open")
	HistorianOffice.transition_seconds = 0.0
	await t._free(office)


## Leaving the desk suspends an arrival; the profile is never replayed for that visit.
func _test_one_silhouette_per_visit() -> void:
	var office: HistorianOffice = await t._new_office()
	var arrivals := office.arrivals
	var window := office.office_window
	var started: Array[StringName] = []
	arrivals.arrival_started.connect(func(case_id: StringName) -> void: started.append(case_id))
	t._check(arrivals.arrival_seconds == ArrivalDirector.DEFAULT_ARRIVAL_SECONDS, "the office uses the default arrival time")
	# Interrupted mid-pass.
	arrivals.advance(1.0)
	t._check(window.is_passer_visible() and not arrivals.profile_presented(), "the profile is crossing the window")
	office.open_board()
	office.open_book(HANDLING)
	t._check(arrivals.advance(1000.0) == &"" and not window.is_passer_visible() and office.door.state == OfficeDoor.State.QUIET,
		"opening a book mid-pass hides the profile; no knock while reading")
	office.reader.close()
	office.return_to_chair()
	await t._frames(1)
	arrivals.advance(0.01)
	t._check(not window.is_passer_visible() and arrivals.profile_presented()
		and is_equal_approx(arrivals.seconds_to_knock(), ArrivalDirector.POST_PASS_SECONDS - 0.01),
		"back at the desk the pass counts as seen: no replay, and the full wait after it remains")
	# Repeated switching: no time passes away from the desk, no replay, one start.
	arrivals.advance(1.0)
	var left := arrivals.seconds_to_knock()
	var openers: Array[Callable] = [func() -> bool: return office.turn_to(OfficeRoom.LEFT) and office.open_shelf(), office.open_notebook,
		func() -> bool: return office.turn_to(OfficeRoom.REAR) and office.open_telephone(), office.open_map, office.open_calendar]
	for opener: Callable in openers:
		opener.call()
		t._check(arrivals.advance(1000.0) == &"" and not window.is_passer_visible(), "no profile or knock in a close-up")
		_close_any(office)
		await t._frames(1)
		arrivals.advance(0.0)
		t._check(not window.is_passer_visible(), "no replay after a close-up")
	t._check(is_equal_approx(arrivals.seconds_to_knock(), left) and started == [EDITH] and office.door.knock_count == 0,
		"after five close-ups: still one arrival, no time used away from the desk, no knock")
	t._check(arrivals.advance(left - 0.05) == &"" and arrivals.advance(0.1) == EDITH and office.door.knock_count == 1,
		"the knock comes when the remaining wait at the desk is over, once")
	await t._free(office)

	# Interrupted after the pass: only the remainder is left.
	office = await t._new_office()
	arrivals = office.arrivals
	window = office.office_window
	arrivals.advance(ArrivalDirector.PASSING_SECONDS + 1.0)
	t._check(not window.is_passer_visible() and arrivals.profile_presented(), "the pass is over; waiting for the knock")
	office.turn_to(OfficeRoom.LEFT)
	office.open_shelf()
	arrivals.advance(1000.0)
	office.shelf_view.close()
	arrivals.advance(1000.0)
	office.return_to_chair()
	await t._frames(1)
	t._check(arrivals.advance(ArrivalDirector.POST_PASS_SECONDS - 1.0 - 0.05) == &"" and not window.is_passer_visible(),
		"interrupted after the pass: no replay, and the time already waited counts")
	t._check(arrivals.advance(0.1) == EDITH and office.door.knock_count == 1, "the knock follows the rest of the wait")
	await t._free(office)


## Default timing: a pass of 3.5 s then 4 s to the knock; real frames are capped so a
## paused or suspended app does not use up the wait; fast mode is unchanged.
func _test_arrival_timing() -> void:
	t._check(ArrivalDirector.DEFAULT_ARRIVAL_SECONDS == 7.5 and ArrivalDirector.seconds_from_command_line() == ArrivalDirector.DEFAULT_ARRIVAL_SECONDS,
		"the default arrival lasts 7.5 seconds in all")
	var office: HistorianOffice = await t._new_office()
	var arrivals := office.arrivals
	arrivals.advance(ArrivalDirector.PASSING_SECONDS - 0.05)
	t._check(office.office_window.is_passer_visible(), "the profile is still crossing just before 3.5 seconds")
	arrivals.advance(0.1)
	t._check(not office.office_window.is_passer_visible() and is_equal_approx(arrivals.seconds_to_knock(), 3.95),
		"the pass ends at 3.5 seconds; four seconds remain")
	arrivals.automatic = true
	arrivals._process(60.0)
	arrivals.automatic = false
	t._check(is_equal_approx(arrivals.seconds_to_knock(), 3.95 - ArrivalDirector.MAX_FRAME_SECONDS) and office.door.knock_count == 0,
		"a long frame (the app paused or suspended) counts for at most a quarter of a second")
	var before := arrivals.seconds_to_knock()
	arrivals.automatic = true
	office.get_tree().paused = true
	await t._frames(5)
	arrivals.automatic = false
	office.get_tree().paused = false
	t._check(is_equal_approx(arrivals.seconds_to_knock(), before) and office.door.knock_count == 0,
		"while the game is paused no time passes for the arrival and nothing knocks")
	t._check(arrivals.advance(3.95 - ArrivalDirector.MAX_FRAME_SECONDS - 0.05) == &"" and arrivals.advance(0.1) == EDITH,
		"the knock comes four seconds after the pass, at the desk")
	await t._free(office)
	office = await t._new_office()
	office.arrivals.arrival_seconds = ArrivalDirector.FAST_ARRIVAL_SECONDS
	office.arrivals.advance(1.0)
	t._check(office.office_window.is_passer_visible() and office.arrivals.advance(0.95) == &"" and office.arrivals.advance(0.1) == EDITH,
		"fast mode keeps its whole-arrival meaning: two seconds from profile to knock")
	await t._free(office)


## Two open inquiries called back in reverse order from one telephone view arrive
## separately, in call order, each with their own silhouette and one knock; nothing
## passes or knocks during a consultation; a later appointment brings a new silhouette.
func _test_two_calls_two_arrivals() -> void:
	var office: HistorianOffice = await t._new_office()
	var session := office.session
	var arrivals := office.arrivals
	var window := office.office_window
	await t.advance_calendar(office)
	await t.arrive_all(office)
	for case_id: StringName in [EDITH, HENRY]:
		await t.answer_and_invite(office, case_id)
		t._click(t._centre(office.visitor_view.primary_button()))
		t._click(t._centre(office.visitor_view.close_button()))
		await t._frames(1)
	t._check(session.open_case_ids() == [EDITH, HENRY] and office.is_at_desk(), "both inquiries are open, both visitors at home")
	var started: Array[StringName] = []
	arrivals.arrival_started.connect(func(case_id: StringName) -> void: started.append(case_id))
	var knocks := office.door.knock_count
	await t.go_to(office, office.telephone)
	t._click(t._centre(office.telephone))
	await t._frames(1)
	await t.click_visible(office.telephone_view.request_button(HENRY))
	await t.click_visible(office.telephone_view.request_button(EDITH))
	t._click(t._centre(office.telephone_view.close_button()))
	await t._frames(1)
	await t.back_to_chair(office)
	t._check(session.expected_arrivals() == [HENRY, EDITH], "called in reverse order from the same telephone view: Henry is expected first")
	arrivals.advance(1.0)
	t._check(arrivals.current_arrival() == HENRY and window.passer == session.content.character(HENRY_VISITOR).appearance,
		"Henry's own profile passes first")
	t._check(arrivals.advance(ArrivalDirector.DEFAULT_ARRIVAL_SECONDS) == HENRY and office.door.knock_count == knocks + 1, "Henry knocks once")
	arrivals.advance(1.0)
	t._check(started == [HENRY, EDITH] and window.is_passer_visible() and window.passer == session.content.character(EDITH_VISITOR).appearance,
		"then Edith's own arrival begins separately, with her profile")
	await t.answer_door(office, HENRY)
	await t.click_visible(office.doorway_view.invite_button())
	await t._frames(1)
	t._check(office.visitor_view.is_open() and session.seated_case_id() == HENRY, "Henry is seated for his return consultation")
	t._check(arrivals.advance(1000.0) == &"" and not window.is_passer_visible() and session.visit_stage(EDITH) == ProgressState.VISIT_ARRIVING
		and office.door.knock_count == knocks + 1, "during his consultation Edith neither passes nor knocks")
	await _see_out(office)
	t._check(office.is_at_desk() and session.is_visitor_away(HENRY), "Henry has gone home")
	arrivals.advance(0.01)
	t._check(not window.is_passer_visible() and started == [HENRY, EDITH], "Edith's profile, already seen, does not pass again")
	t._check(arrivals.advance(ArrivalDirector.POST_PASS_SECONDS) == EDITH and office.door.knock_count == knocks + 2,
		"she knocks after the wait that follows her pass: one knock each")
	await t.answer_door(office, EDITH)
	await t.click_visible(office.doorway_view.defer_button())
	office.doorway_view.close()
	await t._frames(1)
	office.turn_to(OfficeRoom.REAR)
	office.open_telephone()
	await t.click_visible(office.telephone_view.request_button(EDITH))
	office.telephone_view.close()
	office.return_to_chair()
	await t._frames(1)
	arrivals.advance(0.5)
	t._check(started == [HENRY, EDITH, EDITH] and window.is_passer_visible() and window.passer == session.content.character(EDITH_VISITOR).appearance,
		"a later appointment with the same person is a new visit, with its own silhouette")
	t._check(arrivals.advance(ArrivalDirector.DEFAULT_ARRIVAL_SECONDS) == EDITH and office.door.knock_count == knocks + 3, "and its own single knock")
	await t._free(office)


# --- Helpers -----------------------------------------------------------------------

## Waits (real frames) until the invitation fade has reached the consultation.
func _until_consultation_shows(office: HistorianOffice) -> void:
	for i in 600:
		if office.visitor_view.is_open() or not office.is_transitioning():
			return
		await t._frames(1)


func _until_fade_ends(office: HistorianOffice) -> void:
	for i in 900:
		if not office.is_transitioning():
			return
		await t._frames(1)
	t._check(false, "the fade ends")


func _close_any(office: HistorianOffice) -> void:
	for view: Variant in [office.shelf_view, office.notebook, office.telephone_view, office.map_view, office.calendar_view]:
		if view.is_open():
			view.close()
	office.return_to_chair()


## Sees a seated visitor out with real clicks, through the departing note if any.
func _see_out(office: HistorianOffice) -> void:
	for i in 2:
		if office.visitor_view.is_open():
			t._click(t._centre(office.visitor_view.close_button()))
			await t._frames(1)


## Answers the door with window coordinates, choosing `case_id` if several wait.
func _answer(office: HistorianOffice, case_id: StringName) -> void:
	t._click(t._to_window(t._centre(office.door)))
	await t._frames(2)
	if office.doorway_view.mode == DoorwayView.Mode.CHOOSER:
		t._click(t._to_window(t._centre(office.doorway_view.choice_button(case_id))))
		await t._frames(2)


func _progress_json(session: GameSession) -> String:
	return JSON.stringify(SaveCodec.encode(session)["progress"])


func _desk_snapshot(office: HistorianOffice) -> Array:
	var snapshot: Array = []
	for book_id in office.session.desk_resources():
		var object := office.book_object_for(book_id)
		snapshot.append([book_id, office.session.workspace.desk_entry(book_id).position, object.position, object.get_index()])
	return snapshot


func _decode_file(path: String) -> SaveCodec.Decoded:
	var decoded := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(path)), _library)
	t._check(decoded.is_ok(), "%s loads: %s" % [path.get_file(), "; ".join(decoded.errors)])
	return decoded if decoded.is_ok() else null


func _view_and_collect(session: GameSession, case_id: StringName, pages: Array) -> void:
	for page_id: StringName in pages:
		session.record_page_viewed(session.content.book_of_page(page_id), page_id)
		session.collect_evidence(case_id, page_id)


func _round_trip(session: GameSession) -> GameSession:
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(SaveCodec.encode(session))), _library)
	t._check(decoded.is_ok(), "the save round-trips: %s" % "; ".join(decoded.errors))
	return GameSession.new(_library, decoded.progress, decoded.workspace) if decoded.is_ok() else null


func _copy(from: String, to: String) -> void:
	var file := FileAccess.open(to, FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(from))
	file.close()


func _without_arthur(ids: Array[StringName]) -> Array[StringName]:
	return ids.filter(func(case_id: StringName) -> bool: return case_id != ARTHUR)
