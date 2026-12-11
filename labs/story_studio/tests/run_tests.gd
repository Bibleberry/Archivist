extends SceneTree
## Checks for the Story Studio laboratory. From labs/story_studio:
##
##   godot --headless --path . --script res://tests/run_tests.gd
##
## Exit code 0 when every check passes. Covers: workspace files (exact round trip,
## unknown fields kept, newer versions refused, safe writes with a backup), stable IDs
## (add, reorder, rename with references), the validator (the sample is clean; the broken
## fixture's missing dependency, cycle, duplicate and malformed IDs, unsupported field,
## impossible window and ordering conflict are caught; provisional capabilities are
## "pending", never errors), the preview (earliest days, a path to a later day), export
## (the supported subset, provisional content held back and reported, refusal to write
## over unrelated folders), and, through the bridge, the ACCEPTED game: its loaders
## accept the export, its field lists equal the studio's mirror, and a scenario save
## played by its rules decodes. Finally the window itself is opened and driven.
##
## The game folder defaults to the repository root two levels up; the bridge runs the
## same Godot executable as this test. Everything written goes to the studio's own
## user://lab_tests, the game's studio_playtest/<test slug>/ and user://studio_test_*.json
## in the game's user folder, and is removed afterwards.

const SAMPLE := "res://samples/miniature_campaign.storystudio.json"
const BROKEN := "res://tests/fixtures/broken.storystudio.json"
const PRESERVE := "res://tests/fixtures/preserve.storystudio.json"
const SCRATCH := "user://lab_tests"

var _checks := 0
var _failures: PackedStringArray = []
var game_root := ""
var catalog: StudioCatalog
var scratch := ""
var _cleanup_folders: PackedStringArray = []
var _cleanup_saves: PackedStringArray = []


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, what: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(what)
		printerr("FAIL: " + what)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1600, 960)
	game_root = StudioApp.default_game_root()
	scratch = ProjectSettings.globalize_path(SCRATCH)
	StudioFiles.remove_tree(scratch)
	DirAccess.make_dir_recursive_absolute(scratch)
	catalog = StudioCatalog.load_from(game_root)
	check(catalog.problems.is_empty() and catalog.entries.size() > 50, "the game's library is read as a catalog (%s)" % "; ".join(catalog.problems))
	_test_files()
	_test_ids()
	_test_validator_sample()
	_test_validator_broken()
	_test_preview()
	_test_export_plan()
	_test_export_safety()
	_test_game_accepts_export()
	_test_game_accepts_subset_of_broken()
	_test_scenario_save()
	await _test_window()
	_cleanup()
	if _failures.is_empty():
		print("PASS: %d checks" % _checks)
		quit(0)
	else:
		printerr("FAILED: %d of %d checks" % [_failures.size(), _checks])
		quit(1)


func _load(path: String) -> StudioWorkspace:
	var problems: PackedStringArray = []
	return StudioWorkspace.load_file(ProjectSettings.globalize_path(path), problems)


func _text(path: String) -> String:
	return FileAccess.get_file_as_string(ProjectSettings.globalize_path(path) if path.begins_with("res://") else path)


# --- Files ----------------------------------------------------------------------------------

