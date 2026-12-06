class_name CharacterLoader
extends RefCounted
## Parses and validates character JSON (docs/schema.md §6, schema_version 1): a
## `char_` ID, a non-empty name, optional role and bio strings, optional
## portraits, each null (placeholder) or an imported Texture2D under res://assets/,
## and an optional `contact`: {via, number, instructions}, where `via` and
## `instructions` are required non-empty strings and `number` an optional string.

const CONTACT_KEYS: PackedStringArray = ["via", "number", "instructions"]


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
	var contact: Variant = data.get("contact")
	if contact != null:
		character.contact = _parse_contact(contact, errors)

	if not errors.is_empty():
		return _failure(ContentChecks.prefixed(source, errors))
	var result := Result.new()
	result.character = character
	return result


static func _parse_contact(raw: Variant, errors: PackedStringArray) -> CharacterData.Contact:
	if not raw is Dictionary:
		errors.append("contact must be an object with via, instructions and an optional number.")
		return null
	var data: Dictionary = raw
	var count := errors.size()
	ContentChecks.check_known_keys(data, CONTACT_KEYS, "contact.", errors)
	var contact := CharacterData.Contact.new()
	for key: String in ["via", "instructions"]:
		if ContentChecks.is_non_empty_string(data.get(key)):
			contact.set(key, (data[key] as String).strip_edges())
		else:
			errors.append("contact.%s must be a non-empty string." % key)
	if data.get("number") != null:
		if data["number"] is String:
			contact.number = (data["number"] as String).strip_edges()
		else:
			errors.append("contact.number must be a string.")
	return contact if errors.size() == count else null


static func _failure(messages: PackedStringArray) -> Result:
	var result := Result.new()
	result.errors = messages
	return result
