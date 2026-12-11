class_name AudioDirector
extends Node
## Reusable Godot audio director and mixer wrapping AudioState.
##
## Manages the four shared buses (Master, Music, Ambience, SFX), two A/B
## crossfade decks for Music and Ambience, a fixed bounded pool of SFX players
## (no runaway nodes), smooth ducking, focus/suspend/resume, audio-off mode,
## and accessible visual cue signals. Does not create a global gameplay event
## bus and does not persist user preferences (Build 022 owns settings storage).

const DEFAULT_MANIFEST_PATH := "res://content/audio/audio_manifest.json"
const BUS_MASTER := AudioCatalog.BUS_MASTER
const BUS_MUSIC := AudioCatalog.BUS_MUSIC
const BUS_AMBIENCE := AudioCatalog.BUS_AMBIENCE
const BUS_SFX := AudioCatalog.BUS_SFX

const DUCK_ATTACK_SPEED := 14.0
const DUCK_RELEASE_SPEED := 3.5

signal visual_cue_triggered(cue_id: StringName, text: String)
signal state_changed()
signal command_executed(command: AudioState.Command)

## When true, losing window focus or pausing the app suspends playback cleanly.
@export var suspend_on_focus_loss: bool = true
## Optional override for tests so crossfades complete without waiting.
static var instant_fades_default: bool = false

var state: AudioState
var last_load_errors: PackedStringArray = []

var _music_players: Array[AudioStreamPlayer] = []
var _ambience_players: Array[AudioStreamPlayer] = []
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_voice_ids: PackedInt32Array = []

var _music_active_deck: int = 0
var _music_target_db: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var _music_gain: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var _music_fade_rate: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])

var _ambience_active_deck: int = 0
var _ambience_target_db: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var _ambience_gain: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var _ambience_fade_rate: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])

var _applied_music_duck_db: float = 0.0
var _applied_ambience_duck_db: float = 0.0

var _stream_cache: Dictionary[StringName, AudioStream] = {}
var _paused_by_suspend: Array[AudioStreamPlayer] = []
var _initialized: bool = false


func _ready() -> void:
	_ensure_initialized()


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	ensure_shared_buses()
	if state == null:
		state = AudioState.new()
	_build_player_pools()
	_sync_all_buses_to_server()


## Guarantees Master, Music, Ambience, and SFX exist in AudioServer with safe
## defaults. Safe to call repeatedly from any scene (e.g. HistorianOffice).
static func ensure_shared_buses() -> void:
	for bus_name: StringName in AudioCatalog.SHARED_BUSES:
		var idx := AudioServer.get_bus_index(bus_name)
		if idx == -1:
			AudioServer.add_bus()
			idx = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			if bus_name != BUS_MASTER:
				AudioServer.set_bus_send(idx, BUS_MASTER)
			var default_linear := float(AudioCatalog.DEFAULT_BUS_VOLUMES.get(bus_name, 1.0))
			AudioServer.set_bus_volume_db(idx, AudioState.linear_to_db_safe(default_linear))
			AudioServer.set_bus_mute(idx, false)


func _build_player_pools() -> void:
	if not _music_players.is_empty():
		return
	for i in 2:
		var mp := AudioStreamPlayer.new()
		mp.name = "MusicDeck%d" % i
		mp.bus = BUS_MUSIC
		mp.volume_db = AudioState.SILENCE_DB
		add_child(mp)
		_music_players.append(mp)

		var ap := AudioStreamPlayer.new()
		ap.name = "AmbienceDeck%d" % i
		ap.bus = BUS_AMBIENCE
		ap.volume_db = AudioState.SILENCE_DB
		add_child(ap)
		_ambience_players.append(ap)

	_sfx_voice_ids.resize(AudioState.MAX_CONCURRENT_SFX)
	for i in AudioState.MAX_CONCURRENT_SFX:
		var sp := AudioStreamPlayer.new()
		sp.name = "SfxVoice%d" % i
		sp.bus = BUS_SFX
		add_child(sp)
		_sfx_players.append(sp)
		_sfx_voice_ids[i] = 0


func load_manifest(path := DEFAULT_MANIFEST_PATH) -> AudioLoader.Result:
	_ensure_initialized()
	var result := AudioLoader.load_file(path)
	last_load_errors = result.errors
	if result.is_ok():
		set_catalog(result.catalog)
	return result


func set_catalog(catalog: AudioCatalog) -> void:
	_ensure_initialized()
	_stream_cache.clear()
	state.catalog = catalog
	state_changed.emit()


