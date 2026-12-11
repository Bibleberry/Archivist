class_name RoomTests
extends RefCounted
## Build 011 (the room): the office as one room seen from four fixed perspectives. The
## rules (OfficeRoom's ring and the walls the storage fixtures stand against; the
## session's facing, refused while anything is open over the view or a visitor is
## seated); save version 9 with the migration of real Build 010 saves and the refusal
## of impossible ones; the playtest save; and the office: the layout of the ways to
## turn and of each wall at the base size, in phone landscape and in a tall window;
## turning by mouse, synthetic touch and keyboard; each fixture reached on its wall,
## with every close-up, reader, inspection and comparison returning where it was
## opened; taking to the desk and putting away; the drawers; arrivals while standing
## at a wall; a seated visitor; restarts at every wall and inside nested views; and a
## real Build 010 save opened in the office. Office checks use real clicks, keys and
## synthetic touch; they cannot prove how it looks or feels on a device.

const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"
const HANDLING := &"book_demo_handling_old_books"
const DAYBOOK := &"book_demo_market_daybook"
const LETTER := &"book_demo_professor_letter"
const PHOTO := &"artifact_demo_mounted_photograph"
const P_BACK := &"view_demo_mounted_photograph_back"
const SHELF := BookData.STORAGE_BOOKSHELF
const TRAY := BookData.STORAGE_CORRESPONDENCE
const CABINET := ArtifactData.STORAGE_CABINET
const BUILD010_SAVES: Dictionary[String, StringName] = {
	"res://tests/fixtures/save_build010_shelf_reading.json": OfficeRoom.LEFT,
	"res://tests/fixtures/save_build010_cabinet_compare.json": OfficeRoom.RIGHT,
	"res://tests/fixtures/save_build010_telephone.json": OfficeRoom.REAR,
	"res://tests/fixtures/save_build010_seated.json": OfficeRoom.DESK,
}
const OLDER_SAVES: PackedStringArray = [
	"res://tests/fixtures/save_build003_in_progress.json",
	"res://tests/fixtures/save_build004_two_open.json",
	"res://tests/fixtures/save_build004_visitor_waiting.json",
	"res://tests/fixtures/save_build005_door_and_open.json",
	"res://tests/fixtures/save_build006_open_inquiry.json",
	"res://tests/fixtures/save_build007_open_inquiry.json",
	"res://tests/fixtures/save_build008_open_token.json",
	"res://tests/fixtures/save_build008_completed_archive.json",
	"res://tests/fixtures/save_build009_open_comparison.json",
	"res://tests/fixtures/save_build009_day3_desk.json",
	"res://tests/fixtures/playtest_build010.json",
]
const PLAYTEST := "res://tests/fixtures/playtest_build011.json"
const PHONE_LANDSCAPE := Vector2i(800, 360)
const TALL := Vector2i(956, 1027)
const WALLS: Array[StringName] = [OfficeRoom.LEFT, OfficeRoom.REAR, OfficeRoom.RIGHT]

var t
var _library: LibraryLoader.Result


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(t.LIBRARY)
	_test_room_rules()
	_test_session_facing()
	_test_save_version9()
	_test_migration_of_build010_saves()
	_test_invalid_saves()
	_test_playtest_fixture()
	for size: Vector2i in [t.BASE_SIZE, PHONE_LANDSCAPE, TALL]:
		await _test_layout(size)
	await _test_turning_by_pointer(t.BASE_SIZE, false)
	await _test_turning_by_pointer(PHONE_LANDSCAPE, true)
	await _test_turning_by_pointer(PHONE_LANDSCAPE, false)
	await _test_keyboard()
	await _test_fixtures_and_returns()
	await _test_comparison_returns()
	await _test_take_and_put_away()
	await _test_drawers_unchanged()
	await _test_arrivals_at_walls()
	await _test_seated_visitor()
	await _test_restarts()
	await _test_invalid_save_in_office()
	await _test_build010_saves_in_office()


# --- Rules -------------------------------------------------------------------------------

