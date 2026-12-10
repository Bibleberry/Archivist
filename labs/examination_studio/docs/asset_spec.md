# Examination material: asset specification (Lab 002, draft)

A practical contract for images the player examines closely: coins and seals, fragments, photographs, documents, maps. It describes files, not a renderer. Checked by `tools/validate_specimens.gd` (see `lab/specimen_validator.gd`).

## Folder

One folder per object, named by its id: `specimens/<id>/`

```
specimens/test_coin/
  specimen.json
  obverse.png          full-size face
  obverse_thumb.png    thumbnail
  obverse_relief.png   optional height map
  reverse.png …
  source/              editable originals (.gdignore: never imported)
```

## specimen.json

| Field | Rule |
|---|---|
| `format`, `version` | `"archivist.examination_specimen"`, `1` |
| `id` | lower case, digits, `_`; equals the folder name |
| `title`, `description` | neutral: what the thing is, never what it means or proves |
| `kind` | `coin`, `fragment`, `photograph`, `document`, `map`, `object` |
| `test_material` | must be `true` in the public repository |
| `physical_size_mm` | `[w, h]` of the real object; drives the scale bar and the px/mm figure (warning if absent) |
| `provenance` | `made_by`, `method`, `rights` required; `sources` recommended |
| `faces` | 1–6 faces, ids unique |

Each face:

| Field | Rule |
|---|---|
| `id`, `label` | `label` is neutral ("Front", "Back", "Outside", "Index") |
| `image` | PNG (lossless), or JPEG for photographic material with grain; WebP allowed |
| `pixel_size` | `[w, h]`, must equal the file (frames are computed on it while the thumbnail stands in) |
| `thumbnail` | long side ≤ 512 px, same proportions |
| `relief` | optional greyscale height map, same size as the image, brighter = higher; enables raking light |
| `alpha` | `true` when the object has a transparent surround (coins, sherds); must match the file |
| `orientation_deg` | 0, 90, 180 or 270: the clockwise turn that stands the image upright |
| `transcription` | lines of in-world writing (see below); may be empty |

Transcription line: `text` (what is legible; `[S]` restores a lost letter, `[ … ]` marks a loss), `region` (`[x, y, w, h]` normalized to the unturned image, inside 0..1), optional `note` (where, how written: never an interpretation), `reveal`:

- `always`: legible at a glance; listed at once.
- `close`: fine writing; listed only after it has been on screen large enough to read (about 12 screen px letter height, 60 % of its region visible).
- `raking`: only legible under raking light; needs a `relief` map.

The transcription is the accessible equivalent of reading the pixels, so it never lists more than looking would show, never says how much remains unread, and never contains descriptions, identifications or links between sources.

## Resolution and memory

| | Rule |
|---|---|
| Long side | error below 1024 px; warning below 1600; **target 2400–3000**; warning above 4096 (some mobile GPUs refuse it: tile instead); error above 8192 |
| Detail | the finest mark that must be read should be ≥ 8–10 image px tall: zoom stops at 2 screen px per image px |
| Import | lossless, mipmaps on (`[importer_defaults]` in project.godot) |
| Memory | ≈ w × h × 4 × 4/3 bytes per colour face (a 2400² face is ~29 MB), w × h × 4/3 for an L8 relief map |
| Text | never only in the pixels: every word that matters is also in `transcription` |
| Names | lower case, no spaces, neutral (no identification in a file name) |

## Substitution

To drop in an image (real art later, or anything already made), copy it into a folder and write `specimen.json`; no code changes. `specimens/test_substitution/` is the worked example: the game's own pen-wiper placeholder art, copied unchanged, with no transcription. Then:

```bash
godot --headless --path labs/examination_studio --import
```

```bash
godot --headless --path labs/examination_studio --script res://tools/validate_specimens.gd -- --dir=res://specimens/test_substitution
```

It appears in the studio's list on next launch.
