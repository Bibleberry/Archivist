class_name InterludeState
extends RefCounted
## The explicit start / advance / complete contract for illustrated interludes
## (Build 018), and their persistent position. Pure state: no nodes, no timing.
##
## A host (the demonstration desk now; Build 015's story occurrences later):
##   1. request(id)            asks for a sequence; it waits in a queue.
##   2. begin_next(origin)     at a suitable boundary, starts the next queued
##                             sequence and keeps `origin`, the host's snapshot of
##                             the view and research context to return to.
##   3. advance() / back()     move through beats already allowed.
##   4. finish()               at the last beat (or after a confirmed skip) ends the
##                             reading and hands `origin` back.
##   5. acknowledge(id)        true exactly once per sequence, ever: the host applies
##                             its own consequences only then, and saves them in the
##                             same write as this state.
## A sequence is presentation, not a source of narrative truth: this state records
## only reading position and whether completion has been acknowledged.

const SAVE_VERSION := 1


class Record:
	extends RefCounted
	var position := 0
	## Furthest beat reached in any reading. Going to a beat beyond it is refused, so
	## unread narrative is never exposed by back, jump or a damaged save.
	var furthest := 0
	var completions := 0
	var in_progress := false
	var acknowledged := false
	## Completed but not yet acknowledged by the host (survives a restart).
	var ack_pending := false


var records: Dictionary[StringName, Record] = {}
var active: StringName = &""
var origin: Dictionary = {}
var queue: Array[StringName] = []
var _sequences: Dictionary[StringName, InterludeData] = {}


func _init(sequences: Dictionary[StringName, InterludeData] = {}) -> void:
	_sequences = sequences


func record(id: StringName) -> Record:
	if not records.has(id):
		records[id] = Record.new()
	return records[id]


func is_active() -> bool:
	return active != &""


func active_sequence() -> InterludeData:
	return _sequences.get(active)


func position() -> int:
	return record(active).position if is_active() else -1


func current_beat() -> InterludeData.Beat:
	var sequence := active_sequence()
	return sequence.beats[position()] if sequence else null


func is_at_last_beat() -> bool:
	var sequence := active_sequence()
	return sequence != null and position() == sequence.last_index()


## Queues a sequence. Returns "" when queued, otherwise why it was refused.
func request(id: StringName) -> String:
	var sequence: InterludeData = _sequences.get(id)
	if sequence == null:
		return "no valid interlude %s is loaded" % id
	if active == id or queue.has(id):
		return "%s is already under way or waiting" % id
	if records.has(id) and records[id].completions > 0 and not sequence.repeatable:
		return "%s has been read and is not repeatable" % id
	queue.append(id)
	return ""


## Starts the next queued sequence, keeping `origin_snapshot` for the return. The
## host calls this only at a suitable boundary. Returns the started id, or &"".
func begin_next(origin_snapshot: Dictionary) -> StringName:
	if is_active() or queue.is_empty():
		return &""
	var id: StringName = queue.pop_front()
	var rec := record(id)
	if not rec.in_progress:
		rec.position = 0
		if rec.completions == 0:
			rec.furthest = 0
	rec.in_progress = true
	active = id
	origin = origin_snapshot.duplicate(true)
	return id


func can_go_back() -> bool:
	var sequence := active_sequence()
	return sequence != null and sequence.allow_back and position() > 0


func can_skip() -> bool:
	var sequence := active_sequence()
	if sequence == null or is_at_last_beat():
		return false
	return sequence.allow_skip or record(active).completions > 0


func advance() -> bool:
	if not is_active() or is_at_last_beat():
		return false
	var rec := record(active)
	rec.position += 1
	rec.furthest = maxi(rec.furthest, rec.position)
	return true


func back() -> bool:
	if not can_go_back():
		return false
	record(active).position -= 1
	return true


## Moves to a beat already reached (never beyond the furthest read).
func go_to(index: int) -> bool:
	var rec := record(active) if is_active() else null
	if rec == null or index < 0 or index > rec.furthest or index == rec.position:
		return false
	if index < rec.position and not active_sequence().allow_back:
		return false
	rec.position = index
	return true


