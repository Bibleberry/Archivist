class_name AudioDirector
extends Node
## Plays the game's sound (Build 021, issue #58) with Godot's own players and buses:
## context music and ambience that crossfade as the context changes, one-shot effects
## and authored events in a bounded pool, ducking under salient events, suspension and
## per-bus levels. What should sound is decided by an `AudioMix` (deterministic, no
## audio); this node only makes the players follow it.
##
## Buses: Master, Music, Ambience, SFX (effects and events). `ensure_buses()` creates
## any that the project's bus layout lacks, so the names are always there.
##
## Interface for the settings build (022): `set_bus_volume(bus, linear)` and
## `set_bus_mute(bus, mute)` (or the static `apply_bus_volume` / `apply_bus_mute`,
## which need no director). Levels here are never saved.
##
## Hosts (the office, a workshop, later the title screen, interludes or travel) tell it
## *where and when* with `set_context`, lay a special event over that with
## `push_context` and return with `pop_context`, and ask for a one-shot with
## `play_cue`. It owns no clock, schedule or story decision.
##
## Accessibility: whenever a cue that carries a caption is played, or would have been
## but audio is off, suspended or the sound is missing, `cue_shown` is emitted so the
## host can show an equivalent. Repeats refused as too soon are not shown again.

## A cue with a caption sounded (or would have): show an equivalent.
signal cue_shown(cue_id: StringName, caption: String)
## The context that sounds changed (after set/push/pop).
signal context_changed(context_id: StringName)

## Multiplies every fade; 0 makes changes immediate (tests).
static var fade_scale_default := 1.0
## Start with the Master bus muted (`--mute-audio`, or tests).
static var start_muted_default := false

const SILENT_DB := -80.0
## How quickly music and ambience follow a duck (seconds).
const DUCK_SECONDS := 0.25
## Effect voices sounding at once.
const POOL_SIZE := AudioMix.DEFAULT_POOL

var fade_scale := fade_scale_default
## Desktop games keep sounding in the background by default; set true to suspend
## whenever the window loses focus. Mobile pause/resume always suspends.
var suspend_on_focus_loss := false
var mix: AudioMix
## Why the last play_cue was refused (AudioMix reasons; &"" when it played).
var last_refusal: StringName = &""
## Cues whose sound could not be loaded at runtime (reported once each).
var failed_sources: PackedStringArray = []

var _music: Layer
var _ambience: Layer
var _sfx: Array[AudioStreamPlayer] = []
var _streams: Dictionary[StringName, AudioStream] = {}
var _duck := 0.0
var _clock_override := -1.0


## One of the two continuous layers (music or ambience): two players so one can fade
## in while the other fades out.
class Layer:
	extends RefCounted
	var players: Array[AudioStreamPlayer] = []
	var cues: Array[StringName] = [&"", &""]
	var gains: Array[float] = [0.0, 0.0]
	var tweens: Array[Tween] = [null, null]
	var active := 0

	func cue() -> StringName:
		return cues[active]


func _init(catalog: AudioCatalog.Result = null) -> void:
	mix = AudioMix.new(catalog, POOL_SIZE)


func _ready() -> void:
	ensure_buses()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music = _make_layer("Music", AudioCatalog.BUS_MUSIC)
	_ambience = _make_layer("Ambience", AudioCatalog.BUS_AMBIENCE)
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.name = "Effect%d" % i
		p.bus = AudioCatalog.BUS_SFX
		p.finished.connect(_on_effect_finished.bind(i))
		add_child(p)
		_sfx.append(p)
	if start_muted_default or OS.get_cmdline_user_args().has("--mute-audio"):
		set_bus_mute(AudioCatalog.BUS_MASTER, true)
	_apply_layers(0.0)


