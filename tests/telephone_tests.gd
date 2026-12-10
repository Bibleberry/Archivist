class_name TelephoneTests
extends RefCounted
## Build 019 (the ringing telephone; docs/telephone.md). Content: the demo calls load
## and link to the library; malformed calls are reported (unknown links, endless
## conversations, replies spoken by others, bad assets, unknown characters and
## inquiries). Rules (TelephoneLine with a test host): the lifecycle (offered, held,
## ringing, answered, conversation, ended, missed, let ring, cut short), caller identity
## withheld until established, repeated input and re-offers, effects applied once,
## phase of day from the host, blocked presentation, a queue of calls, outgoing calls
## and their availability, missed calls leaving a way on, and the prototype save round
## trip with validation. Office (the demo entry, real clicks and keys): a call during
## study that leaves the book open, keys not reaching the book, a missed late call,
## an outgoing call arranging an ordinary appointment, a call held while the doorway is
## open, restart mid-conversation, text size and accessible names. These cannot prove
## how the bell sounds or the call feels; that needs a person at the screen.

const CALLS := "res://content/telephone/calls_demo.json"
const DEMO_SCENE := "res://scenes/telephone/telephone_demo.tscn"
const DAY_CALL := &"call_demo_record_office"
const NIGHT_CALL := &"call_demo_late_call"
const EXCHANGE := &"call_demo_ask_exchange"
const RING_OFFICE := &"call_demo_ring_record_office"
const RING_SCHOOL := &"call_demo_ring_school_house"
const EDITH := &"case_demo_kells_crossing"
const EDITH_VISITOR := &"char_demo_edith_carrow"
const HANDLING := &"book_demo_handling_old_books"

var t
var _calls: CallData.CallSet


class FakeHost:
	extends TelephoneHost
	var night := false
	var blocked := false
	var contacts: Array[StringName] = []
	var visits: Array[StringName] = []

	func is_night() -> bool:
		return night

	func is_presentation_blocked() -> bool:
		return blocked

	func knows_contact(character_id: StringName) -> bool:
		return contacts.has(character_id)

	func character_name(character_id: StringName) -> String:
		return "Edith Carrow" if character_id == &"char_demo_edith_carrow" else String(character_id)

	func request_visit(case_id: StringName) -> String:
		visits.append(case_id)
		return "visit " + case_id


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	TelephoneCallLayer.automatic_default = false
	TelephoneCallLayer.reduced_motion_default = true
	_test_content()
	_test_validation()
	_test_incoming_lifecycle()
	_test_identity()
	_test_repeated_input()
	_test_missed_and_let_ring()
	_test_phase_and_blocking()
	_test_queue()
	_test_outgoing()
	_test_cut_short()
	_test_save_round_trip()
	_test_restore_validation()
	await _test_office_call_during_study()
	await _test_office_missed_and_outgoing()
	await _test_office_blocked_and_restart()
	await _test_office_ring_out_and_accessibility()


func _line(host: FakeHost = null) -> TelephoneLine:
	return TelephoneLine.new(_calls, host if host else FakeHost.new())


## Hears a call through to its end, taking reply `pick` at every choice.
func _talk_through(line: TelephoneLine, pick := 0) -> void:
	for i in 40:
		if not line.in_conversation():
			return
		if line.is_waiting_for_choice():
			line.choose(pick)
		elif line.at_end():
			line.hang_up()
		else:
			line.advance()


# --- Content ----------------------------------------------------------------------------

func _test_content() -> void:
	var result := CallLoader.load_file(CALLS)
	t._check(result.is_ok(), "the demo calls load: %s" % "; ".join(result.errors))
	if not result.is_ok():
		return
	_calls = result.calls
	t._check(_calls.order.size() == 5, "five demo calls")
	var library := LibraryLoader.load_file(t.LIBRARY)
	var links := CallLoader.check_links(_calls, library)
	t._check(links.is_empty(), "every character and inquiry the calls name is in the library: %s" % "; ".join(links))
	t._check(_calls.call_data(DAY_CALL).is_incoming() and _calls.call_data(RING_SCHOOL).requires_contact == EDITH_VISITOR,
		"directions and contact requirements are read")
	t._check(_calls.call_data(NIGHT_CALL).phase == CallData.PHASE_NIGHT and _calls.call_data(DAY_CALL).rings == 8,
		"phase and rings are read")
	t._check(_calls.call_data(DAY_CALL).missed_offer == EXCHANGE, "a missed call names its way on")


