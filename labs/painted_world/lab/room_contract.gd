class_name PwRoomContract
extends RefCounted
## The asset contract of a painted room: loads room/room.json (plus an optional
## replacement manifest), checks every file against it and reports diagnostics a person
## can act on. Nothing here draws; RoomView builds the picture from a loaded contract.
##
## Everything is read from disk at run time (Image.load_from_file), not through Godot's
## importer, so replacing a PNG and pressing Reload is the whole swap. See README.md.

const CONTRACT_VERSION := 1
const LAYER_ROLES := ["prop", "occluder"]
const LIGHT_GROUPS := ["room", "evidence", "self_lit"]
const HIT_MODES := ["alpha", "bounds", "none"]
const BLENDS := ["add", "mix"]

## Parsed room.json with replacements applied.
var data: Dictionary = {}
## [{level: "error"|"warning", where: String, message: String}]
var diagnostics: Array[Dictionary] = []
## res:// path -> Image, every image the contract names (loaded once).
var images: Dictionary = {}
## Replacements that were applied: key -> path.
var replaced: Dictionary = {}
var root_dir := "res://"


static func load_room(room_path: String, manifest_path: String = "") -> PwRoomContract:
	var c := PwRoomContract.new()
	c.root_dir = room_path.get_base_dir().get_base_dir() + "/"
	c._load(room_path, manifest_path)
	return c


func ok() -> bool:
	return error_count() == 0


func error_count() -> int:
	return diagnostics.filter(func(d: Dictionary) -> bool: return d.level == "error").size()


func report() -> String:
	var lines := PackedStringArray()
	for d in diagnostics:
		lines.append("%s  %s: %s" % [String(d.level).to_upper(), d.where, d.message])
	if replaced.size() > 0:
		lines.append("replaced %d asset(s): %s" % [replaced.size(), ", ".join(PackedStringArray(replaced.keys()))])
	lines.append("%d error(s), %d warning(s)" % [error_count(), diagnostics.size() - error_count()])
	return "\n".join(lines)


func image(rel: String) -> Image:
	return images.get(_abs(rel)) as Image


func canvas() -> Vector2:
	return _vec(data.get("canvas", [1920, 1080]))


func safe_rect() -> Rect2:
	var r: Array = data.get("safe_rect", [0, 0, 1920, 1080])
	return Rect2(r[0], r[1], r[2], r[3])


func conditions() -> Array:
	return data.get("conditions", [])


func view(view_id: String) -> Dictionary:
	return data.get("views", {}).get(view_id, {})


func view_ids() -> Array:
	return data.get("views", {}).keys()


## The plate for a condition, honouring a lamp-state specific plate when one is supplied
## ("night+lamp_off"): a replacement plate paints its light sources in, so every
## combination the player can reach needs its own plate.
func plate_path(view_id: String, condition: String, lamp_on: bool) -> String:
	var plates: Dictionary = view(view_id).get("plates", {})
	var specific := "%s+lamp_%s" % [condition, "on" if lamp_on else "off"]
	return plates.get(specific, plates.get(condition, ""))


func _abs(rel: String) -> String:
	return rel if rel.begins_with("res://") or rel.begins_with("user://") or rel.is_absolute_path() else root_dir + rel


static func _vec(a: Variant) -> Vector2:
	return Vector2(a[0], a[1]) if a is Array and a.size() == 2 else Vector2.ZERO


func _err(where: String, message: String) -> void:
	diagnostics.append({"level": "error", "where": where, "message": message})


func _warn(where: String, message: String) -> void:
	diagnostics.append({"level": "warning", "where": where, "message": message})


func _load(room_path: String, manifest_path: String) -> void:
	var text := FileAccess.get_file_as_string(room_path)
	if text.is_empty():
		_err(room_path, "cannot read the room file")
		return
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		_err(room_path, "not a JSON object (check commas and brackets)")
		return
	data = parsed
	if manifest_path != "":
		_apply_manifest(manifest_path)
	_validate()


## A replacement manifest maps asset keys to files, so new artwork can be tried without
## editing room.json:  "seated/plate/day", "seated/layer/lamp/off" (a variant),
## "seated/layer/letter" (a single-file layer), "seated/mask/lamp_pool",
## "character/visitor/seated" (a pose), "character/visitor/portrait".
func _apply_manifest(manifest_path: String) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not parsed is Dictionary or not parsed.get("replace") is Dictionary:
		_err(manifest_path, "a manifest is {\"replace\": {key: file}}")
		return
	for key: String in parsed.replace:
		var file: String = parsed.replace[key]
		var target := _manifest_target(key)
		if target.is_empty():
			_err(manifest_path, "unknown asset key '%s'" % key)
			continue
		target.dict[target.field] = file
		replaced[key] = file


