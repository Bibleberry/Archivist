class_name JournalState
extends RefCounted
## Build 024: the intern's personal research journal. Pure state, no scene, no file.
##
## A journal holds freely written entries: an optional heading the player chose, a
## body of plain text, an optional inquiry the player chose to file it under, and
## references the player chose to attach (pages, passages, faces, places, people,
## conversations). It is deliberately separate from everything that counts: writing,
## editing or deleting a note never collects evidence, proposes a place, solves an
## inquiry, unlocks anything, advances time or touches GameSession at all. Nothing in
## the journal is generated: no summaries, deductions, tasks or suggestions.
##
## Edits go through a draft: begin_edit() copies an entry into `draft`, typing changes
## only the draft (which is saved, so a relaunch mid-sentence loses nothing), and
## keep_draft() writes it into the entry. discard_draft() is the only way to lose
## typed text, and the panel asks first. Deleting sets an entry aside (restorable);
## only purge() of an entry already set aside removes it, and the panel asks first.
##
## Text is stored as typed, less control characters, and capped at the limits below.
## It is never markup. References keep the label they had when attached, so a
## reference whose source later disappears still reads sensibly.
##
## Persistence: to_dict() / JournalState.from_dict() (FORMAT_VERSION). The host decides
## where it is written; a future production save would carry it as one section.

signal changed

const FORMAT_VERSION := 1
const MAX_ENTRIES := 400
const MAX_HEADING := 120
const MAX_BODY := 20000
const MAX_REFERENCES := 24
const MAX_LABEL := 160

## How the entry list is ordered. Chronological is the default; the index orders by
## heading (entries without one fall back to their first line), A to Z.
const ORDER_CHRONOLOGICAL := &"chronological"
const ORDER_INDEX := &"index"
const ORDERS: Array[StringName] = [ORDER_CHRONOLOGICAL, ORDER_INDEX]
## Filters: every kept entry, those filed under no inquiry, or one inquiry (its ID).
const FILTER_ALL := &""
const FILTER_UNFILED := &"unfiled"

## Reference kinds. A host offers a kind only if it has a provider for it.
const KIND_PAGE := &"page"
const KIND_PASSAGE := &"passage"
const KIND_FACE := &"face"
const KIND_PLACE := &"place"
const KIND_PERSON := &"person"
const KIND_CONVERSATION := &"conversation"
const KINDS: Array[StringName] = [KIND_PAGE, KIND_PASSAGE, KIND_FACE, KIND_PLACE, KIND_PERSON, KIND_CONVERSATION]

## A player-chosen pointer to something already encountered. `target` is the stable
## content ID (page, passage reference, face, "map_id/pin_id", character, case);
## `label` is how it read when attached.
class Reference:
	extends RefCounted
	var kind: StringName
	var target: StringName
	var label := ""
	var noted_day := 1

	func _init(p_kind: StringName = &"", p_target: StringName = &"", p_label := "", p_day := 1) -> void:
		kind = p_kind
		target = p_target
		label = JournalState.clean_line(p_label, JournalState.MAX_LABEL)
		noted_day = p_day

	func key() -> String:
		return "%s:%s" % [kind, target]

	func copy() -> Reference:
		return Reference.new(kind, target, label, noted_day)

	func to_dict() -> Dictionary:
		return {"kind": String(kind), "target": String(target), "label": label, "noted_day": noted_day}


