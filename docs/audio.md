# The Sound of Archivist — Audio System (Build 021)

> **Status:** Foundation and playable Audio Workshop (Build 021). Issue: Bibleberry/Archivist#58.
>
> **Build 029:** in the integrated game, one `AudioDirector` (in `WorldPresenter`) follows the world's context (day, evening, away, special event) and plays authored sound occurrences with their captions. The office's knock and telephone ring use the SFX bus, so the volume options and audio-off apply. See [integration.md](integration.md).
>
> **Creative boundary:** The developer will compose the game's soundtrack himself. This system establishes the underlying mixer, bus layout, data-driven cue/context architecture, and neutral engineering test fixtures—**not** a musical genre, instrumentation, or final soundtrack. Silence is a first-class authored choice.

## Pieces

| Piece | File | Role |
|---|---|---|
| Bus layout | `default_bus_layout.tres` | Declares shared Godot buses `Master`, `Music`, `Ambience`, `SFX` with safe non-clipping defaults. |
| Data model | `engine/audio_data.gd` | `AudioCatalog` (`Cue`, `Context`), shared bus constants, default volumes. Pure data, no scene/AudioServer dependency. |
| Manifest loader | `engine/audio_loader.gd` | `AudioLoader`: validates `content/audio/audio_manifest.json`, reports every schema/missing-asset problem, never returns a broken catalog. |
| State & commands | `engine/audio_state.gd` | `AudioState`: pure deterministic state machine & command planner (contexts, special-event overlays, cooldowns, polyphony, priority eviction, ducking, reload guard, suspend/resume, audio-off). |
| Director / mixer | `scenes/audio/audio_director.gd` | `AudioDirector`: reusable Godot `Node` executing `AudioState` commands over `AudioServer`, A/B crossfade decks, and a fixed bounded SFX voice pool (`12` total players, zero runaway nodes). |
| Content manifest | `content/audio/audio_manifest.json` | Data-driven cues and contexts referencing local placeholder fixtures and authored silence. |
| Placeholder fixtures | `assets/audio/` + `tools/generate_placeholder_audio.py` | 15 original, neutral, deterministically generated WAV fixtures (`assets/audio/README.md` holds provenance and replacement guide). |
| Playable workshop | `scenes/audio/audio_workshop.tscn`, `audio_workshop.gd` | Standalone demo UI exercising contexts, transitions, silence, special events, temporary bus sliders, overlap bursts, suspend/resume, reload guard, audio-off, and validation. |
| Production proof | `scenes/office/historian_office.gd` | Routes the existing synthesized visitor knock (`KnockSound`) through the `SFX` bus while preserving its accessible visual door cue. |
| Automated tests | `tests/audio_tests.gd` | Run by `tests/run_tests.gd`. |

No global gameplay event bus was added. `GameSession`, `SaveCodec`, `SaveStore`, and save versions are untouched.

## Shared Buses & Build 022 Settings Interface

Four shared buses are established in `default_bus_layout.tres` and guaranteed at runtime by `AudioDirector.ensure_shared_buses()`:

| Bus | Constant | Routes to | Safe default (linear) | Safe default (dB) |
|---|---|---|---:|---:|
| `Master` | `AudioCatalog.BUS_MASTER` | output | `1.00` | `0.0 dB` |
| `Music` | `AudioCatalog.BUS_MUSIC` | `Master` | `0.75` | `-2.5 dB` |
| `Ambience` | `AudioCatalog.BUS_AMBIENCE` | `Master` | `0.70` | `-3.1 dB` |
| `SFX` | `AudioCatalog.BUS_SFX` | `Master` | `0.85` | `-1.4 dB` |

Build 022 owns persistent application settings and the options UI. Demo sliders in `AudioWorkshop` are temporary and unpersisted. Build 022 applies saved preferences through `AudioDirector` (or `AudioState`):

```gdscript
director.set_bus_volume(AudioDirector.BUS_MUSIC, 0.65)
director.set_bus_muted(AudioDirector.BUS_MUSIC, false)

# Or in one batch call from loaded user preferences:
director.apply_mix_settings({
    "Master": {"volume": 1.0, "muted": false},
    "Music": {"volume": 0.75, "muted": false},
    "Ambience": {"volume": 0.70, "muted": false},
    "SFX": {"volume": 0.85, "muted": false},
})
```

Ducking and crossfades are applied on the `AudioStreamPlayer` decks rather than on `AudioServer` bus volumes, so user mix settings never fight with temporary ducking.

## Data-Driven Cues, Contexts & Authored Silence

`content/audio/audio_manifest.json` (`schema_version: 1`) separates creative audio choices from code:

- **Cues (`cue_…`):** `kind` (`music`, `ambience`, `sfx`, `event`), `bus` (`Music`, `Ambience`, `SFX`), `asset` (`res://assets/audio/…` or `null` for authored silence), `loop`, `duration_seconds`, `volume_db` (`-60..6`), `fade_in_seconds`, `fade_out_seconds`, `cooldown_seconds`, `max_polyphony` (`1..8`), `priority` (`0..100`), `duck_music_db` / `duck_ambience_db` (`-40..0`), `duck_hold_seconds`, `suppress_on_reload`, and `visual_cue` (accessible text equivalent for essential audible events).
- **Contexts (`ctx_…`):** `label`, `music_cue` (`null` = authored silence), `ambience_cue` (`null` = authored silence), `crossfade_seconds`, and `is_overlay` (`true` for temporary special events/interludes that push over the base context and return cleanly via `pop_special_event()`).

