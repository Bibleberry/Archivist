class_name StudioValidator
extends RefCounted
## Author-facing checks of a workspace, in four strengths:
##
## - error: a proven problem. Malformed or duplicate IDs, missing references, fields the
##   game would refuse, and items that can never happen whatever the player does (shown
##   by the structural fixed point in StudioGraph, which ignores the calendar and so only
##   over-estimates what is possible), including groups that wait on each other with no
##   independent way in (cycles). An error blocks the export of that item.
## - warning: uncertain. Something the studio's preview did not see happen within its
##   limits, an order that depends on list position, an item that can happen before the
##   chapter it is filed under. Worth a look; not proof.
## - pending: uses a capability accepted main does not have yet (chapters, relative
##   delays, place and action triggers, calls and encounters, story presentations). Kept
##   in the workspace and the preview, never exported.
## - info: a remark.
##
## None of this says a puzzle is fair or good, or that a nonlinear campaign is reachable
## in full; the game's own loaders and ProgressionCheck (Check in game) are the authority
## for what is exported.

class Diagnostic:
	extends RefCounted
	var severity := "error"
	var code := ""
	var record_id := ""
	var field := ""
	var message := ""
	## "studio" or "game" (from the bridge)
	var source := "studio"

	func to_dict() -> Dictionary:
		return {"severity": severity, "code": code, "record": record_id, "field": field, "message": message, "source": source}


class Report:
	extends RefCounted
	var diagnostics: Array[Diagnostic] = []
	var campaign: StudioCampaign
	var graph: StudioGraph
	var explorer: StudioExplorer
	var possible: Dictionary = {}

	func count(severity: String) -> int:
		var n := 0
		for d in diagnostics:
			if d.severity == severity:
				n += 1
		return n

	func for_record(id: String) -> Array[Diagnostic]:
		var found: Array[Diagnostic] = []
		for d in diagnostics:
			if d.record_id == id:
				found.append(d)
		return found

	func has_code(code: String, record_id := "") -> bool:
		for d in diagnostics:
			if d.code == code and (record_id.is_empty() or d.record_id == record_id):
				return true
		return false

	func blocking(record_id: String) -> bool:
		for d in diagnostics:
			if d.record_id == record_id and d.severity == "error":
				return true
		return false


const SEVERITY_ORDER := {"error": 0, "warning": 1, "pending": 2, "info": 3}

var workspace: StudioWorkspace
var catalog: StudioCatalog
var report := Report.new()
var _scripture_form := RegEx.create_from_string("^asv_([a-z0-9]+)_([1-9][0-9]*)_([1-9][0-9]*)(-([1-9][0-9]*))?$")
var _colour := RegEx.create_from_string("^#[0-9a-fA-F]{6}$")


static func run(source_workspace: StudioWorkspace, source_catalog: StudioCatalog) -> Report:
	var validator := StudioValidator.new()
	validator.workspace = source_workspace
	validator.catalog = source_catalog
	validator._run()
	return validator.report


func _add(severity: String, code: String, record_id: String, field: String, message: String) -> void:
	var d := Diagnostic.new()
	d.severity = severity
	d.code = code
	d.record_id = record_id
	d.field = field
	d.message = message
	report.diagnostics.append(d)


func name_of(id: String) -> String:
	var record := workspace.find(id)
	if record:
		return record.display_name()
	var item := catalog.entry(id) if catalog else null
	return item.label if item else id


func _run() -> void:
	report.campaign = StudioCampaign.build(workspace, catalog)
	report.graph = StudioGraph.build(report.campaign)
	_check_identity()
	for record in workspace.records:
		_check_unknown(record)
		match record.kind:
			StudioSchema.KIND_EVENT:
				_check_event(record)
			StudioSchema.KIND_CASE:
				_check_case(record)
			StudioSchema.KIND_CHARACTER:
				_check_character(record)
			StudioSchema.KIND_LETTER:
				_check_letter(record)
			StudioSchema.KIND_INTERLUDE:
				_check_interlude(record)
			StudioSchema.KIND_CHAPTER:
				_check_chapter(record)
			StudioSchema.KIND_CONVERSATION:
				_check_conversation(record)
		if not record.chapter.is_empty():
			var chapter := workspace.find(record.chapter)
			if chapter == null or chapter.kind != StudioSchema.KIND_CHAPTER:
				_add("error", "missing_reference", record.id, "chapter", "Filed under chapter %s, which is not a chapter in this workspace." % record.chapter)
	_check_reachability()
	report.diagnostics.sort_custom(func(a: Diagnostic, b: Diagnostic) -> bool:
		return SEVERITY_ORDER[a.severity] < SEVERITY_ORDER[b.severity])


# --- Identity ----------------------------------------------------------------------------

func _check_identity() -> void:
	var seen: Dictionary[String, String] = {}
	var claim := func(id: String, owner: String, what: String) -> void:
		if seen.has(id):
			_add("error", "duplicate_id", owner, "id", "The ID %s is used twice in this workspace (%s and %s). IDs identify things in saves and evidence and must be unique." % [id, seen[id], what])
		else:
			seen[id] = what
			if catalog and catalog.has(id):
				_add("error", "duplicate_id", owner, "id", "The ID %s is already used by the game's %s “%s”. Link to it instead of redefining it, or choose another ID." % [id, catalog.entry(id).kind, catalog.entry(id).label])
	for record in workspace.records:
		var prefix := StudioSchema.prefix_of(record.kind)
		if not StudioIds.is_stable_id(record.id, prefix):
			_add("error", "malformed_id", record.id, "id", "“%s” is not a valid %s ID: it must be lowercase snake_case starting with \"%s_\"." % [record.id, StudioSchema.KIND_LABEL[record.kind].to_lower(), prefix])
		claim.call(record.id, record.id, "%s “%s”" % [StudioSchema.KIND_LABEL[record.kind].to_lower(), record.display_name()])
		if record.kind == StudioSchema.KIND_LETTER:
			var pages: Variant = record.data.get("pages")
			if pages is Array:
				for page: Variant in pages:
					if page is Dictionary and page.get("id") is String:
						var page_id: String = page["id"]
						if not StudioIds.is_stable_id(page_id, "page"):
							_add("error", "malformed_id", record.id, "pages", "Page ID “%s” must be lowercase snake_case starting with \"page_\"." % page_id)
						claim.call(page_id, record.id, "a page of “%s”" % record.display_name())


