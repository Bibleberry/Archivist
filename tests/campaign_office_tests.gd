class_name CampaignOfficeTests
extends RefCounted
## Build 029: the integrated campaign in the office, with real presses (mouse, touch
## and keys) where the office offers them. Cross-system transitions: the telephone
## ringing over an open book, answered, the call played to its end and the book back
## where it was; a knock in the evening, answered, the conversation at the door
## interrupted by a restart and resumed, and the room handed back; letters written in
## the writing case and the reply arriving sealed in the drop box; going out with the
## town plan, finding a place heard of, an ordinary conversation there; an interlude
## played over an open map and the map back; the journal listing what was heard; the
## filing cabinet holding the resolved inquiry; the weekday calendar; the weather in
## the window; the card catalogue and its "Find it"; and the phone-landscape size. Headless: it proves behaviour and layout
## bounds, not how anything looks or sounds.

const CAMPAIGN := "res://content/campaign/library.json"
const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"
const PHONE_LANDSCAPE := Vector2i(800, 360)

var t
var _library: LibraryLoader.Result


func _init(runner) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(CAMPAIGN)
	if not _library.is_ok():
		t._check(false, "the campaign loads for the office tests")
		return
	await _test_classic_library_unchanged()
	await _test_ring_over_book()
	await _test_knock_and_restart()
	await _test_letters()
	await _test_town_plan_and_place_conversation()
	await _test_interlude_journal_archive()
	await _test_phone_landscape()
	await _test_catalogue()


func _office(save := "", size := Vector2i.ZERO) -> HistorianOffice:
	t.root.size = size if size != Vector2i.ZERO else t.BASE_SIZE
	var office: HistorianOffice = load(t.OFFICE_SCENE).instantiate()
	office.library_path = CAMPAIGN
	office.save_path = save
	office.preloaded_library = null
	t.root.add_child(office)
	await t._frames(3)
	return office


func _click(control: Control) -> void:
	await t.click_visible(control)
	await t._frames(1)


func _evening(office: HistorianOffice) -> void:
	office._on_evening_requested(office.session.progress.day)
	await t._frames(1)
	if office.calendar_view.is_open():
		await _click(office.calendar_view.close_button())


func _morning(office: HistorianOffice) -> void:
	office._on_advance_requested(office.session.progress.day)
	await t._frames(1)
	if office.calendar_view.is_open():
		await _click(office.calendar_view.close_button())


func _solve(session: GameSession, case_id: StringName) -> bool:
	var solution: CaseData.Solution = _library.inquiry(case_id).solutions[0]
	for evidence_id in solution.required_evidence:
		var book_id := _library.book_of_page(evidence_id)
		if session.in_drop_box(book_id):
			session.open_parcel(_library.delivery_of(book_id).id)
			session.take_from_drop_box(book_id, false)
		session.record_page_viewed(book_id, evidence_id)
		session.collect_evidence(case_id, evidence_id)
	session.record_map_viewed(solution.map_id)
	session.inspect_pin(solution.map_id, solution.pin_id)
	session.propose_location(case_id, solution.map_id, solution.pin_id)
	return t.present(session, case_id).is_resolved()


func _test_classic_library_unchanged() -> void:
	var office: HistorianOffice = await t._new_office()
	t._check(office.world == null and office.find_child("WorldButtons", true, false) == null
		and office.find_child("OccurrenceBanner", true, false) == null,
		"the classic demo library keeps the office as it was: no world presenter, no extra fixtures")
	t._check(office.calendar.text == "Monday", "the calendar shows a weekday, never an accumulating day number")
	await t._free(office)


