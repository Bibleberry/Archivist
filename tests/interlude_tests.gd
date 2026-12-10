class_name InterludeTests
extends RefCounted
## Build 018 (illustrated interludes): authored sequences outside ordinary play.
## Content: both demonstration sequences validate; a broken sequence reports every
## problem (missing picture, missing text, duplicate beat, unknown values, unsupported
## fields) and is never returned; a folder with bad files keeps its good ones. State:
## the start / advance / complete contract, back and jump never past what was read,
## skip only where allowed (and on rereading), finish refused before the end and
## harmless when repeated, acknowledgement exactly once across repeats and restarts,
## a save resumed mid-sequence and a damaged save clamped. Demonstration host, with
## real clicks, taps and keys: both sequences from their triggers, Next / Back / the
## picture / the keyboard, long text scrolled before the page turns, a restart in the
## middle, the return to the exact document, scroll and note, the consequence applied
## once however often the sequence is repeated, a trigger waiting for a boundary,
## the broken example refused without interrupting play, a narrow landscape window,
## transitions completed by input and skipped under reduced motion. It cannot prove
## how the pictures or text look or feel on a device.

const RECOLLECTION := InterludeDemo.RECOLLECTION
const KNOCK := InterludeDemo.KNOCK

var t
var _sequences: Dictionary[StringName, InterludeData]


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	InterludePlayer.transition_scale = 0.0
	_test_content()
	_test_broken_content()
	_test_state_contract()
	_test_skip_and_repeat()
	_test_state_persistence()
	await _test_demo_recollection()
	await _test_demo_restart_mid_sequence()
	await _test_demo_knock_and_boundary()
	await _test_demo_broken_example()
	await _test_narrow_window_and_input()
	await _test_transitions()


# --- Content -------------------------------------------------------------------------

func _test_content() -> void:
	var loaded := InterludeLoader.load_directory(InterludeDemo.CONTENT_DIR)
	t._check(loaded.errors.is_empty(), "demonstration interludes load cleanly: %s" % "; ".join(loaded.errors))
	_sequences = loaded.sequences
	t._check(_sequences.has(RECOLLECTION) and _sequences.has(KNOCK), "both demonstration sequences are loaded")
	if not _sequences.has(RECOLLECTION):
		return
	var road := _sequences[RECOLLECTION]
	t._check(road.beat_count() == 4 and road.beats[2].layout == InterludeData.LAYOUT_TEXT,
		"the recollection mixes illustrations and a text page")
	t._check(road.beats[1].fit == InterludeData.FIT_COVER and road.beats[1].focus == Vector2(0.42, 0.5),
		"fit and focus are read")
	t._check(road.end_label == "Return to the desk" and road.allow_back and not road.allow_skip, "end label and navigation rules are read")
	t._check(not _sequences[KNOCK].allow_back, "the knock does not allow turning back")
	for sequence: InterludeData in _sequences.values():
		for beat in sequence.beats:
			if beat.layout == InterludeData.LAYOUT_ILLUSTRATION:
				t._check(load(beat.image_path) is Texture2D, "%s/%s has an imported picture" % [sequence.id, beat.id])


func _test_broken_content() -> void:
	var broken := InterludeLoader.load_file("res://tests/fixtures/interlude_missing_asset.json")
	t._check(not broken.is_ok() and broken.sequence == null, "a broken sequence is not returned")
	for fragment in ["no_such_picture.png", "beats[2].text is required", "beats[3].id third is used twice",
			"transition must be one of", "focus must be [x, y]", "autoplay_seconds is not supported"]:
		t._check(t._any_contains(broken.errors, fragment), "the broken sequence reports '%s': %s" % [fragment, "; ".join(broken.errors)])
	var malformed := InterludeLoader.parse_text("{ \"id\": oops }", "inline.json")
	t._check(not malformed.is_ok() and t._any_contains(malformed.errors, "malformed JSON"), "malformed JSON is diagnosed")
	var folder := InterludeLoader.load_directory("res://tests/fixtures/interludes_broken")
	t._check(folder.sequences.size() == 1 and folder.sequences.has(KNOCK), "a folder keeps its valid sequences")
	t._check(t._any_contains(folder.errors, "a_broken.json") and t._any_contains(folder.errors, "b_malformed.json"),
		"a folder reports each bad file")
	var missing := InterludeLoader.load_file("res://content/interludes/none.json")
	t._check(not missing.is_ok() and t._any_contains(missing.errors, "not found"), "a missing file is diagnosed")
	var text_with_image := InterludeLoader.parse_dictionary({"schema_version": 1, "id": "interlude_x", "title": "x",
		"beats": [{"id": "a", "layout": "text", "text": "t", "image": "res://assets/interludes/road_at_dusk.png"}]}, "inline")
	t._check(not text_with_image.is_ok(), "a text beat with a picture is refused")
	var too_long := InterludeLoader.parse_dictionary({"schema_version": 1, "id": "interlude_x", "title": "x",
		"beats": [{"id": "a", "layout": "text", "text": "w".repeat(InterludeLoader.MAX_TEXT_LENGTH + 1)}]}, "inline")
	t._check(not too_long.is_ok(), "text beyond the length limit is refused")


