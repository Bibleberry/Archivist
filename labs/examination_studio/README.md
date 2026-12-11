# Production Laboratory 002 — The Examination Studio

A standalone Godot 4.7 project for trying out how Archivist presents things the player examines closely: coins, two-sided fragments, photographs with inscribed backs, handwritten letters and maps. It is not part of the game. It has no autoloads and no saves, and it holds no gameplay state. `labs/.gdignore` keeps the game project from importing or exporting anything here, so the game's startup, saves and export are unchanged.

Everything shown is **original synthetic test material** drawn by `tools/make_specimens.gd`: SVG primitives plus a single-stroke alphabet made for the lab (`lab/stroke_font.gd`). There are no fonts, photographs or third-party images. The one exception is the substitution example, which reuses the game's own placeholder art. Nothing makes a historical claim.

See [docs/evaluation.md](docs/evaluation.md) for results, limitations and the integration recommendation, and [docs/asset_spec.md](docs/asset_spec.md) for the asset specification.

## Commands

All of these are run from the repository root. Godot 4.7.2 stable is required.

First launch only, to import the textures:

```bash
godot --headless --path labs/examination_studio --import
```

Run the studio:

```bash
godot --path labs/examination_studio
```

Options go after `--`, for example `godot --path labs/examination_studio -- --treatment=darkfield --diagnostics`:

| Option | Effect |
|---|---|
| `--treatment=museum\|desk\|lighttable\|darkfield` | starting treatment |
| `--diagnostics` | show the texture, memory and resolution figures |
| `--compare` | start in comparison |
| `--layout=compact\|wide` | force a layout (default: automatic) |
| `--budget-mb=N` | texture cache budget (default 192) |
| `--specimens=res://dir` | another specimen folder |
| `--tour=DIR` | take a scripted screenshot walk-through into DIR, then quit |

Tests: 183 headless checks, plus 15 pixel-integrity checks that need a display:

```bash
godot --headless --path labs/examination_studio --script res://tests/run_tests.gd
```

```bash
xvfb-run -a -s "-screen 0 1800x1000x24" godot --path labs/examination_studio --rendering-driver opengl3 --script res://tests/run_tests.gd
```

Validate the specimens against the asset specification:

```bash
godot --headless --path labs/examination_studio --script res://tools/validate_specimens.gd
```

Regenerate the test material, then run the import command again:

```bash
godot --headless --path labs/examination_studio --script res://tools/make_specimens.gd
```

## Using it

- **Choosing an object:** pick from the list on the left, or from the menu in a compact layout. The face buttons (**Front**/**Back**, **Letter**/**Outside**, **Map**/**Index**) turn the object over, and each face keeps its own frame.
- **Treatments:** the menu at the top switches the surround, lamp, shadow and panel colours. The object's pixels are never touched. The options are **Museum neutral**, **Examination desk**, **Light table** and **Dark field**.
- **Looking closely:** **−**, **Fit** and **+** zoom out, fit the face and zoom in. **Restore** returns to where you were before Fit, or before jumping to a line of text. **Turn ↻** rotates the face a quarter turn. You can also tap or click to zoom in at a point, drag to pan, use the mouse wheel, or pinch with two fingers. Zoom stops at 2 screen pixels per image pixel.
- **Magnifier:** shows real image pixels. With a mouse it follows the pointer. On touch or mouse, press and drag to move it; the object stays where it is.
- **Raking light:** only available on faces that have an authored relief map (the coin, and the front of the fragment). The slider sets the light's direction. It reveals worn letters that flat light hardly shows.
- **Notes:** the description, then the writing on the current face, with **A−**/**A+** to change the text size. Pressing a line zooms to where it is written. Fine or worn writing is listed only after you have looked at it closely enough to read it. **Text areas** outlines the writing you have read. In compact layouts the notes open as a drawer with **Text**.
- **Compare:** shows two sources side by side, each with its own **Change**, faces, frames and tools. The same source can be shown twice. **F6** switches the active side. In a compact layout, **Both sides**/**Left only**/**Right only** chooses what is shown. **Close comparison** (or Escape) goes back to the single view exactly as you left it.
- **Diagnostics:** **Atmospheric filter** is a sepia-and-soften look applied over the object, to show what such a filter costs; it is not meant for evidence. **Show texels** and **Allow over-zoom** let you compare real resolution with interpolation. **Diagnostics** shows the figures.

Keyboard, when the object has focus or its pane is active: arrow keys pan (or move the magnifier), `+` `−` `0` zoom, `R` restores, `T` turns, `M` toggles the magnifier, `L` toggles raking light, PageUp/PageDown change face, F6 switches side, and Escape closes.
