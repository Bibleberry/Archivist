class_name BookmakerDemo
extends RefCounted
## Synthetic demonstration material for the Bookmaker, used by its tests and its
## screenshot tour. Everything here is invented for the demonstration: the road, the
## stones, the society and the letter writer do not exist, and the text makes no
## historical claim. The plates are drawn here, with plain rectangles and discs, at
## run time, into a folder outside the repository, so no artwork is committed.

const BOOK_TITLE := "Stones of the Lower Road"
const LETTER_TITLE := "A Note from the Road Society"
const BOOK_PAGES: Array[Dictionary] = [
	{"heading": "To the Reader", "body": "This little guide describes the milestones that stand along the Lower Road, an invented road made for the Bookmaker's demonstration.\n\nNothing in it is history: the stones, the road and the society that set them up are all made up."},
	{"heading": "The Stone at the Ford", "body": "The first stone stands where the road comes down to the ford. It is a plain slab with a rounded head, cut with a single numeral.\n\nThe numeral counts the miles from the market cross, not from the ford."},
	{"heading": "Reading Worn Numerals", "body": "Numerals cut shallow wear away from the top first. A worn 8 is easily read as a 0, and a worn 7 as a 1.\n\nLook along the stone in a low light, and count the stones on either side: the road's numbers run in order, one to a mile."},
]
const LETTER_PAGES: Array[Dictionary] = [
	{"heading": "", "body": "Dear Sir,\n\nThe Road Society thanks you for your note about the stone at the ford. We shall look at it again when the water is low.\n\nYours faithfully,\nM. Ashby, Secretary (an invented correspondent)"},
	{"heading": "Postscript", "body": "P.S. The third stone was reset last spring and now leans a little to the east — please do not mistake the lean for damage."},
]


## Draws an original placeholder plate (a milestone with `stones` numerals marked
## as notches) as a PNG at `path`. Deterministic for the same arguments.
static func make_plate(path: String, stones: int, size := Vector2i(1600, 1100)) -> String:
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGB8)
	image.fill(Color(0.93, 0.88, 0.76))
	var ink := Color(0.27, 0.2, 0.13)
	# Ground line and hatching.
	image.fill_rect(Rect2i(0, int(size.y * 0.78), size.x, 6), ink)
	for x in range(0, size.x, 24):
		image.fill_rect(Rect2i(x, int(size.y * 0.78) + 14, 12, 3), ink)
	# The stone: a slab with a rounded head.
	var stone := Rect2i(int(size.x * 0.36), int(size.y * 0.3), int(size.x * 0.28), int(size.y * 0.48))
	image.fill_rect(stone, ink)
	image.fill_rect(stone.grow(-10), Color(0.8, 0.77, 0.7))
	var centre := Vector2(stone.get_center().x, stone.position.y)
	var radius := stone.size.x / 2.0
	for y in range(int(centre.y - radius), int(centre.y) + 1):
		for x in range(stone.position.x, stone.end.x):
			var d := Vector2(x, y).distance_to(centre)
			if d <= radius:
				image.set_pixel(x, y, ink if d > radius - 10 else Color(0.8, 0.77, 0.7))
	# The numeral, as notches cut across the face.
	for i in stones:
		image.fill_rect(Rect2i(stone.position.x + 60, stone.position.y + 60 + i * 50, stone.size.x - 120, 14), ink)
	# Shading strokes beside the stone.
	for i in 18:
		image.fill_rect(Rect2i(stone.end.x + 8, stone.position.y + 20 + i * 24, 30 - i, 4), ink)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	image.save_png(path)
	return path


## Types `text` into a line field the way a person would (the field's own signal).
static func type_line(line: LineEdit, text: String) -> void:
	line.text = text
	line.text_changed.emit(text)


static func type_text(box: TextEdit, text: String) -> void:
	box.text = text
	box.text_changed.emit()


## Starts a new document in `ui` and fills it with the demonstration book, plates
## drawn into `art_dir`. Uses only the editor's own controls and buttons.
static func author_book(ui: Bookmaker, art_dir: String, slug := "demo_lower_road_stones") -> void:
	ui.new_document("reference_book", slug, BOOK_TITLE)
	type_line(ui._fields["title"], BOOK_TITLE)
	type_line(ui._fields["author"], "The Lower Road Society (demonstration text)")
	type_line(ui._fields["year_published"], "1907")
	type_line(ui._fields["tags"], "demo, bookmaker, milestones")
	type_line(ui._fields["provenance.notes"], "Invented for the Bookmaker demonstration. Plates drawn by tools/bookmaker/demo/bookmaker_demo.gd.")
	type_text(ui._doc_note, "Authoring note: check the plate numbering against the text before release.")
	for i in BOOK_PAGES.size():
		if i > 0:
			ui.add_page()
		_fill_page(ui, BOOK_PAGES[i])
	# Give page 2 a plate and a caption.
	ui.select_page(1)
	ui.attach_artwork(make_plate(art_dir.path_join("ford_stone.png"), 3))
	type_line(ui._caption, "Plate I. The stone at the ford.")
	type_text(ui._page_note, "Only for authors: the numeral on the plate should read III.")


static func author_letter(ui: Bookmaker, slug := "demo_road_society_note") -> void:
	ui.new_document("letter", slug, LETTER_TITLE)
	type_line(ui._fields["title"], LETTER_TITLE)
	type_line(ui._fields["author"], "M. Ashby (demonstration text)")
	for i in LETTER_PAGES.size():
		if i > 0:
			ui.add_page()
		_fill_page(ui, LETTER_PAGES[i])


static func _fill_page(ui: Bookmaker, page: Dictionary) -> void:
	type_line(ui._heading, page["heading"])
	type_text(ui._body, page["body"])
