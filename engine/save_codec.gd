class_name SaveCodec
extends RefCounted
## Converts a GameSession to the versioned save dictionary and back (architecture §6).
##
## The save holds stable IDs and normalized positions only, never node paths or
## pixels, in two records: `progress` (durable facts) and `workspace` (research
## context, including unfinished findings). Decoding validates everything against
## the loaded content before any of it is used:
## - `save_version` newer than this build reads -> NEWER_VERSION (never "repaired");
## - a different `library_id` -> OTHER_CONTENT (the save belongs to other content);
## - malformed records, missing fields, unknown IDs or broken invariants -> INVALID,
##   with reasons. A missing field is never read as "fresh game".
## A different `content_version` is accepted when every saved ID still resolves.
##
## Save-format policy: this build writes version 14 and reads versions 1 to 14.
## Older versions are migrated in memory, one step at a time, by pure deterministic
## functions; the result is then validated like any version 14 save. Nothing is
## written while loading; the next autosave writes version 14, and the older file
## becomes the backup. A save of a library that the loaded library `succeeds` (its
## manifest names the earlier library's id) is read as this library's
## (`migrated_from_library`), so classic slot saves continue in the campaign.
## - `migrate_v1()` (Build 003, before days and events): day 1, no applied events,
##   no explicit case unlocks, and the earliest open inquiry selected for research
##   (what Build 003 treated as the active inquiry).
## - `migrate_v2()` (Build 004, before visitor presence and contacts): every open
##   inquiry's visitor is away and their contact known, except the one Build 004
##   showed across the desk, who stays seated (a return consultation); a visitor
##   who had arrived with a question but had not been received was at the door in
##   Build 004 and is still there (seated, if their view was open); every view
##   returns to the desk. Desk entries keep their meaning: a letter on the desk
##   stays there, any other resource is in its home storage.
## - `migrate_v3()` (Build 005, before the doorway and deferral): nobody has been
##   deferred (`deferred_cases` is empty). Build 005's "Not now" sent a first-time
##   visitor back to wait at the door, so such a visitor is still at the door and
##   will be met in the doorway when it is answered. Visitor views keep their meaning:
##   a seated visitor (first or return consultation) had already been let in and
##   stays seated across the desk, consultation open; an expected visitor's arrival
##   is presented again; no Build 005 save holds a doorway view.
## - `migrate_v4()` (Build 006, before the Bible): no chapter of Scripture has been
##   read (`encountered_scripture` is empty), so no finding cites Scripture. The
##   Bible itself is available by default, so the session makes it available to the
##   migrated game like any resource added to the content after a save; it starts on
##   the bookshelf, unopened, with no reading position.
## - `migrate_v5()` (Build 007, before artifacts): no artifact has been inspected
##   (`workspace.inspections` is empty), and each desk entry's `book_id` is renamed
##   `resource_id`, because an entry can now also name an artifact. Artifacts available
##   by default are added by the session like any new default resource, in the
##   specimen cabinet and not yet looked at; later ones arrive through their events.
## - `migrate_v6()` (Build 008, before the comparative workspace): nothing has been
##   compared, so both panes are empty and the comparison returns to the desk.
## - `migrate_v7()` (Build 009, before the desk's drawers): no drawer has become
##   accessible or been opened (`unlocked_drawers` and `opened_drawers` are empty), so
##   nothing kept in a drawer is available. The session then makes accessible the
##   drawers whose unlock condition holds (as at any session start); opening them is
##   left to the player, so no discovery is invented.
## - `migrate_v8()` (Build 010, before the room's other walls): the player faced the desk,
##   except that a close-up of a fixture that now stands on a wall (the bookshelf, the
##   correspondence tray, the telephone, the specimen cabinet), or something read from
##   it, or a comparison returning to it, is reopened facing that wall, so closing it
##   leads there (`workspace.facing`, OfficeRoom.facing_for). With a visitor seated the
##   player stays in the chair: such a close-up (never left open by Build 010, which
##   showed the seated visitor on restart) becomes the visitor's consultation.
## - `migrate_v9()` (Build 011, before the working board): a book, letter or artifact
##   opened from the desk, or a comparison returning to one, was open over the seated
##   view; it is now open over the working board (`workspace.facing` "board"), which is
##   where the desk's things are read, so closing it leads back to the board. With a
##   visitor seated the player stays in the chair, and such a view (Build 011 showed
##   the seated visitor instead on restart) becomes the visitor's consultation. Every
##   other facing and view is kept: a wall stays a wall, the chair stays the chair.
## - `migrate_v10()` (Build 012, before day and night): adds `progress.phase` "day";
##   every earlier build played in daytime, changing nothing else.
## - `migrate_v11()` (Build 013, before piles and the drop box): nothing lay in a pile
##   (each desk entry gains `"on": ""`, resting on nothing, at its own position); every
##   package that had already come by post (its event applied) was put straight into its
##   home then, so it counts as delivered, opened and taken out (`opened_parcels`,
##   `unpacked_resources`): nothing appears in the drop box for an old delivery, and an
##   event not yet applied delivers to the drop box when it is.
## - `migrate_v12()` combines both version 12 formats, preserving existing pile,
##   post and travel state. Where no travel was recorded, the player is in the office.
## Every other field, stable ID, finding and desk position is kept as it was.
##
## Every save, of whatever version, is then settled by `settle_comparison()` (the Build
## 012 acceptance correction, which changes what a comparison may hold but not the
## format): a comparison is done at the working board with what
## lies on the desk. A pane showing an available source not on the desk (in its storage,
## or the wall map) is emptied, to offer the choice again; a comparison returning to a
## view away from the desk (at a wall, from the notebook or the map) or opened from the
## former reading stand over the chair is closed, leaving open the view it would have
## returned to. A save that already meets the rule is unchanged, so settling twice
## changes nothing; shapes no build wrote are still refused.
##
## Invariants checked: resolved cases were received; received cases could have been
## eligible (explicitly unlocked, or their min_day and required cases are met);
## applied events exist and could have happened by the saved day; explicit unlocks
## and available resources are explained by a default, a resolved case or an
## applied event; encounters, findings and desk entries refer to available
## resources; findings use only viewed pages and inspected pins and belong to
## received inquiries; the selected inquiry is open; each demonstrated connection is
## explained by a resolved case; visits name visitor cases that are expected, at the
## door or seated (at most one seated), never a resolved case, and an unreceived one
## only if it could have been eligible; deferred cases are distinct, unreceived
## visitor cases that could have been eligible; known contacts are exactly the
## contacts of received and deferred inquiries' visitors; the open view and the view
## it returns to are a possible combination (see GameSession.view_problem): a visitor
## view shows the seated visitor, a doorway view someone at the door; chapters read
## are whole chapters of the available Bible; Scripture in findings is a canonical
## passage in a chapter that was read; the Bible's reading position is one verse;
## an artifact's face in findings, its remembered face and its framing name a face of
## an available artifact that was looked at; each comparison pane shows a source lying
## on the desk at a place that was shown (GameSession.compared_problem), and the view
## the comparison returns to is the board or a book, letter or artifact opened from the
## desk, and the desk whenever the comparison is closed;
## each accessible drawer is a drawer of the desk whose unlock condition could have
## held by the saved day with the saved resolutions, each opened drawer is accessible,
## and a resource kept in a drawer is available only if its drawer was opened; an
## open drawer view names an opened drawer, and a resource read "from" a drawer is
## kept in an opened one; the player faces the desk, a wall or the working board from
## which the open view (and the comparison's way back) is reached, and faces the desk
## while a visitor is seated (OfficeRoom.facing_problem); (Build 014) every pile is
## well formed (GameSession.pile_problem), opened parcels are arrived parcels, and a
## resource is recorded as taken out of the drop box only if it arrived in a package.
##
## Version 13 combines piles and post with Build 016 travel: `progress.visited_locations`,
## `progress.seen_features` and `progress.discoveries`, and `workspace.location`
## ({"id", "viewpoint", "feature"}, "" for the office). `migrate_v12()` adds them empty:
## an older save is in the office, having been nowhere. A discovery must be one of the
## atlas's, made at a place visited; its unlocked items count as explained. Where the
## saved location, viewpoint or feature no longer fits the content (a place removed or
## closed, a viewpoint renamed, a feature gone), the player is put somewhere safe rather
## than the save refused: back in the office, or at the place's arrival viewpoint with
## nothing open (`decoded.relocated` says so). Away from the office, the office's own
## state must be the chair with nothing open, as leaving requires.

##
## Version 14 (Build 029, the one game) adds the systems that joined the session:
## `progress.story` (StorySave.state_to_dict: chapters reached and occurrence records),
## `progress.delivered_packages` (every package that has arrived, in order: events',
## replies' and story letters') and `progress.opened_post` (replies and story letters
## opened, their effects applied), `progress.correspondence` (CorrespondenceState),
## `progress.calls` ({"completed": {call: outcome}, "missed": [call]}),
## `progress.encounters` (EncounterState), `progress.interludes` (InterludeState),
## `progress.town` (TownKnowledge, or null without a town plan),
## `progress.archive_records` ({case: CaseArchive.ArchiveRecord}),
## `progress.heard_information` (what people said in conversation), and the root's
## `journal` (JournalState). `migrate_v13()` adds them empty, except that
## `delivered_packages` lists the packages of the events already applied, in their
## order, which is what had arrived. Nothing is invented: no chapter is entered, no
## call made, nobody met, nothing heard. The story then catches up at the session's
## first checkpoint, as it would for any content update.
## Effects of an entered chapter, an acknowledged occurrence, an opened reply, a
## completed call or an acknowledged conversation, and the contents of an arrived
## package, count as explaining what is available and which cases are unlocked.

const SAVE_VERSION := 14
const OLDEST_READABLE_VERSION := 1
const PROGRESS_KEYS: PackedStringArray = [
	"day", "available_resources", "encountered_resources", "encountered_evidence", "encountered_scripture", "encountered_locations",
	"explicitly_unlocked_cases", "applied_events", "received_cases", "resolved_cases",
	"demonstrated_connections", "story_flags", "hints_revealed", "visits", "known_contacts", "deferred_cases",
	"unlocked_drawers", "opened_drawers", "opened_parcels", "unpacked_resources", "phase",
	"visited_locations", "seen_features", "discoveries",
	"story", "delivered_packages", "opened_post", "correspondence", "calls", "encounters", "interludes", "town",
	"archive_records", "heard_information",
]
const WORKSPACE_KEYS: PackedStringArray = [
	"reading_positions", "map_selections", "findings", "selected_case", "desk", "open_view", "inspections", "comparison",
	"facing", "location",
]
const PANE_KEYS: PackedStringArray = ["kind", "id", "at", "frames"]
const RESOURCE_PREFIXES: PackedStringArray = ["book", "map", "artifact"]

