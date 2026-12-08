# Artifact artwork

Original placeholder artwork made for Archivist for the public demonstration (Build 008). It depicts invented objects, not historical items or photographs, and contains no third-party material, fonts or photographs.

| File | Source | Made by |
|---|---|---|
| `mounted_photograph_front.jpg`, `mounted_photograph_front_thumb.jpg` | `source/mounted_photograph_front.svg` | drawn for this project |
| `mounted_photograph_back.png`, `mounted_photograph_back_thumb.png` | `source/mounted_photograph_back.svg` | drawn for this project |
| `wooden_token_front.png`, `wooden_token_front_thumb.png` | `source/wooden_token_front.svg` | drawn for this project |
| `wooden_token_back.png`, `wooden_token_back_thumb.png` | `source/wooden_token_back.svg` | drawn for this project |
| `pen_wiper_front.png`, `pen_wiper_front_thumb.png` | `source/pen_wiper_front.svg` | drawn for this project (Build 010) |
| `pen_wiper_back.png`, `pen_wiper_back_thumb.png` | `source/pen_wiper_back.svg` | drawn for this project (Build 010) |

Rights: created for the Archivist repository and distributed with it under the same terms as the rest of the project's own material. The SVG files are the editable sources. The raster images are generated from them, deterministically (seeded grain), by

```sh
godot --headless --path . --script res://tools/render_artwork.gd
godot --headless --path . --import
```

Large images are about 2400–3000 pixels on the long side, so that close inspection shows real detail; they are imported with mipmaps. Thumbnails are about 320–360 pixels. This is placeholder art, to be replaced by final illustration; replacing a file needs no code change, but its file name must stay neutral (no identification in a name).
