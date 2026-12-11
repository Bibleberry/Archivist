class_name AmbientPhase
extends RefCounted
## The hour of the light, as a host supplies it: day, twilight or night. This lab owns
## no clock: Build 013's session owns the phase, and the game's OfficeLight its look.
## AmbientPhase only turns a phase into a palette. Weather never changes the phase,
## and the phase never changes the weather.

const DAY := &"day"
const TWILIGHT := &"twilight"
const NIGHT := &"night"
const PHASES: Array[StringName] = [DAY, TWILIGHT, NIGHT]

const _PALETTES := {
	DAY: {
		&"sky_top": Color(0.45, 0.63, 0.82), &"sky_low": Color(0.80, 0.87, 0.91),
		&"cloud_sky": Color(0.66, 0.68, 0.70), &"cloud": Color(0.93, 0.93, 0.94),
		&"ambient": Color(1, 1, 1), &"lamp": 0.0, &"daylight": 1.0,
		&"rain": Color(0.86, 0.9, 0.98), &"far": Color(0.55, 0.6, 0.66),
	},
	TWILIGHT: {
		&"sky_top": Color(0.22, 0.27, 0.46), &"sky_low": Color(0.89, 0.62, 0.47),
		&"cloud_sky": Color(0.42, 0.38, 0.44), &"cloud": Color(0.72, 0.6, 0.62),
		&"ambient": Color(0.82, 0.72, 0.72), &"lamp": 0.55, &"daylight": 0.45,
		&"rain": Color(0.85, 0.78, 0.8), &"far": Color(0.36, 0.33, 0.4),
	},
	NIGHT: {
		&"sky_top": Color(0.04, 0.06, 0.13), &"sky_low": Color(0.12, 0.16, 0.26),
		&"cloud_sky": Color(0.1, 0.11, 0.15), &"cloud": Color(0.2, 0.22, 0.28),
		&"ambient": Color(0.42, 0.47, 0.62), &"lamp": 1.0, &"daylight": 0.0,
		&"rain": Color(0.62, 0.68, 0.82), &"far": Color(0.12, 0.13, 0.18),
	},
}


static func is_phase(phase: StringName) -> bool:
	return PHASES.has(phase)


static func palette(phase: StringName) -> Dictionary:
	return _PALETTES.get(phase, _PALETTES[DAY])


## Maps a look of the game's OfficeLight (Build 013) to a phase, for integration.
static func from_office_look(office_look: StringName) -> StringName:
	match office_look:
		&"twilight":
			return TWILIGHT
		&"lamplight":
			return NIGHT
	return DAY
