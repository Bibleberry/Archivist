class_name TravelTests
extends RefCounted
## Build 016 (beyond the office): the atlas and its validation (IDs, routes, links,
## viewpoints, discoveries, art bindings, reachability); the travel rules (where the
## player may go, when, and from what state; viewpoints within a place; features and
## people that are there only at times; discoveries made once, their notes filed in the
## office and a drawer opened by what was learned); state isolation (the office's desk,
## storage, findings, facing and visitors untouched by any number of journeys); save
## version 12 (round trip away from home, the open feature, migration of version 11
## saves, real older saves, impossible saves refused, content that changed handled by
## putting the player somewhere safe); the playtest save; and the office: going out
## and coming back with real clicks, touch and keys, nothing in the office reachable
## while away, arrivals waiting, restarts away from home, and the phone-landscape size.
## Office checks use real input; they cannot prove how it looks or feels.

const ATLAS := "res://content/locations/atlas_demo.json"
const FIXTURES := "res://tests/fixtures/travel/"
const PLAYTEST := "res://tests/fixtures/playtest_build016.json"
const HOME := AtlasLoader.HOME_ID
const RECORD := &"loc_demo_record_office"
const HALL := &"loc_demo_market_hall"
const COUNTER := &"vp_demo_record_searchroom"
const PRESS := &"vp_demo_record_map_press"
const SQUARE := &"vp_demo_market_hall_square"
const INSIDE := &"vp_demo_market_hall_inside"
const CLERK := &"feat_demo_record_clerk"
const RULES := &"feat_demo_record_rules"
const PLAN := &"feat_demo_record_boundary_plan"
const STONE := &"feat_demo_market_hall_stone"
const KEEPER := &"feat_demo_market_hall_keeper"
const D_DIRECTIONS := &"disc_demo_market_hall_directions"
const D_PLAN := &"disc_demo_town_plan_notes"
const D_KEY := &"disc_demo_spare_drawer_key"
const PLAN_NOTES := &"book_demo_notes_town_plan"
const STONE_NOTES := &"book_demo_notes_hall_stone"
const RECEIPT := &"book_demo_mason_receipt"
const KEY_DRAWER := &"drawer_demo_right_4"
const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"
const PHONE_LANDSCAPE := Vector2i(800, 360)
const OLDER_SAVES: PackedStringArray = [
	"res://tests/fixtures/save_build003_in_progress.json",
	"res://tests/fixtures/save_build007_open_inquiry.json",
	"res://tests/fixtures/save_build009_day3_desk.json",
	"res://tests/fixtures/playtest_build011.json",
	"res://tests/fixtures/playtest_build012.json",
	"res://tests/fixtures/playtest_build013.json",
]

var t
var _library: LibraryLoader.Result


func _init(runner) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(t.LIBRARY)
	_test_atlas()
	_test_invalid_atlases()
	_test_travel_rules()
	_test_viewpoints_and_features()
	_test_discoveries()
	_test_state_isolation()
	_test_save_round_trip()
	_test_older_saves()
	_test_invalid_and_changed_saves()
	_test_playtest_fixture()
	await _test_office_journey()
	await _test_nothing_in_office_while_away()
	await _test_restart_away(t.BASE_SIZE)
	await _test_restart_away(PHONE_LANDSCAPE)
	await _test_touch_and_keys()
	await _test_changed_content_in_office()


# --- Content ---------------------------------------------------------------------------

func _test_atlas() -> void:
	t._check(_library.is_ok() and _library.atlas != null, "the demo library loads its atlas cleanly: %s" % "; ".join(_library.errors))
	if _library.atlas == null:
		return
	var atlas := _library.atlas
	t._check(atlas.id == &"atlas_demo_town" and atlas.locations.size() == 2 and atlas.home_routes == [RECORD, HALL],
		"the atlas has the office as home and two destinations, in authored order")
	var record := atlas.location(RECORD)
	t._check(record.viewpoints.size() == 2 and record.arrival_viewpoint == COUNTER and record.viewpoint(COUNTER).link_to(PRESS) != null
		and record.viewpoint(PRESS).link_to(COUNTER) != null, "the Record Office has two linked viewpoints, arriving at the counter")
	t._check(atlas.location(HALL).availability != null and atlas.location(HALL).routes.has(HOME) and record.routes.has(HOME),
		"the Market Hall opens only under a condition; every place has a way home")
	t._check(atlas.location(HALL).feature(KEEPER).is_person() and atlas.location(HALL).feature(KEEPER).availability.min_day == 2
		and record.feature(CLERK).is_person() and not record.feature(PLAN).is_person(),
		"each destination has a fixed thing to examine and a person; the keeper is there only from day 2")
	t._check(atlas.discoveries().size() == 4 and atlas.discovery(D_PLAN).effects.unlock_items == [PLAN_NOTES]
		and atlas.feature_of_discovery(D_KEY).id == KEEPER, "four discoveries, each found at its feature")
	for place in atlas.locations:
		for view in place.viewpoints:
			t._check(atlas.art.viewpoints.has(view.id) and atlas.art.binding(view.id).image == null,
				"%s is bound to placeholder art, separately from its rules" % view.id)
	var notes := _library.book(PLAN_NOTES)
	t._check(notes != null and notes.storage == BookData.STORAGE_CORRESPONDENCE and not notes.unlocked_by_default
		and _library.book(RECEIPT).drawer == KEY_DRAWER and _library.desk.drawer(KEY_DRAWER).unlock.required_flags == {"knows_spare_drawer_key": true},
		"notes made away are filed in the correspondence tray; the receipt lies in a drawer that what is learned opens")


