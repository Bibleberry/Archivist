class_name AtlasLoader
extends RefCounted
## Loads the atlas (Build 016, docs/schema.md §12): the office as home, the authored
## destinations away from it, and the separate binding of their artwork.
##
## Checks, all reported together:
## - IDs: atlas_, loc_, vp_, feat_ and disc_ prefixes; locations, viewpoints, features
##   and discoveries unique across the whole atlas (a save names them alone);
## - every location file declares the ID the atlas expects, has at least one viewpoint
##   and an arrival viewpoint among them; every link names a viewpoint of the same
##   location, with at most one tab per side; every viewpoint can be reached from the
##   arrival viewpoint by links;
## - routes name the home or an atlas location, never the location itself; every
##   location has a route home, so the player can always get back to the office;
## - availability predicates use the library's vocabulary (Availability);
## - discoveries: effects limited to unlock_items and set_flags (the library loader
##   checks that the items exist and are not kept in a desk drawer);
## - art bindings: every viewpoint is bound to a known placeholder style or an
##   existing image; bindings for unknown viewpoints or features are errors.
## Bad entries are reported and left out; the rest of the atlas still loads.

const HOME_ID := &"loc_office"
const LOCATION_KEYS: PackedStringArray = ["schema_version", "id", "name", "summary", "availability",
	"arrival_viewpoint", "routes", "viewpoints", "provenance", "tags"]
const VIEWPOINT_KEYS: PackedStringArray = ["id", "name", "description", "links", "features"]
const FEATURE_KEYS: PackedStringArray = ["id", "kind", "label", "area", "person_name", "availability", "passages", "discovery", "encounter"]
const DISCOVERY_KEYS: PackedStringArray = ["id", "title", "note", "unlock_items", "set_flags"]
const LINK_KEYS: PackedStringArray = ["to", "label", "side"]


class Result:
	extends RefCounted
	var id: StringName
	var home_name := "The office"
	## Destinations reachable from the office, in authored (travel list) order.
	var home_routes: Array[StringName] = []
	var locations: Array[LocationData] = []
	var art: LocationArt
	var errors: PackedStringArray = []
	var source_path := ""

	func is_ok() -> bool:
		return errors.is_empty()

	func location(location_id: StringName) -> LocationData:
		for candidate in locations:
			if candidate.id == location_id:
				return candidate
		return null

	func is_known(location_id: StringName) -> bool:
		return location_id == HOME_ID or location(location_id) != null

	func name_of(location_id: StringName) -> String:
		if location_id == HOME_ID:
			return home_name
		var place := location(location_id)
		return place.name if place else String(location_id)

	## Routes onward from a place (the home's or a location's), in authored order.
	func routes_from(location_id: StringName) -> Array[StringName]:
		if location_id == HOME_ID:
			return home_routes
		var place := location(location_id)
		return place.routes if place else ([HOME_ID] as Array[StringName])

	## The location holding a feature, or null.
	func location_of_feature(feature_id: StringName) -> LocationData:
		for candidate in locations:
			if candidate.feature(feature_id):
				return candidate
		return null

	## The feature whose discovery this is, or null.
	func feature_of_discovery(discovery_id: StringName) -> LocationData.Feature:
		for place in locations:
			for view in place.viewpoints:
				for candidate in view.features:
					if candidate.discovery and candidate.discovery.id == discovery_id:
						return candidate
		return null

	func discovery(discovery_id: StringName) -> LocationData.Discovery:
		var holder := feature_of_discovery(discovery_id)
		return holder.discovery if holder else null

	func discoveries() -> Array[LocationData.Discovery]:
		var found: Array[LocationData.Discovery] = []
		for place in locations:
			for view in place.viewpoints:
				for candidate in view.features:
					if candidate.discovery:
						found.append(candidate.discovery)
		return found


