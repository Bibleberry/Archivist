class_name CaseArchive
extends RefCounted
## Build 028, the filing cabinet: a read-only view of completed inquiries
## (docs/filing_cabinet.md). It reads the accepted game structures (the library, a
## ProgressState and a WorkspaceState) and, where one exists, an archival snapshot
## taken at resolution (ArchiveRecord). It owns no state of the game: building a
## cabinet changes nothing, and nothing here can receive, resubmit, collect, release or
## resolve anything.
##
## What the current game actually keeps about a resolved inquiry:
## - that it was resolved, and in which order (ProgressState.resolved_cases);
## - its findings (WorkspaceState.findings): once the case is resolved GameSession
##   refuses every collect, release, propose and clear, so they are the findings that
##   were presented and accepted, unchanged since;
## - the authored question, correspondent and success response (CaseData).
## What it does NOT keep: the day (or phase) of the resolution, and which authored
## solution matched. The archive never infers either: without a snapshot the day is
## shown as not recorded. A save written before findings were kept (or one whose
## findings were lost) shows "evidence not recorded", never reconstructed evidence.

## Kinds of reference in a dossier.
const KIND_PAGE := &"page"
const KIND_FACE := &"face"
const KIND_PASSAGE := &"passage"
const KIND_PLACE := &"place"
const KIND_UNKNOWN := &"unknown"

## A reference can be opened in its reader.
const STATUS_OPEN := &"available"
## Its resource exists but is not available in this game now.
const STATUS_UNAVAILABLE := &"unavailable"
## Its ID is not in the loaded content (withdrawn or renamed by a content revision).
const STATUS_MISSING := &"missing"

## Where a dossier's evidence came from.
const SOURCE_SNAPSHOT := &"snapshot"
const SOURCE_FINDINGS := &"findings"
const SOURCE_NONE := &"none"


## The archival snapshot proposed for GameSession (taken in _apply_resolution, in the
## same transition as the resolution). Plain data; not in the production save yet.
class ArchiveRecord:
	extends RefCounted
	var case_id: StringName
	## The in-game day and phase on which the findings were accepted.
	var resolved_day := 0
	var resolved_phase: StringName = ProgressState.PHASE_DAY
	## Index of the matched authored solution (never shown to the player).
	var solution_index := -1
	## The evidence presented, exactly in its order, and the place (or empty).
	var evidence: Array[StringName] = []
	var map_id: StringName
	var pin_id: StringName
	## The library's content_version at the time.
	var content_version := ""

	func to_dict() -> Dictionary:
		return {"case_id": String(case_id), "resolved_day": resolved_day, "resolved_phase": String(resolved_phase),
			"solution_index": solution_index, "evidence": Array(evidence).map(func(e: StringName) -> String: return String(e)),
			"location": {"map_id": String(map_id), "pin_id": String(pin_id)} if map_id != &"" else {},
			"content_version": content_version}

	## null when the data is not a record; tolerant of extra keys.
	static func from_dict(data: Variant) -> ArchiveRecord:
		if not (data is Dictionary) or not (data.get("case_id") is String) or not (data.get("evidence") is Array):
			return null
		var record := ArchiveRecord.new()
		record.case_id = StringName(data["case_id"])
		var day: Variant = data.get("resolved_day", 0)
		record.resolved_day = int(day) if (day is int or day is float) and day >= 1 else 0
		record.resolved_phase = StringName(str(data.get("resolved_phase", ProgressState.PHASE_DAY)))
		var index: Variant = data.get("solution_index", -1)
		record.solution_index = int(index) if index is int or index is float else -1
		for item: Variant in data["evidence"]:
			if item is String and not (item as String).is_empty():
				record.evidence.append(StringName(item))
		var place: Variant = data.get("location", {})
		if place is Dictionary and place.get("map_id") is String and place.get("pin_id") is String:
			record.map_id = StringName(place["map_id"])
			record.pin_id = StringName(place["pin_id"])
		record.content_version = str(data.get("content_version", ""))
		return record


