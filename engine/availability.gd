class_name Availability
extends RefCounted
## The one availability predicate (docs/schema.md §8), shared by cases, events, drawers,
## places, story chapters and occurrences, calls, encounters, correspondence and weather
## rules (Build 029: Build 015's story conditions are part of it, so the game has one
## condition vocabulary rather than two).
##
## Every present field must hold (AND); an empty predicate always holds. A record with
## no predicate at all is represented by null, not by an empty Availability: for a case
## that means "eligible only through an explicit unlock".
##
## - `min_day`, `max_day`: the current day is in range (max 0 = no upper bound). Days are
##   the internal scheduling count (never shown to the player as a number).
## - `phase`: "day" or "night" (absent: either).
## - `required_resolved_cases`: each resolved. `required_open_cases`: each received and
##   not resolved.
## - `required_flags`: each flag has exactly that value.
## - `in_chapter`: that chapter is the current one. `chapter_reached`: it has been
##   entered (chapters only move forward). `min_days_in_chapter`: that many days since
##   the current chapter began.
## - `after_occurrence: {id, days}`: that story occurrence was acknowledged at least
##   `days` days ago.
## - `at_place`: the player is at that place (`loc_office` is the office).
##
## The chapter and occurrence facts come from ProgressState.story; the place is passed
## by the caller (GameSession knows where the player is).

const CLASSIC_KEYS: PackedStringArray = ["min_day", "required_resolved_cases", "required_flags", "phase"]
const STORY_KEYS: PackedStringArray = [
	"max_day", "required_open_cases", "in_chapter", "chapter_reached", "min_days_in_chapter",
	"after_occurrence", "at_place",
]
const KEYS: PackedStringArray = [
	"min_day", "required_resolved_cases", "required_flags", "phase",
	"max_day", "required_open_cases", "in_chapter", "chapter_reached", "min_days_in_chapter",
	"after_occurrence", "at_place",
]
## Passed as `place` when the caller does not know where the player is: an `at_place`
## requirement then does not hold.
const UNKNOWN_PLACE := &"?"
const OFFICE := &"loc_office"

var min_day := 1
## 0 = no upper bound.
var max_day := 0
## Build 013: the phase of the day in which the predicate can hold (ProgressState.
## PHASE_DAY or PHASE_NIGHT), or &"" for either. Not monotonic (phases alternate), so
## it is not part of could_have_held().
var phase: StringName = &""
var required_resolved_cases: Array[StringName] = []
var required_open_cases: Array[StringName] = []
var required_flags: Dictionary = {}
var in_chapter: StringName = &""
var chapter_reached: StringName = &""
var min_days_in_chapter := 0
## Occurrence that must have been acknowledged at least `after_days` days ago.
var after_occurrence: StringName = &""
var after_days := 0
var at_place: StringName = &""


## Whether the predicate holds for these facts. `place` is where the player is (the
## office is `loc_office`); without it an `at_place` requirement does not hold.
func holds(progress: ProgressState, place: StringName = UNKNOWN_PLACE) -> bool:
	return holds_with(StoryFacts.from_progress(progress, place))


## The classic form (day, resolved cases, flags, phase), for callers without chapter or
## place facts. `phase` &"" means "not known" and matches any predicate's phase. Story
## fields are evaluated against empty story facts (no chapter, nothing open, nowhere).
func holds_for(day: int, resolved: Array, flags: Dictionary, current_phase: StringName = &"") -> bool:
	var f := StoryFacts.new()
	f.day = day
	f.phase = current_phase
	for case_id: Variant in resolved:
		f.resolved_cases.append(StringName(case_id))
		f.received_cases.append(StringName(case_id))
	f.flags = flags
	f.place = UNKNOWN_PLACE
	return holds_with(f)


