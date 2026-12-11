class_name Availability
extends RefCounted
## An availability predicate (docs/schema.md §8), shared by cases and events.
##
## Every present field must hold (AND): the current day is at least `min_day`,
## every case in `required_resolved_cases` is resolved, and every flag in
## `required_flags` has exactly the given value. An empty predicate always holds.
## A record with no predicate at all is represented by null, not by an empty
## Availability: for a case that means "eligible only through an explicit unlock".

const KEYS: PackedStringArray = ["min_day", "required_resolved_cases", "required_flags", "phase"]

var min_day := 1
var required_resolved_cases: Array[StringName] = []
var required_flags: Dictionary = {}
## Build 013: the phase of the day in which the predicate can hold (ProgressState.
## PHASE_DAY or PHASE_NIGHT), or &"" for either. Not monotonic (phases alternate), so
## it is not part of could_have_held().
var phase: StringName = &""


## Whether the predicate holds for these facts.
func holds(progress: ProgressState) -> bool:
	return holds_for(progress.day, progress.resolved_cases, progress.story_flags, progress.phase)


## `phase` &"" means "not known" and matches any predicate's phase; callers that know
## the phase pass it.
func holds_for(day: int, resolved: Array, flags: Dictionary, current_phase: StringName = &"") -> bool:
	if day < min_day:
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


## The monotonic part of the predicate: day and resolved cases only. Days never go
## back and cases never become unresolved, so a record that was once eligible still
## satisfies this; flags can later be overwritten, so they are not included. Used to
## check that saved history is possible.
func could_have_held(day: int, resolved: Array) -> bool:
	if day < min_day:
		return false
	for required in required_resolved_cases:
		if not resolved.has(required):
			return false
	return true


## A readable account of what the predicate requires, for diagnostics.
func describe() -> String:
	var parts: PackedStringArray = []
	if min_day > 1:
		parts.append("day %d" % min_day)
	for required in required_resolved_cases:
		parts.append("%s resolved" % required)
	for flag: Variant in required_flags:
		parts.append("flag %s = %s" % [flag, JSON.stringify(required_flags[flag])])
	if phase != &"":
		parts.append("at %s" % ("night" if phase == ProgressState.PHASE_NIGHT else "daytime"))
	return "always" if parts.is_empty() else ", ".join(parts)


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
	if data.has("min_day"):
		var day: Variant = data["min_day"]
		if not (ContentChecks.is_integer(day) and int(day) >= 1):
			errors.append("%s.min_day must be a positive integer." % label)
		else:
			predicate.min_day = int(day)
	var cases: Variant = data.get("required_resolved_cases")
	if cases != null:
		if not cases is Array:
			errors.append("%s.required_resolved_cases must be an array of case IDs." % label)
		else:
			for case_id: Variant in cases:
				if ContentChecks.check_id(case_id, "case", "%s.required_resolved_cases entry" % label, errors) \
						and not predicate.required_resolved_cases.has(StringName(case_id)):
					predicate.required_resolved_cases.append(StringName(case_id))
	if data.has("phase"):
		var value: Variant = data["phase"]
		if not (value is String and ProgressState.PHASES.has(StringName(value))):
			errors.append("%s.phase must be \"day\" or \"night\"." % label)
		else:
			predicate.phase = StringName(value)
	var flags: Variant = data.get("required_flags")
	if flags != null and Effects.check_flags(flags, label + ".required_flags", errors):
		predicate.required_flags = (flags as Dictionary).duplicate()
	return predicate if errors.size() == count else null
