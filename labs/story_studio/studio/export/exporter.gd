class_name StudioExporter
extends RefCounted
## Writes the part of a workspace the game can load today as accepted-schema JSON, to a
## staging folder the author chooses, with a library manifest, a checklist of assets and
## game references, and a report of what could not be exported and why.
##
## What is exported: occurrences (as game events), inquiries (cases), characters, letters
## (books of type "letter") and interludes, each only when it has no errors, uses only the
## accepted vocabulary, and still makes sense in the game without the items that are not
## exported. Game resources the workspace links to are listed in the manifest by their
## existing res:// paths, never copied. What is not exported (chapters, calls and
## encounters, provisional conditions and presentations) is listed as pending with its
## reason; nothing is translated into something it is not (no fixed dates for
## conditions, no notice standing in for a call).
##
## Safety: the staging folder must be empty or a previous Story Studio export (it holds
## our export_report.json); only files that report lists are replaced. Inside the game
## project, only `studio_playtest/` may be used, and that folder is ignored by Git and by
## the game's editor import (a `.gdignore` is written).

const REPORT_FORMAT := "archivist_story_studio_export"
const REPORT_FILE := "export_report.json"
const SUMMARY_FILE := "EXPORT_REPORT.md"
const PLAYTEST_FOLDER := "studio_playtest"
const KIND_FOLDER := {
	StudioSchema.KIND_EVENT: "events", StudioSchema.KIND_CASE: "cases", StudioSchema.KIND_CHARACTER: "characters",
	StudioSchema.KIND_LETTER: "books", StudioSchema.KIND_INTERLUDE: "interludes",
}


class Decision:
	extends RefCounted
	var id := ""
	var kind := ""
	var label := ""
	## exported, pending, blocked
	var status := "exported"
	var reasons: PackedStringArray = []


class Plan:
	extends RefCounted
	var workspace: StudioWorkspace
	var catalog: StudioCatalog
	var report: StudioValidator.Report
	var decisions: Array[Decision] = []
	## res:// folder the manifest's paths point into ("res://studio_playtest/<slug>").
	var mount := ""
	## relative path -> JSON-ready Dictionary
	var files: Dictionary = {}
	var library_res_path := ""
	var interlude_res_folder := ""
	## [{path, exists, used_by}]
	var assets: Array[Dictionary] = []
	## [{id, kind, label, path}]
	var game_references: Array[Dictionary] = []

	func decision(id: String) -> Decision:
		for d in decisions:
			if d.id == id:
				return d
		return null

	func exported_ids() -> PackedStringArray:
		var ids: PackedStringArray = []
		for d in decisions:
			if d.status == "exported":
				ids.append(d.id)
		return ids

	func count(status: String) -> int:
		var n := 0
		for d in decisions:
			if d.status == status:
				n += 1
		return n


class Result:
	extends RefCounted
	var ok := false
	var problems: PackedStringArray = []
	var written: PackedStringArray = []
	var folder := ""


## The res:// mount the game will use for an export of this workspace.
static func default_mount(workspace: StudioWorkspace) -> String:
	return "res://%s/%s" % [PLAYTEST_FOLDER, StudioIds.slug(workspace.slug, "campaign")]


static func make_plan(workspace: StudioWorkspace, catalog: StudioCatalog, mount := "") -> Plan:
	var plan := Plan.new()
	plan.workspace = workspace
	plan.catalog = catalog
	plan.report = StudioValidator.run(workspace, catalog)
	plan.mount = mount if not mount.is_empty() else default_mount(workspace)
	plan.library_res_path = plan.mount.path_join("library.json")
	plan.interlude_res_folder = plan.mount.path_join("interludes")
	_decide(plan)
	_settle_dependencies(plan)
	_build_files(plan)
	return plan


# --- Decisions ------------------------------------------------------------------------