func _test_room_rules() -> void:
	var ring: Array[StringName] = []
	var facing := OfficeRoom.DESK
	for i in 4:
		ring.append(facing)
		facing = OfficeRoom.turn_left(facing)
	t._check(ring == [OfficeRoom.DESK, OfficeRoom.LEFT, OfficeRoom.REAR, OfficeRoom.RIGHT] and facing == OfficeRoom.DESK,
		"turning left from the chair faces the left wall, the rear wall, the right wall, and the desk again")
	var undone := true
	for from: StringName in OfficeRoom.RING:
		undone = undone and OfficeRoom.turn_right(OfficeRoom.turn_left(from)) == from
		undone = undone and OfficeRoom.turn_around(OfficeRoom.turn_around(from)) == from
	t._check(undone, "a turn to the right undoes a turn to the left, and turning around twice faces the same way")
	t._check(OfficeRoom.turn_around(OfficeRoom.DESK) == OfficeRoom.REAR and OfficeRoom.turn_around(OfficeRoom.LEFT) == OfficeRoom.RIGHT,
		"turning around faces the opposite wall")
	t._check(OfficeRoom.turn_between(OfficeRoom.DESK, OfficeRoom.LEFT) == -1 and OfficeRoom.turn_between(OfficeRoom.DESK, OfficeRoom.RIGHT) == 1
		and OfficeRoom.turn_between(OfficeRoom.DESK, OfficeRoom.REAR) == 2 and OfficeRoom.turn_between(OfficeRoom.LEFT, OfficeRoom.DESK) == 1
		and OfficeRoom.turn_between(OfficeRoom.REAR, OfficeRoom.REAR) == 0, "each pair of facings is a quarter turn either way, or around")
	t._check(not OfficeRoom.is_facing(&"ceiling") and OfficeRoom.turn_left(&"ceiling") == OfficeRoom.DESK, "there are only four perspectives")
	t._check(OfficeRoom.wall_of(WorkspaceState.VIEW_SHELF) == OfficeRoom.LEFT and OfficeRoom.wall_of(WorkspaceState.VIEW_CABINET) == OfficeRoom.RIGHT
		and OfficeRoom.wall_of(WorkspaceState.VIEW_INBOX) == OfficeRoom.REAR and OfficeRoom.wall_of(WorkspaceState.VIEW_TELEPHONE) == OfficeRoom.REAR,
		"the bookcase stands on the left wall, the specimen cabinet on the right, the tray and telephone at the rear")
	var seated_views: Array[StringName] = [WorkspaceState.VIEW_MAP, WorkspaceState.VIEW_NOTEBOOK, WorkspaceState.VIEW_DRAWERS,
		WorkspaceState.VIEW_DRAWER, WorkspaceState.VIEW_DOORWAY, WorkspaceState.VIEW_VISITOR, &"calendar"]
	t._check(seated_views.all(func(kind: StringName) -> bool: return OfficeRoom.wall_of(kind) == OfficeRoom.DESK),
		"the map, notebook, calendar, drawers, door and visitor belong to the seated view")
	t._check(OfficeRoom.wall_of_storage(SHELF) == OfficeRoom.LEFT and OfficeRoom.wall_of_storage(TRAY) == OfficeRoom.REAR
		and OfficeRoom.wall_of_storage(CABINET) == OfficeRoom.RIGHT and OfficeRoom.wall_of_storage(DeskData.STORAGE) == OfficeRoom.DESK,
		"each home storage is reached from its fixture's wall; the drawers from the chair")
	t._check(OfficeRoom.facing_for(WorkspaceState.VIEW_BOOK, WorkspaceState.VIEW_SHELF) == OfficeRoom.LEFT
		and OfficeRoom.facing_for(WorkspaceState.VIEW_BOOK, WorkspaceState.VIEW_INBOX) == OfficeRoom.REAR
		and OfficeRoom.facing_for(WorkspaceState.VIEW_ARTIFACT, WorkspaceState.VIEW_CABINET) == OfficeRoom.RIGHT
		and OfficeRoom.facing_for(WorkspaceState.VIEW_BOOK, WorkspaceState.VIEW_NONE) == OfficeRoom.DESK
		and OfficeRoom.facing_for(WorkspaceState.VIEW_BOOK, WorkspaceState.VIEW_DRAWER) == OfficeRoom.DESK
		and OfficeRoom.facing_for(WorkspaceState.VIEW_NONE, WorkspaceState.VIEW_NONE) == OfficeRoom.ANY,
		"a book or artifact read from a storage close-up is read at that close-up's wall; with nothing open, any facing will do")
	t._check(OfficeRoom.facing_for(WorkspaceState.VIEW_COMPARE, &"", WorkspaceState.VIEW_ARTIFACT, WorkspaceState.VIEW_CABINET) == OfficeRoom.RIGHT
		and OfficeRoom.facing_for(WorkspaceState.VIEW_COMPARE, &"", WorkspaceState.VIEW_BOOK, WorkspaceState.VIEW_SHELF) == OfficeRoom.LEFT
		and OfficeRoom.facing_for(WorkspaceState.VIEW_COMPARE, &"") == OfficeRoom.DESK,
		"a comparison belongs where the view it returns to is; opened at the desk, at the desk")
	t._check(OfficeRoom.allowed_facings(WorkspaceState.VIEW_COMPARE, &"", WorkspaceState.VIEW_ARTIFACT, WorkspaceState.VIEW_CABINET).is_empty()
		and OfficeRoom.allowed_facings(WorkspaceState.VIEW_COMPARE, &"", WorkspaceState.VIEW_BOOK, WorkspaceState.VIEW_SHELF).is_empty()
		and OfficeRoom.allowed_facings(WorkspaceState.VIEW_COMPARE, &"") == [OfficeRoom.BOARD],
		"but it is open only at the board (Build 012 acceptance correction): never at a wall")
	t._check(OfficeRoom.facing_problem(OfficeRoom.LEFT, WorkspaceState.VIEW_SHELF, &"", &"", &"", false).is_empty()
		and OfficeRoom.facing_problem(OfficeRoom.REAR, WorkspaceState.VIEW_SHELF, &"", &"", &"", false).contains("left wall")
		and OfficeRoom.facing_problem(OfficeRoom.LEFT, &"", &"", &"", &"", true).contains("visitor seated")
		and OfficeRoom.facing_problem(&"up", &"", &"", &"", &"", false).contains("not one of"),
		"impossible combinations are explained")
	t._check(OfficeRoom.place_of(WorkspaceState.VIEW_TELEPHONE) == "on the rear wall" and OfficeRoom.place_of(WorkspaceState.VIEW_MAP) == "beside the desk",
		"places are named for the player from the same table")


func _test_session_facing() -> void:
	var session := GameSession.new(_library)
	var before := _without_facing(SaveCodec.encode(session))
	var changes: Array[int] = [0]
	session.changed.connect(func() -> void: changes[0] += 1)
	t._check(session.workspace.facing == OfficeRoom.DESK, "a new game starts in the chair")
	t._check(session.turn_to(OfficeRoom.LEFT) and session.workspace.facing == OfficeRoom.LEFT and changes[0] == 1,
		"turning changes the facing, once")
	t._check(session.turn_to(OfficeRoom.LEFT) and changes[0] == 1, "turning to where the player already faces changes nothing")
	t._check(_without_facing(SaveCodec.encode(session)) == before and session.progress.day == 1,
		"turning moves nothing on the desk, finds nothing and takes no time")
	t._check(not session.turn_to(&"ceiling") and session.workspace.facing == OfficeRoom.LEFT, "there is no fifth way to face")
	t._check(session.set_open_view(WorkspaceState.VIEW_SHELF) and not session.turn_to(OfficeRoom.REAR),
		"the shelf opens at the left wall, and the player cannot turn away while it is open")
	session.set_open_view(WorkspaceState.VIEW_NONE)
	t._check(not session.set_open_view(WorkspaceState.VIEW_INBOX) and not session.set_open_view(WorkspaceState.VIEW_MAP)
		and not session.set_open_view(WorkspaceState.VIEW_DRAWERS) and not session.open_comparison_view(),
		"from the left wall the tray, map, drawers and comparison cannot be opened")
	t._check(session.set_open_view(WorkspaceState.VIEW_BOOK, DAYBOOK, WorkspaceState.VIEW_SHELF)
		and not session.set_open_view(WorkspaceState.VIEW_BOOK, HANDLING), "a book is read here from the shelf, not from the desk")
	session.set_open_view(WorkspaceState.VIEW_NONE)
	t._check(not session.seat_visitor(HENRY), "nobody is seated while the player stands at a wall")
	session.turn_to(OfficeRoom.DESK)
	session.announce_arrival(EDITH)
	t._check(session.seat_visitor(EDITH) and not session.turn_to(OfficeRoom.LEFT) and session.workspace.facing == OfficeRoom.DESK,
		"with a visitor seated across the desk the player stays in the chair")


