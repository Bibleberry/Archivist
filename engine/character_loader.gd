class_name CharacterLoader
extends RefCounted
## Parses and validates character JSON (docs/schema.md §6, schema_version 1): a
## `char_` ID, a non-empty name, optional role and bio strings, optional
## portraits, each null (placeholder) or an imported Texture2D under res://assets/,
## an optional `contact`: {via, number, instructions}, where `via` and
## `instructions` are required non-empty strings and `number` an optional string,
## and an optional `appearance` (see CharacterData.Appearance): `skin`, `hair` and
## `coat` are required "#rrggbb" colours; `collar` and `hat` are optional colours;
## `hair_style`, `headwear`, `facial_hair` and `build` are optional choices from a
## fixed list, and `spectacles` an optional boolean. Unknown appearance fields or
## values are errors. Without `appearance` the character is drawn as the neutral
## placeholder, with their initials.

const CONTACT_KEYS: PackedStringArray = ["via", "number", "instructions"]
const APPEARANCE_KEYS: PackedStringArray = [
	"skin", "hair", "coat", "collar", "hat", "hair_style", "headwear", "facial_hair", "spectacles", "build",
]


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
	var appearance: Variant = data.get("appearance")
	if appearance != null:
		character.appearance = _parse_appearance(appearance, errors)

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


static func _parse_appearance(raw: Variant, errors: PackedStringArray) -> CharacterData.Appearance:
	var fallback := CharacterData.Appearance.placeholder()
	if not raw is Dictionary:
		errors.append("appearance must be an object (see docs/schema.md §6).")
		return fallback
	var data: Dictionary = raw
	var count := errors.size()
	ContentChecks.check_known_keys(data, APPEARANCE_KEYS, "appearance.", errors)
	var look := CharacterData.Appearance.new()
	for key: String in ["skin", "hair", "coat", "collar", "hat"]:
		var value: Variant = data.get(key)
		if value == null and key in ["collar", "hat"]:
			continue
		if value is String and _is_hex_colour(value):
			look.set(key, Color(value))
		else:
			errors.append("appearance.%s must be a colour written \"#rrggbb\" (found %s)." % [key, ContentChecks.describe(value)])
	var choices := {
		"hair_style": CharacterData.Appearance.HAIR_STYLES,
		"headwear": CharacterData.Appearance.HEADWEAR,
		"facial_hair": CharacterData.Appearance.FACIAL_HAIR,
		"build": CharacterData.Appearance.BUILDS,
	}
	for key: String in choices:
		var value: Variant = data.get(key)
		if value == null:
			continue
		var allowed: PackedStringArray = choices[key]
		if value is String and allowed.has(value):
			look.set(key, value)
		else:
			errors.append("appearance.%s must be one of %s (found %s)." % [key, ", ".join(allowed), ContentChecks.describe(value)])
	var spectacles: Variant = data.get("spectacles")
	if spectacles is bool:
		look.spectacles = spectacles
	elif spectacles != null:
		errors.append("appearance.spectacles must be true or false.")
	return look if errors.size() == count else fallback


static func _is_hex_colour(text: String) -> bool:
	return text.length() == 7 and text.begins_with("#") and text.substr(1).is_valid_hex_number()


static func _failure(messages: PackedStringArray) -> Result:
	var result := Result.new()
	result.errors = messages
	return result