func _test_invalid_atlases() -> void:
	print("(expected atlas errors follow)")
	var broken := AtlasLoader.load_file(FIXTURES + "atlas_broken.json")
	var expect := {
		"a place leading to itself": "a place cannot lead to itself",
		"a route to an unknown place": "loc_test_unknown is not a location of this atlas",
		"a place with no way home": "every place needs a way back to the office",
		"a home route to a place not in the atlas": "home.routes: loc_test_nowhere is not a location",
		"a file declaring another ID": "the atlas expects loc_test_mismatch",
		"a place no route leads to": "no route leads to loc_test_unrouted",
		"a link to another place's viewpoint": "a journey elsewhere is a route, not a link",
		"two tabs on one side": "two links on the left side",
		"a viewpoint not reachable from arrival": "vp_test_island_b cannot be reached from the arrival viewpoint",
		"a feature outside the view": "area must lie within the view",
		"a discovery with an unsupported effect": "discovery.unlock_cases is not supported",
		"a viewpoint with no art binding": "viewpoint vp_test_plain_a has no art binding",
		"art bound to an unknown viewpoint": "viewpoints.vp_test_nowhere: not a viewpoint of the atlas",
		"an unknown placeholder style": "style must be one of",
		"a missing image": "must be an imported Texture2D resource",
	}
	for label: String in expect:
		t._check(t._any_contains(broken.errors, expect[label]), "the atlas check reports %s" % label)
	t._check(not broken.is_ok() and broken.location(&"loc_test_links") == null and broken.location(&"loc_test_island") == null
		and broken.location(&"loc_test_feature") == null and broken.location(&"loc_test_mismatch") == null
		and broken.location(&"loc_test_plain") != null, "broken places are left out; a sound one still loads")

	var result := LibraryLoader.Result.new()
	result.books = _library.books
	result.desk = _library.desk
	for book in _library.books:
		result._index_book(book)
	LibraryLoader._load_atlas(result, {"atlas": {"id": "atlas_test_drawer_item", "path": FIXTURES + "atlas_drawer_item.json"}}, "fixture")
	t._check(result.atlas == null and t._any_contains(result.errors, "book_demo_office_notice, which is kept in a desk drawer")
		and t._any_contains(result.errors, "book_test_not_here, which is not in this library"),
		"a discovery may not unlock what a drawer keeps or what the library lacks; such an atlas is not used")
	var bad_entry := LibraryLoader.Result.new()
	LibraryLoader._load_atlas(bad_entry, {"atlas": "content/locations/atlas.json"}, "fixture")
	t._check(t._any_contains(bad_entry.errors, "atlas must be an {\"id\", \"path\"} object"), "a malformed atlas entry is reported")

	var closed := AtlasLoader.load_file(FIXTURES + "atlas_closed.json")
	t._check(closed.is_ok(), "an atlas whose place never opens is well-formed: %s" % "; ".join(closed.errors))
	var with_closed := LibraryLoader.load_file(t.LIBRARY)
	with_closed.atlas = closed
	t._check(t._any_contains(ProgressionCheck.run(with_closed), "discovery disc_test_closed can never be made"),
		"the reachability check reports a discovery that can never be made")
	var phase_library := LibraryLoader.load_file(t.LIBRARY)
	var phase_place := phase_library.atlas.location(RECORD)
	phase_place.availability = Availability.new()
	phase_place.availability.phase = ProgressState.PHASE_DAY
	phase_place.feature(PLAN).availability = Availability.new()
	phase_place.feature(PLAN).availability.phase = ProgressState.PHASE_NIGHT
	t._check(t._any_contains(ProgressionCheck.run(phase_library), "discovery disc_demo_town_plan_notes can never be made"),
		"reachability respects incompatible place and feature phases")
	var without_atlas := LibraryLoader.load_file(t.LIBRARY)
	without_atlas.atlas = null
	var problems := ProgressionCheck.run(without_atlas)
	t._check(t._any_contains(problems, "book_demo_notes_town_plan is not unlocked_by_default and nothing in this library unlocks it")
		and t._any_contains(problems, "drawer drawer_demo_right_4 can never become accessible"),
		"without the atlas, what only travel provides is reported as unreachable")


