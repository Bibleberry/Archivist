class_name MapLoader
extends RefCounted
## Parses and validates map JSON (docs/schema.md §5, schema_version 1).
##
## Checks stable IDs (`map_…`, pins `loc_…` unique within the map), a non-empty title,
## artwork that is null (placeholder) or an imported Texture2D under res://assets/,
## and pins with a label and normalized coordinates inside 0..1. Every problem found
## is reported, not just the first.


class Result:
	extends RefCounted
	var map: MapData
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return map != null and errors.is_empty()


static func load_file(path: String) -> Result:
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(path, errors, "Map")
	return _failure(errors) if data == null else parse_dictionary(data, path)


static func parse_text(text: String, source: String) -> Result:
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.parse_json_object(text, source, errors)
	return _failure(errors) if data == null else parse_dictionary(data, source)


static func parse_dictionary(data: Dictionary, source: String) -> Result:
	var errors: PackedStringArray = []
	var map := MapData.new()
	map.source_path = source

	ContentChecks.check_schema_version(data, errors)
	var map_id: Variant = data.get("id")
	if ContentChecks.check_id(map_id, "map", "id", errors):
		map.id = StringName(map_id)

	var title: Variant = data.get("title")
	if ContentChecks.is_non_empty_string(title):
		map.title = title
	else:
		errors.append("title must be a non-empty string.")

	if ContentChecks.check_asset(data.get("artwork"), "artwork", errors, "Texture2D"):
		map.artwork = data["artwork"]
	ContentChecks.check_optional(data, "unlocked_by_default", TYPE_BOOL, errors)
	map.unlocked_by_default = data.get("unlocked_by_default") == true
	ContentChecks.check_optional(data, "provenance", TYPE_DICTIONARY, errors)
	var provenance: Variant = data.get("provenance")
	if provenance is Dictionary:
		var status: Variant = (provenance as Dictionary).get("editorial_status")
		if status != null and not status is String:
			errors.append("provenance.editorial_status must be a string.")
		elif status is String:
			map.editorial_status = status
	ContentChecks.check_string_array(data.get("tags"), "tags", errors)

	var pins: Variant = data.get("pins")
	if not (pins is Array and not pins.is_empty()):
		errors.append("pins must be a non-empty array.")
	else:
		_parse_pins(pins, map, errors)

	if not errors.is_empty():
		return _failure(ContentChecks.prefixed(source, errors))
	var result := Result.new()
	result.map = map
	return result


static func _parse_pins(pins: Array, map: MapData, errors: PackedStringArray) -> void:
	var seen: Dictionary[StringName, bool] = {}
	for i in pins.size():
		var where := "pins[%d]" % i
		var raw: Variant = pins[i]
		if not raw is Dictionary:
			errors.append("%s must be an object." % where)
			continue
		var entry: Dictionary = raw
		var pin := MapPin.new()
		var valid := true

		var pin_id: Variant = entry.get("id")
		if not ContentChecks.check_id(pin_id, "loc", where + ".id", errors):
			valid = false
		elif seen.has(StringName(pin_id)):
			errors.append("%s.id \"%s\" is duplicated within this map." % [where, pin_id])
			valid = false
		else:
			pin.id = StringName(pin_id)
			seen[pin.id] = true
			where = "pin \"%s\"" % pin_id

		var label: Variant = entry.get("label")
		if ContentChecks.is_non_empty_string(label):
			pin.label = label
		else:
			errors.append("%s: label must be a non-empty string." % where)
			valid = false
		for key: String in ["region", "details"]:
			var value: Variant = entry.get(key)
			if value != null and not value is String:
				errors.append("%s: %s must be a string." % [where, key])
				valid = false
			elif value is String:
				pin.set(key, value)

		var coordinates: Variant = entry.get("coordinates")
		if not coordinates is Dictionary:
			errors.append("%s: coordinates must be an object with x and y." % where)
			valid = false
		else:
			for axis: String in ["x", "y"]:
				var value: Variant = (coordinates as Dictionary).get(axis)
				if not (ContentChecks.is_number(value) and value >= 0.0 and value <= 1.0):
					errors.append("%s: coordinates.%s must be a number from 0 to 1 (found %s)." % [
						where, axis, ContentChecks.describe(value)])
					valid = false
			if valid:
				pin.coordinates = Vector2(coordinates["x"], coordinates["y"])

		if valid:
			map.pins.append(pin)


static func _failure(messages: PackedStringArray) -> Result:
	var result := Result.new()
	result.errors = messages
	return result
