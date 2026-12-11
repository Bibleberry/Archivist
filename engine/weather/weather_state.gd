class_name WeatherState
extends RefCounted
## A weather condition, as a host chooses it. Pure data: there is no clock, no
## randomness and no forecast here. A host (a story event, a chapter, a test) picks a
## condition; presentation follows. Weather is orthogonal to the hour: nothing here
## knows whether it is day, twilight or night (see AmbientPhase).
##
## A condition is turned into a "look": a handful of 0..1 presentation amounts that
## the views draw from. Looks blend linearly, which is how WeatherDirector makes
## changes smooth.

const CLEAR := &"clear"
const OVERCAST := &"overcast"
const RAIN := &"rain"
const MIST := &"mist"
const CONDITIONS: Array[StringName] = [CLEAR, OVERCAST, RAIN, MIST]

## The keys of a look, all 0..1.
## cloud: cloud cover; rain: falling rain; mist: low mist; wind: how much things move
## sideways; wet: wet surfaces and drops on glass; dim: how much daylight is lost;
## motion: 1 when decorative motion runs, 0 for authored stillness.
const LOOK_KEYS: Array[StringName] = [&"cloud", &"rain", &"mist", &"wind", &"wet", &"dim", &"motion"]

## Named presets: [condition, intensity, wind, still].
const PRESETS := {
	&"clear": [CLEAR, 0.0, 0.25, false],
	&"still": [CLEAR, 0.0, 0.0, true],
	&"overcast": [OVERCAST, 0.6, 0.3, false],
	&"light_rain": [RAIN, 0.35, 0.15, false],
	&"heavy_rain": [RAIN, 0.9, 0.35, false],
	&"wind_rain": [RAIN, 0.6, 0.85, false],
	&"mist": [MIST, 0.7, 0.05, false],
}
const PRESET_ORDER: Array[StringName] = [&"clear", &"still", &"overcast", &"light_rain", &"heavy_rain", &"wind_rain", &"mist"]

var condition: StringName = CLEAR
## How heavy the condition is (cloud for overcast, rain for rain, density for mist).
var intensity := 0.5
## 0 still air .. 1 gusty.
var wind := 0.2
## Authored stillness: decorative motion stops and ambience asks for silence.
var still := false
## The preset this came from, or "" when authored as values (for captions and tests).
var preset_id: StringName = &""


static func make(p_condition: StringName, p_intensity := 0.5, p_wind := 0.2, p_still := false) -> WeatherState:
	var s := WeatherState.new()
	s.condition = p_condition
	s.intensity = p_intensity
	s.wind = p_wind
	s.still = p_still
	return s


## A named preset, or null if there is none by that name.
static func preset(name: StringName) -> WeatherState:
	if not PRESETS.has(name):
		return null
	var p: Array = PRESETS[name]
	var s := make(p[0], p[1], p[2], p[3])
	s.preset_id = name
	return s


func is_valid() -> bool:
	return CONDITIONS.has(condition) and intensity >= 0.0 and intensity <= 1.0 \
		and wind >= 0.0 and wind <= 1.0


func duplicate_state() -> WeatherState:
	var s := make(condition, intensity, wind, still)
	s.preset_id = preset_id
	return s


func equals(other: WeatherState) -> bool:
	return other != null and other.condition == condition and is_equal_approx(other.intensity, intensity) \
		and is_equal_approx(other.wind, wind) and other.still == still


func to_dict() -> Dictionary:
	return {"condition": String(condition), "intensity": intensity, "wind": wind, "still": still}


## Reads a dictionary (as a host or a content file might give it). Returns null and
## appends to errors when it is not a valid condition.
static func from_dict(d: Dictionary, errors: PackedStringArray) -> WeatherState:
	var s := WeatherState.new()
	s.condition = StringName(str(d.get("condition", "")))
	s.intensity = float(d.get("intensity", 0.5))
	s.wind = float(d.get("wind", 0.2))
	s.still = bool(d.get("still", false))
	if not s.is_valid():
		errors.append("not a valid weather state: %s" % JSON.stringify(d))
		return null
	return s


func describe() -> String:
	var words := {CLEAR: "Clear", OVERCAST: "Overcast", RAIN: "Rain", MIST: "Mist"}
	var text: String = words.get(condition, String(condition))
	if condition == RAIN:
		text = ("Heavy rain" if intensity >= 0.7 else "Light rain" if intensity < 0.45 else "Rain")
	if still:
		text += ", still air"
	elif wind >= 0.6:
		text += ", windy"
	return text


## The presentation amounts for this condition. Independent of the hour.
func look() -> Dictionary:
	var i := clampf(intensity, 0.0, 1.0)
	var l := {&"cloud": 0.08, &"rain": 0.0, &"mist": 0.0, &"wind": 0.0 if still else wind,
		&"wet": 0.0, &"dim": 0.0, &"motion": 0.0 if still else 1.0}
	match condition:
		OVERCAST:
			l[&"cloud"] = 0.5 + 0.5 * i
			l[&"dim"] = 0.12 + 0.18 * i
		RAIN:
			l[&"cloud"] = 0.8 + 0.2 * i
			l[&"rain"] = maxf(0.15, i)
			l[&"wet"] = 0.55 + 0.45 * i
			l[&"dim"] = 0.22 + 0.2 * i
		MIST:
			l[&"cloud"] = 0.55
			l[&"mist"] = 0.3 + 0.7 * i
			l[&"wet"] = 0.2
			l[&"dim"] = 0.12 + 0.1 * i
	return l


static func blend_looks(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for k: StringName in LOOK_KEYS:
		out[k] = lerpf(float(a.get(k, 0.0)), float(b.get(k, 0.0)), t)
	return out
