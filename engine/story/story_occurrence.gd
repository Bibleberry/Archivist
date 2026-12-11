class_name StoryOccurrence
extends RefCounted
## An authored occurrence (docs/story_workshop.md §2): something that happens to the
## office once (or a bounded number of times), such as a letter, a knock, a telephone
## call or a sound. The rule (when), the story text (what) and the presentation (how
## it is shown) are separate fields. Read-only after loading.

const KINDS: Array[StringName] = [&"correspondence", &"knock", &"telephone", &"sound"]
## Needs the player's acknowledgement; effects apply then.
const LIFECYCLE_ACKNOWLEDGE := &"acknowledge"
## Passes by itself once presented (an ambient sound); effects apply when presented.
const LIFECYCLE_AMBIENT := &"ambient"

var id: StringName
var index := 0
## Optional: eligible only while this chapter is the current one.
var chapter: StringName = &""
var condition: StoryCondition
## Orders occurrences that become eligible at the same checkpoint (lower first);
## manifest order breaks remaining ties. 0 = unspecified.
var sequence := 0
# --- Presentation
var kind: StringName
## Accessible visual cue, shown with (or instead of) any sound, e.g. "A letter is in the tray".
var cue: String
var has_sound := false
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