func _test_save_version9() -> void:
	var session := GameSession.new(_library)
	session.turn_to(OfficeRoom.RIGHT)
	session.set_open_view(WorkspaceState.VIEW_ARTIFACT, PHOTO, WorkspaceState.VIEW_CABINET)
	var encoded := SaveCodec.encode(session)
	t._check(SaveCodec.SAVE_VERSION >= 9 and encoded["save_version"] == SaveCodec.SAVE_VERSION and encoded["workspace"]["facing"] == "right"
		and encoded["workspace"]["open_view"] == {"kind": "artifact", "id": String(PHOTO), "from": "cabinet"},
		"version 9 and later record the way the player faces, beside the view open there")
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(encoded)), _library)
	t._check(decoded.is_ok() and decoded.migrated_from == 0 and decoded.workspace.facing == OfficeRoom.RIGHT,
		"it loads back facing the right wall: %s" % "; ".join(decoded.errors))
	if decoded.is_ok():
		var again := GameSession.new(_library, decoded.progress, decoded.workspace)
		t._check(JSON.stringify(SaveCodec.encode(again)) == JSON.stringify(encoded) and not again.started_with_changes(),
			"exactly as it was, with nothing changed by loading")
	var seated := GameSession.new(_library)
	t._check(SaveCodec.encode(seated)["workspace"]["facing"] == "", "the chair is recorded as the empty facing")


## Real Build 010 saves (written by the version 8 encoder) migrate purely to version
## 9: the facing is derived from the view that was open, everything else is kept.
func _test_migration_of_build010_saves() -> void:
	for path: String in BUILD010_SAVES:
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		t._check(raw is Dictionary and raw["save_version"] == 8 and raw["content_version"] == "demo-7" and not raw["workspace"].has("facing"),
			"%s is a real Build 010 save, written by the version 8 encoder" % path.get_file())
		if not raw is Dictionary:
			continue
		var original := JSON.stringify(raw)
		var migrated := SaveCodec.migrate_v8(raw)
		var expected: Dictionary = JSON.parse_string(original)
		expected["save_version"] = 9
		expected["workspace"]["facing"] = String(BUILD010_SAVES[path])
		t._check(JSON.stringify(raw) == original and JSON.stringify(SaveCodec.migrate_v8(raw)) == JSON.stringify(migrated)
			and migrated == expected, "%s: migration to version 9 is pure and deterministic, and adds only the facing %s" % [
				path.get_file(), OfficeRoom.name_of(BUILD010_SAVES[path])])
		var decoded := SaveCodec.decode(raw, _library)
		t._check(decoded.is_ok() and decoded.migrated_from == 8 and decoded.workspace.facing == BUILD010_SAVES[path],
			"%s decodes as a version 8 save: %s" % [path.get_file(), "; ".join(decoded.errors)])
		if not decoded.is_ok():
			continue
		var session := GameSession.new(_library, decoded.progress, decoded.workspace)
		var again: Dictionary = t.without_build014(SaveCodec.encode(session))
		t.before_travel(again, JSON.parse_string(original)["content_version"])
		again["save_version"] = 8
		again["progress"].erase("phase")  # Build 013
		again["content_version"] = "demo-7"
		again["workspace"].erase("facing")
		# A comparison is settled at the desk (SaveCodec.settle_comparison): the only other change.
		var settled := SaveCodec.settle_comparison(SaveCodec.migrate_v9(migrated))
		var kept: Dictionary = JSON.parse_string(original)
		kept["workspace"]["open_view"] = settled["workspace"]["open_view"]
		kept["workspace"]["comparison"] = settled["workspace"]["comparison"]
		t._check(JSON.parse_string(JSON.stringify(again)) == JSON.parse_string(JSON.stringify(kept)) and not session.started_with_changes(),
			"%s: everything else is kept exactly; nothing is found, read or opened for the player" % path.get_file())
	# A view that needs a wall, with a visitor seated: the visitor wins, in the chair.
	var seated: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BUILD010_SAVES.keys()[3]))
	seated["workspace"]["open_view"] = {"kind": "shelf", "id": "", "from": ""}
	var fixed := SaveCodec.migrate_v8(seated)
	t._check(fixed["workspace"]["facing"] == "" and fixed["workspace"]["open_view"] == {"kind": "visitor", "id": String(EDITH), "from": ""},
		"a version 8 save open at the shelf with a visitor seated migrates to the seated visitor, in the chair")
	for path in OLDER_SAVES:
		var decoded := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(path)), _library)
		var allowed := OfficeRoom.allowed_facings(decoded.workspace.open_view, decoded.workspace.open_view_from,
			decoded.workspace.comparison_back_view, decoded.workspace.comparison_back_from) if decoded.is_ok() else []
		t._check(decoded.is_ok() and decoded.migrated_from < 9 and (allowed.has(decoded.workspace.facing)
			or allowed == [OfficeRoom.ANY] and decoded.workspace.facing == OfficeRoom.DESK),
			"%s migrates through to the current version, facing where its open view is: %s" % [path.get_file(), "; ".join(decoded.errors)])


func _test_invalid_saves() -> void:
	var session := GameSession.new(_library)
	session.turn_to(OfficeRoom.LEFT)
	session.set_open_view(WorkspaceState.VIEW_BOOK, DAYBOOK, WorkspaceState.VIEW_SHELF)
	var encoded := SaveCodec.encode(session)
	t._check(SaveCodec.decode(JSON.parse_string(JSON.stringify(encoded)), _library).is_ok(), "the base save decodes")
	var seated_raw: Dictionary = SaveCodec.migrate_v8(JSON.parse_string(FileAccess.get_file_as_string(BUILD010_SAVES.keys()[3])))
	var cases := {
		"an unknown facing": [encoded, func(d: Dictionary) -> void: d["workspace"]["facing"] = "ceiling"],
		"a facing that is not text": [encoded, func(d: Dictionary) -> void: d["workspace"]["facing"] = 3],
		"no facing": [encoded, func(d: Dictionary) -> void: d["workspace"].erase("facing")],
		"a book read from the shelf, facing the rear wall": [encoded, func(d: Dictionary) -> void: d["workspace"]["facing"] = "rear"],
		"a book read from the shelf, in the chair": [encoded, func(d: Dictionary) -> void: d["workspace"]["facing"] = ""],
		"the telephone open at the left wall": [encoded, func(d: Dictionary) -> void:
			d["workspace"]["open_view"] = {"kind": "telephone", "id": "", "from": ""}],
		"the map open at a wall": [encoded, func(d: Dictionary) -> void:
			d["workspace"]["open_view"] = {"kind": "map", "id": "map_demo_valley", "from": ""}],
		"a visitor seated while the player stands at a wall": [seated_raw, func(d: Dictionary) -> void:
			d["workspace"]["open_view"] = {"kind": "", "id": "", "from": ""}
			d["workspace"]["facing"] = "left"],
	}
	for label: String in cases:
		var mutated: Dictionary = JSON.parse_string(JSON.stringify(cases[label][0]))
		(cases[label][1] as Callable).call(mutated)
		var result := SaveCodec.decode(mutated, _library)
		t._check(result.status == SaveCodec.Status.INVALID and not result.errors.is_empty() and result.progress == null,
			"a save with %s is refused, never treated as a fresh game (%s)" % [label, "; ".join(result.errors)])
	var compare := GameSession.new(_library)
	compare.turn_to(OfficeRoom.BOARD)
	compare.open_comparison_view()
	var compare_raw := SaveCodec.encode(compare)
	t._check(compare_raw["workspace"]["facing"] == "board" and SaveCodec.decode(JSON.parse_string(JSON.stringify(compare_raw)), _library).is_ok(),
		"a comparison opened at the board is saved at the board")
	compare_raw["workspace"]["facing"] = "right"
	t._check(SaveCodec.decode(compare_raw, _library).status == SaveCodec.Status.INVALID,
		"the same comparison claimed for a wall is refused")


