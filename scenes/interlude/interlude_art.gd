class_name InterludeArt
extends Control
## Draws one interlude picture inside its rect. `contain` shows the whole composition
## (letterboxed in the mat colour); `cover` fills the rect and crops around `focus`,
## so the subject stays in view at any aspect. A missing texture draws a plain
## placeholder card instead of failing: validation should prevent it, but a host
## never crashes mid-sequence for want of a picture.

const MAT := Color(0.06, 0.055, 0.06)
const PLACEHOLDER := Color(0.22, 0.2, 0.19)
const PLACEHOLDER_INK := Color(0.82, 0.76, 0.66)

var texture: Texture2D:
	set(value):
		texture = value
		queue_redraw()
var fit: StringName = InterludeData.FIT_CONTAIN:
	set(value):
		fit = value
		queue_redraw()
var focus := Vector2(0.5, 0.5):
	set(value):
		focus = value
		queue_redraw()


func _init() -> void:
	clip_contents = true
	resized.connect(queue_redraw)


## The rect the picture occupies (local coordinates); may extend past the control
## when covering.
func image_rect() -> Rect2:
	if texture == null or size.x <= 0.0 or size.y <= 0.0:
		return Rect2(Vector2.ZERO, size)
	var source := texture.get_size()
	var scale_x := size.x / source.x
	var scale_y := size.y / source.y
	var image_scale := maxf(scale_x, scale_y) if fit == InterludeData.FIT_COVER else minf(scale_x, scale_y)
	var drawn := source * image_scale
	var origin := (size - drawn) / 2.0
	if fit == InterludeData.FIT_COVER:
		origin = size / 2.0 - focus * drawn
		origin.x = clampf(origin.x, size.x - drawn.x, 0.0)
		origin.y = clampf(origin.y, size.y - drawn.y, 0.0)
	return Rect2(origin, drawn)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), MAT)
	if texture != null:
		draw_texture_rect(texture, image_rect(), false)
		return
	var card := Rect2(Vector2.ZERO, size).grow(-maxf(8.0, minf(size.x, size.y) * 0.06))
	draw_rect(card, PLACEHOLDER)
	draw_rect(card, PLACEHOLDER_INK, false, 2.0)
	var font := get_theme_default_font()
	var font_size := 20
	var line := "Illustration unavailable"
	var width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, card.get_center() + Vector2(-width / 2.0, font_size / 3.0), line,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, PLACEHOLDER_INK)
