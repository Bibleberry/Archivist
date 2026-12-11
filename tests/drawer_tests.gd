class_name DeskDrawerTests
extends RefCounted
## Build 010 (the professor's desk): the desk's drawers seen from the player's side.
## Content (stable drawer IDs, banks, sizes, one home per resource) and its validation;
## access (an authored unlock predicate, demonstrated by a synthetic fixture library)
## and discovery (opening an accessible drawer finds what is in it); storage, taking to
## the desk and putting back; isolation of undiscovered contents from every list,
## chooser and finding; save version 8 with the migration of real Build 009 saves and
## the refusal of impossible ones; and the office: the desk front, the drawers view,
## a locked drawer, the open drawer, reading, inspecting and comparing from it, back
## navigation, restarting, and visitors. Office checks use real clicks, keys and
## synthetic touch at the base size and in phone landscape; they cannot prove how it
## looks or feels on a device.

const DESK := &"desk_demo_professor"
const CENTRE := &"drawer_demo_centre"
const RIGHT_1 := &"drawer_demo_right_1"
const LEFT_1 := &"drawer_demo_left_1"
const LEFT_3 := &"drawer_demo_left_3"
const NOTICE := &"book_demo_office_notice"
const N_HOURS := &"page_demo_office_notice_hours"
const N_LAMPS := &"page_demo_office_notice_lamps"
const WIPER := &"artifact_demo_pen_wiper"
const W_TOP := &"view_demo_pen_wiper_front"
const W_UNDER := &"view_demo_pen_wiper_back"
const HANDLING := &"book_demo_handling_old_books"
const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"
const ORDER: Array[StringName] = [
	&"drawer_demo_left_1", &"drawer_demo_left_2", &"drawer_demo_left_3", &"drawer_demo_left_4", &"drawer_demo_left_5",
	&"drawer_demo_centre",
	&"drawer_demo_right_1", &"drawer_demo_right_2", &"drawer_demo_right_3", &"drawer_demo_right_4", &"drawer_demo_right_5",
]
const FIXTURE := "res://tests/fixtures/desk_unlock/library.json"
const LEDGER := &"book_test_drawer_ledger"
const LATER_NOTE := &"book_test_later_note"
const D_OPEN := &"drawer_test_open"
const D_FLAG := &"drawer_test_flag"
const D_LATER := &"drawer_test_later"
const D_SHUT := &"drawer_test_shut"
const BUILD009_SAVES: PackedStringArray = [
	"res://tests/fixtures/save_build009_open_comparison.json",
	"res://tests/fixtures/save_build009_day3_desk.json",
]
const OLDER_SAVES: PackedStringArray = [
	"res://tests/fixtures/save_build003_in_progress.json",
	"res://tests/fixtures/save_build004_two_open.json",
	"res://tests/fixtures/save_build005_door_and_open.json",
	"res://tests/fixtures/save_build006_open_inquiry.json",
	"res://tests/fixtures/save_build007_open_inquiry.json",
	"res://tests/fixtures/save_build008_open_token.json",
	"res://tests/fixtures/save_build008_completed_archive.json",
]
const PLAYTEST := "res://tests/fixtures/playtest_build010.json"
const PHONE_LANDSCAPE := Vector2i(800, 360)
const DRAWERS := WorkspaceState.VIEW_DRAWERS
const DRAWER := WorkspaceState.VIEW_DRAWER

var t
var _library: LibraryLoader.Result


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(t.LIBRARY)
	_test_desk_content()
	_test_desk_validation()
	_test_library_checks()
	_test_access_and_discovery()
	_test_storage_and_findings()
	_test_authored_unlock()
	_test_save_version8()
	_test_migration_of_build009_saves()
	_test_invalid_saves()
	_test_playtest_fixture()
	for size: Vector2i in [t.BASE_SIZE, PHONE_LANDSCAPE]:
		await _test_desk_view_layout(size)
		await _test_drawers_in_office(size)
	await _test_isolation_in_office()
	await _test_keyboard()
	await _test_compare_from_drawer()
	await _test_restart_restoration()
	await _test_visitors()
	await _test_build009_save_in_office()


# --- Content ---------------------------------------------------------------------------

func _test_desk_content() -> void:
	t._check(_library.is_ok(), "the demo library with its desk loads cleanly: %s" % "; ".join(_library.errors))
	var desk := _library.desk
	t._check(desk != null and desk.id == DESK and desk.drawer_ids() == ORDER,
		"the desk has eleven drawers with stable IDs, in authored order")
	if desk == null:
		return
	var sizes := func(bank: String) -> Array:
		return desk.bank(bank).map(func(d: DeskData.Drawer) -> String: return d.size)
	var pedestal := ["thin", "thin", "medium", "large", "large"]
	t._check(sizes.call("left") == pedestal and sizes.call("right") == pedestal,
		"each pedestal holds, from the top, two thin drawers, a medium one and two large ones")
	t._check(sizes.call("centre") == ["thin"] and desk.bank("centre")[0].id == CENTRE, "one central pull-out drawer")
	var accessible: Array[StringName] = []
	for drawer in desk.drawers:
		if drawer.unlock != null:
			accessible.append(drawer.id)
	t._check(accessible == [CENTRE, RIGHT_1, &"drawer_demo_right_4"], "the central drawer and one thin drawer are accessible; the other nine stay locked, one of them (Build 016) until something learned away from the office opens it")
	t._check(_library.drawer_of(NOTICE) == CENTRE and _library.drawer_of(WIPER) == CENTRE and _library.drawer_of(HANDLING) == &"",
		"the notice and the pen-wiper are kept in the central drawer; a shelved book has no drawer")
	t._check(_library.resources_in_drawer(CENTRE) == [NOTICE, WIPER] and _library.resources_in_drawer(RIGHT_1).is_empty(),
		"the central drawer holds a readable letter and an object to inspect; the accessible thin drawer is empty")
	var homes := {}
	for drawer_id in desk.drawer_ids():
		for resource_id in _library.resources_in_drawer(drawer_id):
			homes[resource_id] = homes.get(resource_id, 0) + 1
	t._check(homes.values().all(func(n: int) -> bool: return n == 1), "every drawer item has exactly one drawer")
	t._check(not _library.default_resources().has(NOTICE) and not _library.default_resources().has(WIPER),
		"nothing in a drawer is available by default")
	t._check(_library.book(NOTICE).storage == DeskData.STORAGE and _library.artifact(WIPER).storage == DeskData.STORAGE,
		"their storage is the desk drawer")


func _desk_base() -> Dictionary:
	return {"schema_version": 1, "id": "desk_test", "title": "Test desk", "drawers": [
		{"id": "drawer_test_a", "label": "A", "bank": "left", "size": "thin", "unlock": {}},
		{"id": "drawer_test_b", "label": "B", "bank": "centre", "size": "thin"},
	]}


