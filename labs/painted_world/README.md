# Production Laboratory 001 — The Painted World

A standalone Godot 4.7.2 / typed GDScript experiment ([issue #45](https://github.com/Bibleberry/Archivist/issues/45)): how independently authored background plates, props, a character and lighting can become one interactive painted room seen from fixed viewpoints. It is a laboratory, not a game feature. It doesn't touch the game's autoloads, saves, startup, Build 013's day/night phase or Build 014's layout. Its view, lighting and visitor controls are laboratory inputs only, and nothing is saved.

All art here is synthetic and procedural (`tools/make_placeholders.py`, drawn from rectangles and polygons with coarse "brush" strokes). It is meant to test the mechanics, not to propose a look.

![Seated view, day, visitor seated](docs/screens/01_seated_day_visitor.png)

## Run and test

Every path is relative to the repository root. The lab is its own Godot project. `labs/.gdignore` keeps the game project from importing it.

```bash
godot --headless --path labs/painted_world --import
```

```bash
godot --path labs/painted_world
```

```bash
godot --headless --path labs/painted_world --script res://tests/lab_tests.gd
```

```bash
godot --headless --path labs/painted_world --script res://tools/validate.gd
```

```bash
godot --headless --path labs/painted_world --script res://tools/measure.gd
```

- Run `--import` once after cloning. It registers the lab's script classes. The art itself is never imported (see below).
- The lab is the default scene. Its toolbar controls the view (Seated / Door), the light (Day / Twilight / Night) and the treatment (A Plates / B Composite / A|B side by side). It also brings the visitor in or sends them out, turns on the overlays (safe rect, anchors, hit regions, layer order) and applies the swap demo, Reload and the validation Report.
- In the room, click or tap the door, drawer, lamp, book, letter, inkwell or the seated visitor (which opens their portrait).
- Command-line options go after `--`: `--view=door`, `--condition=night`, `--treatment=plates|composite|compare`, `--visitor=outside|doorway|threshold|chair`, `--lamp=on`, `--open=desk`, `--overlays`, `--overrides=res://room/swap_example.json` and `--screenshot=user://x.png` (renders, saves and quits; needs a real renderer).
- `lab_tests.gd` exits 0 when everything passes. It makes 77 checks: the contract, the validator on ten kinds of mistake, mouse and touch pushed through the window, alpha-aware and occlusion-aware input, overlap, the visitor going in and out, both lighting treatments, the evidence legibility floor, state shared across views, the swap and the comparison mode. `validate.gd` exits 1 on any contract error.

## The asset contract (`room/room.json`)

There is one JSON file per room. There is no editor tooling: an artist or integrator edits the file and runs the validator.

| Concept | Convention |
|---|---|
| Coordinates | Canvas pixels of a 1920×1080 reference canvas, origin at top-left, y pointing down. Every view uses the same canvas. Art is authored at 1:1 on it. |
| `safe_rect` | `[240, 30, 1440, 990]`. Interactive art must stay inside it. The width is the 4:3 crop of 16:9. The validator warns when interactive art reaches outside it. |
| `conditions` | `day`, `twilight` and `night`. Every table keyed by condition must have all three. |
| `objects` | Logical things shared by all views: `states` (the first one is the initial state) and an `action` (`toggle`, `toggle_and_read`, `read`, `inspect` or `none`). State lives here, not in a view, so a lamp lit at the desk is lit from the door. |
| `views.<id>.plates` | One full-canvas opaque plate per condition, plus optional state-specific plates such as `night+lamp_off`. |
| `views.<id>.layers` | Each layer has an `id`, a `z` (unique within the view; plates are 0), an `object`, a `role` (`prop` or `occluder`), `hit` (`alpha`, `bounds` or `none`) and `light` (`room`, `evidence` or `self_lit`). It has one of three sources: `file` + `size` + `position` (top-left on the canvas); `variants` keyed by object state, each with its own file, size and position; or `cutout`, a mask whose opaque pixels are redrawn **from the current plate** (this is how a door frame in front of a figure stays painted and lit consistently). |
| `occludes` | The slots that this layer must hide. The validator checks that the layer's z is above each slot's z. |
| `views.<id>.slots` | Character positions: `anchor` (canvas point), `scale` and `z`. `null` means off-picture in this view, and needs a note in `slot_notes`. |
| `characters.<id>` | Poses with `file`, `size` and `pivot` (the pixel that goes on the slot's anchor: feet for standing, seat for seated). Also a `portrait`, a `route` of slot names and `rest_pose` per slot. |
| `views.<id>.masks` | Light masks for treatment B: `file`, `size`, `position`, `scale` (a mask may be quarter resolution), `blend` (`add` or `mix`), `strength` per condition, and an optional `requires: "lamp:on"`. |

The validator checks for files that exist and can be read, pixel size against the declared size, a plate for every condition, a variant for every object state, unique ids and z values, z order against `occludes`, slot anchors on the canvas, a declaration (possibly `null`) for every route slot in every view, pivots inside their image, every interactive object having a hit region somewhere, mask `requires` naming a real state, and interactive art inside the safe rect. Each problem is reported with the asset's key and, where it applies, both sizes.

Hit testing is shape-aware and respects occlusion. It goes front to back through the drawn layers and the visitor and uses each image's alpha (threshold 0.5, a `BitMap` per image). The first opaque pixel wins. If that pixel belongs to an inert layer (the desk, the chair arms or the door frame), the press goes nowhere, so the desk hides the seated visitor's legs from input as well as from sight. A transparent corner of the letter passes the press through to the book underneath. Mouse uses the exact point. A touch that hits nothing tries again up to 18 canvas px away. Both end in the same `activate()`.

## Swapping in new art (no code change)

The art is read from disk at run time (`Image.load_from_file`), not imported (`art/.gdignore`). That makes a swap a file operation plus **Reload**.

**Try supplied art without touching anything else (replacement manifest):**

1. Put the new PNG anywhere under `labs/painted_world/`, for example `art/alternates/`.
2. Write a manifest like `room/swap_example.json`: `{"replace": {"seated/layer/lamp/off": "art/alternates/lamp_off_brass.png", "seated/plate/day": "..."}}`. The keys are `<view>/plate/<condition>`, `<view>/layer/<id>[/<variant>]`, `<view>/mask/<id>` and `character/<id>/<pose|portrait>`.
3. Validate it with `godot --headless --path labs/painted_world --script res://tools/validate.gd -- --overrides=res://room/swap_example.json`.
4. See it with `godot --path labs/painted_world -- --overrides=res://room/swap_example.json`, or press **Swap demo** in the running lab, which toggles that manifest.

**Replace in place:** overwrite the PNG at the path `room.json` names, at the same pixel size, then press **Reload** (or restart). If the new art has a different size or framing, change `size`/`position` (and `pivot` for a character) in `room.json` and validate.

To see the diagnostics, run the validator with `--overrides=res://room/swap_broken_example.json`. It reports a lamp at 180×300 where 200×280 was declared, and a missing file. The lab still starts with a broken contract and shows the report instead of a room.

![The supplied swap applied: brass lamp, green-walled day plate](docs/screens/06_swap_applied.png)

## Lighting: two treatments compared

![Night, lamp lit: A replacement plates (left) and B tint + masks (right)](docs/screens/02_night_compare_lamp_on.png)

| | A — replacement painted plates | B — one day plate + tint + light masks |
|---|---|---|
| How | The artist paints the whole plate again for each condition. Plates crossfade (0.6 s), and so do the occluders cut from them. Props, which are not in the plate, get a mild authored `prop_tint`. | The day plate and everything drawn from it are multiplied by `composite_tint`. Additive masks add the window's light and the lamp's pool, faded per condition and gated by object state. |
| Quality | The best result by far. Light belongs to the painting: the night sky has a moon, the floor patch moves and colours shift where the artist chose. | It reads as a darkened day painting. The day sky stays blue at night (screenshot B). A multiply can't invent new light colour or remove painted sunlight, and an additive mask brightens but doesn't repaint. |
| Light sources | Each reachable combination needs its own plate. The lamp off at night needed a fourth plate (`night+lamp_off`). Two independent sources at night would mean four night plates: the combinations multiply. | Sources combine freely: a lamp is one mask with `requires: "lamp:on"`. |
| Memory | Measured, seated view: 14.2 MB resident plus 7.9 MB during a fade (RGBA8). Every plate is 7.9 MB uncompressed. | 16.6 MB (one plate plus masks; a mask at quarter resolution costs 0.5 MB). |
| Art required | 3 to 4 plates per view, painted in register (same drawing, only the light changes). | 1 plate per view plus greyscale masks. The masks are fast to paint. |

Both treatments share the same evidence rule. Layers marked `light: "evidence"` (the letter, the book) are never tinted below `evidence_floor` (0.88 per channel) in any treatment or condition, and the reading and portrait panels sit in the UI above the room, outside all lighting. Nothing darkens the scene globally (no `CanvasModulate`). The visitor has their own `character_tint` per condition, warmed when the lamp is lit. That is an authored colour, not computed light.

Neither treatment is a generic relighting shader. A painted plate has no normals or depth, so any attempt to relight it would be guesswork laid over the painting.

## Viewpoints, characters and occlusion

- **Seated:** the desk, the visitor's chair, the window and the door. **Door:** standing, facing the door, with the desk corner, the same lamp (its own side-view art) and the same chair seen side-on.
- Placement across views is logical, not geometric. Each view lists its own art for a shared object, and the object's state drives every view. The lab doesn't reconstruct 3D. It declares per view where each route slot is, or that it is off-picture (`null` with a note).
- The visitor's arrival: the door opens, and the visitor walks along `outside → doorway → threshold → chair` and sits (a pose swap at the chair). Then the door closes. Leaving reverses this. Between slots the anchor and scale interpolate, and z takes the nearer slot's value. In the seated view the order is plate 0, visitor outside 8, door leaf 10, visitor in the doorway 12, door frame cut from the plate 20, visitor over the threshold 25, chair back 30, seated visitor 32, chair arms 34, desk 40, then props 41 to 46. With the door closed the leaf hides the visitor. In the doorway the frame overlaps their hat and shoulders. Seated, the arms and the desk cover their body.
- From the door view a seated visitor is off-picture, because no side-on seated pose is supplied. This is declared in `slot_notes`, not hidden.
- The portrait is a fading overlay over the unchanged view (press the seated visitor's face).

![Arrival through the doorway (seated view, twilight)](docs/screens/03_doorway_arrival_twilight.png) ![Door view, night, lamp lit](docs/screens/04_door_view_doorway.png)

![Diagnostics: safe rect, anchors, alpha hit outlines, layer order](docs/screens/05_diagnostics.png)

## Measurements

These are measured in this cloud container (Godot 4.7.2.stable.official, Linux, Compatibility renderer on Mesa llvmpipe software GL under Xvfb). They are not figures from a device.

| What | Result | Kind |
|---|---|---|
| All lab art | 35 files, 1.3 MB PNG on disk (flat synthetic art compresses well; real paintings will be far larger), 79.5 MB as RGBA8, of which 63.3 MB is plates | Measured (file arithmetic) |
| One 1920×1080 plate | 7.9 MB RGBA8. About 1.0 MB with ETC2 RGB or DXT1, or 2 MB with ASTC 4x4 | RGBA8 measured; compressed sizes are estimates |
| Resident per view | A: seated 14.2, door 13.5 MB. B: seated 16.6, door 14.6 MB (RGBA8, every prop variant built) | Arithmetic from the real files |
| Renderer texture counter, after visiting all conditions | A 63.6 MB · B 42.5 MB · A\|B side by side 78.4 MB | Measured (`RENDER_TEXTURE_MEM_USED`, llvmpipe) |
| Loading, decoding and validating all 35 images | 203 ms | Measured (CPU, this container) |
| Alpha hit bitmaps | 0.5 MB in total | Arithmetic |
| Frame time while switching the light every frame | 26 to 32 ms | Measured on software GL. Says nothing about a GPU. |

The lab caches every texture it has shown. That explains A's 63.6 MB: all plates of a view stay resident after visiting each condition. A production build should keep only the current plate and the one fading out, which is 2 × 7.9 MB uncompressed per view. That is significant on mobile: VRAM compression (an import step) or plates at 0.75× scale would be needed. Run `tools/measure.gd` without `--headless` to get the renderer figures.

Scaling: the room is drawn in a SubViewport at the 1920×1080 canvas (`size_2d_override`), letterboxed at 16:9 by an `AspectRatioContainer`. On wider phones the sides are bars. Plates would need painted bleed beyond 1920 to fill them, which is cheap to request now and expensive to add later. Toolbar buttons are 44 px tall for touch. The Compatibility renderer ran everything here: a shader for the cutout, additive `CanvasItemMaterial`s and SubViewports. Graphical verification used a virtual display only. **Nothing was run on a phone, a tablet or a GPU-backed desktop.**

## Findings

**The most promising workflow is a hybrid.** Use painted replacement plates (A) for the ambient conditions, because only the artist can make night look like night. Keep switchable light sources (the lamp) out of the plate, as compositing masks (B) over the plate for that condition. That avoids the combinations of plates multiplying: three plates per view plus one mask per source, instead of 3 × 2ⁿ plates. The lab supports both halves now. The mix is the recommended next step: let a mask's `requires` apply on top of treatment A, and stop painting the lamp into the night plate.

The other mechanisms worked well enough to recommend:

- **Occluders cut from the plate (`cutout`):** the frame in front of a figure always matches the plate under the current light, with no second painting.
- **One state for all views, per-view art and declared off-picture slots:** this gives coherent viewpoints without 3D.
- **Front-to-back alpha hit testing with inert occluders blocking:** input matches what is seen, with no hand-drawn polygons.
- **Runtime loading plus a manifest plus the validator:** an artist can try art in about a minute without opening Godot's editor.

**Limitations:**

- Raw runtime loading skips import, so there is no VRAM compression or mipmaps. An export needs `art/` included as non-resource files. For production, keep the same contract but import the art (compressed) and keep raw loading for an artist's preview build.
- Slots are straight-line interpolation, with no walk animation, foot-sliding control or path around furniture. The pose changes in one frame.
- Characters are tinted, not lit. A figure in a lamp pool doesn't get a lit side.
- The lab caches textures without limit, and there is no streaming.
- The 18 px touch slop works in canvas pixels. On a small screen it should be in physical millimetres.
- The coordinate convention assumes one canvas size. Views at another resolution would need a per-view scale.

### Minimum art for a real-art trial

For one room and two views:

1. Per view, three opaque 1920×1080 plates (day, twilight, night), painted in register from one drawing with the light sources unlit, plus about 120 px of bleed each side if wide screens are to be filled.
2. Per view, an occlusion mask for each frame or furniture edge a figure passes behind (a PNG with alpha, in plate pixels). These masks can be traced from the plate.
3. Each interactive prop on its own transparent PNG, one per state (open/closed, lit/unlit), in the view's perspective. A prop seen in two views needs two paintings.
4. Per switchable light source, a soft greyscale light-pool mask per view (it can be quarter resolution).
5. The character: standing and seated poses (and a side-on seated pose if the door view should show them seated), each with its pivot marked, painted under neutral light, plus a portrait.
6. A filled-in `room.json` entry for each of the above, so the validator can be run.

## Integration recommendation

Don't merge the lab into the game as it is. Keep it isolated in `labs/` as the art pipeline's test bench. When a real-art trial is commissioned:

1. Move the contract (`PwRoomContract` plus the JSON format) into `engine/` as a resource loader with the same validator, and add it to `tests/run_tests.gd`.
2. Switch to imported, VRAM-compressed textures, keeping raw loading behind a debug flag for artists.
3. Implement the hybrid lighting, and map the game's own day/night phase (Build 013) onto `conditions`. This is a mapping, not a second clock.
4. Have the game's office views (`OfficeRoom` facings) supply views to the contract rather than drawing walls directly. Do this only after Build 014's physical layout settles, because a slot or fixture moving between walls is a save-format question there.

## Files

| Path | What |
|---|---|
| `project.godot` | Standalone project. Compatibility renderer, main scene `lab/lab_main.tscn`. |
| `room/room.json` | The asset contract for the placeholder room. |
| `room/swap_example.json`, `room/swap_broken_example.json` | Replacement manifests: one valid, one deliberately wrong. |
| `lab/room_contract.gd` | Loads the contract and the manifest, validates, and produces diagnostics. |
| `lab/room_state.gd` | Shared laboratory state: view, condition, treatment, object states and visitor. |
| `lab/room_view.gd` | Draws one view and does hit testing, crossfades and overlays. |
| `lab/lab_main.gd` | The lab UI, input routing, visitor walk, reading and portrait panels, and comparison mode. |
| `tests/lab_tests.gd` | Headless checks. |
| `tools/validate.gd`, `tools/measure.gd` | Command-line validator and measurements. |
| `tools/make_placeholders.py` | Regenerates `art/` (needs Pillow; output is committed). |
| `art/` | Synthetic placeholders drawn procedurally for this repository, with no third-party material. Distributed under the same terms as the rest of the project's own material. |
| `docs/screens/` | Screenshots rendered by the lab's `--screenshot` option. |
