class_name IntegratedContent
extends RefCounted
## Loads the library manifest entries of the systems that joined the one game in
## Build 029 (docs/schema.md §10, docs/architecture.md §12) and checks every reference
## between them and the rest of the library. Each entry is optional:
##
##   "calls":          [{"id": "call_…",      "path": "res://….json"}]   telephone
##   "encounters":     [{"id": "encounter_…", "path": …}]                door and place conversations
##   "interludes":     [{"id": "interlude_…", "path": …}]                illustrated interludes
##   "town":           {"id": "townmap_…",    "path": …}                 the town plan
##   "correspondence": {"id": "corr_…",       "path": …}                 letters the player writes
##   "weather":        {"id": "weather_…",    "path": …}                 authored weather
##   "story":          {"id": "story_…",      "path": …}                 chapters and occurrences
##
## As everywhere in the library, a file with a broken reference is reported and not
## used (a call naming a missing character is never offered; an occurrence whose
## encounter is missing would never be presented, so the story is not loaded), and
## problems with one entry never stop the others.

const KEYS: PackedStringArray = ["calls", "encounters", "interludes", "town", "correspondence", "weather", "story"]


static func load_into(result: LibraryLoader.Result, data: Dictionary, source: String) -> void:
	var errors: PackedStringArray = []
	var call_entries := LibraryLoader.entries_of(data, "calls", "call", errors)
	var encounter_entries := LibraryLoader.entries_of(data, "encounters", "encounter", errors)
	var interlude_entries := LibraryLoader.entries_of(data, "interludes", "interlude", errors)
	var town_entry := LibraryLoader.single_entry(data, "town", "townmap", errors)
	var correspondence_entry := LibraryLoader.single_entry(data, "correspondence", "corr", errors)
	var weather_entry := LibraryLoader.single_entry(data, "weather", "weather", errors)
	var story_entry := LibraryLoader.single_entry(data, "story", "story", errors)
	result.errors.append_array(ContentChecks.prefixed(source, errors))
	var listed_cases: Dictionary[StringName, bool] = {}
	for inquiry in result.cases:
		listed_cases[inquiry.id] = true

	for entry in call_entries:
		var loaded := TelephoneCallLoader.load_file(entry.path, result)
		if not loaded.is_ok():
			result.errors.append_array(loaded.errors)
		elif loaded.call_data.id != entry.id:
			result.errors.append(_mismatch(source, "call", entry.id, entry.path, loaded.call_data.id))
		else:
			var problems: PackedStringArray = []
			_check_conversation_effects(result, loaded.call_data.effects, loaded.call_data.outcome_effects, listed_cases, problems)
			if loaded.call_data.character_id == &"" and loaded.call_data.direction == TelephoneCallData.DIRECTION_OUTGOING:
				problems.append("an outgoing call must name the character_id it is made to.")
			_keep(result, result.calls, loaded.call_data, loaded.call_data.source_path, problems)

	var people := result.people()
	for entry in encounter_entries:
		var loaded := EncounterLoader.load_file(entry.path, people)
		if not loaded.is_ok():
			result.errors.append_array(loaded.errors)
		elif loaded.encounter.id != entry.id:
			result.errors.append(_mismatch(source, "encounter", entry.id, entry.path, loaded.encounter.id))
		else:
			var problems: PackedStringArray = []
			_check_conversation_effects(result, loaded.encounter.effects, loaded.encounter.outcome_effects, listed_cases, problems)
			_keep(result, result.encounters, loaded.encounter, loaded.encounter.source_path, problems)

	# A person at a place may be spoken with: their conversation must be loaded and
	# presented at a place. A broken reference leaves them silent (passages only).
	if result.atlas != null:
		for location in result.atlas.locations:
			for view in location.viewpoints:
				for feature in view.features:
					if feature.encounter == &"":
						continue
					var found := result.encounter(feature.encounter)
					if found == null or found.presentation != EncounterData.PRESENTATION_PLACE:
						result.errors.append("%s: %s speaks through encounter %s, which is not a place conversation in this library." % [
							location.source_path, feature.id, feature.encounter])
						feature.encounter = &""

	for entry in interlude_entries:
		var loaded := InterludeLoader.load_file(entry.path)
		if not loaded.is_ok():
			result.errors.append_array(loaded.errors)
		elif loaded.sequence.id != entry.id:
			result.errors.append(_mismatch(source, "interlude", entry.id, entry.path, loaded.sequence.id))
		else:
			result.interludes.append(loaded.sequence)

	if town_entry != null:
		_load_town(result, town_entry, source)
	if correspondence_entry != null:
		_load_correspondence(result, correspondence_entry, source, listed_cases)
	if weather_entry != null:
		var weather := WeatherBook.load_file(weather_entry.path)
		if weather.is_ok() and weather.id != weather_entry.id:
			weather.errors.append(_mismatch(source, "weather", weather_entry.id, weather_entry.path, weather.id))
		for rule in weather.rules:
			for place in rule.places:
				if not _is_place(result, place):
					weather.errors.append("%s: rule %s names place %s, which is not the office or a place of the atlas." % [weather.source_path, rule.id, place])
		result.errors.append_array(weather.errors)
		if weather.is_ok():
			result.weather = weather
	if story_entry != null:
		_load_story(result, story_entry, source, listed_cases)


