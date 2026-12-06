class_name SaveCodec
extends RefCounted
## Converts a GameSession to the versioned save dictionary and back (architecture §6).
##
## The save holds stable IDs and normalized positions only, never node paths or
## pixels, in two records: `progress` (durable facts) and `workspace` (research
## context, including unfinished findings). Decoding validates everything against
## the loaded content before any of it is used:
## - `save_version` newer than this build reads -> NEWER_VERSION (never "repaired");
## - a different `library_id` -> OTHER_CONTENT (the save belongs to other content);
## - malformed records, unknown IDs or broken invariants -> INVALID, with reasons.
## A different `content_version` is accepted when every saved ID still resolves.
##
## Invariants checked: resolved cases were received; encounters, findings and desk
## entries refer to available resources; findings use only viewed pages and
## inspected pins and belong to received inquiries; each demonstrated connection
## and unlocked item is explained by a resolved case.

const SAVE_VERSION := 1

enum Status { OK, INVALID, NEWER_VERSION, OTHER_CONTENT }


class Decoded:
	extends RefCounted
	var status: Status = Status.INVALID
	var errors: PackedStringArray = []
	var progress: ProgressState
	var workspace: WorkspaceState
	## The content_version recorded in the save ("" if absent).
	var saved_content_version := ""

	func is_ok() -> bool:
		return status == Status.OK


# --- Encoding ----------------------------------------------------------------------

static func encode(session: GameSession) -> Dictionary:
	var progress := session.progress
	var workspace := session.workspace
	var locations := {}
	for map_id in _sorted(progress.encountered_locations.keys()):
		locations[map_id] = _sorted(progress.encountered_locations[StringName(map_id)].keys())
	var hints := {}
	for case_id in _sorted(progress.hints_revealed.keys()):
		hints[case_id] = progress.hints_revealed[StringName(case_id)]
	var flags := {}
	for flag in _sorted(progress.story_flags.keys()):
		flags[flag] = progress.story_flags[flag]

	var pages := {}
	var saved_pages := workspace.pages()
	for book_id in _sorted(saved_pages.keys()):
		pages[book_id] = String(saved_pages[StringName(book_id)])
	var pins := {}
	var saved_pins := workspace.pins()
	for map_id in _sorted(saved_pins.keys()):
		pins[map_id] = String(saved_pins[StringName(map_id)])
	var findings := {}
	for case_id in _sorted(workspace.findings_case_ids()):
		var record := workspace.findings_for(StringName(case_id))
		findings[case_id] = {
			"evidence": _strings(record.evidence),
			"location": {"map_id": String(record.map_id), "pin_id": String(record.pin_id)} if record.has_location() else null,
		}
	var desk: Array = []
	for entry in workspace.desk:
		desk.append({"book_id": String(entry.book_id), "on_desk": entry.on_desk,
			"x": snappedf(entry.position.x, 0.0001), "y": snappedf(entry.position.y, 0.0001)})

	return {
		"save_version": SAVE_VERSION,
		"library_id": String(session.content.library_id),
		"content_version": session.content.content_version,
		"progress": {
			"available_resources": _sorted(progress.available_resources.keys()),
			"encountered_resources": _sorted(progress.encountered_resources.keys()),
			"encountered_evidence": _sorted(progress.encountered_evidence.keys()),
			"encountered_locations": locations,
			"received_cases": _strings(progress.received_cases),
			"resolved_cases": _strings(progress.resolved_cases),
			"demonstrated_connections": _strings(progress.demonstrated_connections),
			"story_flags": flags,
			"hints_revealed": hints,
		},
		"workspace": {
			"reading_positions": pages,
			"map_selections": pins,
			"findings": findings,
			"desk": desk,
			"open_view": {"kind": String(workspace.open_view), "id": String(workspace.open_view_id)},
		},
	}


# --- Decoding ----------------------------------------------------------------------

