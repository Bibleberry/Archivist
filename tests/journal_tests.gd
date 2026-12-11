class_name JournalTests
extends RefCounted
## Build 024 (the intern's journal): personal notes beside, never inside, the research.
## State: text cleaning (Unicode kept, control characters dropped, limits), the draft
## (typing changes nothing kept until Keep; Discard is the only loss), blank new notes
## not kept, set aside / restore / delete-for-good only from set aside, ordering, the
## index, filters and search, and a saved journal read back exactly, a damaged one
## repaired without losing words, a newer one refused. References: only what was
## actually read, looked at or met can be attached (unseen and unavailable refused),
## every kind, narrowed passages, pending kinds, stale references after a content
## change kept and explained. Isolation: no journal action changes progress, findings
## or the workspace. Demonstration host, with real clicks and keys: notes about an
## inquiry and about nothing, several references, opening one and returning to the same
## note and place, editing and deleting with confirmation, a relaunch while editing,
## days passing, long text, a narrow landscape window. It cannot prove how typing feels
## with a phone's keyboard or an input method: that needs a device.

const ROAD := &"case_demo_road_from_egypt"

var t
var content: LibraryLoader.Result


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	content = LibraryLoader.load_file(JournalDemo.LIBRARY)
	JournalDemo.immediate_saves = true
	_test_text_cleaning()
	_test_draft_contract()
	_test_set_aside_and_purge()
	_test_listing()
	_test_persistence()
	_test_damaged_saves()
	_test_reference_gates()
	_test_stale_and_pending_references()
	_test_no_effects_on_research()
	await _test_demo_notes_and_references()
	await _test_demo_relaunch_while_editing()
	await _test_demo_delete_protection()
	await _test_demo_days_and_reload()
	await _test_demo_long_text_and_narrow()
	await _test_demo_stale_reference_in_panel()
	JournalDemo.immediate_saves = false


# --- State ---------------------------------------------------------------------------

func _test_text_cleaning() -> void:
	var unicode := "Ἐν ἀρχῇ — 日本語, עברית, emoji 🙂\nsecond line\tand a tab"
	t._check(JournalState.clean_text(unicode, 1000) == unicode, "Unicode, newlines and tabs are kept as typed")
	t._check(JournalState.clean_text("a\r\nb\rc", 100) == "a\nb\nc", "CR and CRLF become newlines")
	t._check(JournalState.clean_text("a" + String.chr(1) + "b" + String.chr(7) + "c" + String.chr(0x85) + "d" + String.chr(127), 100) == "abcd",
		"control characters are removed")
	t._check(JournalState.clean_text("[b]bold[/b] <i>", 100) == "[b]bold[/b] <i>", "markup-like text is kept as plain text")
	t._check(JournalState.clean_line("  two\nlines\there  ", 100) == "two lines here", "a heading is one trimmed line")
	t._check(JournalState.clean_text("x".repeat(30), 10).length() == 10, "text is capped at its limit")


func _new_note(journal: JournalState, body: String, day := 1, heading := "", case_id: StringName = &"") -> StringName:
	var id := journal.new_entry(day, case_id, "label")
	journal.set_draft_heading(heading)
	journal.set_draft_body(body)
	journal.keep_draft(day)
	return id


func _test_draft_contract() -> void:
	var journal := JournalState.new()
	var id := journal.new_entry(1)
	t._check(id == &"note_1" and journal.is_editing(id) and journal.draft_is_new, "a new note opens as a draft")
	t._check(journal.new_entry(1) == &"", "a second draft cannot open while one is being written")
	journal.keep_draft(1)
	t._check(journal.entries.is_empty() and not journal.is_editing(), "a blank new note is not kept")
	id = _new_note(journal, "first words", 2, "A heading")
	var kept := journal.entry(id)
	t._check(kept.body == "first words" and kept.heading == "A heading" and kept.created_day == 2 and kept.revisions == 1,
		"keeping writes the draft into the note")
	t._check(journal.begin_edit(id), "a kept note can be edited")
	journal.set_draft_body("changed words")
	t._check(kept.body == "first words" and journal.draft_changed(), "typing changes only the draft")
	journal.discard_draft()
	t._check(kept.body == "first words" and not journal.is_editing(), "discarding leaves the note as it was")
	journal.begin_edit(id)
	journal.set_draft_body("changed words")
	journal.keep_draft(4)
	t._check(kept.body == "changed words" and kept.edited_day == 4 and kept.created_day == 2 and kept.revisions == 2,
		"keeping an edit dates it and keeps the creation day")
	journal.begin_edit(id)
	journal.keep_draft(5)
	t._check(kept.edited_day == 4 and kept.revisions == 2, "keeping without a change changes nothing")
	var other := journal.new_entry(5)
	journal.set_draft_body("unwanted")
	journal.discard_draft()
	t._check(journal.entry(other) == null, "discarding a new note removes it")
	t._check(_new_note(journal, "x") == &"note_4", "note numbers are never reused")


