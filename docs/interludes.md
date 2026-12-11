# Illustrated Interludes (Build 018)

> **Status:** prototype, isolated from ordinary play. Issue: Bibleberry/Archivist#55.
>
> **Build 029:** integrated. A library names its interludes (schema §14), and a story occurrence of kind `interlude` plays one over the office at a quiet moment, restoring the exact context afterwards and applying its effects once. See [integration.md](integration.md).

An *interlude* is an authored sequence of pictures and text that the player reads at their own pace outside the ordinary interactive room, then returns exactly where they were. It is a presentation mechanism for special moments (an opening, a chapter turn, a significant discovery, a recollection, an extraordinary encounter), not a storyline, not a dialogue system and not a source of narrative truth.

## Pieces

| Piece | File | Role |
|---|---|---|
| Data | `engine/interlude_data.gd` | `InterludeData` and its `Beat`s. No effects, no predicate. |
| Validation | `engine/interlude_loader.gd` | Parses `content/interludes/*.json`; reports every problem; never returns a broken sequence. |
| Contract and position | `engine/interlude_state.gd` | `InterludeState`: request / begin / advance / back / finish / acknowledge, save and resume. Pure state. |
| Player | `scenes/interlude/interlude_player.gd`, `interlude_art.gd` | Full-screen presentation and input. Every move goes through the state. |
| Demonstration host | `scenes/interlude/interlude_demo.tscn` | A stand-in desk that triggers, interrupts at a boundary, returns and applies consequences once. |
| Tests | `tests/interlude_tests.gd` | Run by `tests/run_tests.gd`. |

Nothing in the production office, `GameSession`, the save codec or startup was changed.

## Authoring a sequence

One JSON file per sequence in `content/interludes/`, `schema_version` 1. Example (abridged from `interlude_demo_evening_road.json`):

```json
{
  "schema_version": 1,
  "id": "interlude_demo_evening_road",
  "title": "The evening road (demonstration recollection)",
  "allow_back": true,
  "allow_skip": false,
  "repeatable": true,
  "end": { "label": "Return to the desk" },
  "beats": [
    { "id": "road", "image": "res://assets/interludes/road_at_dusk.png", "transition": "fade",
      "caption": "A road at dusk.", "text": "The light went the colour of old paper…" },
    { "id": "lamp", "image": "res://assets/interludes/lamp_window.png", "fit": "cover", "focus": [0.42, 0.5],
      "speaker": "A remembered voice", "text": "\"Leave the lamp in the window…\"" },
    { "id": "reflection", "layout": "text", "tone": "night", "text": "A long page…" }
  ]
}
```

Top level:

| Field | Required | Meaning |
|---|---|---|
| `id` | yes | `interlude_` + snake_case. Stable: saves refer to it. |
| `title` | yes | For assistive technology and diagnostics; never shown as a heading. |
| `beats` | yes | 1 to 40 beats, read in order. |
| `allow_back` | no (true) | Whether the reader may turn back to beats already read in this reading. |
| `allow_skip` | no (false) | Whether Skip is offered on a **first** reading. A sequence already read may always be skipped. |
| `repeatable` | no (true) | Whether a completed sequence may be started again. |
| `end.label` | no ("Continue") | The last page's button, e.g. "Return to the desk". |
| `provenance`, `tags` | no | As elsewhere in the schema. |

Beat:

| Field | Meaning |
|---|---|
| `id` | snake_case, unique in the sequence. |
| `layout` | `illustration` (default): a picture with optional text beside or beneath it. `text`: text alone on a toned page. |
| `image` | Illustration beats: required, an imported `Texture2D` under `res://assets/`. Text beats: not allowed. |
| `text` | Up to 2400 characters; plain text (never markup); blank lines make paragraphs. Required on text beats. Long text scrolls. |
| `speaker` | Optional attribution shown above the text (80 characters). |
| `caption` | Optional short description of the picture; also its accessible name. |
| `transition` | `dissolve` (default), `fade` (through black) or `cut`. Reduced motion always cuts. |
| `fit` | `contain` (default): the whole composition, letterboxed. `cover`: fills the frame and crops. |
| `focus` | With `cover`: `[x, y]` in 0..1, the point of the picture kept in view when cropped. |
| `tone` | Text beats: `night` (default, dark page) or `day` (paper page). |

Any other field (a timer, a branch, a sound, a script) is reported as unsupported rather than ignored. To validate: run the tests, or open the demonstration (problems in `content/interludes` are listed under **Try a broken sequence**). `tests/fixtures/interlude_missing_asset.json` shows the diagnostics for a missing picture, a text page without text, a duplicated beat, an unknown transition, a bad focus and an unsupported field.

