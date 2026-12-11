class_name LibraryLoader
extends RefCounted
## Loads the explicit library manifest (docs/schema.md §10) and every book, map,
## artifact, character, case and event it lists, through their loaders, then checks
## references between them.
##
## Each entry names the stable ID it expects and the file holding it. A file that
## declares a different ID is rejected rather than shown in its place, so a wrong
## path never silently substitutes another resource. Problems with one entry do not
## stop the others: the result holds every resource that loaded and every
## diagnostic for those that did not.
##
## Cross-file checks (all reported together):
## - page IDs are unique across books, because inquiry evidence cites pages by ID;
##   a later book reusing a page ID is not loaded. Likewise view IDs across artifacts;
## - a case's visitor (with a contact, because a visitor is asked back by telephone),
##   evidence pages and artifact views, competing evidence, map and pin (for a case
##   that needs a place), unlocked items and cases, and required cases exist; a case with a broken reference is not loaded, so it can
##   never be received. The same goes for an event's unlocked items and cases and
##   required cases;
## - at most one Bible (a `scripture_volume`); Scripture evidence cites its edition
##   by canonical passage reference (schema §2). A case citing Scripture needs the
##   Bible in the library, and every passage it requires must exist in the edition
##   and have text (the edition omits a few verses). Pages' linked_scripture must
##   resolve too when there is a Bible;
## - the desk (schema §11, optional, one): a book or artifact kept in a desk drawer
##   must name a drawer of the library's desk (otherwise it is not loaded); nothing
##   may unlock a drawer's contents by an effect (they are found by opening the
##   drawer), and a drawer's unlock predicate may only require cases in the library;
## - reachability (schema §9): ProgressionCheck simulates days, events and case
##   resolutions to report resources, cases and events that can never be reached,
##   and cases none of whose solutions can be accessible before they are resolved.