func _test_set_aside_and_purge() -> void:
	var journal := JournalState.new()
	var id := _new_note(journal, "to set aside")
	t._check(not journal.purge(id), "a kept note cannot be deleted for good directly")
	journal.begin_edit(id)
	t._check(not journal.set_aside(id, 1), "a note being edited cannot be set aside")
	journal.keep_draft(1)
	t._check(journal.set_aside(id, 3) and journal.entry(id).set_aside and journal.entry(id).set_aside_day == 3, "setting aside keeps the note")
	t._check(journal.listed().is_empty() and journal.kept_count() == 0, "a set-aside note leaves the list")
	t._check(not journal.begin_edit(id), "a set-aside note cannot be edited")
	journal.set_showing_set_aside(true)
	t._check(journal.listed().size() == 1, "it is listed under Set aside")
	t._check(journal.restore(id) and not journal.entry(id).set_aside and journal.entry(id).body == "to set aside", "restoring brings it back whole")
	journal.set_aside(id, 3)
	t._check(journal.purge(id) and journal.entry(id) == null, "a set-aside note can be deleted for good")


func _test_listing() -> void:
	var journal := JournalState.new()
	_new_note(journal, "zebra crossing", 1, "")
	_new_note(journal, "about the road", 2, "Milestones", ROAD)
	_new_note(journal, "an apple", 3, "")
	var titles := func() -> Array:
		return journal.listed().map(func(e: JournalState.Entry) -> String: return e.title())
	t._check(titles.call() == ["zebra crossing", "Milestones", "an apple"], "chronological order is the order of writing")
	journal.set_order(JournalState.ORDER_INDEX)
	t._check(titles.call() == ["an apple", "Milestones", "zebra crossing"], "the index orders by heading or first line")
	journal.set_order(JournalState.ORDER_CHRONOLOGICAL)
	journal.set_filter(JournalState.FILTER_UNFILED)
	t._check(titles.call() == ["zebra crossing", "an apple"], "the unfiled filter shows notes unrelated to any inquiry")
	journal.set_filter(ROAD)
	t._check(titles.call() == ["Milestones"], "an inquiry filter shows only notes filed under it")
	journal.set_filter(JournalState.FILTER_ALL)
	t._check(journal.listed("ROAD").size() == 1 and journal.listed("milestones").size() == 1, "search looks at heading and body, any case")
	t._check(journal.filed_cases().has(ROAD), "filed inquiries are known to the journal")


func _test_persistence() -> void:
	var journal := JournalState.new()
	var id := _new_note(journal, "Ἐν ἀρχῇ\nline two", 2, "Heading ✓", ROAD)
	journal.begin_edit(id)
	journal.add_draft_reference(JournalState.Reference.new(JournalState.KIND_PAGE, &"page_x", "A page", 2))
	journal.keep_draft(2)
	_new_note(journal, "aside")
	journal.set_aside(&"note_2", 3)
	journal.begin_edit(id)
	journal.set_draft_body("half-written sentence")
	journal.set_view(id, 120.0, 7)
	journal.set_order(JournalState.ORDER_INDEX)
	var text := JSON.stringify(journal.to_dict())
	var back := JournalState.from_dict(JSON.parse_string(text))
	t._check(back.state != null and back.notices.is_empty(), "a saved journal reads back cleanly")
	if back.state == null:
		return
	var restored := back.state
	t._check(JSON.stringify(restored.to_dict()) == text, "it reads back exactly as written")
	t._check(restored.is_editing(id) and restored.draft.body == "half-written sentence" and restored.entry(id).body == "Ἐν ἀρχῇ\nline two",
		"an unfinished edit is restored as the draft, the kept text unchanged")
	t._check(restored.view_entry == id and is_equal_approx(restored.view_scroll, 120.0) and restored.view_caret == 7 \
		and restored.order == JournalState.ORDER_INDEX, "the place in the journal is restored")
	t._check(restored.entry(&"note_2").set_aside and restored.next_serial == 3, "set-aside notes and numbering are restored")
	t._check(JournalState.from_dict(null).state.entries.is_empty(), "no saved journal is an empty journal")