func _test_desk_validation() -> void:
	t._check(DeskLoader.parse_dictionary(_desk_base(), "desk.json").is_ok(), "a minimal desk parses")
	var broken := {
		"a duplicated drawer ID": func(d: Dictionary) -> void: d["drawers"][1]["id"] = "drawer_test_a",
		"a drawer ID without its prefix": func(d: Dictionary) -> void: d["drawers"][0]["id"] = "test_a",
		"an unknown bank": func(d: Dictionary) -> void: d["drawers"][0]["bank"] = "middle",
		"an unknown size": func(d: Dictionary) -> void: d["drawers"][0]["size"] = "huge",
		"two centre drawers": func(d: Dictionary) -> void: d["drawers"][0]["bank"] = "centre",
		"an unknown drawer key": func(d: Dictionary) -> void: d["drawers"][0]["contents"] = ["book_demo_x"],
		"an unknown desk key": func(d: Dictionary) -> void: d["secret_compartment"] = true,
		"a malformed unlock": func(d: Dictionary) -> void: d["drawers"][0]["unlock"] = {"min_day": "soon"},
		"no drawers": func(d: Dictionary) -> void: d["drawers"] = [],
		"a missing label": func(d: Dictionary) -> void: d["drawers"][0].erase("label"),
		"a desk ID without its prefix": func(d: Dictionary) -> void: d["id"] = "test_desk",
	}
	for name: String in broken:
		var data := _desk_base()
		(broken[name] as Callable).call(data)
		t._check(not DeskLoader.parse_dictionary(data, "desk.json").is_ok(), "a desk with %s is refused" % name)
	var seven := _desk_base()
	for i in 7:
		seven["drawers"].append({"id": "drawer_test_l%d" % i, "label": "L", "bank": "right", "size": "thin"})
	t._check(not DeskLoader.parse_dictionary(seven, "desk.json").is_ok(), "a pedestal with more than six drawers is refused")

	var book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/books/book_demo_office_notice.json"))
	t._check(BookLoader.parse_dictionary(book.duplicate(true), "notice.json").is_ok(), "the notice parses")
	var bad_books := {
		"no drawer": func(d: Dictionary) -> void: d.erase("drawer"),
		"two drawers": func(d: Dictionary) -> void: d["drawer"] = ["drawer_demo_centre", "drawer_demo_right_1"],
		"a drawer but shelf storage": func(d: Dictionary) -> void: d["storage"] = "bookshelf",
		"a drawer and unlocked_by_default": func(d: Dictionary) -> void: d["unlocked_by_default"] = true,
		"a drawer and a shelf place": func(d: Dictionary) -> void: d["shelf_location"] = "A1",
	}
	for name: String in bad_books:
		var data: Dictionary = book.duplicate(true)
		(bad_books[name] as Callable).call(data)
		t._check(not BookLoader.parse_dictionary(data, "notice.json").is_ok(), "a drawer book with %s is refused" % name)
	var artifact: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/artifacts/artifact_demo_pen_wiper.json"))
	t._check(ArtifactLoader.parse_dictionary(artifact.duplicate(true), "wiper.json").is_ok(), "the pen-wiper parses")
	var no_drawer: Dictionary = artifact.duplicate(true)
	no_drawer.erase("drawer")
	var cabinet_drawer: Dictionary = artifact.duplicate(true)
	cabinet_drawer["storage"] = "specimen_cabinet"
	t._check(not ArtifactLoader.parse_dictionary(no_drawer, "wiper.json").is_ok()
		and not ArtifactLoader.parse_dictionary(cabinet_drawer, "wiper.json").is_ok(),
		"an artifact in a drawer must name exactly its drawer, and only in desk-drawer storage")


## LibraryLoader checks a drawer home against the desk, refuses an effect that would
## hand out a drawer item, and reports a drawer that can never open.
func _test_library_checks() -> void:
	var fixture := LibraryLoader.load_file(FIXTURE)
	t._check(fixture.is_ok() and fixture.desk.drawer_ids() == [D_OPEN, D_FLAG, D_LATER, D_SHUT],
		"the synthetic unlock fixture library loads cleanly: %s" % "; ".join(fixture.errors))
	# The loader's own checks (manifest paths must be res://, so they are called directly).
	var homes := LibraryLoader.load_file(FIXTURE)
	t._check(not LibraryLoader._check_drawer_home(homes, "stray.json", &"drawer_test_missing")
		and t._any_contains(homes.errors, "stray.json: drawer \"drawer_test_missing\" is not a drawer of this library's desk"),
		"a resource whose drawer is not part of the desk is reported and not loaded")
	var deskless := LibraryLoader.Result.new()
	t._check(not LibraryLoader._check_drawer_home(deskless, "stray.json", D_OPEN) and t._any_contains(deskless.errors, "this library has none"),
		"so is one in a library without a desk")
	var problems: PackedStringArray = []
	var effects := Effects.parse({"unlock_items": [String(LEDGER)]}, "effects", problems)
	var listed: Dictionary[StringName, bool] = {}
	LibraryLoader._check_effect_references(homes, effects, "effects", listed, problems)
	t._check(t._any_contains(problems, "\"%s\" is kept in a desk drawer and is found by opening it" % LEDGER),
		"an effect may not unlock a drawer item: it is found only by opening its drawer")
	var unknown := LibraryLoader.load_file(FIXTURE)
	var unknown_problems: PackedStringArray = []
	unknown.desk.drawer(D_FLAG).unlock = Availability.parse({"required_resolved_cases": ["case_test_absent"]}, "unlock", unknown_problems)
	var no_cases: Array[LibraryLoader._Entry] = []
	LibraryLoader._check_drawer_unlocks(unknown, no_cases)
	t._check(t._any_contains(unknown.errors, "\"case_test_absent\" is not a case in this library; the drawer stays locked")
		and unknown.desk.drawer(D_FLAG).unlock == null, "a drawer waiting for an unknown case is reported, and stays locked")

	# The reachability check, on the fixture changed in memory.
	var never := LibraryLoader.load_file(FIXTURE)
	never.desk.drawer(D_FLAG).unlock = Availability.parse({"required_flags": {"never_set": true}}, "unlock", problems)
	var errors := ProgressionCheck.run(never)
	t._check(t._any_contains(errors, "drawer %s can never become accessible" % D_FLAG)
		and t._any_contains(errors, "%s is kept in desk drawer %s" % [LEDGER, D_FLAG]),
		"a drawer whose condition never holds, and what it keeps, are reported: %s" % "; ".join(errors))
	var shut := LibraryLoader.load_file(FIXTURE)
	shut.desk.drawer(D_LATER).unlock = null
	t._check(t._any_contains(ProgressionCheck.run(shut), "has no unlock condition"),
		"an item kept in a drawer that stays locked is reported")


