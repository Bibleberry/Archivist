class_name CaseData
extends RefCounted
## A validated inquiry (docs/schema.md §7). Read-only after loading. Holds the
## authored solutions, so it must never be shown to the player directly: views
## display the title, task summary, dialogue and requested hints only.

const EVIDENCE_AND_LOCATION := "evidence_and_location"
## An authored identification (what something is, whose mark it bears) demonstrated by
## evidence alone, with no place on a map (schema §7).
const IDENTIFICATION := "identification"
const DELIVERY_VISITOR := "visitor"


## One accepted conclusion. A submission matches when it contains every required
## page and artifact view, covers every verse of each required Scripture passage (in
## any order, alongside any other accessible evidence) and, for an
## evidence_and_location case, names this location.
class Solution:
	extends RefCounted
	## Page IDs, artifact view IDs and canonical Scripture references (schema §2).
	var required_evidence: Array[StringName] = []
	## Empty for an identification.
	var map_id: StringName
	var pin_id: StringName
	var establish_connections: Array[StringName] = []


var id: StringName
var title: String
var visitor_id: StringName
var delivery_method: String
## Availability predicate (schema §8), or null when the case has none and becomes
## eligible only through an explicit `unlock_cases` effect.
var availability: Availability
var task_summary: String
var opening_dialogue: String
## What the visitor says at the office door on their first visit: a brief greeting
## and request, before they are invited in. May be empty (a plain greeting is used).
var doorway_dialogue: String
## Said when the player returns to the visitor before resolving. May be empty.
var waiting_dialogue: String
var validation_type: String
var solutions: Array[Solution] = []
## Identification only: pages and views that each support a different, rival
## identification. Presenting any of them is choosing another answer as well, not
## harmless extra evidence, so the submission is not accepted. Never in a solution.
var competing_evidence: Array[StringName] = []
## Hint texts in ascending tier order, revealed one at a time on request.
var hints: PackedStringArray = []
var success_dialogue: String
## Applied once, when the case is resolved.
var effects := Effects.new()
var failure_dialogue: String
var source_path: String


## Whether a solution names a place on a map (evidence_and_location) or not.
func needs_location() -> bool:
	return validation_type == EVIDENCE_AND_LOCATION


## Every connection ID any solution can establish.
func connection_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for solution in solutions:
		for connection in solution.establish_connections:
			if not ids.has(connection):
				ids.append(connection)
	return ids
