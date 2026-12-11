class_name WeatherDirector
extends Node
## Holds the one current weather and makes changes smooth. A host calls set_weather;
## views read current_look(). The director never picks weather itself, never runs a
## clock of its own beyond the transition, and is not saved. Several views share one
## director, so every perspective shows the same weather.
##
## Audio belongs to the audio host (Build 021): the director only *requests* ambience,
## as a dictionary of cue id -> level 0..1, emitted once per change. An empty
## dictionary with the key "ambience.silence" asks for authored silence.

signal weather_changed(state: WeatherState)
signal ambience_requested(cues: Dictionary)

## Seconds a change takes. reduced_motion keeps a short fade (state stays meaningful).
var transition_seconds := 4.0
var reduced_motion_seconds := 1.0
var reduced_motion := false

var state: WeatherState = WeatherState.preset(&"clear")
var _from: Dictionary = state.look()
var _to: Dictionary = state.look()
var _progress := 1.0
var _last_cues: Dictionary = {}


func _process(delta: float) -> void:
	advance(delta)


## Changes the weather. Returns false (and changes nothing) for an invalid state.
## Setting the same weather again does nothing and emits nothing.
func set_weather(new_state: WeatherState, instant := false) -> bool:
	if new_state == null or not new_state.is_valid():
		return false
	if new_state.equals(state):
		if instant:
			_progress = 1.0
		return true
	_from = current_look()
	state = new_state.duplicate_state()
	_to = state.look()
	_progress = 1.0 if instant else 0.0
	weather_changed.emit(state)
	var cues := ambience_for(state)
	if cues != _last_cues:
		_last_cues = cues
		ambience_requested.emit(cues)
	return true


func set_preset(name: StringName, instant := false) -> bool:
	return set_weather(WeatherState.preset(name), instant)


func advance(delta: float) -> void:
	if _progress >= 1.0:
		return
	var seconds := reduced_motion_seconds if reduced_motion else transition_seconds
	_progress = 1.0 if seconds <= 0.0 else minf(1.0, _progress + delta / seconds)


func is_transitioning() -> bool:
	return _progress < 1.0


func progress() -> float:
	return _progress


func current_look() -> Dictionary:
	return WeatherState.blend_looks(_from, _to, smoothstep(0.0, 1.0, _progress))


func last_ambience() -> Dictionary:
	return _last_cues.duplicate()


## The ambience this weather asks of the audio host. Pure.
static func ambience_for(s: WeatherState) -> Dictionary:
	var cues := {}
	if s.still and s.condition != WeatherState.RAIN:
		return {&"ambience.silence": 1.0}
	match s.condition:
		WeatherState.RAIN:
			cues[&"ambience.rain"] = snappedf(0.3 + 0.7 * s.intensity, 0.01)
		WeatherState.MIST:
			cues[&"ambience.hush"] = snappedf(0.4 * s.intensity, 0.01)
		_:
			cues[&"ambience.air"] = 0.25
	if not s.still and s.wind >= 0.3:
		cues[&"ambience.wind"] = snappedf(s.wind, 0.01)
	return cues
