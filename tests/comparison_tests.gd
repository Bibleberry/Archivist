class_name ComparisonTests
extends RefCounted
## Build 009 (the comparative workspace): two sources side by side, each pane with its
## own place, through the production views embedded in ComparisonView. Rules (what a
## pane may show, what showing records, that ordinary places never move), save
## version 7 with the migration of real Build 008 saves, and the office: the board's
## Compare and "Compare" in each view opened from the board, every kind of source and
## mixed pairs, the same source twice, replacing, enlarging, closing and reopening,
## restarting, focus and keys, collecting from both panes, switching inquiries,
## completed inquiries, the notebook's archive, pending gestures and visitors. Since the
## Build 012 acceptance correction a comparison holds only what lies on the desk, so
## these tests take their sources to the desk first (DeskComparisonTests covers that
## rule itself). Office checks use real clicks, keys and synthetic touch at the base
## size and in phone landscape; they cannot prove how it looks or feels on a device.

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
const HANDBOOK := &"book_demo_herodian_handbook"
const P_DIVISION := &"page_demo_herods_division"
const BIBLE := &"book_asv_1901"
const VALLEY := &"map_demo_valley"
const PALESTINE := &"map_demo_herodian_palestine"
const FORD := &"loc_demo_north_ford"
const MABEL := &"case_demo_grandmothers_token"
const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"
const ARTHUR := &"case_demo_road_from_egypt"
const MT_2_1 := &"asv_matthew_2_1"
const MT_2_22 := &"asv_matthew_2_22"
const MT_2_22_23 := &"asv_matthew_2_22-23"
const LK_2_39 := &"asv_luke_2_39"
const OPEN_TOKEN := "res://tests/fixtures/save_build008_open_token.json"
const COMPLETED_ARCHIVE := "res://tests/fixtures/save_build008_completed_archive.json"
const OLDER_SAVES: PackedStringArray = [
	"res://tests/fixtures/save_build003_in_progress.json",
	"res://tests/fixtures/save_build004_two_open.json",
	"res://tests/fixtures/save_build005_door_and_open.json",
	"res://tests/fixtures/save_build006_open_inquiry.json",
	"res://tests/fixtures/save_build007_open_inquiry.json",
	"res://tests/fixtures/save_build007_day6.json",
	OPEN_TOKEN,
	COMPLETED_ARCHIVE,
]
const PLAYTEST := "res://tests/fixtures/playtest_build009.json"
const PHONE_LANDSCAPE := Vector2i(800, 360)
## Every source the comparisons below use, taken to the desk.
const DESK_SOURCES: Array[StringName] = [TOKEN, PHOTO, MARKS, HANDBOOK, BIBLE]
const BOOK := WorkspaceState.VIEW_BOOK
const ARTIFACT := WorkspaceState.VIEW_ARTIFACT
const MAP := WorkspaceState.VIEW_MAP

var t
var _library: LibraryLoader.Result


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(t.LIBRARY)
	_test_what_can_be_compared()
	_test_panes_keep_their_own_places()
	_test_encounters_and_collecting()
	_test_opening_rules()
	_test_save_version7()
	_test_migration_of_build008_saves()
	_test_playtest_fixture()
	for size: Vector2i in [t.BASE_SIZE, PHONE_LANDSCAPE]:
		await _test_photograph_beside_plate(size)
		await _test_front_beside_back(size)
		await _test_scripture_beside_text(size)
	await _test_map_is_not_compared()
	await _test_keys_and_focus()
	await _test_isolation_and_visitors()
	await _test_close_reopen_restart()
	await _test_collecting_and_switching_in_office()
	await _test_no_inquiry_and_completed()
	await _test_archive_return()
	await _test_pending_gestures()
	await _test_build008_save_in_office()


# --- Rules ---------------------------------------------------------------------------------

func _test_what_can_be_compared() -> void:
	var early := GameSession.new(_library)
	for id: StringName in [PHOTO, MARKS]:
		early.retrieve_to_desk(id)
	var offered := early.comparable_resources()
	var expected: Array[StringName] = []
	for book in _library.books:
		if early.is_on_desk(book.id):
			expected.append(book.id)
	for artifact in _library.artifacts:
		if early.is_on_desk(artifact.id):
			expected.append(artifact.id)
	t._check(offered == expected and offered.has(PHOTO) and offered.has(MARKS) and not offered.has(VALLEY) and not offered.has(TOKEN),
		"the comparison offers exactly what lies on the desk, books before artifacts; never the wall map; the token has not come (%s)" % str(offered))
	t._check(not early.compare_source(0, TOKEN) and early.compared(0) == null, "a source that is not available cannot be put in a pane")
	t._check(not early.compare_source(2, PHOTO) and not early.compare_source(-1, PHOTO) and not early.compare_source(0, &"book_demo_nothing")
		and early.compared(0) == null and early.compared(1) == null, "nor an unknown source, nor a pane that does not exist")
	var day5 := _day5_session(false)
	t._check(day5.is_available(TOKEN) and not day5.can_compare(TOKEN), "once delivered, the token is not comparable from the cabinet")
	day5.retrieve_to_desk(TOKEN)
	t._check(day5.comparable_resources().has(TOKEN) and day5.can_compare(TOKEN), "taken to the desk, it can be compared")


