class_name InquiryValidator
extends RefCounted
## Deterministic evaluation of submitted findings against a case's authored
## `evidence_and_location` solutions (docs/schema.md §7). Pure: no scene, no state
## change. The caller applies the consequences of the verdict.
##
## 1. Every submitted reference is checked first. A malformed, unknown or
##    inaccessible page, an unsupported Scripture reference, or a location that is
##    not an accessible map's pin, rejects the whole submission, even when the
##    correct evidence is also present.
## 2. Otherwise each solution is tried in authored order (OR). A solution matches
##    when the submission contains all of its required pages, in any order and
##    alongside any other accessible pages, and names its map and pin (AND).
## 3. No match is an incorrect submission.


enum Outcome { RESOLVED, INCORRECT, REJECTED }


class Verdict:
	extends RefCounted
	var outcome: Outcome = Outcome.INCORRECT
	## Index of the matched solution when RESOLVED, else -1.
	var solution_index := -1
	## Why a REJECTED submission was refused (developer-facing diagnostics).
	var problems: PackedStringArray = []

	func is_resolved() -> bool:
		return outcome == Outcome.RESOLVED


## `evidence` holds the submitted page references (any values, so malformed input
## can be diagnosed). `location` is {} or {"map_id", "pin_id"}. `available` is the
## set of accessible resource IDs.
static func evaluate(inquiry: CaseData, evidence: Array, location: Dictionary,
		content: LibraryLoader.Result, available: Dictionary) -> Verdict:
	var verdict := Verdict.new()
	if inquiry.validation_type != CaseData.EVIDENCE_AND_LOCATION:
		verdict.outcome = Outcome.REJECTED
		verdict.problems.append("validation type \"%s\" is not supported." % inquiry.validation_type)
		return verdict

	var submitted: Dictionary[StringName, bool] = {}
	for reference: Variant in evidence:
		var problem := _evidence_problem(reference, content, available)
		if problem.is_empty():
			submitted[StringName(reference)] = true
		else:
			verdict.problems.append(problem)
	var place := _location_problem(location, content, available)
	if not place.is_empty():
		verdict.problems.append(place)
	if not verdict.problems.is_empty():
		verdict.outcome = Outcome.REJECTED
		return verdict

	for i in inquiry.solutions.size():
		if _matches(inquiry.solutions[i], submitted, location):
			verdict.outcome = Outcome.RESOLVED
			verdict.solution_index = i
			return verdict
	verdict.outcome = Outcome.INCORRECT
	return verdict


static func _evidence_problem(reference: Variant, content: LibraryLoader.Result, available: Dictionary) -> String:
	if not (reference is String or reference is StringName):
		return "evidence %s is not a page ID." % ContentChecks.describe(reference)
	var text := str(reference)
	if text.begins_with("asv_"):
		return "evidence \"%s\" is a Scripture reference; Scripture evidence is not supported in this build." % text
	if not ContentChecks.is_stable_id(text, "page"):
		return "evidence \"%s\" is not a page ID." % text
	var book_id := content.book_of_page(StringName(text))
	if book_id == &"":
		return "evidence \"%s\" is not a page in this archive." % text
	if not available.has(book_id):
		return "evidence \"%s\" is in %s, which is not accessible." % [text, book_id]
	return ""


static func _location_problem(location: Dictionary, content: LibraryLoader.Result, available: Dictionary) -> String:
	if location.is_empty():
		return ""
	var map_id: Variant = location.get("map_id")
	var pin_id: Variant = location.get("pin_id")
	if location.size() != 2 or not ContentChecks.is_stable_id(str(map_id) if map_id != null else null, "map") \
			or not ContentChecks.is_stable_id(str(pin_id) if pin_id != null else null, "loc"):
		return "location %s must be {map_id, pin_id}." % ContentChecks.describe(location)
	var map := content.map(StringName(map_id))
	if map == null:
		return "location map \"%s\" is not in this archive." % map_id
	if map.pin(StringName(pin_id)) == null:
		return "location \"%s\" is not a pin of %s." % [pin_id, map_id]
	if not available.has(map.id):
		return "location map \"%s\" is not accessible." % map_id
	return ""


static func _matches(solution: CaseData.Solution, submitted: Dictionary[StringName, bool], location: Dictionary) -> bool:
	if location.is_empty():
		return false
	if StringName(location["map_id"]) != solution.map_id or StringName(location["pin_id"]) != solution.pin_id:
		return false
	for page_id in solution.required_evidence:
		if not submitted.has(page_id):
			return false
	return true
