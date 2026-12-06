class_name CaseLoader
extends RefCounted
## Parses and validates inquiry JSON (docs/schema.md §7, schema_version 1).
##
## Only what this build can actually run is accepted; anything else is reported
## rather than silently ignored:
## - delivery_method "visitor" only;
## - an availability predicate is required (explicit case unlocks do not exist yet),
##   and min_day above 1 is unreachable because there is no day progression;
## - validation type "evidence_and_location" only, whose evidence is book pages
##   (`page_…`). Scripture references (`asv_…`) are diagnosed as unsupported, not
##   treated as verified;
## - on_success effects `unlock_items` and `set_flags`; `unlock_cases` must be empty.
## Unknown fields in these records are errors. References to other content (pages,
## pins, visitors, resources) are checked by LibraryLoader, which has the whole library.

const SUPPORTED_DELIVERY: PackedStringArray = [CaseData.DELIVERY_VISITOR]
const SUPPORTED_VALIDATION: PackedStringArray = [CaseData.EVIDENCE_AND_LOCATION]
const CURRENT_DAY := 1
const TOP_LEVEL_KEYS: PackedStringArray = [
	"schema_version", "id", "title", "visitor_id", "delivery_method", "availability",
	"task_summary", "opening_dialogue", "waiting_dialogue", "validation", "hints",
	"on_success", "on_failure", "provenance", "tags",
]
const AVAILABILITY_KEYS: PackedStringArray = ["min_day", "required_resolved_cases", "required_flags"]
const SOLUTION_KEYS: PackedStringArray = ["required_evidence", "location", "establish_connections"]
const SUCCESS_KEYS: PackedStringArray = ["dialogue", "unlock_items", "unlock_cases", "set_flags"]
const RESOURCE_PREFIXES: PackedStringArray = ["book", "map"]


class Result:
	extends RefCounted
	var inquiry: CaseData
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return inquiry != null and errors.is_empty()


static func load_file(path: String) -> Result:
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(path, errors, "Case")
	return _failure(errors) if data == null else parse_dictionary(data, path)


static func parse_dictionary(data: Dictionary, source: String) -> Result:
	var errors: PackedStringArray = []
	var inquiry := CaseData.new()
	inquiry.source_path = source

	ContentChecks.check_schema_version(data, errors)
	ContentChecks.check_known_keys(data, TOP_LEVEL_KEYS, "", errors)
	if ContentChecks.check_id(data.get("id"), "case", "id", errors):
		inquiry.id = StringName(data["id"])
	if ContentChecks.check_id(data.get("visitor_id"), "char", "visitor_id", errors):
		inquiry.visitor_id = StringName(data["visitor_id"])
	for key: String in ["title", "task_summary", "opening_dialogue"]:
		if ContentChecks.is_non_empty_string(data.get(key)):
			inquiry.set(key, data[key])
		else:
			errors.append("%s must be a non-empty string." % key)
	ContentChecks.check_optional(data, "waiting_dialogue", TYPE_STRING, errors)
	if data.get("waiting_dialogue") is String:
		inquiry.waiting_dialogue = data["waiting_dialogue"]
	ContentChecks.check_optional(data, "provenance", TYPE_DICTIONARY, errors)
	ContentChecks.check_string_array(data.get("tags"), "tags", errors)

	var delivery: Variant = data.get("delivery_method")
	if not (delivery is String and SUPPORTED_DELIVERY.has(delivery)):
		errors.append("delivery_method %s is not supported in this build (supported: %s)." % [
			ContentChecks.describe(delivery), ", ".join(SUPPORTED_DELIVERY)])
	else:
		inquiry.delivery_method = delivery

	_parse_availability(data.get("availability"), inquiry, errors)
	_parse_validation(data.get("validation"), inquiry, errors)
	_parse_hints(data.get("hints"), inquiry, errors)
	_parse_success(data.get("on_success"), inquiry, errors)

	var failure: Variant = data.get("on_failure")
	if not failure is Dictionary:
		errors.append("on_failure must be an object with a dialogue.")
	else:
		ContentChecks.check_known_keys(failure, ["dialogue"], "on_failure.", errors)
		if ContentChecks.is_non_empty_string(failure.get("dialogue")):
			inquiry.failure_dialogue = failure["dialogue"]
		else:
			errors.append("on_failure.dialogue must be a non-empty string.")

	if not errors.is_empty():
		return _failure(ContentChecks.prefixed(source, errors))
	var result := Result.new()
	result.inquiry = inquiry
	return result