static func load_file(path: String) -> Result:
	var result := Result.new()
	result.source_path = path
	var errors: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(path, errors, "Atlas")
	if data == null:
		result.errors = errors
		return result
	ContentChecks.check_schema_version(data, errors)
	ContentChecks.check_known_keys(data, ["schema_version", "id", "home", "locations", "art", "provenance", "tags"], "", errors)
	if ContentChecks.check_id(data.get("id"), "atlas", "id", errors):
		result.id = StringName(data["id"])
	var home: Variant = data.get("home")
	var raw_home_routes: Variant = null
	if not home is Dictionary or home.get("id") != String(HOME_ID):
		errors.append("home must be an object with id \"%s\" (the office)." % HOME_ID)
	else:
		ContentChecks.check_known_keys(home, ["id", "name", "routes"], "home.", errors)
		if ContentChecks.is_non_empty_string(home.get("name")):
			result.home_name = home["name"]
		raw_home_routes = home.get("routes")
	result.errors.append_array(ContentChecks.prefixed(path, errors))

	var entries: Variant = data.get("locations")
	if not entries is Array:
		result.errors.append("%s: locations must be an array of {\"id\", \"path\"} objects." % path)
		entries = []
	var seen_ids: Dictionary[StringName, String] = {HOME_ID: path}
	for entry: Variant in entries:
		var entry_errors: PackedStringArray = []
		if not (entry is Dictionary and ContentChecks.check_id(entry.get("id"), "loc", "locations entry id", entry_errors)
				and entry.get("path") is String and (entry["path"] as String).begins_with("res://") and (entry["path"] as String).ends_with(".json")):
			result.errors.append("%s: each locations entry must be {\"id\": \"loc_…\", \"path\": \"res://….json\"} (found %s)." % [path, ContentChecks.describe(entry)])
			continue
		var place := _load_location(entry["path"], result.errors)
		if place == null:
			continue
		if place.id != StringName(entry["id"]):
			result.errors.append("%s: the atlas expects %s at %s, but the file declares %s; it was not loaded." % [path, entry["id"], entry["path"], place.id])
			continue
		if not _claim_ids(place, seen_ids, result.errors):
			continue
		result.locations.append(place)

	# Routes, now that every location is known.
	var home_errors: PackedStringArray = []
	result.home_routes = _routes(raw_home_routes, HOME_ID, result, "home.routes", home_errors)
	result.errors.append_array(ContentChecks.prefixed(path, home_errors))
	for place in result.locations:
		var route_errors: PackedStringArray = []
		place.routes = _routes(place.get_meta("raw_routes"), place.id, result, "routes", route_errors)
		place.remove_meta("raw_routes")
		if not place.routes.has(HOME_ID):
			route_errors.append("routes must include \"%s\": every place needs a way back to the office." % HOME_ID)
		result.errors.append_array(ContentChecks.prefixed(place.source_path, route_errors))
	for place in result.locations:
		var reached := result.home_routes.has(place.id)
		for other in result.locations:
			reached = reached or other.routes.has(place.id)
		if not reached:
			result.errors.append("%s: no route leads to %s, so it can never be visited." % [place.source_path, place.id])

	var art_path: Variant = data.get("art")
	if not (art_path is String and (art_path as String).begins_with("res://")):
		result.errors.append("%s: art must name the res:// art binding file (placeholder art is bound there too)." % path)
	else:
		result.art = LocationArt.load_file(art_path, result)
		result.errors.append_array(result.art.errors)
	return result


## Records every ID of a place, refusing the place if any is already taken.
static func _claim_ids(place: LocationData, seen: Dictionary[StringName, String], errors: PackedStringArray) -> bool:
	var ids: Array[StringName] = [place.id]
	for view in place.viewpoints:
		ids.append(view.id)
		for candidate in view.features:
			ids.append(candidate.id)
			if candidate.discovery:
				ids.append(candidate.discovery.id)
	var clash := false
	for claimed in ids:
		if seen.has(claimed):
			errors.append("%s: %s is already used in %s; this location was not loaded." % [place.source_path, claimed, seen[claimed]])
			clash = true
	if clash:
		return false
	for claimed in ids:
		seen[claimed] = place.source_path
	return true


static func _routes(raw: Variant, from: StringName, atlas: Result, label: String, errors: PackedStringArray) -> Array[StringName]:
	var routes: Array[StringName] = []
	if not raw is Array:
		errors.append("%s must be an array of location IDs." % label)
		return routes
	for item: Variant in raw:
		if not ContentChecks.check_id(item, "loc", "%s entry" % label, errors):
			continue
		var to := StringName(item)
		if to == from:
			errors.append("%s: a place cannot lead to itself (%s)." % [label, to])
		elif not atlas.is_known(to):
			errors.append("%s: %s is not a location of this atlas." % [label, to])
		elif not routes.has(to):
			routes.append(to)
	return routes


