class_name AudioState
extends RefCounted
## Pure, deterministic audio state machine and command planner.
##
## Owns active contexts, special-event overlays, bus mix levels/mutes, voice
## polyphony/priority/cooldowns, ducking, reload suppression, suspend/resume,
## and audio-off operation. Emits AudioState.Command records for AudioDirector
## to execute. Has zero AudioServer or SceneTree dependency so all logic can be
## tested deterministically without audio hardware.

const MAX_CONCURRENT_SFX := 8
const SILENCE_DB := -80.0

enum CommandKind {
	SET_BUS_VOLUME,
	SET_BUS_MUTE,
	PLAY_MUSIC,
	STOP_MUSIC,
	PLAY_AMBIENCE,
	STOP_AMBIENCE,
	PLAY_SFX,
	STOP_VOICE,
	SET_DUCK,
	SUSPEND,
	RESUME,
	STOP_ALL_AUDIO,
	VISUAL_CUE,
}


class Command extends RefCounted:
	var kind: CommandKind
	var bus: StringName = &""
	var cue_id: StringName = &""
	var voice_id: int = 0
	var value: float = 0.0
	var secondary: float = 0.0
	var flag: bool = false
	var text: String = ""

	static func make(p_kind: CommandKind) -> Command:
		var c := Command.new()
		c.kind = p_kind
		return c


class Voice extends RefCounted:
	var voice_id: int
	var cue_id: StringName
	var bus: StringName
	var priority: int
	var started_at: float
	var expires_at: float


class DuckEntry extends RefCounted:
	var music_db: float
	var ambience_db: float
	var expires_at: float


class PlayResult extends RefCounted:
	var accepted: bool = false
	var reason: String = ""
	var voice_id: int = 0
	var commands: Array[Command] = []


var catalog: AudioCatalog
var clock_seconds: float = 0.0
var audio_enabled: bool = true
var suspended: bool = false

var base_context_id: StringName = &""
var overlay_context_id: StringName = &""
var active_music_cue: StringName = &""
var active_ambience_cue: StringName = &""

var bus_volumes: Dictionary[StringName, float] = {}
var bus_muted: Dictionary[StringName, bool] = {}

var active_voices: Array[Voice] = []
var current_music_duck_db: float = 0.0
var current_ambience_duck_db: float = 0.0

var _next_voice_id: int = 1
var _last_played_at: Dictionary[StringName, float] = {}
var _ducks: Array[DuckEntry] = []
var _reload_guard_until: float = -1.0
var _reload_guard_manual: bool = false


func _init(p_catalog: AudioCatalog = null) -> void:
	catalog = p_catalog
	for bus: StringName in AudioCatalog.SHARED_BUSES:
		bus_volumes[bus] = float(AudioCatalog.DEFAULT_BUS_VOLUMES.get(bus, 1.0))
		bus_muted[bus] = false


static func linear_to_db_safe(linear: float) -> float:
	var clamped := clampf(linear, 0.0, 1.0)
	if clamped <= 0.0001:
		return SILENCE_DB
	return linear_to_db(clamped)


func effective_context_id() -> StringName:
	return overlay_context_id if overlay_context_id != &"" else base_context_id


func is_reload_guard_active() -> bool:
	return _reload_guard_manual or (_reload_guard_until >= 0.0 and clock_seconds < _reload_guard_until)


func get_bus_volume(bus: StringName) -> float:
	return bus_volumes.get(bus, 1.0)


func is_bus_muted(bus: StringName) -> bool:
	return bus_muted.get(bus, false)


func set_bus_volume(bus: StringName, linear: float) -> Array[Command]:
	var cmds: Array[Command] = []
	if not AudioCatalog.SHARED_BUSES.has(bus):
		return cmds
	var clamped := clampf(linear, 0.0, 1.0)
	bus_volumes[bus] = clamped
	var cmd := Command.make(CommandKind.SET_BUS_VOLUME)
	cmd.bus = bus
	cmd.value = clamped
	cmd.secondary = linear_to_db_safe(clamped)
	cmds.append(cmd)
	return cmds


