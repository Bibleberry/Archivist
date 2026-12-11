class_name WeatherProfile
extends RefCounted
## What a content author supplies for one fixed view: its kind, the window opening and
## its mask, optional painted plates per condition, how strongly each runtime layer is
## shown here, and where its hotspots are. Loaded from JSON. Anything missing or wrong
## is reported in `errors` (the profile cannot be used) or `warnings` (it is used, with
## a stated fallback), so an author sees exactly what the runtime substituted.
##
## Coordinates are in the view's design space, DESIGN_SIZE (1280 × 800).

const DESIGN_SIZE := Vector2(1280, 800)
const KINDS: Array[StringName] = [&"interior", &"exterior"]
## Runtime layers an author can scale (0 hides it in this view, up to 1.5).
const LAYERS: Array[StringName] = [&"rain", &"clouds", &"mist", &"droplets", &"foliage", &"spill"]

var path := ""
var id := ""
var kind: StringName = &"interior"
var test_material := false
## Interior only: the glass opening, the mask that shapes it, mullion counts.
var window_rect := Rect2()
var mask_path := ""
var mask: Texture2D
var mullions := Vector2i(1, 2)
## condition -> Texture2D: authored replacement imagery for what is seen outside.
var plates: Dictionary = {}
## Runtime layers a plate already paints, so they are not drawn again over it.
var plate_suppresses: Array[StringName] = []
var layer_scale: Dictionary = {}
var rain_density := 160
var seed_value := 1
## Array of {id, label, rect: Rect2}.
var hotspots: Array[Dictionary] = []
var errors := PackedStringArray()
var warnings := PackedStringArray()
## Every asset path named, and whether it was found: for the diagnostics panel.
var assets: Array[Dictionary] = []


func ok() -> bool:
	return errors.is_empty()


func scale_of(layer: StringName) -> float:
	return float(layer_scale.get(layer, 1.0))


func plate_for(condition: StringName) -> Texture2D:
	return plates.get(condition)


func summary() -> String:
	var parts := PackedStringArray()
	for e in errors:
		parts.append("error: " + e)
	for w in warnings:
		parts.append("warning: " + w)
	return "; ".join(parts) if not parts.is_empty() else "ok"


static func load_file(file_path: String) -> WeatherProfile:
	var p := WeatherProfile.new()
	p.path = file_path
	if not FileAccess.file_exists(file_path):
		p.errors.append("profile not found: %s" % file_path)
		return p
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file_path))
	if not parsed is Dictionary:
		p.errors.append("profile is not a JSON object: %s" % file_path)
		return p
	p._read(parsed)
	return p


## A profile that needs no files: what the lab falls back to if a profile is unusable.
static func builtin(p_kind: StringName) -> WeatherProfile:
	var p := WeatherProfile.new()
	p.path = "(built in)"
	p.id = "builtin_" + String(p_kind)
	p.kind = p_kind
	p.test_material = true
	if p_kind == &"interior":
		p.window_rect = Rect2(760, 110, 340, 430)
	return p


func _read(d: Dictionary) -> void:
	id = str(d.get("id", ""))
	if id.is_empty():
		errors.append("missing id")
	kind = StringName(str(d.get("kind", "")))
	if not KINDS.has(kind):
		errors.append("kind must be interior or exterior, not '%s'" % kind)
	test_material = bool(d.get("test_material", false))
	if not test_material:
		warnings.append("not marked test_material: this lab only shows synthetic material")
	seed_value = int(d.get("seed", 1))
	rain_density = clampi(int(d.get("rain_density", 160)), 0, 2000)

	if kind == &"interior":
		var w: Variant = d.get("window")
		if not w is Dictionary:
			errors.append("an interior needs a window")
		else:
			var r := _rect(w.get("rect"), "window.rect")
			if r.size.x < 32 or r.size.y < 32:
				errors.append("window.rect is too small or missing")
			elif not Rect2(Vector2.ZERO, DESIGN_SIZE).encloses(r):
				errors.append("window.rect lies outside the view")
			window_rect = r
			var m: Array = w.get("mullions", [1, 2])
			mullions = Vector2i(clampi(int(m[0]), 0, 6), clampi(int(m[1]), 0, 8)) if m.size() == 2 else Vector2i(1, 2)
			mask_path = str(w.get("mask", ""))
			if mask_path.is_empty():
				warnings.append("no window mask: the built-in arched opening is used")
			else:
				mask = _texture(mask_path, "window mask")
				if mask == null:
					warnings.append("window mask missing: %s; the built-in arched opening is used" % mask_path)

	var pl: Variant = d.get("plates", {})
	if pl is Dictionary:
		for c: String in pl:
			if not WeatherState.CONDITIONS.has(StringName(c)):
				warnings.append("plate for unknown condition '%s' ignored" % c)
				continue
			var tex := _texture(str(pl[c]), "plate " + c)
			if tex == null:
				warnings.append("plate for %s missing: %s; layered effects are used" % [c, pl[c]])
			else:
				plates[StringName(c)] = tex
	for s: Variant in d.get("plate_suppresses", []):
		if LAYERS.has(StringName(str(s))):
			plate_suppresses.append(StringName(str(s)))
		else:
			warnings.append("plate_suppresses names unknown layer '%s'" % s)

	var ls: Variant = d.get("layers", {})
	if ls is Dictionary:
		for k: String in ls:
			if not LAYERS.has(StringName(k)):
				warnings.append("unknown layer '%s' ignored" % k)
				continue
			layer_scale[StringName(k)] = clampf(float(ls[k]), 0.0, 1.5)

	var seen := {}
	for h: Variant in d.get("hotspots", []):
		if not h is Dictionary:
			errors.append("hotspot is not an object")
			continue
		var hid := str(h.get("id", ""))
		var r := _rect(h.get("rect"), "hotspot " + hid)
		if hid.is_empty() or seen.has(hid):
			errors.append("hotspot id missing or repeated: '%s'" % hid)
			continue
		if r.size.x < 44 or r.size.y < 44:
			warnings.append("hotspot %s is smaller than a 44-unit touch target" % hid)
		seen[hid] = true
		hotspots.append({"id": hid, "label": str(h.get("label", hid)), "rect": r})


func _rect(v: Variant, what: String) -> Rect2:
	if v is Array and v.size() == 4:
		return Rect2(float(v[0]), float(v[1]), float(v[2]), float(v[3]))
	errors.append("%s must be [x, y, width, height]" % what)
	return Rect2()


## Loads an imported texture, or a plain image file an author has just dropped in.
func _texture(asset_path: String, what: String) -> Texture2D:
	var tex: Texture2D = null
	if ResourceLoader.exists(asset_path):
		tex = load(asset_path) as Texture2D
	elif FileAccess.file_exists(asset_path):
		var img := Image.load_from_file(asset_path)
		if img != null and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	assets.append({"what": what, "path": asset_path, "found": tex != null,
		"size": Vector2i(tex.get_size()) if tex != null else Vector2i.ZERO})
	return tex
