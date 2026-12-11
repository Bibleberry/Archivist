class_name StudioRecord
extends RefCounted
## One authored item of a campaign workspace: an occurrence, inquiry, character, letter,
## interlude, chapter or (provisional) call or encounter.
##
## `data` holds the item's content. For the kinds the game loads (StudioSchema.
## EXPORTABLE_KINDS) it uses the game's own field names, exactly as the accepted
## loaders read them (without `schema_version` and `id`, which the exporter adds), so
## export is a copy rather than a translation. Chapters and conversations use the
## studio's provisional fields.
##
## Identity: `id` is assigned once, when the record is created, and never changes on
## edit, retitle or reorder; only an explicit rename (StudioWorkspace.rename_id) changes
## it, and that updates every reference in the workspace.
##
## Nothing here is ever rewritten for the author: text is stored exactly as typed
## (no trimming, no reflow), and fields the studio does not recognise are kept verbatim
## in `unknown` (record level) or left in `data` (content level), reported by the
## validator, and refused by the exporter rather than silently dropped.

const RECORD_KEYS: PackedStringArray = ["kind", "id", "chapter", "notes", "presentation", "interlude", "data"]

var kind: StringName
var id: String
## The chapter this item is filed under (a chapter record's id), or "". For items the
## game loads this is organisation only: the game has no chapters yet, so it never
## changes when the item happens (the validator warns when the two disagree).
var chapter: String = ""
## The author's own notes. Never exported, never shown to a player.
var notes: String = ""
## Occurrences only: how it is presented (StudioSchema.PRESENTATIONS). "" means "post"
## when it delivers a letter, otherwise "notice".
var presentation: String = ""
## Occurrences only: an interlude this occurrence requests (provisional: the office has
## no interlude host in accepted main).
var interlude: String = ""
var data: Dictionary = {}
## Record-level fields this version of the studio does not understand, kept verbatim.
var unknown: Dictionary = {}


func _init(record_kind: StringName = &"", record_id: String = "") -> void:
	kind = record_kind
	id = record_id


## The name an author reads: a title, label or name, falling back to the ID.
func display_name() -> String:
	for key: String in ["title", "label", "name"]:
		var value: Variant = data.get(key)
		if value is String and not (value as String).strip_edges().is_empty():
			return value
	if kind == StudioSchema.KIND_EVENT:
		var notice: Variant = data.get("arrival_notice")
		if notice is String and not (notice as String).strip_edges().is_empty():
			var first_line: String = (notice as String).strip_edges().split("\n")[0]
			return first_line.substr(0, 60) + ("…" if first_line.length() > 60 else "")
	return id


## The condition that decides when this item can happen or be offered: an occurrence's
## or inquiry's `availability`, a conversation's `condition`, a chapter's `entrance`.
## Null when the item has none (an inquiry eligible only by an explicit unlock).
func condition() -> Variant:
	match kind:
		StudioSchema.KIND_EVENT, StudioSchema.KIND_CASE:
			return data.get("availability")
		StudioSchema.KIND_CONVERSATION:
			return data.get("condition")
		StudioSchema.KIND_CHAPTER:
			return data.get("entrance")
	return null


## The effects this item applies when it happens: occurrence `effects`, inquiry
## `on_success`, conversation `effects`, chapter `on_enter`. Always a Dictionary.
func effects() -> Dictionary:
	var raw: Variant
	match kind:
		StudioSchema.KIND_EVENT, StudioSchema.KIND_CONVERSATION:
			raw = data.get("effects")
		StudioSchema.KIND_CASE:
			raw = data.get("on_success")
		StudioSchema.KIND_CHAPTER:
			raw = data.get("on_enter")
	return raw if raw is Dictionary else {}


func effective_presentation() -> String:
	if not presentation.is_empty():
		return presentation
	var items: Variant = effects().get("unlock_items")
	if items is Array:
		for item: Variant in items:
			if item is String and (item as String).begins_with("book_"):
				return "post"
	return "notice"


func to_dict() -> Dictionary:
	var out := {"kind": String(kind), "id": id}
	if not chapter.is_empty():
		out["chapter"] = chapter
	if not notes.is_empty():
		out["notes"] = notes
	if not presentation.is_empty():
		out["presentation"] = presentation
	if not interlude.is_empty():
		out["interlude"] = interlude
	out["data"] = data.duplicate(true)
	for key: Variant in unknown:
		out[key] = unknown[key]
	return out


## Reads a record. Problems (not fatal) are appended; returns null only when the record
## has no usable kind or ID, in which case the raw value is kept by the workspace.
static func from_dict(raw: Dictionary, problems: PackedStringArray, where: String) -> StudioRecord:
	var kind_value: Variant = raw.get("kind")
	var id_value: Variant = raw.get("id")
	if not (kind_value is String and StudioSchema.KINDS.has(StringName(kind_value))):
		problems.append("%s: unknown record kind %s; the record is kept unchanged but cannot be edited in this version." % [where, JSON.stringify(kind_value)])
		return null
	if not (id_value is String and not (id_value as String).is_empty()):
		problems.append("%s: a %s record has no id; it is kept unchanged but cannot be edited." % [where, kind_value])
		return null
	var record := StudioRecord.new(StringName(kind_value), id_value)
	for key: String in ["chapter", "notes", "presentation", "interlude"]:
		var value: Variant = raw.get(key, "")
		if value is String:
			record.set(key, value)
		else:
			record.unknown[key] = value
			problems.append("%s (%s): %s should be text; the value is kept but not used." % [where, id_value, key])
	var content: Variant = raw.get("data", {})
	if content is Dictionary:
		record.data = (content as Dictionary).duplicate(true)
	else:
		record.unknown["data"] = content
		problems.append("%s (%s): data should be an object; it is kept but not used." % [where, id_value])
	for key: Variant in raw:
		if not RECORD_KEYS.has(str(key)):
			record.unknown[key] = raw[key]
	return record
