class_name CallData
extends RefCounted
## One authored telephone conversation (Build 019 prototype; docs/telephone.md). A call
## is a short list of beats heard in order: who speaks (the operator, the other party,
## or the player), what is said, optionally a few replies to choose from, and the
## effects reaching that beat hands to the host. Nothing here is a general dialogue
## language: no variables, conditions, loops or relationship values.
##
## Identity: the other party is shown as `Party.unidentified` ("A man's voice") until a
## beat with `reveal` is reached; only then is their name used. The operator is always
## known.

const INCOMING := &"incoming"
const OUTGOING := &"outgoing"

const SPEAKER_OPERATOR := &"operator"
const SPEAKER_PARTY := &"party"
const SPEAKER_YOU := &"you"
const SPEAKERS: Array[StringName] = [SPEAKER_OPERATOR, SPEAKER_PARTY, SPEAKER_YOU]

## When a call may be offered: in either phase, or only by day or only at night.
const PHASE_ANY := &"any"
const PHASE_DAY := &"day"
const PHASE_NIGHT := &"night"

## Effects a beat (or a missed call) can hand over.
const EFFECT_NOTE := &"note"
const EFFECT_OFFER_OUTGOING := &"offer_outgoing"
const EFFECT_REQUEST_VISIT := &"request_visit"
const EFFECT_TYPES: Array[StringName] = [EFFECT_NOTE, EFFECT_OFFER_OUTGOING, EFFECT_REQUEST_VISIT]

const DEFAULT_RINGS := 6

var id: StringName
var direction: StringName = INCOMING
var party_id: StringName
## Outgoing: the directory line ("Telephone the county record office").
var label: String
## Outgoing: listed only once the player knows this character's contact (or empty).
var requires_contact: StringName
var phase: StringName = PHASE_ANY
## Incoming: how many rings before the call is missed.
var rings := DEFAULT_RINGS
## Optional authored bell (res://assets/...); null means the synthesized placeholder.
var ring_sound := ""
var beats: Array[Beat] = []
var missed_note := ""
var missed_offer: StringName
var source_path: String


func is_incoming() -> bool:
	return direction == INCOMING


func beat_index(beat_id: StringName) -> int:
	for i in beats.size():
		if beats[i].id == beat_id:
			return i
	return -1


func beat(beat_id: StringName) -> Beat:
	var i := beat_index(beat_id)
	return beats[i] if i >= 0 else null


## Every effect this call can hand over (beats, then the missed call's), for validation.
func all_effects() -> Array[Effect]:
	var found: Array[Effect] = []
	for b in beats:
		found.append_array(b.effects)
	return found


class Party:
	extends RefCounted
	var id: StringName
	## A library character this party is (their name, role and contact come from it).
	var character_id: StringName
	var name: String
	var role: String
	## How the voice is described before the conversation establishes who it is.
	var unidentified: String
	var via: String
	var number: String
	## Known from the first word (the operator).
	var known_from_start := false


class Beat:
	extends RefCounted
	var id: StringName
	var speaker: StringName
	var text: String
	## The player's replies; when present the beat waits for one.
	var choices: Array[Choice] = []
	## The beat after this one (empty: the next in the list).
	var next: StringName
	## Reaching this beat establishes who the other party is.
	var reveal := false
	## The connecting ring heard down the line (an outgoing call being put through).
	var ringback := false
	## Reaching this beat ends the call with this outcome (e.g. "completed").
	var end: StringName
	var effects: Array[Effect] = []

	func has_choices() -> bool:
		return not choices.is_empty()


class Choice:
	extends RefCounted
	var text: String
	var next: StringName


class Effect:
	extends RefCounted
	var type: StringName
	## A stable id: applying an effect twice is refused by this id.
	var id: StringName
	var text: String
	var call_id: StringName
	var case_id: StringName


## A file of calls and their parties.
class CallSet:
	extends RefCounted
	var id: StringName
	var parties: Dictionary[StringName, Party] = {}
	var calls: Dictionary[StringName, CallData] = {}
	## Call ids in file order.
	var order: Array[StringName] = []

	func call_data(call_id: StringName) -> CallData:
		return calls.get(call_id)

	func party(party_id: StringName) -> Party:
		return parties.get(party_id)