func _test_damaged_saves() -> void:
	t._check(JournalState.from_dict("nonsense").state == null, "something that is not a journal is refused")
	var newer := JournalState.from_dict({"journal_version": 99, "entries": []})
	t._check(newer.state == null and newer.newer, "a journal from a later build is refused, not overwritten")
	var damaged := JournalState.from_dict({"journal_version": 1, "next_serial": 1, "entries": [
		{"id": "note_1", "serial": 1, "body": "kept words", "references": [42, {"kind": "future_kind", "target": "x", "label": "Something new"}]},
		"garbage",
		{"id": "note_1", "serial": 1, "body": "same id twice"},
		{"id": "note_9", "serial": 9, "body": "y".repeat(JournalState.MAX_BODY + 50)},
	], "draft": {"id": "note_77", "serial": 77, "body": "orphaned draft words"}, "view": {"entry": "note_404", "order": "bogus"}})
	var state := damaged.state
	t._check(state != null and not damaged.notices.is_empty(), "a damaged journal is repaired and the repairs reported")
	if state == null:
		return
	t._check(state.entry(&"note_1").body == "kept words" and state.entry(&"note_1").references.size() == 1,
		"an unreadable reference is dropped, the note's words kept")
	t._check(state.entry(&"note_1").references[0].kind == &"future_kind", "a reference of an unknown kind is kept, not dropped")
	var bodies := state.entries.map(func(e: JournalState.Entry) -> String: return e.body)
	t._check(bodies.has("same id twice"), "a duplicated note number is renumbered, not lost")
	t._check(state.entry(&"note_9").body.length() == JournalState.MAX_BODY, "an over-long note is shortened to the limit")
	t._check(bodies.has("orphaned draft words") and state.is_editing(), "a draft without its note is kept as a new note")
	t._check(state.view_entry == &"" and state.order == JournalState.ORDER_CHRONOLOGICAL, "a bad saved place falls back safely")
	var ids := {}
	for entry in state.entries:
		ids[entry.id] = true
	t._check(ids.size() == state.entries.size(), "every note has its own number after repair")


# --- References ----------------------------------------------------------------------

func _session_with_inquiry() -> GameSession:
	var session := GameSession.new(content)
	var first := session.next_arrival()
	if first != &"" and session.announce_arrival(first) and session.seat_visitor(first):
		session.receive_case(first)
	return session


func _test_reference_gates() -> void:
	var session := _session_with_inquiry()
	var refs := JournalReferences.for_session(session)
	var journal := JournalState.new()
	journal.new_entry(1)
	t._check(refs.kinds_offered().size() == 6, "every kind is offered over a GameSession")
	t._check(refs.candidates(JournalState.KIND_PAGE).is_empty(), "no page is offered before one is read")
	var book := content.book(&"book_demo_handling_old_books")
	var page_id := book.pages[1].id
	t._check(not refs.attach(journal, JournalState.KIND_PAGE, page_id, 1).is_empty(), "an unseen page is refused")
	t._check(not refs.attach(journal, JournalState.KIND_PAGE, &"page_never_written", 1).is_empty(), "a page not in the library is refused")
	session.record_page_viewed(book.id, page_id)
	t._check(refs.candidates(JournalState.KIND_PAGE).size() == 1, "a page read is offered")
	t._check(refs.attach(journal, JournalState.KIND_PAGE, page_id, 1) == "", "a page read can be attached")
	t._check(not refs.attach(journal, JournalState.KIND_PAGE, page_id, 1).is_empty(), "the same reference is not attached twice")
	# A page of a book that is not available is refused even if marked seen.
	var locked: BookData = null
	for candidate in content.books:
		if not session.is_available(candidate.id) and not candidate.pages.is_empty():
			locked = candidate
			break
	if locked:
		session.progress.encountered_evidence[locked.pages[0].id] = true
		t._check(not refs.attach(journal, JournalState.KIND_PAGE, locked.pages[0].id, 1).is_empty(),
			"a page of a book not at hand is refused")
		session.progress.encountered_evidence.erase(locked.pages[0].id)
	# Scripture: only chapters opened, and passages within them.
	t._check(not refs.attach(journal, JournalState.KIND_PASSAGE, &"asv_matthew_2_1-6", 1).is_empty(), "a passage of an unread chapter is refused")
	session.record_scripture_viewed(content.scripture_volume_id, &"asv_matthew_2_1")
	t._check(refs.candidates(JournalState.KIND_PASSAGE).size() == 1, "an opened chapter is offered")
	var narrowed := refs.narrow_passage(refs.candidates(JournalState.KIND_PASSAGE)[0].target, 1, 6)
	t._check(narrowed == &"asv_matthew_2_1-6" and refs.attach(journal, JournalState.KIND_PASSAGE, narrowed, 1) == "",
		"a passage within an opened chapter can be attached")
	t._check(refs.resolve(journal.draft.references[1]).label == "Matthew 2:1–6 (ASV)", "the passage is labelled as a reference")
	t._check(refs.narrow_passage(&"asv_matthew_2_1-23", 1, 23) == &"asv_matthew_2_1-23", "the whole chapter stays the chapter")
	# Faces, places, people, conversations.
	var artifact: ArtifactData = null
	for candidate in content.artifacts:
		if session.is_available(candidate.id):
			artifact = candidate
			break
	if artifact:
		var face := artifact.views[0].id
		t._check(not refs.attach(journal, JournalState.KIND_FACE, face, 1).is_empty(), "a face not looked at is refused")
		session.record_face_viewed(artifact.id, face)
		t._check(refs.attach(journal, JournalState.KIND_FACE, face, 1) == "", "a face looked at can be attached")
	var map: MapData = null
	for candidate in content.maps:
		if session.is_available(candidate.id):
			map = candidate
			break
	if map:
		var place := StringName("%s/%s" % [map.id, map.pins[0].id])
		t._check(not refs.attach(journal, JournalState.KIND_PLACE, place, 1).is_empty(), "a place not inspected is refused")
		session.inspect_pin(map.id, map.pins[0].id)
		t._check(refs.attach(journal, JournalState.KIND_PLACE, place, 1) == "", "an inspected place can be attached")
	var received := session.progress.received_cases[0]
	var visitor := content.inquiry(received).visitor_id
	t._check(refs.attach(journal, JournalState.KIND_PERSON, visitor, 1) == "", "a visitor met can be attached")
	t._check(refs.attach(journal, JournalState.KIND_CONVERSATION, received, 1) == "", "the consultation of a received inquiry can be attached")
	var unmet: CaseData = null
	for candidate in content.cases:
		if not session.progress.received_cases.has(candidate.id) and not session.progress.known_contacts.has(candidate.visitor_id):
			unmet = candidate
			break
	if unmet:
		t._check(not refs.attach(journal, JournalState.KIND_PERSON, unmet.visitor_id, 1).is_empty(), "someone not met is refused")
		t._check(not refs.attach(journal, JournalState.KIND_CONVERSATION, unmet.id, 1).is_empty(), "a consultation that never happened is refused")
	t._check(journal.draft.references.size() == 6, "several references can be attached to one note")
	journal.keep_draft(1)
	t._check(journal.entries[0].references.size() == 6, "they are kept with the note")


