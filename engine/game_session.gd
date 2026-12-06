class_name GameSession
extends RefCounted
## The authoritative game state for one play session and the rules that change it.
##
## Scenes request actions (view a page, collect it, propose a place, submit) and
## render the resulting state; they never mutate ProgressState or WorkspaceState
## directly. Every action validates its IDs against the loaded content and the
## current facts, and refuses (returns false) rather than half-applying. `changed`
## is emitted after any durable change, which is what the autosaver listens to.
##
## Rules, following architecture §4–5 and schema §7–8:
## - Resources are available when unlocked_by_default or unlocked by an applied
##   effect. Nothing ever becomes unavailable.
## - Encounters are recorded only from actual examination: opening a book at a page,
##   opening a map, inspecting a pin. Receiving an inquiry records none.
## - An inquiry is received once, by explicit action, when eligible (its
##   availability predicate holds; the day is always 1 in this build).
## - Findings belong to a received, unresolved inquiry. A page can be collected only
##   once it has been viewed and while its book is available; a place can be
##   proposed only once its pin has been inspected. These are the selections the
##   interface makes possible.
## - Submitting evaluates the findings with InquiryValidator. Incorrect or rejected
##   findings change nothing. Resolution, the selected solution's connections and the
##   case's success effects are applied together, exactly once.

signal changed
## Emitted after an effect made more resources available.
signal availability_changed

const CURRENT_DAY := CaseLoader.CURRENT_DAY


enum SubmitOutcome { RESOLVED, INCORRECT, REJECTED, NOT_OPEN }


class Submission:
	extends RefCounted
	var outcome: SubmitOutcome = SubmitOutcome.NOT_OPEN
	## Authored dialogue to show the player for this outcome.
	var dialogue := ""
	var verdict: InquiryValidator.Verdict

	func is_resolved() -> bool:
		return outcome == SubmitOutcome.RESOLVED


var content: LibraryLoader.Result
var progress: ProgressState
var workspace: WorkspaceState


func _init(library: LibraryLoader.Result, saved_progress: ProgressState = null, saved_workspace: WorkspaceState = null) -> void:
	content = library
	progress = saved_progress if saved_progress else ProgressState.new()
	workspace = saved_workspace if saved_workspace else WorkspaceState.new()
	# Default resources are always available, including ones added to the content
	# after a save was written.
	for resource_id in content.default_resources():
		progress.available_resources[resource_id] = true


# --- Availability ------------------------------------------------------------------

func is_available(resource_id: StringName) -> bool:
	return progress.available_resources.has(resource_id)


# --- Encounters and reading context ------------------------------------------------

## Records that the player is looking at a page: the book and page become
## encountered and the book's reading position moves there.
func record_page_viewed(book_id: StringName, page_id: StringName) -> bool:
	var book := content.book(book_id)
	if book == null or not is_available(book_id) or book.index_of_page(page_id) < 0:
		return false
	var dirty := _mark(progress.encountered_resources, book_id)
	dirty = _mark(progress.encountered_evidence, page_id) or dirty
	if workspace.page_for(book_id) != page_id:
		workspace.remember_page(book_id, page_id)
		dirty = true
	if dirty:
		changed.emit()
	return true


func record_map_viewed(map_id: StringName) -> bool:
	if content.map(map_id) == null or not is_available(map_id):
		return false
	if _mark(progress.encountered_resources, map_id):
		changed.emit()
	return true


## The player inspected a pin: it becomes encountered and the map's inspected pin.
## This does not touch any inquiry's proposed location.
func inspect_pin(map_id: StringName, pin_id: StringName) -> bool:
	var map := content.map(map_id)
	if map == null or not is_available(map_id) or map.pin(pin_id) == null:
		return false
	var dirty := _mark(progress.encountered_resources, map_id)
	if not progress.encountered_locations.has(map_id):
		progress.encountered_locations[map_id] = {}
	dirty = _mark(progress.encountered_locations[map_id], pin_id) or dirty
	var was_last := workspace.last_location() == {"map_id": map_id, "pin_id": pin_id}
	if workspace.pin_for(map_id) != pin_id or not was_last:
		workspace.select_pin(map_id, pin_id)
		dirty = true
	if dirty:
		changed.emit()
	return true


# --- Inquiries ---------------------------------------------------------------------