func _check_unknown(record: StudioRecord) -> void:
	for key: Variant in record.unknown:
		_add("error", "unsupported_field", record.id, str(key), "The field “%s” is not understood by this Story Studio. It is kept unchanged in the workspace, but the item cannot be exported until it is removed." % key)
	var allowed := _allowed_data_keys(record.kind)
	if allowed.is_empty():
		return
	for key: Variant in record.data:
		if not allowed.has(str(key)):
			_add("error", "unsupported_field", record.id, str(key), "“%s” is not a field the game reads for a %s. It is kept unchanged, but the item cannot be exported with it." % [key, StudioSchema.KIND_LABEL[record.kind].to_lower()])


func _allowed_data_keys(kind: StringName) -> PackedStringArray:
	var keys: PackedStringArray = []
	match kind:
		StudioSchema.KIND_EVENT:
			keys = StudioSchema.ACCEPTED_EVENT_KEYS
		StudioSchema.KIND_CASE:
			keys = StudioSchema.ACCEPTED_CASE_KEYS
		StudioSchema.KIND_CHARACTER:
			keys = StudioSchema.ACCEPTED_CHARACTER_KEYS
		StudioSchema.KIND_LETTER:
			keys = StudioSchema.ACCEPTED_BOOK_KEYS
		StudioSchema.KIND_INTERLUDE:
			keys = StudioSchema.ACCEPTED_INTERLUDE_KEYS
		StudioSchema.KIND_CHAPTER:
			keys = ["label", "entrance", "exit", "on_enter", "summary"]
		StudioSchema.KIND_CONVERSATION:
			keys = ["mode", "title", "character", "condition", "beats", "optional", "effects", "missed_text"]
	var out: PackedStringArray = []
	for key in keys:
		if key != "schema_version" and key != "id":
			out.append(key)
	return out


# --- Conditions and effects ------------------------------------------------------------

func _check_condition(record_id: String, field: String, condition: Variant, allow_provisional := true) -> void:
	if condition == null:
		return
	if not condition is Dictionary:
		_add("error", "malformed", record_id, field, "The condition must be an object.")
		return
	var c: Dictionary = condition
	for key: Variant in c:
		var name := str(key)
		# Provisional first: `at_place` is in the game's predicate, but not runnable as
		# authored here (see StudioSchema.PROVISIONAL_CONDITION_KEYS).
		if not StudioSchema.PROVISIONAL_CONDITION_KEYS.has(name) and StudioSchema.ACCEPTED_PREDICATE_KEYS.has(name):
			continue
		if StudioSchema.PROVISIONAL_CONDITION_KEYS.has(name):
			if allow_provisional:
				_add("pending", "pending_capability", record_id, field + "." + name,
					"“%s”: %s. The studio previews it, but the game cannot run it as authored here, so this item is not exported." % [name, StudioSchema.PROVISIONAL_CONDITION_OWNER[name]])
			continue
		_add("error", "unsupported_field", record_id, field + "." + name, "“%s” is not a condition field the studio knows." % name)
	if c.get("after_occurrence") is Dictionary and allow_provisional:
		var source := workspace.find(str((c["after_occurrence"] as Dictionary).get("id", "")))
		if source != null and source.kind == StudioSchema.KIND_EVENT and not StudioSchema.STORY_PRESENTATIONS.has(source.effective_presentation()):
			_add("pending", "pending_capability", record_id, field + ".after_occurrence",
				"It waits a number of days after “%s”, which is a %s: the game counts relative delays from story occurrences the player takes in (a knock, the telephone, a sound, an interlude or a conversation), not from events applied at a checkpoint. Present that item, or give this one a day or a fact to wait for. Not exported." % [
					source.display_name(), source.effective_presentation()])
	if c.has("min_day") and not (c["min_day"] is int and int(c["min_day"]) >= 1):
		_add("error", "malformed", record_id, field + ".min_day", "The first day must be a whole number, 1 or more.")
	if c.has("max_day") and not (c["max_day"] is int and int(c["max_day"]) >= 1):
		_add("error", "malformed", record_id, field + ".max_day", "The last day must be a whole number, 1 or more.")
	if c.get("min_day") is int and c.get("max_day") is int and int(c["min_day"]) > int(c["max_day"]):
		_add("error", "impossible_prerequisite", record_id, field, "It can only happen from day %d until day %d: no day is both." % [c["min_day"], c["max_day"]])
	if c.has("phase") and not StudioSchema.PHASES.has(str(c["phase"])):
		_add("error", "malformed", record_id, field + ".phase", "The phase must be \"day\" or \"night\".")
	for list_name: String in ["required_resolved_cases", "required_open_cases"]:
		if not c.has(list_name):
			continue
		if not c[list_name] is Array:
			_add("error", "malformed", record_id, field + "." + list_name, "%s must be a list of inquiry IDs." % list_name)
			continue
		for case_id: Variant in c[list_name]:
			if not (case_id is String and StudioIds.is_stable_id(case_id, "case")):
				_add("error", "malformed_id", record_id, field + "." + list_name, "%s is not an inquiry ID (case_…)." % JSON.stringify(case_id))
			elif case_id == record_id:
				_add("error", "impossible_prerequisite", record_id, field + "." + list_name, "It waits for itself to be resolved.")
			elif report.campaign.node(case_id) == null or report.campaign.node(case_id).kind != "case":
				_add("error", "missing_reference", record_id, field + "." + list_name, "It waits for inquiry %s, which is not in this campaign (neither in the workspace nor the game's library)." % case_id)
	if c.has("required_flags"):
		var flags: Variant = c["required_flags"]
		if not flags is Dictionary:
			_add("error", "malformed", record_id, field + ".required_flags", "Facts must map a flag name to a value.")
		else:
			for flag: Variant in flags:
				if not StudioIds.is_snake_case(flag):
					_add("error", "malformed", record_id, field + ".required_flags", "Flag name “%s” must be lowercase snake_case." % flag)
				elif not (flags[flag] is bool or flags[flag] is String or flags[flag] is int or flags[flag] is float):
					_add("error", "malformed", record_id, field + ".required_flags", "Flag %s must be true/false, a number or text." % flag)
				else:
					var setters: Array = report.graph.flag_setters.get(flag, [])
					if setters.is_empty():
						_add("error", "impossible_prerequisite", record_id, field + ".required_flags", "It waits for flag %s, but nothing in the campaign ever sets it." % flag)
					else:
						var values: PackedStringArray = []
						var matched := false
						for setter: Array in setters:
							values.append("%s by “%s”" % [JSON.stringify(setter[1]), name_of(setter[0])])
							matched = matched or StudioConditions._same(setter[1], flags[flag])
						if not matched:
							_add("error", "impossible_prerequisite", record_id, field + ".required_flags", "It waits for %s = %s, but the flag is only ever set to %s." % [flag, JSON.stringify(flags[flag]), ", ".join(values)])
	if c.has("after_occurrence"):
		var after: Variant = c["after_occurrence"]
		if not (after is Dictionary and after.get("id") is String):
			_add("error", "malformed", record_id, field + ".after_occurrence", "A delay needs the occurrence it follows and a number of days.")
		else:
			var other := str(after["id"])
			var other_node := report.campaign.node(other)
			if other == record_id:
				_add("error", "impossible_prerequisite", record_id, field + ".after_occurrence", "It waits for itself to happen.")
			elif other_node == null or not (other_node.kind in ["event", "conversation"]):
				_add("error", "missing_reference", record_id, field + ".after_occurrence", "It follows %s, which is not an occurrence in this campaign." % other)
			if not (after.get("days", 0) is int and int(after.get("days", 0)) >= 0):
				_add("error", "malformed", record_id, field + ".after_occurrence.days", "The delay must be a whole number of days, 0 or more.")
	if c.has("in_chapter"):
		var chapter := workspace.find(str(c["in_chapter"]))
		if chapter == null or chapter.kind != StudioSchema.KIND_CHAPTER:
			_add("error", "missing_reference", record_id, field + ".in_chapter", "Chapter %s is not in this workspace." % c["in_chapter"])
	if c.has("at_place"):
		var place := str(c["at_place"])
		if place.begins_with("loc_"):
			if catalog == null or not catalog.has(place):
				_add("error", "missing_reference", record_id, field + ".at_place", "Place %s is not a pin on any of the game's maps." % place)
		elif not StudioIds.is_stable_id(place, "place"):
			_add("error", "malformed_id", record_id, field + ".at_place", "A place is a map pin (loc_…) or a provisional place ID (place_…).")
	if c.has("after_action"):
		var action: Variant = c["after_action"]
		if not (action is Dictionary and StudioSchema.ACTIONS.has(str(action.get("action", "")))):
			_add("error", "malformed", record_id, field + ".after_action", "An action trigger needs one of: %s." % ", ".join(StudioSchema.ACTIONS.keys()))
		else:
			var target := str(action.get("target", ""))
			var kind: String = StudioSchema.ACTIONS[str(action["action"])]
			if not StudioIds.is_stable_id(target, kind):
				_add("error", "malformed_id", record_id, field + ".after_action", "The action's target must be a %s_ ID." % kind)
			elif not (catalog and catalog.has(target)) and workspace.page_owner(target) == null:
				_add("error", "missing_reference", record_id, field + ".after_action", "The action's target %s is not in this campaign." % target)


