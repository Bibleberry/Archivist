# Story Studio guide

How the studio is meant to be used, what it writes, and how it should change as the pending builds land. For commands and the acceptance path, see the [README](../README.md).

## Principles

- **One runtime schema: the game's.** For every kind the game loads, a workspace record keeps its content under the game's own field names (`data`), so export is a copy, not a translation. The studio adds no runtime and no second content format for the game to read.
- **The accepted game is the authority.** The studio's checks are for authors. Whether an export is valid is decided by the game's `LibraryLoader` (with `ProgressionCheck`) and `InterludeLoader`, run through the bridge (**Check in game**). A scenario save is made by the game's `GameSession` rules and checked by its `SaveCodec`.
- **Provisional means visible.** Anything that needs a pending build is labelled with that build in the editor, the overview (dashed, orange), the diagnostics (`pending`) and the export report. It is never quietly converted into something the game can run, such as a condition turned into a fixed date or a call turned into a notice.
- **Nothing private in public places.** The sample and fixtures are synthetic. Workspaces and exports are the author's files: keep them outside the public repository unless they are public-safe. `studio_playtest/` in the game folder is git-ignored. Shipped content is readable by anyone; a PCK does not protect it.

## Workflow

1. **New** (or **Open…**). Set the title, the short name (used for the playtest folder and save names) and the library ID in *Campaign settings*.
2. Make **chapters** if they help you organise. They are provisional, but they drive the overview and the preview.
3. Add **characters**, then **inquiries**:
   - Set the visitor.
   - Write the doorway, initial-consultation and return-consultation lines.
   - Write the evidence requirements. Each solution is one complete acceptable answer, and extra solutions are alternative paths.
   - Write hints, the resolution text and its effects, and the failure text.
4. Add **correspondence** (short letters with pages). Link everything else (books, maps, pins, artifacts, views, Scripture) by picking it from the game's library; it is never copied. Long documents are produced in Lab 003 (the Bookmaker, `tools/bookmaker`) and then linked by ID.
5. Add **occurrences**:
   - Give each a condition (when it happens) and effects (what it delivers or sets).
   - Fixed-calendar ones (day and phase only) show as *scheduled*; ones that wait on facts show as *conditional*.
6. Add **interludes** in the accepted Build 018 format. Check them with **Show in the game's interlude player**.
7. Watch the **overview** and the **diagnostics**, and use the **preview** to walk through days or jump to a later moment.
8. **Save** often. **Export…** writes a staging folder. **Check in game** and **Play in game** use the game's own code.

## The workspace file (`*.storystudio.json`)

```json
{
  "format": "archivist_story_studio", "version": 1,
  "campaign": {"title": "…", "slug": "…", "library_id": "library_…", "content_version": "…", "horizon_days": 6, "include_bible": true, "notes": "…"},
  "records": [
    {"kind": "event", "id": "event_…", "chapter": "chapter_…", "notes": "…", "presentation": "", "interlude": "", "data": { …game fields… }}
  ]
}
```

- **Record kinds:**

  | Kind | Becomes | Status |
  |---|---|---|
  | `event` (occurrence) | a game event | exported |
  | `case` (inquiry) | a case | exported |
  | `character` | a character | exported |
  | `letter` | a book of type `letter` | exported |
  | `interlude` | an interlude sequence | exported |
  | `chapter` | nothing yet | provisional |
  | `conversation` (call or encounter) | nothing yet | provisional |

- **IDs** follow the game's prefixes: `event_`, `case_`, `char_`, `book_`, `page_`, `interlude_`, plus `chapter_` and `occurrence_` for the provisional kinds. An ID is assigned once and never changes on edit, retitle or reorder. **Rename ID…** is the only way to change one, and it updates every exact reference in the workspace. Export page IDs from earlier playtests are not updated, so rename before playtesting.
- **Order** in the outline is the authored order. It is also the order the game processes occurrences that fall due at the same checkpoint: it applies the first eligible one, then looks again.
- **Text** is stored exactly as typed, including spacing, line breaks (CRLF too) and any Unicode.
- **Safety.** Saving writes a temporary file, reads it back, keeps the previous file as `*.backup.storystudio.json`, then replaces it. A failure leaves the old file in place. While there are unsaved changes, a recovery copy is kept in the studio's own user folder and offered at the next start.
- **Compatibility.** Unknown top-level, campaign or record fields and unknown record kinds are kept by value and written back; the validator reports them, and the exporter refuses an item that carries a field the game would refuse. A workspace from a newer studio version is refused, not misread.

