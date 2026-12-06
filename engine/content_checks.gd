class_name ContentChecks
extends RefCounted
## Shared helpers for the content loaders (books, maps, library manifest).
##
## Each check appends a human-readable message to `errors` instead of stopping, so a
## loader can report every problem in a file at once. Loaders prefix messages with
## their source path via `prefixed()`.

const SUPPORTED_SCHEMA_VERSION := 1
const ASSET_PREFIX := "res://assets/"
const SNAKE_KEY := "*snake_case*"

static var _id_patterns: Dictionary[String, RegEx] = {}


## Reads a JSON file whose root must be an object. Returns the object, or null after
## appending a diagnostic (missing file, unreadable file, malformed JSON, wrong root).
static func load_json_object(path: String, errors: PackedStringArray, kind := "Content") -> Variant:
	if not FileAccess.file_exists(path):
		errors.append("%s file not found: %s" % [kind, path])
		return null
	var text := FileAccess.get_file_as_string(path)
	var open_error := FileAccess.get_open_error()
	if open_error != OK:
		errors.append("Could not read %s: %s" % [path, error_string(open_error)])
		return null
	return parse_json_object(text, path, errors)


static func parse_json_object(text: String, source: String, errors: PackedStringArray) -> Variant:
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("%s: malformed JSON at line %d: %s" % [
			source, json.get_error_line() + 1, json.get_error_message()])
		return null
	if not json.data is Dictionary:
		errors.append("%s: the root must be a JSON object." % source)
		return null
	return json.data


static func check_schema_version(data: Dictionary, errors: PackedStringArray) -> void:
	var version: Variant = data.get("schema_version")
	if not is_integer(version):
		errors.append("schema_version must be the integer %d." % SUPPORTED_SCHEMA_VERSION)
	elif int(version) != SUPPORTED_SCHEMA_VERSION:
		errors.append("Unsupported schema_version %d; this build reads version %d." % [
			int(version), SUPPORTED_SCHEMA_VERSION])


## True when value is a stable ID: lowercase snake_case starting with `prefix` + "_".
static func is_stable_id(value: Variant, prefix: String) -> bool:
	if not value is String:
		return false
	if not _id_patterns.has(prefix):
		_id_patterns[prefix] = RegEx.create_from_string("^%s_[a-z0-9]+(_[a-z0-9]+)*$" % prefix)
	return _id_patterns[prefix].search(value) != null


## Checks a required stable ID field. Returns true if valid.
static func check_id(value: Variant, prefix: String, label: String, errors: PackedStringArray) -> bool:
	if is_stable_id(value, prefix):
		return true
	errors.append("%s must be a lowercase snake_case string starting with \"%s_\" (found %s)." % [
		label, prefix, describe(value)])
	return false


## True for a lowercase snake_case name with no required prefix (e.g. a story flag).
static func is_snake_case(value: Variant) -> bool:
	if not value is String:
		return false
	if not _id_patterns.has(SNAKE_KEY):
		_id_patterns[SNAKE_KEY] = RegEx.create_from_string("^[a-z0-9]+(_[a-z0-9]+)*$")
	return _id_patterns[SNAKE_KEY].search(value) != null


## True when value is one of the given ID prefixes' stable IDs.
static func is_stable_id_of(value: Variant, prefixes: PackedStringArray) -> bool:
	for prefix in prefixes:
		if is_stable_id(value, prefix):
			return true
	return false


## A JSON scalar that a story flag may hold: a boolean, number or string.
static func is_flag_value(value: Variant) -> bool:
	return value is bool or value is String or is_number(value)


## Reports every key of `data` that is not in `allowed`, so an unsupported field
## is diagnosed instead of silently ignored.
static func check_known_keys(data: Dictionary, allowed: PackedStringArray, label: String, errors: PackedStringArray) -> void:
	for key: Variant in data:
		if not allowed.has(str(key)):
			errors.append("%s%s is not supported in this build." % [label, key])


static func is_non_empty_string(value: Variant) -> bool:
	return value is String and not (value as String).strip_edges().is_empty()


## JSON numbers arrive as floats; accept whole numbers only.
static func is_integer(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floorf(value))


static func is_number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value))


static func check_optional(data: Dictionary, key: String, type: Variant.Type, errors: PackedStringArray) -> void:
	if data.has(key) and data[key] != null and typeof(data[key]) != type:
		errors.append("%s has the wrong type (expected %s)." % [key, type_string(type)])


## Returns true when value is a present array of strings; absent/null is valid but returns false.
static func check_string_array(value: Variant, label: String, errors: PackedStringArray) -> bool:
	if value == null:
		return false
	if not value is Array:
		errors.append("%s must be an array of strings." % label)
		return false
	for item: Variant in value:
		if not item is String:
			errors.append("%s must contain only strings." % label)
			return false
	return true


## Null is allowed (placeholder art). Otherwise the path must be under res://assets/ and
## exist; with `resource_type`, it must also load as that resource type (e.g. Texture2D).
## Returns true when a valid, non-null asset was named.
static func check_asset(value: Variant, label: String, errors: PackedStringArray, resource_type := "") -> bool:
	if value == null:
		return false
	if not (value is String and (value as String).begins_with(ASSET_PREFIX)):
		errors.append("%s must be null or a %s path." % [label, ASSET_PREFIX])
		return false
	var path: String = value
	if not resource_type.is_empty():
		if not ResourceLoader.exists(path, resource_type):
			errors.append("%s must be an imported %s resource: %s" % [label, resource_type, path])
			return false
		return true
	if not ResourceLoader.exists(path) and not FileAccess.file_exists(path):
		errors.append("%s references a missing asset: %s" % [label, path])
		return false
	return true


static func prefixed(source: String, messages: PackedStringArray) -> PackedStringArray:
	var result: PackedStringArray = []
	for message in messages:
		result.append("%s: %s" % [source, message])
	return result


static func describe(value: Variant) -> String:
	return "nothing" if value == null else JSON.stringify(value)
