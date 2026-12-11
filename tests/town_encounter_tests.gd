class_name TownEncounterTests
extends RefCounted
## Build 025 (encounters in town): ordinary people met face to face without an
## inquiry. Content: the four demonstration encounters and their people validate;
## broken dialogue reports every problem (unknown and unreachable beats, an endless
## loop, a line given to the intern, too many or unlabelled actions, unknown or
## unused information, a direction without its telling, an unknown person, an
## unsupported field) and is never returned. State: the offer / begin / continue /
## choose contract, host eligibility and location, waiting for a boundary, deferral
## and return on the same beat, stepping away and resuming, information and outcome
## handed over exactly once however often a button is pressed, a revisit that never
## replays the first meeting, actions gated by host facts, speaker disclosure, a
## mid-conversation save round trip and damaged saves clamped. Demonstration host,
## with real clicks and keys: invite, defer, come again, finish, the study context
## restored, the knock waiting behind a note, the direction clue handed over and
## enabling a later action, the recurring acquaintance, a reload in the middle, the
## blocked presentation, the broken example, keyboard use and a narrow window. It
## cannot prove how the conversation reads or feels on a device.

const DOOR := EncounterDemo.LAMPLIGHTER
const WALKER := EncounterDemo.WALKER
const STALL := EncounterDemo.STALL
const MABEL := EncounterDemo.MABEL

var t
var _encounters: Dictionary[StringName, EncounterData]
var _people := {}


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_test_content()
	_test_malformed_dialogue()
	_test_contract_and_idempotence()
	_test_defer_step_away_and_revisit()
	_test_disclosure_and_facts()
	_test_persistence()
	await _test_demo_door()
	await _test_demo_boundary_and_wrong_place()
	await _test_demo_information_and_acquaintance()
	await _test_demo_reload_midway()
	await _test_demo_blocked_and_broken()
	await _test_keyboard_and_narrow_window()


# --- Content -------------------------------------------------------------------------

func _load_people() -> void:
	_people.clear()
	var paths: Array[String] = []
	for file in DirAccess.get_files_at(EncounterDemo.PEOPLE_DIR):
		if file.ends_with(".json"):
			paths.append(EncounterDemo.PEOPLE_DIR.path_join(file))
	paths.append_array(EncounterDemo.SHARED_PEOPLE)
	for path in paths:
		var loaded := CharacterLoader.load_file(path)
		t._check(loaded.is_ok(), "%s loads: %s" % [path, "; ".join(loaded.errors)])
		if loaded.is_ok():
			_people[loaded.character.id] = loaded.character


func _test_content() -> void:
	_load_people()
	var loaded := EncounterLoader.load_directory(EncounterDemo.CONTENT_DIR, _people)
	t._check(loaded.errors.is_empty(), "demonstration encounters load cleanly: %s" % "; ".join(loaded.errors))
	_encounters = loaded.encounters
	for id: StringName in [DOOR, WALKER, STALL, MABEL]:
		t._check(_encounters.has(id), "%s is loaded" % id)
	if _encounters.size() < 4:
		return
	t._check(_encounters[DOOR].presentation == EncounterData.PRESENTATION_DOOR
		and _encounters[WALKER].presentation == EncounterData.PRESENTATION_PLACE, "door and place presentations are read")
	t._check(_encounters[MABEL].person == &"char_demo_mabel_hurst" and _encounters[MABEL].repeatable
		and _encounters[MABEL].revisit.size() == 2, "the acquaintance is the existing Mabel Hurst, with revisit lines")
	var way: EncounterData.Information = _encounters[STALL].information[&"info_demo_mill_direction"]
	t._check(way.kind == &"direction" and way.subject == "place_demo_old_fulling_mill" and way.certainty == &"hearsay"
		and not way.detail.is_empty(), "the direction clue names its subject, origin, telling and certainty")
	var choice := _encounters[MABEL].beats[1].choices[0]
	t._check(choice.requires == PackedStringArray(["fact_demo_heard_of_mill"]), "an action may require a host fact")
	for encounter: EncounterData in _encounters.values():
		for beat in encounter.beats + encounter.revisit:
			t._check(beat.speaker in [EncounterData.SPEAKER_PERSON, EncounterData.SPEAKER_NARRATION],
				"%s/%s is spoken by the person or narrated, never by the intern" % [encounter.id, beat.id])


