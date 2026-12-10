class_name DeskStacking
extends RefCounted
## The desk's snap-to stacking rule (Build 014): pure, deterministic geometry over the
## one desk record (WorkspaceState.desk). No physics: nothing settles over time, nothing
## slides off, and the same record and the same drop always give the same result.
##
## Board space. The desk is DESK pixels (the working board's reference desktop,
## DeskProjection.REFERENCE_BOARD, checked equal by the tests). A thing's normalized
## position (0..1) is where it lies within its free travel (the desk less its own size),
## exactly as on the board, so its top left corner is `normalized * (DESK - size)`.
##
## Kinds, and what may rest on what:
## - BOUND: a closed book (the Bible included). It may rest on another book.
## - SHEET: a letter, photograph or illustration (flat paper or a mounted print). It may
##   rest on a book or another sheet.
## - OBJECT: a dimensional object on its felt tray. It never rests on anything and
##   nothing rests on it (it lies free, and may simply overlap other things).
## A book never rests on a sheet (a heavy book is not laid on a letter or a print).
##
## Snapping. A thing dropped on the desk snaps onto the frontmost pile (or single thing)
## whose footprint its own footprint covers by at least SNAP_OVERLAP of the smaller of
## the two, when it may rest on that pile's top and the pile is lower than MAX_PILE. If
## the frontmost thing it covers that much cannot take it, it lies free where it was
## dropped: it never snaps onto something hidden beneath. A smaller overlap is free
## arrangement: things may overlap without being stacked.
##
## A pile is drawn neatly: each level lies STEP pixels (right and nearer) from the one
## below, so the edges of everything beneath stay visible and the pile's height can be
## read in both views. Levels are counted from the pile's base (0).

const BOUND := &"bound"
const SHEET := &"sheet"
const OBJECT := &"object"

## The working board's desktop, in canvas units (DeskProjection.REFERENCE_BOARD).
const DESK := Vector2(1128, 548)
## A book or letter on the board (BookObject): its whole control, and the cover or sheet
## that lies on the desk (above its Move and Put away buttons).
const BOOK_SIZE := Vector2(200, 270)
const BOOK_FOOTPRINT := Vector2(200, 200)
## An artifact on its felt tray (ArtifactObject).
const ARTIFACT_SIZE := Vector2(200, 250)
const ARTIFACT_FOOTPRINT := Vector2(200, 180)
## How far each level of a pile lies from the one beneath it, in board pixels.
const STEP := Vector2(6, 16)
## The share of the smaller footprint that must be covered for a drop to snap.
const SNAP_OVERLAP := 0.5
## The most things in one pile.
const MAX_PILE := 6
## The gap left beside a pile when something is taken off it.
const BESIDE_GAP := 24.0


static func kind_of(resource_id: StringName, library: LibraryLoader.Result) -> StringName:
	var book := library.book(resource_id)
	if book:
		return SHEET if book.is_correspondence() or book.type == "letter" else BOUND
	var artifact := library.artifact(resource_id)
	if artifact:
		return SHEET if artifact.is_flat() else OBJECT
	return OBJECT


## Whether a thing of kind `upper` may rest on one of kind `lower`.
static func may_rest_on(upper: StringName, lower: StringName) -> bool:
	if upper == OBJECT or lower == OBJECT:
		return false
	return lower == BOUND or upper == SHEET


static func size_of(resource_id: StringName, library: LibraryLoader.Result) -> Vector2:
	return ARTIFACT_SIZE if library.artifact(resource_id) else BOOK_SIZE


static func footprint_of(resource_id: StringName, library: LibraryLoader.Result) -> Vector2:
	return ARTIFACT_FOOTPRINT if library.artifact(resource_id) else BOOK_FOOTPRINT


## The top left corner, in board pixels, of a thing of `size` at a normalized position.
static func corner(normalized: Vector2, size: Vector2) -> Vector2:
	return normalized.clamp(Vector2.ZERO, Vector2.ONE) * (DESK - size).max(Vector2.ZERO)


## The normalized position putting a thing of `size` with its top left corner at
## `at_corner` (kept on the desk).
static func normalized(at_corner: Vector2, size: Vector2) -> Vector2:
	var travel := (DESK - size).max(Vector2.ZERO)
	return Vector2(
		clampf(at_corner.x / travel.x, 0.0, 1.0) if travel.x > 0.0 else 0.5,
		clampf(at_corner.y / travel.y, 0.0, 1.0) if travel.y > 0.0 else 0.5)


## The footprint of a thing lying at a normalized position, in board pixels.
static func footprint_rect(resource_id: StringName, at: Vector2, library: LibraryLoader.Result) -> Rect2:
	return Rect2(corner(at, size_of(resource_id, library)), footprint_of(resource_id, library))


## How much of the smaller of two footprints they share (0..1).
static func overlap(a: Rect2, b: Rect2) -> float:
	var shared := a.intersection(b)
	var smaller := minf(a.get_area(), b.get_area())
	return shared.get_area() / smaller if smaller > 0.0 and a.intersects(b) else 0.0


## Where level `level` of a pile lies, given its base's position: the base's corner moved
## `level` STEPs, as a normalized position for a thing of the given size.
static func level_position(base_id: StringName, base_at: Vector2, level: int, resource_id: StringName,
		library: LibraryLoader.Result) -> Vector2:
	var base_corner := corner(base_at, size_of(base_id, library))
	return normalized(base_corner + STEP * level, size_of(resource_id, library))


## Where something taken off a pile is laid: beside the pile's base, to the right if
## there is room, else to the left, at the base's depth.
static func beside(base_id: StringName, base_at: Vector2, resource_id: StringName, library: LibraryLoader.Result) -> Vector2:
	var base_corner := corner(base_at, size_of(base_id, library))
	var size := size_of(resource_id, library)
	var right := base_corner.x + size_of(base_id, library).x + BESIDE_GAP
	var x := right if right + size.x <= DESK.x else base_corner.x - size.x - BESIDE_GAP
	return normalized(Vector2(x, base_corner.y), size)
