class_name TelephoneTests
extends RefCounted
## Build 019 — The Ringing Telephone: domain, loader, host lifecycle, caller
## disclosure, blocking/deferral, day/night triggers, save/reload round trip,
## repeated-input idempotency, accessibility, and office integration tests.

const CALLS_DIR := "res://content/calls"
const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"
const BOOK_A := &"book_demo_handling_old_books"

var t: SceneTree


func _init(runner: SceneTree) -> void:
	t = runner


func run() -> void:
	_test_catalog_loads_and_validates()
	_test_loader_rejects_broken_and_disclosing_calls()
	_test_synthesized_audio_streams()
	_test_host_day_night_and_idempotency()
	_test_host_save_reload_round_trip()
	await _test_office_incoming_during_study_and_resume()
	await _test_office_decline_and_outgoing_appointment()
	await _test_office_blocked_consultation_defers_then_rings()
	await _test_accessibility_and_narrow_viewport()


func _test_catalog_loads_and_validates() -> void:
	var lib: LibraryLoader.Result = LibraryLoader.load_file(t.LIBRARY)
	t._check(lib.is_ok(), "library loads for telephone call validation")
	var loaded := TelephoneCallLoader.load_directory(CALLS_DIR, lib)
	var errors: PackedStringArray = loaded["errors"]
	var calls: Dictionary = loaded["calls"]
	t._check(errors.is_empty(), "all authored calls in content/calls/ validate cleanly: %s" % ", ".join(errors))
	t._check(calls.has(&"call_demo_carrow_followup"), "incoming Carrow call loaded")
	t._check(calls.has(&"call_demo_night_station"), "night station call loaded")
	t._check(calls.has(&"call_demo_outgoing_ashdown"), "outgoing Ashdown call loaded")


func _test_loader_rejects_broken_and_disclosing_calls() -> void:
	var lib: LibraryLoader.Result = LibraryLoader.load_file(t.LIBRARY)
	var broken := {
		"schema_version": 1,
		"id": "call_broken_link",
		"title": "Broken",
		"direction": "incoming",
		"beats": [
			{"id": "b1", "speaker": "caller", "text": "Hi", "next_beat_id": "missing_beat"}
		]
	}
	var res_broken := TelephoneCallLoader.parse_dict(broken, "mem", lib)
	t._check(not res_broken.is_ok(), "loader rejects broken next_beat_id")

	var cyclic := {
		"schema_version": 1,
		"id": "call_cycle",
		"title": "Cycle",
		"direction": "incoming",
		"beats": [
			{"id": "b1", "speaker": "caller", "text": "One", "next_beat_id": "b2"},
			{"id": "b2", "speaker": "caller", "text": "Two", "next_beat_id": "b1"}
		]
	}
	var res_cycle := TelephoneCallLoader.parse_dict(cyclic, "mem", lib)
	t._check(not res_cycle.is_ok(), "loader rejects cyclic beat links")

	var leaky := {
		"schema_version": 1,
		"id": "call_leaky",
		"title": "Leaky",
		"direction": "incoming",
		"character_id": "char_demo_edith_carrow",
		"initial_caller_known": false,
		"beats": [
			{"id": "b1", "speaker": "operator", "text": "Connecting Edith Carrow now.", "reveals_caller": false},
			{"id": "b2", "speaker": "caller", "text": "Hello.", "reveals_caller": true}
		]
	}
	var res_leaky := TelephoneCallLoader.parse_dict(leaky, "mem", lib)
	t._check(not res_leaky.is_ok(), "loader rejects beat that discloses caller name before reveals_caller")


func _test_synthesized_audio_streams() -> void:
	var ring := TelephoneRingSound.ring_stream()
	var click := TelephoneRingSound.click_stream()
	t._check(ring != null and ring.data.size() > 1000, "synthesized telephone ring WAV has audio samples")
	t._check(click != null and click.data.size() > 100, "synthesized receiver click WAV has audio samples")


func _test_host_day_night_and_idempotency() -> void:
	var lib: LibraryLoader.Result = LibraryLoader.load_file(t.LIBRARY)
	var host := TelephoneHost.new()
	var errs := host.load_catalog(CALLS_DIR, lib)
	t._check(errs.is_empty(), "TelephoneHost loads catalog without errors")

	host.set_time_of_day(TelephoneCallData.TIME_DAY)
	t._check(host.offer_incoming_call(&"call_demo_night_station") == &"wrong_time",
		"night call is not offered during day host input")
	host.set_time_of_day(TelephoneCallData.TIME_NIGHT)
	t._check(host.offer_incoming_call(&"call_demo_night_station") == &"ringing",
		"night call rings when host time_of_day is night")
	t._check(host.answer_call(), "answering ringing night call succeeds")
	t._check(not host.answer_call(), "repeated answer_call is idempotent and returns false")
	t._check(not host.caller_revealed, "caller identity is not revealed on beat 1")
	t._check(host.current_speaker_attribution(lib) == "Unidentified caller",
		"speaker attribution hides caller name before disclosure")
	t._check(host.advance_beat(), "advance to beat 2")
	t._check(host.caller_revealed, "caller identity becomes revealed on beat 2")
	t._check(host.current_speaker_attribution(lib) == "Arthur Penrose",
		"speaker attribution shows Arthur Penrose after disclosure")
	t._check(host.advance_beat(), "advance to beat 3")
	t._check(host.advance_beat(), "advance past final beat ends call")
	t._check(host.state == TelephoneHost.STATE_ENDED, "call lifecycle reaches STATE_ENDED")
	t._check(not host.advance_beat(), "repeated advance_beat after end does nothing")


