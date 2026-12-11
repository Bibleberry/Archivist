class_name CourtPainter
extends RefCounted
## Draws the synthetic courtyard — the one outdoor place both views show — and the
## weather over it, in the courtyard's design space (1280 × 800). The interior view
## draws the same courtyard, cropped and scaled, behind its window glass, so both
## perspectives always agree. Every shape is an original procedural placeholder.
##
## "Painted" here means the stand-in for authored art (sky, roofs, wall, door, tree,
## ground). Everything else is a runtime effect, layered over it and scaled per view.

const SIZE := Vector2(1280, 800)
const HORIZON := 420.0
const GROUND := 610.0
const DOOR := Rect2(560, 440, 120, 170)
const NOTICE := Rect2(770, 480, 90, 64)
const TREE := Vector2(230, 610)

const STONE := Color(0.66, 0.6, 0.5)
const STONE_DARK := Color(0.5, 0.45, 0.38)
const DOOR_WOOD := Color(0.36, 0.24, 0.15)
const COBBLE := Color(0.5, 0.48, 0.44)
const LEAF := Color(0.33, 0.45, 0.3)
const BARK := Color(0.3, 0.24, 0.18)
const PAPER := Color(0.9, 0.87, 0.78)


## Light on painted surfaces: the hour's ambient, lowered a little by lost daylight.
static func surface_light(pal: Dictionary, look: Dictionary) -> Color:
	var amb: Color = pal[&"ambient"]
	var k := 1.0 - 0.3 * float(look[&"dim"]) * float(pal[&"daylight"])
	return Color(amb.r * k, amb.g * k, amb.b * k)


static func lit(c: Color, light: Color) -> Color:
	return Color(c.r * light.r, c.g * light.g, c.b * light.b, c.a)


static func sky_colors(pal: Dictionary, look: Dictionary) -> Array[Color]:
	var cloud := float(look[&"cloud"])
	var grey: Color = pal[&"cloud_sky"]
	var top: Color = (pal[&"sky_top"] as Color).lerp(grey, clampf(cloud * 0.95, 0.0, 1.0))
	var low: Color = (pal[&"sky_low"] as Color).lerp(grey.lightened(0.12), clampf(cloud * 0.85, 0.0, 1.0))
	var mist := float(look[&"mist"])
	low = low.lerp(grey.lightened(0.3), mist * 0.6)
	return [top, low]


static func vgradient(ci: CanvasItem, rect: Rect2, top: Color, bottom: Color) -> void:
	ci.draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y)]), PackedColorArray([top, top, bottom, bottom]))