func _test_stale_and_pending_references() -> void:
	var session := _session_with_inquiry()
	var refs := JournalReferences.for_session(session)
	var stale := JournalState.Reference.new(JournalState.KIND_PAGE, &"page_removed_in_an_update", "An old pamphlet, p. 2", 1)
	var resolution := refs.resolve(stale)
	t._check(resolution.status == JournalReferences.MISSING and resolution.label == "An old pamphlet, p. 2" and not resolution.reason.is_empty(),
		"a reference whose source is gone keeps its label and says why")
	var bad_place := refs.resolve(JournalState.Reference.new(JournalState.KIND_PLACE, &"no_slash_here", "Somewhere"))
	t._check(bad_place.status == JournalReferences.MISSING, "a malformed place reference is missing, not a crash")
	var unknown := refs.resolve(JournalState.Reference.new(&"future_kind", &"x", "Something new"))
	t._check(unknown.status == JournalReferences.UNSUPPORTED and unknown.label == "Something new", "an unknown kind is shown, not opened")
	var pending := JournalReferences.new()
	pending.register(JournalReferences.PendingProvider.new(JournalState.KIND_CONVERSATION, "Conversations",
		"Conversation history arrives with the story-occurrence build."))
	t._check(pending.kinds_offered().is_empty(), "a pending kind is not offered for attaching")
	var journal := JournalState.new()
	journal.new_entry(1)
	t._check(not pending.attach(journal, JournalState.KIND_CONVERSATION, &"case_x", 1).is_empty(), "nothing can be attached through a pending kind")
	var shown := pending.resolve(JournalState.Reference.new(JournalState.KIND_CONVERSATION, &"case_x", "A talk"))
	t._check(shown.status == JournalReferences.UNSUPPORTED and shown.reason.contains("story-occurrence"), "a pending kind explains itself")
	# A page read, then a content update removes its book: the note stays readable.
	var book := content.book(&"book_demo_handling_old_books")
	session.record_page_viewed(book.id, book.pages[0].id)
	var ref := JournalState.Reference.new(JournalState.KIND_PAGE, book.pages[0].id, refs.resolve(
		JournalState.Reference.new(JournalState.KIND_PAGE, book.pages[0].id)).label)
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JournalDemo.LIBRARY))
	raw["books"] = (raw["books"] as Array).filter(func(e: Dictionary) -> bool: return e["id"] != String(book.id))
	var updated := LibraryLoader.parse_dictionary(raw, "updated library")
	var later := JournalReferences.for_session(GameSession.new(updated))
	var after := later.resolve(ref)
	t._check(after.status == JournalReferences.MISSING and after.label == ref.label, "after the update the page reads as it was named, no longer in the library")


