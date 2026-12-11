class_name TownLoader
extends RefCounted
## Loads and validates the town plan (TownMap), its artwork (TownArt) and, optionally,
## the mock destination host's bindings (TownHost). Reports every problem at once,
## each prefixed with its file, as the other content loaders do.
##
## Checks: schema version, unknown keys, stable and unique IDs (places, sources, art
## features, host destinations), coordinates and regions within the plan, the home
## place, places known from the start, source-to-place bindings and policies, host
## bindings (every destination served, every offer a real source), missing artwork,
## and whether every place can ever be established (a fixpoint over who offers which
## source and what each source requires).

const MAP_KEYS: PackedStringArray = ["schema_version", "id", "title", "art", "home", "accept_radius_default", "places", "sources", "provenance", "tags"]
const PLACE_KEYS: PackedStringArray = ["id", "name", "known_from_start", "position", "accept", "destination", "availability", "closed_note", "heard_of_when"]
const SOURCE_KEYS: PackedStringArray = ["id", "kind", "title", "speaker", "text", "teaches", "policy", "requires_established", "sketch", "obtained_when"]
const ART_KEYS: PackedStringArray = ["schema_version", "id", "aspect", "image", "water", "streets", "fences", "bridges", "landmarks", "provenance"]
const FEATURE_KEYS: PackedStringArray = ["id", "label", "points", "width", "at", "shape"]
const HOST_KEYS: PackedStringArray = ["schema_version", "id", "notes", "home", "destinations"]
const STOP_KEYS: PackedStringArray = ["id", "title", "description", "offers", "mentions"]
const KINDS: Array[StringName] = [TownMap.KIND_SPOKEN, TownMap.KIND_MAP, TownMap.KIND_DOCUMENT]
const POLICIES: Array[StringName] = [TownMap.POLICY_DEDUCE, TownMap.POLICY_TRANSFER]
const MAX_RADIUS := 0.25


class Result:
	extends RefCounted
	var town: TownMap
	var host: TownHost
	var errors: PackedStringArray = []

	func ok() -> bool:
		return errors.is_empty() and town != null


## Loads a town plan and, when `host_path` is given, the host bindings it is used with.
static func load_files(map_path: String, host_path := "") -> Result:
	var result := Result.new()
	var errors: PackedStringArray = []
	var raw: Variant = ContentChecks.load_json_object(map_path, errors, "Town map")
	if raw == null:
		result.errors = errors
		return result
	var town := parse_map(raw, map_path, errors)
	var host: TownHost = null
	if not host_path.is_empty():
		var host_errors: PackedStringArray = []
		var raw_host: Variant = ContentChecks.load_json_object(host_path, host_errors, "Town host")
		if raw_host != null:
			host = parse_host(raw_host, host_errors)
		errors.append_array(ContentChecks.prefixed(host_path, host_errors) if raw_host != null else host_errors)
	if town != null:
		var cross: PackedStringArray = []
		if host != null:
			check_host_bindings(town, host, cross)
		check_reachability(town, host, cross)
		errors.append_array(ContentChecks.prefixed(map_path, cross))
	result.errors = errors
	if errors.is_empty():
		result.town = town
		result.host = host
	return result


