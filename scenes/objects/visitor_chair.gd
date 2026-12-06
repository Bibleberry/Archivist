class_name VisitorChair
extends Control
## The low-backed visitor's chair across the desk, standing in front of the window.
## Environmental: it takes no input and nothing in the rules reads where it is. It is
## empty until a visitor is invited in; the seated figure (`seated()`) is its child,
## so the person stays anchored to the chair however the room is laid out.

const WOOD := Color(0.36, 0.22, 0.12)
const WOOD_LIGHT := Color(0.46, 0.3, 0.17)
const UPHOLSTERY := Color(0.43, 0.2, 0.17)

var _figure: SeatedFigure


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_figure = SeatedFigure.new()
	_figure.name = "SeatedFigure"
	add_child(_figure)
	_figure.clear()


func seated() -> SeatedFigure:
	return _figure


func is_empty() -> bool:
	return _figure.character_id() == &""


func _draw() -> void:
	# A low back: two posts and a padded top rail, behind where a visitor sits. The
	# seat itself is hidden by the desk.
	var w := size.x
	var h := size.y
	var left := w * 0.2
	var right := w * 0.8
	var top := h * 0.64
	draw_rect(Rect2(left, top, w * 0.07, h - top), WOOD)
	draw_rect(Rect2(right - w * 0.07, top, w * 0.07, h - top), WOOD)
	draw_rect(Rect2(left + w * 0.04, top + h * 0.06, right - left - w * 0.08, h * 0.17), UPHOLSTERY)
	draw_rect(Rect2(left - w * 0.02, top - h * 0.02, right - left + w * 0.04, h * 0.06), WOOD_LIGHT)
	draw_rect(Rect2(left, h * 0.9, right - left, h * 0.1), WOOD)
