class_name EncounterLoader
extends RefCounted
## Parses and validates encounter JSON (docs/encounters.md, schema_version 1).
##
## Every problem in a file is reported at once, and an encounter with any error is
## never returned, so a host never starts a conversation that would break halfway:
## an unknown beat, an unreachable beat, a loop with no way out, an action with no
## label, information that is never given, an unknown person or an attempt to give
## the intern a line are all found when the content loads.

const TOP_LEVEL_KEYS: PackedStringArray = [
	"schema_version", "id", "title", "person", "presentation", "stranger_label", "allow_step_away",
	"repeatable", "beats", "revisit", "information", "provenance", "tags", "effects", "outcome_effects",
]
const BEAT_KEYS: PackedStringArray = ["id", "speaker", "text", "discloses_name", "next", "end", "choices", "gives"]
const CHOICE_KEYS: PackedStringArray = ["label", "next", "outcome", "requires"]
const INFORMATION_KEYS: PackedStringArray = ["kind", "summary", "subject", "origin", "detail", "certainty"]
const PRESENTATIONS: PackedStringArray = ["door", "place"]
const SPEAKERS: PackedStringArray = ["person", "narration"]
const INFORMATION_KINDS: PackedStringArray = ["fact", "direction"]
const CERTAINTIES: PackedStringArray = ["hearsay", "firsthand"]
## Speakers refused with an explanation: the protagonist does not speak.
const INTERN_SPEAKERS: PackedStringArray = ["intern", "player", "protagonist", "you"]
const MAX_BEATS := 40
const MAX_TEXT_LENGTH := 900
const MAX_LABEL_LENGTH := 80
const MAX_CHOICE_LENGTH := 48
## The implicit outcome of a beat that ends the conversation without naming one.
const DEFAULT_OUTCOME := &"finished"


class Result:
	extends RefCounted
	var encounter: EncounterData
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return encounter != null and errors.is_empty()


class DirectoryResult:
	extends RefCounted
	var encounters: Dictionary[StringName, EncounterData] = {}
	var errors: PackedStringArray = []


## `people`, when given, are the characters a host can present; an encounter naming
## anyone else is refused.
static func load_file(path: String, people: Dictionary = {}) -> Result:
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(path, errors, "Encounter")
	if data == null:
		var failed := Result.new()
		failed.errors = errors
		return failed
	return parse_dictionary(data, path, people)


static func parse_text(text: String, source: String, people: Dictionary = {}) -> Result:
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.parse_json_object(text, source, errors)
	if data == null:
		var failed := Result.new()
		failed.errors = errors
		return failed
	return parse_dictionary(data, source, people)


static func load_directory(directory: String, people: Dictionary = {}) -> DirectoryResult:
	var result := DirectoryResult.new()
	if not DirAccess.dir_exists_absolute(directory):
		result.errors.append("Encounter folder not found: %s" % directory)
		return result
	var files := Array(DirAccess.get_files_at(directory))
	files.sort()
	for file: String in files:
		if not file.ends_with(".json"):
			continue
		var loaded := load_file(directory.path_join(file), people)
		if not loaded.is_ok():
			result.errors.append_array(loaded.errors)
		elif result.encounters.has(loaded.encounter.id):
			result.errors.append("%s: duplicate encounter id %s (also in %s)." % [
				loaded.encounter.source_path, loaded.encounter.id,
				result.encounters[loaded.encounter.id].source_path])
		else:
			result.encounters[loaded.encounter.id] = loaded.encounter
	return result


