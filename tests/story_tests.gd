class_name StoryTests
extends RefCounted
## Build 015: chapters and story occurrences (docs/story_workshop.md).
## - The demonstration manifest loads and passes the authoring checks; the broken
##   fixture fails each check it is built to fail.
## - Rules: chapters move only on their authored exit and entrance, reset nothing,
##   and inquiries need not resolve; occurrences queue deterministically, present one
##   at a time, never while reading, phase-conditioned ones only in their phase;
##   effects apply exactly once; recurring occurrences respect their limit/interval.
## - Save/restore round-trips exactly and a restored checkpoint repeats nothing;
##   corrupted saves are refused.
## - A full scene playthrough across three chapters, checking at every step that the
##   player sees nothing not yet presented (no hidden objectives, no future chapters).

const MANIFEST := "res://content/story_demo/story_demo.json"
const BROKEN := "res://tests/fixtures/story_broken.json"
const SCENE := "res://scenes/story_demo/story_workshop.tscn"
const SAVE := "user://test_runs/story/demo_save.json"
const A := &"case_story_demo_a"
const B := &"case_story_demo_b"
const C := &"case_story_demo_c"
const D := &"case_story_demo_d"
const CH1 := &"chapter_demo_first"
const CH2 := &"chapter_demo_second"
const CH3 := &"chapter_demo_third"
const KNOCK := &"occurrence_demo_first_knock"
const CORRESPONDENT := &"occurrence_demo_correspondent"
const LETTER := &"occurrence_demo_second_letter"
const CALL := &"occurrence_demo_second_call"
const PARCEL := &"occurrence_demo_delayed_parcel"
const SOUND := &"occurrence_demo_night_sound"

var t
var book: StoryBook


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	var loaded := StoryBook.load_file(MANIFEST)
	t._check(loaded.is_ok(), "story demo manifest loads: %s" % "; ".join(loaded.errors))
	if not loaded.is_ok():
		return
	book = loaded.book
	_test_demo_validates()
	_test_broken_fixture()
	_test_parse_errors()
	_test_engine_rules()
	_test_save_restore()
	_test_corrupt_saves()
	await _test_scene_playthrough()


func _new_director() -> StoryDirector:
	return StoryDirector.new(book, ProgressState.new(), StoryPhaseSource.new())


func _test_demo_validates() -> void:
	var r := StoryValidator.validate(book)
	t._check(r.is_ok() and r.warnings.is_empty(), "demo manifest passes the authoring checks: %s" % "; ".join(r.lines()))
	t._check(book.chapters.size() == 3 and book.chapters[2].exit == null, "demo has three chapters, the last open-ended")


func _test_broken_fixture() -> void:
	var loaded := StoryBook.load_file(BROKEN)
	t._check(loaded.is_ok(), "broken fixture parses (its faults are for the validator)")
	if not loaded.is_ok():
		return
	var r := StoryValidator.validate(loaded.book)
	var text := "\n".join(r.lines())
	t._check(not r.is_ok(), "broken fixture fails validation")
	for expected: String in [
		"duplicate_id: occurrence_broken_twin",
		"unknown_id: occurrence occurrence_broken_unknown_case names unknown inquiry case_story_nobody",
		"unknown_id: chapter chapter_broken_two exit names unknown chapter chapter_broken_missing",
		"impossible: chapter chapter_broken_one has no exit",
		"impossible: chapter chapter_broken_two entrance requires chapter_broken_two to be current",
		"impossible: occurrence occurrence_broken_days needs day >= 5 and day <= 2",
		"impossible: occurrence occurrence_broken_flag needs flag never_set_anywhere",
		"impossible: occurrence occurrence_broken_self waits for its own acknowledgement",
		"impossible: occurrences occurrence_broken_ping -> occurrence_broken_pong wait for each other",
		"impossible: occurrence occurrence_broken_scope requires chapter_broken_two",
		"impossible: occurrence occurrence_broken_both needs case_story_demo_a both open and resolved",
		"duplicate_occurrence: occurrence_broken_copy_a and occurrence_broken_copy_b",
		"WARNING ambiguous_order: occurrence_broken_order_a and occurrence_broken_order_b",
	]:
		t._check(text.contains(expected), "validator reports: %s" % expected)
	t._check(text.count("wait for each other") == 1, "a cycle is reported once")
	# The production library's cases can be supplied as known IDs.
	var lib := StoryValidator.validate(loaded.book, [&"case_story_nobody"])
	t._check(not "\n".join(lib.lines()).contains("case_story_nobody"), "externally known inquiries are accepted")


