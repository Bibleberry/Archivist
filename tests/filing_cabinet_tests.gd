class_name FilingCabinetTests
extends RefCounted
## Build 028, the filing cabinet (issue #72): the read-only archive contract
## (CaseArchive) over the accepted structures, the snapshot records, and the
## demonstration scene driven by synthesized mouse, touch and keyboard input at the
## base size and in phone landscape. Run from tests/run_tests.gd.

const LIBRARY := "res://content/filing_cabinet_sample/library.json"
const SAVE := "res://content/filing_cabinet_sample/sample_save.json"
const RECORDS := "res://content/filing_cabinet_sample/sample_archive_records.json"
const FERRY := &"case_sample_ferry_tally"
const TETRARCH := &"case_sample_northeast_tetrarch"
const PHOTO := &"case_sample_unnamed_photograph"
const NAMES := &"case_sample_moving_names"
const BINDER := &"case_sample_binders_rule"
const CLOCK := &"case_sample_post_office_clock"
const WITHDRAWN := &"page_sample_withdrawn_receipt"
const PHONE_LANDSCAPE := Vector2i(800, 360)

var t
var _library: LibraryLoader.Result


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(LIBRARY)
	t._check(_library.is_ok(), "the filing cabinet sample library loads: %s" % "; ".join(_library.errors))
	if not _library.is_ok():
		return
	_test_contract()
	_test_records_file()
	_test_unavailable_and_legacy()
	_test_real_library_legacy_save()
	for size: Vector2i in [t.BASE_SIZE, PHONE_LANDSCAPE]:
		await _test_demo(size)
	await _test_demo_keyboard_and_touch()
	t.root.size = t.BASE_SIZE
	await t._frames(2)


func _sample_session() -> GameSession:
	var decoded := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(SAVE)), _library)
	t._check(decoded.is_ok(), "the sample save is a valid current save: %s" % "; ".join(decoded.errors))
	return GameSession.new(_library, decoded.progress, decoded.workspace) if decoded.is_ok() else null


func _ids(dossiers: Array[CaseArchive.Dossier]) -> Array[StringName]:
	var ids: Array[StringName] = []
	for dossier in dossiers:
		ids.append(dossier.case_id)
	return ids


func _evidence(dossier: CaseArchive.Dossier) -> Array[StringName]:
	var ids: Array[StringName] = []
	for reference in dossier.references:
		if reference.kind != CaseArchive.KIND_PLACE:
			ids.append(reference.id)
	return ids


func _find(dossiers: Array[CaseArchive.Dossier], id: StringName) -> CaseArchive.Dossier:
	for dossier in dossiers:
		if dossier.case_id == id:
			return dossier
	return null


