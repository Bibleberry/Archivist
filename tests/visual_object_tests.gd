class_name VisualObjectTests
extends RefCounted
## Build 008 (inspectable visual objects): the artifact contract and its views, the
## specimen cabinet and later delivery, artifacts on the desk, close inspection
## (fit, zoom, pan, faces; mouse, synthetic touch and keys; detail that holds up when
## enlarged), page illustrations with captions, artifact faces as evidence, the
## identification validation type with competing evidence, save version 6 with the
## migration of real Build 007 saves, and the demonstration inquiry. Office checks use
## real clicks and synthetic touch at the base size and in phone landscape; they
## cannot prove how it looks or feels on a device.

const TOKEN := &"artifact_demo_wooden_token"
const PHOTO := &"artifact_demo_mounted_photograph"
const T_FRONT := &"view_demo_wooden_token_front"
const T_BACK := &"view_demo_wooden_token_back"
const P_FRONT := &"view_demo_mounted_photograph_front"
const P_BACK := &"view_demo_mounted_photograph_back"
const MARKS := &"book_demo_valley_marks"
const PG_READER := &"page_demo_marks_to_the_reader"
const PG_CARRIERS := &"page_demo_marks_carriers"
const PG_FERRY := &"page_demo_marks_ferry"
const PG_MILL := &"page_demo_marks_mill"
const PG_MARKET := &"page_demo_marks_market"
const PG_WORN := &"page_demo_marks_worn"
const MABEL := &"case_demo_grandmothers_token"
const MABEL_VISITOR := &"char_demo_mabel_hurst"
const PARCEL := &"event_demo_day_5_parcel"
const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"
const ARTHUR := &"case_demo_road_from_egypt"
const P_SPRING := &"page_demo_daybook_spring_rains"
const VALLEY := &"map_demo_valley"
const FORD := &"loc_demo_north_ford"
const BIBLE := &"book_asv_1901"
const CABINET := ArtifactData.STORAGE_CABINET
const BUILD007_OPEN := "res://tests/fixtures/save_build007_open_inquiry.json"
const BUILD007_DAY6 := "res://tests/fixtures/save_build007_day6.json"
const OLDER_SAVES: PackedStringArray = [
	"res://tests/fixtures/save_build003_in_progress.json",
	"res://tests/fixtures/save_build004_two_open.json",
	"res://tests/fixtures/save_build005_door_and_open.json",
	"res://tests/fixtures/save_build006_open_inquiry.json",
	"res://tests/fixtures/save_build007_open_inquiry.json",
	"res://tests/fixtures/save_build007_day6.json",
]
const PHONE_LANDSCAPE := Vector2i(800, 360)
## Words that would give away what the token is, or what the rival answers are.
const GIVEAWAYS: PackedStringArray = ["mill", "northfold", "tally", "carrier", "ferry", "market", "grain"]

var t
var _library: LibraryLoader.Result


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(t.LIBRARY)
	t._check(_library.is_ok(), "the library with artifacts loads cleanly: %s" % "; ".join(_library.errors))
	_test_content()
	_test_artifact_contract()
	_test_library_checks()
	_test_identification_contract()
	_test_cabinet_and_delivery()
	_test_desk_and_inspection_rules()
	_test_collecting_faces()
	_test_validation()
	_test_demo_inquiry_reachable_and_resolved_once()
	_test_save_version6()
	_test_migrations()
	for size: Vector2i in [t.BASE_SIZE, PHONE_LANDSCAPE]:
		await _test_cabinet_inspection_with_mouse(size)
		await _test_desk_object_with_touch(size)
		await _test_reader_illustration(size)
	await _test_modal_isolation_and_arrivals()
	await _test_restart_restores_inspection()
	await _test_inspection_settle_race()
	await _test_build007_save_in_office()
	await _test_demo_inquiry_in_office()
	await _test_single_artifact_override()


# --- Content -------------------------------------------------------------------------

func _test_content() -> void:
	var token := _library.artifact(TOKEN)
	var photo := _library.artifact(PHOTO)
	t._check(token != null and photo != null and _library.artifacts.size() == 3 and _library.artifact(&"artifact_demo_pen_wiper").drawer != &"",
		"the library lists a photograph and an object, besides the pen-wiper kept in a desk drawer (Build 010)")
	if token == null or photo == null:
		return
	t._check(photo.type == ArtifactData.TYPE_PHOTOGRAPH and photo.is_flat() and photo.unlocked_by_default and photo.storage == CABINET
		and photo.views.size() == 2, "the photograph is a flat document with two faces, in the cabinet from the start")
	t._check(token.type == ArtifactData.TYPE_OBJECT and not token.is_flat() and not token.unlocked_by_default
		and token.views.size() == 2 and token.view(T_FRONT) != null and token.view(T_BACK) != null,
		"the token is a dimensional object with a front and a back, arriving later")
	t._check(_library.artifact_of_view(T_BACK) == TOKEN and _library.evidence_resource(P_BACK) == PHOTO
		and _library.view(T_FRONT) == token.view(T_FRONT) and _library.artifact_of_view(&"view_demo_nothing") == &"",
		"views are indexed across the library by their stable IDs")
	for artifact in [token, photo]:
		for face: ArtifactView in artifact.views:
			var art := load(face.artwork) as Texture2D
			var thumb := load(face.thumbnail) as Texture2D
			t._check(art != null and maxf(art.get_width(), art.get_height()) >= 2400 and art.get_image().has_mipmaps(),
				"%s: the artwork is high resolution (%s) and imported with mipmaps" % [face.id, art.get_size() if art else Vector2.ZERO])
			t._check(thumb != null and maxf(thumb.get_width(), thumb.get_height()) <= 400, "%s has a small thumbnail of its own" % face.id)
	# Nothing the player is shown about the token, nor its file names, says what it is.
	var shown: PackedStringArray = [token.title, token.description, token.origin]
	for face in token.views:
		shown.append_array([face.label, face.transcription, face.artwork, face.thumbnail, String(face.id)])
	shown.append(token.source_path)
	var text := " ".join(shown).to_lower()
	var given: PackedStringArray = []
	for word in GIVEAWAYS:
		if text.contains(word):
			given.append(word)
	t._check(given.is_empty(), "the token's title, description, origin, face labels, IDs and file names are neutral (found: %s)" % ", ".join(given))
	t._check(photo.view(P_BACK).transcription.contains("Northfold") and photo.view(P_FRONT).transcription.is_empty(),
		"the writing on the photograph's mount is transcribed as text; its front has none")
	var marks := _library.book(MARKS)
	t._check(marks != null and marks.unlocked_by_default and marks.storage == BookData.STORAGE_BOOKSHELF and marks.page_count() == 6,
		"the book of valley marks is on the shelf from the start")
	if marks:
		var mill := _library.page(PG_MILL)
		t._check(mill.illustration == "res://assets/illustrations/marks_mill.png" and mill.caption.begins_with("Plate III")
			and load(mill.illustration) is Texture2D, "a page carries an illustration with its printed caption")
		t._check(_library.page(PG_READER).illustration.is_empty() and _library.page(PG_READER).caption.is_empty(),
			"a page without an illustration has no caption")
	var inquiry := _library.inquiry(MABEL)
	t._check(inquiry != null and inquiry.validation_type == CaseData.IDENTIFICATION and not inquiry.needs_location()
		and inquiry.solutions.size() == 3 and inquiry.competing_evidence == [PG_CARRIERS, PG_FERRY, PG_MARKET]
		and inquiry.availability.min_day == 5, "Grandmother's Token is an identification inquiry from day 5, with rival answers named")
	var event := _event(PARCEL)
	t._check(event != null and event.effects.unlock_items == [TOKEN] and event.availability.min_day == 5,
		"the parcel delivers the token on day 5 through the ordinary event machinery")


