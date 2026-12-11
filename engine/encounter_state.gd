class_name EncounterState
extends RefCounted
## The host contract for face-to-face encounters (Build 025) and their saved
## positions. Pure state: no nodes, no timing, no clock and no schedule.
##
## Three things are kept apart:
##   a person      CharacterData, one stable identity (`char_...`);
##   an encounter  EncounterData, one authored conversation (`encounter_...`);
##   an occurrence the host's own id for one particular meeting happening in its
##                 world (Build 015's occurrence id; here, the demonstration's).
## Records are kept per occurrence. Any inquiry a person may bring belongs to the
## consultation lifecycle and is never created here.
##
## A host:
##   1. offer(occurrence, encounter, context)  asks for a meeting. `context` is the
##        host's: {"location": id, "facts": [...], "eligible": bool, "reason": text}.
##        Refused with a reason, otherwise it waits in a queue.
##   2. begin_next(origin)  at a suitable boundary starts the next waiting meeting,
##        keeping `origin`, the host's snapshot of its location or study context.
##   3. advance() / choose(i)  move through the conversation at the player's pace.
##   4. The meeting ends (an ending beat or action), is deferred (an action that
##        defers) or is stepped away from (resumable): each returns `origin` once.
##   5. take_information()  hands over each piece of information reached, once.
##      acknowledge(occurrence)  returns the outcome exactly once, ever. The host
##        applies its consequences only then, and saves them in the same write.

const SAVE_VERSION := 1
const EXIT_ENDED := &"ended"
const EXIT_DEFERRED := &"deferred"
const EXIT_STEPPED_AWAY := &"stepped_away"

const STAGE_NEW := &"new"
const STAGE_IN_PROGRESS := &"in_progress"
const STAGE_DEFERRED := &"deferred"
const STAGE_COMPLETED := &"completed"


class Record:
	extends RefCounted
	var occurrence: StringName
	var encounter: StringName
	var stage: StringName = STAGE_NEW
	## The beat shown (or to be shown on return). Always one already reached.
	var position: StringName = &""
	## Beats reached in the current pass, in order: "earlier in the conversation".
	var history: Array[StringName] = []
	var named := false
	var revisiting := false
	## Facts and location the host gave when this meeting was offered.
	var facts: PackedStringArray = []
	var location := ""
	var outcome: StringName = &""
	var meetings := 0
	var deferrals := 0
	var given: Array[StringName] = []
	var info_pending: Array[StringName] = []
	var ack_pending := false
	var acknowledged := false


class Exit:
	extends RefCounted
	var occurrence: StringName
	var kind: StringName
	var outcome: StringName
	var origin: Dictionary


var records: Dictionary[StringName, Record] = {}
var active: StringName = &""
var origin: Dictionary = {}
var queue: Array[StringName] = []
var _encounters: Dictionary[StringName, EncounterData] = {}


func _init(encounters: Dictionary[StringName, EncounterData] = {}) -> void:
	_encounters = encounters


func record(occurrence: StringName) -> Record:
	return records.get(occurrence)


func is_active() -> bool:
	return active != &""


func active_record() -> Record:
	return records.get(active)


func active_encounter() -> EncounterData:
	var rec := active_record()
	return _encounters.get(rec.encounter) if rec else null


func encounter_of(occurrence: StringName) -> EncounterData:
	var rec := record(occurrence)
	return _encounters.get(rec.encounter) if rec else null


func current_beat() -> EncounterData.Beat:
	var encounter := active_encounter()
	return encounter.beat(active_record().position) if encounter else null


## How the speaker of the current beat is attributed: the person's name once
## disclosed, otherwise the encounter's stranger label; "" for narration.
func speaker_label(person: CharacterData) -> String:
	var beat := current_beat()
	if beat == null or beat.speaker == EncounterData.SPEAKER_NARRATION:
		return ""
	if active_record().named or active_encounter().stranger_label.is_empty():
		return person.name if person else ""
	return active_encounter().stranger_label


func is_named(occurrence: StringName) -> bool:
	var rec := record(occurrence)
	return rec != null and (rec.named or _encounters[rec.encounter].stranger_label.is_empty())


## The actions offered on the current beat: those whose required facts the host
## said were known when the meeting was offered.
func available_choices() -> Array[EncounterData.Choice]:
	var out: Array[EncounterData.Choice] = []
	var beat := current_beat()
	if beat == null:
		return out
	for choice in beat.choices:
		var ok := true
		for fact in choice.requires:
			if not active_record().facts.has(fact):
				ok = false
		if ok:
			out.append(choice)
	return out


