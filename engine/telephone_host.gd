class_name TelephoneHost
extends RefCounted
## Prototype telephone conversation lifecycle & host interface (Build 019).
##
## Owns transient/prototype call state separately from `GameSession` / `SaveCodec`
## so Build 019 does not alter production save format (save v9). Provides a small
## host interface for offering incoming calls, initiating outgoing calls,
## deferring rings during blocking modals/consultations, recording outcomes,
## requesting appointments idempotently, and saving/reloading prototype state.

signal ringing_started(call_id: StringName)
signal call_answered(call_id: StringName)
signal beat_changed(call_id: StringName, beat_id: StringName)
signal call_ended(call_id: StringName, outcome_id: StringName, note: String)
signal call_missed(call_id: StringName, outcome_id: StringName)
signal appointment_requested(case_id: StringName)
signal state_changed()

const SAVE_VERSION := 1

const STATE_IDLE := &"idle"
const STATE_RINGING := &"ringing"
const STATE_ACTIVE := &"active"
const STATE_ENDED := &"ended"
const STATE_MISSED := &"missed"

const MIN_TEXT_SCALE := -2
const MAX_TEXT_SCALE := 2

var calls: Dictionary[StringName, TelephoneCallData] = {}
var state: StringName = STATE_IDLE
var active_call_id: StringName = &""
var current_beat_id: StringName = &""
var caller_revealed := false
var time_of_day: StringName = TelephoneCallData.TIME_DAY
var pending_queue: Array[StringName] = []
var completed_outcomes: Dictionary[StringName, Dictionary] = {}
var missed_calls: Array[StringName] = []
var applied_appointments: Array[StringName] = []
var active_outcome_id: StringName = &""
var active_appointment_case_id: StringName = &""
var audio_muted := false
var text_scale_step := 0


func load_catalog(dir_path: String, library: LibraryLoader.Result = null) -> PackedStringArray:
	var res := TelephoneCallLoader.load_directory(dir_path, library)
	calls = res["calls"]
	return res["errors"]


func set_time_of_day(window: StringName) -> void:
	if window != TelephoneCallData.TIME_DAY and window != TelephoneCallData.TIME_NIGHT:
		return
	if time_of_day != window:
		time_of_day = window
		state_changed.emit()


func set_audio_muted(muted: bool) -> void:
	if audio_muted != muted:
		audio_muted = muted
		state_changed.emit()


func adjust_text_scale(delta: int) -> void:
	var next_step := clampi(text_scale_step + delta, MIN_TEXT_SCALE, MAX_TEXT_SCALE)
	if next_step != text_scale_step:
		text_scale_step = next_step
		state_changed.emit()


func text_scale_multiplier() -> float:
	return 1.0 + float(text_scale_step) * 0.15


func active_call() -> TelephoneCallData:
	return calls.get(active_call_id) if active_call_id != &"" else null


func current_beat() -> TelephoneCallData.CallBeat:
	var call := active_call()
	return call.beat_by_id(current_beat_id) if call != null and current_beat_id != &"" else null


func is_ringing() -> bool:
	return state == STATE_RINGING


func is_in_conversation() -> bool:
	return state == STATE_ACTIVE


func is_call_open() -> bool:
	return state == STATE_ACTIVE or state == STATE_ENDED


## Explicit synthetic host trigger for an incoming call.
## Returns &"ringing", &"deferred", &"wrong_time", or &"invalid".
func offer_incoming_call(call_id: StringName, is_blocked := false) -> StringName:
	var call: TelephoneCallData = calls.get(call_id)
	if call == null or call.direction != TelephoneCallData.DIRECTION_INCOMING:
		return &"invalid"
	if not call.accepts_time_of_day(time_of_day):
		return &"wrong_time"
	if is_blocked or state == STATE_RINGING or state == STATE_ACTIVE or state == STATE_ENDED:
		if not pending_queue.has(call_id) and active_call_id != call_id:
			pending_queue.append(call_id)
			state_changed.emit()
		return &"deferred"
	_start_ringing(call)
	return &"ringing"


