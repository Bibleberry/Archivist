class_name StoryFacts
extends RefCounted
## A read-only snapshot of everything a story condition may consult, taken at one
## checkpoint. Built by StoryDirector from ProgressState (inquiries, flags, day), the
## phase adapter and StoryState (chapters, occurrences). Conditions never read live
## objects, so one checkpoint evaluates every condition against the same facts.

var day := 1
var phase: StringName = StoryPhaseSource.DAY
var received_cases: Array[StringName] = []
var resolved_cases: Array[StringName] = []
var flags: Dictionary = {}
var current_chapter: StringName = &""
## Chapter ID -> the day it was entered.
var reached_chapters: Dictionary[StringName, int] = {}
## Occurrence ID -> the day it was (last) acknowledged.
var acknowledged: Dictionary[StringName, int] = {}
## Where the player is (Build 029: `loc_office` is the office), or Availability.
## UNKNOWN_PLACE when the caller does not know.
var place: StringName = &"?"


## The facts of a session's durable progress: its day, phase, inquiries, flags and
## the story's chapters and acknowledged occurrences (ProgressState.story).
static func from_progress(progress: ProgressState, at_place: StringName = &"?") -> StoryFacts:
	var f := StoryFacts.new()
	f.day = progress.day
	f.phase = progress.phase
	f.received_cases = progress.received_cases.duplicate()
	f.resolved_cases = progress.resolved_cases.duplicate()
	f.flags = progress.story_flags.duplicate()
	f.place = at_place
	f.add_story(progress.story)
	return f


func add_story(state: StoryState) -> void:
	if state == null:
		return
	current_chapter = state.current_chapter
	reached_chapters = state.reached_chapters.duplicate()
	for id in state.records:
		var r: StoryState.Record = state.records[id]
		if r.acknowledged_day > 0:
			acknowledged[id] = r.acknowledged_day


func days_in_current_chapter() -> int:
	if current_chapter == &"" or not reached_chapters.has(current_chapter):
		return 0
	return day - reached_chapters[current_chapter]


func is_open(case_id: StringName) -> bool:
	return received_cases.has(case_id) and not resolved_cases.has(case_id)
