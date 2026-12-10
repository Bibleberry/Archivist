class_name CallLoader
extends RefCounted
## Parses and validates a telephone call file (Build 019 prototype; docs/telephone.md).
## Every problem is reported, not just the first. Checked here: ids, speakers, links
## between beats (`next`, choice targets), reachability of an ending, that a
## conversation can always end, effect shapes, parties, and the optional ring asset.
## Checked against a library when one is given (`check_links`): characters, inquiries.

const TOP_KEYS: PackedStringArray = ["schema_version", "id", "provenance", "parties", "calls"]
const PARTY_KEYS: PackedStringArray = ["id", "character_id", "name", "role", "unidentified", "via", "number", "known_from_start"]
const CALL_KEYS: PackedStringArray = ["id", "direction", "party", "label", "requires_contact", "phase", "rings", "ring_sound", "beats", "on_missed"]
const BEAT_KEYS: PackedStringArray = ["id", "speaker", "text", "choices", "next", "reveal", "ringback", "end", "effects"]
const CHOICE_KEYS: PackedStringArray = ["text", "next"]
const EFFECT_KEYS: PackedStringArray = ["type", "id", "text", "call", "case"]
const MISSED_KEYS: PackedStringArray = ["note", "offer_outgoing"]
const MAX_RINGS := 20
const MAX_CHOICES := 4


class Result:
	extends RefCounted
	var calls: CallData.CallSet
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return calls != null and errors.is_empty()


static func load_file(path: String) -> Result:
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(path, errors, "Telephone calls")
	if data == null:
		var failed := Result.new()
		failed.errors = errors
		return failed
	return parse_dictionary(data, path)


static func parse_dictionary(data: Dictionary, source: String) -> Result:
	var errors: PackedStringArray = []
	var set := CallData.CallSet.new()
	ContentChecks.check_schema_version(data, errors)
	ContentChecks.check_known_keys(data, TOP_KEYS, "", errors)
	if ContentChecks.check_id(data.get("id"), "calls", "id", errors):
		set.id = StringName(data["id"])
	ContentChecks.check_optional(data, "provenance", TYPE_DICTIONARY, errors)

	var raw_parties: Variant = data.get("parties")
	if not raw_parties is Array or (raw_parties as Array).is_empty():
		errors.append("parties must be a non-empty array.")
	else:
		for i in (raw_parties as Array).size():
			var party := _parse_party(raw_parties[i], "parties[%d]" % i, errors)
			if party == null:
				continue
			if set.parties.has(party.id):
				errors.append("parties[%d]: duplicate party id %s." % [i, party.id])
			set.parties[party.id] = party

	var raw_calls: Variant = data.get("calls")
	if not raw_calls is Array or (raw_calls as Array).is_empty():
		errors.append("calls must be a non-empty array.")
	else:
		for i in (raw_calls as Array).size():
			var call := _parse_call(raw_calls[i], "calls[%d]" % i, set, errors)
			if call == null:
				continue
			if set.calls.has(call.id):
				errors.append("calls[%d]: duplicate call id %s." % [i, call.id])
				continue
			call.source_path = source
			set.calls[call.id] = call
			set.order.append(call.id)
	# Links between calls, once all are known.
	for call_id in set.order:
		var call := set.calls[call_id]
		var effects := call.all_effects()
		for effect in effects:
			if effect.type == CallData.EFFECT_OFFER_OUTGOING:
				_check_outgoing_target(set, effect.call_id, "%s: offer_outgoing" % call_id, errors)
		if call.missed_offer != &"":
			_check_outgoing_target(set, call.missed_offer, "%s: on_missed.offer_outgoing" % call_id, errors)

	var result := Result.new()
	if errors.is_empty():
		result.calls = set
	else:
		result.errors = ContentChecks.prefixed(source, errors)
	return result


## References to the library: characters named by parties and `requires_contact`,
## inquiries named by request_visit. Returns the problems (empty when all resolve).
static func check_links(set: CallData.CallSet, library: LibraryLoader.Result) -> PackedStringArray:
	var errors: PackedStringArray = []
	var characters: Dictionary = {}
	for c in library.characters:
		characters[c.id] = c
	var cases: Dictionary = {}
	for c in library.cases:
		cases[c.id] = c
	for party: CallData.Party in set.parties.values():
		if party.character_id != &"" and not characters.has(party.character_id):
			errors.append("%s names an unknown character %s." % [party.id, party.character_id])
	for call_id in set.order:
		var call := set.calls[call_id]
		if call.requires_contact != &"" and not characters.has(call.requires_contact):
			errors.append("%s requires the contact of an unknown character %s." % [call_id, call.requires_contact])
		for effect in call.all_effects():
			if effect.type == CallData.EFFECT_REQUEST_VISIT and not cases.has(effect.case_id):
				errors.append("%s asks for a visit about an unknown inquiry %s." % [call_id, effect.case_id])
	return errors