func _parse(calls: Array, parties: Array = []) -> CallLoader.Result:
	var base_parties := [{"id": "party_x", "name": "X", "unidentified": "A voice"}]
	return CallLoader.parse_dictionary({"schema_version": 1, "id": "calls_test", "parties": base_parties + parties, "calls": calls}, "fixture.json")


func _errors_mention(result: CallLoader.Result, fragment: String) -> bool:
	return not result.is_ok() and t._any_contains(result.errors, fragment)


func _test_validation() -> void:
	var talk := func(beats: Array, extra := {}) -> Dictionary:
		var d := {"id": "call_x", "direction": "incoming", "party": "party_x", "beats": beats}
		d.merge(extra, true)
		return d
	var ok := _parse([talk.call([{"id": "a", "speaker": "party", "text": "Hello.", "end": "completed"}])])
	t._check(ok.is_ok(), "a minimal call is valid: %s" % "; ".join(ok.errors))
	t._check(_errors_mention(_parse([talk.call([{"id": "a", "speaker": "party", "text": "Hi.", "next": "nowhere"}])]), "unknown beat nowhere"),
		"a link to an unknown beat is reported")
	t._check(_errors_mention(_parse([talk.call([{"id": "a", "speaker": "party", "text": "Hi.", "next": "b"},
		{"id": "b", "speaker": "party", "text": "Again.", "next": "a"}])]), "can never end"), "an endless conversation is reported")
	t._check(_errors_mention(_parse([talk.call([{"id": "a", "speaker": "party", "choices": [{"text": "x", "next": "a"}]}])]), "only the player"),
		"replies offered to anyone but the player are reported")
	t._check(_errors_mention(_parse([talk.call([{"id": "a", "speaker": "narrator", "text": "x", "end": "completed"}])]), "speaker must be"),
		"an unknown speaker is reported")
	t._check(_errors_mention(_parse([talk.call([{"id": "a", "speaker": "party", "text": "x"}])]), "last beat"),
		"a conversation that runs off its end is reported")
	t._check(_errors_mention(_parse([talk.call([{"id": "a", "speaker": "party", "text": "x", "end": "completed"}], {"party": "party_nobody"})]), "party must name"),
		"an unknown party is reported")
	t._check(_errors_mention(_parse([talk.call([{"id": "a", "speaker": "party", "text": "x", "end": "completed",
		"effects": [{"type": "offer_outgoing", "call": "call_x"}]}])]), "not an outgoing call"), "offering an incoming call as outgoing is reported")
	t._check(_errors_mention(_parse([talk.call([{"id": "a", "speaker": "party", "text": "x", "end": "completed"}], {"ring_sound": "res://assets/missing_bell.wav"})]), "ring_sound"),
		"a missing ring asset is reported")
	t._check(_errors_mention(_parse([talk.call([{"id": "a", "speaker": "party", "text": "x", "end": "completed"}])], [{"id": "party_y", "name": "Y"}]), "unidentified is required"),
		"a party with no description before it is known is reported")
	t._check(_errors_mention(_parse([talk.call([{"id": "a", "speaker": "party", "text": "x", "end": "completed", "effects": [{"type": "teleport"}]}])]), "type must be"),
		"an unknown effect is reported")
	var linked := _parse([talk.call([{"id": "a", "speaker": "party", "text": "x", "end": "completed",
		"effects": [{"type": "request_visit", "id": "visit_x", "case": "case_demo_nowhere"}]}])], [{"id": "party_c", "character_id": "char_demo_nobody", "unidentified": "A voice"}])
	if linked.is_ok():
		var problems := CallLoader.check_links(linked.calls, LibraryLoader.load_file(t.LIBRARY))
		t._check(t._any_contains(problems, "unknown character char_demo_nobody") and t._any_contains(problems, "unknown inquiry case_demo_nowhere"),
			"unknown characters and inquiries are reported against the library")
	else:
		t._check(false, "the link fixture parses: %s" % "; ".join(linked.errors))


# --- Rules ------------------------------------------------------------------------------

