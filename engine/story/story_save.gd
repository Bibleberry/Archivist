class_name StorySave
extends RefCounted
## Prototype serialization for the story workshop (docs/story_workshop.md §4).
##
## Deliberately separate from the production SaveCodec and save slot: it stores the
## story state plus the ProgressState facts the story reads and writes (day, inquiries,
## flags, unlocks) and the harness phase. Production integration would add the
## `story` object to the existing save instead (see the integration note). Loading
## validates every ID and state against the manifest and refuses, never half-applies.

const FORMAT := "archivist_story_workshop"
const VERSION := 1


static func to_dict(director: StoryDirector, extra: Dictionary = {}) -> Dictionary:
	var p := director.progress
	return {
		"format": FORMAT, "version": VERSION, "story": String(director.book.id),
		"progress": {
			"day": p.day,
			"received_cases": _strings(p.received_cases),
			"resolved_cases": _strings(p.resolved_cases),
			"explicitly_unlocked_cases": _strings(p.explicitly_unlocked_cases),
			"available_resources": _strings(p.available_resources.keys()),
			"story_flags": p.story_flags.duplicate(),
		},
		"phase": String(director.phase_source.current_phase()),
		"state": state_to_dict(director.state),
		"extra": extra,
	}


## The story state alone (Build 029: also the game save's `progress.story`).
static func state_to_dict(s: StoryState) -> Dictionary:
	var records := {}
	for id in s.records:
		records[String(id)] = (s.records[id] as StoryState.Record).to_dict()
	var reached := []
	for id in s.reached_chapters:
		reached.append({"id": String(id), "day": s.reached_chapters[id]})
	var log := []
	for e in s.log:
		log.append({"day": e["day"], "what": String(e["what"]), "id": String(e["id"])})
	return {
		"current_chapter": String(s.current_chapter), "reached_chapters": reached,
		"checkpoint_number": s.checkpoint_number, "records": records, "log": log,
	}


static func to_json(director: StoryDirector, extra: Dictionary = {}) -> String:
	return JSON.stringify(to_dict(director, extra), "\t", false)


class Loaded:
	extends RefCounted
	var progress: ProgressState
	var state: StoryState
	var phase: StringName
	var extra: Dictionary = {}
	var errors: PackedStringArray = []

	func is_ok() -> bool:
		return errors.is_empty() and state != null


static func from_json(text: String, book: StoryBook) -> Loaded:
	var out := Loaded.new()
	var data: Variant = ContentChecks.parse_json_object(text, "story save", out.errors)
	if data == null:
		return out
	return from_dict(data, book)


static func from_dict(data: Dictionary, book: StoryBook) -> Loaded:
	var out := Loaded.new()
	var e := out.errors
	if data.get("format") != FORMAT or not ContentChecks.is_integer(data.get("version")) or int(data["version"]) != VERSION:
		e.append("Not a version %d story workshop save." % VERSION)
		return out
	if data.get("story") != String(book.id):
		e.append("The save belongs to story %s, not %s." % [data.get("story"), book.id])
		return out
	var p := ProgressState.new()
	var raw_p: Variant = data.get("progress")
	if not raw_p is Dictionary:
		e.append("progress must be an object.")
		return out
	if not (ContentChecks.is_integer(raw_p.get("day")) and int(raw_p["day"]) >= 1):
		e.append("progress.day must be a positive integer.")
	else:
		p.day = int(raw_p["day"])
	for key in ["received_cases", "resolved_cases", "explicitly_unlocked_cases"]:
		var into: Array[StringName] = p.get(key)
		for id: Variant in _array(raw_p.get(key), "progress." + key, e):
			if not (id is String and book.known_cases.has(StringName(id))):
				e.append("progress.%s: unknown inquiry %s." % [key, ContentChecks.describe(id)])
			elif not into.has(StringName(id)):
				into.append(StringName(id))
	for id in p.resolved_cases:
		if not p.received_cases.has(id):
			e.append("progress: %s is resolved but was never received." % id)
	for id: Variant in _array(raw_p.get("available_resources"), "progress.available_resources", e):
		if id is String:
			p.available_resources[StringName(id)] = true
	var flags: Variant = raw_p.get("story_flags", {})
	if Effects.check_flags(flags, "progress.story_flags", e):
		p.story_flags = (flags as Dictionary).duplicate()
	out.progress = p

	var ph: Variant = data.get("phase")
	if ph is String and StoryPhaseSource.KNOWN_PHASES.has(StringName(ph)):
		out.phase = StringName(ph)
	else:
		e.append("phase must be one of %s." % ", ".join(StoryPhaseSource.KNOWN_PHASES))

	var s := state_from_dict(data.get("state"), book, e, 1)
	var extra: Variant = data.get("extra", {})
	out.extra = extra if extra is Dictionary else {}
	if e.is_empty():
		out.state = s
	return out