class Result:
	extends RefCounted
	var library_id: StringName
	## Content release recorded in saves (schema §1). Empty when not declared.
	var content_version: String
	## Build 029: earlier library ids this content continues (manifest `succeeds`). A
	## save written for one of them opens as a save of this library (SaveCodec), so a
	## player's slots carry over when the game's content grows into a new release.
	var succeeds: Array[StringName] = []
	var books: Array[BookData] = []
	var maps: Array[MapData] = []
	## Photographs, illustrations and objects, in manifest order (cabinet order).
	var artifacts: Array[ArtifactData] = []
	var characters: Array[CharacterData] = []
	var cases: Array[CaseData] = []
	## One-shot events in manifest order, which is also their processing order.
	var events: Array[EventData] = []
	var errors: PackedStringArray = []
	## The library's Bible (a scripture volume), or &"" when it has none.
	var scripture_volume_id: StringName = &""
	## The professor's desk and its drawers, or null when the library has none.
	var desk: DeskData
	## Places away from the office (Build 016), or null when the library has no atlas:
	## then the office is the only place and nothing offers to go out.
	var atlas: AtlasLoader.Result
	# --- Build 029: the systems that joined the one game. Each is optional; a library
	# without one simply has no such thing to offer.
	## Chapters and occurrences (docs/story_workshop.md), or null.
	var story: StoryBook
	## Telephone conversations by ID, in manifest order.
	var calls: Array[TelephoneCallData] = []
	## Encounters (door and place conversations) in manifest order.
	var encounters: Array[EncounterData] = []
	## Illustrated interludes in manifest order.
	var interludes: Array[InterludeData] = []
	## The town plan (Build 020), or null: then travel uses the atlas's routes.
	var town: TownMap
	## Outgoing correspondence and its replies, or null.
	var correspondence: CorrespondenceBook
	## Authored weather rules, or null (always clear).
	var weather: WeatherBook
	var _page_books: Dictionary[StringName, StringName] = {}
	var _view_artifacts: Dictionary[StringName, StringName] = {}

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

	func artifact(artifact_id: StringName) -> ArtifactData:
		for candidate in artifacts:
			if candidate.id == artifact_id:
				return candidate
		return null

	## The ID of the loaded artifact with this view, or &"" if none has it.
	func artifact_of_view(view_id: StringName) -> StringName:
		return _view_artifacts.get(view_id, &"")

	func view(view_id: StringName) -> ArtifactView:
		var holder := artifact(artifact_of_view(view_id))
		return holder.view(view_id) if holder else null

	## The desk drawer a book, letter or artifact is kept in, or &"" if it is kept elsewhere.
	func drawer_of(resource_id: StringName) -> StringName:
		var holder_book := book(resource_id)
		if holder_book:
			return holder_book.drawer
		var holder_artifact := artifact(resource_id)
		return holder_artifact.drawer if holder_artifact else &""

	## Books and letters, then artifacts, kept in this desk drawer (available or not),
	## each in manifest order.
	func resources_in_drawer(drawer_id: StringName) -> Array[StringName]:
		var ids: Array[StringName] = []
		for candidate in books:
			if candidate.drawer == drawer_id and drawer_id != &"":
				ids.append(candidate.id)
		for candidate in artifacts:
			if candidate.drawer == drawer_id and drawer_id != &"":
				ids.append(candidate.id)
		return ids

	## A resource that lies on the desk or in a storage: a book, letter or artifact.
	func is_desk_resource(resource_id: StringName) -> bool:
		return book(resource_id) != null or artifact(resource_id) != null

	## Available-or-not artifact IDs kept in `storage`, in manifest order.
	func artifacts_in_storage(storage: String) -> Array[StringName]:
		var ids: Array[StringName] = []
		for candidate in artifacts:
			if candidate.storage == storage:
				ids.append(candidate.id)
		return ids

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

	## Every package that can arrive in the drop box: events' (Build 014), in event
	## manifest order, then correspondence replies' and story letters' (Build 029).
	func deliveries() -> Array[DeliveryData]:
		var list: Array[DeliveryData] = []
		for candidate in events:
			list.append_array(candidate.deliveries)
		if correspondence != null:
			list.append_array(correspondence.deliveries())
		if story != null:
			for occurrence in story.occurrences:
				if occurrence.delivery != null:
					list.append(occurrence.delivery)
		return list

	func call_data(call_id: StringName) -> TelephoneCallData:
		for candidate in calls:
			if candidate.id == call_id:
				return candidate
		return null

	## Calls keyed by ID (for TelephoneHost).
	func calls_by_id() -> Dictionary[StringName, TelephoneCallData]:
		var out: Dictionary[StringName, TelephoneCallData] = {}
		for candidate in calls:
			out[candidate.id] = candidate
		return out

	func encounter(encounter_id: StringName) -> EncounterData:
		for candidate in encounters:
			if candidate.id == encounter_id:
				return candidate
		return null

	func encounters_by_id() -> Dictionary[StringName, EncounterData]:
		var out: Dictionary[StringName, EncounterData] = {}
		for candidate in encounters:
			out[candidate.id] = candidate
		return out

	func interlude(interlude_id: StringName) -> InterludeData:
		for candidate in interludes:
			if candidate.id == interlude_id:
				return candidate
		return null

	func interludes_by_id() -> Dictionary[StringName, InterludeData]:
		var out: Dictionary[StringName, InterludeData] = {}
		for candidate in interludes:
			out[candidate.id] = candidate
		return out

	## Characters keyed by ID (encounters and calls name them).
	func people() -> Dictionary:
		var out := {}
		for candidate in characters:
			out[candidate.id] = candidate
		return out

	func delivery(delivery_id: StringName) -> DeliveryData:
		for candidate in deliveries():
			if candidate.id == delivery_id:
				return candidate
		return null

	## The package a resource arrives in, or null when it is not delivered by post.
	func delivery_of(resource_id: StringName) -> DeliveryData:
		for candidate in deliveries():
			if candidate.contents.has(resource_id):
				return candidate
		return null

	## The ID of the loaded book containing the page, or &"" if no book does.
	func book_of_page(page_id: StringName) -> StringName:
		return _page_books.get(page_id, &"")

	## The edition of the library's Bible, or null when it has none.
	func scripture() -> ScriptureCorpus:
		var volume := book(scripture_volume_id) if scripture_volume_id != &"" else null
		return volume.scripture if volume else null

	## The resource that holds a piece of evidence: the book of a page, the artifact of
	## a view, or the Bible for a valid Scripture reference; &"" when nothing in this
	## library holds it.
	func evidence_resource(evidence_id: StringName) -> StringName:
		if ScriptureCorpus.is_reference(evidence_id):
			var corpus := scripture()
			return scripture_volume_id if corpus and corpus.resolve(evidence_id).is_valid() else &""
		if String(evidence_id).begins_with("view_"):
			return artifact_of_view(evidence_id)
		return book_of_page(evidence_id)

	func page(page_id: StringName) -> BookPage:
		var holder := book(book_of_page(page_id))
		return holder.pages[holder.index_of_page(page_id)] if holder else null

	## Available-or-not book IDs whose home storage is `storage`, in manifest order.
	## (Artifacts: artifacts_in_storage.)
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
		return book(resource_id) != null or map(resource_id) != null or artifact(resource_id) != null

	## Resources (books, maps, then artifacts) that are accessible at the start of a game.
	func default_resources() -> Array[StringName]:
		var ids: Array[StringName] = []
		for candidate in books:
			if candidate.unlocked_by_default:
				ids.append(candidate.id)
		for candidate in maps:
			if candidate.unlocked_by_default:
				ids.append(candidate.id)
		for candidate in artifacts:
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

	func _index_artifact(candidate: ArtifactData) -> void:
		for candidate_view in candidate.views:
			_view_artifacts[candidate_view.id] = candidate.id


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
	var succeeds: Variant = data.get("succeeds", [])
	if not succeeds is Array:
		errors.append("succeeds must be a list of library ids.")
	else:
		for raw: Variant in succeeds:
			if ContentChecks.is_stable_id(raw, "library") and StringName(raw) != result.library_id:
				result.succeeds.append(StringName(raw))
			else:
				errors.append("succeeds: %s is not another library's id." % ContentChecks.describe(raw))
	var book_entries := _entries(data, "books", "book", errors)
	var map_entries := _entries(data, "maps", "map", errors)
	var artifact_entries := _entries(data, "artifacts", "artifact", errors, true)
	var character_entries := _entries(data, "characters", "char", errors, true)
	var case_entries := _entries(data, "cases", "case", errors, true)
	var event_entries := _entries(data, "events", "event", errors, true)
	var desk_entry := _desk_entry(data, errors)
	result.errors.append_array(ContentChecks.prefixed(source, errors))

	if desk_entry:
		var loaded_desk := DeskLoader.load_file(desk_entry.path)
		if not loaded_desk.is_ok():
			result.errors.append_array(loaded_desk.errors)
		elif loaded_desk.desk.id != desk_entry.id:
			result.errors.append(_mismatch(source, "desk", desk_entry, loaded_desk.desk.id))
		else:
			result.desk = loaded_desk.desk

	for entry in book_entries:
		var loaded := BookLoader.load_file(entry.path)
		if not loaded.is_ok():
			result.errors.append_array(loaded.errors)
		elif loaded.book.id != entry.id:
			result.errors.append(_mismatch(source, "book", entry, loaded.book.id))
		elif not _check_drawer_home(result, loaded.book.source_path, loaded.book.drawer):
			pass
		elif loaded.book.is_scripture() and result.scripture_volume_id != &"":
			result.errors.append("%s: the library already has a Bible (%s); this build keeps one, so %s was not loaded." % [
				source, result.scripture_volume_id, loaded.book.id])
		elif _check_unique_pages(result, loaded.book):
			result.books.append(loaded.book)
			result._index_book(loaded.book)
			if loaded.book.is_scripture():
				result.scripture_volume_id = loaded.book.id
	_check_linked_scripture(result)
	for entry in map_entries:
		var loaded := MapLoader.load_file(entry.path)
		if not loaded.is_ok():
			result.errors.append_array(loaded.errors)
		elif loaded.map.id != entry.id:
			result.errors.append(_mismatch(source, "map", entry, loaded.map.id))
		else:
			result.maps.append(loaded.map)
	for entry in artifact_entries:
		var loaded := ArtifactLoader.load_file(entry.path)
		if not loaded.is_ok():
			result.errors.append_array(loaded.errors)
		elif loaded.artifact.id != entry.id:
			result.errors.append(_mismatch(source, "artifact", entry, loaded.artifact.id))
		elif not _check_drawer_home(result, loaded.artifact.source_path, loaded.artifact.drawer):
			pass
		elif _check_unique_views(result, loaded.artifact):
			result.artifacts.append(loaded.artifact)
			result._index_artifact(loaded.artifact)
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
	_check_drawer_unlocks(result, case_entries)
	_load_atlas(result, data, source)
	IntegratedContent.load_into(result, data, source)
	result.errors.append_array(ProgressionCheck.run(result))
	return result