func _test_parse_errors() -> void:
	var bad := {
		"schema_version": 1, "id": "story_demo_parse", "chapters": [
			{"id": "chapter_parse_one", "label": "One", "entrance": {"phase": "dusk", "when": 3}},
		],
		"occurrences": [
			{"id": "occurrence_parse_a", "condition": {}, "presentation": {"kind": "pigeon"},
				"text": {"heading": "x"}, "repeat": {"limit": 1}, "delay": 2},
		],
	}
	var r := StoryBook.parse_dictionary(bad, "fixture")
	var text := "\n".join(r.errors)
	t._check(not r.is_ok(), "malformed story manifest is refused")
	for expected: String in ["phase must be one of day, night", "is not supported in this build", "presentation.kind must be one of",
			"cue must be a non-empty visual cue", "repeat.limit must be an integer of at least 2"]:
		t._check(text.contains(expected), "parse error reported: %s (%s)" % [expected, text])


func _test_engine_rules() -> void:
	var d := _new_director()
	var p := d.progress
	t._check(d.checkpoint(), "first checkpoint enters the first chapter")
	t._check(d.state.current_chapter == CH1, "chapter one is current")
	t._check(p.explicitly_unlocked_cases == [A, B, C], "chapter one's entry effects applied")
	t._check(not d.checkpoint(), "a second checkpoint with the same facts changes nothing")
	t._check(d.queue().is_empty(), "nothing is queued on day 1 before C is taken on")
	p.received_cases.append_array([A, B, C])
	d.checkpoint()
	t._check(d.queue().size() == 1 and d.queue()[0].id == CORRESPONDENT, "taking on C queues its correspondent")
	d.phase_source.busy = true
	t._check(d.presentable() == null, "nothing is presented while reading")
	t._check(not d.present(CORRESPONDENT), "present() refuses while reading")
	d.phase_source.busy = false
	t._check(d.present(CORRESPONDENT), "presented once the player looks up")
	t._check(d.presentable() == null, "one occurrence at a time")
	t._check(d.acknowledge(CORRESPONDENT) and not d.acknowledge(CORRESPONDENT), "acknowledged exactly once")
	t._check(not d.let_pass(CORRESPONDENT), "a non-optional occurrence cannot be let pass")
	# Resolving A meets chapter one's exit, but chapter two's entrance waits for day 3.
	p.resolved_cases.append(A)
	d.checkpoint()
	t._check(d.state.current_chapter == CH1, "chapter two waits for its own entrance condition")
	p.day = 2
	d.checkpoint()
	t._check(d.queue().size() == 1 and d.queue()[0].id == KNOCK, "day 2: the knock (day phase) is queued; the correspondent waits its interval")
	d.present(KNOCK)
	d.acknowledge(KNOCK)
	t._check(p.story_flags.get("demo_caller_met") == true, "the knock's effect applied")
	p.day = 3
	d.checkpoint()
	t._check(d.state.current_chapter == CH2 and d.state.reached_chapters[CH2] == 3, "day 3: chapter two entered")
	t._check(p.received_cases.has(B) and not p.resolved_cases.has(B), "open research (B) carries over unchanged")
	var order: Array[StringName] = []
	for o in d.queue():
		order.append(o.id)
	t._check(order == [LETTER, CALL, CORRESPONDENT], "same-checkpoint queue follows sequence, then manifest order: %s" % [order])
	for id in order:
		t._check(d.present(id) and d.acknowledge(id), "%s presented and acknowledged in order" % id)
	t._check(d.state.records[CORRESPONDENT].count == 2, "the recurring correspondent has written twice")
	# Night: the optional sound, only in its phase.
	d.checkpoint()
	t._check(d.presentable() == null, "nothing at daytime")
	d.phase_source.phase = StoryPhaseSource.NIGHT
	d.checkpoint()
	t._check(d.presentable() != null and d.presentable().id == SOUND, "night: the optional sound is presentable")
	d.phase_source.phase = StoryPhaseSource.DAY
	t._check(d.presentable() == null, "a queued night occurrence waits for the night")
	d.phase_source.phase = StoryPhaseSource.NIGHT
	d.present(SOUND)
	t._check(d.let_pass(SOUND) and not p.story_flags.has("demo_night_sound_heard"), "letting it pass applies no effect")
	p.day = 4
	d.phase_source.phase = StoryPhaseSource.DAY
	d.checkpoint()
	t._check(d.state.state_of(PARCEL) == &"", "day 4: the delayed parcel is not yet due")
	t._check(d.state.current_chapter == CH2, "day 4: still chapter two")
	p.day = 5
	d.checkpoint()
	t._check(d.state.current_chapter == CH3, "day 5: chapter two's exit (two days, letter read) leads to chapter three")
	var q: Array[StringName] = []
	for o in d.queue():
		q.append(o.id)
	t._check(q.has(PARCEL) and q.has(CORRESPONDENT), "day 5: delayed parcel and third letter queued: %s" % [q])
	for o in d.queue():
		d.present(o.id)
		d.acknowledge(o.id)
	t._check(d.state.records[CORRESPONDENT].count == 3, "the correspondent wrote three times")
	p.day = 9
	d.checkpoint()
	t._check(d.state.state_of(CORRESPONDENT) == StoryState.ACKNOWLEDGED and d.queue().is_empty(), "the recurrence stops at its limit")
	t._check(p.received_cases.has(B) and not p.resolved_cases.has(B), "B is still open in chapter three: no chapter required it")
	var entered := 0
	for e in d.state.log:
		if e["what"] == &"entered":
			entered += 1
	t._check(entered == 3, "each chapter entered exactly once")
	# A resolved C stops the correspondent's queueing even before its limit.
	var d2 := _new_director()
	d2.checkpoint()
	d2.progress.received_cases.append(C)
	d2.progress.resolved_cases.append(C)
	d2.checkpoint()
	t._check(d2.queue().is_empty(), "a resolved inquiry no longer draws its correspondent")