func _test_malformed_dialogue() -> void:
	var broken := EncounterLoader.load_file("res://tests/fixtures/encounter_broken.json", _people)
	t._check(not broken.is_ok() and broken.encounter == null, "a broken encounter is not returned")
	for fragment in ["person char_demo_nobody is not a known character", "presentation must be one of",
			"affinity is not supported", "the intern does not speak", "choices must hold 1 to 3",
			"choices[0].label must be a non-empty action", "beats[4].id start is used twice",
			"gives info_test_missing is not in information", "detail must say how the way is told",
			"beats[5].text must be a non-empty string", "voice is not supported"]:
		t._check(t._any_contains(broken.errors, fragment), "the broken encounter reports '%s': %s" % [fragment, "; ".join(broken.errors)])
	var loop := EncounterLoader.load_file("res://tests/fixtures/encounter_loop.json", _people)
	t._check(not loop.is_ok(), "a looping encounter is refused")
	for fragment in ["beats.orphan can never be reached", "beats.a is in a loop that never ends",
			"no beat has discloses_name"]:
		t._check(t._any_contains(loop.errors, fragment), "the loop fixture reports '%s': %s" % [fragment, "; ".join(loop.errors)])
	var unknown_next := EncounterLoader.parse_text(JSON.stringify({"schema_version": 1, "id": "encounter_test_next",
		"title": "Next", "person": "char_demo_ada_finch", "information": {"info_test_x": {"summary": "x"}},
		"beats": [{"id": "a", "text": "Hi.", "next": "zz"}]}), "inline.json", _people)
	t._check(t._any_contains(unknown_next.errors, "leads to unknown beat zz") and t._any_contains(unknown_next.errors, "info_test_x is never given"),
		"an unknown next beat and unused information are reported: %s" % "; ".join(unknown_next.errors))
	var repeat_without := EncounterLoader.parse_text(JSON.stringify({"schema_version": 1, "id": "encounter_test_rep",
		"title": "Rep", "person": "char_demo_ada_finch", "repeatable": true,
		"beats": [{"id": "a", "text": "Hi.", "end": "deferred"}]}), "inline.json", _people)
	t._check(t._any_contains(repeat_without.errors, "needs revisit beats") and t._any_contains(repeat_without.errors, "end cannot be deferred"),
		"a repeatable encounter without revisit, and an ending that defers, are refused: %s" % "; ".join(repeat_without.errors))
	var malformed := EncounterLoader.parse_text("{ \"id\": oops }", "inline.json")
	t._check(not malformed.is_ok() and t._any_contains(malformed.errors, "malformed JSON"), "malformed JSON is diagnosed")
	var missing := EncounterLoader.load_file("res://content/encounters/none.json")
	t._check(not missing.is_ok() and t._any_contains(missing.errors, "not found"), "a missing file is diagnosed")
	var folder := EncounterLoader.load_directory("res://tests/fixtures", _people)
	t._check(folder.encounters.is_empty() and t._any_contains(folder.errors, "encounter_broken.json"),
		"a folder with broken encounters keeps none of them and names each file")


# --- State ---------------------------------------------------------------------------

func _state() -> EncounterState:
	return EncounterState.new(_encounters)


func _run_to_end(state: EncounterState, picks: Array[int] = []) -> EncounterState.Exit:
	var exit: EncounterState.Exit = null
	var guard := 0
	while exit == null and state.is_active() and guard < 50:
		guard += 1
		exit = state.advance() if state.can_continue() else state.choose(picks.pop_front() if not picks.is_empty() else 0)
	return exit


