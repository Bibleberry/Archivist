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
## - Time passes only by the explicit advance_day() action, one day at a time. It
##   never depends on, closes or penalizes any inquiry: open inquiries stay open
##   and nothing expires.
## - A case is eligible when an explicit `unlock_cases` effect named it, or when its
##   availability predicate holds. Eligibility is not receipt: an inquiry is
##   received once, by explicit action, while eligible.
## - One-shot events are processed at three checkpoints: when the session starts
##   (fresh or restored), after a day advances, and after a case is resolved.
##   Processing repeatedly applies the first eligible, unapplied event in manifest
##   order until none is left, so an event that enables another is handled the same
##   way every time, and it ends because each event applies at most once. Applied
##   event IDs are recorded with the effects in the same transition, so a restart
##   never repeats them.
## - Findings belong to one received, unresolved inquiry each. Research actions
##   name their inquiry explicitly; the office passes the inquiry the player has
##   selected. Selection changes only by the player's choice, or automatically when
##   exactly one inquiry is open (or the selected one was just resolved). A page
##   can be collected only once it has been viewed and while its book is available,
##   and may be collected for several inquiries; a place can be proposed only once
##   its pin has been inspected. These are the selections the interface makes possible.
## - Submitting evaluates that inquiry's own findings with InquiryValidator.
##   Incorrect or rejected findings change nothing. Resolution, the selected
##   solution's connections and the case's success effects are applied together,
##   exactly once, and never touch another inquiry's findings or status.

signal changed
## Emitted after an effect made more resources available.
signal availability_changed

enum SubmitOutcome { RESOLVED, INCORRECT, REJECTED, NOT_OPEN }


## What advancing a day did.
class DayChange:
	extends RefCounted
	## False when the advance was refused (the day had already changed).
	var ok := false
	var day := 0
	## Events applied by this advance, in the order they were applied.
	var events: Array[EventData] = []
	## Visitor cases that started waiting to be received because of this advance.
	var new_arrivals: Array[CaseData] = []


class Submission:
	extends RefCounted
	var outcome: SubmitOutcome = SubmitOutcome.NOT_OPEN
	## Authored dialogue to show the player for this outcome.
	var dialogue := ""
	var verdict: InquiryValidator.Verdict
	## Events the resolution caused, in the order they were applied.
	var events: Array[EventData] = []

	func is_resolved() -> bool:
		return outcome == SubmitOutcome.RESOLVED


var content: LibraryLoader.Result
var progress: ProgressState
var workspace: WorkspaceState
## Events applied while the session started (for a fresh game, those eligible on
## day 1; for a restored game, any that became eligible through a content update).
var initial_events: Array[EventData] = []


func _init(library: LibraryLoader.Result, saved_progress: ProgressState = null, saved_workspace: WorkspaceState = null) -> void:
	content = library
	progress = saved_progress if saved_progress else ProgressState.new()
	workspace = saved_workspace if saved_workspace else WorkspaceState.new()
	# Default resources are always available, including ones added to the content
	# after a save was written.
	for resource_id in content.default_resources():
		progress.available_resources[resource_id] = true
	initial_events = _process_events()
	_ensure_selection()


## True when starting the session changed restored state, so it should be saved.
func started_with_changes() -> bool:
	return not initial_events.is_empty()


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


## Eligible (schema §8): explicitly unlocked, or its availability predicate holds.
func is_eligible(inquiry: CaseData) -> bool:
	if progress.explicitly_unlocked_cases.has(inquiry.id):
		return true
	return inquiry.availability != null and inquiry.availability.holds(progress)


func is_awaiting_receipt(case_id: StringName) -> bool:
	var inquiry := content.inquiry(case_id)
	return inquiry != null and not is_received(case_id) and is_eligible(inquiry)


## Everyone at the office door, in a stable order: visitors waiting to be received
## (in content order), then visitors waiting for findings on an open inquiry (in the
## order their inquiries were received). Nobody is forced to go first.
func visitors_at_door() -> Array[CaseData]:
	var visitors: Array[CaseData] = []
	for inquiry in content.cases:
		if inquiry.delivery_method == CaseData.DELIVERY_VISITOR and is_awaiting_receipt(inquiry.id):
			visitors.append(inquiry)
	for case_id in progress.received_cases:
		var inquiry := content.inquiry(case_id)
		if inquiry and inquiry.delivery_method == CaseData.DELIVERY_VISITOR and is_open(case_id):
			visitors.append(inquiry)
	return visitors


## Whether this visitor is at the door (arriving, or waiting for findings).
func is_at_door(case_id: StringName) -> bool:
	for inquiry in visitors_at_door():
		if inquiry.id == case_id:
			return true
	return false


## The first visitor at the door, or null.
func visitor_case() -> CaseData:
	var visitors := visitors_at_door()
	return visitors[0] if not visitors.is_empty() else null


## Receives an eligible inquiry. If no open inquiry is selected for research, the
## newly received one is selected; an existing selection is never changed.
func receive_case(case_id: StringName) -> bool:
	if not is_awaiting_receipt(case_id):
		return false
	progress.received_cases.append(case_id)
	if selected_case_id() == &"":
		workspace.selected_case_id = case_id
	changed.emit()
	return true