func _test_panes_keep_their_own_places() -> void:
	var session := _day5_session()
	session.record_page_viewed(MARKS, PG_FERRY)
	session.record_face_viewed(TOKEN, T_FRONT)
	session.record_frame(T_FRONT, 3.0, Vector2(0.4, 0.6))
	session.record_scripture_viewed(BIBLE, MT_2_1)
	session.inspect_pin(VALLEY, FORD)
	var ordinary := _ordinary_places(session)
	# A source newly put in a pane starts where ordinary reading left it.
	t._check(session.compare_source(0, MARKS) and session.compared(0).kind == BOOK and session.compared(0).at == PG_FERRY,
		"a book opens in a pane at its bookmark")
	t._check(session.compare_source(1, MARKS) and session.compared(1).at == PG_FERRY, "the same book may be in both panes")
	session.compare_move(1, PG_MILL)
	t._check(session.compared(0).at == PG_FERRY and session.compared(1).at == PG_MILL,
		"different pages of the same book: each pane keeps its own page")
	t._check(_ordinary_places(session) == ordinary, "turning pages in a pane never moves the book's bookmark")
	session.compare_source(0, TOKEN)
	session.compare_source(1, TOKEN)
	t._check(session.compared(0).at == T_FRONT and session.compared(0).frames.has(T_FRONT)
		and session.compared(0).frames[T_FRONT].equals(WorkspaceState.ViewFrame.new(3.0, Vector2(0.4, 0.6))),
		"an artifact opens in a pane at its last face, framed as ordinary inspection left it")
	session.compare_move(1, T_BACK)
	session.compare_frame(1, T_BACK, 5.0, Vector2(0.2, 0.3))
	session.compare_frame(0, T_FRONT, 2.0, Vector2(0.5, 0.5))
	t._check(session.compared(0).at == T_FRONT and session.compared(1).at == T_BACK
		and session.compared(0).frames[T_FRONT].zoom == 2.0 and session.compared(1).frames[T_BACK].zoom == 5.0
		and not session.compared(0).frames.has(T_BACK), "front beside back of the same artifact: each pane has its own face and frames")
	t._check(_ordinary_places(session) == ordinary and session.face_to_show(TOKEN) == T_FRONT and session.workspace.frame_for(T_BACK) == null,
		"the ordinary face and frames are untouched")
	t._check(not session.compare_frame(1, P_FRONT, 2.0, Vector2(0.5, 0.5)) and not session.compared(1).frames.has(P_FRONT),
		"a frame for a face of another artifact is refused")
	session.compare_source(0, BIBLE)
	t._check(session.compared(0).at == MT_2_1, "the Bible opens in a pane at its reading position")
	session.compare_move(0, MT_2_22)
	t._check(not session.compare_source(1, VALLEY) and session.compared(1).resource_id == TOKEN,
		"the wall map is never put in a pane: it cannot lie on the desk")
	t._check(_ordinary_places(session) == ordinary and session.workspace.pin_for(VALLEY) == FORD
		and session.workspace.last_location() == {"map_id": VALLEY, "pin_id": FORD},
		"reading the Bible in a pane moves neither the Bible's place nor the map's (nor the wall map)")
	# Replacing one pane leaves the other exactly as it was.
	var left := session.compared(0)
	session.compare_source(1, PHOTO)
	t._check(session.compared(0).equals(left) and session.compared(1).resource_id == PHOTO, "replacing one pane leaves the other as it was")
	# Fresh sources start at the beginning.
	var fresh := _day5_session()
	fresh.compare_source(0, HANDBOOK if fresh.is_available(HANDBOOK) else MARKS)
	var first: BookData = _library.book(fresh.compared(0).resource_id)
	t._check(fresh.compared(0).at == first.pages[0].id, "a book never read opens at its first page")
	fresh.compare_source(1, BIBLE)
	t._check(fresh.compared(1).at == ScriptureCorpus.make_id(_library.book(BIBLE).scripture.books[0].key, 1, 1), "the Bible never read opens at its beginning")


func _test_encounters_and_collecting() -> void:
	var session := _day5_session()
	t.take_on(session, MABEL)
	t._check(not session.progress.encountered_evidence.has(PG_MILL) and not session.can_collect(MABEL, PG_MILL),
		"a page never shown cannot be collected")
	session.compare_source(0, MARKS)
	t._check(session.progress.encountered_evidence.has(PG_READER) and not session.progress.encountered_evidence.has(PG_MILL),
		"a pane records only what it shows: the first page, not the plate further on")
	session.compare_move(0, PG_MILL)
	t._check(session.progress.encountered_evidence.has(PG_MILL) and session.collect_evidence(MABEL, PG_MILL),
		"a page shown in a pane is encountered, and can be collected like any other")
	session.compare_source(1, TOKEN)
	t._check(session.progress.encountered_evidence.has(T_FRONT) and not session.progress.encountered_evidence.has(T_BACK),
		"an artifact in a pane records the face shown, not the other")
	t._check(session.findings(MABEL).evidence == [PG_MILL], "showing is not collecting")
	t._check(not session.compare_source(1, PALESTINE) and not session.progress.encountered_resources.has(PALESTINE),
		"a map is not shown in a pane, so nothing on it is recorded")
	session.compare_source(1, BIBLE)
	session.compare_move(1, LK_2_39)
	t._check(session.has_read_chapter(_library.book(BIBLE).scripture.resolve(LK_2_39)), "a chapter read in a pane is read")
	t._check(not session.compare_move(1, &"asv_luke_99_1") and session.compared(1).at == LK_2_39
		and not session.compare_move(1, MT_2_22_23) and not session.compare_move(0, &"page_demo_nothing"),
		"a pane cannot be moved somewhere not in its source (a range, an unknown chapter or page)")


func _test_opening_rules() -> void:
	var session := _day5_session()
	t._check(not session.open_comparison_view() and session.workspace.open_view == WorkspaceState.VIEW_NONE,
		"the comparison does not open over the chair: it is done at the board")
	t._check(session.turn_to(OfficeRoom.BOARD) and session.open_comparison_view() and session.workspace.open_view == WorkspaceState.VIEW_COMPARE
		and session.workspace.comparison_back_view == WorkspaceState.VIEW_NONE, "the comparison opens at the board")
	session.set_open_view(WorkspaceState.VIEW_NONE)
	t._check(session.workspace.comparison_back_view == WorkspaceState.VIEW_NONE and session.workspace.comparison_back_id == &"",
		"closing it forgets where it was opened from")
	t._check(session.open_comparison_view(ARTIFACT, PHOTO, WorkspaceState.VIEW_NONE) and session.workspace.comparison_back_id == PHOTO,
		"from an inspection of something on the desk, opened at the board")
	session.set_open_view(WorkspaceState.VIEW_NONE)
	session.turn_to(OfficeRoom.DESK)
	t._check(session.turn_to(OfficeRoom.RIGHT) and not session.open_comparison_view(ARTIFACT, PHOTO, WorkspaceState.VIEW_CABINET)
		and session.workspace.open_view == WorkspaceState.VIEW_NONE, "never from an inspection opened at the cabinet, even facing its wall")
	session.turn_to(OfficeRoom.DESK)
	session.turn_to(OfficeRoom.BOARD)
	t._check(not session.open_comparison_view(ARTIFACT, PHOTO, WorkspaceState.VIEW_SHELF) and not session.open_comparison_view(BOOK, &"book_demo_nothing")
		and not session.open_comparison_view(&"telephone") and not session.open_comparison_view(MAP, VALLEY)
		and session.workspace.open_view == WorkspaceState.VIEW_NONE, "never from a view it could not return to, nor from the map")
	var seated := _day5_session()
	seated.announce_arrival(EDITH)
	seated.seat_visitor(EDITH)
	t._check(not seated.open_comparison_view() and seated.workspace.open_view != WorkspaceState.VIEW_COMPARE,
		"not while a visitor is seated across the desk")
	var free_session := GameSession.new(_library)
	free_session.retrieve_to_desk(PHOTO)
	free_session.turn_to(OfficeRoom.BOARD)
	t._check(free_session.open_case_ids().is_empty() and free_session.open_comparison_view() and free_session.compare_source(0, PHOTO),
		"comparing needs no inquiry")