func _test_artifact_contract() -> void:
	var good := {
		"schema_version": 1, "id": "artifact_test_ok", "type": "object", "title": "Thing",
		"views": [
			{"id": "view_test_a", "label": "Front", "artwork": null, "thumbnail": null},
			{"id": "view_test_b", "label": "Back", "artwork": null, "thumbnail": null, "transcription": "Words"},
		],
	}
	var loaded := ArtifactLoader.parse_dictionary(good, "fixture.json")
	t._check(loaded.is_ok() and loaded.artifact.storage == CABINET and not loaded.artifact.unlocked_by_default
		and loaded.artifact.views[1].transcription == "Words" and loaded.artifact.cover_image().is_empty(),
		"a minimal object with two placeholder faces loads: %s" % "; ".join(loaded.errors))
	var cases := {
		"an unknown field": func(d: Dictionary) -> void: d["hotspots"] = [],
		"an unknown view field": func(d: Dictionary) -> void: d["views"][0]["identification"] = "x",
		"an object with one view": func(d: Dictionary) -> void: d["views"].pop_back(),
		"no views": func(d: Dictionary) -> void: d["views"] = [],
		"an unknown type": func(d: Dictionary) -> void: d["type"] = "sculpture",
		"a duplicated view ID": func(d: Dictionary) -> void: d["views"][1]["id"] = "view_test_a",
		"a view ID without its prefix": func(d: Dictionary) -> void: d["views"][0]["id"] = "test_a",
		"another storage": func(d: Dictionary) -> void: d["storage"] = "bookshelf",
		"artwork that is not an imported texture": func(d: Dictionary) -> void: d["views"][0]["artwork"] = "res://content/library.json",
		"artwork outside res://assets": func(d: Dictionary) -> void: d["views"][0]["artwork"] = "user://art.png",
		"an empty label": func(d: Dictionary) -> void: d["views"][0]["label"] = "",
		"no title": func(d: Dictionary) -> void: d.erase("title"),
		"a description that is not text": func(d: Dictionary) -> void: d["description"] = 3,
	}
	for name: String in cases:
		var data: Dictionary = good.duplicate(true)
		(cases[name] as Callable).call(data)
		t._check(not ArtifactLoader.parse_dictionary(data, "fixture.json").is_ok(), "an artifact with %s is refused" % name)
	var flat: Dictionary = good.duplicate(true)
	flat["type"] = "photograph"
	flat["views"].pop_back()
	t._check(ArtifactLoader.parse_dictionary(flat, "fixture.json").is_ok(), "a flat photograph may have a single face")
	var page := {"id": "page_test", "page_number": 1, "heading": "H", "body": "B", "illustration": null, "caption": "Plate"}
	var book := {"schema_version": 1, "id": "book_test_caption", "type": "reference_book", "title": "T", "unlocked_by_default": true,
		"shelf_location": "bookshelf_reference", "pages": [page]}
	t._check(not BookLoader.parse_dictionary(book, "fixture.json").is_ok(), "a caption without an illustration is refused")
	page["illustration"] = "res://content/library.json"
	t._check(not BookLoader.parse_dictionary(book, "fixture.json").is_ok(), "an illustration must be an imported texture")
	page["illustration"] = "res://assets/illustrations/marks_ferry.png"
	var illustrated := BookLoader.parse_dictionary(book, "fixture.json")
	t._check(illustrated.is_ok() and illustrated.book.pages[0].caption == "Plate", "an illustrated page with a caption loads")


func _test_library_checks() -> void:
	var library := LibraryLoader.load_file("res://tests/fixtures/library_artifacts.json")
	t._check(t._any_contains(library.errors, "view \"view_demo_wooden_token_front\" is already a view of artifact_demo_wooden_token")
		and library.artifact(&"artifact_test_duplicate_view") == null, "a view ID used by two artifacts is reported and the second is not loaded")
	t._check(t._any_contains(library.errors, "artifact_test_missing.json") and library.artifact(&"artifact_test_missing") == null,
		"a missing artifact file is reported")
	t._check(t._any_contains(library.errors, "artifact_demo_wooden_token is not unlocked_by_default and nothing in this library unlocks it"),
		"an artifact that can never arrive is reported by the reachability check")
	t._check(library.artifact(&"artifact_test_card") != null and not t._any_contains(library.errors, "artifact_test_card"),
		"another artifact, delivered by an event, is pure content: it loads and is reachable")
	var session := GameSession.new(library)
	t._check(not session.is_available(&"artifact_test_card") and session.advance_day(1).events.size() == 1
		and session.stored_resources(CABINET) == [&"artifact_test_card"] and session.is_unread(&"artifact_test_card"),
		"an event delivers it to the specimen cabinet, new")
	var effects_problems: PackedStringArray = []
	Effects.parse({"unlock_items": ["artifact_test_unknown"]}, "effects", effects_problems)
	t._check(effects_problems.is_empty(), "effects may name artifacts")


func _test_identification_contract() -> void:
	var good := {
		"schema_version": 1, "id": "case_test_identify", "title": "T", "visitor_id": "char_demo_mabel_hurst", "delivery_method": "visitor",
		"task_summary": "T", "opening_dialogue": "T",
		"validation": {"type": "identification",
			"solutions": [{"required_evidence": [String(T_FRONT), String(PG_MILL)]}],
			"competing_evidence": [String(PG_CARRIERS)]},
		"on_success": {"dialogue": "Yes."}, "on_failure": {"dialogue": "No."},
	}
	var loaded := CaseLoader.parse_dictionary(good, "fixture.json")
	t._check(loaded.is_ok() and loaded.inquiry.solutions[0].map_id == &"" and loaded.inquiry.competing_evidence == [PG_CARRIERS],
		"an identification needs evidence only, and may name competing evidence: %s" % "; ".join(loaded.errors))
	var cases := {
		"a place": func(d: Dictionary) -> void: d["validation"]["solutions"][0]["location"] = {"map_id": "map_demo_valley", "pin_id": "loc_demo_north_ford"},
		"competing evidence also required": func(d: Dictionary) -> void: d["validation"]["competing_evidence"] = [String(PG_MILL)],
		"competing evidence that is not a page or view": func(d: Dictionary) -> void: d["validation"]["competing_evidence"] = ["asv_matthew_2_22"],
		"an empty competing list": func(d: Dictionary) -> void: d["validation"]["competing_evidence"] = [],
		"an unknown validation field": func(d: Dictionary) -> void: d["validation"]["free_text"] = "mill",
		"an evidence ID of another kind": func(d: Dictionary) -> void: d["validation"]["solutions"][0]["required_evidence"] = ["artifact_demo_wooden_token"],
	}
	for name: String in cases:
		var data: Dictionary = good.duplicate(true)
		(cases[name] as Callable).call(data)
		t._check(not CaseLoader.parse_dictionary(data, "fixture.json").is_ok(), "an identification with %s is refused" % name)
	var located: Dictionary = good.duplicate(true)
	located["validation"]["type"] = "evidence_and_location"
	t._check(not CaseLoader.parse_dictionary(located, "fixture.json").is_ok(),
		"evidence_and_location still needs a place, and has no competing evidence")
	# Cross-references are checked against the library.
	var library := LibraryLoader.load_file("res://tests/fixtures/library_identification_broken.json")
	t._check(t._any_contains(library.errors, "view \"view_test_nowhere\" is not a view of any artifact")
		and t._any_contains(library.errors, "competing_evidence page \"page_test_nowhere\" is not a page of any book")
		and t._any_contains(library.errors, "competing_evidence view \"view_test_elsewhere\" is not a view of any artifact")
		and library.inquiry(&"case_test_identify_bad_refs") == null,
		"unknown faces and pages, required or competing, are reported and the case is not loaded: %s" % "; ".join(library.errors))


# --- Session rules -----------------------------------------------------------------

func _test_cabinet_and_delivery() -> void:
	var session := GameSession.new(_library)
	t._check(session.stored_resources(CABINET) == [PHOTO] and not session.is_available(TOKEN) and not session.is_unread(PHOTO)
		and session.home_storage(PHOTO) == CABINET, "a new game has the photograph in the cabinet, not new; the token has not come")
	t._check(not session.retrieve_to_desk(TOKEN) and not session.record_face_viewed(TOKEN, T_FRONT),
		"what has not arrived cannot be taken out or looked at")
	for day in [1, 2, 3]:
		t._check(not session.advance_day(day).events.any(func(e: EventData) -> bool: return e.id == PARCEL), "no parcel on day %d" % (day + 1))
	var day5 := session.advance_day(4)
	t._check(day5.events.size() == 1 and day5.events[0].id == PARCEL and session.is_available(TOKEN) and session.in_drop_box(TOKEN)
		and session.stored_resources(CABINET) == [PHOTO] and session.is_unread(TOKEN) and not session.is_on_desk(TOKEN),
		"on day 5 the parcel is left in the drop box with the token in it, new")
	t._check(not session.take_from_drop_box(TOKEN, false) and session.open_parcel(&"delivery_demo_token_parcel")
		and session.take_from_drop_box(TOKEN, false) and session.stored_resources(CABINET) == [PHOTO, TOKEN] and session.is_unread(TOKEN),
		"once the parcel is opened the token can be put in the cabinet, still new")
	t._check(session.expected_arrivals().has(MABEL), "its owner is expected the same day")
	for day in [5, 6, 7]:
		t._check(session.advance_day(day).events.is_empty(), "the parcel never comes again (day %d)" % (day + 1))
	var restored := _round_trip(session)
	t._check(restored != null and restored.initial_events.is_empty() and restored.progress.applied_events.count(PARCEL) == 1
		and restored.is_available(TOKEN), "a restart neither repeats nor loses the delivery")