# --- Rules -----------------------------------------------------------------------------

func _test_travel_rules() -> void:
	var session := GameSession.new(_library)
	t._check(session.location_id() == HOME and not session.is_away() and session.travel_destinations() == [RECORD],
		"a new game starts in the office; only the Record Office is open (the hall is not listed)")
	t._check(session.travel_problem(&"loc_demo_nowhere") == "There is no such place." and session.travel_problem(HOME) == "You are already there."
		and session.travel_problem(HALL) != "" and not session.travel_to(HALL) and not session.travel_to(&"loc_demo_nowhere"),
		"an unknown place, the place itself and a closed place are refused")
	t._check(session.set_open_view(WorkspaceState.VIEW_NOTEBOOK) and session.travel_problem(RECORD) == "Sit back at the desk first."
		and not session.travel_to(RECORD), "the player leaves only from the chair with nothing open")
	session.set_open_view(WorkspaceState.VIEW_NONE)
	session.turn_to(OfficeRoom.LEFT)
	t._check(not session.travel_to(RECORD), "not from a wall either")
	session.turn_to(OfficeRoom.DESK)
	session.announce_arrival(EDITH)
	t._check(session.travel_problem(RECORD) == "Someone is at the door." and not session.travel_to(RECORD), "not with someone at the door")
	session.seat_visitor(EDITH)
	t._check(session.travel_problem(RECORD) == "Someone is sitting across the desk." and not session.travel_to(RECORD), "not with someone seated")
	session.receive_case(EDITH)
	var day := session.progress.day
	t._check(session.travel_to(RECORD) and session.is_away() and session.location_id() == RECORD
		and session.workspace.location_viewpoint == COUNTER and session.progress.visited_locations == [RECORD]
		and session.progress.day == day, "the journey arrives at once at the arrival viewpoint; no time passes")
	t._check(session.travel_destinations() == [HOME] and session.travel_problem(HALL) != "",
		"from the Record Office: home; the hall still closed")
	t._check(not session.can_begin_night() and not session.begin_night(day).ok
		and not session.advance_day(day).ok and session.progress.day == day and not session.is_night(),
		"neither the evening nor the next day can begin away from the office")
	t._check(session.travel_to(HOME) and not session.is_away() and session.workspace.location_viewpoint == &"",
		"the way home is always open")
	for i in 3:
		session.travel_to(RECORD)
		session.travel_to(HOME)
	t._check(session.progress.visited_locations == [RECORD] and not session.is_away(), "repeated journeys change nothing but where the player is")
	var bare := LibraryLoader.load_file(t.LIBRARY)
	bare.atlas = null
	var stay := GameSession.new(bare)
	t._check(stay.travel_destinations().is_empty() and not stay.travel_to(RECORD) and stay.location_id() == HOME,
		"content without an atlas has nowhere to go")


func _test_viewpoints_and_features() -> void:
	var session := GameSession.new(_library)
	session.travel_to(RECORD)
	t._check(_ids(session.present_features()) == [CLERK, RULES], "at the counter: the clerk and the rules")
	t._check(not session.look_toward(SQUARE) and not session.look_toward(COUNTER) and session.workspace.location_viewpoint == COUNTER,
		"only a linked viewpoint of this place can be looked toward")
	t._check(not session.open_feature(PLAN) and session.open_feature_id() == &"", "a feature of another viewpoint cannot be opened from here")
	t._check(session.open_feature(CLERK) and session.open_feature_id() == CLERK and session.is_feature_seen(CLERK)
		and not session.is_feature_seen(RULES), "opening a feature marks it seen and keeps it open")
	t._check(session.look_toward(PRESS) and session.open_feature_id() == &"" and _ids(session.present_features()) == [PLAN, &"feat_demo_record_press"],
		"turning to the map press closes the feature and shows the plan and the press")
	session.record_discovery(PLAN)  # not open: still allowed, the plan is here
	session.look_toward(COUNTER)
	session.record_discovery(CLERK)
	session.travel_to(HOME)
	t._check(session.travel_destinations() == [RECORD, HALL], "what the clerk said opens the Market Hall")
	session.travel_to(HALL)
	t._check(session.workspace.location_viewpoint == SQUARE and session.look_toward(INSIDE)
		and _ids(session.present_features()) == [&"feat_demo_market_hall_clock"] and not session.open_feature(KEEPER),
		"on day 1 the keeper is not in the hall")
	t._check(session.travel_destinations() == [HOME, RECORD], "from the hall: home or the Record Office")
	session.travel_to(HOME)
	session.advance_day(session.progress.day)
	session.travel_to(HALL)
	session.look_toward(INSIDE)
	t._check(session.is_feature_present(KEEPER) and session.open_feature(KEEPER), "from day 2 the keeper is there")


