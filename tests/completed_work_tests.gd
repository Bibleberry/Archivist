class_name CompletedWorkTests
extends RefCounted
## Build 008 playtest follow-up: completed work stops crowding the working views.
## - The research notebook lists open inquiries (and questions not yet heard); resolved
##   inquiries move to a completed-inquiries archive one button away, kept whole and
##   revisitable. Which list shows is presentation only: no save field.
## - The telephone lists people with an inquiry received and not resolved first,
##   wherever they are, then everyone else who left word, each group in the order they
##   left word, with every detail and valid call kept.

const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"
const ARTHUR := &"case_demo_road_from_egypt"
const MABEL := &"case_demo_grandmothers_token"
const EDITH_VISITOR := &"char_demo_edith_carrow"
const HENRY_VISITOR := &"char_demo_henry_ashdown"
const ARTHUR_VISITOR := &"char_demo_arthur_penrose"
const MABEL_VISITOR := &"char_demo_mabel_hurst"
const DAYBOOK := &"book_demo_market_daybook"
const SURVEY := &"book_demo_valley_survey_notebook"
const P_SPRING := &"page_demo_daybook_spring_rains"
const P_RETURN := &"page_demo_survey_return"
const MAP_ID := &"map_demo_valley"
const FORD := &"loc_demo_north_ford"
const PHONE_LANDSCAPE := Vector2i(800, 360)

var t
var _library: LibraryLoader.Result


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(t.LIBRARY)
	_test_contact_priority_rules()
	for size: Vector2i in [t.BASE_SIZE, PHONE_LANDSCAPE]:
		await _test_telephone_order_in_office(size)
		await _test_notebook_archive_in_office(size)


## Day 5, with every kind of contact: Edith (left word first) resolved; Henry (second)
## open and at home; Arthur (third) asked to come another time; Mabel (fourth) open.
func _mixed_session() -> GameSession:
	var session := GameSession.new(_library)
	t._check(t.take_on(session, EDITH), "Edith's inquiry is taken on")
	for page: StringName in [P_SPRING, P_RETURN]:
		session.record_page_viewed(session.content.book_of_page(page), page)
		session.collect_evidence(EDITH, page)
	session.inspect_pin(MAP_ID, FORD)
	session.propose_location(EDITH, MAP_ID, FORD)
	t._check(t.present(session, EDITH).is_resolved(), "and resolved")
	session.advance_day(1)
	t._check(t.take_on(session, HENRY), "Henry's inquiry is taken on")
	for day in [2, 3]:
		session.advance_day(day)
	session.announce_arrival(ARTHUR)
	t._check(session.defer_at_door(ARTHUR), "Arthur is asked to come another time")
	session.advance_day(4)
	t._check(t.take_on(session, MABEL), "Mabel's inquiry is taken on")
	return session


func _test_contact_priority_rules() -> void:
	var session := _mixed_session()
	t._check(session.known_contacts() == [EDITH_VISITOR, HENRY_VISITOR, ARTHUR_VISITOR, MABEL_VISITOR],
		"four contacts, in the order they left word: %s" % [session.known_contacts()])
	t._check(session.contacts_by_priority() == [HENRY_VISITOR, MABEL_VISITOR, EDITH_VISITOR, ARTHUR_VISITOR],
		"open inquiries first, then the rest, each in the order they left word: %s" % [session.contacts_by_priority()])
	t._check(session.has_open_inquiry(HENRY_VISITOR) and session.has_open_inquiry(MABEL_VISITOR)
		and not session.has_open_inquiry(EDITH_VISITOR) and not session.has_open_inquiry(ARTHUR_VISITOR),
		"a resolved inquiry and a question not yet heard are not open inquiries")
	# Wherever Henry is, he stays first; nothing about him or anyone else is lost.
	var stages := {
		"expected": func() -> bool: return session.request_return(HENRY) == GameSession.ReturnRequest.REQUESTED,
		"at the door": func() -> bool: return session.announce_arrival(HENRY),
		"seated": func() -> bool: return session.seat_visitor(HENRY),
	}
	for stage: String in stages:
		var moved: bool = stages[stage].call()
		t._check(moved and session.contacts_by_priority() == [HENRY_VISITOR, MABEL_VISITOR, EDITH_VISITOR, ARTHUR_VISITOR],
			"Henry %s: still listed first (%s)" % [stage, session.contacts_by_priority()])
	t._check(session.is_resolved(EDITH) and not session.is_received(ARTHUR) and session.known_contacts().size() == 4,
		"ordering changes nothing: Edith's inquiry stays resolved, Arthur's unheard, no contact dropped")
	# Only the order of the list depends on open inquiries: a fresh game has none.
	t._check(GameSession.new(_library).contacts_by_priority().is_empty(), "nobody is listed before they leave word")


func _office_with(session: GameSession, slot_name: String) -> HistorianOffice:
	var path: String = t.save_slot(slot_name)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(SaveCodec.encode(session)))
	file.close()
	return await t._new_office(path)


