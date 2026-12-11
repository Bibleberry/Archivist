class_name ProgressState
extends RefCounted
## Durable progress facts (architecture §4, "Distinct facts"). Each is a separate
## record, not a stage of one status: a resource can be available but never
## opened, a page encountered without being part of any connection, and a
## connection can outlive the inquiry that demonstrated it.
##
## Plain data; GameSession applies the rules and SaveCodec validates it on load.

## The in-game day, starting at 1. Changes only through GameSession.advance_day().
var day := 1
## The phase of the day (Build 013): PHASE_DAY or PHASE_NIGHT. Changes only through
## GameSession.begin_night() (day -> night, same day) and GameSession.advance_day()
## (-> the next day's daytime). Night lasts as long as the player likes.
var phase: StringName = PHASE_DAY
## Resource IDs (books, maps) accessible in the office.
var available_resources: Dictionary[StringName, bool] = {}
## Resources the player actually opened.
var encountered_resources: Dictionary[StringName, bool] = {}
## Page IDs the player actually viewed. Not proof of understanding.
var encountered_evidence: Dictionary[StringName, bool] = {}
## Chapters of Scripture the player actually opened in the Bible, each as the
## canonical reference of the whole chapter (asv_matthew_2_1-23). Reading a chapter
## shows its verses; it is not proof of understanding, and it is not evidence.
var encountered_scripture: Dictionary[StringName, bool] = {}
## Map ID -> pin IDs the player actually inspected.
var encountered_locations: Dictionary[StringName, Dictionary] = {}
## Cases made eligible by an explicit `unlock_cases` effect, in unlock order.
## Eligibility, not receipt: a visitor case still has to be received at the door.
var explicitly_unlocked_cases: Array[StringName] = []
## One-shot event IDs in the order they were applied. Each appears at most once.
var applied_events: Array[StringName] = []
## Case IDs in the order they were received; open = received minus resolved.
var received_cases: Array[StringName] = []
var resolved_cases: Array[StringName] = []
## Relationship IDs established by an accepted solution.
var demonstrated_connections: Array[StringName] = []
## Flag name -> boolean, number or string, set by success effects.
var story_flags: Dictionary = {}
## Case ID -> number of hints the player has asked for.
var hints_revealed: Dictionary[StringName, int] = {}
## Visitor presence, separate from inquiry state: case ID -> VISIT_ARRIVING,
## VISIT_AT_DOOR or VISIT_SEATED. Ordered: a new visit is appended, so arrivals are
## presented first come, first served. A received, unresolved case with no entry is
## an inquiry whose visitor is away; a deferred unreceived case with no entry is a
## visitor away who has not yet been heard; a resolved case never has one. Answering
## the door is not a stage: the doorway shows a visitor who is still at the door.
var visits: Dictionary[StringName, StringName] = {}
## Characters whose contact details the player has been given, in that order: at
## receipt, or when a visitor was asked to come another time before their inquiry
## was received. Knowing a contact is not receiving an inquiry.
var known_contacts: Array[StringName] = []
## Visitor cases not yet received whose visitor was politely deferred (at the door or
## in the chair), left their contact and went home, in the order they were deferred.
## A case stays listed until it is received, including while its visitor is on the
## way back for a first consultation arranged by telephone; it is never expected
## again on its own. Deferred and away = listed here with no visit record.
var deferred_cases: Array[StringName] = []

## Desk drawers that have become accessible (their authored unlock predicate held at a
## progression checkpoint), in that order. Access is kept once gained, even if a flag
## the predicate named later changes. Accessible is not opened.
var unlocked_drawers: Array[StringName] = []
## Accessible desk drawers the player has opened, in the order first opened. Opening a
## drawer is discovering what is in it: its resources become available then, never
## before, and nothing in a drawer is available unless the drawer is listed here.
var opened_drawers: Array[StringName] = []

## Post (Build 014). A package (DeliveryData) arrives in the drop box by the door when
## its event is applied, so which packages have arrived is `applied_events` itself.
## Parcels the player has opened, in that order (a letter needs no opening):
var opened_parcels: Array[StringName] = []
## Resources taken out of the drop box (to their home or the desk), in that order. A
## delivered resource not listed here is still in the drop box, in its package.
var unpacked_resources: Array[StringName] = []

## Away from the office (Build 016). Places travelled to, in the order first visited.
var visited_locations: Array[StringName] = []
## Features the player has looked at or spoken with (a person's "New" mark clears).
var seen_features: Dictionary[StringName, bool] = {}
## Discoveries written down, in order. Each applied its effects once, when made.
var discoveries: Array[StringName] = []
## Build 029: the story's durable facts (chapters entered, occurrence records). Part of
## progress so the one availability predicate can read chapters, and so it is saved
## with everything else.
var story := StoryState.new()
## Build 029: every package that has arrived in the drop box (events', replies' and
## story letters'), in the order they arrived. One lifecycle for all the post.
var delivered_packages: Array[StringName] = []
## Packages whose opening has been applied (a reply's or a story letter's effects, an
## occurrence acknowledged), once each.
var opened_post: Array[StringName] = []
## The letters and telegrams the player has written (CorrespondenceState).
var correspondence := CorrespondenceState.new()
## Telephone: call ID -> the outcome it ended with (completed calls); calls missed and
## not yet returned; calls whose effects have applied.
var calls_completed: Dictionary[StringName, StringName] = {}
var calls_missed: Array[StringName] = []
## Conversations (EncounterState) and interludes (InterludeState), built by GameSession
## with the library's content when null.
var encounters: EncounterState
var interludes: InterludeState
## What the player knows of the town plan (TownKnowledge), or null without a plan.
var town: TownKnowledge
## Archival snapshots taken at resolution: case ID -> CaseArchive.ArchiveRecord.
var archive_records: Dictionary[StringName, CaseArchive.ArchiveRecord] = {}
## What people have told the player in conversation (EncounterState.take_information
## entries, each with its source and the day), in the order heard.
var heard_information: Array[Dictionary] = []
## The player's own journal (JournalState).
var journal := JournalState.new()

## Daytime: visitors are received, the telephone and the door are answered.
const PHASE_DAY := &"day"
## Night (evening): unhurried solitary research. Nobody knocks; arrivals wait for the
## morning. Lasts until the player begins the next day.
const PHASE_NIGHT := &"night"
const PHASES: Array[StringName] = [PHASE_DAY, PHASE_NIGHT]

## Expected at the office: the visitor will come (an initial consultation when the
## case is not yet received, a requested return when it is open). Their arrival is
## presented only at the desk.
const VISIT_ARRIVING := &"arriving"
## Has knocked and waits at the door until the player answers.
const VISIT_AT_DOOR := &"at_door"
## Seated across the desk. At most one visitor at a time.
const VISIT_SEATED := &"seated"
const VISIT_STAGES: Array[StringName] = [VISIT_ARRIVING, VISIT_AT_DOOR, VISIT_SEATED]


func is_location_encountered(map_id: StringName, pin_id: StringName) -> bool:
	return encountered_locations.has(map_id) and encountered_locations[map_id].has(pin_id)