enum Status { OK, INVALID, NEWER_VERSION, OTHER_CONTENT }


class Decoded:
	extends RefCounted
	var status: Status = Status.INVALID
	var errors: PackedStringArray = []
	var progress: ProgressState
	var workspace: WorkspaceState
	## The content_version recorded in the save ("" if absent).
	var saved_content_version := ""
	## The saved place could not be restored as it was (Build 016); the player was put
	## back in the office or at the place's arrival viewpoint. Empty when it was kept.
	var relocated := ""
	## The save_version the file was written with, when it was migrated (else 0).
	var migrated_from := 0
	## Build 029: the earlier library the save was written for, when the content
	## declares it continues that library (`succeeds`); else empty.
	var migrated_from_library: StringName = &""
	## Parts repaired while reading (Build 029: conversations, interludes and the
	## journal drop what no longer fits the content, with a notice, rather than refuse
	## the whole save). Empty when nothing was repaired.
	var notices: PackedStringArray = []

	func is_ok() -> bool:
		return status == Status.OK


# --- Encoding ----------------------------------------------------------------------

static func encode(session: GameSession) -> Dictionary:
	var progress := session.progress
	var workspace := session.workspace
	var world := _encode_world(progress)
	var locations := {}
	for map_id in _sorted(progress.encountered_locations.keys()):
		locations[map_id] = _sorted(progress.encountered_locations[StringName(map_id)].keys())
	var hints := {}
	for case_id in _sorted(progress.hints_revealed.keys()):
		hints[case_id] = progress.hints_revealed[StringName(case_id)]
	var flags := {}
	for flag in _sorted(progress.story_flags.keys()):
		flags[flag] = progress.story_flags[flag]

	var pages := {}
	var saved_pages := workspace.pages()
	for book_id in _sorted(saved_pages.keys()):
		pages[book_id] = String(saved_pages[StringName(book_id)])
	var pins := {}
	var saved_pins := workspace.pins()
	for map_id in _sorted(saved_pins.keys()):
		pins[map_id] = String(saved_pins[StringName(map_id)])
	var findings := {}
	for case_id in _sorted(workspace.findings_case_ids()):
		var record := workspace.findings_for(StringName(case_id))
		findings[case_id] = {
			"evidence": _strings(record.evidence),
			"location": {"map_id": String(record.map_id), "pin_id": String(record.pin_id)} if record.has_location() else null,
		}
	var visits: Array = []
	for case_id: StringName in progress.visits:
		visits.append({"case_id": String(case_id), "stage": String(progress.visits[case_id])})
	var desk: Array = []
	for entry in workspace.desk:
		desk.append({"resource_id": String(entry.resource_id), "on_desk": entry.on_desk,
			"x": snappedf(entry.position.x, 0.0001), "y": snappedf(entry.position.y, 0.0001), "on": String(entry.under)})
	var inspections := {}
	var faces := workspace.faces()
	var frames := workspace.frames()
	for artifact_id in _sorted(faces.keys()):
		var artifact := session.content.artifact(StringName(artifact_id))
		var own: Dictionary[StringName, WorkspaceState.ViewFrame] = {}
		for candidate in (artifact.views if artifact else []):
			if frames.has(candidate.id):
				own[candidate.id] = frames[candidate.id]
		var framed := _encode_frames(own)
		inspections[artifact_id] = {"view": String(faces[StringName(artifact_id)]), "frames": framed}
	var panes: Array = []
	for pane in WorkspaceState.COMPARE_PANES:
		var source := workspace.compared(pane)
		panes.append({"kind": String(source.kind), "id": String(source.resource_id), "at": String(source.at),
			"frames": _encode_frames(source.frames)} if source else null)

	return {
		"save_version": SAVE_VERSION,
		"library_id": String(session.content.library_id),
		"content_version": session.content.content_version,
		"progress": {
			"day": progress.day,
			"available_resources": _sorted(progress.available_resources.keys()),
			"encountered_resources": _sorted(progress.encountered_resources.keys()),
			"encountered_evidence": _sorted(progress.encountered_evidence.keys()),
			"encountered_scripture": _sorted(progress.encountered_scripture.keys()),
			"encountered_locations": locations,
			"explicitly_unlocked_cases": _strings(progress.explicitly_unlocked_cases),
			"applied_events": _strings(progress.applied_events),
			"received_cases": _strings(progress.received_cases),
			"resolved_cases": _strings(progress.resolved_cases),
			"demonstrated_connections": _strings(progress.demonstrated_connections),
			"story_flags": flags,
			"hints_revealed": hints,
			"visits": visits,
			"known_contacts": _strings(progress.known_contacts),
			"deferred_cases": _strings(progress.deferred_cases),
			"unlocked_drawers": _strings(progress.unlocked_drawers),
			"opened_drawers": _strings(progress.opened_drawers),
			"opened_parcels": _strings(progress.opened_parcels),
			"unpacked_resources": _strings(progress.unpacked_resources),
			"visited_locations": _strings(progress.visited_locations),
			"seen_features": _sorted(progress.seen_features.keys()),
			"discoveries": _strings(progress.discoveries),
			"phase": String(progress.phase),
			"story": world["story"],
			"delivered_packages": _strings(progress.delivered_packages),
			"opened_post": _strings(progress.opened_post),
			"correspondence": world["correspondence"],
			"calls": world["calls"],
			"encounters": world["encounters"],
			"interludes": world["interludes"],
			"town": world["town"],
			"archive_records": world["archive_records"],
			"heard_information": world["heard_information"],
		},
		"journal": progress.journal.to_dict(),
		"workspace": {
			"reading_positions": pages,
			"map_selections": pins,
			"findings": findings,
			"selected_case": String(workspace.selected_case_id),
			"desk": desk,
			"open_view": {"kind": String(workspace.open_view), "id": String(workspace.open_view_id),
				"from": String(workspace.open_view_from)},
			"inspections": inspections,
			"comparison": {
				"panes": panes,
				"back": {"kind": String(workspace.comparison_back_view), "id": String(workspace.comparison_back_id),
					"from": String(workspace.comparison_back_from)},
			},
			"facing": String(workspace.facing),
			"location": {"id": String(workspace.location_id), "viewpoint": String(workspace.location_viewpoint),
				"feature": String(workspace.location_feature)},
		},
	}


# --- Decoding ----------------------------------------------------------------------

static func decode(data: Variant, content: LibraryLoader.Result) -> Decoded:
	var decoded := Decoded.new()
	var errors := decoded.errors
	if not data is Dictionary:
		errors.append("the save is not a JSON object.")
		return decoded
	var root: Dictionary = data
	var version: Variant = root.get("save_version")
	if not ContentChecks.is_integer(version) or int(version) < 1:
		errors.append("save_version must be a positive integer (found %s)." % ContentChecks.describe(version))
		return decoded
	if int(version) > SAVE_VERSION:
		decoded.status = Status.NEWER_VERSION
		errors.append("the save has version %d; this build reads versions %d to %d." % [int(version), OLDEST_READABLE_VERSION, SAVE_VERSION])
		return decoded
	var library_id: Variant = root.get("library_id")
	if not library_id is String:
		errors.append("library_id must be a string.")
		return decoded
	if StringName(library_id) != content.library_id and content.succeeds.has(StringName(library_id)):
		decoded.migrated_from_library = StringName(library_id)
	elif StringName(library_id) != content.library_id:
		decoded.status = Status.OTHER_CONTENT
		errors.append("the save belongs to content \"%s\", not \"%s\"." % [library_id, content.library_id])
		return decoded
	if root.get("content_version") is String:
		decoded.saved_content_version = root["content_version"]
	if int(version) < SAVE_VERSION:
		decoded.migrated_from = int(version)
	if int(version) == 1:
		root = migrate_v1(root)
	if int(root["save_version"]) == 2:
		root = migrate_v2(root, content)
	if int(root["save_version"]) == 3:
		root = migrate_v3(root)
	if int(root["save_version"]) == 4:
		root = migrate_v4(root)
	if int(root["save_version"]) == 5:
		root = migrate_v5(root)
	if int(root["save_version"]) == 6:
		root = migrate_v6(root)
	if int(root["save_version"]) == 7:
		root = migrate_v7(root)
	if int(root["save_version"]) == 8:
		root = migrate_v8(root)
	if int(root["save_version"]) == 9:
		root = migrate_v9(root)
	if int(root["save_version"]) == 10:
		root = migrate_v10(root)
	if int(root["save_version"]) == 11:
		root = migrate_v11(root, content)
	if int(root["save_version"]) == 12:
		root = migrate_v12(root, content)
	if int(root["save_version"]) == 13:
		root = migrate_v13(root, content)
	root = settle_comparison(root)

	var progress := _decode_progress(root.get("progress"), content, errors)
	if errors.is_empty():
		var journal := JournalState.from_dict(root.get("journal"))
		if journal.state == null:
			errors.append("journal: %s." % journal.problem)
		else:
			progress.journal = journal.state
			decoded.notices.append_array(journal.notices)
	var workspace := _decode_workspace(root.get("workspace"), content, progress, errors)
	if errors.is_empty():
		decoded.relocated = _decode_location(root["workspace"].get("location"), content, progress, workspace, errors)
	if errors.is_empty():
		decoded.status = Status.OK
		decoded.progress = progress
		decoded.workspace = workspace
	return decoded


## Converts a version 1 save (Build 003) to version 2. Pure and deterministic: the
## input is not modified, and the same input always gives the same output. Records
## that are not objects are left for validation to reject.
static func migrate_v1(root: Dictionary) -> Dictionary:
	var data := root.duplicate(true)
	data["save_version"] = 2
	var progress: Variant = data.get("progress")
	var selected := ""
	if progress is Dictionary:
		# Build 003 had no days, events or explicit unlocks.
		progress["day"] = 1
		progress["applied_events"] = []
		progress["explicitly_unlocked_cases"] = []
		var received: Variant = progress.get("received_cases")
		var resolved: Variant = progress.get("resolved_cases")
		if received is Array and resolved is Array:
			for case_id: Variant in received:
				if not (resolved as Array).has(case_id):
					selected = str(case_id)
					break
	var workspace: Variant = data.get("workspace")
	if workspace is Dictionary:
		# Build 003 applied research to the earliest open inquiry.
		workspace["selected_case"] = selected
	return data


