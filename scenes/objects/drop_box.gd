class_name DropBox
extends Button
## The drop box by the office door (Build 014; a provisional placement, hung on the
## inside of the door beneath its letter slot): where the post is left when it arrives.
## Pressing it asks the office to open the drop box close-up. It shows that post is
## waiting and how many packages, never what they are or what is in them. It is a place
## of arrival, not a home: things are taken from it to their own homes or to the desk.

const WOOD := Color(0.42, 0.27, 0.15)
const BRASS := Color(0.85, 0.68, 0.3)
const PAPER := Color(0.96, 0.93, 0.85)
const PARCEL := Color(0.66, 0.5, 0.32)

var letter_count := 0
var parcel_count := 0
var _badge: Label


func _ready() -> void:
	custom_minimum_size = Vector2(96, 56)
	var plain := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(state, plain)
	_badge = NewTag.make()
	_badge.name = "PostBadge"
	_badge.text = "Post"
	add_child(_badge)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	set_waiting(0, 0)


## What is waiting in the box: letters and parcels not yet taken out.
func set_waiting(letters: int, parcels: int) -> void:
	letter_count = letters
	parcel_count = parcels
	var total := letters + parcels
	_badge.visible = total > 0
	var parts: PackedStringArray = []
	if letters > 0:
		parts.append("one letter" if letters == 1 else "%d letters" % letters)
	if parcels > 0:
		parts.append("one parcel" if parcels == 1 else "%d parcels" % parcels)
	accessibility_name = "Drop box by the door: %s. Press to look in it." % (
		"empty" if total == 0 else " and ".join(parts))
	tooltip_text = "Drop box: the post is left here"
	queue_redraw()


func badge_text() -> String:
	return _badge.text if _badge.visible else ""


func _draw() -> void:
	var w := size.x
	var h := size.y
	# A wire-fronted wooden box: what is in it shows above its front.
	var front := Rect2(w * 0.06, h * 0.42, w * 0.88, h * 0.54)
	for i in mini(parcel_count, 2):
		draw_rect(Rect2(w * (0.14 + 0.36 * i), h * 0.16, w * 0.32, h * 0.4), PARCEL)
		draw_line(Vector2(w * (0.3 + 0.36 * i), h * 0.16), Vector2(w * (0.3 + 0.36 * i), h * 0.56), Color(0.92, 0.88, 0.75), 2.0)
	for i in mini(letter_count, 3):
		draw_rect(Rect2(Vector2(w * 0.5 + 6.0 * i, h * 0.1 - 3.0 * i), Vector2(w * 0.34, h * 0.4)), PAPER)
		draw_rect(Rect2(Vector2(w * 0.5 + 6.0 * i, h * 0.1 - 3.0 * i), Vector2(w * 0.34, h * 0.4)), Color(0.55, 0.45, 0.32), false, 1.0)
	draw_rect(front, WOOD)
	draw_rect(Rect2(front.position, Vector2(front.size.x, 4)), WOOD.lightened(0.25))
	var plate := Rect2(w * 0.32, h * 0.58, w * 0.36, h * 0.24)
	draw_rect(plate, BRASS)
	draw_string(get_theme_default_font(), plate.position + Vector2(0, plate.size.y * 0.78), "POST",
		HORIZONTAL_ALIGNMENT_CENTER, plate.size.x, int(clampf(plate.size.y * 0.75, 10, 16)), Color(0.25, 0.15, 0.05))
	if is_hovered() or has_focus(true):
		draw_rect(Rect2(1, 1, w - 2, h - 2), Color(1.0, 0.85, 0.35), false, 3.0)
