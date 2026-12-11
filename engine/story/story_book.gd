class_name StoryBook
extends RefCounted
## Parses a story manifest (docs/story_workshop.md §2, schema_version 1): chapters in
## order and occurrences in manifest order. Structural errors are reported here; the
## cross-reference and plausibility checks (unknown IDs, impossible prerequisites,
## ambiguous ordering) are StoryValidator's.

const KEYS: PackedStringArray = [
	"schema_version", "id", "label", "known_cases", "chapters", "occurrences", "provenance", "notes",
]
const PRESENTATION_KEYS: PackedStringArray = ["kind", "cue", "sound", "delivery", "encounter", "call", "audio", "interlude"]
## Which reference each presentation kind may carry (Build 029).
const PRESENTATION_REFS := {
	"delivery": StoryOccurrence.KIND_CORRESPONDENCE, "encounter": StoryOccurrence.KIND_KNOCK,
	"call": StoryOccurrence.KIND_TELEPHONE, "audio": StoryOccurrence.KIND_SOUND,
	"interlude": StoryOccurrence.KIND_INTERLUDE,
}
const CHAPTER_KEYS: PackedStringArray = ["id", "label", "entrance", "exit", "on_enter"]
const OCCURRENCE_KEYS: PackedStringArray = [
	"id", "chapter", "condition", "sequence", "presentation", "text", "lifecycle", "optional",
	"effects", "repeat",
]

var id: StringName
var label: String
var source_path: String
## Synthetic inquiry stubs this manifest may name (the demo is independent of the
## production library): case ID -> label. Empty when the caller supplies known cases.
var known_cases: Dictionary[StringName, String] = {}
var chapters: Array[StoryChapter] = []
var occurrences: Array[StoryOccurrence] = []
## IDs seen more than once while parsing (reported by the validator).
var duplicate_ids: Array[StringName] = []


class Result:
	extends RefCounted
	var book: StoryBook
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return book != null and errors.is_empty()


func chapter(chapter_id: StringName) -> StoryChapter:
	for c in chapters:
		if c.id == chapter_id:
			return c
	return null


func occurrence(occurrence_id: StringName) -> StoryOccurrence:
	for o in occurrences:
		if o.id == occurrence_id:
			return o
	return null


static func load_file(path: String) -> Result:
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(path, errors, "Story")
	if data == null:
		var failed := Result.new()
		failed.errors = errors
		return failed
	return parse_dictionary(data, path)


static func parse_dictionary(data: Dictionary, source: String) -> Result:
	var errors: PackedStringArray = []
	var book := StoryBook.new()
	book.source_path = source
	ContentChecks.check_schema_version(data, errors)
	ContentChecks.check_known_keys(data, KEYS, "", errors)
	if ContentChecks.check_id(data.get("id"), "story", "id", errors):
		book.id = StringName(data["id"])
	book.label = str(data.get("label", ""))
	ContentChecks.check_optional(data, "provenance", TYPE_DICTIONARY, errors)
	_parse_known_cases(data.get("known_cases"), book, errors)
	var seen: Dictionary[StringName, bool] = {}
	var raw_chapters: Variant = data.get("chapters")
	if not (raw_chapters is Array and not (raw_chapters as Array).is_empty()):
		errors.append("chapters must be a non-empty array.")
	else:
		for i in (raw_chapters as Array).size():
			var c := _parse_chapter(raw_chapters[i], "chapters[%d]" % i, errors)
			if c != null:
				c.index = book.chapters.size()
				_note_id(c.id, seen, book)
				book.chapters.append(c)
	var raw_occ: Variant = data.get("occurrences", [])
	if not raw_occ is Array:
		errors.append("occurrences must be an array.")
	else:
		for i in (raw_occ as Array).size():
			var o := _parse_occurrence(raw_occ[i], "occurrences[%d]" % i, errors)
			if o != null:
				o.index = book.occurrences.size()
				_note_id(o.id, seen, book)
				book.occurrences.append(o)
	var result := Result.new()
	if errors.is_empty():
		result.book = book
	else:
		result.errors = ContentChecks.prefixed(source, errors)
	return result


