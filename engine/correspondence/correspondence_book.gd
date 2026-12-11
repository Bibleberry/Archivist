class_name CorrespondenceBook
extends RefCounted
## The authored outgoing correspondence (Build 029, from the Build 026 laboratory):
## who can be written to, what can be asked, and what comes back. Loaded from one
## JSON file named by the library manifest (`correspondence`) and validated as a
## whole; every problem is reported, none is silently repaired. Pure data.
##
## A recipient is listed only once its `known_when` predicate holds, and a request only
## once its `eligible_when` holds (the shared availability predicate, schema §8), so
## nobody is reachable before the player has legitimately heard of them.
##
## A reply comes `after_mornings` mornings after the letter or telegram was sent (1 =
## the next morning; never at once). It arrives in the drop box as a real package of
## library resources (`delivery`, schema §8 deliveries), sealed until the player opens
## it; its `effects` apply once, when it is first opened.
##
## The laboratory's own format (`after_checkpoints`, an inline `document`, `on_open.
## set_flags` as a list, `{"all_flags": []}` conditions) is still read: `after_
## checkpoints` counts mornings, `all_flags` become required true flags, and an inline
## document is refused with an explanation (a reply's letter must be a library book).

const KEYS: PackedStringArray = ["schema_version", "id", "recipients", "requests", "provenance", "notes"]
const RECIPIENT_KEYS: PackedStringArray = ["id", "name", "address", "media", "known_when"]
const REQUEST_KEYS: PackedStringArray = ["id", "recipient", "medium", "intention", "summary", "eligible_when", "reply"]
const REPLY_KEYS: PackedStringArray = [
	"after_mornings", "after_checkpoints", "sender", "kind", "delivery", "effects", "on_open",
	"host_acknowledgement", "document",
]
const MEDIA: PackedStringArray = ["letter", "telegram"]
const REPLY_KINDS: PackedStringArray = ["document", "information", "acknowledgement"]
const MAX_MORNINGS := 60


class Recipient:
	extends RefCounted
	var id: StringName
	var name: String
	var address: String
	var media: PackedStringArray = []
	## null = always known.
	var known_when: Availability


class Reply:
	extends RefCounted
	var after_mornings := 1
	var sender: String
	var kind: StringName = &"document"
	var delivery: DeliveryData
	## Applied once, when the reply is first opened.
	var effects := Effects.new()


class Request:
	extends RefCounted
	var id: StringName
	var recipient: StringName
	var medium: String
	var intention: String
	var summary: String
	## null = eligible as soon as the recipient is known.
	var eligible_when: Availability
	var reply: Reply


var id: StringName
var source_path: String
var recipients: Array[Recipient] = []
var requests: Array[Request] = []
var errors: PackedStringArray = []


func is_ok() -> bool:
	return errors.is_empty()


func recipient(recipient_id: StringName) -> Recipient:
	for candidate in recipients:
		if candidate.id == recipient_id:
			return candidate
	return null


func request(request_id: StringName) -> Request:
	for candidate in requests:
		if candidate.id == request_id:
			return candidate
	return null


func requests_for(recipient_id: StringName) -> Array[Request]:
	var out: Array[Request] = []
	for candidate in requests:
		if candidate.recipient == recipient_id:
			out.append(candidate)
	return out


## The request whose reply is this package, or null.
func request_of_delivery(delivery_id: StringName) -> Request:
	for candidate in requests:
		if candidate.reply.delivery != null and candidate.reply.delivery.id == delivery_id:
			return candidate
	return null


func deliveries() -> Array[DeliveryData]:
	var out: Array[DeliveryData] = []
	for candidate in requests:
		if candidate.reply.delivery != null:
			out.append(candidate.reply.delivery)
	return out


static func load_file(path: String) -> CorrespondenceBook:
	var book := CorrespondenceBook.new()
	book.source_path = path
	var data: Variant = ContentChecks.load_json_object(path, book.errors, "Correspondence")
	if data != null:
		book.parse(data)
	book.errors = ContentChecks.prefixed(path, book.errors) if data != null else book.errors
	return book


