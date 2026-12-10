class_name AudioCatalog
extends RefCounted
## The authored sound of the game (Build 021, issue #58): which cues exist, where
## their sound comes from, and which music and ambience each context asks for. Pure
## data plus validation; it plays nothing. `AudioDirector` (scenes/audio) performs it.
##
## File: content/audio/audio.json (see docs/audio.md for the schema).
##
## A cue's `source` is either a `res://` path to an imported audio file (.wav, .ogg,
## .mp3) or `synth:<name>`, a placeholder synthesized in code (see SynthSounds). A
## source that cannot be found is a diagnostic, never a crash: the cue stays silent.
##
## A context names one music cue and one ambience cue; an empty string is authored
## silence, which is a deliberate choice and not an omission.

const SCHEMA_VERSION := 1

const KIND_MUSIC := &"music"
const KIND_AMBIENCE := &"ambience"
const KIND_SFX := &"sfx"
## A significant authored happening: may duck music and ambience while it sounds.
const KIND_EVENT := &"event"
const KINDS: Array[StringName] = [KIND_MUSIC, KIND_AMBIENCE, KIND_SFX, KIND_EVENT]

const BUS_MASTER := &"Master"
const BUS_MUSIC := &"Music"
const BUS_AMBIENCE := &"Ambience"
const BUS_SFX := &"SFX"
const BUSES: Array[StringName] = [BUS_MASTER, BUS_MUSIC, BUS_AMBIENCE, BUS_SFX]
## Where each kind plays.
const BUS_FOR_KIND := {
	KIND_MUSIC: BUS_MUSIC,
	KIND_AMBIENCE: BUS_AMBIENCE,
	KIND_SFX: BUS_SFX,
	KIND_EVENT: BUS_SFX,
}

const SYNTH_PREFIX := "synth:"
const AUDIO_EXTENSIONS: PackedStringArray = ["wav", "ogg", "mp3"]


class Cue:
	extends RefCounted
	var id: StringName
	var kind: StringName
	var source := ""
	var volume_db := 0.0
	var loop := false
	## A repeat of the same cue sooner than this (seconds) is refused.
	var cooldown := 0.0
	## At most this many of this cue sounding at once (one-shots).
	var max_voices := 1
	## Higher wins when the effect voices are all busy.
	var priority := 0
	## Music and ambience are lowered by this much (dB, negative) while it sounds.
	var duck_db := 0.0
	## Words shown for people who cannot hear it (accessibility); empty for none.
	var caption := ""
	## Whether `source` resolved to something playable.
	var available := false

	func bus() -> StringName:
		return BUS_FOR_KIND.get(kind, BUS_SFX)

	func is_synth() -> bool:
		return source.begins_with(SYNTH_PREFIX)

	func synth_name() -> StringName:
		return StringName(source.substr(SYNTH_PREFIX.length()))


class Context:
	extends RefCounted
	var id: StringName
	## A music cue id, or &"" for silence.
	var music: StringName
	## An ambience cue id, or &"" for silence.
	var ambience: StringName
	## Crossfade length into this context (seconds).
	var fade := 2.0
	var description := ""


class Result:
	extends RefCounted
	var cues: Dictionary[StringName, Cue] = {}
	var contexts: Dictionary[StringName, Context] = {}
	## Problems that stop the file being used.
	var errors: PackedStringArray = []
	## Problems that leave a cue silent but let the rest play (missing assets).
	var warnings: PackedStringArray = []

	func is_ok() -> bool:
		return errors.is_empty()

	func cue(id: StringName) -> Cue:
		return cues.get(id)

	func context(id: StringName) -> Context:
		return contexts.get(id)


## A catalog with no cues and no contexts: everything silent.
static func empty() -> Result:
	return Result.new()


static func load_file(path: String, synth_names: PackedStringArray = []) -> Result:
	if not FileAccess.file_exists(path):
		var missing := Result.new()
		missing.errors.append("%s: file not found" % path)
		return missing
	return parse_text(FileAccess.get_file_as_string(path), path, synth_names)


static func parse_text(text: String, source_name: String, synth_names: PackedStringArray = []) -> Result:
	var json := JSON.new()
	if json.parse(text) != OK:
		var bad := Result.new()
		bad.errors.append("%s: malformed JSON at line %d: %s" % [source_name, json.get_error_line(), json.get_error_message()])
		return bad
	if typeof(json.data) != TYPE_DICTIONARY:
		var not_object := Result.new()
		not_object.errors.append("%s: root must be a JSON object" % source_name)
		return not_object
	return parse_dictionary(json.data, source_name, synth_names)