func _test_desk_and_inspection_rules() -> void:
	var session := _day5_session()
	t._check(session.retrieve_to_desk(TOKEN) and session.is_on_desk(TOKEN) and session.desk_resources().back() == TOKEN
		and session.stored_resources(CABINET) == [PHOTO], "the token is taken to the desk like a book, on top")
	var first := session.workspace.desk_entry(TOKEN).position
	t._check(first.y > 0.8, "an artifact's first place is in its own row, low on the desk")
	t._check(session.move_on_desk(TOKEN, Vector2(0.4, 0.3)) and session.return_to_storage(TOKEN) and not session.is_on_desk(TOKEN)
		and session.stored_resources(CABINET) == [PHOTO, TOKEN], "it can be moved, then put away in the cabinet")
	session.retrieve_to_desk(TOKEN)
	t._check(session.workspace.desk_entry(TOKEN).position.is_equal_approx(Vector2(0.4, 0.3)), "taken out again, it lies where it was")
	session.retrieve_to_desk(PHOTO)
	var layout: Array[WorkspaceState.DeskEntry] = [WorkspaceState.DeskEntry.new(PHOTO, true, Vector2(0.2, 0.2)),
		WorkspaceState.DeskEntry.new(TOKEN, true, Vector2(0.8, 0.8))]
	t._check(session.set_desk_layout(layout) and session.desk_resources() == [PHOTO, TOKEN], "a desk layout may hold artifacts")
	# Inspection context.
	t._check(session.face_to_show(TOKEN) == T_FRONT and session.workspace.frame_for(T_FRONT) == null, "an artifact never looked at opens at its first face, fitted")
	t._check(not session.record_frame(T_BACK, 3.0, Vector2(0.4, 0.6)), "a face never looked at has no frame to remember")
	t._check(session.record_face_viewed(TOKEN, T_BACK) and session.progress.encountered_resources.has(TOKEN)
		and session.progress.encountered_evidence.has(T_BACK) and not session.progress.encountered_evidence.has(T_FRONT)
		and not session.is_unread(TOKEN), "looking at a face records that face, and the artifact, as seen")
	t._check(not session.record_face_viewed(TOKEN, P_FRONT) and not session.record_face_viewed(PHOTO, T_FRONT), "a face belongs to its own artifact")
	t._check(session.record_frame(T_BACK, 3.0, Vector2(0.4, 0.6)) and session.face_to_show(TOKEN) == T_BACK
		and session.workspace.frame_for(T_BACK).equals(WorkspaceState.ViewFrame.new(3.0, Vector2(0.4, 0.6))),
		"the face and its frame are remembered for next time")
	session.record_frame(T_BACK, 500.0, Vector2(-1, 3))
	var clamped := session.workspace.frame_for(T_BACK)
	t._check(clamped.zoom == WorkspaceState.MAX_SAVED_ZOOM and clamped.center == Vector2(0, 1), "a remembered frame stays within its limits")
	t._check(session.findings(MABEL).evidence.is_empty() and not session.workspace.has_findings(MABEL), "looking collects nothing")
	# Views that may be open, and where they return.
	var problem := func(kind: StringName, id: StringName, from: StringName) -> String:
		return GameSession.view_problem(kind, id, from, _library, session.progress)
	t._check(problem.call(WorkspaceState.VIEW_ARTIFACT, TOKEN, WorkspaceState.VIEW_NONE) == ""
		and problem.call(WorkspaceState.VIEW_ARTIFACT, TOKEN, WorkspaceState.VIEW_CABINET) == ""
		and problem.call(WorkspaceState.VIEW_ARTIFACT, TOKEN, WorkspaceState.VIEW_NOTEBOOK) == ""
		and problem.call(WorkspaceState.VIEW_CABINET, &"", WorkspaceState.VIEW_NONE) == "",
		"an artifact may be inspected from the desk, the cabinet or the notebook")
	t._check(problem.call(WorkspaceState.VIEW_ARTIFACT, TOKEN, WorkspaceState.VIEW_SHELF) != ""
		and problem.call(WorkspaceState.VIEW_ARTIFACT, &"artifact_test_none", WorkspaceState.VIEW_NONE) != ""
		and problem.call(WorkspaceState.VIEW_CABINET, &"", WorkspaceState.VIEW_NOTEBOOK) != "",
		"an inspection cannot return to the shelf, nor name an unknown artifact")
	var early := GameSession.new(_library)
	t._check(GameSession.view_problem(WorkspaceState.VIEW_ARTIFACT, TOKEN, WorkspaceState.VIEW_NONE, _library, early.progress) != "",
		"an artifact that has not arrived cannot be the open view")


func _test_collecting_faces() -> void:
	var session := _day5_session()
	t.take_on(session, EDITH)
	t.take_on(session, MABEL)
	session.select_case(MABEL)
	t._check(not session.can_collect(MABEL, T_FRONT) and not session.collect_evidence(MABEL, T_FRONT),
		"a face never looked at cannot be collected")
	session.record_face_viewed(TOKEN, T_FRONT)
	t._check(session.can_collect(MABEL, T_FRONT) and session.collect_evidence(MABEL, T_FRONT) and session.findings(MABEL).evidence == [T_FRONT]
		and not session.collect_evidence(MABEL, T_FRONT), "a face looked at can be collected, once")
	t._check(session.findings(EDITH).evidence.is_empty() and session.collect_evidence(EDITH, T_FRONT)
		and session.release_evidence(EDITH, T_FRONT) and session.findings(MABEL).evidence == [T_FRONT],
		"each inquiry keeps its own findings: adding and removing for one leaves the other alone")
	t._check(not session.can_collect(MABEL, &"view_demo_nothing") and not session.can_collect(HENRY, T_FRONT),
		"an unknown face, or an inquiry not taken on, collects nothing")
	t._check(session.release_evidence(MABEL, T_FRONT) and session.findings(MABEL).evidence.is_empty()
		and session.can_collect(MABEL, T_FRONT), "a face removed from findings can be added again (revisited)")


func _test_validation() -> void:
	var session := _day5_session()
	var inquiry := _library.inquiry(MABEL)
	for face: StringName in [T_FRONT, T_BACK, P_FRONT, P_BACK]:
		session.record_face_viewed(_library.artifact_of_view(face), face)
	for page: StringName in [PG_READER, PG_CARRIERS, PG_FERRY, PG_MILL, PG_MARKET, PG_WORN]:
		session.record_page_viewed(MARKS, page)
	session.inspect_pin(VALLEY, FORD)
	var verdict := func(evidence: Array, location: Dictionary) -> InquiryValidator.Verdict:
		return InquiryValidator.evaluate(inquiry, evidence, location, _library, session.progress.available_resources, session.progress)
	var resolved := {
		"the token's front and the mill's page": [[T_FRONT, PG_MILL], 0],
		"the token's back and the mill's page": [[T_BACK, PG_MILL], 1],
		"the token's front and both faces of the photograph": [[T_FRONT, P_FRONT, P_BACK], 2],
		"in another order, with harmless extras (the worn-marks page, the photograph)": [[PG_WORN, P_FRONT, PG_MILL, T_BACK, PG_READER], 1],
	}
	for name: String in resolved:
		var result: InquiryValidator.Verdict = verdict.call(resolved[name][0], {})
		t._check(result.outcome == InquiryValidator.Outcome.RESOLVED and result.solution_index == resolved[name][1],
			"%s resolve it" % name)
	var with_place: InquiryValidator.Verdict = verdict.call([T_FRONT, PG_MILL], {"map_id": String(VALLEY), "pin_id": String(FORD)})
	t._check(with_place.outcome == InquiryValidator.Outcome.RESOLVED, "a place added to an identification is a harmless extra")
	var incorrect := {
		"the token's front alone": [T_FRONT],
		"the mill's page alone": [PG_MILL],
		"the family story (the token and the carriers' page)": [T_FRONT, PG_CARRIERS],
		"the right answer plus a rival one": [T_FRONT, PG_MILL, PG_CARRIERS],
		"the photograph alone": [P_FRONT, P_BACK],
		"the photograph's back with the token's front": [T_FRONT, P_BACK],
	}
	for name: String in incorrect:
		t._check((verdict.call(incorrect[name], {}) as InquiryValidator.Verdict).outcome == InquiryValidator.Outcome.INCORRECT, "%s is incorrect" % name)
	t._check((verdict.call([T_FRONT, PG_MILL, PG_MARKET], {}) as InquiryValidator.Verdict).competing == [PG_MARKET],
		"the competing evidence that made it incorrect is named for diagnostics")
	var fresh := _day5_session()
	fresh.record_face_viewed(TOKEN, T_FRONT)
	fresh.record_page_viewed(MARKS, PG_MILL)
	var rejected := {
		"an unknown face": [&"view_demo_nothing", T_FRONT, PG_MILL],
		"a malformed face ID": [&"view_", T_FRONT, PG_MILL],
		"a face never looked at": [T_BACK, T_FRONT, PG_MILL],
	}
	for name: String in rejected:
		var result := InquiryValidator.evaluate(inquiry, rejected[name], {}, _library, fresh.progress.available_resources, fresh.progress)
		t._check(result.outcome == InquiryValidator.Outcome.REJECTED, "%s rejects the whole submission even with the right evidence" % name)
	var early := GameSession.new(_library)
	var unavailable := InquiryValidator.evaluate(inquiry, [T_FRONT, PG_MILL], {}, _library, early.progress.available_resources)
	t._check(unavailable.outcome == InquiryValidator.Outcome.REJECTED and t._any_contains(unavailable.problems, "not accessible"),
		"a face of an artifact that has not arrived is rejected")
	var unknown_place := InquiryValidator.evaluate(inquiry, [T_FRONT, PG_MILL], {"map_id": "map_demo_valley", "pin_id": "loc_test_nowhere"},
		_library, fresh.progress.available_resources, fresh.progress)
	t._check(unknown_place.outcome == InquiryValidator.Outcome.REJECTED, "an extra place must still be a real pin")


