class_name WorldPresenter
extends Node
## Build 029: presents the one world's moments in the office, from the session
## (GameSession is the authority; this holds no game state of its own).
##
## At quiet moments it asks the session for the next occurrence and presents it in the
## way its kind asks for:
## - telephone: the call rings through the office telephone (TelephoneHost is only the
##   call's player). Answered to its end: GameSession.complete_call (effects once).
##   Let ring, or hung up early: GameSession.miss_call (it rings again after the day or
##   phase changes; a call that may be returned is offered in the directory).
## - knock: the door is knocked at (one knock sound, and the banner as its visual
##   alternative). Answered: the authored conversation at the door (EncounterView),
##   with the exact context to come back to. "Not now": held, it knocks again later.
## - sound: the authored cue plays (AudioDirector) and the banner captions it; an
##   optional sound may be let pass.
## - interlude: the banner announces it; the illustrated sequence (InterludePlayer)
##   plays and the exact context is restored afterwards.
## - an occurrence with nothing more than its text (a knock or call without a
##   conversation): the banner shows its text until acknowledged.
## Story letters never wait for a quiet moment: they arrive in the drop box at their
## checkpoint (GameSession._act).
##
## On a restart it resumes what was under way: an interlude or a conversation where it
## was, an occurrence still being presented (the telephone rings again, the knock is
## at the door again). A call in progress restarts from its first line: the call's
## position is not saved (documented limitation).

const AUDIO_CONTEXT_DAY := &"ctx_office_day"
const AUDIO_CONTEXT_NIGHT := &"ctx_office_night"
const AUDIO_CONTEXT_AWAY := &"ctx_alternate_place"
const AUDIO_CONTEXT_EVENT := &"ctx_special_event"
## Whether the office's music and ambience follow the world (off in tests, where the
## shared audio state is examined by the audio suite).
static var audio_enabled_default := true

var office: HistorianOffice
var banner: OccurrenceBanner
var encounter_view: EncounterView
var interlude_player: InterludePlayer
var audio: AudioDirector
## What the banner is for: the occurrence ID, or &"" for none.
var _banner_occurrence: StringName = &""
## The banner is showing an occurrence's text after it was taken in.
var _banner_after := false
## A conversation begun at a place (not at the door): where to return.
var _place_conversation := false
var _audio_context: StringName = &""


func setup(p_office: HistorianOffice) -> void:
	office = p_office
	name = "WorldPresenter"
	banner = OccurrenceBanner.new()
	banner.primary_pressed.connect(_on_primary)
	banner.secondary_pressed.connect(_on_secondary)
	office.add_child(banner)
	encounter_view = EncounterView.new()
	encounter_view.exited.connect(_on_conversation_exited)
	office.add_child(encounter_view)
	interlude_player = InterludePlayer.new()
	interlude_player.finished.connect(_on_interlude_finished)
	office.add_child(interlude_player)
	if audio_enabled_default:
		audio = AudioDirector.new()
		audio.name = "WorldAudio"
		add_child(audio)
		audio.load_manifest()


func session() -> GameSession:
	return office.session


## Whether anything of the world is on screen over the office (a modal for the office).
func is_presenting() -> bool:
	return (encounter_view != null and encounter_view.visible) or (interlude_player != null and interlude_player.visible)


func banner_occurrence() -> StringName:
	return _banner_occurrence if banner.visible else &""


func _process(_delta: float) -> void:
	tick()


## One look at the world: keeps the audio context and the telephone's time in step,
## and presents the next occurrence if the office is free for it. Returns the
## occurrence presented, or &"".
func tick() -> StringName:
	var s := session()
	if s == null or office.telephone_host == null:
		return &""
	office.telephone_host.set_time_of_day(TelephoneCallData.TIME_NIGHT if s.is_night() else TelephoneCallData.TIME_DAY)
	_update_audio_context()
	if banner.visible or is_presenting() or s.story == null:
		return &""
	if office.telephone_host.state != TelephoneHost.STATE_IDLE:
		return &""
	var showing := s.occurrence_showing()
	if showing != null:
		# Presented and not yet acknowledged (after a restart): present it again.
		return _represent(showing)
	var next := s.next_occurrence(false)
	if next == null:
		return &""
	var modal := office.is_modal_open()
	if next.kind == StoryOccurrence.KIND_TELEPHONE and next.call != &"":
		# The telephone may ring over a book: its banner disturbs nothing beneath it.
		if office.is_transitioning() or s.seated_case_id() != &"" or office.visitor_view.is_open() or office.doorway_view.is_open():
			return &""
	elif modal:
		return &""
	if not s.present_occurrence(next.id):
		return &""
	return _represent(next)


func _represent(occurrence: StoryOccurrence) -> StringName:
	var s := session()
	match occurrence.kind:
		StoryOccurrence.KIND_TELEPHONE:
			if occurrence.call != &"" and office.telephone_host.calls.has(occurrence.call):
				if office.telephone_host.offer_incoming_call(occurrence.call, false) == &"ringing":
					return occurrence.id
				return &""
		StoryOccurrence.KIND_KNOCK:
			if office.is_modal_open():
				return &""
			office.door.knock()
			office.play_knock()
			_show(occurrence, _cue(occurrence, "Someone knocks at the door."),
				"Answer the door", "Not now")
			return occurrence.id
		StoryOccurrence.KIND_SOUND:
			if office.is_modal_open():
				return &""
			if audio != null and occurrence.audio != &"":
				audio.play_cue(occurrence.audio)
			_show(occurrence, _cue(occurrence, "A sound, somewhere in the building."),
				"Listen", "Let it pass" if occurrence.optional else "")
			return occurrence.id
		StoryOccurrence.KIND_INTERLUDE:
			if office.is_modal_open():
				return &""
			_show(occurrence, _cue(occurrence, occurrence.heading), "Continue")
			return occurrence.id
	if office.is_modal_open():
		return &""
	_banner_after = true
	_show(occurrence, occurrence.heading, "Close", "", occurrence.body)
	return occurrence.id


