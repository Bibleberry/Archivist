class_name BookLoader
extends RefCounted
## Parses and validates readable-book JSON (docs/schema.md §3, schema_version 1).
##
## Validation covers what the reader depends on plus the identity rules of the
## schema: stable prefixed snake_case IDs, unique page IDs and page numbers, and
## well-formed optional fields. Every problem found is reported, not just the first.
## Scripture references on pages are checked for format here; LibraryLoader resolves
## them against the library's Bible when there is one.
##
## A `scripture_volume` (schema §3) has no `pages`: its `edition` names the res://
## path of a Scripture dataset, which is loaded and fully validated (ScriptureCorpus)
## before the volume is accepted. It is kept on the bookshelf.

const SUPPORTED_SCHEMA_VERSION := ContentChecks.SUPPORTED_SCHEMA_VERSION
## Document types whose content is a sequence of pages. `scripture_volume` points
## at a Scripture dataset instead.
const PAGED_TYPES: PackedStringArray = [
	"reference_book", "letter", "field_journal", "newspaper_clipping", "museum_catalog",
]
const SCRIPTURE_TYPE := BookData.TYPE_SCRIPTURE_VOLUME
const ASSET_PREFIX := ContentChecks.ASSET_PREFIX
## Which home storage each document type may use; the first is the default when a
## file does not name one. A letter is correspondence, never a shelf book. Any paged
## document may instead be kept in one of the desk's drawers (`drawer` names which).
const STORAGE_BY_TYPE: Dictionary[String, PackedStringArray] = {
	"reference_book": [BookData.STORAGE_BOOKSHELF, DeskData.STORAGE],
	"field_journal": [BookData.STORAGE_BOOKSHELF, DeskData.STORAGE],
	"museum_catalog": [BookData.STORAGE_BOOKSHELF, DeskData.STORAGE],
	"newspaper_clipping": [BookData.STORAGE_BOOKSHELF, BookData.STORAGE_CORRESPONDENCE, DeskData.STORAGE],
	"letter": [BookData.STORAGE_CORRESPONDENCE, DeskData.STORAGE],
	"scripture_volume": [BookData.STORAGE_BOOKSHELF],
}

static var _scripture_ref_pattern := RegEx.create_from_string("^asv_[a-z0-9]+_[0-9]+_[0-9]+(-[0-9]+)?$")


## Outcome of a load: either a book, or the diagnostics explaining why there is none.
class Result:
	extends RefCounted
	var book: BookData
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return book != null and errors.is_empty()


static func load_file(path: String) -> Result:
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(path, errors, "Book")
	return _failure(errors) if data == null else parse_dictionary(data, path)


static func parse_text(text: String, source: String) -> Result:
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.parse_json_object(text, source, errors)
	return _failure(errors) if data == null else parse_dictionary(data, source)


static func parse_dictionary(data: Dictionary, source: String) -> Result:
	var errors: PackedStringArray = []
	var book := BookData.new()
	book.source_path = source

	ContentChecks.check_schema_version(data, errors)

	var book_id: Variant = data.get("id")
	if ContentChecks.check_id(book_id, "book", "id", errors):
		book.id = StringName(book_id)

	var type: Variant = data.get("type")
	if not type is String:
		errors.append("type must be a string.")
	elif not PAGED_TYPES.has(type) and type != SCRIPTURE_TYPE:
		errors.append("type \"%s\" is not a document type (expected one of: %s, or %s)." % [
			type, ", ".join(PAGED_TYPES), SCRIPTURE_TYPE])
	else:
		book.type = type

	var title: Variant = data.get("title")
	if not ContentChecks.is_non_empty_string(title):
		errors.append("title must be a non-empty string.")
	else:
		book.title = title

	ContentChecks.check_optional(data, "author", TYPE_STRING, errors)
	if data.get("author") is String:
		book.author = data["author"]
	if data.get("year_published") != null and not ContentChecks.is_integer(data.get("year_published")):
		errors.append("year_published must be an integer or null.")
	ContentChecks.check_optional(data, "provenance", TYPE_DICTIONARY, errors)
	ContentChecks.check_optional(data, "shelf_location", TYPE_STRING, errors)
	if data.get("shelf_location") is String:
		book.shelf_location = data["shelf_location"]
	ContentChecks.check_optional(data, "unlocked_by_default", TYPE_BOOL, errors)
	book.unlocked_by_default = data.get("unlocked_by_default") == true
	_parse_storage(data, book, errors)
	ContentChecks.check_string_array(data.get("tags"), "tags", errors)
	ContentChecks.check_asset(data.get("cover_artwork"), "cover_artwork", errors)

	if book.type == SCRIPTURE_TYPE:
		_parse_edition(data, book, errors)
	elif data.has("edition"):
		errors.append("edition is only for a %s." % SCRIPTURE_TYPE)
	var pages: Variant = data.get("pages")
	if book.type == SCRIPTURE_TYPE:
		if pages != null:
			errors.append("a %s has no pages: its text is its edition's dataset." % SCRIPTURE_TYPE)
	elif not (pages is Array and not pages.is_empty()):
		errors.append("pages must be a non-empty array.")
	else:
		_parse_pages(pages, book, errors)

	if not errors.is_empty():
		return _failure(ContentChecks.prefixed(source, errors))
	var result := Result.new()
	result.book = book
	return result


