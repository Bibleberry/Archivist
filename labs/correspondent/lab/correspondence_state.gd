extends RefCounted
## The player's outgoing correspondence, as prototype state isolated from the game save.
##
## Each authored request goes through one record:
##   drafted   - chosen and under review; nothing has been sent
##   pending   - dispatched; the reply is due at `due_checkpoint`
##   arriving  - due; a delivery request has been handed to the host, not yet confirmed
##   delivered - the host has put the reply in its drop box, sealed
##   opened    - the player opened it; its effects were handed to the host once
## A request is sent at most once and its reply comes at most once, whatever the input
## or reloads. Time is never read from a clock: the host supplies checkpoints.

const VERSION := 1
const DRAFTED := "drafted"
const PENDING := "pending"
const ARRIVING := "arriving"
const DELIVERED := "delivered"
const OPENED := "opened"
const STATUSES := [DRAFTED, PENDING, ARRIVING, DELIVERED, OPENED]

var book
var checkpoint := 1
## request id -> {status, dispatched_at, due_checkpoint, order}
var records := {}
var _order := 0


func _init(correspondence_book) -> void:
	book = correspondence_book


func status(request_id: String) -> String:
	return records.get(request_id, {}).get("status", "")


## Recipients the player legitimately knows of, given the host's flags.
func known_recipients(flags: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in book.recipients:
		if book.condition_holds(r.known_when, flags):
			out.append(r)
	return out


## Requests the player may see for a recipient: eligible ones, and any already begun.
## Undiscovered requests are never listed.
func visible_requests(recipient_id: String, flags: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in book.requests_for(recipient_id):
		if records.has(r.id) or book.condition_holds(r.eligible_when, flags):
			out.append(r)
	return out


## Why a request cannot be drafted or sent now, or "" when it can.
func problem(request_id: String, flags: Dictionary) -> String:
	var req: Dictionary = book.request(request_id)
	if req.is_empty():
		return "unknown_request"
	var rcp: Dictionary = book.recipient(req.recipient)
	if not book.condition_holds(rcp.known_when, flags):
		return "unknown_recipient"
	if not book.condition_holds(req.eligible_when, flags):
		return "not_eligible"
	var s := status(request_id)
	if s != "" and s != DRAFTED:
		return "already_sent"
	return ""


func draft(request_id: String, flags: Dictionary) -> String:
	var p := problem(request_id, flags)
	if p != "":
		return p
	if not records.has(request_id):
		_order += 1
		records[request_id] = {"status": DRAFTED, "order": _order}
	return ""


func discard_draft(request_id: String) -> void:
	if status(request_id) == DRAFTED:
		records.erase(request_id)


## Sends a drafted request. Refuses anything not drafted, so a second press sends nothing.
func dispatch(request_id: String, flags: Dictionary) -> String:
	if status(request_id) != DRAFTED:
		return "already_sent" if records.has(request_id) else "not_drafted"
	var p := problem(request_id, flags)
	if p != "":
		return p
	var req: Dictionary = book.request(request_id)
	var rec: Dictionary = records[request_id]
	rec.status = PENDING
	rec.dispatched_at = checkpoint
	rec.due_checkpoint = checkpoint + int(req.reply.after_checkpoints)
	return ""


## The host reports that the story has reached `value`. Returns the delivery requests
## now due (including any the host never confirmed before a reload); each names the
## request, the reply's letter resource id and its sender. Checkpoints never go back.
func reach_checkpoint(value: int) -> Array[Dictionary]:
	if value > checkpoint:
		checkpoint = value
	return due_deliveries()


func due_deliveries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in _ids_in_order():
		var rec: Dictionary = records[id]
		if rec.status == PENDING and checkpoint >= rec.due_checkpoint:
			rec.status = ARRIVING
		if rec.status == ARRIVING:
			var reply: Dictionary = book.request(id).reply
			out.append({"request": id, "resource": reply.document.id, "sender": reply.sender})
	return out


## The host confirms it has put the reply in its drop box. Idempotent.
func confirm_delivered(request_id: String) -> bool:
	if status(request_id) != ARRIVING:
		return false
	records[request_id].status = DELIVERED
	return true


## The player explicitly opened the reply at the drop box. The first opening returns
## its effects for the host to apply; later readings return none.
func open_reply(request_id: String) -> Dictionary:
	var s := status(request_id)
	if s != DELIVERED and s != OPENED:
		return {}
	var reply: Dictionary = book.request(request_id).reply
	var first := s == DELIVERED
	records[request_id].status = OPENED
	return {
		"document": reply.document,
		"sender": reply.sender,
		"kind": reply.kind,
		"set_flags": reply.get("on_open", {}).get("set_flags", []) if first else [],
		"acknowledgement": reply.get("host_acknowledgement", "") if first else "",
		"first": first,
	}


func outgoing() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in _ids_in_order():
		var rec: Dictionary = records[id]
		if rec.status == DRAFTED:
			continue
		out.append({"request": id, "status": rec.status, "dispatched_at": rec.dispatched_at, "due": rec.due_checkpoint})
	return out


func _ids_in_order() -> Array:
	var ids := records.keys()
	ids.sort_custom(func(a, b): return records[a].order < records[b].order)
	return ids


func to_dict() -> Dictionary:
	var out := {}
	for id in records:
		out[id] = records[id].duplicate()
	return {"version": VERSION, "checkpoint": checkpoint, "order": _order, "records": out}


## Restores saved state, refusing (and leaving this state untouched) anything that
## does not fit the authored correspondence. Returns "" or the reason.
func from_dict(data) -> String:
	if not data is Dictionary or int(data.get("version", 0)) != VERSION:
		return "unsupported correspondence version"
	var cp = data.get("checkpoint")
	if not (cp is float or cp is int) or cp < 1:
		return "bad checkpoint"
	var raw = data.get("records")
	if not raw is Dictionary:
		return "bad records"
	var restored := {}
	var max_order := 0
	for id in raw:
		var rec = raw[id]
		if book.request(id).is_empty():
			return "unknown request %s" % id
		if not rec is Dictionary or not rec.get("status") in STATUSES:
			return "bad record %s" % id
		var r := {"status": rec.status, "order": int(rec.get("order", 0))}
		max_order = maxi(max_order, r.order)
		if rec.status != DRAFTED:
			if not rec.has("dispatched_at") or not rec.has("due_checkpoint"):
				return "record %s lacks its dispatch" % id
			r.dispatched_at = int(rec.dispatched_at)
			r.due_checkpoint = int(rec.due_checkpoint)
		restored[id] = r
	records = restored
	checkpoint = int(cp)
	_order = maxi(int(data.get("order", 0)), max_order)
	return ""