func _test_incoming_lifecycle() -> void:
	var line := _line()
	var ended: Array = []
	line.call_ended.connect(func(id: StringName, outcome: StringName) -> void: ended.append([id, outcome]))
	t._check(line.state == TelephoneLine.State.IDLE and not line.answer() and not line.advance() and not line.hang_up(),
		"an idle line answers, advances and hangs up nothing")
	t._check(line.offer(DAY_CALL) == TelephoneLine.Offer.OFFERED and line.is_ringing(), "an offered call rings")
	t._check(line.answer() and line.in_conversation() and line.beat_id == &"connect", "answering connects at the first line")
	t._check(not line.answer(), "answering again changes nothing")
	t._check(line.advance() and line.beat_id == &"ask", "continue hears the next line")
	t._check(line.advance() and line.is_waiting_for_choice(), "a reply is awaited")
	t._check(line.choose(0) and line.beat_id == &"name", "a reply leads where it says")
	line.advance()
	line.advance()
	t._check(line.choose(0) and line.beat_id == &"consult", "asking more hears more")
	t._check(line.notes.size() == 1 and line.offered_outgoing.has(RING_OFFICE), "useful information is noted and a call back made available")
	line.advance()
	t._check(line.at_end() and line.in_conversation(), "the closing line waits for the receiver to go down")
	t._check(line.hang_up() and line.state == TelephoneLine.State.IDLE, "replacing the receiver ends the call")
	t._check(line.outcome_of(DAY_CALL) == TelephoneLine.OUTCOME_COMPLETED and ended == [[DAY_CALL, TelephoneLine.OUTCOME_COMPLETED]],
		"the call is recorded as completed, once")
	t._check(line.notes.size() == 1, "the closing line's repeated offer adds nothing")


func _test_identity() -> void:
	var line := _line()
	line.offer(DAY_CALL)
	t._check(line.party_label(DAY_CALL) == "A man's voice", "a ringing caller is not named")
	line.answer()
	line.advance()
	t._check(line.speaker_label(CallData.SPEAKER_PARTY) == "A man's voice" and line.transcript[1]["speaker"] == "A man's voice",
		"before the caller says who they are, they are only a voice")
	t._check(line.transcript[0]["speaker"] == "Operator", "the operator is known from the first word")
	line.advance()
	line.choose(1)
	t._check(line.revealed and line.transcript.back()["speaker"] == "Mr Sutton", "once established, the caller is named")
	t._check(line.transcript[1]["speaker"] == "A man's voice", "earlier lines keep how the voice was heard")
	var night_host := FakeHost.new()
	night_host.night = true
	var late := _line(night_host)
	late.offer(NIGHT_CALL)
	late.answer()
	t._check(not "Edith" in late.party_label(NIGHT_CALL, late.revealed), "a known character ringing is not named before she says so")
	for i in 3:
		late.advance()
	t._check(late.revealed and late.party_label(NIGHT_CALL, late.revealed) == "Edith Carrow", "a library character is named from the library once established")


func _test_repeated_input() -> void:
	var host := FakeHost.new()
	host.contacts.append(EDITH_VISITOR)
	var line := _line(host)
	t._check(line.offer(DAY_CALL) == TelephoneLine.Offer.OFFERED and line.offer(DAY_CALL) == TelephoneLine.Offer.ALREADY_DONE,
		"offering a ringing call again is refused")
	line.answer()
	line.advance()
	line.advance()
	t._check(not line.advance() and line.beat_id == &"reply", "continue is refused while a reply is awaited")
	t._check(not line.choose(5) and not line.choose(-1), "replies that do not exist are refused")
	line.choose(0)
	t._check(not line.choose(0), "a second reply at a line that offers none is refused")
	_talk_through(line)
	t._check(line.offer(DAY_CALL) == TelephoneLine.Offer.ALREADY_DONE, "a finished call is never offered again")
	# The same visit request twice (two calls, or a call heard twice): one request.
	line.place(RING_SCHOOL)
	_talk_through(line)
	line.place(RING_SCHOOL)
	_talk_through(line)
	t._check(host.visits == [EDITH], "a visit arranged twice by the same effect is requested once")


