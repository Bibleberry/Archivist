class_name WorkingDesktopTests
extends RefCounted
## Build 012 (the working desktop): one desk, two representations. The rules (the
## working board as a perspective reached only from the chair, the views that open over
## it, the board refused with a visitor seated); the presentation transform
## (DeskProjection: deterministic, order- and side-preserving); save version 10 with the
## pure migration of real Build 011 saves and the refusal of impossible ones; the
## playtest save; and the office: the seated view and the board showing the same things
## in the same places and order at the base size, in phone landscape and in a tall
## window; the seated desk as a read-only work zone entered by mouse, synthetic touch and
## keyboard; taking to the desk from every storage without leaving it; putting away
## without leaving the board; readers, inspection, the Bible, the notebook and the
## comparison returning to the board; Move, drag and Escape on the board; arrivals
## suspended there; restarts and real Build 011 saves in the office. Office checks use
## real clicks, keys and synthetic touch; they cannot prove how it looks or feels on a
## device.

const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"
const HANDLING := &"book_demo_handling_old_books"
const MAPS_BOOK := &"book_demo_reading_old_maps"
const DAYBOOK := &"book_demo_market_daybook"
const SURVEY := &"book_demo_valley_survey_notebook"
const BIBLE := &"book_asv_1901"
const LETTER := &"book_demo_professor_letter"
const PHOTO := &"artifact_demo_mounted_photograph"
const NOTICE := &"book_demo_office_notice"
const WIPER := &"artifact_demo_pen_wiper"
const CENTRE := &"drawer_demo_centre"
const BUILD011_SAVES: Dictionary[String, Array] = {
	# [facing after migration, open view kind]
	"res://tests/fixtures/save_build011_desk_reading.json": [OfficeRoom.BOARD, WorkspaceState.VIEW_BOOK],
	"res://tests/fixtures/save_build011_desk_compare.json": [OfficeRoom.BOARD, WorkspaceState.VIEW_COMPARE],
	"res://tests/fixtures/save_build011_shelf_reading.json": [OfficeRoom.LEFT, WorkspaceState.VIEW_BOOK],
	"res://tests/fixtures/save_build011_drawer_inspection.json": [OfficeRoom.DESK, WorkspaceState.VIEW_ARTIFACT],
	"res://tests/fixtures/save_build011_seated_notebook.json": [OfficeRoom.DESK, WorkspaceState.VIEW_NOTEBOOK],
}
const OLDER_SAVES: PackedStringArray = [
	"res://tests/fixtures/save_build003_in_progress.json",
	"res://tests/fixtures/save_build004_two_open.json",
	"res://tests/fixtures/save_build005_door_and_open.json",
	"res://tests/fixtures/save_build006_open_inquiry.json",
	"res://tests/fixtures/save_build007_open_inquiry.json",
	"res://tests/fixtures/save_build008_open_token.json",
	"res://tests/fixtures/save_build009_open_comparison.json",
	"res://tests/fixtures/save_build010_seated.json",
	"res://tests/fixtures/save_build010_shelf_reading.json",
	"res://tests/fixtures/playtest_build011.json",
]
const PLAYTEST := "res://tests/fixtures/playtest_build012.json"
const PHONE_LANDSCAPE := Vector2i(800, 360)
const TALL := Vector2i(956, 1027)

var t
var _library: LibraryLoader.Result


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(t.LIBRARY)
	_test_board_rules()
	_test_session_board()
	_test_projection()
	_test_save_version10()
	_test_migration_of_build011_saves()
	_test_invalid_saves()
	_test_playtest_fixture()
	for size: Vector2i in [t.BASE_SIZE, PHONE_LANDSCAPE, TALL]:
		await _test_one_desk_two_views(size)
	await _test_seated_desk_is_a_work_zone()
	await _test_seated_desk_by_touch()
	await _test_take_from_every_storage()
	await _test_take_keeps_scroll(PHONE_LANDSCAPE)
	await _test_put_away_stays_at_board()
	await _test_views_return_to_board()
	await _test_board_input()
	await _test_arrivals_and_visitors()
	await _test_persistence()
	await _test_invalid_save_in_office()
	await _test_build011_saves_in_office()


# --- Rules ---------------------------------------------------------------------------

func _test_board_rules() -> void:
	t._check(OfficeRoom.is_facing(OfficeRoom.BOARD) and not OfficeRoom.RING.has(OfficeRoom.BOARD),
		"the working board is a perspective, but not one the player turns to")
	t._check(OfficeRoom.turn_left(OfficeRoom.BOARD) == OfficeRoom.DESK and OfficeRoom.turn_between(OfficeRoom.BOARD, OfficeRoom.LEFT) == 0,
		"from the board, the ways to turn lead only back to the chair")
	t._check(OfficeRoom.allowed_facings(WorkspaceState.VIEW_BOOK, WorkspaceState.VIEW_NONE) == [OfficeRoom.BOARD]
		and OfficeRoom.allowed_facings(WorkspaceState.VIEW_ARTIFACT, WorkspaceState.VIEW_NONE) == [OfficeRoom.BOARD],
		"a book or artifact opened from the desk is open over the board")
	t._check(OfficeRoom.allowed_facings(WorkspaceState.VIEW_COMPARE, &"", WorkspaceState.VIEW_BOOK, WorkspaceState.VIEW_NONE) == [OfficeRoom.BOARD]
		and OfficeRoom.allowed_facings(WorkspaceState.VIEW_COMPARE, &"") == [OfficeRoom.BOARD]
		and OfficeRoom.allowed_facings(WorkspaceState.VIEW_COMPARE, &"", WorkspaceState.VIEW_ARTIFACT, WorkspaceState.VIEW_CABINET).is_empty()
		and OfficeRoom.allowed_facings(WorkspaceState.VIEW_COMPARE, &"", WorkspaceState.VIEW_BOOK, WorkspaceState.VIEW_NOTEBOOK).is_empty(),
		"a comparison is open only at the board: opened there, or from something read there")
	t._check(OfficeRoom.allowed_facings(WorkspaceState.VIEW_NOTEBOOK, WorkspaceState.VIEW_NONE) == [OfficeRoom.DESK, OfficeRoom.BOARD]
		and OfficeRoom.allowed_facings(WorkspaceState.VIEW_BOOK, WorkspaceState.VIEW_NOTEBOOK) == [OfficeRoom.DESK, OfficeRoom.BOARD],
		"the notebook and what it opens open from the chair or the board")
	t._check(OfficeRoom.allowed_facings(WorkspaceState.VIEW_MAP, &"") == [OfficeRoom.DESK]
		and OfficeRoom.allowed_facings(WorkspaceState.VIEW_DRAWERS, &"") == [OfficeRoom.DESK]
		and OfficeRoom.allowed_facings(WorkspaceState.VIEW_ARTIFACT, WorkspaceState.VIEW_DRAWER) == [OfficeRoom.DESK]
		and OfficeRoom.allowed_facings(WorkspaceState.VIEW_SHELF, &"") == [OfficeRoom.LEFT],
		"the map, the drawers and the walls' close-ups are unchanged")
	t._check(OfficeRoom.facing_problem(OfficeRoom.DESK, WorkspaceState.VIEW_BOOK, &"", &"", &"", false).contains("the desk")
		and OfficeRoom.facing_problem(OfficeRoom.BOARD, WorkspaceState.VIEW_MAP, &"", &"", &"", false).contains("your chair")
		and OfficeRoom.facing_problem(OfficeRoom.BOARD, &"", &"", &"", &"", true).contains("visitor seated"),
		"impossible combinations are explained")