func _test_no_effects_on_research() -> void:
	var session := _session_with_inquiry()
	var book := content.book(&"book_demo_handling_old_books")
	session.record_page_viewed(book.id, book.pages[0].id)
	session.record_scripture_viewed(content.scripture_volume_id, &"asv_genesis_1_1")
	var before := JSON.stringify(SaveCodec.encode(session))
	var changes := [0]
	session.changed.connect(func() -> void: changes[0] += 1)
	var refs := JournalReferences.for_session(session)
	var journal := JournalState.new()
	var case_id := session.progress.received_cases[0]
	for i in 3:
		journal.new_entry(session.progress.day, case_id, "x")
		for kind in refs.kinds_offered():
			for candidate in refs.candidates(kind):
				refs.attach(journal, kind, candidate.target, 1)
		journal.set_draft_body("I suspect the answer is on page %d" % i)
		journal.keep_draft(1)
	journal.set_aside(&"note_1", 1)
	journal.purge(&"note_1")
	for entry in journal.entries:
		for reference in entry.references:
			refs.resolve(reference)
	t._check(JSON.stringify(SaveCodec.encode(session)) == before and changes[0] == 0,
		"writing, attaching, resolving and deleting notes change no progress, findings, desk or day")
	t._check(session.findings(case_id).evidence.is_empty() and not session.is_resolved(case_id), "notes are not findings and solve nothing")


# --- Demonstration host ----------------------------------------------------------------

func _new_demo(slot: String) -> JournalDemo:
	JournalDemo.save_path_override = slot
	var demo: JournalDemo = (load("res://scenes/journal/journal_demo.tscn") as PackedScene).instantiate()
	t.root.add_child(demo)
	await t._frames(5)
	return demo


func _free_demo(demo: JournalDemo) -> void:
	demo.queue_free()
	JournalDemo.save_path_override = ""
	t.root.size = t.BASE_SIZE
	await t._frames(2)


## Types as a keyboard does (each character a key event to the focused field); very
## long text is inserted at once, as a paste would.
func _type(field: Control, text: String) -> void:
	field.grab_focus()
	await t._frames(1)
	if text.length() > 200 and field is TextEdit:
		(field as TextEdit).insert_text_at_caret(text)
	else:
		for i in text.length():
			var event := InputEventKey.new()
			event.pressed = true
			event.unicode = text.unicode_at(i)
			if text[i] == "\n":
				event.keycode = KEY_ENTER
				event.unicode = 0
			t.root.push_input(event)
			var release := event.duplicate() as InputEventKey
			release.pressed = false
			t.root.push_input(release)
	await t._frames(2)


func _source(demo: JournalDemo, kind: StringName, nth := 0) -> int:
	var seen := 0
	for i in demo._sources.size():
		if demo._sources[i]["kind"] == kind:
			if seen == nth:
				return i
			seen += 1
	return -1


func _read(demo: JournalDemo, index: int) -> void:
	demo.source_list.select(index)
	demo.source_list.item_selected.emit(index)
	await t._frames(1)


func _saved(slot: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(slot))
	return data if data is Dictionary else {}


