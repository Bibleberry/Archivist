class_name StoryState
extends RefCounted
## Durable story facts (docs/story_workshop.md §4). Plain data; StoryDirector applies
## the rules and StorySave validates it on load. Inquiries, evidence, characters and
## flags are not here: they stay in ProgressState, which chapters never reset.

const PENDING := &"pending"
const PRESENTED := &"presented"
const ACKNOWLEDGED := &"acknowledged"
## An optional occurrence the player let pass: its effects never apply.
const PASSED := &"passed"
const STATES: Array[StringName] = [PENDING, PRESENTED, ACKNOWLEDGED, PASSED]


class Record:
	extends RefCounted
	var state: StringName = PENDING
	## Checkpoint number at which the current instance was queued (orders the queue).
	var queued_at := 0
	var eligible_day := 0
	var presented_day := 0
	var acknowledged_day := 0
	## Instances presented so far (1 for a one-shot once presented).
	var count := 0
	## Build 029: set when a presented occurrence was put back unanswered (a call that
	## rang out): "day:phase" of that moment. It is not offered again until the day or
	## the phase has changed. "" = not held.
	var held_at := ""

	func to_dict() -> Dictionary:
		var out := {
			"state": String(state), "queued_at": queued_at, "eligible_day": eligible_day,
			"presented_day": presented_day, "acknowledged_day": acknowledged_day, "count": count,
		}
		if not held_at.is_empty():
			out["held_at"] = held_at
		return out


var current_chapter: StringName = &""
## Chapter ID -> day entered, in the order entered.
var reached_chapters: Dictionary[StringName, int] = {}
## Occurrence ID -> Record. An occurrence with no record has never been eligible.
var records: Dictionary[StringName, Record] = {}
## Incremented at every checkpoint that queues something; orders the queue.
var checkpoint_number := 0
## What happened, in order: {day, what, id}. what: entered, queued, presented,
## acknowledged, passed. For the journal, tests and diagnostics.
var log: Array[Dictionary] = []


func state_of(occurrence_id: StringName) -> StringName:
	return records[occurrence_id].state if records.has(occurrence_id) else &""
