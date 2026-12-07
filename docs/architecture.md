# Archivist — Technical Architecture

> **Status:** Foundational Architecture (v0.2)
>
> **Engine:** Godot 4, typed GDScript
>
> **Target:** Native desktop (Linux, Windows, macOS) and mobile (Android, iOS)
>
> **Architecture:** 2D, state-driven, data-driven, local-first

## 1. Architectural Philosophy

The interface is the game world. No server-side backend, combat, 3D locomotion or multiplayer is required. Read [Game Design](game_design.md) for product intent and [Content Schema](schema.md) for the provisional data contract.

1. **Separate engine, content and presentation.** Research inquiries, evidence, Scripture, resources and dialogue are authored data. Scenes present content and translate input to actions; reusable rules validate actions and update state.
2. **Prefer Godot's native facilities.** Use reusable scenes, typed scripts, Control nodes, signals, AnimationPlayer and resources where they solve real needs. Use local signals or explicit method calls first; a global event bus is not mandatory. Avoid a service framework before the first playable interaction.
3. **Local-first, deterministic domain logic.** Given the same content and game state, an inquiry submission has the same outcome. Maintain one authoritative mutable game state; presentation is derived from it. Persist useful workspace state separately from progress within the same save.
4. **One game across devices.** Keep gameplay rules independent of rendering, screen size and input method. Small screens may use focused views rather than reproducing the desktop composition.

Godot 4 and typed GDScript are decided. Pin an exact stable Godot release and matching export templates when bootstrapping; record the version and update deliberately. Start with Compatibility rendering, but verify actual effects and device support. No requirement for a particular art suite, testing add-on, scripting framework or global singleton architecture.

## 2. Repository Structure

The following is a direction, not a required scaffold. Add directories as their contents become necessary.

```text
Archivist/
├── project.godot
├── scenes/                    # Reusable .tscn scenes and presentation scripts
│   ├── office/
│   ├── objects/
│   ├── workspace/
│   ├── visitors/
│   └── menus/
├── engine/                    # Typed, testable domain and persistence logic
├── content/                   # Redistributable demonstration content
│   ├── scripture/
│   ├── books/
│   ├── maps/
│   ├── artifacts/
│   ├── cases/
│   ├── characters/
│   └── events/
├── assets/                    # Redistributable art, typography, shaders, audio
├── tools/                     # Lightweight content checks as needed
├── tests/
└── docs/
    ├── game_design.md
    ├── architecture.md
    └── schema.md
```

The repository is public. Only authorized redistributable assets and synthetic/demo cases belong in Git. Keep private production corpus and source artwork outside the repository and public CI; assemble commercial builds in an authorized environment. Do not assume .gitignore removes previously committed data or that a Godot PCK conceals shipped answers. Ignore generated .godot/ files, exports, local saves, signing credentials and secrets; track source scenes, scripts, Godot UID sidecars where generated, and nonsecret export presets. No licensing decision for our own code is implied by choosing Godot.

## 3. Office and Workspace Composition

Illustrative scene decomposition (not a binding node hierarchy):

```text
HistorianOffice
├── Environment                 # Background, window, ambient effects
├── OfficeObjects               # Bookshelf, cabinets, calendar, door, wall map
├── Workspace                   # Desk, documents, map/reader/inspection views
├── Visitors                    # Doorway, seated figure, consultation, findings submission
└── UI                          # Received inquiries, optional hints, settings
```

An interactable object has a stable content ID, a visual representation and input behavior. A book emits or requests an open action with its ID; it does not know which case is active. The workspace instantiates a reusable book reader from data. The same reader can present a full-screen mobile close-up or a desktop document on the desk.

Use Control containers and anchors for responsive text and interface elements; scale/crop environment art deliberately without stretching interactive hit regions. Map artwork, pin coordinates, zoom and pan use one consistent transform. Prevent modal input leaking to the scene underneath. Reopening a document or returning from a close-up should retain useful context.

**As implemented (Build 005).** `scenes/office/historian_office.tscn` is the seated home view: the desk (`Workspace`) fills the lower middle, and fixtures stand around it (bookcase, window, wall map, calendar, notebook, door on the wall; the correspondence tray on a side cabinet and the candlestick telephone on a side table). Fixture placement is scene data (anchors) only: no rule reads where anything is drawn, so artwork can replace the placeholders by editing the scene. Each fixture opens one fixed close-up built on a small shared base (`office_sheet.gd`): `ShelfView`, `InboxView`, `TelephoneView`, plus the existing reader, map, notebook, calendar and visitor views. One view is open at a time; everything beneath is inert to pointer and focus. The reader and the notebook return to the view they were opened from (desk, shelf, tray, or a seated visitor), and that origin is saved with the open view. `GameSession` owns placement (`retrieve_to_desk`, `return_to_storage`, `move_on_desk`), unread state, the visit lifecycle and return requests; the office only translates input into those actions. `ArrivalDirector` presents expected arrivals (window profile, then knock) only while `HistorianOffice.is_at_desk()`; only the knock (`announce_arrival`) is a game fact. Leaving the desk mid-arrival suspends the presentation (Build 006 playtest correction): the profile is hidden and not replayed for that visit (a pass interrupted midway counts as shown), no time passes away from the desk, and back at the desk only the remaining post-pass wait is left before the knock. A later appointment by the same person is a new visit with its own pass. A full restart starts an unannounced arrival again, since the presentation is not saved. The knock sound is synthesized at run time (`knock_sound.gd`), with a visible badge pulse on the door so nothing depends on hearing it. `--arrival-seconds=N` and `--fast-arrivals` set the whole arrival, profile to knock (default 7.5 seconds: a pass of at most 3.5 seconds, then 4 seconds; fast 2 seconds). Each frame counts for at most 0.25 seconds, so a paused or suspended app does not use up the wait.

