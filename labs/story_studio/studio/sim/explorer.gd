class_name StudioExplorer
extends RefCounted
## The studio's preview of how a campaign can unfold: a bounded exploration of every
## progression the rules allow, used for the overview ("what can happen on day 3 at
## night?"), for warnings about reachability, ordering and chapters, and to find a path
## to a later scenario.
##
## For the accepted vocabulary it follows the game's own rules (GameSession and
## ProgressionCheck): days advance one at a time through daytime and night; at each
## checkpoint (start, evening, next morning, a resolution) the first eligible unapplied
## event in order is applied until none is left, then every eligible inquiry becomes
## expected; an expected inquiry can be taken on in daytime and resolved in daytime
## once one of its solutions' resources are all available. Nothing has a deadline.
##
## Provisional adapters (clearly not the game's): chapters advance at checkpoints while
## the current chapter's exit and the next one's entrance both hold (Build 015's rule);
## conversations happen like events, after them, and are assumed answered; a place or
## action trigger is a choice the player can make at any time once its target is
## available; `after_occurrence` counts days since the other occurrence happened.
## The game's desk is not simulated: what its drawers hold counts as available.
##
## Results are what the exploration saw within its limits (horizon days, state cap). The
## preview never proves a campaign reachable or good; the game's ProgressionCheck,
## run on the export by the bridge, is the authority for the accepted subset.

const MAX_STATES := 12000
const PHASES: Array[String] = ["day", "night"]


class State:
	extends RefCounted
	var day := 1
	var phase := "day"
	var resolved: Array[String] = []
	var received: Array[String] = []
	var flags: Dictionary = {}
	var available: Dictionary[String, bool] = {}
	var unlocked_cases: Dictionary[String, bool] = {}
	## occurrence (event or conversation) id -> day it happened
	var happened: Dictionary = {}
	var expected: Dictionary[String, bool] = {}
	var chapter_index := -1
	var actions: Dictionary = {}

	func copy() -> State:
		var other := State.new()
		other.day = day
		other.phase = phase
		other.resolved = resolved.duplicate()
		other.received = received.duplicate()
		other.flags = flags.duplicate()
		other.available = available.duplicate()
		other.unlocked_cases = unlocked_cases.duplicate()
		other.happened = happened.duplicate()
		other.expected = expected.duplicate()
		other.chapter_index = chapter_index
		other.actions = actions.duplicate()
		return other

	func key() -> String:
		var flag_names := flags.keys()
		flag_names.sort()
		var flag_parts: Array = []
		for flag: Variant in flag_names:
			flag_parts.append([flag, flags[flag]])
		var happened_ids := happened.keys()
		happened_ids.sort()
		var happened_parts: Array = []
		for id: Variant in happened_ids:
			happened_parts.append([id, happened[id]])
		var expected_ids := expected.keys()
		expected_ids.sort()
		var action_ids := actions.keys()
		action_ids.sort()
		var sorted_received := received.duplicate()
		sorted_received.sort()
		var sorted_resolved := resolved.duplicate()
		sorted_resolved.sort()
		return JSON.stringify([day, phase, sorted_resolved, sorted_received, flag_parts, happened_parts,
			expected_ids, chapter_index, action_ids])

	func facts(campaign: StudioCampaign) -> StudioConditions.Facts:
		var f := StudioConditions.Facts.new()
		f.day = day
		f.phase = phase
		f.resolved = resolved
		f.received = received
		f.flags = flags
		f.happened = happened
		f.actions = actions
		f.current_chapter = campaign.chapters[chapter_index].id if chapter_index >= 0 and chapter_index < campaign.chapters.size() else ""
		return f

	func apply(effects: Dictionary) -> void:
		var items: Variant = effects.get("unlock_items")
		if items is Array:
			for item: Variant in items:
				available[str(item)] = true
		var cases: Variant = effects.get("unlock_cases")
		if cases is Array:
			for case_id: Variant in cases:
				unlocked_cases[str(case_id)] = true
		var flag_values: Variant = effects.get("set_flags")
		if flag_values is Dictionary:
			for flag: Variant in flag_values:
				flags[flag] = flag_values[flag]