func is_received(case_id: StringName) -> bool:
	return progress.received_cases.has(case_id)


func is_resolved(case_id: StringName) -> bool:
	return progress.resolved_cases.has(case_id)


func is_open(case_id: StringName) -> bool:
	return is_received(case_id) and not is_resolved(case_id)


## The availability predicate (schema §8): conjunctive min_day, resolved cases and flags.
func is_eligible(inquiry: CaseData) -> bool:
	if inquiry.min_day > CURRENT_DAY:
		return false
	for required in inquiry.required_resolved_cases:
		if not is_resolved(required):
			return false
	for flag: Variant in inquiry.required_flags:
		if not progress.story_flags.has(flag) or progress.story_flags[flag] != inquiry.required_flags[flag]:
			return false
	return true


func is_awaiting_receipt(case_id: StringName) -> bool:
	var inquiry := content.inquiry(case_id)
	return inquiry != null and not is_received(case_id) and is_eligible(inquiry)


## Who is at the office door: the first eligible visitor case not yet received (an
## arrival), otherwise the first received open visitor case (waiting for findings),
## otherwise null.
func visitor_case() -> CaseData:
	for inquiry in content.cases:
		if inquiry.delivery_method == CaseData.DELIVERY_VISITOR and is_awaiting_receipt(inquiry.id):
			return inquiry
	for case_id in progress.received_cases:
		var inquiry := content.inquiry(case_id)
		if inquiry and inquiry.delivery_method == CaseData.DELIVERY_VISITOR and is_open(case_id):
			return inquiry
	return null


func receive_case(case_id: StringName) -> bool:
	if not is_awaiting_receipt(case_id):
		return false
	progress.received_cases.append(case_id)
	changed.emit()
	return true


## The inquiry that research actions currently apply to: the earliest received
## inquiry that is still open, or &"" if none is.
func active_case_id() -> StringName:
	for case_id in progress.received_cases:
		if is_open(case_id):
			return case_id
	return &""


# --- Findings ----------------------------------------------------------------------

## A copy of an inquiry's findings (empty if none have been made).
func findings(case_id: StringName) -> Findings:
	return workspace.findings_for(case_id).copy() if workspace.has_findings(case_id) else Findings.new()


func is_collected(case_id: StringName, page_id: StringName) -> bool:
	return workspace.has_findings(case_id) and workspace.findings_for(case_id).evidence.has(page_id)


func can_collect(case_id: StringName, page_id: StringName) -> bool:
	var book_id := content.book_of_page(page_id)
	return is_open(case_id) and book_id != &"" and is_available(book_id) \
		and progress.encountered_evidence.has(page_id)


func collect_evidence(case_id: StringName, page_id: StringName) -> bool:
	if not can_collect(case_id, page_id) or is_collected(case_id, page_id):
		return false
	workspace.findings_for(case_id).evidence.append(page_id)
	changed.emit()
	return true


func release_evidence(case_id: StringName, page_id: StringName) -> bool:
	if not is_open(case_id) or not is_collected(case_id, page_id):
		return false
	workspace.findings_for(case_id).evidence.erase(page_id)
	changed.emit()
	return true


func can_propose_location(case_id: StringName, map_id: StringName, pin_id: StringName) -> bool:
	var map := content.map(map_id)
	return is_open(case_id) and map != null and is_available(map_id) and map.pin(pin_id) != null \
		and progress.is_location_encountered(map_id, pin_id)


## Proposes (or replaces) the place in an inquiry's findings.
func propose_location(case_id: StringName, map_id: StringName, pin_id: StringName) -> bool:
	if not can_propose_location(case_id, map_id, pin_id):
		return false
	var record := workspace.findings_for(case_id)
	if record.map_id == map_id and record.pin_id == pin_id:
		return true
	record.map_id = map_id
	record.pin_id = pin_id
	changed.emit()
	return true


func clear_location(case_id: StringName) -> bool:
	if not is_open(case_id) or not workspace.has_findings(case_id) or not workspace.findings_for(case_id).has_location():
		return false
	var record := workspace.findings_for(case_id)
	record.map_id = &""
	record.pin_id = &""
	changed.emit()
	return true


# --- Submission --------------------------------------------------------------------