## `synth_names` lists the `synth:` names that exist; empty accepts none.
static func parse_dictionary(data: Dictionary, source_name: String, synth_names: PackedStringArray = []) -> Result:
	var result := Result.new()
	var err := func(message: String) -> void: result.errors.append("%s: %s" % [source_name, message])
	var warn := func(message: String) -> void: result.warnings.append("%s: %s" % [source_name, message])
	if data.get("schema_version") != SCHEMA_VERSION and data.get("schema_version") != float(SCHEMA_VERSION):
		err.call("Unsupported schema_version %s (expected %d)" % [data.get("schema_version"), SCHEMA_VERSION])
		return result
	var cues = data.get("cues", [])
	if typeof(cues) != TYPE_ARRAY:
		err.call("cues must be an array")
		cues = []
	for i in cues.size():
		var raw = cues[i]
		if typeof(raw) != TYPE_DICTIONARY:
			err.call("cues[%d] must be an object" % i)
			continue
		var cue := Cue.new()
		var id := str(raw.get("id", ""))
		if not _is_id(id):
			err.call("cues[%d]: id must be lowercase letters, digits and underscores" % i)
			continue
		cue.id = StringName(id)
		if result.cues.has(cue.id):
			err.call("cue \"%s\" is duplicated" % id)
			continue
		cue.kind = StringName(str(raw.get("kind", "")))
		if not KINDS.has(cue.kind):
			err.call("cue \"%s\": kind must be one of music, ambience, sfx, event" % id)
			continue
		cue.source = str(raw.get("source", ""))
		cue.volume_db = clampf(float(raw.get("volume_db", 0.0)), -60.0, 12.0)
		cue.loop = bool(raw.get("loop", cue.kind == KIND_MUSIC or cue.kind == KIND_AMBIENCE))
		cue.cooldown = maxf(0.0, float(raw.get("cooldown", 0.0)))
		cue.max_voices = maxi(1, int(raw.get("max_voices", 1)))
		cue.priority = int(raw.get("priority", 0))
		cue.duck_db = clampf(float(raw.get("duck_db", 0.0)), -60.0, 0.0)
		cue.caption = str(raw.get("caption", ""))
		if (cue.kind == KIND_MUSIC or cue.kind == KIND_AMBIENCE) and cue.duck_db != 0.0:
			err.call("cue \"%s\": only effects and events may duck" % id)
		cue.available = _check_source(cue, synth_names, err, warn)
		result.cues[cue.id] = cue
	var contexts = data.get("contexts", [])
	if typeof(contexts) != TYPE_ARRAY:
		err.call("contexts must be an array")
		contexts = []
	for i in contexts.size():
		var raw = contexts[i]
		if typeof(raw) != TYPE_DICTIONARY:
			err.call("contexts[%d] must be an object" % i)
			continue
		var context := Context.new()
		var id := str(raw.get("id", ""))
		if not _is_id(id):
			err.call("contexts[%d]: id must be lowercase letters, digits and underscores" % i)
			continue
		context.id = StringName(id)
		if result.contexts.has(context.id):
			err.call("context \"%s\" is duplicated" % id)
			continue
		if not raw.has("music") or not raw.has("ambience"):
			err.call("context \"%s\" must name music and ambience (\"\" for silence)" % id)
			continue
		context.music = StringName(str(raw.get("music")))
		context.ambience = StringName(str(raw.get("ambience")))
		context.fade = clampf(float(raw.get("fade", 2.0)), 0.0, 30.0)
		context.description = str(raw.get("description", ""))
		for pair in [[context.music, KIND_MUSIC], [context.ambience, KIND_AMBIENCE]]:
			if pair[0] == &"":
				continue
			var cue: Cue = result.cues.get(pair[0])
			if cue == null:
				err.call("context \"%s\": no cue \"%s\"" % [id, pair[0]])
			elif cue.kind != pair[1]:
				err.call("context \"%s\": cue \"%s\" is not %s" % [id, pair[0], pair[1]])
		result.contexts[context.id] = context
	return result


static func _check_source(cue: Cue, synth_names: PackedStringArray, err: Callable, warn: Callable) -> bool:
	if cue.source.is_empty():
		err.call("cue \"%s\": source is required" % cue.id)
		return false
	if cue.is_synth():
		if not synth_names.has(String(cue.synth_name())):
			warn.call("cue \"%s\": unknown synthesized sound \"%s\"; it will be silent" % [cue.id, cue.synth_name()])
			return false
		return true
	if not cue.source.begins_with("res://"):
		err.call("cue \"%s\": source must be res:// or synth:" % cue.id)
		return false
	if not AUDIO_EXTENSIONS.has(cue.source.get_extension().to_lower()):
		err.call("cue \"%s\": source must be .wav, .ogg or .mp3" % cue.id)
		return false
	if not ResourceLoader.exists(cue.source):
		warn.call("cue \"%s\": missing asset %s; it will be silent" % [cue.id, cue.source])
		return false
	return true


static func _is_id(id: String) -> bool:
	if id.is_empty():
		return false
	for c in id:
		if not ((c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_"):
			return false
	return true