func parse(data: Dictionary) -> void:
	ContentChecks.check_schema_version(data, errors)
	ContentChecks.check_known_keys(data, KEYS, "", errors)
	if data.has("id") and ContentChecks.check_id(data["id"], "corr", "id", errors):
		id = StringName(data["id"])
	var raw_recipients: Variant = data.get("recipients")
	if not raw_recipients is Array:
		errors.append("recipients must be an array.")
		raw_recipients = []
	for i in (raw_recipients as Array).size():
		_parse_recipient(raw_recipients[i], "recipients[%d]" % i)
	var raw_requests: Variant = data.get("requests")
	if not raw_requests is Array:
		errors.append("requests must be an array.")
		raw_requests = []
	var packed: Dictionary[StringName, StringName] = {}
	for i in (raw_requests as Array).size():
		_parse_request(raw_requests[i], "requests[%d]" % i, packed)


## Reads a predicate: the shared availability form, or the laboratory's
## `{"all_flags": [...]}` (each flag required true). Absent or empty = null (always).
func _condition(raw: Variant, label: String) -> Availability:
	if raw == null:
		return null
	if raw is Dictionary and (raw as Dictionary).has("all_flags"):
		var flags: Variant = raw["all_flags"]
		if not (flags is Array and (raw as Dictionary).size() == 1):
			errors.append("%s.all_flags must be an array of flag names, alone in the object." % label)
			return null
		var required := {}
		for flag: Variant in flags:
			if not ContentChecks.is_snake_case(flag):
				errors.append("%s.all_flags holds %s, which is not a flag name." % [label, ContentChecks.describe(flag)])
				return null
			required[flag] = true
		raw = {"required_flags": required} if not required.is_empty() else {}
	if raw is Dictionary and (raw as Dictionary).is_empty():
		return null
	return Availability.parse(raw, label, errors)


func _text(data: Dictionary, key: String, label: String) -> String:
	var value: Variant = data.get(key)
	if not ContentChecks.is_non_empty_string(value):
		errors.append("%s.%s must be non-empty text." % [label, key])
		return ""
	return (value as String).strip_edges()


func _parse_recipient(raw: Variant, label: String) -> void:
	if not raw is Dictionary:
		errors.append("%s must be an object." % label)
		return
	var data: Dictionary = raw
	var count := errors.size()
	ContentChecks.check_known_keys(data, RECIPIENT_KEYS, label + ".", errors)
	var r := Recipient.new()
	if ContentChecks.check_id(data.get("id"), "rcp", label + ".id", errors):
		r.id = StringName(data["id"])
		if recipient(r.id) != null:
			errors.append("%s.id %s is used twice." % [label, r.id])
	r.name = _text(data, "name", label)
	r.address = _text(data, "address", label)
	var media: Variant = data.get("media")
	if not (media is Array and not (media as Array).is_empty()):
		errors.append("%s.media must list letter and/or telegram." % label)
	else:
		for medium: Variant in media:
			if not MEDIA.has(str(medium)):
				errors.append("%s.media has unknown medium %s." % [label, ContentChecks.describe(medium)])
			elif not r.media.has(str(medium)):
				r.media.append(str(medium))
	r.known_when = _condition(data.get("known_when"), label + ".known_when")
	if errors.size() == count:
		recipients.append(r)