## Checks whether a deferred incoming call can now ring.
func flush_deferred(is_blocked: bool) -> bool:
	if is_blocked or state != STATE_IDLE or pending_queue.is_empty():
		return false
	for i in pending_queue.size():
		var candidate_id := pending_queue[i]
		var call: TelephoneCallData = calls.get(candidate_id)
		if call != null and call.accepts_time_of_day(time_of_day):
			pending_queue.remove_at(i)
			_start_ringing(call)
			return true
	return false


func _start_ringing(call: TelephoneCallData) -> void:
	state = STATE_RINGING
	active_call_id = call.id
	current_beat_id = &""
	caller_revealed = call.initial_caller_known
	active_outcome_id = &""
	active_appointment_case_id = &""
	ringing_started.emit(call.id)
	state_changed.emit()


## Player answers the ringing telephone. Idempotent: returns false if not ringing.
func answer_call() -> bool:
	if state != STATE_RINGING:
		return false
	var call := active_call()
	if call == null or call.first_beat() == null:
		return false
	state = STATE_ACTIVE
	var first := call.first_beat()
	current_beat_id = first.id
	if first.reveals_caller:
		caller_revealed = true
	call_answered.emit(call.id)
	beat_changed.emit(call.id, current_beat_id)
	state_changed.emit()
	return true


## Player declines or lets an incoming call pass. Idempotent: returns false if not ringing.
func decline_call() -> bool:
	if state != STATE_RINGING:
		return false
	var call := active_call()
	if call == null:
		return false
	state = STATE_MISSED
	if not missed_calls.has(call.id):
		missed_calls.append(call.id)
	call_missed.emit(call.id, call.decline_outcome)
	state_changed.emit()
	return true


## Starts an authored outgoing call. Refuses if a call is already active/ringing.
## `returning` (Build 029): ring back a missed incoming call; its own beats play.
func start_outgoing_call(call_id: StringName, returning := false) -> bool:
	if state == STATE_ACTIVE or state == STATE_RINGING:
		return false
	var call: TelephoneCallData = calls.get(call_id)
	if call == null or (call.direction != TelephoneCallData.DIRECTION_OUTGOING and not returning):
		return false
	if not call.accepts_time_of_day(time_of_day):
		return false
	var first := call.first_beat()
	if first == null:
		return false
	state = STATE_ACTIVE
	active_call_id = call.id
	current_beat_id = first.id
	caller_revealed = call.initial_caller_known or first.reveals_caller
	active_outcome_id = &""
	active_appointment_case_id = &""
	call_answered.emit(call.id)
	beat_changed.emit(call.id, current_beat_id)
	state_changed.emit()
	return true


