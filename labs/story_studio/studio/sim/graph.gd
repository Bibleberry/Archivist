class_name StudioGraph
extends RefCounted
## Who depends on whom, read from conditions and effects, for the editor's "depends on"
## and "leads to" links and for the proven checks (impossible prerequisites, cycles).
##
## A requirement is one thing an item's condition (or a case's solution) needs. Its
## providers are the items whose effects or happening can satisfy it: for a flag, the
## items that set it to that value; for a resolved inquiry, the inquiry; for a resource,
## whatever unlocks it. Several providers are alternatives (OR); several requirements
## must all hold (AND).

class Requirement:
	extends RefCounted
	## resolved, open, flag, after, chapter, unlock (an inquiry with no predicate),
	## resource (evidence for a solution), place, action
	var type := ""
	var target := ""
	var value: Variant = null
	var providers: PackedStringArray = []
	## For a case's solutions: which solution this resource belongs to (-1 otherwise).
	var solution := -1
	## Provided from the start (a default resource).
	var initially := false

	func describe(name_of: Callable) -> String:
		var n := func(id: String) -> String:
			return str(name_of.call(id)) if name_of.is_valid() else id
		match type:
			"resolved":
				return "“%s” resolved" % n.call(target)
			"open":
				return "“%s” open" % n.call(target)
			"flag":
				return "flag %s = %s" % [target, JSON.stringify(value)]
			"after":
				return "“%s” having happened" % n.call(target)
			"chapter":
				return "chapter “%s”" % n.call(target)
			"unlock":
				return "an unlock_cases effect naming it"
			"resource":
				return "%s available (solution %d)" % [n.call(target), solution + 1]
			"place", "action":
				return "%s %s" % [type, n.call(target)]
		return target


var campaign: StudioCampaign
## node id -> Array[Requirement]
var requirements: Dictionary = {}
## flag -> [[node id, value]]
var flag_setters: Dictionary = {}
## item or case id -> PackedStringArray of node ids whose effects unlock it
var unlockers: Dictionary = {}


static func build(source: StudioCampaign) -> StudioGraph:
	var graph := StudioGraph.new()
	graph.campaign = source
	graph._build()
	return graph


func _build() -> void:
	for found in campaign.nodes.values():
		var n: StudioCampaign.Item = found
		var flags: Variant = n.effects.get("set_flags")
		if flags is Dictionary:
			for flag: Variant in flags:
				if not flag_setters.has(flag):
					flag_setters[flag] = []
				flag_setters[flag].append([n.id, flags[flag]])
		for list_name: String in ["unlock_items", "unlock_cases"]:
			var list: Variant = n.effects.get(list_name)
			if list is Array:
				for target: Variant in list:
					if not unlockers.has(str(target)):
						unlockers[str(target)] = PackedStringArray()
					if not (unlockers[str(target)] as PackedStringArray).has(n.id):
						unlockers[str(target)].append(n.id)
	for found in campaign.nodes.values():
		var n: StudioCampaign.Item = found
		requirements[n.id] = _requirements_of(n)


func _requirements_of(n: StudioCampaign.Item) -> Array[Requirement]:
	var found: Array[Requirement] = []
	var condition: Variant = n.condition
	if n.kind == "case" and condition == null:
		found.append(_req("unlock", n.id, null, unlockers.get(n.id, PackedStringArray())))
	if condition is Dictionary:
		for case_id: Variant in StudioConditions._list(condition.get("required_resolved_cases")):
			found.append(_req("resolved", str(case_id), null, PackedStringArray([str(case_id)])))
		for case_id: Variant in StudioConditions._list(condition.get("required_open_cases")):
			found.append(_req("open", str(case_id), null, PackedStringArray([str(case_id)])))
		var flags: Variant = condition.get("required_flags")
		if flags is Dictionary:
			for flag: Variant in flags:
				var providers: PackedStringArray = []
				for setter: Array in flag_setters.get(flag, []):
					if StudioConditions._same(setter[1], flags[flag]):
						providers.append(setter[0])
				found.append(_req("flag", str(flag), flags[flag], providers))
		if condition.get("after_occurrence") is Dictionary:
			var other := str(condition["after_occurrence"].get("id", ""))
			found.append(_req("after", other, null, PackedStringArray([other])))
		if condition.get("in_chapter") is String:
			found.append(_req("chapter", str(condition["in_chapter"]), null, PackedStringArray([str(condition["in_chapter"])])))
	if n.kind == "case":
		for i in n.solutions.size():
			for resource: String in n.solutions[i]["resources"]:
				var req := _req("resource", resource, null, unlockers.get(resource, PackedStringArray()))
				req.solution = i
				req.initially = campaign.defaults.has(resource)
				found.append(req)
	return found