static func decode(data: Variant, content: LibraryLoader.Result) -> Decoded:
	var decoded := Decoded.new()
	var errors := decoded.errors
	if not data is Dictionary:
		errors.append("the save is not a JSON object.")
		return decoded
	var root: Dictionary = data
	var version: Variant = root.get("save_version")
	if not ContentChecks.is_integer(version) or int(version) < 1:
		errors.append("save_version must be a positive integer (found %s)." % ContentChecks.describe(version))
		return decoded
	if int(version) > SAVE_VERSION:
		decoded.status = Status.NEWER_VERSION
		errors.append("the save has version %d; this build reads version %d." % [int(version), SAVE_VERSION])
		return decoded
	var library_id: Variant = root.get("library_id")
	if not library_id is String:
		errors.append("library_id must be a string.")
		return decoded
	if StringName(library_id) != content.library_id:
		decoded.status = Status.OTHER_CONTENT
		errors.append("the save belongs to content \"%s\", not \"%s\"." % [library_id, content.library_id])
		return decoded
	if root.get("content_version") is String:
		decoded.saved_content_version = root["content_version"]

	var progress := _decode_progress(root.get("progress"), content, errors)
	var workspace := _decode_workspace(root.get("workspace"), content, progress, errors)
	if errors.is_empty():
		decoded.status = Status.OK
		decoded.progress = progress
		decoded.workspace = workspace
	return decoded


static func _decode_progress(raw: Variant, content: LibraryLoader.Result, errors: PackedStringArray) -> ProgressState:
	var progress := ProgressState.new()
	if not raw is Dictionary:
		errors.append("progress must be an object.")
		return progress
	var data: Dictionary = raw

	for resource_id in _ids(data, "available_resources", ["book", "map"], errors):
		if not content.has_resource(resource_id):
			errors.append("available resource \"%s\" is not in this content." % resource_id)
		progress.available_resources[resource_id] = true
	for resource_id in _ids(data, "encountered_resources", ["book", "map"], errors):
		if not progress.available_resources.has(resource_id):
			errors.append("encountered resource \"%s\" is not available." % resource_id)
		progress.encountered_resources[resource_id] = true
	for page_id in _ids(data, "encountered_evidence", ["page"], errors):
		if not progress.available_resources.has(content.book_of_page(page_id)):
			errors.append("encountered page \"%s\" is not a page of an available book." % page_id)
		progress.encountered_evidence[page_id] = true

	var locations: Variant = data.get("encountered_locations", {})
	if not locations is Dictionary:
		errors.append("progress.encountered_locations must be an object.")
	else:
		for map_id: Variant in locations:
			var map := content.map(StringName(map_id)) if map_id is String else null
			if map == null or not progress.available_resources.has(map.id):
				errors.append("encountered locations name map %s, which is not available." % ContentChecks.describe(map_id))
				continue
			var pins := {}
			for pin_id in _id_list(locations[map_id], "encountered_locations.%s" % map_id, ["loc"], errors):
				if map.pin(pin_id) == null:
					errors.append("encountered location \"%s\" is not a pin of %s." % [pin_id, map_id])
				pins[pin_id] = true
			progress.encountered_locations[map.id] = pins

	for case_id in _ids(data, "received_cases", ["case"], errors):
		if content.inquiry(case_id) == null:
			errors.append("received case \"%s\" is not in this content." % case_id)
		progress.received_cases.append(case_id)
	for case_id in _ids(data, "resolved_cases", ["case"], errors):
		if not progress.received_cases.has(case_id):
			errors.append("resolved case \"%s\" was never received." % case_id)
		progress.resolved_cases.append(case_id)

	var explained: Array[StringName] = []
	for case_id in progress.resolved_cases:
		var inquiry := content.inquiry(case_id)
		if inquiry == null:
			continue
		explained.append_array(inquiry.connection_ids())
		for item in inquiry.unlock_items:
			if not progress.available_resources.has(item):
				errors.append("resolved case \"%s\" unlocks \"%s\", which is not available." % [case_id, item])
	for connection in _ids(data, "demonstrated_connections", ["connection"], errors):
		if not explained.has(connection):
			errors.append("connection \"%s\" was not established by any resolved case." % connection)
		progress.demonstrated_connections.append(connection)
	for resource_id in progress.available_resources:
		var unlocked_by_default := content.default_resources().has(resource_id)
		var unlocked_by_resolution := false
		for case_id in progress.resolved_cases:
			var inquiry := content.inquiry(case_id)
			unlocked_by_resolution = unlocked_by_resolution or (inquiry != null and inquiry.unlock_items.has(resource_id))
		if not unlocked_by_default and not unlocked_by_resolution:
			errors.append("\"%s\" is available, but neither available by default nor unlocked by a resolved case." % resource_id)

	var flags: Variant = data.get("story_flags", {})
	if not flags is Dictionary:
		errors.append("progress.story_flags must be an object.")
	else:
		for flag: Variant in flags:
			if not ContentChecks.is_snake_case(flag) or not ContentChecks.is_flag_value(flags[flag]):
				errors.append("story flag %s is malformed." % ContentChecks.describe(flag))
			else:
				progress.story_flags[flag] = flags[flag]

	var hints: Variant = data.get("hints_revealed", {})
	if not hints is Dictionary:
		errors.append("progress.hints_revealed must be an object.")
	else:
		for case_id: Variant in hints:
			var inquiry := content.inquiry(StringName(case_id)) if case_id is String else null
			var count: Variant = hints[case_id]
			if inquiry == null or not progress.received_cases.has(inquiry.id):
				errors.append("hints are recorded for %s, which was not received." % ContentChecks.describe(case_id))
			elif not (ContentChecks.is_integer(count) and int(count) >= 0 and int(count) <= inquiry.hints.size()):
				errors.append("hints_revealed for \"%s\" must be 0..%d." % [case_id, inquiry.hints.size()])
			else:
				progress.hints_revealed[inquiry.id] = int(count)
	return progress


