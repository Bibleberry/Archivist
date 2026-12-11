# Weather lab evaluation: what works, and what needs real art or devices

These results come from Godot 4.7.2.stable.official (ed1daf0bf) with the Compatibility renderer, in a Linux cloud container, both headless and under Xvfb with Mesa llvmpipe (software OpenGL 4.5). **No GPU, phone, tablet, touch screen or person at the screen was used.** "Clicks" here are synthesized events pushed through the viewport.

## Results

| Acceptance point | How it was checked | Result |
|---|---|---|
| Weather changes while the hour changes independently | headless: every hour leaves the weather and its look unchanged, and every preset leaves the hour unchanged | pass |
| Two viewpoints share the same weather | headless: both views' looks equal the director's for every preset, and during a change | pass |
| Smooth changes, interruptible without a jump | headless: the blend only moves toward the target, an interrupted change continues from where it was, reduced motion uses a 1 s fade | pass |
| Rain occluded by window geometry | Xvfb render, heavy rain at night: rain pixels against no-effects pixels give **0 pixels changed outside the glass** in the whole view, more than 200 changed inside, and the mullion and the corners outside the arch unchanged; headless: every rain segment lies inside its rect | pass |
| Effects do not obscure reading or interaction | Xvfb: the reading panel is pixel-identical in clear, heavy rain, wind and rain, mist and overcast; headless: every hotspot takes a click in all 7 weathers × 3 motion modes and during a change, and every effect layer ignores input | pass |
| Reduced motion and no-effects modes | headless: reduced motion means no decorative time and a still rain pattern; off means no rain, cloud, mist or drop layers; the state stays in words and wet or dim surfaces | pass |
| Replaceable masks and art; missing-asset diagnostics | headless: the shipped profiles are clean; the broken fixture reports a missing mask and plate, an unknown condition and layers, a small hotspot, a repeated id and missing test-material marking; an unusable profile falls back to the built-in view and says why; a dropped-in, unimported PNG is used | pass |
| Authored stillness | headless: *Still* stops decorative time and asks for silence | pass |
| Resize, narrow landscape, tall | headless: at 1280×800, 844×390, 2340×1080, 700×1000 and 1920×1080 both views keep their proportions and fit; they stack when tall | pass |
| Game project unaffected | nothing outside `labs/weather_window/` changed; the game's own suite still passes (4239 checks) | pass |

There are 213 headless checks and 217 with a display, all passing.

## Measurements (llvmpipe, 1280 × 800, both views, vsync off, 240 frames each)

| weather | motion | plates | mean ms | p95 ms | draw calls | canvas items |
|---|---|---|---|---|---|---|
| clear | full | no | 12.4 | 15.0 | 75 | 344 |
| still | full | no | 11.7 | 13.5 | 75 | 369 |
| overcast | full | no | 14.2 | 16.6 | 129 | 432 |
| light rain | full | no | 14.9 | 18.0 | 247 | 971 |
| heavy rain | full | no | 16.1 | 19.4 | 296 | 1710 |
| wind and rain | full | no | 17.2 | 20.3 | 272 | 1319 |
| mist | full | no | 15.1 | 18.6 | 163 | 443 |
| heavy rain | full | yes | 14.5 | 17.2 | 200 | 1524 |
| heavy rain | reduced | no | 15.1 | 18.1 | 275 | 777 |
| heavy rain | off | no | 12.7 | 15.7 | 79 | 383 |

Texture memory was 16.3 MB throughout, most of it the viewport and font. Each plate is 640 × 400 RGBA8 (1 MB), and the mask is 340 × 430 LA8 (0.3 MB). **How to read the table:** on a CPU rasterizer, heavy rain costs about 4 ms more than clear weather, and plates make it cheaper because clouds are not drawn. Most draw calls come from the drops on the glass (one `draw_circle` each) and the cloud circles. A production version should batch the drops into one mesh or a small texture atlas, and bake clouds into a scrolling texture. Rain itself is a single `draw_multiline` per field. **These are not device numbers.** Real mobile GPUs batch canvas items differently and are fill-rate bound, so the relative cost of mist bands and full-screen layers needs measuring on a phone.

## Comparative screenshots (`docs/screenshots/`, from `--tour`)

`01`–`04` show the same weather at day, twilight and night across both views. `05` is wind-driven rain at night through the window. `06` is mist and `07` twilight overcast. `08` and `09` compare layered and authored plates in heavy rain. `10` is reduced motion and `11` no effects, in the same heavy rain. `12` is authored stillness. `13` is the reading panel over heavy rain at night. `14` is a narrow phone landscape (844 × 390).

## What works

- **Clipping by mask** is simple, fast and exact. The author paints the window and its alpha, the runtime never needs to know the geometry, and the tests can prove the occlusion.
- **Deterministic rain** (position is a function of time) makes screenshots and tests reproducible and gives reduced motion a fixed, still pattern for free.
- **One director shared by every view** makes coherence across perspectives automatic.
- **Ambience as requests** keeps audio ownership with the audio host. Authored silence is just another request.
- **Reduced motion keeps the meaning.** Weather that matters to a scene is still visible when it is still, and it is stated in words when effects are off.

## Limits, and what needs real art or devices

- **Real art:** everything here is a flat procedural placeholder, so it shows that the effects stay where they belong, not whether they suit painted environments. Rain brightness, drop size and mist alpha will need retuning against real plates, especially at night. The plates are generated from the placeholder painter and posterized, so they demonstrate the mechanism, not an artistic judgement. **Final art direction remains open.**
- **Devices:** no phone or GPU frame times, no thermal or battery behaviour, and no real touch input were measured. The narrow landscape layout works, but it scales the whole workshop UI with the canvas, so the lab's own controls are small on a phone. That affects only the workshop; the views and hotspots scale correctly.
- **Accessibility:** no screen reader was run. Whether reduced motion should keep the 1 s weather fade, or cut instantly, is a choice for the options design (Build 022).
- **Not explored:** a shader-based refraction of the view through wet glass, lightning (excluded by the brief), and audio playback (owned by Build 021).