func _req(type: String, target: String, value: Variant, providers: PackedStringArray) -> Requirement:
	var req := Requirement.new()
	req.type = type
	req.target = target
	req.value = value
	req.providers = providers
	return req


## [[provider id, why]] for an item: what it depends on.
func dependencies(id: String) -> Array:
	var out: Array = []
	var seen: Dictionary[String, bool] = {}
	for req: Requirement in requirements.get(id, []):
		for provider in req.providers:
			if provider != id and not seen.has(provider):
				seen[provider] = true
				out.append([provider, req.type if req.type != "flag" else "flag " + req.target])
	var n := campaign.node(id)
	if n and n.kind == "chapter":
		var index := campaign.chapters.find(n)
		if index > 0:
			out.append([campaign.chapters[index - 1].id, "previous chapter"])
	return out


## [[dependent id, why]] for an item: what depends on it.
func dependents(id: String) -> Array:
	var out: Array = []
	for other: Variant in requirements:
		if other == id:
			continue
		for req: Requirement in requirements[other]:
			if req.providers.has(id):
				out.append([str(other), req.type if req.type != "flag" else "flag " + req.target])
				break
	return out


# --- Proven checks ------------------------------------------------------------------------------

## The structural fixed point: everything that could ever happen if days were endless and
## every choice were available. Anything outside it can never happen, whatever the
## player does (the calendar and phases only restrict further), so its diagnosis is a
## proof, not a guess. Returns {"happen": {id: true}, "resolved": {case id: true}}.
func fixed_point() -> Dictionary:
	var happen: Dictionary[String, bool] = {}
	var resolved: Dictionary[String, bool] = {}
	var changed := true
	while changed:
		changed = false
		for found in campaign.nodes.values():
			var n: StudioCampaign.Item = found
			if not happen.has(n.id) and _can_happen(n, happen, resolved):
				happen[n.id] = true
				changed = true
			if n.kind == "case" and happen.has(n.id) and not resolved.has(n.id) and _can_resolve(n, happen):
				resolved[n.id] = true
				changed = true
	return {"happen": happen, "resolved": resolved}


func _can_happen(n: StudioCampaign.Item, happen: Dictionary[String, bool], resolved: Dictionary[String, bool]) -> bool:
	if n.condition is Dictionary:
		var c: Dictionary = n.condition
		if c.get("min_day") is int and c.get("max_day") is int and int(c["min_day"]) > int(c["max_day"]):
			return false
	if n.kind == "chapter":
		var index := campaign.chapters.find(n)
		if index > 0:
			var previous := campaign.chapters[index - 1]
			if not happen.has(previous.id) or previous.exit == null:
				return false
			if not _condition_satisfiable(previous.exit, previous.id, happen, resolved):
				return false
	for req: Requirement in requirements.get(n.id, []):
		if req.type == "resource":
			continue
		if not _requirement_met(req, n.id, happen, resolved):
			return false
	return true


