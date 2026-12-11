extends SceneTree
## Story Studio bridge: checks an exported library with the ACCEPTED game's own loaders.
## It runs inside the game project (never inside the studio), so every class it uses
## is the game's: LibraryLoader (which also runs the game's ProgressionCheck),
## InterludeLoader and GameSession. Nothing is written except the --out report.
##
##   godot --headless --path <game> --script <studio>/bridge/check_export.gd -- \
##       --library=res://studio_playtest/<slug>/library.json \
##       [--interludes=res://studio_playtest/<slug>/interludes] --out=<absolute .json>
##
## The report also lists the accepted field lists the studio mirrors, so the studio's
## tests can prove its schema mirror still equals the game's.


func _initialize() -> void:
	var args := _args()
	var out: String = args.get("out", "")
	var report := {"format": "archivist_story_studio_bridge", "check": "export", "ok": false}
	var library_path: String = args.get("library", "")
	if library_path.is_empty():
		report["errors"] = ["--library= is required."]
		_finish(report, out)
		return
	var library := LibraryLoader.load_file(library_path)
	report["library_path"] = library_path
	report["library_errors"] = Array(library.errors)
	report["library_ok"] = library.is_ok()
	if library.is_ok():
		report["counts"] = {
			"books": library.books.size(), "maps": library.maps.size(), "artifacts": library.artifacts.size(),
			"characters": library.characters.size(), "cases": library.cases.size(), "events": library.events.size(),
			"calls": library.calls.size(), "encounters": library.encounters.size(), "interludes": library.interludes.size(),
			"chapters": library.story.chapters.size() if library.story else 0,
			"occurrences": library.story.occurrences.size() if library.story else 0,
		}
		report["library_id"] = String(library.library_id)
		var session := GameSession.new(library)
		report["start"] = {
			"day": session.progress.day,
			"phase": String(session.phase()),
			"events_applied": _strings(session.progress.applied_events),
			"expected": _strings(session.expected_arrivals()),
			"available": _strings(session.progress.available_resources.keys()),
		}
	var interlude_path: String = args.get("interludes", "")
	if not interlude_path.is_empty():
		var interludes := InterludeLoader.load_directory(interlude_path)
		report["interlude_errors"] = Array(interludes.errors)
		report["interludes"] = _strings(interludes.sequences.keys())
	report["accepted"] = {
		"predicate": Array(Availability.KEYS),
		"effect": Array(Effects.KEYS),
		"event": Array(EventLoader.TOP_LEVEL_KEYS),
		"case": Array(CaseLoader.TOP_LEVEL_KEYS),
		"solution": Array(CaseLoader.SOLUTION_KEYS),
		"success": Array(CaseLoader.SUCCESS_KEYS),
		"validation_types": [CaseData.EVIDENCE_AND_LOCATION, CaseData.IDENTIFICATION],
		"contact": Array(CharacterLoader.CONTACT_KEYS),
		"appearance": Array(CharacterLoader.APPEARANCE_KEYS),
		"interlude": Array(InterludeLoader.TOP_LEVEL_KEYS),
		"beat": Array(InterludeLoader.BEAT_KEYS),
		"interlude_limits": [InterludeLoader.MAX_BEATS, InterludeLoader.MAX_TEXT_LENGTH, InterludeLoader.MAX_LABEL_LENGTH],
		"save_version": SaveCodec.SAVE_VERSION,
		"story_occurrence_kinds": Array(StoryOccurrence.KINDS).map(func(k: StringName) -> String: return String(k)),
	}
	report["ok"] = library.is_ok() and (report.get("interlude_errors", []) as Array).is_empty()
	_finish(report, out)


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
		if file == null:
			printerr("Could not write %s" % out)
			quit(2)
			return
		file.store_string(text)
		file.close()
	quit(0 if report.get("ok", false) else 1)
