class_name TelephoneCallLoader
extends RefCounted
## Parses and validates authored telephone conversations from JSON (Build 019).
## Pure validation: no scene tree or session mutation.

const SUPPORTED_SCHEMA_VERSION := 1
const VALID_DIRECTIONS: PackedStringArray = ["incoming", "outgoing"]
const VALID_TIMES: PackedStringArray = ["any", "day", "night"]
const VALID_SPEAKERS: PackedStringArray = ["caller", "operator", "note"]


class Result:
	extends RefCounted
	var call_data: TelephoneCallData
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return call_data != null and errors.is_empty()


static func load_file(path: String, library: LibraryLoader.Result = null) -> Result:
	var result := Result.new()
	if not FileAccess.file_exists(path):
		result.errors.append("Call file not found: %s" % path)
		return result
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		result.errors.append("%s: top-level JSON value must be an object." % path)
		return result
	return parse_dict(parsed, path, library)


static func load_directory(dir_path: String, library: LibraryLoader.Result = null) -> Dictionary:
	var calls: Dictionary[StringName, TelephoneCallData] = {}
	var errors: PackedStringArray = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		errors.append("Could not open calls directory: %s" % dir_path)
		return {"calls": calls, "errors": errors}
	dir.list_dir_begin()
	var file_names: PackedStringArray = []
	var name := dir.get_next()
	while not name.is_empty():
		if not dir.current_is_dir() and name.ends_with(".json"):
			file_names.append(name)
		name = dir.get_next()
	dir.list_dir_end()
	file_names.sort()
	for file_name in file_names:
		var path := dir_path.path_join(file_name)
		var res := load_file(path, library)
		if not res.is_ok():
			errors.append_array(res.errors)
		elif calls.has(res.call_data.id):
			errors.append("%s: duplicate call id \"%s\"." % [path, res.call_data.id])
		else:
			calls[res.call_data.id] = res.call_data
	return {"calls": calls, "errors": errors}