# --- Rules -----------------------------------------------------------------------------

func _test_access_and_discovery() -> void:
	var session := GameSession.new(_library)
	t._check(session.has_desk() and session.progress.unlocked_drawers == [CENTRE, RIGHT_1] and session.progress.opened_drawers.is_empty(),
		"at the start the two accessible drawers are recorded as such, none opened")
	t._check(not session.is_available(NOTICE) and not session.is_available(WIPER) and session.drawer_contents(CENTRE).is_empty(),
		"before it is opened nothing in a drawer is known or available")
	var changes := [0]
	session.changed.connect(func() -> void: changes[0] += 1)
	t._check(not session.open_drawer(LEFT_1) and not session.open_drawer(&"drawer_demo_nowhere") and changes[0] == 0
		and session.progress.opened_drawers.is_empty(), "a locked or unknown drawer does not open, and nothing changes")
	t._check(session.open_drawer(CENTRE) and session.is_drawer_opened(CENTRE) and session.is_available(NOTICE) and session.is_available(WIPER)
		and session.is_unread(NOTICE) and session.is_unread(WIPER) and changes[0] == 1,
		"opening the central drawer finds the notice and the pen-wiper, both new")
	t._check(session.drawer_contents(CENTRE) == [NOTICE, WIPER] and session.home_storage(NOTICE) == DeskData.STORAGE
		and session.home_drawer(WIPER) == CENTRE, "the open drawer shows what it holds, in manifest order")
	t._check(not session.progress.encountered_resources.has(NOTICE) and session.progress.encountered_evidence.is_empty(),
		"finding them is not reading them")
	t._check(session.open_drawer(CENTRE) and changes[0] == 1, "opening it again changes nothing")
	t._check(session.open_drawer(RIGHT_1) and session.drawer_contents(RIGHT_1).is_empty() and session.is_drawer_opened(RIGHT_1),
		"the accessible thin drawer opens and is empty")
	var day := session.advance_day(1)
	t._check(day.ok and day.unlocked_drawers.is_empty() and session.progress.unlocked_drawers == [CENTRE, RIGHT_1],
		"days pass without opening any other drawer in this content")


func _test_storage_and_findings() -> void:
	var session := GameSession.new(_library)
	t.take_on(session, EDITH)
	var stored := func() -> Array:
		var all: Array = []
		for storage: String in [BookData.STORAGE_BOOKSHELF, BookData.STORAGE_CORRESPONDENCE, ArtifactData.STORAGE_CABINET, DeskData.STORAGE]:
			all.append_array(session.stored_resources(storage))
		return all
	t._check(not stored.call().has(NOTICE) and not stored.call().has(WIPER) and not session.comparable_resources().has(NOTICE)
		and not session.comparable_resources().has(WIPER), "undiscovered, they are in no storage list and cannot be compared")
	t._check(not session.retrieve_to_desk(NOTICE) and not session.record_page_viewed(NOTICE, N_HOURS)
		and not session.record_face_viewed(WIPER, W_TOP) and not session.compare_source(0, NOTICE),
		"nor taken to the desk, read, looked at or put in a pane")
	t._check(not session.can_collect(EDITH, N_HOURS) and not session.collect_evidence(EDITH, N_HOURS) and not session.collect_evidence(EDITH, W_TOP),
		"nor offered as evidence")
	session.open_drawer(CENTRE)
	t._check(session.stored_resources(DeskData.STORAGE) == [NOTICE, WIPER] and not session.comparable_resources().has(NOTICE)
		and not session.can_compare(WIPER), "found, they are kept in their drawer, and not compared from there")
	t._check(session.retrieve_to_desk(NOTICE) and session.retrieve_to_desk(WIPER) and session.comparable_resources().has(NOTICE)
		and session.comparable_resources().has(WIPER), "taken to the desk, they can be compared")
	session.return_to_storage(NOTICE)
	session.return_to_storage(WIPER)
	t._check(session.findings(EDITH).evidence.is_empty(), "nothing is added to the findings by finding them")
	t._check(session.retrieve_to_desk(NOTICE) and session.is_on_desk(NOTICE) and session.drawer_contents(CENTRE) == [WIPER]
		and session.drawer_resources_on_desk(CENTRE) == [NOTICE], "taken to the desk, the notice leaves its drawer")
	t._check(session.record_page_viewed(NOTICE, N_HOURS) and session.can_collect(EDITH, N_HOURS) and session.findings(EDITH).evidence.is_empty(),
		"read, a page may be collected by the player's choice, and is not collected by itself")
	t._check(session.return_to_storage(NOTICE) and not session.is_on_desk(NOTICE) and session.drawer_contents(CENTRE) == [NOTICE, WIPER]
		and session.drawer_contents(RIGHT_1).is_empty(), "put away, it goes back to its own drawer, never another")
	t._check(session.retrieve_to_desk(WIPER) and session.record_face_viewed(WIPER, W_UNDER) and session.return_to_storage(WIPER)
		and session.drawer_contents(CENTRE) == [NOTICE, WIPER], "the pen-wiper can be taken out, turned over and put back")


## The authored condition: a drawer opens once its unlock predicate holds at a
## checkpoint (here a flag set by a day-2 event, and day 3), and stays open to the
## player after that. Synthetic fixture: tests/fixtures/desk_unlock.
func _test_authored_unlock() -> void:
	var fixture := LibraryLoader.load_file(FIXTURE)
	if not fixture.is_ok():
		return
	var session := GameSession.new(fixture)
	t._check(session.progress.unlocked_drawers == [D_OPEN] and not session.open_drawer(D_FLAG) and not session.open_drawer(D_LATER),
		"day 1: only the drawer with an empty condition is accessible")
	var two := session.advance_day(1)
	t._check(two.ok and two.events.size() == 1 and two.unlocked_drawers == [D_FLAG] and session.is_drawer_unlocked(D_FLAG)
		and not session.is_available(LEDGER), "day 2: the event sets its flag and that drawer becomes accessible; its ledger is not found yet")
	t._check(session.open_drawer(D_FLAG) and session.is_available(LEDGER) and session.drawer_contents(D_FLAG) == [LEDGER],
		"opening it finds the ledger")
	var three := session.advance_day(2)
	t._check(three.unlocked_drawers == [D_LATER] and not session.is_drawer_unlocked(D_SHUT), "day 3: the later drawer becomes accessible; the shut one never does")
	session.progress.story_flags[&"test_drawer_key"] = false
	session.advance_day(3)
	t._check(session.is_drawer_unlocked(D_FLAG) and session.open_drawer(D_FLAG), "access, once gained, is kept even if the flag changes")
	# Restored from a save, the session derives nothing new from merely loading.
	var restored := SaveCodec.decode(JSON.parse_string(JSON.stringify(SaveCodec.encode(session))), fixture)
	t._check(restored.is_ok(), "the fixture's progress saves and loads: %s" % "; ".join(restored.errors))
	if restored.is_ok():
		var again := GameSession.new(fixture, restored.progress, restored.workspace)
		t._check(again.progress.unlocked_drawers == [D_OPEN, D_FLAG, D_LATER] and again.progress.opened_drawers == [D_FLAG]
			and again.is_available(LEDGER) and not again.is_available(LATER_NOTE), "and comes back as it was")
	# A save from day 1 that names the later drawer could not have happened.
	var early := SaveCodec.encode(GameSession.new(fixture))
	early["progress"]["unlocked_drawers"] = [String(D_OPEN), String(D_LATER)]
	t._check(SaveCodec.decode(early, fixture).status == SaveCodec.Status.INVALID, "a day-1 save with the day-3 drawer accessible is refused")