# --- State contract ------------------------------------------------------------------

func _state() -> InterludeState:
	return InterludeState.new(_sequences)


func _test_state_contract() -> void:
	var state := _state()
	t._check(state.request(&"interlude_unknown") != "", "an unknown sequence is refused")
	t._check(state.begin_next({}) == &"", "nothing starts with nothing queued")
	t._check(state.request(RECOLLECTION) == "", "a sequence is queued")
	t._check(state.request(RECOLLECTION) != "", "the same sequence is not queued twice")
	t._check(state.begin_next({"document": 2}) == RECOLLECTION and state.position() == 0, "begin starts at the first beat")
	t._check(state.request(RECOLLECTION) != "", "an active sequence cannot be requested again")
	t._check(state.finish().is_empty() and state.is_active(), "finish is refused before the last beat")
	t._check(state.finish(true).is_empty() and state.is_active(), "skipping is refused on a first reading without allow_skip")
	t._check(not state.go_to(2), "a beat not yet reached cannot be opened")
	t._check(state.advance() and state.advance() and state.position() == 2, "advance moves on")
	t._check(state.back() and state.position() == 1, "back returns to a read beat")
	t._check(state.go_to(2) and not state.go_to(3), "jumping is limited to the furthest beat read")
	t._check(state.advance() and state.is_at_last_beat(), "the last beat is reached")
	t._check(not state.advance(), "there is nothing past the last beat")
	var origin := state.finish()
	t._check(origin == {"document": 2} and not state.is_active(), "finish hands back the origin")
	t._check(state.finish().is_empty(), "a repeated finish is harmless")
	t._check(state.pending_acknowledgements() == [RECOLLECTION], "the completion waits for acknowledgement")
	t._check(state.acknowledge(RECOLLECTION), "the first acknowledgement is accepted")
	t._check(not state.acknowledge(RECOLLECTION), "a second acknowledgement is refused")
	t._check(state.pending_acknowledgements().is_empty(), "nothing is pending after acknowledgement")


func _test_skip_and_repeat() -> void:
	var state := _state()
	state.request(KNOCK)
	state.begin_next({})
	t._check(not state.can_skip() and not state.can_go_back(), "the knock offers neither skip nor back on a first reading")
	state.advance()
	t._check(not state.back(), "back is refused where the sequence does not allow it")
	while state.advance():
		pass
	state.finish()
	t._check(state.acknowledge(KNOCK), "the knock is acknowledged once")
	t._check(state.request(KNOCK) == "" and state.begin_next({}) == KNOCK, "a repeatable sequence can be read again")
	t._check(state.can_skip(), "a sequence already read may be skipped")

	t._check(not state.finish(true).is_empty() or not state.is_active(), "skipping on a rereading finishes it")
	t._check(state.record(KNOCK).completions == 2, "completions are counted")
	t._check(state.pending_acknowledgements().is_empty() and not state.acknowledge(KNOCK),
		"a repeat never asks for a second acknowledgement")
	var once := InterludeLoader.parse_dictionary({"schema_version": 1, "id": "interlude_once", "title": "Once",
		"repeatable": false, "allow_skip": true,
		"beats": [{"id": "a", "layout": "text", "text": "one"}, {"id": "b", "layout": "text", "text": "two"}]}, "inline")
	t._check(once.is_ok(), "an inline non-repeatable sequence loads: %s" % "; ".join(once.errors))
	var only: Dictionary[StringName, InterludeData] = {&"interlude_once": once.sequence}
	var single := InterludeState.new(only)
	single.request(&"interlude_once")
	single.begin_next({})
	t._check(single.can_skip(), "allow_skip offers skipping on a first reading")
	single.finish(true)
	t._check(single.record(&"interlude_once").furthest == 1, "a skip marks the whole sequence as reached")
	t._check(single.request(&"interlude_once") != "", "a non-repeatable sequence is not started again")