func _manifest_target(key: String) -> Dictionary:
	var p := key.split("/")
	if p.size() >= 3 and p[0] == "character":
		var ch: Dictionary = data.get("characters", {}).get(p[1], {})
		if p[2] == "portrait" and ch.has("portrait"):
			return {"dict": ch.portrait, "field": "file"}
		if ch.get("poses", {}).has(p[2]):
			return {"dict": ch.poses[p[2]], "field": "file"}
		return {}
	var v := view(p[0])
	if v.is_empty() or p.size() < 3:
		return {}
	match p[1]:
		"plate":
			if v.get("plates", {}).has(p[2]):
				return {"dict": v.plates, "field": p[2]}
		"mask":
			for m: Dictionary in v.get("masks", []):
				if m.id == p[2]:
					return {"dict": m, "field": "file"}
		"layer":
			for l: Dictionary in v.get("layers", []):
				if l.id != p[2]:
					continue
				if p.size() == 4 and l.get("variants", {}).has(p[3]):
					return {"dict": l.variants[p[3]], "field": "file"}
				if p.size() == 3 and l.has("file"):
					return {"dict": l, "field": "file"}
				if p.size() == 3 and l.has("cutout"):
					return {"dict": l, "field": "cutout"}
	return {}


## Loads the file and checks its pixel size. Returns false (with a diagnostic) if wrong.
func _check_file(where: String, rel: String, size: Vector2) -> bool:
	if rel.is_empty():
		_err(where, "no file named")
		return false
	var path := _abs(rel)
	if not images.has(path):
		if not FileAccess.file_exists(path):
			_err(where, "file not found: %s" % rel)
			return false
		var img := Image.load_from_file(ProjectSettings.globalize_path(path) if path.begins_with("res://") or path.begins_with("user://") else path)
		if img == null or img.is_empty():
			_err(where, "not a readable image: %s" % rel)
			return false
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		images[path] = img
	var actual := Vector2(images[path].get_size())
	if size != Vector2.ZERO and actual != size:
		_err(where, "%s is %dx%d, the contract says %dx%d (resize the art or change the contract deliberately)" % [rel, actual.x, actual.y, size.x, size.y])
		return false
	return true