func _test_playtest_fixture() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLAYTEST))
	var decoded := SaveCodec.decode(raw, _library) if raw is Dictionary else null
	t._check(raw is Dictionary and raw["save_version"] == 9 and decoded != null and decoded.is_ok() and decoded.migrated_from == 9,
		"the Build 011 playtest save is a valid version 9 save, still loaded")
	if decoded == null or not decoded.is_ok():
		return
	var session := GameSession.new(_library, decoded.progress, decoded.workspace)
	t._check(session.progress.day == 3 and session.open_case_ids() == [EDITH] and session.expected_arrivals() == [HENRY]
		and session.workspace.facing == OfficeRoom.DESK and session.workspace.open_view == WorkspaceState.VIEW_NONE,
		"day 3, in the chair with nothing open: one inquiry open, another visitor expected")
	t._check(session.stored_resources(TRAY) == [LETTER] and session.is_unread(LETTER) and session.findings(EDITH).evidence.is_empty()
		and session.progress.opened_drawers.is_empty(), "the professor's letter waits unread in the tray; nothing is collected or opened")


# --- Office: layout ------------------------------------------------------------------------

## The ways to turn sit outside the desktop and are large enough to press; each wall
## shows its fixtures on screen, clear of its header and side tabs; the scene's walls
## agree with OfficeRoom's placement; the side tabs are in the same place in every view.
func _test_layout(window_size: Vector2i) -> void:
	var office: HistorianOffice = await t._new_office()
	t.root.size = window_size
	await t._frames(3)
	var screen := office.get_global_rect()
	var desk := office.desk_surface.get_global_rect()
	var tabs: Array[TurnButton] = [office.turn_left_button, office.turn_right_button, office.turn_around_button]
	for tab: TurnButton in tabs:
		var rect := tab.get_global_rect()
		t._check(t._inside(rect, screen) and not rect.grow(-0.5).intersects(desk) and _pressable(rect),
			"the way to %s is on screen, off the desktop and large enough to press at %s (%s)" % [
				OfficeRoom.name_of(tab.destination), window_size, rect])
	t._check(not office.turn_left_button.get_global_rect().intersects(office.door.get_global_rect())
		and not office.turn_right_button.get_global_rect().intersects(office.turn_around_button.get_global_rect()),
		"the ways to turn overlap neither the door nor each other at %s" % window_size)
	var fixture_walls := {office.bookcase: OfficeRoom.LEFT, office.correspondence_tray: OfficeRoom.REAR,
		office.telephone: OfficeRoom.REAR, office.specimen_cabinet: OfficeRoom.RIGHT}
	var agrees := true
	for fixture: Control in fixture_walls:
		agrees = agrees and office.wall_of_fixture(fixture) == fixture_walls[fixture]
	t._check(agrees and office.wall_of_fixture(office.wall_map) == OfficeRoom.DESK,
		"the scene places each storage fixture on the wall OfficeRoom says")
	for wall: StringName in WALLS:
		office.turn_to(wall)
		await t._frames(2)
		var view := office.wall_view(wall)
		var header := view.back_button().get_global_rect()
		var left := view.turn_button(TurnButton.Way.LEFT).get_global_rect()
		var right := view.turn_button(TurnButton.Way.RIGHT).get_global_rect()
		t._check(view.is_visible_in_tree() and view.title_text() == OfficeRoom.label_of(wall) and t._inside(header, screen) and _pressable(header)
			and _pressable(left) and _pressable(right), "%s is shown with its title, its way back and its ways round at %s" % [
				OfficeRoom.label_of(wall), window_size])
		t._check(left.is_equal_approx(office.turn_left_button.get_global_rect()) and right.is_equal_approx(office.turn_right_button.get_global_rect()),
			"the side tabs of %s are where the seated view's are at %s" % [OfficeRoom.name_of(wall), window_size])
		var fixtures := view.fixtures()
		t._check(not fixtures.is_empty(), "%s has a fixture" % OfficeRoom.name_of(wall))
		for fixture: Button in fixtures:
			var rect := fixture.get_global_rect()
			t._check(t._inside(rect, screen) and not rect.intersects(header) and not rect.intersects(left) and not rect.intersects(right)
				and _pressable(rect) and fixture.is_visible_in_tree(),
				"%s on %s is on screen, clear of the header and tabs, at %s (%s)" % [fixture.name, OfficeRoom.name_of(wall), window_size, rect])
		if fixtures.size() == 2:
			t._check(not fixtures[0].get_global_rect().intersects(fixtures[1].get_global_rect()), "the fixtures on %s do not overlap" % OfficeRoom.name_of(wall))
		office.return_to_chair()
	await t._free(office)


## A rect, in canvas coordinates, is at least 44 by 30 window pixels.
func _pressable(rect: Rect2) -> bool:
	var canvas_scale: Vector2 = t.root.get_final_transform().get_scale()
	return rect.size.x * canvas_scale.x >= 44.0 and rect.size.y * canvas_scale.y >= 30.0


# --- Office: turning -------------------------------------------------------------------------

