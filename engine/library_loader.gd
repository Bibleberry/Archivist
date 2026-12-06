class_name LibraryLoader
extends RefCounted
## Loads the explicit library manifest (docs/schema.md §10) and every book and map it
## lists, through BookLoader and MapLoader.
##
## Each entry names the stable ID it expects and the file holding it. A file that
## declares a different ID is rejected rather than shown in its place, so a wrong
## path never silently substitutes another resource. Problems with one entry do not
## stop the others: the result holds every resource that loaded and every
## diagnostic for those that did not.


class Result:
	extends RefCounted
	var books: Array[BookData] = []
	var maps: Array[MapData] = []
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return errors.is_empty()

	func book(book_id: StringName) -> BookData:
		for candidate in books:
			if candidate.id == book_id:
				return candidate
		return null

	func map(map_id: StringName) -> MapData:
		for candidate in maps:
			if candidate.id == map_id:
				return candidate
		return null


static func load_file(path: String) -> Result:
	var result := Result.new()
	var data: Variant = ContentChecks.load_json_object(path, result.errors, "Library")
	return result if data == null else parse_dictionary(data, path)


static func parse_dictionary(data: Dictionary, source: String) -> Result:
	var result := Result.new()
	var errors: PackedStringArray = []
	ContentChecks.check_schema_version(data, errors)
	ContentChecks.check_id(data.get("id"), "library", "id", errors)
	var book_entries := _entries(data, "books", "book", errors)
	var map_entries := _entries(data, "maps", "map", errors)
	result.errors.append_array(ContentChecks.prefixed(source, errors))

	for entry in book_entries:
		var loaded := BookLoader.load_file(entry.path)
		if not loaded.is_ok():
			result.errors.append_array(loaded.errors)
		elif loaded.book.id != entry.id:
			result.errors.append(_mismatch(source, "book", entry, loaded.book.id))
		else:
			result.books.append(loaded.book)
	for entry in map_entries:
		var loaded := MapLoader.load_file(entry.path)
		if not loaded.is_ok():
			result.errors.append_array(loaded.errors)
		elif loaded.map.id != entry.id:
			result.errors.append(_mismatch(source, "map", entry, loaded.map.id))
		else:
			result.maps.append(loaded.map)
	return result


## Builds a library from a single book file (the `--book=` playtesting override).
static func single_book(path: String) -> Result:
	var result := Result.new()
	var loaded := BookLoader.load_file(path)
	if loaded.is_ok():
		result.books.append(loaded.book)
	else:
		result.errors = loaded.errors
	return result


class _Entry:
	extends RefCounted
	var id: StringName
	var path: String


## Validates one manifest list (`books` or `maps`). Invalid entries are reported and
## skipped; valid ones are returned for loading.
static func _entries(data: Dictionary, key: String, prefix: String, errors: PackedStringArray) -> Array[_Entry]:
	var entries: Array[_Entry] = []
	var raw_list: Variant = data.get(key)
	if not raw_list is Array:
		errors.append("%s must be an array of {\"id\", \"path\"} entries." % key)
		return entries
	var seen: Dictionary[StringName, bool] = {}
	for i in (raw_list as Array).size():
		var where := "%s[%d]" % [key, i]
		var raw: Variant = raw_list[i]
		if not raw is Dictionary:
			errors.append("%s must be an object." % where)
			continue
		var entry_id: Variant = raw.get("id")
		var path: Variant = raw.get("path")
		var valid := ContentChecks.check_id(entry_id, prefix, where + ".id", errors)
		if valid and seen.has(StringName(entry_id)):
			errors.append("%s.id \"%s\" is listed more than once." % [where, entry_id])
			valid = false
		if not (path is String and (path as String).begins_with("res://") and (path as String).ends_with(".json")):
			errors.append("%s.path must be a res:// path to a .json file (found %s)." % [
				where, ContentChecks.describe(path)])
			valid = false
		if valid:
			seen[StringName(entry_id)] = true
			var entry := _Entry.new()
			entry.id = StringName(entry_id)
			entry.path = path
			entries.append(entry)
	return entries


static func _mismatch(source: String, kind: String, entry: _Entry, found: StringName) -> String:
	return "%s: the library lists %s \"%s\" at %s, but that file declares \"%s\"; it was not loaded." % [
		source, kind, entry.id, entry.path, found]