func _test_ring_over_book() -> void:
	var path: String = t.save_slot("campaign_ring")
	var office := await _office(path)
	var session := office.session
	t._check(office.world != null and office.world_buttons != null and office.calendar.text == "Monday",
		"the campaign office presents the world and its fixtures")
	t.take_on(session, EDITH)
	office._render_room()
	office.open_board()
	var book_id: StringName = &""
	for book: BookData in office._books.values():
		if book_id == &"" and session.is_available(book.id) and not book.is_scripture() and book.pages.size() > 1:
			book_id = book.id
	t._check(office.open_book(book_id), "a book that is to hand is open (%s)" % book_id)
	office.reader.next_page()
	await t._frames(1)
	var page_before := office.reader.current_page().id
	await t._frames(2)
	t._check(office.telephone_host.active_call_id == &"call_demo_carrow_followup" and office.telephone_ring_banner.visible
		and office.reader.is_open() and not office.world.banner.visible,
		"the telephone rings over the open book; one banner (the ring's), the book undisturbed")
	t._check(office.world.tick() == &"", "it rings once: a second look presents nothing more")
	t._check(String((office.find_child("TelephoneRingSound", true, false) as AudioStreamPlayer).bus) == AudioDirector.BUS_SFX
		and String(office._knock_player.bus) == AudioDirector.BUS_SFX, "the ring and the knock sound on the effects bus (its volume and audio-off apply)")
	await _click(office.telephone_ring_banner.answer_button())
	t._check(office.telephone_call_view.is_open() and not office.reader.is_open(), "answered with a press: the call is open")
	for _step in 12:
		var choice := office.telephone_call_view.choice_button(&"ask_to_post")
		if choice != null and choice.is_visible_in_tree():
			await _click(choice)
		elif office.telephone_call_view.continue_button() != null and office.telephone_call_view.continue_button().is_visible_in_tree() \
				and not office.telephone_call_view.continue_button().disabled:
			await _click(office.telephone_call_view.continue_button())
		else:
			break
	t._check(session.is_call_completed(&"call_demo_carrow_followup") and session.progress.story_flags.get("carrow_note_by_post") == true,
		"the call is played to its end: its outcome and effect recorded once, in the session")
	await _click(office.telephone_call_view.hang_up_button())
	t._check(office.reader.is_open() and office.reader.current_page().id == page_before and not office.telephone_call_view.is_open(),
		"hanging up returns to the same book at the same page")
	await t._free(office)
	var again := await _office(path)
	t._check(again.session.is_call_completed(&"call_demo_carrow_followup") and again.world.tick() == &""
		and not again.telephone_ring_banner.visible, "after a restart the call is not offered again")
	await t._free(again)


func _test_knock_and_restart() -> void:
	var path: String = t.save_slot("campaign_knock")
	var office := await _office(path)
	var session := office.session
	await _evening(office)
	t._check(office.world.tick() == &"" and not office.world.banner.visible, "the first evening is quiet: the knock is authored for a later one")
	await _morning(office)
	t._check(office.calendar.text == "Tuesday", "the next morning the calendar turns to Tuesday")
	var knocks: int = office.door.knock_count
	await _evening(office)
	office.world.tick()
	t._check(office.world.banner_occurrence() == &"occurrence_campaign_lamplighter" and office.world.banner.visible
		and office.world.banner.heading_text() == "Someone knocks at the door." and office.door.knock_count == knocks + 1,
		"in the evening a knock: the door knocks once and the banner captions it")
	t._check(office.world.banner.primary_button().has_focus(), "the banner's answer has the keyboard focus")
	t._key(KEY_ENTER)
	await t._frames(1)
	t._check(office.world.encounter_view.visible and session.in_conversation(), "Enter answers the door: the conversation begins")
	office.world.encounter_view.press_continue()
	await t._frames(1)
	await t._free(office)

	var resumed := await _office(path)
	t._check(resumed.world.encounter_view.visible and resumed.session.in_conversation(),
		"after a restart the conversation at the door is resumed where it was")
	for _step in 20:
		if not resumed.world.encounter_view.visible:
			break
		if not resumed.world.encounter_view.choice_buttons.is_empty() and resumed.world.encounter_view.choice_buttons[0].is_visible_in_tree():
			await _click(resumed.world.encounter_view.choice_buttons[0])
		else:
			await _click(resumed.world.encounter_view.continue_button)
	t._check(not resumed.world.encounter_view.visible and resumed.session.story.state.state_of(&"occurrence_campaign_lamplighter") == StoryState.ACKNOWLEDGED
		and resumed.facing() == OfficeRoom.DESK and resumed.is_at_desk(),
		"the conversation ends; the knock is acknowledged once and the office is handed back")
	await t._free(resumed)