## Replaces the catalog (stops what sounds, keeps levels and context names that still
## exist).
func use_catalog(catalog: AudioCatalog.Result) -> void:
	var base := mix.base_context_id()
	var levels := mix.levels.duplicate()
	var muted := mix.muted.duplicate()
	stop_all()
	mix = AudioMix.new(catalog, POOL_SIZE)
	mix.levels = levels
	mix.muted = muted
	_streams.clear()
	mix.set_base(base)
	_apply_layers(0.0)


# --- Buses -----------------------------------------------------------------------------

## Creates Music, Ambience and SFX (each sending to Master) if the layout lacks them.
static func ensure_buses() -> void:
	for bus: StringName in AudioCatalog.BUSES:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var at := AudioServer.bus_count - 1
			AudioServer.set_bus_name(at, bus)
			AudioServer.set_bus_send(at, AudioCatalog.BUS_MASTER)


## Sets a bus's level (linear 0..1) directly on the AudioServer. For the settings build.
static func apply_bus_volume(bus: StringName, linear: float) -> bool:
	ensure_buses()
	var at := AudioServer.get_bus_index(bus)
	if at < 0:
		return false
	linear = clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_volume_db(at, SILENT_DB if linear <= 0.0001 else linear_to_db(linear))
	return true


static func apply_bus_mute(bus: StringName, mute: bool) -> bool:
	ensure_buses()
	var at := AudioServer.get_bus_index(bus)
	if at < 0:
		return false
	AudioServer.set_bus_mute(at, mute)
	return true


func set_bus_volume(bus: StringName, linear: float) -> bool:
	return mix.set_level(bus, linear) and apply_bus_volume(bus, mix.levels[bus])


func set_bus_mute(bus: StringName, mute: bool) -> bool:
	return mix.set_muted(bus, mute) and apply_bus_mute(bus, mute)


func bus_volume(bus: StringName) -> float:
	return mix.levels.get(bus, 1.0)


func is_bus_muted(bus: StringName) -> bool:
	return mix.muted.get(bus, false)


# --- Contexts --------------------------------------------------------------------------

## Where and when the player is. Asking for the context already set changes nothing.
func set_context(id: StringName) -> bool:
	var changed := mix.set_base(id)
	if changed:
		_context_changed()
	return changed


## A special-event context laid over the current one (until `pop_context`).
func push_context(id: StringName) -> bool:
	var changed := mix.push_overlay(id)
	if changed:
		_context_changed()
	return changed


## Returns from a special-event context to whatever it was laid over.
func pop_context(id: StringName = &"") -> bool:
	var changed := mix.pop_overlay(id)
	if changed:
		_context_changed()
	return changed


func context_id() -> StringName:
	return mix.context_id()


func _context_changed() -> void:
	var c := mix.context()
	_apply_layers(c.fade if c else 1.0)
	context_changed.emit(mix.context_id())


## The music cue now sounding (fading in or steady), &"" in silence.
func music_cue() -> StringName:
	return _music.cue() if _music else &""


func ambience_cue() -> StringName:
	return _ambience.cue() if _ambience else &""


## Players of a layer that are currently playing (0, 1 during a crossfade's overlap: 2).
func music_players_playing() -> int:
	return _music.players.filter(func(p: AudioStreamPlayer) -> bool: return p.playing).size() if _music else 0


func ambience_players_playing() -> int:
	return _ambience.players.filter(func(p: AudioStreamPlayer) -> bool: return p.playing).size() if _ambience else 0


## The players (for tests and the workshop): music A/B, ambience A/B.
func music_players() -> Array[AudioStreamPlayer]:
	return _music.players


func ambience_players() -> Array[AudioStreamPlayer]:
	return _ambience.players


func effect_players() -> Array[AudioStreamPlayer]:
	return _sfx


func is_crossfading() -> bool:
	for layer in [_music, _ambience]:
		for t: Tween in layer.tweens:
			if t != null and t.is_valid() and t.is_running():
				return true
	return false


# --- One-shots -------------------------------------------------------------------------

