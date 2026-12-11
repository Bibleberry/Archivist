extends RefCounted
## The authored correspondence: who can be written to, what can be asked, and what
## comes back. Loaded from one JSON file and validated as a whole; every problem is
## reported, none is silently repaired. Pure data: no state, no nodes.

const MEDIA := ["letter", "telegram"]
const REPLY_KINDS := ["document", "information", "acknowledgement"]
const MAX_CHECKPOINTS := 30

var recipients: Array[Dictionary] = []
var requests: Array[Dictionary] = []
var errors: PackedStringArray = []

var _recipient_by_id := {}
var _request_by_id := {}


static func load_file(path: String):
	var book = load("res://lab/correspondence_book.gd").new()
	if not FileAccess.file_exists(path):
		book.errors.append("%s: file not found" % path)
		return book
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		book.errors.append("%s: not a JSON object" % path)
		return book
	book.parse(parsed)
	return book


func is_valid() -> bool:
	return errors.is_empty()


func recipient(id: String) -> Dictionary:
	return _recipient_by_id.get(id, {})


func request(id: String) -> Dictionary:
	return _request_by_id.get(id, {})


func requests_for(recipient_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in requests:
		if r.recipient == recipient_id:
			out.append(r)
	return out


## Whether a condition `{"all_flags": [...]}` holds for the host's flags.
static func condition_holds(condition: Dictionary, flags: Dictionary) -> bool:
	for f in condition.get("all_flags", []):
		if not flags.get(f, false):
			return false
	return true


func parse(data: Dictionary) -> void:
	if data.get("schema_version") != 1.0 and data.get("schema_version") != 1:
		errors.append("schema_version must be 1")
	var raw_recipients = data.get("recipients")
	if not raw_recipients is Array:
		errors.append("recipients must be a list")
		raw_recipients = []
	for i in raw_recipients.size():
		_parse_recipient(raw_recipients[i], "recipients[%d]" % i)
	var raw_requests = data.get("requests")
	if not raw_requests is Array:
		errors.append("requests must be a list")
		raw_requests = []
	var documents := {}
	for i in raw_requests.size():
		_parse_request(raw_requests[i], "requests[%d]" % i, documents)


static func _valid_id(value, prefix: String) -> bool:
	if not value is String or not value.begins_with(prefix):
		return false
	var rx := RegEx.create_from_string("^[a-z][a-z0-9_]*$")
	return rx.search(value) != null


func _check_condition(value, where: String) -> bool:
	if not value is Dictionary:
		errors.append("%s must be an object like {\"all_flags\": []}" % where)
		return false
	var flags = value.get("all_flags", [])
	if not flags is Array:
		errors.append("%s.all_flags must be a list" % where)
		return false
	for f in flags:
		if not f is String or f.is_empty():
			errors.append("%s.all_flags holds a value that is not a flag name" % where)
			return false
	return true


func _text(d: Dictionary, key: String, where: String) -> bool:
	var v = d.get(key)
	if not v is String or v.strip_edges().is_empty():
		errors.append("%s.%s must be non-empty text" % [where, key])
		return false
	return true


func _parse_recipient(raw, where: String) -> void:
	if not raw is Dictionary:
		errors.append("%s is not an object" % where)
		return
	var ok := true
	if not _valid_id(raw.get("id"), "rcp_"):
		errors.append("%s.id must be a lower-case id starting rcp_" % where)
		ok = false
	elif _recipient_by_id.has(raw.id):
		errors.append("%s.id %s is a duplicate" % [where, raw.id])
		ok = false
	ok = _text(raw, "name", where) and ok
	ok = _text(raw, "address", where) and ok
	var media = raw.get("media")
	if not media is Array or media.is_empty():
		errors.append("%s.media must list letter and/or telegram" % where)
		ok = false
	else:
		for m in media:
			if not m in MEDIA:
				errors.append("%s.media has unknown medium %s" % [where, str(m)])
				ok = false
	ok = _check_condition(raw.get("known_when"), where + ".known_when") and ok
	if ok:
		var r: Dictionary = raw.duplicate(true)
		recipients.append(r)
		_recipient_by_id[r.id] = r


func _parse_request(raw, where: String, documents: Dictionary) -> void:
	if not raw is Dictionary:
		errors.append("%s is not an object" % where)
		return
	var ok := true
	if not _valid_id(raw.get("id"), "req_"):
		errors.append("%s.id must be a lower-case id starting req_" % where)
		ok = false
	elif _request_by_id.has(raw.id):
		errors.append("%s.id %s is a duplicate" % [where, raw.id])
		ok = false
	var rcp := recipient(str(raw.get("recipient", "")))
	if rcp.is_empty():
		errors.append("%s.recipient %s is not a known recipient" % [where, str(raw.get("recipient"))])
		ok = false
	var medium = raw.get("medium")
	if not medium in MEDIA:
		errors.append("%s.medium must be letter or telegram" % where)
		ok = false
	elif not rcp.is_empty() and not medium in rcp.media:
		errors.append("%s: %s cannot be reached by %s" % [where, rcp.id, medium])
		ok = false
	ok = _text(raw, "intention", where) and ok
	ok = _text(raw, "summary", where) and ok
	ok = _check_condition(raw.get("eligible_when"), where + ".eligible_when") and ok
	var reply = raw.get("reply")
	if not reply is Dictionary:
		errors.append("%s.reply must be an object" % where)
		ok = false
	else:
		ok = _check_reply(reply, where + ".reply", documents) and ok
	if ok:
		var r: Dictionary = raw.duplicate(true)
		r.reply.after_checkpoints = int(r.reply.after_checkpoints)
		requests.append(r)
		_request_by_id[r.id] = r


func _check_reply(reply: Dictionary, where: String, documents: Dictionary) -> bool:
	var ok := true
	var after = reply.get("after_checkpoints")
	if not (after is float or after is int) or int(after) != after or after < 1 or after > MAX_CHECKPOINTS:
		errors.append("%s.after_checkpoints must be a whole number from 1 to %d (a reply never comes at once)" % [where, MAX_CHECKPOINTS])
		ok = false
	ok = _text(reply, "sender", where) and ok
	if not reply.get("kind") in REPLY_KINDS:
		errors.append("%s.kind must be one of %s" % [where, ", ".join(REPLY_KINDS)])
		ok = false
	var doc = reply.get("document")
	if not doc is Dictionary:
		errors.append("%s.document must be an object" % where)
		ok = false
	else:
		if not _valid_id(doc.get("id"), "book_"):
			errors.append("%s.document.id must be a letter resource id starting book_" % where)
			ok = false
		elif documents.has(doc.id):
			errors.append("%s.document.id %s is used by another reply" % [where, doc.id])
			ok = false
		else:
			documents[doc.id] = true
		ok = _text(doc, "title", where + ".document") and ok
		ok = _text(doc, "body", where + ".document") and ok
	var on_open = reply.get("on_open", {"set_flags": []})
	if not on_open is Dictionary or not on_open.get("set_flags", []) is Array:
		errors.append("%s.on_open.set_flags must be a list" % where)
		ok = false
	var ack = reply.get("host_acknowledgement", "")
	if not ack is String or (not ack.is_empty() and not _valid_id(ack, "ack_")):
		errors.append("%s.host_acknowledgement must be empty or an id starting ack_" % where)
		ok = false
	return ok