func _test_discoveries() -> void:
	var session := GameSession.new(_library)
	session.travel_to(RECORD)
	session.look_toward(PRESS)
	var unlocked := [0]
	session.availability_changed.connect(func() -> void: unlocked[0] += 1)
	t._check(not session.is_available(PLAN_NOTES) and session.record_discovery(PLAN) and session.has_discovered(D_PLAN)
		and session.is_available(PLAN_NOTES) and session.is_unread(PLAN_NOTES) and unlocked[0] == 1
		and session.stored_resources(BookData.STORAGE_CORRESPONDENCE).has(PLAN_NOTES),
		"writing down the plan's notes files them, unread, in the office's correspondence tray")
	t._check(not session.record_discovery(PLAN) and session.progress.discoveries == [D_PLAN] and unlocked[0] == 1,
		"a discovery is made once")
	t._check(not session.record_discovery(&"feat_demo_record_press") and not session.record_discovery(CLERK),
		"nothing to write at a feature without a discovery, or one not here")
	t._check(session.desk_resources().find(PLAN_NOTES) < 0, "nothing is carried: the notes are in the tray, not on the desk")
	session.look_toward(COUNTER)
	session.record_discovery(CLERK)
	session.travel_to(HOME)
	session.advance_day(1)
	session.travel_to(HALL)
	session.record_discovery(STONE)
	session.look_toward(INSIDE)
	t._check(not session.is_drawer_unlocked(KEY_DRAWER) and session.record_discovery(KEEPER)
		and session.is_drawer_unlocked(KEY_DRAWER) and not session.is_available(RECEIPT),
		"what the keeper says opens a desk drawer at once; its contents are still found by opening it")
	session.travel_to(HOME)
	t._check(session.open_drawer(KEY_DRAWER) and session.is_available(RECEIPT) and session.drawer_contents(KEY_DRAWER) == [RECEIPT]
		and session.retrieve_to_desk(RECEIPT) and session.retrieve_to_desk(STONE_NOTES) and session.can_compare(RECEIPT) and session.can_compare(STONE_NOTES),
		"back at the office the receipt is found in the drawer and laid beside the stone's notes to compare")


## The office is exactly as it was after any number of journeys and discoveries that
## change nothing in it.
func _test_state_isolation() -> void:
	var session := GameSession.new(_library)
	t.take_on(session, EDITH)
	session.select_case(EDITH)
	session.retrieve_to_desk(&"book_demo_reading_old_maps")
	session.move_on_desk(&"book_demo_reading_old_maps", Vector2(0.7, 0.2))
	session.record_page_viewed(&"book_demo_reading_old_maps", _library.book(&"book_demo_reading_old_maps").pages[1].id)
	session.collect_evidence(EDITH, _library.book(&"book_demo_reading_old_maps").pages[1].id)
	var office_before := _office_part(SaveCodec.encode(session))
	session.travel_to(RECORD)
	session.open_feature(CLERK)
	session.look_toward(PRESS)
	session.travel_to(HOME)
	session.travel_to(RECORD)
	session.travel_to(HOME)
	t._check(_office_part(SaveCodec.encode(session)) == office_before,
		"the desk, storage, findings, selected inquiry, facing, visitors and day are untouched by journeys")


func _office_part(encoded: Dictionary) -> String:
	var copy: Dictionary = encoded.duplicate(true)
	t.before_travel(copy, "")
	return JSON.stringify(copy)


# --- Saves -----------------------------------------------------------------------------

func _away_session() -> GameSession:
	var session := GameSession.new(_library)
	session.retrieve_to_desk(&"book_demo_reading_old_maps")
	session.move_on_desk(&"book_demo_reading_old_maps", Vector2(0.3, 0.6))
	session.travel_to(RECORD)
	session.record_discovery(CLERK)
	session.look_toward(PRESS)
	session.open_feature(PLAN)
	session.record_discovery(PLAN)
	return session