func _test_host_save_reload_round_trip() -> void:
	var lib: LibraryLoader.Result = LibraryLoader.load_file(t.LIBRARY)
	var host := TelephoneHost.new()
	host.load_catalog(CALLS_DIR, lib)
	host.set_time_of_day(TelephoneCallData.TIME_DAY)
	host.set_audio_muted(true)
	host.adjust_text_scale(1)
	host.offer_incoming_call(&"call_demo_carrow_followup")
	host.answer_call()
	host.advance_beat() # beat_greeting (reveals Edith Carrow)

	var path: String = t.TEST_SAVE_ROOT + "/telephone_proto_test.json"
	t._check(host.save_to_file(path) == OK, "prototype state saves to isolated JSON file")

	var reloaded := TelephoneHost.new()
	reloaded.load_catalog(CALLS_DIR, lib)
	var load_res := reloaded.load_from_file(path, lib)
	t._check(load_res.get("ok", false), "prototype state reloads cleanly")
	t._check(reloaded.state == TelephoneHost.STATE_ACTIVE, "reloaded call remains ACTIVE")
	t._check(reloaded.active_call_id == &"call_demo_carrow_followup", "reloaded active_call_id matches")
	t._check(reloaded.current_beat_id == &"beat_greeting", "reloaded current_beat_id matches")
	t._check(reloaded.caller_revealed, "reloaded caller_revealed matches")
	t._check(reloaded.audio_muted and reloaded.text_scale_step == 1, "reloaded accessibility settings match")

	var bad := reloaded.from_dict({"version": 1, "state": "active", "active_call_id": "nonexistent", "current_beat_id": "x"})
	t._check(not bad.get("ok", true), "from_dict rejects unknown call ID")


func _test_office_incoming_during_study_and_resume() -> void:
	var save_path: String = t.TEST_SAVE_ROOT + "/telephone_study.json"
	var office: HistorianOffice = await t._new_office(save_path)
	# Open a book at the working board (where desk books are read since Build 012) and
	# turn to page 2.
	await t.open_board(office)
	t._check(office.open_book(BOOK_A), "open book for study")
	await t._frames(2)
	var next_btn: Button = office.reader.get_node("%NextButton")
	t._click(t._centre(next_btn))
	await t._frames(2)
	var page_before := office.reader.current_page().id
	t._check(page_before != &"", "reading a specific page before call")

	# Offer incoming call while reading.
	t._check(office.offer_telephone_call(&"call_demo_carrow_followup") == &"ringing",
		"incoming call rings while player is reading a book")
	await t._frames(2)
	t._check(office.reader.is_open(), "ringing does not destroy or close the open book")
	t._check(office.telephone_ring_banner.visible, "accessible ring banner is visible")
	t._check(not office.telephone_ring_banner.summary_text().contains("Edith"),
		"ring banner does not disclose caller identity")

	# Answer the call.
	t._click(t._centre(office.telephone_ring_banner.answer_button()))
	await t._frames(2)
	t._check(office.telephone_call_view.is_open(), "telephone conversation view opens on answer")
	t._check(not office.reader.is_open(), "book reader is suspended during conversation")
	t._check(office.telephone_call_view.caller_name_text() == "Voice on the line",
		"caller card hides Edith Carrow on operator beat")

	# Advance to greeting (reveals caller), then question, then pick choice, then hang up.
	t._click(t._centre(office.telephone_call_view.continue_button()))
	await t._frames(2)
	t._check(office.telephone_call_view.caller_name_text() == "Edith Carrow",
		"caller card reveals Edith Carrow once established")

	t._click(t._centre(office.telephone_call_view.continue_button()))
	await t._frames(2)
	var bring_btn := office.telephone_call_view.choice_button(&"ask_to_bring")
	t._check(bring_btn != null, "response choice button is shown")
	t._click(t._centre(bring_btn))
	await t._frames(2)
	t._click(t._centre(office.telephone_call_view.continue_button()))
	await t._frames(2)
	t._check(office.telephone_host.state == TelephoneHost.STATE_ENDED, "conversation reached end")

	# Hang up & return -> restores exact book and page.
	t._click(t._centre(office.telephone_call_view.hang_up_button()))
	await t._frames(2)
	t._check(not office.telephone_call_view.is_open(), "call view closed after hang up")
	t._check(office.reader.is_open() and office.reader.current_page().id == page_before,
		"hanging up restores the exact open book and page")
	await t._free(office)


