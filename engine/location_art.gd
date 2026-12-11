class_name LocationArt
extends RefCounted
## The binding of artwork to the atlas's viewpoints and features (Build 016), kept in
## its own file so that domain rules (what is where, what can be learned, when a place
## can be visited) never depend on pictures. A viewpoint is drawn from an image when
## one is bound, and otherwise by the procedural placeholder painter in the named
## style and colours; a feature may name a colour for its placeholder. Replacing the
## placeholders with painted scenes changes only this file.
##
## Format: {"schema_version": 1, "id": "art_…", "viewpoints": {vp_id: {"style": …,
## "wall": "#rrggbb", "ground": "#rrggbb", "accent": "#rrggbb", "image": null | res path}},
## "features": {feat_id: {"color": "#rrggbb"}}, "provenance": {…}}.

const STYLES: PackedStringArray = ["interior", "hall", "outdoor"]


class Binding:
	extends RefCounted
	var style := "interior"
	var wall := Color(0.55, 0.5, 0.42)
	var ground := Color(0.35, 0.28, 0.2)
	var accent := Color(0.7, 0.6, 0.35)
	var image: Texture2D


var id: StringName
var viewpoints: Dictionary[StringName, Binding] = {}
var feature_colors: Dictionary[StringName, Color] = {}
var errors: PackedStringArray = []


func binding(viewpoint_id: StringName) -> Binding:
	return viewpoints.get(viewpoint_id, Binding.new())


func feature_color(feature_id: StringName, fallback: Color) -> Color:
	return feature_colors.get(feature_id, fallback)


static func load_file(path: String, atlas: AtlasLoader.Result) -> LocationArt:
	var art := LocationArt.new()
	var own: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(path, own, "Art binding")
	if data == null:
		art.errors = own
		return art
	ContentChecks.check_schema_version(data, own)
	ContentChecks.check_known_keys(data, ["schema_version", "id", "viewpoints", "features", "provenance"], "", own)
	if ContentChecks.check_id(data.get("id"), "art", "id", own):
		art.id = StringName(data["id"])
	var known_views: Dictionary[StringName, bool] = {}
	var known_features: Dictionary[StringName, bool] = {}
	for place in atlas.locations:
		for view in place.viewpoints:
			known_views[view.id] = true
			for item in view.features:
				known_features[item.id] = true
	var views: Variant = data.get("viewpoints")
	if not views is Dictionary:
		own.append("viewpoints must be an object of viewpoint IDs to bindings.")
		views = {}
	for key: Variant in views:
		var view_id := StringName(str(key))
		if not known_views.has(view_id):
			own.append("viewpoints.%s: not a viewpoint of the atlas." % key)
			continue
		var raw: Variant = views[key]
		if not raw is Dictionary:
			own.append("viewpoints.%s must be an object." % key)
			continue
		ContentChecks.check_known_keys(raw, ["style", "wall", "ground", "accent", "image"], "viewpoints.%s." % key, own)
		var made := Binding.new()
		if not STYLES.has(str(raw.get("style"))):
			own.append("viewpoints.%s.style must be one of %s." % [key, ", ".join(STYLES)])
		else:
			made.style = raw["style"]
		for part in ["wall", "ground", "accent"]:
			if raw.has(part):
				if raw[part] is String and Color.html_is_valid(raw[part]):
					made.set(part, Color.html(raw[part]))
				else:
					own.append("viewpoints.%s.%s must be a #rrggbb colour." % [key, part])
		if ContentChecks.check_asset(raw.get("image"), "viewpoints.%s.image" % key, own, "Texture2D"):
			made.image = load(raw["image"])
		art.viewpoints[view_id] = made
	for view_id: StringName in known_views:
		if not art.viewpoints.has(view_id):
			own.append("viewpoint %s has no art binding (bind a placeholder style at least)." % view_id)
	var features: Variant = data.get("features", {})
	if not features is Dictionary:
		own.append("features must be an object.")
		features = {}
	for key: Variant in features:
		var raw: Variant = features[key]
		if not known_features.has(StringName(str(key))):
			own.append("features.%s: not a feature of the atlas." % key)
		elif not (raw is Dictionary and raw.get("color") is String and Color.html_is_valid(raw["color"])):
			own.append("features.%s must be {\"color\": \"#rrggbb\"}." % key)
		else:
			art.feature_colors[StringName(str(key))] = Color.html(raw["color"])
	art.errors = ContentChecks.prefixed(path, own)
	return art