func _check_effects(record_id: String, field: String, effects: Variant, own_id := "") -> void:
	if effects == null:
		return
	if not effects is Dictionary:
		_add("error", "malformed", record_id, field, "Effects must be an object.")
		return
	var items: Variant = effects.get("unlock_items")
	if items != null:
		if not items is Array:
			_add("error", "malformed", record_id, field + ".unlock_items", "unlock_items must be a list.")
		else:
			for item: Variant in items:
				if not (item is String and (StudioIds.is_stable_id(item, "book") or StudioIds.is_stable_id(item, "map") or StudioIds.is_stable_id(item, "artifact"))):
					_add("error", "malformed_id", record_id, field + ".unlock_items", "%s is not a book_, map_ or artifact_ ID." % JSON.stringify(item))
				elif not report.campaign.resources.has(item) and not (catalog and catalog.has(item) and catalog.entry(item).kind in ["book", "map", "artifact"]):
					_add("error", "missing_reference", record_id, field + ".unlock_items", "It delivers %s, which is not a letter in this workspace or a resource in the game." % item)
				elif report.campaign.drawer_resources.has(item):
					_add("error", "impossible_prerequisite", record_id, field + ".unlock_items", "%s is kept in a desk drawer and is found by opening it; an effect cannot deliver it (schema §3)." % item)
	var cases: Variant = effects.get("unlock_cases")
	if cases != null:
		if not cases is Array:
			_add("error", "malformed", record_id, field + ".unlock_cases", "unlock_cases must be a list.")
		else:
			for case_id: Variant in cases:
				if not (case_id is String and StudioIds.is_stable_id(case_id, "case")):
					_add("error", "malformed_id", record_id, field + ".unlock_cases", "%s is not an inquiry ID." % JSON.stringify(case_id))
				elif case_id == own_id:
					_add("error", "impossible_prerequisite", record_id, field + ".unlock_cases", "A resolved inquiry cannot make itself eligible again.")
				elif report.campaign.node(case_id) == null:
					_add("error", "missing_reference", record_id, field + ".unlock_cases", "Inquiry %s is not in this campaign." % case_id)
	var flags: Variant = effects.get("set_flags")
	if flags != null:
		if not flags is Dictionary:
			_add("error", "malformed", record_id, field + ".set_flags", "set_flags must map flag names to values.")
		else:
			for flag: Variant in flags:
				if not StudioIds.is_snake_case(flag):
					_add("error", "malformed", record_id, field + ".set_flags", "Flag name “%s” must be lowercase snake_case." % flag)
	for key: Variant in effects:
		if not (str(key) in StudioSchema.ACCEPTED_EFFECT_KEYS or (field == "on_success" and str(key) == "dialogue")):
			_add("error", "unsupported_field", record_id, field + "." + str(key), "“%s” is not an effect the game knows (unlock_items, unlock_cases, set_flags)." % key)


static func _effects_empty(effects: Variant) -> bool:
	if not effects is Dictionary:
		return true
	for key: String in StudioSchema.ACCEPTED_EFFECT_KEYS:
		var value: Variant = effects.get(key)
		if (value is Array and not (value as Array).is_empty()) or (value is Dictionary and not (value as Dictionary).is_empty()):
			return false
	return true


# --- Kinds ------------------------------------------------------------------------------------