func _test_save_round_trip() -> void:
	var session := _away_session()
	var encoded := SaveCodec.encode(session)
	t._check(encoded["save_version"] == SaveCodec.SAVE_VERSION
		and encoded["workspace"]["location"] == {"id": String(RECORD), "viewpoint": String(PRESS), "feature": String(PLAN)}
		and encoded["progress"]["visited_locations"] == ["loc_demo_record_office"]
		and encoded["progress"]["discoveries"] == ["disc_demo_market_hall_directions", "disc_demo_town_plan_notes"]
		and encoded["progress"]["seen_features"] == ["feat_demo_record_boundary_plan", "feat_demo_record_clerk"],
		"the current version records where the player is, the open feature, places visited, features seen and discoveries")
	var decoded := SaveCodec.decode(JSON.parse_string(JSON.stringify(encoded)), _library)
	t._check(decoded.is_ok() and decoded.relocated.is_empty(), "the save decodes as it was: %s" % "; ".join(decoded.errors))
	if not decoded.is_ok():
		return
	var restored := GameSession.new(_library, decoded.progress, decoded.workspace)
	t._check(JSON.stringify(SaveCodec.encode(restored)) == JSON.stringify(encoded) and not restored.started_with_changes()
		and restored.location_id() == RECORD and restored.open_feature_id() == PLAN and restored.is_available(PLAN_NOTES),
		"restored away from the office, at the map press with the plan open, exactly as saved")


func _test_older_saves() -> void:
	for path in OLDER_SAVES:
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var original := JSON.stringify(raw)
		var decoded := SaveCodec.decode(raw, _library)
		t._check(JSON.stringify(raw) == original and decoded.is_ok() and decoded.migrated_from == int(raw["save_version"])
			and decoded.workspace.location_id == &"" and decoded.progress.visited_locations.is_empty() and decoded.progress.discoveries.is_empty(),
			"%s (version %d) loads in the office, having been nowhere: %s" % [path.get_file(), raw["save_version"], "; ".join(decoded.errors)])
	var v10: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/playtest_build012.json"))
	var v11 := SaveCodec.migrate_v10(v10)
	v11["progress"]["phase"] = "night"
	var v12 := SaveCodec.migrate_v11(v11, _library)
	var migrated := SaveCodec.migrate_v12(v12, _library)
	var expected := v12.duplicate(true)
	expected["save_version"] = SaveCodec.SAVE_VERSION
	for key in ["visited_locations", "seen_features", "discoveries"]:
		expected["progress"][key] = []
	expected["workspace"]["location"] = {"id": "", "viewpoint": "", "feature": ""}
	t._check(migrated == expected and JSON.stringify(SaveCodec.migrate_v12(v12, _library)) == JSON.stringify(migrated) and v12["save_version"] == 12,
		"migration from version 12 is pure and deterministic, preserves the phase, and adds only empty travel")
	var from11 := SaveCodec.decode(v11, _library)
	t._check(from11.is_ok() and from11.migrated_from == 11 and from11.progress.phase == ProgressState.PHASE_NIGHT
		and from11.workspace.location_id == &"", "a version 11 night save loads at night in the office")
	var newer := SaveCodec.encode(GameSession.new(_library))
	newer["save_version"] = SaveCodec.SAVE_VERSION + 1
	t._check(SaveCodec.decode(newer, _library).status == SaveCodec.Status.NEWER_VERSION, "a newer save is not read")