func _test_demo_notes_and_references() -> void:
	var slot: String = t.save_slot("journal_notes")
	var demo := await _new_demo(slot)
	var panel := demo.panel
	t._check(demo.session.open_case_ids().size() == 1, "the demonstration begins with one inquiry received")
	var progress_before := JSON.stringify(SaveCodec.encode(demo.session)["progress"])
	t._check(demo.note_this_button.disabled, "nothing to note before something is read")
	await t.click_visible(demo.open_journal_button)
	await t._frames(3)
	t._check(panel.visible and panel.empty_label.visible, "the journal opens, empty, with a word on what it is for")
	# A note unrelated to any inquiry.
	await t.click_visible(panel.new_button)
	await t._frames(2)
	t._check(panel.editor.visible and demo.journal.is_editing(), "New note opens the editor")
	await _type(panel.heading_field, "Weather")
	await _type(panel.body_field, "Rain all morning; the shelf by the window smells of damp.\nWorth remembering.")
	await t.click_visible(panel.keep_button)
	await t._frames(2)
	var first := demo.journal.entry(&"note_1")
	t._check(first != null and first.heading == "Weather" and first.case_id == &"" and first.body.ends_with("Worth remembering."),
		"a note unrelated to any inquiry is kept")
	t._check(panel.reader.visible and panel.heading_label.text == "Weather", "it is shown as written")
	t._check(_saved(slot).get("journal", {}).get("entries", []).size() == 1, "it is saved at once")
	await t.click_visible(panel.close_button)
	await t._frames(2)
	t._check(not panel.visible, "Close journal returns to the desk")
	# Read a page, then "Note this": a note about the current inquiry citing it.
	var page_index := _source(demo, JournalState.KIND_PAGE, 1)
	await _read(demo, page_index)
	t._check(not demo.note_this_button.disabled, "Note this is offered while reading")
	await t.click_visible(demo.note_this_button)
	await t._frames(3)
	var draft := demo.journal.draft
	t._check(draft != null and draft.references.size() == 1 and draft.references[0].kind == JournalState.KIND_PAGE,
		"Note this starts a note citing what was being read")
	t._check(draft.case_id == demo.session.selected_case_id() and draft.case_id != &"", "it is filed under the inquiry being worked on")
	await _type(panel.body_field, "The binding on this one is newer than the pages.")
	# Read more things in the meantime? Not from here: attach from the picker instead.
	await t.click_visible(panel.attach_button)
	await t._frames(2)
	t._check(panel.picker.visible, "Attach a reference opens the picker")
	var listed_pages := panel.picker_list.item_count
	t._check(listed_pages == 1, "the picker offers only the page actually read (%d listed)" % listed_pages)
	# Choose people, then the consultation: several at once.
	for i in panel.picker_kind.item_count:
		if panel.picker_kind.get_item_metadata(i) == JournalState.KIND_PERSON:
			panel.picker_kind.select(i)
			panel.picker_kind.item_selected.emit(i)
	await t._frames(2)
	t._check(panel.picker_list.item_count == 1, "only the visitor met is offered among people")
	panel.picker_list.select(0, false)
	panel.picker_list.multi_selected.emit(0, true)
	await t.click_visible(panel.picker_attach)
	await t._frames(2)
	t._check(demo.journal.draft.references.size() == 2 and not panel.picker.visible, "a second reference is attached")
	t._check(panel.edit_reference_box.get_child_count() == 3, "both references are listed in the editor")
	# Unseen things are refused even if asked for directly.
	t._check(not demo.references.attach(demo.journal, JournalState.KIND_FACE, &"view_never_seen", 1).is_empty(),
		"an unseen reference is refused")
	await t.click_visible(panel.keep_button)
	await t._frames(2)
	var second := demo.journal.entry(&"note_2")
	t._check(second != null and second.references.size() == 2 and second.body.begins_with("The binding"), "the cited note is kept")
	# Open one of its references and come back to the same note and place.
	var open_button: Button = panel.reference_box.get_child(1).get_child(1)
	t._check(not open_button.disabled, "an available reference can be opened")
	await t.click_visible(open_button)
	await t._frames(2)
	t._check(demo.reference_view.visible and not panel.visible, "opening a reference shows it")
	t._check(demo.reference_title.text == demo.references.resolve(second.references[0]).label, "the right source is shown")
	t._check(JSON.stringify(SaveCodec.encode(demo.session)["progress"]) != progress_before, "(reading at the desk was an encounter)")
	var progress_mid := JSON.stringify(SaveCodec.encode(demo.session))
	t._key(KEY_ESCAPE)
	await t._frames(4)
	t._check(panel.visible and not demo.reference_view.visible and demo.journal.view_entry == &"note_2" and panel.reader.visible,
		"back returns to the same note")
	t._check(JSON.stringify(SaveCodec.encode(demo.session)) == progress_mid, "opening a reference recorded and moved nothing")
	# The list: two notes, the filter by inquiry finds the second only.
	t._check(panel.list.item_count == 2, "both notes are listed")
	for i in panel.filter_button.item_count:
		if panel.filter_button.get_item_metadata(i) == second.case_id:
			panel.filter_button.select(i)
			panel.filter_button.item_selected.emit(i)
	await t._frames(2)
	t._check(panel.list.item_count == 1, "filtering by the inquiry shows only the note filed under it")
	demo.journal.set_filter(JournalState.FILTER_ALL)
	await t.click_visible(panel.order_button)
	await t._frames(2)
	t._check(demo.journal.order == JournalState.ORDER_INDEX and panel.list.get_item_text(0).begins_with("The binding"),
		"the index orders notes by heading or first line")
	t._check(demo.session.findings(second.case_id).evidence.is_empty(), "no note added anything to the inquiry's findings")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(not panel.visible, "Escape closes the journal")
	t._check(demo.source_list.is_selected(page_index), "the desk is as it was left")
	await _free_demo(demo)