func _test_letters() -> void:
	var office := await _office(t.save_slot("campaign_letters"))
	var session := office.session
	office.turn_to(OfficeRoom.REAR)
	await t._frames(1)
	office.open_inbox()
	t._check(office.inbox_view.is_open() and office.inbox_view.take_button(&"writing_case") != null, "the correspondence tray offers the writing case")
	await _click(office.inbox_view.take_button(&"writing_case"))
	t._check(office.writing_case_view.is_open() and not office.inbox_view.is_open(), "the writing case opens from the tray")
	var draft := office.writing_case_view.action_button("draft", &"req_campaign_survey_notebooks")
	t._check(draft != null and office.writing_case_view.action_button("draft", &"req_campaign_university_query") == null,
		"only someone known of can be written to")
	await _click(draft)
	await _click(office.writing_case_view.action_button("send", &"req_campaign_survey_notebooks"))
	t._check(session.letter_status(&"req_campaign_survey_notebooks") == CorrespondenceState.SENT
		and office.writing_case_view.displayed_text().contains("Awaiting a reply"), "drafted and sent with presses; it awaits its reply")
	await _click(office.writing_case_view.close_button())
	await t.back_to_chair(office)
	await _evening(office)
	await _morning(office)
	t._check(session.drop_box_packages().any(func(d: DeliveryData) -> bool: return d.id == &"delivery_campaign_archive_reply")
		and office.drop_box.visible, "the next morning the reply is in the drop box")
	await t._free(office)


func _test_town_plan_and_place_conversation() -> void:
	var office := await _office(t.save_slot("campaign_town"))
	var session := office.session
	office.open_travel()
	t._check(office.travel_sheet.is_open() and office.travel_sheet.plan_button() != null and office.travel_sheet.go_button(&"loc_demo_record_office") != null
		and office.travel_sheet.go_button(&"loc_demo_market_hall") == null,
		"going out: the record office is on the plan from the start; the market hall is not even listed")
	await _click(office.travel_sheet.go_button(&"loc_demo_record_office"))
	t._check(session.location_id() == &"loc_demo_record_office", "pressed Go: at the record office")
	session.record_discovery(&"feat_demo_record_clerk")
	t._check(session.progress.town.is_heard_of(&"loc_town_market_hall"), "what the clerk said: the market hall is heard of")
	office.location_view.refresh()
	await _click(office.location_view.leave_button())
	await _click(office.travel_sheet.plan_button())
	var plan := office.town_plan_sheet
	t._check(plan.is_open() and plan.button("find:loc_town_market_hall") != null and plan.notes_text().contains("Tanner Street"),
		"the town plan lists the place heard of, with the directions the player holds")
	await _click(plan.button("find:loc_town_market_hall"))
	var at: Vector2 = plan.canvas.get_global_rect().position + plan.canvas.map_to_canvas(Vector2(0.765, 0.27))
	t._click(t._to_window(at))
	await t._frames(1)
	t._check(session.progress.town.is_established(&"loc_town_market_hall") and plan.button("go:loc_town_market_hall") != null,
		"a press on the plan where the directions lead marks it; it can be gone to")
	await _click(plan.button("go:loc_town_market_hall"))
	t._check(session.location_id() == &"loc_demo_market_hall" and not plan.is_open(), "gone to the market hall")
	await _click(office.location_view.hotspot(&"feat_campaign_apple_stall"))
	var sheet := office.location_view.feature_sheet
	t._check(sheet.is_open() and sheet.speak_button() != null, "a person here can be spoken with")
	await _click(sheet.speak_button())
	t._check(office.world.encounter_view.visible, "the conversation is shown at the place")
	for _step in 20:
		if not office.world.encounter_view.visible:
			break
		if not office.world.encounter_view.choice_buttons.is_empty() and office.world.encounter_view.choice_buttons[0].is_visible_in_tree():
			await _click(office.world.encounter_view.choice_buttons[0])
		else:
			await _click(office.world.encounter_view.continue_button)
	t._check(not office.world.encounter_view.visible and office.location_view.is_open() and session.location_id() == &"loc_demo_market_hall"
		and not session.progress.heard_information.is_empty(), "it ends at the place, and what was heard is kept")
	await t._free(office)


