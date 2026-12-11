class_name AudioCatalog
extends RefCounted
## Validated, immutable catalog of audio cues and contexts loaded from a JSON
## manifest (e.g. content/audio/audio_manifest.json). Pure data; no scene or
## AudioServer dependency.

const BUS_MASTER := &"Master"
const BUS_MUSIC := &"Music"
const BUS_AMBIENCE := &"Ambience"
const BUS_SFX := &"SFX"

const SHARED_BUSES: Array[StringName] = [BUS_MASTER, BUS_MUSIC, BUS_AMBIENCE, BUS_SFX]
const CUE_BUSES: Array[StringName] = [BUS_MUSIC, BUS_AMBIENCE, BUS_SFX]

const KIND_MUSIC := &"music"
const KIND_AMBIENCE := &"ambience"
const KIND_SFX := &"sfx"
const KIND_EVENT := &"event"
const VALID_KINDS: Array[StringName] = [KIND_MUSIC, KIND_AMBIENCE, KIND_SFX, KIND_EVENT]

const DEFAULT_BUS_VOLUMES: Dictionary = {
	&"Master": 1.0,
	&"Music": 0.75,
	&"Ambience": 0.70,
	&"SFX": 0.85,
}


class Cue extends RefCounted:
	var id: StringName
	var kind: StringName
	var bus: StringName
	var asset_path: String
	var loop: bool
	var duration_seconds: float
	var volume_db: float
	var fade_in_seconds: float
	var fade_out_seconds: float
	var cooldown_seconds: float
	var max_polyphony: int
	var priority: int
	var duck_music_db: float
	var duck_ambience_db: float
	var duck_hold_seconds: float
	var suppress_on_reload: bool
	var visual_cue: String

	func is_silence() -> bool:
		return asset_path.is_empty()

	func has_ducking() -> bool:
		return duck_music_db < 0.0 or duck_ambience_db < 0.0


class Context extends RefCounted:
	var id: StringName
	var label: String
	var music_cue: StringName
	var ambience_cue: StringName
	var crossfade_seconds: float
	var is_overlay: bool
	var notes: String


var id: StringName
var source: String
var cues: Dictionary[StringName, Cue] = {}
var cue_order: Array[StringName] = []
var contexts: Dictionary[StringName, Context] = {}
var context_order: Array[StringName] = []


func cue(cue_id: StringName) -> Cue:
	return cues.get(cue_id)


func context(context_id: StringName) -> Context:
	return contexts.get(context_id)


func has_cue(cue_id: StringName) -> bool:
	return cues.has(cue_id)


func has_context(context_id: StringName) -> bool:
	return contexts.has(context_id)