func _test_session_board() -> void:
	var session := GameSession.new(_library)
	var before := _without_facing(SaveCodec.encode(session))
	t._check(not session.set_open_view(WorkspaceState.VIEW_BOOK, HANDLING), "from the chair a book on the desk is not opened past the board")
	t._check(session.turn_to(OfficeRoom.BOARD) and session.workspace.facing == OfficeRoom.BOARD, "the board is reached from the chair")
	t._check(_without_facing(SaveCodec.encode(session)) == before, "looking at the board moves, finds and changes nothing else")
	t._check(not session.turn_to(OfficeRoom.LEFT) and not session.turn_to(OfficeRoom.REAR) and session.workspace.facing == OfficeRoom.BOARD,
		"no wall is reached from the board without going back to the chair")
	t._check(session.set_open_view(WorkspaceState.VIEW_BOOK, HANDLING) and not session.turn_to(OfficeRoom.DESK),
		"a book is opened at the board, and the player stays there while it is open")
	session.set_open_view(WorkspaceState.VIEW_NONE)
	t._check(not session.set_open_view(WorkspaceState.VIEW_MAP, &"map_demo_valley") and not session.set_open_view(WorkspaceState.VIEW_DRAWERS)
		and session.set_open_view(WorkspaceState.VIEW_NOTEBOOK), "the map and drawers are not opened at the board; the notebook is")
	session.set_open_view(WorkspaceState.VIEW_NONE)
	t._check(session.turn_to(OfficeRoom.DESK) and session.turn_to(OfficeRoom.LEFT) and not session.turn_to(OfficeRoom.BOARD),
		"back in the chair the walls can be reached again; the board is not reached from a wall")
	session.turn_to(OfficeRoom.DESK)
	session.announce_arrival(EDITH)
	t._check(session.seat_visitor(EDITH) and not session.turn_to(OfficeRoom.BOARD) and session.workspace.facing == OfficeRoom.DESK,
		"with a visitor seated across the desk the board is not opened (provisional)")


# --- The presentation transform ------------------------------------------------------

func _test_projection() -> void:
	var surface := Vector2(840, 260)
	var far_left := DeskProjection.project(Vector2(0, 0), surface)
	var far_right := DeskProjection.project(Vector2(1, 0), surface)
	var near_left := DeskProjection.project(Vector2(0, 1), surface)
	var near_right := DeskProjection.project(Vector2(1, 1), surface)
	t._check(near_left.is_equal_approx(Vector2(0, 260)) and near_right.is_equal_approx(Vector2(840, 260))
		and is_equal_approx(far_right.x - far_left.x, 840 * DeskProjection.FAR_WIDTH) and is_equal_approx(far_left.y, 0.0)
		and is_equal_approx(far_left.x + far_right.x, 840.0), "the desk is a centred trapezoid: the near edge full width, the far edge narrower")
	var ordered := true
	var steps := [0.0, 0.1, 0.35, 0.5, 0.8, 1.0]
	for y: float in steps:
		for i in steps.size() - 1:
			var a := DeskProjection.project(Vector2(steps[i], y), surface)
			var b := DeskProjection.project(Vector2(steps[i + 1], y), surface)
			ordered = ordered and a.x < b.x and is_equal_approx(a.y, b.y)
	for x: float in steps:
		for i in steps.size() - 1:
			ordered = ordered and DeskProjection.project(Vector2(x, steps[i]), surface).y < DeskProjection.project(Vector2(x, steps[i + 1]), surface).y
	t._check(ordered, "left stays left of right, and far stays above near")
	t._check(DeskProjection.project(Vector2(0.3, 0.6), surface) == DeskProjection.project(Vector2(0.3, 0.6), surface)
		and DeskProjection.project_rect(Rect2(0.1, 0.2, 0.3, 0.4), surface) == DeskProjection.project_rect(Rect2(0.1, 0.2, 0.3, 0.4), surface),
		"the mapping is deterministic")
	var far := DeskProjection.project_rect(DeskProjection.board_rect(Vector2(0.5, 0.0), Vector2(200, 200)), surface)
	var near := DeskProjection.project_rect(DeskProjection.board_rect(Vector2(0.5, 1.0), Vector2(200, 200)), surface)
	t._check(far[1].x - far[0].x < near[2].x - near[3].x and is_equal_approx(DeskProjection.scale_at(0.0), DeskProjection.FAR_WIDTH)
		and is_equal_approx(DeskProjection.scale_at(1.0), 1.0), "the same object is drawn smaller at the far edge than at the near edge")
	var corner := DeskProjection.board_rect(Vector2.ZERO, Vector2(200, 270))
	var opposite := DeskProjection.board_rect(Vector2.ONE, Vector2(200, 270))
	t._check(corner.position == Vector2.ZERO and opposite.end.is_equal_approx(Vector2.ONE)
		and corner.size.is_equal_approx(Vector2(200, 270) / DeskProjection.REFERENCE_BOARD),
		"a normalized position is where an object lies within its free travel, as on the board")
	var outside := DeskProjection.project(Vector2(-1, 3), surface)
	t._check(outside.is_equal_approx(near_left), "points beyond the desk are clamped to it")


# --- Saves -----------------------------------------------------------------------------