## Parses a town plan object; `errors` receives messages prefixed with `path`. Loads
## the artwork file it names. Returns the map (possibly with problems reported).
static func parse_map(raw: Dictionary, path: String, out_errors: PackedStringArray) -> TownMap:
	var errors: PackedStringArray = []
	var town := TownMap.new()
	town.source_path = path
	ContentChecks.check_schema_version(raw, errors)
	ContentChecks.check_known_keys(raw, MAP_KEYS, "", errors)
	if ContentChecks.check_id(raw.get("id"), "townmap", "id", errors):
		town.id = StringName(raw["id"])
	if ContentChecks.is_non_empty_string(raw.get("title")):
		town.title = raw["title"]
	else:
		errors.append("title must be a non-empty string.")
	var provenance: Variant = raw.get("provenance")
	if provenance is Dictionary and (provenance as Dictionary).get("editorial_status") is String:
		town.editorial_status = provenance["editorial_status"]
	var default_radius := 0.04
	if raw.has("accept_radius_default"):
		if ContentChecks.is_number(raw["accept_radius_default"]) and float(raw["accept_radius_default"]) > 0.0 \
				and float(raw["accept_radius_default"]) <= MAX_RADIUS:
			default_radius = float(raw["accept_radius_default"])
		else:
			errors.append("accept_radius_default must be a number above 0 and at most %s." % MAX_RADIUS)
	# Artwork first: places are checked against its aspect.
	var art_path: Variant = raw.get("art")
	if not (art_path is String and (art_path as String).begins_with("res://")):
		errors.append("art must name a town artwork file (res://...).")
	else:
		var art_errors: PackedStringArray = []
		var raw_art: Variant = ContentChecks.load_json_object(art_path, art_errors, "Town artwork")
		if raw_art != null:
			town.art = parse_art(raw_art, art_errors)
			for message in art_errors:
				errors.append("%s: %s" % [art_path, message])
		else:
			errors.append_array(art_errors)
	_parse_places(raw.get("places"), town, default_radius, errors)
	_parse_sources(raw.get("sources"), town, errors)
	if ContentChecks.check_id(raw.get("home"), "loc", "home", errors):
		town.home = StringName(raw["home"])
		var home_place := town.place(town.home)
		if home_place == null:
			errors.append("home names %s, which is not a place on this map." % raw["home"])
		elif not home_place.known_from_start:
			errors.append("home place %s must be known_from_start: the office is always reachable." % town.home)
		elif home_place.destination != TownMap.HOME_DESTINATION:
			errors.append("home place %s must have destination \"home\"." % town.home)
	if town.art != null:
		var feature_ids: Dictionary = {}
		for feature in town.art.all_features():
			if town.place(feature.id) != null or town.source(feature.id) != null:
				errors.append("artwork feature %s reuses the ID of a place or source." % feature.id)
			feature_ids[feature.id] = true
	out_errors.append_array(ContentChecks.prefixed(path, errors))
	return town


static func _parse_places(value: Variant, town: TownMap, default_radius: float, errors: PackedStringArray) -> void:
	if not (value is Array and not (value as Array).is_empty()):
		errors.append("places must be a non-empty array.")
		return
	var seen := {}
	for index in (value as Array).size():
		var entry: Variant = value[index]
		var label := "places[%d]" % index
		if not entry is Dictionary:
			errors.append("%s must be an object." % label)
			continue
		var data: Dictionary = entry
		ContentChecks.check_known_keys(data, PLACE_KEYS, label + ".", errors)
		var place := TownMap.Place.new()
		if ContentChecks.check_id(data.get("id"), "loc", label + ".id", errors):
			place.id = StringName(data["id"])
			label = "place %s" % place.id
			if seen.has(place.id):
				errors.append("Duplicate place ID %s." % place.id)
			seen[place.id] = true
		if ContentChecks.is_non_empty_string(data.get("name")):
			place.name = data["name"]
		else:
			errors.append("%s: name must be a non-empty string." % label)
		if data.has("known_from_start") and not data["known_from_start"] is bool:
			errors.append("%s: known_from_start must be true or false." % label)
		place.known_from_start = data.get("known_from_start", false) == true
		if place.known_from_start:
			if data.has("accept"):
				errors.append("%s is known from the start, so it takes a position, not an accept region." % label)
			var point: Variant = _point(data.get("position"), label + ".position", errors)
			if point != null:
				place.position = point
		else:
			if data.has("position"):
				errors.append("%s is not known from the start: give an accept region; its marker sits at the region's centre." % label)
			var accept: Variant = data.get("accept")
			if not accept is Dictionary:
				errors.append("%s: accept must be an object with center and radius." % label)
			else:
				var center: Variant = _point(accept.get("center"), label + ".accept.center", errors)
				if center != null:
					place.accept_center = center
					place.position = center
				var radius: Variant = accept.get("radius", default_radius)
				if not (ContentChecks.is_number(radius) and float(radius) > 0.0 and float(radius) <= MAX_RADIUS):
					errors.append("%s: accept.radius must be a number above 0 and at most %s." % [label, MAX_RADIUS])
				else:
					place.accept_radius = float(radius)
				for key: String in (accept as Dictionary):
					if not ["center", "radius"].has(key):
						errors.append("%s: unknown key accept.%s." % [label, key])
		var destination: Variant = data.get("destination")
		if destination is String and (destination == TownMap.HOME_DESTINATION or ContentChecks.is_stable_id(destination, "dest")
				or ContentChecks.is_stable_id(destination, "loc")):
			place.destination = StringName(destination)
		else:
			errors.append("%s: destination must be \"home\", a game place (loc_) or a dest_ ID." % label)
		if data.has("heard_of_when"):
			place.heard_of_when = Availability.parse(data["heard_of_when"], label + ".heard_of_when", errors)
		if data.has("availability"):
			place.availability = Availability.parse(data["availability"], label + ".availability", errors)
		if data.has("closed_note"):
			if ContentChecks.is_non_empty_string(data["closed_note"]):
				place.closed_note = data["closed_note"]
			else:
				errors.append("%s: closed_note must be a non-empty string." % label)
		town.places.append(place)
	# Overlapping regions would make a click ambiguous.
	for a in town.places.size():
		for b in range(a + 1, town.places.size()):
			var first := town.places[a]
			var second := town.places[b]
			if first.known_from_start or second.known_from_start or first.accept_radius <= 0.0 or second.accept_radius <= 0.0:
				continue
			if TownMap.distance(first.accept_center, second.accept_center, town.aspect()) < first.accept_radius + second.accept_radius:
				errors.append("The accept regions of %s and %s overlap." % [first.id, second.id])


