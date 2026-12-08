class_name Bookcase
extends Button
## The bookcase standing against the left wall (Build 011; a provisional placement):
## shelves with the spines of the books kept there, too far away to read. Pressing it
## asks the office to open the shelf close-up, where the titles are. It shows only what
## it is given. Spines scale with the shelves, and the books are spread over all of
## them, so it reads as a bookcase at any size it is placed at.

const WOOD := Color(0.36, 0.23, 0.13)
const BACK := Color(0.2, 0.13, 0.07)
const SHELVES := 3

## Cloth colours of the books on the shelf, in shelf order.
var _spines: Array[Color] = []
var _has_new := false
var _caption: Label
var _new_tag: Label


func _ready() -> void:
	custom_minimum_size = Vector2(120, 140)
	var plain := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(state, plain)
	_caption = Label.new()
	_caption.text = "Bookshelf"
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override("font_size", 17)
	_caption.add_theme_color_override("font_color", Color(0.95, 0.86, 0.66))
	_caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_caption.offset_top = -26
	_caption.offset_bottom = -4
	add_child(_caption)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	_update_name()


## The cloth colour of each book on the shelf, and whether any of them is new.
func set_books(spines: Array[Color], has_new: bool) -> void:
	_spines = spines.duplicate()
	_has_new = has_new
	if _new_tag == null and has_new:
		_new_tag = NewTag.make()
		add_child(_new_tag)
	if _new_tag:
		_new_tag.visible = has_new
	_update_name()
	queue_redraw()


func book_count() -> int:
	return _spines.size()


func _update_name() -> void:
	var count := _spines.size()
	accessibility_name = "Bookshelf: %s. Press to look at the shelf." % (
		"empty" if count == 0 else ("one book" if count == 1 else "%d books" % count))
	if _has_new:
		accessibility_name += " Something new is on it."


func _draw() -> void:
	var w := size.x
	var h := size.y - 26.0
	var highlight := is_hovered() or has_focus(true)
	draw_rect(Rect2(0, 0, w, h), WOOD)
	draw_rect(Rect2(8, 8, w - 16, h - 16), BACK)
	var shelf_h := (h - 16.0) / SHELVES
	var spine_w := clampf(shelf_h * 0.16, 13.0, 30.0)
	var gap := maxf(3.0, spine_w * 0.18)
	var capacity := maxi(1, int((w - 24.0) / (spine_w + gap)))
	# Spread over the shelves (as many as fit on each), filling from the top.
	var per_shelf := mini(capacity, maxi(1, ceili(float(_spines.size()) / SHELVES)))
	for i in _spines.size():
		var shelf := i / per_shelf
		if shelf >= SHELVES:
			break
		var slot := i % per_shelf
		var top := 8.0 + shelf * shelf_h
		var tall := (shelf_h - 10.0) * (0.86 - 0.08 * float((i * 7) % 5) / 4.0)
		draw_rect(Rect2(12.0 + slot * (spine_w + gap), top + shelf_h - 4.0 - tall, spine_w, tall), _spines[i])
	for s in SHELVES:
		draw_rect(Rect2(4, 8.0 + (s + 1) * shelf_h - 4.0, w - 8, 6), WOOD.lightened(0.15))
	if highlight:
		draw_rect(Rect2(1, 1, w - 2, h - 2), Color(1.0, 0.85, 0.35), false, 3.0)