func _test_save_version7() -> void:
	var session := _day5_session()
	session.record_frame(P_FRONT, 2.0, Vector2(0.5, 0.5))
	session.compare_source(0, TOKEN)
	session.compare_move(0, T_BACK)
	session.compare_frame(0, T_BACK, 4.0, Vector2(0.25, 0.75))
	session.compare_source(1, MARKS)
	session.compare_move(1, PG_MILL)
	session.turn_to(OfficeRoom.BOARD)
	session.open_comparison_view(BOOK, MARKS, WorkspaceState.VIEW_NONE)
	var encoded := SaveCodec.encode(session)
	t._check(encoded["save_version"] == SaveCodec.SAVE_VERSION and SaveCodec.SAVE_VERSION >= 8, "this build writes save version 8 (Build 010) or later")
	var comparison: Dictionary = encoded["workspace"]["comparison"]
	t._check(comparison == {
		"panes": [
			{"kind": "artifact", "id": String(TOKEN), "at": String(T_BACK), "frames": {String(T_BACK): {"zoom": 4.0, "x": 0.25, "y": 0.75}}},
			{"kind": "book", "id": String(MARKS), "at": String(PG_MILL), "frames": {}},
		],
		"back": {"kind": "book", "id": String(MARKS), "from": ""},
	} and encoded["workspace"]["open_view"] == {"kind": "compare", "id": "", "from": ""},
		"the save holds both panes (kind, source, place, frames) and where closing returns: %s" % JSON.stringify(comparison))
	var text := JSON.stringify(encoded)
	t._check(JSON.stringify(SaveCodec.encode(session)) == text, "encoding is deterministic")
	var restored := _round_trip(session)
	t._check(restored != null and restored.compared(0).equals(session.compared(0)) and restored.compared(1).equals(session.compared(1))
		and restored.workspace.comparison_back_view == BOOK and restored.workspace.comparison_back_id == MARKS
		and JSON.stringify(SaveCodec.encode(restored)) == text, "the pair and the way back come back exactly")
	var empty := _round_trip(_day5_session())
	t._check(empty != null and empty.compared(0) == null and empty.compared(1) == null, "with nothing compared, both panes stay empty")
	var damaged := {
		"no comparison": func(d: Dictionary) -> void: d["workspace"].erase("comparison"),
		"three panes": func(d: Dictionary) -> void: d["workspace"]["comparison"]["panes"].append(null),
		"a pane that is not an object": func(d: Dictionary) -> void: d["workspace"]["comparison"]["panes"][1] = "book",
		"a pane missing its place": func(d: Dictionary) -> void: d["workspace"]["comparison"]["panes"][1].erase("at"),
		"a pane with an extra key": func(d: Dictionary) -> void: d["workspace"]["comparison"]["panes"][1]["page"] = 2,
		"a pane of the wrong kind": func(d: Dictionary) -> void: d["workspace"]["comparison"]["panes"][1]["kind"] = "map",
		"a pane of an unknown source": func(d: Dictionary) -> void: d["workspace"]["comparison"]["panes"][1]["id"] = "book_demo_nothing",
		"a page of another book": func(d: Dictionary) -> void: d["workspace"]["comparison"]["panes"][1]["at"] = String(P_DIVISION),
		"a page never viewed": func(d: Dictionary) -> void:
			d["progress"]["encountered_evidence"].erase(String(PG_MILL))
			d["workspace"]["comparison"]["panes"][1]["at"] = String(PG_MILL),
		"a face never looked at": func(d: Dictionary) -> void: d["progress"]["encountered_evidence"].erase(String(T_BACK)),
		"frames on a book's pane": func(d: Dictionary) -> void: d["workspace"]["comparison"]["panes"][1]["frames"] = {String(T_BACK): {"zoom": 2.0, "x": 0.5, "y": 0.5}},
		"a frame out of range": func(d: Dictionary) -> void: d["workspace"]["comparison"]["panes"][0]["frames"][String(T_BACK)]["zoom"] = 0.25,
		"a frame of another artifact's face": func(d: Dictionary) -> void: d["workspace"]["comparison"]["panes"][0]["frames"] = {String(P_FRONT): {"zoom": 2.0, "x": 0.5, "y": 0.5}},
		"an artifact that has not arrived": func(d: Dictionary) -> void: d["progress"]["available_resources"].erase(String(TOKEN)),
		"a way back while the comparison is closed": func(d: Dictionary) -> void: d["workspace"]["open_view"] = {"kind": "", "id": "", "from": ""},
		"a way back to a book with an unknown origin": func(d: Dictionary) -> void: d["workspace"]["comparison"]["back"]["from"] = "telephone",
		"a way back of an unknown kind": func(d: Dictionary) -> void: d["workspace"]["comparison"]["back"]["kind"] = "telephone",
		"a comparison open with an id": func(d: Dictionary) -> void: d["workspace"]["open_view"]["id"] = String(MARKS),
		"a way back missing a key": func(d: Dictionary) -> void: d["workspace"]["comparison"]["back"].erase("from"),
	}
	for name: String in damaged:
		var data: Dictionary = JSON.parse_string(text)
		(damaged[name] as Callable).call(data)
		t._check(SaveCodec.decode(data, _library).status == SaveCodec.Status.INVALID, "a save with %s is refused as invalid" % name)
	var verse := _day5_session()
	verse.compare_source(0, BIBLE)
	verse.compare_move(0, MT_2_22)
	var verse_text := JSON.stringify(SaveCodec.encode(verse))
	for bad: String in ["asv_matthew_2_22-23", "asv_matthew_99_1", "asv_matthew_2"]:
		var data: Dictionary = JSON.parse_string(verse_text)
		data["workspace"]["comparison"]["panes"][0]["at"] = bad
		t._check(SaveCodec.decode(data, _library).status == SaveCodec.Status.INVALID, "a Bible pane at \"%s\" is refused" % bad)
	var unread: Dictionary = JSON.parse_string(verse_text)
	unread["workspace"]["comparison"]["panes"][0]["at"] = "asv_luke_2_39"
	t._check(SaveCodec.decode(unread, _library).status == SaveCodec.Status.INVALID, "a Bible pane at a chapter never read is refused")
	var newer: Dictionary = JSON.parse_string(text)
	newer["save_version"] = SaveCodec.SAVE_VERSION + 1
	t._check(SaveCodec.decode(newer, _library).status == SaveCodec.Status.NEWER_VERSION, "a save from a newer build is refused, not migrated")


