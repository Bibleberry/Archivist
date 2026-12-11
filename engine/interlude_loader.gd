class_name InterludeLoader
extends RefCounted
## Parses and validates illustrated interlude JSON (docs/interludes.md, schema_version 1).
##
## Every problem in a file is reported at once. A sequence with any error is not
## returned, so a host never starts a sequence that would break halfway: a missing
## picture is found when the content loads, not on the fourth beat.

const TOP_LEVEL_KEYS: PackedStringArray = [
	"schema_version", "id", "title", "allow_back", "allow_skip", "repeatable", "end", "beats",
	"provenance", "tags",
]
const BEAT_KEYS: PackedStringArray = [
	"id", "layout", "image", "text", "speaker", "caption", "transition", "fit", "focus", "tone",
]
const END_KEYS: PackedStringArray = ["label"]
const LAYOUTS: PackedStringArray = ["illustration", "text"]
const TRANSITIONS: PackedStringArray = ["cut", "fade", "dissolve"]
const FITS: PackedStringArray = ["contain", "cover"]
const TONES: PackedStringArray = ["day", "night"]
const MAX_BEATS := 40
## Long text scrolls, but a single beat is a page, not a chapter.
const MAX_TEXT_LENGTH := 2400
const MAX_LABEL_LENGTH := 80


class Result:
	extends RefCounted
	var sequence: InterludeData
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return sequence != null and errors.is_empty()


class DirectoryResult:
	extends RefCounted
	## id -> InterludeData, valid sequences only.
	var sequences: Dictionary[StringName, InterludeData] = {}
	var errors: PackedStringArray = []


static func load_file(path: String) -> Result:
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(path, errors, "Interlude")
	if data == null:
		var failed := Result.new()
		failed.errors = errors
		return failed
	return parse_dictionary(data, path)


static func parse_text(text: String, source: String) -> Result:
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.parse_json_object(text, source, errors)
	if data == null:
		var failed := Result.new()
		failed.errors = errors
		return failed
	return parse_dictionary(data, source)


## Loads every *.json in `directory` (sorted). Invalid files are reported and left out;
## a duplicated id is reported and only its first file kept.
static func load_directory(directory: String) -> DirectoryResult:
	var result := DirectoryResult.new()
	if not DirAccess.dir_exists_absolute(directory):
		result.errors.append("Interlude folder not found: %s" % directory)
		return result
	var files := Array(DirAccess.get_files_at(directory))
	files.sort()
	for file: String in files:
		if not file.ends_with(".json"):
			continue
		var loaded := load_file(directory.path_join(file))
		if not loaded.is_ok():
			result.errors.append_array(loaded.errors)
		elif result.sequences.has(loaded.sequence.id):
			result.errors.append("%s: duplicate interlude id %s (also in %s)." % [
				loaded.sequence.source_path, loaded.sequence.id,
				result.sequences[loaded.sequence.id].source_path])
		else:
			result.sequences[loaded.sequence.id] = loaded.sequence
	return result


static func parse_dictionary(data: Dictionary, source: String) -> Result:
	var errors: PackedStringArray = []
	var sequence := InterludeData.new()
	sequence.source_path = source
	ContentChecks.check_schema_version(data, errors)
	ContentChecks.check_known_keys(data, TOP_LEVEL_KEYS, "", errors)
	if ContentChecks.check_id(data.get("id"), "interlude", "id", errors):
		sequence.id = StringName(data["id"])
	if ContentChecks.is_non_empty_string(data.get("title")):
		sequence.title = (data["title"] as String).strip_edges()
	else:
		errors.append("title must be a non-empty string (shown to assistive technology and in diagnostics).")
	ContentChecks.check_optional(data, "provenance", TYPE_DICTIONARY, errors)
	ContentChecks.check_string_array(data.get("tags"), "tags", errors)
	sequence.allow_back = _bool(data, "allow_back", true, errors)
	sequence.allow_skip = _bool(data, "allow_skip", false, errors)
	sequence.repeatable = _bool(data, "repeatable", true, errors)

	var end: Variant = data.get("end")
	if end != null:
		if not end is Dictionary:
			errors.append("end must be an object ({\"label\": ...}).")
		else:
			ContentChecks.check_known_keys(end, END_KEYS, "end.", errors)
			if end.has("label"):
				if not ContentChecks.is_non_empty_string(end["label"]) or (end["label"] as String).length() > MAX_LABEL_LENGTH:
					errors.append("end.label must be a non-empty string of at most %d characters." % MAX_LABEL_LENGTH)
				else:
					sequence.end_label = (end["label"] as String).strip_edges()

	var raw_beats: Variant = data.get("beats")
	if not raw_beats is Array or (raw_beats as Array).is_empty():
		errors.append("beats must be a non-empty array.")
	elif (raw_beats as Array).size() > MAX_BEATS:
		errors.append("beats has %d entries; at most %d are supported." % [(raw_beats as Array).size(), MAX_BEATS])
	else:
		var seen := {}
		for i in (raw_beats as Array).size():
			var raw_beat: Variant = raw_beats[i]
			if raw_beat is Dictionary and raw_beat.get("id") is String:
				if seen.has(raw_beat["id"]):
					errors.append("beats[%d].id %s is used twice." % [i, raw_beat["id"]])
				seen[raw_beat["id"]] = true
			var beat := _parse_beat(raw_beat, "beats[%d]" % i, errors)
			if beat != null:
				sequence.beats.append(beat)

	var result := Result.new()
	if errors.is_empty():
		result.sequence = sequence
	else:
		result.errors = ContentChecks.prefixed(source, errors)
	return result