func _test_demo_inquiry_reachable_and_resolved_once() -> void:
	var session := _day5_session()
	t._check(not session.is_resolved(EDITH) and not session.is_resolved(HENRY) and not session.is_resolved(ARTHUR)
		and session.expected_arrivals().has(MABEL), "Mabel Hurst comes on day 5 whether or not any other inquiry is solved")
	t.take_on(session, MABEL)
	session.record_face_viewed(TOKEN, T_FRONT)
	session.record_page_viewed(MARKS, PG_CARRIERS)
	session.collect_evidence(MABEL, T_FRONT)
	session.collect_evidence(MABEL, PG_CARRIERS)
	var wrong: GameSession.Submission = t.present(session, MABEL)
	t._check(wrong.outcome == GameSession.SubmitOutcome.INCORRECT and session.is_open(MABEL)
		and session.findings(MABEL).evidence == [T_FRONT, PG_CARRIERS] and session.progress.demonstrated_connections.is_empty(),
		"the family story is turned down; the inquiry and its findings are kept")
	session.release_evidence(MABEL, PG_CARRIERS)
	session.record_page_viewed(MARKS, PG_MILL)
	session.collect_evidence(MABEL, PG_MILL)
	var right: GameSession.Submission = t.present(session, MABEL)
	t._check(right.outcome == GameSession.SubmitOutcome.RESOLVED and session.is_resolved(MABEL)
		and session.progress.demonstrated_connections.has(&"connection_demo_token_is_northfold_mill_tally")
		and session.progress.story_flags.get("demo_helped_mabel_hurst") == true, "the mill's page and the token's face resolve it")
	t._check(not session.collect_evidence(MABEL, PG_WORN) and t.present(session, MABEL).outcome == GameSession.SubmitOutcome.NOT_OPEN,
		"it resolves only once")
	t._check(session.is_available(TOKEN) and session.is_available(PHOTO), "the token stays in the office afterwards")


# --- Saves ---------------------------------------------------------------------------

func _test_save_version6() -> void:
	var session := _day5_session()
	t.take_on(session, MABEL)
	session.retrieve_to_desk(TOKEN)
	session.move_on_desk(TOKEN, Vector2(0.25, 0.5))
	session.record_face_viewed(TOKEN, T_FRONT)
	session.record_frame(T_FRONT, 4.5, Vector2(0.7, 0.2))
	session.record_face_viewed(TOKEN, T_BACK)
	session.record_face_viewed(PHOTO, P_FRONT)
	session.collect_evidence(MABEL, T_FRONT)
	session.turn_to(OfficeRoom.BOARD)
	session.set_open_view(WorkspaceState.VIEW_ARTIFACT, TOKEN, WorkspaceState.VIEW_NONE)
	var encoded := SaveCodec.encode(session)
	var workspace: Dictionary = encoded["workspace"]
	t._check(encoded["save_version"] == SaveCodec.SAVE_VERSION and SaveCodec.SAVE_VERSION >= 6, "this build writes save version 6 or later")
	t._check((workspace["desk"] as Array).any(func(e: Dictionary) -> bool: return e.get("resource_id") == String(TOKEN) and is_equal_approx(e["x"], 0.25))
		and not JSON.stringify(workspace["desk"]).contains("book_id"), "desk entries name any resource, artifacts included")
	var inspections: Dictionary = workspace["inspections"]
	var token_frame: Dictionary = inspections.get(String(TOKEN), {}).get("frames", {}).get(String(T_FRONT), {})
	t._check(inspections.keys() == [String(PHOTO), String(TOKEN)] and inspections[String(PHOTO)] == {"view": String(P_FRONT), "frames": {}}
		and inspections[String(TOKEN)]["view"] == String(T_BACK) and (inspections[String(TOKEN)]["frames"] as Dictionary).keys() == [String(T_FRONT)]
		and is_equal_approx(token_frame.get("zoom", 0.0), 4.5) and is_equal_approx(token_frame.get("x", 0.0), 0.7) and is_equal_approx(token_frame.get("y", 0.0), 0.2),
		"inspections record each artifact's last face and its faces' frames: %s" % JSON.stringify(inspections))
	t._check(encoded["progress"]["encountered_evidence"].has(String(T_BACK)) and workspace["findings"][String(MABEL)]["evidence"] == [String(T_FRONT)],
		"faces looked at and faces collected are saved by ID")
	var text := JSON.stringify(encoded)
	t._check(JSON.stringify(SaveCodec.encode(session)) == text, "encoding is deterministic")
	var decoded := SaveCodec.decode(JSON.parse_string(text), _library)
	t._check(decoded.is_ok(), "a version 6 save decodes: %s" % "; ".join(decoded.errors))
	if decoded.is_ok():
		var restored := GameSession.new(_library, decoded.progress, decoded.workspace)
		t._check(restored.is_on_desk(TOKEN) and restored.workspace.desk_entry(TOKEN).position.is_equal_approx(Vector2(0.25, 0.5))
			and restored.face_to_show(TOKEN) == T_BACK and restored.workspace.frame_for(T_FRONT).equals(WorkspaceState.ViewFrame.new(4.5, Vector2(0.7, 0.2)))
			and restored.findings(MABEL).evidence == [T_FRONT] and restored.workspace.open_view == WorkspaceState.VIEW_ARTIFACT
			and restored.workspace.open_view_id == TOKEN and JSON.stringify(SaveCodec.encode(restored)) == text,
			"placement, faces, frames, findings and the open inspection come back exactly")
	var damaged := {
		"an old desk key": func(d: Dictionary) -> void: d["workspace"]["desk"][0] = {"book_id": "book_demo_handling_old_books", "on_desk": true, "x": 0.1, "y": 0.1},
		"no inspections": func(d: Dictionary) -> void: d["workspace"].erase("inspections"),
		"an inspection of an artifact not looked at": func(d: Dictionary) -> void: d["progress"]["encountered_resources"].erase(String(PHOTO)),
		"a face of another artifact": func(d: Dictionary) -> void: d["workspace"]["inspections"][String(TOKEN)]["view"] = String(P_FRONT),
		"a zoom out of range": func(d: Dictionary) -> void: d["workspace"]["inspections"][String(TOKEN)]["frames"][String(T_FRONT)]["zoom"] = 0.5,
		"a centre out of range": func(d: Dictionary) -> void: d["workspace"]["inspections"][String(TOKEN)]["frames"][String(T_FRONT)]["x"] = 1.5,
		"a frame of a face never looked at": func(d: Dictionary) -> void:
			d["progress"]["encountered_evidence"].erase(String(T_FRONT))
			d["workspace"]["findings"][String(MABEL)]["evidence"] = [],
		"a collected face never looked at": func(d: Dictionary) -> void: d["progress"]["encountered_evidence"].erase(String(T_FRONT)),
		"an unknown face in findings": func(d: Dictionary) -> void: d["workspace"]["findings"][String(MABEL)]["evidence"] = ["view_demo_nothing"],
		"a face looked at of an artifact never opened": func(d: Dictionary) -> void:
			d["progress"]["encountered_resources"].erase(String(TOKEN))
			d["workspace"]["inspections"].erase(String(TOKEN)),
		"an artifact that has not arrived": func(d: Dictionary) -> void: d["progress"]["available_resources"].erase(String(TOKEN)),
		"an artifact open from the shelf": func(d: Dictionary) -> void: d["workspace"]["open_view"]["from"] = "shelf",
	}
	for name: String in damaged:
		var data: Dictionary = JSON.parse_string(text)
		(damaged[name] as Callable).call(data)
		var result := SaveCodec.decode(data, _library)
		t._check(result.status == SaveCodec.Status.INVALID, "a save with %s is refused as invalid" % name)
	var newer: Dictionary = JSON.parse_string(text)
	newer["save_version"] = SaveCodec.SAVE_VERSION + 1
	t._check(SaveCodec.decode(newer, _library).status == SaveCodec.Status.NEWER_VERSION, "a save from a newer build is refused, not migrated")


