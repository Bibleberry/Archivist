class_name PreferencesStore
extends RefCounted
## The player's preferences file (Build 022): `user://preferences.cfg`, one per
## device, shared by every save slot and never touched by saving or loading a game.
##
## Loading never modifies anything and never fails: a missing file gives the
## defaults (FRESH); a readable file is used, with anything unusable replaced by its
## default and reported (LOADED or REPAIRED); a file that cannot be parsed
## (UNREADABLE) or comes from a newer version (UNSUPPORTED) gives the defaults and is
## left exactly as it is until the player changes a setting. Only then is it moved
## aside (`preferences.unreadable.cfg` / `preferences.unsupported.cfg`, never deleted)
## before the new file is written.
##
## Writing (`write`): the new file goes to `preferences.tmp`, is read back and
## compared, then renamed over the old one. Any failure leaves the previous file in
## place and returns a message for the player; the settings still apply for this run.

enum Status { FRESH, LOADED, REPAIRED, UNREADABLE, UNSUPPORTED }

const DEFAULT_PATH := "user://preferences.cfg"

## Test-only fault injection: steps that fail as if the disk refused them.
## Comma-separated: &"temp" (writing the temporary file), &"verify" (reading it back),
## &"replace" (renaming it over the file), &"aside" (moving a bad file aside).
var fail_step: StringName = &""

var path: String
var temp_path: String
var _set_aside_as := ""


class LoadResult:
	extends RefCounted
	var status: Status = Status.FRESH
	var preferences: Preferences
	var problems: PackedStringArray = []


func _init(file_path := DEFAULT_PATH) -> void:
	path = file_path
	temp_path = path.get_basename() + ".tmp"


func load_preferences() -> LoadResult:
	var result := LoadResult.new()
	result.preferences = Preferences.new()
	_set_aside_as = ""
	if not FileAccess.file_exists(path):
		return result
	var text := FileAccess.get_file_as_string(path)
	var config := ConfigFile.new()
	var error := FileAccess.get_open_error()
	# Preferences hold only plain values: object constructors are refused outright.
	if error == OK and (text.contains("Object(") or text.contains("Resource(")):
		error = ERR_INVALID_DATA
	if error == OK:
		error = config.parse(text)
	if error != OK:
		result.status = Status.UNREADABLE
		result.problems.append("The preferences file could not be read (%s); defaults are in use." % error_string(error))
		_set_aside_as = path.get_basename() + ".unreadable.cfg"
		return result
	var parsed := Preferences.from_config(config)
	result.problems = parsed.problems
	if parsed.unsupported:
		result.status = Status.UNSUPPORTED
		_set_aside_as = path.get_basename() + ".unsupported.cfg"
		return result
	result.preferences = parsed.preferences
	result.status = Status.REPAIRED if not parsed.problems.is_empty() else Status.LOADED
	return result


## Where an unusable file will be moved before the next write ("" if none).
func pending_set_aside() -> String:
	return _set_aside_as


## Writes `preferences`. Returns "" on success, otherwise what went wrong.
func write(preferences: Preferences) -> String:
	var directory := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(directory):
		DirAccess.make_dir_recursive_absolute(directory)
	if not _set_aside_as.is_empty() and FileAccess.file_exists(path):
		var aside := _free_name(_set_aside_as)
		if _fails(&"aside") or DirAccess.rename_absolute(path, aside) != OK:
			return "The old preferences file could not be moved aside, so nothing was written. Your choices apply until you quit."
	_set_aside_as = ""
	var text := preferences.to_config().encode_to_text()
	var file := FileAccess.open(temp_path, FileAccess.WRITE) if not _fails(&"temp") else null
	if file == null:
		return "Preferences could not be saved (the file could not be written). Your choices apply until you quit."
	file.store_string(text)
	file.close()
	if _fails(&"verify") or FileAccess.get_file_as_string(temp_path) != text:
		DirAccess.remove_absolute(temp_path)
		return "Preferences could not be saved (the written file did not read back). Your choices apply until you quit."
	if _fails(&"replace") or DirAccess.rename_absolute(temp_path, path) != OK:
		DirAccess.remove_absolute(temp_path)
		return "Preferences could not be saved (the file could not be replaced). Your choices apply until you quit."
	return ""


func _fails(step: StringName) -> bool:
	return not fail_step.is_empty() and String(step) in String(fail_step).split(",")


## `candidate`, or a numbered variant of it if that already exists (nothing is overwritten).
static func _free_name(candidate: String) -> String:
	if not FileAccess.file_exists(candidate):
		return candidate
	var stem := candidate.get_basename()
	var extension := candidate.get_extension()
	var n := 2
	while FileAccess.file_exists("%s.%d.%s" % [stem, n, extension]):
		n += 1
	return "%s.%d.%s" % [stem, n, extension]
