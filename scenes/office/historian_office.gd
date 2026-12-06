class_name HistorianOffice
extends Control
## Placeholder historian's office: a bookshelf, a wall map, a desk and the focused
## reader and map views.
##
## Loads the library manifest, puts one movable BookObject on the desk and one spine
## on the shelf per book, and hangs the library's map on the wall. Books whose
## `shelf_location` is "desk" start on the desk; the others start on the shelf.
## Pressing a spine takes its book down to the desk, or brings it to the front if it
## is already there, so a book buried under others is always reachable. Every book
## opens in the same reader, and each book and map keeps its own reading position
## or selected pin for the session (WorkspaceState). If content cannot be loaded,
## the office runs with whatever did load and explains what did not.
##
## For playtesting other content:
##   godot --path . -- --library=res://path/to/library.json
##   godot --path . -- --book=res://path/to/book.json    (that one book only, no map)

## Emitted when the player selects a map location: the pair a future inquiry answer uses.
signal location_selected(map_id: StringName, pin_id: StringName)

const DEFAULT_LIBRARY_PATH := "res://content/library.json"
const DESK := "desk"
const BOOK_OBJECT_SCENE := preload("res://scenes/objects/book_object.tscn")
const BOOK_SPINE_SCENE := preload("res://scenes/objects/book_spine.tscn")
## Vertical position of books on the desk (0 top .. 1 bottom of their travel).
const DESK_ROW := 0.45

@export_file("*.json") var library_path := DEFAULT_LIBRARY_PATH
## When set, loads only this book instead of the library (authoring/playtesting).
@export_file("*.json") var book_path := ""

var session := WorkspaceState.new()
var _books: Dictionary[StringName, BookData] = {}
var _book_objects: Dictionary[StringName, BookObject] = {}
var _spines: Dictionary[StringName, BookSpine] = {}
var _map: MapData
var _map_artwork: Texture2D

@onready var workspace: DeskWorkspace = %Workspace
@onready var reader: BookReader = %Reader
@onready var map_view: MapView = %MapView
@onready var wall_map: WallMap = %WallMap
@onready var _office_objects: Control = %OfficeObjects
@onready var _spine_list: VBoxContainer = %Spines
@onready var _diagnostics: Control = %Diagnostics
@onready var _diagnostics_text: Label = %DiagnosticsText
@onready var _dismiss_button: Button = %DismissDiagnosticsButton


func _ready() -> void:
	_diagnostics.hide()
	wall_map.hide()
	workspace.object_activated.connect(_on_object_activated)
	reader.closed.connect(_on_reader_closed)
	reader.page_changed.connect(session.remember_page)
	map_view.pin_selected.connect(_on_pin_selected)
	map_view.closed.connect(_on_map_closed)
	wall_map.pressed.connect(open_map)
	_dismiss_button.pressed.connect(_dismiss_diagnostics)
	var library := _load_library()
	_populate(library)
	if not library.is_ok():
		_show_diagnostics(library.errors)


# --- Queries ------------------------------------------------------------------

## Library books in manifest order.
func book_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for book_id: StringName in _books:
		ids.append(book_id)
	return ids


func book_object_for(book_id: StringName) -> BookObject:
	return _book_objects.get(book_id)


func spine_for(book_id: StringName) -> BookSpine:
	return _spines.get(book_id)


func is_on_desk(book_id: StringName) -> bool:
	var object := book_object_for(book_id)
	return object != null and object.visible


func current_map() -> MapData:
	return _map


func last_viewed_page_id(book_id: StringName) -> StringName:
	return session.page_for(book_id)


## The most recently selected map location as {"map_id", "pin_id"}, or {}.
func selected_location() -> Dictionary:
	return session.last_location()


func is_modal_open() -> bool:
	return reader.is_open() or map_view.is_open() or _diagnostics.visible


# --- Actions ------------------------------------------------------------------

## Takes a book from the shelf to the desk, or brings it to the front of the desk if
## it is already there. Either way it ends up on top, with focus.
func retrieve_book(book_id: StringName) -> bool:
	var object := book_object_for(book_id)
	if object == null or is_modal_open():
		return false
	workspace.cancel_placement()
	object.show()
	object.move_to_front()
	_spines[book_id].set_on_desk(true)
	# Visible focus marks which book just came forward; Enter opens it.
	object.grab_focus()
	return true


