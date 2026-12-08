class_name SpecimenCabinet
extends Button
## A glass-fronted specimen cabinet on a stand against the right wall (Build 011; a
## provisional placement): where
## photographs, illustrations and objects are kept when they are not on the desk, and
## where new ones are put when they arrive. Pressing it asks the office to open the
## cabinet close-up. It shows how many things lie in it and marks any that have not
## been looked at yet; it never says what they are. Drawn, not an asset (provisional).

const WOOD := Color(0.36, 0.23, 0.13)
const GLASS := Color(0.62, 0.72, 0.7, 0.35)
const FELT := Color(0.2, 0.26, 0.22)

var item_count := 0
var new_count := 0
var _badge: Label


func _ready() -> void:
	custom_minimum_size = Vector2(100, 110)
	var plain := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(state, plain)
	var caption := Label.new()
	caption.text = "Specimens"
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.add_theme_font_size_override("font_size", 16)
	caption.add_theme_color_override("font_color", Color(0.95, 0.86, 0.66))
	caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_top = -24
	caption.offset_bottom = -2
	add_child(caption)
	_badge = NewTag.make()
	_badge.name = "NewBadge"
	add_child(_badge)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	set_counts(0, 0)


## `items`: lying in the cabinet; `new`: arrived later and never looked at, wherever
## they lie.
func set_counts(items: int, new: int) -> void:
	item_count = items
	new_count = new
	_badge.text = "New"
	_badge.visible = new > 0
	accessibility_name = "Specimen cabinet: %s%s. Press to look inside." % [
		"empty" if items == 0 else ("one thing" if items == 1 else "%d things" % items),
		"; something new" if new > 0 else ""]
	queue_redraw()


func badge_text() -> String:
	return _badge.text if _badge.visible else ""


func _draw() -> void:
	var w := size.x
	var h := size.y - 26.0
	var body := Rect2(w * 0.1, h * 0.08, w * 0.8, h * 0.9)
	draw_rect(body, WOOD)
	# Two glazed shelves, with something small on each when the cabinet holds it.
	var inset := 6.0
	for shelf in 2:
		var pane := Rect2(body.position.x + inset, body.position.y + inset + shelf * (body.size.y / 2.0),
			body.size.x - inset * 2.0, body.size.y / 2.0 - inset * 1.5)
		draw_rect(pane, FELT)
		var shown := clampi(item_count - shelf * 2, 0, 2)
		for i in shown:
			var spot := pane.position + Vector2(pane.size.x * (0.3 + 0.4 * i), pane.size.y * 0.6)
			draw_circle(spot, minf(pane.size.x, pane.size.y) * 0.16, Color(0.78, 0.68, 0.5))
		draw_rect(pane, GLASS)
		draw_line(pane.position + Vector2(4, 4), pane.position + Vector2(pane.size.x * 0.4, pane.size.y - 4), Color(1, 1, 1, 0.25), 2.0)
	draw_rect(body, WOOD.darkened(0.3), false, 3.0)
	if is_hovered() or has_focus(true):
		draw_rect(Rect2(1, 1, w - 2, size.y - 2), Color(1.0, 0.85, 0.35), false, 3.0)
