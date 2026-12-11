class_name BookmakerChecks
extends RefCounted
## Everything the Bookmaker reports about a draft, most serious first.
##
## The verdict on the document itself comes from the game: the exported dictionary
## is handed to BookLoader.parse_dictionary, the loader the office uses, and every
## message it returns is shown as an error. The Bookmaker adds only what the loader
## cannot know: artwork that has been chosen but not yet copied and imported, IDs
## that collide with the game's own library, page numbers out of step with the page
## order, Scripture references the 1901 ASV does not have, and keys the loader
## would silently ignore. It never changes the draft.
##
## An illustration that is chosen but not yet imported cannot pass the loader's
## texture check (only imported res://assets/ textures can). For that one check a
## page is validated with an imported stand-in picture, and the artwork file is
## checked here instead; the loader then sees the real path once it is imported.

const ERROR := "error"
const WARNING := "warning"
const NOTE := "note"
const IMAGE_EXTENSIONS: PackedStringArray = ["png", "jpg", "jpeg", "webp", "svg"]
## Long edge, in pixels, below which a plate looks soft when enlarged in the game.
const MIN_LONG_EDGE := 1024
const LIBRARY := "res://content/library.json"
const BIBLE := "res://content/scripture/asv_1901.json"
## An imported picture of the game's, used only as the loader's stand-in (see above).
const STAND_IN := "res://assets/illustrations/marks_mill.png"

static var _library_ids: Dictionary = {}
static var _library_loaded := false


class Problem:
	extends RefCounted
	var level: String
	## Index of the page concerned, or -1 for the whole document.
	var page := -1
	var text: String

	func _init(a_level: String, a_page: int, a_text: String) -> void:
		level = a_level
		page = a_page
		text = a_text

	func describe() -> String:
		return "%s: %s" % [level.capitalize(), text]


## All problems, errors first. `check_library` also compares IDs with content/library.json.
static func run(draft: BookmakerDraft, check_library := true) -> Array[Problem]:
	var found: Array[Problem] = []
	_check_loader(draft, found)
	_check_keys(draft, found)
	_check_numbering(draft, found)
	_check_artwork(draft, found)
	_check_scripture(draft, found)
	_check_text(draft, found)
	if check_library:
		_check_library_collisions(draft, found)
	var order := {ERROR: 0, WARNING: 1, NOTE: 2}
	found.sort_custom(func(a: Problem, b: Problem) -> bool:
		return order[a.level] < order[b.level] if a.level != b.level else a.page < b.page)
	return found


static func count(problems: Array[Problem], level: String) -> int:
	return problems.filter(func(p: Problem) -> bool: return p.level == level).size()


## The game's verdict. Pages whose artwork is chosen but not yet imported are
## validated with the stand-in picture (their artwork is checked by _check_artwork).
static func _check_loader(draft: BookmakerDraft, found: Array[Problem]) -> void:
	if not draft.is_paged():
		found.append(Problem.new(ERROR, -1, "type \"%s\" cannot be authored here (use one of: %s)." % [
			draft.doc_type(), ", ".join(BookmakerDraft.TYPES)]))
	var data := draft.export_dictionary()
	var pages: Variant = data.get("pages")
	if pages is Array:
		for entry: Variant in pages:
			if entry is Dictionary and entry.get("illustration") is String:
				var path: String = entry["illustration"]
				if path.begins_with(ContentChecks.ASSET_PREFIX) and not ResourceLoader.exists(path, "Texture2D") \
						and not draft.artwork_source(str(entry.get("id", ""))).is_empty() and ResourceLoader.exists(STAND_IN, "Texture2D"):
					entry["illustration"] = STAND_IN
	var result := BookLoader.parse_dictionary(data, draft.doc_id() + ".json")
	for message in result.errors:
		found.append(Problem.new(ERROR, _page_named_in(draft, message), "Game loader: " + message.trim_prefix(draft.doc_id() + ".json: ")))