func _test_save_version10() -> void:
	var session := GameSession.new(_library)
	session.turn_to(OfficeRoom.BOARD)
	session.set_open_view(WorkspaceState.VIEW_BOOK, HANDLING)
	var encoded := SaveCodec.encode(session)
	t._check(SaveCodec.SAVE_VERSION >= 10 and encoded["save_version"] == SaveCodec.SAVE_VERSION and encoded["workspace"]["facing"] == "board"
		and encoded["workspace"]["open_view"] == {"kind": "book", "id": String(HANDLING), "from": ""},
		"version 10 and later record the working board as the facing, beside the book open there")
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(encoded)), _library)
	t._check(decoded.is_ok() and decoded.migrated_from == 0 and decoded.workspace.facing == OfficeRoom.BOARD,
		"it loads back at the board: %s" % "; ".join(decoded.errors))
	if decoded.is_ok():
		var again := GameSession.new(_library, decoded.progress, decoded.workspace)
		t._check(JSON.stringify(SaveCodec.encode(again)) == JSON.stringify(encoded) and not again.started_with_changes(),
			"exactly as it was, with nothing changed by loading")
	var idle := GameSession.new(_library)
	idle.turn_to(OfficeRoom.BOARD)
	var idle_raw := SaveCodec.encode(idle)
	t._check(SaveCodec.decode(JSON.parse_string(JSON.stringify(idle_raw)), _library).is_ok(), "the board with nothing open is a valid save")
	idle.set_open_view(WorkspaceState.VIEW_NOTEBOOK)
	t._check(SaveCodec.decode(JSON.parse_string(JSON.stringify(SaveCodec.encode(idle))), _library).is_ok(),
		"so is the notebook opened at the board")


## Real Build 011 saves (written by the version 9 encoder) migrate purely to version
## 10: a book, artifact or comparison opened from the desk is now open over the board;
## everything else, the desk arrangement above all, is kept exactly.
func _test_migration_of_build011_saves() -> void:
	for path: String in BUILD011_SAVES:
		var expected_facing: StringName = BUILD011_SAVES[path][0]
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		t._check(raw is Dictionary and raw["save_version"] == 9 and raw["content_version"] == "demo-7" and raw["workspace"].has("facing"),
			"%s is a real Build 011 save, written by the version 9 encoder" % path.get_file())
		if not raw is Dictionary:
			continue
		var original := JSON.stringify(raw)
		var migrated := SaveCodec.migrate_v9(raw)
		var expected: Dictionary = JSON.parse_string(original)
		expected["save_version"] = 10
		expected["workspace"]["facing"] = String(expected_facing)
		t._check(JSON.stringify(raw) == original and JSON.stringify(SaveCodec.migrate_v9(raw)) == JSON.stringify(migrated)
			and migrated == expected, "%s: migration to version 10 is pure and deterministic, and changes only the facing, to %s" % [
				path.get_file(), OfficeRoom.name_of(expected_facing)])
		var decoded := SaveCodec.decode(raw, _library)
		t._check(decoded.is_ok() and decoded.migrated_from == 9 and decoded.workspace.facing == expected_facing
			and decoded.workspace.open_view == BUILD011_SAVES[path][1],
			"%s decodes as a version 9 save, its view still open: %s" % [path.get_file(), "; ".join(decoded.errors)])
		if not decoded.is_ok():
			continue
		var session := GameSession.new(_library, decoded.progress, decoded.workspace)
		var again: Dictionary = t.without_build014(SaveCodec.encode(session))
		t.before_travel(again, JSON.parse_string(original)["content_version"])
		t._check(JSON.stringify(again["workspace"]["desk"]) == JSON.stringify(raw["workspace"]["desk"]),
			"%s: the desk (what lies there, where, in what order) is exactly as saved" % path.get_file())
		again["save_version"] = 9
		again["progress"].erase("phase")  # Build 013
		again["content_version"] = "demo-7"
		again["workspace"]["facing"] = raw["workspace"]["facing"]
		t._check(JSON.parse_string(JSON.stringify(again)) == JSON.parse_string(original) and not session.started_with_changes(),
			"%s: everything else is kept exactly; nothing is found, read or opened for the player" % path.get_file())
	# A desk book open in the chair with a visitor seated cannot be at the board: the
	# visitor wins, in the chair.
	var seated: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BUILD011_SAVES.keys()[4]))
	seated["workspace"]["open_view"] = {"kind": "book", "id": String(DAYBOOK), "from": ""}
	var fixed := SaveCodec.migrate_v9(seated)
	t._check(fixed["workspace"]["facing"] == "" and fixed["workspace"]["open_view"] == {"kind": "visitor", "id": String(EDITH), "from": ""}
		and SaveCodec.decode(seated, _library).is_ok(),
		"a version 9 save reading from the desk with a visitor seated migrates to the seated visitor, in the chair")
	for path in OLDER_SAVES:
		var decoded := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(path)), _library)
		var allowed := OfficeRoom.allowed_facings(decoded.workspace.open_view, decoded.workspace.open_view_from,
			decoded.workspace.comparison_back_view, decoded.workspace.comparison_back_from) if decoded.is_ok() else []
		t._check(decoded.is_ok() and decoded.migrated_from < 10 and (allowed.has(decoded.workspace.facing)
			or allowed == [OfficeRoom.ANY] and OfficeRoom.is_facing(decoded.workspace.facing)),
			"%s migrates through to version 10, facing where its open view is: %s" % [path.get_file(), "; ".join(decoded.errors)])


