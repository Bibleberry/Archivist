class_name StudioConditions
extends RefCounted
## Reading and describing conditions: the game's availability predicate (schema §8:
## `min_day`, `phase`, `required_resolved_cases`, `required_flags`, all of which must
## hold) plus the studio's provisional fields (StudioSchema.PROVISIONAL_CONDITION_KEYS).
##
## `holds` mirrors Availability.holds_for for the accepted fields exactly; the
## provisional fields follow Build 015's story conditions where it defines one. Used
## only by the studio's own preview: the game decides for itself.

const PHASE_ORDER := {"day": 0, "night": 1}


## Facts a condition is evaluated against (StudioExplorer.State provides them).
class Facts:
	extends RefCounted
	var day := 1
	var phase := "day"
	var resolved: Array = []
	var received: Array = []
	var flags: Dictionary = {}
	## occurrence id -> day it happened
	var happened: Dictionary = {}
	## chapter ids entered so far, and the current one
	var current_chapter := ""
	## "action:target" -> day performed
	var actions: Dictionary = {}


static func holds(condition: Variant, facts: Facts) -> bool:
	if condition == null:
		return false
	if not condition is Dictionary:
		return false
	var c: Dictionary = condition
	if c.get("min_day") is int and facts.day < int(c["min_day"]):
		return false
	if c.get("max_day") is int and facts.day > int(c["max_day"]):
		return false
	if c.get("phase") is String and c["phase"] != facts.phase:
		return false
	for case_id: Variant in _list(c.get("required_resolved_cases")):
		if not facts.resolved.has(case_id):
			return false
	for case_id: Variant in _list(c.get("required_open_cases")):
		if not facts.received.has(case_id) or facts.resolved.has(case_id):
			return false
	var flags: Variant = c.get("required_flags")
	if flags is Dictionary:
		for flag: Variant in flags:
			if not facts.flags.has(flag) or not _same(facts.flags[flag], flags[flag]):
				return false
	var after: Variant = c.get("after_occurrence")
	if after is Dictionary:
		var other := str(after.get("id", ""))
		if not facts.happened.has(other):
			return false
		if facts.day < int(facts.happened[other]) + int(after.get("days", 0)):
			return false
	if c.get("in_chapter") is String and facts.current_chapter != c["in_chapter"]:
		return false
	if c.get("at_place") is String and not facts.actions.has("visit:" + str(c["at_place"])):
		return false
	var action: Variant = c.get("after_action")
	if action is Dictionary and not facts.actions.has(action_key(action)):
		return false
	return true


static func action_key(action: Dictionary) -> String:
	return "%s:%s" % [str(action.get("action", "")), str(action.get("target", ""))]


## JSON numbers: 1 and 1.0 are the same value.
static func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return float(a) == float(b)
	return typeof(a) == typeof(b) and a == b


static func _list(value: Variant) -> Array:
	return value if value is Array else []


## A plain account for the author ("day 3 or later, at night, after Kell's Crossing is
## resolved"). `name_of` turns an ID into a readable name.
static func describe(condition: Variant, name_of: Callable = Callable()) -> String:
	if condition == null:
		return "only when another item unlocks it"
	if not condition is Dictionary:
		return "(not a condition)"
	var c: Dictionary = condition
	var n := func(id: Variant) -> String:
		return str(name_of.call(str(id))) if name_of.is_valid() else str(id)
	var parts: PackedStringArray = []
	if c.get("min_day") is int and int(c["min_day"]) > 1:
		parts.append("from day %d" % int(c["min_day"]))
	if c.get("max_day") is int:
		parts.append("until day %d" % int(c["max_day"]))
	if c.get("phase") == "night":
		parts.append("at night")
	elif c.get("phase") == "day":
		parts.append("in daytime")
	for case_id: Variant in _list(c.get("required_resolved_cases")):
		parts.append("after “%s” is resolved" % n.call(case_id))
	for case_id: Variant in _list(c.get("required_open_cases")):
		parts.append("while “%s” is open" % n.call(case_id))
	var flags: Variant = c.get("required_flags")
	if flags is Dictionary:
		for flag: Variant in flags:
			parts.append("when %s = %s" % [flag, JSON.stringify(flags[flag])])
	var after: Variant = c.get("after_occurrence")
	if after is Dictionary:
		var days := int(after.get("days", 0))
		parts.append("%s after “%s”" % ["%d day%s" % [days, "" if days == 1 else "s"] if days > 0 else "right", n.call(after.get("id", ""))])
	if c.get("in_chapter") is String:
		parts.append("during “%s”" % n.call(c["in_chapter"]))
	if c.get("at_place") is String:
		parts.append("when the player is at %s" % n.call(c["at_place"]))
	var action: Variant = c.get("after_action")
	if action is Dictionary:
		parts.append("after the player %s %s" % [_action_verb(str(action.get("action", ""))), n.call(action.get("target", ""))])
	return "at once" if parts.is_empty() else ", ".join(parts)


static func _action_verb(action: String) -> String:
	match action:
		"read_page":
			return "reads"
		"look_at_view":
			return "looks at"
		"inspect_pin":
			return "inspects"
		"open_drawer":
			return "opens"
	return action


## Whether the condition depends on facts beyond the calendar (day and phase): such an
## item is conditional, not scheduled.
static func is_conditional(condition: Variant) -> bool:
	if not condition is Dictionary:
		return true
	for key: Variant in condition:
		if not (str(key) in ["min_day", "phase", "max_day"]):
			if condition[key] is Array and (condition[key] as Array).is_empty():
				continue
			if condition[key] is Dictionary and (condition[key] as Dictionary).is_empty():
				continue
			return true
	return false


## Every ID a condition names, with how: [[id, "resolved"|"open"|"after"|"chapter"|"place"|"action"]].
static func references(condition: Variant) -> Array:
	var found: Array = []
	if not condition is Dictionary:
		return found
	var c: Dictionary = condition
	for case_id: Variant in _list(c.get("required_resolved_cases")):
		found.append([str(case_id), "resolved"])
	for case_id: Variant in _list(c.get("required_open_cases")):
		found.append([str(case_id), "open"])
	if c.get("after_occurrence") is Dictionary:
		found.append([str(c["after_occurrence"].get("id", "")), "after"])
	if c.get("in_chapter") is String:
		found.append([str(c["in_chapter"]), "chapter"])
	if c.get("at_place") is String:
		found.append([str(c["at_place"]), "place"])
	if c.get("after_action") is Dictionary:
		found.append([str(c["after_action"].get("target", "")), "action"])
	return found
