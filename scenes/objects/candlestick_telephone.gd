class_name CandlestickTelephone
extends Button
## A placeholder late-1920s candlestick telephone on a small table against the rear
## wall (Build 011; a provisional placement).
## Pressing it asks the office to open the telephone directory. Drawn, not an asset.

const BLACK := Color(0.08, 0.08, 0.09)
const BRASS := Color(0.75, 0.6, 0.3)
const RING_BADGE_BG := Color(0.76, 0.25, 0.16)
const RING_BADGE_TEXT := Color(0.99, 0.96, 0.9)

var _ringing := false
var _ring_pulse := 0.0
var _badge: Label


func _ready() -> void:
	custom_minimum_size = Vector2(100, 130)
	accessibility_name = "Telephone: ask a visitor to come back to the office"
	var plain := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(state, plain)
	var caption := Label.new()
	caption.text = "Telephone"
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 16)
	caption.add_theme_color_override("font_color", Color(0.95, 0.86, 0.66))
	caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_top = -24
	caption.offset_bottom = -2
	add_child(caption)
	_badge = Label.new()
	_badge.name = "RingBadge"
	_badge.text = "Ringing"
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge.add_theme_font_size_override("font_size", 14)
	_badge.add_theme_color_override("font_color", RING_BADGE_TEXT)
	var box := StyleBoxFlat.new()
	box.bg_color = RING_BADGE_BG
	box.set_corner_radius_all(4)
	box.set_content_margin_all(4)
	_badge.add_theme_stylebox_override("normal", box)
	_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_badge.offset_top = 2
	_badge.offset_bottom = 26
	_badge.visible = false
	add_child(_badge)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	set_process(false)


func set_ringing(ringing: bool) -> void:
	if _ringing == ringing:
		return
	_ringing = ringing
	_ring_pulse = 0.0
	if _badge:
		_badge.visible = ringing
	accessibility_name = "Telephone: ringing! Answer the telephone" if ringing else "Telephone: ask a visitor to come back to the office"
	set_process(ringing)
	queue_redraw()


func is_ringing() -> bool:
	return _ringing


func _process(delta: float) -> void:
	if _ringing:
		_ring_pulse += delta * 7.0
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y - 26.0
	var shake := sin(_ring_pulse * 4.0) * 2.0 if _ringing else 0.0
	var cx := w * 0.45 + shake
	if _ringing:
		var glow := 0.25 + 0.15 * sin(_ring_pulse)
		draw_circle(Vector2(cx, h * 0.45), w * 0.36, Color(0.95, 0.72, 0.28, glow))
	# Base, stem and mouthpiece.
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx - w * 0.22, h), Vector2(cx - w * 0.12, h - h * 0.1),
		Vector2(cx + w * 0.12, h - h * 0.1), Vector2(cx + w * 0.22, h),
	]), BLACK)
	draw_rect(Rect2(cx - 4, h * 0.22, 8, h * 0.7), BLACK)
	draw_rect(Rect2(cx - w * 0.1, h * 0.12, w * 0.2, h * 0.1), BLACK)
	draw_circle(Vector2(cx, h * 0.1), w * 0.07, BLACK)
	# Receiver hanging on its hook at the side, with its cord.
	draw_line(Vector2(cx + 4, h * 0.4), Vector2(cx + w * 0.2, h * 0.36), BRASS, 3.0)
	draw_rect(Rect2(cx + w * 0.17, h * 0.3, w * 0.09, h * 0.32), BLACK)
	draw_circle(Vector2(cx + w * 0.215, h * 0.3), w * 0.07, BLACK)
	draw_polyline(PackedVector2Array([Vector2(cx + w * 0.22, h * 0.62), Vector2(cx + w * 0.32, h * 0.8),
		Vector2(cx + w * 0.18, h * 0.95)]), Color(0.2, 0.18, 0.16), 2.0)
	if is_hovered() or has_focus(true):
		draw_rect(Rect2(1, 1, w - 2, size.y - 2), Color(1.0, 0.85, 0.35), false, 3.0)