## Plays an effect or event cue. Returns false when refused (see `last_refusal`).
func play_cue(id: StringName) -> bool:
	var cue := mix.catalog.cue(id)
	var stream := _stream_for(cue) if cue else null
	if cue != null and cue.available and stream == null:
		cue.available = false
	var admission := mix.request(id, _now(), stream.get_length() if stream else 0.0)
	last_refusal = admission.reason
	if cue != null and not cue.caption.is_empty() and (admission.ok
			or admission.reason == AudioMix.UNAVAILABLE or admission.reason == AudioMix.SUSPENDED):
		cue_shown.emit(id, cue.caption)
	if not admission.ok:
		return false
	var player := _sfx[admission.slot]
	player.stop()
	player.stream = stream
	player.volume_db = cue.volume_db
	player.bus = cue.bus()
	if is_inside_tree():
		player.play()
	_set_duck_target()
	return true


func voice_count() -> int:
	mix.release(_now())
	return mix.voice_count()


func _on_effect_finished(slot: int) -> void:
	mix.end_slot(slot)
	_set_duck_target()


# --- Suspension ------------------------------------------------------------------------

## Pauses everything where it is (the app went to the background). One-shot requests
## while suspended are refused; nothing queued plays on resume.
func suspend() -> void:
	if mix.suspended:
		return
	mix.suspended = true
	for p in _all_players():
		p.stream_paused = true


func resume() -> void:
	if not mix.suspended:
		return
	mix.suspended = false
	for p in _all_players():
		p.stream_paused = false


func is_suspended() -> bool:
	return mix.suspended


## Stops every sound at once; the context's loops come back on the next change or
## `restore_context()`.
func stop_all() -> void:
	mix.stop_all()
	for layer in [_music, _ambience]:
		if layer == null:
			continue
		for i in 2:
			_kill_tween(layer, i)
			layer.players[i].stop()
			layer.cues[i] = &""
			layer.gains[i] = 0.0
	for p in _sfx:
		p.stop()
	_duck = 0.0


## Starts the current context's loops again (after stop_all), without a fade.
func restore_context() -> void:
	_apply_layers(0.0)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			suspend()
		NOTIFICATION_APPLICATION_RESUMED:
			resume()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			if suspend_on_focus_loss:
				suspend()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			if suspend_on_focus_loss:
				resume()
		NOTIFICATION_PREDELETE:
			_streams.clear()


# --- Playing the layers ----------------------------------------------------------------

func _process(delta: float) -> void:
	mix.release(_now())
	var target := mix.duck_db()
	if not is_equal_approx(_duck, target):
		# Covers a full 60 dB in DUCK_SECONDS; shallower ducks arrive sooner.
		_duck = target if fade_scale <= 0.0 else move_toward(_duck, target, 60.0 * delta / (DUCK_SECONDS * fade_scale))
	_refresh_volumes()


func _set_duck_target() -> void:
	if fade_scale <= 0.0:
		_duck = mix.duck_db()
	_refresh_volumes()


## The duck applied now (dB).
func current_duck_db() -> float:
	return _duck


func _apply_layers(fade: float) -> void:
	if _music == null:
		return
	_switch(_music, mix.music_cue(), fade)
	_switch(_ambience, mix.ambience_cue(), fade)
	_refresh_volumes()


func _switch(layer: Layer, wanted: StringName, fade: float) -> void:
	var seconds := fade * fade_scale
	if layer.cue() == wanted:
		var a := layer.active
		if wanted != &"" and layer.gains[a] < 1.0:
			_fade(layer, a, 1.0, seconds)  # a fade out was reversed
		return
	var old := layer.active
	var other := 1 - old
	layer.active = other
	if layer.cues[old] != &"":
		_fade(layer, old, 0.0, seconds)
	_kill_tween(layer, other)
	layer.cues[other] = wanted
	var p := layer.players[other]
	p.stop()
	if wanted == &"":
		layer.gains[other] = 0.0
		return
	var cue := mix.catalog.cue(wanted)
	var stream := _stream_for(cue)
	if stream == null:
		layer.cues[other] = &""
		layer.gains[other] = 0.0
		return
	p.stream = stream
	layer.gains[other] = 0.0 if seconds > 0.0 else 1.0
	_refresh_volumes()
	if is_inside_tree():
		p.play()
		p.stream_paused = mix.suspended
	_fade(layer, other, 1.0, seconds)


