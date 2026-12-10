class_name TelephoneLine
extends RefCounted
## The office telephone's calls (Build 019 prototype; docs/telephone.md): which call is
## offered, ringing or in progress, where the conversation has got to, what the player
## has heard, and what each finished call left behind. Pure rules, no nodes: the call
## layer presents it and a TelephoneHost connects it to the game.
##
## Lifecycle of one call:
##   incoming:  offered -> (held while presentation is blocked) -> ringing
##              -> answered (in conversation) -> ended (an outcome, or "cut_short")
##              -> or missed (rang out, or let ring)
##   outgoing:  placed from the directory -> in conversation -> ended
## One call at a time. A held call rings as soon as the host stops blocking it. Each
## call is offered at most once and leaves one record; replaying input, re-offering or
## restarting never repeats an effect (effects are recorded by id).
##
## Nothing here schedules anything: an incoming call happens only when a host offers it
## (an explicit trigger), and the phase of day is the host's (Build 013).

signal state_changed
## A beat was reached (its line is now in the transcript).
signal beat_reached(beat_id: StringName)
signal call_ended(call_id: StringName, outcome: StringName)

enum State { IDLE, HELD, RINGING, CONNECTED }
enum Offer { OFFERED, HELD, BUSY, ALREADY_DONE, WRONG_PHASE, UNKNOWN, NOT_INCOMING }
enum Place { PLACED, BUSY, UNAVAILABLE, UNKNOWN, NOT_OUTGOING }

const OUTCOME_COMPLETED := &"completed"
const OUTCOME_CUT_SHORT := &"cut_short"
const OUTCOME_MISSED := &"missed"
const OUTCOME_LET_RING := &"let_ring"

var calls: CallData.CallSet
var host: TelephoneHost

var state := State.IDLE
## The call offered, ringing or in progress (&"" when idle).
var current: StringName = &""
## In conversation: the beat now showing.
var beat_id: StringName = &""
## The other party has been identified in this conversation.
var revealed := false
## Lines heard in this conversation, oldest first: {speaker, text} (speaker as shown).
var transcript: Array[Dictionary] = []
## Incoming calls offered while another was under way, in order.
var queue: Array[StringName] = []
## Finished calls: call id -> outcome (completed, cut_short, missed, let_ring).
var records: Dictionary[StringName, StringName] = {}
## Outgoing calls a finished call has made available.
var offered_outgoing: Array[StringName] = []
## Notes taken on the telephone pad: {id, call, text}, in order.
var notes: Array[Dictionary] = []
## Effect ids already applied (never applied twice).
var applied: Array[StringName] = []
## What the host said about the effects it carried out, newest last (not saved).
var confirmations: PackedStringArray = []


func _init(call_set: CallData.CallSet, telephone_host: TelephoneHost) -> void:
	calls = call_set
	host = telephone_host


# --- Queries -----------------------------------------------------------------------

func current_call() -> CallData:
	return calls.call_data(current) if current != &"" else null


func current_beat() -> CallData.Beat:
	var call := current_call()
	return call.beat(beat_id) if call and state == State.CONNECTED else null


func is_ringing() -> bool:
	return state == State.RINGING


func in_conversation() -> bool:
	return state == State.CONNECTED


func is_waiting_for_choice() -> bool:
	var beat := current_beat()
	return beat != null and beat.has_choices()


func outcome_of(call_id: StringName) -> StringName:
	return records.get(call_id, &"")


## How the other party in a call is named right now: their name once the conversation
## (or an earlier one) has established it, otherwise only how the voice sounds.
func party_label(call_id: StringName, known := false) -> String:
	var call := calls.call_data(call_id)
	var party := calls.party(call.party_id) if call else null
	if party == null:
		return "Caller"
	if known or party.known_from_start:
		return party_name(party)
	return party.unidentified if not party.unidentified.is_empty() else "Caller"


func party_name(party: CallData.Party) -> String:
	if party.character_id != &"":
		return host.character_name(party.character_id) if host else String(party.character_id)
	return party.name


## Who is speaking a beat, as the player should see it.
func speaker_label(speaker: StringName) -> String:
	match speaker:
		CallData.SPEAKER_OPERATOR:
			return "Operator"
		CallData.SPEAKER_YOU:
			return "You"
	return party_label(current, revealed)


