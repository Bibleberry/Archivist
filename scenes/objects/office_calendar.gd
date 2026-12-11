class_name OfficeCalendar
extends Button
## The wall calendar: shows the in-game day, and is the one place where the player
## chooses to end the day. Pressing it asks the office to open the calendar view,
## which confirms first. It only presents the day it is given; GameSession owns it.

const PAPER := Color(0.96, 0.93, 0.84)
const BAND := Color(0.62, 0.16, 0.12)
const INK := Color(0.16, 0.1, 0.06)

var day := 1
var _caption: Label


func _ready() -> void:
	custom_minimum_size = Vector2(120, 84)
	add_theme_font_size_override("font_size", 30)
	for colour in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		add_theme_color_override(colour, INK)
	var paper := StyleBoxFlat.new()
	paper.bg_color = PAPER
	paper.set_border_width_all(2)
	paper.border_color = Color(0.45, 0.36, 0.24)
	paper.content_margin_top = 22
	paper.content_margin_bottom = 22
	paper.shadow_color = Color(0, 0, 0, 0.3)
	paper.shadow_size = 5
	paper.shadow_offset = Vector2(2, 3)
	var hover := paper.duplicate() as StyleBoxFlat
	hover.border_color = Color(1.0, 0.85, 0.35)
	hover.set_border_width_all(3)
	add_theme_stylebox_override("normal", paper)
	add_theme_stylebox_override("disabled", paper)
	for state in ["hover", "pressed", "hover_pressed"]:
		add_theme_stylebox_override(state, hover)
	_caption = Label.new()
	_caption.text = "Close for the evening"
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override("font_size", 15)
	_caption.add_theme_color_override("font_color", Color(0.4, 0.28, 0.16))
	_caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_caption.offset_top = -21
	_caption.offset_bottom = -2
	add_child(_caption)
	set_day(day)


func set_day(new_day: int, night := false) -> void:
	day = new_day
	# Build 029 (#81): the weekday, never an accumulating day number.
	text = CalendarText.weekday(day)
	if _caption:
		_caption.text = "Begin the next day" if night else "Close for the evening"
	if night:
		accessibility_name = "Calendar: %s. Press to begin %s when you are ready." % [CalendarText.moment(day, true), CalendarText.next_day(day)]
		tooltip_text = "%s. Press to begin %s when you are ready." % [CalendarText.moment(day, true), CalendarText.next_day(day)]
	else:
		accessibility_name = "Calendar: %s. Press to close the office for the evening." % CalendarText.weekday(day)
		tooltip_text = "%s. Press to close the office for the evening." % CalendarText.weekday(day)
	queue_redraw()


func _draw() -> void:
	# A coloured band across the top with two binding rings, like a hanging calendar.
	draw_rect(Rect2(2, 2, size.x - 4, 16), BAND)
	for x in [size.x * 0.3, size.x * 0.7]:
		draw_circle(Vector2(x, 4), 4.0, Color(0.25, 0.25, 0.27))
