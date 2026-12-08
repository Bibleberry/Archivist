class_name DrawerFront
extends Button
## One drawer front in the view of the desk from the player's side: a wooden panel with
## a keyhole and a brass pull, sized by its drawer's authored size. Pressing it (click,
## tap, or Enter/Space when focused) asks the office to open that drawer. It shows
## nothing of what the drawer holds, and nothing of whether it is locked until the
## player has tried it. Drawn, not an asset (provisional placeholder).

const WOOD := Color(0.42, 0.27, 0.15)
const GRAIN := Color(0.36, 0.22, 0.12)
const EDGE := Color(0.2, 0.12, 0.06)
const BRASS := Color(0.8, 0.64, 0.32)
const FOCUS := Color(1.0, 0.85, 0.35)

var drawer_id: StringName
## The authored relative size ("thin", "medium", "large"); presentation only.
var drawer_size := DeskData.SIZE_THIN
var label_text := ""
## Tried and found locked, this visit to the desk: drawn with the keyhole marked.
var tried_locked := false
var _shake := 0.0


func _ready() -> void:
	var plain := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, plain)
	focus_mode = Control.FOCUS_ALL
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func set_drawer(drawer: DeskData.Drawer) -> void:
	drawer_id = drawer.id
	drawer_size = drawer.size
	label_text = drawer.label
	name = "Drawer_%s" % drawer.id
	_update_name()


## The player tried it and it is locked: a short rattle, and the keyhole marked.
func show_locked() -> void:
	tried_locked = true
	_update_name()
	var tween := create_tween()
	tween.tween_method(_set_shake, 1.0, 0.0, 0.35)


func clear_tried() -> void:
	tried_locked = false
	_update_name()
	queue_redraw()


func _set_shake(amount: float) -> void:
	_shake = amount
	queue_redraw()


func _update_name() -> void:
	accessibility_name = "%s%s" % [label_text, " (locked)" if tried_locked else ""]


func _draw() -> void:
	var offset := Vector2(sin(_shake * 40.0) * 4.0 * _shake, 0)
	var rect := Rect2(offset, size)
	draw_rect(rect, WOOD)
	# A few grain lines and a bevel, so fronts of different sizes read as wood.
	var lines := maxi(2, int(size.y / 22.0))
	for i in lines:
		var y := rect.position.y + size.y * (i + 0.5) / lines
		draw_line(Vector2(rect.position.x + 8, y), Vector2(rect.end.x - 8, y + 2), GRAIN, 1.0)
	draw_rect(rect.grow(-5), EDGE, false, 2.0)
	draw_rect(rect, EDGE, false, 3.0)
	var centre := rect.get_center()
	# Brass pull, wider on bigger drawers.
	var half := clampf(size.x * 0.12, 18.0, 34.0)
	var pull_y := centre.y + minf(8.0, size.y * 0.12)
	draw_line(Vector2(centre.x - half, pull_y), Vector2(centre.x + half, pull_y), BRASS, 5.0)
	draw_circle(Vector2(centre.x - half, pull_y), 5.0, BRASS)
	draw_circle(Vector2(centre.x + half, pull_y), 5.0, BRASS)
	# Keyhole escutcheon above the pull.
	var key := Vector2(centre.x, pull_y - minf(18.0, size.y * 0.28))
	draw_circle(key, 6.5, BRASS.darkened(0.15))
	draw_circle(key + Vector2(0, -1), 2.2, EDGE)
	draw_line(key, key + Vector2(0, 4), EDGE, 2.0)
	if tried_locked:
		draw_arc(key, 9.5, 0, TAU, 20, Color(0.75, 0.18, 0.12), 2.0)
	if is_hovered() or has_focus(true) or button_pressed:
		draw_rect(rect.grow(-1.5), FOCUS, false, 3.0)