## Conditions

| Field | Status | Meaning |
|---|---|---|
| `min_day` | accepted | from that day on |
| `phase` | accepted | `day` or `night` (any if absent) |
| `required_resolved_cases` | accepted | every listed inquiry resolved |
| `required_flags` | accepted | each flag has that value |
| `max_day` | provisional (Build 015) | until that day |
| `required_open_cases` | provisional (Build 015) | while each listed inquiry is received and unresolved |
| `in_chapter` | provisional (Build 015) | while that chapter is current |
| `after_occurrence` `{id, days}` | provisional (Build 015 relative delays) | that many days after another occurrence happened |
| `at_place` | provisional (Build 016 travel / Build 020 places) | when the player is at a place (a pin) |
| `after_action` `{action, target}` | provisional (no action triggers in main) | after the player reads a page, looks at a view, inspects a pin or opens a drawer |

The provisional names follow Build 015's vocabulary (PR #51, not merged) where it has one, so a later adapter can map them one to one.

Nothing assumes every open inquiry must be resolved before time moves on: days advance whatever the inquiries do. That is how the accepted game works, and the preview models it.

**Chapters** (provisional) advance at a checkpoint when the current chapter's exit and the next chapter's entrance both hold. That is Build 015's rule. The last chapter has no exit.

**Checkpoints** happen at the start, at the evening, at the next morning and at each resolution. In that order, they apply: chapters, then occurrences (repeatedly the first eligible one in list order), then calls and encounters; finally, eligible inquiries become expected. Resolutions happen in daytime only, with the visitor seated.

## Diagnostics

| Severity | Means | Export |
|---|---|---|
| **error** | proven: a malformed or duplicate ID, a missing reference, a field the game would refuse, or something that can never happen. "Never" comes from a structural fixed point that ignores the calendar and so only over-estimates what is possible: anything outside it is impossible. Cycles are mutual dependencies with no independent way in. | the item is held back |
| **warning** | uncertain: not seen within the preview's limits, an order that depends on list position, an item that can happen before the chapter it is filed under | exported |
| **pending** | uses a provisional capability; names the build | never exported |
| **info** | a remark (same-moment items, facts nothing waits for yet) | exported |

No diagnostic says a puzzle is fair or good, or that every part of a nonlinear campaign is reachable.

## Overview and preview

The preview explores every progression the rules allow, breadth first, up to the *Preview days* setting (at least one day past the latest fixed day) and 12,000 states. At each state the possible steps are:

- close for the evening, or go on to the next day;
- take on an expected inquiry;
- resolve a received inquiry whose solution resources are available;
- a provisional player action.

The overview draws, for each item, the earliest moment it was seen (a solid card) and every other moment (dots). Inquiries are drawn as bars from when they are offered to when they can first be resolved. Click a column head to list everything that can happen at that day and phase.

**Scenario jump:**

- **Find a way there** returns the shortest sequence of ordinary steps to a day, phase and set of facts. That is a *reachable* state. If it uses no provisional step, **Make a game save for this point** exports the campaign and replays the steps in the accepted game. The bridge performs them as a player would: knock, seat, receive; telephone, knock, seat, read the evidence, collect it, inspect and propose the place, present the findings. It then writes `user://studio_<name>.json` in the game's user folder, and **Play in game from here** opens it. The player's own `save_slot_*` files are never written.
- **Jump directly (synthetic)** sets the facts without playing. The result is labelled a synthetic fixture: nothing shows it is reachable, so it is never sent to the game.

## Export contract

**Export…** writes the following to a folder the author chooses. **Check in game** and **Play** write the same into `<game>/studio_playtest/<slug>/`, so that `res://` paths resolve.

```
library.json                      the manifest (schema §1)
events/<id>.json                  occurrences            (schema §7)
cases/<id>.json                   inquiries              (schema §6)
characters/<id>.json              characters             (schema §5)
books/<id>.json                   letters, type "letter" (schema §3)
interludes/<id>.json              interludes             (docs/interludes.md)
EXPORT_REPORT.md                  checklist: exported, pending (with owner), held back (with reason), assets
export_report.json                the same, machine-readable, plus the list of files written
.gdignore                         keeps the game's editor from importing the folder
```

