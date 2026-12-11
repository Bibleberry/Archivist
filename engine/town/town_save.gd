class_name TownSave
extends RefCounted
## The prototype's own save slot (default user://town_map_demo.json), separate from the
## game's save so the demonstration never touches it. Holds the TownKnowledge record
## and the mock host's flags. Writes go to a temporary file first, then replace the
## slot, so a failed write leaves the previous save intact.

const DEFAULT_PATH := "user://town_map_demo.json"


class Loaded:
	extends RefCounted
	var knowledge: TownKnowledge
	var host_flags: Dictionary = {}
	## Empty when loaded or when no save existed (fresh start).
	var errors: PackedStringArray = []
	var existed := false


static func write(path: String, knowledge: TownKnowledge, host_flags: Dictionary) -> Error:
	var record := knowledge.to_dict()
	record["host_flags"] = host_flags.duplicate()
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(record, "\t"))
	file.close()
	return DirAccess.rename_absolute(temp, path)


## Loads the slot. A missing slot starts fresh; an unreadable or impossible one also
## starts fresh but reports why (the file is left in place for inspection).
static func read(path: String, town: TownMap) -> Loaded:
	var loaded := Loaded.new()
	if not FileAccess.file_exists(path):
		loaded.knowledge = TownKnowledge.new(town)
		return loaded
	loaded.existed = true
	var errors: PackedStringArray = []
	var raw: Variant = ContentChecks.load_json_object(path, errors, "Town save")
	var knowledge: TownKnowledge = null
	if raw != null:
		knowledge = TownKnowledge.from_dict(town, raw, errors)
		var flags: Variant = (raw as Dictionary).get("host_flags", {})
		if flags is Dictionary and errors.is_empty():
			loaded.host_flags = flags
	loaded.errors = errors
	loaded.knowledge = knowledge if knowledge != null else TownKnowledge.new(town)
	return loaded


static func erase(path: String) -> void:
	for candidate in [path, path + ".tmp"]:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(candidate)
