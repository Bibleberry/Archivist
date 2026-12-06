class_name CharacterPortrait
extends Control
## A person's portrait, drawn from their character definition, wherever the office
## shows who someone is: the doorway, the visitor chooser, the telephone directory
## and the research notebook. One definition, one look: an authored portrait texture
## (`portraits.neutral`) when there is one, otherwise the placeholder bust drawn from
## their appearance (FigurePainter), with initials for a character who has none.
## Purely visual: it takes no input.

const FRAME := Color(0.3, 0.2, 0.11)

var character: CharacterData
var _texture: Texture2D


func _init(person: CharacterData = null, minimum := Vector2(96, 112)) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = minimum
	set_character(person)


func set_character(person: CharacterData) -> void:
	character = person
	var path := person.portrait() if person else ""
	_texture = load(path) as Texture2D if not path.is_empty() else null
	queue_redraw()


## Whose portrait this is (&"" when empty).
func character_id() -> StringName:
	return character.id if character else &""


func _draw() -> void:
	var inner := Rect2(Vector2(3, 3), size - Vector2(6, 6))
	draw_rect(Rect2(Vector2.ZERO, size), FRAME)
	if character == null:
		draw_rect(inner, Color(0.45, 0.4, 0.34))
	elif _texture:
		draw_texture_rect(_texture, inner, false)
	else:
		FigurePainter.draw_portrait(self, inner, character.appearance, character.initials())
