class_name EventData
extends RefCounted
## A validated one-shot event (docs/schema.md §8): when its availability predicate
## holds, its effects are applied exactly once and its ID is recorded. Read-only
## after loading.

var id: StringName
var availability: Availability
var effects: Effects
## Player-facing line shown when the event happens, e.g. what the post brought. It
## should say what arrived, never why it matters. May be empty.
var arrival_notice: String
## Packages this event leaves in the drop box (Build 014); empty: what it unlocks goes
## straight to its home, as before.
var deliveries: Array[DeliveryData] = []
var source_path: String