## Converts a version 2 save (Build 004) to version 3. Pure and deterministic: the
## input is not modified, and the same input and content always give the same
## output. `content` supplies only authored facts (who brought each inquiry, which
## inquiries a visitor brings and when they could arrive). Records that are not
## objects are left for validation to reject.
static func migrate_v2(root: Dictionary, content: LibraryLoader.Result) -> Dictionary:
	var data := root.duplicate(true)
	data["save_version"] = 3
	var progress: Variant = data.get("progress")
	var workspace: Variant = data.get("workspace")
	var view: Variant = workspace.get("open_view") if workspace is Dictionary else null
	var seated := ""
	if view is Dictionary and str(view.get("kind", "")) == String(WorkspaceState.VIEW_VISITOR):
		seated = str(view.get("id", ""))
	if progress is Dictionary:
		var received: Array = progress.get("received_cases") if progress.get("received_cases") is Array else []
		var resolved: Array = progress.get("resolved_cases") if progress.get("resolved_cases") is Array else []
		var contacts: Array = []
		var visits: Array = []
		for case_id: Variant in received:
			var inquiry := content.inquiry(StringName(str(case_id)))
			var visitor := content.character(inquiry.visitor_id) if inquiry else null
			if visitor and visitor.contact and not contacts.has(String(visitor.id)):
				contacts.append(String(visitor.id))
			if str(case_id) == seated and not resolved.has(case_id):
				visits.append({"case_id": seated, "stage": String(ProgressState.VISIT_SEATED)})
		for inquiry in content.cases:
			var case_id := String(inquiry.id)
			if inquiry.delivery_method != CaseData.DELIVERY_VISITOR or received.has(case_id) or resolved.has(case_id):
				continue
			if _was_at_door_v2(inquiry, progress):
				var stage := ProgressState.VISIT_SEATED if case_id == seated else ProgressState.VISIT_AT_DOOR
				visits.append({"case_id": case_id, "stage": String(stage)})
		progress["visits"] = visits
		progress["known_contacts"] = contacts
		# Normalization: a visitor view whose visitor could not be seated (Build 004
		# never wrote one) returns to the desk rather than invalidating the save.
		var placed := visits.any(func(visit: Dictionary) -> bool: return visit["case_id"] == seated)
		if not seated.is_empty() and not placed:
			view["kind"] = ""
			view["id"] = ""
	if view is Dictionary:
		# Build 003 and 004 also accepted {} for "no view".
		if not view.has("kind") and not view.has("id"):
			view["kind"] = ""
			view["id"] = ""
		view["from"] = ""
	return data


## Converts a version 3 save (Build 005) to version 4. Pure and deterministic: the
## input is not modified. Nobody had been deferred yet; everything else, including
## visits and the open view, keeps its meaning (see the policy above).
static func migrate_v3(root: Dictionary) -> Dictionary:
	var data := root.duplicate(true)
	data["save_version"] = 4
	var progress: Variant = data.get("progress")
	if progress is Dictionary:
		progress["deferred_cases"] = []
	return data


## Converts a version 4 save (Build 006) to version 5. Pure and deterministic: the
## input is not modified. Build 006 had no Bible, so no chapter had been read.
static func migrate_v4(root: Dictionary) -> Dictionary:
	var data := root.duplicate(true)
	data["save_version"] = 5
	var progress: Variant = data.get("progress")
	if progress is Dictionary:
		progress["encountered_scripture"] = []
	return data


## Converts a version 5 save (Build 007) to version 6. Pure and deterministic: the
## input is not modified. Build 007 had no artifacts, so none was inspected; desk
## entries keep their place and order, under the key that now names any resource.
static func migrate_v5(root: Dictionary) -> Dictionary:
	var data := root.duplicate(true)
	data["save_version"] = 6
	var workspace: Variant = data.get("workspace")
	if workspace is Dictionary:
		workspace["inspections"] = {}
		var desk: Variant = workspace.get("desk")
		if desk is Array:
			for entry: Variant in desk:
				if entry is Dictionary and (entry as Dictionary).has("book_id") and not (entry as Dictionary).has("resource_id"):
					entry["resource_id"] = entry["book_id"]
					(entry as Dictionary).erase("book_id")
	return data


## Converts a version 6 save (Build 008) to version 7. Pure and deterministic: the
## input is not modified. Build 008 had no comparative workspace, so nothing was being
## compared: both panes are empty and the comparison would return to the desk.
static func migrate_v6(root: Dictionary) -> Dictionary:
	var data := root.duplicate(true)
	data["save_version"] = 7
	var workspace: Variant = data.get("workspace")
	if workspace is Dictionary:
		workspace["comparison"] = {"panes": [null, null], "back": {"kind": "", "id": "", "from": ""}}
	return data


## Converts a version 7 save (Build 009) to version 8. Pure and deterministic: the input
## is not modified. Build 009 had no desk drawers, so none had become accessible or
## been opened, and nothing kept in one could be available.
static func migrate_v7(root: Dictionary) -> Dictionary:
	var data := root.duplicate(true)
	data["save_version"] = 8
	var progress: Variant = data.get("progress")
	if progress is Dictionary:
		progress["unlocked_drawers"] = []
		progress["opened_drawers"] = []
	return data


## Converts a version 8 save (Build 010) to version 9. Pure and deterministic: the input
## is not modified, and only the placement table of OfficeRoom is consulted. Build 010
## had one perspective, the seated view, so the player faces the desk, unless the open
## view is a close-up of a fixture that now stands on a wall (or something read from
## it, or a comparison returning to it): then the player faces that wall, so the view
## reopens there and closes back to it. With a visitor seated the player stays in the
## chair, and such a close-up becomes the seated visitor's consultation, which is what
## Build 010 showed on restart. Records that are not objects are left for validation.
static func migrate_v8(root: Dictionary) -> Dictionary:
	var data := root.duplicate(true)
	data["save_version"] = 9
	var workspace: Variant = data.get("workspace")
	if not workspace is Dictionary:
		return data
	var facing := OfficeRoom.DESK
	var view: Variant = workspace.get("open_view")
	if view is Dictionary and view.get("kind") is String and view.get("from") is String:
		var back_kind := WorkspaceState.VIEW_NONE
		var back_from := WorkspaceState.VIEW_NONE
		var comparison: Variant = workspace.get("comparison")
		var back: Variant = comparison.get("back") if comparison is Dictionary else null
		if back is Dictionary and back.get("kind") is String and back.get("from") is String:
			back_kind = StringName(back["kind"])
			back_from = StringName(back["from"])
		var required := OfficeRoom.facing_for(StringName(view["kind"]), StringName(view["from"]), back_kind, back_from)
		if required != OfficeRoom.ANY and required != OfficeRoom.DESK:
			var seated := _seated_case(data.get("progress"))
			if seated.is_empty():
				facing = required
			else:
				workspace["open_view"] = {"kind": String(WorkspaceState.VIEW_VISITOR), "id": seated, "from": ""}
	workspace["facing"] = String(facing)
	return data


## Converts a version 9 save (Build 011) to version 10. Pure and deterministic: the input
## is not modified, and only OfficeRoom's rule of which views belong to the desktop is
## consulted. Build 011 opened the desk's books, letters and artifacts over the seated
## view; Build 012 opens them over the working board. So when the player faced the chair
## with one of them open (or a comparison returning to one), the player now faces the
## board, and closing it leads back there. With a visitor seated the player stays in the
## chair and the view becomes the seated visitor's consultation, which is what Build 011
## showed on restart. Everything else, including every desk position and the order of the
## desk, is unchanged. Records that are not objects are left for validation.
static func migrate_v9(root: Dictionary) -> Dictionary:
	var data := root.duplicate(true)
	data["save_version"] = 10
	var workspace: Variant = data.get("workspace")
	if not workspace is Dictionary or workspace.get("facing") != String(OfficeRoom.DESK):
		return data
	var view: Variant = workspace.get("open_view")
	if not (view is Dictionary and view.get("kind") is String and view.get("from") is String):
		return data
	var back_kind := WorkspaceState.VIEW_NONE
	var back_from := WorkspaceState.VIEW_NONE
	var comparison: Variant = workspace.get("comparison")
	var back: Variant = comparison.get("back") if comparison is Dictionary else null
	if back is Dictionary and back.get("kind") is String and back.get("from") is String:
		back_kind = StringName(back["kind"])
		back_from = StringName(back["from"])
	if not OfficeRoom.is_board_view(StringName(view["kind"]), StringName(view["from"]), back_kind, back_from):
		return data
	var seated := _seated_case(data.get("progress"))
	if seated.is_empty():
		workspace["facing"] = String(OfficeRoom.BOARD)
	else:
		workspace["open_view"] = {"kind": String(WorkspaceState.VIEW_VISITOR), "id": seated, "from": ""}
	return data


## Converts a version 10 save (Build 012, before day and night) to version 11. Pure and
## deterministic: sets `save_version` 11 and adds `progress.phase` "day" (every earlier
## build played in daytime), changing nothing else. A progress record that is not an
## object is left for validation to reject.
static func migrate_v10(root: Dictionary) -> Dictionary:
	var data := root.duplicate(true)
	data["save_version"] = 11
	var progress: Variant = data.get("progress")
	if progress is Dictionary and not (progress as Dictionary).has("phase"):
		progress["phase"] = String(ProgressState.PHASE_DAY)
	return data


## Converts a version 11 save (Build 013 or the pre-merge Build 014 schema) to version
## 12. Pure and deterministic: pre-014 saves gain empty pile links and post records
## inferred from applied events; pre-013 Build 014 saves keep their existing pile/post
## state and gain the daytime phase.
static func migrate_v11(root: Dictionary, content: LibraryLoader.Result) -> Dictionary:
	var data := root.duplicate(true)
	data["save_version"] = 12
	var progress: Variant = data.get("progress")
	var has_post_state := progress is Dictionary \
		and ((progress as Dictionary).has("opened_parcels") or (progress as Dictionary).has("unpacked_resources"))
	if progress is Dictionary:
		if not progress.has("phase"):
			progress["phase"] = String(ProgressState.PHASE_DAY)
		if not has_post_state:
			var opened: Array = []
			var unpacked: Array = []
			var applied: Variant = progress.get("applied_events")
			if applied is Array:
				for event_id: Variant in applied:
					var event := content.event(StringName(event_id)) if event_id is String else null
					if event == null:
						continue
					for delivery in event.deliveries:
						if delivery.is_parcel():
							opened.append(String(delivery.id))
						for item in delivery.contents:
							unpacked.append(String(item))
			progress["opened_parcels"] = opened
			progress["unpacked_resources"] = unpacked
	var workspace: Variant = data.get("workspace")
	if not has_post_state and workspace is Dictionary and workspace.get("desk") is Array:
		for entry: Variant in workspace["desk"]:
			if entry is Dictionary and not entry.has("on"):
				entry["on"] = ""
	return data


