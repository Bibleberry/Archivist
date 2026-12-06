class_name BookLoader
extends RefCounted
## Parses and validates readable-book JSON (docs/schema.md §3, schema_version 1).
##
## Validation covers what the reader depends on plus the identity rules of the
## schema: stable prefixed snake_case IDs, unique page IDs and page numbers, and
## well-formed optional fields. Every problem found is reported, not just the first.
## Scripture references are checked for format only; no Scripture dataset exists yet.

const SUPPORTED_SCHEMA_VERSION := 1
## Document types whose content is a sequence of pages. `scripture_volume` points
## at the Scripture dataset instead and is not readable by this loader.
const PAGED_TYPES: PackedStringArray = [
	"reference_book", "letter", "field_journal", "newspaper_clipping", "museum_catalog",
]
const ASSET_PREFIX := "res://assets/"

static var _book_id_pattern := RegEx.create_from_string("^book_[a-z0-9]+(_[a-z0-9]+)*$")
static var _page_id_pattern := RegEx.create_from_string("^page_[a-z0-9]+(_[a-z0-9]+)*$")
static var _scripture_ref_pattern := RegEx.create_from_string("^asv_[a-z0-9]+_[0-9]+_[0-9]+(-[0-9]+)?$")


## Outcome of a load: either a book, or the diagnostics explaining why there is none.
class Result:
	extends RefCounted
	var book: BookData
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return book != null and errors.is_empty()


static func load_file(path: String) -> Result:
	if not FileAccess.file_exists(path):
		return _failure(["Book file not found: %s" % path])
	var text := FileAccess.get_file_as_string(path)
	var open_error := FileAccess.get_open_error()
	if open_error != OK:
		return _failure(["Could not read %s: %s" % [path, error_string(open_error)]])
	return parse_text(text, path)


static func parse_text(text: String, source: String) -> Result:
	var json := JSON.new()
	if json.parse(text) != OK:
		return _failure(["%s: malformed JSON at line %d: %s" % [
			source, json.get_error_line(), json.get_error_message()]])
	if not json.data is Dictionary:
		return _failure(["%s: the root must be a JSON object." % source])
	return parse_dictionary(json.data, source)


static func parse_dictionary(data: Dictionary, source: String) -> Result:
	var errors: PackedStringArray = []
	var book := BookData.new()
	book.source_path = source

	var version: Variant = data.get("schema_version")
	if not _is_integer(version):
		errors.append("schema_version must be the integer %d." % SUPPORTED_SCHEMA_VERSION)
	elif int(version) != SUPPORTED_SCHEMA_VERSION:
		errors.append("Unsupported schema_version %d; this build reads version %d." % [
			int(version), SUPPORTED_SCHEMA_VERSION])

	var book_id: Variant = data.get("id")
	if not (book_id is String and _book_id_pattern.search(book_id)):
		errors.append("id must be a lowercase snake_case string starting with \"book_\" (found %s)." % _describe(book_id))
	else:
		book.id = StringName(book_id)

	var type: Variant = data.get("type")
	if not type is String:
		errors.append("type must be a string.")
	elif not PAGED_TYPES.has(type):
		errors.append("type \"%s\" is not a paged document type (expected one of: %s)." % [
			type, ", ".join(PAGED_TYPES)])
	else:
		book.type = type

	var title: Variant = data.get("title")
	if not (title is String and not title.strip_edges().is_empty()):
		errors.append("title must be a non-empty string.")
	else:
		book.title = title

	_check_optional(data, "author", TYPE_STRING, errors)
	if data.get("author") is String:
		book.author = data["author"]
	if data.get("year_published") != null and not _is_integer(data.get("year_published")):
		errors.append("year_published must be an integer or null.")
	_check_optional(data, "provenance", TYPE_DICTIONARY, errors)
	_check_optional(data, "shelf_location", TYPE_STRING, errors)
	_check_optional(data, "unlocked_by_default", TYPE_BOOL, errors)
	_check_string_array(data.get("tags"), "tags", errors)
	_check_asset(data.get("cover_artwork"), "cover_artwork", errors)

	var pages: Variant = data.get("pages")
	if not (pages is Array and not pages.is_empty()):
		errors.append("pages must be a non-empty array.")
	else:
		_parse_pages(pages, book, errors)

	if not errors.is_empty():
		var prefixed: PackedStringArray = []
		for message in errors:
			prefixed.append("%s: %s" % [source, message])
		return _failure(prefixed)
	var result := Result.new()
	result.book = book
	return result