func _test_invalid_saves() -> void:
	var session := GameSession.new(_library)
	session.turn_to(OfficeRoom.BOARD)
	session.set_open_view(WorkspaceState.VIEW_BOOK, HANDLING)
	var encoded := SaveCodec.encode(session)
	t._check(SaveCodec.decode(JSON.parse_string(JSON.stringify(encoded)), _library).is_ok(), "the base version 10 save decodes")
	var compare := GameSession.new(_library)
	compare.turn_to(OfficeRoom.BOARD)
	compare.open_comparison_view(WorkspaceState.VIEW_BOOK, HANDLING, WorkspaceState.VIEW_NONE)
	var compare_raw := SaveCodec.encode(compare)
	t._check(compare_raw["workspace"]["facing"] == "board" and SaveCodec.decode(JSON.parse_string(JSON.stringify(compare_raw)), _library).is_ok(),
		"a comparison opened from a book at the board is saved at the board")
	var seated_raw := SaveCodec.migrate_v9(JSON.parse_string(FileAccess.get_file_as_string(BUILD011_SAVES.keys()[4])))
	var cases := {
		"a book from the desk read in the chair": [encoded, func(d: Dictionary) -> void: d["workspace"]["facing"] = ""],
		"a book from the desk read at a wall": [encoded, func(d: Dictionary) -> void: d["workspace"]["facing"] = "left"],
		"a facing spelt differently": [encoded, func(d: Dictionary) -> void: d["workspace"]["facing"] = "Board"],
		"the map open at the board": [encoded, func(d: Dictionary) -> void:
			d["workspace"]["open_view"] = {"kind": "map", "id": "map_demo_valley", "from": ""}],
		"the shelf open at the board": [encoded, func(d: Dictionary) -> void:
			d["workspace"]["open_view"] = {"kind": "shelf", "id": "", "from": ""}],
		"the drawers open at the board": [encoded, func(d: Dictionary) -> void:
			d["workspace"]["open_view"] = {"kind": "drawers", "id": "", "from": ""}],
		"a comparison returning to a desk book, in the chair": [compare_raw, func(d: Dictionary) -> void: d["workspace"]["facing"] = ""],
		"the board with a visitor seated": [seated_raw, func(d: Dictionary) -> void:
			d["workspace"]["open_view"] = {"kind": "", "id": "", "from": ""}
			d["workspace"]["facing"] = "board"],
		"the visitor's consultation at the board": [seated_raw, func(d: Dictionary) -> void:
			d["workspace"]["open_view"] = {"kind": "visitor", "id": String(EDITH), "from": ""}
			d["workspace"]["facing"] = "board"],
	}
	for label: String in cases:
		var mutated: Dictionary = JSON.parse_string(JSON.stringify(cases[label][0]))
		(cases[label][1] as Callable).call(mutated)
		var result := SaveCodec.decode(mutated, _library)
		t._check(result.status == SaveCodec.Status.INVALID and not result.errors.is_empty() and result.progress == null,
			"a save with %s is refused, never treated as a fresh game (%s)" % [label, "; ".join(result.errors)])


func _test_playtest_fixture() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLAYTEST))
	var decoded := SaveCodec.decode(raw, _library) if raw is Dictionary else null
	t._check(decoded != null and decoded.is_ok() and decoded.migrated_from == 10, "the Build 012 playtest save is migrated from version 10")
	if decoded == null or not decoded.is_ok():
		return
	var session := GameSession.new(_library, decoded.progress, decoded.workspace)
	t._check(session.progress.day == 3 and session.open_case_ids() == [EDITH] and session.expected_arrivals() == [HENRY]
		and session.workspace.facing == OfficeRoom.DESK and session.workspace.open_view == WorkspaceState.VIEW_NONE,
		"day 3, in the chair with nothing open: one inquiry open, another visitor expected")
	t._check(session.desk_resources() == [HANDLING, MAPS_BOOK, PHOTO, BIBLE] and session.stored_resources(BookData.STORAGE_BOOKSHELF).size() >= 3
		and session.stored_resources(BookData.STORAGE_CORRESPONDENCE) == [LETTER],
		"four things lie on the desk; books wait on the shelf and a letter in the tray")
	t._check(session.findings(EDITH).evidence.is_empty() and session.progress.opened_drawers.is_empty(),
		"nothing is collected and no drawer has been opened")


# --- Office: one desk, two views -----------------------------------------------------------

## The seated view and the board show the same things, in the same order, on the same
## side of each other, nearer or farther alike, overlapping alike; the board's header
## stays off its desk and the seated desk clear of the fixtures.
func _test_one_desk_two_views(window_size: Vector2i) -> void:
	var office := await _playtest_office("desk_views_%d" % window_size.x)
	t.root.size = window_size
	await t._frames(3)
	var surface := office.desk_surface
	var screen := office.get_global_rect()
	var ids := office.session.desk_resources()
	t._check(surface.item_ids() == ids, "the seated view shows exactly what lies on the desk, in its order, at %s" % window_size)
	var seated := {}
	for id in ids:
		seated[id] = surface.outline_of(id)
	t._check(t._inside(surface.get_global_rect(), screen) and not surface.get_global_rect().intersects(office.office_window.get_global_rect().grow(-1))
		and not surface.get_global_rect().grow(-0.5).intersects(office.door.get_global_rect()),
		"the seated desk is on screen, below the window and clear of the door at %s" % window_size)
	await t.open_board(office)
	var desk := office.workspace.get_global_rect()
	var board := {}
	var stacked: Array[StringName] = []
	for child in office.workspace.get_children():
		var object := child as DeskObject
		if object and object.visible:
			stacked.append(object.content_id)
	for id in ids:
		var object := office.desk_object_for(id)
		var rect := object.footprint()
		rect.position += object.get_global_rect().position - desk.position
		board[id] = Rect2(rect.position / desk.size, rect.size / desk.size)
	t._check(stacked == ids, "the board stacks the same things in the same order at %s" % window_size)
	var agree := true
	var notes: PackedStringArray = []
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: StringName = ids[i]
			var b: StringName = ids[j]
			var board_a: Rect2 = board[a]
			var board_b: Rect2 = board[b]
			var seat_a := _centre_of(seated[a])
			var seat_b := _centre_of(seated[b])
			var dx := board_a.get_center().x - board_b.get_center().x
			var dy := board_a.get_center().y - board_b.get_center().y
			if absf(dx) > 0.02 and signf(dx) != signf(seat_a.x - seat_b.x):
				agree = false
				notes.append("%s/%s left-right" % [a, b])
			if absf(dy) > 0.02 and signf(dy) != signf(seat_a.y - seat_b.y):
				agree = false
				notes.append("%s/%s near-far" % [a, b])
			var overlap_board := board_a.grow(-0.01).intersects(board_b.grow(-0.01))
			var overlap_seated := not Geometry2D.intersect_polygons(seated[a], seated[b]).is_empty()
			if overlap_board != overlap_seated:
				agree = false
				notes.append("%s/%s overlap" % [a, b])
	t._check(agree, "each pair lies on the same side, nearer or farther, and overlaps alike in both views at %s %s" % [window_size, notes])
	var handling_on_board: Rect2 = board[HANDLING]
	var bible_on_board: Rect2 = board[BIBLE]
	t._check(handling_on_board.intersects(bible_on_board), "the playtest desk has an overlapping pair to compare at %s" % window_size)
	t._check(desk.size.is_equal_approx(DeskProjection.REFERENCE_BOARD) and absf(desk.get_center().x - screen.get_center().x) < 1.0,
		"the board's desk is always the projection's reference size, centred, at %s" % window_size)
	var same := true
	for id in ids:
		var object := office.desk_object_for(id)
		var expected := DeskProjection.board_part(office.session.workspace.desk_entry(id).position, object.size, object.footprint())
		same = same and (board[id] as Rect2).position.distance_to(expected.position) < 0.002 and (board[id] as Rect2).size.distance_to(expected.size) < 0.002
	t._check(same, "the seated view places each thing exactly where the board does (board space) at %s" % window_size)
	var header_ok := true
	for button: Button in office.board.header_buttons():
		var rect := button.get_global_rect()
		header_ok = header_ok and t._inside(rect, screen) and not rect.grow(-0.5).intersects(desk) and rect.size.x >= 80.0 and rect.size.y >= 44.0
	t._check(header_ok, "the board's Notebook, Compare and way back are on screen, off its desk and large enough to press at %s" % window_size)
	t._check(t._inside(desk, screen) and desk.size.x > 300 and desk.size.y > 150, "the board's desk fills the screen below its header at %s" % window_size)
	await t._free(office)


