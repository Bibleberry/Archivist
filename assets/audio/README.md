# Audio placeholders

Engineering fixtures for the audio system (Build 021, issue #58). They make each cue distinguishable while listening and prove the system works; they are **not** proposals for Archivist's music or sound design, and carry no genre, instrumentation or composition. The "music" files are plain sustained test tones; the "ambience" files are filtered noise.

| File | What it is | Used by cue |
|---|---|---|
| `placeholder/page_turn.wav` | noise brush and slap | `sfx_page_turn` |
| `placeholder/drawer.wav` | low friction rumble and stop | `sfx_drawer` |
| `placeholder/door.wav` | square-wave creak and thud | `sfx_door` |
| `placeholder/paper.wav` | high-passed noise rustles | `sfx_paper` |
| `placeholder/telephone_ring.wav` | two struck-tone bursts | `sfx_telephone_ring` |
| `placeholder/event_chime.wav` | three rising sine tones | `event_demo_marker` |
| `placeholder/music_test_{title,day,late,night,elsewhere,event}.wav` | 6 s seamless loops of 2–3 sustained sine tones with a slow pulse | `music_test_*` |
| `placeholder/ambience_test_{room,outdoors}.wav` | 6 s seamless loops of filtered noise | `ambience_test_*` |
| *(no file)* `synth:knock` | the existing visitor knock (`scenes/office/knock_sound.gd`), unchanged | `sfx_knock` |

**Provenance and rights.** Every file is synthesized by code in this repository (`scenes/audio/synth_sounds.gd`), deterministically (fixed seeds), from sine waves and seeded noise. No recording, sample, sound library, third-party asset or existing composition is involved. They are distributed under the same terms as the rest of the project's own material. Regenerate with

```sh
godot --headless --path . --script res://tools/render_audio_placeholders.gd
godot --headless --path . --import
```

Format: 16-bit mono PCM WAV (22 050 Hz effects, 16 000 Hz loops), imported with Godot's default QOA compression; loops have *Loop Mode: Forward* in their `.import` file. Together about 1.9 MB.

## Replacing a sound

1. **Same name:** overwrite the file (e.g. `placeholder/door.wav`) and run `godot --headless --path . --import`. No other change.
2. **New file (preferred for authored work):** put it anywhere under `assets/audio/` with a neutral name (e.g. `assets/audio/sfx/door_close_01.ogg`), point the cue's `source` at it in `content/audio/audio.json`, run `--import`, then the tests. Delete the placeholder when nothing uses it.
3. Record the file's author, licence and source in a table here, as above. Only material the project may redistribute belongs in the repository.

Recommendations:

- **Music and ambience:** Ogg Vorbis (`.ogg`), 44.1 or 48 kHz, stereo where it matters, about q5 (≈160 kbps) for music and q3 for ambience. Loops must be cut sample-accurately at the loop point with no fade at either end; the director sets looping itself for Ogg/MP3 (`"loop": true` is the default for music and ambience). For WAV loops, set *Loop Mode: Forward* in the Import dock.
- **Effects:** WAV (16-bit, 44.1 kHz, mono unless the stereo image matters), trimmed tight at the start so they land on the action, peaks no higher than about −3 dBFS. Keep them short; long effects tie up a voice.
- **Levels:** master the files to a consistent loudness and use `volume_db` in the catalog for mix balance, not the files.
- **Names** stay neutral: a file name must not reveal story information.