static func _decide(plan: Plan) -> void:
	for record in plan.workspace.records:
		var d := Decision.new()
		d.id = record.id
		d.kind = String(record.kind)
		d.label = record.display_name()
		if not StudioSchema.is_exportable_kind(record.kind):
			d.status = "pending"
			d.reasons.append(_pending_kind_reason(record.kind))
		else:
			var provisional := StudioSchema.provisional_keys_in(record.condition())
			if not provisional.is_empty():
				d.status = "pending"
				for key in provisional:
					d.reasons.append("uses the provisional condition “%s” (%s)" % [key, StudioSchema.PROVISIONAL_CONDITION_OWNER[key]])
			if record.kind == StudioSchema.KIND_EVENT:
				var shown := record.effective_presentation()
				if not StudioSchema.ACCEPTED_PRESENTATIONS.has(shown) and StudioSchema.PRESENTATION_OWNER.has(shown):
					d.status = "pending"
					d.reasons.append("is presented as “%s” (%s)" % [shown, StudioSchema.PRESENTATION_OWNER[shown]])
				elif not record.interlude.is_empty():
					d.status = "pending"
					d.reasons.append("requests an interlude (%s)" % StudioSchema.PRESENTATION_OWNER["interlude"])
			if d.status == "exported" and plan.report.blocking(record.id):
				d.status = "blocked"
				for diagnostic in plan.report.for_record(record.id):
					if diagnostic.severity == "error":
						d.reasons.append(diagnostic.message)
		plan.decisions.append(d)


static func _pending_kind_reason(kind: StringName) -> String:
	match kind:
		StudioSchema.KIND_CHAPTER:
			return "chapters are a pending capability: %s" % StudioSchema.PENDING_KIND_OWNER[kind]
		StudioSchema.KIND_CONVERSATION:
			return "calls and encounters are a pending capability: %s" % StudioSchema.PENDING_KIND_OWNER[kind]
	return "not a kind the game loads"


## An exported item that needs something not exported would be refused by the game's
## loaders (a missing reference) or could never happen there. Such items are held back
## too, with the reason, until what remains stands on its own.
static func _settle_dependencies(plan: Plan) -> void:
	var changed := true
	while changed:
		changed = false
		var excluded: Dictionary[String, String] = {}
		for d in plan.decisions:
			if d.status != "exported":
				excluded[d.id] = d.status
				var record := plan.workspace.find(d.id)
				if record and record.kind == StudioSchema.KIND_LETTER:
					for page: Variant in record.data.get("pages", []):
						if page is Dictionary and page.get("id") is String:
							excluded[page["id"]] = d.status
		for d in plan.decisions:
			if d.status != "exported":
				continue
			var record := plan.workspace.find(d.id)
			var needs := _references(record.data, excluded)
			if not needs.is_empty():
				d.status = "blocked"
				for need in needs:
					d.reasons.append("needs “%s”, which is not exported (%s)" % [plan.report.campaign.node(need).label if plan.report.campaign.node(need) else need, excluded[need]])
				changed = true
		if changed:
			continue
		# Standing on its own: what could never happen in the exported library alone.
		var alone := _restricted(plan)
		var graph := StudioGraph.build(StudioCampaign.build(alone, plan.catalog))
		var point := graph.fixed_point()
		for d in plan.decisions:
			if d.status != "exported":
				continue
			var record := plan.workspace.find(d.id)
			var reason := ""
			match record.kind:
				StudioSchema.KIND_EVENT:
					if not point["happen"].has(d.id):
						reason = "in the game alone it could never happen (it waits for something only a pending item provides)"
				StudioSchema.KIND_CASE:
					if not point["happen"].has(d.id):
						reason = "in the game alone it could never be offered (it waits for something only a pending item provides)"
					elif not point["resolved"].has(d.id):
						reason = "in the game alone none of its solutions could be answered (its evidence arrives only through a pending item)"
				StudioSchema.KIND_LETTER:
					if record.data.get("unlocked_by_default") != true and graph.unlockers.get(d.id, PackedStringArray()).is_empty():
						reason = "in the game alone nothing would deliver it (only a pending item does)"
			if not reason.is_empty() and not plan.report.campaign.included_game.has(d.id):
				d.status = "blocked"
				d.reasons.append(reason)
				changed = true


## Workspace IDs (in `excluded`) named anywhere in `value`.
static func _references(value: Variant, excluded: Dictionary[String, String]) -> PackedStringArray:
	var found: PackedStringArray = []
	_collect_references(value, excluded, found)
	return found


static func _collect_references(value: Variant, excluded: Dictionary[String, String], found: PackedStringArray) -> void:
	if value is String:
		if excluded.has(value) and not found.has(value):
			found.append(value)
	elif value is Array:
		for item: Variant in value:
			_collect_references(item, excluded, found)
	elif value is Dictionary:
		for key: Variant in value:
			_collect_references(value[key], excluded, found)