func _test_files() -> void:
	for path in [SAMPLE, BROKEN, PRESERVE]:
		var ws := _load(path)
		check(ws != null, "%s opens" % path)
		if ws:
			check(ws.to_text() == _text(path), "%s saves back byte for byte" % path)
	var kept := _load(PRESERVE)
	var record := kept.find("event_keep_text")
	check(record != null and str(record.data["arrival_notice"]).contains("Line one\r\nLine two with CRLF\n\n  indented\ttab — dash, “quotes”, café, 日本語, emoji 🙂, \\backslash\\ and \"escaped\" quotes.  "),
		"text is kept exactly: CRLF, tabs, spacing, quotes, accents, CJK and emoji")
	check(record != null and record.notes == "  leading and trailing spaces  \n", "author notes keep their spacing")
	check(record != null and record.unknown.get("future_record_field") == "kept", "an unknown record field is kept")
	var text := kept.to_text()
	check(text.contains("\"future_top_level\"") and text.contains("\"future_campaign_field\": true") and text.contains("\"timeline_marker\""),
		"unknown workspace and campaign fields and an unknown record kind are written back")
	check(text.contains("2.5") and text.contains("\"list\": [\n      1,"), "numbers keep their form (2.5 stays 2.5, 1 stays 1)")
	# A foreign key order is normalised, but no value changes.
	var foreign: Dictionary = JSON.parse_string(_text(PRESERVE))
	foreign.erase("format")
	var reordered := {"format": "archivist_story_studio"}
	reordered.merge(foreign)
	var problems: PackedStringArray = []
	var again := StudioWorkspace.from_dict(reordered, problems)
	check(again != null and JSON.parse_string(again.to_text()) == JSON.parse_string(_text(PRESERVE)), "a differently ordered file keeps every value")
	# Newer and foreign files are refused, not misread.
	var newer := (JSON.parse_string(_text(SAMPLE)) as Dictionary)
	newer["version"] = StudioSchema.FORMAT_VERSION + 1
	problems.clear()
	check(StudioWorkspace.from_dict(newer, problems) == null and "".join(problems).contains("newer"), "a workspace from a newer studio is refused with a reason")
	problems.clear()
	check(StudioWorkspace.from_dict({"schema_version": 1, "id": "case_x"}, problems) == null and not problems.is_empty(), "a game content file is not taken for a workspace")
	var bad_path := scratch.path_join("broken_json.storystudio.json")
	var file := FileAccess.open(bad_path, FileAccess.WRITE)
	file.store_string("{\"format\": \"archivist_story_studio\", ")
	file.close()
	problems.clear()
	check(StudioWorkspace.load_file(bad_path, problems) == null and not problems.is_empty(), "a damaged file reports a problem instead of opening")
	# Safe writes: the earlier version is kept as a backup; failure leaves the file alone.
	var ws := _load(SAMPLE)
	var target := scratch.path_join("copy.storystudio.json")
	check(ws.save(target).is_empty() and _text(target) == _text(SAMPLE), "save as writes the workspace")
	ws.title = "A changed title"
	check(ws.save().is_empty(), "save writes again")
	check(FileAccess.file_exists(StudioFiles.backup_path(target)) and _text(StudioFiles.backup_path(target)) == _text(SAMPLE),
		"the previous version is kept as a backup")
	check(not ws.dirty, "saving clears the unsaved mark")
	var blocked := scratch.path_join("not_a_folder.txt")
	file = FileAccess.open(blocked, FileAccess.WRITE)
	file.store_string("x")
	file.close()
	check(not ws.save(blocked.path_join("inside.storystudio.json")).is_empty(), "a write that cannot happen is reported")
	check(_text(target).contains("A changed title"), "a failed write elsewhere leaves the saved file intact")


# --- IDs ------------------------------------------------------------------------------------

func _test_ids() -> void:
	var ws := _load(SAMPLE)
	var events := ws.of_kind(StudioSchema.KIND_EVENT)
	var before: PackedStringArray = []
	for e in events:
		before.append(e.id)
	var moved := events[2]
	var text_before := StudioFiles.to_json(moved.data)
	check(ws.move(moved, -1) and ws.move(moved, -1), "an occurrence moves up twice")
	var after: PackedStringArray = []
	for e in ws.of_kind(StudioSchema.KIND_EVENT):
		after.append(e.id)
	check(after[0] == moved.id and after.size() == before.size(), "reordering changes the order")
	var sorted_before := Array(before)
	sorted_before.sort()
	var sorted_after := Array(after)
	sorted_after.sort()
	check(sorted_before == sorted_after and StudioFiles.to_json(moved.data) == text_before, "reordering keeps every ID and all content")
	check(not ws.move(ws.of_kind(StudioSchema.KIND_EVENT)[0], -1), "the first cannot move further up")
	for kind in StudioSchema.KINDS:
		var made := StudioTemplates.make(kind, ws)
		check(StudioIds.is_stable_id(made.id, StudioSchema.prefix_of(kind)) and not ws.has_id(made.id), "a new %s gets a fresh valid ID (%s)" % [kind, made.id])
		ws.add(made)
	var copy := StudioTemplates.duplicate_record(ws.find("book_studio_harbour_ledger"), ws)
	check(copy.id != "book_studio_harbour_ledger" and not ws.has_id(str(copy.data["pages"][0]["id"])), "a duplicated letter gets new record and page IDs")
	var case_record := ws.find("case_studio_late_crate")
	check(ws.rename_id(case_record, "Not Valid") != "", "a malformed ID is refused")
	check(ws.rename_id(case_record, "case_studio_second_question") != "", "an ID already in use is refused")
	check(ws.rename_id(case_record, "case_studio_the_crate").is_empty(), "a rename is accepted")
	check(ws.find("event_studio_thanks").data["availability"]["required_resolved_cases"] == ["case_studio_the_crate"]
		and ws.find("occurrence_studio_reed_call").data["condition"]["required_open_cases"] == ["case_studio_the_crate"],
		"a rename updates every reference")
	check(not ws.to_text().contains("case_studio_late_crate"), "no reference to the old ID is left")
	check(ws.rename_page_id("page_studio_ledger_entry", "page_studio_ledger_line").is_empty()
		and str(case_record.data["validation"]["solutions"][0]["required_evidence"][0]) == "page_studio_ledger_line",
		"renaming a page updates the evidence that names it")
	var reloaded := StudioWorkspace.from_dict(JSON.parse_string(ws.to_text()), PackedStringArray())
	check(reloaded.find("case_studio_the_crate") != null and reloaded.find(copy.id) == null, "the renamed workspace reopens with its IDs (the unadded copy is not in it)")