func _test_invalid_and_changed_saves() -> void:
	var good := SaveCodec.encode(_away_session())
	var refused := {
		"an unknown discovery": func(d: Dictionary) -> void: d["progress"]["discoveries"].append("disc_demo_nowhere"),
		"a discovery at a feature never seen": func(d: Dictionary) -> void: d["progress"]["discoveries"].append("disc_demo_hall_stone_notes"),
		"a discovery listed twice": func(d: Dictionary) -> void: d["progress"]["discoveries"].append("disc_demo_town_plan_notes"),
		"a feature seen at a place never visited": func(d: Dictionary) -> void: d["progress"]["seen_features"].append("feat_demo_market_hall_stone"),
		"an unknown visited place": func(d: Dictionary) -> void: d["progress"]["visited_locations"].append("loc_demo_nowhere"),
		"notes available with no discovery": func(d: Dictionary) -> void: d["progress"]["discoveries"].erase("disc_demo_town_plan_notes"),
		"a view open in the office while away": func(d: Dictionary) -> void: d["workspace"]["open_view"] = {"kind": "notebook", "id": "", "from": ""},
		"the office facing a wall while away": func(d: Dictionary) -> void: d["workspace"]["facing"] = "left",
		"a location that is not an object": func(d: Dictionary) -> void: d["workspace"]["location"] = "loc_demo_record_office",
		"a missing travel record": func(d: Dictionary) -> void: d["progress"].erase("discoveries"),
	}
	for label: String in refused:
		var mutated: Dictionary = JSON.parse_string(JSON.stringify(good))
		refused[label].call(mutated)
		var result := SaveCodec.decode(mutated, _library)
		t._check(result.status == SaveCodec.Status.INVALID and result.progress == null,
			"a save with %s is refused (%s)" % [label, "; ".join(result.errors)])
	var moved := {
		"a place since removed": [func(d: Dictionary) -> void: d["workspace"]["location"]["id"] = "loc_demo_gone", &"", &""],
		"a place not visited": [func(d: Dictionary) -> void: d["workspace"]["location"] = {"id": "loc_demo_market_hall", "viewpoint": "vp_demo_market_hall_square", "feature": ""}, &"", &""],
		"a viewpoint since renamed": [func(d: Dictionary) -> void: d["workspace"]["location"]["viewpoint"] = "vp_demo_gone", RECORD, COUNTER],
		"a feature since gone": [func(d: Dictionary) -> void: d["workspace"]["location"]["feature"] = "feat_demo_gone", RECORD, PRESS],
	}
	for label: String in moved:
		var mutated: Dictionary = JSON.parse_string(JSON.stringify(good))
		moved[label][0].call(mutated)
		var result := SaveCodec.decode(mutated, _library)
		t._check(result.is_ok() and not result.relocated.is_empty() and result.workspace.location_id == moved[label][1]
			and result.workspace.location_viewpoint == moved[label][2] and result.workspace.location_feature == &"",
			"a save at %s puts the player somewhere safe (%s)" % [label, result.relocated])
	var closed: Dictionary = JSON.parse_string(JSON.stringify(good))
	var session := GameSession.new(_library)
	closed["progress"]["visited_locations"].append("loc_demo_market_hall")
	closed["workspace"]["location"] = {"id": "loc_demo_market_hall", "viewpoint": "vp_demo_market_hall_square", "feature": ""}
	closed["progress"]["story_flags"].erase("travel_market_hall_known")
	var result := SaveCodec.decode(closed, _library)
	t._check(result.is_ok() and result.workspace.location_id == &"" and not result.relocated.is_empty() and session != null,
		"a save at a place that is no longer open puts the player back in the office")


func _test_playtest_fixture() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLAYTEST))
	var decoded := SaveCodec.decode(raw, _library) if raw is Dictionary else null
	t._check(decoded != null and decoded.is_ok() and decoded.migrated_from == 12, "the Build 016 playtest save migrates from version 12")
	if decoded == null or not decoded.is_ok():
		return
	var session := GameSession.new(_library, decoded.progress, decoded.workspace)
	t._check(session.progress.day == 2 and not session.is_away() and session.progress.visited_locations.is_empty()
		and session.open_case_ids() == [EDITH] and session.desk_resources().size() == 3 and session.travel_destinations() == [RECORD],
		"it is day 2, in the office, nowhere visited, one inquiry open, three things on the desk")
	# The fixture is kept as the Build 016 preview wrote it (version 12), as a real older
	# save; once migrated it is exactly the state its tool builds today.
	var script: GDScript = load("res://tools/make_playtest_build016.gd")
	var rebuilt: GameSession = script.build()
	t._check(rebuilt != null and SaveCodec.encode(rebuilt) == SaveCodec.encode(session),
		"the playtest save, migrated, is exactly the state its tool builds")


# --- Office ----------------------------------------------------------------------------

func _playtest_office(slot: String, size := Vector2i.ZERO) -> HistorianOffice:
	var path: String = t.save_slot(slot)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(PLAYTEST))
	file.close()
	var office: HistorianOffice = await t._new_office(path)
	if size != Vector2i.ZERO:
		t.root.size = size
		await t._frames(3)
	return office


func _press(control: Control) -> void:
	t._click(t._to_window(t._centre(control)))
	await t._frames(2)


