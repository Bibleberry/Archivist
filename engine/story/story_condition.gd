class_name StoryCondition
extends RefCounted
## An authored story condition (docs/story_workshop.md §2). It extends the shared
## availability predicate (schema §8: `min_day`, `required_resolved_cases`,
## `required_flags`, with the same meaning) with the facts chapters and occurrences
## need. Every present field must hold (AND); an empty condition always holds.
## Unknown fields are errors, so an unsupported rule is never silently ignored.

const KEYS: PackedStringArray = [
	"min_day", "max_day", "phase", "required_resolved_cases", "required_open_cases",
	"required_flags", "in_chapter", "chapter_reached", "min_days_in_chapter",
	"after_occurrence",
]

var min_day := 1
## 0 = no upper bound.
var max_day := 0
## &"" = any phase.
var phase: StringName = &""
var required_resolved_cases: Array[StringName] = []
## Received and not resolved.
var required_open_cases: Array[StringName] = []
var required_flags: Dictionary = {}
var in_chapter: StringName = &""
var chapter_reached: StringName = &""
var min_days_in_chapter := 0
## Occurrence that must have been acknowledged at least `after_days` days ago.
var after_occurrence: StringName = &""
var after_days := 0


func holds(f: StoryFacts) -> bool:
	if f.day < min_day or (max_day > 0 and f.day > max_day):
		return false
	if phase != &"" and f.phase != phase:
		return false
	for c in required_resolved_cases:
		if not f.resolved_cases.has(c):
			return false
	for c in required_open_cases:
		if not f.is_open(c):
			return false
	for flag: Variant in required_flags:
		if not f.flags.has(flag) or f.flags[flag] != required_flags[flag]:
			return false
	if in_chapter != &"" and f.current_chapter != in_chapter:
		return false
	if chapter_reached != &"" and not f.reached_chapters.has(chapter_reached):
		return false
	if min_days_in_chapter > 0 and f.days_in_current_chapter() < min_days_in_chapter:
		return false
	if after_occurrence != &"":
		if not f.acknowledged.has(after_occurrence) or f.day - f.acknowledged[after_occurrence] < after_days:
			return false
	return true


## A canonical text of the condition, used by the validator to spot identical
## conditions and by developer diagnostics. Never shown to the player.
func describe() -> String:
	var parts: PackedStringArray = []
	if min_day > 1:
		parts.append("day >= %d" % min_day)
	if max_day > 0:
		parts.append("day <= %d" % max_day)
	if phase != &"":
		parts.append("phase %s" % phase)
	for c in required_resolved_cases:
		parts.append("%s resolved" % c)
	for c in required_open_cases:
		parts.append("%s open" % c)
	var flag_names: Array = required_flags.keys()
	flag_names.sort()
	for flag: Variant in flag_names:
		parts.append("flag %s = %s" % [flag, JSON.stringify(required_flags[flag])])
	if in_chapter != &"":
		parts.append("in %s" % in_chapter)
	if chapter_reached != &"":
		parts.append("%s reached" % chapter_reached)
	if min_days_in_chapter > 0:
		parts.append("%d days into the chapter" % min_days_in_chapter)
	if after_occurrence != &"":
		parts.append("%d days after %s" % [after_days, after_occurrence])
	return "always" if parts.is_empty() else ", ".join(parts)


## Parses a condition object. Returns null (after reporting) when it is malformed.
static func parse(raw: Variant, label: String, errors: PackedStringArray) -> StoryCondition:
	if not raw is Dictionary:
		errors.append("%s must be an object." % label)
		return null
	var data: Dictionary = raw
	var count := errors.size()
	var c := StoryCondition.new()
	ContentChecks.check_known_keys(data, KEYS, label + ".", errors)
	c.min_day = _positive(data, "min_day", label, errors, 1, 1)
	c.max_day = _positive(data, "max_day", label, errors, 0, 1)
	c.min_days_in_chapter = _positive(data, "min_days_in_chapter", label, errors, 0, 1)
	if data.has("phase"):
		var p: Variant = data["phase"]
		if not (p is String and StoryPhaseSource.KNOWN_PHASES.has(StringName(p))):
			errors.append("%s.phase must be one of %s (found %s)." % [
				label, ", ".join(StoryPhaseSource.KNOWN_PHASES), ContentChecks.describe(p)])
		else:
			c.phase = StringName(p)
	_case_list(data, "required_resolved_cases", label, errors, c.required_resolved_cases)
	_case_list(data, "required_open_cases", label, errors, c.required_open_cases)
	var flags: Variant = data.get("required_flags")
	if flags != null and Effects.check_flags(flags, label + ".required_flags", errors):
		c.required_flags = (flags as Dictionary).duplicate()
	for key in ["in_chapter", "chapter_reached"]:
		if data.has(key) and ContentChecks.check_id(data[key], "chapter", "%s.%s" % [label, key], errors):
			c.set(key, StringName(data[key]))
	if data.has("after_occurrence"):
		var after: Variant = data["after_occurrence"]
		if not after is Dictionary:
			errors.append("%s.after_occurrence must be an object {id, days}." % label)
		else:
			ContentChecks.check_known_keys(after, PackedStringArray(["id", "days"]), label + ".after_occurrence.", errors)
			if ContentChecks.check_id(after.get("id"), "occurrence", label + ".after_occurrence.id", errors):
				c.after_occurrence = StringName(after["id"])
			c.after_days = _positive(after, "days", label + ".after_occurrence", errors, 0, 0)
	return c if errors.size() == count else null


static func _positive(data: Dictionary, key: String, label: String, errors: PackedStringArray,
		default: int, minimum: int) -> int:
	if not data.has(key):
		return default
	var v: Variant = data[key]
	if not (ContentChecks.is_integer(v) and int(v) >= minimum):
		errors.append("%s.%s must be an integer of at least %d." % [label, key, minimum])
		return default
	return int(v)


static func _case_list(data: Dictionary, key: String, label: String, errors: PackedStringArray,
		into: Array[StringName]) -> void:
	var raw: Variant = data.get(key)
	if raw == null:
		return
	if not raw is Array:
		errors.append("%s.%s must be an array of case IDs." % [label, key])
		return
	for id: Variant in raw:
		if ContentChecks.check_id(id, "case", "%s.%s entry" % [label, key], errors) and not into.has(StringName(id)):
			into.append(StringName(id))
