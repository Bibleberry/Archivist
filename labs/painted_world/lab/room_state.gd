class_name PwRoomState
extends RefCounted
## Laboratory inputs and the room's shared state. One object, read by every RoomView,
## so a change made in one viewpoint (the lamp lit, the door open, the visitor seated)
## is what every other viewpoint shows. The condition here is a laboratory input only:
## it is not Build 013's day/night phase and is never saved.

signal changed

const TREATMENT_PLATES := &"plates"
const TREATMENT_COMPOSITE := &"composite"

var view := "seated"
var condition := "day"
var treatment: StringName = TREATMENT_PLATES
## object id -> current state
var objects: Dictionary = {}
## Visitor position along the character's route: 0 = first slot ... n-1 = last slot.
## -1 = not in the building.
var visitor_progress := -1.0


func _init(contract: PwRoomContract = null) -> void:
	if contract != null:
		reset(contract)


func reset(contract: PwRoomContract) -> void:
	objects.clear()
	for id: String in contract.data.get("objects", {}):
		var states: Array = contract.data.objects[id].get("states", [""])
		objects[id] = states[0]


func state_of(obj: String) -> String:
	return objects.get(obj, "")


func set_state(obj: String, st: String) -> void:
	if objects.get(obj) != st:
		objects[obj] = st
		changed.emit()


func lamp_on() -> bool:
	return state_of("lamp") == "on"


func set_view(v: String) -> void:
	view = v
	changed.emit()


func set_condition(c: String) -> void:
	condition = c
	changed.emit()


func set_treatment(t: StringName) -> void:
	treatment = t
	changed.emit()


func set_visitor(p: float) -> void:
	visitor_progress = p
	changed.emit()


func visitor_present() -> bool:
	return visitor_progress >= 0.0