## Ends the active reading. Allowed at the last beat, or with `skipped` when
## can_skip(). Returns the origin snapshot to restore; empty when refused (so a
## repeated press is harmless).
func finish(skipped := false) -> Dictionary:
	if not is_active():
		return {}
	if not is_at_last_beat() and not (skipped and can_skip()):
		return {}
	var rec := record(active)
	rec.furthest = active_sequence().last_index()
	rec.position = 0
	rec.in_progress = false
	rec.completions += 1
	if not rec.acknowledged:
		rec.ack_pending = true
	var returned := origin
	active = &""
	origin = {}
	return returned


func pending_acknowledgements() -> Array[StringName]:
	var pending: Array[StringName] = []
	for id: StringName in records:
		if records[id].ack_pending:
			pending.append(id)
	return pending


## True exactly once per sequence: the moment the host should apply its effects.
func acknowledge(id: StringName) -> bool:
	var rec: Record = records.get(id)
	if rec == null or not rec.ack_pending:
		return false
	rec.ack_pending = false
	rec.acknowledged = true
	return true


func is_acknowledged(id: StringName) -> bool:
	return records.has(id) and records[id].acknowledged


func to_dict() -> Dictionary:
	var out_records := {}
	var ids: Array = records.keys()
	ids.sort()
	for id: StringName in ids:
		var rec: Record = records[id]
		out_records[String(id)] = {
			"position": rec.position, "furthest": rec.furthest, "completions": rec.completions,
			"in_progress": rec.in_progress, "acknowledged": rec.acknowledged, "ack_pending": rec.ack_pending,
		}
	var out_queue: Array[String] = []
	for id in queue:
		out_queue.append(String(id))
	return {
		"version": SAVE_VERSION, "records": out_records, "active": String(active),
		"origin": origin.duplicate(true), "queue": out_queue,
	}


## Rebuilds state from to_dict() output against the loaded sequences. Anything
## damaged or referring to a sequence no longer loaded is dropped with a notice;
## positions are clamped so a save can never open an unread beat.
static func from_dict(data: Variant, sequences: Dictionary[StringName, InterludeData],
		notices: PackedStringArray) -> InterludeState:
	var state := InterludeState.new(sequences)
	if not data is Dictionary:
		notices.append("Interlude state is not an object; starting afresh.")
		return state
	if not ContentChecks.is_integer(data.get("version")) or int(data["version"]) != SAVE_VERSION:
		notices.append("Interlude state has an unsupported version; starting afresh.")
		return state
	var raw_records: Variant = data.get("records", {})
	if raw_records is Dictionary:
		for key: Variant in raw_records:
			var id := StringName(str(key))
			var sequence: InterludeData = sequences.get(id)
			if sequence == null:
				notices.append("Interlude %s is no longer loaded; its reading position was dropped." % id)
				continue
			var raw: Variant = raw_records[key]
			if not raw is Dictionary:
				notices.append("Interlude %s has a damaged record; it was reset." % id)
				continue
			var rec := Record.new()
			rec.completions = maxi(0, _int(raw, "completions"))
			rec.furthest = clampi(_int(raw, "furthest"), 0, sequence.last_index())
			if rec.completions > 0:
				rec.furthest = sequence.last_index()
			rec.position = clampi(_int(raw, "position"), 0, rec.furthest)
			rec.in_progress = raw.get("in_progress") == true
			rec.acknowledged = raw.get("acknowledged") == true
			rec.ack_pending = raw.get("ack_pending") == true and not rec.acknowledged
			if rec.ack_pending and rec.completions == 0:
				rec.ack_pending = false
			state.records[id] = rec
	var raw_active := StringName(str(data.get("active", "")))
	if raw_active != &"":
		if state.records.has(raw_active) and state.records[raw_active].in_progress:
			state.active = raw_active
			state.origin = data["origin"].duplicate(true) if data.get("origin") is Dictionary else {}
		else:
			notices.append("The interlude under way could not be resumed.")
	for id: StringName in state.records:
		if id != state.active:
			state.records[id].in_progress = false
	if data.get("queue") is Array:
		for raw_id: Variant in data["queue"]:
			var id := StringName(str(raw_id))
			if sequences.has(id) and id != state.active and not state.queue.has(id):
				state.queue.append(id)
	return state


static func _int(data: Dictionary, key: String) -> int:
	return int(data[key]) if ContentChecks.is_integer(data.get(key)) else 0
