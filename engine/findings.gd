class_name Findings
extends RefCounted
## The player's unfinished research for one inquiry: pages deliberately collected
## (in the order they were added, for display) and the place proposed as the
## answer. Distinct from the map's last inspected pin. Plain data; GameSession
## decides what may be added.

var evidence: Array[StringName] = []
var map_id: StringName
var pin_id: StringName


func has_location() -> bool:
	return map_id != &"" and pin_id != &""


## {} or {"map_id", "pin_id"}: the shape of a schema §7 location answer.
func location() -> Dictionary:
	return {"map_id": map_id, "pin_id": pin_id} if has_location() else {}


func copy() -> Findings:
	var other := Findings.new()
	other.evidence = evidence.duplicate()
	other.map_id = map_id
	other.pin_id = pin_id
	return other
