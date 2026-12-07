class_name CaseLoader
extends RefCounted
## Parses and validates inquiry JSON (docs/schema.md §7, schema_version 1).
##
## Only what this build can actually run is accepted; anything else is reported
## rather than silently ignored:
## - delivery_method "visitor" only;
## - an optional availability predicate (Availability: min_day,
##   required_resolved_cases, required_flags). Without one, the case is eligible
##   only when an explicit `unlock_cases` effect names it; LibraryLoader reports a
##   case that nothing can make eligible;
## - validation type "evidence_and_location" (evidence and a place on a map) or
##   "identification" (evidence only, plus optional `competing_evidence`: pages and
##   views of rival identifications, none of which may appear in a solution). Evidence
##   is book pages (`page_…`), artifact views (`view_…`) and canonical Scripture
##   passages (`asv_…`, schema §2). A passage is checked for form here and against the
##   library's Bible by LibraryLoader;
## - on_success: `dialogue` plus the shared effect vocabulary (Effects:
##   unlock_items, unlock_cases, set_flags).
## Unknown fields in these records are errors. References to other content (pages,
## pins, visitors, resources) are checked by LibraryLoader, which has the whole library.

const SUPPORTED_DELIVERY: PackedStringArray = [CaseData.DELIVERY_VISITOR]
const SUPPORTED_VALIDATION: PackedStringArray = [CaseData.EVIDENCE_AND_LOCATION, CaseData.IDENTIFICATION]
const TOP_LEVEL_KEYS: PackedStringArray = [
	"schema_version", "id", "title", "visitor_id", "delivery_method", "availability",
	"task_summary", "opening_dialogue", "doorway_dialogue", "waiting_dialogue", "validation", "hints",
	"on_success", "on_failure", "provenance", "tags",
]
const SOLUTION_KEYS: PackedStringArray = ["required_evidence", "location", "establish_connections"]
const SUCCESS_KEYS: PackedStringArray = ["dialogue", "unlock_items", "unlock_cases", "set_flags"]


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
	for key: String in ["doorway_dialogue", "waiting_dialogue"]:
		ContentChecks.check_optional(data, key, TYPE_STRING, errors)
		if data.get(key) is String:
			inquiry.set(key, data[key])
	ContentChecks.check_optional(data, "provenance", TYPE_DICTIONARY, errors)
	ContentChecks.check_string_array(data.get("tags"), "tags", errors)

	var delivery: Variant = data.get("delivery_method")
	if not (delivery is String and SUPPORTED_DELIVERY.has(delivery)):
		errors.append("delivery_method %s is not supported in this build (supported: %s)." % [
			ContentChecks.describe(delivery), ", ".join(SUPPORTED_DELIVERY)])
	else:
		inquiry.delivery_method = delivery

	_parse_availability(data, inquiry, errors)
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


static func _parse_availability(data: Dictionary, inquiry: CaseData, errors: PackedStringArray) -> void:
	# Absent means "explicit unlock only"; null is treated the same way.
	if data.get("availability") == null:
		return
	inquiry.availability = Availability.parse(data["availability"], "availability", errors)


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
	var keys: PackedStringArray = ["type", "solutions"]
	if inquiry.validation_type == CaseData.IDENTIFICATION:
		keys.append("competing_evidence")
	ContentChecks.check_known_keys(validation, keys, "validation.", errors)
	var solutions: Variant = validation.get("solutions")
	if not (solutions is Array and not solutions.is_empty()):
		errors.append("validation.solutions must be a non-empty array.")
		return
	for i in (solutions as Array).size():
		var solution := _parse_solution(solutions[i], "validation.solutions[%d]" % i, inquiry.needs_location(), errors)
		if solution:
			inquiry.solutions.append(solution)
	_parse_competing(validation.get("competing_evidence"), inquiry, errors)


## Pages and views that each stand for a rival identification. Scripture is not
## supported here in this build.
static func _parse_competing(raw: Variant, inquiry: CaseData, errors: PackedStringArray) -> void:
	if raw == null:
		return
	if not (raw is Array and not raw.is_empty()):
		errors.append("validation.competing_evidence must be a non-empty array of page and view IDs (or be omitted).")
		return
	for reference: Variant in raw:
		if not ContentChecks.is_stable_id_of(reference, ["page", "view"]):
			errors.append("validation.competing_evidence entry %s must be a page ID (page_…) or an artifact view ID (view_…)." % ContentChecks.describe(reference))
		elif inquiry.competing_evidence.has(StringName(reference)):
			errors.append("validation.competing_evidence lists \"%s\" twice." % reference)
		else:
			for solution in inquiry.solutions:
				if solution.required_evidence.has(StringName(reference)):
					errors.append("validation.competing_evidence \"%s\" is required by a solution; evidence cannot both support and compete with the answer." % reference)
					break
			inquiry.competing_evidence.append(StringName(reference))


static func _parse_solution(raw: Variant, where: String, needs_location: bool, errors: PackedStringArray) -> CaseData.Solution:
	if not raw is Dictionary:
		errors.append("%s must be an object." % where)
		return null
	var data: Dictionary = raw
	var solution := CaseData.Solution.new()
	var count := errors.size()
	ContentChecks.check_known_keys(data, SOLUTION_KEYS, where + ".", errors)

	var evidence: Variant = data.get("required_evidence")
	if not (evidence is Array and not evidence.is_empty()):
		errors.append("%s.required_evidence must be a non-empty array of page IDs, view IDs and Scripture references." % where)
	else:
		for reference: Variant in evidence:
			if ScriptureCorpus.is_reference(reference) and not ScriptureCorpus.has_reference_form(reference):
				errors.append("%s.required_evidence \"%s\" is not a canonical Scripture reference (asv_{book}_{chapter}_{verse} or asv_{book}_{chapter}_{first}-{last})." % [
					where, reference])
			elif not (ContentChecks.is_stable_id_of(reference, ["page", "view"]) or ScriptureCorpus.has_reference_form(reference)):
				errors.append("%s.required_evidence entry %s must be a page ID (page_…), an artifact view ID (view_…) or a Scripture reference (asv_…)." % [
					where, ContentChecks.describe(reference)])
			elif solution.required_evidence.has(StringName(reference)):
				errors.append("%s.required_evidence lists \"%s\" twice." % [where, reference])
			else:
				solution.required_evidence.append(StringName(reference))

	var location: Variant = data.get("location")
	if not needs_location:
		if data.has("location"):
			errors.append("%s.location: an identification is shown by its evidence alone, with no place on a map; omit location." % where)
	elif not location is Dictionary:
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
	inquiry.effects = Effects.parse(success, "on_success", errors)
	if inquiry.id != &"" and inquiry.effects.unlock_cases.has(inquiry.id):
		errors.append("on_success.unlock_cases names the case itself; a resolved case cannot become eligible again.")


static func _failure(messages: PackedStringArray) -> Result:
	var result := Result.new()
	result.errors = messages
	return result