func set_context(context_id: StringName, crossfade_override := -1.0) -> void:
	_ensure_initialized()
	var fade := 0.0 if instant_fades_default else crossfade_override
	_execute_commands(state.set_context(context_id, fade))


func push_special_event(context_id: StringName, crossfade_override := -1.0) -> void:
	_ensure_initialized()
	var fade := 0.0 if instant_fades_default else crossfade_override
	_execute_commands(state.push_special_event(context_id, fade))


func pop_special_event(crossfade_override := -1.0) -> void:
	_ensure_initialized()
	var fade := 0.0 if instant_fades_default else crossfade_override
	_execute_commands(state.pop_special_event(fade))


func enter_silence(fade_seconds := 1.5) -> void:
	_ensure_initialized()
	var fade := 0.0 if instant_fades_default else fade_seconds
	_execute_commands(state.enter_silence(fade))


func play_cue(cue_id: StringName, options := {}) -> AudioState.PlayResult:
	_ensure_initialized()
	var result := state.play_cue(cue_id, options)
	_execute_commands(result.commands)
	return result


# --- Mixer interface (for Build 022 persistent settings & temporary demo UI) ---

func set_bus_volume(bus: StringName, linear: float) -> void:
	_ensure_initialized()
	_execute_commands(state.set_bus_volume(bus, linear))


func get_bus_volume(bus: StringName) -> float:
	_ensure_initialized()
	return state.get_bus_volume(bus)


func set_bus_muted(bus: StringName, muted: bool) -> void:
	_ensure_initialized()
	_execute_commands(state.set_bus_muted(bus, muted))


func is_bus_muted(bus: StringName) -> bool:
	_ensure_initialized()
	return state.is_bus_muted(bus)


func apply_mix_settings(settings: Dictionary) -> void:
	_ensure_initialized()
	_execute_commands(state.apply_mix_settings(settings))


func reset_mix_defaults() -> void:
	_ensure_initialized()
	_execute_commands(state.reset_mix_defaults())


func set_audio_enabled(enabled: bool) -> void:
	_ensure_initialized()
	_execute_commands(state.set_audio_enabled(enabled))


func suspend() -> void:
	_ensure_initialized()
	_execute_commands(state.suspend())


func resume() -> void:
	_ensure_initialized()
	_execute_commands(state.resume())


func begin_reload_guard(duration_seconds := 1.0) -> void:
	_ensure_initialized()
	state.begin_reload_guard(duration_seconds)
	state_changed.emit()


func end_reload_guard() -> void:
	_ensure_initialized()
	state.end_reload_guard()
	state_changed.emit()


func player_count() -> int:
	return _music_players.size() + _ambience_players.size() + _sfx_players.size()


func active_sfx_player_count() -> int:
	var count := 0
	for p in _sfx_players:
		if p.playing and not p.stream_paused:
			count += 1
	return count


func cached_stream_count() -> int:
	return _stream_cache.size()


func _notification(what: int) -> void:
	if not suspend_on_focus_loss:
		return
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			suspend()
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			resume()


func _process(delta: float) -> void:
	if not _initialized or state == null:
		return
	var clamped_delta := minf(delta, 0.25)
	var cmds := state.step(clamped_delta)
	if not cmds.is_empty():
		_execute_commands(cmds)
	if state.suspended:
		return
	_update_duck_smoothing(clamped_delta)
	_update_bed_decks(_music_players, _music_gain, _music_fade_rate, _music_target_db, _applied_music_duck_db, clamped_delta)
	_update_bed_decks(_ambience_players, _ambience_gain, _ambience_fade_rate, _ambience_target_db, _applied_ambience_duck_db, clamped_delta)


