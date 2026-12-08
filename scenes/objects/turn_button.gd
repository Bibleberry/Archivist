class_name TurnButton
extends Button
## A way to turn in the room (Build 011): a quarter turn to the left or right, or turning
## around. A modest placeholder tab at the edge of a view, outside the desktop, with an
## arrow and the name of where it leads, so it reads as a way to go rather than as an
## object in the room; pressed, tapped, or focused and Enter. It shows "New" when the wall
## it leads to holds something new, never what. Drawn, not an asset.

enum Way { LEFT, RIGHT, AROUND }

const PANEL := Color(0.08, 0.06, 0.05, 0.74)
const EDGE := Color(0.95, 0.86, 0.66, 0.55)
const INK := Color(0.97, 0.91, 0.78)
const HIGHLIGHT := Color(1.0, 0.85, 0.35)

@export var way: Way = Way.LEFT

## The facing this button leads to (OfficeRoom), set by whoever shows it.
var destination: StringName = OfficeRoom.DESK
var _caption: Label
var _badge: Label


func _ready() -> void:
	custom_minimum_size = Vector2(96, 96)
	var plain := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, plain)
	_caption = Label.new()
	_caption.name = "Caption"
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_caption.add_theme_font_size_override("font_size", 17)
	_caption.add_theme_color_override("font_color", INK)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_caption.offset_top = -34
	_caption.offset_bottom = -6
	add_child(_caption)
	_badge = NewTag.make()
	_badge.name = "NewBadge"
	_badge.visible = false
	add_child(_badge)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	set_destination(destination)


## Where pressing it leads, and whether something new waits there.
func set_destination(facing: StringName, has_new := false) -> void:
	destination = facing
	if _caption == null:
		return
	_caption.text = OfficeRoom.label_of(facing)
	_badge.visible = has_new
	var verb := "Back to" if facing == OfficeRoom.DESK else ("Turn around to" if way == Way.AROUND else "Turn to")
	accessibility_name = "%s %s%s" % [verb, OfficeRoom.name_of(facing), "; something new there" if has_new else ""]
	tooltip_text = ""
	queue_redraw()


func caption_text() -> String:
	return _caption.text


func badge_text() -> String:
	return _badge.text if _badge.visible else ""


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var panel := StyleBoxFlat.new()
	panel.bg_color = PANEL
	panel.set_corner_radius_all(8)
	panel.set_border_width_all(2)
	panel.border_color = HIGHLIGHT if is_hovered() or has_focus(true) else EDGE
	if has_focus(true):
		panel.set_border_width_all(3)
	draw_style_box(panel, rect)
	# The arrow, in the space above the caption.
	var room := Rect2(0, 6, size.x, maxf(size.y - 44.0, 16.0))
	var centre := room.get_center()
	var reach := minf(room.size.x, room.size.y) * 0.32
	match way:
		Way.LEFT:
			_chevron(centre, reach, -1.0)
		Way.RIGHT:
			_chevron(centre, reach, 1.0)
		Way.AROUND:
			# A U-turn: an arc over the top, ending in a head pointing down.
			draw_arc(centre + Vector2(0, reach * 0.25), reach * 0.75, PI, TAU, 24, INK, 5.0, true)
			var tip := centre + Vector2(reach * 0.75, reach * 0.25)
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-reach * 0.35, -2), tip + Vector2(reach * 0.35, -2),
				tip + Vector2(0, reach * 0.45)]), INK)


## A solid arrow pointing left (-1) or right (1).
func _chevron(centre: Vector2, reach: float, direction: float) -> void:
	var tip := centre + Vector2(reach * direction, 0)
	var back := centre - Vector2(reach * direction * 0.2, 0)
	draw_colored_polygon(PackedVector2Array([tip, back + Vector2(0, -reach * 0.75), back + Vector2(0, reach * 0.75)]), INK)
	draw_line(back, centre - Vector2(reach * direction, 0), INK, 6.0, true)
