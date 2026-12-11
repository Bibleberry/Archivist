class_name BookmakerDraft
extends RefCounted
## The Bookmaker's working copy of one readable document (docs/schema.md §3).
##
## `document` holds the document exactly as the game reads it: the same keys, in the
## same order, with the author's text untouched. Fields are written only when the
## author changes them, so anything the tool does not edit (including keys it does
## not know) passes through to the export unchanged. Authoring-only material (notes
## and where each piece of artwork comes from) is kept apart, in `notes` and
## `artwork`, and never enters the exported document.
##
## A draft is saved as a ".bookmaker.json" file: {"bookmaker_draft": 1, "document":
## {…}, "authoring": {…}}. Importing an existing document reads it and nothing else:
## the draft has no file until the author saves it under a new name.

const DRAFT_VERSION := 1
const DRAFT_SUFFIX := ".bookmaker.json"
## Where exported illustrations are expected to live by default. This folder is
## ignored by Git, so a trial in the game never adds artwork to the repository;
## production artwork goes wherever the author sets `asset_folder` (see the guide).
const TRIAL_ASSET_ROOT := "res://assets/bookmaker_trial/"
## The document types this tool authors: the paged types BookLoader accepts.
const TYPES: PackedStringArray = BookLoader.PAGED_TYPES
## Keys of a paged document and of a page that BookLoader reads (schema §3).
const DOCUMENT_KEYS: PackedStringArray = [
	"schema_version", "id", "type", "title", "author", "year_published", "provenance",
	"storage", "drawer", "shelf_location", "cover_artwork", "unlocked_by_default", "tags", "pages",
]
const PAGE_KEYS: PackedStringArray = [
	"id", "page_number", "heading", "body", "illustration", "caption", "linked_scripture",
]

var document: Dictionary = {}
## Authoring-only notes: "" -> note on the whole document, page ID -> note on that page.
var notes: Dictionary = {}
## Page ID -> absolute path of the artwork file chosen for that page's illustration.
var artwork: Dictionary = {}
## The res://assets/… folder the exported illustrations are named into.
var asset_folder := ""
## The .bookmaker.json file this draft was read from or last saved to ("" = none yet).
var draft_path := ""
## Where an imported document was read from (never written to).
var imported_from := ""
## True when something changed since the last save.
var dirty := false


## A new, empty document of `type` with one page. `slug` makes the IDs
## ("carrow_letter" gives book_carrow_letter and page_carrow_letter_1).
static func create(type: String, slug: String, title: String) -> BookmakerDraft:
	var draft := BookmakerDraft.new()
	var clean := slugify(slug)
	draft.document = {
		"schema_version": BookLoader.SUPPORTED_SCHEMA_VERSION,
		"id": "book_" + clean,
		"type": type,
		"title": title,
		"author": "",
		"year_published": null,
		"provenance": {"kind": "fictional_in_world", "editorial_status": "synthetic_demo"},
		"storage": BookLoader.STORAGE_BY_TYPE.get(type, PackedStringArray([BookData.STORAGE_BOOKSHELF]))[0],
		"cover_artwork": null,
		"unlocked_by_default": true,
		"tags": [],
		"pages": [],
	}
	if type == "letter":
		draft.document["unlocked_by_default"] = false
	draft.asset_folder = TRIAL_ASSET_ROOT + clean + "/"
	draft.add_page(-1)
	draft.dirty = true
	return draft


## Reads an existing document (a content/books file or an export) into a new
## draft without a file of its own. The source file is only read.
static func import_document(path: String, errors: PackedStringArray) -> BookmakerDraft:
	var data: Variant = ContentChecks.load_json_object(path, errors, "Document")
	if data == null:
		return null
	var draft := BookmakerDraft.new()
	draft.document = whole_numbers(data)
	draft.imported_from = path
	draft.asset_folder = _folder_of_first_illustration(data)
	if draft.asset_folder.is_empty():
		draft.asset_folder = TRIAL_ASSET_ROOT + slugify(str(data.get("id", "document")).trim_prefix("book_")) + "/"
	return draft