static func _parse_sources(value: Variant, town: TownMap, errors: PackedStringArray) -> void:
	if not value is Array:
		errors.append("sources must be an array.")
		return
	var seen := {}
	for index in (value as Array).size():
		var entry: Variant = value[index]
		var label := "sources[%d]" % index
		if not entry is Dictionary:
			errors.append("%s must be an object." % label)
			continue
		var data: Dictionary = entry
		ContentChecks.check_known_keys(data, SOURCE_KEYS, label + ".", errors)
		var source := TownMap.Source.new()
		if ContentChecks.check_id(data.get("id"), "dir", label + ".id", errors):
			source.id = StringName(data["id"])
			label = "source %s" % source.id
			if seen.has(source.id) or town.place(source.id) != null:
				errors.append("Duplicate ID %s." % source.id)
			seen[source.id] = true
		var kind: Variant = data.get("kind")
		if kind is String and KINDS.has(StringName(kind)):
			source.kind = StringName(kind)
		else:
			errors.append("%s: kind must be one of %s." % [label, ", ".join(PackedStringArray(KINDS))])
		for key in ["title", "text"]:
			if ContentChecks.is_non_empty_string(data.get(key)):
				source.set(key, data[key])
			else:
				errors.append("%s: %s must be a non-empty string." % [label, key])
		if data.has("speaker"):
			if ContentChecks.is_non_empty_string(data["speaker"]):
				source.speaker = data["speaker"]
			else:
				errors.append("%s: speaker must be a non-empty string." % label)
		var policy: Variant = data.get("policy", "deduce")
		if policy is String and POLICIES.has(StringName(policy)):
			source.policy = StringName(policy)
		else:
			errors.append("%s: policy must be \"deduce\" or \"transfer\"." % label)
		if source.policy == TownMap.POLICY_TRANSFER and source.kind != TownMap.KIND_MAP:
			errors.append("%s: only a map can transfer a position directly (policy \"transfer\")." % label)
		source.teaches = _place_list(data.get("teaches"), town, label + ".teaches", errors)
		if source.teaches.is_empty() and data.get("teaches") is Array:
			errors.append("%s: teaches must name at least one place." % label)
		for place_id in source.teaches:
			var place := town.place(place_id)
			if place != null and place.known_from_start:
				errors.append("%s teaches %s, which is already known from the start." % [label, place_id])
		if data.has("obtained_when"):
			source.obtained_when = Availability.parse(data["obtained_when"], label + ".obtained_when", errors)
		if data.has("requires_established"):
			source.requires_established = _place_list(data["requires_established"], town, label + ".requires_established", errors)
		if data.has("sketch"):
			if source.kind != TownMap.KIND_MAP:
				errors.append("%s: only a map source carries a sketch." % label)
			elif data["sketch"] is Dictionary:
				_check_sketch(data["sketch"], label + ".sketch", errors)
				source.sketch = data["sketch"]
			else:
				errors.append("%s: sketch must be an object." % label)
		town.sources.append(source)
	var taught := {}
	for source in town.sources:
		for place_id in source.teaches:
			taught[place_id] = true
	for place in town.places:
		if not place.known_from_start and place.id != &"" and not taught.has(place.id):
			errors.append("place %s is not known from the start and no source teaches where it is." % place.id)


