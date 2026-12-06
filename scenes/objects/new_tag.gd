class_name NewTag
extends RefCounted
## The small "New" label pinned to the top-right corner of a book or spine that
## arrived after the start and has not been opened yet. It says that something is
## new, never what it is for.


static func make() -> Label:
	var tag := Label.new()
	tag.name = "NewTag"
	tag.text = "New"
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_font_size_override("font_size", 15)
	tag.add_theme_color_override("font_color", Color(0.2, 0.1, 0.02))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 0.86, 0.4)
	box.border_color = Color(0.35, 0.2, 0.05)
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left = 6
	box.content_margin_right = 6
	tag.add_theme_stylebox_override("normal", box)
	tag.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 2)
	tag.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	return tag
