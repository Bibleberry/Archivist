# Weather lab: API, authoring and integration

## The API

There are three small pieces, and none of them is saved.

**`WeatherState`** (`lab/weather_state.gd`) holds the data a host chooses: `condition` (`clear`, `overcast`, `rain`, `mist`), `intensity` and `wind` (each 0..1), and `still` (authored stillness). It also offers named presets (`WeatherState.preset(&"heavy_rain")`), `from_dict`/`to_dict` for content files, and `describe()` for words. `look()` turns a state into presentation amounts (`cloud`, `rain`, `mist`, `wind`, `wet`, `dim`, `motion`, all 0..1), and `blend_looks` mixes two looks. A state has no clock, no randomness and no knowledge of the hour.

**`WeatherDirector`** (`lab/weather_director.gd`, a Node) holds the one current weather and makes each change smooth:

- `set_weather(state, instant := false) -> bool` and `set_preset(name, instant := false) -> bool`. An invalid state is refused and changes nothing. Setting the same state again is a no-op.
- `current_look()`, `is_transitioning()` and `progress()`. A change takes `transition_seconds` (4 s). With `reduced_motion` it takes `reduced_motion_seconds` (1 s). A change that interrupts another starts from the current blend, so nothing jumps.
- The signal `weather_changed(state)` fires on each accepted change. The signal `ambience_requested(cues: Dictionary)` fires only when the requested cues actually change.
- `ambience_for(state)` (static) maps weather to cues: `ambience.rain` (its level follows intensity), `ambience.wind` (when wind ≥ 0.3), `ambience.hush` (mist), `ambience.air` (clear or overcast), or `{ambience.silence: 1}` for authored stillness. These are **requests to the audio host** (Build 021). The lab plays nothing, has no mixer and does not duplicate the soundtrack.

The director never picks weather by itself. There is no forecast, no calendar, no random weather, and nothing here can affect story access.

**`AmbientPhase`** (`lab/ambient_phase.gd`) turns a host-supplied hour (`day`, `twilight`, `night`) into a palette. `from_office_look()` maps the game's `OfficeLight` looks onto the hours: daylight and late afternoon become day, twilight stays twilight, and lamplight becomes night.

**`WeatherView`** (`lab/weather_view.gd`, a Control) is one fixed perspective. Call `setup(profile, director)`, then use `set_phase(hour)`, `set_motion(&"full"|&"reduced"|&"off")` and `set_use_plates(bool)`. It emits `hotspot_pressed(id)`. Several views can share one director, and they then always show the same weather.

## Layers and why the rain stays where it belongs

Each view lays out its content in a 1280 × 800 design space and fits it, keeping its proportions, to whatever size it is given. The layers, from back to front:

- **Interior:** Room → **WindowClip** → Frame (casing and mullions) → Light (daylight spill, lamp) → hotspots. WindowClip draws the window mask and uses `clip_children = CLIP_CHILDREN_ONLY`. Its children are the courtyard seen outside (the same painter as the exterior view, cropped and scaled), the rain beyond the glass, mist, and the drops on the glass.
- **Exterior:** Court (the painted courtyard, clouds, tree) → Weather (mist, rain, ripples) → hotspots.

The rain is occluded by clipping on the GPU, so nothing has to compute which drops are hidden. The rain cannot appear outside the mask's alpha, and the frame and mullions are drawn above it. The pixel tests check both. Every effect layer has `MOUSE_FILTER_IGNORE`, so effects never take input. The reading panel lives above the views altogether.

No effect makes a painted surface translucent, blurred or tinted. Weather changes only its own layers, the sky tone, the wetness of the ground, a small loss of daylight on outdoor surfaces, and the daylight spill on the interior floor.

## Authoring a view profile

A profile is a JSON file (see `profiles/interior_study.json` and `profiles/exterior_court.json`):