## The seated desk is a work zone: nothing on it moves, opens or is put away there; any
## press opens the board. Keyboard: Enter on it, Escape back, focus returned to it.
func _test_seated_desk_is_a_work_zone() -> void:
	var office := await _playtest_office("desk_zone")
	var surface := office.desk_surface
	var desk_before := JSON.stringify(SaveCodec.encode(office.session)["workspace"]["desk"])
	t._check(not office.book_object_for(HANDLING).is_visible_in_tree() and not office.board.visible,
		"seated, the desk objects (with their Move and Put away) are not shown; only the perspective")
	t._check(not office.put_away(HANDLING) and not office.open_book(HANDLING) and not office.open_artifact(PHOTO),
		"from the chair nothing on the desk is put away or opened directly")
	# A drag across the seated desk moves nothing: it is a press like any other.
	var outline := surface.outline_of(PHOTO)
	var at: Vector2 = surface.get_global_transform() * _centre_of(outline)
	t._drag(at, Vector2(-200, 40))
	await t._frames(2)
	t._check(JSON.stringify(SaveCodec.encode(office.session)["workspace"]["desk"]) == desk_before and office.is_at_board(),
		"a drag on the seated desk moves nothing and opens the board")
	await t.back_to_chair(office)
	t._check(surface.has_focus(), "back in the chair, focus returns to the desk")
	# A press on a thing: the board, with that thing in focus.
	outline = surface.outline_of(MAPS_BOOK)
	t._click(surface.get_global_transform() * _centre_of(outline))
	await t._frames(2)
	t._check(office.is_at_board() and office.book_object_for(MAPS_BOOK).has_focus() and not office.reader.is_open(),
		"pressing a book in the seated view opens the board with it in focus, without opening it")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(office.is_at_desk() and surface.has_focus(), "Escape on the board returns to the chair, focus on the desk")
	# The keyboard: Enter on the focused desk opens the board.
	t._key(KEY_ENTER)
	await t._frames(2)
	var top := office.desk_object_for(BIBLE)
	t._check(office.is_at_board() and top.has_focus(), "Enter on the seated desk opens the board, focus on what lies on top")
	t._key(KEY_ENTER)
	await t._frames(2)
	t._check(office.scripture_reader.is_open(), "Enter there opens it")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(office.is_at_board() and top.has_focus(), "Escape closes it back to the board")
	t._click(t._centre(office.board.back_button()))
	await t._frames(2)
	# The drawers stay a separate entry.
	t._click(t._centre(office.desk_front))
	await t._frames(2)
	t._check(office.drawers_view.is_open() and not office.board.visible, "the desk front still opens the drawers, not the board")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(JSON.stringify(SaveCodec.encode(office.session)["workspace"]["desk"]) == desk_before, "nothing on the desk moved")
	await t._free(office)


func _test_seated_desk_by_touch() -> void:
	var office := await _playtest_office("desk_touch")
	t.root.size = PHONE_LANDSCAPE
	await t._frames(3)
	var surface := office.desk_surface
	var requests: Array[int] = [0]
	surface.work_requested.connect(func(_id: StringName) -> void: requests[0] += 1)
	var at: Vector2 = t._to_window(surface.get_global_transform() * _centre_of(surface.outline_of(PHOTO)))
	t._touch(at, true)
	t._touch(at, false)
	await t._frames(2)
	t._check(requests[0] == 1 and office.is_at_board() and office.artifact_object_for(PHOTO).has_focus(),
		"a finger's tap on the photograph as seen from the chair opens the board once, at it")
	var back: Vector2 = t._to_window(t._centre(office.board.back_button()))
	t._touch(back, true)
	t._touch(back, false)
	await t._frames(2)
	t._check(office.is_at_desk(), "a tap on \"Back to your chair\" sits back down")
	await t._free(office)


# --- Office: moving an object does not move the player ---------------------------------------