func _test_migrations() -> void:
	for path in [BUILD007_OPEN, BUILD007_DAY6]:
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		t._check(raw is Dictionary and raw["save_version"] == 5 and raw["content_version"] == "demo-5" and not raw["workspace"].has("inspections")
			and (raw["workspace"]["desk"] as Array).all(func(e: Dictionary) -> bool: return e.has("book_id")),
			"%s is a real Build 007 save, written by the version 5 encoder" % path.get_file())
		if not raw is Dictionary:
			continue
		var original := JSON.stringify(raw)
		var migrated := SaveCodec.migrate_v5(raw)
		var desk_before: Array = raw["workspace"]["desk"]
		var desk_after: Array = migrated["workspace"]["desk"]
		var same_desk := desk_before.size() == desk_after.size()
		for i in mini(desk_before.size(), desk_after.size()):
			same_desk = same_desk and desk_after[i]["resource_id"] == desk_before[i]["book_id"] and not desk_after[i].has("book_id") \
				and desk_after[i]["on_desk"] == desk_before[i]["on_desk"] and desk_after[i]["x"] == desk_before[i]["x"] and desk_after[i]["y"] == desk_before[i]["y"]
		t._check(JSON.stringify(raw) == original and JSON.stringify(SaveCodec.migrate_v5(raw)) == JSON.stringify(migrated)
			and migrated["save_version"] == 6 and migrated["workspace"]["inspections"] == {} and same_desk
			and migrated["progress"] == raw["progress"], "%s: migration to version 6 is pure and deterministic; the desk keeps its places and order" % path.get_file())
	for path in OLDER_SAVES:
		var decoded := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(path)), _library)
		t._check(decoded.is_ok() and decoded.migrated_from < 6, "%s migrates to version 6: %s" % [path.get_file(), "; ".join(decoded.errors)])
		if not decoded.is_ok():
			continue
		var session := GameSession.new(_library, decoded.progress, decoded.workspace)
		t._check(session.is_available(PHOTO) and session.is_available(MARKS) and session.stored_resources(CABINET).has(PHOTO)
			and not session.is_on_desk(PHOTO) and not session.is_unread(PHOTO),
			"%s: the photograph and the book of marks are in the office, in their storage" % path.get_file())
		t._check(not session.progress.encountered_resources.has(PHOTO) and not session.progress.encountered_resources.has(MARKS)
			and session.workspace.faces().is_empty() and session.workspace.frames().is_empty(),
			"%s: nothing new counts as looked at or read" % path.get_file())
	var open := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(BUILD007_OPEN)), _library)
	if open.is_ok():
		var session := GameSession.new(_library, open.progress, open.workspace)
		t._check(open.migrated_from == 5 and session.progress.day == 4 and session.is_open(EDITH) and session.is_open(ARTHUR)
			and session.findings(EDITH).evidence == [P_SPRING] and session.findings(EDITH).pin_id == FORD
			and session.findings(ARTHUR).evidence == [&"asv_matthew_2_22-23", &"page_demo_herods_division"]
			and session.is_on_desk(BIBLE) and session.workspace.desk_entry(BIBLE).position.is_equal_approx(Vector2(0.3, 0.6))
			and session.workspace.open_view == WorkspaceState.VIEW_BOOK and session.workspace.open_view_id == BIBLE
			and session.workspace.open_view_from == WorkspaceState.VIEW_NOTEBOOK and session.is_at_door(HENRY)
			and not session.is_available(TOKEN) and not session.started_with_changes(),
			"Build 007, day 4: inquiries, findings (pages, Scripture, place), the desk, the open view and the visitor at the door are kept; the token has not come")
	var day6 := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(BUILD007_DAY6)), _library)
	if day6.is_ok():
		var session := GameSession.new(_library, day6.progress, day6.workspace)
		t._check(session.progress.day == 6 and session.is_resolved(EDITH) and session.initial_events.size() == 1
			and session.initial_events[0].id == PARCEL and session.is_available(TOKEN) and session.in_drop_box(TOKEN)
			and session.stored_resources(CABINET) == [PHOTO] and session.is_unread(TOKEN) and session.started_with_changes(),
			"Build 007, day 6: the day-5 parcel, new to this content, arrives once at the start, in the drop box")
		t._check(session.initial_arrivals.any(func(c: CaseData) -> bool: return c.id == MABEL)
			and session.expected_arrivals().has(MABEL), "its owner is expected, as for any inquiry new to the content")
		var again := _round_trip(session)
		t._check(again != null and again.initial_events.is_empty() and again.progress.applied_events.count(PARCEL) == 1,
			"saved again, the parcel is not delivered twice")


# --- Office: inspection with the mouse ----------------------------------------------

func _test_cabinet_inspection_with_mouse(window_size: Vector2i) -> void:
	var office: HistorianOffice = await t._new_office(t.save_slot("visual_mouse_%d" % window_size.x))
	t.root.size = window_size
	await t._frames(3)
	var screen := office.get_global_rect()
	var cabinet := office.specimen_cabinet
	await t.go_to(office, cabinet)
	t._check(t._inside(cabinet.get_global_rect(), screen) and office.facing() == OfficeRoom.RIGHT,
		"the specimen cabinet is on screen, on the right wall, at %s" % window_size)
	t._check(cabinet.item_count == 1 and cabinet.badge_text().is_empty() and cabinet.accessibility_name.contains("one thing"),
		"it shows that it holds one thing, nothing new, without saying what at %s" % window_size)
	t._click(t._to_window(t._centre(cabinet)))
	await t._frames(2)
	var sheet := office.cabinet_view
	t._check(sheet.is_open() and office.session.workspace.open_view == WorkspaceState.VIEW_CABINET and sheet.displayed_text().contains("Mounted photograph"),
		"pressing it opens the cabinet close-up at %s" % window_size)
	await t.click_visible(sheet.look_button(PHOTO))
	await t._frames(2)
	var view := office.inspection_view
	var canvas := view.canvas()
	t._check(view.is_open() and not sheet.is_open() and view.artifact_id() == PHOTO and view.current_view_id() == P_FRONT
		and office.session.workspace.open_view == WorkspaceState.VIEW_ARTIFACT and office.session.workspace.open_view_from == WorkspaceState.VIEW_CABINET,
		"Look closely inspects its first face, from the cabinet, at %s" % window_size)
	t._check(office.session.progress.encountered_evidence.has(P_FRONT) and not office.session.progress.encountered_evidence.has(P_BACK),
		"only the face shown counts as looked at")
	for control: Control in [view.close_button(), view.face_button(P_FRONT), view.face_button(P_BACK), view.zoom_in_button(), view.fit_button(), view.zoom_out_button()]:
		t._check(control != null and t._inside(control.get_global_rect(), screen), "%s is on screen at %s" % [control.name if control else "control", window_size])
	t._check(t._inside(canvas.get_global_rect(), screen) and canvas.size.x > screen.size.x * 0.5,
		"the image has most of the screen at %s" % window_size)
	t._check(is_equal_approx(canvas.zoom, 1.0) and _fits(canvas), "it opens fitted: the whole face is in view at %s" % window_size)
	# Real detail: at fit, the artwork is shown smaller than its own pixels; zoomed all
	# the way in, each of its pixels covers at most two screen pixels.
	t._check(canvas.screen_pixels_per_texel() < 1.0 and canvas.max_zoom() >= 2.0, "at fit the artwork is downsampled, so there is detail to find (%.2f px per texel)" % canvas.screen_pixels_per_texel())
	await t.click_visible(view.zoom_in_button())
	await t._frames(1)
	t._check(canvas.zoom > 1.5 and not view.zoom_out_button().disabled, "+ looks closer at %s" % window_size)
	var before := canvas.zoom
	t._click(t._to_window(canvas.get_global_rect().get_center() + Vector2(40, 30)))
	await t._frames(1)
	t._check(canvas.zoom > before, "tapping the image looks closer still at %s" % window_size)
	var centre := canvas.center
	var zoom_before_drag := canvas.zoom
	var start := canvas.get_global_rect().get_center()
	t._press(t._to_window(start))
	t._motion(t._to_window(start + Vector2(-40, -30)))
	t._motion(t._to_window(start + Vector2(-120, -90)))
	t._release(t._to_window(start + Vector2(-120, -90)))
	await t._frames(1)
	t._check(canvas.center.x > centre.x and canvas.center.y > centre.y and is_equal_approx(canvas.zoom, zoom_before_drag),
		"dragging moves across the image without changing the zoom at %s" % window_size)
	for i in 12:
		canvas.zoom_in()
	t._check(is_equal_approx(canvas.zoom, canvas.max_zoom()) and view.zoom_in_button().disabled
		and canvas.screen_pixels_per_texel() <= InspectionCanvas.MAX_SCREEN_PIXELS_PER_TEXEL + 0.01,
		"zoom stops where each pixel of the artwork would cover more than two on screen (%.2f) at %s" % [canvas.screen_pixels_per_texel(), window_size])
	await t._frames(1)
	var saved := office.session.workspace.frame_for(P_FRONT)
	t._check(saved != null and is_equal_approx(saved.zoom, canvas.zoom) and saved.center.is_equal_approx(canvas.center),
		"the frame is recorded when each action ends")
	var front_frame := WorkspaceState.ViewFrame.new(canvas.zoom, canvas.center)
	await t.click_visible(view.face_button(P_BACK))
	await t._frames(1)
	t._check(view.current_view_id() == P_BACK and is_equal_approx(canvas.zoom, 1.0) and view.displayed_text().contains("Northfold. The new wheel")
		and office.session.progress.encountered_evidence.has(P_BACK) and office.session.face_to_show(PHOTO) == P_BACK,
		"Back shows the mount's back, fitted, with its pencilled words as text at %s" % window_size)
	t._check(view.face_button(P_BACK).button_pressed and not view.face_button(P_FRONT).button_pressed, "the face shown is marked")
	await t.click_visible(view.face_button(P_FRONT))
	await t._frames(1)
	t._check(view.current_view_id() == P_FRONT and WorkspaceState.ViewFrame.new(canvas.zoom, canvas.center).equals(front_frame),
		"back to the front: the same detail as before at %s" % window_size)
	await t.click_visible(view.fit_button())
	t._check(is_equal_approx(canvas.zoom, 1.0) and canvas.center.is_equal_approx(Vector2(0.5, 0.5)) and _fits(canvas), "Fit shows the whole face again")
	t._key(KEY_EQUAL)
	t._check(canvas.zoom > 1.0, "the + key looks closer")
	t._key(KEY_0)
	t._check(is_equal_approx(canvas.zoom, 1.0), "the 0 key fits")
	await t.click_visible(view.close_button())
	await t._frames(1)
	t._check(not view.is_open() and sheet.is_open() and office.session.workspace.open_view == WorkspaceState.VIEW_CABINET,
		"Back to cabinet returns to the cabinet at %s" % window_size)
	t._check(office.session.findings(EDITH).evidence.is_empty() and not office.session.workspace.has_findings(EDITH),
		"looking freely, with no inquiry, collects nothing")
	await t.click_visible(sheet.take_button(PHOTO))
	await t._frames(1)
	var object := office.artifact_object_for(PHOTO)
	t._check(sheet.is_open() and office.facing() == OfficeRoom.RIGHT and office.session.is_on_desk(PHOTO) and sheet.take_button(PHOTO) == null
		and object.picture() != null and object.picture().get_width() <= 400,
		"Take to desk lays it on the desk, shown by its small picture, leaving the player at the cabinet, at %s" % window_size)
	await t.click_visible(sheet.close_button())
	await t.open_board(office, PHOTO)
	t._check(object.visible and t._inside(object.get_global_rect(), office.workspace.get_global_rect()) and object.has_focus(),
		"pressed in the seated view, it is in focus on the board at %s" % window_size)
	await t.click_visible(object.put_away_button())
	t._check(not object.visible and not office.session.is_on_desk(PHOTO) and cabinet.item_count == 1
		and office.is_at_board(), "Put away returns it to the cabinet and leaves the player at the board at %s" % window_size)
	await t._free(office)


