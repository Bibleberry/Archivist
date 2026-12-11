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
## - Each available book, letter or artifact is in exactly one place: on the desk, or
##   in its authored home storage (the bookshelf, the correspondence tray or the
##   specimen cabinet). Moving it changes only that place: reading positions,
##   inspection context, encounters, findings, inquiries and connections are
##   untouched. There is one of each resource.
## - Encounters are recorded only from actual examination: opening a book at a page,
##   opening a chapter of the Bible, opening a map, inspecting a pin, looking at a face
##   of an artifact. Receiving an inquiry records none, and looking is not collecting.
##   A resource that arrived later and has never been opened (or inspected) is new
##   (unread, for a letter), wherever it lies.
## - Time passes only by explicit actions, one step at a time. It never depends on,
##   closes or penalizes any inquiry: open inquiries stay open and nothing expires.
## - Day and night (Build 013). Each day has two phases (ProgressState.phase). The day
##   starts in daytime; begin_night(day) turns the same day to night; advance_day(day)
##   begins the next day in daytime (from night, the ordinary route; from daytime it
##   passes straight to the next morning, as before Build 013). Neither ever requires
##   an inquiry to be received, resolved or presented, nor anything to be read. Night
##   lasts as long as the player likes: no timer ends it. Visitors are received in
##   daytime only: at night nobody is announced (next_arrival() is &"" and
##   announce_arrival refuses), a telephoned visitor is expected and comes in the
##   morning, and arrivals made expected at night wait for the morning in order.
##   Evening never interrupts a consultation: begin_night refuses while a visitor is
##   seated. Anyone still waiting at the door when the evening begins is asked to come
##   back in the morning: they are expected again (first come, first served, in their
##   order) and knock once more next day, so nobody is lost or doubled and no
##   deferral or contact changes. Turning to night moves nothing on the desk and
##   keeps every open view, reading position, comparison and finding.
##   A predicate may name a phase (Availability.phase); the phase change is a
##   checkpoint like a day advance, so an event authored for the night is applied when
##   the night begins (once, as every event).
## - A case is eligible when an explicit `unlock_cases` effect named it, or when its
##   availability predicate holds. Eligibility is not receipt.
## - One-shot events are processed at four checkpoints: when the session starts
##   (fresh or restored), after a day advances, when the night begins, and after a
##   case is resolved.
##   Processing repeatedly applies the first eligible, unapplied event in manifest
##   order until none is left, so an event that enables another is handled the same
##   way every time, and it ends because each event applies at most once. Applied
##   event IDs are recorded with the effects in the same transition, so a restart
##   never repeats them.
## - Visitor presence is separate from inquiry state (ProgressState.visits). At the
##   same checkpoints, each eligible visitor case that has not been received, is not
##   deferred and is not yet expected becomes expected (in manifest order), so it is
##   never lost even if its predicate later stops holding. An expected visitor is
##   announced (knocks) only when the office presents the arrival; they then wait at
##   the door until the player answers.
## - Answering the door changes nothing: the doorway shows a visitor still at the
##   door. From there the player invites them in (they are seated; one at a time) or
##   asks them to come another time (they go home). Seating is not receipt: at an
##   initial consultation the player takes on the inquiry (it is received, the
##   visitor's contact becomes known, and they go home) or defers it (they go home).
##   A visitor deferred before receipt, at the door or in the chair, leaves their
##   contact: the case is deferred, unreceived, and never expected again on its own;
##   the telephone can arrange a first consultation, which brings them back to the
##   door like anyone else. Knowing a contact never receives an inquiry.
## - An open inquiry's visitor is away until the player telephones a known contact
##   to ask them back, which neither checks nor reveals anything about the findings;
##   they then arrive like anyone else. Deferred at the door, they go home again with
##   the inquiry still open. A seated returning visitor leaves after the findings are
##   presented (whatever the outcome) or when the player sees them out. Calls are
##   idempotent: a visitor already coming, waiting or seated stays as they are.
## - Findings belong to one received, unresolved inquiry each. Research actions
##   name their inquiry explicitly; the office passes the inquiry the player has
##   selected. Selection changes only by the player's choice, or automatically when
##   exactly one inquiry is open (or the selected one was just resolved). A page
##   can be collected only once it has been viewed and while its book is available,
##   and may be collected for several inquiries; a Scripture passage (one verse, or
##   a range within one chapter, by canonical reference) only from a chapter the
##   player has opened in the available Bible; a face of an artifact only once it has
##   been looked at, while the artifact is available; a place can be proposed only
##   once its pin has been inspected. These are the selections the interface makes
##   possible.
##   Reading the Bible never collects anything, and with no open inquiry it is free
##   reading.
## - Comparison (Build 009; restricted to the desk by the Build 012 acceptance
##   correction): two panes, each showing a source lying on the desk (a book, letter,
##   the Bible or an artifact) at a place of its own. Comparison is done at the working
##   board with what has been taken to the desk; it is not another way into the
##   archive: nothing in its storage, nothing merely available or read before, and
##   nothing fixed in the room (the wall map) is offered or accepted. Putting a source
##   away empties any pane showing it, which then offers the choice again; the other
##   pane, and every finding, encounter and reading position, stay. What a pane shows is recorded as
##   encountered exactly as if it were read alone, but panes never move the ordinary
##   reading positions (a book's page, the Bible's verse, an artifact's face and
##   frames, a map's inspected pin); a source put in a pane starts where ordinary
##   reading left it. Collecting from a pane is the same explicit action, into the
##   selected inquiry. The pair is kept when the comparison closes.
## - The desk (Build 010). Its drawers have stable IDs (content.desk). A drawer becomes
##   accessible at the first checkpoint (session start, day advance, resolution) where
##   its authored unlock predicate holds, and stays accessible; a drawer without one
##   stays locked. Opening an accessible drawer is discovering its contents: the
##   resources kept in it become available then, and never before, by any other route
##   (no effect can unlock them, and nothing lists, offers or accepts them earlier).
##   Opening records the drawer as opened; it changes no encounter, finding or
##   inquiry. Once found, a drawer's resources are ordinary available resources: read,
##   inspected, compared, collected, taken to the desk and put back in their own
##   drawer, their one home.
## - The room (Build 011). The player faces the desk (the seated home view) or one of the
##   left, rear and right walls (WorkspaceState.facing, OfficeRoom). Turning changes
##   only the facing: no time passes, nothing on the desk moves, and no rule but the
##   following depends on it. A storage fixture's close-up (shelf, tray, telephone,
##   cabinet) is open only while facing its wall (OfficeRoom.FIXTURE_WALLS), and so is
##   anything read from it; everything else
##   is open only in the seated view. Nobody is seated, and nobody turns, while the
##   player is away from the chair: a seated visitor keeps the player at the desk.
## - The working board (Build 012). The desk has two presentations of one arrangement:
##   the seated view shows the things lying on it in perspective, and the board (facing
##   OfficeRoom.BOARD, reached only from the chair and leading only back to it) is where
##   they are arranged, read and inspected. There is one desk record (workspace.desk,
##   ordered back to front); neither presentation keeps its own. A book, letter or
##   artifact opened from the desk is open only over the board, and so is the comparison
##   (opened from the board, or from one of those); the notebook over the chair or the
##   board. Nobody is seated while the player is at the
##   board. Taking something to the desk and putting it away change only where it lies:
##   the facing and the open view stay as they were (moving an object never moves the
##   player).
## - Submitting evaluates that inquiry's own findings with InquiryValidator, and only
##   while its visitor is seated. Incorrect or rejected findings change nothing but
##   the visitor's presence. Resolution, the selected solution's connections and the
##   case's success effects are applied together, exactly once, and never touch
##   another inquiry's findings or status.

signal changed
## Emitted after the phase of the day changed (begin_night, advance_day).
signal phase_changed(phase: StringName)
## Emitted after an effect made more resources available.
signal availability_changed

enum SubmitOutcome { RESOLVED, INCORRECT, REJECTED, NOT_OPEN, NOT_SEATED }
## What a telephone request for a visit did: a return consultation about an open
## inquiry, or a first consultation with a deferred visitor. It never depends on, or
## says anything about, the findings. NOT_OPEN: no open inquiry to return about;
## NOT_DEFERRED: no deferred, unreceived question to hear.
enum ReturnRequest { REQUESTED, ALREADY_EXPECTED, NOT_OPEN, NO_CONTACT, NOT_DEFERRED }


## What advancing a day did.
class DayChange:
	extends RefCounted
	## False when the advance was refused (the day had already changed).
	var ok := false
	var day := 0
	## Events applied by this advance, in the order they were applied.
	var events: Array[EventData] = []
	## Visitor cases that became expected at the office because of this advance.
	var new_arrivals: Array[CaseData] = []
	## Desk drawers that became accessible because of this advance.
	var unlocked_drawers: Array[StringName] = []
	## The phase after the change (ProgressState.PHASE_DAY after a day advance,
	## PHASE_NIGHT after begin_night).
	var phase: StringName = ProgressState.PHASE_DAY
	## Visitors who were waiting at the door when the evening began and were asked to
	## come back in the morning (begin_night only).
	var asked_back_in_morning: Array[CaseData] = []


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


## The row (normalized height) where resources are first laid on the desk.
const DESK_ROW := 0.45
## How many books available from the start lie side by side when first taken out.
const DESK_COLUMNS := 4
const VISIT_ARRIVING := ProgressState.VISIT_ARRIVING
const VISIT_AT_DOOR := ProgressState.VISIT_AT_DOOR
const VISIT_SEATED := ProgressState.VISIT_SEATED

var content: LibraryLoader.Result
var progress: ProgressState
var workspace: WorkspaceState
## Events applied while the session started (for a fresh game, those eligible on
## day 1; for a restored game, any that became eligible through a content update).
var initial_events: Array[EventData] = []
## Visitor cases that became expected while the session started.
var initial_arrivals: Array[CaseData] = []
## Desk drawers that became accessible while the session started.
var initial_drawers: Array[StringName] = []


func _init(library: LibraryLoader.Result, saved_progress: ProgressState = null, saved_workspace: WorkspaceState = null) -> void:
	content = library
	progress = saved_progress if saved_progress else ProgressState.new()
	workspace = saved_workspace if saved_workspace else WorkspaceState.new()
	# Default resources are always available, including ones added to the content
	# after a save was written.
	for resource_id in content.default_resources():
		progress.available_resources[resource_id] = true
	_setup_world()
	initial_events = _checkpoint()
	initial_arrivals = _expect_eligible_visitors()
	initial_drawers = _unlock_drawers()
	# A drawer already opened shows what is in it now: anything a content update put
	# there is found with it (and is new, as it was never opened).
	for drawer_id in progress.opened_drawers:
		_discover(drawer_id)
	_ensure_selection()
	_lay_out_starting_desk()
	_settle_drop_box()
	_settle_piles()
	_settle_panes()


## True when starting the session changed restored state, so it should be saved.
## Drawers made accessible, and contents found in drawers already opened, are not such
## changes: like a new default resource, they follow from the saved facts and the
## content alone, so the next start derives them again; they are saved with the next
## change. (Loading a save therefore never rewrites it by itself.)
func started_with_changes() -> bool:
	return not initial_events.is_empty() or not initial_arrivals.is_empty()


# --- Availability ------------------------------------------------------------------

func is_available(resource_id: StringName) -> bool:
	return progress.available_resources.has(resource_id)


## A resource that arrived after the start and has never been opened: "New" for a
## book, "Unread" for a letter. Derived from availability and encounters, so it does
## not depend on where the resource is lying and survives a restart.
func is_unread(resource_id: StringName) -> bool:
	var book := content.book(resource_id)
	var artifact := content.artifact(resource_id)
	if book == null and artifact == null:
		return false
	var default := book.unlocked_by_default if book else artifact.unlocked_by_default
	return is_available(resource_id) and not default and not progress.encountered_resources.has(resource_id)


# --- Where resources are -----------------------------------------------------------

## A book's, letter's or artifact's authored home storage (BookData.STORAGE_*,
## ArtifactData.STORAGE_CABINET or DeskData.STORAGE), or "" if unknown. For a desk
## drawer, home_drawer() names which.
func home_storage(resource_id: StringName) -> String:
	var book := content.book(resource_id)
	if book:
		return book.storage
	var artifact := content.artifact(resource_id)
	return artifact.storage if artifact else ""


func is_on_desk(resource_id: StringName) -> bool:
	var entry := workspace.desk_entry(resource_id)
	return entry != null and entry.on_desk and is_available(resource_id)


## Resources on the desk, back to front.
func desk_resources() -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry in workspace.desk:
		if entry.on_desk and is_available(entry.resource_id):
			ids.append(entry.resource_id)
	return ids


## Available resources currently in a storage (not on the desk), in manifest order.
func stored_resources(storage: String) -> Array[StringName]:
	var ids: Array[StringName] = []
	for resource_id in content.books_in_storage(storage) + content.artifacts_in_storage(storage):
		if is_available(resource_id) and not is_on_desk(resource_id) and not in_drop_box(resource_id):
			ids.append(resource_id)
	return ids


## Available resources whose home is `storage`, wherever they are now (in it or on the
## desk), in manifest order; never one still in the drop box (Build 014). What a storage
## close-up lists.
func kept_in(storage: String) -> Array[StringName]:
	var ids: Array[StringName] = []
	for resource_id in content.books_in_storage(storage) + content.artifacts_in_storage(storage):
		if is_available(resource_id) and not in_drop_box(resource_id):
			ids.append(resource_id)
	return ids


