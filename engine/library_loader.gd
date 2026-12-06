class_name LibraryLoader
extends RefCounted
## Loads the explicit library manifest (docs/schema.md §10) and every book, map,
## character, case and event it lists, through their loaders, then checks references
## between them.
##
## Each entry names the stable ID it expects and the file holding it. A file that
## declares a different ID is rejected rather than shown in its place, so a wrong
## path never silently substitutes another resource. Problems with one entry do not
## stop the others: the result holds every resource that loaded and every
## diagnostic for those that did not.
##
## Cross-file checks (all reported together):
## - page IDs are unique across books, because inquiry evidence cites pages by ID;
##   a later book reusing a page ID is not loaded;
## - a case's visitor (with a contact, because a visitor is asked back by telephone),
##   evidence pages, map and pin, unlocked items and cases, and
##   required cases exist; a case with a broken reference is not loaded, so it can
##   never be received. The same goes for an event's unlocked items and cases and
##   required cases;
## - reachability (schema §9): ProgressionCheck simulates days, events and case
##   resolutions to report resources, cases and events that can never be reached,
##   and cases none of whose solutions can be accessible before they are resolved.


class Result:
	extends RefCounted
	var library_id: StringName
	## Content release recorded in saves (schema §1). Empty when not declared.
	var content_version: String
	var books: Array[BookData] = []
	var maps: Array[MapData] = []
	var characters: Array[CharacterData] = []
	var cases: Array[CaseData] = []
	## One-shot events in manifest order, which is also their processing order.
	var events: Array[EventData] = []
	var errors: PackedStringArray = []
	var _page_books: Dictionary[StringName, StringName] = {}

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

	func character(character_id: StringName) -> CharacterData:
		for candidate in characters:
			if candidate.id == character_id:
				return candidate
		return null

	func inquiry(case_id: StringName) -> CaseData:
		for candidate in cases:
			if candidate.id == case_id:
				return candidate
		return null

	func event(event_id: StringName) -> EventData:
		for candidate in events:
			if candidate.id == event_id:
				return candidate
		return null

	## The ID of the loaded book containing the page, or &"" if no book does.
	func book_of_page(page_id: StringName) -> StringName:
		return _page_books.get(page_id, &"")

	func page(page_id: StringName) -> BookPage:
		var holder := book(book_of_page(page_id))
		return holder.pages[holder.index_of_page(page_id)] if holder else null

	## Available-or-not book IDs whose home storage is `storage`, in manifest order.
	func books_in_storage(storage: String) -> Array[StringName]:
		var ids: Array[StringName] = []
		for candidate in books:
			if candidate.storage == storage:
				ids.append(candidate.id)
		return ids

	## Cases delivered by a visitor who is this character, in manifest order.
	func cases_of_visitor(character_id: StringName) -> Array[CaseData]:
		var found: Array[CaseData] = []
		for candidate in cases:
			if candidate.visitor_id == character_id:
				found.append(candidate)
		return found

	func has_resource(resource_id: StringName) -> bool:
		return book(resource_id) != null or map(resource_id) != null

	## Resources (books then maps) that are accessible at the start of a game.
	func default_resources() -> Array[StringName]:
		var ids: Array[StringName] = []
		for candidate in books:
			if candidate.unlocked_by_default:
				ids.append(candidate.id)
		for candidate in maps:
			if candidate.unlocked_by_default:
				ids.append(candidate.id)
		return ids

	## Every connection ID that some loaded case can establish.
	func connection_ids() -> Array[StringName]:
		var ids: Array[StringName] = []
		for candidate in cases:
			for connection in candidate.connection_ids():
				if not ids.has(connection):
					ids.append(connection)
		return ids

	func _index_book(candidate: BookData) -> void:
		for book_page in candidate.pages:
			_page_books[book_page.id] = candidate.id


static func load_file(path: String) -> Result:
	var result := Result.new()
	var data: Variant = ContentChecks.load_json_object(path, result.errors, "Library")
	return result if data == null else parse_dictionary(data, path)


static func parse_dictionary(data: Dictionary, source: String) -> Result:
	var result := Result.new()
	var errors: PackedStringArray = []
	ContentChecks.check_schema_version(data, errors)
	if ContentChecks.check_id(data.get("id"), "library", "id", errors):
		result.library_id = StringName(data["id"])
	ContentChecks.check_optional(data, "content_version", TYPE_STRING, errors)
	if data.get("content_version") is String:
		result.content_version = data["content_version"]
	var book_entries := _entries(data, "books", "book", errors)
	var map_entries := _entries(data, "maps", "map", errors)
	var character_entries := _entries(data, "characters", "char", errors, true)
	var case_entries := _entries(data, "cases", "case", errors, true)
	var event_entries := _entries(data, "events", "event", errors, true)
	result.errors.append_array(ContentChecks.prefixed(source, errors))

	for entry in book_entries:
		var loaded := BookLoader.load_file(entry.path)
		if not loaded.is_ok():
			result.errors.append_array(loaded.errors)
		elif loaded.book.id != entry.id:
			result.errors.append(_mismatch(source, "book", entry, loaded.book.id))
		elif _check_unique_pages(result, loaded.book):
			result.books.append(loaded.book)
			result._index_book(loaded.book)
	for entry in map_entries:
		var loaded := MapLoader.load_file(entry.path)
		if not loaded.is_ok():
			result.errors.append_array(loaded.errors)
		elif loaded.map.id != entry.id:
			result.errors.append(_mismatch(source, "map", entry, loaded.map.id))
		else:
			result.maps.append(loaded.map)
	for entry in character_entries:
		var loaded := CharacterLoader.load_file(entry.path)
		if not loaded.is_ok():
			result.errors.append_array(loaded.errors)
		elif loaded.character.id != entry.id:
			result.errors.append(_mismatch(source, "character", entry, loaded.character.id))
		else:
			result.characters.append(loaded.character)
	var parsed_cases: Array[CaseData] = []
	for entry in case_entries:
		var loaded := CaseLoader.load_file(entry.path)
		if not loaded.is_ok():
			result.errors.append_array(loaded.errors)
		elif loaded.inquiry.id != entry.id:
			result.errors.append(_mismatch(source, "case", entry, loaded.inquiry.id))
		else:
			parsed_cases.append(loaded.inquiry)
	_check_cases(result, parsed_cases, case_entries)
	for entry in event_entries:
		var loaded := EventLoader.load_file(entry.path)
		if not loaded.is_ok():
			result.errors.append_array(loaded.errors)
		elif loaded.event.id != entry.id:
			result.errors.append(_mismatch(source, "event", entry, loaded.event.id))
		else:
			_check_event(result, loaded.event, case_entries)
	result.errors.append_array(ProgressionCheck.run(result))
	return result