func _parse_request(raw: Variant, label: String, packed: Dictionary[StringName, StringName]) -> void:
	if not raw is Dictionary:
		errors.append("%s must be an object." % label)
		return
	var data: Dictionary = raw
	var count := errors.size()
	ContentChecks.check_known_keys(data, REQUEST_KEYS, label + ".", errors)
	var r := Request.new()
	if ContentChecks.check_id(data.get("id"), "req", label + ".id", errors):
		r.id = StringName(data["id"])
		if request(r.id) != null:
			errors.append("%s.id %s is used twice." % [label, r.id])
	var to := recipient(StringName(str(data.get("recipient", ""))))
	if to == null:
		errors.append("%s.recipient %s is not a listed recipient." % [label, ContentChecks.describe(data.get("recipient"))])
	else:
		r.recipient = to.id
	r.medium = str(data.get("medium", ""))
	if not MEDIA.has(r.medium):
		errors.append("%s.medium must be letter or telegram." % label)
	elif to != null and not to.media.has(r.medium):
		errors.append("%s: %s cannot be reached by %s." % [label, to.id, r.medium])
	r.intention = _text(data, "intention", label)
	r.summary = _text(data, "summary", label)
	r.eligible_when = _condition(data.get("eligible_when"), label + ".eligible_when")
	var reply: Variant = data.get("reply")
	if not reply is Dictionary:
		errors.append("%s.reply must be an object." % label)
	else:
		r.reply = _parse_reply(reply, label + ".reply", r.id, packed)
	if errors.size() == count:
		requests.append(r)


func _parse_reply(data: Dictionary, label: String, request_id: StringName,
		packed: Dictionary[StringName, StringName]) -> Reply:
	ContentChecks.check_known_keys(data, REPLY_KEYS, label + ".", errors)
	var reply := Reply.new()
	var key := "after_mornings" if data.has("after_mornings") or not data.has("after_checkpoints") else "after_checkpoints"
	var after: Variant = data.get(key)
	if not (ContentChecks.is_integer(after) and int(after) >= 1 and int(after) <= MAX_MORNINGS):
		errors.append("%s.%s must be a whole number of mornings from 1 to %d (a reply never comes at once)." % [label, key, MAX_MORNINGS])
	else:
		reply.after_mornings = int(after)
	reply.sender = _text(data, "sender", label)
	var kind: Variant = data.get("kind", "document")
	if not REPLY_KINDS.has(str(kind)):
		errors.append("%s.kind must be one of %s." % [label, ", ".join(REPLY_KINDS)])
	else:
		reply.kind = StringName(kind)
	if data.has("document"):
		errors.append("%s.document: a reply's letter is a library book now; name it in delivery.contents (see docs/schema.md §8)." % label)
	var delivery: Variant = data.get("delivery")
	if delivery == null:
		errors.append("%s.delivery is required: the package the reply arrives in." % label)
	else:
		var before := errors.size()
		var list := DeliveryData.parse_list([delivery], null, errors, label + ".delivery")
		if list.size() == 1 and errors.size() == before:
			reply.delivery = list[0]
			reply.delivery.source_kind = DeliveryData.SOURCE_REPLY
			reply.delivery.source_id = request_id
			for item in reply.delivery.contents:
				if packed.has(item):
					errors.append("%s.delivery: %s already comes with the reply to %s." % [label, item, packed[item]])
				packed[item] = request_id
	if data.has("effects"):
		if data["effects"] is Dictionary:
			ContentChecks.check_known_keys(data["effects"], Effects.KEYS, label + ".effects.", errors)
			reply.effects = Effects.parse(data["effects"], label + ".effects", errors)
		else:
			errors.append("%s.effects must be an object." % label)
	elif data.has("on_open"):
		var flags: Variant = (data["on_open"] as Dictionary).get("set_flags", []) if data["on_open"] is Dictionary else null
		if not flags is Array:
			errors.append("%s.on_open.set_flags must be an array of flag names." % label)
		else:
			var set_flags := {}
			for flag: Variant in flags:
				set_flags[str(flag)] = true
			reply.effects = Effects.parse({"set_flags": set_flags}, label + ".on_open", errors)
	var ack: Variant = data.get("host_acknowledgement", "")
	if not (ack is String and ((ack as String).is_empty() or ContentChecks.is_stable_id(ack, "ack"))):
		errors.append("%s.host_acknowledgement must be empty or an ack_ ID." % label)
	return reply