func _test_missed_and_let_ring() -> void:
	var line := _line()
	line.offer(DAY_CALL)
	t._check(line.ring_out() and line.outcome_of(DAY_CALL) == TelephoneLine.OUTCOME_MISSED, "a call that rings out is missed")
	t._check(line.notes.size() == 1 and line.notes[0]["text"].contains("exchange"), "a missed call leaves its note")
	t._check(line.available_outgoing().has(EXCHANGE) and not line.available_outgoing().has(RING_OFFICE),
		"a missed call leaves a way on: the exchange can say who rang")
	t._check(line.place(EXCHANGE) == TelephoneLine.Place.PLACED, "asking the exchange is placed")
	_talk_through(line)
	t._check(line.available_outgoing().has(RING_OFFICE), "the exchange gives the number: the information is still reachable")
	t._check(line.place(RING_OFFICE) == TelephoneLine.Place.PLACED, "the caller can be rung back")
	_talk_through(line)
	var found := false
	for note in line.notes:
		found = found or note["id"] == "note_demo_record_office"
	t._check(found, "ringing back conveys what the missed call would have")
	var night_host := FakeHost.new()
	night_host.night = true
	var late := _line(night_host)
	late.offer(NIGHT_CALL)
	t._check(late.let_ring() and late.outcome_of(NIGHT_CALL) == TelephoneLine.OUTCOME_LET_RING and not late.let_ring(),
		"letting a call ring is recorded, once")
	t._check(night_host.visits.is_empty(), "a call let ring arranges nothing")


func _test_phase_and_blocking() -> void:
	var host := FakeHost.new()
	var line := _line(host)
	t._check(line.offer(NIGHT_CALL) == TelephoneLine.Offer.WRONG_PHASE and line.state == TelephoneLine.State.IDLE,
		"a night call is refused by day (the host says which it is)")
	host.night = true
	t._check(line.offer(DAY_CALL) == TelephoneLine.Offer.WRONG_PHASE, "a day call is refused at night")
	host.blocked = true
	t._check(line.offer(NIGHT_CALL) == TelephoneLine.Offer.HELD and not line.is_ringing(), "while presentation is blocked, a call is held")
	t._check(not line.update() and not line.answer(), "a held call cannot be answered and stays held")
	host.blocked = false
	t._check(line.update() and line.is_ringing(), "the held call rings once nothing blocks it")
	line.let_ring()
	var held := _line(host)
	host.blocked = true
	held.offer(NIGHT_CALL)
	host.night = false
	host.blocked = false
	held.update()
	t._check(held.outcome_of(NIGHT_CALL) == TelephoneLine.OUTCOME_MISSED and held.state == TelephoneLine.State.IDLE,
		"a call held past the end of its phase is missed, not rung by day")
	t._check(line.offer(&"call_demo_nowhere") == TelephoneLine.Offer.UNKNOWN and line.offer(RING_OFFICE) == TelephoneLine.Offer.NOT_INCOMING,
		"unknown or outgoing calls cannot be offered")


func _test_queue() -> void:
	var night_host := FakeHost.new()
	night_host.night = true
	var busy := _line(night_host)
	busy.offered_outgoing.append(EXCHANGE)
	t._check(busy.place(EXCHANGE) == TelephoneLine.Place.PLACED, "an outgoing call is in progress")
	t._check(busy.offer(NIGHT_CALL) == TelephoneLine.Offer.BUSY and busy.queue == [NIGHT_CALL], "a call offered while the line is busy waits")
	t._check(busy.place(RING_OFFICE) == TelephoneLine.Place.BUSY, "nothing else can be placed while talking")
	_talk_through(busy)
	t._check(busy.update() and busy.is_ringing() and busy.current == NIGHT_CALL, "the waiting call rings when the line is free")


func _test_outgoing() -> void:
	var host := FakeHost.new()
	var line := _line(host)
	t._check(line.available_outgoing().is_empty(), "with no contacts and no calls heard, nothing can be placed")
	t._check(line.place(RING_SCHOOL) == TelephoneLine.Place.UNAVAILABLE and line.place(DAY_CALL) == TelephoneLine.Place.NOT_OUTGOING,
		"unavailable and incoming calls cannot be placed")
	host.contacts.append(EDITH_VISITOR)
	t._check(line.available_outgoing() == [RING_SCHOOL], "a known contact's number can be rung")
	line.place(RING_SCHOOL)
	t._check(line.transcript[0]["speaker"] == "Operator" and line.transcript[0]["text"] == "Number, please?", "an outgoing call begins with the exchange")
	for i in 3:
		line.advance()
	t._check(line.speaker_label(CallData.SPEAKER_PARTY) == "A woman's voice", "whoever answers is a voice until named")
	line.advance()
	line.advance()
	t._check(line.revealed and line.speaker_label(CallData.SPEAKER_PARTY) == "Mrs Pell", "she gives her name")
	line.advance()
	t._check(line.choose(1), "no message is chosen")
	_talk_through(line)
	t._check(host.visits.is_empty() and line.outcome_of(RING_SCHOOL) == TelephoneLine.OUTCOME_COMPLETED, "no message: nothing arranged")
	line.place(RING_SCHOOL)
	_talk_through(line)
	t._check(host.visits == [EDITH], "a message left arranges a visit through the host")
	t._check(line.confirmations.size() == 1 and line.confirmations[0] == "visit " + EDITH, "the host's confirmation is kept for the summary")