func _test_take_from_every_storage() -> void:
	var office := await _playtest_office("desk_take")
	var session := office.session
	var already := {}
	for id in session.desk_resources():
		already[id] = session.workspace.desk_entry(id).position
	# The shelf: two in a row.
	await t.go_to(office, office.bookcase)
	t._click(t._centre(office.bookcase))
	await t._frames(2)
	var shelf := office.shelf_view
	var listed := shelf.shown_resources()
	await t.click_visible(shelf.take_button(DAYBOOK))
	await t._frames(2)
	t._check(shelf.is_open() and office.facing() == OfficeRoom.LEFT and session.is_on_desk(DAYBOOK) and shelf.take_button(DAYBOOK) == null
		and shelf.shown_resources() == listed, "taken from the shelf, the daybook is on the desk; the shelf stays open, listing the same books")
	var focused := shelf.get_viewport().gui_get_focus_owner()
	t._check(focused != null and shelf.is_ancestor_of(focused) and focused is Button and (focused as Button).text.begins_with("Take"),
		"focus moves on to another book's Take to desk")
	await t.click_visible(shelf.take_button(SURVEY))
	await t._frames(2)
	t._check(shelf.is_open() and session.is_on_desk(SURVEY) and session.desk_resources().count(DAYBOOK) == 1
		and session.desk_resources().count(SURVEY) == 1, "a second book is taken straight after, each once")
	t._check(office.spine_for(DAYBOOK).disabled and office.spine_for(DAYBOOK).accessibility_name.contains("on the desk")
		and shelf.displayed_text().contains("On the desk"), "books on the desk are shown as such, not offered again")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.LEFT and office.bookcase.has_focus(), "Escape returns to the left wall, focus on the bookcase")
	# The tray.
	await t.go_to(office, office.correspondence_tray)
	t._click(t._centre(office.correspondence_tray))
	await t._frames(2)
	await t.click_visible(office.inbox_view.take_button(LETTER))
	await t._frames(2)
	t._check(office.inbox_view.is_open() and office.facing() == OfficeRoom.REAR and session.is_on_desk(LETTER)
		and office.inbox_view.letter_button(LETTER).disabled and session.is_unread(LETTER),
		"the letter is taken from the tray without leaving it; still unread")
	office.inbox_view.close()
	# The cabinet (nothing left there to take once the photograph is on the desk).
	await t.go_to(office, office.specimen_cabinet)
	t._click(t._centre(office.specimen_cabinet))
	await t._frames(2)
	t._check(office.cabinet_view.take_button(PHOTO) == null and office.cabinet_view.displayed_text().contains("On the desk"),
		"the cabinet shows the photograph as on the desk, with nothing to take")
	office.cabinet_view.close()
	# A drawer.
	await t.back_to_chair(office)
	t._click(t._centre(office.desk_front))
	await t._frames(2)
	await t.click_visible(office.drawers_view.drawer_button(CENTRE))
	await t._frames(2)
	var drawer := office.drawer_view
	await t.click_visible(drawer.take_button(NOTICE))
	await t._frames(2)
	await t.click_visible(drawer.take_button(WIPER))
	await t._frames(2)
	t._check(drawer.is_open() and drawer.drawer_id() == CENTRE and session.is_on_desk(NOTICE) and session.is_on_desk(WIPER)
		and drawer.take_button(NOTICE) == null and drawer.take_button(WIPER) == null and drawer.close_button().has_focus(),
		"both things in the central drawer are taken without leaving it; focus is left on the way back")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._key(KEY_ESCAPE)
	await t._frames(1)
	var moved := false
	for id: StringName in already:
		moved = moved or not session.workspace.desk_entry(id).position.is_equal_approx(already[id])
	t._check(office.is_at_desk() and not moved, "back in the chair; nothing that lay on the desk has moved")
	t._check(office.desk_surface.item_ids() == session.desk_resources() and session.desk_resources().size() == 9,
		"the seated desk shows everything taken, once each")
	await t._free(office)


## In a scrolled list, taking keeps the list where it was.
func _test_take_keeps_scroll(window_size := PHONE_LANDSCAPE) -> void:
	var office := await _playtest_office("desk_scroll")
	t.root.size = window_size
	await t._frames(3)
	office.turn_to(OfficeRoom.LEFT)
	office.open_shelf()
	await t._frames(3)
	var shelf := office.shelf_view
	var scroll: ScrollContainer = shelf._scroll
	var takeable := shelf.shown_resources().filter(func(id: StringName) -> bool: return shelf.take_button(id) != null)
	var last: StringName = takeable.back()
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await t._frames(3)
	var offset := scroll.scroll_vertical
	t._check(offset > 0 and t._inside(shelf.take_button(last).get_global_rect(), scroll.get_global_rect()),
		"the shelf is scrolled to the end, its last book's Take to desk in view, at %s" % window_size)
	t._click(t._to_window(t._centre(shelf.take_button(last))))
	await t._frames(3)
	t._check(office.session.is_on_desk(last) and shelf.is_open() and scroll.scroll_vertical == offset,
		"taking it keeps the shelf open and scrolled where it was at %s" % window_size)
	await t._free(office)


func _test_put_away_stays_at_board() -> void:
	var office := await _playtest_office("desk_put_away")
	var session := office.session
	await t.lay_on_desk(office, [LETTER])
	await t.open_board(office)
	var tab_focus := func() -> bool:
		for tab: Control in [office.turn_left_button, office.turn_right_button, office.turn_around_button]:
			if tab.has_focus():
				return true
		return false
	# The far-right book by mouse; the others, partly under what lies on top of them, by
	# keyboard (focus their Put away, then Enter), as a player would reach a covered button.
	for entry: Array in [[MAPS_BOOK, "on the bookshelf"], [PHOTO, "in the specimen cabinet"], [LETTER, "in the correspondence tray"]]:
		var id: StringName = entry[0]
		var others := {}
		for other in session.desk_resources():
			if other != id:
				others[other] = session.workspace.desk_entry(other).position
		var object := office.desk_object_for(id)
		var button: Button = object.put_away_button()
		if id == MAPS_BOOK:
			await t.click_visible(button)
		else:
			button.grab_focus()
			t._key(KEY_ENTER)
		await t._frames(2)
		var still := true
		for other: StringName in others:
			still = still and session.workspace.desk_entry(other).position == others[other]
		var focused := office.get_viewport().gui_get_focus_owner()
		t._check(not session.is_on_desk(id) and office.is_at_board() and office.board.status_text().contains(entry[1])
			and focused != null and office.board.is_ancestor_of(focused) and not tab_focus.call(),
			"%s is put away %s; the player stays at the board, focus on the board" % [id, entry[1]])
		t._check(still and office.desk_surface.item_ids() == session.desk_resources(), "nothing else on the desk moved (%s)" % id)
	# The Bible, on top, by touch.
	var bible := office.book_object_for(BIBLE)
	var at: Vector2 = t._to_window(t._centre(bible.put_away_button()))
	t._touch(at, true)
	t._touch(at, false)
	await t._frames(2)
	t._check(not session.is_on_desk(BIBLE) and office.is_at_board() and office.book_object_for(HANDLING).has_focus(),
		"put away by touch, focus goes to what now lies on top")
	# The last one: the desk is clear, focus on the way back.
	await t.click_visible(office.book_object_for(HANDLING).put_away_button())
	await t._frames(2)
	t._check(session.desk_resources().is_empty() and office.board.back_button().has_focus() and office.is_at_board(),
		"with the desk clear, focus is on the way back to the chair")
	await t.back_to_chair(office)
	t._check(office.desk_surface.item_ids().is_empty(), "the seated desk is clear too")
	await t._free(office)


# --- Office: views opened from the board -------------------------------------------------------

