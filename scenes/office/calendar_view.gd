class_name CalendarView
extends Control
## The calendar close-up: confirms ending the day, then says what the new day
## brought. Modal like the other views: a dimmer covers the office and consumes all
## pointer input.
##
## It never changes the day itself. Confirming emits `advance_requested` with the
## day the player was looking at, once; further presses are ignored until the
## office shows the result (or the view is closed), and the session refuses an
## advance whose day has already passed. The result has no advance button at all,
## so a repeated tap there lands on nothing that changes the day.

signal advance_requested(from_day: int)
signal closed

enum Mode { CONFIRM, RESULT }

const MAX_SHEET_WIDTH := 760.0
const EDGE_MARGIN := 16
const INK := Color(0.16, 0.1, 0.06)

var mode: Mode = Mode.CONFIRM
var _day := 1
var _requested := false
var _frame: MarginContainer
var _title: Label
var _text: Label
var _scroll: ScrollContainer
var _advance_button: Button
var _close_button: Button
## Holds the advance button's place on the result sheet, so "Back to the desk" stays
## where it was and a quick second tap on the advance spot lands on paper.
var _advance_spacer: Control


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var dimmer := ColorRect.new()
	dimmer.color = Color(0.05, 0.04, 0.03, 0.72)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dimmer)

	_frame = MarginContainer.new()
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_frame)
	var centre := CenterContainer.new()
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_frame.add_child(centre)

	var sheet := PanelContainer.new()
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(0.96, 0.93, 0.84)
	paper.set_border_width_all(2)
	paper.border_width_top = 26
	paper.border_color = Color(0.62, 0.16, 0.12)
	paper.set_corner_radius_all(4)
	paper.set_content_margin_all(24)
	paper.shadow_color = Color(0, 0, 0, 0.4)
	paper.shadow_size = 12
	sheet.add_theme_stylebox_override("panel", paper)
	centre.add_child(sheet)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	sheet.add_child(layout)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 34)
	_title.add_theme_color_override("font_color", INK)
	layout.add_child(_title)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_scroll)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.add_theme_color_override("font_color", INK)
	_text.add_theme_font_size_override("font_size", 21)
	_scroll.add_child(_text)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 12)
	layout.add_child(buttons)
	_close_button = Button.new()
	_close_button.custom_minimum_size = Vector2(200, 64)
	buttons.add_child(_close_button)
	_advance_button = Button.new()
	_advance_button.custom_minimum_size = Vector2(240, 64)
	buttons.add_child(_advance_button)
	_advance_spacer = Control.new()
	_advance_spacer.custom_minimum_size = _advance_button.custom_minimum_size
	_advance_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_advance_spacer.hide()
	buttons.add_child(_advance_spacer)
	_close_button.pressed.connect(close)
	_advance_button.pressed.connect(_on_advance_pressed)

	resized.connect(_update_layout)
	hide()


## Asks whether to end `day`. The counts only shape the reassurance; they are
## things the player already knows (received inquiries, visitors at the door).
func show_confirm(day: int, open_inquiries: int, visitors_waiting: int) -> void:
	mode = Mode.CONFIRM
	_day = day
	_requested = false
	_title.text = "Day %d" % day
	var lines: PackedStringArray = ["End the day and turn the calendar to Day %d?" % (day + 1), ""]
	lines.append("Nothing is lost by waiting.")
	if open_inquiries > 0:
		lines.append("- Your open %s stay open, with your findings as they are." % ("inquiry" if open_inquiries == 1 else "inquiries"))
	if visitors_waiting > 0:
		lines.append("- Visitors at the door will still be there.")
	lines.append("- Books stay where you left them.")
	lines.append("")
	lines.append("A new day may bring visitors or post.")
	_text.text = "\n".join(lines)
	_advance_button.text = "Turn to Day %d" % (day + 1)
	_advance_button.accessibility_name = "End Day %d and turn the calendar to Day %d" % [day, day + 1]
	_advance_button.visible = true
	_advance_spacer.visible = false
	_advance_button.disabled = false
	_close_button.text = "Not yet"
	_close_button.accessibility_name = "Not yet: stay on Day %d" % day
	_present()
	_close_button.grab_focus(true)


## Shows what the new day brought, with only a way back to the desk.
func show_result(day: int, lines: PackedStringArray) -> void:
	mode = Mode.RESULT
	_day = day
	_requested = false
	_title.text = "Day %d" % day
	_text.text = "\n\n".join(lines)
	_advance_button.visible = false
	_advance_spacer.visible = true
	_close_button.text = "Back to the desk"
	_close_button.accessibility_name = "Back to the desk"
	_present()
	_close_button.grab_focus(true)


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


func is_open() -> bool:
	return visible


func text() -> String:
	return _text.text if visible else ""


func title() -> String:
	return _title.text


func advance_button() -> Button:
	return _advance_button


func close_button() -> Button:
	return _close_button


func _present() -> void:
	_scroll.scroll_vertical = 0
	show()
	_update_layout()


func _on_advance_pressed() -> void:
	if mode != Mode.CONFIRM or _requested or not visible:
		return
	_requested = true
	_advance_button.disabled = true
	advance_requested.emit(_day)


func _unhandled_key_input(event: InputEvent) -> void:
	if is_open() and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _update_layout() -> void:
	if _frame == null:
		return
	var side := maxi(EDGE_MARGIN, int((size.x - MAX_SHEET_WIDTH) / 2.0))
	_frame.add_theme_constant_override("margin_left", side)
	_frame.add_theme_constant_override("margin_right", side)
	_frame.add_theme_constant_override("margin_top", EDGE_MARGIN)
	_frame.add_theme_constant_override("margin_bottom", EDGE_MARGIN)
	# The sheet takes the frame's width; its text scrolls if the screen is short.
	var sheet := (_frame.get_child(0) as Control).get_child(0) as Control
	sheet.custom_minimum_size = Vector2(minf(MAX_SHEET_WIDTH, size.x - 2 * EDGE_MARGIN), 0)
	_scroll.custom_minimum_size = Vector2(0, clampf(size.y - 2 * EDGE_MARGIN - 230, 80, 320))