class Entry:
	extends RefCounted
	var id: StringName
	var heading := ""
	var body := ""
	## The inquiry the player filed this under (a case ID), or &"" for none.
	var case_id: StringName = &""
	## How that inquiry was named when it was chosen, for when it can no longer be found.
	var case_label := ""
	var references: Array[Reference] = []
	## Order of creation (never reused) and the in-game day it was written / last kept.
	var serial := 0
	var created_day := 1
	var edited_day := 1
	var revisions := 0
	## Set aside (deleted, restorable) and on which day.
	var set_aside := false
	var set_aside_day := 0

	## The heading, or the first line of the body, for lists and the index.
	func title() -> String:
		if not heading.is_empty():
			return heading
		for line in body.split("\n"):
			var trimmed := line.strip_edges()
			if not trimmed.is_empty():
				return trimmed.left(80) + ("…" if trimmed.length() > 80 else "")
		return "(blank page)"

	func has_reference(kind: StringName, target: StringName) -> bool:
		for reference in references:
			if reference.kind == kind and reference.target == target:
				return true
		return false

	func copy() -> Entry:
		var other := Entry.new()
		other.id = id
		other.heading = heading
		other.body = body
		other.case_id = case_id
		other.case_label = case_label
		for reference in references:
			other.references.append(reference.copy())
		other.serial = serial
		other.created_day = created_day
		other.edited_day = edited_day
		other.revisions = revisions
		other.set_aside = set_aside
		other.set_aside_day = set_aside_day
		return other

	func same_text(other: Entry) -> bool:
		if other == null or heading != other.heading or body != other.body or case_id != other.case_id \
				or references.size() != other.references.size():
			return false
		for i in references.size():
			if references[i].key() != other.references[i].key():
				return false
		return true

	func to_dict() -> Dictionary:
		var refs: Array = []
		for reference in references:
			refs.append(reference.to_dict())
		return {"id": String(id), "heading": heading, "body": body, "case_id": String(case_id), "case_label": case_label,
			"references": refs, "serial": serial, "created_day": created_day, "edited_day": edited_day,
			"revisions": revisions, "set_aside": set_aside, "set_aside_day": set_aside_day}


## Entries in creation order (set-aside ones included, flagged).
var entries: Array[Entry] = []
var next_serial := 1
## The entry being edited, as a copy, or null. `draft_is_new` marks an entry created by
## new_entry() and not yet kept: discarding it removes it rather than leaving a blank.
var draft: Entry
var draft_is_new := false
## Where the reader was in the journal, so reopening returns there.
var view_entry: StringName = &""
var view_scroll := 0.0
var view_caret := 0
var order: StringName = ORDER_CHRONOLOGICAL
var filter: StringName = FILTER_ALL
var showing_set_aside := false


# --- Text safety -----------------------------------------------------------------------

## Plain multiline text: CR/LF normalised, control characters other than newline and
## tab removed, capped at `limit` characters. Unicode is kept as typed.
static func clean_text(value: String, limit: int) -> String:
	var text := value.replace("\r\n", "\n").replace("\r", "\n")
	var kept := PackedStringArray()
	for i in text.length():
		var code := text.unicode_at(i)
		if code == 10 or code == 9 or (code >= 32 and code != 127 and not (code >= 0x80 and code < 0xA0)):
			kept.append(text[i])
	text = "".join(kept)
	return text.left(limit) if text.length() > limit else text


## A single line: like clean_text, with newlines and tabs as spaces, edges trimmed.
static func clean_line(value: String, limit: int) -> String:
	return clean_text(value.replace("\n", " ").replace("\r", " ").replace("\t", " "), limit * 2).strip_edges().left(limit)


# --- Reading ---------------------------------------------------------------------------

func entry(entry_id: StringName) -> Entry:
	for candidate in entries:
		if candidate.id == entry_id:
			return candidate
	return null


func kept_count() -> int:
	var count := 0
	for candidate in entries:
		if not candidate.set_aside:
			count += 1
	return count


func is_full() -> bool:
	return entries.size() >= MAX_ENTRIES


## Entries to list under the current order and filter (or the set-aside ones), with an
## optional search over heading and body (case-insensitive).
func listed(search := "") -> Array[Entry]:
	var found: Array[Entry] = []
	var needle := search.strip_edges().to_lower()
	for candidate in entries:
		if candidate.set_aside != showing_set_aside:
			continue
		if not showing_set_aside:
			if filter == FILTER_UNFILED and candidate.case_id != &"":
				continue
			if filter != FILTER_ALL and filter != FILTER_UNFILED and candidate.case_id != filter:
				continue
		if not needle.is_empty() and candidate.heading.to_lower().find(needle) < 0 and candidate.body.to_lower().find(needle) < 0:
			continue
		found.append(candidate)
	if order == ORDER_INDEX and not showing_set_aside:
		found.sort_custom(func(a: Entry, b: Entry) -> bool:
			var ta := a.title().to_lower()
			var tb := b.title().to_lower()
			return ta < tb if ta != tb else a.serial < b.serial)
	return found


## The inquiries entries are filed under, in first-filed order: case ID -> label.
func filed_cases() -> Dictionary:
	var cases := {}
	for candidate in entries:
		if candidate.case_id != &"" and not cases.has(candidate.case_id):
			cases[candidate.case_id] = candidate.case_label
	return cases