## Outgoing calls the directory can offer now, in file order.
func available_outgoing() -> Array[StringName]:
	var found: Array[StringName] = []
	for call_id in calls.order:
		var call := calls.call_data(call_id)
		# An outgoing call can be made again; only incoming calls are once-only.
		if not call.is_incoming() and _outgoing_available(call):
			found.append(call_id)
	return found


func _outgoing_available(call: CallData) -> bool:
	if call.requires_contact != &"":
		return host != null and host.knows_contact(call.requires_contact)
	if call.id in offered_outgoing:
		return true
	# Otherwise only when some call offers it.
	for other_id in calls.order:
		var other := calls.call_data(other_id)
		if other.missed_offer == call.id:
			return false
		for effect in other.all_effects():
			if effect.type == CallData.EFFECT_OFFER_OUTGOING and effect.call_id == call.id:
				return false
	return true


# --- Incoming ---------------------------------------------------------------------

## A host offers an incoming call (an explicit trigger). It rings at once unless the
## host blocks presentation (then it is held until it does not) or another call is
## under way (then it waits its turn). Refused when already offered or finished, when
## it is not for this phase of the day, or when it is not an incoming call.
func offer(call_id: StringName) -> Offer:
	var call := calls.call_data(call_id)
	if call == null:
		return Offer.UNKNOWN
	if not call.is_incoming():
		return Offer.NOT_INCOMING
	if records.has(call_id) or current == call_id or queue.has(call_id):
		return Offer.ALREADY_DONE
	if not _phase_allows(call):
		return Offer.WRONG_PHASE
	if state != State.IDLE:
		queue.append(call_id)
		state_changed.emit()
		return Offer.BUSY
	current = call_id
	state = State.HELD
	var result := Offer.HELD
	if not _blocked():
		state = State.RINGING
		result = Offer.OFFERED
	state_changed.emit()
	return result


## Called by the presentation every frame (or by a host when its state changes): a
## held call starts ringing when nothing blocks it; a waiting call is offered when the
## line is free. Returns true when something changed.
func update() -> bool:
	if state == State.HELD and not _blocked():
		var call := current_call()
		if call and not _phase_allows(call):
			# The day changed while it was held: it is no longer for now. Treated as missed.
			_finish_missed(OUTCOME_MISSED)
			return true
		state = State.RINGING
		state_changed.emit()
		return true
	if state == State.IDLE and not queue.is_empty():
		var next: StringName = queue.pop_front()
		current = &""
		var result := offer(next)
		return result == Offer.OFFERED or result == Offer.HELD
	return false


## Picks up the receiver. Only while ringing.
func answer() -> bool:
	if state != State.RINGING:
		return false
	_connect(current)
	return true


## The player lets it ring: it stops and is recorded as missed (as if it rang out).
func let_ring() -> bool:
	if state != State.RINGING:
		return false
	_finish_missed(OUTCOME_LET_RING)
	return true


## It rang its authored number of times with nobody answering.
func ring_out() -> bool:
	if state != State.RINGING:
		return false
	_finish_missed(OUTCOME_MISSED)
	return true


# --- Outgoing ---------------------------------------------------------------------

func can_place(call_id: StringName) -> bool:
	var call := calls.call_data(call_id)
	return call != null and not call.is_incoming() and state == State.IDLE and available_outgoing().has(call_id)


## The player lifts the receiver to place a call from the directory.
func place(call_id: StringName) -> Place:
	var call := calls.call_data(call_id)
	if call == null:
		return Place.UNKNOWN
	if call.is_incoming():
		return Place.NOT_OUTGOING
	if state != State.IDLE:
		return Place.BUSY
	if not available_outgoing().has(call_id):
		return Place.UNAVAILABLE
	_connect(call_id)
	return Place.PLACED


# --- Conversation -----------------------------------------------------------------

## The player has heard the current line: on to the next. Refused while a reply must be
## chosen, and when the line just heard ended the call (hang up instead).
func advance() -> bool:
	var beat := current_beat()
	if beat == null or beat.has_choices():
		return false
	if beat.end != &"":
		_finish(beat.end)
		return true
	var next := _next_index(current_call(), beat)
	if next < 0:
		_finish(OUTCOME_COMPLETED)
		return true
	_reach(current_call().beats[next])
	return true


## The player chooses reply `index` at a beat that offers replies.
func choose(index: int) -> bool:
	var beat := current_beat()
	if beat == null or not beat.has_choices() or index < 0 or index >= beat.choices.size():
		return false
	var choice := beat.choices[index]
	transcript.append({"speaker": speaker_label(CallData.SPEAKER_YOU), "text": choice.text, "you": true})
	_reach(current_call().beat(choice.next))
	return true