func open_book(book_id: StringName) -> bool:
	var book: BookData = _books.get(book_id)
	if book == null or is_modal_open():
		return false
	_set_office_interactive(false)
	reader.open_book(book, session.page_for(book_id))
	return true


func open_map() -> bool:
	if _map == null or is_modal_open():
		return false
	_set_office_interactive(false)
	map_view.open_map(_map, _map_artwork, session.pin_for(_map.id))
	return true


# --- Loading ------------------------------------------------------------------

func _load_library() -> LibraryLoader.Result:
	var single_book := _command_line_value("--book=", book_path)
	if not single_book.is_empty():
		return LibraryLoader.single_book(single_book)
	return LibraryLoader.load_file(_command_line_value("--library=", library_path))


func _populate(library: LibraryLoader.Result) -> void:
	var count := library.books.size()
	for i in count:
		var book := library.books[i]
		_books[book.id] = book

		var object: BookObject = BOOK_OBJECT_SCENE.instantiate()
		object.name = "Book_%s" % book.id
		# Each book has its own spot along the desk, so none start on top of another.
		object.normalized_position = Vector2(0.5 if count == 1 else lerpf(0.08, 0.92, float(i) / (count - 1)), DESK_ROW)
		workspace.add_child(object)
		object.set_book(book, i)
		workspace.register_object(object)
		_book_objects[book.id] = object

		var spine: BookSpine = BOOK_SPINE_SCENE.instantiate()
		spine.name = "Spine_%s" % book.id
		_spine_list.add_child(spine)
		spine.set_book(book, i)
		spine.pressed.connect(retrieve_book.bind(book.id))
		_spines[book.id] = spine

		var starts_on_desk := book.shelf_location == DESK
		object.visible = starts_on_desk
		spine.set_on_desk(starts_on_desk)

	if library.maps.is_empty():
		return
	if library.maps.size() > 1:
		push_warning("This build hangs one map; showing %s and ignoring %d more." % [
			library.maps[0].id, library.maps.size() - 1])
	_map = library.maps[0]
	_map_artwork = load(_map.artwork) as Texture2D if not _map.artwork.is_empty() else null
	wall_map.set_map(_map, _map_artwork)
	wall_map.show()


# --- Events -------------------------------------------------------------------

func _on_object_activated(object: DeskObject) -> void:
	if object is BookObject:
		open_book(object.content_id)


func _on_reader_closed(book_id: StringName, page_id: StringName) -> void:
	session.remember_page(book_id, page_id)
	_set_office_interactive(true)
	book_object_for(book_id).grab_focus(true)


func _on_pin_selected(map_id: StringName, pin_id: StringName) -> void:
	session.select_pin(map_id, pin_id)
	location_selected.emit(map_id, pin_id)


func _on_map_closed(_map_id: StringName) -> void:
	_set_office_interactive(true)
	wall_map.grab_focus(true)


## Enables or disables everything in the room beneath a modal view: the desk and its
## books, the shelf and the wall map (pointer input and keyboard focus).
func _set_office_interactive(enabled: bool) -> void:
	workspace.set_interactive(enabled)
	_office_objects.mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED if enabled else MOUSE_BEHAVIOR_DISABLED
	_office_objects.focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED if enabled else FOCUS_BEHAVIOR_DISABLED


func _show_diagnostics(errors: PackedStringArray) -> void:
	for message in errors:
		push_error(message)
	var lines: PackedStringArray = ["Some archive content could not be loaded:", ""]
	for message in errors:
		lines.append("• " + message)
	lines.append("")
	lines.append("The office is running without it; nothing has been put in its place. Fix the content and restart.")
	_diagnostics_text.text = "\n".join(lines)
	_set_office_interactive(false)
	_diagnostics.show()
	_dismiss_button.grab_focus(true)


func _dismiss_diagnostics() -> void:
	_diagnostics.hide()
	_set_office_interactive(true)


static func _command_line_value(prefix: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(prefix):
			return argument.trim_prefix(prefix)
	return fallback