func _test_office_decline_and_outgoing_appointment() -> void:
	var save_path: String = t.TEST_SAVE_ROOT + "/telephone_outgoing.json"
	var office: HistorianOffice = await t._new_office(save_path)
	# Advance to Day 2 so Henry Ashdown is eligible and arrives.
	office.session.advance_day(1)
	office.arrivals.advance(ArrivalDirector.DEFAULT_ARRIVAL_SECONDS + 0.1)
	await t._frames(2)
	office.arrivals.advance(ArrivalDirector.DEFAULT_ARRIVAL_SECONDS + 0.1)
	await t._frames(2)
	office.session.defer_at_door(HENRY)
	t._check(office.session.knows_contact(&"char_demo_henry_ashdown"), "Henry Ashdown contact is known")

	# Test declining an incoming call.
	t._check(office.offer_telephone_call(&"call_demo_carrow_followup") == &"ringing", "offer call to decline")
	await t._frames(2)
	t._click(t._centre(office.telephone_ring_banner.decline_button()))
	await t._frames(2)
	t._check(not office.telephone_ring_banner.visible, "declining hides ring banner")
	t._check(office.telephone_host.missed_calls.has(&"call_demo_carrow_followup"), "missed call recorded")

	# Turn to rear wall, open telephone directory, and place outgoing call to Henry Ashdown.
	t._check(office.turn_to(OfficeRoom.REAR), "turn to rear wall")
	t._check(office.open_telephone(), "open telephone directory")
	await t._frames(2)
	var out_btn := office.telephone_view.outgoing_button(&"call_demo_outgoing_ashdown")
	t._check(out_btn != null, "outgoing call button is shown for Henry Ashdown")
	t._click(t._centre(out_btn))
	await t._frames(2)
	t._check(office.telephone_call_view.is_open(), "outgoing call opens TelephoneCallView")
	t._click(t._centre(office.telephone_call_view.continue_button()))
	await t._frames(2)
	t._click(t._centre(office.telephone_call_view.continue_button()))
	await t._frames(2)
	var send_btn := office.telephone_call_view.choice_button(&"send_boy")
	t._check(send_btn != null, "outgoing choice button is shown")
	t._click(t._centre(send_btn))
	await t._frames(2)
	t._click(t._centre(office.telephone_call_view.continue_button()))
	await t._frames(2)
	t._check(office.session.visit_stage(HENRY) == ProgressState.VISIT_ARRIVING,
		"outgoing call choice requested Henry Ashdown's appointment idempotently")
	t._click(t._centre(office.telephone_call_view.hang_up_button()))
	await t._frames(2)
	t._check(office.telephone_view.is_open(), "hanging up from directory outgoing call returns to TelephoneView")
	await t._free(office)


func _test_office_blocked_consultation_defers_then_rings() -> void:
	var save_path: String = t.TEST_SAVE_ROOT + "/telephone_blocked.json"
	var office: HistorianOffice = await t._new_office(save_path)
	office.arrivals.advance(ArrivalDirector.DEFAULT_ARRIVAL_SECONDS + 0.1)
	await t._frames(2)
	t._check(office.open_visitor(), "open doorway for Edith")
	await t._frames(2)
	office.invite_in(EDITH)
	await t._frames(2)

	# Offer incoming call while visitor is seated -> deferred!
	t._check(office.offer_telephone_call(&"call_demo_carrow_followup") == &"deferred",
		"incoming call is deferred while a visitor consultation is active")
	t._check(not office.telephone_ring_banner.visible, "ring banner does not interrupt consultation")

	# Defer consultation so visitor leaves -> deferred call rings automatically!
	office._on_consultation_deferred(EDITH)
	await t._frames(2)
	office.visitor_view.close()
	await t._frames(2)
	t._check(office.telephone_host.is_ringing() and office.telephone_ring_banner.visible,
		"deferred incoming call rings once consultation ends")
	await t._free(office)


func _test_accessibility_and_narrow_viewport() -> void:
	var save_path: String = t.TEST_SAVE_ROOT + "/telephone_narrow.json"
	var office: HistorianOffice = await t._new_office(save_path)
	t.root.size = Vector2i(800, 360)
	await t._frames(2)
	office.offer_telephone_call(&"call_demo_carrow_followup")
	await t._frames(2)
	t._click(t._to_window(t._centre(office.telephone_ring_banner.mute_button())))
	t._check(office.telephone_host.audio_muted, "ring banner mute toggle mutes audio")
	t._click(t._to_window(t._centre(office.telephone_ring_banner.answer_button())))
	await t._frames(2)
	var before_scale := office.telephone_host.text_scale_step
	t._click(t._to_window(t._centre(office.telephone_call_view.scale_up_button())))
	await t._frames(2)
	t._check(office.telephone_host.text_scale_step == before_scale + 1, "A+ increases conversation text scale")
	t._check(office.telephone_call_view.continue_button().get_global_rect().size.y >= 40.0,
		"action button keeps accessible touch height in 800x360 phone-landscape")
	await t._free(office)
	t.root.size = t.BASE_SIZE
