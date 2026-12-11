extends SceneTree
## Story Studio bridge: builds a scenario save by PLAYING a path through the accepted
## game rules (GameSession), never by writing state directly. Each step is an ordinary
## player action: begin the evening, start the next day, take on a visitor's inquiry,
## or ask a visitor back, read the solution's evidence, collect it, propose the place
## and present the findings. The save is SaveCodec.encode() of the session, checked
## with SaveCodec.decode() against the same library before it is reported as usable.
##
##   godot --headless --path <game> --script <studio>/bridge/play_scenario.gd -- \
##       --library=res://studio_playtest/<slug>/library.json --plan=<absolute .json> \
##       --save=user://studio_<name>.json --out=<absolute .json>
##
## Plan: {"moves": [{"do": "evening"}, {"do": "next_day"}, {"do": "take_on", "case": id},
## {"do": "resolve", "case": id, "solution": 0}, ...]}. Provisional steps (place and
## action triggers) are refused: the accepted game cannot perform them.
## The save must be user://studio_*.json; the player's own slots are never touched.

var session: GameSession
var library: LibraryLoader.Result
var trace: Array = []


func _initialize() -> void:
	var args := _args()
	var report := {"format": "archivist_story_studio_bridge", "check": "scenario", "ok": false, "steps": trace}
	var out: String = args.get("out", "")
	var save_path: String = args.get("save", "")
	var problem := _check_save_path(save_path)
	if not problem.is_empty():
		report["errors"] = [problem]
		_finish(report, out)
		return
	library = LibraryLoader.load_file(args.get("library", ""))
	if not library.is_ok():
		report["errors"] = ["The library did not load in the game:"] + Array(library.errors)
		_finish(report, out)
		return
	var plan: Variant = JSON.parse_string(FileAccess.get_file_as_string(args.get("plan", "")))
	if not plan is Dictionary or not (plan as Dictionary).get("moves") is Array:
		report["errors"] = ["The plan is not a {\"moves\": [...]} object."]
		_finish(report, out)
		return
	session = GameSession.new(library)
	_note("start", "", true, "Day 1 begins.")
	for move: Variant in plan["moves"]:
		if not move is Dictionary or not _play(move):
			report["errors"] = ["Step %d could not be played by the game's rules; see the trace." % trace.size()]
			report["state"] = _state()
			_finish(report, out)
			return
	var data := SaveCodec.encode(session)
	var decoded := SaveCodec.decode(data, library)
	if not decoded.is_ok():
		report["errors"] = ["The game did not accept its own save:"] + Array(decoded.errors)
		_finish(report, out)
		return
	var text := JSON.stringify(data, "  ", false)
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		report["errors"] = ["Could not write %s." % save_path]
		_finish(report, out)
		return
	file.store_string(text)
	file.close()
	# A stale backup of an earlier scenario under the same name must not be offered.
	var backup := save_path.trim_suffix(".json") + ".backup.json"
	if FileAccess.file_exists(backup):
		DirAccess.remove_absolute(backup)
	report["ok"] = true
	report["save"] = save_path
	report["save_file"] = ProjectSettings.globalize_path(save_path)
	report["state"] = _state()
	_finish(report, out)


static func _check_save_path(path: String) -> String:
	if not (path.begins_with("user://studio_") and path.ends_with(".json")):
		return "The scenario save must be a user://studio_<name>.json path (got %s); the player's saves are never written." % path
	if path.get_file().contains("/") or path.trim_prefix("user://").contains("/"):
		return "The scenario save must sit directly in user:// (got %s)." % path
	return ""


func _play(move: Dictionary) -> bool:
	var kind: String = move.get("do", "")
	var case_id := StringName(move.get("case", ""))
	var day := session.progress.day
	match kind:
		"evening":
			var change := session.begin_night(day)
			return _note(kind, "", change.ok, "Evening of day %d%s." % [day, _events(change.events)])
		"next_day":
			var change := session.advance_day(day)
			return _note(kind, "", change.ok, "Day %d begins%s." % [change.day, _events(change.events)])
		"take_on":
			var ok := session.announce_arrival(case_id) and session.seat_visitor(case_id) and session.receive_case(case_id)
			return _note(kind, case_id, ok, "Took on %s." % case_id if ok else "Could not take on %s (visit: %s)." % [case_id, session.visit_stage(case_id)])
		"resolve":
			return _resolve(case_id, int(move.get("solution", 0)))
	return _note(kind, String(move.get("target", "")), false,
		"“%s” is a provisional step (Build 015 owns place and action triggers); the accepted game cannot perform it." % kind)