static func parse_dictionary(data: Dictionary, source: String, people: Dictionary = {}) -> Result:
	var errors: PackedStringArray = []
	var encounter := EncounterData.new()
	encounter.source_path = source
	ContentChecks.check_schema_version(data, errors)
	ContentChecks.check_known_keys(data, TOP_LEVEL_KEYS, "", errors)
	if ContentChecks.check_id(data.get("id"), "encounter", "id", errors):
		encounter.id = StringName(data["id"])
	if ContentChecks.is_non_empty_string(data.get("title")) and (data["title"] as String).length() <= MAX_LABEL_LENGTH:
		encounter.title = (data["title"] as String).strip_edges()
	else:
		errors.append("title must be a non-empty string of at most %d characters (diagnostics and assistive technology)." % MAX_LABEL_LENGTH)
	if ContentChecks.check_id(data.get("person"), "char", "person", errors):
		encounter.person = StringName(data["person"])
		if not people.is_empty() and not people.has(encounter.person):
			errors.append("person %s is not a known character." % encounter.person)
	ContentChecks.check_optional(data, "provenance", TYPE_DICTIONARY, errors)
	ContentChecks.check_string_array(data.get("tags"), "tags", errors)
	if data.has("presentation"):
		if data["presentation"] is String and PRESENTATIONS.has(data["presentation"]):
			encounter.presentation = StringName(data["presentation"])
		else:
			errors.append("presentation must be one of %s (found %s)." % [", ".join(PRESENTATIONS), ContentChecks.describe(data["presentation"])])
	if data.has("stranger_label"):
		if ContentChecks.is_non_empty_string(data["stranger_label"]) and (data["stranger_label"] as String).length() <= MAX_LABEL_LENGTH:
			encounter.stranger_label = (data["stranger_label"] as String).strip_edges()
		else:
			errors.append("stranger_label must be a non-empty string of at most %d characters." % MAX_LABEL_LENGTH)
	var conversation := Effects.parse_conversation(data, "", errors)
	encounter.effects = conversation[0]
	encounter.outcome_effects = conversation[1]
	encounter.allow_step_away = _bool(data, "allow_step_away", true, errors)
	encounter.repeatable = _bool(data, "repeatable", false, errors)

	_parse_information(data.get("information"), encounter, errors)
	var seen := {}
	encounter.beats = _parse_beats(data.get("beats"), "beats", encounter, seen, errors, true)
	if data.has("revisit"):
		encounter.revisit = _parse_beats(data["revisit"], "revisit", encounter, seen, errors, true)
		if not encounter.repeatable:
			errors.append("revisit is only used by a repeatable encounter; set repeatable to true or remove it.")
	elif encounter.repeatable:
		errors.append("a repeatable encounter needs revisit beats (a second meeting never replays the first).")
	if errors.is_empty():
		_check_graph(encounter, encounter.beats, "beats", errors)
		_check_graph(encounter, encounter.revisit, "revisit", errors)
		_check_disclosure(encounter, errors)
		var given := {}
		for b in encounter.beats + encounter.revisit:
			for info_id in b.gives:
				given[info_id] = true
		for info_id: StringName in encounter.information:
			if not given.has(info_id):
				errors.append("information %s is never given by any beat." % info_id)
		for b in encounter.revisit:
			if not b.gives.is_empty():
				errors.append("revisit.%s gives information; a second meeting never hands anything over again." % b.id)

	var result := Result.new()
	if errors.is_empty():
		result.encounter = encounter
	else:
		result.errors = ContentChecks.prefixed(source, errors)
	return result


static func _parse_information(raw: Variant, encounter: EncounterData, errors: PackedStringArray) -> void:
	if raw == null:
		return
	if not raw is Dictionary:
		errors.append("information must be an object of info_ id -> {kind, summary, ...}.")
		return
	for key: Variant in raw:
		var label := "information.%s" % key
		if not ContentChecks.is_stable_id(key, "info"):
			errors.append("%s: the key must be an info_ snake_case id." % label)
			continue
		var entry: Variant = raw[key]
		if not entry is Dictionary:
			errors.append("%s must be an object." % label)
			continue
		ContentChecks.check_known_keys(entry, INFORMATION_KEYS, label + ".", errors)
		var info := EncounterData.Information.new()
		info.id = StringName(key)
		var kind: Variant = entry.get("kind", "fact")
		if kind is String and INFORMATION_KINDS.has(kind):
			info.kind = StringName(kind)
		else:
			errors.append("%s.kind must be one of %s (found %s)." % [label, ", ".join(INFORMATION_KINDS), ContentChecks.describe(kind)])
		if ContentChecks.is_non_empty_string(entry.get("summary")) and (entry["summary"] as String).length() <= MAX_TEXT_LENGTH:
			info.summary = (entry["summary"] as String).strip_edges()
		else:
			errors.append("%s.summary must be a non-empty string." % label)
		for field: String in ["subject", "origin", "detail"]:
			var value: Variant = entry.get(field)
			if value == null:
				continue
			if not value is String:
				errors.append("%s.%s must be a string." % [label, field])
			else:
				info.set(field, (value as String).strip_edges())
		var certainty: Variant = entry.get("certainty", "hearsay")
		if certainty is String and CERTAINTIES.has(certainty):
			info.certainty = StringName(certainty)
		else:
			errors.append("%s.certainty must be one of %s." % [label, ", ".join(CERTAINTIES)])
		if info.kind == &"direction":
			if not ContentChecks.is_snake_case(entry.get("subject")):
				errors.append("%s.subject must name the place the direction is about (a snake_case host id)." % label)
			if info.detail.is_empty():
				errors.append("%s.detail must say how the way is told (a direction is not a solved position)." % label)
		elif entry.has("subject") or entry.has("origin") or entry.has("detail"):
			errors.append("%s: subject, origin and detail belong to a direction." % label)
		encounter.information[info.id] = info


