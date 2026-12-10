class_name OfficeLight
extends Control
## The light of the room (Build 013): a placeholder treatment laid over the office's
## room layers (walls, desk, board) and beneath every reader, inspection, comparison,
## notebook and notice, which therefore keep their own colours and stay legible
## whatever the hour. Purely presentation: it takes no input (so no interaction
## geometry changes), decides nothing and is not saved; the office derives it from the
## session's phase every time it renders.
##
## Looks:
## - DAYLIGHT: no treatment.
## - LATE_AFTERNOON: daytime with nobody left to come; a faint warm cast, the only cue
##   that the evening could begin. It never begins on its own.
## - TWILIGHT: the short passage from day to night, shown only while the evening
##   begins (`play_twilight`). Presentation, not a timed phase: skipped at once with
##   reduced motion, and the session is already at night while it plays.
## - LAMPLIGHT: night. The room is darker and cooler at its edges, with a warm pool of
##   lamplight on the desk; the working board, under the lamp, is darkened least.
##
## The room is darkened by multiplying (a CanvasItemMaterial in MUL blend), then the
## lamp's pool is added on top.

const DAYLIGHT := &"daylight"
const LATE_AFTERNOON := &"late_afternoon"
const TWILIGHT := &"twilight"
const LAMPLIGHT := &"lamplight"

## Multiplied over the room for each look (white leaves it unchanged).
const SHADE := {
	DAYLIGHT: Color(1, 1, 1),
	LATE_AFTERNOON: Color(1.0, 0.95, 0.86),
	TWILIGHT: Color(0.72, 0.66, 0.78),
	LAMPLIGHT: Color(0.5, 0.48, 0.6),
}
## At the board the lamp is overhead: darkened only this much at night.
const BOARD_SHADE := Color(0.86, 0.8, 0.72)
## The warm pool of the desk lamp, added at night (alpha is its strength).
const LAMP_GLOW := Color(1.0, 0.78, 0.45, 0.22)
## How long the twilight passage lasts (presentation only).
const TWILIGHT_SECONDS := 2.4

## True disables animated transitions (`--reduced-motion`, or set by tests).
static var reduced_motion_default := false

var reduced_motion := reduced_motion_default
var look: StringName = DAYLIGHT
## The board faces the player: the lamp is overhead.
var at_board := false

var _shade: ColorRect
var _glow: Control
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade = ColorRect.new()
	_shade.name = "Shade"
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	var multiply := CanvasItemMaterial.new()
	multiply.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	_shade.material = multiply
	add_child(_shade)
	_glow = Control.new()
	_glow.name = "LampGlow"
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	_apply(look)


## Shows `new_look` at once (no animation): the office calls this on every render.
## A twilight passage under way is left to finish.
func show_look(new_look: StringName, board := false) -> void:
	at_board = board
	if is_passing():
		look = new_look
		return
	look = new_look
	_apply(look)


## The evening begins: passes from the current light through twilight to lamplight.
## With reduced motion it is lamplight at once.
func play_twilight() -> void:
	look = LAMPLIGHT
	if _tween:
		_tween.kill()
	if reduced_motion or not is_inside_tree():
		_apply(LAMPLIGHT)
		return
	_tween = create_tween()
	_tween.tween_property(_shade, "color", SHADE[TWILIGHT], TWILIGHT_SECONDS * 0.5)
	_tween.tween_property(_shade, "color", _shade_for(LAMPLIGHT), TWILIGHT_SECONDS * 0.5)
	_tween.parallel().tween_property(_glow, "modulate:a", 1.0, TWILIGHT_SECONDS * 0.5)


## Whether the twilight passage is still playing.
func is_passing() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()


## Ends any passage at once, at its destination.
func finish() -> void:
	if _tween:
		_tween.kill()
		_tween = null
	_apply(look)


## The colour currently multiplied over the room (for tests).
func shade_color() -> Color:
	return _shade.color if _shade else Color.WHITE


func is_lamp_lit() -> bool:
	return _glow != null and _glow.modulate.a > 0.0


func _shade_for(target: StringName) -> Color:
	if target == LAMPLIGHT and at_board:
		return BOARD_SHADE
	return SHADE.get(target, Color.WHITE)


func _apply(target: StringName) -> void:
	if _shade == null:
		return
	_shade.color = _shade_for(target)
	_shade.visible = target != DAYLIGHT
	_glow.modulate.a = 1.0 if target == LAMPLIGHT else 0.0
	_glow.queue_redraw()


func _draw_glow() -> void:
	# A soft pool centred low on the screen, where the desk and its lamp are: drawn as
	# concentric ellipses fading outwards (placeholder for painted light).
	var centre := Vector2(size.x * 0.5, size.y * (0.62 if not at_board else 0.5))
	var radius := Vector2(size.x * 0.55, size.y * 0.5)
	var rings := 10
	for i in rings:
		var f := 1.0 - float(i) / rings
		var colour := LAMP_GLOW
		colour.a = LAMP_GLOW.a / rings
		var points := PackedVector2Array()
		for step in 32:
			var angle := TAU * step / 32.0
			points.append(centre + Vector2(cos(angle) * radius.x * f, sin(angle) * radius.y * f))
		_glow.draw_colored_polygon(points, colour)