## Takes a resource from its storage and lays it on the desk, on top of everything
## else; if it is already on the desk, brings it to the front. A resource returns to
## where it last lay on the desk; one that never has goes to a fresh spot.
func retrieve_to_desk(resource_id: StringName) -> bool:
	if not content.is_desk_resource(resource_id) or not is_available(resource_id) or in_drop_box(resource_id):
		return false
	var entry := workspace.desk_entry(resource_id)
	if entry == null:
		entry = WorkspaceState.DeskEntry.new(resource_id, true, _first_desk_spot(resource_id))
	elif entry.on_desk:
		# Already on the desk: brought to the front, with its whole pile if it is in one.
		var pile := _pile_entries(resource_id)
		if workspace.desk.back() == pile.back():
			return true
		_bring_to_front(pile)
		changed.emit()
		return true
	# Laid on the desk itself where it last lay, never into a pile.
	workspace.desk.erase(entry)
	entry.on_desk = true
	entry.under = &""
	workspace.desk.append(entry)
	changed.emit()
	return true


## Puts a resource on the desk back in its home storage. Its last desk position is
## remembered for the next time it is taken out.
func return_to_storage(resource_id: StringName) -> bool:
	if not is_on_desk(resource_id):
		return false
	_detach(workspace.desk_entry(resource_id))
	workspace.desk_entry(resource_id).on_desk = false
	_settle_panes()
	changed.emit()
	return true


## The player moved a resource on the desk (a finished drag or placement) and let go
## of it at `at` (normalized, clamped to 0..1). It leaves any pile it was in (what lay
## above it comes down a level onto what lay beneath) and, by the stacking rule
## (DeskStacking), either snaps neatly onto the pile it was dropped on or lies free
## exactly where it was dropped; either way on top of everything else.
func move_on_desk(resource_id: StringName, at: Vector2) -> bool:
	if not is_on_desk(resource_id):
		return false
	var entry := workspace.desk_entry(resource_id)
	var position := at.clamp(Vector2.ZERO, Vector2.ONE)
	if entry.under == &"" and _above(entry) == null and entry.position.is_equal_approx(position) \
			and workspace.desk.back() == entry and snap_target(resource_id, position) == &"":
		return true
	_detach(entry)
	workspace.desk.erase(entry)
	var target := snap_target(resource_id, position)
	if target != &"":
		_rest_on(entry, target)
	else:
		entry.position = position
		workspace.desk.append(entry)
	changed.emit()
	return true


# --- Piles (Build 014) ---------------------------------------------------------------

## Re-aligns every pile from its base (positions are the stacking rule's, so a record
## whose stacked positions drifted, or were written by hand, is made exact).
## A stacked place within the save's rounding (4 decimals) of its rule place is kept as
## stored, so loading a save changes nothing; one that drifted further is aligned again.
func _settle_piles() -> void:
	for entry in workspace.desk:
		if not (entry.on_desk and entry.under == &"" and _above(entry) != null):
			continue
		var pile := _pile_entries(entry.resource_id)
		for level in range(1, pile.size()):
			var exact := DeskStacking.level_position(entry.resource_id, entry.position, level, pile[level].resource_id, content)
			var drift := (pile[level].position - exact).abs()
			if maxf(drift.x, drift.y) > 0.001:
				pile[level].position = exact


## The top of the pile that a resource dropped at `at` would snap onto, or &"" when it
## would lie free there (see DeskStacking). The resource itself, and anything resting on
## it, is never a target.
func snap_target(resource_id: StringName, at: Vector2) -> StringName:
	var dropped := DeskStacking.footprint_rect(resource_id, at, content)
	var own: Array[WorkspaceState.DeskEntry] = []
	if is_on_desk(resource_id):
		own = _pile_entries(resource_id)
	var excluded: Dictionary[StringName, bool] = {}
	var past := false
	for member in own:
		past = past or member.resource_id == resource_id
		if past:
			excluded[member.resource_id] = true
	for i in range(workspace.desk.size() - 1, -1, -1):
		var other := workspace.desk[i]
		if not other.on_desk or not is_available(other.resource_id) or excluded.has(other.resource_id):
			continue
		if DeskStacking.overlap(dropped, DeskStacking.footprint_rect(other.resource_id, other.position, content)) \
				< DeskStacking.SNAP_OVERLAP:
			continue
		# The frontmost thing it covers decides: snap onto it, or lie free.
		var top := _top_of(other)
		if top != other:
			return &""
		var height := _pile_entries(other.resource_id).filter(
			func(member: WorkspaceState.DeskEntry) -> bool: return not excluded.has(member.resource_id)).size()
		if height >= DeskStacking.MAX_PILE or not DeskStacking.may_rest_on(
				DeskStacking.kind_of(resource_id, content), DeskStacking.kind_of(other.resource_id, content)):
			return &""
		return other.resource_id
	return &""