static func _place_list(value: Variant, town: TownMap, label: String, errors: PackedStringArray) -> Array[StringName]:
	var result: Array[StringName] = []
	if not value is Array:
		errors.append("%s must be an array of place IDs." % label)
		return result
	for item: Variant in value:
		if not ContentChecks.check_id(item, "loc", label + " entry", errors):
			continue
		if town.place(StringName(item)) == null:
			errors.append("%s names %s, which is not a place on this map." % [label, item])
		elif result.has(StringName(item)):
			errors.append("%s names %s twice." % [label, item])
		else:
			result.append(StringName(item))
	return result


static func _check_sketch(sketch: Dictionary, label: String, errors: PackedStringArray) -> void:
	ContentChecks.check_known_keys(sketch, ["rotation_degrees", "lines", "mark"], label + ".", errors)
	if sketch.has("rotation_degrees") and not ContentChecks.is_number(sketch["rotation_degrees"]):
		errors.append("%s.rotation_degrees must be a number." % label)
	var lines: Variant = sketch.get("lines")
	if not lines is Array:
		errors.append("%s.lines must be an array." % label)
	else:
		for index in (lines as Array).size():
			var line: Variant = lines[index]
			if not (line is Dictionary and ContentChecks.is_non_empty_string(line.get("label"))):
				errors.append("%s.lines[%d] needs a label." % [label, index])
				continue
			_points(line.get("points"), "%s.lines[%d].points" % [label, index], errors)
	if sketch.has("mark"):
		_point(sketch["mark"], label + ".mark", errors)


## Parses the artwork description. Messages are not prefixed.
static func parse_art(raw: Dictionary, errors: PackedStringArray) -> TownArt:
	var art := TownArt.new()
	ContentChecks.check_schema_version(raw, errors)
	ContentChecks.check_known_keys(raw, ART_KEYS, "", errors)
	if ContentChecks.check_id(raw.get("id"), "townart", "id", errors):
		art.id = StringName(raw["id"])
	var aspect: Variant = raw.get("aspect")
	if aspect is Dictionary and ContentChecks.is_number(aspect.get("x")) and ContentChecks.is_number(aspect.get("y")) \
			and float(aspect["x"]) > 0.0 and float(aspect["y"]) > 0.0:
		art.aspect = Vector2(float(aspect["x"]), float(aspect["y"]))
	else:
		errors.append("aspect must be {\"x\": width, \"y\": height}, both positive.")
	if ContentChecks.check_asset(raw.get("image"), "image", errors, "Texture2D"):
		art.image = raw["image"]
	var seen := {}
	for group: String in ["water", "streets", "fences", "bridges", "landmarks"]:
		var list: Variant = raw.get(group, [])
		if not list is Array:
			errors.append("%s must be an array." % group)
			continue
		for index in (list as Array).size():
			var entry: Variant = list[index]
			var label := "%s[%d]" % [group, index]
			if not entry is Dictionary:
				errors.append("%s must be an object." % label)
				continue
			ContentChecks.check_known_keys(entry, FEATURE_KEYS, label + ".", errors)
			var feature := TownArt.Feature.new()
			if ContentChecks.is_stable_id_of(entry.get("id"), ["street", "lmk"]):
				feature.id = StringName(entry["id"])
				if seen.has(feature.id):
					errors.append("Duplicate artwork feature ID %s." % feature.id)
				seen[feature.id] = true
			else:
				errors.append("%s.id must be a street_ or lmk_ ID." % label)
			feature.label = entry.get("label", "") if entry.get("label") is String else ""
			if group == "landmarks" and feature.label.is_empty():
				errors.append("%s needs a label: landmarks are how directions are given." % label)
			if group == "landmarks" or group == "bridges":
				var at: Variant = _point(entry.get("at"), label + ".at", errors)
				if at != null:
					feature.points = PackedVector2Array([at])
				feature.shape = StringName(entry.get("shape", "block")) if entry.get("shape", "block") is String else &"block"
			else:
				feature.points = _points(entry.get("points"), label + ".points", errors)
				if entry.has("width"):
					if ContentChecks.is_number(entry["width"]) and float(entry["width"]) > 0.0 and float(entry["width"]) < 0.1:
						feature.width = float(entry["width"])
					else:
						errors.append("%s.width must be a number above 0 and below 0.1." % label)
			art.get(group).append(feature)
	return art


