class_name BookObject
extends DeskObject
## A closed book resting on the desk. Tap/click opens it (via `activated`); drag it to
## move it, or press its Move control and then tap a spot on the desk.

## Placeholder cloth colours, so books without cover artwork are told apart at a
## glance (their titles are also always printed). Chosen to differ in lightness as
## well as hue. Shared with BookSpine so a book and its shelf spine match.
const COVER_STYLES: Array[Dictionary] = [
	{"cloth": Color(0.47, 0.13, 0.11), "edge": Color(0.3, 0.07, 0.06), "ink": Color(0.93, 0.8, 0.5)},
	{"cloth": Color(0.15, 0.22, 0.4), "edge": Color(0.07, 0.11, 0.22), "ink": Color(0.93, 0.84, 0.6)},
	{"cloth": Color(0.78, 0.69, 0.5), "edge": Color(0.5, 0.4, 0.24), "ink": Color(0.2, 0.12, 0.06)},
	{"cloth": Color(0.16, 0.33, 0.2), "edge": Color(0.08, 0.18, 0.1), "ink": Color(0.92, 0.86, 0.62)},
	{"cloth": Color(0.9, 0.88, 0.82), "edge": Color(0.55, 0.52, 0.45), "ink": Color(0.22, 0.16, 0.12)},
]

var _new_tag: Label

@onready var _cover: Panel = %Cover
@onready var _title_label: Label = %TitleLabel
@onready var _move_button: Button = %MoveButton


static func cover_style(index: int) -> Dictionary:
	return COVER_STYLES[posmod(index, COVER_STYLES.size())]


func _ready() -> void:
	super()
	_move_button.pressed.connect(move_requested.emit)


## Marks a book that arrived later and has not been opened yet.
func set_new(new: bool) -> void:
	if _new_tag == null:
		if not new:
			return
		_new_tag = NewTag.make()
		_cover.add_child(_new_tag)
	_new_tag.visible = new
	accessibility_name = ("Open %s (new, not opened yet)" if new else "Open %s") % _title_label.text


func is_new() -> bool:
	return _new_tag != null and _new_tag.visible


func set_book(book: BookData, style_index := 0) -> void:
	content_id = book.id
	_title_label.text = book.title
	accessibility_name = "Open %s" % book.title
	_move_button.accessibility_name = "Move %s" % book.title
	var style := cover_style(style_index)
	# The stylebox comes from the scene and is shared by every instance; copy it first.
	var panel := (_cover.get_theme_stylebox("panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	panel.bg_color = style.cloth
	panel.border_color = style.edge
	_cover.add_theme_stylebox_override("panel", panel)
	_title_label.add_theme_color_override("font_color", style.ink)