## A step from one state to the next, in terms the bridge can replay in the real game
## where it is one of the game's own actions.
class Move:
	extends RefCounted
	## evening, next_day, take_on, resolve, action
	var kind := ""
	var target := ""
	var solution := 0
	var label := ""
	## Whether the game can perform this step today (actions are provisional).
	var accepted := true

	func to_dict() -> Dictionary:
		var out := {"do": kind}
		if not target.is_empty():
			out["case" if kind in ["take_on", "resolve"] else "target"] = target
		if kind == "resolve":
			out["solution"] = solution
		return out


var campaign: StudioCampaign
var horizon := 1
var complete := true
var explored := 0
## id -> {"day:phase": true}: where an occurrence happened, an inquiry became expected,
## or a chapter began, on some explored progression.
var cells: Dictionary = {}
## id -> [day, phase] earliest seen.
var earliest: Dictionary = {}
## case id -> [day, phase] earliest it could be resolved.
var earliest_resolved: Dictionary = {}
var ever_solvable: Dictionary[String, bool] = {}
var ever_available: Dictionary[String, bool] = {}
## Items filed under a chapter that happened while an earlier chapter was current:
## id -> [chapter they happened in (label), day].
var before_chapter: Dictionary = {}
## Ordering conflicts: [[event a, event b, flag]] applied at one checkpoint and setting
## the same flag to different values (the outcome depends on their order).
var conflicts: Array = []
## Actions (place and action triggers) the conditions mention: "visit:x", "read_page:y".
var action_targets: Array[String] = []

var _seen: Dictionary[String, bool] = {}
## state key -> [parent key, Move]
var _parents: Dictionary = {}
var _states: Dictionary = {}
var _conflict_keys: Dictionary[String, bool] = {}


static func run(source: StudioCampaign, horizon_days: int) -> StudioExplorer:
	var explorer := StudioExplorer.new()
	explorer.campaign = source
	explorer._explore(horizon_days)
	return explorer


func happened_ever(id: String) -> bool:
	return cells.has(id)


func start_state() -> State:
	var start := State.new()
	for id: String in campaign.defaults:
		start.available[id] = true
	settle(start)
	return start


func _explore(horizon_days: int) -> void:
	horizon = maxi(1, horizon_days)
	for found in campaign.nodes.values():
		var n: StudioCampaign.Item = found
		if n.condition is Dictionary and n.condition.get("min_day") is int:
			horizon = maxi(horizon, int(n.condition["min_day"]) + 1)
		_collect_actions(n.condition)
		if n.kind == "chapter":
			_collect_actions(n.exit)
	var start := start_state()
	_seen[start.key()] = true
	_states[start.key()] = start
	var queue: Array[State] = [start]
	while not queue.is_empty():
		if explored >= MAX_STATES:
			complete = false
			break
		var state: State = queue.pop_front()
		explored += 1
		for id: String in state.available:
			ever_available[id] = true
		for step in moves(state):
			var next: State = step[1]
			var key := next.key()
			if not _seen.has(key):
				_seen[key] = true
				_parents[key] = [state.key(), step[0]]
				_states[key] = next
				queue.append(next)


func _collect_actions(condition: Variant) -> void:
	if not condition is Dictionary:
		return
	if condition.get("at_place") is String:
		var key := "visit:" + str(condition["at_place"])
		if not action_targets.has(key):
			action_targets.append(key)
	if condition.get("after_action") is Dictionary:
		var key := StudioConditions.action_key(condition["after_action"])
		if not action_targets.has(key):
			action_targets.append(key)