## Version 12 on main had piles and post. Build 016 previews used version 12
## for travel instead, so those saves also need the pile and post migration.
static func migrate_v12(root: Dictionary, content: LibraryLoader.Result) -> Dictionary:
	var progress: Variant = root.get("progress")
	var workspace: Variant = root.get("workspace")
	var travel_preview: bool = progress is Dictionary and workspace is Dictionary \
		and progress.has("visited_locations") and progress.has("seen_features") \
		and progress.has("discoveries") and workspace.has("location") \
		and not progress.has("opened_parcels") and not progress.has("unpacked_resources")
	var data: Dictionary = migrate_v11(root, content) if travel_preview else root.duplicate(true)
	data["save_version"] = 13
	progress = data.get("progress")
	if progress is Dictionary:
		for key in ["visited_locations", "seen_features", "discoveries"]:
			if not progress.has(key):
				progress[key] = []
	workspace = data.get("workspace")
	if workspace is Dictionary and not workspace.has("location"):
		workspace["location"] = {"id": "", "viewpoint": "", "feature": ""}
	return data


## Converts a version 13 save (Build 016/028, before the one game) to version 14. Pure
## and deterministic: adds the Build 029 sections empty. The packages of events already
## applied are what had arrived, in that order (`delivered_packages`).
static func migrate_v13(root: Dictionary, content: LibraryLoader.Result) -> Dictionary:
	var data := root.duplicate(true)
	data["save_version"] = 14
	var progress: Variant = data.get("progress")
	if progress is Dictionary:
		var delivered: Array = []
		var applied: Variant = progress.get("applied_events")
		if applied is Array:
			for event_id: Variant in applied:
				var event := content.event(StringName(event_id)) if event_id is String else null
				if event != null:
					for delivery in event.deliveries:
						delivered.append(String(delivery.id))
		progress["story"] = StorySave.state_to_dict(StoryState.new())
		progress["delivered_packages"] = delivered
		progress["opened_post"] = []
		progress["correspondence"] = CorrespondenceState.new().to_dict()
		progress["calls"] = {"completed": {}, "missed": []}
		progress["encounters"] = EncounterState.new().to_dict()
		progress["interludes"] = InterludeState.new().to_dict()
		progress["town"] = null
		progress["archive_records"] = {}
		progress["heard_information"] = []
	if not data.has("journal"):
		data["journal"] = JournalState.new().to_dict()
	return data


## Settles a save under the Build 012 acceptance
## correction: the comparison is done at the working board with what lies on the desk.
## Pure and deterministic: the input is not modified, and a save that already meets the
## rule comes back equal.
## - A pane whose source is available but not lying on the desk (in its storage, or the
##   wall map) is emptied (null), so it offers the choice of a source again; the other
##   pane keeps its source and place.
## - A comparison returning anywhere but the board or a book, letter or artifact opened
##   from the desk (a book or artifact read at its close-up's wall, one opened from the
##   notebook, the map), or opened from the former reading stand over the chair, is
##   closed: the view it returns to is left open, as closing it would have left it (the
##   facing is kept, and that view was reached from it).
## A pane naming something unknown or unavailable, records that are not objects, and
## shapes no build wrote are not former states: they are left for validation to refuse.
static func settle_comparison(root: Dictionary) -> Dictionary:
	var data := root.duplicate(true)
	var workspace: Variant = data.get("workspace")
	var progress: Variant = data.get("progress")
	if not (workspace is Dictionary and progress is Dictionary) or not workspace.get("comparison") is Dictionary:
		return data
	var comparison: Dictionary = workspace["comparison"]
	var available: Variant = progress.get("available_resources")
	var on_desk: Dictionary = {}
	if workspace.get("desk") is Array and available is Array:
		for entry: Variant in workspace["desk"]:
			if entry is Dictionary and entry.get("on_desk") == true and entry.get("resource_id") is String \
					and (available as Array).has(entry["resource_id"]):
				on_desk[entry["resource_id"]] = true
	var panes: Variant = comparison.get("panes")
	if panes is Array:
		for pane in (panes as Array).size():
			var record: Variant = panes[pane]
			if record is Dictionary and record.get("id") is String and available is Array \
					and (available as Array).has(record["id"]) and not on_desk.has(record["id"]):
				panes[pane] = null
	var view: Variant = workspace.get("open_view")
	var back: Variant = comparison.get("back")
	if view is Dictionary and view.get("kind") == String(WorkspaceState.VIEW_COMPARE) and back is Dictionary \
			and back.get("kind") is String and back.get("id") is String and back.get("from") is String:
		# The two shapes saves could hold before the rule: a comparison returning to a view
		# away from the desk (where that view was), and one opened from the former reading
		# stand, over the chair. Anything else is left for validation.
		var away := not OfficeRoom.is_desk_comparison(StringName(back["kind"]), StringName(back["from"]))
		var stand: bool = back["kind"] == String(WorkspaceState.VIEW_NONE) and back["from"] == String(WorkspaceState.VIEW_NONE) \
			and workspace.get("facing") == String(OfficeRoom.DESK)
		if away or stand:
			workspace["open_view"] = {"kind": back["kind"], "id": back["id"], "from": back["from"]}
			comparison["back"] = {"kind": "", "id": "", "from": ""}
	return data


## The case of the visitor seated in an undecoded progress record, or "".
static func _seated_case(progress: Variant) -> String:
	var visits: Variant = progress.get("visits") if progress is Dictionary else null
	if visits is Array:
		for visit: Variant in visits:
			if visit is Dictionary and visit.get("stage") == String(ProgressState.VISIT_SEATED) and visit.get("case_id") is String:
				return visit["case_id"]
	return ""


## Whether Build 004 showed this unreceived visitor case at the door: explicitly
## unlocked, or its predicate held for the saved day, resolutions and flags.
static func _was_at_door_v2(inquiry: CaseData, progress: Dictionary) -> bool:
	var unlocked: Variant = progress.get("explicitly_unlocked_cases")
	if unlocked is Array and (unlocked as Array).has(String(inquiry.id)):
		return true
	var day: Variant = progress.get("day")
	var resolved: Variant = progress.get("resolved_cases")
	var flags: Variant = progress.get("story_flags")
	return inquiry.availability != null and ContentChecks.is_integer(day) and resolved is Array and flags is Dictionary \
		and inquiry.availability.holds_for(int(day), resolved, flags)