static func _note_id(item_id: StringName, seen: Dictionary[StringName, bool], book: StoryBook) -> void:
	if seen.has(item_id) and not book.duplicate_ids.has(item_id):
		book.duplicate_ids.append(item_id)
	seen[item_id] = true


static func _parse_known_cases(raw: Variant, book: StoryBook, errors: PackedStringArray) -> void:
	if raw == null:
		return
	if not raw is Array:
		errors.append("known_cases must be an array of {id, label}.")
		return
	for i in (raw as Array).size():
		var entry: Variant = raw[i]
		if not entry is Dictionary:
			errors.append("known_cases[%d] must be an object." % i)
			continue
		ContentChecks.check_known_keys(entry, PackedStringArray(["id", "label"]), "known_cases[%d]." % i, errors)
		if ContentChecks.check_id(entry.get("id"), "case", "known_cases[%d].id" % i, errors):
			if book.known_cases.has(StringName(entry["id"])):
				book.duplicate_ids.append(StringName(entry["id"]))
			book.known_cases[StringName(entry["id"])] = str(entry.get("label", entry["id"]))


static func _parse_chapter(raw: Variant, label: String, errors: PackedStringArray) -> StoryChapter:
	if not raw is Dictionary:
		errors.append("%s must be an object." % label)
		return null
	var data: Dictionary = raw
	var count := errors.size()
	var c := StoryChapter.new()
	ContentChecks.check_known_keys(data, CHAPTER_KEYS, label + ".", errors)
	if ContentChecks.check_id(data.get("id"), "chapter", label + ".id", errors):
		c.id = StringName(data["id"])
	if ContentChecks.is_non_empty_string(data.get("label")):
		c.label = data["label"]
	else:
		errors.append("%s.label must be a non-empty string." % label)
	if not data.has("entrance"):
		errors.append("%s.entrance is required ({} enters as soon as the previous chapter ends)." % label)
	else:
		c.entrance = Availability.parse(data["entrance"], label + ".entrance", errors)
	if data.has("exit"):
		c.exit = Availability.parse(data["exit"], label + ".exit", errors)
	c.on_enter = _parse_effects(data.get("on_enter", {}), label + ".on_enter", errors)
	return c if errors.size() == count else null


static func _parse_effects(raw: Variant, label: String, errors: PackedStringArray) -> Effects:
	if not raw is Dictionary:
		errors.append("%s must be an object (unlock_items, unlock_cases, set_flags)." % label)
		return Effects.new()
	ContentChecks.check_known_keys(raw, Effects.KEYS, label + ".", errors)
	return Effects.parse(raw, label, errors)