func _check_event(record: StudioRecord) -> void:
	if not record.data.has("availability"):
		_add("error", "malformed", record.id, "availability", "An occurrence needs a condition (it is the only way it can happen).")
	else:
		_check_condition(record.id, "availability", record.data["availability"])
	_check_effects(record.id, "effects", record.data.get("effects"))
	var presented := StudioSchema.STORY_PRESENTATIONS.has(record.effective_presentation())
	if _effects_empty(record.data.get("effects")) and not presented:
		_add("error", "malformed", record.id, "effects", "The occurrence does nothing: deliver a letter or resource, make an inquiry eligible, or set a fact (or present it: a knock, the telephone, a sound or an interlude).")
	var notice: Variant = record.data.get("arrival_notice")
	if notice != null and not notice is String:
		_add("error", "malformed", record.id, "arrival_notice", "The arrival notice must be text.")
	var shown := record.effective_presentation()
	if not StudioSchema.PRESENTATIONS.has(shown):
		_add("error", "malformed", record.id, "presentation", "Unknown presentation “%s”." % shown)
	if not record.interlude.is_empty():
		var interlude := workspace.find(record.interlude)
		if interlude == null or interlude.kind != StudioSchema.KIND_INTERLUDE:
			_add("error", "missing_reference", record.id, "interlude", "It requests interlude %s, which is not in this workspace." % record.interlude)
		elif shown != "interlude":
			_add("error", "malformed", record.id, "interlude", "It names an interlude but is presented as “%s”: present it as an interlude to play it, or remove the interlude." % shown)
	elif shown == "interlude":
		_add("error", "missing_reference", record.id, "interlude", "Presented as an interlude, it needs the interlude to play.")


func _check_case(record: StudioRecord) -> void:
	var d := record.data
	for key: String in ["title", "task_summary", "opening_dialogue"]:
		if not (d.get(key) is String and not (d[key] as String).strip_edges().is_empty()):
			_add("error", "missing_text", record.id, key, "%s is required." % key.capitalize())
	for key: String in ["doorway_dialogue", "waiting_dialogue"]:
		if d.has(key) and not d[key] is String:
			_add("error", "malformed", record.id, key, "%s must be text." % key.capitalize())
	var visitor: Variant = d.get("visitor_id")
	if not (visitor is String and StudioIds.is_stable_id(visitor, "char")):
		_add("error", "missing_reference", record.id, "visitor_id", "Choose who brings this inquiry (a character).")
	else:
		var character := workspace.find(visitor)
		var game_character := catalog.entry(visitor) if catalog else null
		if character == null and game_character == null:
			_add("error", "missing_reference", record.id, "visitor_id", "Visitor %s is not in the cast or the game's library." % visitor)
		elif character != null and not character.data.get("contact") is Dictionary:
			_add("error", "missing_reference", record.id, "visitor_id", "“%s” has no contact: a visitor goes home after the first consultation and comes back only when telephoned, so the game needs their contact." % character.display_name())
	if d.get("delivery_method", "visitor") != "visitor":
		_add("error", "unsupported_field", record.id, "delivery_method", "The game delivers inquiries only by a visitor.")
	if d.has("availability"):
		_check_condition(record.id, "availability", d["availability"])
	_check_validation(record)
	var hints: Variant = d.get("hints")
	if hints != null:
		var tiers: Dictionary = {}
		for hint: Variant in (hints if hints is Array else []):
			if not (hint is Dictionary and hint.get("tier") is int and hint.get("text") is String and not (hint["text"] as String).strip_edges().is_empty()):
				_add("error", "malformed", record.id, "hints", "Each hint needs a tier (1, 2, …) and text.")
			elif tiers.has(hint["tier"]):
				_add("error", "malformed", record.id, "hints", "Hint tier %d is used twice." % hint["tier"])
			else:
				tiers[hint["tier"]] = true
	var success: Variant = d.get("on_success")
	if not (success is Dictionary and success.get("dialogue") is String and not (success["dialogue"] as String).strip_edges().is_empty()):
		_add("error", "missing_text", record.id, "on_success.dialogue", "What the visitor says when the findings are right is required.")
	_check_effects(record.id, "on_success", success, record.id)
	var failure: Variant = d.get("on_failure")
	if not (failure is Dictionary and failure.get("dialogue") is String and not (failure["dialogue"] as String).strip_edges().is_empty()):
		_add("error", "missing_text", record.id, "on_failure.dialogue", "What the visitor says when the findings do not answer is required (it should not reveal the answer).")