static func open_draft(path: String, errors: PackedStringArray) -> BookmakerDraft:
	var data: Variant = ContentChecks.load_json_object(path, errors, "Draft")
	if data == null:
		return null
	if data.get("bookmaker_draft") != DRAFT_VERSION or not data.get("document") is Dictionary:
		errors.append("%s is not a Bookmaker draft (version %d). Use Import to read a game document." % [path, DRAFT_VERSION])
		return null
	var draft := BookmakerDraft.new()
	draft.document = whole_numbers(data["document"])
	var authoring: Dictionary = data.get("authoring", {}) if data.get("authoring") is Dictionary else {}
	draft.notes = authoring.get("notes", {}) if authoring.get("notes") is Dictionary else {}
	draft.artwork = authoring.get("artwork_sources", {}) if authoring.get("artwork_sources") is Dictionary else {}
	draft.asset_folder = str(authoring.get("asset_folder", ""))
	draft.imported_from = str(authoring.get("imported_from", ""))
	draft.draft_path = path
	return draft


## The draft file's text. Keys keep their order; nothing is reformatted inside values.
func draft_text() -> String:
	var authoring := {
		"note": "Authoring-only. Nothing in this section is exported or shown to the player.",
		"asset_folder": asset_folder,
		"imported_from": imported_from,
		"notes": notes,
		"artwork_sources": artwork,
	}
	return JSON.stringify({"bookmaker_draft": DRAFT_VERSION, "document": document, "authoring": authoring}, "  ", false) + "\n"


## The document as the game reads it: `document` exactly, nothing authoring-only.
func export_dictionary() -> Dictionary:
	return document.duplicate(true)


func export_text() -> String:
	return JSON.stringify(export_dictionary(), "  ", false) + "\n"


func doc_id() -> String:
	return str(document.get("id", ""))


func doc_type() -> String:
	return str(document.get("type", ""))


func is_paged() -> bool:
	return TYPES.has(doc_type())


func pages() -> Array:
	var raw: Variant = document.get("pages")
	return raw if raw is Array else []


func page(index: int) -> Dictionary:
	var list := pages()
	return list[index] if index >= 0 and index < list.size() and list[index] is Dictionary else {}


func page_count() -> int:
	return pages().size()


## Sets a document field. Returns true when it changed anything.
func set_field(key: String, value: Variant) -> bool:
	if document.has(key) and typeof(document[key]) == typeof(value) and document[key] == value:
		return false
	document[key] = value
	dirty = true
	return true


## Removes an optional document field (for example `drawer` when storage changes).
func clear_field(key: String) -> void:
	if document.has(key):
		document.erase(key)
		dirty = true


func set_page_field(index: int, key: String, value: Variant) -> bool:
	var entry := page(index)
	if entry.is_empty() and index >= page_count():
		return false
	if entry.has(key) and typeof(entry[key]) == typeof(value) and entry[key] == value:
		return false
	entry[key] = value
	dirty = true
	return true


func clear_page_field(index: int, key: String) -> void:
	var entry := page(index)
	if entry.has(key):
		entry.erase(key)
		dirty = true


## Adds a page after `after` (-1: at the end) with a new, unused page ID, and
## numbers the pages in their order again. Returns the new page's index.
func add_page(after: int) -> int:
	if not document.get("pages") is Array:
		document["pages"] = []
	var list: Array = document["pages"]
	var entry := {
		"id": _unused_page_id(),
		"page_number": 0,
		"heading": "",
		"body": "",
		"illustration": null,
		"linked_scripture": [],
	}
	var index := list.size() if after < 0 or after >= list.size() else after + 1
	list.insert(index, entry)
	renumber()
	dirty = true
	return index


## Moves a page; IDs are untouched, page numbers follow the new order.
func move_page(from: int, to: int) -> bool:
	var list := pages()
	if from < 0 or from >= list.size() or to < 0 or to >= list.size() or from == to:
		return false
	var entry: Variant = list[from]
	list.remove_at(from)
	list.insert(to, entry)
	renumber()
	dirty = true
	return true


func remove_page(index: int) -> bool:
	var list := pages()
	if index < 0 or index >= list.size() or list.size() <= 1:
		return false
	var removed: Variant = list[index]
	list.remove_at(index)
	if removed is Dictionary:
		artwork.erase(str(removed.get("id", "")))
		notes.erase(str(removed.get("id", "")))
	renumber()
	dirty = true
	return true


## Numbers the pages 1, 2, 3… in list order (page numbers only order pages).
## Changes nothing else, and only numbers that differ.
func renumber() -> void:
	var list := pages()
	for i in list.size():
		if list[i] is Dictionary and list[i].get("page_number") != i + 1:
			# Keep an int even where JSON gave a float: both are the same number.
			list[i]["page_number"] = i + 1


