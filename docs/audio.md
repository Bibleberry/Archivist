# Archivist — Audio system (Build 021, issue #58)

The system through which the game's music, ambience and sounds will be realised. It decides no genre, instrumentation or soundtrack: every sound shipped with it is an engineering placeholder (`assets/audio/README.md`). Silence is an authored choice, and the production office is authored silent for now.

## Pieces

| Piece | Where | Role |
|---|---|---|
| `AudioCatalog` | `engine/audio_catalog.gd` | Loads and validates `content/audio/audio.json`: cues and contexts. Plays nothing. |
| `AudioMix` | `engine/audio_mix.gd` | Deterministic decisions, no audio: current context and special-event overlays, whether a one-shot may start (cooldown, voices, pool, priority), ducking, suspension, bus levels. Time is passed in. |
| `AudioDirector` | `scenes/audio/audio_director.gd` | A `Node` that makes Godot's `AudioStreamPlayer`s follow the mix: two players per continuous layer (crossfades), a fixed pool of six effect players. |
| `SynthSounds` | `scenes/audio/synth_sounds.gd` | Placeholder sounds made in code (`synth:<name>` sources); the knock is the existing `KnockSound`, unchanged. |
| Audio workshop | `scenes/audio/audio_workshop.tscn` | Explicit demo controls (below). Not part of the game. |

Nothing here is saved and nothing is a global singleton or event bus: a host (the office now; later the title screen, interludes, travel) owns a director as a child and calls it.

## Buses

`Master`, `Music`, `Ambience`, `SFX` (effects and authored events). `AudioDirector.ensure_buses()` creates any the project's bus layout lacks (idempotent), each sending to `Master`; all start at full level, unmuted.

**Interface for Build 022 (settings).** Persistent preferences and the options UI belong to 022. It needs only:

```gdscript
AudioDirector.apply_bus_volume(&"Music", 0.6)   # linear 0..1; 0 is silence (-80 dB)
AudioDirector.apply_bus_mute(&"SFX", true)
# or, through a director (keeps its mix in step):
director.set_bus_volume(&"Ambience", 0.4); director.set_bus_mute(&"Master", false)
```

Both are static-safe, need no director and return `false` for an unknown bus. `--mute-audio` (after `--`) starts with `Master` muted; with Godot's own `--audio-driver Dummy` nothing reaches a device and everything still runs.

## Catalog (`content/audio/audio.json`, schema_version 1)

```json
{"schema_version": 1,
 "cues": [{"id": "sfx_door", "kind": "sfx", "source": "res://assets/audio/placeholder/door.wav",
           "volume_db": -5, "cooldown": 0.5, "max_voices": 1, "priority": 3, "duck_db": 0, "caption": ""}],
 "contexts": [{"id": "office_night", "music": "", "ambience": "", "fade": 4.0, "description": "..."}]}
```

- **Cue** `id` (lowercase, digits, `_`), `kind` `music | ambience | sfx | event`, `source` `res://…​.wav|.ogg|.mp3` or `synth:<name>`. Optional: `volume_db` (−60..12), `loop` (default true for music and ambience, false otherwise), `cooldown` seconds (a repeat sooner is refused), `max_voices` (copies sounding at once, default 1), `priority` (higher may take the voice of a lower one when all six are busy), `duck_db` (≤ 0; effects and events only: music and ambience are lowered this much while it sounds), `caption` (visual equivalent; see Accessibility).
- **Context** `id`, `music` and `ambience` (cue ids; `""` = authored silence; both required, so silence is always deliberate), optional `fade` (crossfade seconds into it, 0..30) and `description`.
- **Validation.** Errors (the file is refused and the host is silent): bad JSON or schema version, bad id, duplicate, unknown kind, non-`res://` path or wrong extension, ducking music, a context naming a missing cue or a cue of the wrong kind, a context without both layers. Warnings (the rest plays; that cue is silent): a missing asset file, an unknown `synth:` name. The office prints both and never stops.

## Behaviour

