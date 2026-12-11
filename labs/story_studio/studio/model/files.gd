class_name StudioFiles
extends RefCounted
## Careful file handling for workspaces and exports.
##
## A write never replaces a good file with a bad one: the text goes to a temporary file
## beside the target, is read back and compared, and only then replaces the target. The
## previous version is kept as `<name>.backup<ext>`. A failure leaves the target as it was
## and says why.

class WriteResult:
	extends RefCounted
	var ok := false
	var problem := ""


## Whole floats become ints, recursively. JSON has one number type; Godot reads every
## number as a float and would otherwise write `3` back as `3.0`.
static func normalize_numbers(value: Variant) -> Variant:
	if value is float and is_finite(value) and value == floorf(value) and absf(value) < 9.0e15:
		return int(value)
	if value is Array:
		var out: Array = []
		for item: Variant in value:
			out.append(normalize_numbers(item))
		return out
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = normalize_numbers(value[key])
		return out
	return value


## JSON text in authored key order (never sorted), two-space indent, final newline.
static func to_json(value: Variant) -> String:
	return JSON.stringify(normalize_numbers(value), "  ", false) + "\n"


## Parses JSON text; returns null and appends a problem when it is not a JSON object.
static func parse_object(text: String, source: String, problems: PackedStringArray) -> Variant:
	var json := JSON.new()
	if json.parse(text) != OK:
		problems.append("%s is not valid JSON (line %d: %s)." % [source, json.get_error_line() + 1, json.get_error_message()])
		return null
	if not json.data is Dictionary:
		problems.append("%s: the root must be a JSON object." % source)
		return null
	return normalize_numbers(json.data)


static func read_text(path: String, problems: PackedStringArray) -> Variant:
	if not FileAccess.file_exists(path):
		problems.append("File not found: %s" % path)
		return null
	var text := FileAccess.get_file_as_string(path)
	var error := FileAccess.get_open_error()
	if error != OK:
		problems.append("Could not read %s: %s" % [path, error_string(error)])
		return null
	return text


static func backup_path(path: String) -> String:
	var extension := path.get_extension()
	var base := path.get_basename()
	if base.ends_with(".storystudio"):
		return base.trim_suffix(".storystudio") + ".backup.storystudio." + extension
	return "%s.backup.%s" % [base, extension] if not extension.is_empty() else path + ".backup"


## Writes `text` to `path` safely (see class comment). With `keep_backup`, an existing
## file is kept as its backup before being replaced.
static func write_text(path: String, text: String, keep_backup := true) -> WriteResult:
	var result := WriteResult.new()
	var folder := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(folder):
		var made := DirAccess.make_dir_recursive_absolute(folder)
		if made != OK:
			result.problem = "Could not create the folder %s: %s" % [folder, error_string(made)]
			return result
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		result.problem = "Could not write %s: %s" % [temporary, error_string(FileAccess.get_open_error())]
		return result
	file.store_string(text)
	file.close()
	if FileAccess.get_file_as_string(temporary) != text:
		DirAccess.remove_absolute(temporary)
		result.problem = "Writing %s failed: the file read back differently (disk full?). Nothing was replaced." % path
		return result
	if FileAccess.file_exists(path):
		if keep_backup:
			var backup := backup_path(path)
			if FileAccess.file_exists(backup):
				DirAccess.remove_absolute(backup)
			var kept := DirAccess.rename_absolute(path, backup)
			if kept != OK:
				DirAccess.remove_absolute(temporary)
				result.problem = "Could not keep the previous version of %s as a backup (%s); nothing was replaced." % [path, error_string(kept)]
				return result
		else:
			DirAccess.remove_absolute(path)
	var moved := DirAccess.rename_absolute(temporary, path)
	if moved != OK:
		result.problem = "Could not move the new file into place at %s (%s). The new text is in %s." % [path, error_string(moved), temporary]
		return result
	result.ok = true
	return result


## The files directly in `folder` and below it, as paths relative to it ("cases/x.json").
static func list_files(folder: String) -> PackedStringArray:
	var found: PackedStringArray = []
	_collect(folder, "", found)
	found.sort()
	return found


static func _collect(root: String, relative: String, found: PackedStringArray) -> void:
	var here := root.path_join(relative) if not relative.is_empty() else root
	if not DirAccess.dir_exists_absolute(here):
		return
	for name in _entries(here, false):
		found.append(relative.path_join(name) if not relative.is_empty() else name)
	for name in _entries(here, true):
		_collect(root, relative.path_join(name) if not relative.is_empty() else name, found)


## Files (or folders) in `folder`, hidden ones included (.gdignore matters here).
static func _entries(folder: String, directories: bool) -> PackedStringArray:
	var dir := DirAccess.open(folder)
	if dir == null:
		return PackedStringArray()
	dir.include_hidden = true
	return dir.get_directories() if directories else dir.get_files()


## Removes a folder tree. Used only on folders the studio itself made.
static func remove_tree(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for name in _entries(folder, true):
		remove_tree(folder.path_join(name))
	for name in _entries(folder, false):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


## Copies a folder tree (files only, overwriting) from `source` to `target`.
static func copy_tree(source: String, target: String) -> String:
	for relative in list_files(source):
		var to := target.path_join(relative)
		DirAccess.make_dir_recursive_absolute(to.get_base_dir())
		var error := DirAccess.copy_absolute(source.path_join(relative), to)
		if error != OK:
			return "Could not copy %s: %s" % [relative, error_string(error)]
	return ""


## `path` with "." and ".." resolved and no trailing slash (absolute paths only).
static func clean(path: String) -> String:
	var simplified := path.simplify_path()
	return simplified.trim_suffix("/") if simplified.length() > 1 else simplified


## True when `path` is `folder` or lies inside it.
static func is_inside(path: String, folder: String) -> bool:
	var p := clean(path)
	var f := clean(folder)
	return p == f or p.begins_with(f + "/")
