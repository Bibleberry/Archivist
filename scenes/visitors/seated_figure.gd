class_name SeatedFigure
extends Control
## Placeholder art for a visitor seated across the desk: a chair back, a figure's
## shoulders and head (the initials sit on the head), and the near edge of the desk
## in front. Drawn, not an asset; final portraits are future work.


func _draw() -> void:
	var w := size.x
	var h := size.y
	# The initials label is centred on this control, so the head is too.
	var head := Vector2(w * 0.5, h * 0.5)
	var radius := minf(w, h) * 0.25
	# Chair back behind the figure.
	draw_rect(Rect2(w * 0.24, h * 0.06, w * 0.52, h * 0.8), Color(0.33, 0.2, 0.11))
	draw_rect(Rect2(w * 0.29, h * 0.11, w * 0.42, h * 0.7), Color(0.42, 0.27, 0.15))
	# Shoulders and coat.
	draw_colored_polygon(PackedVector2Array([
		Vector2(w * 0.16, h * 0.92), Vector2(w * 0.3, h * 0.7), Vector2(w * 0.7, h * 0.7), Vector2(w * 0.84, h * 0.92),
	]), Color(0.3, 0.33, 0.4))
	draw_circle(head, radius, Color(0.86, 0.74, 0.6))
	# The near edge of the desk, between the intern and the visitor.
	draw_rect(Rect2(0, h * 0.86, w, h * 0.14), Color(0.36, 0.23, 0.13))
	draw_line(Vector2(0, h * 0.86), Vector2(w, h * 0.86), Color(0.5, 0.34, 0.2), 2.0)