func _test_demo_relaunch_while_editing() -> void:
	var slot: String = t.save_slot("journal_relaunch")
	var demo := await _new_demo(slot)
	var panel := demo.panel
	await demo.open_journal()
	panel.new_note()
	await t._frames(2)
	await _type(panel.heading_field, "Unfinished")
	await _type(panel.body_field, "Line one\nLine two, and then I was interrupted mid-sente")
	await t._frames(2)
	# The window closes without Keep: what was typed is in the save.
	demo._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await _free_demo(demo)
	demo = await _new_demo(slot)
	panel = demo.panel
	await t._frames(4)
	t._check(panel.visible and panel.editor.visible and demo.journal.is_editing(&"note_1"), "a relaunch reopens the journal in the editor")
	t._check(panel.body_field.text == "Line one\nLine two, and then I was interrupted mid-sente" and panel.heading_field.text == "Unfinished",
		"the words typed before the relaunch are all there")
	t._check(panel.body_field.get_caret_line() == 1 and panel.body_field.get_caret_column() == panel.body_field.get_line(1).length(),
		"the caret is where writing stopped")
	await _type(panel.body_field, "nce.")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(not demo.journal.is_editing() and demo.journal.entry(&"note_1").body.ends_with("mid-sentence."),
		"Escape leaves the editor keeping what was typed")
	# Reload (a relaunch without closing) after keeping: the note is there, not a draft.
	await demo.reload()
	await t._frames(3)
	t._check(demo.journal.entry(&"note_1").body.ends_with("mid-sentence.") and not demo.journal.is_editing(), "the kept note survives a reload")
	await _free_demo(demo)


func _test_demo_delete_protection() -> void:
	var slot: String = t.save_slot("journal_delete")
	var demo := await _new_demo(slot)
	var panel := demo.panel
	await demo.open_journal()
	panel.new_note()
	await t._frames(2)
	await _type(panel.body_field, "Something I may regret deleting.")
	panel.keep_changes()
	await t._frames(2)
	# Discard asks first, and "Keep it" keeps it.
	await t.click_visible(panel.edit_button)
	await t._frames(2)
	await _type(panel.body_field, " More.")
	await t.click_visible(panel.discard_button)
	await t._frames(2)
	t._check(panel.question.visible and demo.journal.is_editing(), "Discard changes asks first")
	await t.click_visible(panel.question_no)
	await t._frames(1)
	t._check(demo.journal.is_editing() and demo.journal.draft.body.ends_with("More."), "declining keeps the typed text")
	await t.click_visible(panel.discard_button)
	await t._frames(1)
	await t.click_visible(panel.question_yes)
	await t._frames(2)
	t._check(demo.journal.entry(&"note_1").body == "Something I may regret deleting.", "confirming discards only the unkept change")
	# Set aside, then restore; then delete for good with confirmation.
	await t.click_visible(panel.set_aside_entry_button)
	await t._frames(2)
	t._check(demo.journal.entry(&"note_1").set_aside and panel.list.item_count == 0, "Set aside takes the note out of the list")
	await t.click_visible(panel.set_aside_button)
	await t._frames(2)
	t._check(panel.list.item_count == 1, "it is under Set aside")
	panel.list.select(0)
	panel.list.item_selected.emit(0)
	await t._frames(2)
	t._check(panel.restore_button.visible and panel.purge_button.visible and not panel.edit_button.visible,
		"a set-aside note offers Restore and Delete for good")
	await t.click_visible(panel.purge_button)
	await t._frames(1)
	t._check(panel.question.visible, "Delete for good asks first")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(not panel.question.visible and demo.journal.entry(&"note_1") != null, "Escape answers no")
	await t.click_visible(panel.restore_button)
	await t._frames(2)
	t._check(not demo.journal.entry(&"note_1").set_aside and not demo.journal.showing_set_aside, "Restore brings it back")
	demo.journal.set_aside(&"note_1", 1)
	demo.journal.set_showing_set_aside(true)
	demo.journal.view_entry = &"note_1"
	panel._refresh()
	await t.click_visible(panel.purge_button)
	await t._frames(1)
	await t.click_visible(panel.question_yes)
	await t._frames(2)
	t._check(demo.journal.entry(&"note_1") == null and _saved(slot)["journal"]["entries"].is_empty(), "confirmed, it is deleted and saved so")
	await _free_demo(demo)


func _test_demo_days_and_reload() -> void:
	var slot: String = t.save_slot("journal_days")
	var demo := await _new_demo(slot)
	await demo.open_journal()
	demo.panel.new_note()
	await t._frames(2)
	await _type(demo.panel.body_field, "Written on the first day.")
	demo.panel.close()
	await t._frames(2)
	t._check(demo.journal.entry(&"note_1").body == "Written on the first day.", "closing the journal keeps the note")
	await t.click_visible(demo.phase_button)
	await t._frames(1)
	t._check(demo.session.is_night(), "the evening comes")
	await t.click_visible(demo.phase_button)
	await t._frames(1)
	t._check(demo.session.progress.day == 2, "the next day begins")
	await demo.open_journal()
	demo.panel.new_note()
	await t._frames(2)
	await _type(demo.panel.body_field, "Written on the second day.")
	demo.panel.keep_changes()
	t._check(demo.journal.entry(&"note_2").created_day == 2 and demo.journal.entry(&"note_1").created_day == 1, "notes are dated by the day written")
	demo.panel.close()
	await demo.reload()
	await t._frames(3)
	t._check(demo.session.progress.day == 2 and demo.journal.kept_count() == 2 and demo.journal.entry(&"note_1").body == "Written on the first day.",
		"notes survive the days passing and a reload")
	t._check(FileAccess.file_exists(slot.get_basename() + ".backup.json"), "the demonstration keeps a known-good backup")
	await _free_demo(demo)


