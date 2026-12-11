# Story Studio guide

How the studio is meant to be used, what it writes, and how it meets the game. Since Build 029 (#84) the studio exports through the game's integrated contracts: there are no provisional adapters left between them, only a short list of capabilities the game cannot run as authored, which stay visible as pending. For commands and the acceptance path, see the [README](../README.md).

## Principles

- **One runtime schema: the game's.** For every kind the game loads, a workspace record keeps its content under the game's own field names (`data`), so export is a copy, not a translation. The studio adds no runtime and no second content format for the game to read.
- **The accepted game is the authority.** The studio's checks are for authors. Whether an export is valid is decided by the game's `LibraryLoader` (with `ProgressionCheck`) and `InterludeLoader`, run through the bridge (**Check in game**). A scenario save is made by the game's `GameSession` rules and checked by its `SaveCodec`.
- **Pending means visible.** Anything the game cannot run as authored is labelled with the reason in the editor, the overview (dashed, orange), the diagnostics (`pending`) and the export report. It is never quietly converted into something the game can run, such as a condition turned into a fixed date or a call turned into a notice.
- **Nothing private in public places.** The sample and fixtures are synthetic. Workspaces and exports are the author's files: keep them outside the public repository unless they are public-safe. `studio_playtest/` in the game folder is git-ignored. Shipped content is readable by anyone; a PCK does not protect it.

## Workflow

1. **New** (or **Open…**). Set the title, the short name (used for the playtest folder and save names) and the library ID in *Campaign settings*.
2. Make **chapters**. They are exported as the chapters of the game's story: the story moves to the next chapter when the current one's exit and the next one's entrance both hold, never on elapsed days alone.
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
  | `chapter` | a chapter of the story (`story/story_<slug>.json`) | exported |
  | `conversation` (call or encounter) | a call (`calls/`) rung by a telephone occurrence, or a door conversation (`encounters/`) after a knock | exported |

- **IDs** follow the game's prefixes: `event_`, `case_`, `char_`, `book_`, `page_`, `interlude_`, plus `chapter_` and `occurrence_` for the story's kinds (exported as written; calls and door conversations are written as `call_…` and `encounter_…` from the conversation's ID). An ID is assigned once and never changes on edit, retitle or reorder. **Rename ID…** is the only way to change one, and it updates every exact reference in the workspace. Export page IDs from earlier playtests are not updated, so rename before playtesting.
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
| `max_day` | accepted (Build 029) | until that day |
| `required_open_cases` | accepted (Build 029) | while each listed inquiry is received and unresolved |
| `in_chapter` | accepted (Build 029) | while that chapter is current |
| `chapter_reached` | accepted (Build 029; not yet modelled by the preview) | once that chapter has been entered |
| `min_days_in_chapter` | accepted (Build 029; not yet modelled by the preview) | at least that many days into the current chapter |
| `after_occurrence` `{id, days}` | accepted (Build 029), when it names a story occurrence (knock, telephone, sound, interlude); pending when it names a post or notice | that many days after it was acknowledged |
| `at_place` | pending: occurrences are presented in the office; conversations at places are authored on the atlas's features | when the player is at a place |
| `after_action` `{action, target}` | pending (the game has no player-action triggers) | after the player reads a page, looks at a view, inspects a pin or opens a drawer |

These are the game's own predicate keys (`engine/availability.gd`, schema §8.y), so export copies them as written.

Nothing assumes every open inquiry must be resolved before time moves on: days advance whatever the inquiries do. That is how the accepted game works, and the preview models it.

**Chapters** advance at a checkpoint when the current chapter's exit and the next chapter's entrance both hold. That is Build 015's rule. The last chapter has no exit.

**Checkpoints** happen at the start, at the evening, at the next morning and at each resolution. In that order, they apply: chapters, then occurrences (repeatedly the first eligible one in list order), then calls and encounters; finally, eligible inquiries become expected. Resolutions happen in daytime only, with the visitor seated.

## Diagnostics

| Severity | Means | Export |
|---|---|---|
| **error** | proven: a malformed or duplicate ID, a missing reference, a field the game would refuse, or something that can never happen. "Never" comes from a structural fixed point that ignores the calendar and so only over-estimates what is possible: anything outside it is impossible. Cycles are mutual dependencies with no independent way in. | the item is held back |
| **warning** | uncertain: not seen within the preview's limits, an order that depends on list position, an item that can happen before the chapter it is filed under | exported |
| **pending** | uses something the game cannot run as authored; says what | never exported |
| **info** | a remark (same-moment items, facts nothing waits for yet) | exported |

No diagnostic says a puzzle is fair or good, or that every part of a nonlinear campaign is reachable.

## Overview and preview

The preview explores every progression the rules allow, breadth first, up to the *Preview days* setting (at least one day past the latest fixed day) and 12,000 states. At each state the possible steps are:

- close for the evening, or go on to the next day;
- take on an expected inquiry;
- resolve a received inquiry whose solution resources are available;
- a player action that the game cannot yet trigger on (pending).

The overview draws, for each item, the earliest moment it was seen (a solid card) and every other moment (dots). Inquiries are drawn as bars from when they are offered to when they can first be resolved. Click a column head to list everything that can happen at that day and phase.

**Scenario jump:**

- **Find a way there** returns the shortest sequence of ordinary steps to a day, phase and set of facts. That is a *reachable* state. If it uses no pending step (a player action or a place), **Make a game save for this point** exports the campaign and replays the steps in the accepted game. The bridge performs them as a player would: knock, seat, receive; telephone, knock, seat, read the evidence, collect it, inspect and propose the place, present the findings. It then writes `user://studio_<name>.json` in the game's user folder, and **Play in game from here** opens it. The player's own `save_slot_*` files are never written.
- **Jump directly (synthetic)** sets the facts without playing. The result is labelled a synthetic fixture: nothing shows it is reachable, so it is never sent to the game.

## Export contract

**Export…** writes the following to a folder the author chooses. **Check in game** and **Play** write the same into `<game>/studio_playtest/<slug>/`, so that `res://` paths resolve.

```
library.json                      the manifest: the game's lists plus calls, encounters, interludes, story
events/<id>.json                  posts and notices (game events)
story/story_<slug>.json           chapters and story occurrences (game schema §14)
calls/call_<name>.json            telephone conversations (Build 019 format)
encounters/encounter_<name>.json  conversations at the door (Build 025 format)
cases/<id>.json                   inquiries
characters/<id>.json              characters
books/<id>.json                   letters, type "letter"
interludes/<id>.json              interludes             (docs/interludes.md)
EXPORT_REPORT.md                  checklist: exported, pending (with the reason), held back (with reason), assets
export_report.json                the same, machine-readable, plus the list of files written
.gdignore                         keeps the game's editor from importing the folder
```

- An event presented as a post or a notice is a game event. An event presented as a knock, the telephone, a sound or an interlude, and every conversation, is a **story occurrence** (`occurrence_<name>`), in the chapter it is filed under. A telephone conversation is rung by its occurrence; an encounter conversation is played at the door after its knock. Conditions that wait for one (`after_occurrence`) are rewritten to the occurrence's ID.
- A workspace with occurrences but no chapters is exported as one chapter.
- Each file is the record's `data` restricted to the accepted fields, in the schema's order, after `schema_version: 1` and `id`. Values are exactly as authored; whole numbers are written as integers.
- The manifest lists the linked game resources first, by their existing `res://` paths, in library order. They are never copied. Then come the exported records under the mount path. The desk is listed when a linked resource lives in a drawer.
- **Held back as pending:**
  - any item whose condition uses `at_place` or `after_action`;
  - an item that waits a number of days after a post or notice (the game counts such delays from occurrences the player takes in).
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
| `check_export.gd` | loads the library (with its calls, encounters, interludes and story, through the game's integrated content checks) and the interludes with the game's loaders; starts a `GameSession`; reports counts (chapters, occurrences and their kinds, calls, encounters, interludes) and the game's accepted field lists, which the tests compare with `StudioSchema` |
| `play_scenario.gd` | replays steps through `GameSession`; refuses pending steps and any save that is not `user://studio_*.json`; writes `SaveCodec.encode()` and checks it with `SaveCodec.decode()` |
| `show_interlude.gd` | shows one sequence in the game's `InterludePlayer`; keeps no save |

## Keeping the studio and the game in step

The studio is built so that a change in the game shows up as a failing test, not as a silent divergence.

1. **The mirror test fails first.** `tests/run_tests.gd` compares `StudioSchema.ACCEPTED_*` with the field lists that the game's own loaders report through the bridge. When the game adds or renames an accepted field, update `studio/model/schema.gd` to match.
2. **Move a capability from pending to accepted.** Remove its keys from `PROVISIONAL_CONDITION_KEYS` and add them to the accepted lists; for a new kind, add it to `EXPORTABLE_KINDS` and `GAME_FORM`. The exporter's `_decide` then stops holding it back, and `_build_files` writes it.
3. **Map, if names differ.** Do this either in the exporter (studio name → game name on export), or by migrating workspaces: raise `StudioSchema.FORMAT_VERSION` and convert in `StudioWorkspace.from_dict`. Older workspaces then still open.
4. **Align the preview** (`studio/sim/explorer.gd`, `conditions.gd`) with the game's rules. It does not yet model `chapter_reached` or `min_days_in_chapter`.
5. Run the studio tests and the game suite.

| Game system | In the studio (Build 029) |
|---|---|
| Chapters and occurrences (Build 015, integrated) | chapters and occurrences exported to `story/`; post, notice, knock, telephone, sound and interlude presentations |
| Telephone (Build 019) | `conversation` with `mode: telephone` exported to `calls/`, rung by its occurrence |
| Encounters (Build 025) | `conversation` with `mode: encounter` exported to `encounters/`, at the door after a knock; encounters at places are authored on the atlas's features (pending here) |
| Interludes (Build 018) | sequences exported; an interlude presentation becomes an interlude occurrence |
| Places, town plan (Builds 016, 020) | not edited here; `at_place` pending |
| Writing case, weather (Builds 026, 027) | not edited here; authored in the game's `correspondence` and `weather` files (schema §14) |
| Lab 003 Bookmaker | unchanged: books are made there and linked here; a Bookmaker letter can be the contents of a delivery |