## Advances the active conversation by one beat or selects a choice.
## Guards against repeated/stale input and prevents duplicate appointment effects.
func advance_beat(choice_id: StringName = &"") -> bool:
	if state != STATE_ACTIVE:
		return false
	var call := active_call()
	var beat := current_beat()
	if call == null or beat == null:
		return false

	var next_id := beat.next_beat_id
	if not beat.choices.is_empty():
		var chosen: TelephoneCallData.CallChoice = null
		for c in beat.choices:
			if c.id == choice_id:
				chosen = c
				break
		if chosen == null:
			return false
		if chosen.outcome_id != &"":
			active_outcome_id = chosen.outcome_id
		if chosen.requests_appointment_case_id != &"":
			active_appointment_case_id = chosen.requests_appointment_case_id
		next_id = chosen.next_beat_id
	else:
		if choice_id != &"":
			return false

	if beat.outcome_id != &"" and active_outcome_id == &"":
		active_outcome_id = beat.outcome_id
	if beat.requests_appointment_case_id != &"" and active_appointment_case_id == &"":
		active_appointment_case_id = beat.requests_appointment_case_id

	var next_beat: TelephoneCallData.CallBeat = null
	if beat.ends_call and beat.choices.is_empty():
		next_beat = null
	elif next_id != &"":
		next_beat = call.beat_by_id(next_id)
	elif beat.choices.is_empty():
		next_beat = call.next_sequential_beat(beat.id)

	if next_beat != null:
		current_beat_id = next_beat.id
		if next_beat.reveals_caller:
			caller_revealed = true
		if next_beat.outcome_id != &"" and active_outcome_id == &"":
			active_outcome_id = next_beat.outcome_id
		if next_beat.requests_appointment_case_id != &"" and active_appointment_case_id == &"":
			active_appointment_case_id = next_beat.requests_appointment_case_id
		beat_changed.emit(call.id, current_beat_id)
		state_changed.emit()
		return true

	# Conversation reached its authored end.
	var final_outcome := active_outcome_id if active_outcome_id != &"" else call.completion_outcome
	state = STATE_ENDED
	current_beat_id = &""
	completed_outcomes[call.id] = {
		"outcome_id": String(final_outcome),
		"note": call.completion_note,
		"appointment_case_id": String(active_appointment_case_id),
	}
	if active_appointment_case_id != &"":
		var appt_key := StringName("%s:%s" % [call.id, active_appointment_case_id])
		if not applied_appointments.has(appt_key):
			applied_appointments.append(appt_key)
			appointment_requested.emit(active_appointment_case_id)
	call_ended.emit(call.id, final_outcome, call.completion_note)
	state_changed.emit()
	return true


func dismiss_ended_or_missed() -> void:
	if state != STATE_ENDED and state != STATE_MISSED:
		return
	state = STATE_IDLE
	active_call_id = &""
	current_beat_id = &""
	caller_revealed = false
	active_outcome_id = &""
	active_appointment_case_id = &""
	state_changed.emit()


## Speaker attribution for the current beat: never reveals caller identity before
## `caller_revealed` is true.
func current_speaker_attribution(library: LibraryLoader.Result = null) -> String:
	var call := active_call()
	var beat := current_beat()
	if call == null or beat == null:
		return ""
	if beat.speaker == TelephoneCallData.SPEAKER_NOTE:
		return ""
	if beat.speaker == TelephoneCallData.SPEAKER_OPERATOR:
		return beat.speaker_label if not beat.speaker_label.is_empty() else "Exchange Operator"
	if not caller_revealed:
		return call.unknown_label
	if not beat.speaker_label.is_empty():
		return beat.speaker_label
	if library != null and call.character_id != &"":
		var person := library.character(call.character_id)
		if person != null:
			return person.name
	return call.unknown_label


## Outgoing calls available for a specific character (for TelephoneView integration).
func outgoing_calls_for(character_id: StringName) -> Array[TelephoneCallData]:
	var result: Array[TelephoneCallData] = []
	var ids := calls.keys()
	ids.sort()
	for call_id: StringName in ids:
		var call: TelephoneCallData = calls[call_id]
		if call.direction == TelephoneCallData.DIRECTION_OUTGOING and call.character_id == character_id:
			result.append(call)
	return result


func to_dict() -> Dictionary:
	var pending_arr: Array[String] = []
	for id: StringName in pending_queue:
		pending_arr.append(String(id))
	var missed_arr: Array[String] = []
	for id: StringName in missed_calls:
		missed_arr.append(String(id))
	var appt_arr: Array[String] = []
	for id: StringName in applied_appointments:
		appt_arr.append(String(id))
	var outcomes_dict := {}
	for k: StringName in completed_outcomes:
		outcomes_dict[String(k)] = completed_outcomes[k].duplicate()
	return {
		"version": SAVE_VERSION,
		"state": String(state),
		"active_call_id": String(active_call_id),
		"current_beat_id": String(current_beat_id),
		"caller_revealed": caller_revealed,
		"time_of_day": String(time_of_day),
		"pending_queue": pending_arr,
		"completed_outcomes": outcomes_dict,
		"missed_calls": missed_arr,
		"applied_appointments": appt_arr,
		"active_outcome_id": String(active_outcome_id),
		"active_appointment_case_id": String(active_appointment_case_id),
		"audio_muted": audio_muted,
		"text_scale_step": text_scale_step,
	}


