class_name BookmakerFiles
extends RefCounted
## Every file the Bookmaker writes goes through here, under three rules:
##
## - Nothing is overwritten unless it is the draft's own file and the author pressed
##   Save. Save as, Export and staging refuse a name that is already taken.
## - Drafts and exports stay outside the repository (by default in user://bookmaker/),
##   so the author's documents and source artwork never enter Git by accident.
## - The one thing written inside the project is a trial copy of exported artwork,
##   and only into res://assets/bookmaker_trial/ (ignored by Git), never over a
##   different file. Placing artwork and documents in production is done by hand,
##   following the checklist an export writes.
##
## Every write is read back and compared before it is reported as done.

## Default folders (tests point them elsewhere).
static var drafts_dir := "user://bookmaker/drafts/"
static var exports_dir := "user://bookmaker/exports/"
const CHECKLIST := "INTEGRATION.md"


## True when `path` lies inside the game's project folder (the repository).
static func is_inside_repository(path: String) -> bool:
	var root := ProjectSettings.globalize_path("res://").simplify_path()
	var full := ProjectSettings.globalize_path(path).simplify_path()
	return full == root or full.begins_with(root.trim_suffix("/") + "/")


## Writes the draft to a new file. Refuses an existing file or a path in the repository.
static func save_draft_as(draft: BookmakerDraft, path: String, errors: PackedStringArray) -> bool:
	if not path.ends_with(BookmakerDraft.DRAFT_SUFFIX):
		path += BookmakerDraft.DRAFT_SUFFIX
	if is_inside_repository(path):
		errors.append("Drafts are kept outside the repository, so they never enter Git by accident. Choose a folder outside %s." % ProjectSettings.globalize_path("res://"))
		return false
	if FileAccess.file_exists(path):
		errors.append("%s already exists. Save as never replaces a file: choose another name." % path)
		return false
	if not _write_checked(path, draft.draft_text(), errors):
		return false
	draft.draft_path = path
	draft.dirty = false
	return true


## Writes the draft back to its own draft file (the explicit Save).
static func save_draft(draft: BookmakerDraft, errors: PackedStringArray) -> bool:
	if draft.draft_path.is_empty():
		errors.append("This draft has no file yet: use Save as.")
		return false
	if not draft.draft_path.ends_with(BookmakerDraft.DRAFT_SUFFIX) or is_inside_repository(draft.draft_path):
		errors.append("%s is not a draft file the Bookmaker may replace: use Save as." % draft.draft_path)
		return false
	if not _write_checked(draft.draft_path, draft.draft_text(), errors):
		return false
	draft.dirty = false
	return true


## A folder under user://bookmaker/exports/ that does not exist yet.
static func suggest_export_folder(draft: BookmakerDraft) -> String:
	var stem := exports_dir + draft.doc_id()
	var folder := stem + "/"
	var n := 2
	while DirAccess.dir_exists_absolute(folder):
		folder = "%s_%d/" % [stem, n]
		n += 1
	return folder


## A draft path under user://bookmaker/drafts/ that is not taken yet.
static func suggest_draft_path(draft: BookmakerDraft) -> String:
	var stem := drafts_dir + draft.doc_id().trim_prefix("book_")
	var path := stem + BookmakerDraft.DRAFT_SUFFIX
	var n := 2
	while FileAccess.file_exists(path):
		path = "%s_%d%s" % [stem, n, BookmakerDraft.DRAFT_SUFFIX]
		n += 1
	return path