## The current line ends the call: putting the receiver down now completes it.
func at_end() -> bool:
	var beat := current_beat()
	return beat != null and beat.end != &""


## Replaces the receiver. At the closing line this completes the call; earlier it cuts
## the call short (effects already reached stay; later ones never happen).
func hang_up() -> bool:
	var beat := current_beat()
	if beat == null:
		return false
	_finish(beat.end if beat.end != &"" else OUTCOME_CUT_SHORT)
	return true


# --- Internals --------------------------------------------------------------------

func _phase_allows(call: CallData) -> bool:
	match call.phase:
		CallData.PHASE_DAY:
			return host == null or not host.is_night()
		CallData.PHASE_NIGHT:
			return host != null and host.is_night()
	return true


func _blocked() -> bool:
	return host != null and host.is_presentation_blocked()


func _connect(call_id: StringName) -> void:
	current = call_id
	state = State.CONNECTED
	revealed = false
	transcript.clear()
	_reach(current_call().beats[0])


func _reach(beat: CallData.Beat) -> void:
	beat_id = beat.id
	if beat.reveal:
		revealed = true
	if not beat.has_choices():
		transcript.append({"speaker": speaker_label(beat.speaker), "text": beat.text, "you": beat.speaker == CallData.SPEAKER_YOU})
	for effect in beat.effects:
		_apply(effect)
	state_changed.emit()
	beat_reached.emit(beat.id)


func _next_index(call: CallData, beat: CallData.Beat) -> int:
	if beat.next != &"":
		return call.beat_index(beat.next)
	var i := call.beat_index(beat.id) + 1
	return i if i < call.beats.size() else -1


func _apply(effect: CallData.Effect) -> void:
	if effect.id in applied:
		return
	applied.append(effect.id)
	match effect.type:
		CallData.EFFECT_NOTE:
			notes.append({"id": String(effect.id), "call": String(current), "text": effect.text})
		CallData.EFFECT_OFFER_OUTGOING:
			if not offered_outgoing.has(effect.call_id):
				offered_outgoing.append(effect.call_id)
		CallData.EFFECT_REQUEST_VISIT:
			if host:
				var said := host.request_visit(effect.case_id)
				if not said.is_empty():
					confirmations.append(said)


func _finish(outcome: StringName) -> void:
	var call_id := current
	# An outgoing call can be made again; only the latest outcome is kept.
	records[call_id] = outcome
	_reset()
	state_changed.emit()
	call_ended.emit(call_id, outcome)


func _finish_missed(outcome: StringName) -> void:
	var call := current_call()
	var call_id := current
	records[call_id] = outcome
	if call:
		if not call.missed_note.is_empty():
			var note_id := StringName("missed_" + String(call_id))
			if not note_id in applied:
				applied.append(note_id)
				notes.append({"id": String(note_id), "call": String(call_id), "text": call.missed_note})
		if call.missed_offer != &"" and not offered_outgoing.has(call.missed_offer):
			offered_outgoing.append(call.missed_offer)
	_reset()
	state_changed.emit()
	call_ended.emit(call_id, outcome)


func _reset() -> void:
	state = State.IDLE
	current = &""
	beat_id = &""
	revealed = false
	transcript.clear()


# --- Saving -----------------------------------------------------------------------

const SAVE_VERSION := 1

## The line's state as plain data. A call that is ringing or held is saved as offered
## (it rings again from the first ring after a restart: ringing is presentation); a
## conversation is saved at its beat with what was heard.
func to_dictionary() -> Dictionary:
	var data := {
		"version": SAVE_VERSION,
		"calls_id": String(calls.id),
		"records": _string_keyed(records),
		"offered_outgoing": _strings(offered_outgoing),
		"notes": notes.duplicate(true),
		"applied": _strings(applied),
		"queue": _strings(queue),
	}
	if state != State.IDLE:
		data["current"] = {
			"call": String(current),
			"connected": state == State.CONNECTED,
			"beat": String(beat_id),
			"revealed": revealed,
			"transcript": transcript.duplicate(true),
		}
	return data