func _test_migration_of_build008_saves() -> void:
	for path: String in [OPEN_TOKEN, COMPLETED_ARCHIVE]:
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		t._check(raw is Dictionary and raw["save_version"] == 6 and raw["content_version"] == "demo-6" and raw["workspace"].has("inspections")
			and not raw["workspace"].has("comparison"), "%s is a real Build 008 save, written by the version 6 encoder" % path.get_file())
		if not raw is Dictionary:
			continue
		var original := JSON.stringify(raw)
		var migrated := SaveCodec.migrate_v6(raw)
		var expected: Dictionary = JSON.parse_string(original)
		expected["save_version"] = 7
		expected["workspace"]["comparison"] = {"panes": [null, null], "back": {"kind": "", "id": "", "from": ""}}
		t._check(JSON.stringify(raw) == original and JSON.stringify(SaveCodec.migrate_v6(raw)) == JSON.stringify(migrated)
			and migrated == expected, "%s: migration to version 7 is pure and deterministic, and adds only an empty comparison" % path.get_file())
		var decoded := SaveCodec.decode(raw, _library)
		t._check(decoded.is_ok() and decoded.migrated_from == 6, "%s decodes as a version 6 save: %s" % [path.get_file(), "; ".join(decoded.errors)])
		if not decoded.is_ok():
			continue
		var session := GameSession.new(_library, decoded.progress, decoded.workspace)
		var again: Dictionary = t.without_build014(SaveCodec.encode(session))
		t.before_travel(again, JSON.parse_string(original)["content_version"])
		again["workspace"].erase("comparison")
		again["save_version"] = 6
		# Version 8 (Build 010) adds the desk drawers; none has been opened.
		again["content_version"] = "demo-6"
		var opened: Array = again["progress"]["opened_drawers"]
		again["progress"].erase("unlocked_drawers")
		again["progress"].erase("opened_drawers")
		again["progress"].erase("phase")  # Build 013
		# Version 9 (Build 011) adds the way the player faces.
		again["workspace"].erase("facing")
		t._check(JSON.parse_string(JSON.stringify(again)) == JSON.parse_string(original)
			and opened.is_empty(), "%s: everything is kept exactly, and nothing is newly encountered, collected or opened" % path.get_file())
		t._check(session.compared(0) == null and session.compared(1) == null and session.workspace.comparison_back_view == WorkspaceState.VIEW_NONE,
			"%s: nothing is in either pane" % path.get_file())
	for path in OLDER_SAVES:
		var decoded := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(path)), _library)
		t._check(decoded.is_ok() and decoded.migrated_from < 7 and decoded.workspace.compared(0) == null and decoded.workspace.compared(1) == null,
			"%s migrates to version 7 with nothing compared: %s" % [path.get_file(), "; ".join(decoded.errors)])
	var open := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(OPEN_TOKEN)), _library)
	if open.is_ok():
		var session := GameSession.new(_library, open.progress, open.workspace)
		t._check(session.progress.day == 6 and session.is_resolved(EDITH) and session.is_open(ARTHUR) and session.is_open(MABEL)
			and session.findings(MABEL).evidence == [T_FRONT] and session.findings(ARTHUR).evidence == [MT_2_22_23]
			and session.workspace.open_view == ARTIFACT and session.workspace.open_view_id == TOKEN
			and session.workspace.open_view_from == WorkspaceState.VIEW_CABINET and session.is_at_door(HENRY)
			and session.is_on_desk(BIBLE) and session.is_on_desk(TOKEN) and not session.workspace.frames().is_empty(),
			"Build 008, day 6: inquiries, findings, the open inspection, its frames, the desk and the visitor at the door are kept")


## The Build 009 playtest save (tools/make_playtest_build009.gd) is a valid current
## save with the sources at hand and nothing done for the player.
func _test_playtest_fixture() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLAYTEST))
	var decoded := SaveCodec.decode(raw, _library) if raw is Dictionary else null
	t._check(decoded != null and decoded.is_ok() and decoded.migrated_from == 7, "the Build 009 playtest save is a valid version 7 save, migrated to the current version")
	if decoded == null or not decoded.is_ok():
		return
	var session := GameSession.new(_library, decoded.progress, decoded.workspace)
	t._check(session.progress.day == 5 and session.open_case_ids() == [ARTHUR, MABEL] and session.is_available(TOKEN)
		and session.is_available(PHOTO) and session.is_available(BIBLE) and session.is_available(HANDBOOK) and session.is_available(MARKS)
		and session.is_available(VALLEY) and session.is_available(PALESTINE),
		"it is day 5 with two inquiries open and every source of the four comparisons available")
	var offered := session.comparable_resources()
	t._check(offered.all(func(id: StringName) -> bool: return session.is_on_desk(id)) and not offered.has(VALLEY),
		"only what lies on its desk can be compared (%s)" % str(offered))
	t._check(session.findings(ARTHUR).evidence.is_empty() and session.findings(MABEL).evidence.is_empty()
		and session.progress.encountered_evidence.is_empty() and session.progress.encountered_scripture.is_empty()
		and session.compared(0) == null and session.compared(1) == null and session.progress.resolved_cases.is_empty(),
		"nothing is read, looked at, collected, compared or resolved for the player")


# --- Office: the four comparisons, with mouse and touch ---------------------------------

## The board's Compare opens an empty comparison; the photograph goes in the left
## pane and the book of marks in the right, turned to its plate, which is enlarged in its
## pane while the photograph stays in view; the pane is then enlarged and restored.
func _test_photograph_beside_plate(window_size: Vector2i) -> void:
	var office: HistorianOffice = await t._new_office(t.save_slot("compare_plate_%d" % window_size.x))
	t.root.size = window_size
	await t._frames(3)
	await t.lay_on_desk(office, [PHOTO, MARKS])
	await t.open_board(office)
	var cv := office.comparison_view
	t._click(t._to_window(t._centre(office.board.compare_button())))
	await t._frames(2)
	t._check(cv.is_open() and not office.is_at_board() and office.session.workspace.open_view == WorkspaceState.VIEW_COMPARE,
		"the board's Compare opens the comparison at %s" % window_size)
	t._check(cv.showing(0) == ComparisonView.SHOWING_CHOOSER and cv.showing(1) == ComparisonView.SHOWING_CHOOSER,
		"the first time, both panes offer a choice of source")
	var titles := cv.chooser_titles(0)
	t._check(titles.has(_library.artifact(PHOTO).title) and titles.has(_library.book(MARKS).title)
		and not titles.has(_library.book(HANDBOOK).title) and titles.size() == office.session.comparable_resources().size(),
		"the chooser lists only what lies on the desk, by title (%s)" % ", ".join(titles))
	await t.click_visible(cv.chooser_button(0, PHOTO))
	await t._frames(2)
	# The right pane by touch.
	var choice := cv.chooser_button(1, MARKS)
	(choice.get_parent().get_parent().get_parent() as ScrollContainer).ensure_control_visible(choice)
	await t._frames(2)
	_tap(t._to_window(t._centre(choice)))
	await t._frames(2)
	t._check(cv.showing(0) == ARTIFACT and cv.inspection_view(0).artifact_id() == PHOTO and cv.showing(1) == BOOK
		and cv.book_reader(1).current_page().id == PG_READER, "the photograph is on the left (mouse), the book of marks on the right (touch)")
	t._check(_both_visible(cv), "both panes are visible side by side, within the window at %s" % window_size)
	var next := cv.book_reader(1).get_node("%NextButton") as Button
	for i in 3:
		await t.click_visible(next)
	t._check(cv.book_reader(1).current_page().id == PG_MILL and office.session.compared(1).at == PG_MILL
		and office.session.workspace.page_for(MARKS) != PG_MILL, "the right pane turns to the plate; the book's own bookmark does not move")
	t._check(cv.inspection_view(0).is_open() and cv.inspection_view(0).current_view_id() == P_FRONT, "the photograph is unchanged meanwhile")
	await t.click_visible(cv.book_reader(1).illustration_button())
	t._check(cv.is_picture(1) and cv.inspection_view(1).is_open() and cv.inspection_view(1).is_picture() and not cv.book_reader(1).visible
		and cv.inspection_view(0).is_open() and _both_visible(cv), "the plate is looked at closely within its pane, the photograph still beside it")
	var plate := cv.inspection_view(1).canvas()
	await t.click_visible(cv.inspection_view(1).zoom_in_button())
	await t.click_visible(cv.inspection_view(1).zoom_in_button())
	t._check(plate.zoom > 1.5 and office.session.compared(1).frames.is_empty(), "the plate can be enlarged; it is a page, so no frame is kept")
	await t.click_visible(cv.inspection_view(1).close_button())
	t._check(not cv.is_picture(1) and cv.book_reader(1).visible and cv.book_reader(1).current_page().id == PG_MILL, "\"Back to page\" returns to the plate's page")
	# Enlarge the photograph's pane to look at small detail; the book waits as it was.
	await t.click_visible(cv.enlarge_button(0))
	await t._frames(2)
	var whole := cv.pane_control(0).get_global_rect()
	t._check(cv.enlarged_pane() == 0 and not cv.pane_control(1).visible and whole.size.x > cv.get_global_rect().size.x * 0.9,
		"\"Enlarge\" gives the left pane the whole width")
	await t.click_visible(cv.inspection_view(0).zoom_in_button())
	await t.click_visible(cv.enlarge_button(0))
	await t._frames(2)
	t._check(cv.enlarged_pane() == -1 and _both_visible(cv) and cv.book_reader(1).current_page().id == PG_MILL
		and cv.inspection_view(0).canvas().zoom > 1.0, "\"Back to both\" shows the pair again, the book still at its plate and the photograph as enlarged")
	t._check(cv.enlarge_button(0).text == "Enlarge" and cv.side_text(0) == "Left" and cv.side_text(1) == "Right", "the panes are labelled plainly")
	await t.click_visible(cv.close_button())
	t._check(not cv.is_open() and office.is_at_board() and office.session.workspace.open_view == WorkspaceState.VIEW_NONE,
		"closing a comparison opened at the board returns to the board")
	await t._free(office)


