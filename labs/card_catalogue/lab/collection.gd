class_name Collection
extends RefCounted
## The library as the catalogue sees it: resource records (a stand-in for the game's
## books, letters and artifacts, with their stable IDs, titles, authors and single home
## storage) plus the optional catalogue metadata layer (subject headings, alternative
## titles, a filing title, a copy note), keyed by the same IDs.
##
## Only the fields listed in RECORD_KEYS are read. In particular a record's
## `private_text` (standing in for page text, evidence and hidden answers) is never
## copied into a catalogue card: the index has no way to see it.

const STORAGES: PackedStringArray = ["bookshelf", "correspondence", "specimen_cabinet", "desk_drawer"]
const TYPES: PackedStringArray = ["reference_book", "field_journal", "museum_catalog", "letter",
	"newspaper_clipping", "scripture_volume", "object", "photograph", "illustration"]
const RECORD_KEYS: PackedStringArray = ["id", "type", "title", "authors", "storage", "shelf", "drawer", "private_text"]
const LAYER_KEYS: PackedStringArray = ["subjects", "alt_titles", "filing_title", "copy"]
const STORAGE_LABELS := {
	"correspondence": "Correspondence tray",
	"specimen_cabinet": "Specimen cabinet",
}


class Record:
	extends RefCounted
	var id: StringName
	var type: String
	var title: String
	var authors: PackedStringArray = []
	var storage: String
	## Bookshelf bay, or "" elsewhere.
	var shelf: StringName = &""
	## Desk drawer, or "" elsewhere.
	var drawer: StringName = &""
	# Catalogue layer (all optional).
	var subjects: PackedStringArray = []
	var alt_titles: PackedStringArray = []
	var filing_title: String = ""
	var copy_note: String = ""


var id: StringName
var shelves: Dictionary[StringName, String] = {}
var drawers: Dictionary[StringName, String] = {}
## In authored (shelf) order.
var records: Array[Record] = []
var errors: PackedStringArray = []
var _by_id: Dictionary[StringName, Record] = {}


func record(record_id: StringName) -> Record:
	return _by_id.get(record_id)


## The resource's single home, as the player would be told it.
func home_label(rec: Record) -> String:
	match rec.storage:
		"bookshelf":
			return shelves.get(rec.shelf, "Bookshelf")
		"desk_drawer":
			return "Desk: " + drawers.get(rec.drawer, "a drawer").to_lower()
	return STORAGE_LABELS.get(rec.storage, rec.storage)


static func load_files(collection_path: String, catalogue_path: String) -> Collection:
	var c := Collection.new()
	var raw: Variant = _read_json(collection_path, c.errors)
	if raw is Dictionary:
		c._parse(raw)
	if not catalogue_path.is_empty():
		var layer: Variant = _read_json(catalogue_path, c.errors)
		if layer is Dictionary:
			c.apply_layer(layer)
	return c


static func from_data(collection: Dictionary, layer: Dictionary = {}) -> Collection:
	var c := Collection.new()
	c._parse(collection)
	if not layer.is_empty():
		c.apply_layer(layer)
	return c


static func _read_json(path: String, errors: PackedStringArray) -> Variant:
	if not FileAccess.file_exists(path):
		errors.append("%s: file not found." % path)
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		errors.append("%s: %s (line %d)." % [path, json.get_error_message(), json.get_error_line()])
		return null
	return json.data


func _parse(data: Dictionary) -> void:
	id = StringName(str(data.get("id", "")))
	for key: Variant in data.get("shelves", {}):
		shelves[StringName(str(key))] = str(data["shelves"][key])
	for key: Variant in data.get("drawers", {}):
		drawers[StringName(str(key))] = str(data["drawers"][key])
	var list: Variant = data.get("resources", [])
	if not list is Array:
		errors.append("resources must be an array.")
		return
	for raw: Variant in list:
		_parse_record(raw)


