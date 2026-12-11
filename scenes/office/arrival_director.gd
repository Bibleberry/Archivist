class_name ArrivalDirector
extends Node
## Presents expected visitors' arrivals, one at a time and only at the desk: a
## profile passes the window, then, after a short delay, a knock. Only the knock is
## a game fact (GameSession.announce_arrival); everything before it is transient
## presentation, so nothing about it is saved.
##
## - An arrival starts only while `can_present` says the player is at the desk (no
##   reader, map, close-up, consultation, notebook, calendar or notice is open).
## - One silhouette per visit. If the player leaves the desk (opens a book, a close-up,
##   the doorway, a consultation...) before the knock, the arrival is suspended, not
##   abandoned: the profile is hidden and never passes again for this visit, and no
##   time passes. Interrupted mid-pass, the profile counts as already presented; back
##   at the desk, only the wait that remained after the pass is left (the whole
##   post-pass wait if it was interrupted mid-pass), then the knock. The visitor is
##   still expected until the knock records them at the door, so nothing is lost or
##   doubled. A later appointment by the same person is a new visit with its own pass.
## - Nobody arrives at night (Build 013): the session names no next arrival, and an
##   arrival under way when the evening begins is put off until the morning, when it
##   starts again from the window.
## - Who arrives, and in what order, is the session's (first come, first served).
##   The window shows that visitor's own profile (their authored appearance).
##   After a full restart an expected visitor's arrival simply starts again (the
##   presentation is transient and not saved).
## - Timing: `arrival_seconds` is the whole arrival, from the profile appearing to the
##   knock (default 7.5: a pass of at most 3.5 seconds, then 4 seconds). It is
##   adjustable (`--arrival-seconds=N`, or `--fast-arrivals`) and never advances the
##   day or imposes a deadline. Only time at the desk counts: time away, a paused tree
##   or a suspended app does not use up the wait (a single frame counts for at most
##   `MAX_FRAME_SECONDS`).

signal arrival_started(case_id: StringName)
signal knocked(case_id: StringName)

## How long the profile takes to cross the window, at most.
const PASSING_SECONDS := 3.5
## From the end of the pass to the knock, at the default speed (Build 006 playtest).
const POST_PASS_SECONDS := 4.0
## The whole default arrival: the pass, then the wait.
const DEFAULT_ARRIVAL_SECONDS := PASSING_SECONDS + POST_PASS_SECONDS
const FAST_ARRIVAL_SECONDS := 2.0
## A longer frame (the app was suspended, a debugger stopped it) counts only this much.
const MAX_FRAME_SECONDS := 0.25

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
		advance(minf(delta, MAX_FRAME_SECONDS))


## The visitor whose arrival is under way, or &"".
func current_arrival() -> StringName:
	return _case_id


func is_presenting() -> bool:
	return _case_id != &""


## Moves the presentation on by `delta` seconds. Returns the case that knocked, if any.
func advance(delta: float) -> StringName:
	if session == null:
		return &""
	if _case_id != &"" and (session.visit_stage(_case_id) != ProgressState.VISIT_ARRIVING or session.is_night()):
		# Gone, or the evening began (Build 013): the visitor will come in the morning,
		# with a new arrival of their own then.
		_case_id = &""
		_elapsed = 0.0
	if not (can_present.is_valid() and can_present.call()):
		_suspend()
		return &""
	if _case_id == &"":
		_case_id = session.next_arrival()
		_elapsed = 0.0
		if _case_id == &"":
			_show_passer(-1.0)
			return &""
		_show_profile_of(_case_id)
		arrival_started.emit(_case_id)
	_elapsed += maxf(delta, 0.0)
	var passing := _passing_seconds()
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


## Whether the current visitor's profile has already been shown in full (or counted
## as shown after an interruption), so it will not pass again for this visit.
func profile_presented() -> bool:
	return _case_id != &"" and _elapsed >= _passing_seconds()


## Seconds left before the current visitor knocks (at the desk), or 0 with no arrival.
func seconds_to_knock() -> float:
	return maxf(arrival_seconds - _elapsed, 0.0) if _case_id != &"" else 0.0


## How long the profile takes to cross the window at the current speed.
func _passing_seconds() -> float:
	return minf(PASSING_SECONDS, arrival_seconds * 0.6)


## The player left the desk mid-arrival: hide the profile and keep the arrival. A pass
## that had begun counts as presented, so it is not replayed; no time passes.
func _suspend() -> void:
	if _case_id != &"":
		_elapsed = maxf(_elapsed, _passing_seconds())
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
