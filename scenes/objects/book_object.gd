class_name BookObject
extends DeskObject
## A closed book, or a folded letter, lying on the desk. Tap/click opens it (via
## `activated`); drag it to move it, or press its Move control and then tap a spot on
## the desk. "Put away" returns it to its home storage (the bookshelf, the
## correspondence tray for a letter, or the desk drawer it was found in), the
## accessible alternative to any gesture.
##
## Books are drawn as cloth covers; correspondence as a sheet of paper, never as a
## book. The object presents only what it is given; the office applies requests.

signal put_away_requested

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
const LETTER_STYLE := {"cloth": Color(0.97, 0.94, 0.86), "edge": Color(0.6, 0.5, 0.36), "ink": Color(0.2, 0.14, 0.08)}
## The office Bible's black leather and gilt lettering, whatever its place in the
## library; its style index is SCRIPTURE_STYLE_INDEX.
const SCRIPTURE_STYLE := {"cloth": Color(0.09, 0.08, 0.08), "edge": Color(0.55, 0.42, 0.16), "ink": Color(0.9, 0.74, 0.36)}
const SCRIPTURE_STYLE_INDEX := -1

var is_letter := false
var _title := ""
## Where "Put away" returns it, for its accessible name.
var _home := "on the bookshelf"
var _new_tag: Label

@onready var _cover: Panel = %Cover
@onready var _title_label: Label = %TitleLabel
@onready var _move_button: Button = %MoveButton
@onready var _put_away_button: Button = %PutAwayButton


static func cover_style(index: int) -> Dictionary:
	if index == SCRIPTURE_STYLE_INDEX:
		return SCRIPTURE_STYLE
	return COVER_STYLES[posmod(index, COVER_STYLES.size())]


func _ready() -> void:
	super()
	_move_button.pressed.connect(move_requested.emit)
	_put_away_button.pressed.connect(put_away_requested.emit)


## Marks a resource that arrived later and has not been opened yet: "New" on a book,
## "Unread" on a letter.
func set_new(new: bool) -> void:
	if _new_tag == null:
		if not new:
			return
		_new_tag = NewTag.make()
		_new_tag.text = "Unread" if is_letter else "New"
		_cover.add_child(_new_tag)
	_new_tag.visible = new
	_update_names()


func is_new() -> bool:
	return _new_tag != null and _new_tag.visible


func put_away_button() -> Button:
	return _put_away_button


func move_button() -> Button:
	return _move_button


## The cover (or sheet), without the Move and Put away buttons beneath it.
func footprint() -> Rect2:
	# The cover spans the top of the object (anchored top-wide), above the buttons.
	return Rect2(0, 0, size.x, _cover.offset_bottom)


## The title as printed on the cover ("HOLY BIBLE" for the Bible).
func cover_title() -> String:
	return _title_label.text.replace("\n", " ")


## The cover's (or sheet's) cloth, edge and ink colours.
func cover_colours() -> Dictionary:
	var panel := _cover.get_theme_stylebox("panel") as StyleBoxFlat
	return {"cloth": panel.bg_color, "edge": panel.border_color, "ink": _title_label.get_theme_color("font_color")}


func set_book(book: BookData, style_index := 0) -> void:
	content_id = book.id
	_title = book.title
	# A letter kept in a desk drawer is still a sheet of paper, not a book.
	is_letter = book.is_correspondence() or book.type == "letter"
	_home = "in the correspondence tray" if book.is_correspondence() else (
		"in its desk drawer" if book.storage == DeskData.STORAGE else "on the bookshelf")
	# The Bible's cover is lettered as such; its full title is in its accessible name.
	_title_label.text = "HOLY\nBIBLE" if book.is_scripture() else book.title
	var style: Dictionary = LETTER_STYLE if is_letter else cover_style(style_index)
	# The stylebox comes from the scene and is shared by every instance; copy it first.
	var panel := (_cover.get_theme_stylebox("panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	panel.bg_color = style.cloth
	panel.border_color = style.edge
	if is_letter:
		# A folded sheet: thin even edges, square corners, no binding.
		panel.set_border_width_all(2)
		panel.set_corner_radius_all(0)
		(_cover.get_node("Inlay") as Panel).visible = false
		var fold := ColorRect.new()
		fold.name = "Fold"
		fold.color = Color(0.78, 0.7, 0.56)
		fold.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fold.anchor_right = 1.0
		fold.anchor_top = 0.36
		fold.anchor_bottom = 0.36
		fold.offset_left = 6
		fold.offset_right = -6
		fold.offset_bottom = 2
		_cover.add_child(fold)
		_cover.move_child(fold, 0)
		_title_label.add_theme_font_size_override("font_size", 20)
	_cover.add_theme_stylebox_override("panel", panel)
	_title_label.add_theme_color_override("font_color", style.ink)
	_update_names()


func _update_names() -> void:
	var new := is_new()
	accessibility_name = ("Open %s (%s)" % [_title, "unread" if is_letter else "new, not opened yet"]) if new else "Open %s" % _title
	_move_button.accessibility_name = "Move %s" % _title
	_put_away_button.accessibility_name = "Put %s back %s" % [_title, _home]
