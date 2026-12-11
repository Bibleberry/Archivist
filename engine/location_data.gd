class_name LocationData
extends RefCounted
## One authored destination away from the office (Build 016, docs/schema.md §12): a
## fixed-perspective place with one or more viewpoints, features to look at or people
## to speak with, the routes onward and when it can be visited. Plain data; the rules
## are GameSession's and the checks AtlasLoader's. Artwork is not named here: it is
## bound by viewpoint and feature ID in the atlas's separate art binding file
## (LocationArt), so the same rules work with placeholder or final art.

## A thing at a viewpoint the player can press: a fixed reference or object to examine
## (KIND_FIXTURE) or a person to speak with (KIND_PERSON).
class Feature:
	extends RefCounted
	var id: StringName
	var kind: StringName
	var label := ""
	## Where it stands in its viewpoint, in normalized coordinates (x, y, width, height).
	var area := Rect2(0.4, 0.4, 0.2, 0.2)
	## For a person: who they are, as shown ("Miss Ada Fenwick, the duty clerk").
	var person_name := ""
	## When it is there to press (null: always). Flags may come from discoveries.
	var availability: Availability
	## What examining it shows, or what the person says: one or more passages.
	var passages: Array[Dictionary] = []
	## What the player can write down here, or null.
	var discovery: Discovery
	## Build 029: a person here may be spoken with: the conversation (encounter_…)
	## opened from this feature. Their passages, if any, are shown once it is over.
	var encounter: StringName = &""

	func is_person() -> bool:
		return kind == KIND_PERSON


## Something learned at a feature and written down by the player. Its effects are
## the library's ordinary effects, bounded to `unlock_items` (a book, letter or
## artifact that becomes available in its own office home: the player's notes arrive
## in the correspondence tray, say) and `set_flags` (which can open a route or a
## feature elsewhere). Nothing is carried as an inventory.
class Discovery:
	extends RefCounted
	var id: StringName
	var title := ""
	## The line the notebook-like record shows ("You copied the boundary stones' marks").
	var note := ""
	var effects: Effects


## A way from one viewpoint to another in the same place: a turn or a few steps, not a
## journey. `side` places its tab (left, right or back), as the office's turn tabs.
class Link:
	extends RefCounted
	var to: StringName
	var label := ""
	var side: StringName = &"right"


class Viewpoint:
	extends RefCounted
	var id: StringName
	var name := ""
	## One short line shown on arrival at this viewpoint.
	var description := ""
	var links: Array[Link] = []
	var features: Array[Feature] = []

	func feature(feature_id: StringName) -> Feature:
		for candidate in features:
			if candidate.id == feature_id:
				return candidate
		return null

	func link_to(viewpoint_id: StringName) -> Link:
		for candidate in links:
			if candidate.to == viewpoint_id:
				return candidate
		return null


const KIND_FIXTURE := &"fixture"
const KIND_PERSON := &"person"
const KINDS: Array[StringName] = [KIND_FIXTURE, KIND_PERSON]
const SIDES: Array[StringName] = [&"left", &"right", &"back"]

var id: StringName
var name := ""
## One line in the travel list: why one might go there (never what will be found).
var summary := ""
## When it can be travelled to (null: always).
var availability: Availability
var arrival_viewpoint: StringName
## Destinations reachable from here, home included (validated: home is always one).
var routes: Array[StringName] = []
var viewpoints: Array[Viewpoint] = []
var source_path := ""


func viewpoint(viewpoint_id: StringName) -> Viewpoint:
	for candidate in viewpoints:
		if candidate.id == viewpoint_id:
			return candidate
	return null


## The viewpoint holding this feature, or null.
func viewpoint_of(feature_id: StringName) -> Viewpoint:
	for candidate in viewpoints:
		if candidate.feature(feature_id):
			return candidate
	return null


func feature(feature_id: StringName) -> Feature:
	var holder := viewpoint_of(feature_id)
	return holder.feature(feature_id) if holder else null