## One cited item in a dossier, with what the reader needs to open it.
class Reference:
	extends RefCounted
	## The stable ID exactly as accepted (page, view, canonical passage, or pin).
	var id: StringName
	var kind: StringName = KIND_UNKNOWN
	var status: StringName = STATUS_MISSING
	## The resource that holds it: book, artifact, the Bible, or the map.
	var resource_id: StringName
	## A place: its map (resource_id) and pin (id).
	var label := ""
	var detail := ""

	func can_open() -> bool:
		return status == STATUS_OPEN


class Dossier:
	extends RefCounted
	var case_id: StringName
	## 1-based position in the order inquiries were resolved.
	var number := 0
	var title := ""
	var question := ""
	var correspondent_id: StringName
	var correspondent := ""
	var correspondent_role := ""
	## The correspondent's accepted response (the case's success dialogue).
	var response := ""
	## 0 when not recorded.
	var resolved_day := 0
	var resolved_phase: StringName
	var evidence_source: StringName = SOURCE_NONE
	## Evidence in the order it was presented, then the place, if any.
	var references: Array[Reference] = []

	func has_day() -> bool:
		return resolved_day > 0

	func day_text() -> String:
		if not has_day():
			return "Day not recorded"
		# Build 029 (#81): the weekday and time of day, never an accumulating number.
		return "%s%s" % [CalendarText.weekday(resolved_day), ", evening" if resolved_phase == ProgressState.PHASE_NIGHT else ""]

	func evidence_recorded() -> bool:
		return evidence_source != SOURCE_NONE

	func place() -> Reference:
		for reference in references:
			if reference.kind == KIND_PLACE:
				return reference
		return null


## The dossiers of resolved inquiries, in the order they were resolved. Open,
## unreceived and unknown cases are never included. `records`: case ID ->
## ArchiveRecord (optional). Reads only; returns new objects.
static func dossiers(content: LibraryLoader.Result, progress: ProgressState, workspace: WorkspaceState,
		records: Dictionary = {}) -> Array[Dossier]:
	var list: Array[Dossier] = []
	for case_id in progress.resolved_cases:
		var inquiry := content.inquiry(case_id)
		if inquiry == null or not progress.received_cases.has(case_id):
			continue
		var dossier := Dossier.new()
		dossier.case_id = case_id
		dossier.number = list.size() + 1
		dossier.title = inquiry.title
		dossier.question = inquiry.task_summary
		dossier.response = inquiry.success_dialogue
		dossier.correspondent_id = inquiry.visitor_id
		var person := content.character(inquiry.visitor_id)
		dossier.correspondent = person.name if person else "Unknown correspondent"
		dossier.correspondent_role = person.role if person else ""
		var record: ArchiveRecord = records.get(case_id) as ArchiveRecord
		var evidence: Array[StringName] = []
		var map_id := &""
		var pin_id := &""
		if record:
			dossier.evidence_source = SOURCE_SNAPSHOT
			dossier.resolved_day = record.resolved_day
			dossier.resolved_phase = record.resolved_phase
			evidence = record.evidence
			map_id = record.map_id
			pin_id = record.pin_id
		elif workspace.has_findings(case_id):
			var kept := workspace.findings_for(case_id)
			if not kept.evidence.is_empty() or kept.has_location():
				dossier.evidence_source = SOURCE_FINDINGS
				evidence = kept.evidence
				map_id = kept.map_id
				pin_id = kept.pin_id
		for evidence_id in evidence:
			dossier.references.append(reference_for(evidence_id, content, progress))
		if map_id != &"" and pin_id != &"":
			dossier.references.append(place_reference(map_id, pin_id, content, progress))
		list.append(dossier)
	return list


## Whether a case belongs in the cabinet: received and resolved.
static func is_archived(case_id: StringName, progress: ProgressState) -> bool:
	return progress.resolved_cases.has(case_id) and progress.received_cases.has(case_id)