# --- Validator -------------------------------------------------------------------------------

func _test_validator_sample() -> void:
	var report := StudioValidator.run(_load(SAMPLE), catalog)
	check(report.count("error") == 0, "the sample has no errors (%s)" % _messages(report, "error"))
	check(report.count("warning") == 0, "the sample has no warnings (%s)" % _messages(report, "warning"))
	# Build 029: chapters, presented occurrences and calls are the game's now; what it
	# cannot run as authored stays pending: a conversation at a place, a delay counted
	# from a plain post.
	for id in ["event_studio_reminder", "occurrence_studio_quay_meeting"]:
		check(report.has_code("pending_capability", id), "%s is reported as pending" % id)
	for id in ["chapter_studio_first_days", "chapter_studio_later_days", "event_studio_harbour_recollection", "occurrence_studio_reed_call"]:
		check(not report.has_code("pending_capability", id), "%s is no longer pending: the game runs it" % id)
	for d in report.diagnostics:
		if d.severity == "pending":
			check(d.message.contains("game"), "a pending diagnostic says what the game cannot do: %s" % d.message)
	var included := report.campaign.included_game
	check(included.has("book_demo_valley_survey_notebook") and included.has("map_demo_valley") and included.has("book_asv_1901"),
		"linked game resources come in by reference (notebook, map, Bible)")
	check(not included.has("case_demo_kells_crossing"), "the game's own demo story is not mixed in")


func _messages(report: StudioValidator.Report, severity: String) -> String:
	var out: PackedStringArray = []
	for d in report.diagnostics:
		if d.severity == severity:
			out.append("%s %s: %s" % [d.code, d.record_id, d.message])
	return "; ".join(out)


func _test_validator_broken() -> void:
	var ws := _load(BROKEN)
	var report := StudioValidator.run(ws, catalog)
	check(report.has_code("missing_reference", "event_broken_waits_missing"), "a missing dependency is an error")
	check(report.has_code("impossible_prerequisite", "event_broken_waits_missing"), "an item waiting on something missing can never happen")
	check(report.has_code("cycle", "event_broken_loop_a") and report.has_code("cycle", "event_broken_loop_b"), "mutually dependent occurrences are a cycle")
	check(report.has_code("malformed_id", "Event Broken Name"), "a malformed ID is an error")
	check(report.has_code("duplicate_id", "event_broken_twice"), "a duplicate ID is an error")
	check(report.has_code("unsupported_field", "event_broken_unknown_field"), "a field the game does not read is an error")
	check(report.has_code("impossible_prerequisite", "event_broken_impossible"), "an empty day window is an error")
	check(report.has_code("ambiguous_order", "event_broken_red"), "two occurrences setting one flag differently at once is a warning")
	check(report.has_code("pending_capability", "event_broken_after_reading") and not report.blocking("event_broken_after_reading"),
		"an action trigger is pending, not an error")
	check(not report.blocking("event_broken_fine") and not report.blocking("event_broken_red"), "valid items are not blamed")
	# Breaking the sample: a missing dependency and a new cycle are caught there too.
	var sample := _load(SAMPLE)
	sample.find("event_studio_thanks").data["availability"]["required_resolved_cases"] = ["case_studio_nobody"]
	var a := StudioTemplates.make(StudioSchema.KIND_EVENT, sample, "test loop one")
	a.data["availability"] = {"required_flags": {"studio_test_two": true}}
	a.data["effects"] = {"set_flags": {"studio_test_one": true}}
	var b := StudioTemplates.make(StudioSchema.KIND_EVENT, sample, "test loop two")
	b.data["availability"] = {"required_flags": {"studio_test_one": true}}
	b.data["effects"] = {"set_flags": {"studio_test_two": true}}
	sample.add(a)
	sample.add(b)
	report = StudioValidator.run(sample, catalog)
	check(report.has_code("missing_reference", "event_studio_thanks"), "an edited sample with a missing inquiry is caught")
	check(report.has_code("cycle", a.id) and report.has_code("cycle", b.id), "an edited sample with a cycle is caught")
	check(report.has_code("impossible_prerequisite", "event_studio_reminder"), "what waits on the broken item is reported as never happening")