static func parse_dict(raw: Dictionary, source_path := "<memory>", library: LibraryLoader.Result = null) -> Result:
	var result := Result.new()
	var errors := result.errors

	var schema_version: Variant = raw.get("schema_version")
	if typeof(schema_version) != TYPE_INT and typeof(schema_version) != TYPE_FLOAT:
		errors.append("%s: missing or invalid integer \"schema_version\"." % source_path)
	elif int(schema_version) != SUPPORTED_SCHEMA_VERSION:
		errors.append("%s: unsupported schema_version %s." % [source_path, str(schema_version)])

	var id_str := _req_string(raw, "id", source_path, errors)
	var title := _req_string(raw, "title", source_path, errors)
	var direction := _req_string(raw, "direction", source_path, errors)
	if not direction.is_empty() and not VALID_DIRECTIONS.has(direction):
		errors.append("%s: invalid direction \"%s\"." % [source_path, direction])

	var time_window := str(raw.get("time_window", "any"))
	if not VALID_TIMES.has(time_window):
		errors.append("%s: invalid time_window \"%s\"." % [source_path, time_window])

	var character_id := StringName(str(raw.get("character_id", "")))
	if library != null and character_id != &"" and library.character(character_id) == null:
		errors.append("%s: unknown character_id \"%s\"." % [source_path, character_id])

	var raw_beats: Variant = raw.get("beats")
	if typeof(raw_beats) != TYPE_ARRAY or (raw_beats as Array).is_empty():
		errors.append("%s: \"beats\" must be a non-empty array." % source_path)
		return result

	var data := TelephoneCallData.new()
	data.id = StringName(id_str)
	data.title = title
	data.direction = StringName(direction)
	data.character_id = character_id
	data.initial_caller_known = bool(raw.get("initial_caller_known", data.direction == TelephoneCallData.DIRECTION_OUTGOING))
	data.unknown_label = str(raw.get("unknown_label", "Voice on the line"))
	data.time_window = StringName(time_window)
	data.ring_summary = str(raw.get("ring_summary", "The telephone is ringing."))
	data.completion_outcome = StringName(str(raw.get("completion_outcome", "completed")))
	data.completion_note = str(raw.get("completion_note", ""))
	data.decline_outcome = StringName(str(raw.get("decline_outcome", "missed")))
	data.recoverable_via_outgoing = bool(raw.get("recoverable_via_outgoing", true))
	data.reoffer_hint = str(raw.get("reoffer_hint", ""))
	data.source_path = source_path
	var conversation := Effects.parse_conversation(raw, source_path + ": ", errors)
	data.effects = conversation[0]
	data.outcome_effects = conversation[1]

	var beat_ids: Dictionary[StringName, bool] = {}
	for i in (raw_beats as Array).size():
		var item: Variant = (raw_beats as Array)[i]
		if typeof(item) != TYPE_DICTIONARY:
			errors.append("%s: beat %d must be an object." % [source_path, i])
			continue
		var beat_dict: Dictionary = item
		var beat := TelephoneCallData.CallBeat.new()
		var b_id := _req_string(beat_dict, "id", "%s beat %d" % [source_path, i], errors)
		beat.id = StringName(b_id)
		if beat.id != &"":
			if beat_ids.has(beat.id):
				errors.append("%s: duplicate beat id \"%s\"." % [source_path, beat.id])
			beat_ids[beat.id] = true
		var speaker := str(beat_dict.get("speaker", "caller"))
		if not VALID_SPEAKERS.has(speaker):
			errors.append("%s: beat \"%s\" has invalid speaker \"%s\"." % [source_path, b_id, speaker])
		beat.speaker = StringName(speaker)
		beat.speaker_label = str(beat_dict.get("speaker_label", ""))
		beat.text = _req_string(beat_dict, "text", "%s beat \"%s\"" % [source_path, b_id], errors)
		beat.reveals_caller = bool(beat_dict.get("reveals_caller", false))
		beat.ends_call = bool(beat_dict.get("ends_call", false))
		beat.next_beat_id = StringName(str(beat_dict.get("next_beat_id", "")))
		beat.outcome_id = StringName(str(beat_dict.get("outcome_id", "")))
		beat.requests_appointment_case_id = StringName(str(beat_dict.get("requests_appointment_case_id", "")))
		if library != null and beat.requests_appointment_case_id != &"" and library.inquiry(beat.requests_appointment_case_id) == null:
			errors.append("%s: beat \"%s\" references unknown case \"%s\"." % [source_path, b_id, beat.requests_appointment_case_id])

		var raw_choices: Variant = beat_dict.get("choices", [])
		if typeof(raw_choices) != TYPE_ARRAY:
			errors.append("%s: beat \"%s\" choices must be an array." % [source_path, b_id])
		else:
			var choice_ids: Dictionary[StringName, bool] = {}
			for c_idx in (raw_choices as Array).size():
				var c_item: Variant = (raw_choices as Array)[c_idx]
				if typeof(c_item) != TYPE_DICTIONARY:
					errors.append("%s: beat \"%s\" choice %d must be an object." % [source_path, b_id, c_idx])
					continue
				var c_dict: Dictionary = c_item
				var choice := TelephoneCallData.CallChoice.new()
				var c_id := _req_string(c_dict, "id", "%s beat \"%s\" choice %d" % [source_path, b_id, c_idx], errors)
				choice.id = StringName(c_id)
				if choice.id != &"":
					if choice_ids.has(choice.id):
						errors.append("%s: beat \"%s\" has duplicate choice id \"%s\"." % [source_path, b_id, c_id])
					choice_ids[choice.id] = true
				choice.label = _req_string(c_dict, "label", "%s choice \"%s\"" % [source_path, c_id], errors)
				choice.next_beat_id = StringName(str(c_dict.get("next_beat_id", "")))
				choice.outcome_id = StringName(str(c_dict.get("outcome_id", "")))
				choice.requests_appointment_case_id = StringName(str(c_dict.get("requests_appointment_case_id", "")))
				if library != null and choice.requests_appointment_case_id != &"" and library.inquiry(choice.requests_appointment_case_id) == null:
					errors.append("%s: choice \"%s\" references unknown case \"%s\"." % [source_path, c_id, choice.requests_appointment_case_id])
				beat.choices.append(choice)
		data.beats.append(beat)

	# Validate beat links and detect cycles.
	for beat in data.beats:
		if beat.next_beat_id != &"" and not beat_ids.has(beat.next_beat_id):
			errors.append("%s: beat \"%s\" next_beat_id \"%s\" does not exist." % [source_path, beat.id, beat.next_beat_id])
		for choice in beat.choices:
			if choice.next_beat_id != &"" and not beat_ids.has(choice.next_beat_id):
				errors.append("%s: beat \"%s\" choice \"%s\" next_beat_id \"%s\" does not exist." % [source_path, beat.id, choice.id, choice.next_beat_id])

	if errors.is_empty():
		_check_cycles(data, source_path, errors)
		_check_non_disclosure(data, library, source_path, errors)

	if errors.is_empty():
		result.call_data = data
	return result


