# Build 023 — The Card Catalogue (laboratory)

> **Build 029:** the filing rules and catalogue model are integrated into the game (`engine/catalogue/`, **Catalogue** in the office, with **Find it**). The optional subject and alternative-title layer is not. The lab remains as a workbench. See the game's [docs/integration.md](../../docs/integration.md).

A standalone Godot 4.7.2 project, typed GDScript, for the physical card catalogue that helps the player navigate the professor's growing reference library ([issue #60](https://github.com/Bibleberry/Archivist/issues/60)). It is not part of the game: no autoloads, no saves, no network. `labs/.gdignore` keeps the game project from importing or exporting anything here, so the game's startup, saves and export are unchanged.

The catalogue is an in-world scholarly tool: it says what a work is and where it is kept. It is not a quest guide or evidence finder. It indexes only titles, alternative titles, authors and subject headings of resources the player can legitimately know of, never page text, evidence or answers, and never anything still in an unopened parcel or an unfound or locked drawer. Choosing a card shows the resource's fixture with it marked; fetching it to the desk is the ordinary room action there. The catalogue never reads, moves or opens anything.

All content is **synthetic and public-safe**: every title, author, shelf and drawer in `content/` is invented. There is no artwork, font or third-party asset (Godot's default font and flat colour boxes only).

See [docs/integration.md](docs/integration.md) for the model, authoring rules and the later integration boundaries with the game.

## Commands

From the repository root, Godot 4.7.2 stable.

First launch only (registers the script classes):

```bash
godot --headless --path labs/card_catalogue --import
```

Run the laboratory:

```bash
godot --path labs/card_catalogue
```

Options go after `--`: `--open-catalogue` (start in the catalogue), `--text-size=0..4` (starting text size).

Tests (172 headless checks):

```bash
godot --headless --path labs/card_catalogue --script res://tests/run_tests.gd
```

Screenshot walk-through (needs a display; here a virtual one):

```bash
xvfb-run -a -s "-screen 0 1280x800x24" godot --path labs/card_catalogue --rendering-driver opengl3 --resolution 1280x800 --script res://tools/tour.gd -- --out=/tmp/catalogue_tour
```

## Using it

- **Rooms.** The lab opens at the desk. The bar at the top goes to the desk, the bookshelf (by bay), the correspondence tray, the specimen cabinet, any desk drawer you have found, and the **Card catalogue**. Pressing an item in a room marks it; **Take it to the desk** and **Put it back** are the room's own actions.
- **Browsing.** **Titles**, **Authors** and **Subjects** are the three files. The letter guides jump to the first card behind that letter (greyed guides have no cards). Titles file without a leading "The", "A" or "An", ignoring punctuation and accents; numerals come first. An alternative title has a *see* card pointing at the main one. Works without a recorded author are filed by title only, and the author file says how many.
- **Search.** Type in the search box; choose **All catalogue fields**, **Title**, **Author** or **Subject**. Every word must begin a word in that field. **Clear** (or Escape) goes back to browsing.
- **A card.** Selecting a card shows it in full: title, other titles, author, kind and copy, subjects, and where it is: *Kept: …* at home, or *On your desk now (kept: …)*. **Find it** shows the fixture with the resource marked (or the desk, if it is there). **Back to the catalogue** returns to exactly the same card, file and search. **Leave the catalogue** returns to the room you opened it from.
- **Demonstration bar.** Stand-ins for things the game will do: open the waiting parcel (Build 014), find the left pedestal drawer (Build 010), and a later arrival. Their new cards appear at once, marked *new*.
- **Text size.** **A−**/**A+**.
- **Keyboard.** Tab and the arrow keys move between controls; up/down walks the cards in filing order. A letter key jumps to its guide; Enter selects the focused card; Shift+Enter finds it; Alt+1/2/3 choose the file; Ctrl+F focuses the search; Escape closes a card (narrow layout), clears the search, returns from a found resource, or leaves the catalogue.
- **Touch and pointer.** Every control is at least 44 pixels high; guides, room fixtures and the tray scroll by dragging.
- **Narrow layout.** Below 900 logical pixels wide, a card's details replace the tray, with **Back to the cards**.

## Short acceptance path (spoiler-free)

1. Launch. At the desk, note the two things already on it. Open **Card catalogue**.
2. Browse **Titles**: press **E**, choose *Elementary Epigraphy*. It says it is on your desk; **Go to the desk** marks it there. **Back to the catalogue**: the same card is selected.
3. Press **G**, choose *A Grammar of Coastal Inscriptions*, **Find it**: the bookshelf, bay A, with the book marked. **Take it to the desk**, then **Back to the catalogue**: the card now says it is on the desk. Repeat find and return a few times.
4. Browse **Authors** and **Subjects**; try a couple of guides. Search *gems*: no card matches (the parcel is unopened). Press **Open: A parcel from the river office** in the demonstration bar: the search now finds *Engraved Gems*, marked new.
5. Search *diary* or *ledger*: nothing. Press **Open the left pedestal drawer**: the ledger appears with its drawer as home; the other drawer stays private.
6. Try **A+**, a narrow window, a keyboard-only pass (letter keys, arrows, Enter, Shift+Enter, Escape), and touch if you have it. **Leave the catalogue** returns to the room you came from.

## Verification

Tested here, in a cloud container: the headless suite (172 checks, all passing) and a screenshot walk-through under Xvfb with the OpenGL 3 renderer (desk, three files, no-results, new arrival, found on the shelf, larger text, narrow landscape 800×400 logical pixels). Pointer, touch and keyboard were exercised by events pushed through the viewport, not by a person or a device. Not verified: a human play-through, real touch hardware, a screen reader reading the accessibility names, and on-device scaling.
