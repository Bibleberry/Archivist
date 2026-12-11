class_name WorkspaceState
extends RefCounted
## Research context: where the player was in each book and map, how each artifact was
## last being inspected, unfinished findings for each inquiry, which inquiry is
## selected for research, the desk layout, which view was open and which way the player
## faced in the room (Build 011).
##
## Each book keeps its own last viewed page ID and each map its own inspected pin,
## so switching between resources never resets or crosses positions. Nothing here
## refers to scene nodes or screen positions: desk placements are normalized 0..1
## positions in the desk's free travel area, ordered back to front. This one desk record
## is the only arrangement of the desk: the working board and the seated view's
## perspective (Build 012) both present it, and neither keeps a layout of its own. It is saved as
## the `workspace` record, separately from progress (architecture §6).
##
## The comparative workspace (Build 009) keeps its own two panes: which source each
## shows and where in it, independent of the ordinary positions above, so comparing
## never moves a bookmark, a face, a frame or a map selection, and two panes can show
## the same source at different places. The pair stays when the comparison is closed,
## to be reopened; `comparison_back_*` names the view that closing it returns to. A pane
## only ever names something lying on the desk (Build 012 acceptance correction): the
## session empties a pane when its source is put away (GameSession._settle_panes).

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
## The specimen cabinet close-up.
const VIEW_CABINET := &"cabinet"
## An artifact open for close inspection; the view's ID is the artifact.
const VIEW_ARTIFACT := &"artifact"
## The comparative workspace: two sources side by side (no ID; see `compared`).
const VIEW_COMPARE := &"compare"
## The desk seen from the player's side (Build 010): every drawer, from the chair pushed
## back. A fixed perspective of its own, not a close-up of the seated view (no ID).
const VIEW_DRAWERS := &"drawers"
## One desk drawer pulled open, its contents in view; the view's ID is the drawer. It
## always returns to VIEW_DRAWERS. A book or artifact read "from" a drawer
## (`open_view_from` VIEW_DRAWER) returns to its own home drawer.
const VIEW_DRAWER := &"drawer"
## The drop box by the door (Build 014): post that has arrived, before it is taken to
## its home or the desk. In the seated view (no ID).
const VIEW_DROP_BOX := &"drop_box"
## Panes in the comparative workspace: 0 on the left, 1 on the right.
const COMPARE_PANES := 2

## Inspection never zooms out past the fitted view (1) and is saved within this cap;
## the inspection view limits it further to what the artwork's resolution supports.
const MAX_SAVED_ZOOM := 64.0


## Where one available book, letter or artifact is: on the desk (at a normalized
## position) or in its home storage (with the position it last had on the desk).
## `under` (Build 014) is the thing it rests on in a pile (&"" when it lies on the desk
## itself, or is put away): a pile's members follow one another in the desk order, base
## first, and each one's position is set by the stacking rule (DeskStacking).
class DeskEntry:
	extends RefCounted
	var resource_id: StringName
	var on_desk := false
	var position := Vector2(0.5, 0.5)
	var under: StringName = &""

	func _init(id: StringName = &"", desk := false, at := Vector2(0.5, 0.5), resting_on: StringName = &"") -> void:
		resource_id = id
		on_desk = desk
		position = at
		under = resting_on

	func equals(other: DeskEntry) -> bool:
		return resource_id == other.resource_id and on_desk == other.on_desk and position.is_equal_approx(other.position) \
			and under == other.under


## How one face of an artifact was last framed: `zoom` 1 is the whole face fitted to
## the view, larger is closer; `center` is the point of the artwork (normalized 0..1)
## at the middle of the view. Independent of screen size and orientation.
class ViewFrame:
	extends RefCounted
	var zoom := 1.0
	var center := Vector2(0.5, 0.5)

	func _init(at_zoom := 1.0, at_center := Vector2(0.5, 0.5)) -> void:
		zoom = clampf(at_zoom, 1.0, MAX_SAVED_ZOOM)
		center = at_center.clamp(Vector2.ZERO, Vector2.ONE)

	func equals(other: ViewFrame) -> bool:
		return is_equal_approx(zoom, other.zoom) and center.is_equal_approx(other.center)


