class_name TownArt
extends RefCounted
## Artwork for the town plan, kept apart from what is known about places (TownMap) and
## from the player's marks (TownKnowledge). Either an imported image (`image`) or the
## procedural placeholder drawn from these features by TownMapCanvas. Landmarks and
## streets are part of the artwork: always visible, never interactive destinations.

class Feature:
	extends RefCounted
	var id: StringName
	var label: String
	var points: PackedVector2Array = []
	var width := 0.01
	var shape: StringName = &""


var id: StringName
var aspect := Vector2(3, 2)
## res://assets/... Texture2D path, or empty for the procedural placeholder.
var image := ""
var water: Array[Feature] = []
var streets: Array[Feature] = []
var fences: Array[Feature] = []
var bridges: Array[Feature] = []
var landmarks: Array[Feature] = []


func all_features() -> Array[Feature]:
	var result: Array[Feature] = []
	for group: Array[Feature] in [water, streets, fences, bridges, landmarks]:
		result.append_array(group)
	return result
