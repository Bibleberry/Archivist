class_name CorrespondenceState
extends RefCounted
## The player's outgoing correspondence (Build 029, from the Build 026 laboratory),
## held in ProgressState and saved with it. Plain data plus the rules of one record;
## GameSession decides when replies arrive and what opening them does.
##
## Each authored request goes through one record:
##   drafted   - chosen and under review; nothing has been sent (can be put aside)
##   sent      - dispatched on `sent_day`; the reply is due on the morning of `due_day`
##   delivered - the reply's package is in the drop box, sealed
##   opened    - the player opened it; its effects were applied, once
## A request is sent at most once and its reply comes at most once, whatever the input
## or reloads. Time is never read from a clock: the session's days are the mornings.

const VERSION := 1
const DRAFTED := &"drafted"
const SENT := &"sent"
const DELIVERED := &"delivered"
const OPENED := &"opened"
const STATUSES: Array[StringName] = [DRAFTED, SENT, DELIVERED, OPENED]


class Record:
	extends RefCounted
	var status: StringName = DRAFTED
	var order := 0
	var sent_day := 0
	var due_day := 0
	var delivered_day := 0


## Request ID -> Record.
var records: Dictionary[StringName, Record] = {}
var _order := 0


func status(request_id: StringName) -> StringName:
	return records[request_id].status if records.has(request_id) else &""


func record(request_id: StringName) -> Record:
	return records.get(request_id)


func draft(request_id: StringName) -> bool:
	if records.has(request_id):
		return records[request_id].status == DRAFTED
	_order += 1
	var r := Record.new()
	r.order = _order
	records[request_id] = r
	return true


func discard_draft(request_id: StringName) -> bool:
	if status(request_id) != DRAFTED:
		return false
	records.erase(request_id)
	return true


func send(request_id: StringName, day: int, after_mornings: int) -> bool:
	if status(request_id) != DRAFTED:
		return false
	var r: Record = records[request_id]
	r.status = SENT
	r.sent_day = day
	r.due_day = day + maxi(after_mornings, 1)
	return true


## Requests sent whose reply is due by `day`, in the order they were written.
func due(day: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for request_id in ids_in_order():
		var r: Record = records[request_id]
		if r.status == SENT and day >= r.due_day:
			out.append(request_id)
	return out


func ids_in_order() -> Array[StringName]:
	var ids: Array[StringName] = records.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return records[a].order < records[b].order)
	return ids


func to_dict() -> Dictionary:
	var out := {}
	for request_id in records:
		var r: Record = records[request_id]
		out[String(request_id)] = {
			"status": String(r.status), "order": r.order, "sent_day": r.sent_day,
			"due_day": r.due_day, "delivered_day": r.delivered_day,
		}
	return {"version": VERSION, "order": _order, "records": out}


## Restores saved state against the authored book; refuses (returns null, after
## reporting) anything that does not fit: an unknown request, a bad status, a reply
## due before it was sent, or a day after `day`.
static func from_dict(data: Variant, book: CorrespondenceBook, day: int, errors: PackedStringArray) -> CorrespondenceState:
	var state := CorrespondenceState.new()
	if data == null:
		return state
	if not (data is Dictionary and ContentChecks.is_integer(data.get("version")) and int(data["version"]) == VERSION):
		errors.append("correspondence must be a version %d record." % VERSION)
		return null
	var raw: Variant = data.get("records", {})
	if not raw is Dictionary:
		errors.append("correspondence.records must be an object.")
		return null
	var count := errors.size()
	for key: Variant in raw:
		var request_id := StringName(str(key))
		var item: Variant = raw[key]
		if book == null or book.request(request_id) == null:
			errors.append("correspondence names %s, which is not an authored request." % request_id)
			continue
		if not (item is Dictionary and STATUSES.has(StringName(str(item.get("status", ""))))):
			errors.append("correspondence.%s has no valid status." % request_id)
			continue
		var r := Record.new()
		r.status = StringName(item["status"])
		r.order = int(item.get("order", 0)) if ContentChecks.is_integer(item.get("order", 0)) else 0
		for field in ["sent_day", "due_day", "delivered_day"]:
			var value: Variant = item.get(field, 0)
			r.set(field, int(value) if ContentChecks.is_integer(value) else -1)
		if r.status != DRAFTED and (r.sent_day < 1 or r.sent_day > day or r.due_day <= r.sent_day):
			errors.append("correspondence.%s was sent on an impossible day." % request_id)
			continue
		if (r.status == DELIVERED or r.status == OPENED) and (r.delivered_day < r.due_day or r.delivered_day > day):
			errors.append("correspondence.%s was delivered on an impossible day." % request_id)
			continue
		state.records[request_id] = r
		state._order = maxi(state._order, r.order)
	if ContentChecks.is_integer(data.get("order", 0)):
		state._order = maxi(state._order, int(data.get("order", 0)))
	return state if errors.size() == count else null