# --- Preview ---------------------------------------------------------------------------------

func _test_preview() -> void:
	var report := StudioValidator.run(_load(SAMPLE), catalog)
	var explorer := report.explorer
	check(explorer.complete, "the sample's preview explored every progression")
	var expect := {"case_studio_late_crate": [1, "day"], "event_studio_almanac_post": [2, "day"], "event_studio_ferryman_note": [2, "night"],
		"event_studio_ledger_post": [3, "day"], "chapter_studio_later_days": [3, "day"], "event_studio_harbour_recollection": [3, "night"],
		"event_studio_reminder": [4, "day"], "occurrence_studio_reed_call": [2, "day"]}
	for id: String in expect:
		check(explorer.earliest.get(id) == expect[id], "%s is first possible on day %d (%s); found %s" % [id, expect[id][0], expect[id][1], explorer.earliest.get(id)])
	check(explorer.earliest_resolved.get("case_studio_late_crate") == [2, "night"] or explorer.earliest_resolved.get("case_studio_late_crate") == [3, "day"],
		"the late crate is resolvable only once its evidence has arrived (found %s)" % [explorer.earliest_resolved.get("case_studio_late_crate")])
	check((explorer.cells["case_studio_late_crate"] as Dictionary).size() == 1, "the inquiry is offered once (expected from day 1)")
	check((explorer.cells["event_studio_thanks"] as Dictionary).size() > 1, "the conditional thank-you can happen on several days, depending on the player")
	check((explorer.cells["event_studio_almanac_post"] as Dictionary).size() == 1, "the scheduled post always comes on day 2, whatever the inquiries do")
	check(explorer.possible_at(2, "night").has("event_studio_ferryman_note"), "the night occurrence is listed for day 2, night")
	var found: Variant = explorer.find_path(func(s: StudioExplorer.State) -> bool:
		return s.day == 4 and s.phase == "day" and s.received.has("case_studio_second_question") and not s.resolved.has("case_studio_second_question"))
	check(found != null, "a way to day 4 with the second inquiry open is found without playing every day by hand")
	if found != null:
		var moves: Array = found["moves"]
		var replayed := explorer.replay(moves)
		check(replayed != null and replayed.day == 4 and replayed.resolved.has("case_studio_late_crate"), "the path replays to the same moment")
		var provisional := moves.filter(func(m: StudioExplorer.Move) -> bool: return not m.accepted)
		check(provisional.is_empty(), "that path uses only steps the game can perform")


# --- Export ----------------------------------------------------------------------------------

