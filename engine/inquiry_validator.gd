class_name InquiryValidator
extends RefCounted
## Deterministic evaluation of submitted findings against a case's authored solutions
## (docs/schema.md §7): `evidence_and_location` (evidence and a place on a map) or
## `identification` (evidence only). Pure: no scene, no state change. The caller
## applies the consequences of the verdict.
##
## Evidence is book pages (stable page IDs), artifact views (stable view IDs) and
## Scripture passages (canonical references, schema §2), freely mixed.
##
## 1. Every submitted reference is checked first. A malformed, unknown or
##    inaccessible page or view; a malformed, reversed, cross-chapter or nonexistent
##    Scripture reference, or one whose Bible is not accessible; or, when the
##    player's facts are given, a page or view never looked at or a passage in a
##    chapter never read; or a location that is not an accessible map's pin, rejects
##    the whole submission, even when the correct evidence is also present.
## 2. An identification that includes any of the case's competing evidence (another
##    identification's page or view) is incorrect: it names a rival answer as well.
## 3. Otherwise each solution is tried in authored order (OR). A solution matches
##    when the submission contains all of its required pages and views, covers every
##    verse of each required passage, and, for evidence_and_location, names its map
##    and pin (AND). Coverage is by constituent verses: submitted passages are pooled,
##    so a broader passage, or several passages together, satisfy a narrower
##    requirement. Order and other accessible evidence do not matter; a place in an
##    identification's findings is harmless extra (it is still checked in step 1).
## 4. No match is an incorrect submission.


enum Outcome { RESOLVED, INCORRECT, REJECTED }


class Verdict:
	extends RefCounted
	var outcome: Outcome = Outcome.INCORRECT
	## Index of the matched solution when RESOLVED, else -1.
	var solution_index := -1
	## Why a REJECTED submission was refused (developer-facing diagnostics).
	var problems: PackedStringArray = []
	## Competing evidence that made an identification incorrect (developer-facing).
	var competing: Array[StringName] = []

	func is_resolved() -> bool:
		return outcome == Outcome.RESOLVED


## `evidence` holds the submitted references (any values, so malformed input can be
## diagnosed). `location` is {} or {"map_id", "pin_id"}. `available` is the set of
## accessible resource IDs. `facts`, when given, is the player's progress: then every
## page must have been viewed and every passage must lie in a chapter the player read.
static func evaluate(inquiry: CaseData, evidence: Array, location: Dictionary,
		content: LibraryLoader.Result, available: Dictionary, facts: ProgressState = null) -> Verdict:
	var verdict := Verdict.new()
	if inquiry.validation_type not in [CaseData.EVIDENCE_AND_LOCATION, CaseData.IDENTIFICATION]:
		verdict.outcome = Outcome.REJECTED
		verdict.problems.append("validation type \"%s\" is not supported." % inquiry.validation_type)
		return verdict

	var pages: Dictionary[StringName, bool] = {}
	var verses: Dictionary[StringName, bool] = {}
	for reference: Variant in evidence:
		var problem := ""
		if ScriptureCorpus.is_reference(reference):
			problem = _passage_problem(reference, content, available, facts, verses)
		elif (reference is String or reference is StringName) and str(reference).begins_with("view_"):
			problem = _view_problem(reference, content, available, facts)
			if problem.is_empty():
				pages[StringName(reference)] = true
		else:
			problem = _page_problem(reference, content, available, facts)
			if problem.is_empty():
				pages[StringName(reference)] = true
		if not problem.is_empty():
			verdict.problems.append(problem)
	var place := _location_problem(location, content, available)
	if not place.is_empty():
		verdict.problems.append(place)
	if not verdict.problems.is_empty():
		verdict.outcome = Outcome.REJECTED
		return verdict

	for competing in inquiry.competing_evidence:
		if pages.has(competing):
			verdict.competing.append(competing)
	if not verdict.competing.is_empty():
		verdict.outcome = Outcome.INCORRECT
		return verdict

	for i in inquiry.solutions.size():
		if _matches(inquiry.solutions[i], inquiry.needs_location(), pages, verses, location, content):
			verdict.outcome = Outcome.RESOLVED
			verdict.solution_index = i
			return verdict
	verdict.outcome = Outcome.INCORRECT
	return verdict


static func _page_problem(reference: Variant, content: LibraryLoader.Result, available: Dictionary, facts: ProgressState) -> String:
	if not (reference is String or reference is StringName):
		return "evidence %s is not a page ID or Scripture reference." % ContentChecks.describe(reference)
	var text := str(reference)
	if not ContentChecks.is_stable_id(text, "page"):
		return "evidence \"%s\" is not a page ID or Scripture reference." % text
	var book_id := content.book_of_page(StringName(text))
	if book_id == &"":
		return "evidence \"%s\" is not a page in this archive." % text
	if not available.has(book_id):
		return "evidence \"%s\" is in %s, which is not accessible." % [text, book_id]
	if facts and not facts.encountered_evidence.has(StringName(text)):
		return "evidence \"%s\" was never viewed." % text
	return ""


static func _view_problem(reference: Variant, content: LibraryLoader.Result, available: Dictionary, facts: ProgressState) -> String:
	var text := str(reference)
	if not ContentChecks.is_stable_id(text, "view"):
		return "evidence \"%s\" is not a view ID." % text
	var artifact_id := content.artifact_of_view(StringName(text))
	if artifact_id == &"":
		return "evidence \"%s\" is not a view of an artifact in this archive." % text
	if not available.has(artifact_id):
		return "evidence \"%s\" is a view of %s, which is not accessible." % [text, artifact_id]
	if facts and not facts.encountered_evidence.has(StringName(text)):
		return "evidence \"%s\" was never looked at." % text
	return ""


## Checks a Scripture reference; when it is valid, adds its verses to `verses`.
static func _passage_problem(reference: Variant, content: LibraryLoader.Result, available: Dictionary,
		facts: ProgressState, verses: Dictionary[StringName, bool]) -> String:
	var corpus := content.scripture()
	if corpus == null:
		return "evidence \"%s\" is Scripture, but this archive has no Bible." % reference
	var passage := corpus.resolve(reference)
	if not passage.is_valid():
		return "evidence " + passage.problem
	if not available.has(content.scripture_volume_id):
		return "evidence \"%s\" is in %s, which is not accessible." % [reference, content.scripture_volume_id]
	if facts and not facts.encountered_scripture.has(passage.chapter_id()):
		return "evidence \"%s\" is in %s, which was never read." % [reference, corpus.chapter_label(passage.book.key, passage.chapter)]
	for verse_id in passage.verse_ids():
		verses[verse_id] = true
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


## `pages` holds the submitted page and view IDs.
static func _matches(solution: CaseData.Solution, needs_location: bool, pages: Dictionary[StringName, bool],
		verses: Dictionary[StringName, bool], location: Dictionary, content: LibraryLoader.Result) -> bool:
	if needs_location:
		if location.is_empty():
			return false
		if StringName(location["map_id"]) != solution.map_id or StringName(location["pin_id"]) != solution.pin_id:
			return false
	for evidence_id in solution.required_evidence:
		if ScriptureCorpus.is_reference(evidence_id):
			var corpus := content.scripture()
			var required := corpus.resolve(evidence_id) if corpus else null
			if required == null or not required.is_valid():
				return false
			for verse_id in required.verse_ids():
				if not verses.has(verse_id):
					return false
		elif not pages.has(evidence_id):
			return false
	return true