# --- Writing (all through the draft) ---------------------------------------------------

## Starts a new entry on `day` and opens it as the draft. Returns its ID, or &"" when
## the journal is full or another draft is open.
func new_entry(day: int, case_id: StringName = &"", case_label := "") -> StringName:
	if draft != null or is_full():
		return &""
	var created := Entry.new()
	created.serial = next_serial
	created.id = StringName("note_%d" % next_serial)
	next_serial += 1
	created.created_day = day
	created.edited_day = day
	created.case_id = case_id
	created.case_label = clean_line(case_label, MAX_LABEL)
	entries.append(created)
	draft = created.copy()
	draft_is_new = true
	view_entry = created.id
	view_scroll = 0.0
	view_caret = 0
	changed.emit()
	return created.id


func begin_edit(entry_id: StringName) -> bool:
	var target := entry(entry_id)
	if target == null or target.set_aside:
		return false
	if draft != null:
		return draft.id == entry_id
	draft = target.copy()
	draft_is_new = false
	view_entry = entry_id
	changed.emit()
	return true


func is_editing(entry_id: StringName = &"") -> bool:
	return draft != null and (entry_id == &"" or draft.id == entry_id)


## Whether the draft differs from what is kept.
func draft_changed() -> bool:
	return draft != null and not draft.same_text(entry(draft.id))


## Sets the draft's text. Returns the text actually kept (cleaned and capped), so the
## editor can show a notice when it differs from what was typed.
func set_draft_heading(text: String) -> String:
	if draft == null:
		return ""
	var cleaned := clean_line(text, MAX_HEADING)
	if cleaned != draft.heading:
		draft.heading = cleaned
		changed.emit()
	return cleaned


func set_draft_body(text: String) -> String:
	if draft == null:
		return ""
	var cleaned := clean_text(text, MAX_BODY)
	if cleaned != draft.body:
		draft.body = cleaned
		changed.emit()
	return cleaned


## Files the draft under an inquiry (&"" for none). The label is kept for later.
func set_draft_case(case_id: StringName, case_label := "") -> void:
	if draft == null:
		return
	draft.case_id = case_id
	draft.case_label = clean_line(case_label, MAX_LABEL) if case_id != &"" else ""
	changed.emit()


## Attaches a reference to the draft. The caller (JournalReferences.attach) has already
## checked that the host offers it; this only checks the entry's own limits.
func add_draft_reference(reference: Reference) -> String:
	if draft == null:
		return "no note is being written"
	if not KINDS.has(reference.kind) or reference.target == &"":
		return "not a kind of reference the journal knows"
	if draft.has_reference(reference.kind, reference.target):
		return "already attached to this note"
	if draft.references.size() >= MAX_REFERENCES:
		return "a note holds at most %d references" % MAX_REFERENCES
	draft.references.append(reference.copy())
	changed.emit()
	return ""


func remove_draft_reference(kind: StringName, target: StringName) -> bool:
	if draft == null:
		return false
	for i in draft.references.size():
		if draft.references[i].kind == kind and draft.references[i].target == target:
			draft.references.remove_at(i)
			changed.emit()
			return true
	return false


## Writes the draft into its entry on `day` and closes the draft. A blank new entry
## (no heading, body or reference) is not kept: it is removed instead.
func keep_draft(day: int) -> bool:
	if draft == null:
		return false
	var target := entry(draft.id)
	if target == null:
		draft = null
		changed.emit()
		return false
	if draft_is_new and draft.heading.is_empty() and draft.body.strip_edges().is_empty() and draft.references.is_empty():
		entries.erase(target)
		if view_entry == target.id:
			view_entry = &""
		draft = null
		draft_is_new = false
		changed.emit()
		return true
	if not draft.same_text(target) or draft_is_new:
		target.heading = draft.heading
		target.body = draft.body
		target.case_id = draft.case_id
		target.case_label = draft.case_label
		target.references.clear()
		for reference in draft.references:
			target.references.append(reference.copy())
		target.edited_day = day
		target.revisions += 1
	draft = null
	draft_is_new = false
	changed.emit()
	return true


## Throws away the draft. A new entry that was never kept is removed with it.
func discard_draft() -> bool:
	if draft == null:
		return false
	if draft_is_new:
		var target := entry(draft.id)
		if target:
			entries.erase(target)
		if view_entry == draft.id:
			view_entry = &""
	draft = null
	draft_is_new = false
	changed.emit()
	return true