func _test_export_plan() -> void:
	var ws := _load(SAMPLE)
	var plan := StudioExporter.make_plan(ws, catalog, "res://studio_playtest/test_plan")
	var exported := plan.exported_ids()
	for id in ["event_studio_almanac_post", "event_studio_ferryman_note", "event_studio_ledger_post", "event_studio_thanks",
			"case_studio_late_crate", "case_studio_second_question", "char_studio_ada_fenwick", "char_studio_tobias_reed",
			"book_studio_almanac_slip", "book_studio_ferryman_note", "book_studio_harbour_ledger", "book_studio_thank_you_card",
			"interlude_studio_harbour_recollection", "chapter_studio_first_days", "chapter_studio_later_days",
			"event_studio_harbour_recollection", "occurrence_studio_reed_call"]:
		check(exported.has(id), "%s is exported" % id)
	for id in ["event_studio_reminder", "occurrence_studio_quay_meeting"]:
		var d := plan.decision(id)
		check(d != null and d.status == "pending" and not d.reasons.is_empty(), "%s is held back as pending, with its reason" % id)
	var story: Dictionary = plan.files.get("story/story_miniature.json", {})
	var occurrence_of := {}
	for o: Dictionary in story.get("occurrences", []):
		occurrence_of[o["id"]] = o
	check((story.get("chapters", []) as Array).map(func(c: Dictionary) -> String: return c["id"]) == ["chapter_studio_first_days", "chapter_studio_later_days"],
		"the chapters are exported as the game's story chapters, in order")
	var recollection: Dictionary = occurrence_of.get("occurrence_studio_harbour_recollection", {})
	check(recollection.get("presentation", {}).get("kind") == "interlude" and recollection["presentation"].get("interlude") == "interlude_studio_harbour_recollection"
		and recollection.get("chapter") == "chapter_studio_later_days" and recollection.get("condition") == {"min_day": 3, "phase": "night"},
		"an event presented as an interlude becomes a story occurrence that plays it, in its chapter, with its condition")
	var call: Dictionary = occurrence_of.get("occurrence_studio_reed_call", {})
	check(call.get("presentation", {}).get("kind") == "telephone" and call["presentation"].get("call") == "call_studio_reed_call"
		and plan.files.has("calls/call_studio_reed_call.json")
		and (plan.files["calls/call_studio_reed_call.json"]["beats"] as Array).size() == 2
		and call.get("condition", {}).get("required_open_cases") == ["case_studio_late_crate"],
		"a telephone conversation becomes a call, rung by a telephone occurrence while its inquiry is open")
	check(not occurrence_of.has("occurrence_studio_quay_meeting") and not plan.files.has("encounters/encounter_studio_quay_meeting.json"),
		"the conversation at a place is not exported")
	var all_text := ""
	for path: String in plan.files:
		all_text += StudioFiles.to_json(plan.files[path])
	for key in StudioSchema.PROVISIONAL_CONDITION_KEYS:
		check(not all_text.contains("\"%s\"" % key), "no provisional field (%s) reaches the exported files" % key)
	var event_text := ""
	for path: String in plan.files:
		if path.begins_with("events/"):
			event_text += StudioFiles.to_json(plan.files[path])
	for key in ["\"presentation\":", "\"chapter\":", "\"interlude\":"]:
		check(not event_text.contains(key), "studio-only field %s is not written into a game event" % key)
	check(not all_text.contains("\"kind\": \"event\""), "no studio record kind reaches the game's files")
	var library: Dictionary = plan.files["library.json"]
	check(library["id"] == "library_studio_miniature" and library["books"][0]["path"] == "res://content/books/book_demo_valley_survey_notebook.json",
		"the manifest links the game's own files instead of copying them")
	check(StudioFiles.to_json(plan.files["events/event_studio_almanac_post.json"]).begins_with("{\n  \"schema_version\": 1,\n  \"id\": \"event_studio_almanac_post\""),
		"exported records begin with schema_version and id, in the game's style")
	var original: String = ws.find("case_studio_late_crate").data["opening_dialogue"]
	check(plan.files["cases/case_studio_late_crate.json"]["opening_dialogue"] == original, "exported text is the authored text, unchanged")
	check(not plan.assets.is_empty() and plan.assets.all(func(a: Dictionary) -> bool: return a.get("exists", false)),
		"the asset checklist lists the pictures used, all present in the game")


func _test_export_safety() -> void:
	var plan := StudioExporter.make_plan(_load(SAMPLE), catalog, "res://studio_playtest/test_safety")
	check(not StudioExporter.check_folder(game_root.path_join("content"), game_root).is_empty(), "export into the game's content folder is refused")
	check(not StudioExporter.check_folder(game_root, game_root).is_empty(), "export into the game's root is refused")
	check(not StudioExporter.check_folder(game_root.path_join("studio_playtest"), game_root).is_empty(), "export must name a folder under studio_playtest/")
	var foreign := scratch.path_join("foreign")
	DirAccess.make_dir_recursive_absolute(foreign)
	var file := FileAccess.open(foreign.path_join("keep_me.txt"), FileAccess.WRITE)
	file.store_string("not the studio's")
	file.close()
	var refused := StudioExporter.write(plan, foreign, game_root)
	check(not refused.ok and _text(foreign.path_join("keep_me.txt")) == "not the studio's", "a non-empty unrelated folder is refused and left alone")
	var staging := scratch.path_join("staging")
	var first := StudioExporter.write(plan, staging, game_root)
	check(first.ok and FileAccess.file_exists(staging.path_join("EXPORT_REPORT.md")) and FileAccess.file_exists(staging.path_join("export_report.json")),
		"export writes the files, a checklist and a report (%s)" % "; ".join(first.problems))
	file = FileAccess.open(staging.path_join("authors_own_note.txt"), FileAccess.WRITE)
	file.store_string("mine")
	file.close()
	var stale := staging.path_join("events/event_studio_almanac_post.json")
	var second := StudioExporter.write(StudioExporter.make_plan(_without(_load(SAMPLE), "event_studio_almanac_post"), catalog, "res://studio_playtest/test_safety"), staging, game_root)
	check(second.ok and not FileAccess.file_exists(stale), "exporting again removes files the previous export wrote and no longer needs")
	check(_text(staging.path_join("authors_own_note.txt")) == "mine", "exporting again never removes a file it did not write")
	check(StudioFiles.list_files(staging).has(".gdignore"), "the export folder carries a .gdignore, so the game's editor never imports it")
	var installed := game_root.path_join("studio_playtest/test_install")
	_cleanup_folders.append(installed)
	check(StudioExporter.install(staging, game_root, "res://studio_playtest/test_install").is_empty()
		and FileAccess.file_exists(installed.path_join(".gdignore")) and FileAccess.file_exists(installed.path_join("library.json")),
		"installing a staged export copies it, .gdignore included, into the game's playtest folder")
	check(not StudioExporter.install(staging, game_root, "res://content/test_install").is_empty(), "installing anywhere but studio_playtest/ is refused")
	var summary := _text(staging.path_join("EXPORT_REPORT.md"))
	check(summary.contains("Pending") and summary.contains("occurrence_studio_quay_meeting") and summary.contains("atlas")
		and summary.contains("event_studio_reminder"),
		"the checklist reports what could not be exported, and why the game cannot run it")