static func _parse_availability(raw: Variant, inquiry: CaseData, errors: PackedStringArray) -> void:
	if raw == null:
		errors.append("availability is required: this build has no explicit case unlocks, so a case without a predicate could never be received.")
		return
	if not raw is Dictionary:
		errors.append("availability must be an object.")
		return
	var availability: Dictionary = raw
	ContentChecks.check_known_keys(availability, AVAILABILITY_KEYS, "availability.", errors)
	if availability.has("min_day"):
		var day: Variant = availability["min_day"]
		if not (ContentChecks.is_integer(day) and int(day) >= 1):
			errors.append("availability.min_day must be a positive integer.")
		elif int(day) > CURRENT_DAY:
			errors.append("availability.min_day %d cannot be reached: this build has no day progression (every session is day %d)." % [
				int(day), CURRENT_DAY])
		else:
			inquiry.min_day = int(day)
	var cases: Variant = availability.get("required_resolved_cases")
	if cases != null:
		if not cases is Array:
			errors.append("availability.required_resolved_cases must be an array of case IDs.")
		else:
			for case_id: Variant in cases:
				if ContentChecks.check_id(case_id, "case", "availability.required_resolved_cases entry", errors):
					inquiry.required_resolved_cases.append(StringName(case_id))
	var flags: Variant = availability.get("required_flags")
	if flags != null:
		if _check_flags(flags, "availability.required_flags", errors):
			inquiry.required_flags = (flags as Dictionary).duplicate()


static func _parse_validation(raw: Variant, inquiry: CaseData, errors: PackedStringArray) -> void:
	if not raw is Dictionary:
		errors.append("validation must be an object.")
		return
	var validation: Dictionary = raw
	var type: Variant = validation.get("type")
	if not (type is String and SUPPORTED_VALIDATION.has(type)):
		errors.append("validation.type %s is not supported in this build (supported: %s)." % [
			ContentChecks.describe(type), ", ".join(SUPPORTED_VALIDATION)])
		return
	inquiry.validation_type = type
	ContentChecks.check_known_keys(validation, ["type", "solutions"], "validation.", errors)
	var solutions: Variant = validation.get("solutions")
	if not (solutions is Array and not solutions.is_empty()):
		errors.append("validation.solutions must be a non-empty array.")
		return
	for i in (solutions as Array).size():
		var solution := _parse_solution(solutions[i], "validation.solutions[%d]" % i, errors)
		if solution:
			inquiry.solutions.append(solution)