static func _decode_workspace(raw: Variant, content: LibraryLoader.Result, progress: ProgressState, errors: PackedStringArray) -> WorkspaceState:
	var workspace := WorkspaceState.new()
	if not raw is Dictionary:
		errors.append("workspace must be an object.")
		return workspace
	var data: Dictionary = raw

	var pages: Variant = data.get("reading_positions", {})
	if not pages is Dictionary:
		errors.append("workspace.reading_positions must be an object.")
	else:
		for book_id: Variant in pages:
			var book := content.book(StringName(book_id)) if book_id is String else null
			var page_id: Variant = pages[book_id]
			if book == null or not progress.available_resources.has(book.id):
				errors.append("reading position for %s, which is not an available book." % ContentChecks.describe(book_id))
			elif not (page_id is String and book.index_of_page(StringName(page_id)) >= 0):
				errors.append("reading position %s is not a page of %s." % [ContentChecks.describe(page_id), book_id])
			else:
				workspace.remember_page(book.id, StringName(page_id))

	var pins: Variant = data.get("map_selections", {})
	if not pins is Dictionary:
		errors.append("workspace.map_selections must be an object.")
	else:
		for map_id: Variant in pins:
			var pin_id: Variant = pins[map_id]
			if not (map_id is String and pin_id is String and progress.is_location_encountered(StringName(map_id), StringName(pin_id))):
				errors.append("map selection %s/%s is not an inspected pin." % [ContentChecks.describe(map_id), ContentChecks.describe(pin_id)])
			else:
				workspace.select_pin(StringName(map_id), StringName(pin_id))

	var findings: Variant = data.get("findings", {})
	if not findings is Dictionary:
		errors.append("workspace.findings must be an object.")
	else:
		for case_id: Variant in findings:
			_decode_findings(case_id, findings[case_id], progress, workspace, errors)

	var desk: Variant = data.get("desk", [])
	if not desk is Array:
		errors.append("workspace.desk must be an array.")
	else:
		var seen: Dictionary[StringName, bool] = {}
		for entry: Variant in desk:
			var valid: bool = entry is Dictionary and entry.get("book_id") is String and entry.get("on_desk") is bool \
				and ContentChecks.is_number(entry.get("x")) and ContentChecks.is_number(entry.get("y"))
			if not valid:
				errors.append("desk entry %s is malformed." % ContentChecks.describe(entry))
				continue
			var book_id := StringName(entry["book_id"])
			var at := Vector2(entry["x"], entry["y"])
			if not progress.available_resources.has(book_id) or content.book(book_id) == null or seen.has(book_id):
				errors.append("desk entry \"%s\" is not a distinct available book." % book_id)
			elif at.x < 0.0 or at.x > 1.0 or at.y < 0.0 or at.y > 1.0:
				errors.append("desk position of \"%s\" must be within 0..1." % book_id)
			else:
				seen[book_id] = true
				workspace.desk.append(WorkspaceState.DeskEntry.new(book_id, entry["on_desk"], at))

	var view: Variant = data.get("open_view", {})
	if view is Dictionary and not (view as Dictionary).is_empty():
		var kind := StringName(str(view.get("kind", "")))
		var resource_id := StringName(str(view.get("id", "")))
		var valid := false
		match kind:
			WorkspaceState.VIEW_NONE, WorkspaceState.VIEW_NOTEBOOK:
				valid = true
				resource_id = &""
			WorkspaceState.VIEW_BOOK:
				valid = content.book(resource_id) != null and progress.available_resources.has(resource_id)
			WorkspaceState.VIEW_MAP:
				valid = content.map(resource_id) != null and progress.available_resources.has(resource_id)
		if valid:
			workspace.open_view = kind
			workspace.open_view_id = resource_id
		else:
			errors.append("open view %s is not an available book, map or the notebook." % ContentChecks.describe(view))
	elif not view is Dictionary:
		errors.append("workspace.open_view must be an object.")
	return workspace