static func reference_for(evidence_id: StringName, content: LibraryLoader.Result, progress: ProgressState) -> Reference:
	var ref := Reference.new()
	ref.id = evidence_id
	ref.label = String(evidence_id)
	if ScriptureCorpus.is_reference(evidence_id):
		ref.kind = KIND_PASSAGE
		ref.resource_id = content.scripture_volume_id
		var corpus := content.scripture()
		var passage := corpus.resolve(evidence_id) if corpus else null
		if passage == null or not passage.is_valid():
			ref.label = "A Scripture passage that cannot be found (%s)" % evidence_id
			return ref
		ref.label = passage.label()
		ref.detail = "The Bible"
		ref.status = STATUS_OPEN if progress.available_resources.has(ref.resource_id) else STATUS_UNAVAILABLE
		return ref
	if String(evidence_id).begins_with("view_"):
		ref.kind = KIND_FACE
		ref.resource_id = content.artifact_of_view(evidence_id)
		var artifact := content.artifact(ref.resource_id)
		if artifact == null or artifact.view(evidence_id) == null:
			ref.label = "A face of an object that is no longer in the collection (%s)" % evidence_id
			return ref
		ref.label = "%s: %s" % [artifact.title, artifact.view(evidence_id).label]
		ref.detail = "Object"
		ref.status = STATUS_OPEN if progress.available_resources.has(ref.resource_id) else STATUS_UNAVAILABLE
		return ref
	ref.kind = KIND_PAGE
	ref.resource_id = content.book_of_page(evidence_id)
	var book := content.book(ref.resource_id)
	var index := book.index_of_page(evidence_id) if book else -1
	if index < 0:
		ref.label = "A page that is no longer in the library (%s)" % evidence_id
		return ref
	var page: BookPage = book.pages[index]
	ref.label = page.heading if not page.heading.is_empty() else "Page %s" % page.page_number
	ref.detail = book.title
	ref.status = STATUS_OPEN if progress.available_resources.has(ref.resource_id) else STATUS_UNAVAILABLE
	return ref


static func place_reference(map_id: StringName, pin_id: StringName, content: LibraryLoader.Result,
		progress: ProgressState) -> Reference:
	var ref := Reference.new()
	ref.kind = KIND_PLACE
	ref.id = pin_id
	ref.resource_id = map_id
	var map := content.map(map_id)
	var pin := map.pin(pin_id) if map else null
	if pin == null:
		ref.label = "A place that is no longer on any map (%s / %s)" % [map_id, pin_id]
		return ref
	ref.label = pin.label
	ref.detail = map.title
	ref.status = STATUS_OPEN if progress.available_resources.has(map_id) else STATUS_UNAVAILABLE
	return ref


## The snapshot GameSession would take at resolution (proposal; see the docs). Taken
## from the session as it is the moment the findings were accepted.
static func snapshot(session: GameSession, case_id: StringName, solution_index: int) -> ArchiveRecord:
	var record := ArchiveRecord.new()
	var kept := session.findings(case_id)
	record.case_id = case_id
	record.resolved_day = session.progress.day
	record.resolved_phase = session.progress.phase
	record.solution_index = solution_index
	record.evidence = kept.evidence.duplicate()
	record.map_id = kept.map_id
	record.pin_id = kept.pin_id
	record.content_version = session.content.content_version
	return record


## Reads a records file: {"records": [ArchiveRecord dicts]}. Unreadable entries are
## skipped and reported; a missing file is no records.
static func load_records(path: String, problems: PackedStringArray = []) -> Dictionary:
	var records := {}
	if path.is_empty() or not FileAccess.file_exists(path):
		return records
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary) or not (data.get("records") is Array):
		problems.append("%s is not an archive records file." % path)
		return records
	for raw: Variant in data["records"]:
		var record := ArchiveRecord.from_dict(raw)
		if record == null:
			problems.append("%s: an entry is not an archive record and was skipped." % path)
		elif records.has(record.case_id):
			problems.append("%s: a second record for %s was skipped." % [path, record.case_id])
		else:
			records[record.case_id] = record
	return records