# --- Saves -----------------------------------------------------------------------------

func _test_save_version8() -> void:
	var session := GameSession.new(_library)
	session.open_drawer(CENTRE)
	session.retrieve_to_desk(WIPER)
	t._check(session.set_open_view(DRAWER, CENTRE), "the open drawer is a view that can be recorded")
	var encoded := SaveCodec.encode(session)
	t._check(encoded["save_version"] == SaveCodec.SAVE_VERSION and encoded["content_version"] == "demo-8"
		and encoded["progress"]["unlocked_drawers"] == ["drawer_demo_centre", "drawer_demo_right_1"]
		and encoded["progress"]["opened_drawers"] == ["drawer_demo_centre"]
		and encoded["workspace"]["open_view"] == {"kind": "drawer", "id": "drawer_demo_centre", "from": ""},
		"version 8 (and later) records accessible and opened drawers, and the open drawer")
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(encoded)), _library)
	t._check(decoded.is_ok() and decoded.migrated_from == 0, "it loads back: %s" % "; ".join(decoded.errors))
	if decoded.is_ok():
		var again := GameSession.new(_library, decoded.progress, decoded.workspace)
		t._check(JSON.stringify(SaveCodec.encode(again)) == JSON.stringify(encoded) and not again.started_with_changes(),
			"exactly as it was, with nothing changed by loading")
	var drawers := GameSession.new(_library)
	t._check(drawers.set_open_view(DRAWERS) and drawers.workspace.open_view_id == &"" and not drawers.set_open_view(DRAWER, LEFT_1)
		and not drawers.set_open_view(DRAWER, CENTRE), "the drawers view can be recorded; a locked or unopened drawer cannot")
	drawers.open_drawer(CENTRE)
	t._check(drawers.set_open_view(WorkspaceState.VIEW_BOOK, NOTICE, DRAWER) and drawers.set_open_view(WorkspaceState.VIEW_ARTIFACT, WIPER, DRAWER)
		and not drawers.set_open_view(WorkspaceState.VIEW_BOOK, HANDLING, DRAWER)
		and not drawers.set_open_view(WorkspaceState.VIEW_ARTIFACT, WIPER, WorkspaceState.VIEW_CABINET),
		"reading or inspecting from a drawer is only for what that drawer keeps")


func _test_migration_of_build009_saves() -> void:
	for path in BUILD009_SAVES:
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		t._check(raw is Dictionary and raw["save_version"] == 7 and raw["content_version"] == "demo-6"
			and not raw["progress"].has("unlocked_drawers"), "%s is a real Build 009 save, written by the version 7 encoder" % path.get_file())
		if not raw is Dictionary:
			continue
		var original := JSON.stringify(raw)
		var migrated := SaveCodec.migrate_v7(raw)
		var expected: Dictionary = JSON.parse_string(original)
		expected["save_version"] = 8
		expected["progress"]["unlocked_drawers"] = []
		expected["progress"]["opened_drawers"] = []
		t._check(JSON.stringify(raw) == original and JSON.stringify(SaveCodec.migrate_v7(raw)) == JSON.stringify(migrated) and migrated == expected,
			"%s: migration to version 8 is pure and deterministic, and adds only empty drawer lists" % path.get_file())
		var decoded := SaveCodec.decode(raw, _library)
		t._check(decoded.is_ok() and decoded.migrated_from == 7, "%s decodes as a version 7 save: %s" % [path.get_file(), "; ".join(decoded.errors)])
		if not decoded.is_ok():
			continue
		var session := GameSession.new(_library, decoded.progress, decoded.workspace)
		t._check(session.progress.unlocked_drawers == [CENTRE, RIGHT_1] and session.progress.opened_drawers.is_empty()
			and not session.is_available(NOTICE) and not session.is_available(WIPER) and not session.started_with_changes(),
			"%s: the accessible drawers can be opened, nothing is found or opened for the player, and loading writes nothing" % path.get_file())
		var again: Dictionary = t.without_build014(SaveCodec.encode(session))
		t.before_travel(again, JSON.parse_string(original)["content_version"])
		again["save_version"] = 7
		again["content_version"] = "demo-6"
		again["progress"].erase("unlocked_drawers")
		again["progress"].erase("opened_drawers")
		again["progress"].erase("phase")  # Build 013
		again["workspace"].erase("facing")
		# A comparison is settled at the desk (SaveCodec.settle_comparison): that is the
		# only other change.
		var settled := SaveCodec.settle_comparison(SaveCodec.migrate_v9(SaveCodec.migrate_v8(migrated)))
		var kept: Dictionary = JSON.parse_string(original)
		kept["workspace"]["open_view"] = settled["workspace"]["open_view"]
		kept["workspace"]["comparison"] = settled["workspace"]["comparison"]
		t._check(JSON.parse_string(JSON.stringify(again)) == JSON.parse_string(JSON.stringify(kept)),
			"%s: everything else is kept exactly" % path.get_file())
	for path in OLDER_SAVES:
		var decoded := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(path)), _library)
		t._check(decoded.is_ok() and decoded.migrated_from < 7 and decoded.progress.unlocked_drawers.is_empty()
			and decoded.progress.opened_drawers.is_empty(), "%s migrates through to version 8 with no drawer opened: %s" % [path.get_file(), "; ".join(decoded.errors)])
	var comparison := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(BUILD009_SAVES[0])), _library)
	if comparison.is_ok():
		var session := GameSession.new(_library, comparison.progress, comparison.workspace)
		# It compared from a book read at the shelf: comparison is now done at the desk, so
		# that book is open at the shelf instead; the pane showing what lies on the desk is
		# kept, the one showing the photograph (in its cabinet) offers the choice again.
		t._check(session.workspace.open_view == WorkspaceState.VIEW_BOOK and session.workspace.open_view_from == WorkspaceState.VIEW_SHELF
			and session.workspace.facing == OfficeRoom.LEFT and session.compared(0) != null and session.is_on_desk(session.compared(0).resource_id)
			and session.compared(1) == null and session.is_open(EDITH) and session.findings(EDITH).evidence == [&"page_demo_daybook_spring_rains"],
			"Build 009 comparison save: settled at the desk; the book it compared from is open, the inquiry and its findings are kept")