static func _decode_findings(case_id: Variant, raw: Variant, progress: ProgressState, workspace: WorkspaceState, errors: PackedStringArray) -> void:
	if not (case_id is String and progress.received_cases.has(StringName(case_id))):
		errors.append("findings for %s, which was not received." % ContentChecks.describe(case_id))
		return
	if not raw is Dictionary:
		errors.append("findings for \"%s\" must be an object." % case_id)
		return
	var record := workspace.findings_for(StringName(case_id))
	for page_id in _id_list(raw.get("evidence", []), "findings.%s.evidence" % case_id, ["page"], errors):
		if not progress.encountered_evidence.has(page_id):
			errors.append("findings for \"%s\" include page \"%s\", which was never viewed." % [case_id, page_id])
		record.evidence.append(page_id)
	var location: Variant = raw.get("location")
	if location == null:
		return
	var valid: bool = location is Dictionary and location.get("map_id") is String and location.get("pin_id") is String \
		and progress.is_location_encountered(StringName(location["map_id"]), StringName(location["pin_id"]))
	if not valid:
		errors.append("findings for \"%s\" propose %s, which is not an inspected pin." % [case_id, ContentChecks.describe(location)])
		return
	record.map_id = StringName(location["map_id"])
	record.pin_id = StringName(location["pin_id"])


## Reads progress[key] as a list of distinct stable IDs with one of the prefixes.
static func _ids(data: Dictionary, key: String, prefixes: PackedStringArray, errors: PackedStringArray) -> Array[StringName]:
	return _id_list(data.get(key, []), "progress." + key, prefixes, errors)


static func _id_list(raw: Variant, label: String, prefixes: PackedStringArray, errors: PackedStringArray) -> Array[StringName]:
	var ids: Array[StringName] = []
	if not raw is Array:
		errors.append("%s must be an array of IDs." % label)
		return ids
	for value: Variant in raw:
		if not ContentChecks.is_stable_id_of(value, prefixes):
			errors.append("%s contains %s, which is not a %s ID." % [label, ContentChecks.describe(value), "/".join(prefixes)])
		elif ids.has(StringName(value)):
			errors.append("%s lists \"%s\" twice." % [label, value])
		else:
			ids.append(StringName(value))
	return ids


static func _sorted(keys: Array) -> Array[String]:
	var result: Array[String] = []
	for key: Variant in keys:
		result.append(str(key))
	result.sort()
	return result


static func _strings(ids: Array[StringName]) -> Array[String]:
	var result: Array[String] = []
	for id in ids:
		result.append(String(id))
	return result