## Reads a story state against its manifest, appending to `e` for anything that does
## not fit. `max_showing` limits how many occurrences may be presented at once (the
## workshop shows one; the game also keeps story letters waiting in the drop box, so
## it passes -1 for no limit). Returns the state (meaningful only if nothing was added
## to `e`).
static func state_from_dict(raw_s: Variant, book: StoryBook, e: PackedStringArray, max_showing := 1) -> StoryState:
	var s := StoryState.new()
	if not raw_s is Dictionary:
		e.append("state must be an object.")
		return s
	for entry: Variant in _array(raw_s.get("reached_chapters"), "state.reached_chapters", e):
		if not (entry is Dictionary and entry.get("id") is String and book.chapter(StringName(entry["id"])) != null
				and ContentChecks.is_integer(entry.get("day"))):
			e.append("state.reached_chapters: invalid entry %s." % ContentChecks.describe(entry))
		else:
			s.reached_chapters[StringName(entry["id"])] = int(entry["day"])
	# Chapters are entered in order, never skipped.
	var i := 0
	for id in s.reached_chapters:
		if book.chapters.size() <= i or book.chapters[i].id != id:
			e.append("state.reached_chapters must be the manifest's chapters in order.")
			break
		i += 1
	var cur: Variant = raw_s.get("current_chapter", "")
	if cur is String and (cur == "" and s.reached_chapters.is_empty() or s.reached_chapters.keys().back() == StringName(cur)):
		s.current_chapter = StringName(cur)
	else:
		e.append("state.current_chapter must be the last chapter reached.")
	if ContentChecks.is_integer(raw_s.get("checkpoint_number")) and int(raw_s["checkpoint_number"]) >= 0:
		s.checkpoint_number = int(raw_s["checkpoint_number"])
	else:
		e.append("state.checkpoint_number must be a non-negative integer.")
	var records: Variant = raw_s.get("records")
	if not records is Dictionary:
		e.append("state.records must be an object.")
	else:
		var showing := 0
		for id: Variant in records:
			var o := book.occurrence(StringName(id)) if id is String else null
			var rd: Variant = records[id]
			if o == null:
				e.append("state.records: unknown occurrence %s." % ContentChecks.describe(id))
				continue
			if not rd is Dictionary:
				e.append("state.records.%s must be an object." % id)
				continue
			var r := StoryState.Record.new()
			var st: Variant = rd.get("state")
			if not (st is String and StoryState.STATES.has(StringName(st))):
				e.append("state.records.%s.state is invalid." % id)
				continue
			r.state = StringName(st)
			var held: Variant = rd.get("held_at", "")
			if held is String:
				r.held_at = held
			else:
				e.append("state.records.%s.held_at must be a string." % id)
			for key in ["queued_at", "eligible_day", "presented_day", "acknowledged_day", "count"]:
				if not (ContentChecks.is_integer(rd.get(key)) and int(rd[key]) >= 0):
					e.append("state.records.%s.%s must be a non-negative integer." % [id, key])
				else:
					r.set(key, int(rd[key]))
			var limit := maxi(o.repeat_limit, 1)
			if r.count > limit:
				e.append("state.records.%s happened %d times; its limit is %d." % [id, r.count, limit])
			if r.state == StoryState.PASSED and not o.optional:
				e.append("state.records.%s was let pass but is not optional." % id)
			if r.state == StoryState.ACKNOWLEDGED and (r.count < 1 or r.acknowledged_day < 1):
				e.append("state.records.%s is acknowledged without having been presented." % id)
			if r.state == StoryState.PRESENTED:
				showing += 1
			s.records[StringName(id)] = r
		if max_showing >= 0 and showing > max_showing:
			e.append("state.records: more than one occurrence is being shown.")
	for entry: Variant in _array(raw_s.get("log"), "state.log", e):
		if entry is Dictionary and entry.get("what") is String and entry.get("id") is String \
				and ContentChecks.is_integer(entry.get("day")):
			s.log.append({"day": int(entry["day"]), "what": StringName(entry["what"]), "id": StringName(entry["id"])})
		else:
			e.append("state.log: invalid entry.")
	return s



static func _strings(ids: Array) -> Array:
	var out := []
	for id: Variant in ids:
		out.append(String(id))
	return out


static func _array(raw: Variant, label: String, errors: PackedStringArray) -> Array:
	if raw == null:
		return []
	if not raw is Array:
		errors.append("%s must be an array." % label)
		return []
	return raw
