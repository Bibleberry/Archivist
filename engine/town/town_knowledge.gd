class_name TownKnowledge
extends RefCounted
## What the player knows about the town plan (Build 020): the prototype's isolated,
## authoritative state for destination knowledge. Deliberately outside GameSession and
## SaveCodec; docs/town_map.md describes how it folds into them later.
##
## Distinct facts:
## - *heard of*: the player knows a place exists by name (a mention or a source).
## - *sources*: direction sources the player holds; their text is kept verbatim.
## - *established*: the place's position on the plan is validated (known from the
##   start, deduced by the player from directions, or transferred from a map whose
##   author allows that). Only established places are drawn, labelled or offered for
##   travel.
## - *marks*: the player's own pencil marks, anywhere, with an optional note. A mark is
##   never validated knowledge, and a wrong attempt only leaves a mark.
## - *visitable*: established, and the place's authored availability holds now. See
##   travel_eligibility(): the small contract Build 016 can use to gate travel.
##
## Every action is idempotent: obtaining a source twice, hearing of a place twice or
## establishing an established place changes nothing and reports so.

signal changed

const FORMAT := "archivist_town_prototype"
const VERSION := 1
const VIA_START := &"start"
const MAX_MARKS := 40

enum Attempt { ESTABLISHED, NOT_HERE, ALREADY_ESTABLISHED, NOT_HEARD_OF, NO_DIRECTIONS, OUTSIDE_MAP, UNKNOWN_PLACE }

## Eligibility reasons (travel_eligibility()["reason"]).
const ELIGIBLE := &"eligible"
const UNKNOWN := &"unknown"
const NOT_ESTABLISHED := &"not_established"
const CLOSED := &"closed"
const ALREADY_THERE := &"already_there"

var town: TownMap
var heard_of: Array[StringName] = []
var sources: Array[StringName] = []
## place ID -> source ID that established it, or VIA_START.
var established: Dictionary[StringName, StringName] = {}
## [{id: int, point: Vector2, note: String}]
var marks: Array[Dictionary] = []
var location: StringName
var _next_mark := 1


func _init(map: TownMap) -> void:
	town = map
	location = map.home
	for place_id in map.initially_established():
		established[place_id] = VIA_START
		heard_of.append(place_id)


# --- Read contract -------------------------------------------------------------

func is_heard_of(place_id: StringName) -> bool:
	return heard_of.has(place_id)


func is_established(place_id: StringName) -> bool:
	return established.has(place_id)


func has_source(source_id: StringName) -> bool:
	return sources.has(source_id)


## Places whose position is established, in authored order (home first if authored so).
func established_places() -> Array[StringName]:
	var result: Array[StringName] = []
	for place in town.places:
		if established.has(place.id):
			result.append(place.id)
	return result


## Places heard of but not yet established: the only places the player may try to
## locate. Unheard places never appear anywhere.
func places_to_locate() -> Array[StringName]:
	var result: Array[StringName] = []
	for place_id in heard_of:
		if not established.has(place_id):
			result.append(place_id)
	return result


## Where an established place's marker sits (normalized), or null.
func established_position(place_id: StringName) -> Variant:
	if not established.has(place_id):
		return null
	return town.place(place_id).position


## Whether the player may travel to `place_id` now. `day`, `resolved`, `flags` and
## `phase` are the host's current facts for the place's Availability predicate.
## Returns {eligible: bool, reason: StringName, message: String}. Never reveals
## anything about a place that is not established.
func travel_eligibility(place_id: StringName, day := 1, resolved: Array = [], flags: Dictionary = {}, phase: StringName = &"") -> Dictionary:
	var place := town.place(place_id)
	if place == null or not established.has(place_id):
		return {"eligible": false, "reason": NOT_ESTABLISHED if place != null and heard_of.has(place_id) else UNKNOWN,
			"message": "You do not know where that is yet." if place != null and heard_of.has(place_id) else ""}
	if location == place_id:
		return {"eligible": false, "reason": ALREADY_THERE, "message": "You are already here."}
	if place.availability != null and not place.availability.holds_for(day, resolved, flags, phase):
		return {"eligible": false, "reason": CLOSED,
			"message": place.closed_note if not place.closed_note.is_empty() else "%s is closed at present." % place.name}
	return {"eligible": true, "reason": ELIGIBLE, "message": ""}