func _test_office_journey() -> void:
	var office := await _playtest_office("travel_journey")
	var desk_before := JSON.stringify(SaveCodec.encode(office.session)["workspace"]["desk"])
	t._check(office.go_out_button != null and office.go_out_button.is_visible_in_tree() and office.is_at_desk(),
		"the seated view offers a way out beside the door")
	await _press(office.go_out_button)
	t._check(office.travel_sheet.is_open() and office.travel_sheet.listed() == [RECORD] and office.is_modal_open()
		and not office.session.is_away(), "\"Go out…\" lists only the open destination; nothing has happened yet")
	await _press(office.travel_sheet.close_button())
	t._check(not office.travel_sheet.is_open() and office.is_at_desk() and not office.session.is_away(), "\"Stay in the office\" changes nothing")
	await _press(office.go_out_button)
	await _press(office.travel_sheet.go_button(RECORD))
	var view := office.location_view
	t._check(view.is_open() and office.session.location_id() == RECORD and view.hotspot(CLERK) != null
		and view.hotspot(CLERK).get_node_or_null("New") != null and office.is_modal_open() and not office.is_at_desk(),
		"\"Go\" arrives at the Record Office counter; the clerk is new")
	await _press(view.hotspot(CLERK))
	t._check(view.feature_sheet.is_open() and view.feature_sheet.feature_id() == CLERK and view.feature_sheet.write_button() != null,
		"pressing the clerk opens what she says, with \"Write this down\"")
	await _press(view.feature_sheet.write_button())
	t._check(office.session.has_discovered(D_DIRECTIONS) and view.feature_sheet.write_button() == null
		and view.feature_sheet.displayed_text().contains("In your notes"), "writing it down records it; the sheet says so")
	await _press(view.feature_sheet.close_button())
	t._check(not view.feature_sheet.is_open() and view.hotspot(CLERK).get_node_or_null("New") == null, "closing returns to the counter; the clerk is no longer new")
	await _press(view.tab_to(PRESS))
	await _press(view.hotspot(PLAN))
	await _press(view.feature_sheet.write_button())
	await _press(view.feature_sheet.close_button())
	t._check(office.session.workspace.location_viewpoint == PRESS and office.session.is_available(PLAN_NOTES), "at the map press, the plan's notes are written")
	await _press(view.leave_button())
	t._check(office.travel_sheet.is_open() and office.travel_sheet.listed() == [HOME, HALL], "leaving lists home and, now, the Market Hall")
	await _press(office.travel_sheet.go_button(HALL))
	t._check(view.is_open() and office.session.location_id() == HALL and office.session.workspace.location_viewpoint == SQUARE,
		"straight on to the Market Hall, without going home")
	await _press(view.tab_to(INSIDE))
	t._check(view.hotspot(KEEPER) != null, "inside the hall on day 2 the keeper is there")
	await _press(view.hotspot(KEEPER))
	await _press(view.feature_sheet.write_button())
	await _press(view.feature_sheet.close_button())
	await _press(view.leave_button())
	await _press(office.travel_sheet.go_button(HOME))
	t._check(not view.is_open() and office.is_at_desk() and office.facing() == OfficeRoom.DESK
		and JSON.stringify(SaveCodec.encode(office.session)["workspace"]["desk"]) == desk_before,
		"home again: in the chair, the desk exactly as it was left")
	t._check(office.session.stored_resources(BookData.STORAGE_CORRESPONDENCE).has(PLAN_NOTES) and office.is_marked_new(PLAN_NOTES)
		and office.session.is_drawer_unlocked(KEY_DRAWER), "the notes wait unread in the tray; the drawer can be opened")
	await _press(office.desk_front)
	await _press(office.drawers_view.drawer_button(KEY_DRAWER))
	t._check(office.drawer_view.is_open() and office.session.is_available(RECEIPT), "the drawer opens on the receipt")
	await t._free(office)


func _test_nothing_in_office_while_away() -> void:
	var office := await _playtest_office("travel_isolation")
	office.open_travel()
	office.travel_to(RECORD)
	await t._frames(2)
	var arrivals := office.arrivals
	t._check(arrivals.advance(1000.0) == &"" and office.session.expected_arrivals() == [HENRY]
		and office.session.visit_stage(HENRY) == ProgressState.VISIT_ARRIVING, "away from the office the expected visitor waits")
	t._check(not office.open_shelf() and not office.open_notebook() and not office.open_calendar() and not office.turn_to(OfficeRoom.LEFT)
		and not office.open_board() and not office.open_desk_drawers(), "nothing in the office opens while away")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(office.location_view.is_open() and office.session.is_away(), "Escape over a place does not take the player home")
	office.location_view.open_feature(RULES)
	await t._frames(1)
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(not office.location_view.feature_sheet.is_open() and office.session.open_feature_id() == &"" and office.location_view.is_open(),
		"Escape closes an open feature, back to the viewpoint")
	office.location_view.open_feature(RULES)
	t._check(not office.open_travel(), "not with a feature open")
	office.location_view.feature_sheet.close()
	t._check(office.open_travel() and office.travel_sheet.is_open(), "the travel list opens from a place with nothing open")
	office.travel_to(HOME)
	await t._frames(2)
	var knocked := arrivals.advance(1000.0)
	if knocked == &"":
		knocked = arrivals.advance(1000.0)
	t._check(office.is_at_desk() and knocked == HENRY and office.session.visit_stage(HENRY) == ProgressState.VISIT_AT_DOOR,
		"back at the desk the visitor arrives")
	t._check(not office.open_travel() or office.travel_sheet.displayed_text().contains("Someone is at the door."),
		"with someone at the door the travel list says why nobody can leave")
	await t._free(office)