func can_continue() -> bool:
	var beat := current_beat()
	return beat != null and not beat.has_choices()


func can_step_away() -> bool:
	return is_active() and active_encounter().allow_step_away


## Asks for a meeting. Returns "" when it waits to begin, otherwise why it was refused.
func offer(occurrence: StringName, encounter_id: StringName, context: Dictionary = {}) -> String:
	var encounter: EncounterData = _encounters.get(encounter_id)
	if encounter == null:
		return "no valid encounter %s is loaded" % encounter_id
	if not ContentChecks.is_snake_case(String(occurrence)):
		return "the occurrence id %s is not a snake_case id" % occurrence
	if context.get("eligible", true) != true:
		return str(context.get("reason", "the host says this meeting cannot happen now"))
	var rec := record(occurrence)
	if rec != null and rec.encounter != encounter_id:
		return "occurrence %s is already the meeting %s" % [occurrence, rec.encounter]
	if active == occurrence or queue.has(occurrence):
		return "%s is already under way or waiting" % occurrence
	if rec != null and rec.stage == STAGE_COMPLETED and not encounter.repeatable:
		return "%s has already happened and is not repeated" % occurrence
	if rec == null and not encounter.repeatable and has_completed(encounter_id):
		return "the encounter %s has already happened and is not repeated" % encounter_id
	if rec == null:
		rec = Record.new()
		rec.occurrence = occurrence
		rec.encounter = encounter_id
		records[occurrence] = rec
	var facts: Variant = context.get("facts", [])
	rec.facts = PackedStringArray(facts) if facts is Array or facts is PackedStringArray else PackedStringArray()
	rec.location = str(context.get("location", ""))
	queue.append(occurrence)
	return ""


## Withdraws a waiting (not yet shown) meeting, e.g. when the host's eligibility
## lapses. Returns whether anything was withdrawn.
func withdraw(occurrence: StringName) -> bool:
	if not queue.has(occurrence):
		return false
	queue.erase(occurrence)
	var rec := record(occurrence)
	if rec.stage == STAGE_NEW and rec.history.is_empty():
		records.erase(occurrence)
	return true


## Starts the next waiting meeting at a boundary the host chose, keeping
## `origin_snapshot` for the return. A deferred or stepped-away meeting resumes on
## the beat it was left at; a completed repeatable one plays its revisit beats.
func begin_next(origin_snapshot: Dictionary) -> StringName:
	if is_active() or queue.is_empty():
		return &""
	var occurrence: StringName = queue.pop_front()
	var rec := record(occurrence)
	var encounter: EncounterData = _encounters[rec.encounter]
	if rec.stage == STAGE_COMPLETED or (rec.stage == STAGE_NEW and rec.history.is_empty() and has_completed(rec.encounter)):
		rec.revisiting = true
		rec.history.clear()
		_reach(rec, encounter, encounter.revisit[0])
	elif rec.position == &"" or encounter.beat(rec.position) == null:
		rec.history.clear()
		_reach(rec, encounter, encounter.beats[0])
	rec.stage = STAGE_IN_PROGRESS
	active = occurrence
	origin = origin_snapshot.duplicate(true)
	return occurrence


## Continue on a beat without actions. Returns the Exit when this ends the meeting
## (null while it goes on, and null when refused, so a repeated press is harmless).
func advance() -> Exit:
	if not can_continue():
		return null
	var encounter := active_encounter()
	var beat := current_beat()
	var after := encounter.following(beat)
	if after == &"":
		return _end(beat.end if beat.end != &"" else EncounterLoader.DEFAULT_OUTCOME)
	_reach(active_record(), encounter, encounter.beat(after))
	return null


## Takes the i-th available action. Returns the Exit when it ends or defers the
## meeting; null while it goes on or when refused (an unknown index, or no actions).
func choose(index: int) -> Exit:
	var choices := available_choices()
	if index < 0 or index >= choices.size():
		return null
	var choice := choices[index]
	if choice.defers():
		return _defer()
	if choice.outcome != &"":
		return _end(choice.outcome)
	_reach(active_record(), active_encounter(), active_encounter().beat(choice.next))
	return null


## Leaves the meeting mid-way, to resume on the same beat when it is offered again.
func step_away() -> Exit:
	if not can_step_away():
		return null
	var rec := active_record()
	return _exit(EXIT_STEPPED_AWAY, &"", rec)