static func _parse_beats(raw: Variant, label: String, encounter: EncounterData, seen: Dictionary,
		errors: PackedStringArray, required: bool) -> Array[EncounterData.Beat]:
	var out: Array[EncounterData.Beat] = []
	if not raw is Array or (raw as Array).is_empty():
		if required:
			errors.append("%s must be a non-empty array." % label)
		return out
	if (raw as Array).size() > MAX_BEATS:
		errors.append("%s has %d entries; at most %d are supported." % [label, (raw as Array).size(), MAX_BEATS])
		return out
	for i in (raw as Array).size():
		var beat_label := "%s[%d]" % [label, i]
		var entry: Variant = raw[i]
		if entry is Dictionary and entry.get("id") is String:
			if seen.has(entry["id"]):
				errors.append("%s.id %s is used twice." % [beat_label, entry["id"]])
			seen[entry["id"]] = true
		var beat := _parse_beat(entry, beat_label, encounter, errors)
		if beat != null:
			out.append(beat)
	return out


static func _parse_beat(raw: Variant, label: String, encounter: EncounterData, errors: PackedStringArray) -> EncounterData.Beat:
	if not raw is Dictionary:
		errors.append("%s must be an object." % label)
		return null
	var data: Dictionary = raw
	var before := errors.size()
	var beat := EncounterData.Beat.new()
	ContentChecks.check_known_keys(data, BEAT_KEYS, label + ".", errors)
	if ContentChecks.is_snake_case(data.get("id")):
		beat.id = StringName(data["id"])
	else:
		errors.append("%s.id must be a lowercase snake_case string (found %s)." % [label, ContentChecks.describe(data.get("id"))])
	var speaker: Variant = data.get("speaker", "person")
	if speaker is String and SPEAKERS.has(speaker):
		beat.speaker = StringName(speaker)
	elif speaker is String and INTERN_SPEAKERS.has((speaker as String).to_lower()):
		errors.append("%s.speaker %s: the intern does not speak; offer an action in choices instead." % [label, speaker])
	else:
		errors.append("%s.speaker must be one of %s (found %s)." % [label, ", ".join(SPEAKERS), ContentChecks.describe(speaker)])
	if ContentChecks.is_non_empty_string(data.get("text")):
		beat.text = (data["text"] as String).strip_edges()
		if beat.text.length() > MAX_TEXT_LENGTH:
			errors.append("%s.text has %d characters; at most %d are supported." % [label, beat.text.length(), MAX_TEXT_LENGTH])
	else:
		errors.append("%s.text must be a non-empty string." % label)
	beat.discloses_name = _bool(data, "discloses_name", false, errors, label + ".")
	for key: String in ["next", "end"]:
		if data.has(key):
			if ContentChecks.is_snake_case(data[key]):
				beat.set(key, StringName(data[key]))
			else:
				errors.append("%s.%s must be a snake_case %s." % [label, key, "beat id" if key == "next" else "outcome"])
	if beat.end == EncounterData.OUTCOME_DEFERRED:
		errors.append("%s.end cannot be deferred; deferring is an explicit action (a choice)." % label)
	if beat.next != &"" and beat.end != &"":
		errors.append("%s has both next and end; a beat either continues or ends." % label)
	if data.has("choices"):
		var raw_choices: Variant = data["choices"]
		if not raw_choices is Array or (raw_choices as Array).is_empty() or (raw_choices as Array).size() > EncounterData.MAX_CHOICES:
			errors.append("%s.choices must hold 1 to %d actions." % [label, EncounterData.MAX_CHOICES])
		else:
			if beat.next != &"" or beat.end != &"":
				errors.append("%s has choices and next/end; the actions decide what follows." % label)
			for c in (raw_choices as Array).size():
				var choice := _parse_choice(raw_choices[c], "%s.choices[%d]" % [label, c], errors)
				if choice != null:
					beat.choices.append(choice)
	if data.has("gives"):
		if ContentChecks.check_string_array(data["gives"], label + ".gives", errors):
			for info_id: String in data["gives"]:
				if not encounter.information.has(StringName(info_id)):
					errors.append("%s.gives %s is not in information." % [label, info_id])
				else:
					beat.gives.append(StringName(info_id))
	return beat if errors.size() == before else null