## The resources in the pile this one is in, from its base to its top (just itself when
## it lies on its own); empty when it is not on the desk.
func pile_of(resource_id: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	if is_on_desk(resource_id):
		for entry in _pile_entries(resource_id):
			ids.append(entry.resource_id)
	return ids


## Whether it lies in a pile of two or more.
func is_piled(resource_id: StringName) -> bool:
	return pile_of(resource_id).size() > 1


## The thing a resource rests on in its pile (&"" for none).
func rests_on(resource_id: StringName) -> StringName:
	var entry := workspace.desk_entry(resource_id)
	return entry.under if entry and is_on_desk(resource_id) else &""


## Lays a resource on top of another's pile, as a drop onto it would (refused when the
## stacking rule does not allow it there). The touch and keyboard alternative to a drag.
func stack_on(resource_id: StringName, target_id: StringName) -> bool:
	if not is_on_desk(resource_id) or not is_on_desk(target_id) or pile_of(target_id).has(resource_id):
		return false
	var top := _top_of(workspace.desk_entry(target_id))
	if pile_of(target_id).size() >= DeskStacking.MAX_PILE or not DeskStacking.may_rest_on(
			DeskStacking.kind_of(resource_id, content), DeskStacking.kind_of(top.resource_id, content)):
		return false
	var entry := workspace.desk_entry(resource_id)
	_detach(entry)
	workspace.desk.erase(entry)
	_rest_on(entry, top.resource_id)
	changed.emit()
	return true


## Takes a resource out of its pile and lays it on the desk beside the pile (to its
## right where there is room, else its left), on top of everything. What lay above it
## comes down a level. Refused for something not in a pile.
func take_off_pile(resource_id: StringName) -> bool:
	if not is_piled(resource_id):
		return false
	var pile := _pile_entries(resource_id)
	var base := pile[0]
	var entry := workspace.desk_entry(resource_id)
	var at := DeskStacking.beside(base.resource_id, base.position, resource_id, content)
	_detach(entry)
	workspace.desk.erase(entry)
	entry.position = at
	workspace.desk.append(entry)
	changed.emit()
	return true


## Moves a resource to the top of its own pile (what lay above it comes down a level).
## Refused for something not in a pile; already on top changes nothing.
func raise_in_pile(resource_id: StringName) -> bool:
	if not is_piled(resource_id):
		return false
	var pile := _pile_entries(resource_id)
	if pile.back().resource_id == resource_id:
		return true
	if not can_raise(resource_id):
		return false
	var entry := workspace.desk_entry(resource_id)
	_detach(entry)
	workspace.desk.erase(entry)
	var remaining := _pile_entries(pile[0].resource_id if pile[0] != entry else pile[1].resource_id)
	_rest_on(entry, remaining.back().resource_id)
	changed.emit()
	return true


## Whether "To the top" may put this member on top of its pile: it must be allowed to
## rest on the current top (a book never goes onto a letter or photograph).
func can_raise(resource_id: StringName) -> bool:
	if not is_piled(resource_id):
		return false
	var top: StringName = pile_of(resource_id).back()
	return top == resource_id or DeskStacking.may_rest_on(DeskStacking.kind_of(resource_id, content),
		DeskStacking.kind_of(top, content))


## Moves a whole pile (the one this resource is in) so that its base lies at `at`; its
## order and alignment are kept, and it comes to the front. Nothing snaps.
func move_pile(resource_id: StringName, at: Vector2) -> bool:
	if not is_on_desk(resource_id):
		return false
	var pile := _pile_entries(resource_id)
	pile[0].position = at.clamp(Vector2.ZERO, Vector2.ONE)
	_bring_to_front(pile)
	_relevel(pile[0])
	changed.emit()
	return true


func _top_of(entry: WorkspaceState.DeskEntry) -> WorkspaceState.DeskEntry:
	var top := entry
	var next := _above(top)
	while next != null:
		top = next
		next = _above(top)
	return top


## What rests directly on `entry`, or null.
func _above(entry: WorkspaceState.DeskEntry) -> WorkspaceState.DeskEntry:
	for other in workspace.desk:
		if other.on_desk and other.under == entry.resource_id and other != entry:
			return other
	return null


## The pile `resource_id` is in, base first.
func _pile_entries(resource_id: StringName) -> Array[WorkspaceState.DeskEntry]:
	var base := workspace.desk_entry(resource_id)
	var guard := 0
	while base.under != &"" and workspace.desk_entry(base.under) != null and guard < workspace.desk.size():
		base = workspace.desk_entry(base.under)
		guard += 1
	var pile: Array[WorkspaceState.DeskEntry] = [base]
	var next := _above(base)
	while next != null and pile.size() <= workspace.desk.size():
		pile.append(next)
		next = _above(next)
	return pile


## Takes an entry out of its pile: what rested on it now rests on what it rested on (or
## on the desk, keeping its place, when it was the base), and the pile is re-aligned.
func _detach(entry: WorkspaceState.DeskEntry) -> void:
	var above := _above(entry)
	var below := entry.under
	entry.under = &""
	if above == null:
		return
	above.under = below
	_relevel(_pile_entries(above.resource_id)[0])


## Puts `entry` (already out of the desk order) on top of the pile whose top is
## `top_id`; the pile comes to the front with it, aligned.
func _rest_on(entry: WorkspaceState.DeskEntry, top_id: StringName) -> void:
	var pile := _pile_entries(top_id)
	_bring_to_front(pile)
	entry.under = top_id
	entry.on_desk = true
	workspace.desk.append(entry)
	_relevel(pile[0])


## Moves these entries, in this order, to the front of the desk.
func _bring_to_front(entries: Array[WorkspaceState.DeskEntry]) -> void:
	for member in entries:
		workspace.desk.erase(member)
	workspace.desk.append_array(entries)


## Sets every level of a pile to its place from its base (DeskStacking.level_position).
func _relevel(base: WorkspaceState.DeskEntry) -> void:
	var pile := _pile_entries(base.resource_id)
	for level in range(1, pile.size()):
		pile[level].position = DeskStacking.level_position(base.resource_id, base.position, level, pile[level].resource_id, content)


## Why a desk record's piles are impossible, or "" (shared with SaveCodec): a resting
## entry lies on the desk on something lying there just before it in the desk order
## (among things on the desk), which nothing else rests on and which it may rest on, in a
## pile of at most MAX_PILE.
static func pile_problem(desk: Array[WorkspaceState.DeskEntry], library: LibraryLoader.Result) -> String:
	var previous: WorkspaceState.DeskEntry = null
	var height: Dictionary[StringName, int] = {}
	for entry in desk:
		if not entry.on_desk:
			if entry.under != &"":
				return "\"%s\" is put away, but rests on \"%s\"" % [entry.resource_id, entry.under]
			continue
		if entry.under == &"":
			height[entry.resource_id] = 1
		elif previous == null or previous.resource_id != entry.under:
			return "\"%s\" rests on \"%s\", which does not lie just beneath it" % [entry.resource_id, entry.under]
		elif not DeskStacking.may_rest_on(DeskStacking.kind_of(entry.resource_id, library), DeskStacking.kind_of(entry.under, library)):
			return "\"%s\" cannot rest on \"%s\"" % [entry.resource_id, entry.under]
		else:
			height[entry.resource_id] = height.get(entry.under, 1) + 1
			if height[entry.resource_id] > DeskStacking.MAX_PILE:
				return "a pile is higher than %d" % DeskStacking.MAX_PILE
		previous = entry
	return ""


## Records the whole desk layout after a completed desk action (never during a
## drag). Entries must name distinct available books, letters or artifacts; positions
## are clamped to 0..1.
func set_desk_layout(entries: Array[WorkspaceState.DeskEntry]) -> bool:
	var seen: Dictionary[StringName, bool] = {}
	var layout: Array[WorkspaceState.DeskEntry] = []
	for entry in entries:
		if not content.is_desk_resource(entry.resource_id) or not is_available(entry.resource_id) or seen.has(entry.resource_id):
			return false
		seen[entry.resource_id] = true
		layout.append(WorkspaceState.DeskEntry.new(entry.resource_id, entry.on_desk, entry.position.clamp(Vector2.ZERO, Vector2.ONE),
			entry.under))
	if not pile_problem(layout, content).is_empty():
		return false
	var same := layout.size() == workspace.desk.size()
	for i in layout.size():
		same = same and layout[i].equals(workspace.desk[i])
	if same:
		return true
	workspace.desk = layout
	_settle_panes()
	changed.emit()
	return true


## Lays starting resources on the desk the first time a game is played (a fresh
## workspace, or an older save made before the desk was first touched).
func _lay_out_starting_desk() -> void:
	for book in content.books:
		if book.starts_on_desk() and is_available(book.id) and workspace.desk_entry(book.id) == null:
			workspace.desk.append(WorkspaceState.DeskEntry.new(book.id, true, _first_desk_spot(book.id)))


## Where a resource is first laid on the desk: its own spot, by manifest order (as
## in Build 004), so resources taken out for the first time do not land on one
## another. The resources available from the start are spread along the desk; later
## arrivals go between them, from the right. Artifacts have their own row, lower on
## the desk, so taking one out never covers the books' first places. Normalized desk
## coordinates, not screen or fixture positions.
func _first_desk_spot(resource_id: StringName) -> Vector2:
	var artifact_index := content.artifacts.find(content.artifact(resource_id)) if content.artifact(resource_id) else -1
	if artifact_index >= 0:
		return Vector2(0.5 + 0.2 * (artifact_index % 3), 0.95)
	var starting := 0
	var later := 0
	var own_starting := -1
	var own_later := -1
	for book in content.books:
		if book.unlocked_by_default:
			if book.id == resource_id:
				own_starting = starting
			starting += 1
		else:
			if book.id == resource_id:
				own_later = later
			later += 1
	if own_starting >= 0:
		# Up to DESK_COLUMNS side by side; any more start a lower row, set half a
		# place to the right so the covers beneath stay visible.
		var columns := mini(starting, DESK_COLUMNS)
		var column := own_starting % DESK_COLUMNS
		var row := int(own_starting / float(DESK_COLUMNS))
		var x := 0.5 if columns <= 1 else lerpf(0.02, 0.98, float(column) / (columns - 1))
		if row > 0:
			x = minf(0.98, x + 0.48 / maxf(1.0, columns - 1))
		return Vector2(x, DESK_ROW if row == 0 else 0.95)
	return Vector2(maxf(0.08, 0.78 - 0.28 * maxi(own_later, 0)), DESK_ROW)


# --- The desk's drawers --------------------------------------------------------------

## Whether this office has a desk with drawers to look at.
func has_desk() -> bool:
	return content.desk != null and not content.desk.drawers.is_empty()


## The drawer a resource is kept in, or &"" when its home is elsewhere.
func home_drawer(resource_id: StringName) -> StringName:
	return content.drawer_of(resource_id)


## Accessible: the drawer's unlock predicate has held at a checkpoint.
func is_drawer_unlocked(drawer_id: StringName) -> bool:
	return progress.unlocked_drawers.has(drawer_id)


func is_drawer_opened(drawer_id: StringName) -> bool:
	return progress.opened_drawers.has(drawer_id)


## The player opens a desk drawer. A locked (or unknown) drawer refuses and nothing
## changes: no contents are revealed. Opening an accessible drawer records it as
## opened and makes the resources kept in it available (found), once; reopening
## changes nothing. No encounter, finding or inquiry changes.
func open_drawer(drawer_id: StringName) -> bool:
	if content.desk == null or content.desk.drawer(drawer_id) == null or not is_drawer_unlocked(drawer_id):
		return false
	var dirty := false
	if not progress.opened_drawers.has(drawer_id):
		progress.opened_drawers.append(drawer_id)
		dirty = true
	if _discover(drawer_id):
		dirty = true
		availability_changed.emit()
	if dirty:
		changed.emit()
	return true


## What lies in an opened drawer now (found, and not on the desk), in manifest order.
## Empty for a drawer that is locked or has not been opened: its contents are not
## known yet.
func drawer_contents(drawer_id: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	if not is_drawer_opened(drawer_id):
		return ids
	for resource_id in content.resources_in_drawer(drawer_id):
		if is_available(resource_id) and not is_on_desk(resource_id):
			ids.append(resource_id)
	return ids


## Resources from this drawer that are lying on the desk, in manifest order.
func drawer_resources_on_desk(drawer_id: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	for resource_id in content.resources_in_drawer(drawer_id):
		if is_on_desk(resource_id):
			ids.append(resource_id)
	return ids


## Makes a drawer's resources available. Returns true if any was not before.
func _discover(drawer_id: StringName) -> bool:
	var found := false
	for resource_id in content.resources_in_drawer(drawer_id):
		found = _mark(progress.available_resources, resource_id) or found
	return found


## Drawers whose unlock predicate holds now become accessible, in authored order.
## Returns those that did. Accessible drawers stay so.
func _unlock_drawers() -> Array[StringName]:
	var unlocked: Array[StringName] = []
	if content.desk == null:
		return unlocked
	for drawer in content.desk.drawers:
		if drawer.unlock != null and not progress.unlocked_drawers.has(drawer.id) and drawer.unlock.holds(progress):
			progress.unlocked_drawers.append(drawer.id)
			unlocked.append(drawer.id)
	return unlocked


# --- The post and the drop box (Build 014) ------------------------------------------

## Whether a package has arrived (its event applied, its reply due, its story letter
## presented: Build 029 records every arrival in the same list).
func is_delivered(delivery: DeliveryData) -> bool:
	return delivery != null and progress.delivered_packages.has(delivery.id)


## Whether a resource is still in the drop box by the door, in the package it came in.
func in_drop_box(resource_id: StringName) -> bool:
	return is_in_drop_box(resource_id, content, progress)


## Shared with SaveCodec and view_problem: delivered and not yet taken out.
static func is_in_drop_box(resource_id: StringName, library: LibraryLoader.Result, facts: ProgressState) -> bool:
	var delivery := library.delivery_of(resource_id)
	return delivery != null and facts.delivered_packages.has(delivery.id) \
		and not facts.unpacked_resources.has(resource_id)


## Packages in the drop box (arrived, with something still in them), in the order they
## arrived and then as authored.
func drop_box_packages() -> Array[DeliveryData]:
	var list: Array[DeliveryData] = []
	for delivery_id in progress.delivered_packages:
		var delivery := content.delivery(delivery_id)
		if delivery != null and not package_contents(delivery).is_empty():
			list.append(delivery)
	return list


## What is still in a package, in authored order (including the unseen contents of an
## unopened parcel).
func package_contents(delivery: DeliveryData) -> Array[StringName]:
	var ids: Array[StringName] = []
	if is_delivered(delivery):
		for resource_id in delivery.contents:
			if in_drop_box(resource_id):
				ids.append(resource_id)
	return ids


## Whether a package's contents can be seen and taken out: a letter always, a parcel
## once opened.
func is_package_open(delivery: DeliveryData) -> bool:
	return delivery != null and (not delivery.is_parcel() or progress.opened_parcels.has(delivery.id))


## Whether anything in the drop box has not been taken out yet (the door's mark).
func has_post_waiting() -> bool:
	return not drop_box_packages().is_empty()


## The player opens a parcel in the drop box: its contents can now be seen and taken
## out. Nothing is read, inspected, collected or moved. Refused for anything that is not
## an arrived parcel still holding something; opening it again changes nothing.
func open_parcel(delivery_id: StringName) -> bool:
	var delivery := content.delivery(delivery_id)
	if delivery == null or not delivery.is_parcel() or package_contents(delivery).is_empty():
		return false
	if progress.opened_parcels.has(delivery_id):
		return true
	progress.opened_parcels.append(delivery_id)
	_open_post(delivery)
	changed.emit()
	return true


## Takes a resource out of the drop box: to its own home (`to_desk` false: the shelf,
## the tray or the cabinet), or onto the desk, on top of everything. It can be taken
## only from an open package; it leaves the box once and is then in exactly one place.
## Nothing is read or looked at (a letter stays unread).
func take_from_drop_box(resource_id: StringName, to_desk: bool) -> bool:
	if not in_drop_box(resource_id) or not is_package_open(content.delivery_of(resource_id)):
		return false
	progress.unpacked_resources.append(resource_id)
	if to_desk:
		retrieve_to_desk(resource_id)
	changed.emit()
	return true


## A resource delivered but already in the office some other way (lying on the desk
## after a content update, say) is not in the drop box as well: it counts as taken out.
## Returns true if anything was settled.
func _settle_drop_box() -> bool:
	var settled := false
	for delivery in content.deliveries():
		for resource_id in delivery.contents:
			if in_drop_box(resource_id) and workspace.desk_entry(resource_id) != null and workspace.desk_entry(resource_id).on_desk:
				progress.unpacked_resources.append(resource_id)
				settled = true
	return settled


# --- Encounters and reading context ------------------------------------------------

## Records that the player is looking at a page: the book and page become
## encountered and the book's reading position moves there.
func record_page_viewed(book_id: StringName, page_id: StringName) -> bool:
	var book := content.book(book_id)
	if book == null or not is_available(book_id) or book.index_of_page(page_id) < 0 or in_drop_box(book_id):
		return false
	var dirty := _encounter_page(book_id, page_id)
	if workspace.page_for(book_id) != page_id:
		workspace.remember_page(book_id, page_id)
		dirty = true
	# Build 029: reading a letter that came by post is opening it.
	var delivery := content.delivery_of(book_id)
	if delivery != null and delivery.kind == DeliveryData.KIND_LETTER and _open_post(delivery):
		dirty = true
	if dirty:
		changed.emit()
	return true


## Records that the player is reading the Bible at a verse (`verse_id`, a single-verse
## reference): the volume and the verse's whole chapter become encountered (the
## reader shows every verse of it) and the volume's reading position moves there.
## Reading is not collecting: no findings change.
func record_scripture_viewed(volume_id: StringName, verse_id: StringName) -> bool:
	var volume := content.book(volume_id)
	if volume == null or not volume.is_scripture() or not is_available(volume_id):
		return false
	var passage := volume.scripture.resolve(verse_id)
	if not passage.is_valid() or passage.first != passage.last:
		return false
	var dirty := _encounter_chapter(volume_id, passage)
	if workspace.page_for(volume_id) != passage.id():
		workspace.remember_page(volume_id, passage.id())
		dirty = true
	if dirty:
		changed.emit()
	return true


## Whether the player has opened this chapter of the Bible (by any verse in it).
func has_read_chapter(passage: ScriptureCorpus.Passage) -> bool:
	return passage != null and passage.is_valid() and progress.encountered_scripture.has(passage.chapter_id())


## Records that the player is looking at one face of an artifact: the artifact and
## the face become encountered, and the face is the one shown next time. Looking is
## not collecting: no findings change.
func record_face_viewed(artifact_id: StringName, view_id: StringName) -> bool:
	var artifact := content.artifact(artifact_id)
	if artifact == null or not is_available(artifact_id) or artifact.view(view_id) == null or in_drop_box(artifact_id):
		return false
	var dirty := _encounter_face(artifact_id, view_id)
	if workspace.face_for(artifact_id) != view_id:
		workspace.remember_face(artifact_id, view_id)
		dirty = true
	if dirty:
		changed.emit()
	return true


## Remembers how a face that has been looked at was framed (zoom 1 = fitted; centre
## normalized on the artwork), so reopening the artifact shows it the same way. The
## office reports this when a gesture ends, never during a drag.
func record_frame(view_id: StringName, zoom: float, center: Vector2) -> bool:
	var artifact_id := content.artifact_of_view(view_id)
	if artifact_id == &"" or not is_available(artifact_id) or not progress.encountered_evidence.has(view_id):
		return false
	var frame := WorkspaceState.ViewFrame.new(zoom, center)
	var saved := workspace.frame_for(view_id)
	if saved and saved.equals(frame):
		return true
	workspace.remember_frame(view_id, frame)
	changed.emit()
	return true


## The face of an artifact to show when it is opened: the one last looked at, or its first.
func face_to_show(artifact_id: StringName) -> StringName:
	var artifact := content.artifact(artifact_id)
	if artifact == null or artifact.views.is_empty():
		return &""
	var face := workspace.face_for(artifact_id)
	return face if artifact.view(face) != null else artifact.views[0].id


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
	var dirty := _encounter_pin(map_id, pin_id)
	var was_last := workspace.last_location() == {"map_id": map_id, "pin_id": pin_id}
	if workspace.pin_for(map_id) != pin_id or not was_last:
		workspace.select_pin(map_id, pin_id)
		dirty = true
	if dirty:
		changed.emit()
	return true


# What showing something records, whether read alone or in a comparison pane.
func _encounter_page(book_id: StringName, page_id: StringName) -> bool:
	var dirty := _mark(progress.encountered_resources, book_id)
	return _mark(progress.encountered_evidence, page_id) or dirty


func _encounter_chapter(volume_id: StringName, passage: ScriptureCorpus.Passage) -> bool:
	var dirty := _mark(progress.encountered_resources, volume_id)
	return _mark(progress.encountered_scripture, passage.chapter_id()) or dirty


func _encounter_face(artifact_id: StringName, view_id: StringName) -> bool:
	var dirty := _mark(progress.encountered_resources, artifact_id)
	return _mark(progress.encountered_evidence, view_id) or dirty


func _encounter_pin(map_id: StringName, pin_id: StringName) -> bool:
	var dirty := _mark(progress.encountered_resources, map_id)
	if not progress.encountered_locations.has(map_id):
		progress.encountered_locations[map_id] = {}
	return _mark(progress.encountered_locations[map_id], pin_id) or dirty


# --- Comparison ----------------------------------------------------------------------

## Whether a source can be shown in a comparison pane: a book, letter, the Bible or an
## artifact lying on the desk now. Nothing in its storage, nothing merely available or
## read before, and nothing that cannot lie on the desk (the wall map) is accepted.
func can_compare(resource_id: StringName) -> bool:
	return is_on_desk(resource_id) and compare_kind(resource_id, content) != &""


## What the comparison offers: the books and letters lying on the desk (the Bible among
## them), then its photographs and objects, each in manifest order. Only what the
## player has taken to the desk; nothing is suggested or left out for an inquiry.
func comparable_resources() -> Array[StringName]:
	var ids: Array[StringName] = []
	for book in content.books:
		if can_compare(book.id):
			ids.append(book.id)
	for artifact in content.artifacts:
		if can_compare(artifact.id):
			ids.append(artifact.id)
	return ids


## Whether "Compare" in a single view may set its source beside another: the view was
## opened from the desk (so it is open over the board) and its source lies on the desk.
## Read from its storage, the notebook or the wall, it may not.
func can_compare_from(kind: StringName, resource_id: StringName, from: StringName) -> bool:
	return can_compare(resource_id) and comparison_back_problem(kind, resource_id, from, content, progress).is_empty() \
		and facing_allows(workspace.facing, WorkspaceState.VIEW_COMPARE, WorkspaceState.VIEW_NONE, kind, from) \
		and view_problem(WorkspaceState.VIEW_COMPARE, &"", WorkspaceState.VIEW_NONE, content, progress).is_empty()


## Empties every pane whose source no longer lies on the desk (it was put away): that
## pane offers the choice of a source again. The other pane keeps its source and place.
func _settle_panes() -> void:
	for pane in WorkspaceState.COMPARE_PANES:
		var source := workspace.compared(pane)
		if source and not is_on_desk(source.resource_id):
			workspace.set_compared(pane, null)


## A copy of what a comparison pane shows (0 left, 1 right), or null when it is empty.
func compared(pane: int) -> WorkspaceState.ComparedSource:
	return workspace.compared(pane)


## Shows a source in one comparison pane, replacing what that pane showed; the other
## pane is untouched (it may show the same source, at its own place). The source opens
## where ordinary reading last left it (the page, the Bible's verse, the face with its
## framing, the inspected place) or at its beginning. What the pane shows is recorded
## as encountered; ordinary positions do not change. Refuses an unavailable or unknown
## source, or a pane that does not exist, changing nothing.
func compare_source(pane: int, resource_id: StringName) -> bool:
	if pane < 0 or pane >= WorkspaceState.COMPARE_PANES or not can_compare(resource_id):
		return false
	var source := WorkspaceState.ComparedSource.new(compare_kind(resource_id, content), resource_id)
	match source.kind:
		WorkspaceState.VIEW_BOOK:
			var book := content.book(resource_id)
			var saved := workspace.page_for(resource_id)
			if book.is_scripture():
				var place := book.scripture.resolve(saved)
				var first := book.scripture.books[0].key
				source.at = place.id() if place.is_valid() and place.first == place.last else ScriptureCorpus.make_id(first, 1, 1)
			else:
				source.at = saved if book.index_of_page(saved) >= 0 else book.pages[0].id
		WorkspaceState.VIEW_ARTIFACT:
			source.at = face_to_show(resource_id)
			for face in content.artifact(resource_id).views:
				var frame := workspace.frame_for(face.id)
				if frame:
					source.frames[face.id] = WorkspaceState.ViewFrame.new(frame.zoom, frame.center)
		WorkspaceState.VIEW_MAP:
			var pin := workspace.pin_for(resource_id)
			source.at = pin if content.map(resource_id).pin(pin) != null else &""
	return _show_compared(pane, source)


## Moves a pane within its own source: to a page of its book, a verse of the Bible (the
## verse now at the top of the pane), a face of its artifact, or a place on its map
## (inspecting it). What is now shown is recorded as encountered; ordinary positions
## and the other pane are untouched.
func compare_move(pane: int, at: StringName) -> bool:
	var source := workspace.compared(pane)
	if source == null:
		return false
	source.at = at
	return _show_compared(pane, source)


## Remembers how a pane showing an artifact framed one of its faces (zoom 1 = fitted,
## centre normalized), apart from the ordinary framing and from the other pane.
func compare_frame(pane: int, view_id: StringName, zoom: float, center: Vector2) -> bool:
	var source := workspace.compared(pane)
	if source == null or source.kind != WorkspaceState.VIEW_ARTIFACT or not is_on_desk(source.resource_id):
		return false
	var artifact := content.artifact(source.resource_id)
	if artifact.view(view_id) == null or not progress.encountered_evidence.has(view_id):
		return false
	var frame := WorkspaceState.ViewFrame.new(zoom, center)
	if source.frames.has(view_id) and source.frames[view_id].equals(frame):
		return true
	source.frames[view_id] = frame
	workspace.set_compared(pane, source)
	changed.emit()
	return true


func _show_compared(pane: int, source: WorkspaceState.ComparedSource) -> bool:
	if not compared_problem(source, content, progress, false).is_empty() or not can_compare(source.resource_id):
		return false
	var dirty := false
	match source.kind:
		WorkspaceState.VIEW_BOOK:
			var book := content.book(source.resource_id)
			if book.is_scripture():
				dirty = _encounter_chapter(book.id, book.scripture.resolve(source.at))
			else:
				dirty = _encounter_page(book.id, source.at)
		WorkspaceState.VIEW_ARTIFACT:
			dirty = _encounter_face(source.resource_id, source.at)
		WorkspaceState.VIEW_MAP:
			dirty = _mark(progress.encountered_resources, source.resource_id)
			if source.at != &"":
				dirty = _encounter_pin(source.resource_id, source.at) or dirty
	if not source.equals(workspace.compared(pane)):
		workspace.set_compared(pane, source)
		dirty = true
	if dirty:
		changed.emit()
	return true


## The comparison pane kind for a resource: VIEW_BOOK, VIEW_ARTIFACT, VIEW_MAP, or &"".
static func compare_kind(resource_id: StringName, library: LibraryLoader.Result) -> StringName:
	if library.book(resource_id):
		return WorkspaceState.VIEW_BOOK
	if library.artifact(resource_id):
		return WorkspaceState.VIEW_ARTIFACT
	if library.map(resource_id):
		return WorkspaceState.VIEW_MAP
	return &""


## Why a comparison pane is impossible for these facts, or "" when it is valid (a null
## pane is empty, and valid). Shared with SaveCodec. With `require_seen` false only
## the shape is checked (the source is available and the place is part of it), as
## before showing it records the encounter.
static func compared_problem(source: WorkspaceState.ComparedSource, library: LibraryLoader.Result, facts: ProgressState,
		require_seen := true) -> String:
	if source == null:
		return ""
	if source.kind != compare_kind(source.resource_id, library):
		return "%s is not a %s" % [source.resource_id, "source of that kind" if source.kind != &"" else "known source"]
	if not facts.available_resources.has(source.resource_id):
		return "%s is not available" % source.resource_id
	if source.kind != WorkspaceState.VIEW_ARTIFACT and not source.frames.is_empty():
		return "only an artifact's pane has frames"
	match source.kind:
		WorkspaceState.VIEW_BOOK:
			var book := library.book(source.resource_id)
			if book.is_scripture():
				var place := book.scripture.resolve(source.at)
				if not place.is_valid() or place.first != place.last or place.id() != source.at:
					return "\"%s\" is not a verse of %s" % [source.at, book.id]
				if require_seen and not facts.encountered_scripture.has(place.chapter_id()):
					return "the chapter of \"%s\" was never read" % source.at
			elif book.index_of_page(source.at) < 0:
				return "\"%s\" is not a page of %s" % [source.at, book.id]
			elif require_seen and not facts.encountered_evidence.has(source.at):
				return "page \"%s\" was never viewed" % source.at
		WorkspaceState.VIEW_ARTIFACT:
			var artifact := library.artifact(source.resource_id)
			if artifact.view(source.at) == null:
				return "\"%s\" is not a face of %s" % [source.at, artifact.id]
			if require_seen and not facts.encountered_evidence.has(source.at):
				return "face \"%s\" was never looked at" % source.at
			for view_id: StringName in source.frames:
				if artifact.view(view_id) == null or (require_seen and not facts.encountered_evidence.has(view_id)):
					return "it frames \"%s\", which is not a face of %s that was looked at" % [view_id, artifact.id]
		WorkspaceState.VIEW_MAP:
			var map := library.map(source.resource_id)
			if source.at != &"" and map.pin(source.at) == null:
				return "\"%s\" is not a place on %s" % [source.at, map.id]
			if require_seen and source.at != &"" and not facts.is_location_encountered(map.id, source.at):
				return "place \"%s\" was never inspected" % source.at
	if require_seen and not facts.encountered_resources.has(source.resource_id):
		return "%s was never opened" % source.resource_id
	return ""


## Opens the comparison as the current view, at the working board. `back_*` is the view
## it was opened from (a book, letter or artifact opened from the desk, whose source
## lies there), or the board itself; closing the comparison returns there. Refused away
## from the board, while a visitor is seated, or when the view to return to is not a
## desk view. Nothing is fetched and the player does not move.
func open_comparison_view(back_kind: StringName = WorkspaceState.VIEW_NONE, back_id: StringName = &"",
		back_from: StringName = WorkspaceState.VIEW_NONE) -> bool:
	if not view_problem(WorkspaceState.VIEW_COMPARE, &"", WorkspaceState.VIEW_NONE, content, progress).is_empty() \
			or not comparison_back_problem(back_kind, back_id, back_from, content, progress).is_empty() \
			or (back_kind != WorkspaceState.VIEW_NONE and not can_compare(back_id)) \
			or not facing_allows(workspace.facing, WorkspaceState.VIEW_COMPARE, WorkspaceState.VIEW_NONE, back_kind, back_from):
		return false
	var same := workspace.open_view == WorkspaceState.VIEW_COMPARE and workspace.comparison_back_view == back_kind \
		and workspace.comparison_back_id == back_id and workspace.comparison_back_from == back_from
	if same:
		return true
	workspace.open_view = WorkspaceState.VIEW_COMPARE
	workspace.open_view_id = &""
	workspace.open_view_from = WorkspaceState.VIEW_NONE
	workspace.set_comparison_back(back_kind, back_id, back_from)
	changed.emit()
	return true


## Why the comparison cannot return to this view, or "" when it can: the board, or a
## possible book, letter or artifact view opened from the desk (OfficeRoom.is_desk_comparison).
static func comparison_back_problem(kind: StringName, id: StringName, from: StringName, library: LibraryLoader.Result,
		facts: ProgressState) -> String:
	if kind == WorkspaceState.VIEW_NONE:
		return "" if id == &"" and from == WorkspaceState.VIEW_NONE else "the desk has no ID or origin"
	if not OfficeRoom.is_desk_comparison(kind, from):
		return "the comparison returns to the board, or to a book, letter or artifact opened from the desk"
	return view_problem(kind, id, from, library, facts)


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


## A visitor is coming, waiting or seated with a question that has not been received.
func is_awaiting_receipt(case_id: StringName) -> bool:
	return not is_received(case_id) and progress.visits.has(case_id)


## The visitor was asked to come another time before their inquiry was received, and
## it still has not been (they may be on their way back for a first consultation).
func is_deferred(case_id: StringName) -> bool:
	return progress.deferred_cases.has(case_id) and not is_received(case_id)


## A deferred visitor at home: their question is unheard and they can be telephoned.
func is_deferred_away(case_id: StringName) -> bool:
	return is_deferred(case_id) and not progress.visits.has(case_id)


## Deferred, unreceived cases whose visitors are at home, in the order deferred.
func deferred_away_cases() -> Array[StringName]:
	var ids: Array[StringName] = []
	for case_id in progress.deferred_cases:
		if is_deferred_away(case_id):
			ids.append(case_id)
	return ids


## Receives the inquiry of the visitor seated across the desk. The visitor leaves
## their contact details and goes home: the inquiry is open and they are away. If no
## open inquiry is selected for research, this one is; an existing selection is
## never changed.
func receive_case(case_id: StringName) -> bool:
	if not is_awaiting_receipt(case_id) or visit_stage(case_id) != VISIT_SEATED:
		return false
	progress.received_cases.append(case_id)
	progress.deferred_cases.erase(case_id)
	_learn_contact(content.inquiry(case_id).visitor_id)
	_end_visit(case_id)
	if selected_case_id() == &"":
		workspace.selected_case_id = case_id
	# Build 029: an inquiry opened is a fact the story may answer (an open-inquiry
	# condition); the visitor has gone, so nothing is presented over them.
	_act()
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


# --- Visitors ----------------------------------------------------------------------

## VISIT_ARRIVING, VISIT_AT_DOOR, VISIT_SEATED, or &"" when the visitor is not
## coming: not yet eligible, away while the inquiry is open, or gone for good.
func visit_stage(case_id: StringName) -> StringName:
	return progress.visits.get(case_id, &"")


## An open inquiry whose visitor has gone home and has not been asked back.
func is_visitor_away(case_id: StringName) -> bool:
	return is_open(case_id) and not progress.visits.has(case_id)


## Cases whose visitors are expected at the office, first come first served. The
## office presents their arrivals one at a time, and only at the desk.
func expected_arrivals() -> Array[StringName]:
	return _visits_at(VISIT_ARRIVING)


## The next visitor whose arrival the office should present, or &"".
func next_arrival() -> StringName:
	if is_night():
		return &""
	var expected := expected_arrivals()
	return expected[0] if not expected.is_empty() else &""


## The office presented an expected visitor's arrival: they knocked, and now wait at
## the door until the player answers. Idempotent: a visitor knocks once per visit.
func announce_arrival(case_id: StringName) -> bool:
	if visit_stage(case_id) != VISIT_ARRIVING or is_night():
		return false
	progress.visits[case_id] = VISIT_AT_DOOR
	changed.emit()
	return true


## Everyone waiting at the office door, in the order they came. Nobody is forced to
## go first.
func visitors_at_door() -> Array[CaseData]:
	var visitors: Array[CaseData] = []
	for case_id in _visits_at(VISIT_AT_DOOR):
		visitors.append(content.inquiry(case_id))
	return visitors


func is_at_door(case_id: StringName) -> bool:
	return visit_stage(case_id) == VISIT_AT_DOOR


## The first visitor at the door, or null.
func visitor_case() -> CaseData:
	var visitors := visitors_at_door()
	return visitors[0] if not visitors.is_empty() else null


## The case of the visitor seated across the desk, or &"".
func seated_case_id() -> StringName:
	var seated := _visits_at(VISIT_SEATED)
	return seated[0] if not seated.is_empty() else &""


## The player invited this visitor in from the door: they are seated across the desk.
## Nothing else changes (no receipt, no encounter, no findings). Refused while someone
## else is seated; repeating it for the seated visitor is a no-op. An open doorway view
## of them becomes their consultation, so the saved view is always possible.
func seat_visitor(case_id: StringName) -> bool:
	if visit_stage(case_id) == VISIT_SEATED:
		return true
	if visit_stage(case_id) != VISIT_AT_DOOR or seated_case_id() != &"" or workspace.facing != OfficeRoom.DESK \
			or is_night():
		return false
	progress.visits[case_id] = VISIT_SEATED
	if workspace.open_view == WorkspaceState.VIEW_DOORWAY and workspace.open_view_id == case_id:
		workspace.open_view = WorkspaceState.VIEW_VISITOR
	changed.emit()
	return true


## Inviting a visitor in is seating them.
func invite_in(case_id: StringName) -> bool:
	return seat_visitor(case_id)


## "Another time" at the door: the visitor goes home. A first-time visitor leaves
## their contact and their question stays unreceived (deferred); a returning visitor
## goes home with their inquiry still open, to be telephoned again.
func defer_at_door(case_id: StringName) -> bool:
	if visit_stage(case_id) != VISIT_AT_DOOR:
		return false
	if is_received(case_id):
		_end_visit(case_id)
	else:
		_defer_unreceived(case_id)
	changed.emit()
	return true


## "Not now" at an initial consultation: the visitor gets up, leaves their contact and
## goes home, with the question still unreceived (deferred).
func defer_consultation(case_id: StringName) -> bool:
	if not is_awaiting_receipt(case_id) or visit_stage(case_id) != VISIT_SEATED:
		return false
	_defer_unreceived(case_id)
	changed.emit()
	return true


func _defer_unreceived(case_id: StringName) -> void:
	if not progress.deferred_cases.has(case_id):
		progress.deferred_cases.append(case_id)
	_learn_contact(content.inquiry(case_id).visitor_id)
	_end_visit(case_id)


## The player sees a returning visitor out without presenting anything: they go home
## and the inquiry stays open, ready for another call.
func dismiss_visitor(case_id: StringName) -> bool:
	if not is_open(case_id) or visit_stage(case_id) != VISIT_SEATED:
		return false
	_end_visit(case_id)
	changed.emit()
	return true


## Characters whose contact details the player has, in the order they were given.
func known_contacts() -> Array[StringName]:
	return progress.known_contacts.duplicate()


## Known contacts for the telephone: first those with at least one inquiry received
## and not resolved (wherever they are), then the rest (unheard questions, resolved
## inquiries); each group in the order they left word. Nobody is left out.
func contacts_by_priority() -> Array[StringName]:
	var active: Array[StringName] = []
	var others: Array[StringName] = []
	for character_id in progress.known_contacts:
		(active if has_open_inquiry(character_id) else others).append(character_id)
	return active + others


## This character brought an inquiry that is received and not resolved.
func has_open_inquiry(character_id: StringName) -> bool:
	for case_id in progress.received_cases:
		var inquiry := content.inquiry(case_id)
		if inquiry and inquiry.visitor_id == character_id and is_open(case_id):
			return true
	return false


func knows_contact(character_id: StringName) -> bool:
	return progress.known_contacts.has(character_id)


## Inquiries this character has brought: those received, in the order they were
## received, then deferred ones not yet received, in the order deferred.
func cases_of_contact(character_id: StringName) -> Array[CaseData]:
	var found: Array[CaseData] = []
	for case_id in progress.received_cases + progress.deferred_cases:
		var inquiry := content.inquiry(case_id)
		if inquiry and inquiry.visitor_id == character_id and not found.has(inquiry):
			found.append(inquiry)
	return found


## Whether the telephone can ask this inquiry's visitor back now.
func can_request_return(case_id: StringName) -> bool:
	var inquiry := content.inquiry(case_id)
	return inquiry != null and inquiry.delivery_method == CaseData.DELIVERY_VISITOR \
		and is_visitor_away(case_id) and knows_contact(inquiry.visitor_id)


## The player telephoned to ask an open inquiry's visitor to come back about it. The
## request does not look at, require or reveal anything about the findings. Repeated
## requests are harmless: a visitor already coming, waiting or seated stays as they are.
func request_return(case_id: StringName) -> ReturnRequest:
	var inquiry := content.inquiry(case_id)
	if inquiry == null or inquiry.delivery_method != CaseData.DELIVERY_VISITOR or not is_open(case_id):
		return ReturnRequest.NOT_OPEN
	if progress.visits.has(case_id):
		return ReturnRequest.ALREADY_EXPECTED
	if not knows_contact(inquiry.visitor_id):
		return ReturnRequest.NO_CONTACT
	progress.visits[case_id] = VISIT_ARRIVING
	changed.emit()
	return ReturnRequest.REQUESTED


## Whether the telephone can arrange a first consultation with this deferred visitor.
func can_request_initial_consultation(case_id: StringName) -> bool:
	var inquiry := content.inquiry(case_id)
	return inquiry != null and is_deferred_away(case_id) and knows_contact(inquiry.visitor_id)


## The player telephoned a deferred visitor to come and be heard: they become expected
## and will knock like anyone else. Nothing is received, and no eligibility, finding or
## resolution is touched. Repeated requests are harmless.
func request_initial_consultation(case_id: StringName) -> ReturnRequest:
	var inquiry := content.inquiry(case_id)
	if inquiry == null or inquiry.delivery_method != CaseData.DELIVERY_VISITOR or not is_deferred(case_id):
		return ReturnRequest.NOT_DEFERRED
	if progress.visits.has(case_id):
		return ReturnRequest.ALREADY_EXPECTED
	if not knows_contact(inquiry.visitor_id):
		return ReturnRequest.NO_CONTACT
	progress.visits[case_id] = VISIT_ARRIVING
	changed.emit()
	return ReturnRequest.REQUESTED


## A telephone call about this case: a return consultation for an open inquiry, a
## first consultation for a deferred one.
func request_visit(case_id: StringName) -> ReturnRequest:
	return request_return(case_id) if is_received(case_id) else request_initial_consultation(case_id)


func _visits_at(stage: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	for case_id: StringName in progress.visits:
		if progress.visits[case_id] == stage:
			ids.append(case_id)
	return ids


## Every eligible visitor case that is neither received, deferred nor already expected
## becomes expected, in manifest order. Returns the cases that did. A deferred visitor
## comes back only when telephoned (no automatic reoffer in this build).
func _expect_eligible_visitors() -> Array[CaseData]:
	var expected: Array[CaseData] = []
	for inquiry in content.cases:
		if inquiry.delivery_method == CaseData.DELIVERY_VISITOR and not is_received(inquiry.id) \
				and not progress.deferred_cases.has(inquiry.id) and not progress.visits.has(inquiry.id) and is_eligible(inquiry):
			progress.visits[inquiry.id] = VISIT_ARRIVING
			expected.append(inquiry)
	return expected


func _learn_contact(character_id: StringName) -> void:
	var character := content.character(character_id)
	if character and character.contact and not progress.known_contacts.has(character_id):
		progress.known_contacts.append(character_id)


## The visitor goes home: no longer expected, waiting or seated.
func _end_visit(case_id: StringName) -> void:
	progress.visits.erase(case_id)
	_leave_visitor_view(case_id)


## A visitor who is no longer seated (or at the door) is not shown across the desk
## (or in the doorway) after a restart.
func _leave_visitor_view(case_id: StringName) -> void:
	if workspace.open_view in [WorkspaceState.VIEW_VISITOR, WorkspaceState.VIEW_DOORWAY] and workspace.open_view_id == case_id:
		workspace.open_view = WorkspaceState.VIEW_NONE
		workspace.open_view_id = &""
		workspace.open_view_from = WorkspaceState.VIEW_NONE
	elif workspace.open_view_from == WorkspaceState.VIEW_VISITOR and seated_case_id() == &"":
		workspace.open_view_from = WorkspaceState.VIEW_NONE


# --- Days and events -----------------------------------------------------------------

## The phase of the day: ProgressState.PHASE_DAY or PHASE_NIGHT.
func phase() -> StringName:
	return progress.phase


func is_night() -> bool:
	return progress.phase == ProgressState.PHASE_NIGHT


## Daytime with nothing left to come: nobody expected, at the door or seated. The
## office may suggest the evening then; it is never required.
func is_day_quiet() -> bool:
	return not is_night() and progress.visits.is_empty()


## Whether the evening can begin now: in the office, in daytime, with no visitor
## seated across the desk (a consultation is never interrupted).
func can_begin_night() -> bool:
	return not is_away() and not is_night() and seated_case_id() == &""


## Turns `from_day` to night. Refused (ok false, nothing changes) for a stale day, at
## night already (a repeated press), or with a visitor seated. Anyone at the door is
## asked back for the morning; the phase change is then a checkpoint (events, newly
## expected visitors, drawers). Nothing on the desk, no open view and no finding
## changes.
func begin_night(from_day: int) -> DayChange:
	var change := DayChange.new()
	if from_day != progress.day or not can_begin_night():
		return change
	var waiting := _visits_at(VISIT_AT_DOOR)
	if not waiting.is_empty():
		# Back to "expected", keeping first come, first served: those who were at the
		# door came before anyone still only expected.
		var order: Array[StringName] = waiting.duplicate()
		for case_id in _visits_at(VISIT_ARRIVING):
			order.append(case_id)
		progress.visits.clear()
		for case_id in order:
			progress.visits[case_id] = VISIT_ARRIVING
		for case_id in waiting:
			_leave_visitor_view(case_id)
			change.asked_back_in_morning.append(content.inquiry(case_id))
	progress.phase = ProgressState.PHASE_NIGHT
	change.ok = true
	change.day = progress.day
	change.phase = progress.phase
	change.events = _checkpoint()
	change.new_arrivals = _expect_eligible_visitors()
	change.unlocked_drawers = _unlock_drawers()
	phase_changed.emit(progress.phase)
	changed.emit()
	return change


## Begins the next day, in daytime. `from_day` is the day the player saw when they
## chose to; if the day has already moved on (a repeated press or duplicate input),
## nothing happens. Never depends on any inquiry being received or resolved. From
## night this is the ordinary morning; from daytime it skips the night (kept for
## compatibility; the office goes through the evening).
func advance_day(from_day: int) -> DayChange:
	var change := DayChange.new()
	if from_day != progress.day or is_away():
		return change
	var was_night := is_night()
	progress.day += 1
	progress.phase = ProgressState.PHASE_DAY
	change.ok = true
	change.day = progress.day
	change.phase = progress.phase
	change.events = _checkpoint()
	change.new_arrivals = _expect_eligible_visitors()
	change.unlocked_drawers = _unlock_drawers()
	if was_night:
		phase_changed.emit(progress.phase)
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
			# A package's content already in the office (unlocked before by something
			# else) is not delivered a second time: it stays where it is.
			for delivery in event.deliveries:
				for resource_id in delivery.contents:
					if is_available(resource_id) and not progress.unpacked_resources.has(resource_id):
						progress.unpacked_resources.append(resource_id)
				if not progress.delivered_packages.has(delivery.id):
					progress.delivered_packages.append(delivery.id)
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


## Whether this evidence can be added to an open inquiry's findings: a page the player
## has viewed in an available book, a face the player has looked at of an available
## artifact, or a canonically written Scripture passage in a chapter the player has
## opened in the available Bible.
func can_collect(case_id: StringName, evidence_id: StringName) -> bool:
	if not is_open(case_id):
		return false
	if String(evidence_id).begins_with("view_"):
		var artifact_id := content.artifact_of_view(evidence_id)
		return artifact_id != &"" and is_available(artifact_id) and progress.encountered_evidence.has(evidence_id)
	if ScriptureCorpus.is_reference(evidence_id):
		var corpus := content.scripture()
		var passage := corpus.resolve(evidence_id) if corpus else null
		return passage != null and passage.is_valid() and passage.id() == evidence_id \
			and is_available(content.scripture_volume_id) and has_read_chapter(passage)
	var book_id := content.book_of_page(evidence_id)
	return book_id != &"" and is_available(book_id) and progress.encountered_evidence.has(evidence_id)


## Adds a page, an artifact's face or a Scripture passage to an inquiry's findings.
## The same item is held once; different (even overlapping) passages are separate
## findings.
func collect_evidence(case_id: StringName, evidence_id: StringName) -> bool:
	if not can_collect(case_id, evidence_id) or is_collected(case_id, evidence_id):
		return false
	workspace.findings_for(case_id).evidence.append(evidence_id)
	changed.emit()
	return true


func release_evidence(case_id: StringName, evidence_id: StringName) -> bool:
	if not is_open(case_id) or not is_collected(case_id, evidence_id):
		return false
	workspace.findings_for(case_id).evidence.erase(evidence_id)
	changed.emit()
	return true


## The Scripture passages in an inquiry's findings, in the order they were added.
func collected_passages(case_id: StringName) -> Array[ScriptureCorpus.Passage]:
	var found: Array[ScriptureCorpus.Passage] = []
	var corpus := content.scripture()
	if corpus == null or not workspace.has_findings(case_id):
		return found
	for evidence_id in workspace.findings_for(case_id).evidence:
		if ScriptureCorpus.is_reference(evidence_id):
			var passage := corpus.resolve(evidence_id)
			if passage.is_valid():
				found.append(passage)
	return found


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

## Presents an inquiry's findings to its visitor, who must be seated across the desk.
## Whatever the outcome, the visitor then leaves: after a resolution for good, after
## anything else to go home until asked back.
func submit_findings(case_id: StringName) -> Submission:
	var submission := Submission.new()
	var inquiry := content.inquiry(case_id)
	if inquiry == null or not is_open(case_id):
		return submission
	if inquiry.delivery_method == CaseData.DELIVERY_VISITOR and visit_stage(case_id) != VISIT_SEATED:
		submission.outcome = SubmitOutcome.NOT_SEATED
		return submission
	var record := findings(case_id)
	submission.verdict = InquiryValidator.evaluate(inquiry, record.evidence, record.location(),
		content, progress.available_resources, progress)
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
	if not submission.is_resolved():
		_end_visit(case_id)
		changed.emit()
	return submission


## One logical transition: resolved, the matched solution's connections, the case's
## success effects, any events they make eligible, visitors they make expected, the
## visitor's departure and a valid research selection. Guarded by is_open(), so it
## can only happen once.
func _apply_resolution(inquiry: CaseData, solution: CaseData.Solution) -> Array[EventData]:
	progress.resolved_cases.append(inquiry.id)
	_end_visit(inquiry.id)
	for connection in solution.establish_connections:
		if not progress.demonstrated_connections.has(connection):
			progress.demonstrated_connections.append(connection)
	if _apply_effects(inquiry.effects):
		availability_changed.emit()
	progress.archive_records[inquiry.id] = CaseArchive.snapshot(self, inquiry.id, inquiry.solutions.find(solution))
	var events := _checkpoint()
	_expect_eligible_visitors()
	_unlock_drawers()
	_ensure_selection()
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


# --- Travel (Build 016) ---------------------------------------------------------------
##
## The office is home (AtlasLoader.HOME_ID); the atlas's other locations are authored,
## fixed-perspective places. A journey changes only where the player is: no time
## passes (travel time, cost and night travel are undecided; Build 013 owns the day),
## and the office is left exactly as it was: its facing, open view, desk, storage,
## findings and visitors. A change of viewpoint within a place is a link, not a
## journey. Leaving is allowed only from the chair with nothing open and nobody at the
## door or seated; expected visitors simply wait (their arrival is presented only at
## the desk). A discovery's effects are applied once, when it is written down: an
## unlocked book, letter or artifact is then available in its own office home (the
## player's notes are filed there), and a flag can open a place or a feature. Flags
## set this way open desk drawers at once; events and visitors see them at the next
## checkpoint (a day's end).

## Where the player is: HOME_ID in the office (also with no atlas), else a location.
func location_id() -> StringName:
	return workspace.location_id if workspace.location_id != &"" else AtlasLoader.HOME_ID


func is_away() -> bool:
	return workspace.location_id != &""


func current_location() -> LocationData:
	return content.atlas.location(workspace.location_id) if content.atlas and is_away() else null


func current_viewpoint() -> LocationData.Viewpoint:
	var place := current_location()
	return place.viewpoint(workspace.location_viewpoint) if place else null


## Whether a location's authored conditions hold now (the office always does).
func is_location_open(target: StringName) -> bool:
	if target == AtlasLoader.HOME_ID:
		return true
	var place := content.atlas.location(target) if content.atlas else null
	if place == null or not (place.availability == null or place.availability.holds(progress, location_id())):
		return false
	# With a town plan (Build 029) the plan's own place must be open too.
	var on_plan := town_place_for(target)
	return on_plan == null or on_plan.availability == null or on_plan.availability.holds(progress, location_id())


## With a town plan, a place can be set out for once its position is established on
## the plan (heard of is not enough). Without one, the atlas's routes decide.
func is_location_known(target: StringName) -> bool:
	if target == AtlasLoader.HOME_ID or progress.town == null:
		return true
	var on_plan := town_place_for(target)
	return on_plan != null and progress.town.is_established(on_plan.id)


## Places the player can set out for from here now, in authored order: the routes
## whose destination is open. Home is always among them when away.
func travel_destinations() -> Array[StringName]:
	var ids: Array[StringName] = []
	if content.atlas == null:
		return ids
	if progress.town != null:
		# The plan: every established place that leads somewhere open, in plan order.
		for place in content.town.places:
			var to := destination_of(place)
			if to != location_id() and to != AtlasLoader.HOME_ID and progress.town.is_established(place.id) \
					and is_location_open(to) and not ids.has(to):
				ids.append(to)
		if is_away():
			ids.append(AtlasLoader.HOME_ID)
		return ids
	for to in content.atlas.routes_from(location_id()):
		if is_location_open(to):
			ids.append(to)
	if is_away() and not ids.has(AtlasLoader.HOME_ID):
		ids.append(AtlasLoader.HOME_ID)
	return ids


## Why the player cannot set out for `target` now ("" when they can). Plain words for
## the office's leaving rules; an unknown, closed or unrouted place gives a short,
## spoiler-free reason.
func travel_problem(target: StringName) -> String:
	if content.atlas == null or not content.atlas.is_known(target):
		return "There is no such place."
	if target == location_id():
		return "You are already there."
	if not is_location_known(target):
		return "You do not know where that is yet."
	if not is_location_open(target):
		var on_plan := town_place_for(target)
		return on_plan.closed_note if on_plan != null and not on_plan.closed_note.is_empty() else "It is closed at present."
	if not travel_destinations().has(target):
		return "You cannot go there from here just now."
	if not is_away():
		if seated_case_id() != &"":
			return "Someone is sitting across the desk."
		if not visitors_at_door().is_empty():
			return "Someone is at the door."
		if workspace.open_view != WorkspaceState.VIEW_NONE or workspace.facing != OfficeRoom.DESK:
			return "Sit back at the desk first."
	if in_conversation() or in_interlude():
		return "Not in the middle of this."
	return ""


## Sets out for `target` and arrives at once at its arrival viewpoint (or at the office,
## exactly as it was left). Refused, changing nothing, when travel_problem says so.
func travel_to(target: StringName) -> bool:
	if travel_problem(target) != "":
		return false
	if target == AtlasLoader.HOME_ID:
		workspace.location_id = &""
		workspace.location_viewpoint = &""
	else:
		var place := content.atlas.location(target)
		workspace.location_id = target
		workspace.location_viewpoint = place.arrival_viewpoint
		if not progress.visited_locations.has(target):
			progress.visited_locations.append(target)
	workspace.location_feature = &""
	# Arriving is a moment for the story (an occurrence may wait for a place).
	_act()
	changed.emit()
	return true


## Turns or steps to a viewpoint linked from the current one. Closes any open feature.
func look_toward(viewpoint_id: StringName) -> bool:
	var view := current_viewpoint()
	if view == null or view.link_to(viewpoint_id) == null:
		return false
	workspace.location_viewpoint = viewpoint_id
	workspace.location_feature = &""
	changed.emit()
	return true


## Features at the current viewpoint that are there now, in authored order.
func present_features() -> Array[LocationData.Feature]:
	var shown: Array[LocationData.Feature] = []
	var view := current_viewpoint()
	if view:
		for item in view.features:
			if item.availability == null or item.availability.holds(progress, location_id()):
				shown.append(item)
	return shown


func is_feature_present(feature_id: StringName) -> bool:
	for item in present_features():
		if item.id == feature_id:
			return true
	return false


func is_feature_seen(feature_id: StringName) -> bool:
	return progress.seen_features.has(feature_id)


## Opens a feature at the current viewpoint (examining it or speaking with them).
func open_feature(feature_id: StringName) -> bool:
	if not is_feature_present(feature_id):
		return false
	var dirty := _mark(progress.seen_features, feature_id)
	if workspace.location_feature != feature_id:
		workspace.location_feature = feature_id
		dirty = true
	if dirty:
		changed.emit()
	return true


func close_feature() -> void:
	if workspace.location_feature != &"":
		workspace.location_feature = &""
		changed.emit()


func open_feature_id() -> StringName:
	return workspace.location_feature


func has_discovered(discovery_id: StringName) -> bool:
	return progress.discoveries.has(discovery_id)


## The player writes down what a present feature offers. Applies its effects once;
## repeating it, or asking elsewhere, changes nothing.
func record_discovery(feature_id: StringName) -> bool:
	if not is_feature_present(feature_id):
		return false
	var found := current_location().feature(feature_id).discovery
	if found == null or has_discovered(found.id):
		return false
	progress.discoveries.append(found.id)
	_mark(progress.seen_features, feature_id)
	# What is learned can open a desk drawer at once (a drawer checkpoint): knowing
	# where a key is kept, say. The story and the town respond at once too (Build 029);
	# events and visitors still wait for the day's end.
	_apply_and_act(found.effects)
	changed.emit()
	return true


# --- Views -------------------------------------------------------------------------

## Remembers which view is open, and which it returns to (`from`), so a restart can
## reopen both. The ID names a book or map, or the seated visitor's case. Refuses
## unknown, unavailable or impossible combinations:
## - a book read from its storage returns to that storage (bookshelf or tray);
## - an artifact inspected from the cabinet returns to the cabinet;
## - the Bible, opened at a passage from the notebook (at the desk), returns to it,
##   and so does an artifact opened at a collected face;
## - the notebook may return to the seated visitor's consultation;
## - the doorway shows a visitor at the door while nobody is seated;
## - the desk drawers (and one opened drawer, which returns to them) are looked at
##   while nobody is seated; a book or artifact read from a drawer returns to its
##   own home drawer, which must have been opened;
## - the comparison is not open while a visitor is seated, and keeps the view it
##   returns to with it (see open_comparison_view);
## - every other view returns to the desk;
## - and the view must be reachable from the way the player faces (Build 011): a
##   storage close-up, and what is read from it, from that fixture's wall; everything
##   else from the seated view; nothing open, from anywhere (OfficeRoom.facing_for).
func set_open_view(kind: StringName, resource_id: StringName = &"", from: StringName = WorkspaceState.VIEW_NONE) -> bool:
	if not is_valid_view(kind, resource_id, from):
		return false
	var comparing := kind == WorkspaceState.VIEW_COMPARE and workspace.open_view == WorkspaceState.VIEW_COMPARE
	if not facing_allows(workspace.facing, kind, from, workspace.comparison_back_view if comparing else WorkspaceState.VIEW_NONE,
			workspace.comparison_back_from if comparing else WorkspaceState.VIEW_NONE):
		return false
	if kind in [WorkspaceState.VIEW_NONE, WorkspaceState.VIEW_NOTEBOOK, WorkspaceState.VIEW_SHELF,
			WorkspaceState.VIEW_INBOX, WorkspaceState.VIEW_TELEPHONE, WorkspaceState.VIEW_CABINET, WorkspaceState.VIEW_COMPARE,
			WorkspaceState.VIEW_DRAWERS, WorkspaceState.VIEW_DROP_BOX]:
		resource_id = &""
	if kind == WorkspaceState.VIEW_COMPARE and workspace.open_view != kind:
		return open_comparison_view()
	if workspace.open_view == kind and workspace.open_view_id == resource_id and workspace.open_view_from == from:
		return true
	if kind != WorkspaceState.VIEW_COMPARE:
		workspace.set_comparison_back(WorkspaceState.VIEW_NONE, &"", WorkspaceState.VIEW_NONE)
	workspace.open_view = kind
	workspace.open_view_id = resource_id
	workspace.open_view_from = from
	changed.emit()
	return true


## Turns to face the desk (OfficeRoom.DESK, the seated view) or a wall, or looks down at
## the working board (OfficeRoom.BOARD). Only the facing changes. Refused for an unknown
## facing, while a visitor is seated, when the view that is open could not stay open
## from there (only with nothing open can the player turn anywhere), and between the
## board and a wall (the board is reached from the chair and leads back to it). Turning
## to the current facing changes nothing.
func turn_to(facing: StringName) -> bool:
	if not facing_allows(facing, workspace.open_view, workspace.open_view_from, workspace.comparison_back_view,
			workspace.comparison_back_from):
		return false
	var via_chair := workspace.facing == OfficeRoom.DESK or facing == OfficeRoom.DESK
	if not via_chair and (workspace.facing == OfficeRoom.BOARD or facing == OfficeRoom.BOARD):
		return false
	if workspace.facing == facing:
		return true
	workspace.facing = facing
	changed.emit()
	return true


## Whether the player can face `facing` with this view open (see OfficeRoom.facing_problem).
func facing_allows(facing: StringName, kind: StringName, from: StringName, back_kind: StringName, back_from: StringName) -> bool:
	return OfficeRoom.facing_problem(facing, kind, from, back_kind, back_from, seated_case_id() != &"").is_empty()


func is_valid_view(kind: StringName, resource_id: StringName, from: StringName) -> bool:
	return view_problem(kind, resource_id, from, content, progress).is_empty()


## Why a view combination is impossible for these facts, or "" when it is valid.
## Shared with SaveCodec so a saved view meets exactly the same rules.
static func view_problem(kind: StringName, resource_id: StringName, from: StringName,
		library: LibraryLoader.Result, facts: ProgressState) -> String:
	var seated := &""
	for case_id: StringName in facts.visits:
		if facts.visits[case_id] == VISIT_SEATED:
			seated = case_id
	match kind:
		WorkspaceState.VIEW_NONE, WorkspaceState.VIEW_SHELF, WorkspaceState.VIEW_INBOX, WorkspaceState.VIEW_TELEPHONE, \
				WorkspaceState.VIEW_CABINET:
			return "" if from == WorkspaceState.VIEW_NONE else "only a book, an artifact or the notebook returns to another view"
		WorkspaceState.VIEW_NOTEBOOK:
			if from == WorkspaceState.VIEW_NONE or (from == WorkspaceState.VIEW_VISITOR and seated != &""):
				return ""
			return "the notebook returns to the desk, or to a seated visitor"
		WorkspaceState.VIEW_BOOK:
			var book := library.book(resource_id)
			if book == null or not facts.available_resources.has(resource_id):
				return "not an available book"
			if is_in_drop_box(resource_id, library, facts):
				return "it is still in the drop box, not yet taken out"
			if from == WorkspaceState.VIEW_NONE \
					or (from == WorkspaceState.VIEW_SHELF and book.storage == BookData.STORAGE_BOOKSHELF) \
					or (from == WorkspaceState.VIEW_INBOX and book.storage == BookData.STORAGE_CORRESPONDENCE) \
					or (from == WorkspaceState.VIEW_NOTEBOOK and book.is_scripture()):
				return ""
			if from == WorkspaceState.VIEW_DRAWER:
				return _drawer_origin_problem(book.drawer, library, facts, seated)
			return "a book returns to the desk or to its own storage (the Bible also to the notebook)"
		WorkspaceState.VIEW_ARTIFACT:
			if library.artifact(resource_id) == null or not facts.available_resources.has(resource_id):
				return "not an available artifact"
			if is_in_drop_box(resource_id, library, facts):
				return "it is still in the drop box, not yet taken out"
			if from == WorkspaceState.VIEW_NONE or (from == WorkspaceState.VIEW_CABINET \
					and library.artifact(resource_id).storage == ArtifactData.STORAGE_CABINET) \
					or (from == WorkspaceState.VIEW_NOTEBOOK and seated == &""):
				return ""
			if from == WorkspaceState.VIEW_DRAWER:
				return _drawer_origin_problem(library.artifact(resource_id).drawer, library, facts, seated)
			return "an artifact returns to the desk, the cabinet or the notebook (opened at the desk)"
		WorkspaceState.VIEW_MAP:
			if library.map(resource_id) == null or not facts.available_resources.has(resource_id):
				return "not an available map"
			return "" if from == WorkspaceState.VIEW_NONE else "the map returns to the desk"
		WorkspaceState.VIEW_VISITOR:
			if resource_id == &"" or resource_id != seated:
				return "no visitor with that inquiry is seated across the desk"
			return "" if from == WorkspaceState.VIEW_NONE else "the consultation returns to the desk"
		WorkspaceState.VIEW_COMPARE:
			if seated != &"":
				return "the comparison is not open while a visitor is seated"
			if resource_id != &"":
				return "the comparison has no ID"
			return "" if from == WorkspaceState.VIEW_NONE else "the comparison keeps the view it returns to with it"
		WorkspaceState.VIEW_DRAWERS:
			if library.desk == null or library.desk.drawers.is_empty():
				return "this office has no desk drawers"
			if seated != &"":
				return "the desk's drawers are not looked at while a visitor is seated"
			return "" if from == WorkspaceState.VIEW_NONE else "the drawers return to the seated view"
		WorkspaceState.VIEW_DRAWER:
			var drawer := library.desk.drawer(resource_id) if library.desk else null
			if drawer == null:
				return "not a drawer of this desk"
			if seated != &"":
				return "the desk's drawers are not looked at while a visitor is seated"
			if not facts.unlocked_drawers.has(resource_id) or not facts.opened_drawers.has(resource_id):
				return "that drawer is not an accessible drawer that was opened"
			return "" if from == WorkspaceState.VIEW_NONE else "an open drawer returns to the drawers"
		WorkspaceState.VIEW_DROP_BOX:
			if seated != &"":
				return "the drop box by the door is not looked into while a visitor is seated"
			return "" if from == WorkspaceState.VIEW_NONE else "the drop box returns to the seated view"
		WorkspaceState.VIEW_DOORWAY:
			if resource_id == &"" or facts.visits.get(resource_id, &"") != VISIT_AT_DOOR:
				return "no visitor with that inquiry is at the door"
			if seated != &"":
				return "the door is not answered while a visitor is seated"
			return "" if from == WorkspaceState.VIEW_NONE else "the doorway returns to the desk"
	return "unknown view"


## Why a resource read "from" a drawer cannot return there, or "": it must be kept in
## a drawer, that drawer opened (so it was found there), and nobody seated.
static func _drawer_origin_problem(drawer_id: StringName, library: LibraryLoader.Result, facts: ProgressState,
		seated: StringName) -> String:
	if drawer_id == &"" or library.desk == null or library.desk.drawer(drawer_id) == null:
		return "only a resource kept in a desk drawer returns to one"
	if not facts.opened_drawers.has(drawer_id):
		return "its drawer has not been opened"
	if seated != &"":
		return "the desk's drawers are not looked at while a visitor is seated"
	return ""


static func _mark(items: Dictionary, key: StringName) -> bool:
	if items.has(key):
		return false
	items[key] = true
	return true


# --- Build 029: one world ---------------------------------------------------------
# The systems built as separate capabilities (Builds 015, 018–028) are part of this one
# session and its one save. Each is optional in the content: a library without a story,
# calls, conversations, interludes, a town plan, correspondence or weather simply has
# none of them, and the rules above are unchanged.
#
# - One checkpoint (_checkpoint) at the four moments of the rules above: events, then
#   the story's chapters and occurrences (StoryDirector over progress.story), story
#   letters and correspondence replies arriving in the drop box, and what the player
#   has come to know of the town, repeated until nothing changes (an event's flag may
#   open a chapter whose effects enable another event). Visitors and drawers follow,
#   as before. Effects from the player's own actions (a conversation ended, a reply
#   or letter opened, a discovery, an occurrence acknowledged) run the story part at
#   once (_act); events and visitors still wait for the next checkpoint.
# - Chapters never reset research: open inquiries, findings, desk and flags carry on.
#   No chapter, occurrence or delay ever depends on how many days have passed unless
#   the author says so, and nothing advances the story by itself.
# - Occurrences are presented one at a time in the office (next_occurrence), never
#   while the player is busy (the office says so), away, in a conversation or an
#   interlude, or with a visitor at the door or seated. A story letter is not
#   presented: it arrives with the post at its checkpoint and waits, sealed, in the
#   drop box; opening it acknowledges it. A call that rings out, or a knock nobody
#   answers, is held and offered again once the day or phase has changed.
# - Effects of an occurrence, a conversation, a call, a reply or an interlude apply
#   exactly once, in the same transition that records them.

## The story's phase adapter: the session's own phase; `busy` is the office's.
class SessionPhase:
	extends StoryPhaseSource
	var facts: ProgressState

	func current_phase() -> StringName:
		return facts.phase


## Null when the library has no story.
var story: StoryDirector
var story_phase: SessionPhase


func _setup_world() -> void:
	if progress.encounters == null:
		progress.encounters = EncounterState.new(content.encounters_by_id())
	if progress.interludes == null:
		progress.interludes = InterludeState.new(content.interludes_by_id())
	if content.town != null and progress.town == null:
		progress.town = TownKnowledge.new(content.town)
	if not progress.journal.changed.is_connected(_on_journal_changed):
		progress.journal.changed.connect(_on_journal_changed)
	if content.story != null:
		story_phase = SessionPhase.new()
		story_phase.facts = progress
		story = StoryDirector.new(content.story, progress, story_phase, progress.story)
		story.effects_sink = _apply_story_effects


func _on_journal_changed() -> void:
	changed.emit()


## The facts every predicate reads now: progress, the story and where the player is.
func facts() -> StoryFacts:
	return StoryFacts.from_progress(progress, location_id())


## Whether a predicate holds now, here.
func holds(predicate: Availability) -> bool:
	return predicate == null or predicate.holds(progress, location_id())


## The checkpoint: events, story, the post and the town until nothing changes. Returns
## the events applied, in order.
func _checkpoint() -> Array[EventData]:
	var applied: Array[EventData] = []
	for _round in 32:
		var events := _process_events()
		applied.append_array(events)
		var moved := _act()
		if events.is_empty() and not moved:
			break
	return applied


## The story, the post and the town after an action or an event. Returns true when
## anything changed.
func _act() -> bool:
	var moved := false
	if story != null:
		story.place = location_id()
		moved = story.checkpoint()
		for occurrence in story.deliver_post():
			_deliver(occurrence.delivery)
			moved = true
	moved = _deliver_replies() or moved
	moved = _learn_town() or moved
	return moved


func _apply_story_effects(effects: Effects) -> void:
	if _apply_effects(effects):
		availability_changed.emit()


## An action's effects, then the story's response. Drawers may open at once too (as a
## discovery always could); events and visitors wait for the checkpoint.
func _apply_and_act(effects: Effects) -> void:
	if effects != null and _apply_effects(effects):
		availability_changed.emit()
	_act()
	_unlock_drawers()


# --- The post (one drop box for events, replies and story letters) ------------------

## A package arrives: its contents become available, lying in the drop box (unless
## already in the office some other way). Once only.
func _deliver(delivery: DeliveryData) -> bool:
	if delivery == null or progress.delivered_packages.has(delivery.id):
		return false
	var unlocked := false
	for resource_id in delivery.contents:
		if is_available(resource_id):
			if not progress.unpacked_resources.has(resource_id):
				progress.unpacked_resources.append(resource_id)
		else:
			progress.available_resources[resource_id] = true
			unlocked = true
	progress.delivered_packages.append(delivery.id)
	if unlocked:
		availability_changed.emit()
	return true


## Whether a package from a reply or a story letter has been opened (its effects
## applied). An event's package has no opening of its own.
func is_post_opened(delivery: DeliveryData) -> bool:
	return delivery != null and progress.opened_post.has(delivery.id)


## Opening a reply or a story letter: once, its effects apply (and the occurrence is
## acknowledged). Returns true when this was the first opening.
func _open_post(delivery: DeliveryData) -> bool:
	if delivery == null or delivery.source_kind == DeliveryData.SOURCE_EVENT or not is_delivered(delivery) \
			or progress.opened_post.has(delivery.id):
		return false
	progress.opened_post.append(delivery.id)
	match delivery.source_kind:
		DeliveryData.SOURCE_REPLY:
			var record := progress.correspondence.record(delivery.source_id)
			if record != null:
				record.status = CorrespondenceState.OPENED
			var request := content.correspondence.request(delivery.source_id) if content.correspondence else null
			_apply_and_act(request.reply.effects if request else null)
		DeliveryData.SOURCE_OCCURRENCE:
			if story != null:
				story.acknowledge(delivery.source_id)
			_apply_and_act(null)
	return true


# --- Correspondence ------------------------------------------------------------------

## Recipients the player knows of now, in authored order.
func known_recipients() -> Array[CorrespondenceBook.Recipient]:
	var out: Array[CorrespondenceBook.Recipient] = []
	if content.correspondence == null:
		return out
	for recipient in content.correspondence.recipients:
		if holds(recipient.known_when):
			out.append(recipient)
	return out


## What may be written to a recipient now: eligible requests and any already begun.
## Nothing undiscovered is ever listed.
func letters_for(recipient_id: StringName) -> Array[CorrespondenceBook.Request]:
	var out: Array[CorrespondenceBook.Request] = []
	if content.correspondence == null:
		return out
	var recipient := content.correspondence.recipient(recipient_id)
	if recipient == null or not holds(recipient.known_when):
		return out
	for request in content.correspondence.requests_for(recipient_id):
		if progress.correspondence.records.has(request.id) or holds(request.eligible_when):
			out.append(request)
	return out


func letter_status(request_id: StringName) -> StringName:
	return progress.correspondence.status(request_id)


## Why a letter cannot be drafted or sent now ("" when it can).
func letter_problem(request_id: StringName) -> String:
	var request := content.correspondence.request(request_id) if content.correspondence else null
	if request == null:
		return "There is no such letter to write."
	var recipient := content.correspondence.recipient(request.recipient)
	if not holds(recipient.known_when) or not holds(request.eligible_when):
		return "You have no reason to write that yet."
	var status := letter_status(request_id)
	if status != &"" and status != CorrespondenceState.DRAFTED:
		return "It has already been sent."
	return ""


func draft_letter(request_id: StringName) -> bool:
	if letter_problem(request_id) != "" or not progress.correspondence.draft(request_id):
		return false
	changed.emit()
	return true


func discard_letter(request_id: StringName) -> bool:
	if not progress.correspondence.discard_draft(request_id):
		return false
	changed.emit()
	return true


## Sends a drafted letter or telegram. Its reply comes `after_mornings` mornings later.
## A second press sends nothing.
func send_letter(request_id: StringName) -> bool:
	if letter_status(request_id) != CorrespondenceState.DRAFTED or letter_problem(request_id) != "":
		return false
	var request := content.correspondence.request(request_id)
	progress.correspondence.send(request_id, progress.day, request.reply.after_mornings)
	changed.emit()
	return true


## Replies due by today arrive with the post. Returns true when any did.
func _deliver_replies() -> bool:
	if content.correspondence == null:
		return false
	var arrived := false
	for request_id in progress.correspondence.due(progress.day):
		var request := content.correspondence.request(request_id)
		var record := progress.correspondence.record(request_id)
		record.status = CorrespondenceState.DELIVERED
		record.delivered_day = progress.day
		_deliver(request.reply.delivery)
		arrived = true
	return arrived


## Letters and telegrams sent and still awaiting their reply, in the order written.
func awaiting_replies() -> Array[StringName]:
	var out: Array[StringName] = []
	for request_id in progress.correspondence.ids_in_order():
		if letter_status(request_id) == CorrespondenceState.SENT:
			out.append(request_id)
	return out


# --- The story's occurrences -----------------------------------------------------------

## The occurrence the office should present now, or null. `busy`: the player is
## reading, inspecting or otherwise occupied (the office knows).
func next_occurrence(busy := false) -> StoryOccurrence:
	if story == null or is_away() or in_conversation() or in_interlude() \
			or seated_case_id() != &"" or not visitors_at_door().is_empty():
		return null
	story_phase.busy = busy
	story.place = location_id()
	return story.presentable()


## The occurrence being presented and not yet acknowledged (shown again after a
## restart), or null.
func occurrence_showing() -> StoryOccurrence:
	return story.showing() if story != null else null


func present_occurrence(occurrence_id: StringName) -> bool:
	if story == null:
		return false
	var next := next_occurrence(story_phase.busy)
	if next == null or next.id != occurrence_id or not story.present(occurrence_id):
		return false
	changed.emit()
	return true


## The player has taken in what was presented (read the note, heard the sound): its
## effects apply, once.
func acknowledge_occurrence(occurrence_id: StringName) -> bool:
	if story == null or not story.acknowledge(occurrence_id):
		return false
	_apply_and_act(null)
	changed.emit()
	return true


## An optional occurrence the player let pass: nothing applies, ever.
func let_occurrence_pass(occurrence_id: StringName) -> bool:
	if story == null or not story.let_pass(occurrence_id):
		return false
	_act()
	changed.emit()
	return true


## Puts a presented occurrence back unanswered (a call that rang out, a knock not
## answered): it is offered again after the day or phase changes.
func hold_occurrence(occurrence_id: StringName) -> bool:
	if story == null or not story.hold(occurrence_id):
		return false
	changed.emit()
	return true


## Chapter label for the calendar (never a day number), or "".
func chapter_label() -> String:
	var chapter := story.current_chapter() if story != null else null
	return chapter.label if chapter != null else ""


# --- Telephone ------------------------------------------------------------------------

func is_call_completed(call_id: StringName) -> bool:
	return progress.calls_completed.has(call_id)


## Whether the player knows this person well enough to ring them: a known contact, or
## someone met and named in a conversation, or who has telephoned before.
func knows_person(character_id: StringName) -> bool:
	if knows_contact(character_id):
		return true
	for occurrence in progress.encounters.occurrences_with(character_id):
		if progress.encounters.is_named(occurrence):
			return true
	for call_id in progress.calls_completed:
		var call := content.call_data(call_id)
		if call != null and call.character_id == character_id:
			return true
	return false


## Calls the player can make now: authored outgoing calls to people they know, not
## yet made, whose time window fits; and returns of missed calls that may be returned.
func outgoing_calls() -> Array[TelephoneCallData]:
	var out: Array[TelephoneCallData] = []
	for call in content.calls:
		if is_call_completed(call.id) or not _fits_time(call):
			continue
		if call.direction == TelephoneCallData.DIRECTION_OUTGOING and knows_person(call.character_id):
			out.append(call)
		elif call.direction == TelephoneCallData.DIRECTION_INCOMING and progress.calls_missed.has(call.id) \
				and call.recoverable_via_outgoing and call.character_id != &"":
			out.append(call)
	return out


func _fits_time(call: TelephoneCallData) -> bool:
	match call.time_window:
		TelephoneCallData.TIME_DAY:
			return not is_night()
		TelephoneCallData.TIME_NIGHT:
			return is_night()
	return true


## The occurrence that rings with this call, if any.
func occurrence_of_call(call_id: StringName) -> StoryOccurrence:
	if story == null:
		return null
	for occurrence in content.story.occurrences:
		if occurrence.call == call_id:
			return occurrence
	return null


## A call ended after being answered (or made): records its outcome, applies its
## effects once, and acknowledges the occurrence that rang with it.
func complete_call(call_id: StringName, outcome: StringName) -> bool:
	var call := content.call_data(call_id)
	if call == null or is_call_completed(call_id):
		return false
	progress.calls_completed[call_id] = outcome if outcome != &"" else call.completion_outcome
	progress.calls_missed.erase(call_id)
	var occurrence := occurrence_of_call(call_id)
	if occurrence != null and story.state.state_of(occurrence.id) in [StoryState.PRESENTED, StoryState.PENDING]:
		if story.state.state_of(occurrence.id) == StoryState.PENDING:
			# Returned from the directory: it is presented and taken in at once.
			var r: StoryState.Record = story.state.records[occurrence.id]
			r.state = StoryState.PRESENTED
			r.presented_day = progress.day
			r.count += 1
			r.held_at = ""
		story.acknowledge(occurrence.id)
	var effects := Effects.new()
	_merge(effects, call.effects)
	if call.outcome_effects.has(progress.calls_completed[call_id]):
		_merge(effects, call.outcome_effects[progress.calls_completed[call_id]])
	_apply_and_act(effects)
	changed.emit()
	return true


## A call rang out or was declined: if it may be returned, the player can ring back;
## its occurrence is offered again after the day or phase changes.
func miss_call(call_id: StringName) -> bool:
	var call := content.call_data(call_id)
	if call == null or is_call_completed(call_id):
		return false
	if call.recoverable_via_outgoing and not progress.calls_missed.has(call_id):
		progress.calls_missed.append(call_id)
	var occurrence := occurrence_of_call(call_id)
	if occurrence != null:
		story.hold(occurrence.id)
	changed.emit()
	return true


static func _merge(into: Effects, other: Effects) -> void:
	for item in other.unlock_items:
		if not into.unlock_items.has(item):
			into.unlock_items.append(item)
	for case_id in other.unlock_cases:
		if not into.unlock_cases.has(case_id):
			into.unlock_cases.append(case_id)
	for flag: Variant in other.set_flags:
		into.set_flags[flag] = other.set_flags[flag]


# --- Conversations (encounters) ----------------------------------------------------

func in_conversation() -> bool:
	return progress.encounters.is_active()


## Starts the conversation of a knock occurrence at the door. The origin is where the
## player was; it is handed back when the conversation ends or pauses.
func begin_door_conversation(occurrence_id: StringName, origin: Dictionary) -> bool:
	var occurrence := content.story.occurrence(occurrence_id) if story != null else null
	if occurrence == null or occurrence.encounter == &"" or in_conversation() or in_interlude() \
			or story.state.state_of(occurrence_id) != StoryState.PRESENTED:
		return false
	var refusal := progress.encounters.offer(occurrence_id, occurrence.encounter, {"location": String(AtlasLoader.HOME_ID)})
	if refusal != "" and not progress.encounters.queue.has(occurrence_id):
		return false
	if progress.encounters.begin_next(origin) != occurrence_id:
		return false
	changed.emit()
	return true


## The encounter a feature at a place opens, or null.
func feature_encounter(feature_id: StringName) -> EncounterData:
	var place := current_location()
	var feature := place.feature(feature_id) if place else null
	return content.encounter(feature.encounter) if feature != null and feature.encounter != &"" else null


## Starts (or resumes) the conversation with a person present at the current place.
func begin_place_conversation(feature_id: StringName, origin: Dictionary) -> bool:
	var encounter := feature_encounter(feature_id)
	if encounter == null or not is_feature_present(feature_id) or in_conversation() or in_interlude():
		return false
	var refusal := progress.encounters.offer(feature_id, encounter.id, {"location": String(location_id())})
	if refusal != "" and not progress.encounters.queue.has(feature_id):
		return false
	if progress.encounters.begin_next(origin) != feature_id:
		return false
	_mark(progress.seen_features, feature_id)
	changed.emit()
	return true


## Whether a place's person has nothing more to say (their conversation is over and
## is not repeated).
func is_conversation_over(feature_id: StringName) -> bool:
	var encounter := feature_encounter(feature_id)
	var record := progress.encounters.record(feature_id)
	return encounter != null and record != null and record.stage == EncounterState.STAGE_COMPLETED and not encounter.repeatable


## A conversation's exit (from EncounterState.advance/choose/step_away): an ended
## meeting applies its effects once and acknowledges its occurrence; a deferred or
## paused one at the door is held (the knock comes again later). Returns the origin
## to restore.
func finish_conversation(exit: EncounterState.Exit) -> Dictionary:
	if exit == null:
		return {}
	var occurrence := content.story.occurrence(exit.occurrence) if story != null else null
	if exit.kind == EncounterState.EXIT_ENDED:
		var ack := progress.encounters.acknowledge(exit.occurrence)
		if not ack.is_empty():
			var encounter := content.encounter(StringName(ack["encounter"]))
			var effects := Effects.new()
			_merge(effects, encounter.effects)
			if encounter.outcome_effects.has(StringName(ack["outcome"])):
				_merge(effects, encounter.outcome_effects[StringName(ack["outcome"])])
			if occurrence != null:
				story.acknowledge(occurrence.id)
			_apply_and_act(effects)
	elif occurrence != null:
		story.hold(occurrence.id)
	for item in progress.encounters.take_information():
		item["day"] = progress.day
		progress.heard_information.append(item)
	changed.emit()
	return exit.origin


# --- Interludes -------------------------------------------------------------------------

func in_interlude() -> bool:
	return progress.interludes.is_active()


## Plays the interlude of an occurrence (or a recollection a conversation asked for),
## keeping `origin`, the exact context to come back to.
func begin_interlude(interlude_id: StringName, origin: Dictionary) -> bool:
	if content.interlude(interlude_id) == null or in_interlude():
		return false
	if progress.interludes.request(interlude_id) != "":
		return false
	if progress.interludes.begin_next(origin) != interlude_id:
		return false
	changed.emit()
	return true


## Ends the interlude (at its last beat, or skipped where allowed). Its occurrence is
## acknowledged once. Returns the origin to restore ({} when refused).
func finish_interlude(skipped := false) -> Dictionary:
	var interlude_id := progress.interludes.active
	var origin := progress.interludes.finish(skipped)
	if interlude_id == &"" or (origin.is_empty() and progress.interludes.is_active()):
		return {}
	settle_interlude(interlude_id)
	return origin


## The interlude has finished (here, or in the InterludePlayer, which finishes the
## state itself): its occurrence is acknowledged and its consequences apply, once.
## Returns false when there was nothing left to settle.
func settle_interlude(interlude_id: StringName) -> bool:
	if not progress.interludes.acknowledge(interlude_id):
		return false
	if story != null:
		for occurrence in content.story.occurrences:
			if occurrence.interlude == interlude_id and story.state.state_of(occurrence.id) == StoryState.PRESENTED:
				story.acknowledge(occurrence.id)
				break
	_apply_and_act(null)
	changed.emit()
	return true


# --- The town plan ------------------------------------------------------------------------

## Hears of places and obtains directions whose authored predicates now hold.
func _learn_town() -> bool:
	var town := progress.town
	if town == null:
		return false
	var learned := false
	for place in content.town.places:
		if place.heard_of_when != null and not town.is_heard_of(place.id) and holds(place.heard_of_when):
			town.hear_of(place.id)
			learned = true
	for source in content.town.sources:
		if source.obtained_when != null and town.can_obtain(source.id) and holds(source.obtained_when):
			town.obtain_source(source.id)
			learned = true
	return learned


## The town place that leads to a game place, or null.
func town_place_for(location: StringName) -> TownMap.Place:
	if content.town == null:
		return null
	for place in content.town.places:
		if place.destination == location or (location == AtlasLoader.HOME_ID and place.destination == TownMap.HOME_DESTINATION):
			return place
	return null


## The game place a town place leads to (the office for "home").
static func destination_of(place: TownMap.Place) -> StringName:
	return AtlasLoader.HOME_ID if place.destination == TownMap.HOME_DESTINATION else place.destination


## The player tries to find a place on the plan.
func locate_on_plan(place_id: StringName, point: Vector2) -> TownKnowledge.Attempt:
	if progress.town == null:
		return TownKnowledge.Attempt.UNKNOWN_PLACE
	var result := progress.town.attempt(place_id, point)
	if result in [TownKnowledge.Attempt.ESTABLISHED, TownKnowledge.Attempt.NOT_HERE]:
		changed.emit()
	return result


## Copies positions from a map the author allows to be transferred.
func transfer_from_plan(source_id: StringName) -> Array[StringName]:
	var found: Array[StringName] = progress.town.transfer(source_id) if progress.town else []
	if not found.is_empty():
		changed.emit()
	return found


# --- Weather and archive -------------------------------------------------------------------

## The weather now, here: the first authored rule that holds, else clear. Presentation
## only; derived, never saved.
func weather() -> WeatherState:
	return content.weather.weather_for(facts()) if content.weather != null else WeatherState.preset(&"clear")


## The completed-investigation dossiers, with the snapshots taken at resolution.
func archive_dossiers() -> Array[CaseArchive.Dossier]:
	return CaseArchive.dossiers(content, progress, workspace, progress.archive_records)
