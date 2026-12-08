class_name ArtifactObject
extends DeskObject
## An artifact lying on the desk: a photograph, an illustration or an object, shown
## by a small picture of its first face on a felt-lined tray. Tap/click opens it for
## close inspection (via `activated`); drag it to move it, or press Move and then tap
## a spot on the desk. "Put away" returns it to the specimen cabinet (or the desk drawer
## it was found in).
##
## Only the small thumbnail is loaded here; the full artwork is loaded only while the
## artifact is inspected. The object presents what it is given; the office applies
## requests.

signal put_away_requested

const TRAY := Color(0.2, 0.26, 0.22)
const TRAY_EDGE := Color(0.1, 0.13, 0.11)

var _title := ""
var _home := "in the specimen cabinet"
var _new_tag: Label
var _tray: Panel
var _picture: TextureRect
var _caption: Label
var _move_button: Button
var _put_away_button: Button


func _init() -> void:
	custom_minimum_size = Vector2(200, 250)
	size = custom_minimum_size
	_tray = Panel.new()
	_tray.name = "Tray"
	_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var felt := StyleBoxFlat.new()
	felt.bg_color = TRAY
	felt.border_color = TRAY_EDGE
	felt.set_border_width_all(3)
	felt.set_corner_radius_all(4)
	felt.shadow_color = Color(0, 0, 0, 0.35)
	felt.shadow_size = 6
	felt.shadow_offset = Vector2(3, 4)
	_tray.add_theme_stylebox_override("panel", felt)
	add_child(_tray)
	_tray.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_tray.offset_bottom = 180
	_picture = TextureRect.new()
	_picture.name = "Picture"
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_tray.add_child(_picture)
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.offset_left = 10
	_picture.offset_top = 8
	_picture.offset_right = -10
	_picture.offset_bottom = -30
	_caption = Label.new()
	_caption.name = "TitleLabel"
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_caption.add_theme_font_size_override("font_size", 17)
	_caption.add_theme_color_override("font_color", Color(0.95, 0.9, 0.78))
	_tray.add_child(_caption)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_caption.offset_top = -28
	_caption.offset_bottom = -4
	var actions := HBoxContainer.new()
	actions.name = "Actions"
	actions.add_theme_constant_override("separation", 4)
	add_child(actions)
	actions.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	actions.offset_top = -64
	_move_button = _action(actions, "Move")
	_put_away_button = _action(actions, "Put away")


func _ready() -> void:
	super()
	_move_button.pressed.connect(move_requested.emit)
	_put_away_button.pressed.connect(put_away_requested.emit)


func set_artifact(artifact: ArtifactData) -> void:
	content_id = artifact.id
	_title = artifact.title
	_home = "in its desk drawer" if artifact.storage == DeskData.STORAGE else "in the specimen cabinet"
	_caption.text = artifact.title
	var cover := artifact.cover_image()
	_picture.texture = load(cover) as Texture2D if not cover.is_empty() else null
	_update_names()


## Marks an artifact that arrived later and has not been looked at yet.
func set_new(new: bool) -> void:
	if _new_tag == null:
		if not new:
			return
		_new_tag = NewTag.make()
		_tray.add_child(_new_tag)
	_new_tag.visible = new
	_update_names()


func is_new() -> bool:
	return _new_tag != null and _new_tag.visible


func put_away_button() -> Button:
	return _put_away_button


func move_button() -> Button:
	return _move_button


func picture() -> Texture2D:
	return _picture.texture


## The felt tray with its picture, without the buttons beneath it.
func footprint() -> Rect2:
	return Rect2(0, 0, size.x, _tray.offset_bottom)


func title() -> String:
	return _title


func _update_names() -> void:
	accessibility_name = ("Look closely at %s (new, not looked at yet)" if is_new() else "Look closely at %s") % _title
	_move_button.accessibility_name = "Move %s" % _title
	_put_away_button.accessibility_name = "Put %s back %s" % [_title, _home]


func _action(parent: Control, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 18)
	parent.add_child(button)
	return button
