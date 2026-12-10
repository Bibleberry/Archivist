class_name TelephoneStore
extends RefCounted
## The telephone prototype's own save (Build 019): one JSON file beside, never inside,
## the game's save slot, so the prototype changes no production save format. Written
## through a temporary file and a rename, so an interrupted write leaves the last good
## save. A save that does not validate against the loaded calls is set aside (renamed
## with ".rejected") and the line starts afresh; the reasons are returned.

var path: String


func _init(save_path: String) -> void:
	path = save_path


func exists() -> bool:
	return not path.is_empty() and FileAccess.file_exists(path)


## Restores `line` from the file, if there is one. Returns the problems (empty when the
## file was absent or restored cleanly).
func load_into(line: TelephoneLine) -> PackedStringArray:
	if not exists():
		return PackedStringArray()
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(path, errors, "Telephone save")
	if data != null:
		errors = line.restore(data)
	if not errors.is_empty():
		DirAccess.rename_absolute(path, path + ".rejected")
	return errors


func save(line: TelephoneLine) -> Error:
	if path.is_empty():
		return OK
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(line.to_dictionary(), "\t") + "\n")
	file.close()
	return DirAccess.rename_absolute(temp, path)


func remove() -> void:
	for p in [path, path + ".tmp", path + ".rejected"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
