# Town map and discovered directions (Build 020, issue #57)

> **Status:** isolated prototype. It has its own scene, state and save slot, and does not touch `GameSession`, `SaveCodec` or the office. All the geography, names and directions are synthetic placeholders.
>
> **Build 029:** integrated. A library names its town plan (schema §14), `GameSession` owns its knowledge (`progress.town`), and **Go out…** on the office door opens it: heard of, located and visitable places, and travel to them. See [integration.md](integration.md). The prototype scene below still runs on its own.

## What the player does

The town plan is an investigative instrument, not a list of destinations. For each place the prototype keeps three separate facts:

| Fact | Meaning | Where it shows |
|---|---|---|
| **heard of** | The player knows the name (a mention, or a source naming it). | "Places to find on the plan" (name only) |
| **established** | Its position on the plan is validated. | An inked marker (a real, focusable button), Travel list |
| **visitable** | Established, and its authored availability holds now. | An enabled "Go to" button |

A place that is not established has no marker, button, tooltip, accessible name, region drawing or hint. The canvas creates no node for it.

Directions come from **sources**. A source is an explicit authored fact that a host hands over. It is not a conversation engine.

- **Spoken** (`kind: "spoken"`): what someone said, relative to streets and landmarks.
- **Map** (`kind: "map"`): another map. With `policy: "deduce"` it carries a sketch drawn in its own frame (rotated, not to scale, not registered to the plan), so the player has to match its features to the plan. With `policy: "transfer"` the author declares that the map shares the plan's survey, and the player can copy its marked place straight across. The author decides this per source; it is never automatic.
- **Document** (`kind: "document"`): written directions, deduced in the same way as spoken ones.

The original text is always shown verbatim. It can be reopened under "Directions you hold" while the plan stays in view. Choosing a place to find brings its directions up automatically.

**Establishing a place.** The player:

1. Chooses a place they have heard of.
2. Taps or clicks the plan. Alternatively, they move the crosshair with the arrow keys and press Enter.
3. Presses **Establish here**.

The point is accepted when it falls inside the place's authored acceptance region. This is a circle, measured so it is round on the drawn plan.

A wrong point always gets the same answer, however near or far it is, so there is no hotter-or-colder feedback. It leaves a pencil mark ("Name?") and uses nothing up. When a place is established, the guesses for it are rubbed out and its marker is inked at the authored position, never at the player's click. Pencil marks are the player's own: they are kept, saved and can be rubbed out, but they are never knowledge.

If the player has heard a name but holds no directions, attempts are refused ("nobody has told you the way"). Hearing a name is not the same as locating the place.

**Travel.** Every established place has a "Go to" button. A place whose `availability` predicate fails stays on the plan, but its button is disabled and labelled "(closed)", with the authored `closed_note`. The office (home) is always reachable.

## Files

| Path | Role |
|---|---|
| `content/town/town_demo.json` | The plan: places, acceptance regions, sources, policies, availability |
| `content/town/town_art_demo.json` | The artwork: streets, water, fences, bridge, landmarks (or `image`) |
| `content/town/demo_host.json` | The mock destination host: what each stop shows, offers and mentions |
| `engine/town/town_map.gd`, `town_art.gd`, `town_host.gd` | Parsed data |
| `engine/town/town_loader.gd` | Loading and validation |
| `engine/town/town_knowledge.gd` | The state, actions and the read contract |
| `engine/town/town_save.gd` | The prototype's own save slot |
| `scenes/town/town_map_canvas.gd` | The plan view: transform, pan, zoom, fit, input, procedural art |
| `scenes/town/sketch_view.gd` | Draws a deduce-map's sketch |
| `scenes/town/town_map_demo.gd` / `.tscn` | The standalone demonstration |
| `tests/town_map_tests.gd`, `tests/run_town_map_tests.gd`, `tests/fixtures/town/` | Checks |

The artwork, the place knowledge and the player's marks are kept separate. To replace the procedural art, set `image` in the art file to an imported texture under `res://assets/` with the same aspect. The coordinates stay as they are.

## Authoring

Coordinates are normalized to the artwork (0 to 1 on each axis, origin top left), as for scholarly maps (`docs/schema.md` §5).

```json
{
  "id": "loc_town_cooper_shop",
  "name": "Tamsin Ware's cooperage",
  "known_from_start": false,
  "accept": {"center": {"x": 0.765, "y": 0.27}, "radius": 0.05},
  "destination": "dest_demo_cooperage",
  "availability": {"required_flags": {"some_flag": true}},
  "closed_note": "Shut at present."
}
```