static func _decode_progress(raw: Variant, content: LibraryLoader.Result, errors: PackedStringArray) -> ProgressState:
	var progress := ProgressState.new()
	if not raw is Dictionary:
		errors.append("progress must be an object.")
		return progress
	var data: Dictionary = raw
	if not _require(data, PROGRESS_KEYS, "progress", errors):
		return progress
	var day: Variant = data["day"]
	if not (ContentChecks.is_integer(day) and int(day) >= 1):
		errors.append("progress.day must be a positive integer (found %s)." % ContentChecks.describe(day))
	else:
		progress.day = int(day)

	for resource_id in _ids(data, "available_resources", RESOURCE_PREFIXES, errors):
		if not content.has_resource(resource_id):
			errors.append("available resource \"%s\" is not in this content." % resource_id)
		progress.available_resources[resource_id] = true
	for resource_id in _ids(data, "encountered_resources", RESOURCE_PREFIXES, errors):
		if not progress.available_resources.has(resource_id):
			errors.append("encountered resource \"%s\" is not available." % resource_id)
		progress.encountered_resources[resource_id] = true
	for evidence_id in _ids(data, "encountered_evidence", ["page", "view"], errors):
		if String(evidence_id).begins_with("view_"):
			var artifact_id := content.artifact_of_view(evidence_id)
			if not progress.available_resources.has(artifact_id):
				errors.append("face \"%s\" that was looked at is not a face of an available artifact." % evidence_id)
			elif not progress.encountered_resources.has(artifact_id):
				errors.append("face \"%s\" was looked at, but %s is not recorded as inspected." % [evidence_id, artifact_id])
		elif not progress.available_resources.has(content.book_of_page(evidence_id)):
			errors.append("encountered page \"%s\" is not a page of an available book." % evidence_id)
		progress.encountered_evidence[evidence_id] = true

	_decode_scripture_read(data.get("encountered_scripture"), content, progress, errors)

	var locations: Variant = data.get("encountered_locations", {})
	if not locations is Dictionary:
		errors.append("progress.encountered_locations must be an object.")
	else:
		for map_id: Variant in locations:
			var map := content.map(StringName(map_id)) if map_id is String else null
			if map == null or not progress.available_resources.has(map.id):
				errors.append("encountered locations name map %s, which is not available." % ContentChecks.describe(map_id))
				continue
			var pins := {}
			for pin_id in _id_list(locations[map_id], "encountered_locations.%s" % map_id, ["loc"], errors):
				if map.pin(pin_id) == null:
					errors.append("encountered location \"%s\" is not a pin of %s." % [pin_id, map_id])
				pins[pin_id] = true
			progress.encountered_locations[map.id] = pins

	for case_id in _ids(data, "received_cases", ["case"], errors):
		if content.inquiry(case_id) == null:
			errors.append("received case \"%s\" is not in this content." % case_id)
		progress.received_cases.append(case_id)
	for case_id in _ids(data, "resolved_cases", ["case"], errors):
		if not progress.received_cases.has(case_id):
			errors.append("resolved case \"%s\" was never received." % case_id)
		progress.resolved_cases.append(case_id)

	# What resolved cases and applied events could have caused.
	var explained_items: Dictionary[StringName, bool] = {}
	var explained_cases: Dictionary[StringName, bool] = {}
	var explained_connections: Array[StringName] = []
	for case_id in progress.resolved_cases:
		var inquiry := content.inquiry(case_id)
		if inquiry:
			explained_connections.append_array(inquiry.connection_ids())
			_explain(inquiry.effects, "resolved case \"%s\"" % case_id, progress, explained_items, explained_cases, errors)
	for event_id in _ids(data, "applied_events", ["event"], errors):
		var event := content.event(event_id)
		if event == null:
			errors.append("applied event \"%s\" is not in this content." % event_id)
		elif not event.availability.could_have_held(progress.day, progress.resolved_cases):
			errors.append("applied event \"%s\" could not have happened by day %d with these cases resolved." % [event_id, progress.day])
		else:
			_explain(event.effects, "applied event \"%s\"" % event_id, progress, explained_items, explained_cases, errors)
		progress.applied_events.append(event_id)
	_decode_travel(data, content, progress, explained_items, errors)
	_decode_world(data, content, progress, explained_items, explained_cases, errors)
	for case_id in _ids(data, "explicitly_unlocked_cases", ["case"], errors):
		if content.inquiry(case_id) == null:
			errors.append("explicitly unlocked case \"%s\" is not in this content." % case_id)
		elif not explained_cases.has(case_id):
			errors.append("case \"%s\" is recorded as unlocked, but no resolved case or applied event unlocks it." % case_id)
		progress.explicitly_unlocked_cases.append(case_id)
	for case_id in progress.received_cases:
		var inquiry := content.inquiry(case_id)
		if inquiry == null or progress.explicitly_unlocked_cases.has(case_id):
			continue
		if inquiry.availability == null or not inquiry.availability.could_have_held(progress.day, progress.resolved_cases):
			errors.append("received case \"%s\" could not have been eligible by day %d." % [case_id, progress.day])

	for connection in _ids(data, "demonstrated_connections", ["connection"], errors):
		if not explained_connections.has(connection):
			errors.append("connection \"%s\" was not established by any resolved case." % connection)
		progress.demonstrated_connections.append(connection)
	_decode_drawers(data, content, progress, errors)
	var defaults := content.default_resources()
	for resource_id in progress.available_resources:
		var drawer_id := content.drawer_of(resource_id)
		if drawer_id != &"":
			if not progress.opened_drawers.has(drawer_id):
				errors.append("\"%s\" is available, but it is kept in desk drawer \"%s\", which was never opened." % [resource_id, drawer_id])
		elif not defaults.has(resource_id) and not explained_items.has(resource_id):
			errors.append("\"%s\" is available, but neither available by default nor unlocked by a resolved case or applied event." % resource_id)

	var flags: Variant = data.get("story_flags", {})
	if not flags is Dictionary:
		errors.append("progress.story_flags must be an object.")
	else:
		for flag: Variant in flags:
			if not ContentChecks.is_snake_case(flag) or not ContentChecks.is_flag_value(flags[flag]):
				errors.append("story flag %s is malformed." % ContentChecks.describe(flag))
			else:
				progress.story_flags[flag] = flags[flag]

	var hints: Variant = data.get("hints_revealed", {})
	if not hints is Dictionary:
		errors.append("progress.hints_revealed must be an object.")
	else:
		for case_id: Variant in hints:
			var inquiry := content.inquiry(StringName(case_id)) if case_id is String else null
			var count: Variant = hints[case_id]
			if inquiry == null or not progress.received_cases.has(inquiry.id):
				errors.append("hints are recorded for %s, which was not received." % ContentChecks.describe(case_id))
			elif not (ContentChecks.is_integer(count) and int(count) >= 0 and int(count) <= inquiry.hints.size()):
				errors.append("hints_revealed for \"%s\" must be 0..%d." % [case_id, inquiry.hints.size()])
			else:
				progress.hints_revealed[inquiry.id] = int(count)

	_decode_post(data, content, progress, errors)
	_decode_deferred(data.get("deferred_cases"), content, progress, errors)
	_decode_contacts(data.get("known_contacts"), content, progress, errors)
	_decode_visits(data.get("visits"), content, progress, errors)
	var phase: Variant = data["phase"]
	if not (phase is String and ProgressState.PHASES.has(StringName(phase))):
		errors.append("progress.phase must be \"day\" or \"night\" (found %s)." % ContentChecks.describe(phase))
	else:
		progress.phase = StringName(phase)
		if progress.phase == ProgressState.PHASE_NIGHT:
			for case_id: StringName in progress.visits:
				if progress.visits[case_id] != ProgressState.VISIT_ARRIVING:
					errors.append("the visitor for \"%s\" cannot be %s at night; visitors are received in daytime." \
						% [case_id, "seated" if progress.visits[case_id] == ProgressState.VISIT_SEATED else "at the door"])
	return progress


## The post (Build 014): opened parcels are distinct parcels that have arrived (their
## event applied); resources taken out of the drop box are distinct contents of packages
## that have arrived.
static func _decode_post(data: Dictionary, content: LibraryLoader.Result, progress: ProgressState, errors: PackedStringArray) -> void:
	for delivery_id in _ids(data, "opened_parcels", ["delivery"], errors):
		var delivery := content.delivery(delivery_id)
		if delivery == null or not delivery.is_parcel() or not progress.delivered_packages.has(delivery.id) \
				or progress.opened_parcels.has(delivery_id):
			errors.append("opened parcel \"%s\" is not a distinct parcel that has arrived." % delivery_id)
		else:
			progress.opened_parcels.append(delivery_id)
	for resource_id in _ids(data, "unpacked_resources", ["book", "artifact"], errors):
		var delivery := content.delivery_of(resource_id)
		if delivery == null or not progress.delivered_packages.has(delivery.id) or progress.unpacked_resources.has(resource_id):
			errors.append("\"%s\" is recorded as taken out of the drop box, but did not arrive in a package." % resource_id)
		else:
			progress.unpacked_resources.append(resource_id)


## Desk drawers: accessible ones are drawers of the desk whose unlock condition could
## have held by the saved day with the saved resolutions (flags can change later, and
## access is kept once gained), each listed once; opened ones are accessible.
static func _decode_drawers(data: Dictionary, content: LibraryLoader.Result, progress: ProgressState, errors: PackedStringArray) -> void:
	for drawer_id in _ids(data, "unlocked_drawers", ["drawer"], errors):
		var drawer := content.desk.drawer(drawer_id) if content.desk else null
		if drawer == null:
			errors.append("accessible drawer \"%s\" is not a drawer of this desk." % drawer_id)
		elif drawer.unlock == null or not drawer.unlock.could_have_held(progress.day, progress.resolved_cases):
			errors.append("drawer \"%s\" could not have become accessible by day %d with these cases resolved." % [drawer_id, progress.day])
		progress.unlocked_drawers.append(drawer_id)
	for drawer_id in _ids(data, "opened_drawers", ["drawer"], errors):
		if not progress.unlocked_drawers.has(drawer_id):
			errors.append("drawer \"%s\" is recorded as opened, but it is not accessible." % drawer_id)
		progress.opened_drawers.append(drawer_id)


## Chapters read: canonical whole-chapter references of the library's Bible, which
## must be available.
static func _decode_scripture_read(raw: Variant, content: LibraryLoader.Result, progress: ProgressState, errors: PackedStringArray) -> void:
	if not raw is Array:
		errors.append("progress.encountered_scripture must be an array of chapter references.")
		return
	var corpus := content.scripture()
	for value: Variant in raw:
		var passage := corpus.resolve(value) if corpus else null
		if passage == null or not passage.is_valid() or passage.id() != passage.chapter_id() or StringName(value) != passage.id():
			errors.append("chapter read %s is not a whole chapter of this archive's Bible." % ContentChecks.describe(value))
		elif not progress.available_resources.has(content.scripture_volume_id):
			errors.append("chapter read \"%s\" is in %s, which is not available." % [value, content.scripture_volume_id])
		elif progress.encountered_scripture.has(passage.id()):
			errors.append("chapter read \"%s\" is listed twice." % value)
		else:
			progress.encountered_scripture[passage.id()] = true


## Deferred cases: unreceived visitor cases whose visitor could have come by the
## saved day (explicitly unlocked, or the predicate could have held), each once.
static func _decode_deferred(raw: Variant, content: LibraryLoader.Result, progress: ProgressState, errors: PackedStringArray) -> void:
	for case_id in _id_list(raw, "progress.deferred_cases", ["case"], errors):
		var inquiry := content.inquiry(case_id)
		if inquiry == null or inquiry.delivery_method != CaseData.DELIVERY_VISITOR:
			errors.append("deferred case \"%s\" is not a visitor's inquiry in this content." % case_id)
		elif progress.received_cases.has(case_id):
			errors.append("deferred case \"%s\" has already been received." % case_id)
		elif not progress.explicitly_unlocked_cases.has(case_id) \
				and (inquiry.availability == null or not inquiry.availability.could_have_held(progress.day, progress.resolved_cases)):
			errors.append("the visitor for \"%s\" could not have called by day %d." % [case_id, progress.day])
		progress.deferred_cases.append(case_id)


## Known contacts are exactly those left by visitors: the contact of each received or
## deferred inquiry's visitor, and nothing else.
static func _decode_contacts(raw: Variant, content: LibraryLoader.Result, progress: ProgressState, errors: PackedStringArray) -> void:
	var explained: Array[StringName] = []
	for case_id in progress.received_cases + progress.deferred_cases:
		var inquiry := content.inquiry(case_id)
		var visitor := content.character(inquiry.visitor_id) if inquiry else null
		if visitor and visitor.contact and not explained.has(visitor.id):
			explained.append(visitor.id)
	for character_id in _id_list(raw, "progress.known_contacts", ["char"], errors):
		if not explained.has(character_id):
			errors.append("contact \"%s\" is recorded as known, but they brought no received or deferred inquiry." % character_id)
		progress.known_contacts.append(character_id)
	for character_id in explained:
		if not progress.known_contacts.has(character_id):
			errors.append("\"%s\" left their contact details (their inquiry was received or deferred), but the contact is not recorded." % character_id)


