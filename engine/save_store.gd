class_name SaveStore
extends RefCounted
## One local save slot on disk: a primary file, a known-good backup and a temporary
## file used while writing (architecture §6). Knows files, not game rules: whether
## a file's contents are usable is decided by the `validate` callable
## (data: Variant) -> SaveCodec.Decoded, normally SaveCodec.decode bound to the
## loaded content.
##
## Writing (`write`):
##   1. write the new save to the temporary file and read it back; it must be
##      byte-identical and pass `validate`;
##   2. if the current primary is valid, copy it over the backup (so the backup is
##      always the last known-good save); an invalid primary is moved aside to
##      `*.unreadable.json` instead, never copied over the backup or deleted;
##   3. rename the temporary file over the primary (an atomic replace).
## Any failure stops the write and returns an error, leaving the previous valid
## progress on disk (in the primary, or in the backup if the primary was unreadable).
##
## Loading (`load_slot`):
##   - no files: FRESH;
##   - valid primary: LOADED;
##   - primary from a newer build or other content: BLOCKED. The backup is not used
##     in its place, because writing would then replace a save this build cannot
##     read;
##   - primary missing or invalid, valid backup: RECOVERED (the caller sets the bad
##     primary aside and writes the recovered state);
##   - otherwise UNREADABLE. Nothing is ever modified while loading.
##
## Resetting (`reset`, an explicit player choice): moves the primary and the backup
## aside to `*.reset.json`. It succeeds only if every existing file was moved; if
## any move fails, the files already moved are put back, so the slot is left as it
## was. The result says where every file is, and a caller must not write a fresh
## save unless the reset succeeded.

enum LoadStatus { FRESH, LOADED, RECOVERED, BLOCKED, UNREADABLE }

## Test-only fault injection: make the named steps fail as if the disk had refused
## them. Comma-separated; write steps &"temp", &"backup", &"replace"; reset steps
## &"reset_primary", &"reset_backup" (moving that file aside) and &"reset_rollback"
## (putting a moved file back after a failed reset).
var fail_step: StringName = &""

var primary_path: String
var backup_path: String
var temp_path: String
var _validate: Callable


class LoadResult:
	extends RefCounted
	var status: LoadStatus = LoadStatus.FRESH
	## The decoded state that was loaded (LOADED or RECOVERED).
	var decoded: SaveCodec.Decoded
	## For BLOCKED: the reason the primary (or backup) cannot be used.
	var blocked_status: SaveCodec.Status = SaveCodec.Status.OK
	## Human-readable problems with the files that could not be used.
	var problems: PackedStringArray = []


class ResetResult:
	extends RefCounted
	## True only when every existing primary and backup file was moved aside, so the
	## slot is empty and a fresh save may be written.
	var ok := false
	## Where each file that existed before the reset is now: original path -> path.
	var locations: Dictionary[String, String] = {}
	## Files sitting at a set-aside path (all of them on success; on failure, any
	## that could not be put back).
	var kept: PackedStringArray = []
	## What went wrong, for the player. Empty on success.
	var problems: PackedStringArray = []


func _init(path: String, validate: Callable) -> void:
	primary_path = path
	var stem := path.get_basename()
	backup_path = stem + ".backup.json"
	temp_path = stem + ".tmp"
	_validate = validate


func load_slot() -> LoadResult:
	var result := LoadResult.new()
	var has_primary := FileAccess.file_exists(primary_path)
	var has_backup := FileAccess.file_exists(backup_path)
	if not has_primary and not has_backup:
		return result
	if has_primary:
		var primary := _read(primary_path)
		if primary.is_ok():
			result.status = LoadStatus.LOADED
			result.decoded = primary
			return result
		if primary.status == SaveCodec.Status.NEWER_VERSION or primary.status == SaveCodec.Status.OTHER_CONTENT:
			result.status = LoadStatus.BLOCKED
			result.blocked_status = primary.status
			result.problems = _describe(primary_path, primary.errors)
			return result
		result.problems.append_array(_describe(primary_path, primary.errors))
	else:
		result.problems.append("%s is missing." % primary_path)
	if has_backup:
		var backup := _read(backup_path)
		if backup.is_ok():
			result.status = LoadStatus.RECOVERED
			result.decoded = backup
			return result
		if backup.status == SaveCodec.Status.NEWER_VERSION or backup.status == SaveCodec.Status.OTHER_CONTENT:
			result.status = LoadStatus.BLOCKED
			result.blocked_status = backup.status
			result.problems.append_array(_describe(backup_path, backup.errors))
			return result
		result.problems.append_array(_describe(backup_path, backup.errors))
	result.status = LoadStatus.UNREADABLE
	return result


