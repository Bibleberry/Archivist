class_name ComparisonStand
extends Button
## A reading stand on the side cabinet beside the desk, below the correspondence tray:
## the way into the comparative workspace from the desk. Pressing it asks the office to
## open the comparison as it was last left (or empty, to choose two sources). It holds
## nothing itself and never says what was compared. Drawn, not an asset (provisional);
## from a book, the Bible, an artifact or a map, "Compare" in that view does the same
## with the source in hand.

const WOOD := Color(0.36, 0.23, 0.13)
const PAPER := Color(0.93, 0.88, 0.76)
const RULE := Color(0.55, 0.45, 0.3)


func _ready() -> void:
	custom_minimum_size = Vector2(100, 90)
	var plain := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(state, plain)
	var caption := Label.new()
	caption.text = "Compare"
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.add_theme_font_size_override("font_size", 16)
	caption.add_theme_color_override("font_color", Color(0.95, 0.86, 0.66))
	caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_top = -24
	caption.offset_bottom = -2
	add_child(caption)
	accessibility_name = "Reading stand: compare two sources side by side"
	tooltip_text = "Compare two sources side by side"
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _draw() -> void:
	var w := size.x
	var h := size.y - 26.0
	# A low stand holding two sheets side by side.
	var base := Rect2(w * 0.12, h * 0.8, w * 0.76, h * 0.14)
	draw_rect(base, WOOD)
	var sheet_size := Vector2(w * 0.34, h * 0.62)
	for i in 2:
		var at := Vector2(w * (0.14 + 0.38 * i), h * 0.16)
		var sheet := Rect2(at, sheet_size)
		draw_rect(sheet, PAPER)
		draw_rect(sheet, RULE, false, 1.5)
		for line in 4:
			var y := sheet.position.y + sheet.size.y * (0.2 + 0.18 * line)
			draw_line(Vector2(sheet.position.x + 5, y), Vector2(sheet.end.x - 5, y), RULE, 1.0)
		draw_line(Vector2(at.x + sheet_size.x / 2.0, sheet.end.y), Vector2(at.x + sheet_size.x / 2.0, base.position.y), WOOD, 3.0)
	draw_rect(base, WOOD.darkened(0.3), false, 2.0)
	if is_hovered() or has_focus(true):
		draw_rect(Rect2(1, 1, w - 2, size.y - 2), Color(1.0, 0.85, 0.35), false, 3.0)
