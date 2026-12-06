class_name WallMap
extends Button
## The map hanging on the office wall. Pressing it opens the map view; it is fixed to
## the wall, so it never moves or gets covered by desk objects.

var map_id: StringName

@onready var _preview: TextureRect = %Preview
@onready var _title_label: Label = %MapTitle


func set_map(map: MapData, artwork: Texture2D) -> void:
	map_id = map.id
	_preview.texture = artwork
	_title_label.text = map.title
	accessibility_name = "Open the map: %s" % map.title