func _test_demo_long_text_and_narrow() -> void:
	var slot: String = t.save_slot("journal_long")
	t.root.size = Vector2i(800, 360)
	await t._frames(2)
	var demo := await _new_demo(slot)
	var panel := demo.panel
	await demo.open_journal()
	await t._frames(2)
	t._check(panel.list_column.visible and not panel.page.visible, "narrow: the list shows alone first")
	await t.click_visible(panel.new_button)
	await t._frames(3)
	t._check(panel.page.visible and not panel.list_column.visible and panel.back_to_list.visible, "narrow: the note shows alone, with ◂ Notes")
	var paragraph := "A long paragraph of observations, written to fill the page, with accents (é, ü), Greek (λόγος) and Hebrew (שָׁלוֹם). "
	await _type(panel.body_field, paragraph.repeat(200))
	await t._frames(2)
	t._check(demo.journal.draft.body.length() == JournalState.MAX_BODY, "a very long note is capped at the limit")
	t._check(panel.count_label.text.begins_with("%d /" % JournalState.MAX_BODY) and not panel.notice.is_empty(), "the limit is shown and explained")
	var screen := panel.get_viewport_rect()
	var canvas_scale: float = t.root.get_final_transform().get_scale().y
	for button: Button in [panel.keep_button, panel.attach_button, panel.discard_button, panel.back_to_list]:
		t._check(t._inside(button.get_global_rect(), screen) and button.size.y * canvas_scale >= 38.0,
			"narrow: %s is on screen and large enough to press (%s at scale %.2f in %s)" % [button.name, button.get_global_rect(), canvas_scale, screen])
	await t.click_visible(panel.keep_button)
	await t._frames(3)
	t._check(panel.reader.visible and panel.body_scroll.get_v_scroll_bar().max_value > panel.body_scroll.size.y,
		"the long note scrolls when read")
	panel.body_scroll.scroll_vertical = 600
	await t._frames(2)
	await t.click_visible(panel.back_to_list)
	await t._frames(2)
	t._check(panel.list_column.visible and not panel.page.visible, "◂ Notes returns to the list")
	panel.close()
	await t._frames(1)
	await demo.open_journal()
	await t._frames(3)
	t._check(panel.page.visible and absf(panel.body_scroll.scroll_vertical - 600.0) < 2.0,
		"reopening returns to the same note and place (%d)" % panel.body_scroll.scroll_vertical)
	# Touch: a tap on Edit opens the editor.
	var at: Vector2 = t._to_window(t._centre(panel.edit_button))
	t._touch(at, true)
	t._touch(at, false)
	await t._frames(3)
	t._check(demo.journal.is_editing(), "a tap works as a press")
	panel.keep_changes()
	await _free_demo(demo)


func _test_demo_stale_reference_in_panel() -> void:
	var slot: String = t.save_slot("journal_stale")
	# A save written by an earlier content version: a note citing a page that is gone
	# and one of a kind this build does not know.
	var demo := await _new_demo(slot)
	demo.journal.new_entry(1)
	demo.journal.set_draft_body("Notes on a pamphlet that was later withdrawn.")
	demo.journal.draft.references.append(JournalState.Reference.new(JournalState.KIND_PAGE, &"page_withdrawn_pamphlet_2", "Withdrawn pamphlet, p. 2", 1))
	demo.journal.draft.references.append(JournalState.Reference.new(&"future_kind", &"thing_1", "A thing from a later build", 1))
	demo.journal.keep_draft(1)
	demo.save_now()
	await _free_demo(demo)
	demo = await _new_demo(slot)
	await demo.open_journal()
	demo.journal.set_view(&"note_1")
	demo.panel._refresh()
	await t._frames(2)
	var rows := demo.panel.reference_box.get_children()
	t._check(rows.size() == 3, "both stale references are listed")
	if rows.size() == 3:
		var text: String = (rows[1].get_child(0) as Label).text
		t._check(text.contains("Withdrawn pamphlet, p. 2") and text.contains("No longer in the library"), "a missing source is named and explained")
		t._check((rows[1].get_child(1) as Button).disabled and (rows[2].get_child(1) as Button).disabled, "neither can be opened")
	t._check(demo.journal.entry(&"note_1").body.begins_with("Notes on a pamphlet"), "the words are kept")
	demo.panel.open_reference(demo.journal.entry(&"note_1").references[0])
	await t._frames(1)
	t._check(not demo.reference_view.visible, "asking to open it anyway opens nothing")
	await _free_demo(demo)
