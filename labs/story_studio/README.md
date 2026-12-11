# Production Laboratory 004 — Archivist Story Studio

A standalone, local Godot 4.7 application for authoring Archivist campaigns without editing GDScript or JSON: chapters and days, scheduled and conditional occurrences, inquiries with alternative evidence paths, characters, short correspondence, illustrated interludes, telephone calls and conversations at the door. It validates dependencies, previews scenarios, saves private workspaces, and exports content in the game's own formats that the game loads and plays. Issue #73; integrated with the game in Build 029 (#84).

It is not part of the game and adds no runtime. `labs/.gdignore` keeps the game from importing anything here. The studio reads the game's content as data and runs the **accepted** game only as a separate process (its own loaders, rules, saves and interlude player), so the game stays the authority on what is valid.

Everything in the sample and fixtures is **synthetic placeholder material** written for this lab: invented people, places and lines marked "(placeholder)" or "(synthetic)". It reuses the game's own demo map, notebook page and Build 018 placeholder pictures by ID. There is no story content, artwork or puzzle solution from the real game.

![The overview and an inquiry](docs/screenshots/01_overview_inquiry.png)

The [guide](docs/guide.md) covers the workflow and the export contract. Since Build 029 the studio exports chapters, story occurrences (post, knock, telephone, sound, interlude), calls and door conversations through the game's integrated contracts (the game's `docs/schema.md` §14 and `docs/integration.md`). What the game cannot run as authored is reported as **pending** and not exported.

## Commands

Run these from the repository root, with Godot 4.7.2.

First launch only, to import the lab:

```bash
godot --headless --path labs/story_studio --import
```

Run the studio:

```bash
godot --path labs/story_studio
```

Open the sample (as an unsaved copy) and select something:

```bash
godot --path labs/story_studio -- --sample --select=case_studio_late_crate
```

Open the sample at day 4, reached by ordinary steps:

```bash
godot --path labs/story_studio -- --sample --find=4:day
```

Options go after `--`:

| Option | Effect |
|---|---|
| `--open=<path>` | open a workspace (`*.storystudio.json`) |
| `--sample` | open `samples/miniature_campaign.storystudio.json` as an unsaved copy |
| `--game=<folder>` | the game folder (default: the repository two levels up; also in Settings) |
| `--select=<id>` | select a record or game resource |
| `--tab=overview\|preview` | starting tab |
| `--find=<day>:<day\|night>` | preview: find an ordinary way to that moment |
| `--screenshot=<png>` | save the window once laid out, then quit |

Tests (200 checks: about 12 seconds headless, including about 15 runs of the game itself through the bridge):

```bash
godot --headless --path labs/story_studio --script res://tests/run_tests.gd
```

The game's own suite, unchanged by this lab:

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

### What the buttons run

The bridge commands the studio runs can also be run by hand. Paths are examples. **Check in game** writes the export into `studio_playtest/<slug>/` (git-ignored, with a `.gdignore`), then:

```bash
godot --headless --path . --script "$PWD/labs/story_studio/bridge/check_export.gd" -- --library=res://studio_playtest/miniature/library.json --interludes=res://studio_playtest/miniature/interludes --out=/tmp/check.json
```

**Play in game** starts the accepted game on the export, in a studio save slot (never `save_slot_1`):

```bash
godot --path . -- --library=res://studio_playtest/miniature/library.json --save=user://studio_miniature_from_start.json --fast-arrivals
```

**Make a game save for this point** (Preview tab) plays the found path through `GameSession`, then writes `user://studio_<name>.json` with `SaveCodec`:

```bash
godot --headless --path . --script "$PWD/labs/story_studio/bridge/play_scenario.gd" -- --library=res://studio_playtest/miniature/library.json --plan=/tmp/plan.json --save=user://studio_miniature_day3.json --out=/tmp/scenario.json
```

**Show in the game's interlude player** (interlude editor):

```bash
godot --path . --script "$PWD/labs/story_studio/bridge/show_interlude.gd" -- --interludes=res://studio_playtest/miniature/interludes --id=interlude_studio_harbour_recollection
```

## Acceptance path (about 15 minutes)

1. **Open the sample.** Run `godot --path labs/story_studio -- --sample`. The overview shows two chapters, six days split into day and night, and these items:
   - the scheduled posts on days 2 and 3;
   - the night note on day 2;
   - the conditional thank-you card, drawn as dots on several days;
   - the open inquiry *The Late Crate*, drawn as a bar from day 1 to when its evidence has arrived;
   - the night interlude;
   - the two chapters, the call and the knock, which the game now runs;
   - the dashed, orange pending items: a delay counted from a post, and a conversation at a place.

   The status bar should read 0 errors, 0 warnings and 2 pending.
2. **Read a day.** Click the *Day 2 · night* column head. The panel below lists what can happen then, split into scheduled and conditional items.
3. **Edit an inquiry.** Select *The Late Crate*:
   - Solution 1 is the ledger page.
   - Solution 2 is the alternative path: the ferryman's note plus the game's own survey page (`page_demo_survey_lake`), which is linked, not copied.
   - Use **+ Alternative solution**, then **+ Add** under Evidence, to pick another existing game page.
   - Edit the initial and return consultation text. The text is kept exactly as typed.
