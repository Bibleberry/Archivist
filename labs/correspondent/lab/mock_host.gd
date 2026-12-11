extends RefCounted
## A stand-in for the game: it owns the day, the story flags, the drop box and saving.
## In production these belong to GameSession (days, Build 015 scheduling) and the
## Build 014 drop box; the correspondence only ever talks to them through this surface:
##   reach_checkpoint -> delivery requests -> drop box -> confirm_delivered
##   explicit opening -> open_reply -> flags and acknowledgements applied by the host.

const SAVE_VERSION := 1
const StateScript := preload("res://lab/correspondence_state.gd")

## Demonstration introductions: on these days the host learns of a new correspondent,
## as a visitor's card or a letterhead would tell the player in the game.
const INTRODUCTIONS := {2: ["demo_knows_harbour_office"]}

var day := 1
var flags := {}
## Reply resource ids in the drop box, sealed, oldest first. Never read automatically.
var drop_box: Array[String] = []
var opened_resources: Array[String] = []
var acknowledgements: Array[String] = []
var notices: Array[String] = []
var state
var save_path := ""


func _init(book, path: String = "") -> void:
	state = StateScript.new(book)
	save_path = path
	_apply_introductions()


func _apply_introductions() -> void:
	for d in INTRODUCTIONS:
		if d <= day:
			for f in INTRODUCTIONS[d]:
				flags[f] = true


## Ends the day: the next morning is the checkpoint that may bring replies.
func advance_day() -> Array[String]:
	day += 1
	_apply_introductions()
	return deliver_due()


## Accepts every delivery the correspondence asks for. Safe to call any number of times.
func deliver_due() -> Array[String]:
	var arrived: Array[String] = []
	for d in state.reach_checkpoint(day):
		if not d.resource in drop_box and not d.resource in opened_resources:
			drop_box.append(d.resource)
			arrived.append(d.sender)
		state.confirm_delivered(d.request)
	notices.clear()
	for s in arrived:
		notices.append("The post brought a reply from %s." % s)
	return arrived


func request_for_resource(resource: String) -> String:
	for r in state.book.requests:
		if r.reply.document.id == resource:
			return r.id
	return ""


## The player opens a sealed reply in the drop box. Returns what opened, or {}.
func open_from_drop_box(resource: String) -> Dictionary:
	if not resource in drop_box:
		return {}
	var result: Dictionary = state.open_reply(request_for_resource(resource))
	if result.is_empty():
		return {}
	drop_box.erase(resource)
	if not resource in opened_resources:
		opened_resources.append(resource)
	for f in result.set_flags:
		flags[f] = true
	if result.acknowledgement != "" and not result.acknowledgement in acknowledgements:
		acknowledgements.append(result.acknowledgement)
	return result


func read_again(resource: String) -> Dictionary:
	if not resource in opened_resources:
		return {}
	return state.open_reply(request_for_resource(resource))


func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"day": day,
		"flags": flags.duplicate(),
		"drop_box": drop_box.duplicate(),
		"opened": opened_resources.duplicate(),
		"acknowledgements": acknowledgements.duplicate(),
		"correspondence": state.to_dict(),
	}


func save() -> bool:
	if save_path == "":
		return false
	var tmp := save_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(save_path)) == OK


## Loads the save, or leaves everything as it is and returns the reason.
func load_save() -> String:
	if save_path == "" or not FileAccess.file_exists(save_path):
		return "no save"
	var data = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	return from_dict(data)


func from_dict(data) -> String:
	if not data is Dictionary or int(data.get("version", 0)) != SAVE_VERSION:
		return "unsupported save"
	var fresh = StateScript.new(state.book)
	var err: String = fresh.from_dict(data.get("correspondence"))
	if err != "":
		return err
	if int(data.get("day", 0)) < fresh.checkpoint:
		return "day is before the correspondence checkpoint"
	var known := {}
	for r in state.book.requests:
		known[r.reply.document.id] = true
	var box: Array[String] = []
	for res in data.get("drop_box", []):
		if not known.has(res):
			return "unknown reply %s in the drop box" % res
		box.append(res)
	var opened: Array[String] = []
	for res in data.get("opened", []):
		if not known.has(res):
			return "unknown opened reply %s" % res
		opened.append(res)
	state = fresh
	day = int(data.day)
	flags = (data.get("flags", {}) as Dictionary).duplicate()
	drop_box = box
	opened_resources = opened
	acknowledgements.assign(data.get("acknowledgements", []))
	_apply_introductions()
	# A delivery requested but never confirmed before the save is completed now, once.
	deliver_due()
	return ""