func _test_contract_and_idempotence() -> void:
	var state := _state()
	t._check(state.offer(&"occ_a", &"encounter_demo_none") != "", "an unknown encounter is refused")
	t._check(state.offer(&"Bad Id", DOOR) != "", "a malformed occurrence id is refused")
	t._check(state.offer(&"occ_a", DOOR, {"eligible": false, "reason": "not at home"}) == "not at home",
		"the host's ineligibility and reason are respected")
	t._check(state.records.is_empty() and state.queue.is_empty(), "a refused offer leaves nothing behind")
	t._check(state.offer(&"occ_a", DOOR, {"location": "office"}) == "", "an eligible offer waits")
	t._check(state.offer(&"occ_a", DOOR) != "", "the same occurrence cannot wait twice")
	t._check(state.offer(&"occ_a", WALKER) != "", "an occurrence is one particular meeting, not another encounter")
	t._check(state.begin_next({"view": "study"}) == &"occ_a" and state.current_beat().id == &"knock", "begin starts at the first beat")
	t._check(state.begin_next({}) == &"", "nothing else begins while a meeting is shown")
	t._check(state.choose(0) == null and state.current_beat().id == &"knock", "an action is refused where none is offered")
	state.advance()
	t._check(state.current_beat().id == &"greeting" and not state.can_continue(), "the greeting waits for an action")
	t._check(state.advance() == null and state.choose(5) == null and state.current_beat().id == &"greeting",
		"Continue and an unknown action are refused on a beat with actions")
	state.choose(0)
	var exit := _run_to_end(state)
	t._check(exit != null and exit.kind == EncounterState.EXIT_ENDED and exit.outcome == &"talked"
		and exit.origin == {"view": "study"}, "the meeting ends with its outcome and returns the origin")
	t._check(state.advance() == null and state.choose(0) == null and state.step_away() == null,
		"pressing again after the end changes nothing")
	var first := state.acknowledge(&"occ_a")
	t._check(first.get("outcome") == "talked" and first.get("person") == "char_demo_wilfred_nye" and first.get("location") == "office",
		"the outcome names the occurrence, person and location")
	t._check(state.acknowledge(&"occ_a").is_empty(), "the outcome is acknowledged exactly once")
	t._check(state.offer(&"occ_a", DOOR) != "" and state.offer(&"occ_b", DOOR) != "",
		"a finished, non-repeatable encounter is not replayed by this or another occurrence")
	t._check(state.record(&"occ_a").meetings == 1, "one meeting was counted")


