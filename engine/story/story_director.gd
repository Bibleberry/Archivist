class_name StoryDirector
extends RefCounted
## Applies the story rules (docs/story_workshop.md §3) to a StoryState, reading
## ProgressState for inquiries, flags and the day and StoryPhaseSource for the phase.
## Scenes request actions (present, acknowledge, let pass) and call checkpoint() when
## the day, the phase or an inquiry changed; they never mutate StoryState directly.
##
## Rules:
## - A checkpoint is deterministic and idempotent: it first moves through chapters
##   (while the current chapter's exit holds and the next chapter's entrance holds,
##   the next is entered and its on_enter effects applied, once), then queues every
##   occurrence whose condition and chapter scope hold and that has no live instance,
##   repeating until nothing changes. Running it again with the same facts changes
##   nothing, so a restart never repeats an occurrence or an effect.
## - Entering a chapter resets nothing: open inquiries, evidence, contacts, flags and
##   pending occurrences carry over. No inquiry needs to be resolved to move on
##   unless the author's exit condition names it.
## - Queued occurrences are presented one at a time, in queue order (checkpoint, then
##   `sequence`, then manifest order), never while the player is busy reading or
##   inspecting, and a phase-conditioned occurrence only in its phase.
## - Effects apply exactly once per instance: when acknowledged (or, for an ambient
##   occurrence, when presented), in the same transition that records it. An
##   optional occurrence the player lets pass applies none.
## - Nothing pending, nor any condition, is ever exposed for display: only
##   presented occurrences and entered chapters (see journal()).

signal changed

var book: StoryBook
var progress: ProgressState
var phase_source: StoryPhaseSource
var state: StoryState
## Build 029: when set, effects are applied through it (GameSession's one effect
## path, which also reports newly available resources); otherwise directly to progress.
var effects_sink: Callable
## Where the player is (Build 029), for `at_place` conditions; set by the host.
var place: StringName = Availability.UNKNOWN_PLACE


func _init(p_book: StoryBook, p_progress: ProgressState, p_phase: StoryPhaseSource,
		p_state: StoryState = null) -> void:
	book = p_book
	progress = p_progress
	phase_source = p_phase
	state = p_state if p_state != null else p_progress.story


func facts() -> StoryFacts:
	var f := StoryFacts.from_progress(progress, place)
	f.phase = phase_source.current_phase()
	f.current_chapter = &""
	f.reached_chapters = {}
	f.acknowledged = {}
	f.add_story(state)
	return f


## Re-evaluates chapters and occurrences. Returns true when anything changed.
func checkpoint() -> bool:
	var changed_any := false
	var guard := book.chapters.size() + 1
	for o in book.occurrences:
		guard += maxi(o.repeat_limit, 1)
	while guard > 0:
		guard -= 1
		var step := _advance_chapters()
		step = _queue_eligible() or step
		if not step:
			break
		changed_any = true
	if changed_any:
		changed.emit()
	return changed_any


func current_chapter() -> StoryChapter:
	return book.chapter(state.current_chapter)


## Pending occurrences in presentation order (for the director and tests; the UI
## must not list these).
func queue() -> Array[StoryOccurrence]:
	var pending: Array[StoryOccurrence] = []
	for o in book.occurrences:
		if state.state_of(o.id) == StoryState.PENDING:
			pending.append(o)
	pending.sort_custom(func(a: StoryOccurrence, b: StoryOccurrence) -> bool:
		var ka := _queue_key(a)
		var kb := _queue_key(b)
		for i in ka.size():
			if ka[i] != kb[i]:
				return ka[i] < kb[i]
		return false)
	return pending


## The occurrence currently being shown (presented, awaiting acknowledgement), if any.
## A package waiting in the drop box (a story letter) is presented but not "showing":
## it waits there quietly while other things happen.
func showing() -> StoryOccurrence:
	for o in book.occurrences:
		if state.state_of(o.id) == StoryState.PRESENTED and o.delivery == null:
			return o
	return null


## "day:phase", the moment a held occurrence waits to be past.
func moment_key() -> String:
	return "%d:%s" % [progress.day, phase_source.current_phase()]


func is_held(occurrence_id: StringName) -> bool:
	return state.records.has(occurrence_id) and not state.records[occurrence_id].held_at.is_empty() \
		and state.records[occurrence_id].held_at == moment_key()


## Build 029: puts a presented occurrence back in the queue unanswered (a call that
## rang out, a knock nobody answered). It keeps its place and is offered again once the
## day or the phase has changed. Nothing applies.
func hold(occurrence_id: StringName) -> bool:
	if state.state_of(occurrence_id) != StoryState.PRESENTED:
		return false
	var r: StoryState.Record = state.records[occurrence_id]
	r.state = StoryState.PENDING
	r.count = maxi(r.count - 1, 0)
	r.held_at = moment_key()
	_log(&"held", occurrence_id)
	changed.emit()
	return true


## Build 029: a story letter arrives by itself (at the checkpoint that queued it),
## whatever else is happening: it waits in the drop box, presented, until opened.
## Returns the occurrences delivered.
func deliver_post() -> Array[StoryOccurrence]:
	var delivered: Array[StoryOccurrence] = []
	for o in queue():
		if o.delivery == null or is_held(o.id):
			continue
		var r: StoryState.Record = state.records[o.id]
		r.state = StoryState.PRESENTED
		r.presented_day = progress.day
		r.count += 1
		_log(&"presented", o.id)
		delivered.append(o)
	if not delivered.is_empty():
		changed.emit()
	return delivered