func _test_views_return_to_board() -> void:
	var office := await _playtest_office("desk_returns")
	await t.open_board(office)
	var maps := office.book_object_for(MAPS_BOOK)
	t._click(t._centre(maps))
	await t._frames(2)
	t._check(office.reader.is_open() and office.reader.close_button().text == "Back to desk" and office.facing() == OfficeRoom.BOARD,
		"a book opens over the board")
	t._check(office.board.is_covered(), "the board takes no input under the reader")
	t._click(t._centre(office.reader.close_button()))
	await t._frames(2)
	t._check(office.is_at_board() and maps.has_focus() and not office.board.is_covered(), "closing it returns to the board, focus on the book")
	var photo := office.artifact_object_for(PHOTO)
	t._click(t._centre(photo))
	await t._frames(2)
	t._check(office.inspection_view.is_open() and office.facing() == OfficeRoom.BOARD, "the photograph opens for inspection over the board")
	await t.click_visible(office.inspection_view.compare_button())
	await t._frames(2)
	t._check(office.comparison_view.is_open() and office.facing() == OfficeRoom.BOARD, "Compare from it opens the comparison at the board")
	await t.click_visible(office.comparison_view.close_button())
	await t._frames(2)
	t._check(office.inspection_view.is_open() and office.inspection_view.artifact_id() == PHOTO, "closing the comparison returns to the inspection")
	await t.click_visible(office.inspection_view.close_button())
	await t._frames(2)
	t._check(office.is_at_board() and photo.has_focus(), "and that to the board, focus on the photograph")
	# The header: the notebook and the comparison, each returning to the board.
	await t.click_visible(office.board.notebook_button())
	await t._frames(2)
	t._check(office.notebook.is_open() and office.facing() == OfficeRoom.BOARD, "Notebook on the board opens the notebook there")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(office.is_at_board() and office.board.notebook_button().has_focus(), "Escape returns to the board, focus on Notebook")
	await t.click_visible(office.board.compare_button())
	await t._frames(2)
	t._check(office.comparison_view.is_open() and office.facing() == OfficeRoom.BOARD, "Compare on the board opens the comparison there")
	await t.click_visible(office.comparison_view.close_button())
	await t._frames(2)
	t._check(office.is_at_board() and office.board.compare_button().has_focus(), "closing it returns to the board, focus on Compare")
	await t.back_to_chair(office)
	t._click(t._centre(office.notebook_button))
	await t._frames(2)
	t._check(office.notebook.is_open() and office.facing() == OfficeRoom.DESK, "the notebook still opens from the chair")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(office.is_at_desk() and office.notebook_button.has_focus(), "and closes back to it")
	await t._free(office)


# --- Office: arranging on the board ---------------------------------------------------------------

func _test_board_input() -> void:
	var office := await _playtest_office("desk_input")
	var session := office.session
	await t.open_board(office)
	var maps := office.book_object_for(MAPS_BOOK)
	# Drag (mouse).
	var from := session.workspace.desk_entry(MAPS_BOOK).position
	t._drag(t._centre(maps) + Vector2(0, -40), Vector2(-120, 60))
	await t._frames(2)
	t._check(not session.workspace.desk_entry(MAPS_BOOK).position.is_equal_approx(from) and session.desk_resources().back() == MAPS_BOOK
		and office.is_at_board() and not office.reader.is_open(), "a drag on the board moves the book and lays it on top, opening nothing")
	await t.back_to_chair(office)
	t._check(office.desk_surface.item_ids().back() == MAPS_BOOK, "the seated view shows it on top too")
	await t.open_board(office)
	# Move, then a tap (synthetic touch).
	var photo := office.artifact_object_for(PHOTO)
	var move: Vector2 = t._to_window(t._centre(photo.move_button()))
	t._touch(move, true)
	t._touch(move, false)
	await t._frames(1)
	t._check(office.workspace.is_placing(), "Move by touch begins placing the photograph")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(not office.workspace.is_placing() and office.is_at_board(), "Escape cancels placing first, staying at the board")
	t._touch(move, true)
	t._touch(move, false)
	await t._frames(1)
	var target := office.workspace.get_global_rect().position + office.workspace.size * Vector2(0.85, 0.8)
	t._touch(t._to_window(target), true)
	t._touch(t._to_window(target), false)
	await t._frames(2)
	t._check(not office.workspace.is_placing() and photo.get_global_rect().has_point(target)
		and session.workspace.desk_entry(PHOTO).position.is_equal_approx(photo.normalized_position) and session.desk_resources().back() == PHOTO,
		"Move then a tap places it there, on top, and the place is recorded")
	# Under the board, the walls and their tabs take nothing.
	t._click(t._centre(office.turn_left_button))
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.BOARD, "the ways to turn do not react under the board")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(office.is_at_desk(), "Escape returns to the chair")
	await t._free(office)


# --- Office: arrivals and visitors ----------------------------------------------------------------

func _test_arrivals_and_visitors() -> void:
	var office := await _playtest_office("desk_arrivals")
	var arrivals := office.arrivals
	var window := office.office_window
	t._check(office.open_board(), "the board opens")
	t._check(arrivals.advance(1000.0) == &"" and not window.is_passer_visible() and office.door.state == OfficeDoor.State.QUIET
		and office.session.expected_arrivals() == [HENRY], "at the board the arrival waits: no figure passes, nobody knocks")
	await t.back_to_chair(office)
	arrivals.advance(0.25)
	t._check(window.is_passer_visible(), "back in the chair, the figure passes the window")
	t._check(office.open_board() and arrivals.advance(1000.0) == &"", "looking down at the board again suspends it once more")
	await t.back_to_chair(office)
	t._check(await t.arrive_all(office) == 1 and office.session.is_at_door(HENRY), "back in the chair he arrives, once")
	await t.answer_and_invite(office, HENRY)
	t._check(office.session.seated_case_id() == HENRY and office.visitor_view.is_open(), "he is seated across the desk")
	t._check(not office.open_board() and office.facing() == OfficeRoom.DESK, "with a visitor seated the board is not opened (provisional)")
	t._click(office.desk_surface.get_global_rect().get_center())
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.DESK and office.visitor_view.is_open(), "a press on the seated desk under the consultation does nothing")
	# Edith, asked back, consults the notebook with her seated.
	for i in 2:  # "Not now", then seeing him out
		if office.visitor_view.is_open():
			t._click(t._centre(office.visitor_view.close_button()))
			await t._frames(2)
	t._check(not office.is_modal_open() and office.session.seated_case_id() == &"", "he goes home; the chair is empty")
	await t.call_back(office, EDITH)
	t._check(office.session.seated_case_id() == EDITH and not office.open_board(), "asked back, Edith is seated; the board stays closed")
	t._click(t._centre(office.visitor_view.secondary_button()))
	await t._frames(2)
	t._check(office.notebook.is_open() and office.session.seated_case_id() == EDITH, "the notebook can still be consulted with her seated")
	t._click(t._centre(office.notebook.close_button()))
	await t._frames(2)
	t._check(office.visitor_view.is_open() and office.facing() == OfficeRoom.DESK, "closing it returns to the consultation, in the chair")
	await t._free(office)