static func _load_location(path: String, errors: PackedStringArray) -> LocationData:
	var own: PackedStringArray = []
	var data: Variant = ContentChecks.load_json_object(path, own, "Location")
	if data == null:
		errors.append_array(own)
		return null
	var place := LocationData.new()
	place.source_path = path
	ContentChecks.check_schema_version(data, own)
	ContentChecks.check_known_keys(data, LOCATION_KEYS, "", own)
	if ContentChecks.check_id(data.get("id"), "loc", "id", own):
		place.id = StringName(data["id"])
		if place.id == HOME_ID:
			own.append("%s is the office; it is the atlas's home, not a location file." % HOME_ID)
	if ContentChecks.is_non_empty_string(data.get("name")):
		place.name = data["name"]
	else:
		own.append("name must be a non-empty string.")
	if data.get("summary") is String:
		place.summary = data["summary"]
	if data.get("availability") != null:
		place.availability = Availability.parse(data["availability"], "availability", own)
	place.set_meta("raw_routes", data.get("routes"))
	var views: Variant = data.get("viewpoints")
	if not views is Array or (views as Array).is_empty():
		own.append("viewpoints must be a non-empty array.")
	else:
		for raw_view: Variant in views:
			var view := _viewpoint(raw_view, own)
			if view == null:
				continue
			if place.viewpoint(view.id):
				own.append("viewpoint %s appears twice." % view.id)
			else:
				place.viewpoints.append(view)
	if ContentChecks.check_id(data.get("arrival_viewpoint"), "vp", "arrival_viewpoint", own):
		place.arrival_viewpoint = StringName(data["arrival_viewpoint"])
		if place.viewpoint(place.arrival_viewpoint) == null:
			own.append("arrival_viewpoint %s is not one of this location's viewpoints." % place.arrival_viewpoint)
	for view in place.viewpoints:
		for link in view.links:
			if place.viewpoint(link.to) == null:
				own.append("%s: link to %s, which is not a viewpoint of this location (a journey elsewhere is a route, not a link)." % [view.id, link.to])
			elif link.to == view.id:
				own.append("%s links to itself." % view.id)
	if own.is_empty():
		var reached: Array[StringName] = [place.arrival_viewpoint]
		var index := 0
		while index < reached.size():
			for link in place.viewpoint(reached[index]).links:
				if not reached.has(link.to):
					reached.append(link.to)
			index += 1
		for view in place.viewpoints:
			if not reached.has(view.id):
				own.append("viewpoint %s cannot be reached from the arrival viewpoint." % view.id)
	if not own.is_empty():
		errors.append_array(ContentChecks.prefixed(path, own))
		return null
	return place


static func _viewpoint(raw: Variant, errors: PackedStringArray) -> LocationData.Viewpoint:
	if not raw is Dictionary:
		errors.append("each viewpoint must be an object.")
		return null
	var data: Dictionary = raw
	var count := errors.size()
	var view := LocationData.Viewpoint.new()
	ContentChecks.check_known_keys(data, VIEWPOINT_KEYS, "viewpoint.", errors)
	if not ContentChecks.check_id(data.get("id"), "vp", "viewpoint id", errors):
		return null
	view.id = StringName(data["id"])
	var label := String(view.id)
	if ContentChecks.is_non_empty_string(data.get("name")):
		view.name = data["name"]
	else:
		errors.append("%s: name must be a non-empty string." % label)
	if data.get("description") is String:
		view.description = data["description"]
	var sides: Dictionary[StringName, bool] = {}
	for raw_link: Variant in (data.get("links", []) if data.get("links", []) is Array else []):
		if not raw_link is Dictionary:
			errors.append("%s: each link must be an object." % label)
			continue
		ContentChecks.check_known_keys(raw_link, LINK_KEYS, "%s.link." % label, errors)
		var link := LocationData.Link.new()
		if not ContentChecks.check_id(raw_link.get("to"), "vp", "%s link.to" % label, errors):
			continue
		link.to = StringName(raw_link["to"])
		link.label = raw_link["label"] if ContentChecks.is_non_empty_string(raw_link.get("label")) else ""
		if link.label.is_empty():
			errors.append("%s: link to %s needs a label (where it leads)." % [label, link.to])
		link.side = StringName(raw_link.get("side", "right")) if raw_link.get("side", "right") is String else &""
		if not LocationData.SIDES.has(link.side):
			errors.append("%s: link side must be left, right or back." % label)
		elif sides.has(link.side):
			errors.append("%s: two links on the %s side." % [label, link.side])
		sides[link.side] = true
		view.links.append(link)
	var features: Variant = data.get("features", [])
	if not features is Array:
		errors.append("%s: features must be an array." % label)
	else:
		for raw_feature: Variant in features:
			var made := _feature(raw_feature, label, errors)
			if made == null:
				continue
			if view.feature(made.id):
				errors.append("%s: feature %s appears twice." % [label, made.id])
			else:
				view.features.append(made)
	return view if errors.size() == count else null