func _test_invalid_saves() -> void:
	var session := GameSession.new(_library)
	session.open_drawer(CENTRE)
	var text := JSON.stringify(SaveCodec.encode(session))
	var damaged := {
		"a locked drawer recorded as accessible": func(d: Dictionary) -> void: d["progress"]["unlocked_drawers"].append("drawer_demo_left_1"),
		"an unknown drawer": func(d: Dictionary) -> void: d["progress"]["unlocked_drawers"].append("drawer_demo_attic"),
		"a drawer listed twice": func(d: Dictionary) -> void: d["progress"]["opened_drawers"].append("drawer_demo_centre"),
		"an opened drawer that is not accessible": func(d: Dictionary) -> void: d["progress"]["opened_drawers"].append("drawer_demo_left_3"),
		"drawer lists that are not lists": func(d: Dictionary) -> void: d["progress"]["opened_drawers"] = "drawer_demo_centre",
		"drawer contents found without opening it": func(d: Dictionary) -> void: d["progress"]["opened_drawers"] = [],
		"the open view in a locked drawer": func(d: Dictionary) -> void: d["workspace"]["open_view"] = {"kind": "drawer", "id": "drawer_demo_left_1", "from": ""},
		"a shelved book read from a drawer": func(d: Dictionary) -> void: d["workspace"]["open_view"] = {"kind": "book", "id": String(HANDLING), "from": "drawer"},
		"the drawers view with an ID": func(d: Dictionary) -> void: d["workspace"]["open_view"] = {"kind": "drawers", "id": "drawer_demo_centre", "from": ""},
	}
	for name: String in damaged:
		var data: Dictionary = JSON.parse_string(text)
		(damaged[name] as Callable).call(data)
		t._check(SaveCodec.decode(data, _library).status == SaveCodec.Status.INVALID, "a save with %s is refused as invalid" % name)
	var unopened := GameSession.new(_library)
	var found: Dictionary = SaveCodec.encode(unopened)
	found["progress"]["available_resources"].append(String(NOTICE))
	t._check(SaveCodec.decode(found, _library).status == SaveCodec.Status.INVALID, "a discovery is never invented: a drawer item available without its drawer opened is refused")
	var newer: Dictionary = JSON.parse_string(text)
	newer["save_version"] = SaveCodec.SAVE_VERSION + 1
	t._check(SaveCodec.decode(newer, _library).status == SaveCodec.Status.NEWER_VERSION, "a save from a newer build is refused, not migrated")
	var seated := GameSession.new(_library)
	seated.advance_day(1)
	seated.announce_arrival(EDITH)
	seated.seat_visitor(EDITH)
	t._check(not seated.set_open_view(DRAWERS) and not seated.set_open_view(DRAWER, CENTRE), "the drawers are not looked at while a visitor is seated")


## The Build 010 playtest save (tools/make_playtest_build010.gd) is a valid current
## save, with the drawers unopened and nothing done for the player.
func _test_playtest_fixture() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLAYTEST))
	var decoded := SaveCodec.decode(raw, _library) if raw is Dictionary else null
	t._check(decoded != null and decoded.is_ok() and decoded.migrated_from == 8, "the Build 010 playtest save is a valid version 8 save, migrated to the current version")
	if decoded == null or not decoded.is_ok():
		return
	var session := GameSession.new(_library, decoded.progress, decoded.workspace)
	t._check(session.progress.opened_drawers.is_empty() and not session.is_available(NOTICE) and session.workspace.open_view == WorkspaceState.VIEW_NONE
		and session.is_open(EDITH) and session.findings(EDITH).evidence.is_empty(),
		"it starts at the desk with an inquiry open, no drawer opened and nothing collected")


# --- Office ----------------------------------------------------------------------------

func _desk_positions(office: HistorianOffice) -> Dictionary:
	var positions := {}
	for resource_id in office.session.desk_resources():
		positions[resource_id] = office.session.workspace.desk_entry(resource_id).position
	return positions


func _tap(control: Control) -> void:
	var at: Vector2 = t._to_window(t._centre(control))
	t._touch(at, true)
	t._touch(at, false)


func _window_rect() -> Rect2:
	return Rect2(Vector2.ZERO, t.root.get_visible_rect().size)


## The drawers view keeps the composition at every size: banks in order, relative
## sizes, the knee space under the central drawer, every front within the window.
func _test_desk_view_layout(size: Vector2i) -> void:
	var office: HistorianOffice = await t._new_office(t.save_slot("desk_layout_%d" % size.x))
	t.root.size = size
	await t._frames(3)
	var front := office.desk_front
	t._check(front.visible and t._inside(front.get_global_rect(), _window_rect())
		and not front.get_global_rect().intersects(office.desk_surface.get_global_rect()),
		"the desk front is in view and outside the desktop at %s" % size)
	t._check(office.open_desk_drawers(), "it opens the drawers view")
	await t._frames(2)
	var view := office.drawers_view
	var rects := {}
	for drawer_id in ORDER:
		rects[drawer_id] = view.drawer_button(drawer_id).get_global_rect()
	var inside := ORDER.all(func(id: StringName) -> bool: return t._inside(rects[id], _window_rect()))
	var apart := true
	for a in ORDER.size():
		for b in range(a + 1, ORDER.size()):
			apart = apart and not (rects[ORDER[a]] as Rect2).intersects(rects[ORDER[b]])
	t._check(inside and apart, "all eleven drawers are within the window and none overlaps another at %s" % size)
	var thin: float = rects[LEFT_1].size.y
	var ratio := func(id: StringName) -> float: return (rects[id] as Rect2).size.y / thin
	t._check(absf(ratio.call(&"drawer_demo_left_2") - 1.0) < 0.02 and absf(ratio.call(LEFT_3) - 1.55) < 0.05
		and absf(ratio.call(&"drawer_demo_left_4") - 2.2) < 0.05 and absf(ratio.call(&"drawer_demo_left_5") - 2.2) < 0.05,
		"relative sizes are kept: two thin, a medium and two large drawers at %s" % size)
	var stacked := true
	for i in 4:
		for side: String in ["left", "right"]:
			stacked = stacked and (rects[StringName("drawer_demo_%s_%d" % [side, i + 1])] as Rect2).end.y < (rects[StringName("drawer_demo_%s_%d" % [side, i + 2])] as Rect2).position.y
	var mirrored := true
	for i in 5:
		var left: Rect2 = rects[StringName("drawer_demo_left_%d" % (i + 1))]
		var right: Rect2 = rects[StringName("drawer_demo_right_%d" % (i + 1))]
		mirrored = mirrored and is_equal_approx(left.position.y, right.position.y) and is_equal_approx(left.size.y, right.size.y) and left.end.x < right.position.x
	var centre: Rect2 = rects[CENTRE]
	t._check(stacked and mirrored, "the pedestals are stacked top to bottom and mirror each other at %s" % size)
	t._check(centre.position.x > (rects[LEFT_1] as Rect2).end.x and centre.end.x < (rects[RIGHT_1] as Rect2).position.x
		and is_equal_approx(centre.position.y, (rects[LEFT_1] as Rect2).position.y) and centre.end.y < (rects[&"drawer_demo_left_2"] as Rect2).end.y,
		"the central drawer is between the pedestals at the top, the knee space open beneath it at %s" % size)
	var canvas_scale: Vector2 = t.root.get_final_transform().get_scale()
	t._check(ORDER.all(func(id: StringName) -> bool: return (rects[id] as Rect2).size.y * canvas_scale.y >= 30.0 and (rects[id] as Rect2).size.x * canvas_scale.x >= 44.0)
		and view.back_button().size.y * canvas_scale.y >= 30.0, "every drawer and the way back are large enough to press at %s" % size)
	await t._free(office)