func _check_validation(record: StudioRecord) -> void:
	var validation: Variant = record.data.get("validation")
	if not validation is Dictionary:
		_add("error", "malformed", record.id, "validation", "The inquiry needs its solutions.")
		return
	var type := str(validation.get("type", ""))
	if not StudioSchema.ACCEPTED_VALIDATION_TYPES.has(type):
		_add("error", "unsupported_field", record.id, "validation.type", "Answer type “%s” is not one the game supports (%s)." % [type, ", ".join(StudioSchema.ACCEPTED_VALIDATION_TYPES)])
		return
	for key: Variant in validation:
		if not (str(key) in ["type", "solutions"] or (type == "identification" and str(key) == "competing_evidence")):
			_add("error", "unsupported_field", record.id, "validation." + str(key), "“%s” is not supported for this answer type." % key)
	var solutions: Variant = validation.get("solutions")
	if not (solutions is Array and not (solutions as Array).is_empty()):
		_add("error", "malformed", record.id, "validation.solutions", "Give at least one solution (a set of evidence that answers the question).")
		return
	var required: Dictionary = {}
	var signatures: Dictionary = {}
	for i in (solutions as Array).size():
		var solution: Variant = solutions[i]
		var where := "validation.solutions[%d]" % i
		if not solution is Dictionary:
			_add("error", "malformed", record.id, where, "Solution %d is not an object." % (i + 1))
			continue
		for key: Variant in solution:
			if not StudioSchema.ACCEPTED_SOLUTION_KEYS.has(str(key)):
				_add("error", "unsupported_field", record.id, where + "." + str(key), "“%s” is not a solution field the game knows." % key)
		var evidence: Variant = solution.get("required_evidence")
		if not (evidence is Array and not (evidence as Array).is_empty()):
			_add("error", "malformed", record.id, where, "Solution %d needs at least one piece of evidence." % (i + 1))
			continue
		var seen: Dictionary = {}
		for reference: Variant in evidence:
			if seen.has(reference):
				_add("error", "malformed", record.id, where, "Solution %d lists %s twice." % [i + 1, reference])
			seen[reference] = true
			required[reference] = true
			_check_evidence(record.id, where, reference)
		var sorted: Array = (evidence as Array).duplicate()
		sorted.sort()
		var signature := JSON.stringify([sorted, solution.get("location")])
		if signatures.has(signature):
			_add("warning", "duplicate_solution", record.id, where, "Solution %d is the same as solution %d." % [i + 1, int(signatures[signature]) + 1])
		signatures[signature] = i
		var place: Variant = solution.get("location")
		if type == "evidence_and_location":
			if not (place is Dictionary and place.get("map_id") is String and place.get("pin_id") is String):
				_add("error", "malformed", record.id, where + ".location", "Solution %d needs the place on a map (this answer type includes a place)." % (i + 1))
			else:
				var pin := catalog.entry(place["pin_id"]) if catalog else null
				if catalog == null or not catalog.has(place["map_id"]):
					_add("error", "missing_reference", record.id, where + ".location", "Map %s is not in the game's library." % place["map_id"])
				elif pin == null or pin.parent != place["map_id"]:
					_add("error", "missing_reference", record.id, where + ".location", "Map %s has no pin %s." % [place["map_id"], place["pin_id"]])
		elif solution.has("location"):
			_add("error", "unsupported_field", record.id, where + ".location", "An identification is shown by evidence alone; remove the place.")
		var connections: Variant = solution.get("establish_connections")
		if connections != null:
			for connection: Variant in (connections if connections is Array else [connections]):
				if not StudioIds.is_stable_id(connection, "connection"):
					_add("error", "malformed_id", record.id, where + ".establish_connections", "%s is not a connection ID (connection_…)." % JSON.stringify(connection))
	var competing: Variant = validation.get("competing_evidence")
	if competing != null:
		if not (competing is Array and not (competing as Array).is_empty()):
			_add("error", "malformed", record.id, "validation.competing_evidence", "Rival evidence must be a list (or be left out).")
		else:
			for reference: Variant in competing:
				if not (reference is String and (reference.begins_with("page_") or reference.begins_with("view_"))):
					_add("error", "malformed", record.id, "validation.competing_evidence", "Rival evidence %s must be a page or a view." % JSON.stringify(reference))
				elif required.has(reference):
					_add("error", "impossible_prerequisite", record.id, "validation.competing_evidence", "%s both answers the question and supports a rival answer." % reference)
				else:
					_check_evidence(record.id, "validation.competing_evidence", reference)


func _check_evidence(record_id: String, where: String, reference: Variant) -> void:
	if not reference is String:
		_add("error", "malformed", record_id, where, "Evidence %s must be an ID." % JSON.stringify(reference))
		return
	var id: String = reference
	if id.begins_with("asv_"):
		var found := _scripture_form.search(id)
		if found == null:
			_add("error", "malformed_id", record_id, where, "%s is not a canonical Scripture reference (asv_book_chapter_verse or asv_book_chapter_first-last)." % id)
			return
		if found.get_string(5) != "" and int(found.get_string(5)) <= int(found.get_string(3)):
			_add("error", "malformed_id", record_id, where, "%s: a range must run forward (first < last); a single verse is written alone." % id)
		if catalog and not catalog.scripture_books.is_empty() and not catalog.scripture_books.has(found.get_string(1)):
			_add("error", "missing_reference", record_id, where, "%s: “%s” is not a book of the 1901 ASV." % [id, found.get_string(1)])
		if report.campaign.bible_id.is_empty():
			_add("error", "missing_reference", record_id, where, "%s is Scripture, but the campaign has no Bible: turn on “Include the Bible” in the campaign settings." % id)
		return
	if id.begins_with("page_"):
		if workspace.page_owner(id) == null and not (catalog and catalog.has(id) and catalog.entry(id).kind == "page"):
			_add("error", "missing_reference", record_id, where, "Page %s is not a page of a letter in this workspace or of a book in the game." % id)
		return
	if id.begins_with("view_"):
		if not (catalog and catalog.has(id) and catalog.entry(id).kind == "view"):
			_add("error", "missing_reference", record_id, where, "View %s is not a face of any of the game's artifacts." % id)
		return
	_add("error", "malformed_id", record_id, where, "Evidence %s must be a page (page_…), an artifact's face (view_…) or a Scripture passage (asv_…)." % id)


func _check_character(record: StudioRecord) -> void:
	var d := record.data
	if not (d.get("name") is String and not (d["name"] as String).strip_edges().is_empty()):
		_add("error", "missing_text", record.id, "name", "A character needs a name.")
	var contact: Variant = d.get("contact")
	if contact != null:
		if not contact is Dictionary:
			_add("error", "malformed", record.id, "contact", "The contact must be an object.")
		else:
			for key: Variant in contact:
				if not StudioSchema.ACCEPTED_CONTACT_KEYS.has(str(key)):
					_add("error", "unsupported_field", record.id, "contact." + str(key), "“%s” is not a contact field." % key)
			for key: String in ["via", "instructions"]:
				if not (contact.get(key) is String and not (contact[key] as String).strip_edges().is_empty()):
					_add("error", "missing_text", record.id, "contact." + key, "The contact needs %s." % ("where word goes" if key == "via" else "what happens to a message"))
	var look: Variant = d.get("appearance")
	if look is Dictionary:
		for key: Variant in look:
			if not StudioSchema.ACCEPTED_APPEARANCE_KEYS.has(str(key)):
				_add("error", "unsupported_field", record.id, "appearance." + str(key), "“%s” is not an appearance field." % key)
		for key: String in ["skin", "hair", "coat"]:
			if not (look.get(key) is String and _colour.search(look[key]) != null):
				_add("error", "malformed", record.id, "appearance." + key, "%s must be a colour written #rrggbb." % key.capitalize())
		for key: String in ["collar", "hat"]:
			if look.has(key) and not (look[key] is String and _colour.search(look[key]) != null):
				_add("error", "malformed", record.id, "appearance." + key, "%s must be a colour written #rrggbb." % key.capitalize())
		for key: String in StudioSchema.APPEARANCE_CHOICES:
			if look.has(key) and not (StudioSchema.APPEARANCE_CHOICES[key] as Array).has(look[key]):
				_add("error", "malformed", record.id, "appearance." + key, "%s must be one of %s." % [key, ", ".join(StudioSchema.APPEARANCE_CHOICES[key])])
		if look.has("spectacles") and not look["spectacles"] is bool:
			_add("error", "malformed", record.id, "appearance.spectacles", "Spectacles is yes or no.")
	var portraits: Variant = d.get("portraits")
	if portraits is Dictionary:
		for mood: Variant in portraits:
			if portraits[mood] != null:
				_check_asset(record.id, "portraits." + str(mood), portraits[mood])