static func _check_outgoing_target(set: CallData.CallSet, target: StringName, label: String, errors: PackedStringArray) -> void:
	var other := set.call_data(target)
	if other == null:
		errors.append("%s names an unknown call %s." % [label, target])
	elif other.is_incoming():
		errors.append("%s names %s, which is not an outgoing call." % [label, target])


static func _parse_party(raw: Variant, label: String, errors: PackedStringArray) -> CallData.Party:
	if not raw is Dictionary:
		errors.append("%s must be an object." % label)
		return null
	var data: Dictionary = raw
	ContentChecks.check_known_keys(data, PARTY_KEYS, label + ".", errors)
	var party := CallData.Party.new()
	if not ContentChecks.check_id(data.get("id"), "party", label + ".id", errors):
		return null
	party.id = StringName(data["id"])
	if data.has("character_id"):
		if ContentChecks.check_id(data["character_id"], "char", label + ".character_id", errors):
			party.character_id = StringName(data["character_id"])
	elif not ContentChecks.is_non_empty_string(data.get("name")):
		errors.append("%s needs a name or a character_id." % label)
	for key: String in ["name", "role", "unidentified", "via", "number"]:
		ContentChecks.check_optional(data, key, TYPE_STRING, errors)
	ContentChecks.check_optional(data, "known_from_start", TYPE_BOOL, errors)
	party.name = str(data.get("name", "")).strip_edges()
	party.role = str(data.get("role", "")).strip_edges()
	party.via = str(data.get("via", "")).strip_edges()
	party.number = str(data.get("number", "")).strip_edges()
	party.unidentified = str(data.get("unidentified", "")).strip_edges()
	party.known_from_start = data.get("known_from_start", false) == true
	if party.unidentified.is_empty() and not party.known_from_start:
		errors.append("%s.unidentified is required: how the voice is described before it is known." % label)
	return party


static func _parse_call(raw: Variant, label: String, set: CallData.CallSet, errors: PackedStringArray) -> CallData:
	if not raw is Dictionary:
		errors.append("%s must be an object." % label)
		return null
	var data: Dictionary = raw
	ContentChecks.check_known_keys(data, CALL_KEYS, label + ".", errors)
	if not ContentChecks.check_id(data.get("id"), "call", label + ".id", errors):
		return null
	var call := CallData.new()
	call.id = StringName(data["id"])
	label = "%s (%s)" % [label, call.id]
	var direction: Variant = data.get("direction")
	if direction == "incoming" or direction == "outgoing":
		call.direction = StringName(direction)
	else:
		errors.append("%s.direction must be \"incoming\" or \"outgoing\"." % label)
	var party_id: Variant = data.get("party")
	if not party_id is String or not set.parties.has(StringName(party_id)):
		errors.append("%s.party must name a party in this file (found %s)." % [label, ContentChecks.describe(party_id)])
	else:
		call.party_id = StringName(party_id)
	ContentChecks.check_optional(data, "label", TYPE_STRING, errors)
	call.label = str(data.get("label", "")).strip_edges()
	if call.direction == CallData.OUTGOING and call.label.is_empty():
		errors.append("%s.label is required for an outgoing call (its line in the directory)." % label)
	if data.has("requires_contact"):
		if call.direction != CallData.OUTGOING:
			errors.append("%s.requires_contact applies only to outgoing calls." % label)
		if ContentChecks.check_id(data["requires_contact"], "char", label + ".requires_contact", errors):
			call.requires_contact = StringName(data["requires_contact"])
	var phase: Variant = data.get("phase", "any")
	if phase in ["any", "day", "night"]:
		call.phase = StringName(phase)
	else:
		errors.append("%s.phase must be \"any\", \"day\" or \"night\"." % label)
	if data.has("rings"):
		if not ContentChecks.is_integer(data["rings"]) or int(data["rings"]) < 1 or int(data["rings"]) > MAX_RINGS:
			errors.append("%s.rings must be an integer from 1 to %d." % [label, MAX_RINGS])
		else:
			call.rings = int(data["rings"])
		if call.direction == CallData.OUTGOING:
			errors.append("%s.rings applies only to incoming calls." % label)
	if ContentChecks.check_asset(data.get("ring_sound"), label + ".ring_sound", errors, "AudioStream"):
		call.ring_sound = data["ring_sound"]

	var raw_beats: Variant = data.get("beats")
	if not raw_beats is Array or (raw_beats as Array).is_empty():
		errors.append("%s.beats must be a non-empty array." % label)
		return null
	for i in (raw_beats as Array).size():
		var beat := _parse_beat(raw_beats[i], "%s.beats[%d]" % [label, i], call.id, errors)
		if beat == null:
			continue
		if call.beat_index(beat.id) >= 0:
			errors.append("%s.beats[%d]: duplicate beat id %s." % [label, i, beat.id])
			continue
		call.beats.append(beat)
	_check_flow(call, label, errors)

	if data.has("on_missed"):
		var missed: Variant = data["on_missed"]
		if call.direction != CallData.INCOMING:
			errors.append("%s.on_missed applies only to incoming calls." % label)
		elif not missed is Dictionary:
			errors.append("%s.on_missed must be an object." % label)
		else:
			ContentChecks.check_known_keys(missed, MISSED_KEYS, label + ".on_missed.", errors)
			ContentChecks.check_optional(missed, "note", TYPE_STRING, errors)
			call.missed_note = str(missed.get("note", "")).strip_edges()
			if missed.has("offer_outgoing"):
				if ContentChecks.check_id(missed["offer_outgoing"], "call", label + ".on_missed.offer_outgoing", errors):
					call.missed_offer = StringName(missed["offer_outgoing"])
	return call