## Quit away from home with a feature open; restart: the same place, viewpoint and
## feature; close it and go home to the office as it was.
func _test_restart_away(size: Vector2i) -> void:
	var tag := "%dx%d" % [size.x, size.y]
	var office := await _playtest_office("travel_restart_%s" % tag, size)
	var path := office.save_path
	office.open_travel()
	office.travel_to(RECORD)
	office.location_view.look_toward(PRESS)
	office.location_view.open_feature(PLAN)
	await t._frames(2)
	office.autosaver.flush()
	await t._free(office)
	office = await t._new_office(path)
	t.root.size = size
	await t._frames(3)
	var view := office.location_view
	t._check(view.is_open() and office.session.location_id() == RECORD and office.session.workspace.location_viewpoint == PRESS
		and view.feature_sheet.is_open() and view.feature_sheet.feature_id() == PLAN and office.save_notice_text().is_empty(),
		"%s: a restart reopens the place, the viewpoint and the open feature" % tag)
	var screen := Rect2(Vector2.ZERO, office.get_viewport_rect().size)
	for control: Control in [view.feature_sheet.close_button(), view.feature_sheet.write_button()]:
		t._check(control != null and t._inside(control.get_global_rect(), screen), "%s: %s is within the window" % [tag, control.name if control else "?"])
	await _press(view.feature_sheet.close_button())
	for place_id: StringName in [RECORD, HALL]:
		for viewpoint in _library.atlas.location(place_id).viewpoints:
			for item in viewpoint.features:
				var area := Rect2(item.area.position * screen.size, item.area.size * screen.size)
				t._check(not area.intersects(view.header().get_global_rect()) and not area.intersects(view.leave_button().get_global_rect()),
					"%s: %s is not covered by the place's name or \"Leave…\"" % [tag, item.id])
	for control: Control in [view.leave_button(), view.tab_to(COUNTER), view.hotspot(PLAN), view.hotspot(&"feat_demo_record_press")]:
		t._check(t._inside(control.get_global_rect(), screen) and control.size.x >= 44 and control.size.y >= 44,
			"%s: %s is within the window and large enough to press" % [tag, control.name])
	await _press(view.leave_button())
	await _press(office.travel_sheet.go_button(HOME))
	t._check(office.is_at_desk() and office.session.desk_resources().size() == 3, "%s: home, the desk as it was" % tag)
	await t._free(office)


func _test_touch_and_keys() -> void:
	var office := await _playtest_office("travel_touch", PHONE_LANDSCAPE)
	var at: Vector2 = t._to_window(t._centre(office.go_out_button))
	t._touch(at, true)
	t._touch(at, false)
	await t._frames(2)
	t._check(office.travel_sheet.is_open(), "a tap on \"Go out…\" opens the travel list")
	var go: Vector2 = t._to_window(t._centre(office.travel_sheet.go_button(RECORD)))
	t._touch(go, true)
	t._touch(go, false)
	await t._frames(2)
	t._check(office.session.location_id() == RECORD, "a tap on \"Go\" sets out")
	var spot: Vector2 = t._to_window(t._centre(office.location_view.hotspot(RULES)))
	t._touch(spot, true)
	t._touch(spot, false)
	await t._frames(2)
	t._check(office.location_view.feature_sheet.feature_id() == RULES, "a tap opens a feature")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	office.location_view.tab_to(PRESS).grab_focus()
	t._key(KEY_ENTER)
	await t._frames(2)
	t._check(office.session.workspace.location_viewpoint == PRESS, "a focused tab and Enter turns to the map press")
	office.location_view.leave_button().grab_focus()
	t._key(KEY_ENTER)
	await t._frames(2)
	t._check(office.travel_sheet.is_open(), "the focused \"Leave…\" and Enter opens the travel list")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(not office.travel_sheet.is_open() and office.session.is_away() and office.location_view.is_open(),
		"Escape closes the travel list and stays")
	await t._free(office)


## A save made at a place that the content no longer opens: the office says where the
## player is and continues there, saving the corrected place.
func _test_changed_content_in_office() -> void:
	var path: String = t.save_slot("travel_changed")
	var saved := SaveCodec.encode(_away_session())
	saved["workspace"]["location"]["viewpoint"] = "vp_demo_renamed"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(saved))
	file.close()
	var office: HistorianOffice = await t._new_office(path)
	t._check(office.save_notice_text().contains("back where you arrived") and office.session.workspace.location_viewpoint == COUNTER,
		"a renamed viewpoint: the office says so and puts the player at the arrival viewpoint")
	await _press(office.save_notice_button(0))
	t._check(office.location_view.is_open() and office.location_view.hotspot(CLERK) != null, "then continues at that place")
	office.autosaver.flush()
	var written: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	t._check(written["workspace"]["location"]["viewpoint"] == String(COUNTER), "the corrected place is saved")
	await t._free(office)


func _ids(features: Array[LocationData.Feature]) -> Array[StringName]:
	var ids: Array[StringName] = []
	for item in features:
		ids.append(item.id)
	return ids