func _condition_satisfiable(condition: Variant, owner: String, happen: Dictionary[String, bool], resolved: Dictionary[String, bool]) -> bool:
	var probe := StudioCampaign.Item.new()
	probe.id = owner + "#exit"
	probe.kind = "event"
	probe.condition = condition
	for req in _requirements_of(probe):
		if not _requirement_met(req, owner, happen, resolved):
			return false
	return true


func _requirement_met(req: Requirement, owner: String, happen: Dictionary[String, bool], resolved: Dictionary[String, bool]) -> bool:
	match req.type:
		"resolved":
			return resolved.has(req.target)
		"open":
			return happen.has(req.target)
	for provider in req.providers:
		if provider == owner:
			continue
		var provider_node := campaign.node(provider)
		if provider_node == null:
			continue
		if provider_node.kind == "case" and req.type in ["flag", "unlock"]:
			if resolved.has(provider):
				return true
		elif happen.has(provider):
			return true
	return false


func _can_resolve(n: StudioCampaign.Item, happen: Dictionary[String, bool]) -> bool:
	for i in n.solutions.size():
		var ok := true
		for req: Requirement in requirements.get(n.id, []):
			if req.type != "resource" or req.solution != i:
				continue
			if req.target.is_empty():
				ok = false
				break
			if req.initially:
				continue
			var provided := false
			for provider in req.providers:
				var provider_node := campaign.node(provider)
				if provider == n.id or provider_node == null:
					continue
				if provider_node.kind == "case":
					provided = provided or (happen.has(provider) and provider != n.id and _resolves_before(provider, n.id))
				elif happen.has(provider):
					provided = true
			if not provided:
				ok = false
				break
		if ok:
			return true
	return false


## A case can supply another's evidence only if it does not itself need that case resolved
## first (a two-case loop is caught as a cycle).
func _resolves_before(provider: String, case_id: String) -> bool:
	for req: Requirement in requirements.get(provider, []):
		if req.type == "resolved" and req.target == case_id:
			return false
	return true


## Strongly connected groups among `ids` along their unmet providers (Tarjan). Returns
## Array of PackedStringArray, each a cycle of two or more items, or one item that
## requires itself.
func cycles_among(ids: Dictionary) -> Array:
	_t_ids = ids
	_t_index = 0
	_t_indices = {}
	_t_low = {}
	_t_stack = []
	_t_on_stack = {}
	_t_groups = []
	for id: Variant in ids:
		if not _t_indices.has(str(id)):
			_t_visit(str(id))
	return _t_groups


var _t_ids: Dictionary = {}
var _t_index := 0
var _t_indices: Dictionary = {}
var _t_low: Dictionary = {}
var _t_stack: Array[String] = []
var _t_on_stack: Dictionary = {}
var _t_groups: Array = []


func _t_edges(id: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for req: Requirement in requirements.get(id, []):
		for provider in req.providers:
			if _t_ids.has(provider) and not out.has(provider):
				out.append(provider)
	var n := campaign.node(id)
	if n and n.kind == "chapter":
		var at := campaign.chapters.find(n)
		if at > 0 and _t_ids.has(campaign.chapters[at - 1].id) and not out.has(campaign.chapters[at - 1].id):
			out.append(campaign.chapters[at - 1].id)
	return out


func _t_visit(v: String) -> void:
	_t_indices[v] = _t_index
	_t_low[v] = _t_index
	_t_index += 1
	_t_stack.append(v)
	_t_on_stack[v] = true
	var edges := _t_edges(v)
	for w in edges:
		if not _t_indices.has(w):
			_t_visit(w)
			_t_low[v] = mini(_t_low[v], _t_low[w])
		elif _t_on_stack.has(w):
			_t_low[v] = mini(_t_low[v], _t_indices[w])
	if _t_low[v] == _t_indices[v]:
		var group: PackedStringArray = []
		while true:
			var w: String = _t_stack.pop_back()
			_t_on_stack.erase(w)
			group.append(w)
			if w == v:
				break
		if group.size() > 1 or edges.has(v):
			group.reverse()
			_t_groups.append(group)