func set_bus_muted(bus: StringName, muted: bool) -> Array[Command]:
	var cmds: Array[Command] = []
	if not AudioCatalog.SHARED_BUSES.has(bus):
		return cmds
	bus_muted[bus] = muted
	var cmd := Command.make(CommandKind.SET_BUS_MUTE)
	cmd.bus = bus
	cmd.flag = muted
	cmds.append(cmd)
	return cmds


## Applies a dictionary of bus settings (for Build 022 persistent settings).
## Expected shape: { "Master": { "volume": 0.9, "muted": false }, ... }.
## Unknown bus names or fields are safely ignored.
func apply_mix_settings(settings: Dictionary) -> Array[Command]:
	var cmds: Array[Command] = []
	for bus: StringName in AudioCatalog.SHARED_BUSES:
		var entry: Variant = settings.get(bus, settings.get(String(bus)))
		if not entry is Dictionary:
			continue
		var dict: Dictionary = entry
		if dict.has("volume") and (dict["volume"] is float or dict["volume"] is int):
			cmds.append_array(set_bus_volume(bus, float(dict["volume"])))
		if dict.has("muted") and dict["muted"] is bool:
			cmds.append_array(set_bus_muted(bus, dict["muted"]))
	return cmds


func reset_mix_defaults() -> Array[Command]:
	var cmds: Array[Command] = []
	for bus: StringName in AudioCatalog.SHARED_BUSES:
		var default_vol := float(AudioCatalog.DEFAULT_BUS_VOLUMES.get(bus, 1.0))
		cmds.append_array(set_bus_volume(bus, default_vol))
		cmds.append_array(set_bus_muted(bus, false))
	return cmds


func mix_snapshot() -> Dictionary:
	var out := {}
	for bus: StringName in AudioCatalog.SHARED_BUSES:
		out[String(bus)] = {
			"volume": bus_volumes[bus],
			"muted": bus_muted[bus],
		}
	return out


func set_context(context_id: StringName, crossfade_override := -1.0) -> Array[Command]:
	if context_id != &"" and (catalog == null or not catalog.has_context(context_id)):
		return []
	base_context_id = context_id
	if overlay_context_id != &"":
		# An overlay (special event) is active; keep the new base context ready
		# for when pop_special_event() restores it.
		return []
	return _reconcile_beds(crossfade_override)


func push_special_event(context_id: StringName, crossfade_override := -1.0) -> Array[Command]:
	if context_id == &"" or catalog == null or not catalog.has_context(context_id):
		return []
	overlay_context_id = context_id
	return _reconcile_beds(crossfade_override)


func pop_special_event(crossfade_override := -1.0) -> Array[Command]:
	if overlay_context_id == &"":
		return []
	overlay_context_id = &""
	return _reconcile_beds(crossfade_override)


func enter_silence(fade_seconds := 1.5) -> Array[Command]:
	overlay_context_id = &""
	base_context_id = &""
	return _reconcile_beds(maxf(0.0, fade_seconds))