## A workspace holding only the records currently planned for export.
static func _restricted(plan: Plan) -> StudioWorkspace:
	var alone := StudioWorkspace.new()
	alone.include_bible = plan.workspace.include_bible
	alone.horizon_days = plan.workspace.horizon_days
	for d in plan.decisions:
		if d.status == "exported":
			var record := plan.workspace.find(d.id)
			var copy := StudioRecord.new(record.kind, record.id)
			copy.data = record.data
			alone.records.append(copy)
	return alone


# --- Files ----------------------------------------------------------------------------

static func _build_files(plan: Plan) -> void:
	var campaign := plan.report.campaign
	var lists := {"books": [], "maps": [], "artifacts": [], "characters": [], "cases": [], "events": []}
	var list_of := {"book": "books", "map": "maps", "artifact": "artifacts", "character": "characters", "case": "cases", "event": "events"}
	var desk := false
	for id in campaign.included_game:
		var item := plan.catalog.entry(id)
		lists[list_of[item.kind]].append({"id": id, "path": item.path})
		plan.game_references.append({"id": id, "kind": item.kind, "label": item.label, "path": item.path})
		if item.raw.get("storage") == "desk_drawer":
			desk = true
	var kind_list := {
		StudioSchema.KIND_LETTER: "books", StudioSchema.KIND_CHARACTER: "characters",
		StudioSchema.KIND_CASE: "cases", StudioSchema.KIND_EVENT: "events",
	}
	for record in plan.workspace.records:
		var d := plan.decision(record.id)
		if d.status != "exported":
			continue
		var relative := "%s/%s.json" % [KIND_FOLDER[record.kind], record.id]
		plan.files[relative] = _content(record)
		if kind_list.has(record.kind):
			lists[kind_list[record.kind]].append({"id": record.id, "path": plan.mount.path_join(relative)})
	var manifest := {"schema_version": 1, "id": _library_id(plan.workspace), "content_version": plan.workspace.content_version}
	for key: String in ["books", "maps", "artifacts", "characters", "cases"]:
		manifest[key] = lists[key]
	if desk and not plan.catalog.desk_path.is_empty():
		manifest["desk"] = {"id": plan.catalog.desk_id, "path": plan.catalog.desk_path}
	manifest["events"] = lists["events"]
	plan.files["library.json"] = manifest
	_collect_assets(plan)


static func _library_id(workspace: StudioWorkspace) -> String:
	return workspace.library_id if StudioIds.is_stable_id(workspace.library_id, "library") \
		else "library_studio_%s" % StudioIds.slug(workspace.slug, "campaign")


## The record as the game's loader reads it: schema_version and id first, then the
## accepted fields in the order the schema lists them, values exactly as authored.
static func _content(record: StudioRecord) -> Dictionary:
	var out := {"schema_version": 1, "id": record.id}
	var order: PackedStringArray
	match record.kind:
		StudioSchema.KIND_EVENT:
			order = StudioSchema.ACCEPTED_EVENT_KEYS
		StudioSchema.KIND_CASE:
			order = StudioSchema.ACCEPTED_CASE_KEYS
		StudioSchema.KIND_CHARACTER:
			order = StudioSchema.ACCEPTED_CHARACTER_KEYS
		StudioSchema.KIND_LETTER:
			order = StudioSchema.ACCEPTED_BOOK_KEYS
		StudioSchema.KIND_INTERLUDE:
			order = StudioSchema.ACCEPTED_INTERLUDE_KEYS
	var data := record.data.duplicate(true)
	if record.kind == StudioSchema.KIND_LETTER:
		if not data.has("type"):
			data["type"] = "letter"
		if not data.has("storage"):
			data["storage"] = "correspondence"
	if record.kind == StudioSchema.KIND_CASE and not data.has("delivery_method"):
		data["delivery_method"] = "visitor"
	for key in order:
		if data.has(key):
			out[key] = data[key]
	return StudioFiles.normalize_numbers(out)