## Front beside back: "Compare" in an inspection opened from the board puts the token in
## the left pane; the right pane shows it again and is turned over. Faces and frames are
## each pane's own.
func _test_front_beside_back(window_size: Vector2i) -> void:
	var session := _day5_session()
	t.take_on(session, MABEL)
	var office: HistorianOffice = await _office_with(session, "compare_token_%d" % window_size.x)
	t.root.size = window_size
	await t._frames(3)
	await t.open_board(office)
	office.open_artifact(TOKEN)
	await t._frames(1)
	var canvas := office.inspection_view.canvas()
	await t.click_visible(office.inspection_view.zoom_in_button())
	var ordinary := WorkspaceState.ViewFrame.new(canvas.zoom, canvas.center)
	await t.click_visible(office.inspection_view.compare_button())
	var cv := office.comparison_view
	t._check(cv.is_open() and not office.inspection_view.is_open() and cv.showing(0) == ARTIFACT and cv.inspection_view(0).artifact_id() == TOKEN
		and cv.inspection_view(0).current_view_id() == T_FRONT and _near(cv.inspection_view(0).canvas(), ordinary),
		"\"Compare\" puts the token in the left pane, as it was being inspected, at %s" % window_size)
	t._check(cv.showing(1) == ComparisonView.SHOWING_CHOOSER, "and offers a choice for the right pane")
	await t.click_visible(cv.chooser_button(1, TOKEN))
	await t.click_visible(cv.inspection_view(1).face_button(T_BACK))
	await t.click_visible(cv.inspection_view(1).zoom_in_button())
	await t.click_visible(cv.inspection_view(1).zoom_in_button())
	t._check(cv.inspection_view(0).current_view_id() == T_FRONT and cv.inspection_view(1).current_view_id() == T_BACK
		and _near(cv.inspection_view(0).canvas(), ordinary) and cv.inspection_view(1).canvas().zoom > ordinary.zoom,
		"the front on the left, the back on the right, each framed on its own")
	t._check(office.session.compared(1).at == T_BACK and office.session.compared(1).frames.has(T_BACK)
		and office.session.face_to_show(TOKEN) == T_FRONT and office.session.workspace.frame_for(T_BACK) == null
		and office.session.workspace.frame_for(T_FRONT).equals(ordinary), "the session keeps the panes' faces apart from ordinary inspection")
	t._check(office.session.progress.encountered_evidence.has(T_BACK), "the back, shown in a pane, has been looked at")
	# Drag to pan the right pane's back (mouse), with the left untouched.
	var right_canvas := cv.inspection_view(1).canvas()
	var before := right_canvas.center
	t._drag(t._to_window(t._centre(right_canvas)), Vector2(-40, -30))
	await t._frames(1)
	t._check(right_canvas.center != before and _near(cv.inspection_view(0).canvas(), ordinary), "dragging pans the right pane only")
	await t.click_visible(cv.close_button())
	await t._frames(1)
	t._check(office.inspection_view.is_open() and office.inspection_view.artifact_id() == TOKEN and office.inspection_view.current_view_id() == T_FRONT
		and _near(office.inspection_view.canvas(), ordinary), "closing returns to the inspection, as it was before comparing")
	office.inspection_view.close()
	await t._frames(1)
	t._check(office.is_at_board(), "which still returns to the board")
	await t._free(office)


## Scripture beside a historical text: "Compare" in the Bible puts it on the left at
## its verse; the handbook on the right. Chapters and pages move independently.
func _test_scripture_beside_text(window_size: Vector2i) -> void:
	var office: HistorianOffice = await _office_with(_day5_session(), "compare_scripture_%d" % window_size.x)
	t.root.size = window_size
	await t._frames(3)
	office.open_board()
	office.open_book(BIBLE)
	office.scripture_reader.go_to("matthew", 2, 22)
	await t._frames(2)
	var at := office.scripture_reader.position_id()
	await t.click_visible(office.scripture_reader.compare_button())
	var cv := office.comparison_view
	t._check(cv.is_open() and cv.is_scripture(0) and cv.scripture_reader(0).current_chapter() == ["matthew", 2],
		"\"Compare\" in the Bible puts it on the left, at the same chapter, at %s" % window_size)
	t._check(office.session.workspace.page_for(BIBLE) == at, "the Bible's own place is kept as it was read")
	await t.click_visible(cv.chooser_button(1, HANDBOOK))
	t._check(cv.showing(1) == BOOK and not cv.is_scripture(1) and _both_visible(cv), "the handbook on the right, beside it")
	await t.click_visible(cv.scripture_reader(0).next_button())
	await t._frames(1)
	t._check(cv.scripture_reader(0).current_chapter() == ["matthew", 3] and String(office.session.compared(0).at).begins_with("asv_matthew_3_")
		and cv.book_reader(1).current_page_index() == 0, "the left pane moves to the next chapter; the handbook stays where it was")
	await t.click_visible(cv.book_reader(1).get_node("%NextButton") as Button)
	t._check(cv.book_reader(1).current_page_index() == 1 and cv.scripture_reader(0).current_chapter() == ["matthew", 3],
		"the right pane turns a page; the Bible stays where it was")
	t._check(office.session.workspace.page_for(BIBLE) == at and office.session.workspace.page_for(HANDBOOK) != office.session.compared(1).at,
		"neither the Bible's place nor the handbook's bookmark moves")
	await t.click_visible(cv.close_button())
	await t._frames(1)
	t._check(office.scripture_reader.is_open() and office.scripture_reader.current_chapter() == ["matthew", 2],
		"closing returns to the Bible at the chapter it was left at")
	office.scripture_reader.close()
	await t._free(office)