func _advance_to_mid(d: StoryDirector) -> void:
	var p := d.progress
	d.checkpoint()
	p.received_cases.append_array([A, B, C])
	d.checkpoint()
	d.present(CORRESPONDENT)
	d.acknowledge(CORRESPONDENT)
	p.resolved_cases.append(A)
	p.day = 3
	d.checkpoint()
	d.present(LETTER)
	d.acknowledge(LETTER)
	d.present(CALL)  # left showing: saved mid-presentation


func _test_save_restore() -> void:
	var d := _new_director()
	_advance_to_mid(d)
	var text := StorySave.to_json(d, {"notes": {"case_story_demo_b": ["Note 1 (synthetic)"]}})
	var loaded := StorySave.from_json(text, book)
	t._check(loaded.is_ok(), "save restores: %s" % "; ".join(loaded.errors))
	if not loaded.is_ok():
		return
	var phase := StoryPhaseSource.new()
	phase.phase = loaded.phase
	var r := StoryDirector.new(book, loaded.progress, phase, loaded.state)
	t._check(StorySave.to_json(r, loaded.extra) == text, "restored state serializes identically")
	t._check(not r.checkpoint(), "a checkpoint after restore changes nothing (no repeats)")
	t._check(r.showing() != null and r.showing().id == CALL, "the occurrence being shown is still shown")
	t._check(r.state.records[LETTER].state == StoryState.ACKNOWLEDGED, "acknowledged stays acknowledged")
	var flags_before := r.progress.story_flags.duplicate()
	t._check(not r.present(LETTER) and not r.acknowledge(LETTER), "an acknowledged occurrence cannot be repeated after restore")
	t._check(r.progress.story_flags == flags_before, "no effect is reapplied after restore")
	# Repeated save/restore cycles are stable.
	var again := StorySave.from_json(StorySave.to_json(r, loaded.extra), book)
	t._check(again.is_ok() and StorySave.to_json(StoryDirector.new(book, again.progress, phase, again.state), again.extra) == text,
		"a second round trip is identical")


