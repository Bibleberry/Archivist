class_name StoryValidator
extends RefCounted
## Authoring checks for a story manifest (docs/story_workshop.md §5): only what is
## mechanically checkable, never a judgement of the story. Each finding has a stable
## code so tests and authors can rely on it:
## - unknown_id: a case, chapter, occurrence or item that nothing defines;
## - duplicate_id / duplicate_occurrence: an ID used twice, or two occurrences with
##   the same condition, scope, presentation and text;
## - impossible: a prerequisite that can never hold (min_day after max_day, a chapter
##   condition naming a chapter that cannot be current then, an occurrence waiting
##   on itself or on a cycle, a flag value no effect ever sets, an inquiry required
##   both open and resolved, a chapter before the last with no exit);
## - ambiguous_order: two occurrences that become eligible under the same condition
##   in the same scope with no `sequence` to tell them apart (a warning: manifest
##   order still decides, deterministically, but perhaps not as the author meant).

const UNKNOWN_ID := &"unknown_id"
const DUPLICATE_ID := &"duplicate_id"
const DUPLICATE_OCCURRENCE := &"duplicate_occurrence"
const IMPOSSIBLE := &"impossible"
const AMBIGUOUS_ORDER := &"ambiguous_order"


class Report:
	extends RefCounted
	## {code, message}
	var errors: Array[Dictionary] = []
	var warnings: Array[Dictionary] = []

	func is_ok() -> bool:
		return errors.is_empty()

	func codes() -> Array[StringName]:
		var out: Array[StringName] = []
		for e in errors:
			out.append(e["code"])
		for w in warnings:
			out.append(w["code"])
		return out

	func lines() -> PackedStringArray:
		var out: PackedStringArray = []
		for e in errors:
			out.append("ERROR %s: %s" % [e["code"], e["message"]])
		for w in warnings:
			out.append("WARNING %s: %s" % [w["code"], w["message"]])
		return out


## `known_cases` / `known_items`: IDs defined elsewhere (the production library);
## the manifest's own known_cases are always included. `initial_flags`: flags that
## hold before any story effect (e.g. set by production cases).
static func validate(book: StoryBook, known_cases: Array[StringName] = [],
		known_items: Array[StringName] = [], initial_flags: Dictionary = {},
		check_items := false, settable_flags: Dictionary = {}) -> Report:
	var report := Report.new()
	var cases: Dictionary[StringName, bool] = {}
	for c in known_cases:
		cases[c] = true
	for c in book.known_cases:
		cases[c] = true
	for d in book.duplicate_ids:
		_err(report, DUPLICATE_ID, "%s is defined more than once." % d)

	# Flags any effect can set, with the values it can set them to.
	var settable: Dictionary = {}
	for flag: Variant in initial_flags:
		settable[flag] = [initial_flags[flag]]
	# Build 029: flags set by the rest of the library (cases, events, discoveries,
	# conversations, replies), flag -> [values].
	for flag: Variant in settable_flags:
		if not settable.has(flag):
			settable[flag] = []
		(settable[flag] as Array).append_array(settable_flags[flag])
	var all_effects: Array[Effects] = []
	for ch in book.chapters:
		all_effects.append(ch.on_enter)
	for o in book.occurrences:
		all_effects.append(o.effects)
	for e in all_effects:
		for flag: Variant in e.set_flags:
			if not settable.has(flag):
				settable[flag] = []
			(settable[flag] as Array).append(e.set_flags[flag])

	var last := book.chapters.size() - 1
	for ch in book.chapters:
		var where := "chapter %s" % ch.id
		if ch.exit == null and ch.index < last:
			_err(report, IMPOSSIBLE, "%s has no exit, so %s can never be reached." % [where, book.chapters[ch.index + 1].id])
		_check_effects(report, ch.on_enter, where, cases, known_items, check_items)
		# Entrance is evaluated while the previous chapter is current.
		_check_condition(report, ch.entrance, where + " entrance", book, cases, settable,
			book.chapters[ch.index - 1].id if ch.index > 0 else &"", ch.index - 1)
		if ch.exit != null:
			_check_condition(report, ch.exit, where + " exit", book, cases, settable, ch.id, ch.index)

	for o in book.occurrences:
		var where := "occurrence %s" % o.id
		var scope_index := -1
		if o.chapter != &"":
			var sc := book.chapter(o.chapter)
			if sc == null:
				_err(report, UNKNOWN_ID, "%s is scoped to unknown chapter %s." % [where, o.chapter])
			else:
				scope_index = sc.index
		_check_condition(report, o.condition, where, book, cases, settable, o.chapter, scope_index)
		_check_effects(report, o.effects, where, cases, known_items, check_items)
		if o.condition.after_occurrence == o.id and not o.is_recurring():
			_err(report, IMPOSSIBLE, "%s waits for its own acknowledgement." % where)
		var target := book.occurrence(o.condition.after_occurrence)
		if target != null and scope_index >= 0 and target.chapter != &"":
			var tc := book.chapter(target.chapter)
			if tc != null and tc.index > scope_index:
				_err(report, IMPOSSIBLE, "%s (in %s) waits for %s, which can only happen in the later %s." % [
					where, o.chapter, target.id, target.chapter])
	_check_cycles(report, book)
	_check_order_and_duplicates(report, book)
	return report