func _validate() -> void:
	if int(data.get("contract", 0)) != CONTRACT_VERSION:
		_err("room", "contract version %s, this lab reads %d" % [data.get("contract"), CONTRACT_VERSION])
	var cv := canvas()
	var conds := conditions()
	if conds.is_empty():
		_err("room", "no lighting conditions listed")
	var objects: Dictionary = data.get("objects", {})
	var lighting: Dictionary = data.get("lighting", {})
	for table in ["composite_tint", "prop_tint", "character_tint"]:
		for c in conds:
			if not lighting.get(table, {}).has(c):
				_err("lighting/" + table, "no value for condition '%s'" % c)
	var hit_objects := {}
	var route: Array = []
	for ch_id: String in data.get("characters", {}):
		var ch: Dictionary = data.characters[ch_id]
		route = ch.get("route", [])
		for pose_id: String in ch.get("poses", {}):
			var pose: Dictionary = ch.poses[pose_id]
			var where := "character/%s/%s" % [ch_id, pose_id]
			var sz := _vec(pose.get("size"))
			if _check_file(where, pose.get("file", ""), sz):
				var pv := _vec(pose.get("pivot"))
				if pv.x < 0 or pv.y < 0 or pv.x > sz.x or pv.y > sz.y:
					_err(where, "pivot %s lies outside the %dx%d image" % [pv, sz.x, sz.y])
		if ch.has("portrait"):
			_check_file("character/%s/portrait" % ch_id, ch.portrait.get("file", ""), _vec(ch.portrait.get("size")))
		for rest in ch.get("rest_pose", {}).values():
			if not ch.get("poses", {}).has(rest):
				_err("character/" + ch_id, "rest pose '%s' is not supplied" % rest)
	for view_id: String in view_ids():
		var v := view(view_id)
		var vw := "view " + view_id
		for c in conds:
			if not v.get("plates", {}).has(c):
				_err(vw + "/plate", "no plate for '%s'" % c)
		for key: String in v.get("plates", {}):
			_check_file("%s/plate/%s" % [vw, key], v.plates[key], cv)
		for m: Dictionary in v.get("masks", []):
			var where := "%s/mask/%s" % [vw, m.get("id", "?")]
			_check_file(where, m.get("file", ""), _vec(m.get("size")))
			if not m.get("blend", "add") in BLENDS:
				_err(where, "blend must be one of %s" % [BLENDS])
			for c in conds:
				if not m.get("strength", {}).has(c):
					_err(where, "no strength for '%s'" % c)
			if m.has("requires"):
				var req := String(m.requires).split(":")
				if req.size() != 2 or not objects.has(req[0]) or not req[1] in objects[req[0]].get("states", []):
					_err(where, "requires '%s' names no object state" % m.requires)
		var used_z := {}
		var slots: Dictionary = v.get("slots", {})
		for s in route:
			if not slots.has(s):
				_err(vw + "/slots", "route slot '%s' not declared (use null for off-picture)" % s)
		for s: String in slots:
			if slots[s] == null:
				if not v.get("slot_notes", {}).has(s):
					_warn("%s/slot/%s" % [vw, s], "off-picture without a slot_notes explanation")
				continue
			var anchor := _vec(slots[s].get("anchor"))
			if not Rect2(Vector2.ZERO, cv).has_point(anchor):
				_err("%s/slot/%s" % [vw, s], "anchor %s outside the canvas" % anchor)
			_claim_z(used_z, int(slots[s].get("z", 0)), "%s/slot/%s" % [vw, s], vw)
		var ids := {}
		for l: Dictionary in v.get("layers", []):
			var lid: String = l.get("id", "")
			var where := "%s/layer/%s" % [vw, lid]
			if lid.is_empty() or ids.has(lid):
				_err(where, "layer ids must be present and unique in a view")
			ids[lid] = true
			_claim_z(used_z, int(l.get("z", 0)), where, vw)
			if l.get("role", "prop") not in LAYER_ROLES:
				_err(where, "role must be one of %s" % [LAYER_ROLES])
			if l.get("light", "room") not in LIGHT_GROUPS:
				_err(where, "light must be one of %s" % [LIGHT_GROUPS])
			var hit: String = l.get("hit", "none")
			if hit not in HIT_MODES:
				_err(where, "hit must be one of %s" % [HIT_MODES])
			var obj_id: String = l.get("object", "")
			if obj_id != "" and not objects.has(obj_id):
				_err(where, "object '%s' is not in the objects table" % obj_id)
				continue
			var frames: Array = []  # [where, file, size, position]
			if l.has("variants"):
				if obj_id == "":
					_err(where, "variants need an object whose states select them")
				else:
					for st in objects[obj_id].get("states", []):
						if not l.variants.has(st):
							_err(where, "no variant for state '%s'" % st)
				for vk: String in l.variants:
					var vd: Dictionary = l.variants[vk]
					frames.append([where + "/" + vk, vd.get("file", ""), _vec(vd.get("size", l.get("size"))), _vec(vd.get("position", l.get("position")))])
			elif l.has("cutout"):
				frames.append([where, l.cutout, _vec(l.get("size")), _vec(l.get("position"))])
			else:
				frames.append([where, l.get("file", ""), _vec(l.get("size")), _vec(l.get("position"))])
			for f in frames:
				if _check_file(f[0], f[1], f[2]):
					var bounds := Rect2(f[3], f[2])
					if not Rect2(Vector2.ZERO, cv).intersects(bounds):
						_err(f[0], "lies wholly outside the canvas at %s" % [f[3]])
					elif hit != "none" and not safe_rect().encloses(bounds):
						_warn(f[0], "interactive art reaches outside the safe rect %s; it may be cropped on 4:3 screens" % [safe_rect()])
			if hit != "none":
				if obj_id == "" or objects[obj_id].get("action", "none") == "none":
					_warn(where, "has a hit region but its object does nothing")
				else:
					hit_objects[obj_id] = true
			for s in l.get("occludes", []):
				if not slots.has(s):
					_err(where, "occludes unknown slot '%s'" % s)
				elif slots[s] != null and int(l.get("z", 0)) <= int(slots[s].get("z", 0)):
					_err(where, "is meant to hide slot '%s' but its z %d is not above the slot's %d" % [s, l.get("z", 0), slots[s].z])
	for obj_id: String in objects:
		if objects[obj_id].get("action", "none") != "none" and not hit_objects.has(obj_id):
			_err("object/" + obj_id, "has an action but no hit region in any view")


func _claim_z(used: Dictionary, z: int, where: String, vw: String) -> void:
	if used.has(z):
		_err(where, "z %d already used by %s in %s; ties make order depend on file order" % [z, used[z], vw])
	used[z] = where