## Round the room both ways and across it, by mouse or synthetic touch: each press
## turns once; the desk never moves; no time passes.
func _test_turning_by_pointer(window_size: Vector2i, touch: bool) -> void:
	var office: HistorianOffice = await t._new_office()
	t.root.size = window_size
	await t._frames(3)
	var how := "%s at %s" % ["touch" if touch else "mouse", window_size]
	var desk := _desk_state(office)
	var presses: Array[int] = [0]
	var press := func(control: Control) -> void:
		var at: Vector2 = t._to_window(t._centre(control))
		if touch:
			t._touch(at, true)
			t._touch(at, false)
		else:
			t._click(at)
	for tab: TurnButton in [office.turn_left_button, office.turn_right_button, office.turn_around_button]:
		tab.pressed.connect(func() -> void: presses[0] += 1)
	for wall: StringName in WALLS:
		for way: TurnButton.Way in [TurnButton.Way.LEFT, TurnButton.Way.RIGHT]:
			office.wall_view(wall).turn_button(way).pressed.connect(func() -> void: presses[0] += 1)
	var visited: Array[StringName] = []
	# Left all the way round, with the left edge each time.
	for i in 4:
		var leftward: TurnButton = office.turn_left_button if office.facing() == OfficeRoom.DESK else office.wall_view(office.facing()).turn_button(TurnButton.Way.LEFT)
		press.call(leftward)
		await t._frames(1)
		visited.append(office.facing())
	t._check(visited == [OfficeRoom.LEFT, OfficeRoom.REAR, OfficeRoom.RIGHT, OfficeRoom.DESK] and presses[0] == 4,
		"the left edge turns left, once a press, round the room to the chair (%s)" % how)
	visited.clear()
	for i in 4:
		var rightward: TurnButton = office.turn_right_button if office.facing() == OfficeRoom.DESK else office.wall_view(office.facing()).turn_button(TurnButton.Way.RIGHT)
		press.call(rightward)
		await t._frames(1)
		visited.append(office.facing())
	t._check(visited == [OfficeRoom.RIGHT, OfficeRoom.REAR, OfficeRoom.LEFT, OfficeRoom.DESK] and presses[0] == 8,
		"the right edge turns right, round the other way (%s)" % how)
	press.call(office.turn_around_button)
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.REAR and office.rear_wall.is_visible_in_tree() and not office.left_wall.visible and not office.right_wall.visible
		and presses[0] == 9, "turning around faces the rear wall, and only it is shown (%s)" % how)
	t._check(office.wall_view(OfficeRoom.REAR).turn_button(TurnButton.Way.LEFT).caption_text() == "Right wall"
		and office.wall_view(OfficeRoom.REAR).turn_button(TurnButton.Way.RIGHT).caption_text() == "Left wall",
		"from the rear, the right wall is to the left and the left wall to the right (%s)" % how)
	# Nothing of the seated view answers beneath a wall.
	press.call(office.wall_map)
	await t._frames(1)
	t._check(not office.map_view.is_open() and office.facing() == OfficeRoom.REAR, "the seated view beneath a wall does not react (%s)" % how)
	press.call(office.rear_wall.back_button())
	await t._frames(1)
	t._check(office.is_at_desk() and office.turn_around_button.has_focus(), "\"Back to your chair\" returns to the seated view (%s)" % how)
	t._check(_desk_state(office) == desk and office.session.progress.day == 1, "the desk is as it was and no time has passed (%s)" % how)
	await t._free(office)


## Keyboard: focus and Enter turn; focus lands on the way back; Tab stays on the wall
## faced; Escape returns to the chair.
func _test_keyboard() -> void:
	var office: HistorianOffice = await t._new_office()
	office.turn_left_button.grab_focus()
	t._key(KEY_ENTER)
	await t._frames(1)
	var back_tab := office.left_wall.turn_button(TurnButton.Way.RIGHT)
	t._check(office.facing() == OfficeRoom.LEFT and back_tab.has_focus() and back_tab.destination == OfficeRoom.DESK,
		"Enter on the left tab faces the left wall, with focus on the way back")
	var stays := true
	for i in 6:
		t._key(KEY_TAB)
		await t._frames(1)
		var owner: Control = office.get_viewport().gui_get_focus_owner()
		stays = stays and owner != null and office.left_wall.is_ancestor_of(owner)
	t._check(stays, "Tab moves only among the wall's fixtures and ways round")
	office.bookcase.grab_focus()
	t._key(KEY_ENTER)
	await t._frames(1)
	t._check(office.shelf_view.is_open(), "Enter on the bookcase opens the shelf")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.LEFT and office.bookcase.has_focus(), "Escape closes the shelf onto the wall, focus on the bookcase")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(office.is_at_desk() and office.turn_left_button.has_focus(), "Escape on a wall returns to the chair, focus on the way back there")
	office.turn_around_button.grab_focus()
	t._key(KEY_ENTER)
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.REAR and office.rear_wall.back_button().has_focus(),
		"turning around by keyboard faces the rear, with focus on the way back to the chair")
	t._key(KEY_ENTER)
	await t._frames(1)
	t._check(office.is_at_desk() and office.turn_around_button.has_focus(), "and Enter goes back")
	await t._free(office)


# --- Office: fixtures and returns ----------------------------------------------------------