func _test_interlude_journal_archive() -> void:
	var path: String = t.save_slot("campaign_interlude")
	var office := await _office(path)
	var session := office.session
	t.take_on(session, EDITH)
	session.present_occurrence(&"occurrence_campaign_carrow_rings")
	session.complete_call(&"call_demo_carrow_followup", &"carrow_visit_arranged")
	for _i in 2:
		session.begin_night(session.progress.day)
		session.advance_day(session.progress.day)
	t._check(_solve(session, EDITH) and session.story.current_chapter().id == &"chapter_campaign_two"
		and session.take_from_drop_box(&"book_campaign_chapter_two_letter", false)
		and session.record_page_viewed(&"book_campaign_chapter_two_letter", &"page_campaign_chapter_two_letter_1"),
		"set up: the second chapter, its letter read")
	office._render_room()
	await t._free(office)
	office = await _office(path)
	session = office.session
	await _evening(office)
	office.open_map(&"map_demo_valley")
	await t._frames(1)
	t._check(office.map_view.is_open() and office.world.tick() == &"", "an interlude waits while the map is open")
	office.map_view.close()
	await t._frames(1)
	office.world.tick()
	t._check(office.world.banner_occurrence() == &"occurrence_campaign_lamplighter",
		"the knock left unanswered in the first chapter is not lost: it comes first")
	await _click(office.world.banner.secondary_button())
	await t._frames(1)
	office.world.tick()
	t._check(office.world.banner_occurrence() == &"occurrence_campaign_evening_road" and office.world.banner.visible,
		"with nothing open it is announced")
	await _click(office.world.banner.primary_button())
	t._check(office.world.interlude_player.visible and session.in_interlude(), "the illustrated interlude plays")
	for _step in 20:
		if not office.world.interlude_player.visible:
			break
		await _click(office.world.interlude_player.next_button)
		await t._frames(2)
	t._check(not office.world.interlude_player.visible and session.story.state.state_of(&"occurrence_campaign_evening_road") == StoryState.ACKNOWLEDGED
		and office.is_at_desk(), "it ends; the office is as it was")
	t._check(office.open_archive() and office.archive_view.folder_button(EDITH) != null, "the filing cabinet holds the resolved inquiry")
	await _click(office.archive_view.folder_button(EDITH))
	t._check(office.archive_view.showing == EDITH and office.archive_view.displayed_text().contains("Evidence presented")
		and not office.archive_view.subtitle_text().contains("Day "), "its dossier opens, dated by weekday")
	await _click(office.archive_view.close_button())
	t._check(office.open_journal() and office.journal_panel.visible, "the journal opens from the seated view")
	office.journal_panel.close()
	await t._frames(1)
	t._check(office.is_at_desk(), "closing the journal returns to the desk")
	await t._free(office)


func _test_phone_landscape() -> void:
	var office := await _office(t.save_slot("campaign_phone"), PHONE_LANDSCAPE)
	var session := office.session
	t.take_on(session, EDITH)
	session.present_occurrence(&"occurrence_campaign_carrow_rings")
	session.complete_call(&"call_demo_carrow_followup", &"carrow_post_arranged")
	session.begin_night(1)
	session.advance_day(1)
	await _evening(office)
	office.world.tick()
	var view := office.get_viewport_rect().grow(0.5)
	t._check(office.world.banner.visible and view.encloses(office.world.banner.primary_button().get_global_rect())
		and view.encloses(office.world.banner.secondary_button().get_global_rect()),
		"on a phone held sideways the knock's buttons are on screen")
	await _click(office.world.banner.secondary_button())
	t._check(not office.world.banner.visible and session.story.is_held(&"occurrence_campaign_lamplighter"),
		"\"Not now\": the knock is held for later")
	t._check(office.open_writing_case() and view.encloses(office.writing_case_view.close_button().get_global_rect()),
		"the writing case fits")
	await _click(office.writing_case_view.close_button())
	for b in office.world_buttons.get_children():
		t._check(view.encloses((b as Control).get_global_rect()), "%s is on screen at phone size" % (b as Button).text)
	await t._free(office)


