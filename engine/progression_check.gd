class_name ProgressionCheck
extends RefCounted
## Content reachability check (docs/schema.md §9, "Reachability"), specific to this
## build's progression rules. It explores every progression the rules allow:
##
## - start on day 1 with the resources that are unlocked_by_default;
## - apply eligible one-shot events exactly as GameSession does (repeatedly the
##   first eligible, unapplied event in manifest order);
## - at each checkpoint (start, day advance, resolution), every eligible case that
##   has not been received becomes expected, as GameSession does; an expected case
##   stays receivable even if its predicate later stops holding (a flag changed);
## - at the same checkpoints every desk drawer whose unlock predicate holds becomes
##   accessible and stays so; the player can open it at any time, so what is kept in
##   it counts as available from then on;
## - day and night (Build 013): each day starts in daytime; from daytime the night can
##   begin (a checkpoint), and from night the next day; resolutions happen only in
##   daytime (a visitor must be seated);
## - from any state, either move on (to the night, or to the next day) or resolve any unresolved case that is
##   expected and has at least one solution whose books, artifacts and map (if it
##   needs a place) are all available at that moment. A visitor case, once expected, can always be received and its
##   visitor asked back (the loader requires every visitor to have a contact), so
##   neither step needs separate exploration.
##
## Days more than one beyond the largest authored min_day change nothing, so the
## day is capped there and the exploration is finite. Story flags and the order of resolutions are
## part of each explored state, so legitimate alternative routes are found rather
## than assumed. A case is solvable only with resources available *before* it is
## resolved, so a case whose evidence arrives only through its own resolution (or
## through anything that depends on it) is reported.
##
## Reports, each naming what is missing:
## - books, maps and artifacts that never become available (for one kept in a desk
##   drawer: because the drawer never becomes accessible);
## - desk drawers with an unlock predicate that never holds;
## - cases that can never become eligible;
## - cases that can become eligible but none of whose solutions can ever be accessible;
## - events that can never happen.
## It does not judge fairness, ambiguity or fun; that needs people.
##
## Build 029: the integrated systems (telephone calls, encounters, correspondence
## replies, the story's chapters and occurrences) are treated like discoveries: each
## may happen at any checkpoint, and its effects and delivered resources then count
## (an optimistic model). Story conditions in any predicate are likewise taken as able
## to hold (Availability.may_hold_for). Whether the story's own moments can happen,
## and in what order, is StoryValidator's report; whether a recipient or request can
## become known is checked against the same predicate vocabulary at load.

## Upper bound on explored states, far above what the demo content needs.
const MAX_STATES := 20000


class _State:
	extends RefCounted
	var day := 1
	var phase: StringName = ProgressState.PHASE_DAY
	var resolved: Array[StringName] = []
	var flags: Dictionary = {}
	var available: Dictionary[StringName, bool] = {}
	var unlocked_cases: Dictionary[StringName, bool] = {}
	var applied: Array[StringName] = []
	## Cases that became expected (eligible at a checkpoint) on this path.
	var expected: Dictionary[StringName, bool] = {}
	## Desk drawers that became accessible on this path.
	var drawers: Dictionary[StringName, bool] = {}
	## Discoveries made away from the office on this path (Build 016).
	var discovered: Dictionary[StringName, bool] = {}

	func copy() -> _State:
		var other := _State.new()
		other.day = day
		other.phase = phase
		other.resolved = resolved.duplicate()
		other.flags = flags.duplicate()
		other.available = available.duplicate()
		other.unlocked_cases = unlocked_cases.duplicate()
		other.applied = applied.duplicate()
		other.expected = expected.duplicate()
		other.drawers = drawers.duplicate()
		other.discovered = discovered.duplicate()
		return other

	func key() -> String:
		var expected_ids := expected.keys()
		expected_ids.sort()
		var drawer_ids := drawers.keys()
		drawer_ids.sort()
		var discovery_ids := discovered.keys()
		discovery_ids.sort()
		var parts: Array = [day, phase, resolved, applied, expected_ids, drawer_ids, discovery_ids]
		var flag_names := flags.keys()
		flag_names.sort()
		for flag: Variant in flag_names:
			parts.append([flag, flags[flag]])
		return JSON.stringify(parts)

	func apply(effects: Effects) -> void:
		for item in effects.unlock_items:
			available[item] = true
		for case_id in effects.unlock_cases:
			unlocked_cases[case_id] = true
		for flag: Variant in effects.set_flags:
			flags[flag] = effects.set_flags[flag]