static func _feature(raw: Variant, at: String, errors: PackedStringArray) -> LocationData.Feature:
	if not raw is Dictionary:
		errors.append("%s: each feature must be an object." % at)
		return null
	var data: Dictionary = raw
	var count := errors.size()
	var made := LocationData.Feature.new()
	if not ContentChecks.check_id(data.get("id"), "feat", "%s feature id" % at, errors):
		return null
	made.id = StringName(data["id"])
	var label := "%s.%s" % [at, made.id]
	ContentChecks.check_known_keys(data, FEATURE_KEYS, label + ".", errors)
	made.kind = StringName(data.get("kind", "")) if data.get("kind") is String else &""
	if not LocationData.KINDS.has(made.kind):
		errors.append("%s: kind must be \"fixture\" or \"person\"." % label)
	if ContentChecks.is_non_empty_string(data.get("label")):
		made.label = data["label"]
	else:
		errors.append("%s: label must be a non-empty string." % label)
	if made.kind == LocationData.KIND_PERSON:
		if ContentChecks.is_non_empty_string(data.get("person_name")):
			made.person_name = data["person_name"]
		else:
			errors.append("%s: a person needs a person_name." % label)
	var area: Variant = data.get("area")
	if area is Array and (area as Array).size() == 4 and (area as Array).all(func(v: Variant) -> bool: return ContentChecks.is_number(v)):
		made.area = Rect2(float(area[0]), float(area[1]), float(area[2]), float(area[3]))
		if made.area.size.x <= 0.0 or made.area.size.y <= 0.0 or made.area.position.x < 0.0 or made.area.position.y < 0.0 \
				or made.area.end.x > 1.0 or made.area.end.y > 1.0:
			errors.append("%s: area must lie within the view (0–1) with a positive size." % label)
	else:
		errors.append("%s: area must be [x, y, width, height] in normalized view coordinates." % label)
	if data.get("availability") != null:
		made.availability = Availability.parse(data["availability"], label + ".availability", errors)
	if data.has("encounter"):
		if made.kind != LocationData.KIND_PERSON:
			errors.append("%s: only a person can be spoken with (encounter)." % label)
		elif ContentChecks.check_id(data["encounter"], "encounter", label + ".encounter", errors):
			made.encounter = StringName(data["encounter"])
	var passages: Variant = data.get("passages", [] if made.encounter != &"" else null)
	if made.encounter != &"" and passages is Array and (passages as Array).is_empty():
		pass
	elif not passages is Array or (passages as Array).is_empty():
		errors.append("%s: passages must be a non-empty array of {\"heading\", \"body\"} objects." % label)
	else:
		for passage: Variant in passages:
			if passage is Dictionary and ContentChecks.is_non_empty_string(passage.get("body")) \
					and (passage.get("heading") == null or passage.get("heading") is String):
				ContentChecks.check_known_keys(passage, ["heading", "body"], label + ".passage.", errors)
				made.passages.append({"heading": passage.get("heading", ""), "body": passage["body"]})
			else:
				errors.append("%s: each passage needs a body (and an optional heading)." % label)
	if data.get("discovery") != null:
		made.discovery = _discovery(data["discovery"], label, errors)
	return made if errors.size() == count else null


static func _discovery(raw: Variant, at: String, errors: PackedStringArray) -> LocationData.Discovery:
	if not raw is Dictionary:
		errors.append("%s: discovery must be an object." % at)
		return null
	var data: Dictionary = raw
	ContentChecks.check_known_keys(data, DISCOVERY_KEYS, at + ".discovery.", errors)
	var found := LocationData.Discovery.new()
	if ContentChecks.check_id(data.get("id"), "disc", "%s discovery id" % at, errors):
		found.id = StringName(data["id"])
	if ContentChecks.is_non_empty_string(data.get("title")):
		found.title = data["title"]
	else:
		errors.append("%s: discovery title must be a non-empty string." % at)
	if ContentChecks.is_non_empty_string(data.get("note")):
		found.note = data["note"]
	else:
		errors.append("%s: discovery note must be a non-empty string." % at)
	found.effects = Effects.parse(data, at + ".discovery", errors)
	if found.effects.is_empty():
		errors.append("%s: a discovery must unlock an item or set a flag, or it would change nothing." % at)
	return found
