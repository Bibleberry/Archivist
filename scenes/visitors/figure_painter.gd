class_name FigurePainter
extends RefCounted
## Draws a person from their one authored appearance (CharacterData.Appearance), so
## every view shows the same individual: the frontal bust (portraits, and the figure
## seated across the desk, which is the same bust at another size) and the side
## profile that passes the office window. Modest synthetic placeholder art: flat
## shapes, no assets. Final artwork can replace it without touching any rule.
##
## Sizes are relative to the head radius `r`, so a bust reads the same at any scale.
## Shapes that tell people apart (build, headwear, hair, spectacles, facial hair,
## colours) are drawn in both the bust and the profile.

const INK := Color(0.12, 0.08, 0.06)
const SPECTACLES := Color(0.32, 0.24, 0.12)


## The frontal head and shoulders: head centre `head`, head radius `r`; the coat
## continues down to `bottom` (canvas y), where a desk or frame would hide it.
static func draw_bust(canvas: CanvasItem, head: Vector2, r: float, look: CharacterData.Appearance, bottom: float) -> void:
	var sw := r * look.shoulder_scale()
	var shoulder_y := head.y + 1.55 * r
	bottom = maxf(bottom, shoulder_y + r)
	# Hair behind the head (long or gathered hair shows at the sides).
	if look.hair_style != "none":
		_ellipse(canvas, head + Vector2(0, -0.08 * r), 0.98 * r, 1.04 * r, look.hair)
		if look.hair_style == "bun" and look.headwear == "none":
			canvas.draw_circle(head + Vector2(0, -1.02 * r), 0.36 * r, look.hair)
	# Coat over the shoulders, the collar or blouse at the neck, then the neck.
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(head.x - 0.55 * r, head.y + 1.1 * r), Vector2(head.x - sw * 0.92, shoulder_y),
		Vector2(head.x - sw, shoulder_y + 0.5 * r), Vector2(head.x - sw * 1.04, bottom),
		Vector2(head.x + sw * 1.04, bottom), Vector2(head.x + sw, shoulder_y + 0.5 * r),
		Vector2(head.x + sw * 0.92, shoulder_y), Vector2(head.x + 0.55 * r, head.y + 1.1 * r),
	]), look.coat)
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(head.x - 0.5 * r, head.y + 1.08 * r), Vector2(head.x + 0.5 * r, head.y + 1.08 * r),
		Vector2(head.x, head.y + 2.1 * r),
	]), look.collar)
	var lapel := look.coat.darkened(0.25)
	canvas.draw_line(Vector2(head.x - 0.5 * r, head.y + 1.1 * r), Vector2(head.x, head.y + 2.15 * r), lapel, maxf(1.0, 0.09 * r))
	canvas.draw_line(Vector2(head.x + 0.5 * r, head.y + 1.1 * r), Vector2(head.x, head.y + 2.15 * r), lapel, maxf(1.0, 0.09 * r))
	canvas.draw_rect(Rect2(head.x - 0.3 * r, head.y + 0.6 * r, 0.6 * r, 0.55 * r), look.skin.darkened(0.12))
	# Head and face.
	_ellipse(canvas, head, 0.84 * r, r, look.skin)
	if look.hair_style == "short":
		_cap(canvas, head, 0.86 * r, 1.02 * r, -0.45 * r, look.hair)
	elif look.hair_style == "bun":
		_cap(canvas, head, 0.86 * r, 1.02 * r, -0.3 * r, look.hair)
	if look.facial_hair == "beard":
		canvas.draw_colored_polygon(PackedVector2Array([
			Vector2(head.x - 0.8 * r, head.y + 0.1 * r), Vector2(head.x - 0.55 * r, head.y + 0.85 * r),
			Vector2(head.x, head.y + 1.12 * r), Vector2(head.x + 0.55 * r, head.y + 0.85 * r),
			Vector2(head.x + 0.8 * r, head.y + 0.1 * r), Vector2(head.x + 0.4 * r, head.y + 0.62 * r),
			Vector2(head.x - 0.4 * r, head.y + 0.62 * r),
		]), look.hair)
	var eye := 0.08 * r
	for side: float in [-1.0, 1.0]:
		canvas.draw_circle(head + Vector2(side * 0.32 * r, 0.02 * r), eye, INK)
		# Brows, in the hair's colour.
		canvas.draw_line(head + Vector2(side * 0.18 * r, -0.2 * r), head + Vector2(side * 0.48 * r, -0.22 * r),
			look.hair.darkened(0.2), maxf(1.0, 0.07 * r))
	canvas.draw_line(head + Vector2(0, 0.08 * r), head + Vector2(-0.07 * r, 0.36 * r), look.skin.darkened(0.3), maxf(1.0, 0.06 * r))
	canvas.draw_line(head + Vector2(-0.2 * r, 0.6 * r), head + Vector2(0.2 * r, 0.6 * r), Color(0.55, 0.28, 0.25), maxf(1.0, 0.07 * r))
	if look.facial_hair == "moustache" or look.facial_hair == "beard":
		canvas.draw_colored_polygon(PackedVector2Array([
			head + Vector2(-0.38 * r, 0.56 * r), head + Vector2(-0.12 * r, 0.4 * r), head + Vector2(0, 0.45 * r),
			head + Vector2(0.12 * r, 0.4 * r), head + Vector2(0.38 * r, 0.56 * r), head + Vector2(0, 0.52 * r),
		]), look.hair.darkened(0.1))
	if look.spectacles:
		var width := maxf(1.0, 0.06 * r)
		for side: float in [-1.0, 1.0]:
			canvas.draw_arc(head + Vector2(side * 0.32 * r, 0.02 * r), 0.2 * r, 0.0, TAU, 20, SPECTACLES, width)
		canvas.draw_line(head + Vector2(-0.12 * r, 0.0), head + Vector2(0.12 * r, 0.0), SPECTACLES, width)
	_draw_hat_front(canvas, head, r, look)