## Returns every diagnostic for the loaded library (empty when everything can be reached).
static func run(library: LibraryLoader.Result) -> PackedStringArray:
	var errors: PackedStringArray = []
	var horizon := 1
	for inquiry in library.cases:
		if inquiry.availability:
			horizon = maxi(horizon, inquiry.availability.min_day)
	for event in library.events:
		horizon = maxi(horizon, event.availability.min_day)
	if library.atlas:
		for place in library.atlas.locations:
			if place.availability:
				horizon = maxi(horizon, place.availability.min_day)
			for view in place.viewpoints:
				for item in view.features:
					if item.availability:
						horizon = maxi(horizon, item.availability.min_day)
	if library.desk:
		for drawer in library.desk.drawers:
			if drawer.unlock:
				horizon = maxi(horizon, drawer.unlock.min_day)

	var start := _State.new()
	for resource_id in library.default_resources():
		start.available[resource_id] = true
	_settle(library, start)

	var ever_available: Dictionary[StringName, bool] = {}
	var ever_eligible: Dictionary[StringName, bool] = {}
	var ever_solvable: Dictionary[StringName, bool] = {}
	var ever_applied: Dictionary[StringName, bool] = {}
	var ever_unlocked: Dictionary[StringName, bool] = {}
	var ever_discovered: Dictionary[StringName, bool] = {}
	var seen: Dictionary[String, bool] = {start.key(): true}
	var queue: Array[_State] = [start]
	var explored := 0
	while not queue.is_empty():
		if explored >= MAX_STATES:
			errors.append("Reachability check stopped after %d progression states; its results are incomplete. Simplify the case and event dependencies or raise ProgressionCheck.MAX_STATES." % MAX_STATES)
			break
		var state: _State = queue.pop_front()
		explored += 1
		for resource_id: StringName in state.available:
			ever_available[resource_id] = true
		for event_id in state.applied:
			ever_applied[event_id] = true
		for drawer_id: StringName in state.drawers:
			ever_unlocked[drawer_id] = true
		for discovery_id: StringName in state.discovered:
			ever_discovered[discovery_id] = true
		var next: Array[_State] = []
		if state.phase == ProgressState.PHASE_DAY:
			var evening := state.copy()
			evening.phase = ProgressState.PHASE_NIGHT
			_settle(library, evening)
			next.append(evening)
		elif state.day <= horizon:
			# One day past the last authored min_day: a daytime predicate that needs
			# something from the last night can still hold the next morning.
			var later := state.copy()
			later.day += 1
			later.phase = ProgressState.PHASE_DAY
			_settle(library, later)
			next.append(later)
		for inquiry in library.cases:
			if state.resolved.has(inquiry.id) or not state.expected.has(inquiry.id):
				continue
			ever_eligible[inquiry.id] = true
			if state.phase != ProgressState.PHASE_DAY:
				continue
			if _solvable(library, inquiry, state.available):
				ever_solvable[inquiry.id] = true
				var after := state.copy()
				after.resolved.append(inquiry.id)
				after.apply(inquiry.effects)
				_settle(library, after)
				next.append(after)
		for candidate in next:
			var key := candidate.key()
			if not seen.has(key):
				seen[key] = true
				queue.append(candidate)

	var unlockers := _unlockers(library)
	var resource_ids: Array[StringName] = []
	for book in library.books:
		resource_ids.append(book.id)
	for map in library.maps:
		resource_ids.append(map.id)
	for artifact in library.artifacts:
		resource_ids.append(artifact.id)
	for resource_id in resource_ids:
		if ever_available.has(resource_id):
			continue
		var drawer_id := library.drawer_of(resource_id)
		if drawer_id != &"":
			var drawer := library.desk.drawer(drawer_id) if library.desk else null
			errors.append("%s is kept in desk drawer %s, which %s, so it can never be found." % [resource_id, drawer_id,
				"is not part of the desk" if drawer == null else
				"has no unlock condition (it stays locked)" if drawer.unlock == null else "can never become accessible"])
			continue
		var sources: Array = unlockers.get(resource_id, [])
		if sources.is_empty():
			errors.append("%s is not unlocked_by_default and nothing in this library unlocks it, so it can never become available." % resource_id)
		else:
			errors.append("%s is unlocked only by %s, which can never happen, so it can never become available." % [
				resource_id, " or ".join(sources)])

	var flag_setters := _flag_setters(library)
	for inquiry in library.cases:
		if not ever_eligible.has(inquiry.id):
			errors.append("%s: %s can never become eligible: %s" % [inquiry.source_path, inquiry.id,
				_why_never(inquiry.availability, unlockers.get(inquiry.id, []), flag_setters, "explicit unlock_cases effect")])
		elif not ever_solvable.has(inquiry.id):
			errors.append("%s: no solution of %s can be reached: %s" % [inquiry.source_path, inquiry.id,
				_why_unsolvable(library, inquiry, unlockers, ever_available)])
	for event in library.events:
		if not ever_applied.has(event.id):
			errors.append("%s: %s can never happen: %s" % [event.source_path, event.id,
				_why_never(event.availability, [], flag_setters, "")])
	if library.desk:
		for drawer in library.desk.drawers:
			if drawer.unlock != null and not ever_unlocked.has(drawer.id):
				errors.append("%s: drawer %s can never become accessible: %s" % [library.desk.source_path, drawer.id,
					_why_never(drawer.unlock, [], flag_setters, "")])
	if library.atlas:
		for found in library.atlas.discoveries():
			if not ever_discovered.has(found.id):
				var place := library.atlas.location_of_feature(library.atlas.feature_of_discovery(found.id).id)
				errors.append("%s: discovery %s can never be made: its place or feature never becomes available." % [place.source_path, found.id])
	return errors