static func _parse_choice(raw: Variant, label: String, errors: PackedStringArray) -> EncounterData.Choice:
	if not raw is Dictionary:
		errors.append("%s must be an object." % label)
		return null
	var before := errors.size()
	var choice := EncounterData.Choice.new()
	ContentChecks.check_known_keys(raw, CHOICE_KEYS, label + ".", errors)
	if ContentChecks.is_non_empty_string(raw.get("label")) and (raw["label"] as String).length() <= MAX_CHOICE_LENGTH:
		choice.label = (raw["label"] as String).strip_edges()
	else:
		errors.append("%s.label must be a non-empty action of at most %d characters." % [label, MAX_CHOICE_LENGTH])
	for key: String in ["next", "outcome"]:
		if raw.has(key):
			if ContentChecks.is_snake_case(raw[key]):
				choice.set(key, StringName(raw[key]))
			else:
				errors.append("%s.%s must be snake_case." % [label, key])
	if (choice.next == &"") == (choice.outcome == &""):
		errors.append("%s needs exactly one of next (a beat) or outcome (ends the encounter)." % label)
	if raw.has("requires") and ContentChecks.check_string_array(raw["requires"], label + ".requires", errors):
		choice.requires = PackedStringArray(raw["requires"])
	return choice if errors.size() == before else null


## Every next and choice leads to a beat of the same list; every beat is reachable
## from the first; every reachable beat can still reach an end (no endless loop).
static func _check_graph(encounter: EncounterData, list: Array[EncounterData.Beat], label: String, errors: PackedStringArray) -> void:
	if list.is_empty():
		return
	var ids := {}
	for b in list:
		ids[b.id] = b
	var edges := {}
	var ends := {}
	for b in list:
		var targets: Array[StringName] = []
		if b.has_choices():
			for choice in b.choices:
				if choice.next != &"":
					targets.append(choice.next)
				else:
					ends[b.id] = true
		else:
			var after := encounter.following(b)
			if after == &"":
				ends[b.id] = true
			else:
				targets.append(after)
		for target in targets:
			if not ids.has(target):
				errors.append("%s.%s leads to unknown beat %s." % [label, b.id, target])
		edges[b.id] = targets
	if not errors.is_empty():
		return
	var reached := {list[0].id: true}
	var frontier: Array[StringName] = [list[0].id]
	while not frontier.is_empty():
		for target: StringName in edges[frontier.pop_back()]:
			if not reached.has(target):
				reached[target] = true
				frontier.append(target)
	for b in list:
		if not reached.has(b.id):
			errors.append("%s.%s can never be reached." % [label, b.id])
	var can_end := ends.duplicate()
	var changed := true
	while changed:
		changed = false
		for b in list:
			if can_end.has(b.id):
				continue
			for target: StringName in edges[b.id]:
				if can_end.has(target):
					can_end[b.id] = true
					changed = true
					break
	for b in list:
		if reached.has(b.id) and not can_end.has(b.id):
			errors.append("%s.%s is in a loop that never ends the conversation." % [label, b.id])


## A stranger must be named by some beat before the person is credited by name.
static func _check_disclosure(encounter: EncounterData, errors: PackedStringArray) -> void:
	if encounter.stranger_label.is_empty():
		return
	for b in encounter.beats:
		if b.discloses_name:
			return
	errors.append("stranger_label is set but no beat has discloses_name; the person would never be named (remove stranger_label if that is intended).")


static func _bool(data: Dictionary, key: String, fallback: bool, errors: PackedStringArray, label := "") -> bool:
	if not data.has(key):
		return fallback
	if not data[key] is bool:
		errors.append("%s%s must be true or false." % [label, key])
		return fallback
	return data[key]
