class_name AccessState
extends RefCounted
## What the player can legitimately know, and where things are now: a stand-in for the
## game's progress (available resources, found drawers, unread items), the post (parcels
## delivered but not yet opened, Build 014) and the desk arrangement (Build 012).
##
## The catalogue only reads this. The only methods that change it are the explicit
## room actions (take_to_desk, put_back) and the demonstration's arrivals, never
## anything a catalogue drawer or card does.

signal changed

var available: Array[StringName] = []
var drawers_found: Array[StringName] = []
## Each {"id", "label", "opened": bool, "contents": [ids]}.
var parcels: Array[Dictionary] = []
var on_desk: Array[StringName] = []
var unread: Array[StringName] = []
## Demonstration only: steps that make more of the library accessible.
var demo_steps: Array[Dictionary] = []
var errors: PackedStringArray = []


static func from_data(d: Dictionary) -> AccessState:
	var s := AccessState.new()
	s.available = _ids(d.get("available", []))
	s.drawers_found = _ids(d.get("drawers_found", []))
	s.on_desk = _ids(d.get("on_desk", []))
	s.unread = _ids(d.get("unread", []))
	for p: Variant in d.get("parcels", []):
		if p is Dictionary:
			var parcel: Dictionary = (p as Dictionary).duplicate(true)
			parcel["contents"] = _ids(parcel.get("contents", []))
			parcel["opened"] = bool(parcel.get("opened", false))
			s.parcels.append(parcel)
	for step: Variant in d.get("demo_steps", []):
		if step is Dictionary:
			s.demo_steps.append((step as Dictionary).duplicate(true))
	return s


static func load_file(path: String) -> AccessState:
	var json := JSON.new()
	if not FileAccess.file_exists(path) or json.parse(FileAccess.get_file_as_string(path)) != OK:
		var s := AccessState.new()
		s.errors.append("%s: could not be read." % path)
		return s
	return from_data(json.data)


static func _ids(raw: Variant) -> Array[StringName]:
	var out: Array[StringName] = []
	if raw is Array:
		for v: Variant in raw:
			var id := StringName(str(v))
			if not out.has(id):
				out.append(id)
	return out


## A deterministic picture of the whole state, for checking that browsing changed nothing.
func snapshot() -> String:
	return JSON.stringify({"available": available, "drawers_found": drawers_found,
		"parcels": parcels, "on_desk": on_desk, "unread": unread, "demo_steps": demo_steps}, "", true)


## Whether the player can legitimately know of this resource, so it may have a card.
## It must be available, not still inside an unopened parcel, and, if kept in a desk
## drawer, that drawer must have been found.
func is_known(rec: Collection.Record) -> bool:
	if not available.has(rec.id):
		return false
	if in_unopened_parcel(rec.id):
		return false
	if rec.storage == "desk_drawer" and not drawers_found.has(rec.drawer):
		return false
	return true


func in_unopened_parcel(id: StringName) -> bool:
	for parcel in parcels:
		if not parcel["opened"] and (parcel["contents"] as Array).has(id):
			return true
	return false


func is_on_desk(id: StringName) -> bool:
	return on_desk.has(id)


# --- Room actions (not the catalogue's) -----------------------------------------------

## Takes a resource from its home to the desk. Returns false when it is already there
## or not known.
func take_to_desk(rec: Collection.Record) -> bool:
	if not is_known(rec) or on_desk.has(rec.id):
		return false
	on_desk.append(rec.id)
	changed.emit()
	return true


func put_back(rec: Collection.Record) -> bool:
	if not on_desk.has(rec.id):
		return false
	on_desk.erase(rec.id)
	changed.emit()
	return true


# --- Demonstration arrivals ----------------------------------------------------------

func open_parcel(parcel_id: String) -> bool:
	for parcel in parcels:
		if parcel["id"] == parcel_id and not parcel["opened"]:
			parcel["opened"] = true
			for id: StringName in parcel["contents"]:
				if not unread.has(id):
					unread.append(id)
			changed.emit()
			return true
	return false


## Applies a demonstration step: a drawer found and/or items arriving at their home.
func apply_step(index: int) -> bool:
	if index < 0 or index >= demo_steps.size() or demo_steps[index].get("done", false):
		return false
	var step := demo_steps[index]
	step["done"] = true
	if step.has("drawer"):
		var d := StringName(str(step["drawer"]))
		if not drawers_found.has(d):
			drawers_found.append(d)
	for v: Variant in step.get("items", []):
		var id := StringName(str(v))
		if not available.has(id):
			available.append(id)
		if not unread.has(id):
			unread.append(id)
	changed.emit()
	return true