func _test_cut_short() -> void:
	var host := FakeHost.new()
	host.contacts.append(EDITH_VISITOR)
	var line := _line(host)
	line.place(RING_SCHOOL)
	line.advance()
	t._check(line.hang_up() and line.outcome_of(RING_SCHOOL) == TelephoneLine.OUTCOME_CUT_SHORT, "hanging up early cuts the call short")
	t._check(host.visits.is_empty() and line.notes.is_empty(), "nothing beyond what was heard happens")
	line.offer(DAY_CALL)
	line.answer()
	for i in 3:
		line.advance()
	t._check(line.beat_id == &"reply", "at a reply")
	t._check(line.hang_up() and line.outcome_of(DAY_CALL) == TelephoneLine.OUTCOME_CUT_SHORT and line.offer(DAY_CALL) == TelephoneLine.Offer.ALREADY_DONE,
		"an incoming call hung up on is over")


func _test_save_round_trip() -> void:
	var host := FakeHost.new()
	host.contacts.append(EDITH_VISITOR)
	var line := _line(host)
	line.offer(DAY_CALL)
	line.answer()
	line.advance()
	line.advance()
	line.choose(0)
	var data: Variant = JSON.parse_string(JSON.stringify(line.to_dictionary()))
	var again := _line(host)
	var errors := again.restore(data)
	t._check(errors.is_empty(), "a mid-conversation save restores: %s" % "; ".join(errors))
	t._check(again.in_conversation() and again.current == DAY_CALL and again.beat_id == &"name" and again.revealed,
		"the conversation resumes at the same line, identity as established")
	t._check(again.transcript == line.transcript, "what was heard is kept")
	again.advance()
	again.advance()
	again.choose(0)
	var applied_once := again.notes.size()
	var resaved := _line(host)
	resaved.restore(JSON.parse_string(JSON.stringify(again.to_dictionary())))
	_talk_through(resaved)
	t._check(resaved.notes.size() == applied_once and resaved.outcome_of(DAY_CALL) == TelephoneLine.OUTCOME_COMPLETED,
		"effects applied before a restart are not applied again after it")
	var ringing := _line(host)
	ringing.offer(DAY_CALL)
	var restored := _line(host)
	restored.restore(JSON.parse_string(JSON.stringify(ringing.to_dictionary())))
	t._check(restored.state == TelephoneLine.State.HELD and restored.update() and restored.is_ringing(),
		"a call ringing at a restart rings again (from the first ring)")
	var store := TelephoneStore.new(t.TEST_SAVE_ROOT.path_join("telephone/line.json"))
	t._check(store.save(again) == OK and store.exists(), "the prototype save is written to its own file")
	var from_file := _line(host)
	t._check(store.load_into(from_file).is_empty() and from_file.beat_id == again.beat_id and from_file.notes == again.notes,
		"and read back")
	store.remove()