## Writes `data` as the new primary save. Returns OK, or the error that stopped it.
func write(data: Dictionary) -> Error:
	var error := DirAccess.make_dir_recursive_absolute(primary_path.get_base_dir())
	if error != OK:
		return error
	var text := JSON.stringify(data, "  ", false)

	# 1. Temporary file, read back and validated.
	if _fails(&"temp"):
		return ERR_FILE_CANT_WRITE
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_string(text)
	file.flush()
	error = file.get_error()
	file.close()
	if not stored or (error != OK and error != ERR_FILE_EOF):
		DirAccess.remove_absolute(temp_path)
		return ERR_FILE_CANT_WRITE
	if FileAccess.get_file_as_string(temp_path) != text or not _read(temp_path).is_ok():
		DirAccess.remove_absolute(temp_path)
		return ERR_FILE_CORRUPT

	# 2. Keep the current primary as the known-good backup, or set it aside.
	if FileAccess.file_exists(primary_path):
		if _read(primary_path).is_ok():
			error = ERR_FILE_CANT_WRITE if _fails(&"backup") else DirAccess.copy_absolute(primary_path, backup_path)
			if error != OK:
				DirAccess.remove_absolute(temp_path)
				return error
		elif set_aside(primary_path, "unreadable").is_empty():
			DirAccess.remove_absolute(temp_path)
			return ERR_FILE_CANT_WRITE

	# 3. Atomic replace.
	error = ERR_FILE_CANT_WRITE if _fails(&"replace") else DirAccess.rename_absolute(temp_path, primary_path)
	if error != OK:
		DirAccess.remove_absolute(temp_path)
	return error


## Moves a file out of the way without deleting it, to `<stem>.<label>.json` (or a
## numbered variant if that exists). Returns the new path, or "" on failure.
func set_aside(path: String, label: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var stem := path.get_basename()
	var target := "%s.%s.json" % [stem, label]
	var n := 2
	while FileAccess.file_exists(target):
		target = "%s.%s-%d.json" % [stem, label, n]
		n += 1
	return target if DirAccess.rename_absolute(path, target) == OK else ""


## Explicit player-chosen reset: moves the primary and backup aside (nothing is
## deleted) so a fresh game can be saved. All or nothing: if any existing file
## cannot be moved, those already moved are put back and `ok` is false. Only a
## put-back that itself fails leaves a file at its set-aside path, reported in
## `kept`, `locations` and `problems`. Nothing is ever deleted or overwritten.
func reset() -> ResetResult:
	var result := ResetResult.new()
	var moved: Array[PackedStringArray] = []
	for path: String in [primary_path, backup_path]:
		if FileAccess.file_exists(path):
			result.locations[path] = path
	for path: String in result.locations.keys():
		var step := &"reset_primary" if path == primary_path else &"reset_backup"
		var target := "" if _fails(step) else set_aside(path, "reset")
		if target.is_empty() or FileAccess.file_exists(path) or not FileAccess.file_exists(target):
			result.problems.append("%s could not be moved aside, so it was left where it is." % path.get_file())
			break
		moved.append(PackedStringArray([path, target]))
		result.locations[path] = target

	if result.problems.is_empty():
		result.ok = true
		for pair in moved:
			result.kept.append(pair[1])
		return result

	# Partial reset: put back whatever was moved, so the slot is exactly as before.
	for pair in moved:
		var original := pair[0]
		var target := pair[1]
		if not _fails(&"reset_rollback") and not FileAccess.file_exists(original) \
				and DirAccess.rename_absolute(target, original) == OK and FileAccess.file_exists(original):
			result.locations[original] = original
		else:
			result.kept.append(target)
			result.problems.append("%s could not be put back; it is kept, unchanged, at %s." % [
				original.get_file(), target])
	return result


func _fails(step: StringName) -> bool:
	return not fail_step.is_empty() and String(fail_step).split(",").has(String(step))


func _read(path: String) -> SaveCodec.Decoded:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		var empty := SaveCodec.Decoded.new()
		var open_error := FileAccess.get_open_error()
		empty.errors.append("the file is empty." if open_error == OK else "could not be read: %s." % error_string(open_error))
		return empty
	var json := JSON.new()
	if json.parse(text) != OK:
		var corrupt := SaveCodec.Decoded.new()
		corrupt.errors.append("malformed JSON at line %d: %s (the file may be truncated)." % [
			json.get_error_line() + 1, json.get_error_message()])
		return corrupt
	return _validate.call(json.data)


static func _describe(path: String, errors: PackedStringArray) -> PackedStringArray:
	var messages: PackedStringArray = []
	for message in errors:
		messages.append("%s: %s" % [path.get_file(), message])
	return messages