## Visits: ordered {case_id, stage} records for visitor cases (see ProgressState).
static func _decode_visits(raw: Variant, content: LibraryLoader.Result, progress: ProgressState, errors: PackedStringArray) -> void:
	if not raw is Array:
		errors.append("progress.visits must be an array of {case_id, stage} records.")
		return
	var seated := 0
	for record: Variant in raw:
		var valid: bool = record is Dictionary and (record as Dictionary).size() == 2 \
			and ContentChecks.is_stable_id(record.get("case_id"), "case") and record.get("stage") is String
		if not valid:
			errors.append("visit %s is malformed." % ContentChecks.describe(record))
			continue
		var case_id := StringName(record["case_id"])
		var stage := StringName(record["stage"])
		var inquiry := content.inquiry(case_id)
		if inquiry == null or inquiry.delivery_method != CaseData.DELIVERY_VISITOR:
			errors.append("visit for \"%s\", which is not a visitor's inquiry in this content." % case_id)
		elif not ProgressState.VISIT_STAGES.has(stage):
			errors.append("visit for \"%s\" has unknown stage \"%s\"." % [case_id, stage])
		elif progress.visits.has(case_id):
			errors.append("visit for \"%s\" is listed twice." % case_id)
		elif progress.resolved_cases.has(case_id):
			errors.append("the visitor for resolved inquiry \"%s\" cannot still be visiting." % case_id)
		elif not progress.received_cases.has(case_id) and not progress.explicitly_unlocked_cases.has(case_id) \
				and (inquiry.availability == null or not inquiry.availability.could_have_held(progress.day, progress.resolved_cases)):
			errors.append("the visitor for \"%s\" could not have been expected by day %d." % [case_id, progress.day])
		else:
			progress.visits[case_id] = stage
			if stage == ProgressState.VISIT_SEATED:
				seated += 1
	if seated > 1:
		errors.append("%d visitors are seated across the desk; there is room for one." % seated)


static func _decode_workspace(raw: Variant, content: LibraryLoader.Result, progress: ProgressState, errors: PackedStringArray) -> WorkspaceState:
	var workspace := WorkspaceState.new()
	if not raw is Dictionary:
		errors.append("workspace must be an object.")
		return workspace
	var data: Dictionary = raw
	if not _require(data, WORKSPACE_KEYS, "workspace", errors):
		return workspace

	var pages: Variant = data.get("reading_positions", {})
	if not pages is Dictionary:
		errors.append("workspace.reading_positions must be an object.")
	else:
		for book_id: Variant in pages:
			var book := content.book(StringName(book_id)) if book_id is String else null
			var page_id: Variant = pages[book_id]
			if book == null or not progress.available_resources.has(book.id):
				errors.append("reading position for %s, which is not an available book." % ContentChecks.describe(book_id))
			elif book.is_scripture():
				var place := book.scripture.resolve(page_id)
				if not place.is_valid() or place.first != place.last or StringName(page_id) != place.id():
					errors.append("reading position %s is not a verse of %s." % [ContentChecks.describe(page_id), book_id])
				else:
					workspace.remember_page(book.id, place.id())
			elif not (page_id is String and book.index_of_page(StringName(page_id)) >= 0):
				errors.append("reading position %s is not a page of %s." % [ContentChecks.describe(page_id), book_id])
			else:
				workspace.remember_page(book.id, StringName(page_id))

	var pins: Variant = data.get("map_selections", {})
	if not pins is Dictionary:
		errors.append("workspace.map_selections must be an object.")
	else:
		for map_id: Variant in pins:
			var pin_id: Variant = pins[map_id]
			if not (map_id is String and pin_id is String and progress.is_location_encountered(StringName(map_id), StringName(pin_id))):
				errors.append("map selection %s/%s is not an inspected pin." % [ContentChecks.describe(map_id), ContentChecks.describe(pin_id)])
			else:
				workspace.select_pin(StringName(map_id), StringName(pin_id))

	var findings: Variant = data.get("findings", {})
	if not findings is Dictionary:
		errors.append("workspace.findings must be an object.")
	else:
		for case_id: Variant in findings:
			_decode_findings(case_id, findings[case_id], content, progress, workspace, errors)

	var selected: Variant = data["selected_case"]
	if not selected is String:
		errors.append("workspace.selected_case must be a string.")
	elif not (selected as String).is_empty():
		var case_id := StringName(selected)
		if not progress.received_cases.has(case_id) or progress.resolved_cases.has(case_id):
			errors.append("selected inquiry %s is not an open inquiry." % ContentChecks.describe(selected))
		else:
			workspace.selected_case_id = case_id

	var desk: Variant = data.get("desk", [])
	if not desk is Array:
		errors.append("workspace.desk must be an array.")
	else:
		var seen: Dictionary[StringName, bool] = {}
		for entry: Variant in desk:
			var valid: bool = entry is Dictionary and (entry as Dictionary).size() == 5 and entry.get("resource_id") is String \
				and entry.get("on_desk") is bool and ContentChecks.is_number(entry.get("x")) and ContentChecks.is_number(entry.get("y")) \
				and entry.get("on") is String
			if not valid:
				errors.append("desk entry %s is malformed." % ContentChecks.describe(entry))
				continue
			var resource_id := StringName(entry["resource_id"])
			var at := Vector2(entry["x"], entry["y"])
			if not progress.available_resources.has(resource_id) or not content.is_desk_resource(resource_id) or seen.has(resource_id):
				errors.append("desk entry \"%s\" is not a distinct available book, letter or artifact." % resource_id)
			elif at.x < 0.0 or at.x > 1.0 or at.y < 0.0 or at.y > 1.0:
				errors.append("desk position of \"%s\" must be within 0..1." % resource_id)
			else:
				seen[resource_id] = true
				workspace.desk.append(WorkspaceState.DeskEntry.new(resource_id, entry["on_desk"], at, StringName(entry["on"])))
		var piles := GameSession.pile_problem(workspace.desk, content)
		if not piles.is_empty():
			errors.append("the desk's piles are not possible: %s." % piles)

	_decode_inspections(data.get("inspections"), content, progress, workspace, errors)

	var view: Variant = data.get("open_view")
	var view_valid: bool = view is Dictionary and (view as Dictionary).size() == 3 \
		and view.get("kind") is String and view.get("id") is String and view.get("from") is String
	if not view_valid:
		errors.append("workspace.open_view must be an object with kind, id and from strings (found %s)." % ContentChecks.describe(view))
	else:
		var kind := StringName(view["kind"])
		var resource_id := StringName(view["id"])
		var from := StringName(view["from"])
		var problem := GameSession.view_problem(kind, resource_id, from, content, progress)
		if not problem.is_empty():
			errors.append("open view %s is not possible: %s." % [ContentChecks.describe(view), problem])
		elif kind in [WorkspaceState.VIEW_BOOK, WorkspaceState.VIEW_MAP, WorkspaceState.VIEW_VISITOR, WorkspaceState.VIEW_DOORWAY,
				WorkspaceState.VIEW_ARTIFACT, WorkspaceState.VIEW_DRAWER] or resource_id == &"":
			workspace.open_view = kind
			workspace.open_view_id = resource_id
			workspace.open_view_from = from
		else:
			errors.append("open view %s names an ID, but that view shows none." % ContentChecks.describe(view))
	_decode_comparison(data.get("comparison"), content, progress, workspace, errors)
	_decode_facing(data.get("facing"), progress, workspace, errors)
	return workspace


## Which way the player faces (Build 011): the desk (""), a wall or (Build 012) the
## working board ("board"), from which the open view and the comparison's way back must
## be reached; the desk while a visitor is seated.
static func _decode_facing(raw: Variant, progress: ProgressState, workspace: WorkspaceState, errors: PackedStringArray) -> void:
	if not raw is String:
		errors.append("workspace.facing must be a string (found %s)." % ContentChecks.describe(raw))
		return
	var seated := progress.visits.values().has(ProgressState.VISIT_SEATED)
	var problem := OfficeRoom.facing_problem(StringName(raw), workspace.open_view, workspace.open_view_from,
		workspace.comparison_back_view, workspace.comparison_back_from, seated)
	if not problem.is_empty():
		errors.append("facing %s is not possible: %s." % [ContentChecks.describe(raw), problem])
	else:
		workspace.facing = StringName(raw)


## The comparison: {"panes": [pane or null, pane or null], "back": {kind, id, from}};
## a pane is {"kind", "id", "at", "frames"} (see WorkspaceState.ComparedSource). Each
## pane must show a source lying on the desk at a place that was shown; `back` is the
## view closing the comparison returns to: the board or a desk view while it is open,
## the desk otherwise. (settle_comparison has already emptied panes and closed a
## comparison that a save from before the rule held.)
static func _decode_comparison(raw: Variant, content: LibraryLoader.Result, progress: ProgressState,
		workspace: WorkspaceState, errors: PackedStringArray) -> void:
	var shaped: bool = raw is Dictionary and (raw as Dictionary).size() == 2 and raw.get("panes") is Array \
		and (raw["panes"] as Array).size() == WorkspaceState.COMPARE_PANES and raw.get("back") is Dictionary
	if not shaped:
		errors.append("workspace.comparison must be {panes: [two panes], back} (found %s)." % ContentChecks.describe(raw))
		return
	var panes: Array = raw["panes"]
	for pane in WorkspaceState.COMPARE_PANES:
		var record: Variant = panes[pane]
		if record == null:
			continue
		var valid: bool = record is Dictionary and (record as Dictionary).size() == PANE_KEYS.size() \
			and record.get("kind") is String and record.get("id") is String and record.get("at") is String \
			and record.get("frames") is Dictionary
		if not valid:
			errors.append("comparison pane %d must be null or {kind, id, at, frames} (found %s)." % [pane, ContentChecks.describe(record)])
			continue
		var source := WorkspaceState.ComparedSource.new(StringName(record["kind"]), StringName(record["id"]), StringName(record["at"]))
		var frames: Dictionary = record["frames"]
		var framed := true
		for view_key: Variant in frames:
			var frame: Variant = frames[view_key]
			if not (view_key is String and _is_frame(frame)):
				errors.append("comparison pane %d frame %s must be {zoom 1..%d, x 0..1, y 0..1} (found %s)." % [pane,
					ContentChecks.describe(view_key), int(WorkspaceState.MAX_SAVED_ZOOM), ContentChecks.describe(frame)])
				framed = false
				continue
			source.frames[StringName(view_key)] = WorkspaceState.ViewFrame.new(frame["zoom"], Vector2(frame["x"], frame["y"]))
		var problem := GameSession.compared_problem(source, content, progress)
		var entry := workspace.desk_entry(source.resource_id)
		if problem.is_empty() and (entry == null or not entry.on_desk):
			problem = "%s is not lying on the desk" % source.resource_id
		if not problem.is_empty():
			errors.append("comparison pane %d is not possible: %s." % [pane, problem])
		elif framed:
			workspace.set_compared(pane, source)
	var back: Dictionary = raw["back"]
	if not (back.size() == 3 and back.get("kind") is String and back.get("id") is String and back.get("from") is String):
		errors.append("workspace.comparison.back must be {kind, id, from} strings (found %s)." % ContentChecks.describe(back))
		return
	var kind := StringName(back["kind"])
	var id := StringName(back["id"])
	var from := StringName(back["from"])
	if workspace.open_view != WorkspaceState.VIEW_COMPARE:
		if kind != WorkspaceState.VIEW_NONE or id != &"" or from != WorkspaceState.VIEW_NONE:
			errors.append("the comparison is closed, but it is recorded as returning to %s." % ContentChecks.describe(back))
		return
	var problem := GameSession.comparison_back_problem(kind, id, from, content, progress)
	if not problem.is_empty():
		errors.append("the comparison cannot return to %s: %s." % [ContentChecks.describe(back), problem])
	else:
		workspace.set_comparison_back(kind, id, from)