func play_cue(cue_id: StringName, options := {}) -> PlayResult:
	var res := PlayResult.new()
	if catalog == null or not catalog.has_cue(cue_id):
		res.reason = "unknown_cue"
		return res
	var cue := catalog.cue(cue_id)
	if cue.kind == AudioCatalog.KIND_MUSIC or cue.kind == AudioCatalog.KIND_AMBIENCE:
		res.reason = "use_context_for_beds"
		return res
	if suspended:
		res.reason = "suspended"
		return res
	if is_reload_guard_active() and cue.suppress_on_reload:
		res.reason = "suppressed_on_reload"
		return res
	if cue.cooldown_seconds > 0.0 and _last_played_at.has(cue_id):
		if (clock_seconds - _last_played_at[cue_id]) < cue.cooldown_seconds:
			res.reason = "cooldown"
			return res

	# Per-cue overlap / polyphony limit
	var same_cue_count := 0
	for v in active_voices:
		if v.cue_id == cue_id:
			same_cue_count += 1
	if same_cue_count >= cue.max_polyphony:
		res.reason = "polyphony_cap"
		return res

	# Record cooldown timestamp now that the cue is accepted.
	_last_played_at[cue_id] = clock_seconds

	# Emit accessible visual equivalent whenever the cue carries one, even in
	# audio-off or muted operation.
	if not cue.visual_cue.is_empty():
		var vcmd := Command.make(CommandKind.VISUAL_CUE)
		vcmd.cue_id = cue_id
		vcmd.text = cue.visual_cue
		res.commands.append(vcmd)

	if not audio_enabled or cue.is_silence():
		res.accepted = true
		res.reason = "audio_off_visual_only" if not audio_enabled else "authored_silence"
		return res

	# Global voice pool cap: evict lowest-priority oldest voice if full and
	# incoming cue has strictly higher priority; otherwise reject cleanly.
	if active_voices.size() >= MAX_CONCURRENT_SFX:
		var evict_idx := -1
		var lowest_priority := 999999
		var oldest_start := INF
		for i in active_voices.size():
			var v := active_voices[i]
			if v.priority < lowest_priority or (v.priority == lowest_priority and v.started_at < oldest_start):
				lowest_priority = v.priority
				oldest_start = v.started_at
				evict_idx = i
		if evict_idx == -1 or cue.priority <= lowest_priority:
			res.reason = "voice_pool_full"
			return res
		var evicted := active_voices[evict_idx]
		active_voices.remove_at(evict_idx)
		var stop_cmd := Command.make(CommandKind.STOP_VOICE)
		stop_cmd.voice_id = evicted.voice_id
		stop_cmd.cue_id = evicted.cue_id
		res.commands.append(stop_cmd)

	var voice := Voice.new()
	voice.voice_id = _next_voice_id
	_next_voice_id += 1
	voice.cue_id = cue_id
	voice.bus = cue.bus
	voice.priority = cue.priority
	voice.started_at = clock_seconds
	var dur := float(options.get("duration_override", cue.duration_seconds))
	voice.expires_at = clock_seconds + maxf(0.05, dur)
	active_voices.append(voice)

	var pcmd := Command.make(CommandKind.PLAY_SFX)
	pcmd.cue_id = cue_id
	pcmd.bus = cue.bus
	pcmd.voice_id = voice.voice_id
	pcmd.value = cue.volume_db
	res.commands.append(pcmd)

	if cue.has_ducking():
		var duck := DuckEntry.new()
		duck.music_db = cue.duck_music_db
		duck.ambience_db = cue.duck_ambience_db
		duck.expires_at = clock_seconds + maxf(cue.duck_hold_seconds, dur)
		_ducks.append(duck)
		res.commands.append_array(_recompute_duck())

	res.accepted = true
	res.reason = "ok"
	res.voice_id = voice.voice_id
	return res


func suspend() -> Array[Command]:
	if suspended:
		return []
	suspended = true
	return [Command.make(CommandKind.SUSPEND)]


func resume() -> Array[Command]:
	if not suspended:
		return []
	suspended = false
	return [Command.make(CommandKind.RESUME)]


func set_audio_enabled(enabled: bool) -> Array[Command]:
	if audio_enabled == enabled:
		return []
	audio_enabled = enabled
	var cmds: Array[Command] = []
	if not audio_enabled:
		active_voices.clear()
		_ducks.clear()
		current_music_duck_db = 0.0
		current_ambience_duck_db = 0.0
		active_music_cue = &""
		active_ambience_cue = &""
		cmds.append(Command.make(CommandKind.STOP_ALL_AUDIO))
	else:
		cmds.append_array(_reconcile_beds(0.5))
	return cmds


