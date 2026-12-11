class_name Preferences
extends RefCounted
## The player's application preferences (Build 022): sound levels, motion, reading
## text size and the desktop window. They belong to the application on this device,
## not to a game: they are never part of a save (SaveCodec, GameSession and the save
## slots know nothing of them) and are kept in their own file by PreferencesStore.
##
## Values are always valid: `from_config` clamps or replaces anything out of range,
## of the wrong type or unknown, and reports what it changed. Stored as a ConfigFile:
##
##   [preferences] version=1
##   [audio]       master_volume=80 master_muted=false  (also music_, ambience_, sfx_)
##   [motion]      reduced_motion=false
##   [reading]     text_size="standard"
##   [display]     window_mode="windowed"

const VERSION := 1

## The audio buses the settings address. Build 021 (the audio director) owns the
## production bus layout under these agreed names; see SoundLevels for missing buses.
const BUSES: Array[StringName] = [&"Master", &"Music", &"Ambience", &"SFX"]
const BUS_LABELS := {&"Master": "All sound", &"Music": "Music", &"Ambience": "Ambience", &"SFX": "Sound effects"}
const DEFAULT_VOLUME := {&"Master": 80, &"Music": 70, &"Ambience": 70, &"SFX": 80}
const VOLUME_STEP := 5

## Reading text sizes, as steps from each reader's own standard size.
const TEXT_SIZES: Array[StringName] = [&"smaller", &"standard", &"larger", &"largest"]
const TEXT_SIZE_LABELS := {&"smaller": "Smaller", &"standard": "Standard", &"larger": "Larger", &"largest": "Largest"}
const TEXT_SIZE_OFFSETS := {&"smaller": -1, &"standard": 0, &"larger": 1, &"largest": 2}

const WINDOWED := &"windowed"
const FULLSCREEN := &"fullscreen"
const WINDOW_MODES: Array[StringName] = [WINDOWED, FULLSCREEN]

## Volume, 0-100, per bus.
var volume: Dictionary[StringName, int] = {}
var muted: Dictionary[StringName, bool] = {}
var reduced_motion := false
var text_size: StringName = &"standard"
var window_mode: StringName = WINDOWED


class Parsed:
	extends RefCounted
	var preferences: Preferences
	## True when the file says it comes from a newer version this build cannot read.
	var unsupported := false
	## What was missing, out of range or not understood, for the player.
	var problems: PackedStringArray = []


func _init() -> void:
	for bus in BUSES:
		volume[bus] = DEFAULT_VOLUME[bus]
		muted[bus] = false


func copy() -> Preferences:
	var other := Preferences.new()
	other.volume = volume.duplicate()
	other.muted = muted.duplicate()
	other.reduced_motion = reduced_motion
	other.text_size = text_size
	other.window_mode = window_mode
	return other


func equals(other: Preferences) -> bool:
	return other != null and volume == other.volume and muted == other.muted \
		and reduced_motion == other.reduced_motion and text_size == other.text_size \
		and window_mode == other.window_mode


func is_default() -> bool:
	return equals(Preferences.new())


## The bus's level in decibels, including its mute (−80 dB is silence).
func volume_db(bus: StringName) -> float:
	if muted.get(bus, false) or volume.get(bus, 0) <= 0:
		return -80.0
	return maxf(linear_to_db(volume[bus] / 100.0), -80.0)


## How many steps from a reader's standard text size.
func text_offset() -> int:
	return TEXT_SIZE_OFFSETS.get(text_size, 0)


func set_volume(bus: StringName, value: int) -> void:
	if bus in BUSES:
		volume[bus] = clampi(value, 0, 100)


# --- Storage ---------------------------------------------------------------------

func to_config() -> ConfigFile:
	var config := ConfigFile.new()
	config.set_value("preferences", "version", VERSION)
	for bus in BUSES:
		var key := String(bus).to_lower()
		config.set_value("audio", key + "_volume", volume[bus])
		config.set_value("audio", key + "_muted", muted[bus])
	config.set_value("motion", "reduced_motion", reduced_motion)
	config.set_value("reading", "text_size", String(text_size))
	config.set_value("display", "window_mode", String(window_mode))
	return config


## Reads preferences from `config`, never failing: whatever cannot be used is
## replaced by its default (or clamped) and reported. A file from a newer version is
## not interpreted at all: defaults, with `unsupported` set.
static func from_config(config: ConfigFile) -> Parsed:
	var parsed := Parsed.new()
	var prefs := Preferences.new()
	parsed.preferences = prefs
	var version: Variant = config.get_value("preferences", "version", null)
	if version == null:
		parsed.problems.append("The file has no version; read as version %d." % VERSION)
	elif not version is int:
		parsed.problems.append("The version is not a number; read as version %d." % VERSION)
	elif version > VERSION:
		parsed.unsupported = true
		parsed.problems.append("The file is from a newer version of Archivist (%d); defaults are used and it is kept." % version)
		return parsed
	elif version < 1:
		parsed.problems.append("The version %d is not valid; read as version %d." % [version, VERSION])
	for bus in BUSES:
		var key := String(bus).to_lower()
		var level: Variant = config.get_value("audio", key + "_volume", prefs.volume[bus])
		if level is float and is_finite(level):
			level = roundi(level)
		if not level is int:
			parsed.problems.append("%s volume was not a number; reset to %d%%." % [BUS_LABELS[bus], prefs.volume[bus]])
		else:
			if level < 0 or level > 100:
				parsed.problems.append("%s volume %d was out of range; kept within 0-100." % [BUS_LABELS[bus], level])
			prefs.volume[bus] = clampi(level, 0, 100)
		prefs.muted[bus] = _bool(config, "audio", key + "_muted", false, "%s mute" % BUS_LABELS[bus], parsed.problems)
	prefs.reduced_motion = _bool(config, "motion", "reduced_motion", false, "Reduced motion", parsed.problems)
	var size: Variant = config.get_value("reading", "text_size", "standard")
	if (size is String or size is StringName) and StringName(size) in TEXT_SIZES:
		prefs.text_size = StringName(size)
	else:
		parsed.problems.append("Reading text size \"%s\" is not known; reset to Standard." % str(size))
	var mode: Variant = config.get_value("display", "window_mode", "windowed")
	if (mode is String or mode is StringName) and StringName(mode) in WINDOW_MODES:
		prefs.window_mode = StringName(mode)
	else:
		parsed.problems.append("Window mode \"%s\" is not known; reset to a window." % str(mode))
	return parsed


static func _bool(config: ConfigFile, section: String, key: String, fallback: bool, label: String, problems: PackedStringArray) -> bool:
	var value: Variant = config.get_value(section, key, fallback)
	if value is bool:
		return value
	problems.append("%s was not true or false; reset to %s." % [label, "on" if fallback else "off"])
	return fallback