## True when the list order and the page numbers disagree, or numbers skip.
func numbering_is_inconsistent() -> bool:
	var list := pages()
	for i in list.size():
		var number: Variant = list[i].get("page_number") if list[i] is Dictionary else null
		if not ContentChecks.is_integer(number) or int(number) != i + 1:
			return true
	return false


## Renames a page's ID, carrying its note and artwork with it.
func rename_page(index: int, new_id: String) -> bool:
	var entry := page(index)
	if entry.is_empty():
		return false
	var old_id := str(entry.get("id", ""))
	if old_id == new_id:
		return false
	entry["id"] = new_id
	if artwork.has(old_id):
		artwork[new_id] = artwork[old_id]
		artwork.erase(old_id)
		entry["illustration"] = target_for(new_id, str(artwork[new_id]))
	if notes.has(old_id):
		notes[new_id] = notes[old_id]
		notes.erase(old_id)
	dirty = true
	return true


## Chooses `source` (an image file anywhere on this computer) as the page's
## illustration. The exported path is `asset_folder` + the page ID + its extension;
## the file itself is copied only when exporting.
func attach_artwork(index: int, source: String) -> void:
	var entry := page(index)
	if entry.is_empty():
		return
	var page_id := str(entry.get("id", ""))
	artwork[page_id] = source
	entry["illustration"] = target_for(page_id, source)
	dirty = true


func remove_artwork(index: int) -> void:
	var entry := page(index)
	if entry.is_empty():
		return
	artwork.erase(str(entry.get("id", "")))
	entry["illustration"] = null
	entry.erase("caption")
	dirty = true


func target_for(page_id: String, source: String) -> String:
	var folder := asset_folder if asset_folder.ends_with("/") else asset_folder + "/"
	var extension := source.get_extension().to_lower()
	if extension == "jpeg":
		extension = "jpg"
	return folder + page_id + "." + extension


## Points every page with chosen artwork at the (new) asset folder.
func set_asset_folder(folder: String) -> void:
	asset_folder = folder if folder.ends_with("/") else folder + "/"
	for i in page_count():
		var page_id := str(page(i).get("id", ""))
		if artwork.has(page_id):
			page(i)["illustration"] = target_for(page_id, str(artwork[page_id]))
	dirty = true


## The artwork file for a page: the author's chosen source, else nothing.
func artwork_source(page_id: String) -> String:
	return str(artwork.get(page_id, ""))


func _unused_page_id() -> String:
	var used := {}
	for entry: Variant in pages():
		if entry is Dictionary:
			used[str(entry.get("id", ""))] = true
	var stem := "page_" + doc_id().trim_prefix("book_")
	if stem == "page_":
		stem = "page_document"
	var n := pages().size() + 1
	while used.has("%s_%d" % [stem, n]):
		n += 1
	return "%s_%d" % [stem, n]


## JSON has a single kind of number, which Godot reads as a float, and Godot writes a
## whole float back as "1.0". Whole numbers are read back as integers so that a
## document written as 1 is exported as 1. No value changes.
static func whole_numbers(value: Variant) -> Variant:
	if value is float and is_finite(value) and value == floorf(value) and absf(value) < 9.0e15:
		return int(value)
	if value is Dictionary:
		for key: Variant in value:
			value[key] = whole_numbers(value[key])
	elif value is Array:
		for i in value.size():
			value[i] = whole_numbers(value[i])
	return value


## Lowercase snake_case from any text ("Edith's Letter" -> "edith_s_letter").
static func slugify(text: String) -> String:
	var out := ""
	for character in text.to_lower():
		var code := character.unicode_at(0)
		var keep := (code >= 0x61 and code <= 0x7a) or (code >= 0x30 and code <= 0x39)
		if keep:
			out += character
		elif not out.ends_with("_") and not out.is_empty():
			out += "_"
	out = out.trim_suffix("_")
	return out if not out.is_empty() else "untitled"


static func _folder_of_first_illustration(data: Dictionary) -> String:
	var list: Variant = data.get("pages")
	if list is Array:
		for entry: Variant in list:
			if entry is Dictionary and entry.get("illustration") is String:
				return (entry["illustration"] as String).get_base_dir() + "/"
	return ""