## The sources the player holds that teach this place.
func held_sources_for(place_id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	for source_id in sources:
		if town.source(source_id).teaches.has(place_id):
			result.append(source_id)
	return result


# --- Actions -------------------------------------------------------------------

## The player hears a place named. Returns true if this is news.
func hear_of(place_id: StringName) -> bool:
	if town.place(place_id) == null or heard_of.has(place_id):
		return false
	heard_of.append(place_id)
	changed.emit()
	return true


## Whether a host may hand over this source now (its requirements are established).
func can_obtain(source_id: StringName) -> bool:
	var source := town.source(source_id)
	if source == null or sources.has(source_id):
		return false
	for required in source.requires_established:
		if not established.has(required):
			return false
	return true


## The player receives a direction source from a host. Hears of the places it
## teaches; never establishes them. Returns false if unknown, held or not yet allowed.
func obtain_source(source_id: StringName) -> bool:
	if not can_obtain(source_id):
		return false
	sources.append(source_id)
	for place_id in town.source(source_id).teaches:
		if not heard_of.has(place_id):
			heard_of.append(place_id)
	changed.emit()
	return true


## The player proposes that `place_id` lies at `point` on the plan. Succeeds only
## inside the authored acceptance region and only while the player holds directions
## to that place. A wrong position gives the same answer wherever it is (no hotter or
## colder), leaves a pencil mark and costs nothing.
func attempt(place_id: StringName, point: Vector2) -> Attempt:
	var place := town.place(place_id)
	if place == null:
		return Attempt.UNKNOWN_PLACE
	if established.has(place_id):
		return Attempt.ALREADY_ESTABLISHED
	if not heard_of.has(place_id):
		return Attempt.NOT_HEARD_OF
	var held := held_sources_for(place_id)
	if held.is_empty():
		return Attempt.NO_DIRECTIONS
	if point.x < 0.0 or point.x > 1.0 or point.y < 0.0 or point.y > 1.0:
		return Attempt.OUTSIDE_MAP
	if not place.accepts(point, town.aspect()):
		add_mark(point, "%s?" % place.name)
		return Attempt.NOT_HERE
	established[place_id] = held[0]
	_remove_marks_near(place.accept_center, place.accept_radius)
	# The guesses for this place are done with; other pencil marks stay.
	for index in range(marks.size() - 1, -1, -1):
		if marks[index]["note"] == "%s?" % place.name:
			marks.remove_at(index)
	changed.emit()
	return Attempt.ESTABLISHED


## Copies a position straight from a map source whose author allows it (policy
## "transfer"): the map is registered to the town plan, so nothing is deduced.
## Returns the places established (empty if the policy forbids it or nothing is new).
func transfer(source_id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	var source := town.source(source_id)
	if source == null or not sources.has(source_id) or source.policy != TownMap.POLICY_TRANSFER:
		return result
	for place_id in source.teaches:
		if not established.has(place_id):
			established[place_id] = source_id
			result.append(place_id)
	if not result.is_empty():
		changed.emit()
	return result


## Adds a pencil mark; returns its ID (0 when the plan is full of marks).
func add_mark(point: Vector2, note := "") -> int:
	if marks.size() >= MAX_MARKS:
		return 0
	var mark_id := _next_mark
	_next_mark += 1
	marks.append({"id": mark_id, "point": point.clamp(Vector2.ZERO, Vector2.ONE), "note": note.left(80)})
	changed.emit()
	return mark_id


func remove_mark(mark_id: int) -> bool:
	for index in marks.size():
		if marks[index]["id"] == mark_id:
			marks.remove_at(index)
			changed.emit()
			return true
	return false


func clear_marks() -> void:
	if not marks.is_empty():
		marks.clear()
		changed.emit()


func _remove_marks_near(center: Vector2, radius: float) -> void:
	for index in range(marks.size() - 1, -1, -1):
		if TownMap.distance(marks[index]["point"], center, town.aspect()) <= radius:
			marks.remove_at(index)


## Travels to an eligible place (the host's facts as for travel_eligibility()).
func travel(place_id: StringName, day := 1, resolved: Array = [], flags: Dictionary = {}, phase: StringName = &"") -> bool:
	if not travel_eligibility(place_id, day, resolved, flags, phase)["eligible"]:
		return false
	location = place_id
	changed.emit()
	return true


## Home is always reachable, whatever else holds.
func return_home() -> void:
	if location != town.home:
		location = town.home
		changed.emit()


# --- Persistence ---------------------------------------------------------------

func to_dict() -> Dictionary:
	var established_out := {}
	for place_id in established:
		if established[place_id] != VIA_START:
			established_out[String(place_id)] = String(established[place_id])
	var marks_out: Array = []
	for mark in marks:
		marks_out.append({"id": mark["id"], "x": mark["point"].x, "y": mark["point"].y, "note": mark["note"]})
	return {
		"format": FORMAT,
		"version": VERSION,
		"town": String(town.id),
		"heard_of": _strings(heard_of),
		"sources": _strings(sources),
		"established": established_out,
		"marks": marks_out,
		"location": String(location),
	}


## Restores knowledge from to_dict() output. Refuses (null, with `errors`) anything
## impossible: another town, unknown IDs, a place established by a source not held or
## that does not teach it, a transfer from a map that forbids it, or travel to a place
## not established. Places known from the start are always established.
static func from_dict(map: TownMap, data: Variant, errors: PackedStringArray) -> TownKnowledge:
	if not data is Dictionary:
		errors.append("The town save must be an object.")
		return null
	var raw: Dictionary = data
	if raw.get("format") != FORMAT or not ContentChecks.is_integer(raw.get("version")) or int(raw["version"]) != VERSION:
		errors.append("Not a version %d town save." % VERSION)
		return null
	if raw.get("town") != String(map.id):
		errors.append("The save is for another town plan (%s)." % ContentChecks.describe(raw.get("town")))
		return null
	var knowledge := TownKnowledge.new(map)
	for value: Variant in _list(raw.get("sources"), "sources", errors):
		var source := map.source(StringName(value))
		if source == null or knowledge.sources.has(source.id):
			errors.append("Unknown or repeated source %s." % value)
			continue
		knowledge.sources.append(source.id)
		for place_id in source.teaches:
			if not knowledge.heard_of.has(place_id):
				knowledge.heard_of.append(place_id)
	for value: Variant in _list(raw.get("heard_of"), "heard_of", errors):
		if map.place(StringName(value)) == null:
			errors.append("Unknown place %s." % value)
		elif not knowledge.heard_of.has(StringName(value)):
			knowledge.heard_of.append(StringName(value))
	var saved_established: Variant = raw.get("established", {})
	if not saved_established is Dictionary:
		errors.append("established must be an object.")
	else:
		for key: Variant in saved_established:
			var place := map.place(StringName(str(key)))
			var via := StringName(str(saved_established[key]))
			var source := map.source(via)
			if place == null or place.known_from_start:
				errors.append("Cannot establish %s." % key)
			elif source == null or not knowledge.sources.has(via) or not source.teaches.has(place.id):
				errors.append("%s is recorded as established by %s, which the player does not hold or which does not show it." % [key, via])
			else:
				knowledge.established[place.id] = via
	# Requirements of held sources must be established (no impossible order).
	for source_id in knowledge.sources:
		for required in map.source(source_id).requires_established:
			if not knowledge.established.has(required):
				errors.append("Source %s is held but %s, which it requires, is not established." % [source_id, required])
	for value: Variant in _list(raw.get("marks"), "marks", errors):
		if value is Dictionary and ContentChecks.is_integer(value.get("id")) and ContentChecks.is_number(value.get("x")) \
				and ContentChecks.is_number(value.get("y")) and value.get("note", "") is String:
			knowledge.marks.append({"id": int(value["id"]), "point": Vector2(value["x"], value["y"]).clamp(Vector2.ZERO, Vector2.ONE), "note": value.get("note", "")})
			knowledge._next_mark = maxi(knowledge._next_mark, int(value["id"]) + 1)
		else:
			errors.append("A malformed mark: %s." % ContentChecks.describe(value))
	var saved_location := StringName(str(raw.get("location", map.home)))
	if not knowledge.established.has(saved_location):
		errors.append("The saved location %s is not an established place." % saved_location)
	else:
		knowledge.location = saved_location
	return knowledge if errors.is_empty() else null


static func _list(value: Variant, label: String, errors: PackedStringArray) -> Array:
	if value == null:
		return []
	if not value is Array:
		errors.append("%s must be an array." % label)
		return []
	return value


static func _strings(values: Array[StringName]) -> Array:
	var result: Array = []
	for value in values:
		result.append(String(value))
	return result
