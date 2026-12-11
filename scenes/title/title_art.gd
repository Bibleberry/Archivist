class_name TitleArt
extends Control
## The title screen's scene art (Build 017), kept apart from the menu chrome.
##
## Visual contract (replaceable): if an image exists at ART_PATH it is shown instead,
## scaled to cover the whole screen and anchored at ART_FOCUS (the part of the picture
## kept in view on narrow or tall screens). The menu sits over the left part of the
## screen, so the picture's subject belongs right of centre. Any aspect ratio works;
## 16:9 at 1920×1080 or larger is ideal. Without an image, a painted placeholder is
## drawn: an original, synthetic study of a dim archive room with light falling
## through an open door across the threshold. It is a placeholder, not final art.
##
## Motion: dust drifts slowly in the light. With reduced motion it is still.

const ART_PATH := "res://assets/title/title_art.png"
## Which point of a replacement image stays in view when it is cropped (0..1).
const ART_FOCUS := Vector2(0.65, 0.5)

const WALL := Color("23302a")
const WALL_DARK := Color("161e1a")
const FLOOR := Color("2e241c")
const WOOD := Color("4a3424")
const WOOD_DARK := Color("33241a")
const LIGHT := Color("f3d9a0")
const SPINES: Array[Color] = [Color("6e2b25"), Color("3d5a45"), Color("7a5a2e"), Color("4b4a6b"), Color("5b3a2a"), Color("8a7a55")]

var reduced_motion := false
var texture: Texture2D
var _time := 0.0
var _motes: Array[Vector3] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(ART_PATH):
		texture = load(ART_PATH)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1701
	for i in 26:
		_motes.append(Vector3(rng.randf(), rng.randf(), rng.randf_range(0.6, 1.6)))
	resized.connect(queue_redraw)
	set_process(not reduced_motion and texture == null)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	if texture:
		_draw_cover(texture)
		return
	var w := size.x
	var h := size.y
	# Wall and floor.
	draw_rect(Rect2(0, 0, w, h * 0.74), WALL)
	draw_rect(Rect2(0, h * 0.74, w, h * 0.26), FLOOR)
	draw_rect(Rect2(0, h * 0.735, w, h * 0.012), WOOD_DARK)
	# The open door, right of centre: a lit opening with the door leaf swung inward.
	var door := Rect2(w * 0.62, h * 0.2, w * 0.14, h * 0.54)
	draw_rect(door.grow(h * 0.016), WOOD_DARK)
	draw_rect(door, LIGHT)
	draw_rect(Rect2(door.position + Vector2(0, door.size.y * 0.62), Vector2(door.size.x, door.size.y * 0.38)), LIGHT.darkened(0.12))
	var leaf := PackedVector2Array([
		door.position, door.position + Vector2(-door.size.x * 0.42, -h * 0.03),
		door.position + Vector2(-door.size.x * 0.42, door.size.y + h * 0.05), door.position + Vector2(0, door.size.y)])
	draw_colored_polygon(leaf, WOOD)
	# Light across the threshold and the floor.
	var spill := PackedVector2Array([
		door.position + Vector2(0, door.size.y), door.end,
		Vector2(door.end.x + w * 0.12, h), Vector2(door.position.x - w * 0.16, h)])
	draw_colored_polygon(spill, Color(LIGHT, 0.22))
	var beam := PackedVector2Array([door.position, Vector2(door.end.x, door.position.y),
		Vector2(door.end.x + w * 0.12, h), Vector2(door.position.x - w * 0.16, h)])
	draw_colored_polygon(beam, Color(LIGHT, 0.05))
	# Shelves on either side of the room.
	_draw_shelf(Rect2(w * 0.34, h * 0.12, w * 0.22, h * 0.62), 11)
	_draw_shelf(Rect2(w * 0.82, h * 0.12, w * 0.2, h * 0.62), 23)
	# A reading lamp's glow on a desk edge in the near right corner.
	var lamp := Vector2(w * 0.9, h * 0.8)
	for i in 6:
		draw_circle(lamp, h * (0.2 - i * 0.03), Color(LIGHT, 0.03 + i * 0.012))
	draw_rect(Rect2(w * 0.78, h * 0.86, w * 0.24, h * 0.14), WOOD)
	draw_rect(Rect2(w * 0.78, h * 0.86, w * 0.24, h * 0.012), WOOD.lightened(0.15))
	# Dust in the light.
	for mote in _motes:
		var drift := Vector2(sin(_time * 0.21 * mote.z + mote.x * 6.0), -_time * 0.012 * mote.z)
		var y := fposmod(mote.y + drift.y, 1.0)
		var x := door.position.x - w * 0.08 + mote.x * (door.size.x + w * 0.14) + drift.x * w * 0.01
		draw_circle(Vector2(x, door.position.y + y * (h - door.position.y)), maxf(1.0, h * 0.0022 * mote.z), Color(LIGHT, 0.35))
	# Vignette.
	for i in 8:
		var inset := i * minf(w, h) * 0.02
		draw_rect(Rect2(Vector2.ONE * inset, size - Vector2.ONE * inset * 2), Color(WALL_DARK, 0.06), false, minf(w, h) * 0.02)


func _draw_shelf(rect: Rect2, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	draw_rect(rect, WOOD_DARK)
	var rows := 5
	var row_h := rect.size.y / rows
	for r in rows:
		var top := rect.position.y + r * row_h
		var x := rect.position.x + rect.size.x * 0.05
		while x < rect.end.x - rect.size.x * 0.08:
			var bw := rect.size.x * rng.randf_range(0.03, 0.06)
			var bh := row_h * rng.randf_range(0.6, 0.85)
			draw_rect(Rect2(x, top + row_h - bh - row_h * 0.08, bw, bh), SPINES[rng.randi() % SPINES.size()].darkened(0.35))
			x += bw + rect.size.x * 0.006
		draw_rect(Rect2(rect.position.x, top + row_h - row_h * 0.08, rect.size.x, row_h * 0.08), WOOD)


func _draw_cover(art: Texture2D) -> void:
	var art_size := art.get_size()
	var scale_factor := maxf(size.x / art_size.x, size.y / art_size.y)
	var drawn := art_size * scale_factor
	var offset := (size - drawn) * ART_FOCUS
	draw_texture_rect(art, Rect2(offset, drawn), false)
