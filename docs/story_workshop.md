# Chapters and Story Occurrences (Build 015 workshop prototype)

> **Status:** Build 015's workshop prototype ([issue #44](https://github.com/Bibleberry/Archivist/issues/44)). **Since Build 029 the story model is the game's own.** A library names a story file (schema §14), `GameSession` owns the `StoryDirector`, the office presents occurrences, and the save holds `progress.story` (version 14). `StoryCondition` was retired into the one predicate, `Availability` (schema §8.y). An occurrence may now also be an `interlude`, and its presentation may name a `delivery`, `encounter`, `call`, `audio` or `interlude`. The workshop scene below still runs on its own content. This page describes the prototype as built; [integration.md](integration.md) describes the integrated game. All content is synthetic and neutral: no storyline, antagonist or revelation.

## 1. What it is

A small, data-driven capability for structuring the game above single inquiries, built on the existing predicate and effect vocabulary (schema §8: `Availability`, `Effects`, `ProgressState`) rather than beside it:

- **Chapters** group days and arcs. Each has a neutral label, an explicit **entrance** and **exit** condition, and optional entry effects. A chapter owns nothing: inquiries, evidence, contacts and flags stay in `ProgressState`, so moving on resets nothing and no inquiry has to be resolved unless the author's exit condition names it.
- **Occurrences** are authored one-shot (or bounded recurring) happenings: correspondence, a knock, a telephone call or a sound. The rule (*when*), the authored text (*what*) and the presentation (*how*) are separate fields. Lifecycle: pending → presented → acknowledged (or, for an optional one, *let pass*: no effects).

It is not an editor, a scripting language or a workflow engine: conditions are a fixed AND of facts, effects are the shared three-key vocabulary.

Code: `engine/story/` (`StoryBook` parser, `StoryChapter`, `StoryOccurrence`, `StoryDirector` rules, `StoryState`, `StorySave`, `StoryValidator`, `StoryPhaseSource`). Demo: `scenes/story_demo/`, content `content/story_demo/story_demo.json`. Tests: `tests/story_tests.gd` (in the ordinary suite).

## 2. Manifest (`schema_version` 1)

```json
{
  "schema_version": 1, "id": "story_…", "label": "…",
  "known_cases": [{"id": "case_…", "label": "…"}],
  "chapters": [
    {"id": "chapter_…", "label": "…", "entrance": {…condition…}, "exit": {…condition…},
     "on_enter": {"unlock_items": [], "unlock_cases": [], "set_flags": {}}}
  ],
  "occurrences": [
    {"id": "occurrence_…", "chapter": "chapter_…", "condition": {…}, "sequence": 1,
     "presentation": {"kind": "correspondence|knock|telephone|sound", "cue": "visible cue", "sound": true},
     "text": {"heading": "…", "body": "…"},
     "lifecycle": "acknowledge|ambient", "optional": false,
     "effects": {…}, "repeat": {"limit": 3, "interval_days": 2}}
  ]
}
```

- `known_cases` lets a standalone manifest name synthetic inquiries; in production the library's cases are passed to the validator instead.
- The final chapter has no `exit`. Every other chapter must have one.
- `chapter` on an occurrence scopes its *eligibility* to that chapter; once queued it is still delivered after the chapter ends.
- `cue` is required: it is the accessible, visual form of every presentation, sound or not.
- `repeat` (limit ≥ 2) makes a bounded recurring occurrence: a new instance may queue `interval_days` after the last was acknowledged (or let pass) while its condition holds.
- Unknown fields anywhere are errors, as in every other loader.

**Condition fields** (all optional, AND; `{}` always holds): `min_day`, `max_day`, `phase` (`day`/`night`), `required_resolved_cases`, `required_open_cases` (received, not resolved), `required_flags`, `in_chapter`, `chapter_reached`, `min_days_in_chapter`, `after_occurrence: {id, days}` (acknowledged at least `days` days ago). The first three shared fields mean exactly what they mean in schema §8.

## 3. Rules (`StoryDirector`)

- **Checkpoints** are the only scheduling mechanism, as for production events: the host calls `checkpoint()` after a day or phase change and after an inquiry is received or resolved. A checkpoint moves through chapters (while the current exit and the next entrance both hold), then queues every occurrence whose scope and condition hold and that has no live instance, repeating to a fixed point. With the same facts a second checkpoint changes nothing.
- **Order** is deterministic: queue checkpoint, then `sequence`, then manifest order.
- **Presentation** is one at a time, never while the player is busy reading or inspecting, and a phase-conditioned occurrence only in its phase (it waits, queued, for the next such phase).
- **Effects** apply exactly once per instance, in the same transition that records it: at acknowledgement, or at presentation for a non-optional ambient occurrence. An optional occurrence let pass applies none.
- **No hidden objectives:** `journal()` exposes only entered chapters and presented occurrences. Conditions, the queue and future chapter labels are never meant for display.

