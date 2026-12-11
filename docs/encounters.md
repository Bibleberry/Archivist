# Encounters in Town (Build 025)

> **Status:** isolated prototype, not wired into the office. Issue: Bibleberry/Archivist#62.
>
> **Build 029:** integrated. A library names its encounters (schema §14). A knock occurrence plays a door encounter, and a feature at a place opens a place encounter. Their people are the library's characters, and the state (`progress.encounters`) is in the one save. See [integration.md](integration.md).

An *encounter* is a short, face-to-face conversation with one ordinary person, at the office door or somewhere away from home: a greeting, an opinion, a warning, a piece of local knowledge. It is not an inquiry, a quest, a relationship meter or a dialogue tree. The intern stays nameless and unspeaking: people speak, narration describes, and where the author needs the intern to *do* something a beat offers at most three explicit actions ("Invite him in", "Ask him to call another time").

## Pieces

| Piece | File | Role |
|---|---|---|
| Data | `engine/encounter_data.gd` | `EncounterData`, its `Beat`s, `Choice`s (actions) and `Information`. No schedule, predicate or effect. |
| Validation | `engine/encounter_loader.gd` | Parses `content/encounters/*.json`; reports every problem; never returns a broken encounter. |
| Contract and position | `engine/encounter_state.gd` | `EncounterState`: offer / begin / continue / choose / defer / step away / take information / acknowledge, save and resume. Pure state. |
| Presentation | `scenes/encounter/encounter_view.gd` | The person (their `CharacterPortrait`, drawn from their one appearance), in a doorway or at a place, the line, the speaker and the actions. Every move goes through the state. |
| Demonstration host | `scenes/encounter/encounter_demo.tscn` | A stand-in study and two places in town; decides eligibility, supplies location and facts, returns to the exact context and applies outcomes once. |
| Tests | `tests/town_encounter_tests.gd` | Run by `tests/run_tests.gd`. |

Nothing in the production office, `GameSession`, the consultation lifecycle, the save codec, the library manifest or startup was changed. The only shared edit is one line in `tests/run_tests.gd`.

## Person, encounter, occurrence, inquiry

- A **person** is a `CharacterData` (`char_...`): one identity, one look everywhere. The demonstration's acquaintance is the existing Mabel Hurst, the same person who may bring the office an inquiry.
- An **encounter** (`encounter_...`) is one authored conversation.
- An **occurrence** is the host's id for one particular meeting in its world (Build 015's occurrence id in the game). Records are kept per occurrence; one occurrence is always the same encounter.
- An **inquiry** a person brings belongs to the consultation lifecycle. An encounter never creates, opens or answers one; at most it gives the host a fact that the host may use.

## Authoring

One JSON file per encounter in `content/encounters/`, `schema_version` 1. Abridged from `encounter_demo_apple_stall.json`:

```json
{
  "schema_version": 1,
  "id": "encounter_demo_apple_stall",
  "title": "The apple stall on the market square (demonstration)",
  "person": "char_demo_ada_finch",
  "presentation": "place",
  "stranger_label": "The woman at the apple stall",
  "information": {
    "info_demo_mill_direction": { "kind": "direction", "summary": "The old fulling mill is said to lie upstream…",
      "subject": "place_demo_old_fulling_mill", "origin": "place_demo_market_square",
      "detail": "Take the river road out past the tannery…", "certainty": "hearsay" }
  },
  "beats": [
    { "id": "stall", "speaker": "narration", "text": "Apples are stacked in careful pyramids…" },
    { "id": "mill", "discloses_name": true, "text": "Ada Finch, and yes, these are the last of the russets…",
      "choices": [
        { "label": "Look upstream, the way she glanced", "next": "way" },
        { "label": "Buy an apple and move on", "outcome": "bought_apple" } ] },
    { "id": "way", "gives": ["info_demo_mill_direction"], "text": "Oh, it's upstream…" },
    { "id": "done", "end": "told_the_way", "text": "Now. Are you buying or only listening?" }
  ]
}
```

Top level:

| Field | Required | Meaning |
|---|---|---|
| `id` | yes | `encounter_` + snake_case. Stable: saves refer to it. |
| `title` | yes | Diagnostics and assistive technology; not shown as a heading. |
| `person` | yes | A `char_` id the host can present. |
| `presentation` | no (`place`) | `door` (the office doorway) or `place` (somewhere away from home). Where it happens is the host's. |
| `stranger_label` | no | How the person is attributed until a beat with `discloses_name` (e.g. "A woman with a small dog"). |
| `allow_step_away` | no (true) | Whether the player may leave mid-way and come back to the same line. |
| `repeatable` | no (false) | Whether it may be met again. A repeat plays only `revisit`, never the first conversation's outcome or information. Requires `revisit`. |
| `revisit` | with `repeatable` | Beats for a later meeting (gives nothing). |
| `information` | no | `info_` id → `{kind, summary, …}`. Every entry must be given by some beat. |
| `beats` | yes | Up to 40 beats; the first is where it starts. |

Beat: `id` (snake_case, unique across `beats` and `revisit`); `speaker` (`person`, default, or `narration`; `intern`/`player` are refused with an explanation); `text` (plain, at most 900 characters); `discloses_name`; then *either* `next` (a beat id; default the next beat in order), *or* `end` (an outcome id; the last beat ends with `finished` if none), *or* `choices` (1–3 actions, each a `label` of at most 48 characters and exactly one of `next` or `outcome`; `outcome: "deferred"` sets the meeting aside rather than finishing it; `requires: [facts]` offers the action only when the host says those facts are known); and optionally `gives: [info ids]`, handed over when the beat is first reached.