func _without(ws: StudioWorkspace, id: String) -> StudioWorkspace:
	ws.remove(ws.find(id))
	return ws


func _export_to_game(ws: StudioWorkspace, slug: String) -> Dictionary:
	var mount := "res://studio_playtest/%s" % slug
	var folder := game_root.path_join("studio_playtest").path_join(slug)
	_cleanup_folders.append(folder)
	var plan := StudioExporter.make_plan(ws, catalog, mount)
	var written := StudioExporter.write(plan, folder, game_root)
	check(written.ok, "the export for %s is written into the game's playtest folder (%s)" % [slug, "; ".join(written.problems)])
	var bridge := StudioBridge.new(game_root)
	var report := bridge.check_export(plan.library_res_path, plan.interlude_res_folder if plan.files.has(
		"interludes/interlude_studio_harbour_recollection.json") else "")
	report["plan"] = plan
	return report


func _test_game_accepts_export() -> void:
	var report := _export_to_game(_load(SAMPLE), "test_sample")
	check(report.get("ok", false), "the accepted game's loaders accept the exported sample: %s" % [report.get("library_errors", report.get("errors", []))])
	check((report.get("library_errors", ["?"]) as Array).is_empty(), "LibraryLoader (with ProgressionCheck) reports no errors")
	check((report.get("interlude_errors", ["?"]) as Array).is_empty() and (report.get("interludes", []) as Array).has("interlude_studio_harbour_recollection"),
		"InterludeLoader accepts the exported interlude")
	var counts: Dictionary = report.get("counts", {})
	check(counts.get("cases") == 2 and counts.get("events") == 4 and counts.get("characters") == 2 and counts.get("books") == 6,
		"the game loads 2 inquiries, 4 events, 2 characters and 6 books (found %s)" % [counts])
	check(counts.get("chapters") == 2 and counts.get("occurrences") == 2 and counts.get("calls") == 1 and counts.get("interludes") == 1,
		"the game loads the story (2 chapters, 2 presented occurrences), the call and the interlude from the manifest (found %s)" % [counts])
	check((report.get("start", {}) as Dictionary).get("expected") == ["case_studio_late_crate"], "on day 1 the game expects the first visitor")
	var accepted: Dictionary = report.get("accepted", {})
	var mirror := {
		"predicate": StudioSchema.ACCEPTED_PREDICATE_KEYS, "effect": StudioSchema.ACCEPTED_EFFECT_KEYS,
		"event": StudioSchema.ACCEPTED_EVENT_KEYS, "case": StudioSchema.ACCEPTED_CASE_KEYS,
		"solution": StudioSchema.ACCEPTED_SOLUTION_KEYS, "success": StudioSchema.ACCEPTED_SUCCESS_KEYS,
		"validation_types": StudioSchema.ACCEPTED_VALIDATION_TYPES, "contact": StudioSchema.ACCEPTED_CONTACT_KEYS,
		"appearance": StudioSchema.ACCEPTED_APPEARANCE_KEYS, "interlude": StudioSchema.ACCEPTED_INTERLUDE_KEYS,
		"beat": StudioSchema.ACCEPTED_BEAT_KEYS,
	}
	for key: String in mirror:
		var game: Array = accepted.get(key, [])
		var ours := Array(mirror[key])
		game.sort()
		ours.sort()
		check(game == ours, "the studio's %s fields equal the accepted game's (game %s, studio %s)" % [key, game, ours])
	check(StudioFiles.normalize_numbers(accepted.get("interlude_limits")) == [StudioSchema.INTERLUDE_MAX_BEATS, StudioSchema.INTERLUDE_MAX_TEXT, StudioSchema.INTERLUDE_MAX_LABEL],
		"the studio's interlude limits equal the game's")