func _resolve(case_id: StringName, index: int) -> bool:
	var inquiry := library.inquiry(case_id)
	if inquiry == null or index < 0 or index >= inquiry.solutions.size():
		return _note("resolve", case_id, false, "No solution %d for %s." % [index + 1, case_id])
	if session.request_return(case_id) != GameSession.ReturnRequest.REQUESTED \
			or not session.announce_arrival(case_id) or not session.seat_visitor(case_id):
		return _note("resolve", case_id, false, "Could not ask the visitor of %s back." % case_id)
	var solution := inquiry.solutions[index]
	for evidence in solution.required_evidence:
		if not _read(evidence) or not session.collect_evidence(case_id, evidence):
			return _note("resolve", case_id, false, "Could not read and collect %s." % evidence)
	if solution.map_id != &"":
		if not (session.record_map_viewed(solution.map_id) and session.inspect_pin(solution.map_id, solution.pin_id)
				and session.propose_location(case_id, solution.map_id, solution.pin_id)):
			return _note("resolve", case_id, false, "Could not propose %s on %s." % [solution.pin_id, solution.map_id])
	var submission := session.submit_findings(case_id)
	var resolved := submission.outcome == GameSession.SubmitOutcome.RESOLVED
	return _note("resolve", case_id, resolved, ("Resolved %s with solution %d%s." % [case_id, index + 1, _events(submission.events)])
		if resolved else "The game did not accept the findings for %s." % case_id)


## Reads what a player would read before collecting it.
func _read(evidence: StringName) -> bool:
	if String(evidence).begins_with("view_"):
		return session.record_face_viewed(library.artifact_of_view(evidence), evidence)
	if ScriptureCorpus.is_reference(evidence):
		var passage := library.scripture().resolve(evidence)
		if not passage.is_valid():
			return false
		return session.record_scripture_viewed(library.scripture_volume_id, passage.verse_ids()[0])
	return session.record_page_viewed(library.book_of_page(evidence), evidence)


func _events(events: Array) -> String:
	if events.is_empty():
		return ""
	var ids: PackedStringArray = []
	for event: EventData in events:
		ids.append(String(event.id))
	return " (events: %s)" % ", ".join(ids)


func _note(kind: String, target: String, ok: bool, text: String) -> bool:
	trace.append({"do": kind, "target": target, "ok": ok, "text": text,
		"day": session.progress.day if session else 1, "phase": String(session.phase()) if session else "day"})
	return ok


func _state() -> Dictionary:
	return {
		"day": session.progress.day,
		"phase": String(session.phase()),
		"open": _strings(session.open_case_ids()),
		"resolved": _strings(session.progress.resolved_cases),
		"expected": _strings(session.expected_arrivals()),
		"events_applied": Array(session.progress.applied_events).map(func(id: StringName) -> String: return String(id)),
		"flags": session.progress.story_flags.duplicate(),
		"in_tray": _strings(session.stored_resources(BookData.STORAGE_CORRESPONDENCE)),
		# Build 029: the game's story (chapters and the occurrence the office would present).
		"chapter": String(session.story.current_chapter().id) if session.story != null and session.story.current_chapter() != null else "",
		"next_occurrence": String(session.next_occurrence(false).id) if session.story != null and session.next_occurrence(false) != null else "",
	}


func _strings(values: Variant) -> Array:
	var out: Array = []
	for value: Variant in values:
		out.append(String(value))
	out.sort()
	return out


func _args() -> Dictionary:
	var parsed := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var parts := arg.trim_prefix("--").split("=", true, 1)
			parsed[parts[0]] = parts[1]
	return parsed


func _finish(report: Dictionary, out: String) -> void:
	var text := JSON.stringify(report, "  ", false) + "\n"
	if out.is_empty():
		print(text)
	else:
		var file := FileAccess.open(out, FileAccess.WRITE)
		if file != null:
			file.store_string(text)
			file.close()
	quit(0 if report.get("ok", false) else 1)