## The side profile of someone walking right, as seen through the window: one
## silhouette, each part a darkened version of its own colour so people differ in
## tone as well as shape. `head` is the head centre; `r` the head radius.
static func draw_profile(canvas: CanvasItem, head: Vector2, r: float, look: CharacterData.Appearance, bottom: float, shade := 0.55) -> void:
	var depth := r * look.shoulder_scale() * 0.62
	var coat := look.coat.darkened(shade)
	var skin := look.skin.darkened(shade)
	var hair := look.hair.darkened(shade)
	# Body leaning slightly forward, walking.
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(head.x - 0.35 * r, head.y + 0.95 * r), Vector2(head.x - depth, head.y + 1.6 * r),
		Vector2(head.x - depth * 1.05, bottom), Vector2(head.x + depth * 0.95, bottom),
		Vector2(head.x + depth * 0.85, head.y + 1.6 * r), Vector2(head.x + 0.3 * r, head.y + 0.95 * r),
	]), coat)
	canvas.draw_rect(Rect2(head.x - 0.28 * r, head.y + 0.5 * r, 0.5 * r, 0.6 * r), skin)
	if look.hair_style != "none":
		canvas.draw_circle(head + Vector2(-0.12 * r, -0.06 * r), 0.98 * r, hair)
	if look.hair_style == "bun":
		canvas.draw_circle(head + Vector2(-0.98 * r, 0.12 * r), 0.36 * r, hair)
	_ellipse(canvas, head + Vector2(0.08 * r, 0.04 * r), 0.86 * r, 0.98 * r, skin)
	# Nose and chin facing the direction of travel.
	canvas.draw_colored_polygon(PackedVector2Array([
		head + Vector2(0.86 * r, -0.12 * r), head + Vector2(1.16 * r, 0.28 * r), head + Vector2(0.86 * r, 0.36 * r),
	]), skin)
	if look.facial_hair == "moustache" or look.facial_hair == "beard":
		canvas.draw_rect(Rect2(head.x + 0.62 * r, head.y + 0.4 * r, 0.42 * r, 0.16 * r), hair)
	if look.facial_hair == "beard":
		canvas.draw_colored_polygon(PackedVector2Array([
			head + Vector2(-0.1 * r, 0.3 * r), head + Vector2(0.95 * r, 0.5 * r), head + Vector2(0.7 * r, 1.12 * r),
			head + Vector2(0.0, 1.0 * r),
		]), hair)
	if look.spectacles:
		canvas.draw_line(head + Vector2(0.45 * r, -0.04 * r), head + Vector2(0.88 * r, -0.04 * r), SPECTACLES.darkened(shade), maxf(1.0, 0.08 * r))
	var hat := look.hat.darkened(shade)
	match look.headwear:
		"cloche":
			canvas.draw_colored_polygon(_arc_polygon(head + Vector2(-0.05 * r, -0.1 * r), 1.02 * r, 1.0 * r, PI * 0.92, PI * 2.04), hat)
			canvas.draw_rect(Rect2(head.x - 1.1 * r, head.y - 0.2 * r, 2.15 * r, 0.2 * r), hat.darkened(0.15))
		"flat_cap":
			canvas.draw_colored_polygon(PackedVector2Array([
				head + Vector2(-1.0 * r, -0.28 * r), head + Vector2(-0.8 * r, -0.95 * r), head + Vector2(0.35 * r, -1.05 * r),
				head + Vector2(0.95 * r, -0.62 * r), head + Vector2(1.45 * r, -0.4 * r), head + Vector2(1.4 * r, -0.28 * r),
			]), hat)
		"bowler":
			canvas.draw_colored_polygon(_arc_polygon(head + Vector2(0, -0.45 * r), 0.82 * r, 0.82 * r, PI, TAU), hat)
			canvas.draw_rect(Rect2(head.x - 1.2 * r, head.y - 0.5 * r, 2.4 * r, 0.14 * r), hat)