static func _parse_beat(raw: Variant, label: String, call_id: StringName, errors: PackedStringArray) -> CallData.Beat:
	if not raw is Dictionary:
		errors.append("%s must be an object." % label)
		return null
	var data: Dictionary = raw
	ContentChecks.check_known_keys(data, BEAT_KEYS, label + ".", errors)
	if not ContentChecks.is_snake_case(data.get("id")):
		errors.append("%s.id must be a lowercase snake_case name (found %s)." % [label, ContentChecks.describe(data.get("id"))])
		return null
	var beat := CallData.Beat.new()
	beat.id = StringName(data["id"])
	var speaker: Variant = data.get("speaker")
	if speaker is String and CallData.SPEAKERS.has(StringName(speaker)):
		beat.speaker = StringName(speaker)
	else:
		errors.append("%s.speaker must be one of %s." % [label, ", ".join(CallData.SPEAKERS)])
	ContentChecks.check_optional(data, "text", TYPE_STRING, errors)
	beat.text = str(data.get("text", "")).strip_edges()
	for key: String in ["reveal", "ringback"]:
		ContentChecks.check_optional(data, key, TYPE_BOOL, errors)
	beat.reveal = data.get("reveal", false) == true
	beat.ringback = data.get("ringback", false) == true
	if data.has("next"):
		if ContentChecks.is_snake_case(data["next"]):
			beat.next = StringName(data["next"])
		else:
			errors.append("%s.next must name a beat." % label)
	if data.has("end"):
		if ContentChecks.is_snake_case(data["end"]):
			beat.end = StringName(data["end"])
		else:
			errors.append("%s.end must be a lowercase outcome name such as \"completed\"." % label)
	if data.has("choices"):
		var raw_choices: Variant = data["choices"]
		if not raw_choices is Array or (raw_choices as Array).is_empty() or (raw_choices as Array).size() > MAX_CHOICES:
			errors.append("%s.choices must be an array of 1 to %d replies." % [label, MAX_CHOICES])
		else:
			for j in (raw_choices as Array).size():
				var raw_choice: Variant = raw_choices[j]
				var choice_label := "%s.choices[%d]" % [label, j]
				if not raw_choice is Dictionary:
					errors.append("%s must be an object." % choice_label)
					continue
				ContentChecks.check_known_keys(raw_choice, CHOICE_KEYS, choice_label + ".", errors)
				var choice := CallData.Choice.new()
				if not ContentChecks.is_non_empty_string(raw_choice.get("text")):
					errors.append("%s.text must be a non-empty string." % choice_label)
				else:
					choice.text = (raw_choice["text"] as String).strip_edges()
				if not ContentChecks.is_snake_case(raw_choice.get("next")):
					errors.append("%s.next must name a beat." % choice_label)
				else:
					choice.next = StringName(raw_choice["next"])
				beat.choices.append(choice)
		if beat.speaker != CallData.SPEAKER_YOU:
			errors.append("%s: only the player (\"you\") chooses a reply." % label)
		if not beat.text.is_empty():
			errors.append("%s: a beat with choices has no text of its own; the chosen reply is what is said." % label)
		if beat.next != &"" or beat.end != &"":
			errors.append("%s: a beat with choices goes where the chosen reply leads (no next or end)." % label)
	elif beat.text.is_empty():
		errors.append("%s.text must be a non-empty string (or give choices)." % label)
	if beat.end != &"" and beat.next != &"":
		errors.append("%s: a beat that ends the call has no next." % label)
	if data.has("effects"):
		var raw_effects: Variant = data["effects"]
		if not raw_effects is Array:
			errors.append("%s.effects must be an array." % label)
		else:
			for j in (raw_effects as Array).size():
				var effect := _parse_effect(raw_effects[j], "%s.effects[%d]" % [label, j], errors)
				if effect != null:
					beat.effects.append(effect)
	return beat


