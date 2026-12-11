# Production Laboratory 003 — The Bookmaker

A local workshop for writing the game's readable documents (reference books, letters, field journals, newspaper clippings and museum catalogues) without editing JSON by hand. It writes the existing book schema ([schema §3](../../docs/schema.md#3-books--documents-contentbooks)); it does not have a schema of its own, and it does not publish anything. Issue #65.

It is not the game's book renderer and not a design for how books will finally look. The preview *is* the game's own reader (`scenes/workspace/book_reader.tscn`), fed by the game's own loader (`BookLoader`), at the game's window sizes. Every verdict on whether the document is valid comes from that loader.

![Authoring a book with a plate](docs/screenshots/01_book_with_plate.png)

## Commands

All from the repository folder, with Godot 4.7.2.

```bash
godot --headless --path . --import
```

Run the Bookmaker:

```bash
godot --path . res://tools/bookmaker/bookmaker.tscn
```

Open a draft, or read an existing game document, at start:

```bash
godot --path . res://tools/bookmaker/bookmaker.tscn -- --draft=user://bookmaker/drafts/my_book.bookmaker.json
```

```bash
godot --path . res://tools/bookmaker/bookmaker.tscn -- --import=res://content/books/book_demo_valley_marks.json
```

Check an export with the game's loaders (exit 0 = the game accepts it); `--expect=` also checks that it is exactly the draft:

```bash
godot --headless --path . --script res://tools/bookmaker/verify_export.gd -- --document=user://bookmaker/exports/book_x/book_x.json --expect=user://bookmaker/drafts/x.bookmaker.json
```

Stage an export's artwork for a trial (the same as the **Stage for game trial** button):

```bash
godot --headless --path . --script res://tools/bookmaker/stage_export.gd -- --document=user://bookmaker/exports/book_x/book_x.json
```

Open it in the game on its own (not saved: `--book=` never touches your save):

```bash
godot --path . -- --book=user://bookmaker/exports/book_x/book_x.json
```

Tests (115 headless checks):

```bash
godot --headless --path . --script res://tools/bookmaker/tests/run_bookmaker_tests.gd
```

End-to-end demonstration: authors a synthetic book and letter through the editor's own controls, saves, exports and stages them, and prints the commands to open them in the game. With a display, `--tour=DIR` saves screenshots:

```bash
godot --headless --path . --script res://tools/bookmaker/demo/run_demo.gd
```

Then, after `--import`, read each page of an export in the real office (opened from the shelf or tray, as a player would) and check its plates; with a display, `--shots=DIR` saves screenshots:

```bash
godot --headless --path . --script res://tools/bookmaker/demo/game_trial.gd -- --document=user://bookmaker/demo/exports/book_demo_lower_road_stones/book_demo_lower_road_stones.json
```

`user://` is `~/.local/share/godot/app_userdata/Archivist/` on Linux, `%APPDATA%\Godot\app_userdata\Archivist\` on Windows and `~/Library/Application Support/Godot/app_userdata/Archivist/` on macOS. The status line and the Export tab also show the full path.

## Authoring workflow

1. **New…** and choose the type. Give it a short name: `lower_road_stones` makes `book_lower_road_stones` and pages `page_lower_road_stones_1`, `_2`… IDs are what findings, inquiries and saves refer to, so they stay fixed once the document is in the game. **Import document…** instead reads an existing document (a `content/books` file or an export); the file is only read.
2. **Document** (left): title, author, year, where it is kept, whether it is available from the start, tags. **Provenance** records where the text and pictures come from; the player never sees it. The **authoring note** is never exported.
3. **Pages** (middle): **Add page** adds after the selected one. **Move up**/**Move down** reorder; IDs stay with their pages and page numbers follow the order. Write the heading and the text: what you type is what the player reads, exactly, including spaces, blank lines and punctuation. Nothing is rewritten, corrected or generated.
4. **Choose artwork…** attaches a PNG, JPEG, WebP or SVG from anywhere on your computer. The file is not copied until you export; the page is given its game path (asset folder + page ID). Add the **caption** printed under it. The page's **authoring note** is never exported.
5. **Preview** (right) shows the page in the game's reader. Choose the window size (1152×648 is the game's base size; 1600×900 wide; 800×360 the narrow landscape the office is tested at), use A−/A+ and Previous/Next as a player would. **Check text sizes** reports, for each page, from which text size it has to be scrolled.
6. **Problems** lists errors (the game would refuse the document), warnings and notes; select one to read it in full and go to its page.
7. **Save as…** writes a `.bookmaker.json` draft (default `user://bookmaker/drafts/`); after that **Save** updates it. **Export…** writes into a new folder (default `user://bookmaker/exports/<id>/`): the document exactly as the game reads it, `assets/` with each chosen picture under its exported name, and `INTEGRATION.md`, the checklist for putting it into the game.
8. **Stage for game trial**, then run the commands it shows (import, verify, open with `--book=`).

