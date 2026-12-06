class_name MapPinMarker
extends Button
## A selectable location marker on a MapCanvas. The button is a generous square touch
## target centred on the pin's point; the marker and its always-visible label are
## drawn at that centre. Selection (the inspected place, a gold glow) and the
## place chosen for findings (a blue frame with a flag) are presentation state set
## by the canvas, drawn differently so the two are never confused.

const MARKER_RADIUS := 13.0
const CHOSEN_COLOUR := Color(0.12, 0.25, 0.6)

var pin_id: StringName
var selected := false:
	set(value):
		selected = value
		queue_redraw()
var chosen := false:
	set(value):
		chosen = value
		accessibility_name = "%s, location on the map%s" % [_label_text, ", chosen for findings" if chosen else ""]
		queue_redraw()
var _label_text := ""

@onready var _label: Label = %PinLabel


func _ready() -> void:
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func set_pin(pin: MapPin) -> void:
	pin_id = pin.id
	_label_text = pin.label
	_label.text = pin.label
	accessibility_name = "%s, location on the map" % pin.label


func _draw() -> void:
	var centre := size / 2.0
	var radius := MARKER_RADIUS + (3.0 if is_hovered() else 0.0)
	if chosen:
		var half := MARKER_RADIUS + 14.0
		draw_rect(Rect2(centre - Vector2(half, half), Vector2(half, half) * 2.0), CHOSEN_COLOUR, false, 4.0)
		var pole := centre + Vector2(half, -half)
		draw_line(pole, pole + Vector2(0, -18), CHOSEN_COLOUR, 3.0)
		draw_colored_polygon(PackedVector2Array([pole + Vector2(0, -18), pole + Vector2(14, -13), pole + Vector2(0, -8)]), CHOSEN_COLOUR)
	if selected:
		draw_circle(centre, radius + 9.0, Color(1.0, 0.85, 0.35, 0.55))
	draw_circle(centre, radius + 3.0, Color(0.15, 0.08, 0.04))
	draw_circle(centre, radius, Color(1.0, 0.8, 0.25) if selected else Color(0.66, 0.17, 0.12))
	draw_circle(centre, 4.0, Color(0.15, 0.08, 0.04))