func _check_letter(record: StudioRecord) -> void:
	var d := record.data
	if d.get("type", "letter") != "letter":
		_add("error", "unsupported_field", record.id, "type", "The studio writes letters only; books and other documents are made in the Bookmaker (Lab 003) and linked from the game.")
	if not (d.get("title") is String and not (d["title"] as String).strip_edges().is_empty()):
		_add("error", "missing_text", record.id, "title", "A letter needs a title (what the tray shows).")
	if d.has("storage") and d["storage"] != "correspondence":
		_add("error", "unsupported_field", record.id, "storage", "A studio letter is kept in the correspondence tray.")
	if d.get("year_published") != null and not d.get("year_published") is int:
		_add("error", "malformed", record.id, "year_published", "The year must be a whole number or empty.")
	var pages: Variant = d.get("pages")
	if not (pages is Array and not (pages as Array).is_empty()):
		_add("error", "malformed", record.id, "pages", "A letter needs at least one page.")
		return
	var numbers: Dictionary = {}
	for i in (pages as Array).size():
		var page: Variant = pages[i]
		var where := "pages[%d]" % i
		if not page is Dictionary:
			_add("error", "malformed", record.id, where, "Page %d is not an object." % (i + 1))
			continue
		for key: Variant in page:
			if not StudioSchema.ACCEPTED_PAGE_KEYS.has(str(key)):
				_add("error", "unsupported_field", record.id, where + "." + str(key), "“%s” is not a page field." % key)
		if not (page.get("page_number") is int and int(page["page_number"]) >= 1):
			_add("error", "malformed", record.id, where, "Page %d needs a page number (1 or more)." % (i + 1))
		elif numbers.has(page["page_number"]):
			_add("error", "malformed", record.id, where, "Page number %d is used twice." % page["page_number"])
		else:
			numbers[page["page_number"]] = true
		if not (page.get("body") is String and not (page["body"] as String).strip_edges().is_empty()):
			_add("error", "missing_text", record.id, where + ".body", "Page %d has no text." % (i + 1))
		if page.get("illustration") != null:
			_check_asset(record.id, where + ".illustration", page["illustration"])
		elif page.get("caption") is String and not (page["caption"] as String).is_empty():
			_add("error", "malformed", record.id, where + ".caption", "A caption belongs to an illustration; this page has none.")
		for reference: Variant in (page.get("linked_scripture", []) if page.get("linked_scripture") is Array else []):
			_check_evidence(record.id, where + ".linked_scripture", reference)
	if d.get("unlocked_by_default") != true:
		var deliverers: PackedStringArray = report.graph.unlockers.get(record.id, PackedStringArray())
		if deliverers.is_empty():
			_add("error", "impossible_prerequisite", record.id, "unlocked_by_default", "Nothing delivers this letter and it is not in the tray from the start, so the player can never read it.")


func _check_interlude(record: StudioRecord) -> void:
	var d := record.data
	if not (d.get("title") is String and not (d["title"] as String).strip_edges().is_empty()):
		_add("error", "missing_text", record.id, "title", "An interlude needs a title (for assistive technology and diagnostics; never shown as a heading).")
	for key: String in ["allow_back", "allow_skip", "repeatable"]:
		if d.has(key) and not d[key] is bool:
			_add("error", "malformed", record.id, key, "%s is yes or no." % key)
	var end: Variant = d.get("end")
	if end != null:
		if not end is Dictionary:
			_add("error", "malformed", record.id, "end", "end must be an object.")
		elif end.get("label") is String and (end["label"] as String).length() > StudioSchema.INTERLUDE_MAX_LABEL:
			_add("error", "too_long", record.id, "end.label", "The last button's label is longer than %d characters." % StudioSchema.INTERLUDE_MAX_LABEL)
	var beats: Variant = d.get("beats")
	if not (beats is Array and not (beats as Array).is_empty()):
		_add("error", "malformed", record.id, "beats", "An interlude needs at least one page.")
		return
	if (beats as Array).size() > StudioSchema.INTERLUDE_MAX_BEATS:
		_add("error", "too_long", record.id, "beats", "An interlude has at most %d pages." % StudioSchema.INTERLUDE_MAX_BEATS)
	var ids: Dictionary = {}
	for i in (beats as Array).size():
		var beat: Variant = beats[i]
		var where := "beats[%d]" % i
		if not beat is Dictionary:
			_add("error", "malformed", record.id, where, "Page %d is not an object." % (i + 1))
			continue
		for key: Variant in beat:
			if not StudioSchema.ACCEPTED_BEAT_KEYS.has(str(key)):
				_add("error", "unsupported_field", record.id, where + "." + str(key), "“%s” is not supported on an interlude page (no timers, branches, sounds or scripts)." % key)
		var beat_id: Variant = beat.get("id")
		if not StudioIds.is_snake_case(beat_id):
			_add("error", "malformed_id", record.id, where + ".id", "Page %d needs a snake_case ID." % (i + 1))
		elif ids.has(beat_id):
			_add("error", "duplicate_id", record.id, where + ".id", "Page ID %s is used twice in this interlude." % beat_id)
		else:
			ids[beat_id] = true
		var layout := str(beat.get("layout", "illustration"))
		if not (layout in ["illustration", "text"]):
			_add("error", "malformed", record.id, where + ".layout", "Layout is illustration or text.")
		var text: Variant = beat.get("text")
		if layout == "illustration":
			if beat.get("image") == null:
				_add("error", "missing_reference", record.id, where + ".image", "Page %d is an illustration page with no picture." % (i + 1))
			else:
				_check_asset(record.id, where + ".image", beat["image"])
			if beat.has("tone"):
				_add("error", "malformed", record.id, where + ".tone", "Tone is for text pages only.")
		else:
			if beat.has("image"):
				_add("error", "malformed", record.id, where + ".image", "A text page has no picture.")
			if not (text is String and not (text as String).strip_edges().is_empty()):
				_add("error", "missing_text", record.id, where + ".text", "Page %d is a text page with no text." % (i + 1))
		if text is String and (text as String).length() > StudioSchema.INTERLUDE_MAX_TEXT:
			_add("error", "too_long", record.id, where + ".text", "Page %d's text is %d characters; the most is %d (long text scrolls, but a page is a page)." % [i + 1, (text as String).length(), StudioSchema.INTERLUDE_MAX_TEXT])
		if beat.get("speaker") is String and (beat["speaker"] as String).length() > StudioSchema.INTERLUDE_MAX_LABEL:
			_add("error", "too_long", record.id, where + ".speaker", "The speaker is longer than %d characters." % StudioSchema.INTERLUDE_MAX_LABEL)
		if beat.has("transition") and not (str(beat["transition"]) in ["dissolve", "fade", "cut"]):
			_add("error", "malformed", record.id, where + ".transition", "Transition is dissolve, fade or cut.")
		if beat.has("fit") and not (str(beat["fit"]) in ["contain", "cover"]):
			_add("error", "malformed", record.id, where + ".fit", "Fit is contain or cover.")
		if beat.has("focus"):
			var focus: Variant = beat["focus"]
			if beat.get("fit") != "cover":
				_add("error", "malformed", record.id, where + ".focus", "A focus point is only used with fit “cover”.")
			elif not (focus is Array and (focus as Array).size() == 2 and (focus[0] is float or focus[0] is int) and (focus[1] is float or focus[1] is int) \
					and float(focus[0]) >= 0.0 and float(focus[0]) <= 1.0 and float(focus[1]) >= 0.0 and float(focus[1]) <= 1.0):
				_add("error", "malformed", record.id, where + ".focus", "The focus point is [x, y], each between 0 and 1.")
		if beat.has("tone") and not (str(beat["tone"]) in ["day", "night"]):
			_add("error", "malformed", record.id, where + ".tone", "Tone is day or night.")
	var requested := false
	for other in workspace.of_kind(StudioSchema.KIND_EVENT):
		requested = requested or other.interlude == record.id
	if not requested:
		_add("info", "not_requested", record.id, "", "No occurrence requests this interlude yet.")


