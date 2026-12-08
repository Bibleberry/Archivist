class_name CandlestickTelephone
extends Button
## A placeholder late-1920s candlestick telephone on a small table against the rear
## wall (Build 011; a provisional placement).
## Pressing it asks the office to open the telephone directory. Drawn, not an asset.

const BLACK := Color(0.08, 0.08, 0.09)
const BRASS := Color(0.75, 0.6, 0.3)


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
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _draw() -> void:
	var w := size.x
	var h := size.y - 26.0
	var cx := w * 0.45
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
