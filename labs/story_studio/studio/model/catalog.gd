class_name StudioCatalog
extends RefCounted
## A read-only index of what already exists in the game project: the resources of its
## library (books and their pages, maps and their pins, artifacts and their views,
## characters, cases, events, the desk's drawers) and its imported pictures. The author
## links to these by ID instead of redefining them.
##
## The catalog reads the game's JSON as data, from the game folder on disk; it never
## runs or copies the game's code, and it never writes there. It is a convenience for
## picking and checking references: the game's own LibraryLoader (run by the bridge)
## remains the authority on whether an export is valid.

class Entry:
	extends RefCounted
	var id: String
	## book, page, map, pin, artifact, view, character, case, event, drawer, asset
	var kind: String
	var label: String
	## For a page: its book; a pin: its map; a view: its artifact; a drawer: the desk.
	var parent: String = ""
	## res:// path of the file that holds the record ("" for pages, pins, views, assets).
	var path: String = ""
	## The record's JSON (books, maps, artifacts, characters, cases, events), unchanged.
	var raw: Dictionary = {}


var game_root := ""
var library_path := "res://content/library.json"
var library_id := ""
var entries: Dictionary[String, Entry] = {}
## IDs per kind, in library order.
var order: Dictionary[String, PackedStringArray] = {}
var problems: PackedStringArray = []
var desk_path := ""
var desk_id := ""
var bible_id := ""
## Book keys of the ASV (ScriptureCorpus.BOOK_KEYS), read from the dataset's index.
var scripture_books: PackedStringArray = []


static func load_from(root: String, manifest := "res://content/library.json") -> StudioCatalog:
	var catalog := StudioCatalog.new()
	catalog.game_root = StudioFiles.clean(root)
	catalog.library_path = manifest
	catalog._load()
	return catalog


func is_loaded() -> bool:
	return not entries.is_empty()


func has(id: String) -> bool:
	return entries.has(id)


func entry(id: String) -> Entry:
	return entries.get(id)


func ids(kind: String) -> PackedStringArray:
	return order.get(kind, PackedStringArray())


## Absolute file path for a res:// path in the game project.
func absolute(res_path: String) -> String:
	return game_root.path_join(res_path.trim_prefix("res://"))


## True when a res:// asset exists in the game project and has been imported (the
## game's loaders accept only imported textures).
func asset_exists(res_path: String) -> bool:
	if not res_path.begins_with("res://"):
		return false
	var file := absolute(res_path)
	return FileAccess.file_exists(file) and FileAccess.file_exists(file + ".import")


func _load() -> void:
	if not FileAccess.file_exists(game_root.path_join("project.godot")):
		problems.append("No Godot project at %s: references to the game's content cannot be checked." % game_root)
		return
	var manifest: Variant = _read(library_path)
	if manifest == null:
		return
	library_id = str(manifest.get("id", ""))
	for list_name: String in ["books", "maps", "artifacts", "characters", "cases", "events"]:
		var list: Variant = manifest.get(list_name, [])
		if not list is Array:
			continue
		for item: Variant in list:
			if item is Dictionary and item.get("path") is String:
				_load_record(list_name.trim_suffix("s"), item["path"])
	var desk: Variant = manifest.get("desk")
	if desk is Dictionary and desk.get("path") is String:
		desk_path = desk["path"]
		var raw: Variant = _read(desk_path)
		if raw is Dictionary:
			desk_id = str(raw.get("id", ""))
			for drawer: Variant in raw.get("drawers", []):
				if drawer is Dictionary:
					_add(str(drawer.get("id", "")), "drawer", str(drawer.get("label", "")), desk_id)
	_scan_assets("res://assets")


func _load_record(kind: String, res_path: String) -> void:
	var raw: Variant = _read(res_path)
	if not raw is Dictionary:
		return
	var id := str(raw.get("id", ""))
	var label := str(raw.get("title", raw.get("name", id)))
	var added := _add(id, kind, label)
	if added == null:
		return
	added.path = res_path
	added.raw = raw
	match kind:
		"book":
			if raw.get("type") == "scripture_volume":
				bible_id = id
				_load_scripture_index(str(raw.get("edition", "")))
			for page: Variant in raw.get("pages", []):
				if page is Dictionary:
					_add(str(page.get("id", "")), "page", "%s, p. %s: %s" % [label, str(page.get("page_number", "?")), str(page.get("heading", ""))], id)
		"map":
			for pin: Variant in raw.get("pins", []):
				if pin is Dictionary:
					_add(str(pin.get("id", "")), "pin", "%s (%s)" % [str(pin.get("label", "")), label], id)
		"artifact":
			for view: Variant in raw.get("views", []):
				if view is Dictionary:
					_add(str(view.get("id", "")), "view", "%s, %s" % [label, str(view.get("label", ""))], id)


func _add(id: String, kind: String, label: String, parent := "") -> Entry:
	if id.is_empty():
		return null
	var item := Entry.new()
	item.id = id
	item.kind = kind
	item.label = label
	item.parent = parent
	entries[id] = item
	if not order.has(kind):
		order[kind] = PackedStringArray()
	order[kind].append(id)
	return item


func _read(res_path: String) -> Variant:
	var file := absolute(res_path)
	if not FileAccess.file_exists(file):
		problems.append("Game file not found: %s" % res_path)
		return null
	return StudioFiles.parse_object(FileAccess.get_file_as_string(file), res_path, problems)


## Reads only the book keys of the Scripture dataset (the full text stays in the game).
func _load_scripture_index(edition: String) -> void:
	var file := absolute(edition)
	if not FileAccess.file_exists(file):
		return
	var handle := FileAccess.open(file, FileAccess.READ)
	if handle == null:
		return
	var text := handle.get_as_text()
	var finder := RegEx.create_from_string("\"key\"\\s*:\\s*\"([a-z0-9]+)\"")
	for found in finder.search_all(text):
		if not scripture_books.has(found.get_string(1)):
			scripture_books.append(found.get_string(1))


func _scan_assets(res_folder: String) -> void:
	var folder := absolute(res_folder)
	if not DirAccess.dir_exists_absolute(folder) or FileAccess.file_exists(folder.path_join(".gdignore")):
		return
	for name in DirAccess.get_files_at(folder):
		if name.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp"] and FileAccess.file_exists(folder.path_join(name + ".import")):
			_add(res_folder.path_join(name), "asset", res_folder.path_join(name).trim_prefix("res://assets/"))
	for name in DirAccess.get_directories_at(folder):
		_scan_assets(res_folder.path_join(name))