# --- Office: persistence -------------------------------------------------------------------------

func _test_persistence() -> void:
	var path: String = t.save_slot("desk_persist")
	_write(path, FileAccess.get_file_as_string(PLAYTEST))
	var office: HistorianOffice = await t._new_office(path)
	await t.open_board(office)
	t._drag(t._centre(office.book_object_for(HANDLING)) + Vector2(0, -40), Vector2(300, -80))
	await t._frames(2)
	var arranged := _desk_of(office)
	var outlines := {}
	for id in office.session.desk_resources():
		outlines[id] = office.desk_surface.outline_of(id)
	await t._free(office)
	office = await t._new_office(path)
	t._check(office.is_at_board() and _desk_of(office) == arranged, "restarted at the board: the player is there, the desk exactly as left")
	await t.back_to_chair(office)
	var same := true
	for id: StringName in outlines:
		var now := office.desk_surface.outline_of(id)
		for i in 4:
			same = same and now[i].distance_to(outlines[id][i]) < 0.5
	t._check(same and office.desk_surface.item_ids() == office.session.desk_resources(), "the seated view draws it the same after a restart")
	await t.advance_calendar(office)
	t._check(_desk_of(office) == arranged and office.session.progress.day == 4, "a new day leaves the desk as it was")
	await t._free(office)
	office = await t._new_office(path)
	await t.open_board(office)
	office.open_book(MAPS_BOOK)
	await t._frames(1)
	await t._free(office)
	office = await t._new_office(path)
	t._check(office.reader.is_open() and office.reader.close_button().text == "Back to desk" and office.facing() == OfficeRoom.BOARD,
		"restarted reading from the desk: the book is open over the board")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(office.is_at_board() and office.book_object_for(MAPS_BOOK).has_focus() and _desk_of(office) == arranged,
		"closing it shows the board, the book in focus, the desk as it was")
	await t._free(office)


func _test_invalid_save_in_office() -> void:
	var path: String = t.save_slot("desk_invalid")
	var session := GameSession.new(_library)
	session.turn_to(OfficeRoom.BOARD)
	var good := SaveCodec.encode(session)
	session.set_open_view(WorkspaceState.VIEW_BOOK, HANDLING)
	var bad: Dictionary = JSON.parse_string(JSON.stringify(SaveCodec.encode(session)))
	bad["workspace"]["facing"] = ""
	_write(path, JSON.stringify(bad))
	_write(path.get_basename() + ".backup.json", JSON.stringify(good))
	var office: HistorianOffice = await t._new_office(path)
	t._check(office.save_notice_text().contains("restored from its backup"),
		"a save reading a desk book in the chair is refused, and the backup restored with a notice")
	t._click(t._centre(office.save_notice_button(0)))
	await t._frames(2)
	t._check(office.is_at_board() and not office.reader.is_open(), "after Continue the player is at the board, as the backup says")
	await t._free(office)


## Real Build 011 saves open as they were: a book read from the desk over the board, a
## drawer's inspection over the drawer, a seated visitor's notebook in the chair. The
## first save writes version 10 and keeps the Build 011 file as the backup.
func _test_build011_saves_in_office() -> void:
	var path: String = t.save_slot("desk_build011")
	var keys := BUILD011_SAVES.keys()
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(keys[0]))
	_write(path, FileAccess.get_file_as_string(keys[0]))
	var office: HistorianOffice = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.reader.is_open() and office.reader.close_button().text == "Back to desk"
		and office.facing() == OfficeRoom.BOARD, "a Build 011 save reading from the desk reopens the book over the board, without a notice")
	t._check(JSON.stringify(t.without_build014(SaveCodec.encode(office.session))["workspace"]["desk"]) == JSON.stringify(raw["workspace"]["desk"]),
		"its desk is kept exactly: what lies there, where and in what order")
	office.reader.close()
	await t._frames(2)
	var written: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var backup: Variant = JSON.parse_string(FileAccess.get_file_as_string(path.get_basename() + ".backup.json"))
	t._check(office.is_at_board() and office.book_object_for(DAYBOOK).has_focus(), "closing it shows the board, the book in focus")
	t._check(written is Dictionary and written["save_version"] == SaveCodec.SAVE_VERSION and written["workspace"]["facing"] == "board"
		and backup is Dictionary and backup["save_version"] == 9, "the first save writes the current version, keeping the Build 011 file as the backup")
	await t._free(office)
	_write(path, FileAccess.get_file_as_string(keys[1]))
	DirAccess.remove_absolute(path.get_basename() + ".backup.json")
	office = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.comparison_view.is_open() and office.facing() == OfficeRoom.BOARD,
		"a Build 011 save comparing from a desk photograph reopens the comparison at the board")
	await t.click_visible(office.comparison_view.close_button())
	await t._frames(2)
	t._check(office.inspection_view.is_open() and office.inspection_view.artifact_id() == PHOTO, "closing it returns to the photograph")
	await t.click_visible(office.inspection_view.close_button())
	await t._frames(2)
	t._check(office.is_at_board(), "and that to the board")
	await t._free(office)
	_write(path, FileAccess.get_file_as_string(keys[3]))
	DirAccess.remove_absolute(path.get_basename() + ".backup.json")
	office = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.inspection_view.is_open() and office.inspection_view.close_button().text == "Back to drawer"
		and office.facing() == OfficeRoom.DESK, "a Build 011 save inspecting from a drawer reopens it over the drawer, in the chair")
	await t._free(office)
	_write(path, FileAccess.get_file_as_string(keys[4]))
	DirAccess.remove_absolute(path.get_basename() + ".backup.json")
	office = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.notebook.is_open() and office.session.seated_case_id() == EDITH
		and office.facing() == OfficeRoom.DESK, "a Build 011 save with the notebook open beside a seated visitor reopens it, in the chair")
	await t._free(office)


# --- Helpers ---------------------------------------------------------------------------------

func _playtest_office(slot_name: String) -> HistorianOffice:
	var path: String = t.save_slot(slot_name)
	_write(path, FileAccess.get_file_as_string(PLAYTEST))
	return await t._new_office(path)


func _desk_of(office: HistorianOffice) -> String:
	return JSON.stringify(SaveCodec.encode(office.session)["workspace"]["desk"])


func _centre_of(quad: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for point in quad:
		sum += point
	return sum / maxf(quad.size(), 1.0)


func _without_facing(encoded: Dictionary) -> String:
	var copy: Dictionary = JSON.parse_string(JSON.stringify(encoded))
	copy["workspace"].erase("facing")
	return JSON.stringify(copy)


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
