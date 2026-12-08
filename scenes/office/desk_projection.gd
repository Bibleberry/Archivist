class_name DeskProjection
extends RefCounted
## How the seated view draws the desk's arrangement in perspective (Build 012). A pure,
## deterministic presentation transform: it reads the one desk record (normalized
## positions and their order, WorkspaceState.desk) and never writes anything back, so
## the working board and the seated view can never disagree about where something lies.
##
## The mapping, from the desk's own coordinates to the seated surface:
## 1. Board space. The desktop is the unit square: x from its left edge (0) to its
##    right edge (1), y from the far edge (0, by the window) to the near edge (1, by the
##    chair). An object's normalized position is where it lies within its free travel
##    (the desk less the object's own size), exactly as on the board, so an object at
##    (0, 0) touches the far left corner and one at (1, 1) the near right corner. Its
##    size, as a fraction of the desk, is its size on the board, whose desk is always
##    REFERENCE_BOARD, so it is the same whatever the window.
## 2. The trapezoid. Board space is drawn as a trapezoid filling the seated surface: the
##    near edge spans the surface's full width at its bottom, the far edge FAR_WIDTH of
##    it at its top, centred. A board point (x, y) goes to the row y of the way down the
##    surface, and x of the way across that row. Everything farther away is therefore
##    narrower and higher up, so relative left/right and near/far are kept, and an
##    object's corners are projected the same way, giving its outline in perspective.
## 3. Order. Objects are drawn back to front in the desk record's order, the same order
##    in which the board stacks them, so what overlaps what is the same in both views.
## Proxies are simplified (a cover, a sheet, a tray with a thumbnail); no 3D, no physics.

## The working board's desktop, in canvas units: WorkingBoard always lays its desk out at
## exactly this size (checked by the tests), so an object covers the same part of the
## desk at every window size.
const REFERENCE_BOARD := Vector2(1128, 548)
## The far edge's width, as a fraction of the near edge's.
const FAR_WIDTH := 0.78


## Where an object lies on the desk, in board space: its whole rect given its
## normalized position (0..1 within its free travel) and its size on the board.
static func board_rect(normalized: Vector2, object_size: Vector2) -> Rect2:
	var extent := (object_size / REFERENCE_BOARD).clamp(Vector2.ZERO, Vector2.ONE)
	var top_left := normalized.clamp(Vector2.ZERO, Vector2.ONE) * (Vector2.ONE - extent)
	return Rect2(top_left, extent)


## A part of an object (`part`, in the object's own pixels, e.g. a book's cover without
## its buttons), in board space.
static func board_part(normalized: Vector2, object_size: Vector2, part: Rect2) -> Rect2:
	var whole := board_rect(normalized, object_size)
	return Rect2(whole.position + part.position / REFERENCE_BOARD, part.size / REFERENCE_BOARD)


## A board point on a seated surface of size `surface`.
static func project(board_point: Vector2, surface: Vector2) -> Vector2:
	var depth := clampf(board_point.y, 0.0, 1.0)
	var row := surface.x * scale_at(depth)
	return Vector2(surface.x * 0.5 + (clampf(board_point.x, 0.0, 1.0) - 0.5) * row, depth * surface.y)


## How much narrower a row of the desk is drawn at this depth (FAR_WIDTH far, 1 near).
static func scale_at(depth: float) -> float:
	return lerpf(FAR_WIDTH, 1.0, clampf(depth, 0.0, 1.0))


## A board rect's corners on the surface: far left, far right, near right, near left.
static func project_rect(rect: Rect2, surface: Vector2) -> PackedVector2Array:
	return PackedVector2Array([
		project(rect.position, surface),
		project(Vector2(rect.end.x, rect.position.y), surface),
		project(rect.end, surface),
		project(Vector2(rect.position.x, rect.end.y), surface),
	])


## The desktop itself on the surface.
static func desktop(surface: Vector2) -> PackedVector2Array:
	return project_rect(Rect2(Vector2.ZERO, Vector2.ONE), surface)
