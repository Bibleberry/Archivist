class_name DeskLoader
extends RefCounted
## Parses and validates the desk file (docs/schema.md §11, schema_version 1).
##
## Only what this build can present is accepted; any other field is an error, so an
## unsupported idea (a key, a combination, a hidden compartment) is never silently
## ignored:
## - `id` (`desk_…`) and a non-empty `title` are required; `provenance` and `tags`
##   follow the book convention;
## - `drawers` is a non-empty array of {id (`drawer_…`), label, bank, size, unlock};
##   drawer IDs are unique; `bank` is left, right or centre (each pedestal holds at
##   most six drawers, the centre one); `size` is thin, medium or large; the order of
##   a bank's drawers in the array is their order from the top;
## - `unlock` is optional: an availability predicate (schema §8) saying when the
##   drawer becomes accessible (`{}`: from the start). Without it the drawer stays
##   locked in this content.
## Which resources each drawer holds is authored on the resources (`storage:
## "desk_drawer"` with `drawer`); LibraryLoader checks those references.

const KEYS: PackedStringArray = ["schema_version", "id", "title", "drawers", "provenance", "tags"]
const DRAWER_KEYS: PackedStringArray = ["id", "label", "bank", "size", "unlock"]


class Result:
	extends RefCounted
	var desk: DeskData
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return desk != null and errors.is_empty()


static func load_file(path: String) -> Result:
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(path, errors, "Desk")
	return _failure(errors) if data == null else parse_dictionary(data, path)


static func parse_dictionary(data: Dictionary, source: String) -> Result:
	var errors: PackedStringArray = []
	var desk := DeskData.new()
	desk.source_path = source
	ContentChecks.check_schema_version(data, errors)
	ContentChecks.check_known_keys(data, KEYS, "", errors)
	if ContentChecks.check_id(data.get("id"), "desk", "id", errors):
		desk.id = StringName(data["id"])
	if ContentChecks.is_non_empty_string(data.get("title")):
		desk.title = data["title"]
	else:
		errors.append("title must be a non-empty string.")
	ContentChecks.check_optional(data, "provenance", TYPE_DICTIONARY, errors)
	ContentChecks.check_string_array(data.get("tags"), "tags", errors)
	_parse_drawers(data.get("drawers"), desk, errors)
	if not errors.is_empty():
		return _failure(ContentChecks.prefixed(source, errors))
	var result := Result.new()
	result.desk = desk
	return result


static func _parse_drawers(raw: Variant, desk: DeskData, errors: PackedStringArray) -> void:
	if not (raw is Array and not raw.is_empty()):
		errors.append("drawers must be a non-empty array.")
		return
	var counts: Dictionary[String, int] = {}
	for i in (raw as Array).size():
		var where := "drawers[%d]" % i
		var entry: Variant = raw[i]
		if not entry is Dictionary:
			errors.append("%s must be an object." % where)
			continue
		var count := errors.size()
		var drawer := DeskData.Drawer.new()
		ContentChecks.check_known_keys(entry, DRAWER_KEYS, where + ".", errors)
		if ContentChecks.check_id(entry.get("id"), "drawer", where + ".id", errors):
			if desk.drawer(StringName(entry["id"])) != null:
				errors.append("%s.id \"%s\" is duplicated." % [where, entry["id"]])
			else:
				drawer.id = StringName(entry["id"])
				where = "drawer \"%s\"" % drawer.id
		if ContentChecks.is_non_empty_string(entry.get("label")):
			drawer.label = entry["label"]
		else:
			errors.append("%s: label must be a non-empty string." % where)
		var bank: Variant = entry.get("bank")
		if not (bank is String and DeskData.BANKS.has(bank)):
			errors.append("%s: bank %s must be one of %s." % [where, ContentChecks.describe(bank), ", ".join(DeskData.BANKS)])
		else:
			drawer.bank = bank
			drawer.position = counts.get(bank, 0)
			counts[bank] = drawer.position + 1
			if counts[bank] > DeskData.MAX_PER_BANK[bank]:
				errors.append("%s: the %s bank holds at most %d drawer%s." % [where, bank, DeskData.MAX_PER_BANK[bank],
					"" if DeskData.MAX_PER_BANK[bank] == 1 else "s"])
		var size: Variant = entry.get("size")
		if not (size is String and DeskData.SIZES.has(size)):
			errors.append("%s: size %s must be one of %s." % [where, ContentChecks.describe(size), ", ".join(DeskData.SIZES)])
		else:
			drawer.size = size
		if entry.has("unlock"):
			drawer.unlock = Availability.parse(entry["unlock"], where + ": unlock", errors)
		if errors.size() == count:
			desk.drawers.append(drawer)


static func _failure(messages: PackedStringArray) -> Result:
	var result := Result.new()
	result.errors = messages
	return result
