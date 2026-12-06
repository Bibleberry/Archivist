class_name SeatedFigure
extends Control
## The visitor seated across the desk, as a layer of the office itself (not the desk
## and not the consultation panel): the same bust as their portrait, drawn at the
## size of someone sitting in the visitor's chair, head and shoulders in front of the
## window. The desk in front hides everything below the chair's seat.
##
## It shows whoever the office tells it to (`show_character`) and fades with
## `modulate`; nothing about it is saved or read by any rule.

var character: CharacterData


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func show_character(person: CharacterData) -> void:
	character = person
	visible = person != null
	queue_redraw()


func clear() -> void:
	show_character(null)


## Whose figure is in the chair (&"" when it is empty).
func character_id() -> StringName:
	return character.id if character and visible else &""


func _draw() -> void:
	if character == null:
		return
	var r := minf(size.y * 0.13, size.x * 0.16)
	var head := Vector2(size.x * 0.5, size.y * 0.32)
	FigurePainter.draw_bust(self, head, r, character.appearance, size.y + 4.0)
	if not character.appearance.authored:
		var font := ThemeDB.fallback_font
		var text := character.initials()
		var font_size := int(maxf(10.0, r * 0.7))
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, Vector2(head.x - width / 2.0, head.y + 2.6 * r), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			Color(0.95, 0.92, 0.85))
