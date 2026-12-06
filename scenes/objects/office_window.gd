class_name OfficeWindow
extends Control
## The office window: placeholder sky behind a frame and mullions. Purely
## environmental; it takes no input. During a visitor's arrival a profile passes
## behind the glass (`set_passer_progress`): the arriving person's own profile, drawn
## from their appearance (`set_passer`), or a generic hatted figure for someone with
## no authored appearance. The window does not decide who arrives or when; it only
## draws what it is told. It is an anticipation cue, never a puzzle: nothing depends
## on recognizing who passes.

const SKY := Color(0.62, 0.72, 0.78)
const SKY_LOW := Color(0.78, 0.82, 0.8)
const FRAME := Color(0.32, 0.2, 0.11)
const PASSER := Color(0.16, 0.15, 0.17, 0.85)

## 0..1 across the window while someone passes, or < 0 when nobody does.
var passer_progress := -1.0
## Who is passing (null: the generic figure).
var passer: CharacterData.Appearance


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func set_passer_progress(progress: float) -> void:
	if is_equal_approx(progress, passer_progress):
		return
	passer_progress = progress
	queue_redraw()


## Whose profile passes next: an authored appearance, or null for the generic figure.
func set_passer(look: CharacterData.Appearance) -> void:
	if look == passer:
		return
	passer = look
	queue_redraw()


## Whether the passing profile is a particular person's rather than the generic one.
func is_passer_individual() -> bool:
	return passer != null and passer.authored


func is_passer_visible() -> bool:
	return passer_progress >= 0.0


func _draw() -> void:
	var w := size.x
	var h := size.y
	var glass := Rect2(8, 8, w - 16, h - 22)
	draw_rect(glass, SKY)
	draw_rect(Rect2(glass.position.x, glass.position.y + glass.size.y * 0.62, glass.size.x, glass.size.y * 0.38), SKY_LOW)
	if passer_progress >= 0.0:
		_draw_passer(glass)
	# Frame, mullion and transom drawn over the glass.
	draw_rect(Rect2(0, 0, w, h), FRAME, false, 8.0)
	draw_rect(Rect2(w * 0.5 - 3, 0, 6, h - 14), FRAME)
	draw_rect(Rect2(0, h * 0.42 - 3, w, 6), FRAME)
	# Sill.
	draw_rect(Rect2(-4, h - 14, w + 8, 14), Color(0.42, 0.28, 0.16))


## A head-and-shoulders profile walking from left to right below the transom.
func _draw_passer(glass: Rect2) -> void:
	var scale := glass.size.y / 120.0
	var x := lerpf(glass.position.x - 40.0 * scale, glass.end.x + 40.0 * scale, passer_progress)
	var base := glass.end.y
	var head := Vector2(x, base - 70.0 * scale)
	if is_passer_individual():
		FigurePainter.draw_profile(self, head, 12.0 * scale, passer, base + 2.0)
		return
	# Hat brim and crown, head, shoulders.
	draw_rect(Rect2(head.x - 17 * scale, head.y - 16 * scale, 34 * scale, 5 * scale), PASSER)
	draw_rect(Rect2(head.x - 10 * scale, head.y - 30 * scale, 20 * scale, 15 * scale), PASSER)
	draw_circle(head, 12.0 * scale, PASSER)
	draw_colored_polygon(PackedVector2Array([
		Vector2(head.x - 30 * scale, base), Vector2(head.x - 20 * scale, head.y + 18 * scale),
		Vector2(head.x + 20 * scale, head.y + 18 * scale), Vector2(head.x + 30 * scale, base),
	]), PASSER)