## Each fixture opens on its wall; each close-up says where it returns, and returns
## there; reading from the shelf or tray and inspecting from the cabinet return
## through them.
func _test_fixtures_and_returns() -> void:
	var office: HistorianOffice = await _playtest_office("room_fixtures")
	var fixtures := {office.bookcase: office.shelf_view, office.correspondence_tray: office.inbox_view,
		office.telephone: office.telephone_view, office.specimen_cabinet: office.cabinet_view}
	for fixture: Control in fixtures:
		var sheet: OfficeSheet = fixtures[fixture]
		var wall := office.wall_of_fixture(fixture)
		await t.go_to(office, fixture)
		t._click(t._centre(fixture))
		await t._frames(2)
		t._check(sheet.is_open() and sheet.close_button().text == "Back to %s" % OfficeRoom.name_of(wall),
			"%s opens on %s, and its way back says so" % [fixture.name, OfficeRoom.name_of(wall)])
		t._check(not office.turn_to(OfficeRoom.DESK) and office.wall_view(wall).is_covered(), "the wall beneath %s does not react" % fixture.name)
		t._click(t._centre(sheet.close_button()))
		await t._frames(1)
		t._check(office.facing() == wall and not office.is_modal_open() and fixture.has_focus() and not office.wall_view(wall).is_covered(),
			"closing it returns to %s, focus on %s" % [OfficeRoom.name_of(wall), fixture.name])
	# Reading from the shelf and the tray, inspecting from the cabinet.
	await t.go_to(office, office.bookcase)
	t._click(t._centre(office.bookcase))
	await t._frames(2)
	await t.click_visible(office.shelf_view.spine_for(DAYBOOK))
	await t._frames(1)
	t._check(office.reader.is_open() and office.reader.close_button().text == "Back to shelf", "a book read at the shelf")
	t._key(KEY_ESCAPE)
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.LEFT and not office.is_modal_open() and office.bookcase.has_focus(),
		"returns through the shelf to the left wall")
	await t.go_to(office, office.correspondence_tray)
	t._click(t._centre(office.correspondence_tray))
	await t._frames(2)
	await t.click_visible(office.inbox_view.letter_button(LETTER))
	await t._frames(1)
	t._check(office.reader.is_open() and office.reader.close_button().text == "Back to tray", "a letter read at the tray")
	t._key(KEY_ESCAPE)
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.REAR and office.correspondence_tray.has_focus(), "returns through the tray to the rear wall")
	await t.go_to(office, office.specimen_cabinet)
	t._click(t._centre(office.specimen_cabinet))
	await t._frames(2)
	await t.click_visible(office.cabinet_view.look_button(PHOTO))
	await t._frames(1)
	t._check(office.inspection_view.is_open() and office.inspection_view.artifact_id() == PHOTO, "an artifact looked at in the cabinet")
	await t.click_visible(office.inspection_view.close_button())
	await t._frames(1)
	await t.click_visible(office.cabinet_view.close_button())
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.RIGHT and office.specimen_cabinet.has_focus(), "returns through the cabinet to the right wall")
	await t.back_to_chair(office)
	t._check(office.is_at_desk() and office.turn_right_button.has_focus(), "and from there back to the chair")
	await t._free(office)


## A book read at the shelf, or an artifact inspected at the cabinet, offers no Compare:
## comparison is done at the desk (Build 012 acceptance correction). The seated view has
## no reading stand; the board's Compare opens the comparison and closes back to it.
func _test_comparison_returns() -> void:
	var office: HistorianOffice = await _playtest_office("room_compare")
	await t.go_to(office, office.specimen_cabinet)
	t._click(t._centre(office.specimen_cabinet))
	await t._frames(2)
	await t.click_visible(office.cabinet_view.look_button(PHOTO))
	await t._frames(1)
	t._check(office.inspection_view.is_open() and not office.inspection_view.compare_button().visible,
		"an inspection at the cabinet offers no Compare")
	await t.click_visible(office.inspection_view.close_button())
	await t._frames(1)
	await t.click_visible(office.cabinet_view.close_button())
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.RIGHT and not office.is_modal_open(), "then the cabinet, then the right wall")
	await t.go_to(office, office.bookcase)
	t._click(t._centre(office.bookcase))
	await t._frames(2)
	await t.click_visible(office.shelf_view.spine_for(DAYBOOK))
	await t._frames(1)
	t._check(office.reader.is_open() and not office.reader.compare_button().visible, "nor does a book read at the shelf")
	await t.click_visible(office.reader.close_button())
	await t._frames(1)
	t._check(office.shelf_view.is_open(), "closing it returns to the shelf")
	office.shelf_view.close()
	await t.back_to_chair(office)
	var stand := office.find_child("CompareStand", true, false)
	var seated_compare := false
	for node in office.get_node("OfficeObjects").find_children("*", "BaseButton", true, false):
		seated_compare = seated_compare or (node as BaseButton).tooltip_text.contains("ompare") or (node as BaseButton).accessibility_name.contains("ompare")
	t._check(stand == null and not seated_compare, "the seated view has no reading stand and no Compare")
	await t.open_board(office)
	await t.click_visible(office.board.compare_button())
	await t._frames(2)
	var cv := office.comparison_view
	t._check(cv.is_open() and office.facing() == OfficeRoom.BOARD, "the board's Compare opens the comparison")
	await t.click_visible(cv.close_button())
	await t._frames(1)
	t._check(office.is_at_board() and office.board.compare_button().has_focus(), "and it closes back to the board, on Compare")
	await t._free(office)


## "Take to desk" at a wall lays exactly one copy on the desk and leaves the player at
## the wall; "Put away" on the board sends it to its one home and leaves the player at
## the board. Moving an object never moves the player.
func _test_take_and_put_away() -> void:
	var office: HistorianOffice = await _playtest_office("room_take")
	var handling := office.book_object_for(HANDLING)
	var handling_at := office.session.workspace.desk_entry(HANDLING).position
	await t.take_out(office, DAYBOOK)
	var daybook := office.book_object_for(DAYBOOK)
	t._check(office.session.desk_resources().count(DAYBOOK) == 1 and not office.session.stored_resources(SHELF).has(DAYBOOK),
		"taken from the shelf, the book is on the desk once")
	t._check(office.session.workspace.desk_entry(HANDLING).position == handling_at, "what was already on the desk has not moved")
	await t.open_board(office, DAYBOOK)
	var at := daybook.position
	t._click(t._centre(daybook.put_away_button()))
	t._check(office.is_at_board() and not office.session.is_on_desk(DAYBOOK) and office.session.stored_resources(SHELF).has(DAYBOOK)
		and not office.turn_left_button.has_focus() and office.board.status_text().contains("bookshelf"),
		"put away, it is on the shelf; the player stays at the board, told where it went")
	await t.take_out(office, DAYBOOK)
	await t.open_board(office)
	t._check(daybook.position.is_equal_approx(at) and office.session.desk_resources().count(DAYBOOK) == 1, "taken again, it lies where it lay, once")
	await t.take_out(office, LETTER)
	var letter := office.book_object_for(LETTER)
	t._check(office.session.desk_resources().count(LETTER) == 1, "a letter comes from the rear wall to the desk")
	await t.open_board(office, LETTER)
	t._click(t._centre(letter.put_away_button()))
	t._check(office.session.stored_resources(TRAY) == [LETTER] and office.is_at_board(), "and goes back to the tray, the player still at the board")
	await t.go_to(office, office.specimen_cabinet)
	t._click(t._centre(office.specimen_cabinet))
	await t._frames(2)
	await t.click_visible(office.cabinet_view.take_button(PHOTO))
	await t._frames(1)
	t._check(office.cabinet_view.is_open() and office.facing() == OfficeRoom.RIGHT and office.session.desk_resources().count(PHOTO) == 1,
		"an artifact comes from the right wall to the desk; the player is still at the cabinet")
	t._click(t._centre(office.cabinet_view.close_button()))
	await t.open_board(office, PHOTO)
	var photo := office.artifact_object_for(PHOTO)
	t._click(t._centre(photo.put_away_button()))
	t._check(office.session.stored_resources(CABINET).has(PHOTO) and office.is_at_board(), "and goes back to the cabinet")
	await t.back_to_chair(office)
	t._check(not office.put_away(HANDLING) and office.session.is_on_desk(HANDLING) and office.is_at_desk(),
		"nothing is put away from the seated view: only at the board")
	await t._free(office)