func _test_defer_step_away_and_revisit() -> void:
	var state := _state()
	state.offer(&"occ_door", DOOR)
	state.begin_next({"n": 1})
	state.advance()
	var exit := state.choose(1)
	t._check(exit != null and exit.kind == EncounterState.EXIT_DEFERRED and exit.origin == {"n": 1}, "asking him to call another time defers")
	var rec := state.record(&"occ_door")
	t._check(rec.stage == EncounterState.STAGE_DEFERRED and rec.deferrals == 1 and state.pending_acknowledgements().is_empty(),
		"a deferral is not a completion and is not acknowledged")
	t._check(state.offer(&"occ_door", DOOR) == "" and state.begin_next({}) == &"occ_door" and state.current_beat().id == &"greeting",
		"returning resumes at the door, not from the beginning")
	t._check(rec.history == ([&"knock", &"greeting"] as Array[StringName]), "the earlier lines are kept, nothing ahead of them")
	state.choose(0)
	t._check(state.current_beat().id == &"seated", "invited in after returning")
	exit = state.step_away()
	t._check(exit != null and exit.kind == EncounterState.EXIT_STEPPED_AWAY and not state.is_active(), "stepping away leaves the meeting")
	t._check(state.offer(&"occ_door", DOOR) == "" and state.begin_next({}) == &"occ_door" and state.current_beat().id == &"seated",
		"stepping back resumes on the same beat")
	_run_to_end(state)
	t._check(state.acknowledge(&"occ_door").get("outcome") == "talked", "the returned meeting completes once")

	var mabel := _state()
	mabel.offer(&"occ_m1", MABEL, {"facts": []})
	mabel.begin_next({})
	_run_to_end(mabel)
	t._check(mabel.acknowledge(&"occ_m1").get("outcome") == "greeted", "the first meeting has its own outcome")
	t._check(mabel.offer(&"occ_m2", MABEL) == "" and mabel.begin_next({}) == &"occ_m2" and mabel.current_beat().id == &"again",
		"a second occurrence with the acquaintance plays the revisit, not the first conversation")
	var again := _run_to_end(mabel)
	t._check(again.outcome == &"greeted_again" and mabel.acknowledge(&"occ_m2").get("outcome") == "greeted_again",
		"the second occurrence is acknowledged once, separately")
	t._check(mabel.offer(&"occ_m1", MABEL) == "" and mabel.begin_next({}) == &"occ_m1" and mabel.current_beat().id == &"again",
		"repeating a repeatable occurrence plays the revisit")
	var replay := _run_to_end(mabel)
	t._check(replay.outcome == &"greeted" and mabel.acknowledge(&"occ_m1").is_empty() and mabel.record(&"occ_m1").meetings == 2,
		"a repeat keeps the first outcome and is never acknowledged again")
	t._check(mabel.occurrences_with(&"char_demo_mabel_hurst") == ([&"occ_m1", &"occ_m2"] as Array[StringName]),
		"one person, two particular meetings: %s" % [mabel.occurrences_with(&"char_demo_mabel_hurst")])


func _test_disclosure_and_facts() -> void:
	var state := _state()
	var ines: CharacterData = _people[&"char_demo_ines_barlow"]
	state.offer(&"occ_walk", WALKER)
	state.begin_next({})
	t._check(state.speaker_label(ines) == "", "narration has no speaker")
	state.advance()
	t._check(state.speaker_label(ines) == "A woman with a small dog" and not state.is_named(&"occ_walk"),
		"before she gives her name she is attributed by description")
	state.advance()
	state.choose(0)
	t._check(state.speaker_label(ines) == "Ines Barlow" and state.is_named(&"occ_walk"), "once she gives it, her name is shown")
	var parted := _state()
	parted.offer(&"occ_walk", WALKER)
	parted.begin_next({})
	_run_to_end(parted, [1])
	t._check(not parted.is_named(&"occ_walk") and parted.acknowledge(&"occ_walk").get("outcome") == "parted",
		"parting early leaves her unnamed")

	var stall := _state()
	stall.offer(&"occ_stall", STALL, {"location": "place_demo_market_square"})
	stall.begin_next({})
	stall.advance()
	stall.advance()
	var info := stall.take_information()
	t._check(info.size() == 1 and info[0]["id"] == "info_demo_mill_closed" and info[0]["source"]["person"] == "char_demo_ada_finch",
		"information is handed over when its line is reached, with its source")
	t._check(stall.take_information().is_empty(), "and only once")
	stall.choose(0)
	info = stall.take_information()
	t._check(info.size() == 1 and info[0]["kind"] == "direction" and info[0]["subject"] == "place_demo_old_fulling_mill"
		and info[0]["source"]["location"] == "place_demo_market_square" and not info[0].has("position"),
		"the direction is handed over as a source, not a solved position")

	var gated := _state()
	gated.offer(&"occ_m", MABEL, {"facts": []})
	gated.begin_next({})
	gated.advance()
	t._check(gated.available_choices().size() == 1, "an action whose fact is unknown is not offered")
	var known := _state()
	known.offer(&"occ_m", MABEL, {"facts": ["fact_demo_heard_of_mill"]})
	known.begin_next({})
	known.advance()
	t._check(known.available_choices().size() == 2 and known.available_choices()[0].label.contains("river road"),
		"the host's known fact offers it")


