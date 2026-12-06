class_name ShelfView
extends OfficeSheet
## The bookshelf close-up: every book kept on the shelf, by spine and title. The wall
## in the desk view shows only the shelf itself, not the titles.
##
## A solid spine is on the shelf: press it to read the book here (closing the book
## comes back to the shelf), or press "Take to desk" to lay it on the desk. A spine
## drawn as an outline means the book is on the desk; pressing it goes back to the
## desk with that book brought to the front. Letters are never shown here: they are
## kept in the correspondence tray.

signal read_requested(book_id: StringName)
signal take_requested(book_id: StringName)
signal find_requested(book_id: StringName)

const BOOK_SPINE_SCENE := preload("res://scenes/objects/book_spine.tscn")

var _spines: Dictionary[StringName, BookSpine] = {}
var _take_buttons: Dictionary[StringName, Button] = {}


func _sheet_style() -> StyleBox:
	var wood := StyleBoxFlat.new()
	wood.bg_color = Color(0.86, 0.78, 0.64)
	wood.set_border_width_all(10)
	wood.border_width_bottom = 18
	wood.border_color = Color(0.36, 0.23, 0.13)
	wood.set_corner_radius_all(4)
	wood.set_content_margin_all(22)
	wood.shadow_color = Color(0, 0, 0, 0.45)
	wood.shadow_size = 12
	return wood


## `style_of` maps a book ID to its cover style index (shared with its desk object).
func show_shelf(session: GameSession, style_of: Dictionary[StringName, int]) -> void:
	var ids := session.content.books_in_storage(BookData.STORAGE_BOOKSHELF).filter(
		func(book_id: StringName) -> bool: return session.is_available(book_id))
	_present("Bookshelf", "Press a book to read it here, or take it to the desk.")
	_spines.clear()
	_take_buttons.clear()
	if ids.is_empty():
		_label(body, "The shelf is empty.", 22, MUTED_INK)
	var first: Control = null
	for book_id: StringName in ids:
		var book := session.content.book(book_id)
		var on_desk := session.is_on_desk(book_id)
		var row := _row()
		var spine: BookSpine = BOOK_SPINE_SCENE.instantiate()
		spine.name = "Spine_%s" % book_id
		# One line per spine: wrapped button text inside a scrolling body can loop the
		# layout (see OfficeSheet).
		spine.autowrap_mode = TextServer.AUTOWRAP_OFF
		spine.custom_minimum_size = Vector2(0, 64)
		row.add_child(spine)
		spine.set_book(book, style_of.get(book_id, 0))
		spine.set_on_desk(on_desk)
		spine.set_new(session.is_unread(book_id))
		if on_desk:
			spine.pressed.connect(find_requested.emit.bind(book_id))
		else:
			spine.pressed.connect(read_requested.emit.bind(book_id))
		_spines[book_id] = spine
		if on_desk:
			var where := _label(row, "On the desk", 19, MUTED_INK)
			where.autowrap_mode = TextServer.AUTOWRAP_OFF
			where.custom_minimum_size = Vector2(220, 0)
			where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			where.size_flags_horizontal = Control.SIZE_SHRINK_END
			where.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		else:
			var take := _button(row, "Take to desk", "Take %s to the desk" % book.title)
			take.pressed.connect(take_requested.emit.bind(book_id))
			_take_buttons[book_id] = take
		if first == null:
			first = spine
	_focus_default(first)


func spine_for(book_id: StringName) -> BookSpine:
	return _spines.get(book_id) if is_open() else null


func take_button(book_id: StringName) -> Button:
	return _take_buttons.get(book_id) if is_open() else null


## Book IDs shown on the shelf, in shelf order.
func shown_books() -> Array[StringName]:
	var ids: Array[StringName] = []
	ids.assign(_spines.keys())
	return ids
