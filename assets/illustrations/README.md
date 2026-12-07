# Book illustrations

Original placeholder artwork made for Archivist for the public demonstration (Build 008). It depicts invented trade marks, not historical tokens or plates, and contains no third-party material, fonts or photographs.

| File | Source | Made by |
|---|---|---|
| `marks_carriers.png` | `source/marks_carriers.svg` | drawn for this project |
| `marks_ferry.png` | `source/marks_ferry.svg` | drawn for this project |
| `marks_mill.png` | `source/marks_mill.svg` | drawn for this project |
| `marks_market.png` | `source/marks_market.svg` | drawn for this project |

Rights: created for the Archivist repository and distributed with it under the same terms as the rest of the project's own material. The SVG files are the editable sources. The raster images are generated from them, deterministically (seeded grain), by

```sh
godot --headless --path . --script res://tools/render_artwork.gd
godot --headless --path . --import
```

Plates are 2400 × 1650 pixels, so that close inspection shows real detail; they are imported with mipmaps. This is placeholder art, to be replaced by final illustration; replacing a file needs no code change, but its file name must stay neutral (no identification in a name).