static func _parse_occurrence(raw: Variant, label: String, errors: PackedStringArray) -> StoryOccurrence:
	if not raw is Dictionary:
		errors.append("%s must be an object." % label)
		return null
	var data: Dictionary = raw
	var count := errors.size()
	var o := StoryOccurrence.new()
	ContentChecks.check_known_keys(data, OCCURRENCE_KEYS, label + ".", errors)
	if ContentChecks.check_id(data.get("id"), "occurrence", label + ".id", errors):
		o.id = StringName(data["id"])
	if data.has("chapter") and ContentChecks.check_id(data["chapter"], "chapter", label + ".chapter", errors):
		o.chapter = StringName(data["chapter"])
	if not data.has("condition"):
		errors.append("%s.condition is required ({} = as soon as possible)." % label)
	else:
		o.condition = Availability.parse(data["condition"], label + ".condition", errors)
	if data.has("sequence"):
		if ContentChecks.is_integer(data["sequence"]) and int(data["sequence"]) >= 1:
			o.sequence = int(data["sequence"])
		else:
			errors.append("%s.sequence must be a positive integer." % label)
	# Presentation.
	var p: Variant = data.get("presentation")
	if not p is Dictionary:
		errors.append("%s.presentation must be an object {kind, cue, sound}." % label)
	else:
		ContentChecks.check_known_keys(p, PRESENTATION_KEYS, label + ".presentation.", errors)
		if p.get("kind") is String and StoryOccurrence.KINDS.has(StringName(p["kind"])):
			o.kind = StringName(p["kind"])
		else:
			errors.append("%s.presentation.kind must be one of %s." % [label, ", ".join(StoryOccurrence.KINDS)])
		if ContentChecks.is_non_empty_string(p.get("cue")):
			o.cue = p["cue"]
		else:
			errors.append("%s.presentation.cue must be a non-empty visual cue (it is the accessible form of any sound)." % label)
		if p.has("sound"):
			if p["sound"] is bool:
				o.has_sound = p["sound"]
			else:
				errors.append("%s.presentation.sound must be a boolean." % label)
		_parse_presentation_refs(p, o, label + ".presentation", errors)
	# Authored text.
	var t: Variant = data.get("text")
	if not t is Dictionary:
		errors.append("%s.text must be an object {heading, body}." % label)
	else:
		ContentChecks.check_known_keys(t, PackedStringArray(["heading", "body"]), label + ".text.", errors)
		if ContentChecks.is_non_empty_string(t.get("heading")):
			o.heading = t["heading"]
		else:
			errors.append("%s.text.heading must be a non-empty string." % label)
		o.body = str(t.get("body", ""))
	if data.has("lifecycle"):
		var lc: Variant = data["lifecycle"]
		if lc is String and [StoryOccurrence.LIFECYCLE_ACKNOWLEDGE, StoryOccurrence.LIFECYCLE_AMBIENT].has(StringName(lc)):
			o.lifecycle = StringName(lc)
		else:
			errors.append("%s.lifecycle must be \"acknowledge\" or \"ambient\"." % label)
	if data.has("optional"):
		if data["optional"] is bool:
			o.optional = data["optional"]
		else:
			errors.append("%s.optional must be a boolean." % label)
	o.effects = _parse_effects(data.get("effects", {}), label + ".effects", errors)
	if data.has("repeat"):
		var r: Variant = data["repeat"]
		if not r is Dictionary:
			errors.append("%s.repeat must be an object {limit, interval_days}." % label)
		else:
			ContentChecks.check_known_keys(r, PackedStringArray(["limit", "interval_days"]), label + ".repeat.", errors)
			if ContentChecks.is_integer(r.get("limit")) and int(r["limit"]) >= 2:
				o.repeat_limit = int(r["limit"])
			else:
				errors.append("%s.repeat.limit must be an integer of at least 2 (omit repeat for a one-shot)." % label)
			if r.has("interval_days"):
				if ContentChecks.is_integer(r["interval_days"]) and int(r["interval_days"]) >= 1:
					o.repeat_interval_days = int(r["interval_days"])
				else:
					errors.append("%s.repeat.interval_days must be a positive integer." % label)
	return o if errors.size() == count else null


## The Build 029 references of a presentation: what the game plays for it. IDs are
## checked against the library by LibraryLoader.
static func _parse_presentation_refs(p: Dictionary, o: StoryOccurrence, label: String, errors: PackedStringArray) -> void:
	for key: String in PRESENTATION_REFS:
		if not p.has(key):
			continue
		if o.kind != &"" and o.kind != PRESENTATION_REFS[key]:
			errors.append("%s.%s belongs to a %s presentation, not %s." % [label, key, PRESENTATION_REFS[key], o.kind])
			continue
		match key:
			"delivery":
				var before := errors.size()
				var list := DeliveryData.parse_list([p[key]], null, errors, label + ".delivery")
				if list.size() == 1 and errors.size() == before:
					o.delivery = list[0]
					o.delivery.source_kind = DeliveryData.SOURCE_OCCURRENCE
					o.delivery.source_id = o.id
			"encounter", "call", "interlude":
				if ContentChecks.check_id(p[key], key, "%s.%s" % [label, key], errors):
					o.set(key, StringName(p[key]))
			"audio":
				if ContentChecks.check_id(p[key], "cue", label + ".audio", errors):
					o.audio = StringName(p[key])
	if o.kind == StoryOccurrence.KIND_INTERLUDE and o.interlude == &"":
		errors.append("%s.interlude is required for an interlude presentation." % label)