func _test_contract() -> void:
	var session := _sample_session()
	if session == null:
		return
	var records := CaseArchive.load_records(RECORDS)
	var before := JSON.stringify(SaveCodec.encode(session))
	var dossiers := CaseArchive.dossiers(_library, session.progress, session.workspace, records)
	var expected: Array[StringName] = [BINDER, FERRY, TETRARCH, NAMES, PHOTO]
	t._check(_ids(dossiers) == expected,
		"the cabinet holds the resolved inquiries in the order they were resolved: %s" % [_ids(dossiers)])
	t._check(session.is_open(CLOCK) and not _ids(dossiers).has(CLOCK), "an open inquiry is not filed")
	t._check(not CaseArchive.is_archived(CLOCK, session.progress) and CaseArchive.is_archived(FERRY, session.progress),
		"only received, resolved inquiries count as archived")
	t._check(JSON.stringify(SaveCodec.encode(session)) == before, "building the cabinet changes nothing in the game state")
	for i in dossiers.size():
		t._check(dossiers[i].number == i + 1, "dossier %d is numbered by resolution order" % (i + 1))

	var ferry := _find(dossiers, FERRY)
	var record: CaseArchive.ArchiveRecord = records[FERRY]
	t._check(ferry.evidence_source == CaseArchive.SOURCE_SNAPSHOT and ferry.resolved_day == 1 and ferry.has_day(),
		"a snapshot gives the resolution day (%s)" % ferry.day_text())
	t._check(_evidence(ferry) == record.evidence and ferry.place().resource_id == &"map_demo_valley"
		and ferry.place().id == &"loc_demo_lake_harbour", "the snapshot's evidence and place are kept exactly, in order, with stable IDs")
	t._check(ferry.title == _library.inquiry(FERRY).title and ferry.question == _library.inquiry(FERRY).task_summary
		and ferry.response == _library.inquiry(FERRY).success_dialogue and ferry.correspondent == "Ruth Pellow",
		"the dossier keeps the question, the correspondent and the accepted response")

	# Accepted findings: what the dossier lists is what the validator accepted.
	for id: StringName in [FERRY, TETRARCH, NAMES]:
		var dossier := _find(dossiers, id)
		var place := dossier.place()
		var location := {"map_id": place.resource_id, "pin_id": place.id} if place else {}
		var verdict := InquiryValidator.evaluate(_library.inquiry(id), _evidence(dossier), location, _library,
			session.progress.available_resources, session.progress)
		t._check(verdict.outcome == InquiryValidator.Outcome.RESOLVED, "the filed findings of %s are the accepted ones" % id)
	var tetrarch := _find(dossiers, TETRARCH)
	t._check(tetrarch.references.size() == 12, "the long dossier keeps all its evidence (%d)" % tetrarch.references.size())
	var kinds := {}
	for dossier in dossiers:
		for reference in dossier.references:
			kinds[reference.kind] = true
	t._check(kinds.has(CaseArchive.KIND_PAGE) and kinds.has(CaseArchive.KIND_PASSAGE) and kinds.has(CaseArchive.KIND_FACE)
		and kinds.has(CaseArchive.KIND_PLACE), "the sample has pages, passages, faces and places")
	var luke := tetrarch.references[8]
	t._check(luke.kind == CaseArchive.KIND_PASSAGE and luke.id == &"asv_luke_3_1-2" and luke.label == "Luke 3:1–2"
		and luke.can_open(), "a passage keeps its canonical reference and opens in the Bible")

	# Legacy: no snapshot, findings kept with the inquiry.
	var names := _find(dossiers, NAMES)
	t._check(names.evidence_source == CaseArchive.SOURCE_FINDINGS and not names.has_day()
		and names.day_text() == "Day not recorded", "without a snapshot the findings are used and the day is not invented")
	t._check(_evidence(names) == session.findings(NAMES).evidence, "legacy evidence is exactly the kept findings")
	var binder := _find(dossiers, BINDER)
	t._check(not binder.evidence_recorded() and binder.references.is_empty() and not binder.has_day(),
		"with neither a snapshot nor findings nothing is reconstructed")
	var photo := _find(dossiers, PHOTO)
	var withdrawn := photo.references[2]
	t._check(withdrawn.id == WITHDRAWN and withdrawn.status == CaseArchive.STATUS_MISSING and not withdrawn.can_open(),
		"a reference missing from the content is kept by its ID and cannot be opened")
	t._check(photo.references[0].kind == CaseArchive.KIND_FACE and photo.references[0].can_open(), "a face opens")

	# Revisiting never reopens or resubmits: research actions on a filed case are refused.
	t._check(not session.collect_evidence(FERRY, &"page_demo_maps_scale") and not session.release_evidence(FERRY, &"page_demo_survey_lake")
		and not session.clear_location(FERRY) and session.submit_findings(FERRY).outcome == GameSession.SubmitOutcome.NOT_OPEN,
		"a filed inquiry cannot be changed or presented again")
	t._check(JSON.stringify(SaveCodec.encode(session)) == before, "and the refusals changed nothing")


func _test_records_file() -> void:
	var dir: String = t.save_slot("filing_cabinet_records")
	var path: String = dir.get_base_dir() + "/records.json"
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"records": [{"case_id": "case_x", "evidence": ["page_a"], "resolved_day": 3},
		{"case_id": "case_x", "evidence": []}, "nonsense", {"evidence": []}]}))
	file.close()
	var problems: PackedStringArray = []
	var records := CaseArchive.load_records(path, problems)
	t._check(records.size() == 1 and (records[&"case_x"] as CaseArchive.ArchiveRecord).resolved_day == 3
		and problems.size() == 3, "unreadable or duplicate records are skipped and reported: %s" % "; ".join(problems))
	t._check(CaseArchive.load_records("user://no_such_records.json").is_empty(), "a missing records file is no records")
	var round := CaseArchive.ArchiveRecord.from_dict((records[&"case_x"] as CaseArchive.ArchiveRecord).to_dict())
	var one: Array[StringName] = [&"page_a"]
	t._check(round.case_id == &"case_x" and round.evidence == one, "a record survives a round trip")


