# Placeholder Audio Fixtures (Build 021)

Original, neutral engineering fixtures generated for Archivist Build 021.
These files are **not** creative proposals for the game's soundtrack, genre,
or instrumentation. They exist solely to prove bus routing, seamless looping,
crossfading, ducking, overlap caps, and drop-in asset replacement.

No commercial recordings, third-party samples, or recreations of existing
compositions are included.

## Source & Rights Manifest

All files below were generated deterministically from Python standard-library
synthesis (`tools/generate_placeholder_audio.py`) specifically for the Archivist
repository and are distributed under the same terms as the repository's own
material.

| File | Category | Length | Loop | Purpose / Character |
|---|---|---:|:---:|---|
| `sfx/sfx_visitor_knock.wav` | SFX | 0.65 s | no | Three damped wooden knocks (file-based cue fixture) |
| `sfx/sfx_book_page_turn.wav` | SFX | 0.34 s | no | Filtered noise sweep (page turn placeholder) |
| `sfx/sfx_paper_handle.wav` | SFX | 0.24 s | no | Short crisp rustle (paper handling placeholder) |
| `sfx/sfx_door_latch.wav` | SFX | 0.42 s | no | Latch click + soft wooden thud |
| `sfx/sfx_drawer_slide.wav` | SFX | 0.52 s | no | Low wooden slide + stop bump |
| `sfx/sfx_telephone_ring.wav` | SFX | 1.10 s | no | Twin-bell mechanical cadence (non-musical ring) |
| `sfx/sfx_event_chime.wav` | SFX | 1.25 s | no | Single soft neutral tone for salient authored event |
| `ambience/amb_office_day.wav` | Ambience | 4.00 s | yes | Warm neutral room tone (daytime fixture) |
| `ambience/amb_office_afternoon.wav` | Ambience | 4.00 s | yes | Darker, quieter room tone (late afternoon fixture) |
| `ambience/amb_office_night.wav` | Ambience | 4.00 s | yes | Quiet night room tone + faint 1 Hz tick |
| `ambience/amb_alternate_place.wav` | Ambience | 4.00 s | yes | Distinct breezy filtered noise bed (alternate place) |
| `music/mus_test_title.wav` | Music signal | 4.00 s | yes | Neutral open-fifth test signal (A3 center) |
| `music/mus_test_day.wav` | Music signal | 4.00 s | yes | Neutral open-fifth test signal (C4 center) |
| `music/mus_test_afternoon.wav` | Music signal | 4.00 s | yes | Softer neutral test signal (G3 center) |
| `music/mus_test_special_event.wav` | Music signal | 4.00 s | yes | Distinct suspended test signal (D4 center) |

Format of all fixtures: 22,050 Hz, 16-bit signed PCM, mono WAV.

## Regenerating the Fixtures

```sh
python3 -I tools/generate_placeholder_audio.py
godot --headless --path . --import
```

## Replacing Assets with Final Recordings or Compositions

No code changes are required to replace any placeholder:

1. **In-place replacement (same path):** Overwrite any `.wav` file with your
   final `.wav` (or `.ogg` after updating the path in
   `content/audio/audio_manifest.json`), then run
   `godot --headless --path . --import` (or open the project in Godot).
2. **Adding or remapping cues:** Edit `content/audio/audio_manifest.json`.
   - Set `"asset": null` on a cue, or `"music_cue": null` / `"ambience_cue": null`
     on a context, to author intentional **silence**.
   - Adjust `"volume_db"`, `"fade_in_seconds"`, `"fade_out_seconds"`,
     `"cooldown_seconds"`, `"max_polyphony"`, `"duck_music_db"`, and
     `"visual_cue"` in JSON without touching GDScript.
3. **Recommended production formats:**
   - **Short SFX (< 3 s):** 44.1 kHz or 48 kHz 16-bit WAV (mono for point
     sources like knocks/drawers/phone; stereo if room-wide). Disable loop in
     Godot import settings.
   - **Music & Ambience loops:** OGG Vorbis (`.ogg`, quality ~0.6–0.7, 44.1 kHz
     or 48 kHz stereo) for compact size and streaming, or WAV for short
     seamless loops. Ensure zero-crossing or equal-power crossfaded loop
     boundaries. Note that `AudioDirector` enables looping on `AudioStreamWAV`
     (`LOOP_FORWARD`) and `AudioStreamOggVorbis` (`loop = true`) automatically
     when the manifest cue sets `"loop": true`.
   - **Loudness target:** Normalize music around −16 to −18 LUFS, ambience
     around −24 to −28 LUFS, and SFX peaks below −3 dBFS so the default bus
     mix stays quiet, unstrained, and clip-free.
4. **Validation:** Run `godot --headless --path . --script res://tests/run_tests.gd`
   (or click **Validate manifest** in `scenes/audio/audio_workshop.tscn`) to
   confirm every referenced asset exists and imports as an `AudioStream`.