# --- Office: touch -----------------------------------------------------------------

func _test_desk_object_with_touch(window_size: Vector2i) -> void:
	var office: HistorianOffice = await t._new_office(t.save_slot("visual_touch_%d" % window_size.x))
	t.root.size = window_size
	await t._frames(3)
	await t.lay_on_desk(office, [PHOTO])
	# A finger's tap on the seated view's desk opens the board.
	var outline := office.desk_surface.outline_of(PHOTO)
	var drawn: Vector2 = t._to_window(office.desk_surface.get_global_transform() * ((outline[0] + outline[2]) / 2.0))
	t._touch(drawn, true)
	t._touch(drawn, false)
	await t._frames(2)
	var object := office.artifact_object_for(PHOTO)
	t._check(office.is_at_board() and object.has_focus(), "a finger's tap on the photograph as seen from the chair opens the board, at it, at %s" % window_size)
	var at: Vector2 = t._to_window(t._centre(object))
	t._touch(at, true)
	t._touch(at, false)
	await t._frames(2)
	var view := office.inspection_view
	var canvas := view.canvas()
	t._check(view.is_open() and view.artifact_id() == PHOTO and office.session.workspace.open_view_from == WorkspaceState.VIEW_NONE,
		"a finger's tap on the photograph opens it for inspection, from the desk, at %s" % window_size)
	var middle: Vector2 = t._to_window(canvas.get_global_rect().get_center())
	t._touch(middle, true)
	t._touch(middle, false)
	await t._frames(1)
	t._check(canvas.zoom > 1.5, "a tap on the image looks closer at %s" % window_size)
	var centre := canvas.center
	t._touch(middle, true)
	t._touch_drag(middle, middle + Vector2(-30, -20))
	t._touch_drag(middle + Vector2(-30, -20), middle + Vector2(-90, -60))
	t._touch(middle + Vector2(-90, -60), false)
	await t._frames(1)
	t._check(canvas.center.x > centre.x and canvas.center.y > centre.y, "a one-finger drag moves across the image at %s" % window_size)
	# Two fingers: spread them apart to look closer. Neither a tap nor a drag results.
	var zoom := canvas.zoom
	centre = canvas.center
	var a: Vector2 = middle + Vector2(-20, 0)
	var b: Vector2 = middle + Vector2(20, 0)
	_finger(0, a, true)
	_finger(1, b, true)
	_finger_drag(1, b, b + Vector2(30, 0))
	_finger_drag(0, a, a + Vector2(-30, 0))
	_finger(1, b + Vector2(30, 0), false)
	_finger(0, a + Vector2(-30, 0), false)
	await t._frames(1)
	t._check(canvas.zoom > zoom * 1.5 or is_equal_approx(canvas.zoom, canvas.max_zoom()), "spreading two fingers looks closer (%.2f -> %.2f) at %s" % [zoom, canvas.zoom, window_size])
	var pinched := canvas.zoom
	_finger(0, a + Vector2(-30, 0), true)
	_finger(1, b + Vector2(30, 0), true)
	_finger_drag(1, b + Vector2(30, 0), b)
	_finger_drag(0, a + Vector2(-30, 0), a)
	_finger(1, b, false)
	_finger(0, a, false)
	await t._frames(1)
	t._check(canvas.zoom < pinched, "pinching them together looks less closely at %s" % window_size)
	var fit: Vector2 = t._to_window(t._centre(view.fit_button()))
	t._touch(fit, true)
	t._touch(fit, false)
	await t._frames(1)
	t._check(is_equal_approx(canvas.zoom, 1.0), "a tap on Fit shows the whole face at %s" % window_size)
	var back: Vector2 = t._to_window(t._centre(view.close_button()))
	t._touch(back, true)
	t._touch(back, false)
	await t._frames(1)
	t._check(not view.is_open() and office.is_at_board() and object.has_focus(), "Back to desk returns to the board, focus on the photograph, at %s" % window_size)
	# Move, then a tap on the desk: the alternative to dragging.
	var move: Vector2 = t._to_window(t._centre(object.move_button()))
	t._touch(move, true)
	t._touch(move, false)
	await t._frames(1)
	var target := office.workspace.get_global_rect().position + office.workspace.size * Vector2(0.8, 0.3)
	t._touch(t._to_window(target), true)
	t._touch(t._to_window(target), false)
	await t._frames(1)
	t._check(not office.workspace.is_placing() and object.get_global_rect().has_point(target)
		and office.session.workspace.desk_entry(PHOTO).position.is_equal_approx(object.normalized_position),
		"Move then a tap places it there, and the place is recorded, at %s" % window_size)
	await t._free(office)