## The card catalogue (Build 023 laboratory, integrated): cards only for what can be
## known, filed by title and author, searched, and "Find it" turning to the place.
func _test_catalogue() -> void:
	var office := await _office(t.save_slot("campaign_catalogue"))
	var session := office.session
	var before := JSON.stringify(SaveCodec.encode(session))
	t._check(office.world_buttons.find_child("WorldCatalogue", false, false) != null, "the seated view offers the catalogue")
	await _click(office.world_buttons.find_child("WorldCatalogue", false, false))
	var view := office.catalogue_view
	t._check(view.is_open() and office.is_world_view_open(), "the catalogue opens over the office")
	var shown := view.shown_cards()
	t._check(shown.has(&"book_demo_valley_survey_notebook") and shown.has(&"artifact_demo_mounted_photograph")
		and not shown.has(&"book_demo_carrow_letter") and not shown.has(&"artifact_demo_wooden_token"),
		"cards for what is known only: nothing yet to come is listed")
	t._check(view.displayed_text().contains("Kept: the bookshelf") and view.displayed_text().contains("On your desk now"),
		"each card says where the thing is kept, or that it is on the desk")
	await _click(view._file_buttons[Catalogue.AUTHOR])
	t._check(view.file == Catalogue.AUTHOR and view.displayed_text().contains("An unnamed surveyor")
		and view.displayed_text().contains("filed by title only"), "the authors file, with the unattributed noted")
	view.search("valley")
	t._check(view.shown_cards() == ([&"book_demo_valley_marks", &"book_demo_valley_survey_notebook"] as Array[StringName]),
		"a search finds titles by a word, in title order")
	view.search("surveyor")
	t._check(view.shown_cards() == ([&"book_demo_valley_survey_notebook"] as Array[StringName]), "and by an author's word")
	view.search("josephus kingdoms")
	t._check(view.shown_cards() == ([&"book_demo_herodian_handbook"] as Array[StringName]), "every word must match")
	view.search("zzz")
	t._check(view.shown_cards().is_empty() and view.displayed_text().contains("No card matches"), "no match says so")
	t._check(JSON.stringify(SaveCodec.encode(session)) == before, "the catalogue changes nothing in the game")

	view.search("survey")
	await _click(view.find_button(&"book_demo_valley_survey_notebook"))
	var spine := office.shelf_view.spine_for(&"book_demo_valley_survey_notebook")
	t._check(not view.is_open() and office.shelf_view.is_open() and office.facing() == OfficeRoom.wall_of(WorkspaceState.VIEW_SHELF)
		and spine != null and spine.has_focus(), "\"Find it\": turned to the bookshelf, the book in focus")
	await _click(office.shelf_view.close_button())
	await t.back_to_chair(office)

	office.open_catalogue()
	view.search("photograph")
	await _click(view.find_button(&"artifact_demo_mounted_photograph"))
	t._check(office.cabinet_view.is_open() and office.cabinet_view.look_button(&"artifact_demo_mounted_photograph").has_focus(),
		"an object: the specimen cabinet, with it in focus")
	await _click(office.cabinet_view.close_button())
	await t.back_to_chair(office)

	office.open_catalogue()
	view.search("handling")
	await _click(view.find_button(&"book_demo_handling_old_books"))
	t._check(office.facing() == OfficeRoom.BOARD and office.desk_object_for(&"book_demo_handling_old_books").has_focus(),
		"on the desk: the working board, with it in focus")
	await t.back_to_chair(office)

	for day in range(1, 5):
		session.begin_night(day)
		session.advance_day(day)
	var token := &"artifact_demo_wooden_token"
	var parcel := _library.delivery_of(token)
	t._check(session.in_drop_box(token) and parcel.is_parcel() and not Catalogue.is_known(session, token)
		and not Catalogue.build(session).search("token").has(token), "something still sealed in a parcel has no card")
	session.open_parcel(parcel.id)
	t._check(Catalogue.is_known(session, token) and Catalogue.build(session).whereabouts(token).begins_with("In the drop box"),
		"once the parcel is open it has a card: in the drop box")
	t._check(office.find_in_room(token) and office.drop_box_view.is_open() and office.drop_box_view.home_button(token).has_focus(),
		"\"Find it\": the drop box, with it in focus")
	await _click(office.drop_box_view.home_button(token))
	await _click(office.drop_box_view.close_button())
	t._check(office.find_in_room(token) and office.cabinet_view.is_open() and office.cabinet_view.look_button(token).has_focus(),
		"put away, it is found in the specimen cabinet")
	await _click(office.cabinet_view.close_button())
	await t.back_to_chair(office)
	var letter := &"book_demo_professor_letter"
	t._check(session.in_drop_box(letter) and Catalogue.is_known(session, letter), "a letter in the drop box is in plain sight: it has a card")
	session.take_from_drop_box(letter, false)
	t._check(office.find_in_room(letter) and office.inbox_view.is_open() and office.inbox_view.letter_button(letter).has_focus(),
		"a letter is found in the correspondence tray")
	t._check(not office.find_in_room(&"book_demo_carrow_letter"), "nothing unknown can be found")
	await t._free(office)