static func _parse_beat(raw: Variant, label: String, errors: PackedStringArray) -> InterludeData.Beat:
	if not raw is Dictionary:
		errors.append("%s must be an object." % label)
		return null
	var data: Dictionary = raw
	var before := errors.size()
	var beat := InterludeData.Beat.new()
	ContentChecks.check_known_keys(data, BEAT_KEYS, label + ".", errors)
	if ContentChecks.is_snake_case(data.get("id")):
		beat.id = StringName(data["id"])
	else:
		errors.append("%s.id must be a lowercase snake_case string (found %s)." % [label, ContentChecks.describe(data.get("id"))])
	beat.layout = _choice(data, "layout", LAYOUTS, "illustration", label, errors)
	beat.transition = _choice(data, "transition", TRANSITIONS, "dissolve", label, errors)
	beat.fit = _choice(data, "fit", FITS, "contain", label, errors)
	beat.tone = _choice(data, "tone", TONES, "night", label, errors)
	for key: String in ["text", "speaker", "caption"]:
		var value: Variant = data.get(key)
		if value == null:
			continue
		if not value is String:
			errors.append("%s.%s must be a string." % [label, key])
			continue
		var text := (value as String).strip_edges()
		var limit := MAX_TEXT_LENGTH if key == "text" else MAX_LABEL_LENGTH
		if text.length() > limit:
			errors.append("%s.%s has %d characters; at most %d are supported." % [label, key, text.length(), limit])
		beat.set(key, text)
	if data.has("focus"):
		var focus: Variant = data["focus"]
		if focus is Array and (focus as Array).size() == 2 and ContentChecks.is_number(focus[0]) \
				and ContentChecks.is_number(focus[1]) and float(focus[0]) >= 0.0 and float(focus[0]) <= 1.0 \
				and float(focus[1]) >= 0.0 and float(focus[1]) <= 1.0:
			beat.focus = Vector2(float(focus[0]), float(focus[1]))
		else:
			errors.append("%s.focus must be [x, y] with both between 0 and 1." % label)

	if beat.layout == InterludeData.LAYOUT_ILLUSTRATION:
		if data.get("image") == null:
			errors.append("%s.image is required for an illustration beat." % label)
		elif ContentChecks.check_asset(data["image"], label + ".image", errors, "Texture2D"):
			beat.image_path = data["image"]
	else:
		if data.get("image") != null:
			errors.append("%s.image is not used by a text beat; make it an illustration beat." % label)
		if beat.text.is_empty():
			errors.append("%s.text is required for a text beat." % label)
	if beat.layout == InterludeData.LAYOUT_ILLUSTRATION and data.has("tone"):
		errors.append("%s.tone applies to text beats only." % label)
	return beat if errors.size() == before else null


static func _bool(data: Dictionary, key: String, fallback: bool, errors: PackedStringArray) -> bool:
	if not data.has(key):
		return fallback
	if not data[key] is bool:
		errors.append("%s must be true or false." % key)
		return fallback
	return data[key]


static func _choice(data: Dictionary, key: String, allowed: PackedStringArray, fallback: String,
		label: String, errors: PackedStringArray) -> StringName:
	if not data.has(key):
		return StringName(fallback)
	if not data[key] is String or not allowed.has(data[key]):
		errors.append("%s.%s must be one of %s (found %s)." % [label, key, ", ".join(allowed), ContentChecks.describe(data[key])])
		return StringName(fallback)
	return StringName(data[key])