## Discoveries away from the office (Build 016) can be made at any moment their place
## can be reached and their feature is there, and only add things, so the check makes
## every such discovery at once (the player may also never travel; nothing in the
## office depends on travel unless the content says so). Returns true if one changed
## the state.
static func _discover(library: LibraryLoader.Result, state: _State) -> bool:
	if library.atlas == null:
		return false
	var reached: Array[StringName] = [AtlasLoader.HOME_ID]
	var index := 0
	while index < reached.size():
		for to in library.atlas.routes_from(reached[index]):
			var place := library.atlas.location(to)
			if place and not reached.has(to) \
					and (place.availability == null or place.availability.may_hold_for(state.day, state.resolved, state.flags, state.phase)):
				reached.append(to)
		index += 1
	var changed := false
	for location_id in reached:
		var place := library.atlas.location(location_id)
		if place == null:
			continue
		for view in place.viewpoints:
			for item in view.features:
				if item.discovery == null or state.discovered.has(item.discovery.id):
					continue
				if item.availability and not item.availability.may_hold_for(state.day, state.resolved, state.flags, state.phase):
					continue
				state.discovered[item.discovery.id] = true
				state.apply(item.discovery.effects)
				changed = true
	return changed


## A checkpoint: applies eligible events until none is left, in the same order as
## GameSession, then records every eligible case as expected.
static func _settle(library: LibraryLoader.Result, state: _State) -> void:
	var applied_one := true
	while applied_one:
		applied_one = false
		for event in library.events:
			if not state.applied.has(event.id) and event.availability.may_hold_for(state.day, state.resolved, state.flags, state.phase):
				state.applied.append(event.id)
				state.apply(event.effects)
				applied_one = true
				break
		if not applied_one:
			applied_one = _discover(library, state)
		if not applied_one:
			applied_one = _integrated(library, state)
	for inquiry in library.cases:
		if not state.resolved.has(inquiry.id) and _eligible(inquiry, state):
			state.expected[inquiry.id] = true
	if library.desk:
		for drawer in library.desk.drawers:
			if drawer.unlock != null and not state.drawers.has(drawer.id) \
					and drawer.unlock.may_hold_for(state.day, state.resolved, state.flags, state.phase):
				state.drawers[drawer.id] = true
				for resource_id in library.resources_in_drawer(drawer.id):
					state.available[resource_id] = true


## Calls, encounters, replies and story moments (Build 029): each applies once, at
## the first checkpoint where it is considered, with its delivered resources.
## Returns true if one changed the state.
static func _integrated(library: LibraryLoader.Result, state: _State) -> bool:
	for source: Array in integrated_sources(library):
		var key := StringName("integrated:" + String(source[0]))
		if state.discovered.has(key):
			continue
		state.discovered[key] = true
		var effects: Effects = source[1]
		if effects != null:
			state.apply(effects)
		var delivery: DeliveryData = source[2]
		if delivery != null:
			for resource_id in delivery.contents:
				state.available[resource_id] = true
		return true
	return false


## [id, Effects or null, DeliveryData or null] for every integrated source of effects
## or resources, in a stable order.
static func integrated_sources(library: LibraryLoader.Result) -> Array:
	var out: Array = []
	for call in library.calls:
		out.append([call.id, call.effects, null])
		for outcome: StringName in call.outcome_effects:
			out.append(["%s/%s" % [call.id, outcome], call.outcome_effects[outcome], null])
	for encounter in library.encounters:
		out.append([encounter.id, encounter.effects, null])
		for outcome: StringName in encounter.outcome_effects:
			out.append(["%s/%s" % [encounter.id, outcome], encounter.outcome_effects[outcome], null])
	if library.correspondence != null:
		for request in library.correspondence.requests:
			out.append([request.id, request.reply.effects, request.reply.delivery])
	if library.story != null:
		for chapter in library.story.chapters:
			out.append([chapter.id, chapter.on_enter, null])
		for occurrence in library.story.occurrences:
			out.append([occurrence.id, occurrence.effects, occurrence.delivery])
	return out