static func _collect_assets(plan: Plan) -> void:
	var used: Dictionary = {}
	for relative: String in plan.files:
		_find_assets(plan.files[relative], relative, used)
	for record in plan.workspace.records:
		if plan.decision(record.id).status != "exported":
			_find_assets(record.data, "(not exported) " + record.id, used)
	var paths := used.keys()
	paths.sort()
	for path: String in paths:
		plan.assets.append({"path": path, "exists": plan.catalog.asset_exists(path), "used_by": used[path]})


static func _find_assets(value: Variant, where: String, used: Dictionary) -> void:
	if value is String:
		if (value as String).begins_with("res://assets/"):
			if not used.has(value):
				used[value] = []
			if not (used[value] as Array).has(where):
				used[value].append(where)
	elif value is Array:
		for item: Variant in value:
			_find_assets(item, where, used)
	elif value is Dictionary:
		for key: Variant in value:
			_find_assets(value[key], where, used)


# --- Writing ----------------------------------------------------------------------------

## Whether `folder` may receive an export: "" or the reason it may not.
static func check_folder(folder: String, game_root: String) -> String:
	var target := StudioFiles.clean(folder)
	if target.is_empty() or target == "/":
		return "Choose a folder for the export."
	if not game_root.is_empty() and StudioFiles.is_inside(target, game_root):
		var playtest := StudioFiles.clean(game_root.path_join(PLAYTEST_FOLDER))
		if not StudioFiles.is_inside(target, playtest) or target == playtest:
			return "Inside the game project, exports go only in a folder under studio_playtest/ (so nothing in content/, engine/ or the rest of the game can be overwritten)."
	if DirAccess.dir_exists_absolute(target):
		var existing := StudioFiles.list_files(target)
		if not existing.is_empty() and not FileAccess.file_exists(target.path_join(REPORT_FILE)):
			return "That folder is not empty and is not a previous Story Studio export, so nothing was written. Choose an empty folder."
		if FileAccess.file_exists(target.path_join(REPORT_FILE)):
			var problems: PackedStringArray = []
			var previous: Variant = StudioFiles.parse_object(FileAccess.get_file_as_string(target.path_join(REPORT_FILE)), REPORT_FILE, problems)
			if previous == null or previous.get("format") != REPORT_FORMAT:
				return "That folder holds an export_report.json the studio did not write; nothing was written."
	return ""


static func write(plan: Plan, folder: String, game_root := "") -> Result:
	var result := Result.new()
	var target := StudioFiles.clean(folder)
	result.folder = target
	var refusal := check_folder(target, game_root)
	if not refusal.is_empty():
		result.problems.append(refusal)
		return result
	# Remove what the previous export wrote (and only that).
	var report_path := target.path_join(REPORT_FILE)
	if FileAccess.file_exists(report_path):
		var problems: PackedStringArray = []
		var previous: Variant = StudioFiles.parse_object(FileAccess.get_file_as_string(report_path), REPORT_FILE, problems)
		for relative: Variant in (previous.get("files", []) if previous is Dictionary else []):
			if relative is String and not (relative as String).contains("..") and FileAccess.file_exists(target.path_join(relative)):
				DirAccess.remove_absolute(target.path_join(relative))
	DirAccess.make_dir_recursive_absolute(target)
	var written: PackedStringArray = []
	var relatives := plan.files.keys()
	relatives.sort()
	for relative: String in relatives:
		var outcome := StudioFiles.write_text(target.path_join(relative), StudioFiles.to_json(plan.files[relative]), false)
		if not outcome.ok:
			result.problems.append(outcome.problem)
			return result
		written.append(relative)
	var gdignore := target.path_join(".gdignore")
	if not FileAccess.file_exists(gdignore):
		var file := FileAccess.open(gdignore, FileAccess.WRITE)
		if file:
			file.close()
	written.append(".gdignore")
	var summary := StudioFiles.write_text(target.path_join(SUMMARY_FILE), summary_text(plan), false)
	if not summary.ok:
		result.problems.append(summary.problem)
		return result
	written.append(SUMMARY_FILE)
	var listed := written.duplicate()
	listed.append(REPORT_FILE)
	var report_written := StudioFiles.write_text(report_path, StudioFiles.to_json(report_dict(plan, listed)), false)
	if not report_written.ok:
		result.problems.append(report_written.problem)
		return result
	written.append(REPORT_FILE)
	result.written = written
	result.ok = true
	return result


