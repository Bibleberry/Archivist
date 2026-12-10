class_name AudioMix
extends RefCounted
## What should be sounding, decided without sounding anything (Build 021): the current
## audio context (with special-event contexts layered over it and returned from), the
## one-shot voices and whether a new cue may join them, ducking, suspension, and the
## level and mute of each bus. Deterministic: time is always passed in, so tests drive
## it exactly. `AudioDirector` keeps one and makes the audio follow it.
##
## Not saved and never part of the game's state: it is derived from what the office
## presents. A reload therefore starts with no one-shot cue pending and replays no
## surprise; only the context's loops come back.

## Why a cue request was refused (or &"" when it plays).
const OK := &""
const UNKNOWN := &"unknown"
const UNAVAILABLE := &"unavailable"
const NOT_ONE_SHOT := &"not_one_shot"
const COOLDOWN := &"cooldown"
const TOO_MANY := &"too_many_voices"
const BUSY := &"no_free_voice"
const SUSPENDED := &"suspended"

## One-shot voices sounding at once across all effects and events.
const DEFAULT_POOL := 6
## A cue whose length is unknown is taken to last this long (seconds).
const FALLBACK_LENGTH := 1.0
## Contexts may be layered this deep before the oldest overlay is dropped.
const MAX_OVERLAYS := 4


class Voice:
	extends RefCounted
	var cue_id: StringName
	var slot := 0
	var priority := 0
	var started := 0.0
	var ends := 0.0
	var duck_db := 0.0


class Admission:
	extends RefCounted
	var ok := false
	var reason: StringName = OK
	## The pool slot to play in.
	var slot := -1
	## A lower-priority voice stopped to make room (its cue id), or &"".
	var replaced: StringName = &""


var catalog: AudioCatalog.Result
var pool_size := DEFAULT_POOL
var suspended := false
## Linear level (0..1) and mute of each bus, keyed by AudioCatalog.BUS_*.
var levels: Dictionary[StringName, float] = {}
var muted: Dictionary[StringName, bool] = {}

var _base: StringName = &""
var _overlays: Array[StringName] = []
var _voices: Array[Voice] = []
var _last_start: Dictionary[StringName, float] = {}


func _init(audio_catalog: AudioCatalog.Result = null, voices := DEFAULT_POOL) -> void:
	catalog = audio_catalog if audio_catalog else AudioCatalog.empty()
	pool_size = maxi(1, voices)
	for bus in AudioCatalog.BUSES:
		levels[bus] = 1.0
		muted[bus] = false


# --- Contexts ------------------------------------------------------------------------

## The context that sounds now: the newest overlay, else the base.
func context_id() -> StringName:
	return _overlays.back() if not _overlays.is_empty() else _base


func base_context_id() -> StringName:
	return _base


func overlays() -> Array[StringName]:
	return _overlays.duplicate()


func context() -> AudioCatalog.Context:
	return catalog.context(context_id())


## Sets the base context (where the player is and when). Returns true when what
## sounds changes. An unknown id, or the one already set, changes nothing: asking
## again never restarts the music.
func set_base(id: StringName) -> bool:
	if id != &"" and catalog.context(id) == null:
		return false
	if id == _base:
		return false
	var before := context_id()
	_base = id
	return context_id() != before


## Lays a special-event context over the current one until `pop_overlay`. Pushing the
## overlay already on top does nothing.
func push_overlay(id: StringName) -> bool:
	if catalog.context(id) == null or (not _overlays.is_empty() and _overlays.back() == id):
		return false
	_overlays.append(id)
	if _overlays.size() > MAX_OVERLAYS:
		_overlays.pop_front()
	return true


## Returns from an overlay (the named one, wherever it is, or the newest when &"").
## Returns true when what sounds changes.
func pop_overlay(id: StringName = &"") -> bool:
	if _overlays.is_empty():
		return false
	var before := context_id()
	if id == &"":
		_overlays.pop_back()
	else:
		var at := _overlays.rfind(id)
		if at < 0:
			return false
		_overlays.remove_at(at)
	return context_id() != before