## The next occurrence that may be presented now, or null: nothing is showing, the
## player is not busy, and (for a phase-conditioned one) it is its phase.
func presentable() -> StoryOccurrence:
	if showing() != null or phase_source.is_busy():
		return null
	var phase := phase_source.current_phase()
	for o in queue():
		if o.delivery != null or is_held(o.id):
			continue
		if o.condition.phase == &"" or o.condition.phase == phase:
			return o
	return null


func present(occurrence_id: StringName) -> bool:
	var next := presentable()
	if next == null or next.id != occurrence_id:
		return false
	var r: StoryState.Record = state.records[occurrence_id]
	r.state = StoryState.PRESENTED
	r.presented_day = progress.day
	r.count += 1
	r.held_at = ""
	_log(&"presented", occurrence_id)
	if next.lifecycle == StoryOccurrence.LIFECYCLE_AMBIENT and not next.optional:
		_complete(next, r)
	else:
		changed.emit()
	return true


func acknowledge(occurrence_id: StringName) -> bool:
	var o := book.occurrence(occurrence_id)
	if o == null or state.state_of(occurrence_id) != StoryState.PRESENTED:
		return false
	_complete(o, state.records[occurrence_id])
	return true


func let_pass(occurrence_id: StringName) -> bool:
	var o := book.occurrence(occurrence_id)
	if o == null or not o.optional or state.state_of(occurrence_id) != StoryState.PRESENTED:
		return false
	var r: StoryState.Record = state.records[occurrence_id]
	r.state = StoryState.PASSED
	_log(&"passed", occurrence_id)
	checkpoint()
	changed.emit()
	return true


## Player-facing history: entered chapters and presented occurrences only.
## Each entry: {day, what, id, text}. Never lists anything pending or any condition.
func journal() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in state.log:
		var what: StringName = entry["what"]
		if what == &"entered":
			out.append({"day": entry["day"], "what": what, "id": entry["id"],
				"text": book.chapter(entry["id"]).label})
		elif what == &"presented":
			out.append({"day": entry["day"], "what": what, "id": entry["id"],
				"text": book.occurrence(entry["id"]).heading})
	return out


# --- Internals ------------------------------------------------------------------

func _complete(o: StoryOccurrence, r: StoryState.Record) -> void:
	r.state = StoryState.ACKNOWLEDGED
	r.acknowledged_day = progress.day
	_apply_effects(o.effects)
	_log(&"acknowledged", o.id)
	checkpoint()
	changed.emit()


func _advance_chapters() -> bool:
	var moved := false
	if state.current_chapter == &"":
		var first := book.chapters[0]
		if first.entrance.holds_with(facts()):
			_enter(first)
			moved = true
		else:
			return false
	while true:
		var c := current_chapter()
		if c == null or c.exit == null or c.index + 1 >= book.chapters.size():
			break
		var f := facts()
		var next := book.chapters[c.index + 1]
		if not (c.exit.holds_with(f) and next.entrance.holds_with(f)):
			break
		_enter(next)
		moved = true
	return moved


func _enter(c: StoryChapter) -> void:
	state.current_chapter = c.id
	state.reached_chapters[c.id] = progress.day
	_apply_effects(c.on_enter)
	_log(&"entered", c.id)


func _queue_eligible() -> bool:
	var f := facts()
	var queued := false
	for o in book.occurrences:
		if o.chapter != &"" and o.chapter != f.current_chapter:
			continue
		if not _may_start_instance(o):
			continue
		if not o.condition.holds_with(f):
			continue
		if not queued:
			state.checkpoint_number += 1
			queued = true
		var r: StoryState.Record = state.records.get(o.id, StoryState.Record.new())
		r.state = StoryState.PENDING
		r.queued_at = state.checkpoint_number
		r.eligible_day = progress.day
		state.records[o.id] = r
		_log(&"queued", o.id)
	return queued


func _may_start_instance(o: StoryOccurrence) -> bool:
	if not state.records.has(o.id):
		return true
	var r: StoryState.Record = state.records[o.id]
	if not o.is_recurring() or r.count >= o.repeat_limit:
		return false
	if r.state == StoryState.ACKNOWLEDGED:
		return progress.day - r.acknowledged_day >= o.repeat_interval_days
	if r.state == StoryState.PASSED:
		return progress.day - r.presented_day >= o.repeat_interval_days
	return false


func _queue_key(o: StoryOccurrence) -> Array[int]:
	var r: StoryState.Record = state.records[o.id]
	return [r.queued_at, o.sequence if o.sequence > 0 else 1 << 30, o.index]


func _apply_effects(e: Effects) -> void:
	if e == null:
		return
	if effects_sink.is_valid():
		effects_sink.call(e)
		return
	for item in e.unlock_items:
		progress.available_resources[item] = true
	for case_id in e.unlock_cases:
		if not progress.explicitly_unlocked_cases.has(case_id):
			progress.explicitly_unlocked_cases.append(case_id)
	for flag: Variant in e.set_flags:
		progress.story_flags[flag] = e.set_flags[flag]


func _log(what: StringName, item_id: StringName) -> void:
	state.log.append({"day": progress.day, "what": what, "id": item_id})
