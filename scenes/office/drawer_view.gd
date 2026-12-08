class_name DrawerView
extends OfficeSheet
## One desk drawer pulled open (Build 010), over the view of the desk: what it holds,
## each with a small picture or a paper swatch, and a note of anything from it that is
## lying on the desk. Something found that has not been opened or looked at yet is
## marked "New". An empty drawer says so plainly.
##
## "Read" or "Look closely" opens it in the ordinary reader or inspection (closing
## comes back to this drawer); "Take to desk" lays it on the desk and returns to the
## seated view; one on the desk can be found there. "Close the drawer" (or Escape)
## goes back to the desk's drawers. Like every close-up it only presents and requests.

signal read_requested(book_id: StringName)
signal inspect_requested(artifact_id: StringName)
signal take_requested(resource_id: StringName)
signal find_requested(resource_id: StringName)

const THUMB_SIZE := Vector2(120, 96)

var _drawer_id: StringName
var _open_buttons: Dictionary[StringName, Button] = {}
var _take_buttons: Dictionary[StringName, Button] = {}
var _find_buttons: Dictionary[StringName, Button] = {}


func _ready() -> void:
	super()
	close_button().text = "Close the drawer"


func _sheet_style() -> StyleBox:
	var drawer := StyleBoxFlat.new()
	drawer.bg_color = Color(0.86, 0.8, 0.68)
	drawer.set_border_width_all(10)
	drawer.border_color = Color(0.36, 0.22, 0.12)
	drawer.set_corner_radius_all(2)
	drawer.set_content_margin_all(22)
	drawer.shadow_color = Color(0, 0, 0, 0.5)
	drawer.shadow_size = 14
	return drawer


## Shows what an opened drawer holds now. The session decides what that is (found
## resources not on the desk), so a locked or unopened drawer is never shown here.
func show_drawer(session: GameSession, drawer: DeskData.Drawer, style_index: Dictionary[StringName, int]) -> void:
	_drawer_id = drawer.id
	var stored := session.drawer_contents(drawer.id)
	var on_desk := session.drawer_resources_on_desk(drawer.id)
	_present(drawer.label, "Read or look at what is here, or take it to the desk." if not stored.is_empty() else "")
	_open_buttons.clear()
	_take_buttons.clear()
	_find_buttons.clear()
	if stored.is_empty():
		_label(body, "The drawer is empty." if on_desk.is_empty() else "Nothing else is in the drawer.", 22, MUTED_INK)
	var first: Control = null
	for resource_id in stored:
		var row := _item_row(session, resource_id, style_index)
		var book := session.content.book(resource_id)
		var title := _title_of(session, resource_id)
		var open := _button(row, "Read" if book else "Look closely", ("Read %s" if book else "Look closely at %s") % title, 200.0)
		open.name = "Open_%s" % resource_id
		open.pressed.connect((read_requested if book else inspect_requested).emit.bind(resource_id))
		_open_buttons[resource_id] = open
		var take := _button(row, "Take to desk", "Take %s to the desk" % title, 200.0)
		take.name = "Take_%s" % resource_id
		take.pressed.connect(take_requested.emit.bind(resource_id))
		_take_buttons[resource_id] = take
		if first == null:
			first = open
	if not on_desk.is_empty():
		_label(body, "On your desk", 22, MUTED_INK)
		for resource_id in on_desk:
			var row := _item_row(session, resource_id, style_index)
			var find := _button(row, "Find on desk", "Find %s on the desk" % _title_of(session, resource_id), 200.0)
			find.name = "Find_%s" % resource_id
			find.pressed.connect(find_requested.emit.bind(resource_id))
			_find_buttons[resource_id] = find
	_focus_default(first)


## Focus (hidden until the keyboard is used) on a resource's "Read"/"Look closely", for
## coming back to the drawer from it; the first control if it is not there.
func focus_item(resource_id: StringName) -> void:
	_focus_default(_open_buttons.get(resource_id))


func drawer_id() -> StringName:
	return _drawer_id if is_open() else &""


## "Read" for a book or letter, "Look closely" for an artifact.
func open_button(resource_id: StringName) -> Button:
	return _open_buttons.get(resource_id) if is_open() else null


func take_button(resource_id: StringName) -> Button:
	return _take_buttons.get(resource_id) if is_open() else null


func find_button(resource_id: StringName) -> Button:
	return _find_buttons.get(resource_id) if is_open() else null


func _title_of(session: GameSession, resource_id: StringName) -> String:
	var book := session.content.book(resource_id)
	return book.title if book else session.content.artifact(resource_id).title


## A row with a small picture (an artifact's thumbnail, or the cloth or paper of a book
## or letter), the title, and whether it is new.
func _item_row(session: GameSession, resource_id: StringName, style_index: Dictionary[StringName, int]) -> HBoxContainer:
	var row := _row()
	var frame := PanelContainer.new()
	var felt := StyleBoxFlat.new()
	felt.bg_color = Color(0.3, 0.22, 0.14)
	felt.set_content_margin_all(6)
	felt.set_corner_radius_all(3)
	frame.add_theme_stylebox_override("panel", felt)
	frame.custom_minimum_size = THUMB_SIZE
	row.add_child(frame)
	var book := session.content.book(resource_id)
	if book:
		var style: Dictionary = BookObject.LETTER_STYLE if book.type == "letter" else BookObject.cover_style(style_index.get(resource_id, 0))
		var swatch := ColorRect.new()
		swatch.color = style.cloth
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(swatch)
	else:
		var picture := TextureRect.new()
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var cover := session.content.artifact(resource_id).cover_image()
		picture.texture = load(cover) as Texture2D if not cover.is_empty() else null
		frame.add_child(picture)
	var title := _title_of(session, resource_id)
	var label := _label(row, ("New: %s" % title) if session.is_unread(resource_id) else title, 22)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return row
