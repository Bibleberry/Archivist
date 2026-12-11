class_name TownHost
extends RefCounted
## Bindings of the mock destination host used by the Build 020 demonstration: what each
## destination shows, which direction sources it hands over and which places are
## mentioned there by name. A stand-in for Build 016's real places, which would supply
## the same explicit facts (see docs/town_map.md, "Integration with #50").

class Stop:
	extends RefCounted
	var id: StringName
	var title: String
	var description: String
	## [{source: StringName, action: String}]
	var offers: Array[Dictionary] = []
	## [{place: StringName, line: String}]: names heard here, not locations.
	var mentions: Array[Dictionary] = []


var id: StringName
var home: Stop
var destinations: Array[Stop] = []


func destination(destination_id: StringName) -> Stop:
	if destination_id == TownMap.HOME_DESTINATION:
		return home
	for candidate in destinations:
		if candidate.id == destination_id:
			return candidate
	return null


func all_stops() -> Array[Stop]:
	var result: Array[Stop] = []
	if home:
		result.append(home)
	result.append_array(destinations)
	return result