- **Contexts.** `set_context(id)` sets where and when; asking again for the current one changes nothing (music never restarts). Changing context crossfades each layer over the new context's `fade`: the outgoing player fades to silence and stops, the incoming one fades in; a layer whose cue is unchanged (e.g. room tone from day into night) carries on untouched. At most two players per layer, however fast contexts change. Silence fades out too.
- **Special events.** `push_context(id)` lays a context over the current one; `pop_context(id)` returns to whatever it was laid over — including a base context changed meanwhile. Overlays are bounded (4).
- **One-shots.** `play_cue(id) -> bool`. Refusals (`last_refusal`): `unknown`, `not_one_shot`, `unavailable` (missing sound), `suspended`, `cooldown`, `too_many_voices`, `no_free_voice`. Nothing is ever queued for later, so a flood of requests stays within six voices and twelve players in all, and a reload replays nothing: the mix is not saved, and only the context's loops return.
- **Ducking.** While a cue with `duck_db` sounds, music and ambience are lowered by the deepest duck in effect, easing over 0.25 s, and come back when it ends. Bus levels (the player's settings) are never touched by ducking.
- **Suspend / resume.** On `NOTIFICATION_APPLICATION_PAUSED/RESUMED` (mobile backgrounding) every player holds where it is and continues on resume; one-shots requested meanwhile are refused (but still captioned), and a context change meanwhile starts its music paused. On the desktop, losing focus keeps sounding unless `suspend_on_focus_loss` is set. `suspend()`, `resume()`, `stop_all()` and `restore_context()` are public.
- **Accessibility.** `cue_shown(cue_id, caption)` is emitted for a captioned cue when it plays, and also when it would have played but is missing, suspended or muted — so an essential sound always has a visible equivalent. Repeats refused as too soon are not shown again. The knock carries no caption because the door already shows it (badge and pulse).

Measured (headless, dummy driver): a director adds 12 nodes; loading every placeholder and flooding 50 rounds of every cue added about 0.6 MB of static memory. The placeholder files total about 1.9 MB on disk.

## Production proof: the office

`HistorianOffice` owns an `AudioDirector` (`office.audio`) loaded from the catalog.

- Its context follows the room's light, every render: `office_day`, `office_late_afternoon`, `office_night` (`AUDIO_CONTEXT_FOR_LOOK`). All three are authored silence today, so the office sounds exactly as before; giving a context music is a catalog change only.
- The visitor's knock is the cue `sfx_knock` (the same synthesized `KnockSound` at the same −4 dB), now through the `SFX` bus and the director's pool. `door.knock()` (badge pulse) is unchanged and does not depend on audio.
- No other production interaction has been given a sound: that awaits creative review.

## Integration points for other builds

| Build | Hook |
|---|---|
| 017 title/startup | The title scene owns a director (or is handed the office's) and calls `set_context(&"title")` with a cue of its own. `workshop_title` shows the shape. |
| 018 interludes | `push_context(interlude)` on entry, `pop_context(interlude)` on exit; returns to the office's context as it then is. |
| 019 phone conversation | Play the ring through `play_cue(&"sfx_telephone_ring")` only, from the one place that decides the phone rings. Its 3 s cooldown and single voice mean a doubled call (two signals, touch + emulated mouse) is heard once. Do not also play a ring from the telephone object. |
| 015 story scheduling | Significant happenings call `play_cue(&"event_…")` *when presented*, never on load; the session's applied-events record, not the audio, guarantees once-only. |
| 016 travel | `set_context(place)`; the `workshop_elsewhere` context shows a place with its own music and ambience. |
| 013 phase | Already wired: the office maps its light to a context. |
| 022 settings | The bus interface above. |

Avoid double playback: a door knock belongs to the office's `_on_knocked` alone; any later door *sound* (opening for a visitor) must be a different cue so the two are not confused, and must not be played from both the door object and the office.

## Audio workshop

```sh
godot --path . res://scenes/audio/audio_workshop.tscn
```

Context buttons (silence, title, office day/late/night, quiet study, elsewhere), **Day → late → night** (6 s steps), **Begin/Return from special event**, one button per effect and event, **Page turn ×5 at once** (cooldown), **Everything at once** (pool and priority), a level slider and mute for each bus, **Suspend / Resume / Stop all / Restore context**, a live status line (context, cues, players playing, voices, duck, last refusal) and a caption log.

## Tests

`tests/audio_tests.gd`, part of `tests/run_tests.gd`: catalog validation (missing assets, every diagnostic), the mix (contexts, overlays, cooldown, voices, priority, ducking, suspension, levels), the director with real players (bus routing, crossfades with at most two players, silence, special-event return, flooding, captions, suspend/resume, missing sounds, empty catalog, start muted) and the office (knock through `SFX` with the door pulse, context following day and night, nothing replayed on reload). They run headless on the dummy driver and check state and player commands only; **they say nothing about how anything sounds.**
