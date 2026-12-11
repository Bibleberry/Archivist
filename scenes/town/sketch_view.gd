class_name SketchView
extends Control
## Draws a map source's schematic sketch (TownMap.Source.sketch) in its own frame:
## rotated, unscaled and unregistered to the town plan, so the player has to match
## its features to the plan rather than copy a position.

var sketch: Dictionary = {}


func show_sketch(data: Dictionary) -> void:
	sketch = data
	custom_minimum_size = Vector2(0, 200)
	accessibility_name = _describe()
	queue_redraw()


func _describe() -> String:
	var parts: PackedStringArray = []
	for line: Dictionary in sketch.get("lines", []):
		parts.append(line["label"])
	var mark: Variant = sketch.get("mark")
	return "Sketch showing %s, with a mark labelled %s" % [", ".join(parts), mark.get("label", "") if mark is Dictionary else "nothing"]


func _draw() -> void:
	if sketch.is_empty():
		return
	var paper := Color(0.97, 0.95, 0.88)
	var pencil := Color(0.3, 0.3, 0.34)
	draw_rect(Rect2(Vector2.ZERO, size), paper)
	var side := minf(size.x, size.y) - 24.0
	var origin := size / 2.0
	var angle := deg_to_rad(float(sketch.get("rotation_degrees", 0.0)))
	var font := get_theme_default_font()
	var to_canvas := func(p: Vector2) -> Vector2:
		return origin + ((p - Vector2(0.5, 0.5)) * side).rotated(angle)
	for line: Dictionary in sketch.get("lines", []):
		var points := PackedVector2Array()
		for raw: Array in line["points"]:
			points.append(to_canvas.call(Vector2(raw[0], raw[1])))
		draw_polyline(points, pencil, 2.0, true)
		draw_string(font, points[points.size() - 1] + Vector2(4, -4), line["label"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pencil)
	var mark: Variant = sketch.get("mark")
	if mark is Dictionary:
		var at: Vector2 = to_canvas.call(Vector2(mark["x"], mark["y"]))
		draw_line(at + Vector2(-7, -7), at + Vector2(7, 7), Color(0.15, 0.15, 0.2), 3.0)
		draw_line(at + Vector2(-7, 7), at + Vector2(7, -7), Color(0.15, 0.15, 0.2), 3.0)
		draw_string(font, at + Vector2(9, 14), mark.get("label", ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pencil)
	draw_rect(Rect2(Vector2.ZERO, size), pencil, false, 1.5)