## The drawers are part of the seated view, unchanged: out of reach from a wall, and
## no turning while they are open.
func _test_drawers_unchanged() -> void:
	var office: HistorianOffice = await t._new_office()
	office.turn_to(OfficeRoom.LEFT)
	t._click(t._centre(office.desk_front))
	await t._frames(1)
	t._check(not office.drawers_view.is_open() and not office.open_desk_drawers(), "from a wall the drawers cannot be opened")
	office.return_to_chair()
	t._click(t._centre(office.desk_front))
	await t._frames(2)
	var fronts := office.session.content.desk.drawer_ids().filter(func(id: StringName) -> bool: return office.drawers_view.drawer_button(id) != null)
	t._check(office.drawers_view.is_open() and fronts.size() == 11, "from the chair the desk front opens the eleven drawers")
	t._check(not office.turn_to(OfficeRoom.LEFT) and office.facing() == OfficeRoom.DESK, "no turning while the drawers are open")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(office.is_at_desk(), "and they close back to the chair")
	await t._free(office)


# --- Office: arrivals and visitors -------------------------------------------------------

## Arrivals belong to the seated view: standing at a wall suspends the pass and the
## knock, never replays the pass, never moves the day; a visitor at the door or
## expected stays so.
func _test_arrivals_at_walls() -> void:
	var office: HistorianOffice = await t._new_office()
	var arrivals := office.arrivals
	var window := office.office_window
	var started: Array[StringName] = []
	arrivals.arrival_started.connect(func(case_id: StringName) -> void: started.append(case_id))
	arrivals.advance(1.0)
	t._check(window.is_passer_visible() and started == [EDITH], "at the desk the profile passes the window")
	for wall: StringName in WALLS:
		office.turn_to(wall)
		t._check(arrivals.advance(1000.0) == &"" and office.door.state == OfficeDoor.State.QUIET
			and office.session.visit_stage(EDITH) == ProgressState.VISIT_ARRIVING and office.session.progress.day == 1,
			"standing at %s: no knock, and the visitor is still expected" % OfficeRoom.name_of(wall))
		office.return_to_chair()
		await t._frames(1)
		arrivals.advance(0.0)
		t._check(not window.is_passer_visible(), "back in the chair from %s, the pass is not replayed" % OfficeRoom.name_of(wall))
	var left := arrivals.seconds_to_knock()
	t._check(started == [EDITH] and left > 0.0 and arrivals.advance(left + 0.01) == EDITH and office.door.knock_count == 1,
		"one arrival, and the knock comes after the rest of the wait at the desk")
	office.turn_to(OfficeRoom.RIGHT)
	t._check(office.session.is_at_door(EDITH) and office.door.state == OfficeDoor.State.KNOCKING and arrivals.advance(1000.0) == &"",
		"she waits at the door while the player stands at the right wall")
	office.return_to_chair()
	t._check(office.door.knock_count == 1 and office.session.is_at_door(EDITH), "back in the chair she is still there; no second knock")
	await t.answer_and_invite(office, EDITH)
	t._click(t._centre(office.visitor_view.primary_button()))
	await t._frames(1)
	t._click(t._centre(office.visitor_view.close_button()))
	await t._frames(1)
	# A call made at the rear wall is kept while the player stands about.
	await t.go_to(office, office.telephone)
	t._click(t._centre(office.telephone))
	await t._frames(1)
	await t.click_visible(office.telephone_view.request_button(EDITH))
	t._click(t._centre(office.telephone_view.close_button()))
	await t._frames(1)
	office.turn_to(OfficeRoom.LEFT)
	t._check(office.session.expected_arrivals().has(EDITH) and arrivals.advance(1000.0) == &"", "asked back, she is expected, and waits for the chair")
	await t.back_to_chair(office)
	t._check(await t.arrive_all(office) >= 1 and office.session.is_at_door(EDITH), "back in the chair, she arrives")
	await t._free(office)


## With a visitor seated the player stays in the chair: the ways to turn do nothing,
## by pointer or code.
func _test_seated_visitor() -> void:
	var office: HistorianOffice = await t._new_office()
	await t.arrive_all(office)
	await t.answer_and_invite(office, EDITH)
	t._check(office.visitor_view.is_open() and office.session.seated_case_id() == EDITH, "Edith is seated")
	t._click(t._centre(office.turn_left_button))
	t._click(t._centre(office.turn_around_button))
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.DESK and office.visitor_view.is_open(), "the ways to turn beneath her consultation do not react")
	t._check(not office.turn_to(OfficeRoom.LEFT) and not office.session.turn_to(OfficeRoom.LEFT), "while she is seated, the player cannot turn")
	t._click(t._centre(office.visitor_view.primary_button()))
	await t._frames(1)
	t._click(t._centre(office.visitor_view.close_button()))
	await t._frames(1)
	t._check(office.session.seated_case_id() == &"" and office.turn_to(OfficeRoom.LEFT), "once she has gone, the player can turn again")
	await t._free(office)


# --- Office: restarts and saves ------------------------------------------------------------