A letter on its own in a `--book=` trial must be **Available from the start**: alone, nothing would ever deliver it. In the library it normally arrives by an event or an inquiry (schema §8–9).

## Using a document in the game (Build 029)

The Bookmaker's output is an ordinary library book, so it enters the game the way every book does:

1. Copy the exported JSON (and any staged artwork) into the content folder and list it under `books` in the library manifest. For a letter that arrives later, set `unlocked_by_default: false`.
2. Say how it arrives, in one of three ways:
   - in a story letter: a `correspondence` occurrence's `delivery`;
   - in an event's `deliveries`;
   - in a correspondence reply's `delivery` (schema §8, §14).

   It then comes through the drop box, sealed in its envelope or parcel until opened.

`tests/campaign_tests.gd` (`_test_bookmaker_letter_in_the_campaign`) proves this path: a letter made with `BookmakerDraft` is listed in a copy of the campaign, delivered by a story occurrence, opened and read in the game. Original documents belong in `/private/` (ignored by git and excluded from exports) or outside the repository, never in `content/`.

## What is checked

From the game, via `BookLoader.parse_dictionary`: IDs (form, prefix, duplicates), types, page numbers, storage, drawer and place rules, captions without pictures, Scripture reference form, and that every illustration is an imported picture under `res://assets/`. The Bookmaker adds: artwork files that are missing, damaged, in an unsupported format or under 1024 pixels on the long edge; plates that would collide with each other or with an existing game picture; book and page IDs already used in `content/library.json`; page numbers out of step with the page order; Scripture references the 1901 ASV does not have (`ScriptureCorpus.resolve`); fields the game would ignore (kept, and warned about); tabs and Windows line endings (kept, and noted). A document with errors is not exported.

A chosen picture is not imported yet, so for that one loader check the page is validated with an imported stand-in picture (`marks_mill.png`), and the file is checked by the Bookmaker; once imported, the loader sees the real path.

## Files and safety