**As implemented (Build 006, issue #16).** The human encounter separates three things that Build 005 joined: answering the door, inviting someone in, and receiving an inquiry.

- **Doorway.** Pressing the door opens `DoorwayView` (an `OfficeSheet`): a chooser with portraits when several people wait, otherwise one visitor in the door frame with **Invite … in**, **Another time** and, if others wait, **Someone else**; the header's **Ask them to wait** leaves them at the door. The doorway is an open view (`WorkspaceState.VIEW_DOORWAY`, id = the case), not a visit stage: answering changes no fact except which view is open, and it is saved so a restart reopens it. It never receives an inquiry, records an encounter or judges findings.
- **Invitation.** `GameSession.invite_in` seats the visitor (stage `seated`) and turns the doorway view into the visitor view in one state change; the office then fades from the doorway to the home view (`HistorianOffice.transition_seconds`, 0.6 s; tests use 0). The fade is presentation only: the state is already final when it starts, input is blocked while it runs (`is_transitioning()` counts as a modal view), and closing the game mid-fade restarts with the visitor seated. The consultation appears in the second half of the fade but stays busy (`VisitorView.set_busy`: buttons disabled, no focus, Escape swallowed, `close()` refused) until the fade completes, so no pointer, touch or key can receive, defer, present, open the notebook or close it early; the office's handlers also ignore requests while a fade runs. A fade replaced by another always runs its clean-up first. Departure works the same way in reverse: the visit ends, then the figure fades from the chair.
- **The chair.** `VisitorChair` (`scenes/objects/visitor_chair.gd`) is an office fixture in `Environment`, in front of the window and behind the desk's top edge, off the desktop and ignoring the mouse, so desk positions, stacking and hit-testing are unchanged. Its child `SeatedFigure` shows whoever is seated (`office.seated_figure_id()`) and is empty otherwise. `VisitorView` is no longer a separate scene with its own portrait: it is a panel on the right of the room that dims everything except the chair (`spotlight`).
- **Deferral.** `ProgressState.deferred_cases` lists visitor cases asked to come another time before receipt (from the doorway, `defer_at_door`, or from the chair, `defer_consultation`). Deferring learns the visitor's contact and ends the visit. A case stays listed until it is received, including while its callback visit is under way. Deferred cases are not expected again automatically (`_expect_eligible_visitors` skips them); `request_initial_consultation` (or `request_visit`, which dispatches to it or to `request_return`) makes the visitor expected once, idempotently, and receives nothing. A returning visitor deferred at the door simply ends the visit; their inquiry stays open and callable.
- **Identity.** One `CharacterData.Appearance` per person (from the character file, or a neutral placeholder) is drawn by one painter, `FigurePainter`: `draw_portrait` (doorway, chooser, notebook and telephone, via `CharacterPortrait`), `draw_bust` (the seated figure) and `draw_profile` (the window, set by `ArrivalDirector` for the arriving case). An authored portrait texture, when present, replaces the drawn portrait.

**As implemented (Build 007, issue #18).** The Scriptures.

- **Corpus.** `engine/scripture_corpus.gd` (`ScriptureCorpus`) loads and validates `content/scripture/asv_1901.json` (schema §2) once, when the library loads the Bible volume, and is the only owner of the text: one copy in the repository, one in the export, none in saves. It parses and resolves references (`parse_reference`, `resolve` → `Passage` with book, chapter, first/last verse), lists a passage's verse IDs (for coverage), gives chapter lengths, the next and previous chapter across book boundaries, and display references ("Matthew 2:22–23"). It has no scene or session dependency, so the validator, save codec and tests use it directly. The dataset is produced offline by `tools/import_asv.py` (Python standard library only; never run by the game) and checked against the distributor's other formats; the game makes no network request.
- **The Bible as a resource.** `book_asv_1901` is a `scripture_volume` (`BookData.is_scripture()`), a default resource kept on the bookshelf with a black and gilt placeholder cover (`BookObject.SCRIPTURE_STYLE`). It can be brought to the desk and put away like any book. Opening it (from the desk, the shelf, or the notebook's **Read in the Bible**) opens `ScriptureReader` (`scenes/workspace/scripture_reader.gd`, an `OfficeSheet` built in code) instead of the page reader; it returns to where it was opened from, and the open view (`book`, `from`) is saved like a book's.
- **Reader.** Header: chapter title, **Books & chapters** (a picker: testament, book, chapter, verse, all as buttons in a scrolling grid), text size **A−/A+** (five steps), and the back button. The chapter scrolls as one column of verse rows (`VerseRow`: a `RichTextLabel` for italics, poetry line breaks and headings; omitted verses show "Not in the text of this edition." with the note). The footer has previous/next chapter buttons that cross book boundaries (Malachi 4 → Matthew 1) and, between them, the inquiry research goes to with **Switch inquiry**. Keyboard: arrows/Tab move between verses, Enter selects, PageUp/PageDown change chapter, Escape closes the picker, then clears a selection, then the reader. Touch: a tap selects (a drag that moves more than 12 px scrolls instead); every target is at least 44×30 logical pixels at the phone size.
- **Free reading.** The reader shows text only. It never highlights, marks or hints at a passage because an inquiry needs it, and nothing is collected without the player's action. Its location (`GameSession.record_scripture_viewed`, which also records the chapter as read) is the verse at the top of the view, kept in `WorkspaceState` per volume and restored on reopening and after restart.
- **Selecting and collecting.** With an open inquiry selected, tapping a verse selects it; tapping another verse in the same chapter extends the selection to a contiguous range from the first verse tapped; tapping that first verse again shrinks the range to it, or clears a single verse. The selection bar shows the reference ("Matthew 2:22–23 (ASV)") with **Add to findings** / **Remove from findings** and **Clear**, and replaces the chapter buttons while it is shown. Verses already among the inquiry's findings are marked. `GameSession.can_collect` / `collect_evidence` / `release_evidence` take passage IDs as they take page IDs, and refuse a passage that is malformed, nonexistent, from an unread chapter, or when the Bible is unavailable. Findings remain per inquiry, and **Switch inquiry** in the reader changes the selected inquiry without leaving the chapter.
- **Review.** The notebook and the consultation list collected passages with their reference and text (shortened, with **Show all**), and in the notebook **Read in the Bible** (which returns to the notebook) and **Remove**. In a consultation the list is read-only.
- **Validation.** `InquiryValidator` (still `evidence_and_location`) receives the progress facts; a Scripture reference is checked for form, existence, the Bible's availability and a read chapter, then compared by verse coverage (schema §2).
- **Several maps.** The library may list several maps. `HistorianOffice` keeps every available map; the wall shows the last one looked at, and the map view's **Next map** cycles through them. Map findings already record the map ID with the pin, so nothing in saves changed for this.

**As implemented (Build 008, issue #22).** Inspectable visual objects.

- **Content.** `ArtifactLoader` (`engine/artifact_loader.gd`) parses `content/artifacts/*.json` into `ArtifactData` with `ArtifactView`s (schema §4). `LibraryLoader` indexes artifacts and their views (view IDs unique across the library) and resolves `view_…` evidence to its artifact (`artifact_of_view`). Artifacts are resources like books and maps: the same `available_resources` / `encountered_resources` facts, the same `unlock_items` effect, the same reachability check. A page may carry an `illustration` and `caption` (schema §3). Adding an artifact is a content task; nothing in code names one.
- **Storage and desk.** Artifacts live in the `SpecimenCabinet` (`scenes/objects/specimen_cabinet.gd`), a drawn fixture on the side table below the telephone, which opens `CabinetView` (an `OfficeSheet`, open view `cabinet`). On the desk an artifact is an `ArtifactObject` (`scenes/objects/artifact_object.gd`, a `DeskObject`), so placement, drag or Move-then-tap, stacking, bring-to-front, put away and retrieval reuse the existing desk code; `WorkspaceState.DeskEntry` now holds any `resource_id`. A later artifact arrives in the cabinet through the event machinery (once only, as every event) and is marked **New** on the cabinet and its row until looked at. Only thumbnails are loaded for the desk and cabinet.
- **Inspection.** `InspectionView` (`scenes/workspace/inspection_view.gd`, built in code, a full-screen modal sibling of the readers, open view `artifact` with `from` = desk, cabinet or notebook) shows one face at a time in an `InspectionCanvas` (`scenes/workspace/inspection_canvas.gd`) beside a side column: title, close, one button per face, **−** / **Fit** / **+**, the neutral description, any transcription of the face, the origin, the inquiry research goes to (**Switch**), and **Add this face to findings** / **In findings: remove**. The canvas keeps a frame (zoom ≥ 1 relative to fit, and a normalised centre) clamped so the image never leaves the view; maximum zoom is where one artwork pixel covers two screen pixels, so enlargement is real detail from the high-resolution, mipmapped artwork rather than a stretched thumbnail. Input: wheel or pinch to zoom about the pointer, drag with mouse or one finger to pan, tap to zoom in a step at that point, trackpad magnify/pan gestures, buttons for everything (no hover or precise drag is required), and arrows, +, − and 0 on the keyboard; Escape closes. A touch is handled once (the emulated mouse events of a touch are ignored). The large texture is loaded only while the view is open and released on close.
- **Facts and memory.** Showing a face calls `GameSession.record_face_viewed`, which records the artifact as encountered and the view ID as encountered evidence (so it can later be collected) and remembers which face was last shown. When a pan or zoom settles, `record_frame` remembers that face's frame. Buttons, keys, taps, drags and pinches settle as they end; wheel turns and trackpad gestures settle after a 0.4 s pause (`InspectionCanvas.SETTLE_SECONDS`). A pause still pending is flushed (`InspectionView.flush_pending_frame`) before the face changes, before the view closes or opens something else, and when the `Autosaver` flushes on a lifecycle event (its `flushing` signal), so it is always recorded against the face it was made on; showing a new image cancels anything left, so a stale pause can never save against another face. Reopening, or restarting with the view open, shows the same face with the same detail in view. Nothing is collected by looking; collecting is the explicit button, per inquiry, and `can_collect` requires the face to have been looked at.
- **Illustrations.** `BookReader` shows a page's illustration, caption and **Look closely**, which opens the same `InspectionView` in picture mode: no faces, no collect button, nothing recorded, and closing returns to the page. The open view stays the book, so a restart reopens the page, not the enlargement.
- **Findings and consultation.** `FindingsSummary` lists collected faces with their thumbnail, "Title: Face", any transcription, **Look again** (in the notebook; reopens the face and returns to the notebook) and **Remove**. In a consultation the same list is read-only.
- **Completed work (Build 008 playtest follow-up).** `ResearchNotebook` shows either the working list (open inquiries, then questions not yet heard) or the completed-inquiries archive (resolved inquiries, in the order received, each with its question, visitor, read-only findings with **Look again** / **Read in the Bible**, the visitor's answer and hints). A **Completed (n)** button beside Close switches between them; it appears once anything is resolved. Which list shows is presentation only: nothing is saved, the session's resolved status decides where an inquiry is listed, the notebook opens on the working list, and coming back from something opened from it (`open_notebook(…, keep_list = true)`) keeps the list it showed. `TelephoneView` lists `GameSession.contacts_by_priority()`: contacts with at least one received, unresolved inquiry (`has_open_inquiry`) first, wherever the visitor is, then the rest; each group keeps the order of `known_contacts`, headed "Open inquiries" / "Other contacts" when both exist. Every contact, detail and valid call is kept.
- **Identification.** `CaseData.IDENTIFICATION` cases have no location; `InquiryValidator` checks view references (well formed, known, artifact available, face looked at) like pages, then treats any authored `competing_evidence` as a rival answer (incorrect, findings kept), then matches solutions by evidence alone. The Place section of findings is hidden for such inquiries.
- **Developer option.** `--artifact=res://content/artifacts/….json` opens the office with only that artifact (forced available, in the cabinet) and never writes the default save, for checking a new artifact's art and faces.

**As implemented (Build 009, issue #24).** The comparative workspace: two sources side by side, each with its own place.

- **Reuse, not copies.** Each production view gained an embedded mode (`set_embedded(true)`): `BookReader`, `ScriptureReader` (through `OfficeSheet`), `InspectionView` and `MapView` drop their dimmer and outer margins, their own way back and **Compare**, and their inquiry line (the comparison has one shared bar); controls narrow to fit a pane. `keys_enabled` gates their key handling so only the active pane takes keys, and Escape inside a pane is left to the comparison. `dismiss()` hides a view without `closed` (flushing a pending inspection frame first), for when the office moves its source into a comparison. Rendering, touch, mouse and key behaviour inside a pane are therefore exactly the single views'.
- **`ComparisonView`** (`scenes/workspace/comparison_view.gd`, built in code, a full-screen modal sibling of the inspection view, open view `compare`) holds a top bar (the inquiry findings go to, **Switch inquiry**, **Close comparison**) and two `Pane`s, each with a bar (Left/Right, the source's title, **Change**, **Enlarge**/**Back to both**) over a holder in which embedded views are created lazily, one of each kind per pane, plus a chooser of available sources grouped Books / Letters / Photographs and objects / Maps. Like every view it only presents and requests: each pane's actions are re-emitted with the pane index (`page_changed`, `verse_changed`, `face_selected`, `frame_settled`, `pin_selected`, `collect_toggled`, `location_chosen`/`cleared`, `source_chosen`, `change_requested`). The active pane is the one last pressed (`_input` on press/touch, without consuming it) or focused; it is outlined and receives keys; F6 switches. A page illustration's **Look closely** opens the pane's own `InspectionView` in picture mode over the page; nothing is recorded, as in the single reader. **Enlarge** hides the other pane (it keeps its state) and is presentation only.
- **Session.** `GameSession.compare_source(pane, id)` puts an available book, the Bible, an artifact or a map in a pane, starting where ordinary reading left it (bookmark, the Bible's verse, last face with a copy of the ordinary frames, inspected pin) or at the beginning; `compare_move(pane, at)` moves within it (page, top verse, face, pin); `compare_frame` keeps a pane's own frame of a face. Showing records encounters with the same helpers as ordinary viewing (`_encounter_page`, `_encounter_chapter`, `_encounter_face`, `_encounter_pin`) and never moves ordinary positions (`page_for`, `face_for`, `frame_for`, `pin_for`, the wall map). Collecting and proposing locations use the ordinary `collect_evidence`/`release_evidence`/`propose_location` against the selected inquiry, so identity, validation, inquiry isolation and the read-only completed records are unchanged. `open_comparison_view(back_kind, back_id, back_from)` opens it (refused while a visitor is seated) and records where closing returns; `compared_problem` and `comparison_back_problem` are shared with the codec.
- **Office.** The `ComparisonStand` fixture (`scenes/objects/comparison_stand.gd`, drawn on the left side table below the tray) calls `open_comparison()` (back to the desk). **Compare** in a single view calls `_compare_from(kind, id, from)`: it records that view's position, dismisses it, puts its source in the left pane and keeps whatever the right pane held. Closing (`_on_comparison_closed`) flushes the panes and reopens the originating view through `_reopen_view` (shared with restart restoration), so a book reopens from its shelf, tray or the notebook at its ordinary bookmark and the notebook keeps its working/completed list. The refresh functions for the reader, Bible, inspection and map take the view to refresh, so each pane's collect control and marks follow the same rules. `Autosaver.flushing` also flushes pane gestures and Bible scroll positions before a lifecycle save; changing a pane's source or closing flushes them first, so a wheel or trackpad pause never writes against another face. Arrivals, calendar and other office input wait while the comparison is open, as for any modal view.

### Cross-platform interaction

- Use semantic actions (open, select, inspect, page, submit, cancel) for mouse and touch. Do not process touch plus an emulated mouse event twice.
- Dragging is a tactile option, not the only means of moving or selecting evidence. A tap/select/place alternative works with touch, and focus navigation/keyboard shortcuts may supplement mouse.
- Support variable aspect ratios and mobile safe areas. Begin with a landscape prototype; final base resolution, layout and orientation policy depend on playtesting. Test narrow phone-landscape, tablet and resizable desktop windows.
- Text is rendered from content rather than baked into essential images; it must remain legible when enlarged. Provide scroll/zoom where appropriate, and keep navigation and input targets accessible.
- Limit unnecessary texture memory, effects and background processing on phones. Test representative hardware before committing production art.

## 4. Core Responsibilities and State

These are conceptual responsibilities, not nine mandatory Autoload singletons. Introduce modules at the point they are useful. Pure validation and content parsing should not require a scene tree; a session-scoped controller can own the game state and coordinate local signals. Autoload only genuinely application-wide services when justified.

| Responsibility | Boundary |
| --- | --- |
| Content loading | Parse and index authored files; resolve stable IDs and Scripture ranges; fail clearly on missing/invalid required data. |
| Game session | Own authoritative state and apply validated actions and consequences. |
| Inquiry progression | Track received/open/resolved inquiries and available events; evaluate day/unlock/flag eligibility; optional hints. |
| Encounters and connections | Record observed interactions and explicit evidence relationships independently of inquiry resolution. |
| Submission validation | Evaluate typed submitted findings against authored criteria; no scene references or implicit mutation. |
| Persistence | Save/load/migrate versioned state with recovery; handle platform lifecycle. |
| Presentation | Scene transitions, dialogue, workspace, audio and animation; do not own narrative truth. |

### Distinct facts

- Resource availability: which materials are accessible.
- Encounters: which resources or evidence units have actually been opened/examined; not proof of understanding.
- Connections: explicitly demonstrated relationships, recorded by stable relationship ID when authored or by validated evidence relationship where appropriate. One resource can contribute to many connections.
- Inquiry resolution: which received inquiries have been resolved, independent of other inquiries sharing the evidence.

Do not encode these as a single monotonically increasing status per resource. No requirement for a general knowledge graph engine or hidden inference about what a player remembers.

### Progression and consequences

Availability predicates and consequences use the contract in [schema.md](schema.md). A case can arrive before all its evidence does. An explicit day-advance action is the initial pacing experiment; deliveries can be triggered by days or prior outcomes. No mandatory unresolved case may prevent its own prerequisites from becoming reachable. Real-world timers are not required.

Apply successful submissions and their consequences as one logical state transition. Case completion and one-shot event effects are idempotent: revisiting a resolved case must not duplicate deliveries or unlocks. Invalid submissions give authored feedback without consuming evidence or blocking progress. A player may submit any accessible authored valid alternative; do not require a click order or punish harmless extra evidence. Only disclose information the player is entitled to see in player-facing views and feedback.

## 5. Data Flow Example

1. Player opens a book from its shelf with a click or tap; the workspace resolves its ID and renders the same authored pages on both platforms.
2. Opening/examining content records an encounter. The player selects a specific passage or page as evidence and may compare it to another document.
3. A submitted finding contains a case ID, evidence references and a typed answer (for example, a selected map pin).
4. Validation checks availability, reference integrity and at least one authored solution. Reading order and irrelevant additional accessible evidence are not disqualifying.
5. On success, the session records the resolved inquiry, any specifically authored demonstrated relationship and one-shot consequences; autosaves and renders resulting dialogue. The UI does not independently award unlocks.

Do not require a case for opening a book, inspecting an artifact or reading a letter.

## 6. Save File Architecture

Use one versioned local JSON save under `user://save_slot_1.json` initially. The example illustrates distinct records, not a complete runtime fixture:

```json
{
  "save_version": 1,
  "content_version": "demo-1",
  "day": 4,
  "received_cases": ["case_001", "case_002"],
  "explicitly_unlocked_cases": [],
  "resolved_cases": ["case_001"],
  "available_resources": ["book_asv_1901", "book_herodian_dynasty", "map_roman_palestine"],
  "encountered_evidence": ["asv_matthew_2_22-23", "page_herodian_division"],
  "demonstrated_connections": ["connection_joseph_herodian_context"],
  "applied_events": ["event_day_2_delivery"],
  "story_flags": {"helped_thomas_first_time": true},
  "hints_used": {},
  "workspace": {
    "open_resource_id": "book_herodian_dynasty",
    "page_id": "page_herodian_division",
    "selected_case_id": "case_002"
  }
}
```

Open inquiries are received minus resolved. Persist explicit case unlocks separately from receipt so delayed delivery survives a restart. Persist selected evidence and useful unfinished research as implemented; do not serialize runtime node paths or viewport-dependent pixel positions as identity. Store logical positions if layout persistence is needed.

Autosave after meaningful durable changes (including unfinished work and explicit day advancement), on lifecycle pause/focus loss where supported, and on ordinary exit. Mobile can terminate without a final callback, so lifecycle-only saving is insufficient. Use a temporary file, validate it, preserve a known-good backup and safely replace the primary save; check errors. Never silently overwrite an unreadable or unsupported newer save with a fresh one. Restore the backup or offer explicit recovery/reset. Verify migration and content ID compatibility before using saved state. Start with one local slot, not cloud synchronization.

## 7. Content Packaging and the Workshop

Godot project exports must explicitly include required non-resource JSON and any other raw content files; editor success alone does not establish export success. Load shipped content from res:// and write saves only under user://. Verify a native exported game can open the same content offline.

The Workshop starts as small local checks, not a second application:

- Schema and referential integrity: IDs, ranges, asset references, authoring provenance, known validation types.
- Reachability: simulate available days, resources, events and alternative solutions to flag inaccessible prerequisites and impossible progression. A graph cycle alone does not establish impossibility; check whether an independent path can break it.
- Ambiguity: evaluate the actual clues and viable candidates for a given inquiry; similar or even identical attribute sets may be intentional. Multiple authored correct conclusions may be valid. Static analysis does not establish fairness or fun.
- Playtesting: verify actual source text, artwork, historical reasoning, alternative solutions and pacing.

**As implemented (issue #8).** `engine/save_codec.gd` writes `save_version` 1, the content `library_id` and `content_version`, and two separate records: `progress` (available and encountered resources, encountered pages and map locations, received and resolved cases, demonstrated connections, story flags, hints revealed) and `workspace` (reading positions, inspected pins, per-case findings, the desk as an ordered list of `{book_id, on_desk, x, y}` with `x`/`y` normalized to 0–1, and the open view). Lists are sorted, so equal state gives an identical file. Loading validates every ID against the loaded content and the cross-record invariants (for example, collected pages must have been viewed, and anything available must be a default or unlocked by a resolved case). A different `content_version` is accepted when every ID still resolves; resources that became default after the save are added. `engine/save_store.gd` performs the temporary-write → read-back check → backup → atomic rename sequence and the recovery decisions. It never modifies files while loading, and on reset or recovery it moves files aside rather than deleting them. `scenes/office/autosaver.gd` coalesces saves to one per frame after each durable change and flushes pending saves on close, focus loss, pause and Android back.

**As implemented (issue #11, save version 2).** Version 2 adds to `progress` the current `day`, `applied_events` and `explicitly_unlocked_cases` (unlocked but not yet received), and to `workspace` the `selected_case` (the open inquiry research goes to, or `""`) and `"visitor"` as an open view (the visitor seated across the desk, restored on restart). Loading also checks that the history is possible: each applied event exists and could have happened by the saved day with the saved resolutions, each received case could have been eligible, each explicit unlock and each available resource is explained by a default, a resolved case or an applied event, the selected inquiry is open, and a seated visitor's inquiry is unresolved. An impossible save is refused with reasons, never read as a fresh game.

**As implemented (issue #13, save version 3).** Version 3 adds to `progress` the ordered `visits` (`{case_id, stage}` with stage `arriving`, `at_door` or `seated`; a received open case without a record is a visitor at home) and `known_contacts` (character IDs, in the order given), and gives the open view an origin: `{kind, id, from}` with `from` one of `""` (desk), `"shelf"`, `"inbox"` or `"visitor"`. New view kinds are `shelf`, `inbox` and `telephone`. The desk list keeps its format; an entry with `on_desk: false` now means "in home storage, remembered position", and a resource without an entry is in storage. Unread state is derived (available, not a default, never opened), so it needs no field. Loading checks that the contacts are exactly those of received visitors, that each visit is for a visitor case that is unresolved and could have been expected by the saved day, that at most one visitor is seated, and that the open view and its origin are possible (a book read "from" the shelf must be a shelf book; a visitor view or a notebook opened from a consultation needs that visitor seated).

**As implemented (issue #16, save version 4).** Version 4 adds `progress.deferred_cases` (case IDs in the order deferred) and the open view kind `doorway` (`id` the case at the door, `from` always `""`). Loading checks that every deferred case is a visitor case, not received, listed once, and could have been expected by the saved day; that the known contacts are exactly the visitors of received and deferred cases; and that a doorway view names a visitor who is at the door while nobody is seated. `SaveCodec.migrate_v3` sets `save_version` 4 and adds an empty `deferred_cases`, changing nothing else. Old visitor views are normalised by meaning rather than rewritten: a v3 visitor who was `seated` is still seated with the consultation open (a first consultation's **Not now** now lets them go home with their contact rather than back to the door); a v3 visitor `at_door` is met in the doorway when the door is answered; an `arriving` visitor is presented again from the window. No v3 save can contain a doorway view. Real Build 005 saves for these cases are kept as `tests/fixtures/save_build005_*.json`.

Migration from version 2 (Build 004), `SaveCodec.migrate_v2`, pure and deterministic, using only authored facts from the content: every received case's visitor contact becomes known; an open inquiry's visitor is at home (so it can be followed up by telephone), unless the save was open at that visitor, who is then seated for a return consultation; an unreceived visitor case that Build 004 showed at the door stays at the door (seated if its view was open). Normalizations: an open visitor view that cannot be placed returns to the desk, an empty `{}` view becomes no view, and every view gets `from: ""`. Resources on the desk stay on the desk (including letters, which are correspondence from now on), unread letters stay unread, and resolved cases and deliveries are untouched. A Build 003 save goes through `migrate_v1` and then `migrate_v2`. `tests/fixtures/save_build004_*.json` were written by the Build 004 encoder (at commit 8976eda) and are loaded by the tests.

**As implemented (issue #18, save version 5).** Version 5 adds `progress.encountered_scripture`: the Bible chapters the player has opened, each as a whole-chapter canonical reference (`asv_matthew_2_1-23`), sorted. Scripture passages may now appear in a case's `findings` beside page IDs (canonical passages, each once; overlapping passages are distinct findings), and the Bible's reading position in `workspace.reading_positions` is a single-verse ID (`asv_matthew_2_22`), not a page. Loading checks that every chapter reference is canonical, whole and listed once, that the Bible is available, that each collected passage lies in a chapter the save says was read, and that the Bible's position is a verse of that edition. Why a version bump rather than a content change: a v4 build would reject a v5 save's new field and passage findings, so the version must say so. `SaveCodec.migrate_v4` sets `save_version` 5 and adds an empty `encountered_scripture`, changing nothing else: no chapter is marked read and no evidence, encounter or visit is invented. A migrated player has the Bible on the shelf (it is a default resource, added as any new default is) and starts reading it from Genesis 1. A Build 006 save with an open inquiry, written by the v4 encoder at commit db9688b, is kept as `tests/fixtures/save_build006_open_inquiry.json`; v1–v3 saves reach v5 through the chain. Tradeoff: as with every bump, a v5 save is refused by Build 006 (it is a newer version there), and the first save after loading an older file writes v5 and keeps the older file as the backup.

**As implemented (issue #22, save version 6).** Version 6 makes the smallest changes artifacts need. Artifact IDs may appear wherever book and map IDs do (`available_resources`, `encountered_resources`, the desk), and `view_…` IDs in `encountered_evidence` and in a case's `findings` (each must be a face of an available artifact that the save says was looked at). The desk entry's `book_id` is renamed `resource_id`, because it now holds artifacts too. `workspace.inspections` is new: per artifact that was looked at, `{"view": last face shown, "frames": {view_id: {"zoom", "x", "y"}}}` with zoom 1–64 and the centre 0–1, keyed and sorted by ID; a frame or face that was never looked at is invalid. The open view gains the kinds `cabinet` (no id, `from` "") and `artifact` (id the artifact, `from` "", `"cabinet"` or `"notebook"`). Why a bump: a v5 build would reject the renamed desk key and the new field. `SaveCodec.migrate_v5` is pure and deterministic: it sets `save_version` 6, renames each desk entry's `book_id` to `resource_id`, and adds empty `inspections`, changing nothing else. Progress is preserved; new default resources (the photograph, the marks book) simply become available, as any new default does, with no invented encounter, finding or inspection; a later artifact arrives through its event at the next checkpoint where it is eligible. The real Build 007 saves written by the v5 encoder (`tests/fixtures/save_build007_open_inquiry.json`, `save_build007_day6.json`) are migrated and loaded by the tests, as are the older fixtures through the chain.

**As implemented (issue #24, save version 7).** Version 7 adds `workspace.comparison`: `{"panes": [pane or null, pane or null], "back": {"kind", "id", "from"}}`. A pane is `{"kind": "book" | "artifact" | "map", "id", "at", "frames"}`: `at` is a page ID, the Bible's single-verse ID, a face (`view_…`) or a pin ID (`""` for none); `frames` holds the pane's own frames of an artifact's faces (`{view_id: {"zoom", "x", "y"}}`, empty for other kinds). The open view gains the kind `compare` (`id` and `from` always `""`); `back` names the view closing returns to (`book`, `artifact` or `map` with that view's own origin, or all `""` for the desk) and must be all `""` unless the comparison is open. Loading checks each pane like the views it stands for: the source is available and of that kind, the place belongs to it and was encountered (the page viewed, the chapter read, the face looked at, the place inspected), frames are faces of that artifact that were looked at and in range; and that the way back is a view that could be open. Why a bump: a v6 build would reject the new field and view kind. `SaveCodec.migrate_v6` is pure and deterministic: it sets `save_version` 7 and adds an empty comparison, changing nothing else, so nothing is encountered, collected or compared by migrating. Real Build 008 saves written by the v6 encoder (`tests/fixtures/save_build008_open_token.json`, `save_build008_completed_archive.json`) are migrated and loaded by the tests, as are the older fixtures through the chain. Panes are deliberately independent of ordinary positions: comparing a source never moves its bookmark, face, frames or map selection, so the single views are unaffected by comparing; a source newly put in a pane starts from those ordinary positions. Enlarging a pane, a chooser over a pane and a plate looked at closely in a pane are presentation only and not saved.

Version policy: `save_version` changes only when the meaning or required fields of the file change; content additions alone change `content_version`. A build reads every version from `SaveCodec.OLDEST_READABLE_VERSION` (1) to `SaveCodec.SAVE_VERSION` (7) and always writes the current one. Within a version every field is required; a missing field makes the save invalid (it goes to the backup or the recovery choice), never defaults silently. An older version is upgraded in memory by pure, deterministic migrations chained in order (`SaveCodec.migrate_v1`, `migrate_v2`, `migrate_v3`, `migrate_v4`, `migrate_v5`, `migrate_v6`) before the ordinary validation, so a migrated save meets exactly the same checks as a new one. The file on disk is not modified by loading; the next ordinary save writes the current version, and the save it replaces (the older file) becomes the backup. A newer version is never read or overwritten: the player chooses to play without saving or to start over, as before.

Migration from version 1 (Build 003): `day` 1, no applied events and no explicit unlocks (Build 003 had none), `selected_case` the earliest received unresolved case (Build 003 had at most one), every other field unchanged. Events eligible on day 1 would be applied at the next session start, but the demo has none, so loading a Build 003 save changes nothing until the player acts. `tests/fixtures/save_build003_*.json` were written by the Build 003 encoder and are loaded by the tests.

Session rules added: the day advances only through `GameSession.advance_day(from_day)`, which refuses a stale `from_day`, so a repeated confirmation cannot advance twice. Events are processed (see [schema.md §8](schema.md)) at session start, after a day advance and inside the resolution transition, so a resolution and the events it makes eligible are one change and one save. Findings, hints and status are per case; the selection only decides where newly added pages and places go, and a submission is always validated by the case it is made to. `engine/progression_check.gd` simulates the same rules to report unreachable content when a library loads.

Use inexpensive headless domain/content tests and local visual playtesting. Add CI when there is executable code to check; start small and do not inherit Bibleberry's release infrastructure. Verify a native export early, not just editor launch. No need to select GUT vs GdUnit4 before the first test.

## 8. First Vertical Slice

The scope follows [Game Design §8](game_design.md#8-development-strategy-first-milestone). Build in playable steps:

1. Bootstrap the pinned Godot project, open/close/move one placeholder book, render readable content, and test mouse and touch-equivalent actions at two screen sizes.
2. Add a small data-driven library and one interactive map; preserve reading context when switching views.
3. Add one visitor, one multi-source inquiry, one deterministic validator and local save/recovery.
4. Add an open second inquiry and a day-triggered delivery independent of solving it. Reuse a piece of earlier evidence in a later connection, preserving progress and allowing a legitimate alternative where authored.
5. Verify local restart, wrong and correct answers, repeat completion, inaccessible evidence rejection, missing content diagnostics, and safe failed-write recovery. Run the exported desktop game and a native Android build early. iOS export requires access to macOS/Xcode and signing; do not claim mobile acceptance from a resized desktop window alone.

Use synthetic or rights-cleared content and placeholder art. Test whether exploration and recognition are actually enjoyable. No final visual style, narrative arc, full corpus, advanced inventory system, graphical authoring tool or commercial deployment is required.

### Godot references

- [Multiple resolutions](https://docs.godotengine.org/en/stable/tutorials/rendering/multiple_resolutions.html)
- [Exporting projects](https://docs.godotengine.org/en/stable/tutorials/export/exporting_projects.html)
- [Exporting for Android](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html)
- [Exporting for iOS](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_ios.html)

These links describe engine capabilities; confirm version-specific behavior against the pinned release during implementation.