static func _check_keys(draft: BookmakerDraft, found: Array[Problem]) -> void:
	for key: Variant in draft.document:
		if not BookmakerDraft.DOCUMENT_KEYS.has(str(key)):
			found.append(Problem.new(WARNING, -1, "\"%s\" is not a field the game reads; it is kept as it is but has no effect." % key))
	for i in draft.page_count():
		for key: Variant in draft.page(i):
			if not BookmakerDraft.PAGE_KEYS.has(str(key)):
				found.append(Problem.new(WARNING, i, "page field \"%s\" is not one the game reads; it is kept as it is but has no effect." % key))


static func _check_numbering(draft: BookmakerDraft, found: Array[Problem]) -> void:
	if draft.numbering_is_inconsistent():
		found.append(Problem.new(WARNING, -1, "page numbers do not run 1, 2, 3… in the order the pages are listed. The game shows pages by page number. Renumber pages puts them in list order (IDs stay the same)."))


static func _check_artwork(draft: BookmakerDraft, found: Array[Problem]) -> void:
	if not draft.asset_folder.begins_with(ContentChecks.ASSET_PREFIX):
		found.append(Problem.new(ERROR, -1, "the asset folder \"%s\" must be inside %s." % [draft.asset_folder, ContentChecks.ASSET_PREFIX]))
	var targets := {}
	for i in draft.page_count():
		var entry := draft.page(i)
		var page_id := str(entry.get("id", ""))
		var path: Variant = entry.get("illustration")
		var source := draft.artwork_source(page_id)
		if not path is String:
			if not source.is_empty():
				found.append(Problem.new(WARNING, i, "artwork is recorded for this page but its illustration is empty."))
			continue
		if targets.has(path):
			found.append(Problem.new(ERROR, i, "illustration %s is also used by page %d; each plate needs its own file." % [path, int(targets[path]) + 1]))
		targets[path] = i
		if source.is_empty():
			if not ResourceLoader.exists(path, "Texture2D"):
				found.append(Problem.new(ERROR, i, "missing image: %s is not an imported picture in the project, and no artwork file has been chosen for it." % path))
			continue
		var problem := artwork_problem(source)
		if not problem.is_empty():
			found.append(Problem.new(ERROR, i, problem))
			continue
		var size := image_size(source)
		if maxi(size.x, size.y) < MIN_LONG_EDGE:
			found.append(Problem.new(WARNING, i, "the artwork is %d×%d pixels; under %d on its long edge it looks soft when enlarged with Look closely." % [size.x, size.y, MIN_LONG_EDGE]))
		if ResourceLoader.exists(path) and not str(path).begins_with(BookmakerDraft.TRIAL_ASSET_ROOT):
			found.append(Problem.new(WARNING, i, "%s already exists in the project. The Bookmaker never replaces it; choose another asset folder, or replace it by hand after review." % path))
		elif not ResourceLoader.exists(path, "Texture2D"):
			found.append(Problem.new(NOTE, i, "the artwork will appear in the game once it is copied to %s and imported (Export, then Stage for a game trial)." % path))
		if entry.get("caption", "") == "":
			found.append(Problem.new(NOTE, i, "this illustration has no printed caption."))


## "" when `source` is a usable image file, otherwise why it is not.
static func artwork_problem(source: String) -> String:
	if not FileAccess.file_exists(source):
		return "missing image: the artwork file %s cannot be found." % source
	if not IMAGE_EXTENSIONS.has(source.get_extension().to_lower()):
		return "%s is not a supported image (use %s)." % [source.get_file(), ", ".join(IMAGE_EXTENSIONS)]
	if image_size(source) == Vector2i.ZERO:
		return "%s could not be read as an image (damaged, or not really a %s file)." % [source.get_file(), source.get_extension().to_upper()]
	return ""


