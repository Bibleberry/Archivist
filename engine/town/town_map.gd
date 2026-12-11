class_name TownMap
extends RefCounted
## The town travel map (Build 020, issue #57): an in-world plan of the fictional town
## used to establish where destinations are before travelling there. Distinct from
## the scholarly maps of content/maps/ (MapData), which are evidence for inquiries.
##
## Three facts are kept apart (see TownKnowledge): a place may be *heard of* (its name
## is known), *established* (its position on this map is validated) and *visitable*
## (established, and its availability holds now). Only places marked known_from_start
## are established at the outset. The authored acceptance region of an unestablished
## place is never shown, labelled or offered to the player.
##
## Coordinates are normalized to the artwork (0..1 on each axis, origin top left), as
## for MapData (docs/schema.md §5). Loaded and validated by TownLoader.

const POLICY_DEDUCE := &"deduce"
const POLICY_TRANSFER := &"transfer"
const KIND_SPOKEN := &"spoken"
const KIND_MAP := &"map"
const KIND_DOCUMENT := &"document"
const HOME_DESTINATION := &"home"


class Place:
	extends RefCounted
	var id: StringName
	## The name the player hears and, once established, sees on the map.
	var name: String
	var known_from_start := false
	## Where the inked marker sits once established. For a place found by the player
	## this is the authored centre of the acceptance region, never the player's click.
	var position: Vector2
	## Acceptance region, a circle in normalized coordinates scaled by the artwork's
	## aspect (see TownMap.distance). Unused for places known from the start.
	var accept_center: Vector2
	var accept_radius := 0.0
	## Destination host ID (TownMap.HOME_DESTINATION for the office/home).
	var destination: StringName
	## Null: always available once established.
	var availability: Availability
	var closed_note := ""
	## Build 029: the player hears of the place (it is listed, not yet located) once
	## this predicate holds. null = only through a source that teaches it.
	var heard_of_when: Availability

	func accepts(point: Vector2, aspect: Vector2) -> bool:
		return not known_from_start and TownMap.distance(point, accept_center, aspect) <= accept_radius


class Source:
	extends RefCounted
	var id: StringName
	var kind: StringName
	var title: String
	var speaker := ""
	## Original authored text, shown verbatim whenever the player consults it.
	var text: String
	var teaches: Array[StringName] = []
	var policy: StringName = TownMap.POLICY_DEDUCE
	## Places that must be established before a host may hand this source over.
	var requires_established: Array[StringName] = []
	## For kind "map" with policy "deduce": a schematic sketch (lines and one mark),
	## drawn in its own frame, deliberately not registered to the town map.
	var sketch: Dictionary = {}
	## Build 029: the player comes to hold this source once the predicate holds (a
	## flag set by a conversation, a reply or a discovery, a chapter reached...).
	## null = only through the host (the laboratory's mock stops).
	var obtained_when: Availability


var id: StringName
var title: String
var source_path: String
var art: TownArt
var home: StringName
var places: Array[Place] = []
var sources: Array[Source] = []
var editorial_status := ""


func place(place_id: StringName) -> Place:
	for candidate in places:
		if candidate.id == place_id:
			return candidate
	return null


func source(source_id: StringName) -> Source:
	for candidate in sources:
		if candidate.id == source_id:
			return candidate
	return null


func initially_established() -> Array[StringName]:
	var result: Array[StringName] = []
	for candidate in places:
		if candidate.known_from_start:
			result.append(candidate.id)
	return result


## Sources that teach this place, in authored order.
func sources_teaching(place_id: StringName) -> Array[Source]:
	var result: Array[Source] = []
	for candidate in sources:
		if candidate.teaches.has(place_id):
			result.append(candidate)
	return result


func aspect() -> Vector2:
	return art.aspect if art else Vector2(3, 2)


## Distance between two normalized points measured on the artwork, in units of its
## height, so that a circular region is round on the drawn plan.
static func distance(a: Vector2, b: Vector2, aspect_ratio: Vector2) -> float:
	var scale := Vector2(aspect_ratio.x / aspect_ratio.y, 1.0)
	return ((a - b) * scale).length()
