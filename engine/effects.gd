class_name Effects
extends RefCounted
## The effect vocabulary shared by a case's `on_success` and an event's `effects`
## (docs/schema.md §8). Applied once, by GameSession, as part of one transition:
## - `unlock_items`: books, maps or artifacts that become available (never
##   unavailable again); an artifact arrives in the specimen cabinet;
## - `unlock_cases`: cases that become eligible. Eligibility is not receipt: a
##   visitor case still has to be received at the door;
## - `set_flags`: story flag values (boolean, number or string).

const KEYS: PackedStringArray = ["unlock_items", "unlock_cases", "set_flags"]
const RESOURCE_PREFIXES: PackedStringArray = ["book", "map", "artifact"]

var unlock_items: Array[StringName] = []
var unlock_cases: Array[StringName] = []
var set_flags: Dictionary = {}


func is_empty() -> bool:
	return unlock_items.is_empty() and unlock_cases.is_empty() and set_flags.is_empty()


## Reads the effect keys of `data` (other keys are the caller's to check). Appends
## errors for malformed values; returns the effects parsed so far either way.
static func parse(data: Dictionary, label: String, errors: PackedStringArray) -> Effects:
	var effects := Effects.new()
	var items: Variant = data.get("unlock_items")
	if items != null:
		if not items is Array:
			errors.append("%s.unlock_items must be an array of resource IDs." % label)
		else:
			for item: Variant in items:
				if not ContentChecks.is_stable_id_of(item, RESOURCE_PREFIXES):
					errors.append("%s.unlock_items entry %s must be a book_, map_ or artifact_ ID." % [label, ContentChecks.describe(item)])
				elif not effects.unlock_items.has(StringName(item)):
					effects.unlock_items.append(StringName(item))
	var cases: Variant = data.get("unlock_cases")
	if cases != null:
		if not cases is Array:
			errors.append("%s.unlock_cases must be an array of case IDs." % label)
		else:
			for case_id: Variant in cases:
				if ContentChecks.check_id(case_id, "case", "%s.unlock_cases entry" % label, errors) \
						and not effects.unlock_cases.has(StringName(case_id)):
					effects.unlock_cases.append(StringName(case_id))
	var flags: Variant = data.get("set_flags")
	if flags != null and check_flags(flags, label + ".set_flags", errors):
		effects.set_flags = (flags as Dictionary).duplicate()
	return effects


static func check_flags(flags: Variant, label: String, errors: PackedStringArray) -> bool:
	if not flags is Dictionary:
		errors.append("%s must be an object of flag names to values." % label)
		return false
	var valid := true
	for name: Variant in flags:
		if not ContentChecks.is_snake_case(name):
			errors.append("%s: flag name %s must be lowercase snake_case." % [label, ContentChecks.describe(name)])
			valid = false
		elif not ContentChecks.is_flag_value(flags[name]):
			errors.append("%s.%s must be a boolean, number or string." % [label, name])
			valid = false
	return valid
