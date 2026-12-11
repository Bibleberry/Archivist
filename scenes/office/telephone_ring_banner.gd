class_name TelephoneRingBanner
extends Control
## Non-destructive, accessible ringing indicator for incoming telephone calls
## (Build 019). Appears at the top edge without closing or disturbing an open
## book or inspection underneath.

signal answer_pressed
signal decline_pressed
signal mute_toggled(muted: bool)

var _panel: PanelContainer
var _bell_dot: ColorRect
var _summary: Label
var _answer_button: Button
var _decline_button: Button
var _mute_button: Button
var _pulse := 0.0


func _ready() -> void:
	name = "TelephoneRingBanner"
	set_anchors_preset(Control.PRESET_TOP_WIDE)
	# Build 029: below the office's top row (Title, save status), so the way back to
	# the title stays reachable while the telephone rings.
	offset_bottom = 134
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, 68)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Centred, clear of the office's top row and left column (Build 029).
	margin.add_theme_constant_override("margin_left", 124)
	margin.add_theme_constant_override("margin_right", 124)
	margin.add_theme_constant_override("margin_top", 60)
	add_child(margin)

	_panel = PanelContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.13, 0.1, 0.96)
	style.border_color = Color(0.84, 0.64, 0.28)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 8
	_panel.add_theme_stylebox_override("panel", style)
	margin.add_child(_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_panel.add_child(row)

	_bell_dot = ColorRect.new()
	_bell_dot.custom_minimum_size = Vector2(14, 14)
	_bell_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bell_dot.color = Color(0.92, 0.34, 0.22)
	row.add_child(_bell_dot)

	_summary = Label.new()
	_summary.text = "The telephone is ringing."
	_summary.add_theme_font_size_override("font_size", 20)
	_summary.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84))
	_summary.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_summary)

	_answer_button = Button.new()
	_answer_button.name = "AnswerCallButton"
	_answer_button.text = "Answer"
	_answer_button.accessibility_name = "Answer the ringing telephone"
	_answer_button.custom_minimum_size = Vector2(110, 44)
	_answer_button.pressed.connect(answer_pressed.emit)
	row.add_child(_answer_button)

	_decline_button = Button.new()
	_decline_button.name = "DeclineCallButton"
	_decline_button.text = "Let ring"
	_decline_button.accessibility_name = "Let the telephone ring without answering"
	_decline_button.custom_minimum_size = Vector2(110, 44)
	_decline_button.pressed.connect(decline_pressed.emit)
	row.add_child(_decline_button)

	_mute_button = Button.new()
	_mute_button.name = "MuteRingButton"
	_mute_button.text = "Mute"
	_mute_button.toggle_mode = true
	_mute_button.accessibility_name = "Mute telephone ring sound"
	_mute_button.custom_minimum_size = Vector2(84, 44)
	_mute_button.toggled.connect(func(on: bool) -> void:
		_mute_button.text = "Muted" if on else "Mute"
		mute_toggled.emit(on))
	row.add_child(_mute_button)

	hide()
	set_process(false)


func show_ring(summary: String, muted := false) -> void:
	_summary.text = summary if not summary.is_empty() else "The telephone is ringing."
	_mute_button.set_pressed_no_signal(muted)
	_mute_button.text = "Muted" if muted else "Mute"
	_pulse = 0.0
	show()
	set_process(true)


func hide_ring() -> void:
	hide()
	set_process(false)


func answer_button() -> Button:
	return _answer_button


func decline_button() -> Button:
	return _decline_button


func mute_button() -> Button:
	return _mute_button


func summary_text() -> String:
	return _summary.text


func _process(delta: float) -> void:
	_pulse += delta * 6.0
	var bright := 0.55 + 0.45 * sin(_pulse)
	_bell_dot.color = Color(0.95, 0.35 + 0.35 * bright, 0.22)