## The classic fields only (day, phase, resolved cases, flags); story conditions
## (open cases, chapters, days in a chapter, occurrences, places) are taken as able
## to hold. For ProgressionCheck, which explores the classic progression and leaves
## the story's own reachability to StoryValidator. Identical to holds_for for a
## classic predicate.
func may_hold_for(day: int, resolved: Array, flags: Dictionary, current_phase: StringName = &"") -> bool:
	if day < min_day or (max_day > 0 and day > max_day):
		return false
	if phase != &"" and current_phase != &"" and current_phase != phase:
		return false
	for required in required_resolved_cases:
		if not resolved.has(required):
			return false
	for flag: Variant in required_flags:
		if not flags.has(flag) or flags[flag] != required_flags[flag]:
			return false
	return true


func holds_with(f: StoryFacts) -> bool:
	if f.day < min_day or (max_day > 0 and f.day > max_day):
		return false
	if phase != &"" and f.phase != &"" and f.phase != phase:
		return false
	for required in required_resolved_cases:
		if not f.resolved_cases.has(required):
			return false
	for required in required_open_cases:
		if not f.is_open(required):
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
	if at_place != &"" and f.place != at_place:
		return false
	return true


## True when the predicate uses only the classic fields (day, resolved cases, flags,
## phase) that every build before 029 understood.
func is_classic() -> bool:
	return max_day == 0 and required_open_cases.is_empty() and in_chapter == &"" and chapter_reached == &"" \
		and min_days_in_chapter == 0 and after_occurrence == &"" and at_place == &""


## The monotonic part of the predicate: day and resolved cases only. Days never go
## back and cases never become unresolved, so a record that was once eligible still
## satisfies this; flags can later be overwritten, and open cases, chapters, places and
## an upper day limit can stop holding, so they are not included. Used to check that
## saved history is possible.
func could_have_held(day: int, resolved: Array) -> bool:
	if day < min_day:
		return false
	for required in required_resolved_cases:
		if not resolved.has(required):
			return false
	return true


## A readable account of what the predicate requires, for diagnostics (never shown to
## the player).
func describe() -> String:
	var parts: PackedStringArray = []
	if min_day > 1:
		parts.append("day %d" % min_day)
	if max_day > 0:
		parts.append("until day %d" % max_day)
	for required in required_resolved_cases:
		parts.append("%s resolved" % required)
	for required in required_open_cases:
		parts.append("%s open" % required)
	var flag_names: Array = required_flags.keys()
	flag_names.sort()
	for flag: Variant in flag_names:
		parts.append("flag %s = %s" % [flag, JSON.stringify(required_flags[flag])])
	if phase != &"":
		parts.append("at %s" % ("night" if phase == ProgressState.PHASE_NIGHT else "daytime"))
	if in_chapter != &"":
		parts.append("in %s" % in_chapter)
	if chapter_reached != &"":
		parts.append("%s reached" % chapter_reached)
	if min_days_in_chapter > 0:
		parts.append("%d days into the chapter" % min_days_in_chapter)
	if after_occurrence != &"":
		parts.append("%d days after %s" % [after_days, after_occurrence])
	if at_place != &"":
		parts.append("at %s" % at_place)
	return "always" if parts.is_empty() else ", ".join(parts)


## Every ID the predicate names, by kind ("case", "chapter", "occurrence", "place"),
## for cross-reference checks.
func references() -> Dictionary:
	var cases: Array[StringName] = required_resolved_cases.duplicate()
	for case_id in required_open_cases:
		if not cases.has(case_id):
			cases.append(case_id)
	var chapters: Array[StringName] = []
	for chapter_id in [in_chapter, chapter_reached]:
		if chapter_id != &"" and not chapters.has(chapter_id):
			chapters.append(chapter_id)
	return {
		"case": cases, "chapter": chapters,
		"occurrence": [after_occurrence] if after_occurrence != &"" else [],
		"place": [at_place] if at_place != &"" else [],
	}


