class_name EncounterData
extends RefCounted
## One face-to-face encounter (Build 025): an authored, player-paced conversation
## with one person, at the office door or at a place away from home. Presentation and
## interaction only. It carries no schedule, predicate, clock or relationship value:
## a host (the office, a location viewpoint, Build 015's story occurrences) decides
## when it happens and what its outcome means (see EncounterState and
## docs/encounters.md).
##
## The person is a CharacterData (stable identity, drawn from one appearance), named
## by `person`. The encounter is one particular meeting; any inquiry the person may
## separately bring belongs to the consultation lifecycle, never to this.
##
## Beats are spoken by the person or are narration. The intern is nameless and
## unspeaking: no beat is ever the intern's own line. Where the author needs the
## intern to do something, a beat offers at most MAX_CHOICES explicit *actions*
## ("Invite them in", "Ask them to call another time"), never scripted replies.

const PRESENTATION_DOOR := &"door"
const PRESENTATION_PLACE := &"place"
const SPEAKER_PERSON := &"person"
const SPEAKER_NARRATION := &"narration"
const MAX_CHOICES := 3
## The outcome of a choice that defers: the meeting is set aside, not finished.
const OUTCOME_DEFERRED := &"deferred"


class Information:
	extends RefCounted
	## Stable id (`info_` + snake_case). Handed to the host once, ever, per occurrence.
	var id: StringName
	## `fact` (something now known) or `direction` (a direction source for a place:
	## see docs/encounters.md, compatible with Build 020's direction-source adapter).
	var kind: StringName = &"fact"
	## What was learnt, in plain words, as the host may record it.
	var summary := ""
	## direction only: the place the direction is about (an opaque host id), from
	## where it is given, and how it is told. Never a solved position.
	var subject := ""
	var origin := ""
	var detail := ""
	var certainty: StringName = &"hearsay"

	func to_dict() -> Dictionary:
		var out := {"id": String(id), "kind": String(kind), "summary": summary}
		if kind == &"direction":
			out.merge({"subject": subject, "origin": origin, "detail": detail, "certainty": String(certainty)})
		return out


class Choice:
	extends RefCounted
	var label := ""
	## The beat that follows; &"" when the choice ends the encounter.
	var next: StringName = &""
	## The outcome when the choice ends the encounter (OUTCOME_DEFERRED defers).
	var outcome: StringName = &""
	## Host facts that must all be known for the action to be offered.
	var requires: PackedStringArray = []

	func defers() -> bool:
		return outcome == OUTCOME_DEFERRED


class Beat:
	extends RefCounted
	var id: StringName
	var speaker: StringName = SPEAKER_PERSON
	var text := ""
	## From this beat on the person's name is shown (until then, `stranger_label`).
	var discloses_name := false
	## The beat that follows Continue; &"" means the next beat in order.
	var next: StringName = &""
	## When set, Continue on this beat ends the encounter with this outcome.
	var end: StringName = &""
	var choices: Array[Choice] = []
	## Information handed over when this beat is first reached.
	var gives: Array[StringName] = []

	func has_choices() -> bool:
		return not choices.is_empty()


var id: StringName
var title := ""
var person: StringName
var presentation: StringName = PRESENTATION_PLACE
## How the person is attributed before their name is disclosed ("" = named from the
## start).
var stranger_label := ""
## Whether the player may step away in the middle and come back to the same beat.
var allow_step_away := true
## Whether a completed encounter may be met again; a second meeting plays only
## `revisit` (never the first conversation's outcome or information again).
var repeatable := false
var revisit: Array[Beat] = []
var beats: Array[Beat] = []
var information: Dictionary[StringName, Information] = {}
var source_path := ""
## Build 029: applied once, when the conversation first ends (`effects`), and once for
## the outcome it ended with (`outcome_effects`).
var effects := Effects.new()
var outcome_effects: Dictionary[StringName, Effects] = {}


func beat(beat_id: StringName) -> Beat:
	for b in beats:
		if b.id == beat_id:
			return b
	for b in revisit:
		if b.id == beat_id:
			return b
	return null


## The beat after `from` on Continue (&"" when Continue ends the encounter).
func following(from: Beat) -> StringName:
	if from.has_choices() or from.end != &"":
		return &""
	if from.next != &"":
		return from.next
	var list := revisit if revisit.has(from) else beats
	var at := list.find(from)
	return list[at + 1].id if at >= 0 and at + 1 < list.size() else &""


func is_revisit_beat(beat_id: StringName) -> bool:
	for b in revisit:
		if b.id == beat_id:
			return true
	return false
