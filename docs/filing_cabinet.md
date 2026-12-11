# The filing cabinet (Build 028, issue #72)

Completed inquiries stay part of the professor's working archive. Build 028 adds a read-only archive contract and an isolated, playable filing cabinet close-up that browses resolved inquiries, opens a dossier, revisits its cited sources in the game's own readers and returns to the same dossier. It is a standalone demonstration: the office, its save slot and the save format are unchanged.

> **Build 029:** integrated. Archive records are saved in the one game save (`progress.archive_records`, version 14), and the cabinet opens from the seated view (**Archive**) in a library with the integrated systems, dated by weekday. See [integration.md](integration.md).

## Trying it

```sh
godot --headless --path . --import          # once after pulling (registers the new classes)
godot --path . res://scenes/filing_cabinet/filing_cabinet_demo.tscn
godot --path . --resolution 800x360 res://scenes/filing_cabinet/filing_cabinet_demo.tscn   # narrow landscape
```

Options after `--`: `--archive-library=res://….json`, `--archive-save=res://… or user://….json` (read, never written) and `--archive-records=….json` (an empty value for none). With no options it reads the synthetic sample in `content/filing_cabinet_sample/`. Pointing it at a real save works too, read-only, for example `-- --archive-library=res://content/library.json --archive-save=res://tests/fixtures/save_build003_resolved.json --archive-records=`.

### Acceptance walk-through (about ten minutes, spoiler-free)

The sample is synthetic and belongs to no story; its inquiries are not the game's.

1. **The cabinet.** Three drawers, labelled by inquiry number. The line below says how many inquiries are filed; it mentions that open inquiries stay in the notebook. The foot of the screen says the state is unchanged since opening.
2. **Browse.** Press the top drawer: three folders, oldest first, each with its number, title, correspondent and the day it was resolved (or "Day not recorded"). There is no folder for the open inquiry anywhere (Clara Fenn's question about a clock).
3. **A long dossier.** Open No. 3. It shows the question, the correspondent's response, and every page, passage and place that was presented, in the order presented. Scroll down to a Bible passage and press **Read in the Bible**: the chapter opens with the cited verses marked, and there is nothing to add or select. **Back to the dossier** returns to the same dossier, at the same scroll position, with focus on the button you pressed.
4. **Other sources.** Try **Read the page** (opens at that page) and **Open the map** (that place is inspected); Escape also comes back. In drawer 2, No. 5 has two photograph faces (**Look again** opens the face cited) and one reference that is no longer in the library: it is listed by its ID, explained, and offers nothing to press.
5. **Older records.** No. 1 and No. 4 were filed without a snapshot, like every save made before this build: their day reads "Day not recorded". No. 4 still lists its findings; No. 1 says its evidence was not recorded and lists nothing in its place.
6. **No side effects.** After all of this the foot of the screen still says "State unchanged since opening". Close the window and run it again: everything is as before (nothing was written).
7. **Narrow, touch, keyboard.** Repeat with `--resolution 800x360`, by touch, and with the keyboard alone (Tab, Enter, Escape steps back one level).

Automated checks: `tests/filing_cabinet_tests.gd`, run with the other headless checks (`godot --headless --path . --script res://tests/run_tests.gd`).

## The archive contract (`engine/case_archive.gd`)

`CaseArchive.dossiers(content, progress, workspace, records)` returns one `Dossier` per inquiry that is both received and resolved, in `ProgressState.resolved_cases` order. It reads only; it is called from the existing `GameSession` objects and owns no state. Open, unreceived and unknown cases are never included.

A dossier holds: the case ID and title, the authored question (`task_summary`), the correspondent's name and role, their accepted response (the case's success dialogue), the resolution day and phase when recorded, and the references in the order they were presented, then the place. Each reference keeps its stable ID exactly as accepted (page ID, artifact view ID, canonical Scripture reference, or map and pin) and a status:

| Status | Meaning | In the cabinet |
|---|---|---|
| `available` | its book, artifact, Bible or map is available now | opens in its reader |
| `unavailable` | the resource exists but is not available in this game now | listed, explained, not openable |
| `missing` | the ID is not in the loaded content (withdrawn by a content revision) | listed by ID, explained, not openable |

### What the current game actually keeps, and what it does not