## The optional `atlas` entry (Build 016): {"id": "atlas_…", "path": "res://….json"}.
## A discovery may unlock only a book, letter or artifact of this library that is not
## kept in a desk drawer (drawer contents are found by opening the drawer); a broken
## atlas is reported and not used, so the office still works without it.
static func _load_atlas(result: Result, data: Dictionary, source: String) -> void:
	var raw: Variant = data.get("atlas")
	if raw == null:
		return
	if not (raw is Dictionary and ContentChecks.is_stable_id(raw.get("id"), "atlas") and raw.get("path") is String
			and (raw["path"] as String).begins_with("res://")):
		result.errors.append("%s: atlas must be an {\"id\", \"path\"} object with a res:// path (found %s)." % [source, ContentChecks.describe(raw)])
		return
	var atlas := AtlasLoader.load_file(raw["path"])
	if atlas.id != StringName(raw["id"]) and atlas.id != &"":
		atlas.errors.append("%s: the library expects atlas %s, but %s declares %s." % [source, raw["id"], raw["path"], atlas.id])
	for found in atlas.discoveries():
		for item in found.effects.unlock_items:
			if not result.has_resource(item):
				atlas.errors.append("%s: discovery %s unlocks %s, which is not in this library." % [atlas.source_path, found.id, item])
			elif result.drawer_of(item) != &"":
				atlas.errors.append("%s: discovery %s unlocks %s, which is kept in a desk drawer and is found by opening it." % [atlas.source_path, found.id, item])
	result.errors.append_array(atlas.errors)
	if atlas.is_ok():
		result.atlas = atlas