## The painted courtyard: sky, roofs, wall, door, notice, ground, wetness. A plate, if
## given, replaces it all (the plate is the author's painting of that condition).
static func draw_court(ci: CanvasItem, pal: Dictionary, look: Dictionary, plate: Texture2D) -> void:
	var light := surface_light(pal, look)
	if plate != null:
		ci.draw_texture_rect(plate, Rect2(Vector2.ZERO, SIZE), false, Color(light.r, light.g, light.b))
		return
	var sky := sky_colors(pal, look)
	vgradient(ci, Rect2(0, 0, SIZE.x, HORIZON + 40), sky[0], sky[1])
	# Far roofs.
	var far: Color = (pal[&"far"] as Color).lerp(sky[1], 0.25 + 0.5 * float(look[&"mist"]))
	var roofs := PackedVector2Array([Vector2(0, 420), Vector2(0, 360), Vector2(120, 330), Vector2(240, 360),
		Vector2(240, 340), Vector2(380, 300), Vector2(520, 345), Vector2(700, 345), Vector2(700, 320),
		Vector2(760, 320), Vector2(760, 345), Vector2(900, 345), Vector2(1040, 290), Vector2(1180, 345),
		Vector2(1280, 330), Vector2(1280, 420)])
	ci.draw_colored_polygon(roofs, far)
	# Courtyard wall with coursing.
	ci.draw_rect(Rect2(0, 380, SIZE.x, GROUND - 380), lit(STONE, light))
	for row in 9:
		var y := 400.0 + row * 24.0
		ci.draw_line(Vector2(0, y), Vector2(SIZE.x, y), lit(STONE_DARK, light), 1.0)
	ci.draw_rect(Rect2(0, 376, SIZE.x, 10), lit(STONE_DARK, light))
	# Door, recess and step.
	ci.draw_rect(DOOR.grow(10), lit(STONE_DARK, light))
	ci.draw_rect(DOOR, lit(DOOR_WOOD, light))
	for i in 3:
		ci.draw_line(Vector2(DOOR.position.x + 30 + i * 30, DOOR.position.y + 8),
			Vector2(DOOR.position.x + 30 + i * 30, DOOR.end.y - 6), lit(DOOR_WOOD.darkened(0.3), light), 2.0)
	ci.draw_circle(Vector2(DOOR.end.x - 18, DOOR.position.y + 92), 4.0, lit(Color(0.7, 0.6, 0.3), light))
	# Notice board: a painted surface the weather must never veil.
	ci.draw_rect(NOTICE.grow(5), lit(DOOR_WOOD, light))
	ci.draw_rect(NOTICE, lit(PAPER, light))
	for i in 4:
		ci.draw_line(NOTICE.position + Vector2(10, 14 + i * 12), NOTICE.position + Vector2(NOTICE.size.x - 10 - (i % 2) * 20, 14 + i * 12),
			lit(Color(0.3, 0.28, 0.25), light), 2.0)
	# Ground.
	var wet := float(look[&"wet"])
	var cobble := lit(COBBLE.darkened(0.28 * wet), light)
	ci.draw_rect(Rect2(0, GROUND, SIZE.x, SIZE.y - GROUND), cobble)
	for row in 6:
		var y := GROUND + 14.0 + row * row * 6.0 + row * 10.0
		ci.draw_line(Vector2(0, y), Vector2(SIZE.x, y), cobble.darkened(0.18), 1.5)
	if wet > 0.05:
		# Reflections: the door and sky smeared down into the wet ground. Static: state, not motion.
		ci.draw_rect(Rect2(DOOR.position.x + 10, GROUND + 4, DOOR.size.x - 20, 90), Color(lit(DOOR_WOOD, light), 0.35 * wet))
		ci.draw_rect(Rect2(0, GROUND, SIZE.x, 16), Color(sky[1], 0.22 * wet))


## The tree, the one moving painted element: its crown leans with the wind.
static func draw_tree(ci: CanvasItem, pal: Dictionary, look: Dictionary, time: float, scale_amt: float) -> void:
	var light := surface_light(pal, look)
	var wind := float(look[&"wind"]) * scale_amt
	var sway := sin(time * 1.1) * 7.0 * wind + sin(time * 2.7 + 1.0) * 2.0 * wind + 10.0 * wind
	var top := TREE + Vector2(sway * 0.4, -330)
	ci.draw_line(TREE, top + Vector2(0, 90), lit(BARK, light), 16.0)
	var leaf := lit(LEAF.darkened(0.15 * float(look[&"wet"])), light)
	var crown := [Vector2(0, 0), Vector2(-70, 40), Vector2(70, 40), Vector2(-40, 90), Vector2(45, 95), Vector2(0, 60)]
	for i in crown.size():
		var c: Vector2 = crown[i]
		var r := 70.0 - (i % 3) * 8.0
		var lag := sway * (0.6 + 0.12 * i)
		ci.draw_circle(top + c + Vector2(lag, 0), r, leaf if i % 2 == 0 else leaf.darkened(0.1))