## Received, unresolved inquiries in the order they were received.
func open_case_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for case_id in progress.received_cases:
		if is_open(case_id):
			ids.append(case_id)
	return ids


## The inquiry selected for research, or &"" if none is (or it is no longer open).
func selected_case_id() -> StringName:
	return workspace.selected_case_id if is_open(workspace.selected_case_id) else &""


## The inquiry that research actions currently apply to: the selected one.
func active_case_id() -> StringName:
	return selected_case_id()


## Selects an open inquiry for research. Changes nothing else: no findings are
## moved, copied or cleared.
func select_case(case_id: StringName) -> bool:
	if not is_open(case_id):
		return false
	if workspace.selected_case_id == case_id:
		return true
	workspace.selected_case_id = case_id
	changed.emit()
	return true


## Selects the next open inquiry after the selected one (in receipt order, wrapping).
func select_next_case() -> bool:
	var ids := open_case_ids()
	if ids.is_empty():
		return false
	var index := ids.find(selected_case_id())
	return select_case(ids[(index + 1) % ids.size()])


## Keeps the selection valid: when the selected inquiry is not open, selects the only
## open inquiry if there is exactly one, otherwise nothing. Returns true if it changed.
func _ensure_selection() -> bool:
	if is_open(workspace.selected_case_id):
		return false
	var ids := open_case_ids()
	var replacement: StringName = ids[0] if ids.size() == 1 else &""
	if workspace.selected_case_id == replacement:
		return false
	workspace.selected_case_id = replacement
	return true


# --- Days and events -----------------------------------------------------------------

## Ends the current day. `from_day` is the day the player saw when they chose to
## advance; if the day has already moved on (a repeated press or duplicate input),
## nothing happens. Never depends on any inquiry being received or resolved.
func advance_day(from_day: int) -> DayChange:
	var change := DayChange.new()
	if from_day != progress.day:
		return change
	var waiting_before: Array[StringName] = []
	for inquiry in visitors_at_door():
		waiting_before.append(inquiry.id)
	progress.day += 1
	change.ok = true
	change.day = progress.day
	change.events = _process_events()
	for inquiry in visitors_at_door():
		if not waiting_before.has(inquiry.id) and is_awaiting_receipt(inquiry.id):
			change.new_arrivals.append(inquiry)
	changed.emit()
	return change


func is_event_applied(event_id: StringName) -> bool:
	return progress.applied_events.has(event_id)


## Applies eligible one-shot events: repeatedly the first unapplied event (in manifest
## order) whose predicate holds, until none does. Finite: each applies at most once.
func _process_events() -> Array[EventData]:
	var applied: Array[EventData] = []
	var unlocked := false
	var found := true
	while found:
		found = false
		for event in content.events:
			if progress.applied_events.has(event.id) or not event.availability.holds(progress):
				continue
			progress.applied_events.append(event.id)
			unlocked = _apply_effects(event.effects) or unlocked
			applied.append(event)
			found = true
			break
	if unlocked:
		availability_changed.emit()
	return applied


## Applies one set of effects. Returns true if a resource became available.
func _apply_effects(effects: Effects) -> bool:
	var unlocked := false
	for item in effects.unlock_items:
		if content.has_resource(item):
			unlocked = _mark(progress.available_resources, item) or unlocked
	for case_id in effects.unlock_cases:
		if content.inquiry(case_id) != null and not progress.explicitly_unlocked_cases.has(case_id):
			progress.explicitly_unlocked_cases.append(case_id)
	for flag: Variant in effects.set_flags:
		progress.story_flags[flag] = effects.set_flags[flag]
	return unlocked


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
			submission.events = _apply_resolution(inquiry, inquiry.solutions[submission.verdict.solution_index])
		InquiryValidator.Outcome.INCORRECT:
			submission.outcome = SubmitOutcome.INCORRECT
			submission.dialogue = inquiry.failure_dialogue
		InquiryValidator.Outcome.REJECTED:
			submission.outcome = SubmitOutcome.REJECTED
			submission.dialogue = inquiry.failure_dialogue
	return submission


## One logical transition: resolved, the matched solution's connections, the case's
## success effects, any events they make eligible, and a valid research selection.
## Guarded by is_open(), so it can only happen once.
func _apply_resolution(inquiry: CaseData, solution: CaseData.Solution) -> Array[EventData]:
	progress.resolved_cases.append(inquiry.id)
	for connection in solution.establish_connections:
		if not progress.demonstrated_connections.has(connection):
			progress.demonstrated_connections.append(connection)
	if _apply_effects(inquiry.effects):
		availability_changed.emit()
	var events := _process_events()
	_ensure_selection()
	# A resolved visitor has left the chair across the desk.
	if workspace.open_view == WorkspaceState.VIEW_VISITOR and workspace.open_view_id == inquiry.id:
		workspace.open_view = WorkspaceState.VIEW_NONE
		workspace.open_view_id = &""
	changed.emit()
	return events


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


## Remembers which view is open (resource ID for a book or map, case ID for a visitor
## at the door), so a restart can reopen it. Refuses unknown or unavailable ones.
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
		WorkspaceState.VIEW_VISITOR:
			if not is_at_door(resource_id):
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