static func _is_frame(frame: Variant) -> bool:
	return frame is Dictionary and (frame as Dictionary).size() == 3 and ContentChecks.is_number(frame.get("zoom")) \
		and ContentChecks.is_number(frame.get("x")) and ContentChecks.is_number(frame.get("y")) \
		and frame["zoom"] >= 1.0 and frame["zoom"] <= WorkspaceState.MAX_SAVED_ZOOM \
		and frame["x"] >= 0.0 and frame["x"] <= 1.0 and frame["y"] >= 0.0 and frame["y"] <= 1.0


## Frames by view ID, sorted, at the precision saves keep.
static func _encode_frames(frames: Dictionary[StringName, WorkspaceState.ViewFrame]) -> Dictionary:
	var encoded := {}
	for view_id in _sorted(frames.keys()):
		var frame := frames[StringName(view_id)]
		encoded[view_id] = {"zoom": snappedf(frame.zoom, 0.0001), "x": snappedf(frame.center.x, 0.0001), "y": snappedf(frame.center.y, 0.0001)}
	return encoded


## Inspections: for an available artifact that was looked at, the face last shown and
## how each of its faces was framed. {artifact_id: {"view": view_id, "frames":
## {view_id: {"zoom", "x", "y"}}}}, zoom 1..MAX_SAVED_ZOOM, centre 0..1.
static func _decode_inspections(raw: Variant, content: LibraryLoader.Result, progress: ProgressState,
		workspace: WorkspaceState, errors: PackedStringArray) -> void:
	if not raw is Dictionary:
		errors.append("workspace.inspections must be an object.")
		return
	for artifact_key: Variant in raw:
		var artifact := content.artifact(StringName(artifact_key)) if artifact_key is String else null
		var record: Variant = raw[artifact_key]
		if artifact == null or not progress.encountered_resources.has(artifact.id):
			errors.append("inspection of %s, which is not an available artifact that was looked at." % ContentChecks.describe(artifact_key))
			continue
		var valid: bool = record is Dictionary and (record as Dictionary).size() == 2 and record.get("view") is String \
			and record.get("frames") is Dictionary
		if not valid:
			errors.append("inspection of \"%s\" must be {view, frames} (found %s)." % [artifact.id, ContentChecks.describe(record)])
			continue
		var face := StringName(record["view"])
		if artifact.view(face) == null or not progress.encountered_evidence.has(face):
			errors.append("inspection of \"%s\" shows %s, which is not one of its faces that was looked at." % [artifact.id, ContentChecks.describe(record["view"])])
			continue
		workspace.remember_face(artifact.id, face)
		var frames: Dictionary = record["frames"]
		for view_key: Variant in frames:
			var frame: Variant = frames[view_key]
			var framed: bool = view_key is String and artifact.view(StringName(view_key)) != null \
				and progress.encountered_evidence.has(StringName(view_key))
			var shaped: bool = frame is Dictionary and (frame as Dictionary).size() == 3 and ContentChecks.is_number(frame.get("zoom")) \
				and ContentChecks.is_number(frame.get("x")) and ContentChecks.is_number(frame.get("y"))
			if not framed:
				errors.append("inspection of \"%s\" frames %s, which is not one of its faces that was looked at." % [artifact.id, ContentChecks.describe(view_key)])
			elif not shaped or frame["zoom"] < 1.0 or frame["zoom"] > WorkspaceState.MAX_SAVED_ZOOM \
					or frame["x"] < 0.0 or frame["x"] > 1.0 or frame["y"] < 0.0 or frame["y"] > 1.0:
				errors.append("inspection frame of \"%s\" must be {zoom 1..%d, x 0..1, y 0..1} (found %s)." % [
					view_key, int(WorkspaceState.MAX_SAVED_ZOOM), ContentChecks.describe(frame)])
			else:
				workspace.remember_frame(StringName(view_key), WorkspaceState.ViewFrame.new(frame["zoom"], Vector2(frame["x"], frame["y"])))


static func _decode_findings(case_id: Variant, raw: Variant, content: LibraryLoader.Result, progress: ProgressState,
		workspace: WorkspaceState, errors: PackedStringArray) -> void:
	if not (case_id is String and progress.received_cases.has(StringName(case_id))):
		errors.append("findings for %s, which was not received." % ContentChecks.describe(case_id))
		return
	if not raw is Dictionary:
		errors.append("findings for \"%s\" must be an object." % case_id)
		return
	var record := workspace.findings_for(StringName(case_id))
	for evidence_id in _evidence_list(raw.get("evidence", []), "findings.%s.evidence" % case_id, content, errors):
		if ScriptureCorpus.is_reference(evidence_id):
			if not progress.encountered_scripture.has(content.scripture().resolve(evidence_id).chapter_id()):
				errors.append("findings for \"%s\" include %s, from a chapter that was never read." % [case_id, evidence_id])
		elif String(evidence_id).begins_with("view_"):
			if not progress.encountered_evidence.has(evidence_id):
				errors.append("findings for \"%s\" include face \"%s\", which was never looked at." % [case_id, evidence_id])
		elif not progress.encountered_evidence.has(evidence_id):
			errors.append("findings for \"%s\" include page \"%s\", which was never viewed." % [case_id, evidence_id])
		record.evidence.append(evidence_id)
	var location: Variant = raw.get("location")
	if location == null:
		return
	var valid: bool = location is Dictionary and location.get("map_id") is String and location.get("pin_id") is String \
		and progress.is_location_encountered(StringName(location["map_id"]), StringName(location["pin_id"]))
	if not valid:
		errors.append("findings for \"%s\" propose %s, which is not an inspected pin." % [case_id, ContentChecks.describe(location)])
		return
	record.map_id = StringName(location["map_id"])
	record.pin_id = StringName(location["pin_id"])


## Findings evidence: distinct page IDs and canonical Scripture passages of this
## archive's Bible.
static func _evidence_list(raw: Variant, label: String, content: LibraryLoader.Result, errors: PackedStringArray) -> Array[StringName]:
	var ids: Array[StringName] = []
	if not raw is Array:
		errors.append("%s must be an array of page IDs, view IDs and Scripture references." % label)
		return ids
	var corpus := content.scripture()
	for value: Variant in raw:
		if ScriptureCorpus.is_reference(value):
			var passage := corpus.resolve(value) if corpus else null
			if passage == null or not passage.is_valid() or StringName(value) != passage.id():
				errors.append("%s contains %s, which is not a passage of this archive's Bible." % [label, ContentChecks.describe(value)])
				continue
		elif ContentChecks.is_stable_id(value, "view"):
			if content.artifact_of_view(StringName(value)) == &"":
				errors.append("%s contains %s, which is not a face of an artifact in this archive." % [label, ContentChecks.describe(value)])
				continue
		elif not ContentChecks.is_stable_id(value, "page"):
			errors.append("%s contains %s, which is not a page ID, view ID or Scripture reference." % [label, ContentChecks.describe(value)])
			continue
		if ids.has(StringName(value)):
			errors.append("%s lists \"%s\" twice." % [label, value])
		else:
			ids.append(StringName(value))
	return ids


## Records what one set of effects could have caused; its unlocked items must be available.
static func _explain(effects: Effects, source: String, progress: ProgressState, items: Dictionary[StringName, bool],
		cases: Dictionary[StringName, bool], errors: PackedStringArray) -> void:
	for item in effects.unlock_items:
		items[item] = true
		if not progress.available_resources.has(item):
			errors.append("%s unlocks \"%s\", which is not available." % [source, item])
	for unlocked in effects.unlock_cases:
		cases[unlocked] = true


## Places visited, features seen and discoveries made away from the office (Build 016).
## Each must name the atlas's; a discovery must have been made at a visited place, and
## what it unlocks counts as explained.
static func _decode_travel(data: Dictionary, content: LibraryLoader.Result, progress: ProgressState,
		explained: Dictionary[StringName, bool], errors: PackedStringArray) -> void:
	var atlas := content.atlas
	for location_id in _ids(data, "visited_locations", ["loc"], errors):
		if atlas == null or atlas.location(location_id) == null:
			errors.append("visited location \"%s\" is not in this content." % location_id)
		elif progress.visited_locations.has(location_id):
			errors.append("visited location \"%s\" is listed twice." % location_id)
		else:
			progress.visited_locations.append(location_id)
	for feature_id in _ids(data, "seen_features", ["feat"], errors):
		var place := atlas.location_of_feature(feature_id) if atlas else null
		if place == null:
			errors.append("seen feature \"%s\" is not in this content." % feature_id)
		elif not progress.visited_locations.has(place.id):
			errors.append("feature \"%s\" was seen, but %s was never visited." % [feature_id, place.id])
		else:
			progress.seen_features[feature_id] = true
	for discovery_id in _ids(data, "discoveries", ["disc"], errors):
		var found := atlas.discovery(discovery_id) if atlas else null
		if found == null:
			errors.append("discovery \"%s\" is not in this content." % discovery_id)
			continue
		var feature_id := atlas.feature_of_discovery(discovery_id).id
		if not progress.seen_features.has(feature_id) or progress.discoveries.has(discovery_id):
			errors.append("discovery \"%s\" was not made at a feature that was seen, or is listed twice." % discovery_id)
			continue
		progress.discoveries.append(discovery_id)
		var no_cases: Dictionary[StringName, bool] = {}
		_explain(found.effects, "discovery \"%s\"" % discovery_id, progress, explained, no_cases, errors)