## Exports into a new (or empty) folder: the document JSON exactly as the game reads
## it, copies of the chosen artwork named as the document names them, and a
## checklist. Returns the document's path, or "" (with errors) when nothing usable
## was written. A draft with errors is not exported.
static func export_to(draft: BookmakerDraft, folder: String, errors: PackedStringArray) -> String:
	if not folder.ends_with("/"):
		folder += "/"
	var problems := BookmakerChecks.run(draft)
	if BookmakerChecks.count(problems, BookmakerChecks.ERROR) > 0:
		errors.append("The document has %d error(s); fix them before exporting (see Problems)." % BookmakerChecks.count(problems, BookmakerChecks.ERROR))
		return ""
	if is_inside_repository(folder):
		errors.append("Exports are written outside the repository. Choose a folder outside %s." % ProjectSettings.globalize_path("res://"))
		return ""
	if DirAccess.dir_exists_absolute(folder) and (not DirAccess.get_files_at(folder).is_empty() or not DirAccess.get_directories_at(folder).is_empty()):
		errors.append("%s is not empty. Export writes only into a new or empty folder, so it never replaces anything." % folder)
		return ""
	if DirAccess.make_dir_recursive_absolute(folder + "assets") != OK:
		errors.append("Could not create %s." % folder)
		return ""
	var document_path := folder + draft.doc_id() + ".json"
	if not _write_checked(document_path, draft.export_text(), errors):
		return ""
	var copied: Array[Dictionary] = []
	for i in draft.page_count():
		var entry := draft.page(i)
		var source := draft.artwork_source(str(entry.get("id", "")))
		if source.is_empty() or not entry.get("illustration") is String:
			continue
		var target: String = entry["illustration"]
		var copy_path := folder + "assets/" + target.get_file()
		if not _copy_checked(source, copy_path, errors):
			return ""
		copied.append({"page": entry.get("id"), "source": source, "copy": copy_path, "target": target})
	if not _write_checked(folder + CHECKLIST, checklist_text(draft, document_path, copied, problems), errors):
		return ""
	return document_path


## Copies an export's trial artwork into res://assets/bookmaker_trial/ so the game
## can import it. Only that folder; an identical file already there is fine, a
## different one is never replaced. Returns the res:// paths staged.
static func stage_for_trial(document_path: String, errors: PackedStringArray) -> PackedStringArray:
	var staged: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(document_path, errors, "Exported document")
	if not data is Dictionary:
		return staged
	var assets_dir := document_path.get_base_dir() + "/assets/"
	var plan: Array[Array] = []
	for entry: Variant in data.get("pages", []):
		if not (entry is Dictionary and entry.get("illustration") is String):
			continue
		var target: String = entry["illustration"]
		var copy := assets_dir + target.get_file()
		if not FileAccess.file_exists(copy):
			if ResourceLoader.exists(target, "Texture2D"):
				continue  # Already part of the game (an imported document's own plates).
			errors.append("%s names %s, but the export has no %s." % [entry.get("id"), target, copy])
			continue
		if not target.begins_with(BookmakerDraft.TRIAL_ASSET_ROOT):
			errors.append("%s is outside %s. Staging places trial artwork only; production artwork is placed by hand (see %s)." % [
				target, BookmakerDraft.TRIAL_ASSET_ROOT, CHECKLIST])
			continue
		if FileAccess.file_exists(target) and FileAccess.get_md5(target) != FileAccess.get_md5(copy):
			errors.append("%s already exists with different content and is not replaced. Export with another asset folder, or delete the old trial file." % target)
			continue
		plan.append([copy, target])
	if not errors.is_empty():
		return staged
	for pair in plan:
		if FileAccess.file_exists(pair[1]):
			staged.append(pair[1])
			continue
		DirAccess.make_dir_recursive_absolute(String(pair[1]).get_base_dir())
		if not _copy_checked(pair[0], pair[1], errors):
			return staged
		staged.append(pair[1])
	return staged


## The commands that open an exported document in the game, after staging.
static func trial_commands(document_path: String) -> PackedStringArray:
	return [
		"godot --headless --path . --import",
		"godot --headless --path . --script res://tools/bookmaker/verify_export.gd -- --document=%s" % document_path,
		"godot --path . -- --book=%s" % document_path,
	]


