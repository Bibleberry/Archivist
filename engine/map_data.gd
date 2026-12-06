class_name MapData
extends RefCounted
## A validated, read-only map parsed from authored JSON (see docs/schema.md §5).
## Pins are held in authored order.

## Editorial status for invented geography (provenance.editorial_status).
const SYNTHETIC_STATUS := "synthetic_demo"

var id: StringName
var title: String
## res://assets/... Texture2D path, or empty for placeholder art.
var artwork: String
## provenance.editorial_status, or empty when not given.
var editorial_status: String
## Accessible from the start (schema §8); absent means false.
var unlocked_by_default := false
var source_path: String
var pins: Array[MapPin] = []


func pin(pin_id: StringName) -> MapPin:
	for candidate in pins:
		if candidate.id == pin_id:
			return candidate
	return null


func is_synthetic() -> bool:
	return editorial_status == SYNTHETIC_STATUS