## One visit, alternating mouse and touch: a locked drawer, the central drawer, reading,
## inspecting, taking to the desk, putting back, and every way back.
func _test_drawers_in_office(size: Vector2i) -> void:
	var office: HistorianOffice = await t._new_office(t.save_slot("desk_office_%d" % size.x))
	t.root.size = size
	await t._frames(3)
	var session := office.session
	var day := session.progress.day
	var before := _desk_positions(office)
	var bookmark := session.workspace.page_for(HANDLING)
	t._check(office.desk_front.badge_text().is_empty(), "nothing new is shown on the desk front before anything is found")
	t._click(t._to_window(t._centre(office.desk_front)))
	await t._frames(2)
	var view := office.drawers_view
	t._check(view.is_open() and not office.is_at_desk() and office.is_modal_open() and session.workspace.open_view == DRAWERS,
		"pressing the desk front shows the drawers at %s" % size)
	# A locked drawer, by touch: a plain answer, and nothing more.
	_tap(view.drawer_button(LEFT_3))
	await t._frames(2)
	t._check(not office.drawer_view.is_open() and view.status_text() == "Left pedestal, middle drawer: locked."
		and view.drawer_button(LEFT_3).accessibility_name == "Left pedestal, middle drawer (locked)" and session.progress.opened_drawers.is_empty()
		and session.workspace.open_view == DRAWERS, "a locked drawer says so plainly and stays shut at %s" % size)
	# The central drawer, with the mouse.
	await t.click_visible(view.drawer_button(CENTRE))
	await t._frames(1)
	var drawer := office.drawer_view
	t._check(drawer.is_open() and drawer.drawer_id() == CENTRE and session.workspace.open_view == DRAWER and view.is_covered()
		and drawer.displayed_text().contains("New: Notice to Room Users") and drawer.displayed_text().contains("New: Felt pen-wiper"),
		"the central drawer opens on what it holds, both new at %s" % size)
	t._check(office.desk_front.badge_text() == "New", "the desk front shows something new lies in a drawer")
	t._click(t._to_window(t._centre(view.drawer_button(LEFT_1))))
	await t._frames(1)
	t._check(drawer.drawer_id() == CENTRE and view.status_text() != "Left pedestal, first thin drawer: locked.",
		"the desk behind the open drawer does not respond")
	# Read the notice (touch); turn the page; back to the drawer.
	_tap(drawer.open_button(NOTICE))
	await t._frames(2)
	t._check(office.reader.is_open() and office.reader.close_button().text == "Back to drawer" and not drawer.visible
		and session.workspace.open_view == WorkspaceState.VIEW_BOOK and session.workspace.open_view_from == DRAWER,
		"the notice opens in the ordinary reader, which says it returns to the drawer at %s" % size)
	await t.click_visible(office.reader.get_node("%NextButton") as Button)
	t._check(office.reader.current_page().id == N_LAMPS and session.workspace.page_for(NOTICE) == N_LAMPS, "its pages turn and its place is kept")
	await t.click_visible(office.reader.close_button())
	await t._frames(1)
	t._check(drawer.is_open() and drawer.drawer_id() == CENTRE and not office.reader.visible and session.workspace.open_view == DRAWER
		and drawer.displayed_text().contains("Notice to Room Users") and not drawer.displayed_text().contains("New: Notice"),
		"closing the reader returns to the drawer; the notice is no longer new at %s" % size)
	# Look closely at the pen-wiper (mouse); turn it over; Escape back to the drawer.
	await t.click_visible(drawer.open_button(WIPER))
	await t._frames(2)
	t._check(office.inspection_view.is_open() and office.inspection_view.artifact_id() == WIPER and office.inspection_view.close_button().text == "Back to drawer",
		"the pen-wiper opens in the ordinary inspection at %s" % size)
	await t.click_visible(office.inspection_view.face_button(W_UNDER))
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(drawer.is_open() and not office.inspection_view.is_open() and session.workspace.faces().get(WIPER) == W_UNDER
		and session.progress.encountered_evidence.has(W_UNDER),
		"Escape returns from the inspection to the drawer; the underside counts as looked at")
	t._check(office.desk_front.badge_text().is_empty(), "with both looked at, the desk front shows nothing new")
	# Take the notice to the desk (touch): the drawer stays open; then put it back from the board (mouse).
	_tap(drawer.take_button(NOTICE))
	await t._frames(2)
	var notice := office.book_object_for(NOTICE)
	t._check(drawer.is_open() and drawer.drawer_id() == CENTRE and view.is_open() and session.is_on_desk(NOTICE)
		and session.workspace.open_view == DRAWER and drawer.take_button(NOTICE) == null and drawer.displayed_text().contains("On the desk"),
		"\"Take to desk\" lays the notice on the desk and leaves the drawer open, saying so, at %s" % size)
	t._check(drawer.take_button(WIPER).has_focus() and drawer.subtitle_text().contains("on your desk"),
		"focus moves on to the pen-wiper, and the drawer says where the notice went")
	t._check(notice.is_letter and notice.put_away_button().accessibility_name == "Put Notice to Room Users back in its desk drawer",
		"on the desk it is a sheet of paper, to be put back in its desk drawer")
	for resource_id: StringName in before:
		t._check(session.workspace.desk_entry(resource_id).position == before[resource_id], "%s has not moved" % resource_id)
	await t.click_visible(drawer.close_button())
	await t.click_visible(view.back_button())
	await t._frames(1)
	await t.open_board(office, NOTICE)
	t._check(notice.visible and notice.has_focus() and t._inside(notice.get_global_rect(), office.workspace.get_global_rect()),
		"on the board the notice lies on the desk, in focus, at %s" % size)
	await t.click_visible(notice.put_away_button())
	await t._frames(1)
	t._check(not session.is_on_desk(NOTICE) and session.drawer_contents(CENTRE) == [NOTICE, WIPER] and office.is_at_board()
		and office.board.status_text().contains("drawer"),
		"put away, it is back in the central drawer, and the player is still at the board at %s" % size)
	await t.back_to_chair(office)
	# Back through the views: drawer, then the drawers, then the chair.
	t._click(t._to_window(t._centre(office.desk_front)))
	await t._frames(2)
	await t.click_visible(view.drawer_button(RIGHT_1))
	t._check(drawer.is_open() and drawer.displayed_text().contains("The drawer is empty."), "the accessible thin drawer is empty, and says so")
	await t.click_visible(drawer.close_button())
	await t._frames(1)
	t._check(not drawer.is_open() and view.is_open() and not view.is_covered() and session.workspace.open_view == DRAWERS
		and view.drawer_button(RIGHT_1).has_focus(), "closing the drawer returns to the drawers, with it focused")
	await t.click_visible(view.back_button())
	await t._frames(1)
	t._check(office.is_at_desk() and not view.is_open() and session.workspace.open_view == WorkspaceState.VIEW_NONE,
		"\"Back to your chair\" returns to the seated view at %s" % size)
	t._check(session.progress.day == day and session.workspace.page_for(HANDLING) == bookmark and _desk_positions(office) == before,
		"no book moved, no bookmark was lost and the day did not advance at %s" % size)
	t._check(session.findings(EDITH).evidence.is_empty() and session.progress.received_cases.is_empty(), "nothing was added to any finding")
	await t._frames(3)
	await t._free(office)