## One pane of the comparison: the source it shows and where, kept apart from the
## ordinary reading positions. `kind` is VIEW_BOOK (a book, letter or the Bible),
## VIEW_ARTIFACT or VIEW_MAP; `at` is the page shown, the Bible's verse at the top of
## the pane, the artifact's face shown, or the map's inspected pin (&"" for none);
## `frames` is how this pane last framed each face of an artifact (empty otherwise).
class ComparedSource:
	extends RefCounted
	var kind: StringName
	var resource_id: StringName
	var at: StringName
	var frames: Dictionary[StringName, ViewFrame] = {}

	func _init(of_kind: StringName = &"", id: StringName = &"", position: StringName = &"") -> void:
		kind = of_kind
		resource_id = id
		at = position

	func copy() -> ComparedSource:
		var other := ComparedSource.new(kind, resource_id, at)
		for view_id: StringName in frames:
			other.frames[view_id] = ViewFrame.new(frames[view_id].zoom, frames[view_id].center)
		return other

	func equals(other: ComparedSource) -> bool:
		if other == null or kind != other.kind or resource_id != other.resource_id or at != other.at \
				or frames.size() != other.frames.size():
			return false
		for view_id: StringName in frames:
			if not other.frames.has(view_id) or not frames[view_id].equals(other.frames[view_id]):
				return false
		return true


var _pages: Dictionary[StringName, StringName] = {}
var _pins: Dictionary[StringName, StringName] = {}
var _last_location: Dictionary = {}
var _findings: Dictionary[StringName, Findings] = {}
## Artifact ID -> the face last selected; view ID -> how it was last framed.
var _faces: Dictionary[StringName, StringName] = {}
var _frames: Dictionary[StringName, ViewFrame] = {}
## Back to front. Empty until the office first records a layout.
var desk: Array[DeskEntry] = []
var open_view: StringName = VIEW_NONE
## Where the player is (Build 016): &"" in the office, else an atlas location, the
## viewpoint looked from there, and the feature open at it (&"" for none). The office's
## own facing, open view and desk are left exactly as they were while away.
var location_id: StringName = &""
var location_viewpoint: StringName = &""
var location_feature: StringName = &""
var open_view_id: StringName = &""
## The view that the open view returns to when closed: VIEW_NONE (the desk),
## VIEW_SHELF, VIEW_INBOX, VIEW_CABINET or VIEW_DRAWER for a resource read from its
## storage, VIEW_NOTEBOOK for the Bible or an artifact opened from the notebook, or
## VIEW_VISITOR for the notebook opened during a consultation.
var open_view_from: StringName = VIEW_NONE
## Which way the player faces in the room (Build 011, see OfficeRoom): OfficeRoom.DESK
## (&"", the seated home view), the left, rear or right wall, or (Build 012)
## OfficeRoom.BOARD, the working board looking down at the desktop. It is the
## perspective beneath every close-up: a close-up of a fixture on a wall is open while
## facing that wall and closes back to it; a book opened from the desk is open over the
## board and closes back to it. Logical only; nothing about where anything is drawn.
var facing: StringName = &""
## The inquiry that research actions (adding a page, choosing a place) apply to: a
## received, unresolved case, or &"" for none. Chosen explicitly by the player,
## or automatically only when exactly one inquiry is open. GameSession keeps it valid.
var selected_case_id: StringName = &""
## The two comparison panes (null: empty, offering the choice of a source).
var _compared: Array[ComparedSource] = [null, null]
## While the comparison is open: the view closing it returns to (VIEW_NONE for the
## desk, or the book, artifact or map view it was opened from, with that view's own
## origin). Empty while it is closed.
var comparison_back_view: StringName = VIEW_NONE
var comparison_back_id: StringName = &""
var comparison_back_from: StringName = VIEW_NONE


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


## The face of an artifact last selected for inspection, or &"" if never inspected.
func face_for(artifact_id: StringName) -> StringName:
	return _faces.get(artifact_id, &"")


func remember_face(artifact_id: StringName, view_id: StringName) -> void:
	_faces[artifact_id] = view_id


func faces() -> Dictionary[StringName, StringName]:
	return _faces.duplicate()


## How a face was last framed, or null if it never was (shown fitted).
func frame_for(view_id: StringName) -> ViewFrame:
	return _frames.get(view_id)


func remember_frame(view_id: StringName, frame: ViewFrame) -> void:
	_frames[view_id] = frame


func frames() -> Dictionary[StringName, ViewFrame]:
	return _frames.duplicate()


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


func desk_entry(resource_id: StringName) -> DeskEntry:
	for entry in desk:
		if entry.resource_id == resource_id:
			return entry
	return null


## A copy of what a comparison pane shows, or null when it is empty (or out of range).
func compared(pane: int) -> ComparedSource:
	if pane < 0 or pane >= COMPARE_PANES or _compared[pane] == null:
		return null
	return _compared[pane].copy()


## GameSession and SaveCodec are the only writers; `source` is stored as given.
func set_compared(pane: int, source: ComparedSource) -> void:
	if pane >= 0 and pane < COMPARE_PANES:
		_compared[pane] = source


func set_comparison_back(kind: StringName, id: StringName, from: StringName) -> void:
	comparison_back_view = kind
	comparison_back_id = id
	comparison_back_from = from