func _test_unavailable_and_legacy() -> void:
	var session := _sample_session()
	if session == null:
		return
	# A copy of the facts in which the valley map and survey are not available.
	var progress := ProgressState.new()
	progress.received_cases = session.progress.received_cases.duplicate()
	progress.resolved_cases = session.progress.resolved_cases.duplicate()
	progress.available_resources = session.progress.available_resources.duplicate()
	progress.available_resources.erase(&"map_demo_valley")
	progress.available_resources.erase(&"book_demo_valley_survey_notebook")
	var dossiers := CaseArchive.dossiers(_library, progress, session.workspace, CaseArchive.load_records(RECORDS))
	var ferry := _find(dossiers, FERRY)
	t._check(ferry.references[0].status == CaseArchive.STATUS_UNAVAILABLE and ferry.place().status == CaseArchive.STATUS_UNAVAILABLE
		and ferry.references[1].can_open(), "a reference whose resource is not available now cannot be opened; others still can")
	# A resolved case that was never received (inconsistent data) and an unknown case are not filed.
	progress.resolved_cases.append(&"case_not_in_content")
	t._check(CaseArchive.dossiers(_library, progress, session.workspace).size() == 5, "an unknown case is not filed")


## A Build 003 save of the real demonstration, resolved: filed with its findings and no day.
func _test_real_library_legacy_save() -> void:
	var real := LibraryLoader.load_file(t.LIBRARY)
	var decoded := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/save_build003_resolved.json")), real)
	t._check(decoded.is_ok(), "the Build 003 resolved save still loads")
	if not decoded.is_ok():
		return
	var session := GameSession.new(real, decoded.progress, decoded.workspace)
	var dossiers := CaseArchive.dossiers(real, session.progress, session.workspace)
	t._check(dossiers.size() == session.progress.resolved_cases.size() and not dossiers.is_empty(),
		"every resolved inquiry of an old save is filed (%d)" % dossiers.size())
	for dossier in dossiers:
		t._check(not dossier.has_day() and dossier.evidence_source != CaseArchive.SOURCE_SNAPSHOT,
			"an old save's dossier has no invented day (%s)" % dossier.case_id)


func _new_demo() -> FilingCabinetDemo:
	FilingCabinetDemo.library_override = LIBRARY
	FilingCabinetDemo.save_override = SAVE
	FilingCabinetDemo.records_override = RECORDS
	FilingCabinetDemo.use_records_override = true
	var demo: FilingCabinetDemo = load("res://scenes/filing_cabinet/filing_cabinet_demo.tscn").instantiate()
	t.root.add_child(demo)
	await t._frames(3)
	return demo


func _free_demo(demo: FilingCabinetDemo) -> void:
	demo.queue_free()
	FilingCabinetDemo.library_override = ""
	FilingCabinetDemo.save_override = ""
	FilingCabinetDemo.records_override = ""
	FilingCabinetDemo.use_records_override = false
	await t._frames(2)


func _visible_in(control: Control, outer: Rect2) -> bool:
	return control.is_visible_in_tree() and t._inside(control.get_global_rect(), outer)