## Builds a library from a single book file (the `--book=` playtesting override).
static func single_book(path: String) -> Result:
	var result := Result.new()
	result.library_id = &"library_single_book"
	var loaded := BookLoader.load_file(path)
	if loaded.is_ok():
		result.books.append(loaded.book)
		result._index_book(loaded.book)
		if loaded.book.is_scripture():
			result.scripture_volume_id = loaded.book.id
		result.errors.append_array(ProgressionCheck.run(result))
	else:
		result.errors = loaded.errors
	return result


## Builds a library from a single artifact file (the `--artifact=` override for
## iterating on one object's art and views in the real office). It is made available
## from the start whatever its file says, so it can be inspected at once.
static func single_artifact(path: String) -> Result:
	var result := Result.new()
	result.library_id = &"library_single_artifact"
	var loaded := ArtifactLoader.load_file(path)
	if loaded.is_ok():
		loaded.artifact.unlocked_by_default = true
		result.artifacts.append(loaded.artifact)
		result._index_artifact(loaded.artifact)
	else:
		result.errors = loaded.errors
	return result


class _Entry:
	extends RefCounted
	var id: StringName
	var path: String


## Validates one manifest list (`books`, `maps`, ...). Invalid entries are reported
## and skipped; valid ones are returned for loading. An `optional` list may be absent.
## Shared with IntegratedContent: a manifest list of {"id", "path"} entries.
static func entries_of(data: Dictionary, key: String, prefix: String, errors: PackedStringArray) -> Array[_Entry]:
	return _entries(data, key, prefix, errors, true)