## Draws a portrait of `look` filling `rect`: a warm background and the bust. With
## the neutral placeholder appearance, `initials` are written on the coat so two
## placeholder people can still be told apart.
static func draw_portrait(canvas: CanvasItem, rect: Rect2, look: CharacterData.Appearance, initials := "") -> void:
	canvas.draw_rect(rect, Color(0.55, 0.47, 0.38))
	canvas.draw_rect(Rect2(rect.position.x, rect.end.y - rect.size.y * 0.18, rect.size.x, rect.size.y * 0.18), Color(0.47, 0.39, 0.31))
	var r := minf(rect.size.y * 0.21, rect.size.x * 0.24)
	var head := Vector2(rect.get_center().x, rect.position.y + rect.size.y * 0.42)
	draw_bust(canvas, head, r, look, rect.end.y)
	if not look.authored and not initials.is_empty():
		var font := ThemeDB.fallback_font
		var size := int(maxf(10.0, r * 0.7))
		var width := font.get_string_size(initials, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		canvas.draw_string(font, Vector2(head.x - width / 2.0, rect.end.y - r * 0.35), initials,
			HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.95, 0.92, 0.85))


static func _draw_hat_front(canvas: CanvasItem, head: Vector2, r: float, look: CharacterData.Appearance) -> void:
	match look.headwear:
		"cloche":
			# A close bell-shaped crown down to the brows, a narrow brim and a band.
			canvas.draw_colored_polygon(_arc_polygon(head + Vector2(0, -0.22 * r), 1.0 * r, 0.98 * r, PI, TAU), look.hat)
			canvas.draw_rect(Rect2(head.x - 1.12 * r, head.y - 0.3 * r, 2.24 * r, 0.2 * r), look.hat.darkened(0.15))
			canvas.draw_rect(Rect2(head.x - 0.98 * r, head.y - 0.52 * r, 1.96 * r, 0.14 * r), look.hat.lightened(0.25))
		"flat_cap":
			# A flat crown wider than the head, and the peak's shadow over the brow.
			_ellipse(canvas, head + Vector2(0, -0.72 * r), 1.08 * r, 0.42 * r, look.hat)
			canvas.draw_rect(Rect2(head.x - 0.98 * r, head.y - 0.72 * r, 1.96 * r, 0.3 * r), look.hat)
			canvas.draw_colored_polygon(PackedVector2Array([
				head + Vector2(-0.8 * r, -0.44 * r), head + Vector2(0.8 * r, -0.44 * r),
				head + Vector2(0.66 * r, -0.26 * r), head + Vector2(-0.66 * r, -0.26 * r),
			]), look.hat.darkened(0.3))
		"bowler":
			canvas.draw_colored_polygon(_arc_polygon(head + Vector2(0, -0.6 * r), 0.8 * r, 0.8 * r, PI, TAU), look.hat)
			_ellipse(canvas, head + Vector2(0, -0.6 * r), 1.2 * r, 0.16 * r, look.hat.darkened(0.2))


static func _ellipse(canvas: CanvasItem, centre: Vector2, rx: float, ry: float, colour: Color) -> void:
	canvas.draw_colored_polygon(_arc_polygon(centre, rx, ry, 0.0, TAU), colour)


## The part of an ellipse above the line `cut` (relative to the centre, negative is
## higher): hair over the crown of the head. An arc closed by a straight chord.
static func _cap(canvas: CanvasItem, centre: Vector2, rx: float, ry: float, cut: float, colour: Color) -> void:
	var t := asin(clampf(cut / ry, -0.95, 0.95))
	canvas.draw_colored_polygon(_arc_polygon(centre, rx, ry, PI - t, TAU + t), colour)


static func _arc_polygon(centre: Vector2, rx: float, ry: float, from: float, to: float, segments := 28) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in segments + 1:
		var angle := lerpf(from, to, float(i) / segments)
		points.append(centre + Vector2(cos(angle) * rx, sin(angle) * ry))
	return points