func _execute_commands(cmds: Array[AudioState.Command]) -> void:
	if cmds.is_empty():
		return
	for cmd in cmds:
		match cmd.kind:
			AudioState.CommandKind.SET_BUS_VOLUME:
				var idx := AudioServer.get_bus_index(cmd.bus)
				if idx != -1:
					AudioServer.set_bus_volume_db(idx, cmd.secondary)
			AudioState.CommandKind.SET_BUS_MUTE:
				var idx := AudioServer.get_bus_index(cmd.bus)
				if idx != -1:
					AudioServer.set_bus_mute(idx, cmd.flag)
			AudioState.CommandKind.PLAY_MUSIC:
				_start_bed_cue(true, cmd.cue_id, cmd.value, cmd.secondary)
			AudioState.CommandKind.STOP_MUSIC:
				_stop_bed(true, cmd.value)
			AudioState.CommandKind.PLAY_AMBIENCE:
				_start_bed_cue(false, cmd.cue_id, cmd.value, cmd.secondary)
			AudioState.CommandKind.STOP_AMBIENCE:
				_stop_bed(false, cmd.value)
			AudioState.CommandKind.PLAY_SFX:
				_play_sfx_voice(cmd.cue_id, cmd.bus, cmd.voice_id, cmd.value)
			AudioState.CommandKind.STOP_VOICE:
				_stop_sfx_voice(cmd.voice_id)
			AudioState.CommandKind.SET_DUCK:
				if instant_fades_default:
					_applied_music_duck_db = cmd.value
					_applied_ambience_duck_db = cmd.secondary
			AudioState.CommandKind.SUSPEND:
				_pause_all_players()
			AudioState.CommandKind.RESUME:
				_resume_paused_players()
			AudioState.CommandKind.STOP_ALL_AUDIO:
				_stop_all_players()
			AudioState.CommandKind.VISUAL_CUE:
				visual_cue_triggered.emit(cmd.cue_id, cmd.text)
		command_executed.emit(cmd)
	state_changed.emit()


func _sync_all_buses_to_server() -> void:
	for bus: StringName in AudioCatalog.SHARED_BUSES:
		var idx := AudioServer.get_bus_index(bus)
		if idx != -1:
			AudioServer.set_bus_volume_db(idx, AudioState.linear_to_db_safe(state.get_bus_volume(bus)))
			AudioServer.set_bus_mute(idx, state.is_bus_muted(bus))


func _start_bed_cue(is_music: bool, cue_id: StringName, fade_seconds: float, volume_db: float) -> void:
	if state.catalog == null:
		return
	var cue := state.catalog.cue(cue_id)
	if cue == null or cue.is_silence():
		_stop_bed(is_music, fade_seconds)
		return
	var stream := _load_stream(cue)
	if stream == null:
		return

	var players := _music_players if is_music else _ambience_players
	var gains := _music_gain if is_music else _ambience_gain
	var rates := _music_fade_rate if is_music else _ambience_fade_rate
	var targets := _music_target_db if is_music else _ambience_target_db
	var old_deck := _music_active_deck if is_music else _ambience_active_deck
	var new_deck := 1 - old_deck
	if is_music:
		_music_active_deck = new_deck
	else:
		_ambience_active_deck = new_deck

	var effective_fade := 0.0 if instant_fades_default else maxf(0.0, fade_seconds)
	var rate := 0.0 if effective_fade <= 0.001 else 1.0 / effective_fade

	# Fade out old deck
	if players[old_deck].playing:
		if effective_fade <= 0.001:
			gains[old_deck] = 0.0
			rates[old_deck] = 0.0
			players[old_deck].stop()
		else:
			rates[old_deck] = -rate

	# Start new deck
	var player := players[new_deck]
	player.bus = cue.bus
	player.stream = stream
	targets[new_deck] = volume_db
	if effective_fade <= 0.001:
		gains[new_deck] = 1.0
		rates[new_deck] = 0.0
		var duck := _applied_music_duck_db if is_music else _applied_ambience_duck_db
		player.volume_db = volume_db + duck
	else:
		gains[new_deck] = 0.0
		rates[new_deck] = rate
		player.volume_db = AudioState.SILENCE_DB
	player.stream_paused = state.suspended
	player.play()
	if state.suspended and not _paused_by_suspend.has(player):
		_paused_by_suspend.append(player)


func _stop_bed(is_music: bool, fade_seconds: float) -> void:
	var players := _music_players if is_music else _ambience_players
	var gains := _music_gain if is_music else _ambience_gain
	var rates := _music_fade_rate if is_music else _ambience_fade_rate
	var effective_fade := 0.0 if instant_fades_default else maxf(0.0, fade_seconds)
	for i in players.size():
		if not players[i].playing:
			gains[i] = 0.0
			rates[i] = 0.0
			continue
		if effective_fade <= 0.001:
			gains[i] = 0.0
			rates[i] = 0.0
			players[i].stop()
		else:
			rates[i] = -1.0 / effective_fade