**Phase adapter.** `StoryPhaseSource` answers `current_phase()` and `is_busy()`. This build has only the harness implementation (fields set by the demo or tests). It owns no clock and never advances time.

## 4. State and save

`StoryState`: current chapter, chapters reached (with entry day, in order), one record per occurrence (`state`, `queued_at`, `eligible_day`, `presented_day`, `acknowledged_day`, `count`), a checkpoint counter and an ordered log. `StorySave` is a **prototype** serialization (`format: archivist_story_workshop`, version 1) holding that state plus the progress facts the story reads and writes and the harness phase. Loading validates every ID, state, count and the chapter order and refuses rather than half-applies. It is separate from `SaveCodec` and the ordinary slot by design.

## 5. Authoring checks (`StoryValidator`)

Mechanical only, each with a stable code: `unknown_id` (inquiry, chapter, occurrence, item), `duplicate_id`, `duplicate_occurrence` (same scope, condition, kind and text), `impossible` (min after max day; `in_chapter`/`chapter_reached` that cannot hold where the condition is evaluated; waiting on itself or a cycle; a flag or flag value no effect sets; an inquiry required open and resolved; a non-final chapter without exit; waiting on an occurrence confined to a later chapter) and the warning `ambiguous_order` (same scope and condition, no distinct `sequence`). `tests/fixtures/story_broken.json` exercises each.

## 6. Demonstration

```sh
godot --path . res://scenes/story_demo/story_workshop.tscn
godot --path . res://scenes/story_demo/story_workshop.tscn -- --story-save=user://story_other.json
```

Its save defaults to `user://story_workshop/demo_save.json`; the ordinary game save is never read or written. The harness column stands in for Build 013 (Evening falls / Next morning) and for the office's reading views (Reading on/off).

**Spoiler-free acceptance path (about five minutes):**
1. Day 1, chapter one. Take on inquiries A, B and C. Turn Reading on: nothing is offered. Turn it off: a letter is offered; open it, set it aside.
2. Add a note to B (open research) and leave it open. Add a note to A and resolve it. The chapter does not change yet (its successor waits for day 3).
3. Evening falls, Next morning. Day 2: answer the door, set it aside. Press Save.
4. Evening, morning. Day 3: chapter two begins; B and its note are unchanged; inquiry D is offered. A letter, then a telephone call, then the recurring correspondent arrive in that order.
5. Evening falls: an optional sound is shown as a caption. Look into it or let it pass.
6. Morning (day 4): nothing. Evening, morning (day 5): chapter three begins; a parcel promised two days earlier arrives; the correspondent writes a third and last time. B is still open.
7. Restore: back to day 2, chapter one; the knock is not repeated. Run authoring checks: the demo passes and the broken fixture lists its failures.

## 7. Integration note (historical: Build 029 carried this out; see integration.md)

**Build 013 (day/night phase, visitor scheduling).** Anticipated touch points and conflicts:
- *Phase:* Build 013 provides the production phase; integration is a `StoryPhaseSource` subclass reading it, plus a `checkpoint()` call on every phase change. The story names phases `day` and `night` (`StoryPhaseSource.KNOWN_PHASES`); if Build 013 uses other names or more phases (twilight), that constant and the validator follow it.
- *Day advance:* both builds react to the day changing. The story never advances the day; `ProgressState.day` stays owned by `GameSession.advance_day()` (and whatever Build 013 makes of it).
- *Knock and visitors:* a story `knock` is a presentation, not a visitor. If Build 013 schedules visitors by phase, a story knock should be routed through the same door/window presentation and the same "one thing at the door at a time" rule, or the two will compete for the door. Recommended: the office asks the director for `presentable()` only when the arrival director has nobody arriving or waiting.
- *Night-only occurrences:* Build 013's "rare night events" can be authored as `phase: night` occurrences; frequency and rarity remain authored conditions, not randomness (the story is deterministic).

**Existing game.**
- `GameSession` would own a `StoryDirector` beside its own one-shot events and call `checkpoint()` at its existing checkpoints (session start, `advance_day`, resolution) and after receipt. Production `EventData` stays as it is; occurrences are the presented kind. Event and occurrence IDs have different prefixes, so they cannot collide.
- `busy` maps to "a reader, inspection or comparison view is open" in `HistorianOffice`.
- Presentations map to existing objects: correspondence → the tray (a letter `book_` unlocked by the occurrence's effects), telephone → `candlestick_telephone`, knock → door, sound → a caption banner plus audio.
- Save: `StoryState` would become a `story` object inside the existing save via `SaveCodec`, with `StorySave`'s checks; this prototype deliberately leaves `SaveCodec`, `GameSession`, `library.json` and the ordinary slot untouched.
- The validator would run with the library's case and item IDs (`known_cases`, `known_items`, `check_items`) and the flags production cases set (`initial_flags`).

**Limitations.** Conditions are AND-only; no OR/NOT. Recurrence is by day interval only. The demo's inquiries are stubs (notes stand in for evidence). The demo UI is provisional and was checked headless and by one software-rendered screenshot only, not on a device.