## Parses the mock destination host's bindings. Messages are not prefixed.
static func parse_host(raw: Dictionary, errors: PackedStringArray) -> TownHost:
	var host := TownHost.new()
	ContentChecks.check_schema_version(raw, errors)
	ContentChecks.check_known_keys(raw, HOST_KEYS, "", errors)
	if ContentChecks.check_id(raw.get("id"), "townhost", "id", errors):
		host.id = StringName(raw["id"])
	if raw.get("home") is Dictionary:
		host.home = _parse_stop(raw["home"], "home", true, errors)
	else:
		errors.append("home must be an object.")
	var list: Variant = raw.get("destinations")
	if not list is Array:
		errors.append("destinations must be an array.")
	else:
		for index in (list as Array).size():
			if not list[index] is Dictionary:
				errors.append("destinations[%d] must be an object." % index)
				continue
			var stop := _parse_stop(list[index], "destinations[%d]" % index, false, errors)
			if host.destination(stop.id) != null:
				errors.append("Duplicate destination ID %s." % stop.id)
			host.destinations.append(stop)
	return host


static func _parse_stop(data: Dictionary, label: String, is_home: bool, errors: PackedStringArray) -> TownHost.Stop:
	var stop := TownHost.Stop.new()
	ContentChecks.check_known_keys(data, STOP_KEYS, label + ".", errors)
	if is_home:
		stop.id = TownMap.HOME_DESTINATION
	elif ContentChecks.check_id(data.get("id"), "dest", label + ".id", errors):
		stop.id = StringName(data["id"])
	for key in ["title", "description"]:
		if ContentChecks.is_non_empty_string(data.get(key)):
			stop.set(key, data[key])
		else:
			errors.append("%s.%s must be a non-empty string." % [label, key])
	var offers: Variant = data.get("offers", [])
	if not offers is Array:
		errors.append("%s.offers must be an array." % label)
	else:
		for index in (offers as Array).size():
			var offer: Variant = offers[index]
			if offer is Dictionary and ContentChecks.is_stable_id(offer.get("source"), "dir") \
					and ContentChecks.is_non_empty_string(offer.get("action")):
				stop.offers.append({"source": StringName(offer["source"]), "action": offer["action"]})
			else:
				errors.append("%s.offers[%d] needs a dir_ source and an action." % [label, index])
	var mentions: Variant = data.get("mentions", [])
	if not mentions is Array:
		errors.append("%s.mentions must be an array." % label)
	else:
		for index in (mentions as Array).size():
			var mention: Variant = mentions[index]
			if mention is Dictionary and ContentChecks.is_stable_id(mention.get("place"), "loc") \
					and ContentChecks.is_non_empty_string(mention.get("line")):
				stop.mentions.append({"place": StringName(mention["place"]), "line": mention["line"]})
			else:
				errors.append("%s.mentions[%d] needs a loc_ place and a line." % [label, index])
	return stop