static func _parse_effect(raw: Variant, label: String, errors: PackedStringArray) -> CallData.Effect:
	if not raw is Dictionary:
		errors.append("%s must be an object." % label)
		return null
	var data: Dictionary = raw
	ContentChecks.check_known_keys(data, EFFECT_KEYS, label + ".", errors)
	var effect := CallData.Effect.new()
	var type: Variant = data.get("type")
	if not type is String or not CallData.EFFECT_TYPES.has(StringName(type)):
		errors.append("%s.type must be one of %s." % [label, ", ".join(CallData.EFFECT_TYPES)])
		return null
	effect.type = StringName(type)
	match effect.type:
		CallData.EFFECT_NOTE:
			if ContentChecks.check_id(data.get("id"), "note", label + ".id", errors):
				effect.id = StringName(data["id"])
			if not ContentChecks.is_non_empty_string(data.get("text")):
				errors.append("%s.text must be a non-empty string." % label)
			else:
				effect.text = (data["text"] as String).strip_edges()
		CallData.EFFECT_OFFER_OUTGOING:
			if ContentChecks.check_id(data.get("call"), "call", label + ".call", errors):
				effect.call_id = StringName(data["call"])
				effect.id = StringName("offer_" + data["call"])
		CallData.EFFECT_REQUEST_VISIT:
			if ContentChecks.check_id(data.get("id"), "visit", label + ".id", errors):
				effect.id = StringName(data["id"])
			if ContentChecks.check_id(data.get("case"), "case", label + ".case", errors):
				effect.case_id = StringName(data["case"])
	return effect


## Every link resolves, the first beat is reachable, every beat reachable from it can
## reach an ending, and the last beat in the list ends the call (or links on).
static func _check_flow(call: CallData, label: String, errors: PackedStringArray) -> void:
	if call.beats.is_empty():
		return
	var ok := true
	for i in call.beats.size():
		var beat := call.beats[i]
		var targets: Array[StringName] = []
		if beat.has_choices():
			for choice in beat.choices:
				targets.append(choice.next)
		elif beat.next != &"":
			targets.append(beat.next)
		for target in targets:
			if target != &"" and call.beat_index(target) < 0:
				errors.append("%s: beat %s leads to an unknown beat %s." % [label, beat.id, target])
				ok = false
		if i == call.beats.size() - 1 and not beat.has_choices() and beat.next == &"" and beat.end == &"":
			errors.append("%s: the last beat (%s) must end the call (\"end\") or lead on (\"next\")." % [label, beat.id])
			ok = false
	if not ok:
		return
	# Every reachable beat must be able to reach an ending (no endless conversation).
	var reachable := {}
	var frontier: Array[int] = [0]
	while not frontier.is_empty():
		var index: int = frontier.pop_back()
		if reachable.has(index):
			continue
		reachable[index] = true
		for successor in successors(call, index):
			frontier.append(successor)
	for index: int in reachable:
		if not _can_end(call, index):
			errors.append("%s: from beat %s the conversation can never end." % [label, call.beats[index].id])


## The beats that can follow beat `index`.
static func successors(call: CallData, index: int) -> Array[int]:
	var beat := call.beats[index]
	var found: Array[int] = []
	if beat.end != &"":
		return found
	if beat.has_choices():
		for choice in beat.choices:
			found.append(call.beat_index(choice.next))
	elif beat.next != &"":
		found.append(call.beat_index(beat.next))
	elif index + 1 < call.beats.size():
		found.append(index + 1)
	return found


static func _can_end(call: CallData, from: int) -> bool:
	var seen := {}
	var frontier: Array[int] = [from]
	while not frontier.is_empty():
		var index: int = frontier.pop_back()
		if seen.has(index) or index < 0:
			continue
		seen[index] = true
		if call.beats[index].end != &"":
			return true
		frontier.append_array(successors(call, index))
	return false