func _play_sfx_voice(cue_id: StringName, bus: StringName, voice_id: int, volume_db: float) -> void:
	if state.catalog == null:
		return
	var cue := state.catalog.cue(cue_id)
	if cue == null or cue.is_silence():
		return
	var stream := _load_stream(cue)
	if stream == null:
		return

	var slot := -1
	for i in _sfx_players.size():
		if not _sfx_players[i].playing:
			slot = i
			break
	if slot == -1:
		slot = 0  # Bounded pool fallback (AudioState already enforces priority cap)

	var player := _sfx_players[slot]
	player.bus = bus
	player.stream = stream
	player.volume_db = volume_db
	player.stream_paused = false
	_sfx_voice_ids[slot] = voice_id
	player.play()


func _stop_sfx_voice(voice_id: int) -> void:
	for i in _sfx_players.size():
		if _sfx_voice_ids[i] == voice_id:
			_sfx_players[i].stop()
			_sfx_voice_ids[i] = 0
			return


func _pause_all_players() -> void:
	_paused_by_suspend.clear()
	for group in [_music_players, _ambience_players, _sfx_players]:
		for p: AudioStreamPlayer in group:
			if p.playing and not p.stream_paused:
				p.stream_paused = true
				_paused_by_suspend.append(p)


func _resume_paused_players() -> void:
	for p in _paused_by_suspend:
		if is_instance_valid(p) and p.playing:
			p.stream_paused = false
	_paused_by_suspend.clear()


func _stop_all_players() -> void:
	_paused_by_suspend.clear()
	for i in _music_players.size():
		_music_players[i].stop()
		_music_gain[i] = 0.0
		_music_fade_rate[i] = 0.0
	for i in _ambience_players.size():
		_ambience_players[i].stop()
		_ambience_gain[i] = 0.0
		_ambience_fade_rate[i] = 0.0
	for i in _sfx_players.size():
		_sfx_players[i].stop()
		_sfx_voice_ids[i] = 0


func _update_duck_smoothing(delta: float) -> void:
	var m_target := state.current_music_duck_db
	var m_speed := DUCK_ATTACK_SPEED if m_target < _applied_music_duck_db else DUCK_RELEASE_SPEED
	_applied_music_duck_db = lerpf(_applied_music_duck_db, m_target, clampf(delta * m_speed, 0.0, 1.0))

	var a_target := state.current_ambience_duck_db
	var a_speed := DUCK_ATTACK_SPEED if a_target < _applied_ambience_duck_db else DUCK_RELEASE_SPEED
	_applied_ambience_duck_db = lerpf(_applied_ambience_duck_db, a_target, clampf(delta * a_speed, 0.0, 1.0))


func _update_bed_decks(
	players: Array[AudioStreamPlayer],
	gains: PackedFloat32Array,
	rates: PackedFloat32Array,
	targets: PackedFloat32Array,
	duck_db: float,
	delta: float
) -> void:
	for i in players.size():
		var p := players[i]
		if not p.playing:
			continue
		if rates[i] != 0.0:
			gains[i] = clampf(gains[i] + rates[i] * delta, 0.0, 1.0)
			if gains[i] <= 0.0 and rates[i] < 0.0:
				gains[i] = 0.0
				rates[i] = 0.0
				p.stop()
				continue
			if gains[i] >= 1.0 and rates[i] > 0.0:
				gains[i] = 1.0
				rates[i] = 0.0
		var fade_db := AudioState.linear_to_db_safe(gains[i])
		p.volume_db = maxf(AudioState.SILENCE_DB, targets[i] + fade_db + duck_db)


func _load_stream(cue: AudioCatalog.Cue) -> AudioStream:
	if _stream_cache.has(cue.id):
		return _stream_cache[cue.id]
	if cue.asset_path.is_empty():
		return null
	if not ResourceLoader.exists(cue.asset_path):
		push_warning("AudioDirector: missing audio asset for %s: %s" % [cue.id, cue.asset_path])
		return null
	var loaded := ResourceLoader.load(cue.asset_path)
	if not loaded is AudioStream:
		push_warning("AudioDirector: resource is not an AudioStream for %s: %s" % [cue.id, cue.asset_path])
		return null
	var stream: AudioStream = loaded
	if cue.loop:
		if stream is AudioStreamWAV:
			var wav: AudioStreamWAV = (stream as AudioStreamWAV).duplicate()
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			var total_samples := int(round(wav.get_length() * float(wav.mix_rate)))
			if total_samples > 0:
				wav.loop_end = total_samples
			stream = wav
		elif stream is AudioStreamOggVorbis:
			var ogg: AudioStreamOggVorbis = (stream as AudioStreamOggVorbis).duplicate()
			ogg.loop = true
			stream = ogg
	_stream_cache[cue.id] = stream
	return stream