func _test_persistence() -> void:
	var state := _state()
	state.offer(&"occ_stall", STALL, {"location": "place_demo_market_square", "facts": ["fact_x"]})
	state.begin_next({"location": "place_demo_market_square"})
	state.advance()
	state.advance()
	var saved: Variant = JSON.parse_string(JSON.stringify(state.to_dict()))
	var notices: PackedStringArray = []
	var back := EncounterState.from_dict(saved, _encounters, notices)
	t._check(notices.is_empty() and back.active == &"occ_stall" and back.current_beat().id == &"mill"
		and back.origin == {"location": "place_demo_market_square"}, "a midway conversation round-trips: %s" % "; ".join(notices))
	t._check(back.is_named(&"occ_stall") and back.active_record().facts == PackedStringArray(["fact_x"]),
		"disclosure and the host's facts survive the round trip")
	t._check(back.take_information().size() == 1 and back.take_information().is_empty(), "pending information survives once")
	back.choose(0)
	var given: Variant = JSON.parse_string(JSON.stringify(back.to_dict()))
	back.take_information()
	var after_take: Variant = JSON.parse_string(JSON.stringify(back.to_dict()))
	var reloaded := EncounterState.from_dict(after_take, _encounters, notices)
	t._check(reloaded.take_information().is_empty(), "information already taken is never handed over again")
	t._check(EncounterState.from_dict(given, _encounters, notices).take_information().size() == 1,
		"information reached but not yet taken is still handed over after a restart")

	var damaged: Dictionary = JSON.parse_string(JSON.stringify(state.to_dict()))
	damaged["records"]["occ_stall"]["position"] = "done"
	damaged["records"]["occ_stall"]["history"] = ["stall", "talk"]
	notices.clear()
	var clamped := EncounterState.from_dict(damaged, _encounters, notices)
	t._check(not clamped.is_active() and t._any_contains(notices, "could not resume") and clamped.record(&"occ_stall").stage == EncounterState.STAGE_NEW,
		"a save pointing past what was reached restarts the meeting rather than exposing unread lines")
	var foreign: Dictionary = JSON.parse_string(JSON.stringify(state.to_dict()))
	foreign["records"]["occ_stall"]["encounter"] = "encounter_demo_gone"
	foreign["records"]["occ_stall"]["given"] = ["info_demo_nonsense"]
	notices.clear()
	var dropped := EncounterState.from_dict(foreign, _encounters, notices)
	t._check(dropped.records.is_empty() and t._any_contains(notices, "no longer loaded"), "an encounter no longer loaded is dropped")
	notices.clear()
	t._check(EncounterState.from_dict({"version": 9}, _encounters, notices).records.is_empty() and not notices.is_empty(),
		"an unsupported version starts afresh with a notice")
	var completed := _state()
	completed.offer(&"occ_a", DOOR)
	completed.begin_next({})
	_run_to_end(completed)
	var once := EncounterState.from_dict(JSON.parse_string(JSON.stringify(completed.to_dict())), _encounters, notices)
	t._check(once.acknowledge(&"occ_a").get("outcome") == "talked" and once.acknowledge(&"occ_a").is_empty(),
		"a completion pending at save is acknowledged once after a restart")
	completed.acknowledge(&"occ_a")
	var acked := EncounterState.from_dict(JSON.parse_string(JSON.stringify(completed.to_dict())), _encounters, notices)
	t._check(acked.acknowledge(&"occ_a").is_empty() and acked.offer(&"occ_a", DOOR) != "",
		"an acknowledged completion is not repeated after a restart")


# --- Demonstration host --------------------------------------------------------------

func _new_demo(slot: String) -> EncounterDemo:
	EncounterDemo.save_path_override = slot
	var demo: EncounterDemo = (load("res://scenes/encounter/encounter_demo.tscn") as PackedScene).instantiate()
	t.root.add_child(demo)
	await t._frames(4)
	return demo


func _free_demo(demo: EncounterDemo) -> void:
	demo.queue_free()
	EncounterDemo.save_path_override = ""
	t.root.size = t.BASE_SIZE
	await t._frames(2)