## The wall map hangs in the room and never lies on the desk: its view offers no
## Compare, and no pane's chooser lists it.
func _test_map_is_not_compared() -> void:
	var office: HistorianOffice = await _office_with(_day5_session(), "compare_map")
	office.open_map(VALLEY)
	await t._frames(1)
	t._check(office.map_view.is_open() and office.map_view.find_child("CompareButton", true, false) == null,
		"the map view has no Compare")
	office.map_view.close()
	await t._frames(1)
	await t.open_board(office)
	office.open_comparison()
	await t._frames(1)
	var titles := office.comparison_view.chooser_titles(0)
	t._check(office.comparison_view.is_open() and not titles.is_empty() and not titles.has(_library.map(VALLEY).title)
		and not titles.has(_library.map(PALESTINE).title), "the chooser never lists a map (%s)" % ", ".join(titles))
	office.comparison_view.close()
	await t._free(office)


# --- Office: focus, keys, isolation ---------------------------------------------------------

func _test_keys_and_focus() -> void:
	var session := _day5_session()
	session.compare_source(0, MARKS)
	session.compare_source(1, MARKS)
	session.compare_move(1, PG_FERRY)
	var office: HistorianOffice = await _office_with(session, "compare_keys")
	await t.open_board(office)
	t._check(office.open_comparison(), "the comparison opens from the board")
	await t._frames(2)
	var cv := office.comparison_view
	t._check(cv.book_reader(0).current_page().id == PG_READER and cv.book_reader(1).current_page().id == PG_FERRY,
		"the same book in both panes, at different pages")
	t._check(cv.active_pane() == 0, "the left pane is active at first")
	t._key(KEY_PAGEDOWN)
	await t._frames(1)
	t._check(cv.book_reader(0).current_page().id == PG_CARRIERS and cv.book_reader(1).current_page().id == PG_FERRY,
		"Page Down turns only the active pane")
	t._click(t._to_window(t._centre(cv.book_reader(1).get_node("%PageLabel") as Control)))
	await t._frames(1)
	t._check(cv.active_pane() == 1, "pressing inside the right pane makes it active")
	t._key(KEY_PAGEUP)
	await t._frames(1)
	t._check(cv.book_reader(1).current_page().id == PG_CARRIERS and cv.book_reader(0).current_page().id == PG_CARRIERS,
		"Page Up now turns the right pane only")
	t._key(KEY_F6)
	await t._frames(1)
	t._check(cv.active_pane() == 0, "F6 moves to the other pane")
	await t.click_visible(cv.enlarge_button(1))
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(cv.is_open() and cv.enlarged_pane() == -1, "Escape first returns from an enlarged pane to both")
	await t.click_visible(cv.change_button(1))
	t._check(cv.showing(1) == ComparisonView.SHOWING_CHOOSER and cv.keep_button(1) != null and cv.resource_in(1) == MARKS,
		"\"Change\" offers the chooser, with a way to keep the current source")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(cv.is_open() and cv.showing(1) == BOOK and cv.book_reader(1).current_page().id == PG_CARRIERS,
		"Escape cancels the choice; the pane is as it was")
	await t.click_visible(cv.change_button(1))
	await t.click_visible(cv.keep_button(1))
	t._check(cv.showing(1) == BOOK and cv.book_reader(1).current_page().id == PG_CARRIERS, "so does \"Keep\"")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(not cv.is_open() and office.is_at_board(), "and then Escape closes the comparison, back to the board")
	await t._free(office)


func _test_isolation_and_visitors() -> void:
	var office: HistorianOffice = await t._new_office(t.save_slot("compare_isolation"))
	office.session.advance_day(1)
	office._render_room()
	t._check(office.session.expected_arrivals() == [EDITH, HENRY], "two visitors are expected")
	var day := office.session.progress.day
	t._check(not office.open_comparison() and not office.comparison_view.is_open(), "the comparison does not open over the chair")
	await t.open_board(office)
	t._check(office.open_comparison(), "the comparison opens at the board")
	await t._frames(1)
	t._check(office.is_modal_open() and not office.is_at_board(), "the comparison is modal")
	t._check(office.arrivals.advance(1000.0) == &"" and office.session.visitors_at_door().is_empty(), "no one arrives while comparing")
	# Beneath the gap between the panes lies the board's desk; nothing there is reached.
	var gap := office.comparison_view.get_global_rect().get_center()
	t._check(office.board.get_global_rect().has_point(gap) and office.comparison_view.mouse_filter == Control.MOUSE_FILTER_STOP,
		"the comparison covers the board")
	t._click(t._to_window(gap))
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.BOARD and not office.notebook.is_open() and office.comparison_view.is_open()
		and not office.turn_to(OfficeRoom.DESK), "nothing beneath responds, and the player cannot leave the board")
	t._check(not office.open_shelf() and not office.open_calendar() and not office.open_book(MARKS) and not office.open_comparison(),
		"nothing else opens over it")
	t._check(office.session.progress.day == day, "the day does not move")
	office.comparison_view.close()
	await t._frames(1)
	var knocked: int = await t.arrive_all(office)
	t._check(knocked == 2, "back at the board, the visitors arrive as usual")
	await t.answer_and_invite(office, EDITH)
	t._check(office.session.seated_case_id() == EDITH and not office.open_comparison() and not office.comparison_view.is_open(),
		"with a visitor seated, the comparison does not open")
	await t._free(office)


# --- Office: closing, reopening, restarting ---------------------------------------------

func _test_close_reopen_restart() -> void:
	var slot: String = t.save_slot("compare_restart")
	var session := _day5_session()
	var office: HistorianOffice = await _office_with_slot(session, slot)
	await t.open_board(office)
	office.open_comparison()
	await t._frames(1)
	var cv := office.comparison_view
	await t.click_visible(cv.chooser_button(0, TOKEN))
	await t.click_visible(cv.inspection_view(0).face_button(T_BACK))
	await t.click_visible(cv.inspection_view(0).zoom_in_button())
	var frame := WorkspaceState.ViewFrame.new(cv.inspection_view(0).canvas().zoom, cv.inspection_view(0).canvas().center)
	await t.click_visible(cv.chooser_button(1, BIBLE))
	await t.click_visible(cv.scripture_reader(1).next_button())
	var chapter := cv.scripture_reader(1).current_chapter()
	await t.click_visible(cv.close_button())
	t._check(office.is_at_board(), "closed, back at the board")
	office.open_comparison()
	await t._frames(1)
	t._check(cv.inspection_view(0).current_view_id() == T_BACK and _near(cv.inspection_view(0).canvas(), frame)
		and cv.scripture_reader(1).current_chapter() == chapter, "reopened, the last pair is as it was left")
	await t._frames(3)
	await t._free(office)
	office = await t._new_office(slot)
	cv = office.comparison_view
	t._check(cv.is_open() and cv.showing(0) == ARTIFACT and cv.inspection_view(0).current_view_id() == T_BACK
		and _near(cv.inspection_view(0).canvas(), frame) and cv.is_scripture(1) and cv.scripture_reader(1).current_chapter() == chapter,
		"after a restart the comparison is open with the same pair, faces, frames and chapters")
	cv.close()
	await t._frames(1)
	t._check(office.is_at_board(), "and still closes to the board")
	await t._frames(3)
	await t._free(office)
	office = await t._new_office(slot)
	t._check(office.is_at_board() and not office.comparison_view.is_open(), "closed before a restart, it stays closed")
	office.open_comparison()
	await t._frames(1)
	t._check(office.comparison_view.inspection_view(0).current_view_id() == T_BACK, "and the board's Compare still opens the last pair")
	await t._free(office)


