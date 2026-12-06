class_name ProgressState
extends RefCounted
## Durable progress facts (architecture §4, "Distinct facts"). Each is a separate
## record, not a stage of one status: a resource can be available but never
## opened, a page encountered without being part of any connection, and a
## connection can outlive the inquiry that demonstrated it.
##
## Plain data; GameSession applies the rules and SaveCodec validates it on load.

## The in-game day, starting at 1. Changes only through GameSession.advance_day().
var day := 1
## Resource IDs (books, maps) accessible in the office.
var available_resources: Dictionary[StringName, bool] = {}
## Resources the player actually opened.
var encountered_resources: Dictionary[StringName, bool] = {}
## Page IDs the player actually viewed. Not proof of understanding.
var encountered_evidence: Dictionary[StringName, bool] = {}
## Map ID -> pin IDs the player actually inspected.
var encountered_locations: Dictionary[StringName, Dictionary] = {}
## Cases made eligible by an explicit `unlock_cases` effect, in unlock order.
## Eligibility, not receipt: a visitor case still has to be received at the door.
var explicitly_unlocked_cases: Array[StringName] = []
## One-shot event IDs in the order they were applied. Each appears at most once.
var applied_events: Array[StringName] = []
## Case IDs in the order they were received; open = received minus resolved.
var received_cases: Array[StringName] = []
var resolved_cases: Array[StringName] = []
## Relationship IDs established by an accepted solution.
var demonstrated_connections: Array[StringName] = []
## Flag name -> boolean, number or string, set by success effects.
var story_flags: Dictionary = {}
## Case ID -> number of hints the player has asked for.
var hints_revealed: Dictionary[StringName, int] = {}


func is_location_encountered(map_id: StringName, pin_id: StringName) -> bool:
	return encountered_locations.has(map_id) and encountered_locations[map_id].has(pin_id)
