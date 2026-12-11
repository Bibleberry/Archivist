class_name OccurrenceBanner
extends Control
## Build 029: the office's notice of something that happens (a knock at the door, a
## sound in the building, evening coming on, a note of what an occurrence brought).
## A band at the top edge, like the telephone's ring banner: it never closes or
## disturbs what is open beneath it, and it is the visual alternative to every sound
## the office plays for the story (a caption that stays until the player answers it),
## so nothing depends on hearing. Presentation only: the WorldPresenter decides what is
## shown and what the buttons do.

signal primary_pressed
signal secondary_pressed

var _panel: PanelContainer
var _mark: ColorRect
var _heading: Label
var _text: Label
var _primary: Button
var _secondary: Button
## What the banner is showing, for the presenter and tests (an occurrence ID or a key).
var topic: StringName = &""


func _ready() -> void:
	name = "OccurrenceBanner"
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_bottom = 182
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top"]:
		margin.add_theme_constant_override("margin_" + side, 124 if side != "top" else 60)  # clear of the top row and the left column
	add_child(margin)
	_panel = PanelContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.12, 0.11, 0.96)
	style.border_color = Color(0.74, 0.66, 0.46)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 8
	_panel.add_theme_stylebox_override("panel", style)
	margin.add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_panel.add_child(row)
	_mark = ColorRect.new()
	_mark.custom_minimum_size = Vector2(12, 12)
	_mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mark.color = Color(0.86, 0.72, 0.4)
	row.add_child(_mark)
	var words := VBoxContainer.new()
	words.custom_minimum_size.x = 260
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	_heading = Label.new()
	_heading.add_theme_font_size_override("font_size", 20)
	_heading.add_theme_color_override("font_color", Color(0.97, 0.93, 0.85))
	_heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(_heading)
	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 17)
	_text.add_theme_color_override("font_color", Color(0.85, 0.8, 0.7))
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = 260
	words.add_child(_text)
	_primary = Button.new()
	_primary.name = "OccurrencePrimary"
	_primary.custom_minimum_size = Vector2(120, 56)
	_primary.pressed.connect(primary_pressed.emit)
	row.add_child(_primary)
	_secondary = Button.new()
	_secondary.name = "OccurrenceSecondary"
	_secondary.custom_minimum_size = Vector2(110, 56)
	_secondary.pressed.connect(secondary_pressed.emit)
	row.add_child(_secondary)
	hide()


## Shows a notice. `secondary` empty: only the primary button.
func show_notice(p_topic: StringName, heading: String, text: String, primary: String, secondary := "") -> void:
	topic = p_topic
	_heading.text = heading
	_text.text = text
	_text.visible = not text.is_empty()
	_primary.text = primary
	_primary.accessibility_name = "%s: %s" % [primary, heading]
	_secondary.text = secondary
	_secondary.visible = not secondary.is_empty()
	_secondary.accessibility_name = "%s: %s" % [secondary, heading]
	_panel.custom_minimum_size.x = minf(760.0, maxf(get_viewport_rect().size.x - 248.0, 280.0))
	show()
	_primary.grab_focus.call_deferred()


func hide_notice() -> void:
	topic = &""
	hide()


func is_showing() -> bool:
	return visible


func heading_text() -> String:
	return _heading.text


func body_text() -> String:
	return _text.text


func primary_button() -> Button:
	return _primary


func secondary_button() -> Button:
	return _secondary if _secondary.visible else null