- Nothing is written except by **Save**, **Save as**, **Export** and **Stage for game trial**. Save writes only the draft's own `.bookmaker.json`; Save as and Export refuse an existing file or a non-empty folder, so nothing is replaced. Every write goes through a temporary file and is read back before it is put in place.
- Drafts and exports are refused inside the repository: your documents and source artwork stay out of Git unless you put them there.
- The only thing written inside the project is staged trial artwork, only under `res://assets/bookmaker_trial/` (ignored by Git, and excluded from the game's export), and never over a different file. Artwork for `res://assets/illustrations/` or any other production folder, and the document itself, are placed by hand, following `INTEGRATION.md`.
- Importing never writes to the imported file. An untouched document exports unchanged (checked against `book_demo_valley_marks.json`, byte-for-byte after layout).
- Fields change the draft only when you edit them, so text you did not touch and fields the Bookmaker does not know pass through as they were. One normalisation: JSON whole numbers are written as `1`, never `1.0` (Godot reads every JSON number as a float); no value changes.
- The draft file keeps the document under `document` and authoring-only material (notes, artwork source paths, asset folder) under `authoring`. The export contains only `document`.

## Limits

- **Preview fidelity.** It is the game's reader, laid out at the chosen game window size and scaled down to fit the panel; fonts and line breaks are the game's. It is the current reader, which shows one page at a time: there is no spread or full-book view, because the game has none. It is not the examination view (Lab 002) or a final book design (experiment #26), and it shows nothing of the office around the reader.
- **Text sizes** are measured in that reader at the chosen window size. Scrolling is normal in the game; the check shows where a page stops fitting on one screen. At 800×360 almost every page scrolls.
- **Images.** PNG, JPEG, WebP and SVG are accepted. The game imports them with mipmaps (`project.godot`); an SVG is rasterised by the importer at its own size, so prefer a PNG rendered at high resolution (the game's plates are 1600 pixels wide or more; see `assets/illustrations/README.md`). Plates are shown 260 pixels high on the page and larger with **Look closely**.
- **Asset paths.** By default illustrations are named into `res://assets/bookmaker_trial/<name>/`, which is for trials only. For production, set the asset folder on the **Export** tab (for example `res://assets/illustrations/`) before the final export; the picture's rights must be recorded in that folder's README.
- **Not edited here:** `cover_artwork` (the game does not show it yet), `scripture_volume` documents and the Bible text, the library manifest, events and inquiries. Rights, sources and historical accuracy are the author's to check; the checklist asks for them.
- The file dialogs are Godot's own, not the system's. The window wants at least 1280×720.

## Human acceptance path (about ten minutes)

Everything here is synthetic; nothing touches your save or the game's content.

1. `godot --headless --path . --import`, then `godot --path . res://tools/bookmaker/bookmaker.tscn`.
2. **New… → Reference book**, short name `my_trial_book`. Give it a title. Type a heading and two paragraphs; **Add page** twice and fill those in.
3. Select page 3, **Move up**: the list renumbers, the page ID (hover the list item, or the Page ID field) is the same.
4. On page 2, **Choose artwork…** and pick any picture of your own (or one from `assets/illustrations/`). Add a caption. The preview shows it under the heading; try A+ and the 800×360 window, then **Check text sizes**.
5. Type the page 1 ID into page 2's Page ID: **Problems** shows the game refusing a duplicated ID. Put it back.
6. **Save as…** (accept the suggested name). **Save as…** again with the same name: it refuses. **Export…** (accept the suggested new folder), then **Stage for game trial**.
7. Run the three commands shown on the **Export** tab. The verify step prints PASS; the game opens with only your book on the shelf (left wall). Read page 2 and press **Look closely**.
8. Back in the Bookmaker, **Open draft…** your draft: it is exactly as saved. **New… → Letter**, two pages; tick **Available from the start**, export, and open it with `--book=`: it is in the correspondence tray (rear wall).

To clean up: delete `user://bookmaker/` and `assets/bookmaker_trial/`.

## Screenshots

Taken under a virtual display (Xvfb, software OpenGL), not on a device: [the letter](docs/screenshots/04_letter.png), [800×360 text sizes](docs/screenshots/02_narrow_window_text_sizes.png), [export and staging](docs/screenshots/03_exported_and_staged.png), [problems](docs/screenshots/05_problems.png), [the plate in the game](docs/screenshots/06_in_game_plate.png), [the letter in the game](docs/screenshots/07_in_game_letter.png). The demonstration's plate is drawn by `demo/bookmaker_demo.gd` at run time.

## Files

| File | Role |
|---|---|
| `bookmaker.tscn`, `bookmaker.gd` | The editor window |
| `bookmaker_draft.gd` | The working document, its authoring-only notes and artwork sources |
| `bookmaker_checks.gd` | Problems: the game's loader plus authoring checks |
| `bookmaker_files.gd` | Save, Save as, Export, staging, with their safety rules |
| `verify_export.gd`, `stage_export.gd` | Command-line verify and staging |
| `demo/` | Synthetic demonstration material, end-to-end demo, in-game trial |
| `tests/run_bookmaker_tests.gd` | Headless checks |