## Activates reload suppression so surprise cues (knocks, phone rings, stingers)
## do not replay solely because a save was loaded. Pass duration <= 0 for manual
## control until end_reload_guard() is called.
func begin_reload_guard(duration_seconds := 1.0) -> void:
	if duration_seconds <= 0.0:
		_reload_guard_manual = true
		_reload_guard_until = -1.0
	else:
		_reload_guard_manual = false
		_reload_guard_until = clock_seconds + duration_seconds


func end_reload_guard() -> void:
	_reload_guard_manual = false
	_reload_guard_until = -1.0


func step(delta: float) -> Array[Command]:
	var cmds: Array[Command] = []
	if delta <= 0.0 or suspended:
		return cmds
	clock_seconds += delta

	# Expire finished SFX voices
	for i in range(active_voices.size() - 1, -1, -1):
		if clock_seconds >= active_voices[i].expires_at:
			active_voices.remove_at(i)

	# Expire finished duck entries
	var duck_removed := false
	for i in range(_ducks.size() - 1, -1, -1):
		if clock_seconds >= _ducks[i].expires_at:
			_ducks.remove_at(i)
			duck_removed = true
	if duck_removed:
		cmds.append_array(_recompute_duck())

	return cmds


func _reconcile_beds(crossfade_override: float) -> Array[Command]:
	var cmds: Array[Command] = []
	var target_music := &""
	var target_ambience := &""
	var fade := 1.5

	var ctx_id := effective_context_id()
	if ctx_id != &"" and catalog != null:
		var ctx := catalog.context(ctx_id)
		if ctx != null:
			target_music = ctx.music_cue
			target_ambience = ctx.ambience_cue
			fade = ctx.crossfade_seconds

	if crossfade_override >= 0.0:
		fade = crossfade_override

	# Treat a cue whose asset is null as authored silence.
	if target_music != &"" and catalog != null:
		var mcue := catalog.cue(target_music)
		if mcue == null or mcue.is_silence():
			target_music = &""
	if target_ambience != &"" and catalog != null:
		var acue := catalog.cue(target_ambience)
		if acue == null or acue.is_silence():
			target_ambience = &""

	if not audio_enabled:
		active_music_cue = &""
		active_ambience_cue = &""
		return cmds

	if target_music != active_music_cue:
		active_music_cue = target_music
		if target_music == &"":
			var stop_m := Command.make(CommandKind.STOP_MUSIC)
			stop_m.value = fade
			cmds.append(stop_m)
		else:
			var mcue := catalog.cue(target_music)
			var play_m := Command.make(CommandKind.PLAY_MUSIC)
			play_m.cue_id = target_music
			play_m.bus = mcue.bus
			play_m.value = fade
			play_m.secondary = mcue.volume_db
			play_m.flag = mcue.loop
			cmds.append(play_m)

	if target_ambience != active_ambience_cue:
		active_ambience_cue = target_ambience
		if target_ambience == &"":
			var stop_a := Command.make(CommandKind.STOP_AMBIENCE)
			stop_a.value = fade
			cmds.append(stop_a)
		else:
			var acue := catalog.cue(target_ambience)
			var play_a := Command.make(CommandKind.PLAY_AMBIENCE)
			play_a.cue_id = target_ambience
			play_a.bus = acue.bus
			play_a.value = fade
			play_a.secondary = acue.volume_db
			play_a.flag = acue.loop
			cmds.append(play_a)

	return cmds


func _recompute_duck() -> Array[Command]:
	var target_music := 0.0
	var target_amb := 0.0
	for d in _ducks:
		target_music = minf(target_music, d.music_db)
		target_amb = minf(target_amb, d.ambience_db)
	if is_equal_approx(target_music, current_music_duck_db) and is_equal_approx(target_amb, current_ambience_duck_db):
		return []
	current_music_duck_db = target_music
	current_ambience_duck_db = target_amb
	var cmd := Command.make(CommandKind.SET_DUCK)
	cmd.value = current_music_duck_db
	cmd.secondary = current_ambience_duck_db
	return [cmd]