func _check_asset(record_id: String, field: String, value: Variant) -> void:
	if not (value is String and (value as String).begins_with("res://assets/")):
		_add("error", "malformed", record_id, field, "A picture must be a res://assets/… path in the game project (or empty).")
	elif catalog and not catalog.asset_exists(value):
		_add("error", "missing_reference", record_id, field, "Picture %s is not an imported image in the game project (put it under assets/ and run the game's --import once)." % value)


func _check_chapter(record: StudioRecord) -> void:
	if not (record.data.get("label") is String and not (record.data["label"] as String).strip_edges().is_empty()):
		_add("error", "missing_text", record.id, "label", "A chapter needs a label.")
	_check_condition(record.id, "entrance", record.data.get("entrance", {}), false)
	_check_condition(record.id, "exit", record.data.get("exit"), false)
	_check_effects(record.id, "on_enter", record.data.get("on_enter"))
	var chapters := workspace.of_kind(StudioSchema.KIND_CHAPTER)
	var index := chapters.find(record)
	if index < chapters.size() - 1 and record.data.get("exit") == null:
		_add("error", "impossible_prerequisite", record.id, "exit", "Only the last chapter may have no exit: without one, “%s” never begins." % chapters[index + 1].display_name())


func _check_conversation(record: StudioRecord) -> void:
	var d := record.data
	var mode := str(d.get("mode", "telephone"))
	if not StudioSchema.CONVERSATION_MODES.has(mode):
		_add("error", "malformed", record.id, "mode", "A conversation is a telephone call or an encounter.")
	if not d.has("condition"):
		_add("error", "malformed", record.id, "condition", "It needs a condition (when it can happen).")
	else:
		_check_condition(record.id, "condition", d["condition"])
	var who: Variant = d.get("character")
	if who != null and who != "":
		if workspace.find(str(who)) == null and not (catalog and catalog.has(str(who))):
			_add("error", "missing_reference", record.id, "character", "%s is not in the cast or the game's library." % who)
	var beats: Variant = d.get("beats")
	if not (beats is Array and not (beats as Array).is_empty()):
		_add("error", "malformed", record.id, "beats", "A conversation needs at least one line.")
	else:
		for i in (beats as Array).size():
			var beat: Variant = beats[i]
			if not (beat is Dictionary and beat.get("text") is String and not (beat["text"] as String).strip_edges().is_empty()):
				_add("error", "missing_text", record.id, "beats[%d]" % i, "Line %d has no text." % (i + 1))
	_check_effects(record.id, "effects", d.get("effects"))


# --- Reachability ----------------------------------------------------------------------------