## Every state that can follow `state`, as [Move, State] pairs.
func moves(state: State) -> Array:
	var out: Array = []
	if state.phase == "day":
		var evening := state.copy()
		evening.phase = "night"
		settle(evening)
		out.append([_move("evening", "", "Close for the evening"), evening])
	elif state.day <= horizon:
		var morning := state.copy()
		morning.day += 1
		morning.phase = "day"
		settle(morning)
		out.append([_move("next_day", "", "Turn to day %d" % (state.day + 1)), morning])
	if state.phase == "day":
		for n in campaign.cases:
			if state.expected.has(n.id) and not state.received.has(n.id):
				var taken := state.copy()
				taken.received.append(n.id)
				settle(taken)
				out.append([_move("take_on", n.id, "Take on “%s”" % n.label), taken])
		for n in campaign.cases:
			if not state.received.has(n.id) or state.resolved.has(n.id):
				continue
			var index := solvable_solution(n, state)
			if index >= 0:
				ever_solvable[n.id] = true
				_note_earliest(earliest_resolved, n.id, state)
				var after := state.copy()
				after.resolved.append(n.id)
				after.apply(n.effects)
				settle(after)
				var step := _move("resolve", n.id, "Resolve “%s” (solution %d)" % [n.label, index + 1])
				step.solution = index
				out.append([step, after])
	for key in action_targets:
		if state.actions.has(key) or not _action_possible(key, state):
			continue
		var acted := state.copy()
		acted.actions[key] = state.day
		settle(acted)
		var step := _move("action", key, _action_label(key))
		step.accepted = false
		out.append([step, acted])
	return out


func _move(kind: String, target: String, label: String) -> Move:
	var step := Move.new()
	step.kind = kind
	step.target = target
	step.label = label
	return step


func _action_possible(key: String, state: State) -> bool:
	var parts := key.split(":", true, 1)
	var target := parts[1] if parts.size() > 1 else ""
	if parts[0] == "visit" and not target.begins_with("loc_"):
		return true
	if parts[0] == "open_drawer":
		return true
	var holder := campaign.resource_of(target)
	return holder.is_empty() or state.available.has(holder)


func _action_label(key: String) -> String:
	var parts := key.split(":", true, 1)
	var target := parts[1] if parts.size() > 1 else ""
	match parts[0]:
		"visit":
			return "Go to %s (provisional)" % target
		"read_page":
			return "Read %s (provisional trigger)" % target
		"look_at_view":
			return "Look at %s (provisional trigger)" % target
		"inspect_pin":
			return "Inspect %s (provisional trigger)" % target
		"open_drawer":
			return "Open %s (provisional trigger)" % target
	return key


## The first solution whose resources are all available, or -1.
func solvable_solution(n: StudioCampaign.Item, state: State) -> int:
	for i in n.solutions.size():
		var ok := true
		for resource: String in n.solutions[i]["resources"]:
			if resource.is_empty() or not state.available.has(resource):
				ok = false
				break
		if ok:
			return i
	return -1


func is_eligible(n: StudioCampaign.Item, state: State) -> bool:
	if state.unlocked_cases.has(n.id):
		return true
	return n.condition != null and StudioConditions.holds(n.condition, state.facts(campaign))


## A checkpoint: chapters, then events (first eligible in order, repeatedly), then
## conversations, until nothing changes; then eligible inquiries become expected.
func settle(state: State) -> void:
	var applied_here: Array[String] = []
	var changed := true
	while changed:
		changed = false
		if _advance_chapter(state):
			changed = true
			continue
		for n in campaign.events:
			if not state.happened.has(n.id) and n.condition != null and StudioConditions.holds(n.condition, state.facts(campaign)):
				_happen(state, n, applied_here)
				changed = true
				break
		if changed:
			continue
		for n in campaign.conversations:
			if not state.happened.has(n.id) and n.condition != null and StudioConditions.holds(n.condition, state.facts(campaign)):
				_happen(state, n, applied_here)
				changed = true
				break
	for n in campaign.cases:
		if not state.resolved.has(n.id) and not state.received.has(n.id) and not state.expected.has(n.id) and is_eligible(n, state):
			state.expected[n.id] = true
			_note(n, state)
	_check_conflicts(applied_here)