static func image_size(source: String) -> Vector2i:
	var image := load_image(source)
	return Vector2i.ZERO if image == null else image.get_size()


## Reads an image file from anywhere on this computer, or null. Never imports it.
static func load_image(source: String) -> Image:
	if not FileAccess.file_exists(source):
		return null
	var image := Image.new()
	var error := OK
	if source.get_extension().to_lower() == "svg":
		error = image.load_svg_from_buffer(FileAccess.get_file_as_bytes(source), 2.0)
	else:
		error = image.load(source)
	return image if error == OK and not image.is_empty() else null


static func _check_scripture(draft: BookmakerDraft, found: Array[Problem]) -> void:
	var corpus: ScriptureCorpus = null
	for i in draft.page_count():
		var refs: Variant = draft.page(i).get("linked_scripture")
		if not refs is Array:
			continue
		for reference: Variant in refs:
			if corpus == null:
				corpus = ScriptureCorpus.load_cached(BIBLE)
			if not corpus.is_ok():
				return
			var passage := corpus.resolve(reference)
			if not passage.problem.is_empty():
				found.append(Problem.new(ERROR, i, "linked Scripture " + passage.problem))


## Text the player would see but probably was not meant to: empty headings on
## letters are normal, so only things that look like slips are noted.
static func _check_text(draft: BookmakerDraft, found: Array[Problem]) -> void:
	var title := str(draft.document.get("title", ""))
	if title != title.strip_edges():
		found.append(Problem.new(NOTE, -1, "the title begins or ends with spaces (kept as written)."))
	for i in draft.page_count():
		var body := str(draft.page(i).get("body", ""))
		if body.contains("\t"):
			found.append(Problem.new(NOTE, i, "the text contains tab characters (kept as written; the reader shows them as wide spaces)."))
		if body.contains("\r"):
			found.append(Problem.new(NOTE, i, "the text contains Windows line endings (kept as written)."))


static func _check_library_collisions(draft: BookmakerDraft, found: Array[Problem]) -> void:
	_load_library_ids()
	var own := draft.doc_id()
	if _library_ids.has(own):
		var owner: String = _library_ids[own]
		found.append(Problem.new(WARNING, -1, "the ID %s is already used by the game (%s). Fine when revising that document; a new document needs its own ID." % [own, owner]))
	for i in draft.page_count():
		var page_id := str(draft.page(i).get("id", ""))
		if _library_ids.has(page_id) and str(_library_ids[page_id]) != _library_owner_of(own):
			found.append(Problem.new(ERROR, i, "page ID %s is already used in the game by %s; page IDs must be unique across the library." % [page_id, _library_ids[page_id]]))


static func _library_owner_of(book_id: String) -> String:
	return str(_library_ids.get(book_id, "__none__"))


## Book and page IDs of the game's library: ID -> the document file that has it.
static func _load_library_ids() -> void:
	if _library_loaded:
		return
	_library_loaded = true
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(LIBRARY, errors)
	if not data is Dictionary or not data.get("books") is Array:
		return
	for entry: Variant in data["books"]:
		var path := str(entry.get("path", "")) if entry is Dictionary else ""
		var book: Variant = ContentChecks.load_json_object(path, errors) if not path.is_empty() else null
		if not book is Dictionary:
			continue
		var file := path.get_file()
		_library_ids[str(book.get("id", ""))] = file
		if book.get("pages") is Array:
			for p: Variant in book["pages"]:
				if p is Dictionary:
					_library_ids[str(p.get("id", ""))] = file


static func _page_named_in(draft: BookmakerDraft, message: String) -> int:
	var position := RegEx.create_from_string("pages\\[(\\d+)\\]").search(message)
	if position:
		return position.get_string(1).to_int()
	for i in draft.page_count():
		var page_id := str(draft.page(i).get("id", ""))
		if not page_id.is_empty() and message.contains("\"%s\"" % page_id):
			return i
	return -1
