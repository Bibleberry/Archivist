class_name PlayerPreferences
extends Node
## The player's preferences while the application runs (Build 022): loads them from
## PreferencesStore, applies them (audio buses, window) and tells the scene that owns
## it (`changed`) so it can apply the rest (motion, reading text). The options screen
## edits them through `change` and `restore_defaults`.
##
## Command-line options are overrides for this run only, never written back:
## `--reduced-motion` (user argument) forces reduced motion on; the engine's own window
## options (`--resolution`, `--fullscreen`/`-f`, `--windowed`/`-w`, `--maximized`/`-m`,
## `--position`) leave the window as the command line set it. `--preferences=user://….cfg`
## uses another preferences file (for playtests); tests set `default_path`.

## Emitted with the effective preferences (stored ones plus this run's overrides)
## whenever they are applied.
signal changed(effective: Preferences)
## Emitted after each attempt to save, with "" or what went wrong.
signal saved(error: String)

## The file used when no `--preferences=` is given. The test runner points it at its
## own directory, so no test can read or write the player's preferences.
static var default_path := PreferencesStore.DEFAULT_PATH

## How long after the last change the file is written (a slider being dragged).
const SAVE_DELAY := 0.4
const WINDOW_ARGUMENTS: PackedStringArray = ["--resolution", "--fullscreen", "-f", "--windowed", "-w", "--maximized", "-m", "--position"]

var store: PreferencesStore
## As stored (and as the options screen shows them).
var preferences := Preferences.new()
var load_status: PreferencesStore.Status = PreferencesStore.Status.FRESH
var load_problems: PackedStringArray = []
## The last save's error, "" when the file matches what is shown.
var save_error := ""
## Forced by `--reduced-motion` for this run.
var reduced_motion_forced := false
## Why the window cannot be changed in this run ("" if it can).
var window_locked_reason := ""
var missing_buses: Array[StringName] = []

var _save_timer: Timer
var _dirty := false


## `user_args` and `engine_args` default to the real command line.
func setup(path := "", user_args: Variant = null, engine_args: Variant = null) -> void:
	var users: PackedStringArray = OS.get_cmdline_user_args() if user_args == null else user_args
	var engines: PackedStringArray = OS.get_cmdline_args() if engine_args == null else engine_args
	if path.is_empty():
		path = default_path
		for argument in users:
			if argument.begins_with("--preferences="):
				var chosen := argument.trim_prefix("--preferences=")
				if chosen.begins_with("user://") and chosen.ends_with(".cfg"):
					path = chosen
				else:
					push_warning("--preferences must be a user://….cfg path; using %s" % path)
	reduced_motion_forced = users.has("--reduced-motion")
	window_locked_reason = _window_lock(engines)
	store = PreferencesStore.new(path)
	var loaded := store.load_preferences()
	preferences = loaded.preferences
	load_status = loaded.status
	load_problems = loaded.problems
	for problem in load_problems:
		push_warning("Preferences: " + problem)


func _ready() -> void:
	if store == null:
		setup()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_DELAY
	_save_timer.timeout.connect(flush)
	add_child(_save_timer)


func _exit_tree() -> void:
	flush()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		flush()


## The preferences in force: stored ones with this run's overrides.
func effective() -> Preferences:
	var result := preferences.copy()
	if reduced_motion_forced:
		result.reduced_motion = true
	return result


## Whether this platform has a desktop window the player may resize.
static func window_supported() -> bool:
	return not (OS.has_feature("mobile") or OS.has_feature("web")) and DisplayServer.get_name() != "headless"


func can_change_window() -> bool:
	return window_supported() and window_locked_reason.is_empty()


## Applies everything (at start-up, and after each change).
func apply() -> void:
	var now := effective()
	missing_buses = SoundLevels.apply(now)
	_apply_window(now.window_mode)
	changed.emit(now)


## Replaces the stored preferences with `updated`, applies them and saves soon.
func change(updated: Preferences) -> void:
	if updated.equals(preferences):
		return
	preferences = updated.copy()
	apply()
	_dirty = true
	if _save_timer and _save_timer.is_inside_tree():
		_save_timer.start()
	else:
		flush()


## Every setting back to its default (an explicit choice), saved at once. Touches
## nothing but the preferences file.
func restore_defaults() -> void:
	preferences = Preferences.new()
	apply()
	_dirty = true
	flush()


## Writes any pending change now.
func flush() -> void:
	if _save_timer:
		_save_timer.stop()
	if not _dirty or store == null:
		return
	_dirty = false
	save_error = store.write(preferences)
	if not save_error.is_empty():
		push_warning("Preferences: " + save_error)
	saved.emit(save_error)


func _apply_window(mode: StringName) -> void:
	if not can_change_window():
		return
	var window := get_window() if is_inside_tree() else null
	if window == null:
		return
	var current := window.mode
	if mode == Preferences.FULLSCREEN:
		if current != Window.MODE_FULLSCREEN and current != Window.MODE_EXCLUSIVE_FULLSCREEN:
			# Borderless full screen, not exclusive: switching away keeps working.
			window.mode = Window.MODE_FULLSCREEN
	elif current == Window.MODE_FULLSCREEN or current == Window.MODE_EXCLUSIVE_FULLSCREEN:
		window.mode = Window.MODE_WINDOWED


static func _window_lock(engine_args: PackedStringArray) -> String:
	for argument in engine_args:
		var name := argument.split("=")[0]
		if name in WINDOW_ARGUMENTS:
			return "The window was set on the command line (%s) for this run." % name
	return ""