func _fade(layer: Layer, index: int, to: float, seconds: float) -> void:
	_kill_tween(layer, index)
	if seconds <= 0.0 or not is_inside_tree():
		_set_gain(layer, index, to)
		return
	var t := create_tween()
	t.tween_method(func(g: float) -> void: _set_gain(layer, index, g), layer.gains[index], to, seconds)
	layer.tweens[index] = t


func _set_gain(layer: Layer, index: int, gain: float) -> void:
	layer.gains[index] = gain
	if gain <= 0.0 and index != layer.active:
		layer.players[index].stop()
		layer.cues[index] = &""
	_refresh_volumes()


func _kill_tween(layer: Layer, index: int) -> void:
	if layer.tweens[index] != null:
		layer.tweens[index].kill()
		layer.tweens[index] = null


func _refresh_volumes() -> void:
	for layer in [_music, _ambience]:
		if layer == null:
			continue
		for i in 2:
			var cue := mix.catalog.cue(layer.cues[i])
			var g: float = layer.gains[i]
			layer.players[i].volume_db = SILENT_DB if cue == null or g <= 0.0001 \
				else cue.volume_db + linear_to_db(g) + _duck


func _make_layer(label: String, bus: StringName) -> Layer:
	var layer := Layer.new()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.name = "%s%s" % [label, "AB"[i]]
		p.bus = bus
		p.volume_db = SILENT_DB
		# Formats that cannot loop natively replay when they end, while still wanted.
		p.finished.connect(func() -> void:
			if layer.cues[i] != &"" and layer.gains[i] > 0.0 and is_inside_tree():
				p.play())
		add_child(p)
		layer.players.append(p)
	return layer


func _all_players() -> Array[AudioStreamPlayer]:
	var all: Array[AudioStreamPlayer] = []
	if _music:
		all.append_array(_music.players)
		all.append_array(_ambience.players)
	all.append_array(_sfx)
	return all


## The stream for a cue, loaded once; null when it cannot be had (reported once).
func _stream_for(cue: AudioCatalog.Cue) -> AudioStream:
	if cue == null or not cue.available:
		return null
	if _streams.has(cue.id):
		return _streams[cue.id]
	var stream: AudioStream = null
	if cue.is_synth():
		stream = SynthSounds.stream(cue.synth_name())
	elif ResourceLoader.exists(cue.source):
		stream = load(cue.source) as AudioStream
	if stream == null:
		if not failed_sources.has(String(cue.id)):
			failed_sources.append(String(cue.id))
			push_warning("Audio cue \"%s\": could not load %s; it stays silent." % [cue.id, cue.source])
		return null
	stream = _with_loop(stream, cue.loop)
	_streams[cue.id] = stream
	return stream


static func _with_loop(stream: AudioStream, loop: bool) -> AudioStream:
	if stream is AudioStreamOggVorbis or stream is AudioStreamMP3:
		if stream.get("loop") != loop:
			stream = stream.duplicate()
			stream.set("loop", loop)
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		var looping := wav.loop_mode != AudioStreamWAV.LOOP_DISABLED
		if looping != loop:
			wav = wav.duplicate()
			if loop:
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_begin = 0
				wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
			elif not loop:
				wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
			stream = wav
	return stream


## Seconds, for cooldowns and voice lengths. Tests may pin it with `set_clock`.
func _now() -> float:
	return _clock_override if _clock_override >= 0.0 else Time.get_ticks_msec() / 1000.0


## Pins the director's clock (tests); a negative value returns to real time.
func set_clock(seconds: float) -> void:
	_clock_override = seconds