func _finger(index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = at
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _finger_drag(index: int, from: Vector2, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = to
	event.relative = to - from
	Input.parse_input_event(event)
	Input.flush_buffered_events()


# --- Office: page illustrations ----------------------------------------------------

func _test_reader_illustration(window_size: Vector2i) -> void:
	var office: HistorianOffice = await t._new_office(t.save_slot("visual_reader_%d" % window_size.x))
	t.root.size = window_size
	await t._frames(3)
	await t.take_out(office, MARKS)
	await t.open_board(office)
	t._click(t._to_window(t._centre(office.book_object_for(MARKS))))
	await t._frames(2)
	var reader := office.reader
	t._check(reader.is_open() and not reader.has_illustration(), "the book opens at its preface, which has no picture")
	for i in 3:
		reader.next_page()
	await t._frames(2)
	t._check(reader.current_page().id == PG_MILL and reader.has_illustration() and reader.caption_text().begins_with("Plate III"),
		"an illustrated page shows its picture and printed caption at %s" % window_size)
	await t.click_visible(reader.illustration_button())
	await t._frames(2)
	var view := office.inspection_view
	t._check(view.is_open() and view.is_picture() and not view.is_collect_shown() and view.displayed_text().contains("Plate III")
		and office.session.workspace.open_view == WorkspaceState.VIEW_BOOK and office.session.workspace.open_view_id == MARKS,
		"Look closely shows it in the inspection view, with its caption, over the page at %s" % window_size)
	var canvas := view.canvas()
	t._check(canvas.texture != null and canvas.texture.get_width() >= 2400 and canvas.max_zoom() >= 2.0,
		"the plate is high resolution, so it can be enlarged")
	await t.click_visible(view.zoom_in_button())
	t._check(canvas.zoom > 1.0, "+ looks closer at the plate")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(not view.is_open() and reader.is_open() and reader.current_page().id == PG_MILL and reader.illustration_button().has_focus(),
		"Escape goes back to the same page at %s" % window_size)
	t._check(office.session.workspace.faces().is_empty() and office.session.workspace.frames().is_empty(),
		"looking at a plate records no inspection of its own")
	await t._free(office)


# --- Office: modal isolation, arrivals, restart --------------------------------------

func _test_modal_isolation_and_arrivals() -> void:
	var office: HistorianOffice = await t._new_office(t.save_slot("visual_modal"))
	office.session.advance_day(1)
	office._render_room()
	t._check(office.session.expected_arrivals() == [EDITH, HENRY], "two visitors are expected")
	office.open_board()
	office.open_artifact(PHOTO)
	await t._frames(1)
	t._check(office.is_modal_open() and not office.is_at_desk(), "an inspection is modal")
	t._check(office.arrivals.advance(1000.0) == &"" and office.session.visitors_at_door().is_empty(),
		"no one arrives while something is being inspected")
	# The ways to turn lie under the image and the side column.
	t._click(t._centre(office.turn_left_button))
	t._click(t._centre(office.turn_right_button))
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.BOARD and not office.cabinet_view.is_open() and office.inspection_view.is_open(),
		"the ways to turn beneath do not respond")
	t._check(not office.open_cabinet() and not office.open_artifact(PHOTO) and not office.open_book(MARKS), "nothing else opens over it")
	office.inspection_view.close()
	await t._frames(1)
	var knocked: int = await t.arrive_all(office)
	t._check(knocked == 2 and office.session.is_at_door(EDITH) and office.session.is_at_door(HENRY), "back at the desk, the visitors arrive as usual")
	await t._free(office)


func _test_restart_restores_inspection() -> void:
	var slot: String = t.save_slot("visual_restart")
	var office: HistorianOffice = await t._new_office(slot)
	office.turn_to(OfficeRoom.RIGHT)
	office.open_cabinet()
	office.open_artifact(PHOTO, WorkspaceState.VIEW_CABINET)
	await t._frames(1)
	await t.click_visible(office.inspection_view.face_button(P_BACK))
	var canvas := office.inspection_view.canvas()
	canvas.zoom_at(2.5, canvas.size * Vector2(0.3, 0.7))
	canvas.frame_settled.emit()
	var frame := WorkspaceState.ViewFrame.new(canvas.zoom, canvas.center)
	await t._frames(3)
	await t._free(office)
	office = await t._new_office(slot)
	canvas = office.inspection_view.canvas()
	t._check(office.inspection_view.is_open() and office.inspection_view.artifact_id() == PHOTO and office.inspection_view.current_view_id() == P_BACK
		and absf(canvas.zoom - frame.zoom) < 0.001 and canvas.center.distance_to(frame.center) < 0.001,
		"after a restart the same face is open with the same detail in view (%s %s %.3f %s, saved %.3f %s)" % [office.inspection_view.artifact_id(),
			office.inspection_view.current_view_id(), canvas.zoom, canvas.center, frame.zoom, frame.center])
	office.inspection_view.close()
	await t._frames(1)
	t._check(office.cabinet_view.is_open(), "and it still returns to the cabinet it was opened from")
	office.cabinet_view.close()
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.RIGHT and office.return_to_chair(), "the cabinet closes onto the right wall; back to the chair")
	office.open_board()
	office.open_artifact(PHOTO)
	t._check(office.inspection_view.current_view_id() == P_BACK, "opened again later, it shows the face last looked at")
	await t._free(office)


## Wheel turns and trackpad gestures settle after a pause (InspectionCanvas's settle
## timer); every other way of framing settles as it ends. A face switch, a close, a
## reopen or a restart inside that pause must keep the frame the player made, and the
## pause must never end by saving against another face.
func _test_inspection_settle_race() -> void:
	for gesture: String in ["wheel", "magnify", "pan"]:
		for then: String in ["switch", "close", "reopen", "restart"]:
			await _settle_race(gesture, then)
	# Buttons, taps and keys settle at once: nothing is left pending to race.
	var office: HistorianOffice = await t._new_office(t.save_slot("visual_settle_button"))
	office.open_board()
	office.open_artifact(PHOTO)
	await t._frames(2)
	var view := office.inspection_view
	var canvas := view.canvas()
	await t.click_visible(view.zoom_in_button())
	t._check(not canvas.is_settle_pending() and office.session.workspace.frame_for(P_FRONT) != null
		and is_equal_approx(office.session.workspace.frame_for(P_FRONT).zoom, canvas.zoom),
		"+ records its frame as it is pressed, with nothing left to settle")
	t._key(KEY_EQUAL)
	t._check(not canvas.is_settle_pending() and is_equal_approx(office.session.workspace.frame_for(P_FRONT).zoom, canvas.zoom),
		"so does the + key")
	await t._free(office)


func _settle_race(gesture: String, then: String) -> void:
	var slot: String = t.save_slot("visual_settle_%s_%s" % [gesture, then])
	var office: HistorianOffice = await t._new_office(slot)
	office.open_board()
	office.open_artifact(PHOTO)
	await t._frames(2)
	var view := office.inspection_view
	var canvas := view.canvas()
	var what := "%s, then at once %s" % [gesture, then]
	if gesture == "pan":
		# A pan gesture only moves an enlarged image.
		await t.click_visible(view.zoom_in_button())
		await t._frames(1)
	var before := WorkspaceState.ViewFrame.new(canvas.zoom, canvas.center)
	var at: Vector2 = t._to_window(canvas.get_global_rect().get_center() + Vector2(60, 40))
	match gesture:
		"wheel":
			for i in 4:
				for pressed: bool in [true, false]:
					var turn := InputEventMouseButton.new()
					turn.button_index = MOUSE_BUTTON_WHEEL_UP
					turn.pressed = pressed
					turn.factor = 1.0
					turn.position = at
					turn.global_position = at
					t.root.push_input(turn)
		"magnify":
			var magnify := InputEventMagnifyGesture.new()
			magnify.factor = 1.8
			magnify.position = at
			t.root.push_input(magnify)
		"pan":
			var pan := InputEventPanGesture.new()
			pan.delta = Vector2(6, 4)
			pan.position = at
			t.root.push_input(pan)
	var framed := WorkspaceState.ViewFrame.new(canvas.zoom, canvas.center)
	t._check(not framed.equals(before) and canvas.is_settle_pending(), "%s: the gesture moved the image and is still settling" % what)
	match then:
		"switch":
			view.select_face(P_BACK)
		"close", "reopen":
			view.close()
		"restart":
			await t._free(office)
			office = await t._new_office(slot)
			view = office.inspection_view
			canvas = view.canvas()
	if then == "reopen":
		office.open_board()
		office.open_artifact(PHOTO)
		t._check(view.current_view_id() == P_FRONT and _near(WorkspaceState.ViewFrame.new(canvas.zoom, canvas.center), framed),
			"%s: it reopens as the player left it" % what)
	if then != "restart":
		t._check(not canvas.is_settle_pending(), "%s: nothing is left to settle" % what)
	var saved := office.session.workspace.frame_for(P_FRONT)
	t._check(saved != null and _near(saved, framed), "%s: the front's frame is recorded at once (%s)" % [what, [saved.zoom, saved.center] if saved else null])
	# Let any stale pause run out: it must not save against another face, nor undo the frame.
	await t.create_timer(InspectionCanvas.SETTLE_SECONDS + 0.2).timeout
	saved = office.session.workspace.frame_for(P_FRONT)
	t._check(saved != null and _near(saved, framed) and office.session.workspace.frame_for(P_BACK) == null,
		"%s: after the pause, the front keeps that frame and the back has none of its own (front %s, back %s)" % [what,
			[saved.zoom, saved.center] if saved else null, office.session.workspace.frame_for(P_BACK)])
	match then:
		"switch":
			view.select_face(P_FRONT)
			t._check(_near(WorkspaceState.ViewFrame.new(canvas.zoom, canvas.center), framed), "%s: back on the front, the same detail" % what)
		"restart":
			t._check(view.is_open() and view.current_view_id() == P_FRONT and _near(WorkspaceState.ViewFrame.new(canvas.zoom, canvas.center), framed),
				"%s: after the restart it opens as the player left it (%.3f %s)" % [what, canvas.zoom, canvas.center])
		_:
			view.close()
			await t._frames(1)
			office.open_board()
			office.open_artifact(PHOTO)
			t._check(_near(WorkspaceState.ViewFrame.new(canvas.zoom, canvas.center), framed), "%s: opened later, the same detail" % what)
	await t._free(office)
	# The written save holds it too.
	var written: Variant = JSON.parse_string(FileAccess.get_file_as_string(slot))
	var on_disk: Dictionary = written["workspace"]["inspections"].get(String(PHOTO), {}).get("frames", {}).get(String(P_FRONT), {}) if written is Dictionary else {}
	t._check(absf(float(on_disk.get("zoom", 0.0)) - framed.zoom) < 0.001, "%s: the save on disk holds the frame (%s)" % [what, on_disk])


## Frames the same as far as a save keeps them (four decimals).
static func _near(a: WorkspaceState.ViewFrame, b: WorkspaceState.ViewFrame) -> bool:
	return absf(a.zoom - b.zoom) < 0.001 and a.center.distance_to(b.center) < 0.001


func _test_build007_save_in_office() -> void:
	var path: String = t.save_slot("visual_build007")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(BUILD007_OPEN))
	file.close()
	var office: HistorianOffice = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.scripture_reader.is_open(), "a Build 007 save reopens its open Bible without a notice")
	await t._frames(2)
	var written: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var backup: Variant = JSON.parse_string(FileAccess.get_file_as_string(path.get_basename() + ".backup.json"))
	t._check(written is Dictionary and written["save_version"] == SaveCodec.SAVE_VERSION and written["workspace"]["inspections"] == {}
		and backup is Dictionary and backup["save_version"] == 5, "the first save writes the current version, keeping the Build 007 file as the backup")
	office.scripture_reader.close()
	office.notebook.close()
	await t._frames(1)
	t._check(office.specimen_cabinet.item_count == 1 and office.is_at_desk(), "the cabinet holds the photograph")
	await t._free(office)