static func _parse_solution(raw: Variant, where: String, errors: PackedStringArray) -> CaseData.Solution:
	if not raw is Dictionary:
		errors.append("%s must be an object." % where)
		return null
	var data: Dictionary = raw
	var solution := CaseData.Solution.new()
	var count := errors.size()
	ContentChecks.check_known_keys(data, SOLUTION_KEYS, where + ".", errors)

	var evidence: Variant = data.get("required_evidence")
	if not (evidence is Array and not evidence.is_empty()):
		errors.append("%s.required_evidence must be a non-empty array of page IDs." % where)
	else:
		for reference: Variant in evidence:
			if reference is String and (reference as String).begins_with("asv_"):
				errors.append("%s.required_evidence \"%s\": Scripture evidence is not supported in this build; only book pages (page_…) can be required." % [
					where, reference])
			elif not ContentChecks.is_stable_id(reference, "page"):
				errors.append("%s.required_evidence entry %s must be a page ID (page_…)." % [
					where, ContentChecks.describe(reference)])
			elif solution.required_evidence.has(StringName(reference)):
				errors.append("%s.required_evidence lists \"%s\" twice." % [where, reference])
			else:
				solution.required_evidence.append(StringName(reference))

	var location: Variant = data.get("location")
	if not location is Dictionary:
		errors.append("%s.location must be an object with map_id and pin_id (evidence_and_location needs a place)." % where)
	else:
		ContentChecks.check_known_keys(location, ["map_id", "pin_id"], where + ".location.", errors)
		if ContentChecks.check_id(location.get("map_id"), "map", where + ".location.map_id", errors):
			solution.map_id = StringName(location["map_id"])
		if ContentChecks.check_id(location.get("pin_id"), "loc", where + ".location.pin_id", errors):
			solution.pin_id = StringName(location["pin_id"])

	var connections: Variant = data.get("establish_connections")
	if connections != null:
		if not connections is Array:
			errors.append("%s.establish_connections must be an array of connection IDs." % where)
		else:
			for connection: Variant in connections:
				if ContentChecks.check_id(connection, "connection", where + ".establish_connections entry", errors) \
						and not solution.establish_connections.has(StringName(connection)):
					solution.establish_connections.append(StringName(connection))
	return solution if errors.size() == count else null


static func _parse_hints(raw: Variant, inquiry: CaseData, errors: PackedStringArray) -> void:
	if raw == null:
		return
	if not raw is Array:
		errors.append("hints must be an array of {tier, text} objects.")
		return
	var by_tier: Dictionary[int, String] = {}
	for i in (raw as Array).size():
		var where := "hints[%d]" % i
		var hint: Variant = raw[i]
		if not hint is Dictionary:
			errors.append("%s must be an object." % where)
			continue
		ContentChecks.check_known_keys(hint, ["tier", "text"], where + ".", errors)
		var tier: Variant = hint.get("tier")
		if not (ContentChecks.is_integer(tier) and int(tier) >= 1):
			errors.append("%s.tier must be a positive integer." % where)
		elif by_tier.has(int(tier)):
			errors.append("%s.tier %d is duplicated." % [where, int(tier)])
		elif not ContentChecks.is_non_empty_string(hint.get("text")):
			errors.append("%s.text must be a non-empty string." % where)
		else:
			by_tier[int(tier)] = hint["text"]
	var tiers := by_tier.keys()
	tiers.sort()
	for tier: int in tiers:
		inquiry.hints.append(by_tier[tier])


static func _parse_success(raw: Variant, inquiry: CaseData, errors: PackedStringArray) -> void:
	if not raw is Dictionary:
		errors.append("on_success must be an object with a dialogue.")
		return
	var success: Dictionary = raw
	ContentChecks.check_known_keys(success, SUCCESS_KEYS, "on_success.", errors)
	if ContentChecks.is_non_empty_string(success.get("dialogue")):
		inquiry.success_dialogue = success["dialogue"]
	else:
		errors.append("on_success.dialogue must be a non-empty string.")
	var items: Variant = success.get("unlock_items")
	if items != null:
		if not items is Array:
			errors.append("on_success.unlock_items must be an array of resource IDs.")
		else:
			for item: Variant in items:
				if not ContentChecks.is_stable_id_of(item, RESOURCE_PREFIXES):
					errors.append("on_success.unlock_items entry %s must be a book_ or map_ ID." % ContentChecks.describe(item))
				elif not inquiry.unlock_items.has(StringName(item)):
					inquiry.unlock_items.append(StringName(item))
	var cases: Variant = success.get("unlock_cases")
	if cases != null and not (cases is Array and cases.is_empty()):
		errors.append("on_success.unlock_cases is not supported in this build (no case unlocking yet); it must be absent or empty.")
	var flags: Variant = success.get("set_flags")
	if flags != null and _check_flags(flags, "on_success.set_flags", errors):
		inquiry.set_flags = (flags as Dictionary).duplicate()


static func _check_flags(flags: Variant, label: String, errors: PackedStringArray) -> bool:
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


static func _failure(messages: PackedStringArray) -> Result:
	var result := Result.new()
	result.errors = messages
	return result
