# Title art (Build 017)

The title screen paints a **placeholder** in code (`scenes/title/title_art.gd`): an original, synthetic study of a dim archive room with light falling through an open door. It is part of this repository's own code, uses no external image, and is not final art.

**Replacing it.** Put an image at `assets/title/title_art.png` (and run `godot --headless --path . --import`). It is shown instead of the placeholder, scaled to cover the screen, cropped around `TitleArt.ART_FOCUS` (65% across, centred vertically). The menu covers roughly the left half (more on small windows), so keep the subject right of centre. Any aspect works; 16:9 at 1920×1080 or larger is ideal. The game title and menu are drawn by the menu, not the picture, so the image should carry no lettering. Only redistributable art with recorded provenance belongs in this public folder.