- `known_from_start: true` places take a `position`. Every other place takes `accept` (`radius` defaults to the plan's `accept_radius_default`, and is measured in plan heights). The marker sits at `accept.center`.
- `destination` is `"home"` (exactly one place, which is the plan's `home`) or a `dest_` ID that the host provides.
- `availability` is the shared predicate (`docs/schema.md` §8: `min_day`, `required_resolved_cases`, `required_flags`, `phase`).

```json
{
  "id": "dir_demo_wren_spoken",
  "kind": "spoken",
  "title": "What Mr Wren said at the courthouse steps",
  "speaker": "Ellis Wren, the court clerk",
  "text": "Go up Tanner Street from the courthouse, past the chapel...",
  "teaches": ["loc_town_cooper_shop"],
  "policy": "deduce",
  "requires_established": []
}
```

- `requires_established` places must be established before a host can hand the source over.
- A `map` source with `policy: "deduce"` may carry a `sketch`, made of `rotation_degrees`, labelled `lines` and one `mark`, in its own 0 to 1 frame.

In `demo_host.json`, each stop has `offers`, each made of a `source` and an `action` label, and `mentions`, each made of a `place` and a `line`. Arriving at a stop makes its mentioned places *heard of*.

### Validation (`TownLoader`)

`TownLoader` reports all of the following, each prefixed with its file:

- malformed JSON
- a missing file
- unknown keys
- a wrong schema version
- bad or duplicate IDs (places, sources, artwork features, host destinations)
- coordinates, street points or regions off the plan
- a zero or oversized radius
- overlapping acceptance regions
- missing artwork image
- a landmark without a label
- the home place missing, not known from the start, or not `home`
- a source naming a missing place, or teaching a place that is known from the start
- transfer from anything but a map
- an unknown source kind
- a hidden place no source teaches
- host offers of missing sources
- a source offered twice
- a source never offered
- mentions of missing places
- a place travelling to a destination the host lacks
- **impossible discovery prerequisites**: a fixpoint from the starting places over who offers what and what each source requires, reporting every place that could never be established (for example, two places whose directions require each other).

## The contract for Build 016 (#50)

`TownKnowledge` exposes a small read/action surface. Build 016 can replace its provisional "Where to?" list with it.

| Call | Use |
|---|---|
| `established_places() -> Array[StringName]` | The destinations to offer, which replaces the provisional list |
| `is_heard_of(id)`, `is_established(id)` | Gating and presentation |
| `established_position(id) -> Vector2 or null` | Where to draw a destination on a map |
| `travel_eligibility(id, day, resolved, flags, phase) -> {eligible, reason, message}` | The single travel gate. `reason` is one of `eligible`, `unknown`, `not_established`, `closed`, `already_there`. For an unknown place `message` is empty, so nothing leaks. |
| `hear_of(id)`, `obtain_source(id)`, `can_obtain(id)` | Facts a host reports: a name was mentioned, a source was handed over |
| `attempt(id, point)`, `transfer(source_id)` | The player's own actions on the plan |
| `travel(id, ...)`, `return_home()` | Prototype travel state; in the game, Build 016 owns the location |

### Integration notes for #50

1. **IDs.** Map #50's `loc_demo_record_office` and `loc_demo_market_hall` to town places, with `destination` set to the atlas location ID (`dest_` here is only the demo host's prefix; the loader can accept `loc_` destinations when merged). `home` corresponds to #50's `loc_office`.
2. **Eligibility.** #50's route check becomes `route exists AND knowledge.travel_eligibility(...).eligible`, passing `ProgressState`'s day, resolved cases, flags and phase. "The archivist tells you the way" in #50 then becomes a source the record office offers, rather than a story flag.
3. **Hosts.** #50's location features call `hear_of` / `obtain_source` where this demo's `demo_host.json` does. `demo_host.json` and `TownHost` are then deleted.
4. **State and saves.** Move `heard_of`, `sources`, `established` and `marks` into `GameSession` / `ProgressState`, and save them in the next `SaveCodec` version. The migration from the previous version adds them empty, with the starting places established. `TownKnowledge.from_dict()`'s refusals (a place established without a held source that shows it, a source held before its requirements, a location not established) become save validation. The prototype's `location` is dropped in favour of #50's own location. Until then, `user://town_map_demo.json` is the only store, and it is never read by the game.
5. **Reachability.** #50's progression reachability check should treat "a source offered at an established place" as the way a destination becomes reachable, as `TownLoader.check_reachability` does here.

Build 015 (events) and Build 019 (telephone) supply facts through the same `hear_of` / `obtain_source` calls. They are not reimplemented here.

## Decisions and limitations

- **Acceptance regions are circles.** A circle is enough to test a deduction while staying simple to author. Landmark-association answers ("which landmark is it beside?") and polygon regions are possible later extensions. The loader rejects overlapping circles so a point is never ambiguous.
- **No hint escalation, timers or attempt limits.** Wrong guesses are free by design.
- **Travel takes no time** and has no route simulation.
- The demo's **"Host fact: places shut for the day are open"** toggle stands in for a host's availability facts. Its label deliberately names no place.
- The demo host's stops are text descriptions only. Real places belong to Build 016.
- **Verification.** Headless tests and screenshots under a virtual display (Xvfb, software rendering) only. Nothing has been checked on real touch hardware, a phone or a physical display.
