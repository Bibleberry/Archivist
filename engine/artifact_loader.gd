class_name ArtifactLoader
extends RefCounted
## Parses and validates artifact JSON (docs/schema.md §4, schema_version 1).
##
## An artifact is a photograph, an illustration or an object, shown through one or more
## authored views. Only what this build can present is accepted; any other field is an
## error, so an unsupported idea (hotspots, measurements, 3D) is never silently
## ignored:
## - `id` (`artifact_…`), `type` (photograph, illustration or object) and a non-empty
##   neutral `title` are required; `description` and `origin` are optional neutral,
##   player-facing strings;
## - `storage` is "specimen_cabinet" (the default) or "desk_drawer", with `drawer`
##   naming the desk drawer it is found in (never available by default);
## - `views` is a non-empty array of {id (`view_…`), label, artwork, thumbnail,
##   transcription}; view IDs are unique within the file (LibraryLoader checks them
##   across the library). An object has at least two views: a thing held in the hand
##   is seen from more than one side;
## - artwork and thumbnail are null (placeholder) or imported Texture2D resources under
##   res://assets/;
## - `authoring` is an optional object for the author's own records (for example the
##   intended identification and the attributes it rests on). It is validated as an
##   object and never shown in the game. `provenance` and `tags` follow the book
##   convention.

const KEYS: PackedStringArray = [
	"schema_version", "id", "type", "title", "description", "origin", "storage", "drawer",
	"unlocked_by_default", "views", "authoring", "provenance", "tags",
]
const VIEW_KEYS: PackedStringArray = ["id", "label", "artwork", "thumbnail", "transcription"]


class Result:
	extends RefCounted
	var artifact: ArtifactData
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return artifact != null and errors.is_empty()


static func load_file(path: String) -> Result:
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(path, errors, "Artifact")
	return _failure(errors) if data == null else parse_dictionary(data, path)


static func parse_dictionary(data: Dictionary, source: String) -> Result:
	var errors: PackedStringArray = []
	var artifact := ArtifactData.new()
	artifact.source_path = source

	ContentChecks.check_schema_version(data, errors)
	ContentChecks.check_known_keys(data, KEYS, "", errors)
	if ContentChecks.check_id(data.get("id"), "artifact", "id", errors):
		artifact.id = StringName(data["id"])
	var type: Variant = data.get("type")
	if not (type is String and ArtifactData.TYPES.has(type)):
		errors.append("type %s is not an artifact type (expected one of: %s)." % [
			ContentChecks.describe(type), ", ".join(ArtifactData.TYPES)])
	else:
		artifact.type = type
	if ContentChecks.is_non_empty_string(data.get("title")):
		artifact.title = data["title"]
	else:
		errors.append("title must be a non-empty string.")
	for key: String in ["description", "origin"]:
		ContentChecks.check_optional(data, key, TYPE_STRING, errors)
		if data.get(key) is String:
			artifact.set(key, data[key])
	var storage: Variant = data.get("storage")
	if storage != null and storage != ArtifactData.STORAGE_CABINET and storage != DeskData.STORAGE:
		errors.append("storage %s is not supported (artifacts are kept in the \"%s\" or a \"%s\")." % [
			ContentChecks.describe(storage), ArtifactData.STORAGE_CABINET, DeskData.STORAGE])
	elif storage != null:
		artifact.storage = storage
	ContentChecks.check_optional(data, "unlocked_by_default", TYPE_BOOL, errors)
	artifact.unlocked_by_default = data.get("unlocked_by_default") == true
	artifact.drawer = BookLoader.parse_drawer(data, artifact.storage, artifact.unlocked_by_default, errors)
	for key: String in ["authoring", "provenance"]:
		ContentChecks.check_optional(data, key, TYPE_DICTIONARY, errors)
	ContentChecks.check_string_array(data.get("tags"), "tags", errors)
	_parse_views(data.get("views"), artifact, errors)

	if not errors.is_empty():
		return _failure(ContentChecks.prefixed(source, errors))
	var result := Result.new()
	result.artifact = artifact
	return result


static func _parse_views(raw: Variant, artifact: ArtifactData, errors: PackedStringArray) -> void:
	if not (raw is Array and not raw.is_empty()):
		errors.append("views must be a non-empty array.")
		return
	var seen: Dictionary[StringName, bool] = {}
	for i in (raw as Array).size():
		var where := "views[%d]" % i
		var entry: Variant = raw[i]
		if not entry is Dictionary:
			errors.append("%s must be an object." % where)
			continue
		var count := errors.size()
		var view := ArtifactView.new()
		ContentChecks.check_known_keys(entry, VIEW_KEYS, where + ".", errors)
		if not ContentChecks.check_id(entry.get("id"), "view", where + ".id", errors):
			pass
		elif seen.has(StringName(entry["id"])):
			errors.append("%s.id \"%s\" is duplicated." % [where, entry["id"]])
		else:
			view.id = StringName(entry["id"])
			seen[view.id] = true
			where = "view \"%s\"" % view.id
		if ContentChecks.is_non_empty_string(entry.get("label")):
			view.label = entry["label"]
		else:
			errors.append("%s: label must be a non-empty string." % where)
		if ContentChecks.check_asset(entry.get("artwork"), where + ": artwork", errors, "Texture2D"):
			view.artwork = entry["artwork"]
		if ContentChecks.check_asset(entry.get("thumbnail"), where + ": thumbnail", errors, "Texture2D"):
			view.thumbnail = entry["thumbnail"]
		ContentChecks.check_optional(entry, "transcription", TYPE_STRING, errors)
		if entry.get("transcription") is String:
			view.transcription = entry["transcription"]
		if errors.size() == count:
			artifact.views.append(view)
	if artifact.type == ArtifactData.TYPE_OBJECT and (raw as Array).size() < 2:
		errors.append("an object needs at least two views (for example its front and its back).")


static func _failure(messages: PackedStringArray) -> Result:
	var result := Result.new()
	result.errors = messages
	return result
