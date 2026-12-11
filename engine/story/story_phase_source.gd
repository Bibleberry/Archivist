class_name StoryPhaseSource
extends RefCounted
## Read-only phase/context adapter for story conditions (docs/story_workshop.md §3).
##
## The story capability never owns a clock. It asks this adapter which phase of the
## day it is and whether the player is busy reading or inspecting, and it is told
## (by calling StoryDirector.checkpoint()) when either may have changed.
##
## Build 013 owns the production day/night phase. Until its API is merged, the only
## implementation is this harness-controlled one: a test or the workshop demo sets
## `phase` and `busy` directly. The later integration is a subclass (or a replacement
## object with the same two methods) that reads the production phase and the office's
## open views; nothing else in the story capability needs to change.

const DAY := &"day"
const NIGHT := &"night"
## Phases a condition may name. Kept here so the validator and the adapter agree.
const KNOWN_PHASES: Array[StringName] = [DAY, NIGHT]

## Harness input: the current phase. Ignored by subclasses that read production state.
var phase: StringName = DAY
## Harness input: true while a reading or inspection view is open, so nothing interrupts.
var busy := false


## The current phase, one of KNOWN_PHASES.
func current_phase() -> StringName:
	return phase


## Whether a presentation must wait (the player is reading or looking closely).
func is_busy() -> bool:
	return busy