static func _eligible(inquiry: CaseData, state: _State) -> bool:
	if state.unlocked_cases.has(inquiry.id):
		return true
	return inquiry.availability != null and inquiry.availability.may_hold_for(state.day, state.resolved, state.flags, state.phase)


static func _solvable(library: LibraryLoader.Result, inquiry: CaseData, available: Dictionary[StringName, bool]) -> bool:
	for solution in inquiry.solutions:
		if _missing(library, solution, available).is_empty():
			return true
	return false


## Resources a solution needs that are not in `available`.
static func _missing(library: LibraryLoader.Result, solution: CaseData.Solution, available: Dictionary[StringName, bool]) -> Array[StringName]:
	var missing: Array[StringName] = []
	var needed: Array[StringName] = []
	if solution.map_id != &"":
		needed.append(solution.map_id)
	for evidence_id in solution.required_evidence:
		needed.append(library.evidence_resource(evidence_id))
	for resource_id in needed:
		if not available.has(resource_id) and not missing.has(resource_id):
			missing.append(resource_id)
	return missing


## Resource or case ID -> the cases and events whose effects unlock it.
static func _unlockers(library: LibraryLoader.Result) -> Dictionary:
	var sources := {}
	var add := func(target: StringName, source: StringName) -> void:
		if not sources.has(target):
			sources[target] = []
		sources[target].append(String(source))
	for inquiry in library.cases:
		for item in inquiry.effects.unlock_items:
			add.call(item, inquiry.id)
		for case_id in inquiry.effects.unlock_cases:
			add.call(case_id, inquiry.id)
	for event in library.events:
		for item in event.effects.unlock_items:
			add.call(item, event.id)
		for case_id in event.effects.unlock_cases:
			add.call(case_id, event.id)
	if library.atlas:
		for found in library.atlas.discoveries():
			for item in found.effects.unlock_items:
				add.call(item, found.id)
	for source: Array in integrated_sources(library):
		var effects: Effects = source[1]
		if effects != null:
			for item in effects.unlock_items:
				add.call(item, StringName(source[0]))
			for case_id in effects.unlock_cases:
				add.call(case_id, StringName(source[0]))
		var delivery: DeliveryData = source[2]
		if delivery != null:
			for item in delivery.contents:
				add.call(item, StringName(source[0]))
	return sources


static func _flag_setters(library: LibraryLoader.Result) -> Dictionary:
	var setters := {}
	for inquiry in library.cases:
		for flag: Variant in inquiry.effects.set_flags:
			setters[flag] = true
	for event in library.events:
		for flag: Variant in event.effects.set_flags:
			setters[flag] = true
	if library.atlas:
		for found in library.atlas.discoveries():
			for flag: Variant in found.effects.set_flags:
				setters[flag] = true
	for source: Array in integrated_sources(library):
		var effects: Effects = source[1]
		if effects != null:
			for flag: Variant in effects.set_flags:
				setters[flag] = true
	return setters


static func _why_never(availability: Availability, unlocked_by: Array, flag_setters: Dictionary, unlock_route: String) -> String:
	var reasons: PackedStringArray = []
	if availability == null:
		reasons.append("it has no availability predicate")
	else:
		reasons.append("its availability (%s) never holds in any reachable progression" % availability.describe())
		for flag: Variant in availability.required_flags:
			if not flag_setters.has(flag):
				reasons.append("nothing sets flag %s" % flag)
	if not unlock_route.is_empty():
		if unlocked_by.is_empty():
			reasons.append("and no %s names it" % unlock_route)
		else:
			reasons.append("and %s, which would unlock it, can never happen" % " or ".join(unlocked_by))
	return "; ".join(reasons) + "."


static func _why_unsolvable(library: LibraryLoader.Result, inquiry: CaseData, unlockers: Dictionary,
		ever_available: Dictionary[StringName, bool]) -> String:
	var parts: PackedStringArray = []
	for i in inquiry.solutions.size():
		var missing := _missing(library, inquiry.solutions[i], {})
		var blockers: PackedStringArray = []
		for resource_id in missing:
			if library.default_resources().has(resource_id):
				continue
			var sources: Array = unlockers.get(resource_id, [])
			if sources.is_empty():
				blockers.append("%s, which nothing unlocks" % resource_id)
			elif sources == [String(inquiry.id)]:
				blockers.append("%s, which only this case unlocks" % resource_id)
			elif ever_available.has(resource_id):
				blockers.append("%s, which is never available while this case is eligible and unresolved (unlocked by %s)" % [resource_id, " or ".join(sources)])
			else:
				blockers.append("%s, which never becomes available (unlocked by %s)" % [resource_id, " or ".join(sources)])
		parts.append("solution %d needs %s" % [i + 1, "; ".join(blockers) if not blockers.is_empty() else "nothing unavailable (check its eligibility)"])
	return "each needs a resource that is never available while the case is unresolved: " + "; ".join(parts) + "."