## Sets an entry aside (a recoverable delete). Not while it is being edited.
func set_aside(entry_id: StringName, day: int) -> bool:
	var target := entry(entry_id)
	if target == null or target.set_aside or is_editing(entry_id):
		return false
	target.set_aside = true
	target.set_aside_day = day
	if view_entry == entry_id:
		view_entry = &""
	changed.emit()
	return true


func restore(entry_id: StringName) -> bool:
	var target := entry(entry_id)
	if target == null or not target.set_aside:
		return false
	target.set_aside = false
	target.set_aside_day = 0
	changed.emit()
	return true


## Removes an entry for good. Only an entry already set aside can be purged.
func purge(entry_id: StringName) -> bool:
	var target := entry(entry_id)
	if target == null or not target.set_aside:
		return false
	entries.erase(target)
	changed.emit()
	return true


func set_view(entry_id: StringName, scroll := 0.0, caret := 0) -> void:
	if view_entry == entry_id and is_equal_approx(view_scroll, scroll) and view_caret == caret:
		return
	view_entry = entry_id
	view_scroll = maxf(scroll, 0.0)
	view_caret = maxi(caret, 0)
	changed.emit()


func set_order(value: StringName) -> void:
	if ORDERS.has(value) and value != order:
		order = value
		changed.emit()


func set_filter(value: StringName) -> void:
	if value != filter:
		filter = value
		changed.emit()


func set_showing_set_aside(value: bool) -> void:
	if value != showing_set_aside:
		showing_set_aside = value
		changed.emit()


# --- Persistence -----------------------------------------------------------------------

func to_dict() -> Dictionary:
	var list: Array = []
	for candidate in entries:
		list.append(candidate.to_dict())
	var data := {"journal_version": FORMAT_VERSION, "next_serial": next_serial, "entries": list,
		"view": {"entry": String(view_entry), "scroll": view_scroll, "caret": view_caret, "order": String(order),
			"filter": String(filter), "set_aside": showing_set_aside}}
	if draft != null:
		data["draft"] = draft.to_dict()
		data["draft_is_new"] = draft_is_new
	return data


## Result of reading a saved journal. `state` is null only when the data cannot be a
## journal at all (`problem` says why, `newer` when it came from a later format);
## damaged parts of a readable journal are repaired and listed in `notices`, never
## silently dropped together with the player's words.
class Decoded:
	extends RefCounted
	var state: JournalState
	var problem := ""
	var newer := false
	var notices: PackedStringArray = []


