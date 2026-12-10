# Lab 002 evaluation: what works, what needs real art or devices

Godot 4.7.2.stable.official (ed1daf0bf), Compatibility renderer. Tested in a Linux cloud container: headless, and under Xvfb with Mesa llvmpipe (software OpenGL 4.5). **No GPU, phone, tablet, touch screen or person at the screen was used.** "Touch" here means synthesized touch events pushed through the viewport.

## Results

| Check | How | Result |
|---|---|---|
| Specimens meet the asset spec | validator, 6 folders | pass |
| Validator catches 18 kinds of fault | broken fixture | pass |
| Zoom limit, over-zoom, Fit/Restore, quarter turns, region focus | headless | pass |
| Reading rules (fine and worn writing listed only once read; nothing unread in labels or accessible names) | headless | pass |
| Comparison: independent sides, same source twice, picker, F6, Escape, exact return to the single view, right side remembered | headless | pass |
| Tap, drag, wheel, pinch (release is not a tap), keys, magnifier drag/hover, 44-unit touch targets | headless, events through the viewport | pass |
| Compact layout, drawers, focusing one side | headless | pass |
| Texture budget: pinned kept, LRU dropped | headless | pass |
| **Evidence pixels intact**: screen vs file at 1 screen px per image px, 3 objects × 4 treatments | Xvfb render | pass (mean difference < 2 of 255); with the atmospheric filter on, the difference is far larger, as intended |
| Game project unaffected | `--import` at the root imports nothing under `labs/`; the game's 4077 checks pass | pass |
| Graphical walk-through | `--tour`, 19 screenshots (some are in `docs/screenshots/`) | inspected by eye |

## What works

- **Keeping the surround separate from the object.** Treatments only change what is around the object, so there is nothing to argue about in "museum neutral vs period desk": both are safe. In practice *Light table* is best for paper and writing, *Dark field* for coins, and *Examination desk* gives atmosphere without touching the evidence. A per-object default (by `kind`) is enough; the player probably does not need a treatment menu.
- **Resolution honesty.** Capping zoom at 2 screen px per image px, together with images of about 2400–3000 px, makes 10–14 px marks (the die mark, the mint mark, the map's hamlet names) genuinely readable at the closest zoom and unreadable when the whole object is fitted. This makes the art's resolution a design decision: to make something findable, author it about 10 px tall.
- **Raking light from an authored relief map** reveals a worn legend that flat light barely shows. It costs one extra L8 image per face (about 7 MB of video memory at 2400²) and one shader that is attached only while in use.
- **Transcription as an accessible alternative** that never tells more than looking does (`reveal: close / raking`). Pressing a line takes you to its writing, and Restore brings you back.
- **Thumbnail first, full image in the background**: opening a face never waits. Frames are computed from `pixel_size`, so nothing shifts when the full image arrives.
- **Comparison** reuses the game's model (each side is independent, and closing returns to the previous view as it was) with very little code.

## What did not, or needs more

- **Compact layout on phones:** the two-line toolbar plus the title takes about 40 % of the height of a phone held sideways (see `screenshots/compact_phone_compare.jpg`). A real design would fold the tools into one overflow button or a floating strip. **Needs device testing.**
- **Magnifier on touch:** pressing and dragging works, but the finger covers the lens. An offset lens (above the finger) is the usual fix. Not tried on a device.
- **Raking light** looks plausible on synthetic relief, but real art would need relief maps painted or photographed per face (photometric stereo, or an artist's height pass). **Needs real art.**
- **The atmospheric filter** confirms the brief: even a mild one costs legibility. Recommend never using one on evidence.
- **Load cost:** the first full image took about 330 ms (llvmpipe, cold) and later ones 30–80 ms. The cache held 12 textures, 177 of 192 MB, with drops. Real GPUs and mobile storage will differ. **Needs device measurements**, especially VRAM on mobile and the 4096 px limit.
- **Accessibility:** names and focus are set and keyboard paths exist, but no screen reader was run. The reveal threshold (12 px letters, 60 % visible) is a guess to validate with players.
- The stroke-font lettering is legible but mechanical; it is test material, not a style proposal.

## Integration recommendation

1. Adopt the **asset spec** (pixel_size, alpha, relief, addressable transcription with `reveal`, provenance) as an extension of the game's `ArtifactView`, not a second evidence model: add `pixel_size`, an optional `relief` and the structured transcription to the existing view records.
2. Port four things into `InspectionCanvas`/`InspectionView`, in this order: the thumbnail-first threaded load, Restore after Fit/focus, transcription lines that jump to their region, and a per-kind surround (light table / dark field / neutral), with no filter on the image. Each is small and independently testable. The pixel-integrity test should come with them.
3. Treat the magnifier, raking light and quarter turns as optional, per-object affordances, offered only where an object's art supports them.
4. Leave desk placement to Build 014. The lab holds no state to migrate.
5. Before committing to a style, commission one real coin and one real letter at the spec's resolution, and test on a phone and a tablet.