func _beat(demo: EncounterDemo) -> StringName:
	var beat := demo.state.current_beat()
	return beat.id if beat else &""


func _press_continue_until(demo: EncounterDemo, beat_id: StringName) -> void:
	var guard := 0
	while demo.view.visible and _beat(demo) != beat_id and demo.view.continue_button.visible and guard < 12:
		guard += 1
		await t.click_visible(demo.view.continue_button)


func _test_demo_door() -> void:
	var demo := await _new_demo(t.save_slot("encounter_door"))
	t._check(not demo.view.visible and demo.load_errors.is_empty() and demo.location == EncounterDemo.OFFICE,
		"the demonstration opens in the study: %s" % "; ".join(demo.load_errors))
	demo.document_list.select(2)
	demo.document_list.item_selected.emit(2)
	await t._frames(2)
	demo.reading.get_v_scroll_bar().value = 120.0
	var scroll := demo.reading.get_v_scroll_bar().value
	await t.click_visible(demo.knock_button)
	await t._frames(2)
	t._check(demo.view.visible and _beat(demo) == &"knock" and demo.view.place_label.text == "The study (office)",
		"a knock presents the visitor at the door")
	t._check(not demo.view.speaker_label.visible and demo.view.portrait.character_id() == &"char_demo_wilfred_nye",
		"the narration has no speaker; the portrait is the person's own")
	await t.click_visible(demo.view.continue_button)
	t._check(demo.view.speaker_label.text == "Wilfred Nye" and demo.view.choice_buttons[0].visible and demo.view.choice_buttons[1].visible
		and not demo.view.continue_button.visible, "at the door: invite him in, or ask him to call another time")
	await t.click_visible(demo.view.choice_buttons[1])
	await t._frames(3)
	t._check(not demo.view.visible and demo.status_label.text.contains("Set aside"), "deferred: back in the study")
	t._check(demo.document == 2 and is_equal_approx(demo.reading.get_v_scroll_bar().value, scroll), "the study is where it was left")
	t._check(demo.outcomes.is_empty() and demo.knock_button.text == "He calls again", "nothing was completed; he can call again")
	await t.click_visible(demo.knock_button)
	await t._frames(2)
	t._check(_beat(demo) == &"greeting" and not demo.view.earlier_button.disabled, "he calls again at the door, with the earlier line kept")
	await t.click_visible(demo.view.earlier_button)
	t._check(demo.view.earlier_panel.visible and demo.view.earlier_label.text.contains("brass-hooked pole")
		and not demo.view.earlier_label.text.contains("Evening. Nye"), "Earlier shows only lines already read")
	await t.click_visible(demo.view.get_node("EarlierPanel").find_child("EarlierClose", true, false))
	await t.click_visible(demo.view.choice_buttons[0])
	t._check(_beat(demo) == &"seated", "invited in")
	await _press_continue_until(demo, &"goodbye")
	t._check(demo.view.continue_button.text == "End the conversation", "the last line ends the conversation")
	await t.click_visible(demo.view.continue_button)
	await t._frames(3)
	t._check(not demo.view.visible and demo.outcomes.get("occ_demo_lamplighter_evening") == "talked", "finished, with its outcome applied")
	demo.view.press_continue()
	demo._apply_handoffs()
	t._check(demo.outcomes.size() == 1 and demo.state.record(EncounterDemo.OCC_DOOR).meetings == 1, "repeated presses apply nothing more")
	await t.click_visible(demo.knock_button)
	t._check(not demo.view.visible and demo.status_label.text.contains("not repeated"), "the finished visit does not replay")
	t._check(demo.people_text.text.contains("Wilfred Nye: 1 meeting"), "the person is listed apart from his meetings")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(demo.save_path))
	t._check(saved["outcomes"].has("occ_demo_lamplighter_evening") and saved["encounters"]["records"]["occ_demo_lamplighter_evening"]["acknowledged"] == true,
		"the outcome and its acknowledgement are saved in the same write")
	await _free_demo(demo)


