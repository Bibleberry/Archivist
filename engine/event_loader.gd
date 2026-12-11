class_name EventLoader
extends RefCounted
## Parses and validates one-shot event JSON (docs/schema.md §8, schema_version 1).
##
## An event is a predicate plus effects, nothing else. There is exactly one
## scheduling mechanism in this build: the predicate is checked at deterministic
## progression checkpoints (see GameSession). The predicate's optional `phase`
## ("day" or "night", Build 013) restricts it to one phase of the day. Any other
## field, such as a delay, repeat, clock time, random chance or delivery channel, is reported as
## unsupported rather than silently ignored. The predicate is required, because an
## event has no other route to happening. References to other content are checked
## by LibraryLoader. `deliveries` (Build 014) only says how what the event unlocks
## arrives (packages in the drop box); it schedules nothing.

const TOP_LEVEL_KEYS: PackedStringArray = [
	"schema_version", "id", "availability", "effects", "arrival_notice", "deliveries", "provenance", "tags",
]


class Result:
	extends RefCounted
	var event: EventData
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return event != null and errors.is_empty()


static func load_file(path: String) -> Result:
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(path, errors, "Event")
	if data == null:
		var failed := Result.new()
		failed.errors = errors
		return failed
	return parse_dictionary(data, path)


static func parse_dictionary(data: Dictionary, source: String) -> Result:
	var errors: PackedStringArray = []
	var event := EventData.new()
	event.source_path = source
	ContentChecks.check_schema_version(data, errors)
	ContentChecks.check_known_keys(data, TOP_LEVEL_KEYS, "", errors)
	if ContentChecks.check_id(data.get("id"), "event", "id", errors):
		event.id = StringName(data["id"])
	ContentChecks.check_optional(data, "provenance", TYPE_DICTIONARY, errors)
	ContentChecks.check_string_array(data.get("tags"), "tags", errors)
	ContentChecks.check_optional(data, "arrival_notice", TYPE_STRING, errors)
	if data.get("arrival_notice") is String:
		event.arrival_notice = (data["arrival_notice"] as String).strip_edges()

	if not data.has("availability"):
		errors.append("availability is required: it is the only way an event can happen in this build.")
	else:
		event.availability = Availability.parse(data["availability"], "availability", errors)

	var raw_effects: Variant = data.get("effects")
	if not raw_effects is Dictionary:
		errors.append("effects must be an object (unlock_items, unlock_cases, set_flags).")
	else:
		ContentChecks.check_known_keys(raw_effects, Effects.KEYS, "effects.", errors)
		event.effects = Effects.parse(raw_effects, "effects", errors)
		if event.effects.is_empty():
			errors.append("effects is empty: an event must unlock something or set a flag.")
	event.deliveries = DeliveryData.parse_list(data.get("deliveries"), event.effects, errors)
	for delivery in event.deliveries:
		delivery.event_id = event.id
		delivery.source_id = event.id

	var result := Result.new()
	if errors.is_empty():
		result.event = event
	else:
		result.errors = ContentChecks.prefixed(source, errors)
	return result