## Shared with IntegratedContent: a single optional {"id", "path"} entry, or null.
static func single_entry(data: Dictionary, key: String, prefix: String, errors: PackedStringArray) -> _Entry:
	var raw: Variant = data.get(key)
	if raw == null:
		return null
	var valid: bool = raw is Dictionary and ContentChecks.check_id(raw.get("id"), prefix, key + ".id", errors)
	var path: Variant = raw.get("path") if raw is Dictionary else null
	if not (path is String and (path as String).begins_with("res://") and (path as String).ends_with(".json")):
		errors.append("%s must be an {\"id\", \"path\"} object with a res:// path to a .json file (found %s)." % [key, ContentChecks.describe(raw)])
		valid = false
	if not valid:
		return null
	var entry := _Entry.new()
	entry.id = StringName(raw["id"])
	entry.path = path
	return entry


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


## The optional `desk` entry: one {"id", "path"} object (a library has at most one desk).
static func _desk_entry(data: Dictionary, errors: PackedStringArray) -> _Entry:
	var raw: Variant = data.get("desk")
	if raw == null:
		return null
	var valid: bool = raw is Dictionary and ContentChecks.check_id(raw.get("id"), "desk", "desk.id", errors)
	var path: Variant = raw.get("path") if raw is Dictionary else null
	if not (path is String and (path as String).begins_with("res://") and (path as String).ends_with(".json")):
		errors.append("desk must be an {\"id\", \"path\"} object with a res:// path to a .json file (found %s)." % ContentChecks.describe(raw))
		valid = false
	if not valid:
		return null
	var entry := _Entry.new()
	entry.id = StringName(raw["id"])
	entry.path = path
	return entry


## A resource kept in a desk drawer must name a drawer of the library's desk.
static func _check_drawer_home(result: Result, source_path: String, drawer_id: StringName) -> bool:
	if drawer_id == &"" or (result.desk and result.desk.drawer(drawer_id) != null):
		return true
	result.errors.append("%s: drawer \"%s\" is not a drawer of %s, so it was not loaded." % [source_path, drawer_id,
		"this library's desk" if result.desk else "any desk (this library has none)"])
	return false


## A drawer's unlock predicate may only require cases that are in the library. A drawer
## whose predicate does not resolve stays locked, and the problem is reported.
static func _check_drawer_unlocks(result: Result, case_entries: Array[_Entry]) -> void:
	if result.desk == null:
		return
	var listed: Dictionary[StringName, bool] = {}
	for entry in case_entries:
		listed[entry.id] = true
	for drawer in result.desk.drawers:
		if drawer.unlock == null:
			continue
		for required in drawer.unlock.required_resolved_cases:
			if not listed.has(required):
				result.errors.append("%s: drawer \"%s\": unlock.required_resolved_cases: \"%s\" is not a case in this library; the drawer stays locked." % [
					result.desk.source_path, drawer.id, required])
				drawer.unlock = null
				break


static func _mismatch(source: String, kind: String, entry: _Entry, found: StringName) -> String:
	return "%s: the library lists %s \"%s\" at %s, but that file declares \"%s\"; it was not loaded." % [
		source, kind, entry.id, entry.path, found]


static func _check_unique_views(result: Result, candidate: ArtifactData) -> bool:
	var unique := true
	for candidate_view in candidate.views:
		var holder := result.artifact_of_view(candidate_view.id)
		if holder != &"":
			result.errors.append("%s: view \"%s\" is already a view of %s; view IDs identify evidence and must be unique across artifacts, so this artifact was not loaded." % [
				candidate.source_path, candidate_view.id, holder])
			unique = false
	return unique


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
			for evidence_id in solution.required_evidence:
				_check_evidence_reference(result, evidence_id, where + ": evidence", problems)
			if not inquiry.needs_location():
				continue
			var solution_map := result.map(solution.map_id)
			if solution_map == null:
				problems.append("%s: map \"%s\" is not in this library." % [where, solution.map_id])
			elif solution_map.pin(solution.pin_id) == null:
				problems.append("%s: map \"%s\" has no pin \"%s\"." % [where, solution.map_id, solution.pin_id])
		for evidence_id in inquiry.competing_evidence:
			_check_evidence_reference(result, evidence_id, "validation.competing_evidence", problems)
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