static func _check_cycles(data: TelephoneCallData, source_path: String, errors: PackedStringArray) -> void:
	# DFS from first beat to ensure no directed cycle exists in the beat graph.
	var state: Dictionary[StringName, int] = {} # 1 = visiting, 2 = visited
	var stack: Array[StringName] = []
	var first := data.first_beat()
	if first == null:
		return
	var ok := _dfs_no_cycle(data, first.id, state, stack)
	if not ok:
		errors.append("%s: beat links contain a cycle." % source_path)


static func _dfs_no_cycle(data: TelephoneCallData, beat_id: StringName, state: Dictionary[StringName, int], _stack: Array[StringName]) -> bool:
	var s: int = state.get(beat_id, 0)
	if s == 1:
		return false
	if s == 2:
		return true
	state[beat_id] = 1
	var beat := data.beat_by_id(beat_id)
	if beat != null:
		if not beat.choices.is_empty():
			for choice in beat.choices:
				if choice.next_beat_id != &"" and not _dfs_no_cycle(data, choice.next_beat_id, state, _stack):
					return false
		elif beat.ends_call:
			pass
		elif beat.next_beat_id != &"":
			if not _dfs_no_cycle(data, beat.next_beat_id, state, _stack):
				return false
		else:
			var seq := data.next_sequential_beat(beat.id)
			if seq != null and not _dfs_no_cycle(data, seq.id, state, _stack):
				return false
	state[beat_id] = 2
	return true


static func _check_non_disclosure(data: TelephoneCallData, library: LibraryLoader.Result, source_path: String, errors: PackedStringArray) -> void:
	if data.initial_caller_known or library == null or data.character_id == &"":
		return
	var person := library.character(data.character_id)
	if person == null or person.name.is_empty():
		return
	if data.ring_summary.containsn(person.name):
		errors.append("%s: ring_summary discloses caller name \"%s\" before conversation." % [source_path, person.name])
	for beat in data.beats:
		if beat.reveals_caller:
			break
		if beat.text.containsn(person.name) or beat.speaker_label.containsn(person.name):
			errors.append("%s: beat \"%s\" discloses caller name \"%s\" before reveals_caller." % [source_path, beat.id, person.name])


static func _req_string(d: Dictionary, key: String, ctx: String, errors: PackedStringArray) -> String:
	var val: Variant = d.get(key)
	if typeof(val) != TYPE_STRING or (val as String).strip_edges().is_empty():
		errors.append("%s: missing or empty string \"%s\"." % [ctx, key])
		return ""
	return (val as String).strip_edges()
