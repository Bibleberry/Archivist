class_name ArrivalDirector
extends Node
## Presents expected visitors' arrivals, one at a time and only at the desk: a
## profile passes the window, then, after a short delay, a knock. Only the knock is
## a game fact (GameSession.announce_arrival); everything before it is transient
## presentation, so nothing about it is saved.
##
## - An arrival starts only while `can_present` says the player is at the desk (no
##   reader, map, close-up, consultation, notebook, calendar or notice is open).
## - If the player leaves the desk before the knock, the arrival is abandoned and
##   presented again from the start when they come back. Nothing is lost or
##   doubled: the visitor is still expected until the knock records them at the door.
## - Who arrives, and in what order, is the session's (first come, first served).
##   The window shows that visitor's own profile (their authored appearance).
##   After a restart an expected visitor's arrival simply starts again.
## - Timing is adjustable (`arrival_seconds`, from `--arrival-seconds=N`, or
##   `--fast-arrivals`) and never advances the day or imposes a deadline.

signal arrival_started(case_id: StringName)
signal knocked(case_id: StringName)

## The owner's initial idea; tune in playtesting.
const DEFAULT_ARRIVAL_SECONDS := 10.0
const FAST_ARRIVAL_SECONDS := 2.0
## How long the profile takes to cross the window, at most.
const PASSING_SECONDS := 3.5

## False makes `_process` leave time alone; tests then call `advance()` themselves.
static var automatic_default := true

## Seconds from the profile appearing to the knock.
var arrival_seconds := DEFAULT_ARRIVAL_SECONDS
var automatic := automatic_default
var session: GameSession
var window: OfficeWindow
## () -> bool: whether the player is at the desk with nothing else open.
var can_present: Callable

var _case_id: StringName = &""
var _elapsed := 0.0


func _process(delta: float) -> void:
	if automatic:
		advance(delta)


## The visitor whose arrival is under way, or &"".
func current_arrival() -> StringName:
	return _case_id


func is_presenting() -> bool:
	return _case_id != &""


## Moves the presentation on by `delta` seconds. Returns the case that knocked, if any.
func advance(delta: float) -> StringName:
	if session == null:
		return &""
	if not (can_present.is_valid() and can_present.call()):
		_abandon()
		return &""
	if _case_id == &"" or session.visit_stage(_case_id) != ProgressState.VISIT_ARRIVING:
		_case_id = session.next_arrival()
		_elapsed = 0.0
		if _case_id == &"":
			_show_passer(-1.0)
			return &""
		_show_profile_of(_case_id)
		arrival_started.emit(_case_id)
	_elapsed += maxf(delta, 0.0)
	var passing := minf(PASSING_SECONDS, arrival_seconds * 0.6)
	_show_passer(_elapsed / passing if _elapsed < passing else -1.0)
	if _elapsed < arrival_seconds:
		return &""
	var arrived := _case_id
	_case_id = &""
	_elapsed = 0.0
	if session.announce_arrival(arrived):
		knocked.emit(arrived)
		return arrived
	return &""


## Leaves the desk mid-arrival: forget the transient part; the visitor stays expected.
func _abandon() -> void:
	if _case_id != &"":
		_case_id = &""
		_elapsed = 0.0
	_show_passer(-1.0)


## The window shows the arriving visitor's own profile.
func _show_profile_of(case_id: StringName) -> void:
	if window == null:
		return
	var inquiry := session.content.inquiry(case_id)
	var person := session.content.character(inquiry.visitor_id) if inquiry else null
	window.set_passer(person.appearance if person else null)


func _show_passer(progress: float) -> void:
	if window:
		window.set_passer_progress(clampf(progress, 0.0, 1.0) if progress >= 0.0 else -1.0)


## Seconds from `--arrival-seconds=N` or `--fast-arrivals`, else the default.
static func seconds_from_command_line() -> float:
	for argument in OS.get_cmdline_user_args():
		if argument == "--fast-arrivals":
			return FAST_ARRIVAL_SECONDS
		if argument.begins_with("--arrival-seconds="):
			var value := argument.trim_prefix("--arrival-seconds=")
			if value.is_valid_float() and value.to_float() >= 0.0:
				return value.to_float()
	return DEFAULT_ARRIVAL_SECONDS