4. **Link resources.** Under *Existing game resources* in the outline, open *Sketch Map of an Invented Valley*. It is read only, and *Used by* lists the records that link to it.
5. **Reorder without losing IDs.** Select an occurrence and press ↑ twice. Its ID line does not change; only its place in the list does. That list order is also the order in which the game applies occurrences that fall due at the same moment.
6. **Catch a missing dependency.** Select the character *Tobias Reed* and press **Delete**. The confirmation says where the character is named. After deleting, Diagnostics show errors on *A Second Question*, whose visitor is now missing, and on the call. Reopen the sample to undo.
7. **Catch a cycle.** In *A small card has come by hand*, under *After resolving*, remove *The Late Crate* and add *A Second Question*. Diagnostics report a mutual dependency: the inquiry's evidence comes on that card, which now waits for the inquiry. The reminder that follows the card is reported as never happening. Put *The Late Crate* back to undo.
8. **See a pending capability.** Select *A day after the card…*. It waits a day after a post, but the game counts such delays only from occurrences the player takes in, so the item is marked *Not exported* and says why. The conversation at the quay (`at_place`) says the same: places are authored in the game's atlas. Chapters, the call and the knock say how the game presents them.
9. **Preview a later day.** On the Preview tab, use *Scenario jump*: choose day 3, daytime, with *The Late Crate* resolved and *A Second Question* open, then **Find a way there**. The log shows every letter, notice, interlude and visitor on the way. **Jump directly (synthetic)** instead gives a clearly labelled synthetic fixture, which cannot be sent to the game.
10. **Save and reopen.** Use **Save as…** to save a copy somewhere private, close the studio, and reopen it with `--open=<that file>`. The text and references are unchanged. An unsaved session leaves a recovery copy, offered at the next start.
11. **Export.** Use **Export…** with an empty folder. Open `EXPORT_REPORT.md` there: it lists what was exported, what is pending and why, and an asset checklist.
12. **Check in game.** Press **Check in game**. The game's `LibraryLoader` (with its reachability check and the integrated content checks) and `InterludeLoader` accept the export, and the message lists what the game loaded: chapters, occurrences, calls, encounters and interludes as well as events and inquiries.
13. **Play.** On the Preview tab, at the day-3 scenario from step 9, press **Make a game save for this point**, then **Play in game from here**. The accepted game opens on day 3 with the inquiry resolved and the letters in the tray. **Play in game** on the toolbar starts at day 1 instead.
14. **Interlude.** In *A harbour at first light*, press **Show in the game's interlude player**.

## Layout

| Path | What |
|---|---|
| `studio/model/` | workspace format, records, stable IDs, safe file writes, the read-only game catalog, templates |
| `studio/sim/` | the campaign model, conditions, dependency graph (proven checks), bounded explorer (preview), validator |
| `studio/export/` | exporter (accepted schema plus checklist) and the bridge client |
| `studio/ui/` | the window: outline, overview timeline, preview, contextual editors, pickers |
| `bridge/` | scripts that run inside the accepted game (`--path <game> --script <absolute path>`) |
| `samples/` | the synthetic miniature campaign |
| `tests/` | `run_tests.gd`, plus fixtures (`broken`: deliberate mistakes; `preserve`: exact text and unknown fields) |
| `docs/` | the guide and screenshots |

## Results (this branch)

- Studio tests (Build 029): **PASS: 200 checks**, headless, Linux, Godot 4.7.2. The bridge parts run the game's `LibraryLoader`, `ProgressionCheck`, `InterludeLoader`, `GameSession` and `SaveCodec` on the exported sample, including its story, call and the call ringing on its day.
- At the lab's delivery the game suite passed 4,239 checks; in Build 029 it passes 6,027 (see the game's `docs/integration.md`). The game's `--import` with an export present under `studio_playtest/` imports nothing from it.
- Seen running under a virtual display (xvfb, llvmpipe): the studio window (screenshots in `docs/screenshots/`); the accepted game opening the exported campaign from a rules-built day-3 save (`05_game_scenario_day3.png`); and the exported interlude in the game's own player (`06_interlude_in_game_player.png`).
- **Not done:** no human usability test; no run on Windows or macOS; no real GPU; no touch input; no native file dialogs (the studio uses Godot's own). Nobody has played the exported sample through by hand in the game window. That play-through is covered only by the rules-driven bridge and the test above.

## Limits

- The preview is the studio's model of the game's rules. It does not yet model `chapter_reached` or `min_days_in_chapter` (the game does); the bridge's checks in the game are authoritative. It explores progressions within a bounded number of days (Campaign settings, *Preview days*) and states (12,000). A warning means "not seen within those limits", never "impossible". Errors come only from the structural check, which over-approximates and so can prove impossibility. Nothing here proves a puzzle fair or a whole nonlinear campaign reachable.
- Still **pending** (edited, validated and previewed, reported in every export, never written to game files): `at_place` (occurrences are presented in the office; conversations at places are authored on the atlas's features), `after_action` (the game has no player-action triggers), and a delay counted from a post or notice rather than from an occurrence the player takes in. Encounters at places, the town plan, weather and the writing case are authored in the game's own files, not in the studio.
- Books and long documents belong to Lab 003 (the Bookmaker, `tools/bookmaker`). The studio links to them by ID and edits only short correspondence. Portraits and desk drawers are kept as found, not edited.
- Text is stored exactly as typed. When a file written by another tool is opened, its unknown fields are kept by value but move to the end of their object on save. Files the studio writes reopen and save byte for byte.
- Exports are not protected content: anything exported can be read, so keep private material out of public folders, and remember that a PCK does not hide it.
