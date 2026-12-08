class_name DeskFront
extends Button
## The near edge of the professor's desk, below the working surface, with the centre
## drawer's pull: the way from the seated view to the desk seen from the player's side
## (the drawers). It lies outside the desktop, so it never covers or intercepts the
## player's research. Pressing it asks the office to show the drawers; it never says
## what any drawer holds or whether one is locked. Like the specimen cabinet it shows
## "New" while something found in a drawer lies there unlooked-at. Drawn, not an asset
## (provisional).

const WOOD := Color(0.3, 0.19, 0.11)
const EDGE := Color(0.22, 0.13, 0.07)
const BRASS := Color(0.78, 0.62, 0.3)

var _badge: Label
var _caption: Label


func _ready() -> void:
	custom_minimum_size = Vector2(260, 60)
	var plain := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(state, plain)
	_caption = Label.new()
	_caption.name = "Caption"
	_caption.text = "Desk drawers"
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override("font_size", 18)
	_caption.add_theme_color_override("font_color", Color(0.97, 0.89, 0.7))
	_caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_caption.offset_left = 70
	add_child(_caption)
	_badge = NewTag.make()
	_badge.name = "NewBadge"
	add_child(_badge)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	set_new(false)


## `new`: something found in a drawer lies there and has not been looked at yet.
func set_new(new: bool) -> void:
	_badge.visible = new
	accessibility_name = "Look at the desk drawers%s" % ("; something new in a drawer" if new else "")


func badge_text() -> String:
	return _badge.text if _badge.visible else ""


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, WOOD)
	draw_rect(Rect2(0, 0, size.x, 5), EDGE)
	# The centre drawer's front and its pull, at the left of the caption.
	var drawer := Rect2(10, 12, 50, size.y - 22)
	draw_rect(drawer, WOOD.lightened(0.08))
	draw_rect(drawer, EDGE, false, 2.0)
	var pull := drawer.get_center()
	draw_line(pull + Vector2(-14, 0), pull + Vector2(14, 0), BRASS, 5.0)
	draw_circle(pull + Vector2(-14, 0), 4.0, BRASS)
	draw_circle(pull + Vector2(14, 0), 4.0, BRASS)
	if is_hovered() or has_focus(true):
		draw_rect(Rect2(1, 1, size.x - 2, size.y - 2), Color(1.0, 0.85, 0.35), false, 3.0)