func _test_restarts() -> void:
	var slot: String = t.save_slot("room_restarts")
	var office: HistorianOffice = await t._new_office(slot)
	var desk := _desk_state(office)
	for wall: StringName in WALLS:
		office.turn_to(wall)
		await t._frames(1)
		await t._free(office)
		office = await t._new_office(slot)
		t._check(office.facing() == wall and office.wall_view(wall).is_visible_in_tree() and not office.is_at_desk()
			and not office.wall_view(wall).is_covered(), "restarted at %s, the player is still facing it" % OfficeRoom.name_of(wall))
		t._check(_desk_state(office) == desk, "the desk is as it was after a restart at %s" % OfficeRoom.name_of(wall))
	office.return_to_chair()
	# Nested: a book read at the shelf.
	office.turn_to(OfficeRoom.LEFT)
	office.open_shelf()
	office.open_book(DAYBOOK, WorkspaceState.VIEW_SHELF)
	await t._frames(1)
	await t._free(office)
	office = await t._new_office(slot)
	t._check(office.reader.is_open() and office.reader.close_button().text == "Back to shelf" and office.facing() == OfficeRoom.LEFT,
		"restarted reading at the shelf: the book is open, at the left wall")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(office.shelf_view.is_open() and office.shelf_view.close_button().text == "Back to the left wall", "closing it shows the shelf")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.LEFT and not office.is_modal_open(), "and then the left wall")
	# Nested: an inspection at the cabinet.
	office.return_to_chair()
	office.turn_to(OfficeRoom.RIGHT)
	office.open_cabinet()
	office.open_artifact(PHOTO, WorkspaceState.VIEW_CABINET)
	await t._frames(2)
	await t._free(office)
	office = await t._new_office(slot)
	t._check(office.inspection_view.is_open() and office.facing() == OfficeRoom.RIGHT, "restarted inspecting at the cabinet: still inspecting, at the right wall")
	await t.click_visible(office.inspection_view.close_button())
	await t._frames(1)
	t._check(office.cabinet_view.is_open() and office.cabinet_view.close_button().text == "Back to the right wall",
		"closing it returns to the cabinet")
	office.cabinet_view.close()
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.RIGHT and office.specimen_cabinet.has_focus(), "and to the right wall")
	# The telephone at the rear wall.
	office.return_to_chair()
	office.turn_to(OfficeRoom.REAR)
	office.open_telephone()
	await t._frames(1)
	await t._free(office)
	office = await t._new_office(slot)
	t._check(office.telephone_view.is_open() and office.facing() == OfficeRoom.REAR, "restarted at the telephone: still there, at the rear wall")
	office.telephone_view.close()
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.REAR and office.telephone.has_focus(), "closing it leaves the player at the rear wall")
	await t._free(office)


## A damaged save is recovered from its backup, facing where the backup says.
func _test_invalid_save_in_office() -> void:
	var path: String = t.save_slot("room_invalid")
	var session := GameSession.new(_library)
	session.turn_to(OfficeRoom.REAR)
	var good := SaveCodec.encode(session)
	var bad: Dictionary = JSON.parse_string(JSON.stringify(good))
	bad["workspace"]["facing"] = "ceiling"
	_write(path, JSON.stringify(bad))
	_write(path.get_basename() + ".backup.json", JSON.stringify(good))
	var office: HistorianOffice = await t._new_office(path)
	t._check(office.save_notice_text().contains("restored from its backup") and office.save_notice_text().contains("ceiling"),
		"a save facing nowhere is refused, and the backup restored with a notice")
	t._check(not office.turn_to(OfficeRoom.LEFT), "no turning under the notice")
	t._click(t._centre(office.save_notice_button(0)))
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.REAR and office.rear_wall.is_visible_in_tree() and not office.rear_wall.is_covered(),
		"after Continue the player faces the rear wall, as the backup says")
	await t._free(office)


## Real Build 010 saves open as they were, at the wall the open view belongs to; the
## first save writes version 9 and keeps the Build 010 file as the backup.
func _test_build010_saves_in_office() -> void:
	var path: String = t.save_slot("room_build010")
	_write(path, FileAccess.get_file_as_string(BUILD010_SAVES.keys()[0]))
	var office: HistorianOffice = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.reader.is_open() and office.reader.close_button().text == "Back to shelf"
		and office.facing() == OfficeRoom.LEFT and office.left_wall.is_visible_in_tree(),
		"a Build 010 save reading at the shelf reopens the book over the shelf, at the left wall, without a notice")
	t._check(office.session.workspace.desk_entry(HANDLING) != null
		and office.session.workspace.desk_entry(HANDLING).position.is_equal_approx(Vector2(0.2, 0.3)),
		"the desk arrangement is kept: the handbook where it was moved")
	await t._frames(2)
	var written: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var backup: Variant = JSON.parse_string(FileAccess.get_file_as_string(path.get_basename() + ".backup.json"))
	t._check(written is Dictionary and written["save_version"] == SaveCodec.SAVE_VERSION and written["workspace"]["facing"] == "left"
		and backup is Dictionary and backup["save_version"] == 8, "the first save writes the current version, keeping the Build 010 file as the backup")
	office.reader.close()
	await t._frames(1)
	t._check(office.shelf_view.is_open(), "closing the book shows the shelf")
	office.shelf_view.close()
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.LEFT and office.return_to_chair() and office.is_at_desk(), "then the left wall, then the chair")
	await t._free(office)
	_write(path, FileAccess.get_file_as_string(BUILD010_SAVES.keys()[1]))
	DirAccess.remove_absolute(path.get_basename() + ".backup.json")
	office = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and not office.comparison_view.is_open() and office.facing() == OfficeRoom.RIGHT
		and office.inspection_view.is_open() and office.inspection_view.artifact_id() == PHOTO,
		"a Build 010 save comparing from the cabinet reopens, without a notice, at the photograph's inspection it would have returned to")
	var kept := office.session.compared(1)
	t._check(office.session.compared(0) == null and kept != null and kept.resource_id == &"book_demo_handling_old_books" and office.session.is_on_desk(kept.resource_id),
		"the pane showing the photograph (in its cabinet) offers the choice again; the handbook's pane, on the desk, is kept")
	await t.click_visible(office.inspection_view.close_button())
	await t._frames(2)
	t._check(office.cabinet_view.is_open(), "closing it returns to the cabinet")
	await t._free(office)
	_write(path, FileAccess.get_file_as_string(BUILD010_SAVES.keys()[2]))
	office = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.telephone_view.is_open() and office.facing() == OfficeRoom.REAR,
		"a Build 010 save at the telephone reopens it at the rear wall")
	await t._free(office)
	_write(path, FileAccess.get_file_as_string(BUILD010_SAVES.keys()[3]))
	office = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.visitor_view.is_open() and office.session.seated_case_id() == EDITH
		and office.facing() == OfficeRoom.DESK, "a Build 010 save with a visitor seated reopens her consultation, in the chair")
	await t._free(office)


# --- Helpers ---------------------------------------------------------------------------------

## An office on the Build 011 playtest save (day 3, letter in the tray), in its own slot.
func _playtest_office(slot_name: String) -> HistorianOffice:
	var path: String = t.save_slot(slot_name)
	_write(path, FileAccess.get_file_as_string(PLAYTEST))
	return await t._new_office(path)


func _desk_state(office: HistorianOffice) -> String:
	return JSON.stringify(SaveCodec.encode(office.session)["workspace"]["desk"])


func _without_facing(encoded: Dictionary) -> String:
	var copy: Dictionary = JSON.parse_string(JSON.stringify(encoded))
	copy["workspace"].erase("facing")
	return JSON.stringify(copy)


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
