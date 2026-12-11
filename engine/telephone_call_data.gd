class_name TelephoneCallData
extends RefCounted
## Authored telephone conversation data (Build 019).
##
## A call is a finite sequence of authored beats with optional simple player
## response choices and completion/decline outcomes. Caller identity is kept
## hidden until `initial_caller_known` is true or a beat with `reveals_caller`
## has been reached.

const DIRECTION_INCOMING := &"incoming"
const DIRECTION_OUTGOING := &"outgoing"

const TIME_ANY := &"any"
const TIME_DAY := &"day"
const TIME_NIGHT := &"night"

const SPEAKER_CALLER := &"caller"
const SPEAKER_OPERATOR := &"operator"
const SPEAKER_NOTE := &"note"

var id: StringName
var title: String
var direction: StringName = DIRECTION_INCOMING
var character_id: StringName = &""
var initial_caller_known := false
var unknown_label := "Voice on the line"
var time_window: StringName = TIME_ANY
var ring_summary := "The telephone is ringing."
var beats: Array[CallBeat] = []
var completion_outcome: StringName = &""
var completion_note := ""
var decline_outcome: StringName = &"missed"
var recoverable_via_outgoing := true
var reoffer_hint := ""
var source_path := ""
## Build 029: applied once, when the conversation first ends (`effects`), and once for
## the outcome it ended with (`outcome_effects`).
var effects := Effects.new()
var outcome_effects: Dictionary[StringName, Effects] = {}


class CallChoice:
	extends RefCounted
	var id: StringName
	var label: String
	var next_beat_id: StringName = &""
	var outcome_id: StringName = &""
	var requests_appointment_case_id: StringName = &""


class CallBeat:
	extends RefCounted
	var id: StringName
	var speaker: StringName = SPEAKER_CALLER
	var speaker_label := ""
	var text := ""
	var reveals_caller := false
	var ends_call := false
	var next_beat_id: StringName = &""
	var choices: Array[CallChoice] = []
	var outcome_id: StringName = &""
	var requests_appointment_case_id: StringName = &""


func first_beat() -> CallBeat:
	return beats[0] if not beats.is_empty() else null


func beat_by_id(beat_id: StringName) -> CallBeat:
	for beat in beats:
		if beat.id == beat_id:
			return beat
	return null


func next_sequential_beat(beat_id: StringName) -> CallBeat:
	for i in beats.size():
		if beats[i].id == beat_id:
			return beats[i + 1] if i + 1 < beats.size() else null
	return null


func accepts_time_of_day(window: StringName) -> bool:
	return time_window == TIME_ANY or time_window == window