## Restores a saved state. Returns the problems found; on any problem nothing is
## changed (the caller starts afresh and says so). Every id must name this content.
func restore(data: Variant) -> PackedStringArray:
	var errors: PackedStringArray = []
	if not data is Dictionary:
		return PackedStringArray(["The telephone save is not an object."])
	var d: Dictionary = data
	if d.get("version") != SAVE_VERSION and not (d.get("version") is float and int(d["version"]) == SAVE_VERSION):
		errors.append("Unsupported telephone save version %s." % ContentChecks.describe(d.get("version")))
	if str(d.get("calls_id", "")) != String(calls.id):
		errors.append("The telephone save is for other calls (%s)." % ContentChecks.describe(d.get("calls_id")))
	var new_records: Dictionary[StringName, StringName] = {}
	var raw_records: Variant = d.get("records", {})
	if raw_records is Dictionary:
		for key: Variant in raw_records:
			if calls.call_data(StringName(str(key))) == null:
				errors.append("Unknown call %s in the telephone save." % key)
			elif not raw_records[key] is String or not ContentChecks.is_snake_case(raw_records[key]):
				errors.append("Call %s has an invalid outcome." % key)
			else:
				new_records[StringName(str(key))] = StringName(raw_records[key])
	else:
		errors.append("records must be an object.")
	var new_offered := _call_list(d.get("offered_outgoing", []), "offered_outgoing", false, errors)
	var new_queue := _call_list(d.get("queue", []), "queue", true, errors)
	var new_applied: Array[StringName] = []
	var raw_applied: Variant = d.get("applied", [])
	if raw_applied is Array:
		for value: Variant in raw_applied:
			if value is String and ContentChecks.is_snake_case(value):
				new_applied.append(StringName(value))
			else:
				errors.append("Invalid applied effect %s." % ContentChecks.describe(value))
	else:
		errors.append("applied must be an array.")
	var new_notes: Array[Dictionary] = []
	var raw_notes: Variant = d.get("notes", [])
	if raw_notes is Array:
		for value: Variant in raw_notes:
			if value is Dictionary and value.get("text") is String and value.get("id") is String \
					and calls.call_data(StringName(str(value.get("call", "")))) != null:
				new_notes.append({"id": value["id"], "call": value["call"], "text": value["text"]})
			else:
				errors.append("Invalid telephone note %s." % ContentChecks.describe(value))
	else:
		errors.append("notes must be an array.")
	var cur: Dictionary = {}
	if d.has("current"):
		var raw_cur: Variant = d["current"]
		var call: CallData = calls.call_data(StringName(str(raw_cur.get("call", "")))) if raw_cur is Dictionary else null
		if call == null:
			errors.append("The call in progress is not one of these calls.")
		elif raw_cur.get("connected") == true:
			if call.beat(StringName(str(raw_cur.get("beat", "")))) == null:
				errors.append("The call in progress names an unknown beat %s." % ContentChecks.describe(raw_cur.get("beat")))
			elif not raw_cur.get("transcript") is Array:
				errors.append("The call in progress has no transcript.")
			else:
				cur = raw_cur
		elif not call.is_incoming():
			errors.append("An outgoing call cannot be waiting to ring.")
		else:
			cur = raw_cur
	if not errors.is_empty():
		return errors
	records = new_records
	offered_outgoing = new_offered
	queue = new_queue
	applied = new_applied
	notes = new_notes
	_reset()
	if not cur.is_empty():
		current = StringName(cur["call"])
		if cur["connected"]:
			state = State.CONNECTED
			beat_id = StringName(cur["beat"])
			revealed = cur.get("revealed", false) == true
			for line: Variant in cur["transcript"]:
				if line is Dictionary:
					transcript.append({"speaker": str(line.get("speaker", "")), "text": str(line.get("text", "")), "you": line.get("you", false) == true})
		else:
			# Offered before the restart: it is offered again, held until it can ring.
			state = State.HELD
	state_changed.emit()
	return errors


func _call_list(raw: Variant, label: String, incoming: bool, errors: PackedStringArray) -> Array[StringName]:
	var found: Array[StringName] = []
	if not raw is Array:
		errors.append("%s must be an array." % label)
		return found
	for value: Variant in raw:
		var call := calls.call_data(StringName(str(value))) if value is String else null
		if call == null or call.is_incoming() != incoming:
			errors.append("%s names %s, which is not a known %s call." % [label, ContentChecks.describe(value), "incoming" if incoming else "outgoing"])
		else:
			found.append(call.id)
	return found


static func _strings(ids: Array[StringName]) -> Array:
	var out: Array = []
	for id in ids:
		out.append(String(id))
	return out


static func _string_keyed(d: Dictionary[StringName, StringName]) -> Dictionary:
	var out := {}
	for key in d:
		out[String(key)] = String(d[key])
	return out