func _advance_chapter(state: State) -> bool:
	var chapters := campaign.chapters
	if chapters.is_empty():
		return false
	var next_index := state.chapter_index + 1
	if next_index >= chapters.size():
		return false
	var facts := state.facts(campaign)
	if state.chapter_index >= 0:
		var current := chapters[state.chapter_index]
		if current.exit == null or not StudioConditions.holds(current.exit, facts):
			return false
	var next := chapters[next_index]
	if next.condition != null and not StudioConditions.holds(next.condition, facts):
		return false
	state.chapter_index = next_index
	state.apply(next.effects)
	_note(next, state)
	return true


func _happen(state: State, n: StudioCampaign.Item, applied_here: Array[String]) -> void:
	state.happened[n.id] = state.day
	state.apply(n.effects)
	applied_here.append(n.id)
	_note(n, state)


func _note(n: StudioCampaign.Item, state: State) -> void:
	var cell := "%d:%s" % [state.day, state.phase]
	if not cells.has(n.id):
		cells[n.id] = {}
	cells[n.id][cell] = true
	_note_earliest(earliest, n.id, state)
	if not n.chapter.is_empty():
		var filed := -1
		for i in campaign.chapters.size():
			if campaign.chapters[i].id == n.chapter:
				filed = i
		if filed >= 0 and state.chapter_index < filed and not before_chapter.has(n.id):
			var now := campaign.chapters[state.chapter_index].label if state.chapter_index >= 0 else "before the first chapter"
			before_chapter[n.id] = [now, state.day]


func _note_earliest(table: Dictionary, id: String, state: State) -> void:
	var here := [state.day, state.phase]
	if not table.has(id) or _before(here, table[id]):
		table[id] = here


static func _before(a: Array, b: Array) -> bool:
	return int(a[0]) < int(b[0]) or (int(a[0]) == int(b[0]) and PHASES.find(a[1]) < PHASES.find(b[1]))


func _check_conflicts(applied_here: Array[String]) -> void:
	for i in applied_here.size():
		for j in range(i + 1, applied_here.size()):
			var a := campaign.node(applied_here[i])
			var b := campaign.node(applied_here[j])
			var fa: Variant = a.effects.get("set_flags")
			var fb: Variant = b.effects.get("set_flags")
			if not (fa is Dictionary and fb is Dictionary):
				continue
			for flag: Variant in fa:
				if (fb as Dictionary).has(flag) and not StudioConditions._same(fa[flag], fb[flag]):
					var key := "%s|%s|%s" % [a.id, b.id, flag]
					if not _conflict_keys.has(key):
						_conflict_keys[key] = true
						conflicts.append([a.id, b.id, str(flag)])


# --- Questions for the overview and the preview -------------------------------------

## IDs that can happen (occurrences), become expected (inquiries) or begin (chapters) at
## this day and phase, on some explored progression.
func possible_at(day: int, phase: String) -> PackedStringArray:
	var cell := "%d:%s" % [day, phase]
	var found: PackedStringArray = []
	for id: Variant in cells:
		if (cells[id] as Dictionary).has(cell):
			found.append(str(id))
	return found


## The shortest sequence of moves from the start to a state satisfying `goal`
## (Callable(State) -> bool), or null when none was found within the limits.
func find_path(goal: Callable) -> Variant:
	var best_key := ""
	var start_key := start_state().key()
	if goal.call(_states[start_key]):
		best_key = start_key
	else:
		# _states was filled breadth-first, so the first match is a shortest path.
		for key: String in _states:
			if goal.call(_states[key]):
				best_key = key
				break
	if best_key.is_empty():
		return null
	var path: Array[Move] = []
	var key := best_key
	while _parents.has(key):
		var link: Array = _parents[key]
		path.push_front(link[1])
		key = link[0]
	return {"moves": path, "state": _states[best_key]}


## Replays moves from the start (for the interactive preview). Returns the state, or
## null when a move is not possible at that point.
func replay(path: Array) -> State:
	var state := start_state()
	for step: Move in path:
		var found := false
		for option in moves(state):
			var candidate: Move = option[0]
			if candidate.kind == step.kind and candidate.target == step.target:
				state = option[1]
				found = true
				break
		if not found:
			return null
	return state
