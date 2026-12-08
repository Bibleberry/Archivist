class_name InboxView
extends OfficeSheet
## The correspondence close-up: the letters kept in the tray on the rear wall, and a
## note of any that are lying on the desk. A letter that has never been opened is
## marked "Unread" wherever it is; opening it is what reads it.
##
## Press a letter in the tray to read it here (closing it comes back to the tray), or
## "Take to desk" to lay it on the desk. A letter on the desk can be found there.

signal read_requested(book_id: StringName)
signal take_requested(book_id: StringName)
signal find_requested(book_id: StringName)

const UNREAD_TEXT := "Unread"

var _letters: Dictionary[StringName, Button] = {}
var _take_buttons: Dictionary[StringName, Button] = {}


func _sheet_style() -> StyleBox:
	var tray := StyleBoxFlat.new()
	tray.bg_color = Color(0.93, 0.9, 0.82)
	tray.set_border_width_all(8)
	tray.border_color = Color(0.3, 0.22, 0.14)
	tray.set_corner_radius_all(6)
	tray.set_content_margin_all(22)
	tray.shadow_color = Color(0, 0, 0, 0.45)
	tray.shadow_size = 12
	return tray


func show_inbox(session: GameSession) -> void:
	_present("Correspondence", "Letters are kept here. Press one to read it, or take it to the desk.")
	_letters.clear()
	_take_buttons.clear()
	var stored := session.stored_resources(BookData.STORAGE_CORRESPONDENCE)
	var on_desk := session.content.books_in_storage(BookData.STORAGE_CORRESPONDENCE).filter(
		func(book_id: StringName) -> bool: return session.is_on_desk(book_id))
	if stored.is_empty():
		_label(body, "The tray is empty. Letters that arrive are put here." if on_desk.is_empty()
			else "The tray is empty.", 22, MUTED_INK)
	var first: Control = null
	for book_id in stored:
		var row := _row()
		var letter := _letter_button(row, session, book_id)
		letter.pressed.connect(read_requested.emit.bind(book_id))
		var take := _button(row, "Take to desk", "Take %s to the desk" % session.content.book(book_id).title)
		take.pressed.connect(take_requested.emit.bind(book_id))
		_take_buttons[book_id] = take
		if first == null:
			first = letter
	if not on_desk.is_empty():
		_label(body, "On your desk", 22, MUTED_INK)
		for book_id: StringName in on_desk:
			var row := _row()
			var letter := _letter_button(row, session, book_id)
			letter.accessibility_name = "Find %s on the desk" % session.content.book(book_id).title
			letter.pressed.connect(find_requested.emit.bind(book_id))
			var where := _label(row, "On the desk", 19, MUTED_INK)
			where.autowrap_mode = TextServer.AUTOWRAP_OFF
			where.custom_minimum_size = Vector2(220, 0)
			where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			where.size_flags_horizontal = Control.SIZE_SHRINK_END
			where.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_focus_default(first)


func letter_button(book_id: StringName) -> Button:
	return _letters.get(book_id) if is_open() else null


func take_button(book_id: StringName) -> Button:
	return _take_buttons.get(book_id) if is_open() else null


## A letter drawn as an envelope: title and sender, and "Unread" until first opened.
func _letter_button(row: HBoxContainer, session: GameSession, book_id: StringName) -> Button:
	var book := session.content.book(book_id)
	var unread := session.is_unread(book_id)
	var button := Button.new()
	button.name = "Letter_%s" % book_id
	button.text = ("%s: %s" % [UNREAD_TEXT, book.title]) if unread else book.title
	if not book.author.is_empty():
		button.tooltip_text = "From %s" % book.author
	button.accessibility_name = "Read %s%s" % [book.title, " (unread)" if unread else ""]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.custom_minimum_size = Vector2(0, 64)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var envelope := StyleBoxFlat.new()
	envelope.bg_color = Color(0.99, 0.97, 0.9) if unread else Color(0.9, 0.86, 0.76)
	envelope.set_border_width_all(2)
	envelope.border_width_left = 10 if unread else 2
	envelope.border_color = Color(0.75, 0.3, 0.18) if unread else Color(0.55, 0.45, 0.32)
	envelope.set_corner_radius_all(3)
	envelope.content_margin_left = 18
	envelope.content_margin_right = 12
	var hover := envelope.duplicate() as StyleBoxFlat
	hover.border_color = Color(0.85, 0.6, 0.15)
	button.add_theme_stylebox_override("normal", envelope)
	for state: String in ["hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, hover)
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(colour, INK)
	row.add_child(button)
	_letters[book_id] = button
	return button