## Before discovery nothing in a drawer appears in any list, chooser, title or name.
func _test_isolation_in_office() -> void:
	var office: HistorianOffice = await t._new_office(t.save_slot("desk_isolation"))
	var titles := ["Notice to Room Users", "Felt pen-wiper"]
	var leaks := func(text: String) -> bool: return titles.any(func(title: String) -> bool: return text.contains(title))
	office.turn_to(OfficeRoom.LEFT)
	office.open_shelf()
	await t._frames(1)
	var shelf_text := office.shelf_view.displayed_text()
	office.shelf_view.close()
	office.turn_to(OfficeRoom.REAR)
	office.open_inbox()
	await t._frames(1)
	var inbox_text := office.inbox_view.displayed_text()
	office.inbox_view.close()
	office.turn_to(OfficeRoom.RIGHT)
	office.open_cabinet()
	await t._frames(1)
	var cabinet_text := office.cabinet_view.displayed_text()
	office.cabinet_view.close()
	office.return_to_chair()
	await t._frames(1)
	t._check(not leaks.call(shelf_text) and not leaks.call(inbox_text) and not leaks.call(cabinet_text),
		"the shelf, the tray and the cabinet do not list what lies in a drawer")
	await t.open_board(office)
	office.open_comparison()
	await t._frames(1)
	var chooser := " ".join(office.comparison_view.chooser_titles(0))
	office.comparison_view.close()
	await t._frames(1)
	t._check(not chooser.is_empty() and not leaks.call(chooser), "nor does the comparison's chooser")
	await t.back_to_chair(office)
	office.open_desk_drawers()
	await t._frames(1)
	var names := office.desk_front.accessibility_name + office.desk_front.tooltip_text
	for drawer_id in ORDER:
		var front := office.drawers_view.drawer_button(drawer_id)
		names += front.accessibility_name + front.tooltip_text + front.text
	office.open_drawer(LEFT_1)
	names += office.drawers_view.status_text()
	t._check(not leaks.call(names) and not office.drawer_view.is_open(), "nor the desk front, the drawers, their names or a locked answer")
	t._check(not office.open_book(NOTICE, DRAWER) and not office.open_artifact(WIPER, DRAWER) and not office.retrieve_book(NOTICE),
		"an undiscovered item cannot be opened or taken out by asking for it")
	office.drawers_view.close()
	await t._frames(3)
	await t._free(office)


## Keyboard alone: the drawers are reached in order with Tab, opened with Enter, closed with Escape.
func _test_keyboard() -> void:
	var office: HistorianOffice = await t._new_office(t.save_slot("desk_keys"))
	office.desk_front.grab_focus()
	t._key(KEY_ENTER)
	await t._frames(2)
	var view := office.drawers_view
	t._check(view.is_open() and view.drawer_button(LEFT_1).has_focus(), "Enter on the focused desk front shows the drawers, the first focused")
	view.focus_drawer(CENTRE)
	t._key(KEY_TAB)
	await t._frames(1)
	t._check(view.drawer_button(RIGHT_1).has_focus(), "Tab moves from the central drawer to the next in order")
	t._key(KEY_ENTER)
	await t._frames(2)
	t._check(office.drawer_view.is_open() and office.drawer_view.drawer_id() == RIGHT_1, "Enter opens the focused drawer")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(not office.drawer_view.is_open() and view.is_open() and view.drawer_button(RIGHT_1).has_focus(), "Escape closes the drawer")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(office.is_at_desk() and office.desk_front.has_focus(), "Escape again returns to the chair, focus on the desk front")
	await t._frames(3)
	await t._free(office)