## The music cue the current context asks for (&"" = silence, also when unavailable).
func music_cue() -> StringName:
	return _layer_cue(true)


func ambience_cue() -> StringName:
	return _layer_cue(false)


func _layer_cue(music: bool) -> StringName:
	var c := context()
	if c == null:
		return &""
	var id := c.music if music else c.ambience
	var cue := catalog.cue(id)
	return id if cue != null and cue.available else &""


# --- One-shots -----------------------------------------------------------------------

## May `id` start at `now`? On success the voice is recorded as sounding for `length`
## seconds (the caller plays it in `slot`). Refusals record nothing.
func request(id: StringName, now: float, length := FALLBACK_LENGTH) -> Admission:
	var admission := Admission.new()
	release(now)
	var cue := catalog.cue(id)
	if cue == null:
		admission.reason = UNKNOWN
		return admission
	if cue.kind != AudioCatalog.KIND_SFX and cue.kind != AudioCatalog.KIND_EVENT:
		admission.reason = NOT_ONE_SHOT
		return admission
	if not cue.available:
		admission.reason = UNAVAILABLE
		return admission
	if suspended:
		admission.reason = SUSPENDED
		return admission
	if _last_start.has(id) and now - _last_start[id] < cue.cooldown:
		admission.reason = COOLDOWN
		return admission
	var same := _voices.filter(func(v: Voice) -> bool: return v.cue_id == id)
	if same.size() >= cue.max_voices:
		admission.reason = TOO_MANY
		return admission
	var slot := _free_slot()
	if slot < 0:
		var weakest: Voice = null
		for v in _voices:
			if weakest == null or v.priority < weakest.priority \
					or (v.priority == weakest.priority and v.started < weakest.started):
				weakest = v
		if weakest == null or weakest.priority >= cue.priority:
			admission.reason = BUSY
			return admission
		slot = weakest.slot
		admission.replaced = weakest.cue_id
		_voices.erase(weakest)
	var voice := Voice.new()
	voice.cue_id = id
	voice.slot = slot
	voice.priority = cue.priority
	voice.started = now
	voice.ends = now + (length if length > 0.0 else FALLBACK_LENGTH)
	voice.duck_db = cue.duck_db
	_voices.append(voice)
	_last_start[id] = now
	admission.ok = true
	admission.slot = slot
	return admission


## Forgets voices that have finished by `now`.
func release(now: float) -> void:
	_voices = _voices.filter(func(v: Voice) -> bool: return v.ends > now)


## A voice finished (or was stopped) early.
func end_slot(slot: int) -> void:
	_voices = _voices.filter(func(v: Voice) -> bool: return v.slot != slot)


func voices() -> Array[Voice]:
	return _voices.duplicate()


func voice_count() -> int:
	return _voices.size()


## How far music and ambience are lowered now (dB, 0 or negative): the deepest duck
## of any sounding event.
func duck_db() -> float:
	var deepest := 0.0
	for v in _voices:
		deepest = minf(deepest, v.duck_db)
	return deepest


## Everything stops: voices are forgotten (none is replayed on resume).
func stop_all() -> void:
	_voices.clear()


func _free_slot() -> int:
	var used := {}
	for v in _voices:
		used[v.slot] = true
	for s in pool_size:
		if not used.has(s):
			return s
	return -1


# --- Levels --------------------------------------------------------------------------

## Linear 0..1. Unknown buses are ignored. Returns whether the bus is known.
func set_level(bus: StringName, linear: float) -> bool:
	if not levels.has(bus):
		return false
	levels[bus] = clampf(linear, 0.0, 1.0)
	return true


func set_muted(bus: StringName, mute: bool) -> bool:
	if not muted.has(bus):
		return false
	muted[bus] = mute
	return true


## The decibels a bus should be at (silence is -80).
func level_db(bus: StringName) -> float:
	var linear: float = levels.get(bus, 1.0)
	return -80.0 if linear <= 0.0001 else linear_to_db(linear)