- **Kept:** that the inquiry was resolved and in which order (`resolved_cases`); its findings (`WorkspaceState.findings`). Once a case is resolved `GameSession` refuses every collect, release, propose and clear (all require `is_open`), so the kept findings are exactly those that were presented and accepted, unchanged since. The tests re-run `InquiryValidator` on them to show it.
- **Not kept:** the day or phase of the resolution, and which authored solution matched. The archive never infers them: without a snapshot the day is "not recorded". A save that kept no findings for a resolved case shows "evidence not recorded", never reconstructed evidence.

### The proposed snapshot (`CaseArchive.ArchiveRecord`)

Taken once, in the same transition as the resolution (`GameSession._apply_resolution`, after the verdict and before any effect): `case_id`, `resolved_day`, `resolved_phase`, `solution_index` (never shown), the evidence exactly as presented and in order, the place, and the library's `content_version`. It is immutable afterwards; it is never rewritten when content changes, so a withdrawn ID stays in it and is reported as missing. When a record exists it is the dossier's source; otherwise the kept findings are; otherwise nothing.

`CaseArchive.snapshot(session, case_id, solution_index)` builds one; `load_records(path)` reads a records file, skipping and reporting anything unreadable or duplicated.

## The demonstration (`scenes/filing_cabinet/`)

`FilingCabinetDemo` loads a library with `LibraryLoader`, a save with `SaveCodec.decode`, builds a `GameSession` as the office does, reads the records and builds the dossiers. Revisiting uses the existing `BookReader`, `ScriptureReader`, `InspectionView` and `MapView`, unchanged, opened read-only: no collect control, no inquiry line, Scripture not selectable, no findings control on the map, no next map. What they report (pages turned, faces chosen) is not recorded. Every return compares `SaveCodec.encode(session)` with the value at start-up and shows the result. It writes no file.

Drawers hold three folders each, by resolution order (a simple chronological arrangement); the cabinet always shows at least three drawers and grows when needed.

### The sample (`content/filing_cabinet_sample/`)

A synthetic library (six invented correspondents and inquiries) over the existing public-safe books, the ASV, both maps and the mounted photograph. `tools/make_filing_cabinet_sample.gd` reaches `sample_save.json` only through `GameSession` rules (every resolved inquiry was presented to its seated visitor and accepted) and writes `sample_archive_records.json` with a snapshot taken at each acceptance. Two labelled departures, written by the tool and listed in the records file's `synthetic_notes`, show older or changed data: two inquiries have no snapshot (as every pre-Build 028 save), one of them has its findings removed from the save; and one snapshot names a page ID that the content does not have. Regenerate with:

```sh
godot --headless --path . --script res://tools/make_filing_cabinet_sample.gd
```

## Integration (reconciliation into the one GameSession and save)

1. `GameSession._apply_resolution` appends `CaseArchive.snapshot(...)` to a new `ProgressState.archive_records` (case ID -> record), with the evidence read before anything else changes.
2. `SaveCodec`: a new save version adds `progress.archive_records`. Validation: each record names a resolved case, at most one per case; its day is between 1 and the save's day. Evidence IDs are **not** required to exist in the content (a withdrawn ID must not make a save unreadable); the archive reports them as missing.
3. Migration from older versions adds no records: every inquiry resolved before it is "day not recorded" with its kept findings. Nothing is back-filled or guessed.
4. The office gets a cabinet fixture (likely a wall, as for the specimen cabinet) and a view kind (`VIEW_ARCHIVE`, with a dossier ID as its `from`), so a restart reopens the dossier and readers opened from it return there, like the notebook today. Readers opened from the cabinet stay read-only; reading a page there may still record it as encountered, as any reading does, but never changes findings.
5. The notebook's completed-inquiries list (Build 008 follow-up) can then point to the cabinet, or be replaced by it; this build does not change it.

Distinct from: personal notes (Build 024), the card catalogue (023), narrative history (015) and correspondence (026). The cabinet does not highlight anything for a later inquiry, draw connections, or move evidence into another inquiry: that needs the player's ordinary research actions.

## Limitations

- Standalone: not reachable from the office yet, and no production save version change.
- Placeholder presentation: plain wooden drawers and manila folders drawn with styles, no final art.
- The snapshot exists only in the sample; real saves have none until integration, so their days are "not recorded".
- One arrangement only (by resolution order); no search or sorting.