| Key | Meaning |
|---|---|
| `id`, `kind` (`interior`/`exterior`), `test_material` | identity |
| `window.rect` | the glass opening `[x, y, w, h]` in design space (interior only) |
| `window.mask` | an image whose alpha is the glass (arches, tracery, broken panes). If it is missing, the built-in arch is used |
| `window.mullions` | `[vertical, horizontal]` bar counts for the placeholder frame |
| `plates` | condition → image: an authored replacement for what is seen outside under that condition |
| `plate_suppresses` | runtime layers a plate already paints (`clouds`, `foliage`, …), which are then not drawn again |
| `layers` | per-view intensity of each runtime layer: `rain`, `clouds`, `mist`, `droplets`, `foliage`, `spill`, from 0 (hidden here) to 1.5 |
| `rain_density`, `seed` | number of streaks; the deterministic seed |
| `hotspots` | `{id, label, rect}`; at least 44 × 44 units |

An image may be an imported resource or a plain PNG that an author has just dropped in. **Diagnostics** reports every named asset as found or **MISSING**, together with the fallback used: the built-in arch, layered effects instead of a plate, or the built-in view for a profile that cannot be used. Unknown layers or conditions, small hotspots, repeated ids and material not marked as test material are reported too. `tests/fixtures/broken_interior.json` shows each of these.

## Painted art or runtime effect?

| Element | Needs painted art | Runtime effect (scaled per view) |
|---|---|---|
| Room, furniture, documents, characters | yes, always opaque | never touched by weather |
| Window frame, mullions, glazing pattern | yes; plus a **mask** image of the glass | the clip that keeps weather behind it |
| Outdoor scenery (sky, roofs, walls, tree, ground) | yes, one plate per hour, or a neutral plate lit by the hour | sky tone toward overcast, small daylight loss |
| Wet surfaces and reflections | best painted (a "wet" plate per view), placeholder here | a darker, reflective ground |
| Distinct skies (storm, low cloud) | **authored plate** recommended | layered clouds are adequate for a passing overcast |
| Falling rain, drops and runners on glass, puddle rings | no | yes (one multiline draw per field; circles for drops) |
| Mist and haze | an optional mist plate for strong fog | soft bands, capped at 0.42 alpha |
| Moving foliage | painted crown in parts (or a flipbook) for real art | sway; disabled by reduced motion and when a plate paints it |
| Light through the window | no | the spill, softened by cloud; the lamp by the hour |

Comparing the two approaches (screenshots `08` and `09`): a plate gives the author full control of mood and composition, and costs one texture per condition, per hour if lighting is painted in, and per view. Layering reuses one plate per hour for every weather and can move, but its skies look generic. **Recommendation:** paint a plate per view per hour, paint wet and storm variants only for the views where weather matters most, and leave rain, drops, mist and movement as runtime layers in every case.

## Integration with the game and other labs

- **Phase (Build 013):** the office would call `view.set_phase(AmbientPhase.from_office_look(office_light.look))` wherever it applies `OfficeLight`. The existing `OfficeWindow` (`scenes/objects/office_window.gd`) is the natural place for the `WindowClip` structure: its `_draw` glass rect becomes the mask, its sky the outside layer. Weather would sit beneath `OfficeLight`'s shade, so the room's lamplight treatment applies to it unchanged.
- **Weather host:** the game would have one `WeatherDirector`, owned by the office and given a condition by whatever story or chapter host decides it, for example on a `phase_changed` or day checkpoint. Weather is presentation, so it would not be saved unless a story makes it a durable fact. In that case it belongs in `ProgressState` as a host-chosen value, not as a simulation.
- **Painted World Lab 001 (layered painted environments):** a profile's `plates` and `mask` are just images, so its layered plates slot in as the outside layer and the mask. The runtime layers are inserted between that lab's background and foreground layers, behind any foreground that should occlude them.
- **Audio (Build 021):** connect `ambience_requested` to the audio host, which owns fading, mixing and silence.
- **Options (Build 022):** a reduced-motion option maps to `set_motion(&"reduced")` and the director's `reduced_motion`. An "effects off" option maps to `&"off"`.
- No file outside `labs/weather_window/` was changed.