# --- Office: findings from both panes -------------------------------------------------------

func _test_collecting_and_switching_in_office() -> void:
	var session := _day5_session()
	t.take_on(session, MABEL)
	t.take_on(session, EDITH)
	session.select_case(MABEL)
	session.compare_source(0, TOKEN)
	session.compare_source(1, MARKS)
	session.compare_move(1, PG_MILL)
	var office: HistorianOffice = await _office_with(session, "compare_collect")
	await t.open_board(office)
	office.open_comparison()
	await t._frames(1)
	var cv := office.comparison_view
	var mabel_title: String = _library.inquiry(MABEL).title
	t._check(cv.inquiry_text().contains(mabel_title) and cv.switch_button().visible, "the comparison names where findings go, with \"Switch inquiry\"")
	await t.click_visible(cv.inspection_view(0).collect_button())
	await t.click_visible(cv.book_reader(1).get_node("%CollectButton") as Button)
	t._check(office.session.findings(MABEL).evidence == [T_FRONT, PG_MILL], "a face from the left pane and a page from the right are collected")
	t._check(cv.book_reader(1).is_collect_selected(), "the pane shows its page as collected")
	await t.click_visible(cv.switch_button())
	t._check(office.session.active_case_id() == EDITH and cv.inquiry_text().contains(_library.inquiry(EDITH).title)
		and cv.inspection_view(0).current_view_id() == T_FRONT and cv.book_reader(1).current_page().id == PG_MILL
		and not cv.book_reader(1).is_collect_selected(), "switching the inquiry leaves the pair as it is; collect controls follow the new inquiry")
	await t.click_visible(cv.switch_button())
	await t.click_visible(cv.book_reader(1).get_node("%CollectButton") as Button)
	t._check(office.session.findings(MABEL).evidence == [T_FRONT], "collected again, the page is removed")
	await t.click_visible(cv.close_button())
	await t._free(office)


func _test_no_inquiry_and_completed() -> void:
	var office: HistorianOffice = await t._new_office(t.save_slot("compare_none"))
	await t.lay_on_desk(office, [PHOTO])
	await t.open_board(office)
	office.open_comparison()
	await t._frames(1)
	var cv := office.comparison_view
	await t.click_visible(cv.chooser_button(0, PHOTO))
	t._check(cv.inquiry_text().contains("No inquiry is open") and not cv.switch_button().visible and not cv.inspection_view(0).is_collect_shown(),
		"with no inquiry open, the comparison is for reading only and offers nothing to collect")
	await t._free(office)
	# Build 008 save: Edith and Mabel resolved, Arthur open.
	office = await _office_from_fixture(COMPLETED_ARCHIVE, "compare_completed")
	office.notebook.close()
	await t._frames(1)
	var findings_before := {}
	for case_id: StringName in [EDITH, MABEL]:
		findings_before[case_id] = office.session.findings(case_id).evidence.duplicate()
	await t.lay_on_desk(office, [TOKEN, MARKS])
	await t.open_board(office)
	office.open_comparison()
	await t._frames(1)
	cv = office.comparison_view
	await t.click_visible(cv.chooser_button(0, TOKEN))
	await t.click_visible(cv.chooser_button(1, MARKS))
	t._check(office.session.active_case_id() == ARTHUR and cv.inquiry_text().contains(_library.inquiry(ARTHUR).title)
		and not cv.switch_button().visible, "only the open inquiry receives findings")
	t._check(not office.session.can_collect(MABEL, T_FRONT) and not office.session.collect_evidence(MABEL, T_FRONT)
		and not office.session.release_evidence(MABEL, T_BACK), "a completed inquiry's record cannot be changed")
	t._check(office.session.findings(EDITH).evidence == findings_before[EDITH] and office.session.findings(MABEL).evidence == findings_before[MABEL],
		"completed records are as they were")
	await t._free(office)


## From the notebook's completed list, an artifact is looked at again; that inspection
## offers no Compare (the notebook is not a way into the comparison), and even asked
## directly the office does not compare it. Closing returns to the notebook on its
## completed list.
func _test_archive_return() -> void:
	var office: HistorianOffice = await _office_from_fixture(COMPLETED_ARCHIVE, "compare_archive")
	var notebook := office.notebook
	t._check(notebook.is_open(), "the saved notebook is open")
	if not notebook.is_showing_archive():
		await t.click_visible(notebook.archive_button())
	t._check(notebook.is_showing_archive(), "showing the completed inquiries")
	notebook.look_requested.emit(MABEL, T_BACK)
	await t._frames(1)
	t._check(office.inspection_view.is_open() and office.inspection_view.current_view_id() == T_BACK, "a completed inquiry's face is looked at again")
	t._check(not office.inspection_view.compare_button().visible, "it offers no Compare")
	office.inspection_view.compare_requested.emit(TOKEN, T_BACK)
	await t._frames(1)
	t._check(not office.comparison_view.is_open() and office.inspection_view.is_open() and office.inspection_view.artifact_id() == TOKEN
		and office.session.workspace.open_view == ARTIFACT, "asked anyway, nothing is compared and nothing moves")
	office.inspection_view.close()
	await t._frames(1)
	t._check(notebook.is_open() and notebook.is_showing_archive(), "which returns to the notebook, still on its completed list")
	await t._free(office)


# --- Office: pending gestures ------------------------------------------------------------