## Each piece of information reached and not yet handed over, once, with its source
## (the person, the encounter and the occurrence). Saved as pending until taken.
func take_information() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ids: Array = records.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for occurrence: StringName in ids:
		var rec := records[occurrence]
		var encounter: EncounterData = _encounters[rec.encounter]
		for info_id in rec.info_pending:
			var entry := encounter.information[info_id].to_dict()
			entry["source"] = {"kind": "person", "person": String(encounter.person),
				"encounter": String(rec.encounter), "occurrence": String(occurrence), "location": rec.location}
			out.append(entry)
			rec.given.append(info_id)
		rec.info_pending.clear()
	return out


func pending_acknowledgements() -> Array[StringName]:
	var out: Array[StringName] = []
	for occurrence: StringName in records:
		if records[occurrence].ack_pending:
			out.append(occurrence)
	return out


## The completed meeting's outcome exactly once, ever ({} afterwards and before).
func acknowledge(occurrence: StringName) -> Dictionary:
	var rec := record(occurrence)
	if rec == null or not rec.ack_pending:
		return {}
	rec.ack_pending = false
	rec.acknowledged = true
	var encounter: EncounterData = _encounters[rec.encounter]
	return {"occurrence": String(occurrence), "encounter": String(rec.encounter),
		"person": String(encounter.person), "outcome": String(rec.outcome), "location": rec.location}