static func _parse_pages(pages: Array, book: BookData, errors: PackedStringArray) -> void:
	var seen_ids: Dictionary[StringName, bool] = {}
	var seen_numbers: Dictionary[int, bool] = {}
	for i in pages.size():
		var where := "pages[%d]" % i
		var raw: Variant = pages[i]
		if not raw is Dictionary:
			errors.append("%s must be an object." % where)
			continue
		var entry: Dictionary = raw
		var page := BookPage.new()
		var page_valid := true

		var page_id: Variant = entry.get("id")
		if not (page_id is String and _page_id_pattern.search(page_id)):
			errors.append("%s.id must be a lowercase snake_case string starting with \"page_\" (found %s)." % [
				where, _describe(page_id)])
			page_valid = false
		elif seen_ids.has(StringName(page_id)):
			errors.append("%s.id \"%s\" is duplicated." % [where, page_id])
			page_valid = false
		else:
			page.id = StringName(page_id)
			seen_ids[page.id] = true
			where = "page \"%s\"" % page_id

		var number: Variant = entry.get("page_number")
		if not (_is_integer(number) and int(number) >= 1):
			errors.append("%s: page_number must be a positive integer." % where)
			page_valid = false
		elif seen_numbers.has(int(number)):
			errors.append("%s: page_number %d is duplicated." % [where, int(number)])
			page_valid = false
		else:
			page.page_number = int(number)
			seen_numbers[page.page_number] = true

		var heading: Variant = entry.get("heading", "")
		if not heading is String:
			errors.append("%s: heading must be a string." % where)
			page_valid = false
		else:
			page.heading = heading

		var body: Variant = entry.get("body")
		if not (body is String and not body.strip_edges().is_empty()):
			errors.append("%s: body must be a non-empty string." % where)
			page_valid = false
		else:
			page.body = body

		_check_asset(entry.get("illustration"), where + ": illustration", errors)
		var scripture: Variant = entry.get("linked_scripture")
		if _check_string_array(scripture, where + ": linked_scripture", errors):
			for reference: String in scripture:
				if not _scripture_ref_pattern.search(reference):
					errors.append("%s: linked_scripture \"%s\" is not a canonical reference (asv_{book}_{chapter}_{verse}[-{end}])." % [
						where, reference])
					page_valid = false
			page.linked_scripture = PackedStringArray(scripture)

		if page_valid:
			book.pages.append(page)

	book.pages.sort_custom(func(a: BookPage, b: BookPage) -> bool: return a.page_number < b.page_number)


static func _failure(messages: PackedStringArray) -> Result:
	var result := Result.new()
	result.errors = messages
	return result


## JSON numbers arrive as floats; accept whole numbers only.
static func _is_integer(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floorf(value))


static func _check_optional(data: Dictionary, key: String, type: Variant.Type, errors: PackedStringArray) -> void:
	if data.has(key) and data[key] != null and typeof(data[key]) != type:
		errors.append("%s has the wrong type (expected %s)." % [key, type_string(type)])


## Returns true when value is a present array of strings; absent/null is valid but returns false.
static func _check_string_array(value: Variant, label: String, errors: PackedStringArray) -> bool:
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


static func _check_asset(value: Variant, label: String, errors: PackedStringArray) -> void:
	if value == null:
		return
	if not (value is String and value.begins_with(ASSET_PREFIX)):
		errors.append("%s must be null or a %s path." % [label, ASSET_PREFIX])
	elif not ResourceLoader.exists(value) and not FileAccess.file_exists(value):
		errors.append("%s references a missing asset: %s" % [label, value])


static func _describe(value: Variant) -> String:
	return "nothing" if value == null else JSON.stringify(value)