func _test_telephone_order_in_office(window_size: Vector2i) -> void:
	var office := await _office_with(_mixed_session(), "completed_phone_%d" % window_size.x)
	t.root.size = window_size
	await t._frames(3)
	await t.go_to(office, office.telephone)
	t._click(t._to_window(t._centre(office.telephone)))
	await t._frames(2)
	var phone := office.telephone_view
	t._check(phone.is_open(), "the telephone opens at %s" % window_size)
	var order: Array[StringName] = [HENRY_VISITOR, MABEL_VISITOR, EDITH_VISITOR, ARTHUR_VISITOR]
	var heights: Array[float] = []
	for person in order:
		var portrait := phone.portrait_for(person)
		heights.append(portrait.global_position.y if portrait else -1.0)
	var sorted := heights.duplicate()
	sorted.sort()
	t._check(not heights.has(-1.0) and heights == sorted, "top to bottom: Henry, Mabel, then Edith, Arthur at %s (%s)" % [window_size, heights])
	var text := phone.displayed_text()
	t._check(text.contains(TelephoneView.ACTIVE_HEADING) and text.contains(TelephoneView.OTHERS_HEADING)
		and text.find(TelephoneView.ACTIVE_HEADING) < text.find("Henry") and text.find(TelephoneView.OTHERS_HEADING) < text.find("Edith Carrow"),
		"the two groups are headed at %s" % window_size)
	t._check(phone.request_button(HENRY) != null and phone.request_button(MABEL) != null and phone.request_button(ARTHUR) != null
		and phone.request_button(EDITH) == null and text.contains("“Kell's Crossing”: resolved.") and text.contains("not yet taken on"),
		"every valid call is still offered, and none for the resolved inquiry, at %s" % window_size)
	for person in order:
		var contact := _library.character(person).contact
		t._check(text.contains(contact.instructions), "%s's contact details are all still shown" % person)
	# The first call offered is an open inquiry's, so keyboard focus starts there.
	await t.click_visible(phone.request_button(MABEL))
	await t._frames(1)
	t._check(office.session.visit_stage(MABEL) == ProgressState.VISIT_ARRIVING and phone.confirmation_text().contains("Mabel"),
		"asking Mabel back works as before at %s" % window_size)
	t._check(phone.portrait_for(MABEL_VISITOR) != null and phone.portrait_for(MABEL_VISITOR).global_position.y < phone.portrait_for(EDITH_VISITOR).global_position.y,
		"on her way, Mabel stays among the open inquiries at %s" % window_size)
	await t._free(office)


func _test_notebook_archive_in_office(window_size: Vector2i) -> void:
	var session := _mixed_session()
	var office := await _office_with(session, "completed_notebook_%d" % window_size.x)
	session = office.session
	t.root.size = window_size
	await t._frames(3)
	t._click(t._to_window(t._centre(office.notebook_button)))
	await t._frames(2)
	var notebook := office.notebook
	var text := notebook.displayed_text()
	t._check(notebook.is_open() and not notebook.is_showing_archive() and text.contains("An Honest Measure (open)") and text.contains("Not yet heard")
		and not text.contains("Kell's Crossing") and notebook.summary_for(EDITH) == null,
		"the notebook opens on the open inquiries and the unheard question, without the resolved one, at %s" % window_size)
	var archive := notebook.archive_button()
	t._check(archive != null and archive.text == "Completed (1)" and t._inside(archive.get_global_rect(), office.get_global_rect()),
		"a Completed button beside Close says one is kept there, at %s" % window_size)
	if archive == null:
		await t._free(office)
		return
	# A finger opens the archive.
	var at: Vector2 = t._to_window(t._centre(archive))
	t._touch(at, true)
	t._touch(at, false)
	await t._frames(2)
	text = notebook.displayed_text()
	t._check(notebook.is_showing_archive() and text.contains("Kell's Crossing (resolved)") and text.contains("Asked by Edith Carrow")
		and text.contains(_library.inquiry(EDITH).task_summary) and text.contains("The findings you presented")
		and text.contains("Edith Carrow said:") and not text.contains("An Honest Measure") and not text.contains("Not yet heard"),
		"a tap shows the completed inquiry whole: who asked, the question, the findings and what she said, at %s" % window_size)
	var summary := notebook.summary_for(EDITH)
	t._check(summary != null and summary.displayed_text().contains("Third Week of Spring") and summary.remove_button(P_SPRING) == null
		and notebook.select_button(EDITH) == null and notebook.hint_button(EDITH) == null,
		"its findings are listed read-only, as before")
	t._check(session.is_resolved(EDITH) and session.findings(EDITH).evidence == [P_SPRING, P_RETURN] and session.progress.demonstrated_connections.size() == 2,
		"looking at the archive changes nothing")
	# The mouse goes back.
	await t.click_visible(notebook.archive_button())
	await t._frames(1)
	t._check(not notebook.is_showing_archive() and notebook.displayed_text().contains("An Honest Measure (open)") and notebook.archive_button().text == "Completed (1)",
		"Open inquiries goes back to the working list at %s" % window_size)
	# Presentation only: what the save holds is unchanged by switching.
	await t.click_visible(notebook.archive_button())
	notebook.close()
	await t._frames(1)
	office.open_notebook()
	t._check(not notebook.is_showing_archive(), "opened again, the notebook starts on the working list")
	await t._free(office)