func _test_state_persistence() -> void:
	var state := _state()
	state.request(RECOLLECTION)
	state.request(KNOCK)
	state.begin_next({"document": 1, "note": "n"})
	state.advance()
	state.advance()
	var notices: PackedStringArray = []
	var restored := InterludeState.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())), _sequences, notices)
	t._check(notices.is_empty(), "a clean state restores without notices: %s" % "; ".join(notices))
	t._check(restored.active == RECOLLECTION and restored.position() == 2, "the active sequence resumes on its beat")
	t._check(restored.origin == {"document": 1.0, "note": "n"} or restored.origin == {"document": 1, "note": "n"}, "the origin survives a save")
	t._check(restored.queue == [KNOCK], "the waiting sequence survives a save")
	restored.advance()
	restored.finish()
	var pending := InterludeState.from_dict(JSON.parse_string(JSON.stringify(restored.to_dict())), _sequences, notices)
	t._check(pending.pending_acknowledgements() == [RECOLLECTION], "an unacknowledged completion survives a restart")
	pending.acknowledge(RECOLLECTION)
	var done := InterludeState.from_dict(pending.to_dict(), _sequences, notices)
	t._check(not done.acknowledge(RECOLLECTION), "an acknowledged completion stays acknowledged after a restart")

	var damaged := {"version": 1, "active": "interlude_demo_evening_road", "origin": "bad", "queue": ["interlude_gone", 4],
		"records": {"interlude_demo_evening_road": {"position": 99, "furthest": 1, "in_progress": true},
			"interlude_gone": {"position": 0}, "interlude_demo_knock_at_night": "x"}}
	notices.clear()
	var clamped := InterludeState.from_dict(damaged, _sequences, notices)
	t._check(clamped.position() == 1, "a damaged position never opens an unread beat")
	t._check(clamped.origin.is_empty() and clamped.queue.is_empty(), "damaged origin and queue are dropped")
	t._check(notices.size() == 2, "dropped records are reported: %s" % "; ".join(notices))
	notices.clear()
	var foreign := InterludeState.from_dict({"version": 7}, _sequences, notices)
	t._check(not foreign.is_active() and notices.size() == 1, "an unknown version starts afresh with a notice")


# --- Demonstration host --------------------------------------------------------------

func _new_demo(slot: String) -> InterludeDemo:
	InterludeDemo.save_path_override = slot
	var demo: InterludeDemo = (load("res://scenes/interlude/interlude_demo.tscn") as PackedScene).instantiate()
	t.root.add_child(demo)
	await t._frames(4)
	return demo


func _free_demo(demo: InterludeDemo) -> void:
	demo.queue_free()
	InterludeDemo.save_path_override = ""
	t.root.size = t.BASE_SIZE
	await t._frames(2)


func _beat(demo: InterludeDemo) -> StringName:
	return demo.interludes.current_beat().id if demo.interludes.is_active() else &""