## Occurrences that have met this person, in id order (a person is not a meeting).
func occurrences_with(person: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for occurrence: StringName in records:
		if _encounters[records[occurrence].encounter].person == person and records[occurrence].meetings + records[occurrence].history.size() > 0:
			out.append(occurrence)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


## Whether any meeting has completed this encounter: a later meeting then plays only
## its revisit beats.
func has_completed(encounter_id: StringName) -> bool:
	for rec: Record in records.values():
		if rec.encounter == encounter_id and rec.meetings > 0:
			return true
	return false


func _reach(rec: Record, encounter: EncounterData, beat: EncounterData.Beat) -> void:
	rec.position = beat.id
	if not rec.history.has(beat.id):
		rec.history.append(beat.id)
	if beat.discloses_name:
		rec.named = true
	for info_id in beat.gives:
		if not rec.given.has(info_id) and not rec.info_pending.has(info_id):
			rec.info_pending.append(info_id)


func _end(outcome: StringName) -> Exit:
	var rec := active_record()
	var first := rec.meetings == 0
	rec.meetings += 1
	rec.stage = STAGE_COMPLETED
	if first:
		rec.outcome = outcome
		rec.ack_pending = not rec.acknowledged
	var exit := _exit(EXIT_ENDED, outcome if first else rec.outcome, rec)
	rec.position = &""
	rec.revisiting = false
	return exit


func _defer() -> Exit:
	var rec := active_record()
	rec.stage = STAGE_DEFERRED
	rec.deferrals += 1
	return _exit(EXIT_DEFERRED, EncounterData.OUTCOME_DEFERRED, rec)


func _exit(kind: StringName, outcome: StringName, rec: Record) -> Exit:
	var exit := Exit.new()
	exit.occurrence = rec.occurrence
	exit.kind = kind
	exit.outcome = outcome
	exit.origin = origin
	active = &""
	origin = {}
	return exit


func to_dict() -> Dictionary:
	var out := {}
	var ids: Array = records.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for occurrence: StringName in ids:
		var rec := records[occurrence]
		out[String(occurrence)] = {
			"encounter": String(rec.encounter), "stage": String(rec.stage), "position": String(rec.position),
			"history": _strings(rec.history), "named": rec.named, "revisiting": rec.revisiting,
			"facts": Array(rec.facts), "location": rec.location, "outcome": String(rec.outcome),
			"meetings": rec.meetings, "deferrals": rec.deferrals, "given": _strings(rec.given),
			"info_pending": _strings(rec.info_pending), "ack_pending": rec.ack_pending, "acknowledged": rec.acknowledged,
		}
	return {"version": SAVE_VERSION, "records": out, "active": String(active),
		"origin": origin.duplicate(true), "queue": _strings(queue)}


## Rebuilds state from to_dict() output against the loaded encounters. Anything
## damaged or naming an encounter no longer loaded is dropped with a notice; a
## position never lands on a beat that was not reached (unread dialogue stays
## unread), and given information is never handed over a second time.
static func from_dict(data: Variant, encounters: Dictionary[StringName, EncounterData],
		notices: PackedStringArray) -> EncounterState:
	var state := EncounterState.new(encounters)
	if not data is Dictionary:
		notices.append("Encounter state is not an object; starting afresh.")
		return state
	if not ContentChecks.is_integer(data.get("version")) or int(data["version"]) != SAVE_VERSION:
		notices.append("Encounter state has an unsupported version; starting afresh.")
		return state
	var raw_records: Variant = data.get("records", {})
	if raw_records is Dictionary:
		for key: Variant in raw_records:
			var raw: Variant = raw_records[key]
			var occurrence := StringName(str(key))
			if not raw is Dictionary or not ContentChecks.is_snake_case(str(key)):
				notices.append("Meeting %s has a damaged record; it was reset." % key)
				continue
			var encounter: EncounterData = encounters.get(StringName(str(raw.get("encounter", ""))))
			if encounter == null:
				notices.append("Meeting %s refers to an encounter no longer loaded; it was dropped." % key)
				continue
			var rec := Record.new()
			rec.occurrence = occurrence
			rec.encounter = encounter.id
			var stage := StringName(str(raw.get("stage", "")))
			rec.stage = stage if stage in [STAGE_NEW, STAGE_IN_PROGRESS, STAGE_DEFERRED, STAGE_COMPLETED] else STAGE_NEW
			rec.revisiting = raw.get("revisiting") == true and rec.stage == STAGE_IN_PROGRESS and encounter.repeatable
			rec.meetings = maxi(0, int(raw["meetings"])) if ContentChecks.is_integer(raw.get("meetings")) else 0
			if rec.meetings > 0 and not rec.revisiting:
				rec.stage = STAGE_COMPLETED
			elif rec.meetings == 0 and rec.stage == STAGE_COMPLETED:
				rec.stage = STAGE_NEW
			rec.deferrals = maxi(0, int(raw["deferrals"])) if ContentChecks.is_integer(raw.get("deferrals")) else 0
			rec.location = str(raw.get("location", ""))
			if raw.get("facts") is Array:
				for fact: Variant in raw["facts"]:
					rec.facts.append(str(fact))
			for beat_id in _string_names(raw.get("history")):
				var beat := encounter.beat(beat_id)
				if beat != null and encounter.is_revisit_beat(beat_id) == rec.revisiting and not rec.history.has(beat_id):
					rec.history.append(beat_id)
			var position := StringName(str(raw.get("position", "")))
			if rec.stage in [STAGE_IN_PROGRESS, STAGE_DEFERRED]:
				if not rec.history.has(position):
					if not position.is_empty():
						notices.append("Meeting %s could not resume where it was; it starts again." % key)
					rec.history.clear()
					position = &""
				rec.position = position
				if position == &"":
					rec.stage = STAGE_NEW
			rec.named = raw.get("named") == true
			for beat_id in rec.history:
				if encounter.beat(beat_id).discloses_name:
					rec.named = true
			for info_id in _string_names(raw.get("given")):
				if encounter.information.has(info_id) and not rec.given.has(info_id):
					rec.given.append(info_id)
			for info_id in _string_names(raw.get("info_pending")):
				if encounter.information.has(info_id) and not rec.given.has(info_id) and not rec.info_pending.has(info_id):
					rec.info_pending.append(info_id)
			if rec.meetings > 0:
				rec.outcome = StringName(str(raw.get("outcome", EncounterLoader.DEFAULT_OUTCOME)))
				rec.acknowledged = raw.get("acknowledged") == true
				rec.ack_pending = raw.get("ack_pending") == true and not rec.acknowledged
			state.records[occurrence] = rec
	var raw_active := StringName(str(data.get("active", "")))
	if raw_active != &"":
		var rec := state.record(raw_active)
		if rec != null and rec.stage == STAGE_IN_PROGRESS and rec.position != &"":
			state.active = raw_active
			state.origin = data["origin"].duplicate(true) if data.get("origin") is Dictionary else {}
		else:
			notices.append("The conversation under way could not be resumed.")
	for occurrence: StringName in state.records:
		var rec := state.records[occurrence]
		if occurrence != state.active and rec.stage == STAGE_IN_PROGRESS:
			rec.stage = STAGE_DEFERRED if not rec.revisiting else STAGE_COMPLETED
			if rec.revisiting:
				rec.revisiting = false
				rec.position = &""
				rec.history.clear()
	for occurrence in _string_names(data.get("queue")):
		if state.records.has(occurrence) and occurrence != state.active and not state.queue.has(occurrence):
			var rec := state.records[occurrence]
			if rec.stage != STAGE_COMPLETED or encounters[rec.encounter].repeatable:
				state.queue.append(occurrence)
	return state


static func _strings(values: Array[StringName]) -> Array[String]:
	var out: Array[String] = []
	for value in values:
		out.append(String(value))
	return out


static func _string_names(raw: Variant) -> Array[StringName]:
	var out: Array[StringName] = []
	if raw is Array:
		for value: Variant in raw:
			if value is String:
				out.append(StringName(value))
	return out