func _test_game_accepts_subset_of_broken() -> void:
	var report := _export_to_game(_load(BROKEN), "test_broken")
	var plan: StudioExporter.Plan = report["plan"]
	check(plan.exported_ids().has("event_broken_fine") and plan.exported_ids().has("event_broken_red"), "valid items of a broken workspace still export")
	for id in ["event_broken_waits_missing", "event_broken_loop_a", "event_broken_impossible", "event_broken_unknown_field", "event_broken_twice"]:
		check(not plan.exported_ids().has(id), "%s is held back" % id)
	check(report.get("ok", false), "the game accepts the supported subset of a broken workspace: %s" % [report.get("library_errors", report.get("errors", []))])


func _test_scenario_save() -> void:
	var ws := _load(SAMPLE)
	ws.slug = "test_sample"
	var explorer := StudioValidator.run(ws, catalog).explorer
	var found: Variant = explorer.find_path(func(s: StudioExplorer.State) -> bool:
		return s.day == 4 and s.phase == "day" and s.received.has("case_studio_second_question") and not s.resolved.has("case_studio_second_question"))
	if found == null:
		check(false, "no path for the scenario save")
		return
	var moves: Array = []
	for step: StudioExplorer.Move in found["moves"]:
		moves.append(step.to_dict())
	var bridge := StudioBridge.new(game_root)
	_cleanup_saves.append("test_day4")
	var library := "res://studio_playtest/test_sample/library.json"
	var report := bridge.play_scenario(library, moves, "test_day4")
	check(report.get("ok", false), "the game plays the path by its own rules and writes the scenario save: %s" % [report.get("errors", [])])
	var final: Dictionary = report.get("state", {})
	var predicted: StudioExplorer.State = found["state"]
	check(final.get("day") == 4 and final.get("phase") == "day", "the game reached day 4 in daytime")
	check(final.get("open") == ["case_studio_second_question"] and final.get("resolved") == ["case_studio_late_crate"],
		"the game's open and resolved inquiries match the preview")
	var exported_happened: Array = []
	for id: String in predicted.happened:
		# Story occurrences are presented by the office (not applied at a checkpoint), so
		# the rules-only path compares the game events.
		if id.begins_with("event_") and ws.find(id) and StudioExporter.make_plan(ws, catalog).decision(id).status == "exported" \
				and not StudioSchema.STORY_PRESENTATIONS.has(ws.find(id).effective_presentation()):
			exported_happened.append(id)
	exported_happened.sort()
	var applied: Array = final.get("events_applied", [])
	applied.sort()
	check(applied == exported_happened, "the game applied exactly the occurrences the preview predicts for the exported subset (game %s, preview %s)" % [applied, exported_happened])
	check(final.get("chapter") == "chapter_studio_later_days", "the game's story is in the second chapter on day 4, as authored (found %s)" % final.get("chapter"))
	var save_file: String = report.get("save_file", "")
	check(save_file.get_file() == "studio_test_day4.json" and FileAccess.file_exists(save_file), "the save is the studio's own file in the game's user folder")
	var ringing: Variant = explorer.find_path(func(s: StudioExplorer.State) -> bool:
		return s.day == 2 and s.phase == "day" and s.received.has("case_studio_late_crate") and not s.resolved.has("case_studio_late_crate"))
	if ringing != null:
		var ring_moves: Array = []
		for step: StudioExplorer.Move in ringing["moves"]:
			ring_moves.append(step.to_dict())
		_cleanup_saves.append("test_day2")
		var at_two := bridge.play_scenario(library, ring_moves, "test_day2")
		check(at_two.get("ok", false) and (at_two.get("state", {}) as Dictionary).get("next_occurrence") == "occurrence_studio_reed_call",
			"on day 2, with the inquiry open, the game would ring the exported call (next: %s)" % (at_two.get("state", {}) as Dictionary).get("next_occurrence"))
	else:
		check(false, "no path to day 2 with the inquiry open")
	var bad := bridge.run("play_scenario", ["--library=" + library, "--plan=/nonexistent", "--save=user://save_slot_1.json"])
	check(not bad.get("ok", true) and str(bad.get("errors", [])).contains("studio_"), "the bridge refuses to write the player's save slot")
	var provisional := bridge.play_scenario(library, [{"do": "action", "target": "visit:loc_demo_lake_harbour"}], "test_refused")
	_cleanup_saves.append("test_refused")
	check(not provisional.get("ok", true) and str(provisional.get("steps", [])).contains("provisional"), "a provisional step is refused with a clear reason")