static func check_host_bindings(town: TownMap, host: TownHost, errors: PackedStringArray) -> void:
	var offered := {}
	for stop in host.all_stops():
		for offer: Dictionary in stop.offers:
			if town.source(offer["source"]) == null:
				errors.append("host stop %s offers %s, which is not a source on this map." % [stop.id, offer["source"]])
			elif offered.has(offer["source"]):
				errors.append("source %s is offered by more than one host stop." % offer["source"])
			offered[offer["source"]] = true
		for mention: Dictionary in stop.mentions:
			if town.place(mention["place"]) == null:
				errors.append("host stop %s mentions %s, which is not a place on this map." % [stop.id, mention["place"]])
	for place in town.places:
		if place.destination != &"" and place.destination != TownMap.HOME_DESTINATION and host.destination(place.destination) == null:
			errors.append("place %s travels to %s, which the host does not provide." % [place.id, place.destination])
	for source in town.sources:
		if not offered.has(source.id):
			errors.append("source %s is never offered by the host, so it can never be obtained." % source.id)


## Whether every place can be established, assuming the player interprets every
## source correctly: start from the places known from the start and repeatedly take
## every source offered at home or at an established place whose requirements hold.
## Without a host, every source counts as offered. Reports the places left out.
static func check_reachability(town: TownMap, host: TownHost, errors: PackedStringArray) -> void:
	var established := {}
	for place_id in town.initially_established():
		established[place_id] = true
	var changed := true
	while changed:
		changed = false
		for source in town.sources:
			if host != null and not _offered_at_established(town, host, source.id, established):
				continue
			var ready := true
			for required in source.requires_established:
				ready = ready and established.has(required)
			if not ready:
				continue
			for place_id in source.teaches:
				if not established.has(place_id):
					established[place_id] = true
					changed = true
	for place in town.places:
		if place.id != &"" and not established.has(place.id):
			errors.append("place %s can never be established: its sources are never reachable (check requires_established and host offers)." % place.id)


static func _offered_at_established(town: TownMap, host: TownHost, source_id: StringName, established: Dictionary) -> bool:
	for offer: Dictionary in host.home.offers if host.home else []:
		if offer["source"] == source_id:
			return true
	for place in town.places:
		if not established.has(place.id):
			continue
		var stop := host.destination(place.destination)
		if stop == null:
			continue
		for offer: Dictionary in stop.offers:
			if offer["source"] == source_id:
				return true
	return false


static func _point(value: Variant, label: String, errors: PackedStringArray) -> Variant:
	if value is Dictionary and ContentChecks.is_number(value.get("x")) and ContentChecks.is_number(value.get("y")):
		var point := Vector2(float(value["x"]), float(value["y"]))
		if point.x < 0.0 or point.x > 1.0 or point.y < 0.0 or point.y > 1.0:
			errors.append("%s must lie within the map (0 to 1 on each axis), found %s." % [label, point])
			return null
		return point
	errors.append("%s must be {\"x\": number, \"y\": number}." % label)
	return null


static func _points(value: Variant, label: String, errors: PackedStringArray) -> PackedVector2Array:
	var result := PackedVector2Array()
	if not (value is Array and (value as Array).size() >= 2):
		errors.append("%s must be an array of at least two [x, y] points." % label)
		return result
	for item: Variant in value:
		if item is Array and (item as Array).size() == 2 and ContentChecks.is_number(item[0]) and ContentChecks.is_number(item[1]) \
				and float(item[0]) >= 0.0 and float(item[0]) <= 1.0 and float(item[1]) >= 0.0 and float(item[1]) <= 1.0:
			result.append(Vector2(float(item[0]), float(item[1])))
		else:
			errors.append("%s has a point outside the map or malformed: %s." % [label, ContentChecks.describe(item)])
	return result
