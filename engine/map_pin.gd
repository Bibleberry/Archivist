class_name MapPin
extends RefCounted
## One selectable location on a map. Its ID is unique within its map; a map answer
## names both (see docs/schema.md §5). Coordinates are normalized to the map
## artwork (0..1 on each axis, origin top left), not latitude/longitude.

var id: StringName
var label: String
var region: String
var details: String
var coordinates: Vector2