func _test_demo_recollection() -> void:
	var slot: String = t.save_slot("interlude_recollection")
	var demo := await _new_demo(slot)
	t._check(not demo.player.visible and demo.load_errors.is_empty(), "the demonstration opens on the desk")
	await t.click_visible(demo.document_list)  # Focus; then pick the second document.
	demo.document_list.select(1)
	demo.document_list.item_selected.emit(1)
	await t._frames(2)
	demo.reading.get_v_scroll_bar().value = 140.0
	demo.note = "keep this"
	var scroll_before := demo.reading.get_v_scroll_bar().value
	t._check(scroll_before > 0.0, "the reading pane is scrolled before the interlude")
	await t.click_visible(demo.recollection_button)
	await t._frames(2)
	t._check(demo.player.visible and _beat(demo) == &"road", "the recollection starts from its trigger")
	t._check(demo.player.art.visible and demo.player.art.texture != null, "the first picture is shown")
	t._check(not demo.player.skip_button.visible, "a first reading offers no skip")
	t._check(demo.player.back_button.disabled, "back is disabled on the first beat")
	t._check(demo.recollection_button.disabled, "triggers are disabled while an interlude is showing")
	var picture := demo.player.art.get_global_rect()
	var image := Rect2(demo.player.art.global_position + demo.player.art.image_rect().position, demo.player.art.image_rect().size)
	t._check(t._inside(image, picture) and is_equal_approx(image.size.x / image.size.y, 1600.0 / 900.0),
		"a contained picture keeps its proportions and fits its frame")
	await t.click_visible(demo.player.next_button)
	t._check(_beat(demo) == &"lamp", "Next turns the page")
	var cover := demo.player.art.image_rect()
	t._check(cover.size.x >= demo.player.art.size.x - 0.5 and cover.size.y >= demo.player.art.size.y - 0.5,
		"a covered picture fills its frame")
	await t.click_visible(demo.player.back_button)
	t._check(_beat(demo) == &"road", "Back returns to the read page")
	t._click(t._to_window(t._centre(demo.player.art)))
	await t._frames(2)
	t._check(_beat(demo) == &"lamp", "a click on the picture turns the page")
	t._check(not demo.player.has_unseen_text(), "a short text fits its panel")
	t._key(KEY_RIGHT)
	await t._frames(3)
	t._check(_beat(demo) == &"reflection", "Right turns the page")
	t._check(demo.player.has_unseen_text() and demo.player.next_button.text.begins_with("More"),
		"long text shows More before the page can turn")
	var guard := 0
	while demo.player.has_unseen_text() and guard < 20:
		await t.click_visible(demo.player.next_button)
		await t._frames(2)
		guard += 1
	t._check(_beat(demo) == &"reflection" and guard > 0, "Next scrolled the long text instead of turning the page")
	t._check(demo.player.next_button.text.begins_with("Next"), "Next is offered once the text has been seen")
	await t.click_visible(demo.player.next_button)
	await t._frames(3)
	t._check(_beat(demo) == &"morning" and demo.player.next_button.text == "Return to the desk", "the last page offers the end label")
	await t.click_visible(demo.player.next_button)
	await t._frames(4)
	t._check(not demo.player.visible and not demo.interludes.is_active(), "the end returns to the desk")
	t._check(demo.document == 1 and demo.document_list.is_selected(1), "the same document is open after the return")
	t._check(absf(demo.reading.get_v_scroll_bar().value - scroll_before) < 1.0, "the reading pane keeps its scroll position")
	t._check(demo.note == "keep this", "the note in progress is kept")
	t._check(demo.effects.has("remembered_" + String(RECOLLECTION)), "the consequence is applied")
	# Repeat: completed again, consequence not doubled.
	for i in 2:
		await t.click_visible(demo.recollection_button)
		while demo.interludes.is_active():
			demo.player.request_next()
			await t._frames(1)
	t._check(demo.interludes.record(RECOLLECTION).completions == 3 and demo.effects.size() == 1,
		"repeating the sequence never repeats its consequence")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(slot))
	t._check((saved["effects"] as Array).size() == 1, "the saved consequences hold it once")
	await _free_demo(demo)