Information `kind` is `fact` or `direction`. A direction needs `subject` (the place it is about, an opaque host id), `detail` (how the way is told) and optionally `origin` (from where) and `certainty` (`hearsay`, default, or `firsthand`).

The loader refuses, with every problem listed at once: unknown fields (a timer, a voice, a script, an affinity), an unknown person, unknown or duplicate beats, a beat that can never be reached, a loop with no way to end, a line for the intern, too many or unlabelled actions, information never given or given in a revisit, a direction without its telling, a stranger who is never named. See `tests/fixtures/encounter_broken.json` and `encounter_loop.json`, or **Broken example** in the demonstration.

## The host contract

```gdscript
var state := EncounterState.new(EncounterLoader.load_directory(dir, people).encounters)
state.offer(&"occ_door_evening", &"encounter_demo_lamplighter_at_door",
    {"location": "office", "facts": known_facts, "eligible": true, "reason": ""})   # "" or why refused
if host_is_at_a_boundary():
    state.begin_next(snapshot_of_location_or_study)
    view.open(state, people, location_title)        # false: not presentable, nothing shown
# view.exited(exit): exit.kind is ended / deferred / stepped_away; restore exit.origin.
# After each move and exit: for info in state.take_information(): record it (once each);
# for occ in state.pending_acknowledgements(): var o := state.acknowledge(occ)  # once ever
# Save the host's consequences and state.to_dict() in ONE write.
```

- **Eligibility is the host's.** `offer` refuses with the host's own reason when `eligible` is false; the encounter has no predicate, clock or schedule. A waiting meeting can be `withdraw`n when the host's eligibility lapses (the demonstration does so on leaving a place).
- **Boundary.** `begin_next` is called only where the host is ready (no modal action, no visitor seated, no transition); otherwise the meeting waits in the saved queue.
- **Defer and return.** A deferring action ends the presentation without completing anything; offering the same occurrence again resumes on the beat it was deferred at, with earlier lines kept. Nothing forces an inquiry or a meeting.
- **Step away.** Leaves mid-way (Escape, or the button); offering again resumes on the same line.
- **Information.** `take_information()` returns each piece reached once, with its source (`kind: person`, person, encounter, occurrence, location), even if the meeting is later deferred.
- **Completion.** `acknowledge(occurrence)` returns `{occurrence, encounter, person, outcome, location}` exactly once per occurrence; repeated presses, a repeat meeting and restarts return `{}`.
- **No exposure of unreached dialogue.** "Earlier" lists only lines reached in this meeting; a save whose position was not reached restarts the meeting with a notice; information already taken is never handed over again.
- **Persistence.** `to_dict()` / `EncounterState.from_dict()` (version 1). The demonstration writes it with its own context to `user://encounter_demo/demo_save.json`.

### Direction clues and Build 020

A `direction` handed over is a *source*, not a solved location:

```json
{ "id": "info_demo_mill_direction", "kind": "direction", "summary": "…", "subject": "place_demo_old_fulling_mill",
  "origin": "place_demo_market_square", "detail": "Take the river road out past the tannery…", "certainty": "hearsay",
  "source": { "kind": "person", "person": "char_demo_ada_finch", "encounter": "encounter_demo_apple_stall",
              "occurrence": "occ_demo_apple_stall", "location": "place_demo_market_square" } }
```

Build 020's direction-source adapter can take this record as one source among others (documents, maps, the telephone): it names what the direction is about, from where, how it was told and by whom. It carries no coordinates, pin or "known location" flag; the player still has to establish the place. The demonstration lists it as "heard of, not located" and records a host fact that later offers an extra action.

## Ordinary office visitors and location hosts, one session

The demonstration keeps its own state, file and stand-in context. For integration:

- **One authoritative `EncounterState`** in the game session, saved as one more section (its own version) in the same atomic write as the consequences it acknowledges. The office (door) and Build 016's place viewpoints are both *hosts* of it, not owners of separate copies.
- **Build 015** offers occurrences (`offer(occurrence_id, …)`) from its occurrence lifecycle and owns whether and when; it applies `acknowledge` outcomes. The office's door is the boundary for `door` encounters, a place viewpoint for `place` encounters.
- **The knock** for a non-inquiry visitor uses the office's existing arrival/door lifecycle; answering presents the encounter instead of the consultation doorway. A person who later brings an inquiry still arrives through the consultation lifecycle, unchanged.
- **Information** goes to Build 020's direction sources and to whatever records facts; nothing here becomes notebook findings or inquiry evidence by itself.
- **Origin** is the host's snapshot (facing, open view, reader position; or the place viewpoint) and is never interpreted by the encounter.

## Compared with consultations and the planned telephone

| | Consultation (accepted main) | Encounter (this build) | Telephone (Build 019, planned) |
|---|---|---|---|
| Purpose | An inquiry: question, findings, resolution | Ordinary contact: greeting, opinion, information | Remote conversation and calls |
| Where | Doorway, then the visitor's chair | Office door or a place in town | At the desk, no portrait in the room |
| Who decides it happens | Arrival director / Build 015 | The host (Build 015 occurrence) | The player calling, or an incoming call |
| Player input | Invite / defer, take on, present findings | Continue and up to three authored actions | Choosing whom to call; Build 019 decides more |
| Outcome | Inquiry opened or resolved, judged on findings | An outcome id and information, acknowledged once | Build 019 |
| Creates an inquiry | Yes | Never | Build 019 |

The encounter view, portrait and action pattern could present a telephone conversation's text too, but that decision belongs to Build 019.

## Limits

No branching beyond authored actions, no free text, no voice or sound, no relationship values, no localisation layer, no production integration. Headless tests cover rules, persistence, layout geometry and real pointer/key routing; screenshots were taken under a virtual display. Neither proves how the conversations read or feel on a device: that needs a person.