## Places a predicate or a rule may name: the office and the atlas's locations.
static func _is_place(result: LibraryLoader.Result, place: StringName) -> bool:
	return place == AtlasLoader.HOME_ID or (result.atlas != null and result.atlas.location(place) != null)


static func _keep(result: LibraryLoader.Result, into: Array, item: Variant, path: String, problems: PackedStringArray) -> void:
	if problems.is_empty():
		into.append(item)
	else:
		problems.append("It was not loaded.")
		result.errors.append_array(ContentChecks.prefixed(path, problems))


static func _mismatch(source: String, kind: String, expected: StringName, path: String, found: StringName) -> String:
	return "%s: the library lists %s \"%s\" at %s, but that file declares \"%s\"; it was not loaded." % [
		source, kind, expected, path, found]


static func _check_conversation_effects(result: LibraryLoader.Result, common: Effects, by_outcome: Dictionary[StringName, Effects],
		listed_cases: Dictionary[StringName, bool], problems: PackedStringArray) -> void:
	LibraryLoader._check_effect_references(result, common, "effects", listed_cases, problems)
	for outcome in by_outcome:
		LibraryLoader._check_effect_references(result, by_outcome[outcome], "outcome_effects.%s" % outcome, listed_cases, problems)


## Every predicate's references: cases in the library, places of the atlas.
static func check_predicate(result: LibraryLoader.Result, predicate: Availability, label: String,
		listed_cases: Dictionary[StringName, bool], problems: PackedStringArray) -> void:
	if predicate == null:
		return
	var refs := predicate.references()
	for case_id: StringName in refs["case"]:
		if not listed_cases.has(case_id):
			problems.append("%s names inquiry %s, which is not a case in this library." % [label, case_id])
	for place: StringName in refs["place"]:
		if not _is_place(result, place):
			problems.append("%s names place %s, which is not the office or a place of the atlas." % [label, place])
	if result.story == null and (not (refs["chapter"] as Array).is_empty() or not (refs["occurrence"] as Array).is_empty()):
		# Chapters and occurrences are checked by the story's own validator; elsewhere
		# they can only be checked once the story is loaded (see _load_story).
		pass


## A package that is not an event's: its contents are library books, letters or
## artifacts that are not available from the start and are not kept in a drawer, and
## no other package brings them.
static func check_package(result: LibraryLoader.Result, delivery: DeliveryData, problems: PackedStringArray) -> void:
	for other in result.deliveries():
		if other == delivery:
			continue
		if other.id == delivery.id:
			problems.append("delivery %s is already a package of %s." % [delivery.id, other.source_id])
		for item in delivery.contents:
			if other.contents.has(item):
				problems.append("%s in %s already arrives in %s." % [item, delivery.id, other.id])
	for item in delivery.contents:
		var book := result.book(item)
		var artifact := result.artifact(item)
		if book == null and artifact == null:
			problems.append("%s in %s is not a book, letter or artifact of this library." % [item, delivery.id])
			continue
		if book.unlocked_by_default if book else artifact.unlocked_by_default:
			problems.append("%s in %s is available from the start; it cannot arrive by post." % [item, delivery.id])
		if result.drawer_of(item) != &"":
			problems.append("%s in %s is kept in a desk drawer; it is found by opening the drawer." % [item, delivery.id])
		if delivery.kind == DeliveryData.KIND_LETTER and (book == null or not book.is_correspondence()):
			problems.append("%s is a letter, so it must hold one item kept in the correspondence tray." % delivery.id)


static func _load_town(result: LibraryLoader.Result, entry: Variant, source: String) -> void:
	var errors: PackedStringArray = []
	var raw: Variant = ContentChecks.load_json_object(entry.path, errors, "Town map")
	if raw == null:
		result.errors.append_array(errors)
		return
	var town := TownLoader.parse_map(raw, entry.path, errors)
	var problems: PackedStringArray = []
	if town.id != entry.id:
		problems.append("the library lists town \"%s\", but this file declares \"%s\"." % [entry.id, town.id])
	if result.atlas == null:
		problems.append("a town plan needs the library's atlas: its places are where the plan leads.")
	for place in town.places:
		if place.destination == TownMap.HOME_DESTINATION:
			continue
		if not ContentChecks.is_stable_id(String(place.destination), "loc") or not _is_place(result, place.destination):
			problems.append("place %s leads to %s, which is not a place of the atlas." % [place.id, place.destination])
	for source_item in town.sources:
		if source_item.obtained_when == null:
			problems.append("source %s has no obtained_when, so nothing in the game can hand it over." % source_item.id)
	TownLoader.check_reachability(town, null, problems)
	errors.append_array(ContentChecks.prefixed(entry.path, problems))
	result.errors.append_array(errors)
	if errors.is_empty():
		result.town = town