static func from_dict(data: Variant) -> Decoded:
	var result := Decoded.new()
	if data == null:
		result.state = JournalState.new()
		return result
	if not data is Dictionary:
		result.problem = "the journal is not a JSON object"
		return result
	var version: Variant = data.get("journal_version")
	if not (version is int or version is float) or int(version) < 1:
		result.problem = "journal_version is missing or not a positive whole number"
		return result
	if int(version) > FORMAT_VERSION:
		result.newer = true
		result.problem = "the journal was written by a later build (format %d; this build reads %d)" % [int(version), FORMAT_VERSION]
		return result
	var state := JournalState.new()
	var seen: Dictionary[StringName, bool] = {}
	var highest := 0
	var raw_entries: Variant = data.get("entries", [])
	if not raw_entries is Array:
		result.notices.append("The list of notes could not be read.")
		raw_entries = []
	for raw: Variant in raw_entries:
		var decoded := _decode_entry(raw, result.notices)
		if decoded == null:
			continue
		if seen.has(decoded.id):
			result.notices.append("A second note saved as %s was renumbered." % decoded.id)
			decoded.id = &""
		if state.entries.size() >= MAX_ENTRIES:
			result.notices.append("More than %d notes were saved; the rest were kept aside in the file." % MAX_ENTRIES)
			break
		state.entries.append(decoded)
		if decoded.id != &"":
			seen[decoded.id] = true
		highest = maxi(highest, decoded.serial)
	var saved_next: Variant = data.get("next_serial", 1)
	state.next_serial = maxi(int(saved_next) if (saved_next is int or saved_next is float) else 1, highest + 1)
	for candidate in state.entries:
		if candidate.id == &"" or candidate.serial <= 0:
			candidate.serial = state.next_serial
			candidate.id = StringName("note_%d" % state.next_serial)
			state.next_serial += 1
	var raw_draft: Variant = data.get("draft")
	if raw_draft is Dictionary:
		var saved_draft := _decode_entry(raw_draft, result.notices)
		if saved_draft != null and state.entry(saved_draft.id) != null and not state.entry(saved_draft.id).set_aside:
			state.draft = saved_draft
			state.draft_is_new = data.get("draft_is_new") == true
		elif saved_draft != null and (not saved_draft.body.is_empty() or not saved_draft.heading.is_empty()):
			# A draft whose note is gone: keep the words as a new note rather than lose them.
			saved_draft.serial = state.next_serial
			saved_draft.id = StringName("note_%d" % state.next_serial)
			state.next_serial += 1
			saved_draft.set_aside = false
			state.entries.append(saved_draft.copy())
			state.draft = saved_draft
			state.draft_is_new = false
			result.notices.append("Unsaved writing was found without its note and was kept as a new note.")
	var view: Variant = data.get("view")
	if view is Dictionary:
		var saved_entry := StringName(str(view.get("entry", "")))
		state.view_entry = saved_entry if state.entry(saved_entry) != null else &""
		state.view_scroll = maxf(float(view.get("scroll", 0.0)) if (view.get("scroll") is float or view.get("scroll") is int) else 0.0, 0.0)
		state.view_caret = maxi(int(view.get("caret", 0)) if (view.get("caret") is float or view.get("caret") is int) else 0, 0)
		var saved_order := StringName(str(view.get("order", "")))
		state.order = saved_order if ORDERS.has(saved_order) else ORDER_CHRONOLOGICAL
		state.filter = StringName(clean_line(str(view.get("filter", "")), 80))
		state.showing_set_aside = view.get("set_aside") == true
	result.state = state
	return result


static func _decode_entry(raw: Variant, notices: PackedStringArray) -> Entry:
	if not raw is Dictionary:
		notices.append("A saved note could not be read and was left out.")
		return null
	var decoded := Entry.new()
	decoded.id = StringName(clean_line(str(raw.get("id", "")), 40))
	if not String(decoded.id).begins_with("note_"):
		decoded.id = &""
	decoded.heading = clean_line(str(raw.get("heading", "")), MAX_HEADING) if raw.get("heading") is String else ""
	decoded.body = clean_text(raw.get("body"), MAX_BODY) if raw.get("body") is String else ""
	if raw.get("body") is String and (raw["body"] as String).length() > MAX_BODY:
		notices.append("A saved note was longer than %d characters and was shortened." % MAX_BODY)
	decoded.case_id = StringName(clean_line(str(raw.get("case_id", "")), 80)) if raw.get("case_id") is String else &""
	decoded.case_label = clean_line(str(raw.get("case_label", "")), MAX_LABEL) if raw.get("case_label") is String else ""
	decoded.serial = _whole(raw.get("serial"), 0)
	decoded.created_day = maxi(_whole(raw.get("created_day"), 1), 1)
	decoded.edited_day = maxi(_whole(raw.get("edited_day"), decoded.created_day), decoded.created_day)
	decoded.revisions = maxi(_whole(raw.get("revisions"), 0), 0)
	decoded.set_aside = raw.get("set_aside") == true
	decoded.set_aside_day = maxi(_whole(raw.get("set_aside_day"), 0), 0)
	var refs: Variant = raw.get("references", [])
	if refs is Array:
		for raw_ref: Variant in refs:
			if decoded.references.size() >= MAX_REFERENCES:
				break
			if not raw_ref is Dictionary or not raw_ref.get("kind") is String or not raw_ref.get("target") is String:
				notices.append("A reference in a saved note could not be read and was left out; the note's text is kept.")
				continue
			# Kept even when the kind is unknown to this build: it is shown as such, not dropped.
			var reference := Reference.new(StringName(clean_line(raw_ref["kind"], 40)), StringName(clean_line(raw_ref["target"], 200)),
				str(raw_ref.get("label", "")), maxi(_whole(raw_ref.get("noted_day"), 1), 1))
			if reference.target == &"" or decoded.has_reference(reference.kind, reference.target):
				continue
			decoded.references.append(reference)
	return decoded


static func _whole(value: Variant, fallback: int) -> int:
	return int(value) if (value is int or value is float) else fallback
