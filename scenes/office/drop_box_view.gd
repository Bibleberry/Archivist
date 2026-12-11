class_name DropBoxView
extends OfficeSheet
## The drop box close-up (Build 014): the post that has arrived and not yet been taken
## out, package by package, in the order it came. It is a place of arrival, not a home
## and not a reader: nothing is read, looked at closely or collected here.
##
## - A letter shows its envelope (how it is addressed, and the letter's title). "Put in
##   the tray" takes it to the correspondence tray, "Take to desk" lays it on the desk;
##   either way it is still unread until it is opened there.
## - A parcel shows only its wrapping until "Open the parcel". Opening it reveals what is
##   inside (each with "Put in …", its home, and "Take to desk"); it reads and inspects
##   nothing. Its wrapping goes once the last thing is taken out.
## Taking something out moves it once, to exactly one place; the player stays here, so
## the rest of the post can be dealt with in turn. Nothing must be taken out: post may
## wait in the box for as long as the player likes.

signal open_requested(delivery_id: StringName)
signal take_requested(resource_id: StringName, to_desk: bool)

const THUMB_SIZE := Vector2(96, 76)

var _open_buttons: Dictionary[StringName, Button] = {}
var _home_buttons: Dictionary[StringName, Button] = {}


func _sheet_style() -> StyleBox:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.92, 0.88, 0.79)
	box.set_border_width_all(8)
	box.border_color = Color(0.42, 0.27, 0.15)
	box.set_corner_radius_all(4)
	box.set_content_margin_all(22)
	box.shadow_color = Color(0, 0, 0, 0.45)
	box.shadow_size = 12
	return box


func show_drop_box(session: GameSession) -> void:
	_present("Drop box", "The post is left here by the door. Take each thing to where it is kept, or to the desk.")
	_open_buttons.clear()
	_home_buttons.clear()
	var packages := session.drop_box_packages()
	if packages.is_empty():
		_label(body, "The drop box is empty. Letters and parcels are left here when they come.", 22, MUTED_INK)
	var first: Control = null
	for delivery in packages:
		var heading := _label(body, delivery.label, 22, INK)
		heading.name = "Package_%s" % delivery.id
		if delivery.is_parcel() and not session.is_package_open(delivery):
			var row := _row()
			_label(row, "A parcel, still wrapped.", 20, MUTED_INK).size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var open := _button(row, "Open the parcel", "Open %s" % delivery.label.to_lower(), 240.0)
			open.name = "Open_%s" % delivery.id
			open.pressed.connect(open_requested.emit.bind(delivery.id))
			_open_buttons[delivery.id] = open
			if first == null:
				first = open
			continue
		if delivery.is_parcel():
			_label(body, "Opened. Inside:", 19, MUTED_INK)
		for resource_id in session.package_contents(delivery):
			var row := _item_row(session, resource_id)
			_shown_order.append(resource_id)
			var title := _title_for(session, resource_id)
			var home := _button(row, _put_text(session, resource_id), "%s: %s" % [_put_text(session, resource_id), title], 230.0)
			home.name = "Home_%s" % resource_id
			home.pressed.connect(take_requested.emit.bind(resource_id, false))
			_home_buttons[resource_id] = home
			var take := _button(row, "Take to desk", "Take %s to the desk" % title, 200.0)
			take.name = "Take_%s" % resource_id
			take.pressed.connect(take_requested.emit.bind(resource_id, true))
			_take_buttons[resource_id] = take
			if first == null:
				first = home
	_focus_default(first)


func open_button(delivery_id: StringName) -> Button:
	return _open_buttons.get(delivery_id) if is_open() else null


## "Put in …" (to its home) of something here to take out, or null.
func home_button(resource_id: StringName) -> Button:
	return _home_buttons.get(resource_id) if is_open() else null


## After something was taken out: says where it went, and focuses (hidden) what can be
## done next here (the next thing to take out or parcel to open), or the way back.
func after_unpack(note: String) -> void:
	_subtitle.text = note
	_subtitle.visible = true
	for button: Button in _open_buttons.values() + _home_buttons.values():
		if button.visible:
			button.grab_focus(true)
			return
	_close_button.grab_focus(true)


static func _title_for(session: GameSession, resource_id: StringName) -> String:
	var book := session.content.book(resource_id)
	if book:
		return book.title
	var artifact := session.content.artifact(resource_id)
	return artifact.title if artifact else String(resource_id)


static func _put_text(session: GameSession, resource_id: StringName) -> String:
	match session.home_storage(resource_id):
		BookData.STORAGE_CORRESPONDENCE:
			return "Put in the tray"
		ArtifactData.STORAGE_CABINET:
			return "Put in the cabinet"
	return "Put on the shelf"


## A row with what was found: an envelope or a book's title, or an artifact's small
## picture and title. "Unread"/"New" marks say only that it has not been opened.
func _item_row(session: GameSession, resource_id: StringName) -> HBoxContainer:
	var row := _row()
	var artifact := session.content.artifact(resource_id)
	if artifact:
		var frame := PanelContainer.new()
		var felt := StyleBoxFlat.new()
		felt.bg_color = Color(0.2, 0.26, 0.22)
		felt.set_content_margin_all(4)
		felt.set_corner_radius_all(3)
		frame.add_theme_stylebox_override("panel", felt)
		frame.custom_minimum_size = THUMB_SIZE
		row.add_child(frame)
		var picture := TextureRect.new()
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var cover := artifact.cover_image()
		picture.texture = load(cover) as Texture2D if not cover.is_empty() else null
		frame.add_child(picture)
	var book := session.content.book(resource_id)
	var mark := ("Unread: " if book and book.is_correspondence() else "New: ") if session.is_unread(resource_id) else ""
	var title := _label(row, mark + _title_for(session, resource_id), 21)
	title.name = "Item_%s" % resource_id
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return row