func _test_demo_boundary_and_wrong_place() -> void:
	var demo := await _new_demo(t.save_slot("encounter_boundary"))
	await t.click_visible(demo.note_button)
	t._check(demo.writing_note, "a note is being written")
	demo.knock()
	await t._frames(2)
	t._check(not demo.view.visible and demo.status_label.text.contains("Waiting"), "the knock waits while a note is half-written")
	await t.click_visible(demo.note_editor.find_child("NoteDone", true, false))
	await t._frames(2)
	t._check(demo.view.visible and _beat(demo) == &"knock", "the knock is presented once the note is put down")
	demo.view.press_step_away()
	await t._frames(3)
	await t.click_visible(demo.go_market)
	t._check(demo.location == EncounterDemo.MARKET and not demo.knock_button.visible, "at the market there is no door to knock at")
	t._check(demo.knock() != "" and demo.status_label.text.contains("not behind"), "the host refuses a knock away from the office")
	t._check(demo.offer(EncounterDemo.OCC_RIVER, WALKER) != "" and demo.status_label.text.contains("river path"),
		"a meeting at another place is refused by the host")
	await _free_demo(demo)


func _test_demo_information_and_acquaintance() -> void:
	var demo := await _new_demo(t.save_slot("encounter_market"))
	await t.click_visible(demo.go_market)
	await t.click_visible(demo.meet_mabel)
	await t.click_visible(demo.view.continue_button)
	t._check(demo.view.choice_buttons[0].visible and not demo.view.choice_buttons[1].visible,
		"before the mill is heard of, Miss Hurst offers only the plain parting")
	await t.click_visible(demo.view.choice_buttons[0])
	await _press_continue_until(demo, &"")
	await t._frames(3)
	t._check(demo.outcomes.get("occ_demo_mabel_first") == "greeted", "the first meeting with the acquaintance is recorded")
	t._check(not demo.view.visible and demo.location == EncounterDemo.MARKET, "back at the market")
	await t.click_visible(demo.meet_stall)
	t._check(demo.view.speaker_label.text == "" , "the stall opens with narration")
	await t.click_visible(demo.view.continue_button)
	t._check(demo.view.speaker_label.text == "The woman at the apple stall", "the stallholder is unnamed until she names herself")
	await t.click_visible(demo.view.continue_button)
	t._check(demo.view.speaker_label.text == "Ada Finch" and demo.heard.size() == 1 and demo.heard_text.text.contains("flood year"),
		"her name, and the first thing heard, arrive with her line")
	await t.click_visible(demo.view.choice_buttons[0])
	t._check(demo.heard.size() == 2 and demo.heard_text.text.contains("heard of, not located") and demo.facts.has(EncounterDemo.FACT_MILL),
		"the direction clue is handed to the host as heard, not located")
	await _press_continue_until(demo, &"")
	await t._frames(3)
	t._check(demo.outcomes.get("occ_demo_apple_stall") == "told_the_way" and demo.heard.size() == 2, "finished, nothing handed over twice")
	await t.click_visible(demo.meet_mabel)
	t._check(not demo.view.visible and demo.status_label.text.contains("another day"), "the host keeps the second meeting for another day")
	await t.click_visible(demo.next_day_button)
	await t.click_visible(demo.meet_mabel)
	await t._frames(2)
	t._check(demo.view.visible and _beat(demo) == &"again", "next day: the acquaintance greets you again, without replaying the first meeting")
	await _press_continue_until(demo, &"")
	await t._frames(3)
	t._check(demo.outcomes.get("occ_demo_mabel_second") == "greeted_again" and demo.people_text.text.contains("Mabel Hurst: 2 meetings"),
		"two meetings with one person")
	await _free_demo(demo)


