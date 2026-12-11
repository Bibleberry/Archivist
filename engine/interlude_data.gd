class_name InterludeData
extends RefCounted
## One illustrated interlude (Build 018): an authored, linear sequence of beats that
## the player reads at their own pace outside ordinary play. Presentation only: a
## sequence carries no effects and no predicate. Whoever starts it (a host) decides
## when, and what completing it means (see InterludeState and docs/interludes.md).

const LAYOUT_ILLUSTRATION := &"illustration"
const LAYOUT_TEXT := &"text"
const TRANSITION_CUT := &"cut"
const TRANSITION_FADE := &"fade"
const TRANSITION_DISSOLVE := &"dissolve"
const FIT_CONTAIN := &"contain"
const FIT_COVER := &"cover"
const TONE_DAY := &"day"
const TONE_NIGHT := &"night"


class Beat:
	extends RefCounted
	var id: StringName
	## illustration: a picture with optional text beside or beneath it.
	## text: text alone on a toned page.
	var layout: StringName = LAYOUT_ILLUSTRATION
	var image_path := ""
	var text := ""
	var speaker := ""
	var caption := ""
	var transition: StringName = TRANSITION_DISSOLVE
	## contain keeps the whole composition (letterboxed); cover fills the frame and
	## crops around `focus` (0..1 in the image), so the subject stays in view.
	var fit: StringName = FIT_CONTAIN
	var focus := Vector2(0.5, 0.5)
	var tone: StringName = TONE_NIGHT


var id: StringName
var title := ""
var source_path := ""
## Whether the reader may turn back to beats already read in this reading.
var allow_back := true
## Whether skipping to the end is offered on a first reading. Rereading a completed
## sequence may always skip: nothing unread is hidden behind it.
var allow_skip := false
## Whether a completed sequence may be started again (its completion is still
## acknowledged only once).
var repeatable := true
var end_label := "Continue"
var beats: Array[Beat] = []


func beat_count() -> int:
	return beats.size()


func last_index() -> int:
	return beats.size() - 1


func index_of(beat_id: StringName) -> int:
	for i in beats.size():
		if beats[i].id == beat_id:
			return i
	return -1