**Artwork** is replaceable without code: change the path, or overwrite the file under the same neutral name. The placeholders are 1600 × 900 PNGs rendered from SVG sources (see `assets/interludes/README.md`). Pictures of any proportion work: `contain` preserves composition; use `cover` with `focus` only where cropping is acceptable.

## The host contract

`InterludeState` is the whole contract; a host holds one, built over the loaded sequences:

```gdscript
var loaded := InterludeLoader.load_directory("res://content/interludes")
var interludes := InterludeState.new(loaded.sequences)

interludes.request(&"interlude_demo_knock_at_night")   # "" or why it was refused
if host_is_at_a_boundary():
    interludes.begin_next(snapshot_of_view_and_research_context())
    player.open(interludes)
# player.finished(id, origin) → restore origin; then, for each
# interludes.pending_acknowledgements(): if interludes.acknowledge(id): apply the
# host's own consequence; save consequence and state in ONE write.
```

- **Start** is explicit: `request(id)` queues; `begin_next(origin)` starts at a boundary the host chooses. Nothing in the interlude system decides *when*.
- **Advance** (`advance`, `back`, `go_to`) never reaches a beat beyond the furthest read, and `back` respects `allow_back`, so unread narrative is never exposed, even by a damaged save (positions are clamped on load).
- **Finish** is accepted only at the last beat, or after a confirmed skip where `can_skip()`. A refused or repeated finish changes nothing.
- **Acknowledge** returns true exactly once per sequence, ever. The host applies consequences only then. Because completion and the pending acknowledgement are saved with the reading position, a restart between finishing and saving loses nothing (the reader is still on the last page) and a restart after it repeats nothing (the acknowledgement is already recorded, or still pending and applied once on load).
- **Persistence**: `to_dict()` / `InterludeState.from_dict()` (version 1). The demonstration writes it, with its own context and consequences, to an isolated file. The game's save codec is not involved yet.

Skip, where offered, asks first and says plainly that the sequence counts as read with the same outcome as turning every page; consequences are never skipped silently.

## Reading and input

- No timed reading: nothing advances on its own.
- **Next**: the button, a click or tap on the picture, Right, Space or Enter. If the text runs past the panel, Next first scrolls it (the button reads **More ▾**) and turns the page only once everything has been seen.
- **Back**: the button, Left or Backspace (hidden where `allow_back` is false).
- **Scroll**: wheel, dragged finger, Up, Down, Page Up, Page Down.
- **Skip**: the button or Escape, only where offered; Escape also cancels the question.
- Input during a transition completes it at once; it never turns two pages.
- `--reduced-motion` (or `InterludePlayer.reduced_motion_default`) makes every transition a cut.
- Layout: below the picture in ordinary landscape windows; beside it in short or very wide ones (e.g. 800 × 360); a text page centres a readable column of at most 820 px. The text panel sizes itself to its text and scrolls beyond a limit. The control is named for assistive technology from the sequence title, the picture from its caption.

## Integration notes (for Build 015 and later)

- **Who triggers.** Build 015's story occurrence lifecycle (#44/#51) owns *whether* and *when* something happens. When an occurrence wants an interlude it calls `request(id)`; the office starts it at its next boundary. Interludes add no scheduler, predicate or delay of their own.
- **Boundaries.** A suitable boundary is: no interlude showing, no visitor mid-conversation, no transition (turning, evening, fade) running, no modal action half-done (the demonstration's note stands in for these). Requests made at other times wait in the queue, which is saved.
- **Door and telephone.** A knock or a call that should be told as an interlude is still a door/telephone event of the office's own lifecycle; the interlude only presents it. The order is: the event becomes due → it requests its interlude → the interlude plays at the boundary → the finish acknowledgement lets the event apply its outcome (e.g. a letter put in the tray) exactly once.
- **Phase eligibility.** Day/night eligibility belongs to the predicate of whatever requests the interlude (Build 013's `phase`). The demonstration's host refuses the knock by day to show where that check lives: before `request`, not inside the sequence.
- **Persistence ownership.** The production save would carry `InterludeState.to_dict()` as one more section, with its own version, written in the same atomic save as the consequences it acknowledges. `origin` is the host's own snapshot (for the office: facing, open view, reader position); the interlude never interprets it.
- **Travel, time, environment art** (Builds 016, 013, lab 001) are untouched; a travel transition could be authored as an interlude and requested by the travel system.

## Limits of this build

No branching, no voice or music, no video, no per-beat effects, no localisation layer. The demonstration's consequences (a "letter" document, a margin note) are stand-ins owned by the demonstration host. Headless tests cover rules, layout geometry and real pointer/key/touch routing; screenshots were taken under a virtual display. Neither proves how it feels on a device: that needs a person.