func _test_demo_reload_midway() -> void:
	var slot: String = t.save_slot("encounter_reload")
	var demo := await _new_demo(slot)
	await t.click_visible(demo.go_river)
	await t.click_visible(demo.meet_walker)
	await t.click_visible(demo.view.continue_button)
	await t.click_visible(demo.view.continue_button)
	t._check(_beat(demo) == &"opinion", "midway through the riverside conversation")
	await demo.reload()
	await t._frames(2)
	t._check(demo.view.visible and _beat(demo) == &"opinion" and demo.status_label.text.contains("Resumed"),
		"a reload resumes on the same line")
	t._check(demo.view.speaker_label.text == "A woman with a small dog", "still unnamed after the reload")
	await t._frames(1)
	demo.queue_free()
	await t._frames(2)
	demo = await _new_demo(slot)
	t._check(demo.view.visible and _beat(demo) == &"opinion", "a fresh start of the scene resumes too")
	await t.click_visible(demo.view.choice_buttons[0])
	await _press_continue_until(demo, &"")
	await t._frames(3)
	t._check(demo.location == EncounterDemo.RIVER and demo.outcomes.get("occ_demo_river_afternoon") == "walked"
		and demo.people_text.text.contains("Ines Barlow"), "finished on the river path, now known by name")
	await _free_demo(demo)


func _test_demo_blocked_and_broken() -> void:
	var demo := await _new_demo(t.save_slot("encounter_blocked"))
	var missing := demo.people.duplicate()
	missing.erase(&"char_demo_wilfred_nye")
	demo.state.offer(&"occ_test_blocked", DOOR)
	demo.state.begin_next({})
	t._check(not demo.view.open(demo.state, missing), "a person who cannot be presented is not shown on a blank screen")
	demo.state.step_away()
	t._check(not demo.view.visible and demo.state.record(&"occ_test_blocked").stage == EncounterState.STAGE_IN_PROGRESS,
		"the blocked meeting stays to resume later")
	t._check(not demo.view.open(EncounterState.new(demo.encounters), demo.people), "nothing active, nothing opened")
	await t.click_visible(demo.broken_button)
	t._check(demo.diagnostics.visible and demo.diagnostics_text.text.contains("the intern does not speak"),
		"the broken example is refused with its diagnostics, without interrupting play")
	await t.click_visible(demo.diagnostics.find_child("DiagnosticsClose", true, false))
	await t.click_visible(demo.reset_button)
	await t._frames(2)
	t._check(demo.state.records.is_empty() and demo.outcomes.is_empty(), "reset starts over")
	await _free_demo(demo)


func _test_keyboard_and_narrow_window() -> void:
	var demo := await _new_demo(t.save_slot("encounter_keys"))
	t.root.size = Vector2i(800, 360)
	await t._frames(3)
	demo.knock()
	await t._frames(2)
	t._key(KEY_ENTER)
	await t._frames(2)
	t._check(_beat(demo) == &"greeting", "Enter continues")
	t._key(KEY_3)
	await t._frames(1)
	t._check(_beat(demo) == &"greeting", "a number with no action does nothing")
	t._key(KEY_1)
	await t._frames(2)
	t._check(_beat(demo) == &"seated", "1 takes the first action")
	var window := Rect2(Vector2.ZERO, demo.size)
	for control: Control in [demo.view.portrait, demo.view.text_panel, demo.view.continue_button, demo.view.step_away_button]:
		t._check(t._inside(control.get_global_rect(), window), "%s fits a narrow landscape window (%s)" % [control.name, control.get_global_rect()])
	t._check(demo.view.portrait.get_global_rect().intersection(demo.view.text_panel.get_global_rect()).get_area() < 1.0,
		"the person and the conversation do not overlap")
	await t.click_visible(demo.view.continue_button)
	t._key(KEY_ESCAPE)
	await t._frames(3)
	t._check(not demo.view.visible and demo.state.record(EncounterDemo.OCC_DOOR).position == &"weather", "Escape steps away, keeping the place")
	var name_value: Variant = demo.view.get("accessibility_name") if "accessibility_name" in demo.view else null
	t._check(name_value == null or String(name_value).contains("lamplighter"), "the view is named for assistive technology")
	await _free_demo(demo)
