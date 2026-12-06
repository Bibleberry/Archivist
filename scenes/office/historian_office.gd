class_name HistorianOffice
extends Control
## Placeholder historian's office: one desk, one book, one reader.
##
## Loads the book from authored JSON, opens the reader when the book is activated,
## and remembers the last viewed page of each book for the rest of the session.
## If the content cannot be loaded, the office still runs and explains why.
##
## For playtesting other content: `godot --path . -- --book=res://path/to/book.json`

const DEFAULT_BOOK_PATH := "res://content/books/book_demo_handling_old_books.json"

@export_file("*.json") var book_path := DEFAULT_BOOK_PATH

var _book: BookData
## Session-only reading position: book ID -> last viewed page ID.
var _reading_positions: Dictionary[StringName, StringName] = {}

@onready var workspace: DeskWorkspace = %Workspace
@onready var book_object: BookObject = %BookObject
@onready var reader: BookReader = %Reader
@onready var _diagnostics: Control = %Diagnostics
@onready var _diagnostics_text: Label = %DiagnosticsText


func _ready() -> void:
	_diagnostics.hide()
	workspace.object_activated.connect(_on_object_activated)
	reader.closed.connect(_on_reader_closed)
	reader.page_changed.connect(_remember_page)
	load_book(_book_path_from_command_line(book_path))


## Loads (or reloads) the desk's book. Returns false and shows diagnostics on failure.
func load_book(path: String) -> bool:
	var result := BookLoader.load_file(path)
	if not result.is_ok():
		_book = null
		book_object.hide()
		_show_diagnostics(path, result.errors)
		return false
	_book = result.book
	book_object.set_book(_book)
	book_object.show()
	_diagnostics.hide()
	return true


func open_book() -> void:
	if _book == null or reader.is_open():
		return
	workspace.set_interactive(false)
	reader.open_book(_book, _reading_positions.get(_book.id, &""))


func last_viewed_page_id(book_id: StringName) -> StringName:
	return _reading_positions.get(book_id, &"")


func _on_object_activated(object: DeskObject) -> void:
	if object == book_object:
		open_book()


func _remember_page(book_id: StringName, page_id: StringName) -> void:
	_reading_positions[book_id] = page_id


func _on_reader_closed(book_id: StringName, page_id: StringName) -> void:
	_remember_page(book_id, page_id)
	workspace.set_interactive(true)
	book_object.grab_focus(true)


func _show_diagnostics(path: String, errors: PackedStringArray) -> void:
	for message in errors:
		push_error(message)
	var lines: PackedStringArray = ["The book could not be loaded from %s" % path, ""]
	for message in errors:
		lines.append("• " + message)
	lines.append("")
	lines.append("The office is running without it. Fix the content file and restart.")
	_diagnostics_text.text = "\n".join(lines)
	_diagnostics.show()


static func _book_path_from_command_line(fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--book="):
			return argument.trim_prefix("--book=")
	return fallback
