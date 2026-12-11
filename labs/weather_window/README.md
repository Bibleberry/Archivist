# Production Laboratory — Build 027, A World Beyond the Window

> **Build 029:** authored weather is integrated into the game (`engine/weather/`, shown in the office window and at places, never over evidence; schema §14). The lab remains as a visual workbench. See the game's [docs/integration.md](../../docs/integration.md).

A standalone Godot 4.7 project for trying out weather, atmosphere and subtle environmental movement in Archivist's fixed-perspective views, without locomotion or gameplay pressure. It is not part of the game: it has no autoloads, no saves and no gameplay state, and `labs/.gdignore` keeps the game project from importing or exporting anything here. Issue: Bibleberry/Archivist#64.

Two fixed views share one weather: an **interior** study with an arched window, and the **exterior** courtyard that window looks onto. The conditions are clear, still (authored stillness), overcast, light rain, heavy rain, wind-driven rain and mist. The hour (day, twilight or night) is supplied separately, standing in for the game's phase host, and the two never affect each other.

Everything shown is **original synthetic test material**, drawn procedurally by the lab's own code (`lab/court_painter.gd`, `lab/weather_view.gd`, `tools/make_assets.gd`). There are no fonts beyond Godot's default, no photographs and no third-party images. Nothing shows a real or production place.

- [docs/integration.md](docs/integration.md): the API, authoring profiles, which elements need painted art and which are runtime effects, and how this fits the game.
- [docs/evaluation.md](docs/evaluation.md): results, measurements, comparative screenshots and their limits.

## Commands

Run these from the repository root. You need Godot 4.7.2 stable.

Import the textures (first launch only):

```bash
godot --headless --path labs/weather_window --import
```

Run the workshop:

```bash
godot --path labs/weather_window
```

Options go after `--`, for example `godot --path labs/weather_window -- --weather=heavy_rain --phase=night`:

| Option | Effect |
|---|---|
| `--weather=clear\|still\|overcast\|light_rain\|heavy_rain\|wind_rain\|mist` | starting weather |
| `--phase=day\|twilight\|night` | starting hour (the host's phase) |
| `--view=interior\|exterior\|both` | which perspective is shown |
| `--motion=full\|reduced\|off` | decorative motion: full, reduced (still), or no effects |
| `--plates` | use the authored replacement plates where a profile has them |
| `--diagnostics` | frame time, texture memory, draw calls, profile and asset report |
| `--interior=res://…json`, `--exterior=res://…json` | another view profile |
| `--tour=DIR` | write a scripted screenshot walk-through to DIR, then quit (needs a display) |

Tests: 213 headless checks, plus 4 pixel checks that need a display:

```bash
godot --headless --path labs/weather_window --script res://tests/run_tests.gd
```

```bash
xvfb-run -a -s "-screen 0 1400x900x24" godot --path labs/weather_window --rendering-driver opengl3 --script res://tests/run_tests.gd
```

To measure frame cost per configuration:

```bash
xvfb-run -a -s "-screen 0 1400x900x24" godot --path labs/weather_window --rendering-driver opengl3 --script res://tools/measure.gd
```

To regenerate the window mask and the plates (the plates need a display), then run the import command again:

```bash
xvfb-run -a -s "-screen 0 1400x900x24" godot --path labs/weather_window --rendering-driver opengl3 --script res://tools/make_assets.gd
```

## Using it

- **Weather** stands in for a story host choosing a condition. Changes take about 4 seconds and blend smoothly, even when one change interrupts another.
- **Hour (host)** stands in for the game's phase. It changes the light, never the weather.
- **View** shows the interior, the exterior, or both side by side. The views stack when the window is taller than it is wide.
- **Motion:** *Full* animates rain, clouds, the tree, drops running down the glass and puddle rings. *Reduced* shows the same weather still: a fixed rain pattern, no movement, and changes shortened to a 1-second fade. *Off* removes every decorative layer. In all three modes the condition stays legible, through the sky's tone, wet ground, dimmer daylight and the status line, which always states it in words.
- **Authored plates** swaps the layered sky and courtyard for a painted replacement image under overcast and rain, so you can compare the two approaches. The rain still falls as a runtime layer.
- **Hotspots** (Letter, Window, Door, Notice) open a reading panel. The panel sits above both views, so no weather can cover it.
- **Diagnostics** shows the figures and each profile's asset report, including anything missing and the fallback used.
- The bottom line shows the **ambience request** the audio host would receive. The lab itself plays no sound.

## A short acceptance path (spoiler-free; about five minutes)

1. Launch the workshop. You see both views, clear, by day.
2. Choose **Heavy Rain**. Within a few seconds rain falls in the courtyard and beyond the window, and drops gather on the glass. No rain appears on the wall, on the frame or mullions, or on the sill.
3. Switch **Hour** through Twilight and Night. The light changes and the rain stays. Switch **Weather** to Mist and back. The hour stays.
4. Press **Letter**, then **Notice**. The reading panel is crisp and untouched by the rain. Close it.
5. Set **Motion** to Reduced: nothing moves, but the rain is still shown. Then Off: no effects, and the status line still says *Heavy rain*.
6. Tick **Authored plates** in heavy rain and compare it with the layered look. Then choose Mist: it has no plate, so it falls back to layered effects. Tick **Diagnostics** to see why.
7. Choose **Still**: everything settles, and the ambience request is *silence*.
8. Resize the window to a narrow landscape shape and to a tall one. Both views stay whole and every hotspot can still be pressed.