# --- The window ------------------------------------------------------------------------------

func _test_window() -> void:
	StudioApp.settings_file = SCRATCH.path_join("settings.cfg")
	StudioApp.recovery_file = SCRATCH.path_join("recovery.storystudio.json")
	var app: StudioApp = (load("res://studio.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	await process_frame
	check(app.workspace != null and app.workspace.records.is_empty(), "the studio opens on an empty workspace")
	app.open_sample()
	await process_frame
	check(app.workspace.records.size() == 19 and app.workspace.path.is_empty() and not app.workspace.dirty, "the sample opens as an unsaved copy")
	check(app.report != null and app.report.count("error") == 0, "the window validates the sample")
	for record in app.workspace.records.duplicate():
		app.select(record.id)
		await process_frame
		check(app.inspector.record == record, "the editor opens %s" % record.id)
	app.select("page_demo_survey_lake")
	check(app.inspector.record == null, "a game page opens read-only, as a link")
	var before := app.workspace.find("event_studio_ledger_post").id
	app.select("event_studio_ledger_post")
	app.outline_action("up")
	check(app.workspace.of_kind(StudioSchema.KIND_EVENT)[1].id == before and app.workspace.dirty, "moving an occurrence up in the outline keeps its ID")
	for kind in StudioSchema.KINDS:
		var count := app.workspace.of_kind(kind).size()
		app.add_record(kind)
		await process_frame
		check(app.workspace.of_kind(kind).size() == count + 1 and app.inspector.record.kind == kind, "+ New %s opens its editor" % kind)
	# Author a new inquiry with two alternative evidence paths and a linked game page.
	app.add_record(StudioSchema.KIND_CASE)
	var inquiry := app.inspector.record
	inquiry.data["title"] = "A test inquiry"
	inquiry.data["visitor_id"] = "char_studio_tobias_reed"
	inquiry.data["validation"]["solutions"] = [
		{"required_evidence": ["page_studio_ledger_entry"], "location": {"map_id": "map_demo_valley", "pin_id": "loc_demo_lake_harbour"}, "establish_connections": []},
		{"required_evidence": ["page_demo_survey_lake"], "location": {"map_id": "map_demo_valley", "pin_id": "loc_demo_lake_harbour"}, "establish_connections": []},
	]
	app.record_edited()
	app.select(inquiry.id)
	await process_frame
	check(app.candidates("evidence").any(func(c: Array) -> bool: return c[0] == "page_demo_survey_lake")
		and app.candidates("evidence").any(func(c: Array) -> bool: return c[0] == "page_studio_ledger_entry"),
		"the evidence picker offers authored letter pages and existing game pages")
	check(app.candidates("pin:map_demo_valley").size() == 4, "the place picker offers the map's pins")
	app._validate_now()
	check(not app.report.has_code("missing_reference", inquiry.id), "the new inquiry's references resolve")
	app.preview.restart_preview()
	var steps := app.preview._moves.get_children()
	check(steps.size() >= 2, "the preview offers the player's first steps")
	var path := scratch.path_join("window.storystudio.json")
	app._save_to(path)
	check(FileAccess.file_exists(path) and not app.workspace.dirty, "the window saves the workspace")
	var reopened := StudioWorkspace.load_file(path, PackedStringArray())
	check(reopened != null and reopened.find(inquiry.id) != null and reopened.to_text() == _text(path), "the saved workspace reopens identically")
	app.queue_free()
	await process_frame


func _cleanup() -> void:
	for folder in _cleanup_folders:
		if StudioFiles.is_inside(folder, game_root.path_join("studio_playtest")):
			StudioFiles.remove_tree(folder)
	var playtest := game_root.path_join("studio_playtest")
	if DirAccess.dir_exists_absolute(playtest) and StudioFiles.list_files(playtest).is_empty():
		DirAccess.remove_absolute(playtest)
	var bridge := StudioBridge.new(game_root)
	for save_name in _cleanup_saves:
		bridge.remove_scenario_save(save_name)
	StudioFiles.remove_tree(scratch)
