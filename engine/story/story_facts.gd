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


func days_in_current_chapter() -> int:
	if current_chapter == &"" or not reached_chapters.has(current_chapter):
		return 0
	return day - reached_chapters[current_chapter]


func is_open(case_id: StringName) -> bool:
	return received_cases.has(case_id) and not resolved_cases.has(case_id)