## Builds a library from a single book file (the `--book=` playtesting override).
static func single_book(path: String) -> Result:
	var result := Result.new()
	result.library_id = &"library_single_book"
	var loaded := BookLoader.load_file(path)
	if loaded.is_ok():
		result.books.append(loaded.book)
		result._index_book(loaded.book)
		result.errors.append_array(ProgressionCheck.run(result))
	else:
		result.errors = loaded.errors
	return result


class _Entry:
	extends RefCounted
	var id: StringName
	var path: String


## Validates one manifest list (`books`, `maps`, ...). Invalid entries are reported
## and skipped; valid ones are returned for loading. An `optional` list may be absent.
static func _entries(data: Dictionary, key: String, prefix: String, errors: PackedStringArray, optional := false) -> Array[_Entry]:
	var entries: Array[_Entry] = []
	var raw_list: Variant = data.get(key)
	if optional and raw_list == null:
		return entries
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


static func _check_unique_pages(result: Result, candidate: BookData) -> bool:
	var unique := true
	for book_page in candidate.pages:
		var holder := result.book_of_page(book_page.id)
		if holder != &"":
			result.errors.append("%s: page \"%s\" is already a page of %s; page IDs identify evidence and must be unique across books, so this book was not loaded." % [
				candidate.source_path, book_page.id, holder])
			unique = false
	return unique


## Keeps only cases whose references all resolve. Errors name the case's file.
static func _check_cases(result: Result, parsed: Array[CaseData], entries: Array[_Entry]) -> void:
	var listed: Dictionary[StringName, bool] = {}
	for entry in entries:
		listed[entry.id] = true
	for inquiry in parsed:
		var problems: PackedStringArray = []
		var visitor := result.character(inquiry.visitor_id)
		if visitor == null:
			problems.append("visitor_id \"%s\" is not a character in this library." % inquiry.visitor_id)
		elif inquiry.delivery_method == CaseData.DELIVERY_VISITOR and visitor.contact == null:
			problems.append("visitor \"%s\" has no contact: a visitor leaves after the first consultation and comes back only when asked by telephone, so the character needs a contact." % inquiry.visitor_id)
		for i in inquiry.solutions.size():
			var solution := inquiry.solutions[i]
			var where := "validation.solutions[%d]" % i
			for page_id in solution.required_evidence:
				if result.book_of_page(page_id) == &"":
					problems.append("%s: evidence page \"%s\" is not a page of any book in this library." % [where, page_id])
			var solution_map := result.map(solution.map_id)
			if solution_map == null:
				problems.append("%s: map \"%s\" is not in this library." % [where, solution.map_id])
			elif solution_map.pin(solution.pin_id) == null:
				problems.append("%s: map \"%s\" has no pin \"%s\"." % [where, solution.map_id, solution.pin_id])
		_check_effect_references(result, inquiry.effects, "on_success", listed, problems)
		if inquiry.availability:
			for required in inquiry.availability.required_resolved_cases:
				if not listed.has(required):
					problems.append("availability.required_resolved_cases: \"%s\" is not a case in this library." % required)
		if problems.is_empty():
			result.cases.append(inquiry)
		else:
			problems.append("This case was not loaded.")
			result.errors.append_array(ContentChecks.prefixed(inquiry.source_path, problems))


## Loads the event when its references resolve; otherwise reports and drops it,
## so a broken event can never apply half its effects.
static func _check_event(result: Result, event: EventData, case_entries: Array[_Entry]) -> void:
	var listed: Dictionary[StringName, bool] = {}
	for entry in case_entries:
		listed[entry.id] = true
	var problems: PackedStringArray = []
	_check_effect_references(result, event.effects, "effects", listed, problems)
	for required in event.availability.required_resolved_cases:
		if not listed.has(required):
			problems.append("availability.required_resolved_cases: \"%s\" is not a case in this library." % required)
	if problems.is_empty():
		result.events.append(event)
	else:
		problems.append("This event was not loaded.")
		result.errors.append_array(ContentChecks.prefixed(event.source_path, problems))


static func _check_effect_references(result: Result, effects: Effects, label: String,
		listed_cases: Dictionary[StringName, bool], problems: PackedStringArray) -> void:
	for item in effects.unlock_items:
		if not result.has_resource(item):
			problems.append("%s.unlock_items: \"%s\" is not a book or map in this library." % [label, item])
	for case_id in effects.unlock_cases:
		if not listed_cases.has(case_id):
			problems.append("%s.unlock_cases: \"%s\" is not a case in this library." % [label, case_id])