## The edition a scripture volume holds: a res:// path to a valid Scripture dataset.
static func _parse_edition(data: Dictionary, book: BookData, errors: PackedStringArray) -> void:
	var path: Variant = data.get("edition")
	if not (path is String and (path as String).begins_with("res://") and (path as String).ends_with(".json")):
		errors.append("edition must be the res:// path of a Scripture dataset (.json), found %s." % ContentChecks.describe(path))
		return
	var corpus := ScriptureCorpus.load_cached(path)
	if not corpus.is_ok():
		errors.append("its edition %s could not be used:" % path)
		errors.append_array(corpus.errors.slice(0, 12))
		if corpus.errors.size() > 12:
			errors.append("(%d more problems in that dataset)" % (corpus.errors.size() - 12))
		return
	book.edition_path = path
	book.scripture = corpus


## Home storage and starting place. Checked combinations:
## - `storage` must be one the document type allows (default: the type's first);
## - correspondence has no shelf section, so its `shelf_location` may only be "desk";
## - a resource kept in a desk drawer names its `drawer` (and only such a resource
##   does); it is found by opening that drawer, so it is never available by default
##   and has no `shelf_location` (LibraryLoader checks that the drawer exists);
## - "desk" places a resource on the desk when a game starts, so it applies only to
##   resources available from the start. A resource that arrives later is always
##   delivered to its home storage.
static func _parse_storage(data: Dictionary, book: BookData, errors: PackedStringArray) -> void:
	var allowed: PackedStringArray = STORAGE_BY_TYPE.get(book.type, PackedStringArray())
	var storage: Variant = data.get("storage")
	if storage == null:
		if not allowed.is_empty():
			book.storage = allowed[0]
	elif not storage is String:
		errors.append("storage must be a string.")
	elif not allowed.is_empty() and not allowed.has(storage):
		errors.append("storage \"%s\" is not allowed for a %s (allowed: %s)." % [storage, book.type, ", ".join(allowed)])
	else:
		book.storage = storage
	if book.is_correspondence() and not book.shelf_location.is_empty() and book.shelf_location != BookData.START_ON_DESK:
		errors.append("shelf_location \"%s\": correspondence is kept in the correspondence tray, not on a shelf; omit shelf_location (or use \"desk\" to start on the desk)." % book.shelf_location)
	book.drawer = parse_drawer(data, book.storage, book.unlocked_by_default, errors)
	if book.storage == DeskData.STORAGE and not book.shelf_location.is_empty():
		errors.append("shelf_location \"%s\": a resource kept in a desk drawer has no shelf place and is found in its drawer." % book.shelf_location)
	elif book.shelf_location == BookData.START_ON_DESK and not book.unlocked_by_default:
		errors.append("shelf_location \"desk\" applies only to a resource available from the start; one that arrives later is delivered to its %s." % (
			"correspondence tray" if book.is_correspondence() else "bookshelf"))


## The `drawer` of a resource kept in the desk (shared with ArtifactLoader): required,
## a `drawer_…` ID, for `storage: "desk_drawer"`, and refused otherwise. A drawer's
## contents are discovered by opening it, so they are never available by default.
static func parse_drawer(data: Dictionary, storage: String, by_default: bool, errors: PackedStringArray) -> StringName:
	var drawer: Variant = data.get("drawer")
	if storage != DeskData.STORAGE:
		if drawer != null:
			errors.append("drawer is only for a resource kept in a desk drawer (storage \"%s\")." % DeskData.STORAGE)
		return &""
	if by_default:
		errors.append("a resource kept in a desk drawer is found by opening the drawer, so it cannot be unlocked_by_default.")
	if not ContentChecks.check_id(drawer, "drawer", "drawer", errors):
		return &""
	return StringName(drawer)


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
		if not ContentChecks.check_id(page_id, "page", where + ".id", errors):
			page_valid = false
		elif seen_ids.has(StringName(page_id)):
			errors.append("%s.id \"%s\" is duplicated." % [where, page_id])
			page_valid = false
		else:
			page.id = StringName(page_id)
			seen_ids[page.id] = true
			where = "page \"%s\"" % page_id

		var number: Variant = entry.get("page_number")
		if not (ContentChecks.is_integer(number) and int(number) >= 1):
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
		if not ContentChecks.is_non_empty_string(body):
			errors.append("%s: body must be a non-empty string." % where)
			page_valid = false
		else:
			page.body = body

		if ContentChecks.check_asset(entry.get("illustration"), where + ": illustration", errors, "Texture2D"):
			page.illustration = entry["illustration"]
		var caption: Variant = entry.get("caption")
		if caption != null and not caption is String:
			errors.append("%s: caption must be a string." % where)
			page_valid = false
		elif caption is String:
			if page.illustration.is_empty():
				errors.append("%s: caption is the printed caption of an illustration; this page has none." % where)
				page_valid = false
			page.caption = caption
		var scripture: Variant = entry.get("linked_scripture")
		if ContentChecks.check_string_array(scripture, where + ": linked_scripture", errors):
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