func from_dict(data: Dictionary, _library: LibraryLoader.Result = null) -> Dictionary:
	if typeof(data) != TYPE_DICTIONARY:
		return {"ok": false, "error": "Prototype save must be a JSON object."}
	if int(data.get("version", -1)) != SAVE_VERSION:
		return {"ok": false, "error": "Unsupported telephone prototype save version."}
	var next_state := StringName(str(data.get("state", "")))
	if not [STATE_IDLE, STATE_RINGING, STATE_ACTIVE, STATE_ENDED, STATE_MISSED].has(next_state):
		return {"ok": false, "error": "Invalid call state: %s" % next_state}
	var next_call_id := StringName(str(data.get("active_call_id", "")))
	var next_beat_id := StringName(str(data.get("current_beat_id", "")))
	if next_state != STATE_IDLE:
		var call: TelephoneCallData = calls.get(next_call_id)
		if call == null:
			return {"ok": false, "error": "Unknown active_call_id: %s" % next_call_id}
		if next_state == STATE_ACTIVE and call.beat_by_id(next_beat_id) == null:
			return {"ok": false, "error": "Unknown current_beat_id: %s" % next_beat_id}

	var next_pending: Array[StringName] = []
	for item: Variant in data.get("pending_queue", []):
		var cid := StringName(str(item))
		if not calls.has(cid):
			return {"ok": false, "error": "Unknown pending call: %s" % cid}
		next_pending.append(cid)

	var next_missed: Array[StringName] = []
	for item: Variant in data.get("missed_calls", []):
		var cid := StringName(str(item))
		if not calls.has(cid):
			return {"ok": false, "error": "Unknown missed call: %s" % cid}
		next_missed.append(cid)

	var next_outcomes: Dictionary[StringName, Dictionary] = {}
	var raw_outcomes: Variant = data.get("completed_outcomes", {})
	if typeof(raw_outcomes) == TYPE_DICTIONARY:
		for k: Variant in (raw_outcomes as Dictionary):
			var cid := StringName(str(k))
			if not calls.has(cid):
				return {"ok": false, "error": "Unknown completed call: %s" % cid}
			next_outcomes[cid] = (raw_outcomes[k] as Dictionary).duplicate()

	var next_appts: Array[StringName] = []
	for item: Variant in data.get("applied_appointments", []):
		next_appts.append(StringName(str(item)))

	var next_time := StringName(str(data.get("time_of_day", "day")))
	if next_time != TelephoneCallData.TIME_DAY and next_time != TelephoneCallData.TIME_NIGHT:
		return {"ok": false, "error": "Invalid time_of_day: %s" % next_time}

	state = next_state
	active_call_id = next_call_id
	current_beat_id = next_beat_id
	caller_revealed = bool(data.get("caller_revealed", false))
	time_of_day = next_time
	pending_queue = next_pending
	completed_outcomes = next_outcomes
	missed_calls = next_missed
	applied_appointments = next_appts
	active_outcome_id = StringName(str(data.get("active_outcome_id", "")))
	active_appointment_case_id = StringName(str(data.get("active_appointment_case_id", "")))
	audio_muted = bool(data.get("audio_muted", false))
	text_scale_step = clampi(int(data.get("text_scale_step", 0)), MIN_TEXT_SCALE, MAX_TEXT_SCALE)
	state_changed.emit()
	return {"ok": true, "error": ""}


func save_to_file(path: String) -> Error:
	var dir_path := path.get_base_dir()
	if not dir_path.is_empty():
		DirAccess.make_dir_recursive_absolute(dir_path)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(to_dict(), "\t"))
	file.close()
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK:
		return err
	return OK


func load_from_file(path: String, library: LibraryLoader.Result = null) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "File not found: %s" % path}
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "error": "Invalid JSON in %s" % path}
	return from_dict(parsed, library)