static func _check_condition(report: Report, c: Availability, where: String, book: StoryBook,
		cases: Dictionary[StringName, bool], settable: Dictionary, current: StringName, current_index: int) -> void:
	if c == null:
		return
	if c.max_day > 0 and c.min_day > c.max_day:
		_err(report, IMPOSSIBLE, "%s needs day >= %d and day <= %d." % [where, c.min_day, c.max_day])
	for id in c.required_resolved_cases + c.required_open_cases:
		if not cases.has(id):
			_err(report, UNKNOWN_ID, "%s names unknown inquiry %s." % [where, id])
	for id in c.required_open_cases:
		if c.required_resolved_cases.has(id):
			_err(report, IMPOSSIBLE, "%s needs %s both open and resolved." % [where, id])
	for flag: Variant in c.required_flags:
		if not settable.has(flag):
			_err(report, IMPOSSIBLE, "%s needs flag %s, which nothing sets." % [where, flag])
		elif not (settable[flag] as Array).has(c.required_flags[flag]):
			_err(report, IMPOSSIBLE, "%s needs flag %s = %s, a value nothing sets." % [
				where, flag, JSON.stringify(c.required_flags[flag])])
	for key: StringName in [&"in_chapter", &"chapter_reached"]:
		var ref: StringName = c.get(key)
		if ref == &"":
			continue
		var rc := book.chapter(ref)
		if rc == null:
			_err(report, UNKNOWN_ID, "%s names unknown chapter %s." % [where, ref])
			continue
		if key == &"in_chapter" and current != &"" and ref != current:
			_err(report, IMPOSSIBLE, "%s requires %s to be current, but it is only evaluated during %s." % [where, ref, current])
		if key == &"chapter_reached" and current_index >= 0 and rc.index > current_index:
			_err(report, IMPOSSIBLE, "%s requires the later %s to have been reached." % [where, ref])
	if c.after_occurrence != &"" and book.occurrence(c.after_occurrence) == null:
		_err(report, UNKNOWN_ID, "%s waits for unknown occurrence %s." % [where, c.after_occurrence])


static func _check_effects(report: Report, e: Effects, where: String, cases: Dictionary[StringName, bool],
		known_items: Array[StringName], check_items: bool) -> void:
	for id in e.unlock_cases:
		if not cases.has(id):
			_err(report, UNKNOWN_ID, "%s unlocks unknown inquiry %s." % [where, id])
	if check_items:
		for id in e.unlock_items:
			if not known_items.has(id):
				_err(report, UNKNOWN_ID, "%s unlocks unknown item %s." % [where, id])


static func _check_cycles(report: Report, book: StoryBook) -> void:
	for start in book.occurrences:
		var seen: Array[StringName] = [start.id]
		var cur := start
		while cur != null and cur.condition.after_occurrence != &"":
			var nxt := cur.condition.after_occurrence
			if nxt == start.id:
				# Report each cycle once: from its alphabetically first member.
				var names: PackedStringArray = []
				for id in seen:
					names.append(String(id))
				names.sort()
				if seen.size() > 1 and String(start.id) == names[0]:
					_err(report, IMPOSSIBLE, "occurrences %s wait for each other in a cycle." % " -> ".join(seen))
				break
			if seen.has(nxt):
				break
			seen.append(nxt)
			cur = book.occurrence(nxt)


static func _check_order_and_duplicates(report: Report, book: StoryBook) -> void:
	var n := book.occurrences.size()
	for i in n:
		for j in range(i + 1, n):
			var a := book.occurrences[i]
			var b := book.occurrences[j]
			if a.id == b.id or a.chapter != b.chapter:
				continue
			if a.condition.describe() != b.condition.describe():
				continue
			if a.kind == b.kind and a.heading == b.heading and a.body == b.body:
				_err(report, DUPLICATE_OCCURRENCE, "%s and %s are the same occurrence twice." % [a.id, b.id])
			elif a.sequence == b.sequence:
				report.warnings.append({"code": AMBIGUOUS_ORDER, "message":
					"%s and %s become eligible together (%s) with no distinct sequence; manifest order decides." % [
						a.id, b.id, a.condition.describe()]})


static func _err(report: Report, code: StringName, message: String) -> void:
	report.errors.append({"code": code, "message": message})