func _check_reachability() -> void:
	var campaign := report.campaign
	var graph := report.graph
	var point := graph.fixed_point()
	report.possible = point
	var happen: Dictionary = point["happen"]
	var resolved: Dictionary = point["resolved"]
	var impossible: Dictionary = {}
	for found in campaign.nodes.values():
		var n: StudioCampaign.Item = found
		if not happen.has(n.id):
			impossible[n.id] = true
	for n in campaign.cases:
		if happen.has(n.id) and not resolved.has(n.id):
			impossible[n.id] = true
	var in_cycle: Dictionary = {}
	for group: PackedStringArray in graph.cycles_among(impossible):
		var names: PackedStringArray = []
		for id in group:
			names.append("“%s”" % name_of(id))
			in_cycle[id] = true
		for id in group:
			_add("error", "cycle", id, "", "Mutual dependency with no independent way in: %s %s on each other, and nothing else lets any of them happen first." % [
				" → ".join(names) + " → " + names[0], "depend" if group.size() > 1 else "depends"])
	for id: String in impossible:
		if in_cycle.has(id):
			continue
		var n := campaign.node(id)
		var reasons := _unmet(n, happen, resolved)
		if n.kind == "case" and happen.has(id):
			_add("error", "unsolvable", id, "validation", "“%s” can be offered, but none of its solutions can ever be answered: %s." % [name_of(id), reasons])
		elif n.source == "game":
			_add("error", "impossible_prerequisite", id, "", "The game's %s “%s”, brought in by a link, can never happen in this campaign: %s." % [n.kind, n.label, reasons])
		else:
			_add("error", "impossible_prerequisite", id, "", "“%s” can never %s: %s." % [name_of(id), "be offered" if n.kind == "case" else ("begin" if n.kind == "chapter" else "happen"), reasons])
	# What the preview saw within its limits.
	var explorer := StudioExplorer.run(campaign, workspace.horizon_days)
	report.explorer = explorer
	if not explorer.complete:
		_add("warning", "preview_incomplete", "", "", "The preview stopped after %d states; reachability warnings below may be incomplete." % StudioExplorer.MAX_STATES)
	for found in campaign.nodes.values():
		var n: StudioCampaign.Item = found
		if impossible.has(n.id) or n.source == "game":
			continue
		if not explorer.happened_ever(n.id):
			_add("warning", "uncertain_reachability", n.id, "", "Possible in principle, but it did not %s in any progression the preview explored (%d days, %d states). Check its days against the campaign's horizon (%d days) and its prerequisites." % [
				"become available" if n.kind == "case" else ("begin" if n.kind == "chapter" else "happen"), explorer.horizon + 1, explorer.explored, workspace.horizon_days])
		elif n.kind == "case" and not explorer.ever_solvable.has(n.id):
			_add("warning", "uncertain_reachability", n.id, "validation", "The preview never saw this inquiry answerable (its evidence available while it was open) within %d days." % (explorer.horizon + 1))
	for id: String in explorer.before_chapter:
		var n := campaign.node(id)
		var info: Array = explorer.before_chapter[id]
		_add("warning", "chapter_order", id, "chapter", "Filed under “%s”, but it can happen %s (day %d). The game has no chapters: its own condition decides when it happens. Tighten the condition, or file it in the earlier chapter." % [
			name_of(n.chapter), "during “%s”" % info[0] if not str(info[0]).begins_with("before") else str(info[0]), int(info[1])])
	for conflict: Array in explorer.conflicts:
		_add("warning", "ambiguous_order", conflict[0], "effects.set_flags", "“%s” and “%s” can happen at the same moment and set flag %s to different values; the result depends on their order in the list (the later one wins). Make the order deliberate or the conditions distinct." % [name_of(conflict[0]), name_of(conflict[1]), conflict[2]])
	_check_same_moment()
	_check_unread_flags()


func _unmet(n: StudioCampaign.Item, happen: Dictionary, resolved: Dictionary) -> String:
	var parts: PackedStringArray = []
	var graph := report.graph
	if n.condition is Dictionary and n.condition.get("min_day") is int and n.condition.get("max_day") is int \
			and int(n.condition["min_day"]) > int(n.condition["max_day"]):
		parts.append("its days never hold")
	if n.kind == "chapter":
		var index := report.campaign.chapters.find(n)
		if index > 0:
			var previous := report.campaign.chapters[index - 1]
			if previous.exit == null:
				parts.append("“%s” has no exit" % previous.label)
			elif not happen.has(previous.id):
				parts.append("“%s” never begins" % previous.label)
			else:
				parts.append("the exit of “%s” never holds" % previous.label)
	var solution_blockers: Dictionary = {}
	for req: StudioGraph.Requirement in graph.requirements.get(n.id, []):
		var met := false
		match req.type:
			"resolved":
				met = resolved.has(req.target)
			"open":
				met = happen.has(req.target)
			_:
				if req.initially:
					met = true
				for provider in req.providers:
					if provider == n.id:
						continue
					var p := report.campaign.node(provider)
					if p == null:
						continue
					if p.kind == "case" and req.type in ["flag", "unlock"]:
						met = met or resolved.has(provider)
					elif p.kind == "case" and req.type == "resource":
						met = met or (happen.has(provider) and graph._resolves_before(provider, n.id))
					else:
						met = met or happen.has(provider)
		if met:
			continue
		var what := req.describe(name_of)
		var why := ""
		if req.type == "resolved" or req.type == "open":
			why = "it is never %s" % ("resolved" if req.type == "resolved" else "offered")
		elif req.providers.is_empty():
			why = "nothing provides it" if req.type != "resource" else "nothing ever delivers it"
		elif req.providers.size() == 1 and req.providers[0] == n.id:
			why = "only this item provides it"
		else:
			var names: PackedStringArray = []
			for provider in req.providers:
				names.append("“%s”" % name_of(provider))
			why = "only %s provide%s it, and %s" % [" or ".join(names), "s" if names.size() == 1 else "", "that never happens" if names.size() == 1 else "none of them happens"]
		if req.type == "resource":
			if not solution_blockers.has(req.solution):
				solution_blockers[req.solution] = PackedStringArray()
			solution_blockers[req.solution].append("%s (%s)" % [what, why])
		else:
			parts.append("it needs %s, but %s" % [what, why])
	for solution: Variant in solution_blockers:
		parts.append("; ".join(solution_blockers[solution]))
	return "; ".join(parts) if not parts.is_empty() else "its prerequisites can never all hold together"


## Occurrences with the same condition: the game applies them in list order. Mentioned
## once per pair, as information, unless they conflict (a warning above).
func _check_same_moment() -> void:
	var by_condition: Dictionary = {}
	for record in workspace.of_kind(StudioSchema.KIND_EVENT):
		var key := JSON.stringify(record.condition(), "", true)
		if not by_condition.has(key):
			by_condition[key] = []
		by_condition[key].append(record.id)
	for key: Variant in by_condition:
		var ids: Array = by_condition[key]
		if ids.size() > 1:
			var names: PackedStringArray = []
			for id: String in ids:
				names.append("“%s”" % name_of(id))
			_add("info", "same_moment", ids[1], "availability", "%s have the same condition, so they happen together, in list order (%s)." % [" and ".join(names), " then ".join(names)])


func _check_unread_flags() -> void:
	var read: Dictionary = {}
	for found in report.campaign.nodes.values():
		var n: StudioCampaign.Item = found
		for condition: Variant in [n.condition, n.exit]:
			if condition is Dictionary and condition.get("required_flags") is Dictionary:
				for flag: Variant in condition["required_flags"]:
					read[flag] = true
	var unread: PackedStringArray = []
	for flag: Variant in report.graph.flag_setters:
		var setter: Array = report.graph.flag_setters[flag][0]
		if not read.has(flag) and report.campaign.node(setter[0]).source == "workspace":
			unread.append(str(flag))
	if not unread.is_empty():
		unread.sort()
		_add("info", "unread_fact", "", "set_flags", "Facts set but not yet waited for by anything (fine if they are for later): %s." % ", ".join(unread))