## Drifting clouds across the sky band. Returns how many were drawn.
static func draw_clouds(ci: CanvasItem, pal: Dictionary, look: Dictionary, time: float, scale_amt: float) -> int:
	var cover := float(look[&"cloud"]) * scale_amt
	if cover < 0.15:
		return 0
	var col: Color = pal[&"cloud"]
	col = col.lerp(pal[&"cloud_sky"], clampf(cover - 0.4, 0.0, 1.0))
	col.a = 0.35 + 0.4 * cover
	var n := int(round(3 + cover * 5))
	for i in n:
		var speed := 6.0 + 22.0 * float(look[&"wind"])
		var x := fposmod(i * 197.0 + time * speed * (0.7 + 0.1 * i), SIZE.x + 400.0) - 200.0
		var y := 70.0 + float((i * 53) % 230)
		var w := 90.0 + float((i * 37) % 60)
		for j in 4:
			ci.draw_circle(Vector2(x + (j - 1.5) * w * 0.55, y + (j % 2) * 12.0), w * (0.42 + 0.08 * (j % 2)), col)
	return n


## Low mist in bands across the wall. Capped so painted surfaces stay legible.
static func draw_mist(ci: CanvasItem, pal: Dictionary, look: Dictionary, time: float, scale_amt: float) -> int:
	var amount := float(look[&"mist"]) * scale_amt
	if amount < 0.02:
		return 0
	var tone: Color = (pal[&"cloud_sky"] as Color).lightened(0.35)
	var bands := 3
	for i in bands:
		var y := 300.0 + i * 110.0 + sin(time * 0.15 + i) * 6.0
		var h := 160.0
		var a := minf(0.42, amount * (0.5 - 0.1 * i))
		var drift := sin(time * 0.05 + i * 2.0) * 40.0
		var r := Rect2(-60 + drift, y, SIZE.x + 120, h)
		vgradient(ci, Rect2(r.position, Vector2(r.size.x, h * 0.5)), Color(tone, 0.0), Color(tone, a))
		vgradient(ci, Rect2(r.position + Vector2(0, h * 0.5), Vector2(r.size.x, h * 0.5)), Color(tone, a), Color(tone, 0.0))
	return bands


## Rain falling across the courtyard: a far thin field and a near longer one.
static func draw_rain(ci: CanvasItem, far_field: RainField, near_field: RainField, rect: Rect2, pal: Dictionary,
		look: Dictionary, time: float, scale_amt: float, reduced: bool) -> int:
	var amount := float(look[&"rain"]) * scale_amt
	if amount <= 0.0:
		return 0
	var wind := float(look[&"wind"])
	var col: Color = pal[&"rain"]
	var n := 0
	if reduced:
		# A still pattern: the rain is shown, it does not move.
		var segs := near_field.segments(rect, amount * 0.45, 0.0, wind, 26.0)
		if segs.size() >= 2:
			ci.draw_multiline(segs, Color(col, 0.28), 1.2)
		return segs.size() / 2
	var far := far_field.segments(rect, amount, time * 0.8, wind, 16.0)
	if far.size() >= 2:
		ci.draw_multiline(far, Color(col, 0.2), 1.0)
	var near := near_field.segments(rect, amount * 0.6, time, wind, 40.0)
	if near.size() >= 2:
		ci.draw_multiline(near, Color(col, 0.34), 1.6)
	n = (far.size() + near.size()) / 2
	return n


## Rings where drops land in puddles: restrained, only with full motion.
static func draw_ripples(ci: CanvasItem, pal: Dictionary, look: Dictionary, time: float) -> int:
	var amount := float(look[&"rain"])
	if amount <= 0.05:
		return 0
	var n := int(round(4 + 10 * amount))
	var col: Color = pal[&"rain"]
	for i in n:
		var cycle := fposmod(time * 0.9 + i * 0.37, 1.0)
		var c := Vector2(fposmod(i * 211.0, SIZE.x), GROUND + 30.0 + float((i * 47) % 150))
		ci.draw_arc(c, 4.0 + cycle * 16.0, 0.0, TAU, 18, Color(col, 0.3 * (1.0 - cycle)), 1.0)
	return n