func _test_demo_restart_mid_sequence() -> void:
	var slot: String = t.save_slot("interlude_restart")
	var demo := await _new_demo(slot)
	demo.document_list.select(2)
	demo.document_list.item_selected.emit(2)
	demo.note = "mid"
	demo.trigger(RECOLLECTION)
	demo.player.request_next()
	await t._frames(2)
	t._check(_beat(demo) == &"lamp", "the reader is on the second page before the restart")
	await _free_demo(demo)
	demo = await _new_demo(slot)
	t._check(demo.player.visible and _beat(demo) == &"lamp", "a restart resumes on the same page")
	t._check(not demo.player.back_button.disabled, "back still reaches the read page after a restart")
	demo.player.request_next()
	await t._frames(2)
	# Repeated input at the end finishes once.
	var finishes := [0]
	demo.player.finished.connect(func(_id: StringName, _o: Dictionary) -> void: finishes[0] += 1)
	while demo.interludes.is_active():
		demo.player.request_next()
		await t._frames(1)
	demo.player.request_next()
	demo.player.request_next()
	await t._frames(4)
	t._check(finishes[0] == 1, "repeated presses at the end finish once")
	t._check(demo.document == 2 and demo.note == "mid", "the return after a restart reaches the original context")
	# A restart after completion keeps the consequence once.
	await _free_demo(demo)
	demo = await _new_demo(slot)
	t._check(not demo.player.visible and demo.effects.size() == 1 and demo.interludes.is_acknowledged(RECOLLECTION),
		"after a restart the completion stays applied once")
	# A save written between finish and acknowledgement is acknowledged on load.
	var state := InterludeState.new(demo.sequences)
	state.request(KNOCK)
	state.begin_next({"document": 0})
	while state.advance():
		pass
	state.finish()
	var file := FileAccess.open(slot, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 1, "host": {"document": 0, "phase": "night"}, "effects": [], "interludes": state.to_dict()}))
	file.close()
	await demo.reload()
	await t._frames(2)
	t._check(demo.effects.has("letter_on_desk") and demo.document_list.item_count == 4, "a pending acknowledgement is applied once on load")
	await demo.reload()
	t._check(demo.document_list.item_count == 4, "reloading again does not add a second letter")
	await _free_demo(demo)


func _test_demo_knock_and_boundary() -> void:
	var slot: String = t.save_slot("interlude_knock")
	var demo := await _new_demo(slot)
	await t.click_visible(demo.phase_button)
	t._check(demo.phase == &"day" and demo.knock_button.disabled, "the host keeps the knock to the night")
	t._check(demo.trigger(KNOCK) != "" and not demo.interludes.is_active(), "a trigger refused by the host starts nothing")
	await t.click_visible(demo.phase_button)
	await t.click_visible(demo.note_button)
	t._check(demo.writing_note, "a note is being written")
	demo.note_field.text = "half a thought"
	await t.click_visible(demo.knock_button)
	await t._frames(2)
	t._check(not demo.player.visible and demo.interludes.queue == [KNOCK], "the knock waits while the note is open")
	t._check(demo.status_label.text.begins_with("Waiting"), "the host says the interlude is waiting")
	await t.click_visible(demo.note_done)
	await t._frames(2)
	t._check(demo.player.visible and _beat(demo) == &"knock", "the knock begins once the note is put down")
	t._check(demo.note == "half a thought", "the note was kept")
	t._check(not demo.player.back_button.visible, "the knock shows no Back")
	t._key(KEY_LEFT)
	await t._frames(2)
	t._check(_beat(demo) == &"knock", "Left does nothing where back is not allowed")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(not demo.player.skip_confirm.visible, "Escape offers no skip on a first reading")
	# Touch: a tap on the picture.
	var at: Vector2 = t._to_window(t._centre(demo.player.art))
	t._touch(at, true)
	t._touch(at, false)
	await t._frames(3)
	t._check(_beat(demo) == &"storm", "a tap on the picture turns the page")
	t._key(KEY_SPACE)
	await t._frames(2)
	t._key(KEY_ENTER)
	await t._frames(2)
	t._check(_beat(demo) == &"after" and demo.player.background.color == InterludePlayer.TONES[&"night"],
		"Space and Enter turn the page; a text page takes its tone")
	t._check(demo.player.next_button.text == "Take the letter to the desk", "the knock ends with its own label")
	t._key(KEY_ENTER)
	await t._frames(4)
	t._check(not demo.interludes.is_active() and demo.effects.has("letter_on_desk"), "the knock leaves its letter")
	t._check(demo.document_list.item_count == 4, "the letter appears on the desk")
	# Rereading: skip is offered, confirmed and still counts.
	await t.click_visible(demo.knock_button)
	t._check(demo.player.skip_button.visible, "a reread sequence offers Skip")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(demo.player.skip_confirm.visible, "Escape asks before skipping")
	await t.click_visible(demo.player.skip_no)
	t._check(demo.interludes.is_active() and not demo.player.skip_confirm.visible, "Keep reading cancels the skip")
	await t.click_visible(demo.player.skip_button)
	await t.click_visible(demo.player.skip_yes)
	await t._frames(3)
	t._check(not demo.interludes.is_active() and demo.interludes.record(KNOCK).completions == 2, "a confirmed skip completes the reread")
	t._check(demo.document_list.item_count == 4, "the reread adds no second letter")
	await _free_demo(demo)