static func checklist_text(draft: BookmakerDraft, document_path: String, copied: Array[Dictionary], problems: Array) -> String:
	var lines: PackedStringArray = []
	lines.append("# Integration checklist: %s" % draft.doc_id())
	lines.append("")
	lines.append("Exported by the Bookmaker on %s. This file is for the author and the" % Time.get_datetime_string_from_system(false, true))
	lines.append("integrator; the game never reads it.")
	lines.append("")
	lines.append("## Files")
	lines.append("")
	lines.append("- Document: `%s` (schema_version %s, type `%s`, %d pages)" % [
		document_path.get_file(), draft.document.get("schema_version"), draft.doc_type(), draft.page_count()])
	for item in copied:
		lines.append("- Artwork for `%s`: `assets/%s` → place at `%s` (chosen from `%s`)" % [
			item["page"], String(item["copy"]).get_file(), item["target"], item["source"]])
	if copied.is_empty():
		lines.append("- No new artwork.")
	lines.append("")
	lines.append("## Before it goes into the game")
	lines.append("")
	lines.append("- [ ] Text, title, author, year and provenance read as intended (the export is exactly the draft).")
	lines.append("- [ ] Every historical statement has its source recorded in `provenance` or the developer notes; nothing was generated.")
	lines.append("- [ ] Each artwork file is original or redistributable, with its rights recorded in the README of the asset folder it goes to.")
	if draft.asset_folder.begins_with(BookmakerDraft.TRIAL_ASSET_ROOT):
		lines.append("- [ ] The illustration paths point into `%s`, the Git-ignored trial folder. For production, set the asset folder (for example `res://assets/illustrations/`) and export again." % BookmakerDraft.TRIAL_ASSET_ROOT)
	lines.append("- [ ] Copy each artwork file to its path, then run `godot --headless --path . --import` (pictures are imported with mipmaps).")
	lines.append("- [ ] Copy the document to `res://content/books/%s` (never over another document) and add `{\"id\": \"%s\", \"path\": \"res://content/books/%s\"}` to `books` in `content/library.json`." % [
		document_path.get_file(), draft.doc_id(), document_path.get_file()])
	lines.append("- [ ] If it should arrive later rather than be available at once, an event or an inquiry's `unlock_items` must name it (schema §8–§9).")
	lines.append("- [ ] `godot --headless --path . --script res://tests/run_tests.gd` passes.")
	lines.append("")
	lines.append("## Trying it on its own first")
	lines.append("")
	lines.append("In the Bookmaker press **Stage for game trial** (or run `tools/bookmaker/stage_export.gd`), then:")
	lines.append("")
	for command in trial_commands(document_path):
		lines.append("    " + command)
	var remaining := problems.filter(func(p: BookmakerChecks.Problem) -> bool: return p.level != BookmakerChecks.ERROR)
	if not remaining.is_empty():
		lines.append("")
		lines.append("## Warnings and notes at export")
		lines.append("")
		for p: BookmakerChecks.Problem in remaining:
			lines.append("- %s%s" % [("page %d: " % (p.page + 1)) if p.page >= 0 else "", p.describe()])
	lines.append("")
	return "\n".join(lines)


## Writes through a temporary file, reads it back and only then puts it in place.
static func _write_checked(path: String, text: String, errors: PackedStringArray) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		errors.append("Could not write %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(text)
	file.close()
	if FileAccess.get_file_as_string(temporary) != text:
		errors.append("Writing %s could not be verified; nothing was replaced." % path)
		DirAccess.remove_absolute(temporary)
		return false
	if DirAccess.rename_absolute(temporary, path) != OK:
		errors.append("Could not put %s in place; the new text is in %s." % [path, temporary])
		return false
	return true


static func _copy_checked(source: String, target: String, errors: PackedStringArray) -> bool:
	if FileAccess.file_exists(target):
		errors.append("%s already exists and is not replaced." % target)
		return false
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	if DirAccess.copy_absolute(source, target) != OK or FileAccess.get_md5(source) != FileAccess.get_md5(target):
		errors.append("Could not copy %s to %s." % [source, target])
		return false
	return true