func _test_corrupt_saves() -> void:
	var d := _new_director()
	_advance_to_mid(d)
	var good := StorySave.to_dict(d)
	var cases := {
		"unknown occurrence": func(s: Dictionary) -> void: s["state"]["records"]["occurrence_demo_nobody"] = s["state"]["records"]["occurrence_demo_second_letter"],
		"acknowledged without presentation": func(s: Dictionary) -> void: s["state"]["records"]["occurrence_demo_second_letter"]["count"] = 0,
		"non-optional let pass": func(s: Dictionary) -> void: s["state"]["records"]["occurrence_demo_second_letter"]["state"] = "passed",
		"skipped chapter": func(s: Dictionary) -> void: s["state"]["reached_chapters"] = [{"id": "chapter_demo_second", "day": 3}],
		"unknown inquiry": func(s: Dictionary) -> void: s["progress"]["received_cases"].append("case_story_demo_zzz"),
		"over limit": func(s: Dictionary) -> void: s["state"]["records"]["occurrence_demo_correspondent"]["count"] = 4,
		"bad phase": func(s: Dictionary) -> void: s["phase"] = "dusk",
		"other story": func(s: Dictionary) -> void: s["story"] = "story_demo_other",
	}
	for label: String in cases:
		var s: Dictionary = JSON.parse_string(JSON.stringify(good))
		(cases[label] as Callable).call(s)
		var l := StorySave.from_dict(s, book)
		t._check(not l.is_ok(), "corrupt save refused: %s" % label)
	t._check(not StorySave.from_json("{oops", book).is_ok(), "malformed save JSON refused")


# --- Scene playthrough -----------------------------------------------------------

func _spoiler_check(w: StoryWorkshop, step: String) -> void:
	var seen := w.visible_text()
	var d := w.director
	var leaks: PackedStringArray = []
	var allowed_cue := d.presentable()
	for o in book.occurrences:
		var r_state := d.state.state_of(o.id)
		var ever_presented := d.state.records.has(o.id) and d.state.records[o.id].count > 0
		if not ever_presented and seen.contains(o.heading):
			leaks.append("heading of " + o.id)
		if not ever_presented and o.body != "" and seen.contains(o.body):
			leaks.append("body of " + o.id)
		if o != allowed_cue and (allowed_cue == null or o.cue != allowed_cue.cue) and r_state != StoryState.PRESENTED and not ever_presented and seen.contains(o.cue):
			leaks.append("cue of " + o.id)
	for c in book.chapters:
		if not d.state.reached_chapters.has(c.id) and seen.contains(c.label):
			leaks.append("label of " + c.id)
	for id in book.known_cases:
		if not w.progress.explicitly_unlocked_cases.has(id) and seen.contains(book.known_cases[id]):
			leaks.append("inquiry " + id)
	for word: String in ["required", "exit", "condition", "occurrence_", "chapter_", "flag", "queued", "pending"]:
		if seen.contains(word):
			leaks.append("rule word '%s'" % word)
	t._check(leaks.is_empty(), "%s: nothing undisclosed is visible %s" % [step, leaks])


func _press(w: StoryWorkshop, text: String) -> bool:
	var b := _find_button(w, text)
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	return true


func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text and (node as Button).is_visible_in_tree():
		return node
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null


func _press_in_row(w: StoryWorkshop, row_text: String, button: String) -> bool:
	for row in _rows(w):
		var label := row.get_child(0) as Label
		if label != null and label.text.begins_with(row_text):
			for child in row.get_children():
				if child is Button and (child as Button).text == button and not (child as Button).disabled:
					(child as Button).pressed.emit()
					return true
	return false


func _rows(node: Node) -> Array[HBoxContainer]:
	var out: Array[HBoxContainer] = []
	if node is HBoxContainer:
		out.append(node)
	for child in node.get_children():
		out.append_array(_rows(child))
	return out


func _attend_and_ack(w: StoryWorkshop, action: String, step: String) -> void:
	t._check(_press(w, action), "%s: '%s' offered" % [step, action])
	_spoiler_check(w, step + " (shown)")
	t._check(_press(w, "Set it aside"), "%s: set aside" % step)


