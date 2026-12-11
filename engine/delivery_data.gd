class_name DeliveryData
extends RefCounted
## One package that an event brings to the office by post (Build 014, docs/schema.md
## §8): a letter or a parcel, left in the drop box by the door. Read-only after loading.
##
## A delivery is presentation of an event's own effects, not a second way to unlock
## anything: its `contents` are some of the event's `unlock_items`. When the event is
## applied, those resources become available as before, but lie in the drop box (inside
## this package) instead of in their homes, until the player takes them out. A letter is
## its own content (one correspondence item, seen as an envelope); a parcel holds one or
## more books, letters or artifacts, seen only once it has been opened.

const KIND_LETTER := &"letter"
const KIND_PARCEL := &"parcel"
const KINDS: Array[StringName] = [KIND_LETTER, KIND_PARCEL]
const KEYS: PackedStringArray = ["id", "kind", "label", "contents"]

var id: StringName
var kind: StringName
## How the package looks in the drop box ("A small parcel in brown paper"). It never
## says what is inside or why it matters.
var label: String
var contents: Array[StringName] = []
## The event that brings it (for an event's package; &"" otherwise).
var event_id: StringName
## Build 029: what brings it. An event's package arrives when the event is applied; a
## reply's when the reply is due (CorrespondenceState); a story letter's when its
## occurrence is presented. Every arrival is recorded in ProgressState.
## delivered_packages, in order, so the drop box has one lifecycle for all of them.
const SOURCE_EVENT := &"event"
const SOURCE_REPLY := &"reply"
const SOURCE_OCCURRENCE := &"occurrence"
var source_kind: StringName = SOURCE_EVENT
var source_id: StringName


func is_parcel() -> bool:
	return kind == KIND_PARCEL


## Parses `deliveries` (an optional array) of an event. Contents must be among the
## event's unlock_items; LibraryLoader checks what they are.
## With `effects` null (a reply's or a story letter's package) the contents are not
## tied to unlock_items: arriving is what makes them available.
static func parse_list(raw: Variant, effects: Effects, errors: PackedStringArray, prefix := "deliveries") -> Array[DeliveryData]:
	var list: Array[DeliveryData] = []
	if raw == null:
		return list
	if not raw is Array:
		errors.append("deliveries must be an array of packages.")
		return list
	var ids: Dictionary[StringName, bool] = {}
	var packed: Dictionary[StringName, bool] = {}
	for i in (raw as Array).size():
		var item: Variant = raw[i]
		var label := "%s[%d]" % [prefix, i] if prefix == "deliveries" else prefix
		if not item is Dictionary:
			errors.append("%s must be an object (id, kind, label, contents)." % label)
			continue
		var data: Dictionary = item
		ContentChecks.check_known_keys(data, KEYS, label + ".", errors)
		var delivery := DeliveryData.new()
		if ContentChecks.check_id(data.get("id"), "delivery", label + ".id", errors):
			delivery.id = StringName(data["id"])
			if ids.has(delivery.id):
				errors.append("%s.id \"%s\" is used twice." % [label, delivery.id])
			ids[delivery.id] = true
		var kind: Variant = data.get("kind")
		if not (kind is String and KINDS.has(StringName(kind))):
			errors.append("%s.kind must be \"letter\" or \"parcel\" (found %s)." % [label, ContentChecks.describe(kind)])
		else:
			delivery.kind = StringName(kind)
		var text: Variant = data.get("label")
		if not (text is String and not (text as String).strip_edges().is_empty()):
			errors.append("%s.label must be a non-empty string." % label)
		else:
			delivery.label = (text as String).strip_edges()
		var contents: Variant = data.get("contents")
		if not (contents is Array and not (contents as Array).is_empty()):
			errors.append("%s.contents must be a non-empty array of resource IDs." % label)
		else:
			for content: Variant in contents:
				if not ContentChecks.is_stable_id_of(content, ["book", "artifact"]):
					errors.append("%s.contents entry %s must be a book_ or artifact_ ID." % [label, ContentChecks.describe(content)])
				elif effects != null and not effects.unlock_items.has(StringName(content)):
					errors.append("%s.contents: \"%s\" is not one of this event's unlock_items." % [label, content])
				elif packed.has(StringName(content)):
					errors.append("%s.contents: \"%s\" is already in another package." % [label, content])
				else:
					packed[StringName(content)] = true
					delivery.contents.append(StringName(content))
		if delivery.kind == KIND_LETTER and delivery.contents.size() != 1:
			errors.append("%s: a letter holds exactly one item (the letter itself)." % label)
		list.append(delivery)
	return list