func _test_demo_broken_example() -> void:
	var demo := await _new_demo(t.save_slot("interlude_broken"))
	await t.click_visible(demo.broken_button)
	t._check(demo.diagnostics.visible and demo.diagnostics_text.text.contains("no_such_picture.png"),
		"the broken example is refused with its diagnostics")
	t._check(not demo.interludes.is_active() and not demo.player.visible, "the broken example interrupts nothing")
	await t.click_visible(demo.diagnostics_close)
	t._check(not demo.diagnostics.visible, "the diagnostics close")
	t._check(demo.trigger(&"interlude_demo_broken") != "", "a host cannot start a sequence that failed validation")
	# A corrupt save starts afresh with a notice.
	var file := FileAccess.open(demo.save_path, FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	await demo.reload()
	t._check(demo.status_label.text.contains("could not be read") and not demo.interludes.is_active(),
		"an unreadable demonstration save starts afresh")
	await _free_demo(demo)


func _test_narrow_window_and_input() -> void:
	var demo := await _new_demo(t.save_slot("interlude_narrow"))
	t.root.size = Vector2i(800, 360)
	await t._frames(3)
	demo.trigger(RECOLLECTION)
	await t._frames(3)
	var view := Rect2(Vector2.ZERO, demo.player.size)
	t._check(demo.player.side_by_side, "a short landscape window puts the text beside the picture")
	for control: Control in [demo.player.art, demo.player.text_panel, demo.player.next_button, demo.player.back_button]:
		t._check(t._inside(control.get_global_rect(), view), "%s fits the narrow window" % control.name)
	t._check(not demo.player.art.get_global_rect().intersects(demo.player.text_panel.get_global_rect()),
		"the picture and the text do not overlap")
	await t.click_visible(demo.player.next_button)
	t._check(_beat(demo) == &"lamp", "Next is pressable in the narrow window")
	demo.player.request_next()
	await t._frames(3)
	t._check(demo.player.has_unseen_text(), "the long page overflows the narrow window")
	t._key(KEY_PAGEDOWN)
	await t._frames(2)
	t._check(demo.player.text_scroll.scroll_vertical > 0 and _beat(demo) == &"reflection", "Page Down scrolls without turning the page")
	t.root.size = t.BASE_SIZE
	await t._frames(3)
	t._check(demo.player.text_panel.size.x <= InterludePlayer.READING_WIDTH + 0.5
		and t._inside(demo.player.text_panel.get_global_rect(), Rect2(Vector2.ZERO, demo.player.size)),
		"a wider window lays the text page out again at a readable width")
	demo.player.request_next()
	await t._frames(4)
	t._check(not demo.player.side_by_side, "an ordinary landscape window puts the text beneath the picture")
	await _free_demo(demo)


func _test_transitions() -> void:
	var demo := await _new_demo(t.save_slot("interlude_transitions"))
	InterludePlayer.transition_scale = 1.0
	demo.player.reduced_motion = false
	demo.trigger(RECOLLECTION)
	await t._frames(1)
	t._check(demo.player.is_transitioning(), "a fade plays when motion is allowed")
	demo.player.request_next()
	t._check(not demo.player.is_transitioning() and _beat(demo) == &"road",
		"input during a transition completes it without turning the page")
	demo.player.request_next()
	t._check(demo.player.is_transitioning() and _beat(demo) == &"lamp", "the next page dissolves in")
	demo.player.reduced_motion = true
	demo.player.request_back()
	t._check(not demo.player.is_transitioning() and demo.player.content.modulate.a == 1.0,
		"reduced motion shows the page at once")
	demo.player.request_next()
	t._check(not demo.player.is_transitioning(), "reduced motion never animates")
	InterludePlayer.transition_scale = 0.0
	await _free_demo(demo)