static func _cue(occurrence: StoryOccurrence, fallback: String) -> String:
	return occurrence.cue if not occurrence.cue.is_empty() else fallback


func _show(occurrence: StoryOccurrence, heading: String, primary: String, secondary := "", text := "") -> void:
	_banner_occurrence = occurrence.id
	banner.show_notice(occurrence.id, heading, text, primary, secondary)


func _on_primary() -> void:
	var s := session()
	var id := _banner_occurrence
	var occurrence := s.content.story.occurrence(id) if s.story != null and id != &"" else null
	banner.hide_notice()
	_banner_occurrence = &""
	if occurrence == null:
		return
	if _banner_after:
		_banner_after = false
		s.acknowledge_occurrence(id)
		return
	match occurrence.kind:
		StoryOccurrence.KIND_KNOCK:
			if occurrence.encounter != &"":
				answer_door(id)
				return
		StoryOccurrence.KIND_INTERLUDE:
			if occurrence.interlude != &"":
				play_interlude(occurrence.interlude)
				return
	# Taken in: what it says is shown until closed; its effects apply once now.
	if s.acknowledge_occurrence(id):
		_banner_after = false
		_banner_occurrence = &""
		if not occurrence.body.is_empty():
			banner.show_notice(&"after", occurrence.heading, occurrence.body, "Close")


func _on_secondary() -> void:
	var s := session()
	var id := _banner_occurrence
	var occurrence := s.content.story.occurrence(id) if s.story != null and id != &"" else null
	banner.hide_notice()
	_banner_occurrence = &""
	if occurrence == null:
		return
	if occurrence.optional and occurrence.kind == StoryOccurrence.KIND_SOUND:
		s.let_occurrence_pass(id)
	else:
		s.hold_occurrence(id)


# --- Conversations ------------------------------------------------------------------

## Opens the door to a knock and begins its conversation.
func answer_door(occurrence_id: StringName) -> bool:
	var s := session()
	var origin := office.capture_context()
	if not s.begin_door_conversation(occurrence_id, origin):
		office.restore_context(origin)
		return false
	_place_conversation = false
	return _open_conversation("At the office door")


## Speaks with a person at the current place (a feature with an encounter).
func speak_with(feature_id: StringName) -> bool:
	var s := session()
	var origin := {"location": String(s.location_id()), "viewpoint": String(s.current_viewpoint().id) if s.current_viewpoint() else "",
		"feature": String(feature_id)}
	if not s.begin_place_conversation(feature_id, origin):
		return false
	_place_conversation = true
	return _open_conversation(s.current_location().name if s.current_location() else "")


func _open_conversation(place_title: String) -> bool:
	var s := session()
	if not encounter_view.open(s.progress.encounters, s.content.people(), place_title):
		return false
	if audio != null:
		audio.push_special_event(AUDIO_CONTEXT_EVENT)
	return true


func _on_conversation_exited(exit: EncounterState.Exit) -> void:
	var s := session()
	encounter_view.hide()
	if audio != null:
		audio.pop_special_event()
	var origin := s.finish_conversation(exit)
	if _place_conversation or origin.has("location"):
		_place_conversation = false
		office.location_view.refresh()
		return
	office.restore_context(origin)
	office.render_after_world()


# --- Interludes ----------------------------------------------------------------------

func play_interlude(interlude_id: StringName) -> bool:
	var s := session()
	var origin := office.capture_context()
	if not s.begin_interlude(interlude_id, origin):
		office.restore_context(origin)
		return false
	if not interlude_player.open(s.progress.interludes):
		return false
	if audio != null:
		audio.push_special_event(AUDIO_CONTEXT_EVENT)
	return true


func _on_interlude_finished(sequence_id: StringName, origin: Dictionary) -> void:
	var s := session()
	interlude_player.hide()
	if audio != null:
		audio.pop_special_event()
	s.settle_interlude(sequence_id)
	if origin.has("location"):
		office.location_view.refresh()
	else:
		office.restore_context(origin)
	office.render_after_world()


## After a restart: an interlude or conversation under way is shown where it was.
func resume() -> void:
	var s := session()
	if s == null:
		return
	if s.in_interlude():
		interlude_player.open(s.progress.interludes)
	elif s.in_conversation():
		var record := s.progress.encounters.active_record()
		_place_conversation = record != null and s.content.encounter(record.encounter) != null \
			and s.content.encounter(record.encounter).presentation == EncounterData.PRESENTATION_PLACE
		_open_conversation("" if not _place_conversation else (s.current_location().name if s.current_location() else ""))


# --- Telephone (the session decides; the host plays the call) ---------------------------

func on_call_ended(call_id: StringName, outcome_id: StringName) -> void:
	session().complete_call(call_id, outcome_id)


func on_call_missed(call_id: StringName) -> void:
	session().miss_call(call_id)


# --- Audio -----------------------------------------------------------------------------

func _update_audio_context() -> void:
	if audio == null:
		return
	var s := session()
	var wanted := AUDIO_CONTEXT_AWAY if s.is_away() else (AUDIO_CONTEXT_NIGHT if s.is_night() else AUDIO_CONTEXT_DAY)
	if wanted != _audio_context:
		_audio_context = wanted
		audio.set_context(wanted)