func _parse_record(raw: Variant) -> void:
	if not raw is Dictionary:
		errors.append("A resource must be an object.")
		return
	var d: Dictionary = raw
	var rid := str(d.get("id", ""))
	var label := "resource %s" % (rid if not rid.is_empty() else "(no id)")
	var count := errors.size()
	for key: Variant in d:
		if not RECORD_KEYS.has(str(key)):
			errors.append("%s: unknown field %s." % [label, key])
	if rid.is_empty():
		errors.append("%s: id is required." % label)
	elif _by_id.has(StringName(rid)):
		errors.append("%s: duplicate id." % label)
	var rec := Record.new()
	rec.id = StringName(rid)
	rec.type = str(d.get("type", ""))
	if not TYPES.has(rec.type):
		errors.append("%s: unknown type %s." % [label, rec.type])
	rec.title = str(d.get("title", "")).strip_edges()
	if Filing.key(rec.title).is_empty():
		errors.append("%s: a title with at least one letter or numeral is required." % label)
	var authors: Variant = d.get("authors", [])
	if authors is Array:
		for a: Variant in authors:
			var name := str(a).strip_edges()
			if name.is_empty():
				errors.append("%s: empty author." % label)
			elif not rec.authors.has(name):
				rec.authors.append(name)
	else:
		errors.append("%s: authors must be an array." % label)
	rec.storage = str(d.get("storage", ""))
	if not STORAGES.has(rec.storage):
		errors.append("%s: unknown storage %s." % [label, rec.storage])
	rec.shelf = StringName(str(d.get("shelf", "")))
	rec.drawer = StringName(str(d.get("drawer", "")))
	if rec.storage == "bookshelf" and not shelves.has(rec.shelf):
		errors.append("%s: a bookshelf resource needs a known shelf." % label)
	if rec.storage != "bookshelf" and rec.shelf != &"":
		errors.append("%s: only bookshelf resources have a shelf." % label)
	if rec.storage == "desk_drawer" and not drawers.has(rec.drawer):
		errors.append("%s: a drawer resource needs a known drawer." % label)
	if rec.storage != "desk_drawer" and rec.drawer != &"":
		errors.append("%s: only drawer resources have a drawer." % label)
	if errors.size() != count:
		return
	records.append(rec)
	_by_id[rec.id] = rec


## Applies the optional catalogue metadata layer. An entry for an unknown resource is
## an error (a typo would otherwise quietly catalogue nothing).
func apply_layer(layer: Dictionary) -> void:
	var entries: Variant = layer.get("entries", {})
	if not entries is Dictionary:
		errors.append("catalogue entries must be an object.")
		return
	for key: Variant in entries:
		var rid := StringName(str(key))
		var label := "catalogue entry %s" % rid
		var rec: Record = _by_id.get(rid)
		if rec == null:
			errors.append("%s: no such resource." % label)
			continue
		var e: Variant = entries[key]
		if not e is Dictionary:
			errors.append("%s must be an object." % label)
			continue
		for field: Variant in e:
			if not LAYER_KEYS.has(str(field)):
				errors.append("%s: unknown field %s." % [label, field])
		rec.subjects = _strings(e.get("subjects", []), label + " subjects", true)
		rec.alt_titles = _strings(e.get("alt_titles", []), label + " alt_titles", false)
		for alt in rec.alt_titles:
			if Filing.key(alt) == Filing.key(rec.title):
				errors.append("%s: alternative title %s files the same as the title." % [label, alt])
		rec.filing_title = str(e.get("filing_title", "")).strip_edges()
		rec.copy_note = str(e.get("copy", "")).strip_edges()


func _strings(raw: Variant, label: String, dedupe_by_key: bool) -> PackedStringArray:
	var out: PackedStringArray = []
	if not raw is Array:
		errors.append("%s must be an array." % label)
		return out
	var seen: Dictionary = {}
	for v: Variant in raw:
		var s := str(v).strip_edges()
		if Filing.key(s).is_empty():
			errors.append("%s: empty heading." % label)
			continue
		var k := Filing.key(s) if dedupe_by_key else s
		if seen.has(k):
			continue
		seen[k] = true
		out.append(s)
	return out
