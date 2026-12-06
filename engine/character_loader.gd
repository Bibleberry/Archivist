class_name CharacterLoader
extends RefCounted
## Parses and validates character JSON (docs/schema.md §6, schema_version 1): a
## `char_` ID, a non-empty name, optional role and bio strings, and optional
## portraits, each null (placeholder) or an imported Texture2D under res://assets/.


class Result:
	extends RefCounted
	var character: CharacterData
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return character != null and errors.is_empty()


static func load_file(path: String) -> Result:
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(path, errors, "Character")
	return _failure(errors) if data == null else parse_dictionary(data, path)


static func parse_dictionary(data: Dictionary, source: String) -> Result:
	var errors: PackedStringArray = []
	var character := CharacterData.new()
	character.source_path = source
	ContentChecks.check_schema_version(data, errors)
	if ContentChecks.check_id(data.get("id"), "char", "id", errors):
		character.id = StringName(data["id"])
	if ContentChecks.is_non_empty_string(data.get("name")):
		character.name = data["name"]
	else:
		errors.append("name must be a non-empty string.")
	for key: String in ["role", "bio"]:
		ContentChecks.check_optional(data, key, TYPE_STRING, errors)
		if data.get(key) is String:
			character.set(key, data[key])
	ContentChecks.check_optional(data, "provenance", TYPE_DICTIONARY, errors)
	var portraits: Variant = data.get("portraits")
	if portraits != null and not portraits is Dictionary:
		errors.append("portraits must be an object mapping a mood to null or an asset path.")
	elif portraits is Dictionary:
		for mood: Variant in portraits:
			var label := "portraits.%s" % mood
			if ContentChecks.check_asset(portraits[mood], label, errors, "Texture2D"):
				character.portraits[str(mood)] = portraits[mood]

	if not errors.is_empty():
		return _failure(ContentChecks.prefixed(source, errors))
	var result := Result.new()
	result.character = character
	return result


static func _failure(messages: PackedStringArray) -> Result:
	var result := Result.new()
	result.errors = messages
	return result
