class_name StoryOccurrence
extends RefCounted
## An authored occurrence (docs/story_workshop.md §2): something that happens to the
## office once (or a bounded number of times), such as a letter, a knock, a telephone
## call or a sound. The rule (when), the story text (what) and the presentation (how
## it is shown) are separate fields. Read-only after loading.

const KIND_CORRESPONDENCE := &"correspondence"
const KIND_KNOCK := &"knock"
const KIND_TELEPHONE := &"telephone"
const KIND_SOUND := &"sound"
## Build 029: an illustrated interlude played over the office.
const KIND_INTERLUDE := &"interlude"
const KINDS: Array[StringName] = [KIND_CORRESPONDENCE, KIND_KNOCK, KIND_TELEPHONE, KIND_SOUND, KIND_INTERLUDE]
## Needs the player's acknowledgement; effects apply then.
const LIFECYCLE_ACKNOWLEDGE := &"acknowledge"
## Passes by itself once presented (an ambient sound); effects apply when presented.
const LIFECYCLE_AMBIENT := &"ambient"

var id: StringName
var index := 0
## Optional: eligible only while this chapter is the current one.
var chapter: StringName = &""
var condition: Availability
## Orders occurrences that become eligible at the same checkpoint (lower first);
## manifest order breaks remaining ties. 0 = unspecified.
var sequence := 0
# --- Presentation
var kind: StringName
## Accessible visual cue, shown with (or instead of) any sound, e.g. "A letter is in the tray".
var cue: String
var has_sound := false
## Build 029, what the game presents (each optional except where noted):
## - correspondence: `delivery`, a package that arrives in the drop box when the
##   occurrence is presented (its contents become available then, sealed until opened);
##   opening it acknowledges the occurrence. Without one the text is shown as a note.
## - knock: `encounter`, a door encounter (encounter_…) played when the door is
##   answered; it is acknowledged when the conversation ends. Without one, a note at
##   the door.
## - telephone: `call`, an incoming call (call_…); answering and finishing it
##   acknowledges; a call that rings out is offered again at the next checkpoint.
## - sound: `audio`, an audio cue (cue_…) played with the caption.
## - interlude: `interlude` (required), the sequence played (interlude_…).
var delivery: DeliveryData
var encounter: StringName = &""
var call: StringName = &""
var audio: StringName = &""
var interlude: StringName = &""
# --- Authored text
var heading: String
var body: String
# --- Rules
var lifecycle: StringName = LIFECYCLE_ACKNOWLEDGE
## The player may let it pass without acknowledging; its effects then never apply.
var optional := false
var effects: Effects
## 0 = one-shot. Otherwise the occurrence may happen up to `repeat_limit` times, at
## least `repeat_interval_days` days after it was last acknowledged.
var repeat_limit := 0
var repeat_interval_days := 1


func is_recurring() -> bool:
	return repeat_limit > 1
