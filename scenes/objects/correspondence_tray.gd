class_name CorrespondenceTray
extends Button
## The correspondence tray on the sideboard against the rear wall (Build 011; a
## provisional placement): where letters arrive and
## are kept when they are not on the desk. Pressing it asks the office to open the
## correspondence close-up. It shows how many letters lie in it and how many letters
## (wherever they are) have not been opened yet; it never says what is in them.

const WOOD := Color(0.36, 0.23, 0.13)
const PAPER := Color(0.96, 0.93, 0.85)

var letter_count := 0
var unread_count := 0
var _caption: Label
var _badge: Label


func _ready() -> void:
	custom_minimum_size = Vector2(110, 120)
	var plain := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(state, plain)
	_caption = Label.new()
	_caption.text = "Correspondence"
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_caption.add_theme_font_size_override("font_size", 16)
	_caption.add_theme_color_override("font_color", Color(0.95, 0.86, 0.66))
	_caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_caption.offset_top = -24
	_caption.offset_bottom = -2
	add_child(_caption)
	_badge = NewTag.make()
	_badge.name = "UnreadBadge"
	add_child(_badge)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	set_counts(0, 0)


## `letters`: lying in the tray; `unread`: never opened, wherever they lie.
func set_counts(letters: int, unread: int) -> void:
	letter_count = letters
	unread_count = unread
	_badge.text = "%d unread" % unread
	_badge.visible = unread > 0
	accessibility_name = "Correspondence tray: %s%s. Press to look through it." % [
		"empty" if letters == 0 else ("one letter" if letters == 1 else "%d letters" % letters),
		"; %d unread" % unread if unread > 0 else ""]
	queue_redraw()


func badge_text() -> String:
	return _badge.text if _badge.visible else ""


func _draw() -> void:
	var w := size.x
	var tray_top := size.y * 0.45
	var tray_h := size.y - 26.0 - tray_top
	# Letters stacked in the tray, slightly fanned.
	for i in mini(letter_count, 5):
		var offset := Vector2(6.0 * i - 10.0, -6.0 * i)
		draw_rect(Rect2(Vector2(w * 0.2, tray_top - 10.0) + offset, Vector2(w * 0.6, tray_h * 0.7)), PAPER)
		draw_rect(Rect2(Vector2(w * 0.2, tray_top - 10.0) + offset, Vector2(w * 0.6, tray_h * 0.7)), Color(0.55, 0.45, 0.32), false, 1.5)
	# The wooden tray in front.
	draw_rect(Rect2(w * 0.08, tray_top + tray_h * 0.35, w * 0.84, tray_h * 0.65), WOOD)
	draw_rect(Rect2(w * 0.08, tray_top + tray_h * 0.35, w * 0.84, 5), WOOD.lightened(0.2))
	if is_hovered() or has_focus(true):
		draw_rect(Rect2(1, 1, w - 2, size.y - 2), Color(1.0, 0.85, 0.35), false, 3.0)
