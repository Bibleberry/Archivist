class_name StudioWorkspace
extends RefCounted
## A campaign workspace: the author's private, local file of chapters, occurrences,
## inquiries, cast, correspondence, interludes and provisional calls and encounters.
##
## File format (`*.storystudio.json`): {"format": "archivist_story_studio", "version": 1,
## "campaign": {...}, "records": [...]}. Records are kept in one ordered list; the
## relative order of a kind is its authored order (for occurrences, the game's
## processing order; for chapters, their sequence).
##
## Opening is lossless: unknown top-level, campaign and record fields, and records of
## an unknown kind, are kept and written back unchanged, and reported. A newer format
## version is refused rather than half-read.

signal changed

const FILE_SUFFIX := ".storystudio.json"
const CAMPAIGN_KEYS: PackedStringArray = [
	"title", "slug", "library_id", "content_version", "horizon_days", "include_bible", "notes",
]
const TOP_KEYS: PackedStringArray = ["format", "version", "campaign", "records"]

var title := "Untitled campaign"
## Short name used for the export folder and library id.
var slug := "untitled"
var library_id := "library_studio_untitled"
var content_version := "studio-1"
## How many days the overview and the preview consider (at least one past the last
## authored day).
var horizon_days := 6
## Whether exports include the game's Bible (the 1901 ASV) on the shelf.
var include_bible := true
var notes := ""
var records: Array[StudioRecord] = []
## Where the workspace was opened from or last saved to ("" for a new one).
var path := ""
var dirty := false
## Records the studio could not read (unknown kind, no id), kept verbatim with their
## position so a save writes them back where they were.
var _opaque: Array[Dictionary] = []
var _unknown_top: Dictionary = {}
var _unknown_campaign: Dictionary = {}


# --- Records --------------------------------------------------------------------------

func find(record_id: String) -> StudioRecord:
	for record in records:
		if record.id == record_id:
			return record
	return null


func has_id(record_id: String) -> bool:
	return find(record_id) != null or page_owner(record_id) != null or beat_owner(record_id) != null


func of_kind(kind: StringName) -> Array[StudioRecord]:
	var found: Array[StudioRecord] = []
	for record in records:
		if record.kind == kind:
			found.append(record)
	return found


## The letter holding a page ID, or null.
func page_owner(page_id: String) -> StudioRecord:
	for record in records:
		if record.kind == StudioSchema.KIND_LETTER:
			var pages: Variant = record.data.get("pages")
			if pages is Array:
				for page: Variant in pages:
					if page is Dictionary and (page as Dictionary).get("id") == page_id:
						return record
	return null


## Interlude beat IDs are local to their sequence; this is only for has_id's benefit
## (they are never global), so it always returns null.
func beat_owner(_beat_id: String) -> StudioRecord:
	return null


func new_id(kind: StringName, text: String) -> String:
	return StudioIds.unique(StudioSchema.prefix_of(kind), text, has_id)


## Adds a record after `after` (or at the end of its kind) and returns it.
func add(record: StudioRecord, after: StudioRecord = null) -> StudioRecord:
	var index := records.size()
	if after != null and records.has(after):
		index = records.find(after) + 1
	else:
		for i in range(records.size() - 1, -1, -1):
			if records[i].kind == record.kind:
				index = i + 1
				break
	records.insert(index, record)
	touch()
	return record


func remove(record: StudioRecord) -> void:
	records.erase(record)
	touch()


## Moves a record one place up (-1) or down (+1) among records of its kind. The ID
## and every reference stay exactly as they were. Returns false at either end.
func move(record: StudioRecord, delta: int) -> bool:
	var siblings := of_kind(record.kind)
	var at := siblings.find(record)
	var to := at + delta
	if at < 0 or to < 0 or to >= siblings.size():
		return false
	var a := records.find(record)
	var b := records.find(siblings[to])
	records[a] = siblings[to]
	records[b] = record
	touch()
	return true


## Renames a record and updates every reference to it in the workspace (exact string
## values anywhere in record data, chapter filing and interlude requests). Refuses an
## invalid or taken ID. Returns "" or the reason.
func rename_id(record: StudioRecord, new_id: String) -> String:
	var prefix := StudioSchema.prefix_of(record.kind)
	if not StudioIds.is_stable_id(new_id, prefix):
		return "An ID must be lowercase snake_case starting with \"%s_\"." % prefix
	if new_id == record.id:
		return ""
	if has_id(new_id):
		return "%s is already used in this workspace." % new_id
	var old := record.id
	record.id = new_id
	for other in records:
		other.data = _replace_value(other.data, old, new_id)
		if other.chapter == old:
			other.chapter = new_id
		if other.interlude == old:
			other.interlude = new_id
	touch()
	return ""


## Renames a letter's page and updates every reference to it (evidence, action
## triggers). Page IDs are global in the game, so the same rules as records apply.
func rename_page_id(old: String, new_id: String) -> String:
	if page_owner(old) == null:
		return "%s is not a page of a letter in this workspace." % old
	if not StudioIds.is_stable_id(new_id, "page"):
		return "A page ID must be lowercase snake_case starting with \"page_\"."
	if new_id == old:
		return ""
	if has_id(new_id):
		return "%s is already used in this workspace." % new_id
	for other in records:
		other.data = _replace_value(other.data, old, new_id)
	touch()
	return ""


## How many places in the workspace name this ID (references, not the record itself).
func reference_count(record_id: String) -> int:
	var count := 0
	for other in records:
		count += _count_value(other.data, record_id)
		if other.chapter == record_id:
			count += 1
		if other.interlude == record_id:
			count += 1
	return count