## Copies an export into the game project's studio_playtest/ folder, so the game can
## load it by res:// path. Returns "" or the problem.
static func install(staging: String, game_root: String, mount: String) -> String:
	var target := StudioFiles.clean(game_root.path_join(mount.trim_prefix("res://")))
	if StudioFiles.clean(staging) == target:
		return ""
	var refusal := check_folder(target, game_root)
	if not refusal.is_empty():
		return refusal
	if not FileAccess.file_exists(StudioFiles.clean(staging).path_join(REPORT_FILE)):
		return "%s is not a Story Studio export." % staging
	if DirAccess.dir_exists_absolute(target):
		var problems: PackedStringArray = []
		var previous: Variant = {}
		if FileAccess.file_exists(target.path_join(REPORT_FILE)):
			previous = StudioFiles.parse_object(FileAccess.get_file_as_string(target.path_join(REPORT_FILE)), REPORT_FILE, problems)
		for relative: Variant in (previous.get("files", []) if previous is Dictionary else []):
			if relative is String and not (relative as String).contains(".."):
				DirAccess.remove_absolute(target.path_join(relative))
	return StudioFiles.copy_tree(StudioFiles.clean(staging), target)


static func report_dict(plan: Plan, files: PackedStringArray) -> Dictionary:
	var records: Array = []
	for d in plan.decisions:
		records.append({"id": d.id, "kind": d.kind, "label": d.label, "status": d.status, "reasons": Array(d.reasons)})
	return {
		"format": REPORT_FORMAT, "version": 1,
		"workspace": plan.workspace.title,
		"library": plan.library_res_path,
		"interludes": plan.interlude_res_folder,
		"exported_at": Time.get_datetime_string_from_system(true) + "Z",
		"files": Array(files),
		"records": records,
		"game_references": plan.game_references,
		"assets": plan.assets,
		"note": "Synthetic or private authored content. Story Studio export; do not commit to the public repository unless it is public-safe.",
	}


static func summary_text(plan: Plan) -> String:
	var lines: PackedStringArray = []
	lines.append("# Story Studio export: %s" % plan.workspace.title)
	lines.append("")
	lines.append("Library: `%s` (id `%s`). Load it in the game with `--library=%s`." % [plan.library_res_path, _library_id(plan.workspace), plan.library_res_path])
	lines.append("")
	lines.append("Exported %d, pending %d, held back %d." % [plan.count("exported"), plan.count("pending"), plan.count("blocked")])
	lines.append("")
	lines.append("## Exported (accepted schema)")
	lines.append("")
	for d in plan.decisions:
		if d.status == "exported":
			lines.append("- [x] %s `%s`: %s" % [d.kind, d.id, d.label])
	lines.append("")
	lines.append("## Pending: kept in the workspace, not exported")
	lines.append("")
	for d in plan.decisions:
		if d.status == "pending":
			lines.append("- [ ] %s `%s`: %s; %s." % [d.kind, d.id, d.label, "; ".join(d.reasons)])
	lines.append("")
	lines.append("## Held back")
	lines.append("")
	var any_blocked := false
	for d in plan.decisions:
		if d.status == "blocked":
			any_blocked = true
			lines.append("- [ ] %s `%s`: %s; %s." % [d.kind, d.id, d.label, "; ".join(d.reasons)])
	if not any_blocked:
		lines.append("Nothing.")
	lines.append("")
	lines.append("## Game content linked (listed by its existing path, not copied)")
	lines.append("")
	for ref: Dictionary in plan.game_references:
		lines.append("- [x] %s `%s` (%s) at `%s`" % [ref["kind"], ref["id"], ref["label"], ref["path"]])
	lines.append("")
	lines.append("## Pictures")
	lines.append("")
	if plan.assets.is_empty():
		lines.append("None.")
	for asset: Dictionary in plan.assets:
		lines.append("- [%s] `%s`%s, used by %s" % ["x" if asset["exists"] else " ", asset["path"], "" if asset["exists"] else " (MISSING or not imported)", ", ".join(asset["used_by"])])
	lines.append("")
	lines.append("Interludes are exported to `%s` and checked by the game's InterludeLoader; the office has no interlude host yet, so they play only in the studio's preview and with the bridge's interlude viewer." % plan.interlude_res_folder)
	lines.append("")
	return "\n".join(lines)