static func _load_correspondence(result: LibraryLoader.Result, entry: Variant, source: String,
		listed_cases: Dictionary[StringName, bool]) -> void:
	var book := CorrespondenceBook.load_file(entry.path)
	if not book.is_ok():
		result.errors.append_array(book.errors)
		return
	var problems: PackedStringArray = []
	if book.id != &"" and book.id != entry.id:
		problems.append("the library lists correspondence \"%s\", but this file declares \"%s\"." % [entry.id, book.id])
	for recipient in book.recipients:
		check_predicate(result, recipient.known_when, "recipient %s known_when" % recipient.id, listed_cases, problems)
	for request in book.requests:
		check_predicate(result, request.eligible_when, "request %s eligible_when" % request.id, listed_cases, problems)
		LibraryLoader._check_effect_references(result, request.reply.effects, "request %s reply.effects" % request.id, listed_cases, problems)
	# Packages are checked once the book is in place, against every other package.
	result.correspondence = book
	for delivery in book.deliveries():
		check_package(result, delivery, problems)
	if not problems.is_empty():
		result.correspondence = null
		problems.append("The correspondence was not loaded.")
		result.errors.append_array(ContentChecks.prefixed(entry.path, problems))


static func _load_story(result: LibraryLoader.Result, entry: Variant, source: String,
		listed_cases: Dictionary[StringName, bool]) -> void:
	var loaded := StoryBook.load_file(entry.path)
	if not loaded.is_ok():
		result.errors.append_array(loaded.errors)
		return
	var book := loaded.book
	var problems: PackedStringArray = []
	if book.id != entry.id:
		problems.append("the library lists story \"%s\", but this file declares \"%s\"." % [entry.id, book.id])
	if not book.known_cases.is_empty():
		problems.append("known_cases is for the story workshop only; in a library the inquiries are the library's cases.")
	var settable := settable_flags(result)
	var case_ids: Array[StringName] = []
	for inquiry in result.cases:
		case_ids.append(inquiry.id)
	var items: Array[StringName] = []
	for candidate in result.books:
		items.append(candidate.id)
	for candidate in result.maps:
		items.append(candidate.id)
	for candidate in result.artifacts:
		items.append(candidate.id)
	# A story flag set only by the story itself is the validator's to find.
	var report := StoryValidator.validate(book, case_ids, items, {}, true, settable)
	for line in report.errors:
		problems.append("%s: %s" % [line["code"], line["message"]])
	for chapter in book.chapters:
		for label_condition: Array in [["entrance", chapter.entrance], ["exit", chapter.exit]]:
			check_predicate(result, label_condition[1], "chapter %s %s" % [chapter.id, label_condition[0]], listed_cases, problems)
		LibraryLoader._check_effect_references(result, chapter.on_enter, "chapter %s on_enter" % chapter.id, listed_cases, problems)
	for occurrence in book.occurrences:
		var where := "occurrence %s" % occurrence.id
		check_predicate(result, occurrence.condition, where, listed_cases, problems)
		LibraryLoader._check_effect_references(result, occurrence.effects, where + " effects", listed_cases, problems)
		if occurrence.encounter != &"":
			var found := result.encounter(occurrence.encounter)
			if found == null:
				problems.append("%s plays encounter %s, which is not in this library." % [where, occurrence.encounter])
			elif found.presentation != EncounterData.PRESENTATION_DOOR:
				problems.append("%s is a knock, but encounter %s is presented at a place, not at the door." % [where, occurrence.encounter])
		if occurrence.call != &"":
			var call := result.call_data(occurrence.call)
			if call == null:
				problems.append("%s rings with call %s, which is not in this library." % [where, occurrence.call])
			elif call.direction != TelephoneCallData.DIRECTION_INCOMING:
				problems.append("%s rings with call %s, which is an outgoing call." % [where, occurrence.call])
		if occurrence.interlude != &"" and result.interlude(occurrence.interlude) == null:
			problems.append("%s plays interlude %s, which is not in this library." % [where, occurrence.interlude])
	result.story = book
	for occurrence in book.occurrences:
		if occurrence.delivery != null:
			check_package(result, occurrence.delivery, problems)
	if not problems.is_empty():
		result.story = null
		problems.append("The story was not loaded.")
		result.errors.append_array(ContentChecks.prefixed(entry.path, problems))


## Every flag some part of the library (other than the story) can set, flag -> [values].
static func settable_flags(result: LibraryLoader.Result) -> Dictionary:
	var out := {}
	for inquiry in result.cases:
		inquiry.effects.add_settable(out)
	for event in result.events:
		event.effects.add_settable(out)
	if result.atlas != null:
		for found in result.atlas.discoveries():
			found.effects.add_settable(out)
	for call in result.calls:
		call.effects.add_settable(out)
		for outcome in call.outcome_effects:
			call.outcome_effects[outcome].add_settable(out)
	for encounter in result.encounters:
		encounter.effects.add_settable(out)
		for outcome in encounter.outcome_effects:
			encounter.outcome_effects[outcome].add_settable(out)
	if result.correspondence != null:
		for request in result.correspondence.requests:
			request.reply.effects.add_settable(out)
	return out
