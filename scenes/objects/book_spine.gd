class_name BookSpine
extends Button
## A book's spine in the bookshelf close-up (ShelfView).
##
## While the book is on the shelf the spine is solid; pressing it reads the book.
## Once the book is on the desk the spine is drawn as an empty outline (the book has
## been taken out) and cannot be pressed: the book is not here to read or take, and
## its place on the shelf stays empty until it is put back (Build 012: nothing here
## leads anywhere). The office decides what a press does; the spine only presents
## the state.

var book_id: StringName
var _title := ""
var _style: Dictionary
var _on_desk := false
var _new := false
var _new_tag: Label


func set_book(book: BookData, style_index := 0) -> void:
	book_id = book.id
	_title = book.title
	_style = BookObject.cover_style(style_index)
	text = book.title
	_apply_state()


func set_on_desk(on_desk: bool) -> void:
	_on_desk = on_desk
	disabled = on_desk
	focus_mode = Control.FOCUS_NONE if on_desk else Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_ARROW if on_desk else Control.CURSOR_POINTING_HAND
	_apply_state()


func is_on_desk() -> bool:
	return _on_desk


## Marks a book that arrived later and has not been opened yet.
func set_new(new: bool) -> void:
	if _new == new and (_new_tag != null or not new):
		return
	_new = new
	if _new_tag == null and new:
		_new_tag = NewTag.make()
		add_child(_new_tag)
	if _new_tag:
		_new_tag.visible = new
	_apply_state()


func is_new() -> bool:
	return _new


func _apply_state() -> void:
	if _style.is_empty():
		return
	var box := StyleBoxFlat.new()
	box.content_margin_left = 14
	box.content_margin_right = 8
	box.set_border_width_all(3)
	box.border_width_left = 10
	box.set_corner_radius_all(3)
	var ink: Color = _style.ink
	if _on_desk:
		box.draw_center = false
		box.border_color = _style.cloth.lightened(0.25)
		# Muted, but legible on the close-up's paper: the book is listed, just not here.
		ink = Color(0.36, 0.28, 0.2)
	else:
		box.bg_color = _style.cloth
		box.border_color = _style.edge
	var hover := box.duplicate() as StyleBoxFlat
	hover.border_color = Color(1.0, 0.85, 0.35)
	for state: String in ["normal", "disabled"]:
		add_theme_stylebox_override(state, box)
	for state: String in ["hover", "pressed", "hover_pressed"]:
		add_theme_stylebox_override(state, hover)
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color",
			"font_disabled_color"]:
		add_theme_color_override(colour, ink)
	accessibility_name = ("%s (on the desk)" if _on_desk else "Read %s") % _title
	if _new:
		accessibility_name += " (new, not opened yet)"