## Where the player is (Build 016). Returns "" when restored as saved, else a short
## account of where the player was put instead (never an error: content may change).
static func _decode_location(raw: Variant, content: LibraryLoader.Result, progress: ProgressState,
		workspace: WorkspaceState, errors: PackedStringArray) -> String:
	if not (raw is Dictionary and raw.get("id") is String and raw.get("viewpoint") is String and raw.get("feature") is String):
		errors.append("workspace.location must be {\"id\", \"viewpoint\", \"feature\"} strings.")
		return ""
	var location_id := StringName(raw["id"])
	if location_id == &"" or location_id == AtlasLoader.HOME_ID:
		return ""
	if workspace.open_view != WorkspaceState.VIEW_NONE or workspace.facing != OfficeRoom.DESK:
		errors.append("the player is away at %s, but the office has a view open." % location_id)
		return ""
	var place := content.atlas.location(location_id) if content.atlas else null
	if place == null or not progress.visited_locations.has(location_id) \
			or (place.availability != null and not place.availability.holds(progress)):
		return "The place you were visiting is not there now; you are back in the office."
	workspace.location_id = location_id
	var view := place.viewpoint(StringName(raw["viewpoint"]))
	var note := ""
	if view == null:
		view = place.viewpoint(place.arrival_viewpoint)
		note = "You are back where you arrived at %s." % place.name
	workspace.location_viewpoint = view.id
	var feature_id := StringName(raw["feature"])
	var item := view.feature(feature_id)
	if feature_id != &"" and note.is_empty():
		if item == null or (item.availability != null and not item.availability.holds(progress)) \
				or not progress.seen_features.has(feature_id):
			note = "What you were looking at is not there now."
		else:
			workspace.location_feature = feature_id
	return note


## Reports each missing key; returns true when all are present.
static func _require(data: Dictionary, keys: PackedStringArray, label: String, errors: PackedStringArray) -> bool:
	var complete := true
	for key in keys:
		if not data.has(key):
			errors.append("%s.%s is missing." % [label, key])
			complete = false
	return complete


## Reads progress[key] as a list of distinct stable IDs with one of the prefixes.
static func _ids(data: Dictionary, key: String, prefixes: PackedStringArray, errors: PackedStringArray) -> Array[StringName]:
	return _id_list(data.get(key, []), "progress." + key, prefixes, errors)


static func _id_list(raw: Variant, label: String, prefixes: PackedStringArray, errors: PackedStringArray) -> Array[StringName]:
	var ids: Array[StringName] = []
	if not raw is Array:
		errors.append("%s must be an array of IDs." % label)
		return ids
	for value: Variant in raw:
		if not ContentChecks.is_stable_id_of(value, prefixes):
			errors.append("%s contains %s, which is not a %s ID." % [label, ContentChecks.describe(value), "/".join(prefixes)])
		elif ids.has(StringName(value)):
			errors.append("%s lists \"%s\" twice." % [label, value])
		else:
			ids.append(StringName(value))
	return ids


static func _sorted(keys: Array) -> Array[String]:
	var result: Array[String] = []
	for key: Variant in keys:
		result.append(str(key))
	result.sort()
	return result


static func _strings(ids: Array[StringName]) -> Array[String]:
	var result: Array[String] = []
	for id in ids:
		result.append(String(id))
	return result



# --- Build 029: the one world -------------------------------------------------------

static func _encode_world(progress: ProgressState) -> Dictionary:
	var completed := {}
	for call_id in _sorted(progress.calls_completed.keys()):
		completed[call_id] = String(progress.calls_completed[StringName(call_id)])
	var records := {}
	for case_id in _sorted(progress.archive_records.keys()):
		records[case_id] = progress.archive_records[StringName(case_id)].to_dict()
	return {
		"story": StorySave.state_to_dict(progress.story),
		"correspondence": progress.correspondence.to_dict(),
		"calls": {"completed": completed, "missed": _strings(progress.calls_missed)},
		"encounters": progress.encounters.to_dict() if progress.encounters else EncounterState.new().to_dict(),
		"interludes": progress.interludes.to_dict() if progress.interludes else InterludeState.new().to_dict(),
		"town": progress.town.to_dict() if progress.town else null,
		"archive_records": records,
		"heard_information": progress.heard_information.duplicate(true),
	}


## The Build 029 sections. Strict where a fact explains something else (the story,
## the post, replies, calls); tolerant, with notices, where the record is only a
## position in something (a conversation, an interlude), as their own formats are.
static func _decode_world(data: Dictionary, content: LibraryLoader.Result, progress: ProgressState,
		items: Dictionary[StringName, bool], cases: Dictionary[StringName, bool], errors: PackedStringArray) -> void:
	# The story.
	var raw_story: Variant = data.get("story")
	if content.story != null:
		var story_errors: PackedStringArray = []
		var state := StorySave.state_from_dict(raw_story, content.story, story_errors, -1)
		errors.append_array(ContentChecks.prefixed("progress.story", story_errors))
		progress.story = state
		for chapter_id in state.reached_chapters:
			_explain(content.story.chapter(chapter_id).on_enter, "chapter \"%s\"" % chapter_id, progress, items, cases, errors)
		for occurrence_id in state.records:
			var record: StoryState.Record = state.records[occurrence_id]
			if record.state == StoryState.ACKNOWLEDGED or record.acknowledged_day > 0:
				_explain(content.story.occurrence(occurrence_id).effects, "occurrence \"%s\"" % occurrence_id, progress, items, cases, errors)
	elif raw_story is Dictionary and ((raw_story.get("records", {}) as Dictionary).size() > 0 if raw_story.get("records") is Dictionary else false):
		errors.append("progress.story records a story, but this content has none.")
	# Correspondence (before the post: a reply's package arrives once it is delivered).
	if content.correspondence != null:
		var corr_errors: PackedStringArray = []
		var state := CorrespondenceState.from_dict(data.get("correspondence"), content.correspondence, progress.day, corr_errors)
		errors.append_array(corr_errors)
		if state != null:
			progress.correspondence = state
			for request_id in state.records:
				if state.records[request_id].status == CorrespondenceState.OPENED:
					_explain(content.correspondence.request(request_id).reply.effects, "reply to \"%s\"" % request_id, progress, items, cases, errors)
	# The post.
	for delivery_id in _ids(data, "delivered_packages", ["delivery"], errors):
		var delivery := content.delivery(delivery_id)
		if delivery == null:
			errors.append("delivered package \"%s\" is not in this content." % delivery_id)
			continue
		if not _could_have_arrived(delivery, content, progress):
			errors.append("package \"%s\" is recorded as arrived, but what brings it has not happened." % delivery_id)
			continue
		progress.delivered_packages.append(delivery_id)
		for item in delivery.contents:
			items[item] = true
	for delivery_id in _ids(data, "opened_post", ["delivery"], errors):
		var delivery := content.delivery(delivery_id)
		if delivery == null or delivery.source_kind == DeliveryData.SOURCE_EVENT or not progress.delivered_packages.has(delivery_id):
			errors.append("opened post \"%s\" is not a reply or story letter that has arrived." % delivery_id)
		else:
			progress.opened_post.append(delivery_id)
	# Calls.
	var calls: Variant = data.get("calls")
	if not (calls is Dictionary and calls.get("completed") is Dictionary and calls.get("missed") is Array):
		errors.append("progress.calls must be {\"completed\": {}, \"missed\": []}.")
	else:
		for call_id: Variant in calls["completed"]:
			var call := content.call_data(StringName(str(call_id)))
			var outcome: Variant = calls["completed"][call_id]
			if call == null or not outcome is String:
				errors.append("completed call %s is not a call of this content." % ContentChecks.describe(call_id))
				continue
			progress.calls_completed[call.id] = StringName(outcome)
			_explain(call.effects, "call \"%s\"" % call.id, progress, items, cases, errors)
			if call.outcome_effects.has(StringName(outcome)):
				_explain(call.outcome_effects[StringName(outcome)], "call \"%s\"" % call.id, progress, items, cases, errors)
		for call_id in _id_list(calls["missed"], "progress.calls.missed", ["call"], errors):
			if content.call_data(call_id) == null or progress.calls_completed.has(call_id):
				errors.append("missed call \"%s\" is not an unanswered call of this content." % call_id)
			else:
				progress.calls_missed.append(call_id)
	# Conversations and interludes (repaired with notices by their own formats).
	var notices: PackedStringArray = []
	progress.encounters = EncounterState.from_dict(data.get("encounters"), content.encounters_by_id(), notices)
	for occurrence_id in progress.encounters.records:
		var record: EncounterState.Record = progress.encounters.records[occurrence_id]
		if record.acknowledged:
			var encounter := content.encounter(record.encounter)
			_explain(encounter.effects, "conversation \"%s\"" % occurrence_id, progress, items, cases, errors)
			if encounter.outcome_effects.has(record.outcome):
				_explain(encounter.outcome_effects[record.outcome], "conversation \"%s\"" % occurrence_id, progress, items, cases, errors)
	progress.interludes = InterludeState.from_dict(data.get("interludes"), content.interludes_by_id(), notices)
	# The town plan.
	var raw_town: Variant = data.get("town")
	if content.town != null and raw_town != null:
		var town_errors: PackedStringArray = []
		progress.town = TownKnowledge.from_dict(content.town, raw_town, town_errors)
		errors.append_array(ContentChecks.prefixed("progress.town", town_errors))
	# Archive records: snapshots of resolved inquiries only.
	var raw_records: Variant = data.get("archive_records")
	if not raw_records is Dictionary:
		errors.append("progress.archive_records must be an object.")
	else:
		for case_id: Variant in raw_records:
			var record := CaseArchive.ArchiveRecord.from_dict(raw_records[case_id])
			if record == null or String(record.case_id) != str(case_id) or not progress.resolved_cases.has(record.case_id):
				errors.append("archive record %s is not a record of a resolved inquiry." % ContentChecks.describe(case_id))
			else:
				progress.archive_records[record.case_id] = record
	var heard: Variant = data.get("heard_information")
	if not heard is Array:
		errors.append("progress.heard_information must be an array.")
	else:
		for item: Variant in heard:
			if item is Dictionary and item.get("summary") is String:
				progress.heard_information.append((item as Dictionary).duplicate(true))
			else:
				errors.append("progress.heard_information holds a malformed entry.")


## Whether what brings a package has happened: its event applied, its reply delivered
## (or opened), its story letter presented (or acknowledged).
static func _could_have_arrived(delivery: DeliveryData, content: LibraryLoader.Result, progress: ProgressState) -> bool:
	match delivery.source_kind:
		DeliveryData.SOURCE_EVENT:
			return progress.applied_events.has(delivery.event_id)
		DeliveryData.SOURCE_REPLY:
			return progress.correspondence.status(delivery.source_id) in [CorrespondenceState.DELIVERED, CorrespondenceState.OPENED]
		DeliveryData.SOURCE_OCCURRENCE:
			return progress.story.records.has(delivery.source_id) and progress.story.records[delivery.source_id].count >= 1
	return false