static func _replace_value(value: Variant, old: String, new: String) -> Variant:
	if value is String:
		return new if value == old else value
	if value is Array:
		var out: Array = []
		for item: Variant in value:
			out.append(_replace_value(item, old, new))
		return out
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _replace_value(value[key], old, new)
		return out
	return value


static func _count_value(value: Variant, wanted: String) -> int:
	if value is String:
		return 1 if value == wanted else 0
	var count := 0
	if value is Array:
		for item: Variant in value:
			count += _count_value(item, wanted)
	elif value is Dictionary:
		for key: Variant in value:
			count += _count_value(value[key], wanted)
	return count


func touch() -> void:
	dirty = true
	changed.emit()


# --- Files ------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var campaign := {
		"title": title, "slug": slug, "library_id": library_id, "content_version": content_version,
		"horizon_days": horizon_days, "include_bible": include_bible,
	}
	if not notes.is_empty():
		campaign["notes"] = notes
	for key: Variant in _unknown_campaign:
		campaign[key] = _unknown_campaign[key]
	var list: Array = []
	for record in records:
		list.append(record.to_dict())
	for opaque in _opaque:
		list.insert(mini(int(opaque["at"]), list.size()), opaque["raw"])
	var out := {"format": StudioSchema.FORMAT, "version": StudioSchema.FORMAT_VERSION, "campaign": campaign, "records": list}
	for key: Variant in _unknown_top:
		out[key] = _unknown_top[key]
	return out


func to_text() -> String:
	return StudioFiles.to_json(to_dict())


## Reads a workspace. Returns null (with problems) when the file is not a workspace or
## is from a newer version; otherwise the workspace, with any non-fatal problems
## (unknown fields kept, unreadable records kept) appended.
static func from_dict(source: Dictionary, problems: PackedStringArray) -> StudioWorkspace:
	# Whole numbers parsed from JSON arrive as floats; they are kept as integers.
	var raw: Dictionary = StudioFiles.normalize_numbers(source)
	if raw.get("format") != StudioSchema.FORMAT:
		problems.append("This is not a Story Studio workspace (format %s)." % JSON.stringify(raw.get("format")))
		return null
	var version: Variant = raw.get("version")
	if not (version is int and int(version) >= 1):
		problems.append("The workspace has no valid version number.")
		return null
	if int(version) > StudioSchema.FORMAT_VERSION:
		problems.append("The workspace was written by a newer Story Studio (version %d; this one reads %d). It was not opened, so nothing in it can be lost." % [int(version), StudioSchema.FORMAT_VERSION])
		return null
	var workspace := StudioWorkspace.new()
	for key: Variant in raw:
		if not TOP_KEYS.has(str(key)):
			workspace._unknown_top[key] = raw[key]
			problems.append("Unknown workspace field \"%s\" is kept unchanged." % key)
	var campaign: Variant = raw.get("campaign", {})
	if campaign is Dictionary:
		for key: Variant in campaign:
			if not CAMPAIGN_KEYS.has(str(key)):
				workspace._unknown_campaign[key] = campaign[key]
				problems.append("Unknown campaign field \"%s\" is kept unchanged." % key)
		for key: String in ["title", "slug", "library_id", "content_version", "notes"]:
			if campaign.get(key) is String:
				workspace.set(key, campaign[key])
		if campaign.get("horizon_days") is int:
			workspace.horizon_days = clampi(campaign["horizon_days"], 1, 60)
		if campaign.get("include_bible") is bool:
			workspace.include_bible = campaign["include_bible"]
	var list: Variant = raw.get("records", [])
	if not list is Array:
		problems.append("records should be a list; the workspace was opened empty.")
		return workspace
	for i in (list as Array).size():
		var entry: Variant = list[i]
		var record: StudioRecord = StudioRecord.from_dict(entry, problems, "records[%d]" % i) if entry is Dictionary else null
		if record == null:
			if not entry is Dictionary:
				problems.append("records[%d] is not an object; it is kept unchanged." % i)
			workspace._opaque.append({"at": i, "raw": entry})
		elif workspace.find(record.id) != null:
			problems.append("records[%d]: the ID %s is used twice; both records are kept (the validator lists it)." % [i, record.id])
			workspace.records.append(record)
		else:
			workspace.records.append(record)
	return workspace


static func load_file(file_path: String, problems: PackedStringArray) -> StudioWorkspace:
	var text: Variant = StudioFiles.read_text(file_path, problems)
	if text == null:
		return null
	var raw: Variant = StudioFiles.parse_object(text, file_path.get_file(), problems)
	if raw == null:
		var backup := StudioFiles.backup_path(file_path)
		if FileAccess.file_exists(backup):
			problems.append("A backup of the previous save exists: %s. Open it to recover." % backup)
		return null
	var workspace := from_dict(raw, problems)
	if workspace:
		workspace.path = file_path
		workspace.dirty = false
	return workspace


## Saves to `file_path` (the workspace's own path when empty), safely. Returns "" or
## the problem; on failure the workspace stays dirty and the old file is untouched.
func save(file_path := "") -> String:
	var target := file_path if not file_path.is_empty() else path
	if target.is_empty():
		return "Choose where to save this workspace (Save as…)."
	var written := StudioFiles.write_text(target, to_text())
	if not written.ok:
		return written.problem
	path = target
	dirty = false
	changed.emit()
	return ""