func _test_scene_playthrough() -> void:
	var w: StoryWorkshop = (load(SCENE) as PackedScene).instantiate()
	w.save_path = SAVE
	t.root.add_child(w)
	await t.process_frame
	t._check(w.visible_text().contains("Day 1 · Daytime · Chapter one (demonstration)"), "scene opens in chapter one, day 1")
	_spoiler_check(w, "day 1 start")
	for label in ["Demonstration inquiry A", "Demonstration inquiry B", "Demonstration inquiry C"]:
		t._check(_press_in_row(w, label, "Take on"), "take on %s" % label)
	_spoiler_check(w, "inquiries taken on")
	# Reading holds the correspondent's letter back.
	t._check(_press(w, "Reading: off (press to open a book)"), "harness: start reading")
	t._check(_find_button(w, "Open the letter") == null and w.visible_text().contains("All is quiet"), "no letter is offered while reading")
	t._check(_press(w, "Reading: on (press to look up)"), "harness: look up")
	_attend_and_ack(w, "Open the letter", "day 1 correspondent")
	t._check(_press_in_row(w, "Demonstration inquiry B", "Add a note"), "research note on B")
	t._check(not _press_in_row(w, "Demonstration inquiry A", "Resolve"), "A cannot be resolved without a note")
	t._check(_press_in_row(w, "Demonstration inquiry A", "Add a note") and _press_in_row(w, "Demonstration inquiry A", "Resolve"), "A resolved")
	t._check(w.visible_text().contains("Chapter one"), "still chapter one after A (chapter two needs day 3)")
	_spoiler_check(w, "A resolved")
	t._check(_press(w, "Evening falls") and _press(w, "Next morning"), "harness: on to day 2")
	_attend_and_ack(w, "Answer the door", "day 2 knock")
	t._check(_press(w, "Save"), "saved on day 2")
	t._check(_press(w, "Evening falls") and _press(w, "Next morning"), "harness: on to day 3")
	t._check(w.visible_text().contains("Day 3 · Daytime · Chapter two (demonstration)"), "chapter two has begun")
	t._check(w.visible_text().contains("Demonstration inquiry B (long-running) · open · 1 note"), "B and its note survived the chapter change")
	t._check(w.visible_text().contains("Demonstration inquiry D (not yet taken on)"), "chapter two's inquiry D is offered")
	_spoiler_check(w, "chapter two")
	_attend_and_ack(w, "Open the letter", "chapter two letter")
	_attend_and_ack(w, "Answer the telephone", "chapter two call")
	_attend_and_ack(w, "Open the letter", "correspondent again")
	t._check(w.visible_text().contains("All is quiet"), "nothing more by day")
	t._check(_press(w, "Evening falls"), "harness: night")
	t._check(_press(w, "Listen"), "night: an unfamiliar sound, offered as a caption")
	t._check(w.visible_text().contains("[sound]") or w.visible_text().contains("A sound in the night"), "the sound has a visual cue")
	t._check(_press(w, "Look into it"), "the player looks into the optional sound")
	t._check(w.progress.story_flags.get("demo_night_sound_heard") == true, "the optional sound's effect applied once")
	t._check(_press(w, "Next morning") and _press(w, "Evening falls") and _press(w, "Next morning"), "harness: on to day 5")
	t._check(w.visible_text().contains("Chapter three (demonstration)"), "chapter three has begun")
	_spoiler_check(w, "chapter three")
	_attend_and_ack(w, "Open the letter", "delayed parcel")
	_attend_and_ack(w, "Open the letter", "third letter")
	t._check(w.visible_text().contains("Demonstration inquiry B (long-running) · open"), "B is still open in chapter three")
	var journal := w.visible_text()
	t._check(journal.contains("Day 1: Began Chapter one") and journal.contains("Day 5: A parcel, as promised"), "the journal lists what happened")
	# Restore the day-2 save: back in chapter one, no repeats on resume.
	t._check(_press(w, "Restore"), "restore the day 2 save")
	t._check(w.visible_text().contains("Day 2 · Daytime · Chapter one"), "restored to day 2, chapter one")
	t._check(w.visible_text().contains("All is quiet"), "the knock is not offered again after restore")
	_spoiler_check(w, "restored")
	t._check(_press(w, "Run authoring checks") and w.visible_text().contains("ERROR impossible"), "authoring checks show the broken fixture's failures")
	w.queue_free()
	await t.process_frame
