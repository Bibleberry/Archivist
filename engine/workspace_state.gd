class_name WorkspaceState
extends RefCounted
## Session-only research context: where the player was in each book and map.
##
## Each book keeps its own last viewed page ID and each map its own selected pin,
## so switching between resources never resets or crosses positions. Nothing here
## refers to scene nodes or screen positions; it is shaped to be saved later
## (architecture §6, `workspace`), but it is not persisted yet.

var _pages: Dictionary[StringName, StringName] = {}
var _pins: Dictionary[StringName, StringName] = {}
var _last_location: Dictionary = {}


## Last viewed page ID of a book, or &"" if it has not been opened this session.
func page_for(book_id: StringName) -> StringName:
	return _pages.get(book_id, &"")


func remember_page(book_id: StringName, page_id: StringName) -> void:
	_pages[book_id] = page_id


## Selected pin ID on a map, or &"" if none has been selected this session.
func pin_for(map_id: StringName) -> StringName:
	return _pins.get(map_id, &"")


func select_pin(map_id: StringName, pin_id: StringName) -> void:
	_pins[map_id] = pin_id
	_last_location = {"map_id": map_id, "pin_id": pin_id}


## The most recently selected map location as {"map_id", "pin_id"} (the shape of a
## case's `location` answer in schema §7), or {} if none. Returns a copy.
func last_location() -> Dictionary:
	return _last_location.duplicate()
