class_name OfficeRoom
extends RefCounted
## The office as one room seen from four fixed perspectives (Build 011). Not a room
## graph or a camera: four facings in a fixed ring, and a small table of which wall each
## storage fixture stands against.
##
## - DESK is the seated home view: the player in the professor's chair, facing the desk,
##   the window and the door. It is the only forward-facing view; there is no standing
##   view of the same wall.
## - LEFT, REAR and RIGHT are the other three walls, seen standing. Turning left from the
##   chair faces the left wall, again the rear wall, again the right wall, and again the
##   desk; turning right goes round the other way. Turning around faces the opposite
##   wall. Every wall also has a direct way back to the chair.
##
## Placement is logical, not geometric: FIXTURE_WALLS says on which wall the bookcase,
## the specimen cabinet, the telephone and the correspondence tray stand, so a close-up
## opened there returns to that wall, and a save can be checked for an impossible
## combination (the shelf open while facing the rear wall). Everything else (the window,
## the door and visitor's chair, the calendar, notebook and wall map, the reading stand,
## the desk and its drawers) belongs to the seated view. Where a fixture is drawn on its
## wall is scene data only. This placement is a provisional test arrangement, not an
## approved floor plan: moving a fixture to another wall changes the meaning of saves
## made with it open, so it is a save-format decision.

## The seated home view (the professor's chair, facing the desk).
const DESK := &""
const LEFT := &"left"
const REAR := &"rear"
const RIGHT := &"right"
## Counter-clockwise from the desk: each step is a quarter turn to the left.
const RING: Array[StringName] = [DESK, LEFT, REAR, RIGHT]
## What a view requires when any facing will do (nothing open, standing anywhere).
const ANY := &"*"

## The wall each storage fixture's close-up belongs to (open view kinds). Provisional.
const FIXTURE_WALLS: Dictionary[StringName, StringName] = {
	WorkspaceState.VIEW_SHELF: LEFT,
	WorkspaceState.VIEW_CABINET: RIGHT,
	WorkspaceState.VIEW_INBOX: REAR,
	WorkspaceState.VIEW_TELEPHONE: REAR,
}
## The close-up of each home storage (BookData / ArtifactData / DeskData storages).
const STORAGE_VIEWS: Dictionary[String, StringName] = {
	BookData.STORAGE_BOOKSHELF: WorkspaceState.VIEW_SHELF,
	BookData.STORAGE_CORRESPONDENCE: WorkspaceState.VIEW_INBOX,
	ArtifactData.STORAGE_CABINET: WorkspaceState.VIEW_CABINET,
	DeskData.STORAGE: WorkspaceState.VIEW_DRAWERS,
}
const NAMES: Dictionary[StringName, String] = {
	DESK: "your chair",
	LEFT: "the left wall",
	REAR: "the rear wall",
	RIGHT: "the right wall",
}


## Short labels for ways to turn ("Left wall") and titles of the walls' views.
const LABELS: Dictionary[StringName, String] = {
	DESK: "Your chair",
	LEFT: "Left wall",
	REAR: "Rear wall",
	RIGHT: "Right wall",
}


static func is_facing(value: StringName) -> bool:
	return RING.has(value)


## A quarter turn to the left (counter-clockwise, seen from above).
static func turn_left(facing: StringName) -> StringName:
	return RING[(RING.find(facing) + 1) % RING.size()] if is_facing(facing) else DESK


static func turn_right(facing: StringName) -> StringName:
	return RING[(RING.find(facing) + RING.size() - 1) % RING.size()] if is_facing(facing) else DESK


static func turn_around(facing: StringName) -> StringName:
	return RING[(RING.find(facing) + 2) % RING.size()] if is_facing(facing) else DESK


## How `to` is reached from `from`: -1 a quarter turn left, 1 right, 2 around, 0 none.
static func turn_between(from: StringName, to: StringName) -> int:
	if not is_facing(from) or not is_facing(to) or from == to:
		return 0
	if turn_left(from) == to:
		return -1
	if turn_right(from) == to:
		return 1
	return 2


## "your chair", "the left wall"…
static func name_of(facing: StringName) -> String:
	return NAMES.get(facing, NAMES[DESK])


## "Your chair", "Left wall"…
static func label_of(facing: StringName) -> String:
	return LABELS.get(facing, LABELS[DESK])


## Where a fixture of this view stands, as a phrase for the player: "beside the desk"
## for the seated view, "on the rear wall" for a wall.
static func place_of(view_kind: StringName) -> String:
	var wall := wall_of(view_kind)
	return "beside the desk" if wall == DESK else "on %s" % name_of(wall)


## The facing from which a fixture's close-up (an open view kind) is reached.
static func wall_of(view_kind: StringName) -> StringName:
	return FIXTURE_WALLS.get(view_kind, DESK)


## The facing from which the close-up of a home storage is reached.
static func wall_of_storage(storage: String) -> StringName:
	return wall_of(STORAGE_VIEWS.get(storage, WorkspaceState.VIEW_NONE))


## The facing an open view requires: ANY with nothing open; a storage close-up's wall;
## for a book or artifact read from a storage close-up, that close-up's wall; for the
## comparison, the facing of the view it returns to; the seated view for everything
## else (the desk, its drawers, the map, notebook, calendar, door and visitors).
static func facing_for(kind: StringName, from: StringName, back_kind := WorkspaceState.VIEW_NONE,
		back_from := WorkspaceState.VIEW_NONE) -> StringName:
	match kind:
		WorkspaceState.VIEW_NONE:
			return ANY
		WorkspaceState.VIEW_BOOK, WorkspaceState.VIEW_ARTIFACT:
			return wall_of(from)
		WorkspaceState.VIEW_COMPARE:
			var back := facing_for(back_kind, back_from)
			return DESK if back == ANY else back
	return wall_of(kind)


## Why standing at `facing` with this view open is impossible, or "": the facing must be
## one of the four, a visitor seated across the desk keeps the player in the chair, and
## the view must be reached from that facing (see facing_for).
static func facing_problem(facing: StringName, kind: StringName, from: StringName, back_kind: StringName,
		back_from: StringName, someone_seated: bool) -> String:
	if not is_facing(facing):
		return "\"%s\" is not one of the room's perspectives (\"\", left, rear, right)" % facing
	if someone_seated and facing != DESK:
		return "with a visitor seated across the desk the player stays in the chair"
	var required := facing_for(kind, from, back_kind, back_from)
	if required != ANY and required != facing:
		return "that view is reached from %s, not %s" % [name_of(required), name_of(facing)]
	return ""