## A page must be a page of a loaded book, a view a view of a loaded artifact, and a
## Scripture passage a readable passage of the library's Bible.
static func _check_evidence_reference(result: Result, evidence_id: StringName, where: String, problems: PackedStringArray) -> void:
	if ScriptureCorpus.is_reference(evidence_id):
		_check_required_passage(result, evidence_id, where.trim_suffix(": evidence"), problems)
	elif String(evidence_id).begins_with("view_"):
		if result.artifact_of_view(evidence_id) == &"":
			problems.append("%s view \"%s\" is not a view of any artifact in this library." % [where, evidence_id])
	elif result.book_of_page(evidence_id) == &"":
		problems.append("%s page \"%s\" is not a page of any book in this library." % [where, evidence_id])


## A required Scripture passage must be in the library's Bible, and every verse of it
## must have text: a verse the edition omits cannot be read, so it cannot be required.
static func _check_required_passage(result: Result, reference: StringName, where: String, problems: PackedStringArray) -> void:
	var corpus := result.scripture()
	if corpus == null:
		problems.append("%s: evidence \"%s\" is Scripture, but this library has no Bible (a scripture_volume book)." % [where, reference])
		return
	var passage := corpus.resolve(reference)
	if not passage.is_valid():
		problems.append("%s: evidence %s" % [where, passage.problem])
		return
	for verse in range(passage.first, passage.last + 1):
		if passage.verse_data(verse).get("omitted") == true:
			problems.append("%s: evidence \"%s\" includes %s %d:%d, which this edition omits from its text." % [
				where, reference, passage.book.chapter_label, passage.chapter, verse])


## Pages may cite Scripture (linked_scripture). With a Bible in the library, each
## citation must be a passage of its edition.
static func _check_linked_scripture(result: Result) -> void:
	var corpus := result.scripture()
	if corpus == null:
		return
	for candidate in result.books:
		for book_page in candidate.pages:
			for reference in book_page.linked_scripture:
				var passage := corpus.resolve(reference)
				if not passage.is_valid():
					result.errors.append("%s: page \"%s\": linked_scripture %s" % [candidate.source_path, book_page.id, passage.problem])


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
	_check_deliveries(result, event, problems)
	if problems.is_empty():
		result.events.append(event)
	else:
		problems.append("This event was not loaded.")
		result.errors.append_array(ContentChecks.prefixed(event.source_path, problems))


## Packages (Build 014): each holds books, letters or artifacts kept on the shelf, in the
## tray or in the cabinet (never a drawer's, nor one available from the start); a letter
## is one correspondence item; no package ID or content is shared with an event loaded
## before.
static func _check_deliveries(result: Result, event: EventData, problems: PackedStringArray) -> void:
	var earlier := result.deliveries()
	for delivery in event.deliveries:
		for other in earlier:
			if other.id == delivery.id:
				problems.append("deliveries: \"%s\" is already a package of %s." % [delivery.id, other.event_id])
		for item in delivery.contents:
			var book := result.book(item)
			var artifact := result.artifact(item)
			if book == null and artifact == null:
				problems.append("deliveries: \"%s\" in %s is not a book, letter or artifact." % [item, delivery.id])
				continue
			if (book.unlocked_by_default if book else artifact.unlocked_by_default):
				problems.append("deliveries: \"%s\" in %s is available from the start; it cannot arrive by post." % [item, delivery.id])
			if delivery.kind == DeliveryData.KIND_LETTER and (book == null or not book.is_correspondence()):
				problems.append("deliveries: %s is a letter, so it must hold one item kept in the correspondence tray." % delivery.id)
			for other in earlier:
				if other.contents.has(item):
					problems.append("deliveries: \"%s\" already arrives in %s." % [item, other.id])


static func _check_effect_references(result: Result, effects: Effects, label: String,
		listed_cases: Dictionary[StringName, bool], problems: PackedStringArray) -> void:
	for item in effects.unlock_items:
		if not result.has_resource(item):
			problems.append("%s.unlock_items: \"%s\" is not a book, map or artifact in this library." % [label, item])
		elif result.drawer_of(item) != &"":
			problems.append("%s.unlock_items: \"%s\" is kept in a desk drawer and is found by opening it; an effect cannot unlock it." % [label, item])
	for case_id in effects.unlock_cases:
		if not listed_cases.has(case_id):
			problems.append("%s.unlock_cases: \"%s\" is not a case in this library." % [label, case_id])