# --- Office: the demonstration inquiry ---------------------------------------------

func _test_demo_inquiry_in_office() -> void:
	var office: HistorianOffice = await t._new_office(t.save_slot("visual_demo"))
	var session := office.session
	for day in 3:
		await t.advance_calendar(office)
	await t.advance_calendar(office, false, false)
	var result := office.calendar_view.text()
	t._check(session.progress.day == 5 and result.contains("small parcel") and result.contains("drop box by the door"),
		"day 5's notice says a parcel came and that it is in the drop box by the door: %s" % result)
	t._click(t._centre(office.calendar_view.close_button()))
	await t._frames(1)
	t._check(office.drop_box.badge_text() == "Post" and office.specimen_cabinet.badge_text().is_empty()
		and office.turn_right_button.badge_text().is_empty(), "the drop box shows post; the cabinet says nothing yet")
	await t.fetch_post(office)
	t._check(office.specimen_cabinet.badge_text() == "New" and office.specimen_cabinet.item_count == 2
		and office.turn_right_button.badge_text() == "New", "the cabinet, and the way to its wall, show something new")
	# Earlier visitors are not seen today; Mabel Hurst is.
	await t.arrive_all(office)
	await t.answer_and_invite(office, MABEL)
	t._check(office.visitor_view.is_open() and office.visitor_view.case_id() == MABEL, "Mabel Hurst is seated with her question")
	await t.click_visible(office.visitor_view.primary_button())
	await t._frames(2)
	await t.click_visible(office.visitor_view.close_button())
	await t._frames(2)
	t._check(session.is_open(MABEL), "her inquiry is taken on")
	session.select_case(MABEL)
	await t.go_to(office, office.specimen_cabinet)
	t._click(t._centre(office.specimen_cabinet))
	await t._frames(1)
	t._check(office.cabinet_view.displayed_text().contains("New: Wooden token"), "the token is marked new in the cabinet")
	await t.click_visible(office.cabinet_view.look_button(TOKEN))
	await t._frames(1)
	var view := office.inspection_view
	t._check(view.current_view_id() == T_FRONT and view.is_collect_shown() and not view.collect_button().button_pressed
		and view.inquiry_text().contains("Grandmother's Token") and session.findings(MABEL).evidence.is_empty(),
		"inspecting offers to add the face to the selected inquiry, and adds nothing by itself")
	t._check(not session.is_unread(TOKEN) and office.specimen_cabinet.badge_text().is_empty(), "once looked at, the token is no longer new")
	await t.click_visible(view.collect_button())
	t._check(session.findings(MABEL).evidence == [T_FRONT] and view.collect_button().button_pressed and view.collect_button().text == InspectionView.COLLECTED_TEXT,
		"Add this face to findings adds the front")
	await t.click_visible(view.face_button(T_BACK))
	t._check(view.is_collect_shown() and not view.collect_button().button_pressed, "the back is a separate face, not collected")
	await t.click_visible(view.close_button())
	office.cabinet_view.close()
	await t._frames(1)
	await t.back_to_chair(office)
	# A rival answer first: the family story.
	office.open_board()
	office.open_book(MARKS)
	office.reader.next_page()
	await t._frames(1)
	await t.click_visible(office.reader.get_node("%CollectButton"))
	office.reader.close()
	t._check(session.findings(MABEL).evidence == [T_FRONT, PG_CARRIERS], "the carriers' page is added too")
	# The notebook (from the board's header) shows the face with its picture; "Look again" reopens it there.
	t._click(t._centre(office.board.notebook_button()))
	await t._frames(2)
	var summary := office.notebook.summary_for(MABEL)
	t._check(summary != null and summary.displayed_text().contains("Wooden token: Front") and summary.look_button(T_FRONT) != null
		and not summary.displayed_text().contains("Place"), "the notebook lists the face by its artifact and label, and asks for no place")
	if summary:
		await t.click_visible(summary.look_button(T_FRONT))
		await t._frames(1)
		t._check(view.is_open() and view.current_view_id() == T_FRONT and session.workspace.open_view_from == WorkspaceState.VIEW_NOTEBOOK,
			"Look again opens the token at that face, from the notebook")
		await t.click_visible(view.close_button())
		await t._frames(1)
		t._check(office.notebook.is_open(), "and returns to the notebook")
	office.notebook.close()
	await t._frames(1)
	await t.call_back(office, MABEL)
	var consultation := office.visitor_view.summary()
	t._check(consultation.displayed_text().contains("Wooden token: Front") and consultation.look_button(T_FRONT) == null
		and consultation.remove_button(T_FRONT) == null, "the consultation shows the face read-only")
	await t.click_visible(office.visitor_view.primary_button())
	await t._frames(2)
	t._check(session.is_open(MABEL) and session.findings(MABEL).evidence == [T_FRONT, PG_CARRIERS]
		and office.visitor_view.note_text().contains("findings are unchanged"), "the family story is turned down; nothing is lost")
	await t.click_visible(office.visitor_view.close_button())
	await t._frames(2)
	t._click(t._centre(office.notebook_button))
	await t._frames(2)
	await t.click_visible(office.notebook.summary_for(MABEL).remove_button(PG_CARRIERS))
	office.notebook.close()
	office.open_board()
	office.open_book(MARKS)
	for i in 6:
		if office.reader.current_page().id == PG_MILL:
			break
		office.reader.next_page()
	await t._frames(1)
	await t.click_visible(office.reader.get_node("%CollectButton"))
	office.reader.close()
	await t._frames(1)
	await t.call_back(office, MABEL)
	await t.click_visible(office.visitor_view.primary_button())
	await t._frames(2)
	t._check(session.is_resolved(MABEL) and office.visitor_view.dialogue_text().contains("mill at Northfold"),
		"the token's face and the mill's page resolve it")
	# Resolved, it is kept in the notebook's archive, where its face can still be looked at.
	await t.click_visible(office.visitor_view.close_button())
	await t._frames(2)
	t._click(t._centre(office.notebook_button))
	await t._frames(2)
	t._check(office.notebook.summary_for(MABEL) == null and not office.notebook.displayed_text().contains("Grandmother's Token"),
		"the resolved inquiry leaves the working list")
	await t.click_visible(office.notebook.archive_button())
	await t._frames(1)
	summary = office.notebook.summary_for(MABEL)
	t._check(office.notebook.is_showing_archive() and summary != null and summary.look_button(T_FRONT) != null and summary.remove_button(T_FRONT) == null,
		"in the archive its findings keep Look again, read-only")
	if summary:
		await t.click_visible(summary.look_button(T_FRONT))
		await t._frames(1)
		t._check(view.is_open() and view.current_view_id() == T_FRONT and not view.is_collect_shown(),
			"Look again from the archive opens the face, with nothing to add to")
		await t.click_visible(view.close_button())
		await t._frames(1)
		t._check(office.notebook.is_open() and office.notebook.is_showing_archive() and office.notebook.summary_for(MABEL) != null,
			"and closing it returns to the archive, not the working list")
	t._check(session.is_resolved(MABEL) and session.findings(MABEL).evidence == [T_FRONT, PG_MILL], "revisiting changes nothing")
	await t._free(office)


func _test_single_artifact_override() -> void:
	var office: HistorianOffice = load(t.OFFICE_SCENE).instantiate()
	office.artifact_path = "res://tests/fixtures/artifact_test_card.json"
	office.save_path = HistorianOffice.DEFAULT_SAVE_PATH
	t.root.size = t.BASE_SIZE
	t.root.add_child(office)
	await t._frames(3)
	t._check(office.artifact_ids() == [&"artifact_test_card"] and office.session.stored_resources(CABINET) == [&"artifact_test_card"]
		and office.save_status_text().begins_with("Not saving"), "--artifact= loads that one artifact into the cabinet, without saving")
	t._check(office.turn_to(OfficeRoom.RIGHT) and office.open_cabinet() and office.cabinet_view.look_button(&"artifact_test_card") != null,
		"and it can be inspected at once")
	await t._free(office)


# --- Helpers -----------------------------------------------------------------------

func _day5_session() -> GameSession:
	var session := GameSession.new(_library)
	for day in [1, 2, 3, 4]:
		session.advance_day(day)
	t.collect_post(session)
	return session


func _round_trip(session: GameSession) -> GameSession:
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(SaveCodec.encode(session))), _library)
	if not decoded.is_ok():
		t._check(false, "round trip decodes: %s" % "; ".join(decoded.errors))
		return null
	return GameSession.new(_library, decoded.progress, decoded.workspace)


func _event(event_id: StringName) -> EventData:
	for event in _library.events:
		if event.id == event_id:
			return event
	return null


## The whole image is within the canvas (fitted).
func _fits(canvas: InspectionCanvas) -> bool:
	return Rect2(Vector2.ZERO, canvas.size).grow(1.0).encloses(canvas.image_rect())