- Each file is the record's `data` restricted to the accepted fields, in the schema's order, after `schema_version: 1` and `id`. Values are exactly as authored; whole numbers are written as integers.
- The manifest lists the linked game resources first, by their existing `res://` paths, in library order. They are never copied. Then come the exported records under the mount path. The desk is listed when a linked resource lives in a drawer.
- **Held back as pending:**
  - chapters, calls and encounters;
  - any item whose condition uses a provisional field;
  - occurrences presented as knock, telephone, sound or interlude, or that request an interlude. The interlude sequence itself is exported, because the game can load it.
- **Held back as blocked:**
  - items with errors;
  - items that name something not exported;
  - items that could never happen in the exported library alone, because only a pending item makes them possible.

  This repeats until what remains stands on its own, so the game accepts the supported subset even when a workspace has problems.
- **Folder safety:**
  - The folder must be empty, or hold a previous Story Studio export (its `export_report.json`).
  - Exporting again removes only the files the previous report listed.
  - Inside the game folder, only `studio_playtest/<name>/` is accepted.

## The bridge

`bridge/*.gd` run inside the accepted game: `godot --path <game> --script <absolute path> -- …`. They use only the game's own classes and write only their `--out` report, `user://studio_*.json` scenario saves, or nothing at all.

| Script | Does |
|---|---|
| `check_export.gd` | loads the library and interludes with the game's loaders; starts a `GameSession`; reports the game's accepted field lists, which the tests compare with `StudioSchema` |
| `play_scenario.gd` | replays steps through `GameSession`; refuses provisional steps and any save that is not `user://studio_*.json`; writes `SaveCodec.encode()` and checks it with `SaveCodec.decode()` |
| `show_interlude.gd` | shows one sequence in the game's `InterludePlayer`; keeps no save |

## When pending builds land: reconciliation

The studio is built so that an accepted change shows up as a failing test, not as a silent divergence.

1. **The mirror test fails first.** `tests/run_tests.gd` compares `StudioSchema.ACCEPTED_*` with the field lists that the game's own loaders report through the bridge. When a build adds or renames an accepted field, update `studio/model/schema.gd` to match.
2. **Move the capability from provisional to accepted.** Remove its keys from `PROVISIONAL_CONDITION_KEYS`, its presentation from the pending list, or its kind from `PENDING_KIND_OWNER`, and add them to the accepted lists and `EXPORTABLE_KINDS`. The exporter's `_decide` then stops holding it back, and `_content` writes it in field order.
3. **Map, if the accepted names differ** from the provisional ones. Do this either in `_content` (studio name → game name on export), or by migrating workspaces: raise `StudioSchema.FORMAT_VERSION` and convert in `StudioWorkspace.from_dict`. Older workspaces then still open.
4. **Align the preview** (`studio/sim/explorer.gd`, `conditions.gd`) with the accepted rules. Example: Build 015's checkpoint order and chapter advance are modelled now, so check them against the merged version.
5. Run the studio tests and the game suite.

| Build | Studio today | On acceptance |
|---|---|---|
| **015** chapters and events (issue #44, PR #51) | `chapter` records; `max_day`, `required_open_cases`, `in_chapter`, `after_occurrence`; knock and sound presentations | export chapters to whatever files Build 015 defines; export the conditions under their accepted names; widen `ACCEPTED_PRESENTATIONS`; check the explorer's chapter rule against the merged one |
| **016** travel, **020** places | `at_place` | map to the accepted place condition; the preview's provisional "go to" step becomes a real step the bridge can replay |
| **018** interludes (format accepted, host not) | interludes exported; `event.interlude` and the interlude presentation pending | export the event's interlude request in the office's accepted field once the office hosts interludes |
| **019** telephone | `conversation` with `mode: telephone`; telephone presentation | export calls to the Build 019 format (lines, missed text, effects); the bridge gains a "take the call" step |
| **025** encounters | `conversation` with `mode: encounter` | export encounters in the Build 025 format |
| **021** sound (merged as an audio system) | sound presentation pending | export once the event model can name a sound cue (`content/audio/audio_manifest.json`) |
| Lab **003** Bookmaker | links to books by ID | unchanged: books are made there and linked here |

Until then, every provisional item remains in the workspace, the preview and the export report, and nothing of it reaches the game's files.