Intentional long quiet study is built in: `ctx_office_night` sets `"music_cue": null` (quiet night ambience only), and `ctx_office_quiet_study` sets both `"music_cue": null` and `"ambience_cue": null`.

## Integration Points & Avoiding Double Playback

Each sibling build remains the sole owner of its domain trigger and calls `AudioDirector` explicitly (no competing clock, scheduler, or global event bus):

| Sibling build | Integration point |
|---|---|
| **Build 013 (Day / Night)** | Call `director.set_context(&"ctx_office_day")`, `ctx_office_late_afternoon` (when `is_day_quiet()`), or `ctx_office_night` on phase changes. |
| **Build 015 (Story scheduling)** | Call `director.play_cue(&"cue_sfx_event_chime")` for salient happenings, or `push_special_event` / `pop_special_event` for special scenes. |
| **Build 016 (Travel)** | Call `director.set_context(&"ctx_alternate_place")` on arrival and return to the office context on return. |
| **Build 017 (Title / startup)** | Call `director.set_context(&"ctx_title")` on the title screen. |
| **Build 018 (Interludes)** | Call `director.push_special_event(&"ctx_special_event")` when an interlude opens and `director.pop_special_event()` when it finishes, restoring the exact prior office context. |
| **Build 019 (Telephone)** | Call `director.play_cue(&"cue_sfx_telephone_ring")` when an incoming call rings. |
| **Build 022 (Settings)** | Call `director.apply_mix_settings(...)` on startup and when the player adjusts volume/mute sliders. |

### Avoiding Double Playback of Door Knocks and Phone Rings

1. **Single ownership per event:** Only the arrival presentation (`HistorianOffice._on_knocked`) triggers a door knock, and only the telephone controller (Build 019) triggers a telephone ring. Interludes (Build 018) and story events (Build 015) must not trigger a second knock/ring when delegating to the office's door or telephone lifecycle.
2. **Engine-level guardrails:** Both `cue_sfx_visitor_knock` and `cue_sfx_telephone_ring` enforce `max_polyphony: 1` and a cooldown (`1.0 s` / `1.2 s`), so accidental duplicate calls within the same arrival or ring burst are deterministically rejected (`"cooldown"` or `"polyphony_cap"`).
3. **No surprise replay on reload:** Call `director.begin_reload_guard(1.0)` when restoring a saved session. Cues marked `"suppress_on_reload": true` (visitor knock, telephone ring, event chime) are suppressed during the reload window so loading a save never replays a surprise cue.
4. **Replacing `KnockSound` later:** Today `HistorianOffice` preserves its synthesized `KnockSound` routed to the `SFX` bus. When `HistorianOffice` adopts `AudioDirector` in a later integration build, replace `_knock_player.play()` with `audio_director.play_cue(&"cue_sfx_visitor_knock")` and remove `_knock_player` so there is never both a legacy player and a director cue playing together.

## Resource Usage & Safety

- **Fixed player pool:** `AudioDirector` allocates exactly **12** `AudioStreamPlayer` nodes (`2` Music A/B decks, `2` Ambience A/B decks, `8` SFX voices) and never spawns nodes dynamically, preventing runaway players.
- **Asset footprint:** All 15 neutral WAV fixtures total **1.61 MB** on disk (22,050 Hz, 16-bit mono PCM). Streams are loaded lazily into `_stream_cache` on first playback.
- **Audio-off & accessibility:** `director.set_audio_enabled(false)` stops all playback immediately while continuing to emit `visual_cue_triggered(cue_id, text)` for every salient cue.
- **Focus / suspend / resume:** `NOTIFICATION_APPLICATION_FOCUS_OUT` and `NOTIFICATION_APPLICATION_PAUSED` pause active players cleanly without losing playback position or re-triggering cues on resume.

## Asset Replacement & Validation

See [assets/audio/README.md](../assets/audio/README.md) for the complete source/rights manifest, recommended production formats (WAV for short SFX, OGG Vorbis for looping music/ambience, loudness targets), and drop-in replacement steps.

## Verification Scope

- **Automated headless tests (`--audio-driver Dummy`):** `tests/audio_tests.gd` (run via `tests/run_tests.gd`) verifies manifest schema & missing-asset diagnostics, deterministic `AudioState` transitions/silence/overlays/cooldowns/polyphony/priority/ducking/reload-guard/suspend/audio-off, live `AudioDirector` bus routing and fixed 12-player cap, `HistorianOffice` knock routing on `SFX` with visual cue intact, and `AudioWorkshop` UI controls at 1152×648 and 800×360.
- **Human listening acceptance:** Headless dummy-driver tests **cannot** prove audible fidelity, click-free crossfades, pleasant levels, or real-device behavior. Actual listening on BigMac (and target devices) remains human acceptance.