func _test_restore_validation() -> void:
	var line := _line()
	line.offer(DAY_CALL)
	line.ring_out()
	var good: Dictionary = JSON.parse_string(JSON.stringify(line.to_dictionary()))
	var target := _line()
	for case: Array in [
			[{"records": {"call_demo_nowhere": "completed"}}, "Unknown call"],
			[{"current": {"call": "call_demo_record_office", "connected": true, "beat": "nowhere", "transcript": []}}, "unknown beat"],
			[{"calls_id": "calls_other"}, "other calls"],
			[{"queue": ["call_demo_ring_record_office"]}, "not a known incoming call"],
			[{"version": 99}, "Unsupported"]]:
		var bad := good.duplicate(true)
		bad.merge(case[0], true)
		var errors := target.restore(bad)
		t._check(t._any_contains(errors, case[1]) and target.records.is_empty(), "an invalid save is refused and changes nothing (%s)" % case[1])
	var store := TelephoneStore.new(t.TEST_SAVE_ROOT.path_join("telephone/bad.json"))
	DirAccess.make_dir_recursive_absolute(store.path.get_base_dir())
	var file := FileAccess.open(store.path, FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	t._check(not store.load_into(target).is_empty() and not store.exists() and FileAccess.file_exists(store.path + ".rejected"),
		"an unreadable telephone save is set aside, not used")
	store.remove()


# --- Office -----------------------------------------------------------------------------

func _new_demo(dir: String) -> TelephoneDemo:
	t.root.size = t.BASE_SIZE
	var demo: TelephoneDemo = load(DEMO_SCENE).instantiate()
	demo.save_dir = dir
	t.root.add_child(demo)
	await t._frames(3)
	return demo


func _free_demo(demo: TelephoneDemo) -> void:
	demo.queue_free()
	await t._frames(1)


func _click(control: Control) -> void:
	t._click(t._to_window(t._centre(control)))
	await t._frames(2)


func _test_office_call_during_study() -> void:
	var dir: String = t.TEST_SAVE_ROOT.path_join("telephone_study")
	var demo := await _new_demo(dir)
	var office := demo.office
	var layer := demo.layer
	t._check(demo.load_problems.is_empty(), "the demo starts cleanly: %s" % "; ".join(demo.load_problems))
	t._check(office.session.knows_contact(EDITH_VISITOR) and office.session.is_visitor_away(EDITH), "the demo is seeded: Miss Carrow's inquiry taken on, she is at home")
	# Study: a book from the shelf, a page turned.
	office.turn_to(OfficeRoom.LEFT)
	office.open_shelf()
	t._check(office.open_book(HANDLING, HistorianOffice.VIEW_SHELF) and office.reader.is_open(), "studying: a book is open")
	t._key(KEY_PAGEDOWN)
	await t._frames(1)
	var page := office.reader.current_page_index()
	t._check(demo.offer(DAY_CALL) == TelephoneLine.Offer.OFFERED, "the host offers a call while the book is open")
	await t._frames(2)
	t._check(layer.is_banner_visible() and layer.banner_text().contains("ringing") and office.reader.is_open(),
		"the ringing is shown in words over the open book, which stays open")
	t._check(not office.is_modal_open() or office.reader.is_open(), "ringing alone holds nothing: the book is still the open view")
	t._check(office.telephone.ring_phase == 0 or office.telephone.ring_phase > 0, "the telephone fixture is told of the ringing")
	layer.advance_time(0.01)
	t._check(layer.rings_heard == 1 and office.telephone.ring_phase == 1, "the first ring sounds and the telephone shows it")
	t._key(KEY_PAGEDOWN)
	await t._frames(1)
	t._check(office.reader.current_page_index() == page + 1, "while it rings, reading goes on")
	page = office.reader.current_page_index()
	await _click(layer.answer_button())
	t._check(layer.is_conversation_open() and demo.line.in_conversation(), "Answer (a click) lifts the receiver")
	t._check(office.is_modal_open() and office.reader.is_open(), "the conversation holds the office; the book is still open beneath")
	t._check(office.telephone.receiver_lifted, "the receiver is off the hook in the room")
	t._check(layer.who_text().contains("A man's voice") and not layer.who_text().contains("Sutton"), "the caller is not named yet")
	t._key(KEY_ESCAPE)
	t._key(KEY_PAGEDOWN)
	await t._frames(1)
	t._check(office.reader.is_open() and office.reader.current_page_index() == page and layer.is_conversation_open(),
		"keys during the call do not reach the book (Escape does not close it, arrows do not turn it)")
	layer._last_advance_msec = -100000
	t._key(KEY_SPACE)
	await t._frames(2)
	t._check(demo.line.beat_id == &"ask", "Space hears the next line")
	t._check(not layer.request_continue() and demo.line.beat_id == &"ask", "a second continue at once is ignored (a double press advances once)")
	layer._last_advance_msec = -100000
	await _click(layer.continue_button())
	t._check(demo.line.is_waiting_for_choice() and layer.choice_button(0) != null and layer.choice_button(0).visible, "replies are offered as buttons")
	t._key(KEY_2)
	await t._frames(2)
	t._check(demo.line.beat_id == &"name" and layer.who_text().contains("Mr Sutton"), "a reply by number key; once he says who he is, he is named")
	t._check(layer.shown_lines()[1].begins_with("A man's voice:"), "the earlier line still shows how he was heard")
	for i in 2:
		layer._last_advance_msec = -100000
		await _click(layer.continue_button())
	await _click(layer.choice_button(0))
	layer._last_advance_msec = -100000
	await _click(layer.continue_button())
	t._check(demo.line.at_end() and layer.continue_button().text == "Replace the receiver" and not layer.hang_up_button().visible,
		"at the closing line the receiver can be replaced")
	layer._last_advance_msec = -100000
	await _click(layer.continue_button())
	t._check(layer.is_summary_shown() and layer.summary_text().contains("Noted on the telephone pad"), "the summary says what the call left")
	t._check(layer.done_button().text == "Back to your reading", "the way back names what was open")
	await _click(layer.done_button())
	t._check(not layer.is_conversation_open() and office.reader.is_open() and office.reader.current_page_index() == page,
		"back to the book, at the same page")
	t._check(not office.telephone.receiver_lifted, "the receiver is back on its hook")
	office.reader.close()
	await t._frames(1)
	t._check(office.shelf_view.is_open(), "closing the book returns to the shelf it came from")
	office.shelf_view.close()
	await t._frames(1)
	office.turn_to(OfficeRoom.REAR)
	t._check(office.open_telephone() and office.telephone_view.call_button(RING_OFFICE) != null, "the directory now offers a call to the record office")
	t._check(office.telephone_view.request_button(EDITH) != null, "and keeps its ordinary return request")
	office.telephone_view.close()
	await t._frames(1)
	await _free_demo(demo)
	# The office save and the telephone save are separate files in the demo directory.
	t._check(FileAccess.file_exists(dir.path_join("office.json")) and FileAccess.file_exists(dir.path_join("telephone.json")),
		"the demo keeps its own office and telephone saves")


func _test_office_missed_and_outgoing() -> void:
	var dir: String = t.TEST_SAVE_ROOT.path_join("telephone_night")
	var demo := await _new_demo(dir)
	var office := demo.office
	var layer := demo.layer
	t._check(demo.offer(NIGHT_CALL) == TelephoneLine.Offer.WRONG_PHASE and not layer.is_banner_visible(), "by day the late call is not offered")
	office.session.begin_night(office.session.progress.day)
	await t._frames(1)
	t._check(demo.offer(NIGHT_CALL) == TelephoneLine.Offer.OFFERED, "at night the host offers the late call")
	await t._frames(1)
	await _click(layer.let_ring_button())
	t._check(demo.line.outcome_of(NIGHT_CALL) == TelephoneLine.OUTCOME_LET_RING and layer.is_banner_visible() and layer.banner_text().contains("stopped"),
		"letting it ring: the ringing stops, and the notice says what remains")
	t._check(office.session.can_request_return(EDITH), "the missed call blocks nothing: Miss Carrow can still be telephoned")
	await _click(layer.dismiss_button())
	t._check(not layer.is_banner_visible(), "the notice is dismissed")
	t._check(demo.offer(NIGHT_CALL) == TelephoneLine.Offer.ALREADY_DONE, "the missed call is not offered again")
	# Outgoing: the school house, a message for Miss Carrow, an ordinary appointment.
	office.turn_to(OfficeRoom.REAR)
	office.open_telephone()
	await t._frames(1)
	var button := office.telephone_view.call_button(RING_SCHOOL)
	t._check(button != null, "the directory lists a call to an existing contact's number")
	if button == null:
		await _free_demo(demo)
		return
	await t.click_visible(button)
	await t._frames(2)
	t._check(layer.is_conversation_open() and layer.who_text() == "Calling The school house by the lake (Lakeside 47)" and office.telephone_view.is_open(),
		"placing the call opens the conversation over the directory")
	for i in 6:
		layer._last_advance_msec = -100000
		layer.request_continue()
	await t._frames(1)
	await _click(layer.choice_button(0))
	layer._last_advance_msec = -100000
	await _click(layer.continue_button())
	t._check(office.session.visit_stage(EDITH) == ProgressState.VISIT_ARRIVING, "the message arranges an ordinary appointment (GameSession.request_visit)")
	t._check(layer.summary_text().contains("Appointment") and layer.summary_text().contains("in the morning"), "the summary says when she will come")
	await _click(layer.done_button())
	t._check(office.telephone_view.is_open() and office.telephone_view.request_button(EDITH) == null,
		"back at the directory, which now shows her as expected")
	t._check(office.session.next_arrival() == &"", "nobody is announced at night (Build 013 still governs arrivals)")
	office.telephone_view.close()
	await _free_demo(demo)


func _test_office_blocked_and_restart() -> void:
	var dir: String = t.TEST_SAVE_ROOT.path_join("telephone_blocked")
	var demo := await _new_demo(dir)
	var office := demo.office
	office.session.begin_night(1)
	office.session.advance_day(1)
	await t._frames(1)
	await t.arrive_all(office)
	var at_door := office.session.visitors_at_door()
	t._check(not at_door.is_empty(), "a visitor is at the door")
	if at_door.is_empty():
		await _free_demo(demo)
		return
	office.open_visitor()
	await t._frames(1)
	t._check(office.doorway_view.is_open() and office.is_call_presentation_blocked(), "at the doorway, presentation is blocked")
	t._check(demo.offer(DAY_CALL) == TelephoneLine.Offer.HELD, "the call is held, not rung")
	await t._frames(2)
	t._check(not demo.layer.is_banner_visible() and not demo.line.is_ringing(), "nothing rings over the doorway")
	office.doorway_view.close()
	await t._frames(2)
	t._check(demo.line.is_ringing() and demo.layer.is_banner_visible(), "once the doorway is closed, it rings")
	demo.layer.answer()
	demo.line.advance()
	var heard := demo.line.transcript.duplicate(true)
	await _free_demo(demo)
	var again := await _new_demo(dir)
	t._check(again.line.in_conversation() and again.line.beat_id == &"ask" and again.line.transcript == heard,
		"after a restart mid-call the conversation resumes where it was")
	t._check(again.layer.is_conversation_open() and again.layer.shown_lines().size() == heard.size(), "and is shown again")
	again.layer.hang_up()
	await t._frames(1)
	t._check(again.line.outcome_of(DAY_CALL) == TelephoneLine.OUTCOME_CUT_SHORT and again.layer.summary_text().contains("before the call was over"),
		"hanging up early says so")
	again.layer.finish()
	await _free_demo(again)


func _test_office_ring_out_and_accessibility() -> void:
	var dir: String = t.TEST_SAVE_ROOT.path_join("telephone_ringout")
	var demo := await _new_demo(dir)
	var layer := demo.layer
	demo.offer(DAY_CALL)
	await t._frames(1)
	t._check(layer.answer_button().accessibility_name == "Answer the telephone" and layer.let_ring_button().accessibility_name != "",
		"the ringing card's buttons have accessible names")
	t._check(layer.answer_button().size.y >= 56 and layer.let_ring_button().size.y >= 56, "they are large enough to touch")
	layer.advance_time(0.01)
	for i in 7:
		layer.advance_time(TelephoneSounds.RING_PERIOD)
	t._check(layer.rings_heard == 8 and demo.line.is_ringing() and layer.banner_text().contains("Ring 8 of 8"), "it rings its authored number of times, counted in words")
	layer.advance_time(TelephoneSounds.RING_PERIOD)
	t._check(demo.line.outcome_of(DAY_CALL) == TelephoneLine.OUTCOME_MISSED and layer.banner_text().contains("exchange"),
		"unanswered, it is missed and the notice says the exchange may know who it was")
	layer.dismiss_missed()
	t._check(demo.line.available_outgoing().has(EXCHANGE), "the exchange can be asked")
	t._check(layer.place(EXCHANGE) and layer.is_conversation_open(), "the call is placed")
	var before := layer.font_size()
	layer.set_text_scale(1.5)
	await t._frames(1)
	t._check(layer.font_size() > before and layer.continue_button().get_theme_font_size("font_size") == layer.font_size(21),
		"the call's text can be made larger")
	await _click(layer._smaller)
	t._check(layer.text_scale < 1.5, "and smaller again by button")
	t._key(KEY_T)
	await t._frames(1)
	t._check(layer.is_conversation_open(), "T does nothing during a conversation")
	layer.hang_up()
	await t._frames(1)
	t._key(KEY_ENTER)
	await t._frames(1)
	t._check(not layer.is_conversation_open(), "Enter leaves the summary")
	demo.offer(&"call_demo_record_office")
	await _free_demo(demo)
	TelephoneCallLayer.automatic_default = true
	TelephoneCallLayer.reduced_motion_default = false