## Parses a predicate object. Returns null (after reporting) when it is malformed.
## Unknown fields are errors, so an unsupported scheduling rule is never silently
## ignored. `label` prefixes messages, e.g. "availability".
static func parse(raw: Variant, label: String, errors: PackedStringArray) -> Availability:
	if not raw is Dictionary:
		errors.append("%s must be an object." % label)
		return null
	var data: Dictionary = raw
	var count := errors.size()
	var predicate := Availability.new()
	ContentChecks.check_known_keys(data, KEYS, label + ".", errors)
	predicate.min_day = _integer(data, "min_day", label, errors, 1, 1)
	predicate.max_day = _integer(data, "max_day", label, errors, 0, 1)
	predicate.min_days_in_chapter = _integer(data, "min_days_in_chapter", label, errors, 0, 1)
	_case_list(data, "required_resolved_cases", label, errors, predicate.required_resolved_cases)
	_case_list(data, "required_open_cases", label, errors, predicate.required_open_cases)
	if data.has("phase"):
		var value: Variant = data["phase"]
		if not (value is String and ProgressState.PHASES.has(StringName(value))):
			errors.append("%s.phase must be one of day, night (found %s)." % [label, ContentChecks.describe(value)])
		else:
			predicate.phase = StringName(value)
	var flags: Variant = data.get("required_flags")
	if flags != null and Effects.check_flags(flags, label + ".required_flags", errors):
		predicate.required_flags = (flags as Dictionary).duplicate()
	for key in ["in_chapter", "chapter_reached"]:
		if data.has(key) and ContentChecks.check_id(data[key], "chapter", "%s.%s" % [label, key], errors):
			predicate.set(key, StringName(data[key]))
	if data.has("at_place") and ContentChecks.check_id(data["at_place"], "loc", label + ".at_place", errors):
		predicate.at_place = StringName(data["at_place"])
	if data.has("after_occurrence"):
		var after: Variant = data["after_occurrence"]
		if not after is Dictionary:
			errors.append("%s.after_occurrence must be an object {id, days}." % label)
		else:
			ContentChecks.check_known_keys(after, PackedStringArray(["id", "days"]), label + ".after_occurrence.", errors)
			if ContentChecks.check_id(after.get("id"), "occurrence", label + ".after_occurrence.id", errors):
				predicate.after_occurrence = StringName(after["id"])
			predicate.after_days = _integer(after, "days", label + ".after_occurrence", errors, 0, 0)
	return predicate if errors.size() == count else null


## The predicate as a dictionary in the schema's field names (for authoring tools and
## tests); `{}` for an empty predicate.
func to_dict() -> Dictionary:
	var out := {}
	if min_day > 1:
		out["min_day"] = min_day
	if max_day > 0:
		out["max_day"] = max_day
	if phase != &"":
		out["phase"] = String(phase)
	if not required_resolved_cases.is_empty():
		out["required_resolved_cases"] = Array(required_resolved_cases).map(func(s: StringName) -> String: return String(s))
	if not required_open_cases.is_empty():
		out["required_open_cases"] = Array(required_open_cases).map(func(s: StringName) -> String: return String(s))
	if not required_flags.is_empty():
		out["required_flags"] = required_flags.duplicate()
	if in_chapter != &"":
		out["in_chapter"] = String(in_chapter)
	if chapter_reached != &"":
		out["chapter_reached"] = String(chapter_reached)
	if min_days_in_chapter > 0:
		out["min_days_in_chapter"] = min_days_in_chapter
	if after_occurrence != &"":
		out["after_occurrence"] = {"id": String(after_occurrence), "days": after_days}
	if at_place != &"":
		out["at_place"] = String(at_place)
	return out


static func _integer(data: Dictionary, key: String, label: String, errors: PackedStringArray,
		default: int, minimum: int) -> int:
	if not data.has(key):
		return default
	var value: Variant = data[key]
	if not (ContentChecks.is_integer(value) and int(value) >= minimum):
		if key == "min_day" and minimum == 1:
			errors.append("%s.min_day must be a positive integer." % label)
		else:
			errors.append("%s.%s must be an integer of at least %d." % [label, key, minimum])
		return default
	return int(value)


static func _case_list(data: Dictionary, key: String, label: String, errors: PackedStringArray,
		into: Array[StringName]) -> void:
	var raw: Variant = data.get(key)
	if raw == null:
		return
	if not raw is Array:
		errors.append("%s.%s must be an array of case IDs." % [label, key])
		return
	for case_id: Variant in raw:
		if ContentChecks.check_id(case_id, "case", "%s.%s entry" % [label, key], errors) \
				and not into.has(StringName(case_id)):
			into.append(StringName(case_id))
