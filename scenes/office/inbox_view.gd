class_name InboxView
extends OfficeSheet
## The correspondence close-up: the letters kept in the tray on the rear wall, in the
## tray's order, each either here or lying on the desk. A letter that has never been
## opened is marked "Unread" wherever it is; opening it is what reads it.
##
## Press a letter in the tray to read it here (closing it comes back to the tray), or
## "Take to desk" to lay it on the desk; the player stays here (Build 012), so several
## letters can be taken in turn. A letter lying on the desk keeps its row, which says so
## and cannot be pressed (nothing here leads to the desk).

signal read_requested(book_id: StringName)
signal take_requested(book_id: StringName)
## Build 029: the writing case kept with the tray.
signal write_requested

const UNREAD_TEXT := "Unread"

var _letters: Dictionary[StringName, Button] = {}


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
	var ids := session.kept_in(BookData.STORAGE_CORRESPONDENCE)
	if ids.is_empty():
		_label(body, "The tray is empty. Letters that arrive are put here.", 22, MUTED_INK)
	elif session.stored_resources(BookData.STORAGE_CORRESPONDENCE).is_empty():
		_label(body, "Every letter kept here is on your desk just now.", 22, MUTED_INK)
	var first: Control = null
	if session.content.correspondence != null:
		var write := _button(body, "Open the writing case", "Open the writing case: write a letter", 260.0)
		write.name = "WritingCase"
		write.pressed.connect(write_requested.emit)
		_take_buttons[&"writing_case"] = write
	for book_id: StringName in ids:
		var row := _row()
		var letter := _letter_button(row, session, book_id)
		_shown_order.append(book_id)
		if session.is_on_desk(book_id):
			letter.disabled = true
			letter.focus_mode = Control.FOCUS_NONE
			letter.accessibility_name = "%s (on the desk)" % session.content.book(book_id).title
			_on_desk_note(row)
			continue
		letter.pressed.connect(read_requested.emit.bind(book_id))
		var take := _button(row, "Take to desk", "Take %s to the desk" % session.content.book(book_id).title)
		take.name = "Take_%s" % book_id
		take.pressed.connect(take_requested.emit.bind(book_id))
		_take_buttons[book_id] = take
		if first == null:
			first = letter
	_focus_default(first)


func letter_button(book_id: StringName) -> Button:
	return _letters.get(book_id) if is_open() else null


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
	var away := envelope.duplicate() as StyleBoxFlat
	away.draw_center = false
	button.add_theme_stylebox_override("disabled", away)
	for state: String in ["hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, hover)
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(colour, INK)
	button.add_theme_color_override("font_disabled_color", MUTED_INK)
	row.add_child(button)
	_letters[book_id] = button
	return button