func _test_demo(size: Vector2i) -> void:
	t.root.size = size
	await t._frames(2)
	var demo := await _new_demo()
	var screen := Rect2(Vector2.ZERO, demo.size)
	t._check(demo.problems.is_empty() and demo.dossiers.size() == 5, "[%s] the demo reads the sample: %s" % [size, "; ".join(demo.problems)])
	for index in 3:
		t._check(_visible_in(demo.drawer_button(index), screen), "[%s] drawer %d is on screen" % [size, index + 1])
	await t.click_visible(demo.drawer_button(0))
	await t._frames(2)
	t._check(demo.view == FilingCabinetDemo.VIEW_DRAWER and demo.folder_button(FERRY) != null
		and demo.folder_button(CLOCK) == null, "[%s] pressing a drawer opens it; the open inquiry has no folder" % size)
	await t.click_visible(demo.folder_button(TETRARCH))
	await t._frames(3)
	t._check(demo.view == FilingCabinetDemo.VIEW_DOSSIER and demo.dossier_text().contains("The Tetrarch of the North-East")
		and demo.dossier_text().contains("Tuesday"), "[%s] pressing a folder opens its dossier" % size)
	var scroll := demo.dossier_scroll()
	t._check(scroll.get_v_scroll_bar().max_value > scroll.size.y, "[%s] the long dossier scrolls" % size)

	# Revisit a passage far down, then return to the same place.
	var passage_button := demo.reference_button(8)
	await t.click_visible(passage_button)
	await t._frames(3)
	t._check(demo.view == FilingCabinetDemo.VIEW_REFERENCE and demo.scripture_reader.is_open()
		and demo.scripture_reader.chapter_title().contains("Luke 3") and demo.scripture_reader.is_marked(2)
		and not demo.scripture_reader.is_collect_shown() and demo.scripture_reader.inquiry_text().is_empty(),
		"[%s] the passage opens in the Bible, marked, read-only (%s)" % [size, demo.scripture_reader.chapter_title()])
	var left_at := demo._return_scroll
	t._check(left_at > 0, "[%s] the dossier was scrolled down to reach the passage" % size)
	await t.click_visible(demo.scripture_reader.close_button())
	await t._frames(4)
	t._check(demo.view == FilingCabinetDemo.VIEW_DOSSIER and demo.case_id == TETRARCH and scroll.scroll_vertical == left_at
		and passage_button.has_focus(), "[%s] its way back returns to the same dossier, scrolled where it was" % size)

	# A page, a place and a face, each in the game's own reader, each back again.
	await t.click_visible(demo.reference_button(3))
	await t._frames(2)
	t._check(demo.reader.is_open() and demo.reader.current_page().id == &"page_demo_herods_philip" and not demo.reader.is_collect_shown(),
		"[%s] a page opens at that page, with nothing to collect" % size)
	await t.click_visible(demo.reader.close_button())
	await t._frames(3)
	await t.click_visible(demo.reference_button(11))
	await t._frames(2)
	t._check(demo.map_view.is_open() and demo.map_view.selected_pin() != null and demo.map_view.selected_pin().id == &"loc_demo_caesarea_philippi"
		and not demo.map_view.findings_button().visible, "[%s] the place opens on its map, inspected, with no findings control" % size)
	t._key(KEY_ESCAPE)
	await t._frames(3)
	t._check(demo.view == FilingCabinetDemo.VIEW_DOSSIER and not demo.map_view.is_open(), "[%s] Escape closes the map back to the dossier" % size)
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(demo.view == FilingCabinetDemo.VIEW_DRAWER and demo.folder_button(TETRARCH).has_focus(), "[%s] Escape puts the folder back" % size)
	t._key(KEY_ESCAPE)
	await t._frames(2)
	await t.click_visible(demo.drawer_button(1))
	await t._frames(2)
	await t.click_visible(demo.folder_button(PHOTO))
	await t._frames(3)
	await t.click_visible(demo.reference_button(1))
	await t._frames(2)
	t._check(demo.inspection_view.is_open() and demo.inspection_view.current_view_id() == &"view_demo_mounted_photograph_back"
		and not demo.inspection_view.is_collect_shown(), "[%s] a face opens on that face, with nothing to collect" % size)
	await t.click_visible(demo.inspection_view.close_button())
	await t._frames(3)
	t._check(demo.reference_button(2) == null and demo.dossier_text().contains("No longer in the library")
		and not demo.open_reference(2), "[%s] the withdrawn reference is explained and offers nothing to press" % size)
	t._check(demo.is_unchanged() and demo._status.text.contains("State unchanged"),
		"[%s] browsing and revisiting left the game state unchanged" % size)
	await _free_demo(demo)


func _test_demo_keyboard_and_touch() -> void:
	t.root.size = PHONE_LANDSCAPE
	await t._frames(2)
	var demo := await _new_demo()
	t._check(demo.drawer_button(0).has_focus(), "the first drawer has keyboard focus")
	t._key(KEY_ENTER)
	await t._frames(2)
	t._check(demo.view == FilingCabinetDemo.VIEW_DRAWER and demo.folder_button(BINDER).has_focus(), "Enter opens the drawer; the first folder has focus")
	t._key(KEY_ENTER)
	await t._frames(3)
	t._check(demo.view == FilingCabinetDemo.VIEW_DOSSIER and demo.dossier_text().contains("Day not recorded")
		and demo.dossier_text().contains("was not recorded when it was filed"), "a legacy dossier says what was not recorded")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	# Touch: tap a folder.
	var folder := demo.folder_button(FERRY)
	var at: Vector2 = t._to_window(t._centre(folder))
	t._touch(at, true)
	t._touch(at, false)
	await t._frames(3)
	t._check(demo.view == FilingCabinetDemo.VIEW_DOSSIER and demo.case_id == FERRY and demo.reference_button(0) != null,
		"a tap opens a folder")
	t._check(demo.is_unchanged(), "keyboard and touch browsing changed nothing")
	await _free_demo(demo)