## Read or inspected in its drawer, a found item offers no Compare, and asked anyway the
## office compares nothing, fetches nothing and moves nobody: comparison is done at the
## desk. Taken to the desk, the notice and the pen-wiper are set side by side at the
## board, and closing returns to the notice, read there.
func _test_compare_from_drawer() -> void:
	var office: HistorianOffice = await t._new_office(t.save_slot("desk_compare"))
	office.open_desk_drawers()
	office.open_drawer(CENTRE)
	await t._frames(1)
	await t.click_visible(office.drawer_view.open_button(NOTICE))
	await t._frames(1)
	var cv := office.comparison_view
	t._check(office.reader.is_open() and not office.reader.compare_button().visible, "read in its drawer, the notice offers no Compare")
	office.reader.compare_requested.emit(NOTICE, N_HOURS)
	await t._frames(1)
	t._check(not cv.is_open() and office.reader.is_open() and office.session.workspace.open_view_from == DRAWER
		and not office.session.is_on_desk(NOTICE) and office.facing() == OfficeRoom.DESK,
		"asked anyway, nothing is compared, nothing is fetched and the player stays at the drawer")
	await t.click_visible(office.reader.close_button())
	await t._frames(1)
	await t.click_visible(office.drawer_view.open_button(WIPER))
	await t._frames(1)
	t._check(office.inspection_view.is_open() and not office.inspection_view.compare_button().visible,
		"nor does the pen-wiper, inspected in its drawer")
	await t.click_visible(office.inspection_view.close_button())
	await t._frames(1)
	for id: StringName in [NOTICE, WIPER]:
		await t.click_visible(office.drawer_view.take_button(id))
		await t._frames(1)
	t._check(office.session.is_on_desk(NOTICE) and office.session.is_on_desk(WIPER) and office.drawer_view.is_open(),
		"both are taken to the desk; the drawer stays open")
	office.drawer_view.close()
	await t._frames(1)
	office.drawers_view.close()
	await t._frames(1)
	await t.open_board(office)
	office.open_book(NOTICE)
	await t._frames(1)
	await t.click_visible(office.reader.compare_button())
	await t._frames(2)
	t._check(cv.is_open() and cv.showing(0) == WorkspaceState.VIEW_BOOK and cv.book_reader(0).current_page().id == N_HOURS,
		"at the board, the notice goes in the left pane of a comparison")
	await t.click_visible(cv.chooser_button(1, WIPER))
	await t._frames(1)
	t._check(cv.showing(1) == WorkspaceState.VIEW_ARTIFACT, "the pen-wiper, found with it and lying on the desk, is set beside it")
	await t.click_visible(cv.close_button())
	await t._frames(2)
	t._check(office.reader.is_open() and office.reader.close_button().text == "Back to desk" and office.facing() == OfficeRoom.BOARD
		and office.session.workspace.open_view_from == WorkspaceState.VIEW_NONE, "closing the comparison returns to the notice, read at the board")
	await t.click_visible(office.reader.close_button())
	await t._frames(3)
	await t._free(office)


func _test_restart_restoration() -> void:
	var slot: String = t.save_slot("desk_restart")
	var office: HistorianOffice = await t._new_office(slot)
	office.open_desk_drawers()
	office.open_drawer(CENTRE)
	await t._frames(1)
	await t.click_visible(office.drawer_view.open_button(NOTICE))
	await t.click_visible(office.reader.get_node("%NextButton") as Button)
	await t._frames(3)
	await t._free(office)
	office = await t._new_office(slot)
	t._check(office.reader.is_open() and office.reader.current_page().id == N_LAMPS and office.reader.close_button().text == "Back to drawer"
		and office.drawers_view.is_open() and office.session.is_drawer_opened(CENTRE), "after a restart the notice is open where it was, from its drawer")
	await t.click_visible(office.reader.close_button())
	await t._frames(1)
	t._check(office.drawer_view.is_open() and office.drawer_view.drawer_id() == CENTRE, "and closes to its drawer")
	await t._frames(3)
	await t._free(office)
	office = await t._new_office(slot)
	t._check(office.drawer_view.is_open() and office.drawer_view.drawer_id() == CENTRE and office.drawers_view.is_covered(),
		"a restart in an open drawer reopens it")
	await t.click_visible(office.drawer_view.close_button())
	await t._frames(3)
	await t._free(office)
	office = await t._new_office(slot)
	t._check(office.drawers_view.is_open() and not office.drawer_view.is_open() and not office.drawers_view.is_covered(),
		"a restart at the drawers shows the drawers")
	await t.click_visible(office.drawers_view.back_button())
	await t._frames(3)
	await t._free(office)
	office = await t._new_office(slot)
	t._check(office.is_at_desk() and office.save_notice_text().is_empty(), "and at the chair, the chair, without any notice")
	await t._free(office)


## Away from the seated view no visitor arrives and nothing beneath responds; with a
## visitor seated the drawers do not open.
func _test_visitors() -> void:
	var office: HistorianOffice = await t._new_office(t.save_slot("desk_visitors"))
	office.session.advance_day(1)
	office._render_room()
	t._check(office.session.expected_arrivals() == [EDITH, HENRY], "two visitors are expected")
	var day := office.session.progress.day
	office.open_desk_drawers()
	await t._frames(1)
	t._check(office.arrivals.advance(1000.0) == &"" and office.session.visitors_at_door().is_empty(), "no one arrives while looking at the drawers")
	office.open_drawer(CENTRE)
	await t._frames(1)
	t._check(office.arrivals.advance(1000.0) == &"", "nor with a drawer open")
	await t.click_visible(office.drawer_view.open_button(NOTICE))
	t._check(office.arrivals.advance(1000.0) == &"", "nor while reading from it")
	t._check(not office.open_shelf() and not office.open_calendar() and not office.open_comparison() and not office.open_desk_drawers(),
		"nothing else opens over it")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(office.is_at_desk() and office.session.progress.day == day, "back at the chair, the day unchanged")
	var knocked: int = await t.arrive_all(office)
	t._check(knocked == 2, "back at the desk, the visitors arrive as usual")
	await t.answer_and_invite(office, EDITH)
	t._click(t._to_window(t._centre(office.desk_front)))
	await t._frames(1)
	t._check(office.session.seated_case_id() == EDITH and not office.drawers_view.is_open() and not office.open_desk_drawers(),
		"with a visitor seated, the drawers do not open and the consultation is not displaced")
	await t._frames(3)
	await t._free(office)


## A real Build 009 save opens as it was; its first save is the current version, with the
## Build 009 file kept as the backup; the drawers then work.
func _test_build009_save_in_office() -> void:
	var path: String = t.save_slot("desk_build009")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(BUILD009_SAVES[1]))
	file.close()
	var office: HistorianOffice = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.inspection_view.is_open() and office.desk_front.visible,
		"a Build 009 save reopens its open inspection without a notice")
	await t._frames(2)
	var written: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var backup: Variant = JSON.parse_string(FileAccess.get_file_as_string(path.get_basename() + ".backup.json"))
	t._check(written is Dictionary and written["save_version"] == SaveCodec.SAVE_VERSION and written["progress"]["opened_drawers"] == []
		and backup is Dictionary and backup["save_version"] == 7, "the first save writes the current version, keeping the Build 009 file as the backup")
	await t.click_visible(office.inspection_view.close_button())
	await t._frames(1)
	office.cabinet_view.close()
	await t._frames(1)
	t._check(office.facing() == OfficeRoom.RIGHT and office.return_to_chair(), "the cabinet stands on the right wall; back to the chair")
	t._check(office.open_desk_drawers() and office.open_drawer(CENTRE) and office.session.is_available(NOTICE),
		"the central drawer can then be opened")
	await t._frames(3)
	await t._free(office)