func submit_findings(case_id: StringName) -> Submission:
	var submission := Submission.new()
	var inquiry := content.inquiry(case_id)
	if inquiry == null or not is_open(case_id):
		return submission
	var record := findings(case_id)
	submission.verdict = InquiryValidator.evaluate(inquiry, record.evidence, record.location(),
		content, progress.available_resources)
	match submission.verdict.outcome:
		InquiryValidator.Outcome.RESOLVED:
			submission.outcome = SubmitOutcome.RESOLVED
			submission.dialogue = inquiry.success_dialogue
			_apply_resolution(inquiry, inquiry.solutions[submission.verdict.solution_index])
		InquiryValidator.Outcome.INCORRECT:
			submission.outcome = SubmitOutcome.INCORRECT
			submission.dialogue = inquiry.failure_dialogue
		InquiryValidator.Outcome.REJECTED:
			submission.outcome = SubmitOutcome.REJECTED
			submission.dialogue = inquiry.failure_dialogue
	return submission


## One logical transition: resolved, the matched solution's connections, and the
## case's success effects. Guarded by is_open(), so it can only happen once.
func _apply_resolution(inquiry: CaseData, solution: CaseData.Solution) -> void:
	progress.resolved_cases.append(inquiry.id)
	for connection in solution.establish_connections:
		if not progress.demonstrated_connections.has(connection):
			progress.demonstrated_connections.append(connection)
	var unlocked := false
	for item in inquiry.unlock_items:
		unlocked = _mark(progress.available_resources, item) or unlocked
	for flag: Variant in inquiry.set_flags:
		progress.story_flags[flag] = inquiry.set_flags[flag]
	if unlocked:
		availability_changed.emit()
	changed.emit()


# --- Hints -------------------------------------------------------------------------

func revealed_hints(case_id: StringName) -> PackedStringArray:
	var inquiry := content.inquiry(case_id)
	if inquiry == null:
		return []
	return inquiry.hints.slice(0, progress.hints_revealed.get(case_id, 0))


func has_more_hints(case_id: StringName) -> bool:
	var inquiry := content.inquiry(case_id)
	return inquiry != null and is_open(case_id) and progress.hints_revealed.get(case_id, 0) < inquiry.hints.size()


## Reveals the next authored hint at the player's request; returns it, or "" if none.
func reveal_next_hint(case_id: StringName) -> String:
	if not has_more_hints(case_id):
		return ""
	var count: int = progress.hints_revealed.get(case_id, 0)
	progress.hints_revealed[case_id] = count + 1
	changed.emit()
	return content.inquiry(case_id).hints[count]


# --- Workspace ---------------------------------------------------------------------

## Records the whole desk layout after a completed desk action (never during a
## drag). Entries must name distinct available books; positions are clamped to 0..1.
func set_desk_layout(entries: Array[WorkspaceState.DeskEntry]) -> bool:
	var seen: Dictionary[StringName, bool] = {}
	var layout: Array[WorkspaceState.DeskEntry] = []
	for entry in entries:
		if content.book(entry.book_id) == null or not is_available(entry.book_id) or seen.has(entry.book_id):
			return false
		seen[entry.book_id] = true
		layout.append(WorkspaceState.DeskEntry.new(entry.book_id, entry.on_desk, entry.position.clamp(Vector2.ZERO, Vector2.ONE)))
	var same := layout.size() == workspace.desk.size()
	for i in layout.size():
		same = same and layout[i].equals(workspace.desk[i])
	if same:
		return true
	workspace.desk = layout
	changed.emit()
	return true


## Remembers which view is open (resource ID for a book or map), so a restart can
## reopen it. Refuses unknown or unavailable resources.
func set_open_view(kind: StringName, resource_id: StringName = &"") -> bool:
	match kind:
		WorkspaceState.VIEW_NONE, WorkspaceState.VIEW_NOTEBOOK:
			resource_id = &""
		WorkspaceState.VIEW_BOOK:
			if content.book(resource_id) == null or not is_available(resource_id):
				return false
		WorkspaceState.VIEW_MAP:
			if content.map(resource_id) == null or not is_available(resource_id):
				return false
		_:
			return false
	if workspace.open_view == kind and workspace.open_view_id == resource_id:
		return true
	workspace.open_view = kind
	workspace.open_view_id = resource_id
	changed.emit()
	return true


static func _mark(items: Dictionary, key: StringName) -> bool:
	if items.has(key):
		return false
	items[key] = true
	return true
