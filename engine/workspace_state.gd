class_name WorkspaceState
extends RefCounted
## Research context: where the player was in each book and map, unfinished findings
## for each inquiry, which inquiry is selected for research, the desk layout and
## which view was open.
##
## Each book keeps its own last viewed page ID and each map its own inspected pin,
## so switching between resources never resets or crosses positions. Nothing here
## refers to scene nodes or screen positions: desk placements are normalized 0..1
## positions in the desk's free travel area, ordered back to front. It is saved as
## the `workspace` record, separately from progress (architecture §6).

const VIEW_NONE := &""
const VIEW_BOOK := &"book"
const VIEW_MAP := &"map"
const VIEW_NOTEBOOK := &"notebook"
## A visitor seated across the desk; the view's ID is their case.
const VIEW_VISITOR := &"visitor"
## The bookshelf close-up.
const VIEW_SHELF := &"shelf"
## The correspondence tray close-up.
const VIEW_INBOX := &"inbox"
## The telephone and its directory of contacts.
const VIEW_TELEPHONE := &"telephone"
## The office door, answered: a visitor still standing at it (the view's ID is their
## case), before they are invited in or asked to come another time.
const VIEW_DOORWAY := &"doorway"


## Where one available book is: on the desk (at a normalized position) or on the shelf.
class DeskEntry:
	extends RefCounted
	var book_id: StringName
	var on_desk := false
	var position := Vector2(0.5, 0.5)

	func _init(id: StringName = &"", desk := false, at := Vector2(0.5, 0.5)) -> void:
		book_id = id
		on_desk = desk
		position = at

	func equals(other: DeskEntry) -> bool:
		return book_id == other.book_id and on_desk == other.on_desk and position.is_equal_approx(other.position)


var _pages: Dictionary[StringName, StringName] = {}
var _pins: Dictionary[StringName, StringName] = {}
var _last_location: Dictionary = {}
var _findings: Dictionary[StringName, Findings] = {}
## Back to front. Empty until the office first records a layout.
var desk: Array[DeskEntry] = []
var open_view: StringName = VIEW_NONE
var open_view_id: StringName = &""
## The view that the open view returns to when closed: VIEW_NONE (the desk),
## VIEW_SHELF or VIEW_INBOX for a resource read from its storage, or VIEW_VISITOR
## for the notebook opened during a consultation.
var open_view_from: StringName = VIEW_NONE
## The inquiry that research actions (adding a page, choosing a place) apply to: a
## received, unresolved case, or &"" for none. Chosen explicitly by the player,
## or automatically only when exactly one inquiry is open. GameSession keeps it valid.
var selected_case_id: StringName = &""


## Last viewed page ID of a book, or &"" if it has not been opened.
func page_for(book_id: StringName) -> StringName:
	return _pages.get(book_id, &"")


func remember_page(book_id: StringName, page_id: StringName) -> void:
	_pages[book_id] = page_id


func pages() -> Dictionary[StringName, StringName]:
	return _pages.duplicate()


## Inspected pin ID on a map, or &"" if none has been selected.
func pin_for(map_id: StringName) -> StringName:
	return _pins.get(map_id, &"")


func select_pin(map_id: StringName, pin_id: StringName) -> void:
	_pins[map_id] = pin_id
	_last_location = {"map_id": map_id, "pin_id": pin_id}


func pins() -> Dictionary[StringName, StringName]:
	return _pins.duplicate()


## The most recently inspected map location as {"map_id", "pin_id"}, or {}. This
## is what the player last looked at, not the place proposed in any findings.
## Returns a copy.
func last_location() -> Dictionary:
	return _last_location.duplicate()


## The findings record for an inquiry, created empty on first use. GameSession is
## the only writer.
func findings_for(case_id: StringName) -> Findings:
	if not _findings.has(case_id):
		_findings[case_id] = Findings.new()
	return _findings[case_id]


func has_findings(case_id: StringName) -> bool:
	return _findings.has(case_id)


func findings_case_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	ids.assign(_findings.keys())
	return ids


func desk_entry(book_id: StringName) -> DeskEntry:
	for entry in desk:
		if entry.book_id == book_id:
			return entry
	return null