## A wheel turn in a pane settles after a pause. Changing that pane's source, closing,
## or restarting inside the pause keeps the frame against that pane's face, and the
## stale pause never writes against anything else.
func _test_pending_gestures() -> void:
	for then: String in ["change", "close", "restart", "lifecycle"]:
		var slot: String = t.save_slot("compare_race_%s" % then)
		var session := _day5_session()
		session.compare_source(0, TOKEN)
		session.compare_source(1, TOKEN)
		session.compare_move(1, T_BACK)
		var office: HistorianOffice = await _office_with_slot(session, slot)
		await t.open_board(office)
		office.open_comparison()
		await t._frames(2)
		var cv := office.comparison_view
		var canvas := cv.inspection_view(1).canvas()
		var at: Vector2 = t._to_window(canvas.get_global_rect().get_center() + Vector2(30, 20))
		for i in 3:
			for pressed: bool in [true, false]:
				var turn := InputEventMouseButton.new()
				turn.button_index = MOUSE_BUTTON_WHEEL_UP
				turn.pressed = pressed
				turn.factor = 1.0
				turn.position = at
				turn.global_position = at
				t.root.push_input(turn)
		var framed := WorkspaceState.ViewFrame.new(canvas.zoom, canvas.center)
		t._check(canvas.is_settle_pending() and framed.zoom > 1.0 and cv.active_pane() == 1, "%s: the wheel zoomed the right pane and is settling" % then)
		match then:
			"change":
				cv.change_requested.emit(1)
				office.comparison_view.source_chosen.emit(1, PHOTO)
			"close":
				cv.close()
			"restart":
				await t._free(office)
			"lifecycle":
				# What the game does as it loses focus or is sent to the background.
				office.autosaver.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		var saved: WorkspaceState.ComparedSource = null
		if then == "restart":
			var written: Variant = JSON.parse_string(FileAccess.get_file_as_string(slot))
			var pane: Dictionary = written["workspace"]["comparison"]["panes"][1] if written is Dictionary else {}
			var frame: Dictionary = pane.get("frames", {}).get(String(T_BACK), {})
			t._check(absf(float(frame.get("zoom", 0.0)) - framed.zoom) < 0.001, "%s: the save on disk holds the right pane's frame (%s)" % [then, pane])
			office = await t._new_office(slot)
			saved = office.session.compared(1)
			t._check(saved != null and saved.frames.has(T_BACK) and absf(saved.frames[T_BACK].zoom - framed.zoom) < 0.001,
				"%s: after the restart the right pane has its frame" % then)
		else:
			saved = office.session.compared(1) if then != "change" else null
			if then == "change":
				t._check(office.session.compared(1).resource_id == PHOTO, "%s: the right pane now shows the photograph" % then)
				# The token's frame was kept against the pane until it was replaced.
				t._check(office.session.workspace.frame_for(T_BACK) == null, "%s: no ordinary frame is written" % then)
			else:
				t._check(saved.frames.has(T_BACK) and absf(saved.frames[T_BACK].zoom - framed.zoom) < 0.001,
					"%s: the right pane's back keeps the frame at once" % then)
		await t.create_timer(InspectionCanvas.SETTLE_SECONDS + 0.2).timeout
		var left := office.session.compared(0)
		t._check(left != null and not left.frames.has(T_BACK) and office.session.workspace.frame_for(T_BACK) == null
			and office.session.workspace.frame_for(T_FRONT) == null,
			"%s: after the pause, neither the left pane nor ordinary inspection has taken the frame" % then)
		await t._free(office)


## A real Build 008 save opens as it was (its inspection, from the cabinet); its first
## save is the current version with the Build 008 file kept as the backup. The cabinet's
## inspection offers no Compare; at the board, the token (which lies on that desk) is
## compared with the Bible.
func _test_build008_save_in_office() -> void:
	var path: String = t.save_slot("compare_build008")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(OPEN_TOKEN))
	file.close()
	var office: HistorianOffice = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.inspection_view.is_open() and office.inspection_view.artifact_id() == TOKEN,
		"a Build 008 save reopens its open inspection without a notice")
	await t._frames(2)
	var written: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var backup: Variant = JSON.parse_string(FileAccess.get_file_as_string(path.get_basename() + ".backup.json"))
	t._check(written is Dictionary and written["save_version"] == SaveCodec.SAVE_VERSION and written["workspace"]["comparison"]["panes"] == [null, null]
		and backup is Dictionary and backup["save_version"] == 6, "the first save writes the current version, keeping the Build 008 file as the backup")
	t._check(not office.inspection_view.compare_button().visible, "the inspection from the cabinet offers no Compare")
	office.inspection_view.close()
	await t._frames(1)
	office.cabinet_view.close()
	await t._frames(1)
	await t.open_board(office)
	office.open_artifact(TOKEN)
	await t._frames(1)
	await t.click_visible(office.inspection_view.compare_button())
	await t.click_visible(office.comparison_view.chooser_button(1, BIBLE))
	t._check(office.comparison_view.inspection_view(0).artifact_id() == TOKEN and office.comparison_view.is_scripture(1)
		and office.session.findings(MABEL).evidence == [T_FRONT], "the token is compared with the Bible; findings are unchanged")
	await t._frames(3)
	written = JSON.parse_string(FileAccess.get_file_as_string(path))
	t._check(written is Dictionary and written["workspace"]["open_view"]["kind"] == "compare"
		and written["workspace"]["comparison"]["back"] == {"kind": "artifact", "id": String(TOKEN), "from": ""}
		and written["workspace"]["facing"] == "board",
		"the save records the open comparison at the board and its way back to the token's inspection")
	await t._free(office)


# --- Helpers ---------------------------------------------------------------------------------

## Day 5, with every source the comparisons use taken to the desk (`on_desk`), since a
## comparison holds only what lies there.
func _day5_session(on_desk := true) -> GameSession:
	var session := GameSession.new(_library)
	for day in [1, 2, 3, 4]:
		session.advance_day(day)
	t.collect_post(session)
	if on_desk:
		for id in DESK_SOURCES:
			session.retrieve_to_desk(id)
	return session


func _round_trip(session: GameSession) -> GameSession:
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(SaveCodec.encode(session))), _library)
	if not decoded.is_ok():
		t._check(false, "round trip decodes: %s" % "; ".join(decoded.errors))
		return null
	return GameSession.new(_library, decoded.progress, decoded.workspace)


func _office_with(session: GameSession, slot_name: String) -> HistorianOffice:
	return await _office_with_slot(session, t.save_slot(slot_name))


func _office_with_slot(session: GameSession, path: String) -> HistorianOffice:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(SaveCodec.encode(session)))
	file.close()
	return await t._new_office(path)


func _office_from_fixture(fixture: String, slot_name: String) -> HistorianOffice:
	var path: String = t.save_slot(slot_name)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(fixture))
	file.close()
	return await t._new_office(path)


## Every ordinary place the panes must not move.
func _ordinary_places(session: GameSession) -> Dictionary:
	var places := {}
	for book in _library.books:
		places[book.id] = session.workspace.page_for(book.id)
	for artifact in _library.artifacts:
		places[artifact.id] = session.workspace.face_for(artifact.id)
		for face in artifact.views:
			var frame := session.workspace.frame_for(face.id)
			places[face.id] = [frame.zoom, frame.center] if frame else null
	for map in _library.maps:
		places[map.id] = session.workspace.pin_for(map.id)
	places["last_location"] = session.workspace.last_location()
	return places


## Both panes are shown, side by side, each wholly within the window.
func _both_visible(cv: ComparisonView) -> bool:
	var whole := cv.get_global_rect()
	var left := cv.pane_control(0).get_global_rect()
	var right := cv.pane_control(1).get_global_rect()
	return cv.pane_control(0).is_visible_in_tree() and cv.pane_control(1).is_visible_in_tree() and t._inside(left, whole) and t._inside(right, whole) \
		and left.end.x <= right.position.x and left.size.x > whole.size.x * 0.4 and right.size.x > whole.size.x * 0.4


static func _near(canvas: InspectionCanvas, frame: WorkspaceState.ViewFrame) -> bool:
	return absf(canvas.zoom - frame.zoom) < 0.001 and canvas.center.distance_to(frame.center) < 0.001


## A tap with a finger (synthetic touch, in window coordinates).
func _tap(at: Vector2) -> void:
	t._touch(at, true)
	t._touch(at, false)
