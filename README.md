# Archivist
An immersive historical research game exploring Scripture, biblical history and the ancient world.

## Project documentation

- **[Build 029: the one game](docs/integration.md)**: how the systems fit together, launching, the prepared campaign moments, a short acceptance path, authoring, limitations and verification
- [Game design](docs/game_design.md)
- [Technical architecture](docs/architecture.md)
- [Content schema](docs/schema.md)
- [Collaboration and continuity](docs/continuity.md)
- [Chapters and story occurrences (Build 015 workshop prototype)](docs/story_workshop.md)
- [Town map and discovered directions (Build 020 prototype)](docs/town_map.md)
- [Illustrated interludes](docs/interludes.md) (Build 018)
- [The filing cabinet of completed inquiries](docs/filing_cabinet.md) (Build 028)
- [The sound of Archivist](docs/audio.md) (Build 021)
- [The intern's journal](docs/journal.md) (Build 024)
- [The Correspondent laboratory](labs/correspondent/README.md) (Build 026, standalone prototype)
- [Demo inquiry: intended reasoning](docs/demo_inquiry.md) (contains the solution)
- [Second demo inquiry: intended reasoning](docs/demo_inquiry_honest_measure.md) (contains the solution)
- [Third demo inquiry, the Bible: intended reasoning and sources](docs/demo_inquiry_road_from_egypt.md) (contains the solution)
- [Fourth demo inquiry, looking closely: intended reasoning and alternatives](docs/demo_inquiry_grandmothers_token.md) (contains the solution)

## Development

Godot 4.7.2 (stable), typed GDScript. The project opens and runs at the repository root.

- Run the game: `godot --path .` (or open the project in the editor and press Play). It opens at the title screen (see [The title screen and save slots](#the-title-screen-and-save-slots-build-017)); slot 1 is the ordinary save slot (see [Saving](#saving)). Since Build 029 the title plays the integrated demonstration campaign (`content/campaign/library.json`): the office together with chapters, the telephone, knocks and conversations, letters you write, interludes, the town plan, the journal, the filing cabinet, the card catalogue and the weather. A slot saved by an earlier build continues in it. See [Build 029: the one game](docs/integration.md).
- Prepared moments of the campaign (isolated from your slots): `godot --headless --path . --script res://tools/make_playtest_campaign.gd`, then `godot --path . -- --library=res://content/campaign/library.json --save=user://playtest_campaign/telephone.json` (or `first_morning`, `evening_knock`, `second_chapter`, `evening_interlude`, `town`). The acceptance path is in [docs/integration.md §2](docs/integration.md#2-a-short-human-acceptance-path-spoiler-free).
- First run after cloning: `godot --headless --path . --import` (imports the map and object artwork and registers script classes).
- Object and plate artwork: the SVG sources in `assets/artifacts/source/` and `assets/illustrations/source/` are rendered to the committed images by `godot --headless --path . --script res://tools/render_artwork.gd` (then `--import`). Only needed after editing a source; see the `README.md` in each asset folder for rights.
- Headless checks: `godot --headless --path . --script res://tests/run_tests.gd` (exit code 0 on success; add `-- --only=travel` to run only the Build 016 travel checks while working on them). The tests write only under `user://test_runs/`, delete it afterwards, and fail if the ordinary save slot changed.
- Authoring documents (Production Laboratory 003, the Bookmaker): `godot --path . res://tools/bookmaker/bookmaker.tscn`, a local editor for books and letters in the existing schema, with the game's reader as preview. See [tools/bookmaker/README.md](tools/bookmaker/README.md). It is not part of the game and is left out of its export. A Bookmaker letter enters the campaign through a delivery (docs/integration.md §4).
- Authoring a campaign (Lab 004, Story Studio): `godot --path labs/story_studio`. Since Build 029 it exports chapters, occurrences, calls and conversations in the game's own formats, checked with the game's loader; see [its guide](labs/story_studio/docs/guide.md).
- Original story and art stay private: `/private/` is ignored by git and excluded from every export.

- Production laboratories live in `labs/` as separate Godot projects that the game never imports (`labs/.gdignore`). [Lab 001, The Painted World](labs/painted_world/README.md): `godot --path labs/painted_world`.

- Chapter and story event workshop (Build 015, standalone): `godot --path . res://scenes/story_demo/story_workshop.tscn` (own save under `user://story_workshop/`; see [docs/story_workshop.md](docs/story_workshop.md)).

Command-line options (after `--`):

| Option | Effect |
|---|---|
| `--save=user://name.json` | Use this save slot instead of the ordinary one. Skips the title screen. |
| `--no-save` | Play without reading or writing any save. Skips the title screen (as do `--library=`, `--book=` and `--artifact=`). |
| `--slot-folder=user://folder/` | Keep the title screen's slots in that folder instead of the save folder, to try the menu without touching your saves. |
| `--library=res://path/to/library.json` | Load other content. Not saved unless `--save=` is also given, so test content never touches your ordinary save. |
| `--book=res://path/to/book.json` | Show a single book. Not saved unless `--save=` is also given. |
| `--artifact=res://path/to/artifact.json` | Put a single artifact in the specimen cabinet (available whatever its file says), for checking its art and faces. Not saved unless `--save=` is also given. |
| `--arrival-seconds=N` | A visitor's whole arrival, from their profile appearing at the window to their knock (default 7.5: a pass of up to 3.5 seconds, then 4 seconds). |
| `--fast-arrivals` | The same, 2 seconds, for playtesting. |
| `--telephone-demo` | Show the Build 019 synthetic telephone host bar (Day/Night toggle, incoming call trigger, isolated call-state save/reload). |
| `--telephone-demo-save=user://name.json` | Isolated file for `--telephone-demo` call state (default `user://telephone_demo_state.json`). |
| `--reduced-motion` | No animated transitions: the twilight passes at once into lamplight, and turning in the room is instant. Overrides the Reduce motion option for this run without changing it. |
| `--preferences=user://name.cfg` | Use this preferences file instead of the ordinary one (see [Options](#options-build-022)). |

Authored, public-safe demonstration content lives under `content/`. `content/library.json` lists the books, maps, photographs and objects, visitors, inquiries and events in the office. Every person, place, book and record in it is synthetic, except the Bible: the complete 1901 American Standard Version (see [The Bible text](#the-bible-text)). The history of the Herods is an invented handbook whose statements follow Josephus, with its sources listed in the developer notes.

### The Bible text

`content/scripture/asv_1901.json` is the complete ASV 1901 (66 books, 1,189 chapters, 31,102 verses, of which 16 are verses the edition omits from its text and shows only as a note). It is generated from the eBible.org distribution by `tools/import_asv.py` and never edited by hand: no text is retyped, reconstructed, paraphrased or taken from another translation. The game reads it from the project and never uses the network. Rights: public domain ("The American Standard Version of the Holy Bible is in the Public Domain. Copy freely.", eBible.org). The source record, checksums and counts are in the file itself and in [schema §2](docs/schema.md#2-scripture-references-1901-asv).

To reproduce it (Python 3.9 or later, standard library only; the downloads are the only network use, and nothing is installed):

```sh
mkdir -p /tmp/asv && cd /tmp/asv
curl -fLO https://ebible.org/Scriptures/eng-asv_usfx.zip
curl -fLO https://ebible.org/Scriptures/eng-asv_usfm.zip
curl -fLO https://ebible.org/Scriptures/eng-asv_vpl.zip
cd -   # back to the repository
python3 -I tools/import_asv.py --usfx /tmp/asv/eng-asv_usfx.zip --usfm /tmp/asv/eng-asv_usfm.zip \
    --vpl /tmp/asv/eng-asv_vpl.zip --retrieved 2026-12-06 \
    --expect-sha256 ef54be42be5eba7a0a40a132007df00d0e1fd56fca3a7d172355a97d1b5ad7bd --check
python3 -I tools/test_import_asv.py
```

`--check` imports into memory and compares with the committed file (exit status 0: identical); without it the file is written. The USFM and verse-per-line archives are parsed independently and every verse is compared with the USFX import; any difference, unexpected markup or gap in the numbering stops the import. eBible.org updates its archives from time to time: if the SHA-256 no longer matches, the distribution has changed, and a new import is a deliberate content change to review (drop `--expect-sha256`, compare, and record the new date and checksum). Known limitations: the transcription is the distributor's and has not been compared with a printed 1901 page; the 1901 marginal notes are not in this distribution except on the omitted verses; the distributor's text is kept exactly, including its spelling ("Judæa") and the abbreviation "Mrk" in some notes.

### Using the office

Everything works with a mouse or a touch screen. Keyboard focus and Escape are extras, not requirements. The home view is the professor's desk, seen from his chair; the same room has three other walls you can turn to, and everything else is a close-up you open from the seated view or a wall, each with a clear way back.

- **The room (Build 011).** From the chair, the tab at the left edge turns to the **left wall**, the one at the right edge to the **right wall**, and the one below it turns around to the **rear wall**. On a wall, the side tabs turn a quarter further left or right (one of them always leads back to your chair), and **Back to your chair** (or Escape) sits down again. Each tab is named for where it leads and shows **New** when something new is on that wall, never what. Turning moves nothing on the desk and takes no time. The bookshelf stands on the left wall, the correspondence tray and the telephone at the rear, the specimen cabinet on the right; the window, door, visitor's chair, map, calendar, notebook and desk drawers are in the seated view. This arrangement is provisional. A close-up opened on a wall closes back to that wall; **Take to desk** lays it on the desk and leaves you where you are (Build 012); **Put away** on the working board sends it home and leaves you at the board. Visitors are met only from the chair: while you stand at a wall nobody's arrival goes on (it waits, without passing the window again), and while someone is seated across the desk you stay in your chair.
- **The working desktop (Build 012).** From the chair you see what lies on the desk, in perspective, where it lies; nothing is moved or opened there. Press the desk (or something on it) to look down at the **working board**, the same desk from above: press a thing to read or look closely at it (closing comes back to the board), drag it or press **Move** and then tap where it should go, **Put away** sends it home and leaves you at the board, which says where it went. **Notebook** and **Compare** are at the head of the board (Compare sets side by side only what lies on the desk); **Back to your chair** (or Escape) sits back up. Keyboard: Tab to the desk and press Enter. While someone is seated across the desk the board does not open.
- **Day and night (Build 013).** Each day has a daytime and an evening. Visitors come only in daytime. The calendar on the wall offers **Close for the evening** whenever nobody is seated across the desk (no inquiry has to be finished); once nobody else is coming today the room takes on a late-afternoon light, a hint and never a push. Anyone at the door is asked to come back in the morning. The office passes through twilight into lamplight; at night no visitor knocks (in the campaign an authored occurrence may knock or ring in the evening, Build 029), and everything else (reading, comparing, the notebook, the drawers, the telephone, whose callers come in the morning) works as by day, for as long as you like: the night never ends by itself. At night the calendar offers **Turn to** the next weekday (Build 029: days are shown as weekdays, never as an accumulating number). Occasionally something happens at night (the demonstration has one such occurrence). Readers, inspection and comparison are never darkened.

- **Desk (on the working board).** Press a book or letter to read it. Drag it to move it, or press **Move** and then tap where it should go. **Put away** returns it to the bookshelf (books) or the correspondence tray (letters); taking it out again puts it back where it lay. Nothing fixed sits on the desk.
- **Bookshelf (left wall).** Opens the shelf close-up with every book's title. Press a book to read it there (closing it returns to the shelf), or **Take to desk**: it is laid on the desk and you stay at the shelf, so you can take several in a row. A book already on the desk stays listed, marked **On the desk**, with nothing to press.
- **Specimen cabinet (the glass cabinet on the right wall).** Photographs and objects are kept here, and things that arrive by post are put here, marked **New** until looked at. Open it to see each one with a small picture: **Look closely** inspects it there (closing comes back to the cabinet), **Take to desk** lays it on the desk (you stay at the cabinet). On the desk it lies on a felt tray: press it to look closely, drag it or press **Move** to move it, **Put away** returns it to the cabinet.
- **Looking closely.** One face fills the screen, with the description beside it. **+** and **−** enlarge and reduce, **Fit** shows the whole face again; with a mouse the wheel zooms and dragging moves the picture, on a touch screen pinch and drag, and a tap enlarges where you tap. The buttons under the title (**Front**, **Back**…) turn it over. It reopens on the same face, enlarged where you left it. Looking collects nothing: while an inquiry is open, **Add this face to findings** adds the face you are looking at to it (**In findings: remove** takes it out). In the notebook a collected face shows its small picture, **Look again** and **Remove**.
- **Plates in books.** Some pages have an illustration with its caption. **Look closely** under it enlarges it in the same way (closing returns to the page). The plate belongs to its page: add the page to collect it.
- **Comparing two sources (Build 009; at the desk since Build 012).** Two sources side by side, each usable on its own: pages of a book or letter, the Bible, a photograph or object, in any pair, including the same source twice (the front and back of one object, two pages of one book). Comparison is done at the working board with what lies on the desk: take what you need to the desk first. **Compare** at the head of the board opens the comparison as you last left it; **Compare** in a book, letter, the Bible or an object opened from the board puts it on the left, as it was, and the right shows what it last held or a list to choose from. Each side lists only what lies on the desk just then (with a short note when that is nothing, or only one thing); nothing in its storage, and not the wall map. Read where it is kept (the shelf, tray, cabinet or a drawer) or from the notebook, nothing offers **Compare**. Putting something away takes it out of the comparison: its side offers the choice again, and the other side stays as it was. Each side has its own bar: **Change** chooses another source for that side only (**Keep …** cancels), **Enlarge** gives it the whole width to read or look closely (**Back to both** returns, the other side untouched). Each side turns pages, moves by chapter, scrolls, zooms and pans, turns objects over and inspects places as the ordinary views do, and keeps its own place: comparing never moves a bookmark, the Bible's place, an object's face or enlargement, or the map's place. **Look closely** on a plate enlarges it within its side. The bar at the top names where findings go ("Findings from either side go to: …", with **Switch inquiry**); each side's own **Add to findings** or **Use in findings** works exactly as in the ordinary views. With no inquiry open it is for reading only. The side you last pressed is the active one (outlined): it takes Page Up/Down, + and −; **F6** switches sides. Escape steps back (a picker, an enlarged side, a choice), then closes. **Close comparison** returns to the view you came from, as you left it, or to the board.
- **Desk drawers (Build 010; the strip along the near edge of the desk, marked "Desk drawers").** Shows the whole desk from your side: two pedestals of five drawers and a central drawer above the knee space. Press, tap or Tab to a drawer and press Enter to try it. A locked drawer simply says so. An open drawer shows what lies in it (or that it is empty): **Read** or **Look closely** opens it as usual (closing comes back to the drawer), **Take to desk** lays it on the desk and leaves the drawer open. On the desk, **Put away** returns it to its own drawer. **Close the drawer** and **Back to your chair** (or Escape) step back. The desk front shows **New** while something found in a drawer lies there unopened. Finding something adds nothing to your findings, and no visitor knocks while you are at the drawers. Which drawers open is a placeholder choice for this demonstration.
- **Correspondence tray (rear wall).** Opens the tray close-up. Letters arrive here, not on the desk, and are marked **Unread** until opened, wherever they are. Read one there or take it to the desk.
- **Reader.** **Previous/Next** turn pages; **A-/A+** change text size; the back button (or Escape) returns to where you opened it. Each book reopens at the page you last viewed. While an inquiry is open, **Add to findings** adds the current page to your findings; on a page already added it reads **In findings: remove**.
- **The Bible.** It stands on the bookshelf from the first day and can be read there or taken to the desk like any book. It opens where you last left it. **Books & chapters** chooses a testament, book, chapter and verse; the buttons at the foot go to the previous or next chapter (on into the next book); **A−/A+** change the text size; the back button (or Escape) returns to where you opened it. On a keyboard, PageUp/PageDown change chapter. Reading is free: nothing in the Bible points to what an inquiry needs.
- **Passages as evidence.** While an inquiry is open (named at the foot of the Bible, "Findings for: …", with **Switch inquiry**), press a verse to select it, then another verse in the same chapter to select the run between them; pressing the first verse again narrows to it or clears it, and **Clear** clears. **Add to findings** adds the selection to that inquiry ("Matthew 2:22–23 (ASV)"); verses already in its findings are marked, and **Remove from findings** takes the selected passage out. A wider passage that includes what is needed serves as well. In the notebook each passage shows its words, **Read in the Bible** (which comes back to the notebook) and **Remove**.
- **Wall map.** Press it to open the map. When there is more than one map, **Next map** shows the next; the wall shows the one you looked at last. Press a marker to inspect that place's note. Inspecting does not answer anything: while an inquiry is open, **Use in findings** makes the inspected place the one in your findings (a blue frame and flag mark it), choosing another replaces it, and **Remove from findings** clears it.
- **Calendar.** Shows the day. Press it to end the day: it asks first, and **Not yet** changes nothing. A new day may bring visitors or post, and the calendar says what arrived and where it is. Days never close or fail an inquiry; nothing has a deadline.
- **Window and door (top right).** When someone is coming, and only while you are at the desk in your chair, a figure passes the window and, a few seconds later, the door shows "Knock, knock!" (with a knock sound). They wait until you answer; nothing interrupts your reading, and nobody else arrives while you are at the door or with a visitor. If you open something or turn to a wall while someone is on the way, the knock waits until you are back at the desk; their profile passes the window only once per visit, so it does not pass again when you return.
- **The door.** Press the door to answer it: you see who is there (their portrait, name and a few words), with several waiting you choose whom to see first. Answering does not let them in. **Invite … in** shows them to the chair across the desk; **Another time** asks them to come back later (they leave word of how to reach them and go home); **Someone else** goes back to the others; **Ask them to wait** closes the door with them still outside.
- **A first consultation.** The visitor sits in the chair in front of the window and asks their question. **Take on the inquiry** records it in your notebook; they leave a way to reach them and go home. **Not now** lets them go home too, leaving word. Either way the chair is empty again when they have gone.
- **Telephone (rear wall).** Lists the contacts visitors have left, with their portraits. For a question you have not yet heard, **Ask … to come and tell you about it** arranges a first consultation; for an open inquiry, **Ask … to come back** arranges a return. Either way they arrive at the office as above, once however often you ask. Asking checks nothing about your findings.
- **A return consultation.** They knock and are met at the door as before; nothing is judged at the door or on the telephone. Seated, the visitor sees your findings for their inquiry, read-only. **Present findings** shows them (a wrong or empty answer leaves the inquiry open and your findings unchanged; you can call again later); **Open notebook** lets you check first and comes back; **Not yet** sees them out.
- **More than one inquiry.** Each received inquiry keeps its own findings, place and hints. Pages you add and places you choose go to the inquiry named in the reader ("Findings for: …") and on the map ("For: …"); **Switch inquiry** there, or **Work on this inquiry** in the notebook, changes it. The same page can be added to more than one inquiry. Presenting findings to a visitor always presents that visitor's inquiry.
- **Going out (Build 016; provisional).** **Go out…** on the office door (only from the chair, with nothing open and nobody at the door or seated) lists the places you can go now, each with one line about it; places not yet open are not listed. **Go** arrives at once (no time passes); **Stay in the office** changes nothing. A place is seen from fixed viewpoints like the office's walls: tabs at the edges lead to its other viewpoints, things to examine and people to speak with are framed in the scene (**New** until looked at), and pressing one opens it; **Write this down** records what can be learned there. Your notes are filed at home (in the correspondence tray), never carried, and something learned can open a way in the office. **Leave…** lists where you can go from there, home always among them. The office is exactly as you left it when you return; nobody knocks while you are away. Escape closes what you opened over a place, never sends you home. The two demonstration places are neutral placeholders (see [schema §12](docs/schema.md#12-places-beyond-the-office-contentlocations-build-016)).
- **Research notebook (green, below the calendar).** Lists received inquiries with each visitor's portrait, what was asked, where each visitor is, and, separately under **Not yet heard**, people you asked to come another time (how to reach them, nothing about their question), and which inquiry research is going to. Your findings show the book, page heading and the opening of each page's text, plus the chosen place; **Remove** and **Clear place** edit them. **Ask for a hint** reveals one authored hint at a time. Nothing in the notebook shows which pages or place are correct.

### The title screen and save slots (Build 017)

The game opens at the title: **Continue** (shown when there is a game to resume; it names the slot and its day), **New game**, **Load game** (when any slot holds something) and **Quit** (desktop only). Escape, or Android's back, steps back.

- **Slots.** Three independent slots. Slot 1 is the ordinary save every earlier build used (`save_slot_1.json`), recognized as it is; slots 2 and 3 are `save_slot_2.json` and `save_slot_3.json` beside it, each with its own backup and recovery exactly as in [Saving](#saving). Each slot shows its name (or "Slot N"), the day, daytime or evening, and when it was saved; nothing about the inquiries.
- **New game.** With no saves it asks for an optional name and begins in slot 1. Otherwise it lists the slots: **Begin here** on an empty one, **Replace…** on a used one, which always asks first and then moves the old files aside (`*.reset.json`), never deleting them. If they cannot be moved, nothing is started and it says so. A new game writes no file until its first action.
- **Load game.** **Open** plays a slot; **Rename** changes its name (shown only in the menu). A slot whose latest save is damaged but has a good backup says so; opening it restores the backup with the usual notice. A slot that cannot be read at all, or comes from a newer version or other content, says so plainly; opening it offers the usual choice (play without saving, or start over), and nothing changes until you choose.
- **Continue** resumes the slot played last, or else the most recently saved one that can be resumed.
- **Back to the title.** The **Title** button near the room's top-left corner (beside Options at the chair, and also available at a wall or the board) saves anything pending and returns to the title. If that save fails you stay in the office and choose **Stay in the office** or **Leave without saving** (your earlier save stays on disk).
- Looking at the menu writes nothing. The names and the slot played last are kept in `slots.json` in the save folder, a menu file separate from the saves; if it is lost or damaged the slots simply show as "Slot N".
- Developer launches (`--save=`, `--no-save`, `--library=`, `--book=`, `--artifact=`, the prepared playtest saves) and running `scenes/office/historian_office.tscn` directly skip the title, as before, and have no Title button.

**Trying it without touching your saves** (about ten minutes, no answers given):

1. Run `godot --headless --path . --import`, then `godot --headless --path . --script res://tools/make_title_demo.gd`. This prepares `user://title_demo/` only: slot 1 "Demo morning" (day 3), slot 2 with a damaged save and a good backup, slot 3 empty. Re-run it to start again.
2. Run `godot --path . -- --slot-folder=user://title_demo/`. Continue should name "Demo morning, Day 3, daytime". Open **Load game**: slot 2 should say its backup will be restored.
3. Continue; do something (open a book, close for the evening); press **Title**. The menu should show the new state. Close the window and run the command again: Continue still resumes it.
4. **New game** → **Begin here** on slot 3, give it a name, do something, return. **Replace…** on slot 1: Cancel should change nothing.
5. Open slot 2: the office restores the backup and says so. Return; slot 2 is now ordinary.
6. Switch between slots a few times: each keeps its own day and desk.
7. Run once with `--resolution 800x360` (and by touch, if you can), and once with `-- --reduced-motion` (the dust in the light stops).

### Options (Build 022)

Press **Options** at the top left of the seated view, or **F10** at any time (also over an open book), for sound, motion, reading text and the window. Changes apply at once and are saved a moment later. **Back** or Escape returns to exactly what was open. They are the player's preferences on this computer, not part of a game: every save slot uses them and no save is changed. They are kept in `preferences.cfg` beside the saves (see [Saving](#saving)).

- **Sound.** A level and a mute for all sound, music, ambience and sound effects, and **Play the knock** to hear them (the screen also says when it played, or that it played silently). The office's only sound is the knock at the door, which follows the sound effects level. Nothing plays music or ambience yet, so those levels are stored for later and can be heard in the options workshop.
- **Motion.** **Reduce motion**: the evening falls at once and turning in the room is instant. Started with `--reduced-motion`, it is on for that run and cannot be changed there, and the saved choice is kept.
- **Reading text.** Smaller, Standard, Larger or Largest: books, letters and the Bible open at that size, and an open one changes at once. A− and A+ still adjust the book in front of you.
- **Display** (desktop). In a window or full screen (borderless, so other windows stay a switch away; choose **In a window** to come back). If the window was set on the command line (`--resolution`, `--fullscreen`, …), it is left alone for that run.
- **Restore defaults…** asks first, then resets every option. Your games are untouched.

If the preferences file cannot be read, or comes from a newer version, the defaults are used and the options screen says so. The file is kept as it is until you change something, and then it is moved aside as `preferences.unreadable.cfg` (or `.unsupported.cfg`). If saving fails, the screen says so, and your choice still applies until you quit.

**Options workshop.** `godot --path . res://scenes/options/options_workshop.tscn` opens an isolated demonstration that reads no save. It adds a demo bus layout for itself only (Music, Ambience, SFX), plays a synthesized arpeggio, soft noise and the knock, and shows each bus's level as a bar with a word for what is sounding. It also has the office's evening light and a sliding card for reduced motion, and a book reader for text size. It uses the same preferences file as the game.

### Acceptance check: the player's preferences (Build 022)

About ten minutes. It uses an isolated preferences file and no save slot, so neither your progress nor your own options are touched (to start again, delete `accept022.cfg` from the save folder):

1. `godot --headless --path . --import` once after pulling (new scripts).
2. **Hear and see.** `godot --path . res://scenes/options/options_workshop.tscn -- --preferences=user://accept022.cfg`. Play the music and the ambience and press Knock. Open **Options (F10)** and move each slider, then mute each one: you should hear each change, and the bar for that bus should follow it.
3. **Motion.** Press **Evening**, then **Turn**: both are animated. Turn on **Reduce motion** and press them again: both happen at once.
4. **Text.** Try every reading size: the book on the right changes at once, without clipping. Repeat with `--resolution 800x360` before `--`. In that run the window option is disabled, with the reason given.
5. **Window.** Choose **Full screen**, then **In a window**. Alt-Tab while in full screen: you should be able to leave and return.
6. **While playing.** `godot --path . -- --no-save --preferences=user://accept022.cfg`. Open a book, press F10 and change the reading size, the knock level and reduced motion. **Back**: the book is still open at the same page and at the new size. Wait for the knock.
7. **Persistence.** Quit, then run the same command again. The options are as you left them, and they are the same in the workshop.
8. **Overrides.** Add `--reduced-motion` after `--`: the option is shown on and cannot be changed, with the reason. Run without it again: your own choice is back.
9. **Defaults and a bad file.** **Restore defaults…** → **Keep my options** changes nothing; **Restore** resets everything. Quit, replace `accept022.cfg` with nonsense, and run again: you get the defaults and a note when the options open. Change something: the nonsense is kept as `accept022.unreadable.cfg`.
10. **Keyboard and touch.** Tab through the options (focus never leaves them), use the arrow keys on a slider, then Escape. Do steps 3 and 4 again by touch if you can.

### Saving

Progress saves automatically after each completed action (a page viewed or added, a place chosen, a book put down, an inquiry received, selected or resolved, a day ended), and anything still pending is written when the window closes, loses focus or the app is paused. A new game creates no file until the first such action. Saving never happens in the middle of a drag.

The ordinary slot is `user://save_slot_1.json`. On Linux that is `~/.local/share/godot/app_userdata/Archivist/`; on Windows `%APPDATA%\Godot\app_userdata\Archivist\`; on macOS `~/Library/Application Support/Godot/app_userdata/Archivist/`. Beside it:

- `save_slot_1.backup.json`: the previous known-good save, replaced only by a save that was itself readable.
- `save_slot_1.tmp`: exists only while a save is being written and checked.
- `save_slot_1.unreadable.json` and `save_slot_1.reset.json`: earlier files kept aside by recovery or by **Start over**. They are never deleted automatically.

Saves record the day, which deliveries have happened (so nothing arrives twice), what is on the desk and what is put away, which letters are unread, each inquiry's findings, the inquiry research is going to, which visitors are expected, at the door or seated, who you asked to come another time, whose contact details you have, and the view that was open (including an answered door). A visitor's walk past the window is not saved: after a restart it simply happens again, once. Saves from Build 003 and Build 004 load with everything they held: an open inquiry's visitor is at home with their contact known, so you can telephone them. Saves from Build 005 load too: a visitor who was seated is still in the chair, and one waiting at the door is met in the doorway when you answer it. Saves from Build 006 load with everything they held, and the Bible is on the shelf, unread, opening at Genesis 1; nothing is marked read or collected for you. Saves also record which Bible chapters you have read (a passage can be added only from a chapter you have opened), the passages in each inquiry's findings, and where the Bible was open. Since Build 008 they also record which faces of photographs and objects you have looked at, the faces in each inquiry's findings, and for each object the face last shown and how each face was enlarged. Saves from Build 007 load with everything they held; the photograph and the new handbook simply appear (in the cabinet and on the shelf), not looked at, and the parcel comes by the morning post on day 5 (at once, if the save is already past it). Since Build 009 they also record the last pair compared (each side's source, its place in it, and how a photograph or object was enlarged there) and, while the comparison is open, where closing it returns; a restart reopens it. Saves from Build 008 load with everything they held and nothing compared. Since Build 011 they also record which way you face (your chair or one of the three walls); a restart puts you there, inside whatever was open. Since Build 012 that can be the working board; a book or object opened from the desk is open over the board. Saves from Build 011 load with the desk exactly as it was (what lies there, where, in what order); one that was reading from the desk reopens over the board. Since the Build 012 correction a comparison holds only what lies on the desk, without a new save version: a save that was comparing from a wall, the notebook, the map or the former reading stand reopens what the comparison would have returned to, and a side that showed something not on the desk offers the choice again; findings and everything read are kept. Since Build 016 they also record where you are (the office, or a place, its viewpoint and what is open there), the places visited, what you looked at there and what you wrote down; a restart puts you back there. Saves from earlier builds load in the office, having been nowhere. If the content has changed so that the saved place or viewpoint no longer exists or is no longer open, you are put back in the office (or where you arrived at that place) with a short notice, rather than the save being refused. Saves from Build 010 load facing the wall where their open view belongs (reading at the shelf: the left wall), or the chair; nothing is found, read or moved for you. The first new save writes the new format and keeps the older file as the backup. A build never overwrites a save from a newer version.

If the save cannot be read, the office restores the backup and says so. If neither file can be used, or the save comes from a newer version or different content, nothing is changed: you choose **Play without saving** (the files stay exactly as they are) or **Start over** (the old files are moved aside, not deleted). If any old file cannot be moved aside, Start over saves nothing, puts back what it moved, and tells you where every file is; you can try again or play without saving. The bottom bar reports when saving is off or a save failed.

### Playtesting the working archive (Build 014)

A short check (about ten minutes, spoiler-free). It starts from a prepared save in a new slot, so your ordinary progress is never touched: day 5, seated, nothing open, the professor's letter and a still-wrapped parcel in the drop box by the door, and a pile of three on the desk.

Run `godot --headless --path . --import` once after pulling (new scripts). Copy `tests/fixtures/playtest_build014.json` into the save folder (see [Saving](#saving)) as `playtest014.json`, then run `godot --path . -- --save=user://playtest014.json`. To start again, copy it once more (delete `playtest014.backup.json` too). The generator is `tools/make_playtest_build014.gd`.

1. Seated, the door shows a small box marked **Post**. Click or tap it: an envelope and a wrapped parcel are listed; nothing inside the parcel is named.
2. **Open the parcel**: its contents appear. Nothing has been read or found.
3. **Take to desk** for the letter; **Put in the cabinet** for the token. The box is empty; the cabinet shows *New*. Escape or *Back* returns to the chair.
4. Turn to the working board. The pile of three shows only its top's buttons, plus **Pile: 3**. Press the edge of a lower book that shows above the top: it opens.
5. Drag a book mostly over another: it snaps neatly one step off. Drag it only slightly over: it lies exactly where dropped. A book dropped on a letter or photograph, or anything on the token, lies free.
6. **Pile: n** lists the pile top-down with **Open**, **To the top**, **Take off** and **Put away**, and **Move the whole pile** (then tap where it should go). Everything works by tap as well as by mouse.
7. Back in the chair the desk shows the same things, in the same order and places. Quit and relaunch: everything, including an open drop box, is exactly as left.

### Acceptance check: beyond the office (Build 016)

About fifteen minutes; spoiler-free (it solves no inquiry). It starts from a prepared save in a new slot, so your ordinary progress is never touched:

1. Run `godot --headless --path . --import` once after pulling (new scripts). Copy `tests/fixtures/playtest_build016.json` into the save folder (see [Saving](#saving)) as `playtest016.json`, then run `godot --path . -- --save=user://playtest016.json --fast-arrivals`. To start again, copy it once more (delete `playtest016.backup.json` too). The save is day 2, seated, nowhere visited, one inquiry open and another visitor still expected, three things on the desk; `tools/make_playtest_build016.gd` regenerates it.
2. **Before leaving.** Note what lies on the desk and where. Move one thing on the working board so you will recognise it, then sit back.
3. **Leave.** Press **Go out…** on the door. Only one place is listed; go there. Was it clear you had left the office, and where you are?
4. **Explore the first place.** Look at everything at the first viewpoint, then use the side tab to the other viewpoint and back. Speak with the person there and write down what you learn. Examine the framed thing at the other viewpoint and write it down too.
5. **On to a second place.** Press **Leave…**: a second place should now be listed. Go straight there (not home). Look around both of its viewpoints. Someone there has something useful to say; write it down.
6. **Save and reload away from home.** With something open at a place, quit (close the window). Run the same command: you should be at the same place and viewpoint with the same thing open. Close it.
7. **Repeat and return.** Go back to the first place, then home. The office should be exactly as you left it: the desk arrangement from step 2, your inquiry, the visitor still expected (and now arriving, since you are back in your chair).
8. **Use what you found.** Your notes are waiting in the correspondence tray (rear wall), marked unread. Something you learned also opens a way at the desk: find it (from the chair) and look at what it holds. Take it to the desk with one of your notes and **Compare** them.
9. **Ways in and out.** Try Escape over a place and over something opened there. While someone is at the door or seated, press **Go out…**: it should say why you cannot leave. Run once with `--resolution 800x360` (or on a touch screen) and do steps 3–5 by touch.
10. Please note whether travel felt like a change of place rather than a menu, whether the notes arriving in the tray felt natural rather than like an inventory, and anything in the placeholder scenes that read as a promise of a real puzzle.

### Playtesting the ringing telephone (Build 019)

A short, spoiler-free check (about five minutes) using an isolated save and synthetic host triggers so your ordinary progress is never touched:

1. Run `godot --path . -- --no-save --telephone-demo --fast-arrivals` (or `--save=user://playtest019.json` if you want to keep office state too).
2. **Incoming call during study.** Open any book on the desk and turn to a second page. Press **Trigger Incoming Call** on the bottom demo bar. Note the synthesized twin-bell ring and the top banner (which never discloses who is calling), while your book stays open underneath.
3. **Answer, identity disclosure, and resume.** Press **Answer**. Note the lifted-receiver illustration and `"Voice on the line"` before the caller identifies herself; advance with **Continue** (or Enter), choose an option, finish the call, and press **Hang up & return**. Your book should reopen at the exact page you were reading.
4. **Decline and recover.** Trigger another incoming call and press **Let ring**. The call is recorded as missed without blocking progress.
5. **Night call & blocking policy.** Toggle **Time: Day** to **Time: Night** and press **Trigger Incoming Call** to hear the late-evening goods-shed call. Also try answering the door to seat a visitor, then trigger a call: it defers silently until the consultation ends, then rings.
6. **Outgoing call.** Once a visitor has left their contact details (for example, ask a visitor at the door to come another time), turn around to the rear wall, open **Telephone**, and press **Telephone conversation: Call Northfold 3 (Henry Ashdown)** to place an authored outgoing call and arrange a visit.
7. **Accessibility & isolated save/reload.** Test **A− / A+** and **Mute** in the call view, **Save Call State** / **Reload Call State** mid-call on the demo bar, and narrow phone-landscape (`godot --path . --resolution 800x360 -- --no-save --telephone-demo`).

### Playtesting the town map (Build 020, isolated prototype)

A standalone scene, separate from the office and its save. It keeps its own slot at `user://town_map_demo.json`.

```bash
godot --path . res://scenes/town/town_map_demo.tscn
```

The options after `--` are `--town-save=user://name.json` (another slot), `--town-no-save`, `--town-map=res://...` and `--town-host=res://...`. A broken plan is shown as a list of problems instead of the map. To check only this build: `godot --headless --path . --script res://tests/run_town_map_tests.gd`.

**Controls.** The plan pans by dragging with the mouse or one finger. It zooms with the wheel, a two-finger pinch or +/−, and **Fit** shows it all. With the plan focused, the arrow keys move a crosshair, Enter marks it, Shift+arrows pan, and 0 fits.

**Acceptance path (spoiler-free).** Use `--town-save=user://town_accept.json` for a fresh slot.

1. Look at the plan. Only your office and the courthouse are marked, and nothing else is named anywhere.
2. **Go to Courthouse.** Someone is mentioned there, and the place appears under "Places to find", but nothing is added to the plan. Ask the way, then **Return to the office**.
3. Choose the place under "Places to find". The directions open beside the plan.
4. Tap a spot that does not fit the directions and press **Establish here**. You get a neutral refusal and a pencil mark. Try a near miss: the answer is the same.
5. Read the directions against the streets and landmarks, tap where they lead, and press **Establish here**. The place is inked on the plan, and your guesses for it are rubbed out.
6. **Go to** it. It hands you a second map. Use **Copy the ringed place onto your plan**: that place is now known but shown as **(closed)**, and you cannot go there.
7. Back at the office, look through the ledger in the tray. You get a sketch that has to be matched to the plan. Locate the place it shows.
8. **Save and restart.** Everything is as it was, and nothing has to be found again. Close the game and launch it again with the same `--town-save=`: the same holds.
9. Tick **Host fact: places shut for the day are open**. The closed place can now be visited. Go there, then **Return to the office**.
10. Zoom, pan and resize the window. The markers stay on their spots.

### Trying the audio workshop (Build 021)

A standalone Audio Workshop demonstrating the underlying audio system with neutral engineering fixtures (not the game's soundtrack), separate from ordinary saves ([details](docs/audio.md), [asset manifest & replacement guide](assets/audio/README.md)). About five to ten minutes of listening on real audio hardware:

1. Run `godot --headless --path . --import` once after pulling. Then launch the workshop: `godot --path . res://scenes/audio/audio_workshop.tscn`. (It writes no save file; demo sliders are temporary—Build 022 owns persistent settings.)
2. **Contexts & day-to-night transition.** The workshop opens in **Office — Daytime** (gentle neutral music signal + room tone). Switch between **Title / Startup**, **Office — Late Afternoon**, and **Alternate Place (Off-site)** to listen to smooth crossfades. Press **Day -> Night Transition**: music should crossfade cleanly into **authored silence** while soft night room ambience continues. Press **Authored Silence (Full Quiet)** or **Fade to Silence** to verify intentional total silence.
3. **Special event & return.** From Daytime or Night, press **Enter Special Event** (switches to the special-event overlay), then **Return from Special Event**: the exact prior context should return smoothly.
4. **One-shot SFX, ducking & overlap handling.** Trigger **Visitor Knock (ducks)** and **Telephone Ring (ducks)**: confirm music/ambience dip briefly, recover cleanly, and the **Accessible visual cue** banner updates. Try **Book Page Turn**, **Paper Handling**, **Office Door Latch**, and **Desk Drawer Slide**. Press **Overlap & Cooldown Burst Test**: confirm rapid repeated triggers are capped without clipping or runaway players (total fixed players stays `12`).
5. **Independent buses & Audio Off.** Move the **Master**, **Music**, **Ambience**, and **SFX** sliders and toggle **Mute** independently; press **Reset Mix Defaults**. Toggle **Audio Off (No-Audio Mode)** and trigger **Telephone Ring**: output stays silent while the accessible visual cue still updates.
6. **Suspend/resume, reload guard & validation.** Toggle **Simulate Suspend** / **Resume Audio** (or switch focus away and back): playback pauses cleanly and resumes without re-triggering cues. Press **Simulate Reload (No Surprise Replay)**: confirm the knock is suppressed. Press **Validate Manifest & Missing-Asset Fixture**: confirm production manifest reports OK and the broken fixture lists its diagnostics.
7. **Ordinary gameplay proof (existing knock intact).** Launch the office with an isolated test slot: `godot --path . -- --no-save --fast-arrivals`. Wait at the desk for a visitor to pass the window and knock: confirm the existing synthesized knock still plays (now routed through the `SFX` bus) alongside the visible "Knock, knock!" door cue.

Automated headless checks (deterministic state, bus routing, missing-asset validation, overlap/cooldowns, reload guard, no-audio mode, office knock routing, and workshop controls) are in `tests/audio_tests.gd` (run with `tests/run_tests.gd`). Headless dummy-driver tests cannot prove audible fidelity; listening on BigMac / real devices remains human acceptance.

### Trying the intern's journal (Build 024)

A standalone demonstration over the demonstration library, separate from the office and its saves ([details](docs/journal.md)). About ten minutes; it gives no answers.

1. Run `godot --headless --path . --import` once after pulling. Then `godot --path . res://scenes/journal/journal_demo.tscn`. It saves only to `user://journal_demo/demo_save.json` (with a backup beside it); add `-- --journal-save=user://journal_demo/another.json` for a fresh slot. **Reset demonstration** starts over (the old files are kept as `*.reset.json`). One inquiry has already been received.
2. **A note about nothing in particular.** **Open journal**, **New note**, give it a heading, write a few lines (try an accent or another alphabet), **Keep changes**. **Close journal**: the desk is as you left it.
3. **A note about the inquiry.** Choose a page on the left and read it; press **Note this in the journal**. The new note already cites the page and is filed under the inquiry. Write something, then **Attach a reference…**: only what you have read or met is listed (the Bible lists only chapters you opened; pick one and narrow the verses). Attach two or three. Keep.
4. **Revisit.** On the note, press **Open** beside a reference; **◂ Back to the journal** (or Escape) returns to the same note and place. Try **Order** (index A–Z), the filter and search.
5. **Edit and delete.** **Edit**, change a word, **Discard changes…**: it asks first. **Set aside** a note; it is under **Set aside (1)**, where **Restore** brings it back and **Delete for good…** asks before removing it.
6. **Relaunch while writing.** Start typing a note and close the window mid-sentence. Run the same command: the journal reopens in the editor with every word, the caret where you stopped.
7. **Days.** **Close for the evening**, then **Turn to day 2**; write another note. Both are there, dated, after **Reload from save**. The top line shows the findings count: notes never change it.
8. **Long text, narrow window, touch.** Paste a very long text (it stops at 20 000 characters and says so). Run with `--resolution 800x360` (before `res://…`): the list and the note show one at a time (**◂ Notes**), and everything is large enough to press by touch. Keyboard: Ctrl+N new, Ctrl+Enter keep, Escape steps back without losing typing.

Automated checks are in `tests/journal_tests.gd` (run with the other headless checks). Typing with a phone keyboard or an input method still needs a device.

### Trying the illustrated interludes (Build 018)

A standalone demonstration, separate from the office and its saves ([details](docs/interludes.md)). About ten minutes; nothing in it belongs to the story.

1. Run `godot --headless --path . --import` once after pulling. Then `godot --path . res://scenes/interlude/interlude_demo.tscn`. It saves only to `user://interlude_demo/demo_save.json`; add `-- --interlude-save=user://interlude_demo/another.json` for a fresh slot, `-- --reduced-motion` to check reduced motion. **Reset demonstration** starts over.
2. **Set a context.** Pick the second document, scroll the reading pane part way, write a short note and put it down.
3. **A recollection.** Press **Recall the evening road**. Read at your own pace: Next, a click or tap on the picture, or Right/Space/Enter; Back or Left returns. On the long third page Next says **More** and scrolls first.
4. **Restart midway.** On the second or third page, close the window (or press nothing and run the command again). It should reopen on the same page; Back still reaches what you read.
5. **Return.** Finish: the same document, scroll position and note should be in front of you, and a margin note at the end of the reading shows the consequence. Recall it again (Skip is now offered, and asks first): the margin note is not repeated.
6. **An unexpected event, at a boundary.** Press **Write a note…**, then **A knock at night**: the bottom line says it is waiting. Put the note down: the knock begins. It offers no Back. Finish it: a sealed letter appears in the document list. Repeat it: still one letter. Make it day: the knock is refused.
7. **Broken content.** **Try a broken sequence** lists what is wrong with it; nothing starts.
8. **Narrow window, touch, keyboard.** Run with `--resolution 800x360` (before `res://…`): the text sits beside the picture and everything is pressable. Try it by touch and with the keyboard alone (Tab, Enter, arrows, Escape).

Automated checks for all of this are in `tests/interlude_tests.gd` (run with the other headless checks).

### Trying encounters in town (Build 025)

A standalone demonstration, separate from the office and its saves ([details](docs/encounters.md)). About ten minutes; the people are fictional placeholders and nothing in it belongs to the story.

1. Run `godot --headless --path . --import` once after pulling. Then `godot --path . res://scenes/encounter/encounter_demo.tscn`. It saves only to `user://encounter_demo/demo_save.json`; add `-- --encounter-save=user://encounter_demo/another.json` for a fresh slot. **Reset** starts over.
2. **A visitor at the door.** In the study, pick a document and scroll part way. Press **A knock at the door**, read on (Continue, Enter or Space), then **Ask him to call another time**: you are back on the same document and scroll, and nothing counts as finished. Press **He calls again**: he is at the door again, with **Earlier** showing only what was already said. Invite him in (or press 1) and talk to the end. A further knock does not replay it.
3. **A boundary.** Press **Write a note…**, then knock: it waits until the note is put down.
4. **Someone away from home.** Go to the **River** and **Walk along the path**. She is described, not named, until she gives her name; if you wish her good afternoon at once, she stays unnamed. Midway, press **Reload** (or close the window and run the command again): the conversation resumes on the same line.
5. **Something heard.** At the **Market**, stop at the apple stall and follow the conversation. **Things heard** lists what she said, and the way to the mill as *heard of, not located*.
6. **An acquaintance.** At the market, **Pass the draper's shop**: Miss Hurst (the same person who may bring the office an inquiry) now has an extra action about the mill because you heard of it. Try again: not today. **Next day**, pass again: a short second greeting, not the first conversation repeated. **People met** lists each person apart from their meetings.
7. **Broken content, keyboard and narrow window.** **Broken example** lists what is wrong with an invalid encounter. Escape steps away from a conversation; 1–3 take actions. Run with `--resolution 800x360` (before `res://…`): everything should be readable and pressable.

Automated checks are in `tests/town_encounter_tests.gd` (run with the other headless checks).

### Trying the filing cabinet (Build 028)

A standalone, read-only demonstration of completed inquiries, separate from the office and its saves ([details, contract and walk-through](docs/filing_cabinet.md)). Run `godot --headless --path . --import` once after pulling, then `godot --path . res://scenes/filing_cabinet/filing_cabinet_demo.tscn` (add `--resolution 800x360` before `res://…` for narrow landscape). Press a drawer, a folder, then a cited source; its way back (or Escape) returns to the same dossier. It reads the synthetic sample in `content/filing_cabinet_sample/` and writes nothing. Automated checks are in `tests/filing_cabinet_tests.gd`.

### Playtesting the day and the night (Build 013)

A short acceptance path (about ten minutes); it gives no answers and needs no inquiry solved. It starts from a prepared save in a new slot, so your ordinary progress is never touched:

1. Run `godot --headless --path . --import` once after pulling (new scripts). Copy `tests/fixtures/playtest_build013.json` into the save folder (see [Saving](#saving)) as `playtest013.json`, then run `godot --path . -- --save=user://playtest013.json --fast-arrivals`. To start again, copy it once more (delete `playtest013.backup.json` too). The save is the morning of day 3, one inquiry open, one visitor still expected, a letter unread in the tray; `tools/make_playtest_build013.gd` regenerates it.
2. **An ordinary day.** Wait at the desk: someone passes the window and knocks. Answer, invite them in, and take on their question (or ask them to come another time). Read the letter in the tray if you like.
3. **The day winds down.** With nobody left to come, does the room look like late afternoon? Press the calendar: it offers to close the office for the evening and says nothing is lost. (Try it once while a visitor is seated: the calendar cannot be reached.)
4. **The evening.** Close for the evening: the room passes through twilight into lamplight. Read the sheet that follows; it may mention something that happened.
5. **Study at night.** Take your time: open books at the board, compare two things, look closely at an object, use the notebook. Nothing should hurry you, nobody should knock, and every reader should be as easy to read as by day. Telephone someone: they should be expected in the morning.
6. **Save and reload at night.** Quit while reading at the board; run the same command: still night, still reading, nothing repeated.
7. **The next day.** Press the calendar and turn to Day 4: daylight returns, and visitors (including anyone you telephoned) arrive again. Close a second evening: nothing should repeat from the first.
8. **Reduced motion.** Run once with `-- --reduced-motion` added: the evening should fall at once.
### Playtesting the working desktop (Build 012)

A short check (about ten minutes); it gives no answers and needs no inquiry solved. It starts from a prepared save in a new slot, so your ordinary progress is never touched:

1. Run `godot --headless --path . --import` once after pulling (new scripts). Copy `tests/fixtures/playtest_build012.json` into the save folder (see [Saving](#saving)) as `playtest012.json`, then run `godot --path . -- --save=user://playtest012.json --fast-arrivals`. To start again, copy it once more (delete `playtest012.backup.json` too). The save is day 3, seated, with four things on the desk, one inquiry open, another visitor still expected, a letter in the tray and no drawer opened yet; `tools/make_playtest_build012.gd` regenerates it.
2. **Two views of one desk.** Before pressing anything, say what lies on the desk and where (left or right, near or far, what is on top of what). Then press the desk: does the board show the same things in the same places? Go back and forth a few times.
3. **Arrange.** On the board, drag one thing over another and move one with **Move** then a tap. Sit back: the seated view should show the new arrangement. Note anything that seemed to jump.
4. **Use the board.** Open a book, look closely at the photograph and press **Compare**, open the **Notebook** from the head of the board: each should close back to the board. Press **Back to your chair** (and try Escape).
5. **Take several things.** At the bookshelf, take two or three books to the desk one after another: you should stay at the shelf each time, with each book now marked as on the desk. Do the same at the tray and in a drawer (find how to open the desk's drawers from the chair). Then look at the desk.
6. **Put away.** On the board, put away a book, a letter and the photograph: each should go home while you stay at the board, with a short note of where it went, and nothing else on the desk should move.
7. **Visitors.** A visitor is still expected: stay at the board a while. Nobody should knock until you sit back. When someone is seated across the desk, try to open the board: it should not open (a provisional choice; please say whether it felt wrong).
8. **Restart.** Quit while reading something opened on the board; run the same command: it reopens over the board, and closing it shows the board with the desk as you left it.
9. **Keyboard, touch, narrow.** Tab to the desk and press Enter; Tab through the board; Escape back. Run once with `--resolution 800x360` (or on a touch screen) and do steps 3, 5 and 6 by touch.
10. Please note whether the seated view and the board read as the same desk, whether anything on the board felt like an inventory rather than a desk, and whether staying at a storage after **Take to desk** felt natural.

### Acceptance check: comparison at the desk (Build 012 correction)

About ten minutes, from a fresh copy of the same save (step 1 above); it gives no answers. Comparison now uses only what lies on the desk.

1. **Seated view.** The lower left corner has no reading stand and nothing in the seated view offers to compare.
2. **What is on the desk.** Press the desk, then **Compare**: each side lists exactly the four things lying on the desk (two books, the Bible, the photograph), nothing from the shelf or tray and no map. Close.
3. **Empty desk.** On the board, put all four away, then **Compare**: nothing is listed, with a short note. Close.
4. **Assemble.** Take one book from the shelf (you stay at the shelf): **Compare** lists that book alone, with a note that another is needed beside it. Take the letter from the tray and something from a drawer: **Compare** lists exactly what you took.
5. **Put away while comparing.** Put a book on one side and the letter on the other; turn a page of the book; close. Put the letter away on the board; **Compare** again: the letter's side is back to choosing, without the letter, and the book is at the page you left.
6. **No way round.** Read a book at the shelf, the letter at the tray, look closely at something at the cabinet or in a drawer, and open something from the notebook: none offers **Compare**, and each still reads and turns as before. The map has no **Compare**.
7. **From the board.** Open a book lying on the board and press **Compare** there: it goes on the left; closing returns to the book, then the board.
8. **Restart.** Leave a pair open and quit; run the same command: the pair reopens at the board as you left it. Your notebook's findings are unchanged throughout.
9. Please note whether the short notes were clear but unobtrusive, and whether gathering things to the desk before comparing felt purposeful rather than tedious.

### Playtesting the room (Build 011)

A short check (about ten minutes); it gives no answers and needs no inquiry solved. It starts from a prepared save in a new slot, so your ordinary progress is never touched:

1. Run `godot --headless --path . --import` once after pulling (new scripts). Copy `tests/fixtures/playtest_build011.json` into the save folder (see [Saving](#saving)) as `playtest011.json`, then run `godot --path . -- --save=user://playtest011.json --fast-arrivals`. To start again, copy it once more (delete `playtest011.backup.json` too). The save is day 3, seated, with one inquiry open, another visitor still expected and a letter just arrived; `tools/make_playtest_build011.gd` regenerates it.
2. **Look around.** Without reading on, find the bookshelf, the post and the telephone. Note how long it took, and whether the ways to turn read as ways to turn rather than as things in the room.
3. **Orientation.** Go all the way round to the left, then to the right, then turn around and come back. At each wall, say where you think the chair is before pressing anything. Did any turn surprise you?
4. **Fixtures on walls.** At each wall open its fixture, then close it: you should be back at that wall. Read the letter at the tray and a book at the shelf; closing each should take you back through the tray or shelf to the wall.
5. **Take and put away.** Take a book from the shelf and a photograph from the cabinet to the desk: each time you should be back in your chair with it, and nothing already on the desk should have moved. **Put away** each: it goes home without you leaving the chair.
6. **Compare from a wall.** At the cabinet, look closely at something and press **Compare**; close the comparison: back to the object, then the cabinet, then the wall. (Build 011 only: since the Build 012 correction a comparison is opened only at the board.)
7. **Visitors.** A visitor is still expected. Stand at a wall for a while: nobody should knock until you are back in your chair, and the figure at the window should not pass a second time. When someone is seated across the desk, try to turn: you should stay in your chair.
8. **Restart.** Quit while reading something at the shelf; run the same command: you should be at the left wall, reading, and closing it returns to the shelf, then the wall.
9. **Keyboard, touch, narrow.** Tab and Enter to the tabs; Escape from a wall. Run once with `--resolution 800x360` (or on a touch screen) and do steps 3–5 by touch.
10. Please note whether the walls read as the same room, whether the tabs ever got in the way of the desk, and whether the arrangement (which fixture is on which wall) felt natural. It is a provisional arrangement, not a floor plan.

### Playtesting the professor's desk (Build 010)

A short check (about ten minutes); it gives no answers and needs no inquiry solved. It starts from a prepared save in a new slot, so your ordinary progress is never touched:

1. Run `godot --headless --path . --import` once after pulling (new artwork). Copy `tests/fixtures/playtest_build010.json` into the save folder (see **Saving** below) as `playtest010.json`, then run `godot --path . -- --save=user://playtest010.json --fast-arrivals`. To start again, copy it once more (delete `playtest010.backup.json` too). The save is day 2 with one inquiry open, another visitor still expected, and no drawer opened; `tools/make_playtest_build010.gd` regenerates it.
2. **Find it.** Without reading on, find how to look at the desk's drawers from your chair. Note whether it was discoverable, and that it never got in the way of the books on the desk.
3. **The whole desk.** Two pedestals of five drawers, a central drawer above the knee space. Try several drawers: a locked one should say so plainly, without hinting at anything more.
4. **Open drawers.** Two drawers open. In one, read what you find and look closely at the other thing (turn it over); come back to the drawer each time. One drawer is empty.
5. **Use what you find.** Take something to the desk, move it, press **Compare** on it, and put it back: it should go back in its own drawer. Nothing should be added to your notebook unless you add it.
6. **Ways back.** Drawer → desk → chair with the buttons and with Escape. Books on the desk, the page you were reading and the day should all be as you left them.
7. **Restart.** Quit while reading something from a drawer; run the same command: it reopens there, and closing it returns to the drawer.
8. **Visitors.** A visitor is still expected: stay in the drawers a while. Nobody should knock until you are back in your chair. When someone is seated across the desk, the drawers should not open.
9. **Keyboard, touch, narrow.** Tab and Enter through the drawers; run once with `--resolution 800x360` (or on a touch screen) and do steps 3–5 by touch.
10. Please note whether the drawer sizes and their arrangement read as a desk, whether "locked" felt plain rather than like a clue, and whether anything seemed to promise a puzzle.

### Playtesting the comparative workspace (Build 009)

A short, targeted check (about fifteen minutes); it does not replay the inquiries and gives no answers. It starts from a prepared save in a new slot, so your ordinary progress is never touched. (It describes Build 009 as built: since the Build 012 correction, comparison is done at the working board with what lies on the desk, there is no reading stand, and maps are not compared.)

1. Copy `tests/fixtures/playtest_build009.json` into the save folder (see **Saving** below) as `playtest009.json`, then run `godot --path . -- --save=user://playtest009.json`. To start again, copy it once more (delete `playtest009.backup.json` too). The save is day 5 with two inquiries open and nothing read or collected; `tools/make_playtest_build009.gd` regenerates it.
2. **Find it.** Without reading on, find how to compare two things from the desk, and from inside a book. Note whether it was discoverable.
3. **Picture beside picture.** Put the mounted photograph beside the book of marks and turn the book to a plate. Enlarge the photograph's side and look closely at a small detail; **Look closely** at the plate within its side; come back to both. The other side should be exactly as you left it each time.
4. **One object, two faces.** Put the wooden token on both sides; turn one side over and enlarge it. The other side keeps the front, as it was. Close the comparison, look at the token in the cabinet: its own face and enlargement are unchanged.
5. **Scripture and history, or a map.** Open the Bible, go to any chapter, press **Compare**, and put the handbook (or a map) on the other side. Move through chapters on one side and pages or places on the other. Close: you are back in the Bible where you were.
6. **Findings.** With the token and a plate side by side, add a face from one side and a page from the other, **Switch inquiry** and add something there, then check the notebook. Remove one from the comparison. Everything should land in the inquiry the bar named at the time.
7. **Reopen and restart.** Leave a pair open and quit; run the same command: the pair reopens as left. Close it, quit and rerun, then press the reading stand: the last pair again.
8. **Keyboard, touch, narrow.** Try Page Up/Down, + and −, **F6** and Escape; run once with `--resolution 800x360` (or on a touch screen) and do steps 3 and 6 again by touch.
9. **Visitors.** Two visitors are still expected: stay in the comparison a while. Nobody should knock or interrupt until you are back at the desk.
10. Please note whether two sources side by side were legible at your screen size, whether it was always clear which side would react to a key, and whether anything (a label, the order of the list) seemed to suggest an answer.

### Playtesting inspectable objects (Build 008)

This script gives no answers; the solution is in the developer notes linked above. Use a new slot so your ordinary progress is never touched:

1. `godot --path . -- --save=user://playtest008.json --fast-arrivals` (delete `playtest008.json` and `playtest008.backup.json` from the save folder first if they exist, or pick a new name).
2. **The cabinet.** Find the small glass cabinet beside the desk and open it. Look closely at what is there without taking on any inquiry. Try **+**, **−**, **Fit**, the wheel or a pinch, dragging, and tapping on the picture; turn it over with the buttons under the title.
3. **One fine detail.** On the front, enlarge the small rectangular stamp at the bottom right of the card mount until it fills much of the screen. Its edges should stay crisp, with no blur or blocky pixels, and you should not be able to drag it out of view.
4. **On the desk.** Take it to the desk; move it, stack a book on it, bring it back to the top, put it away and take it out again. Close and reopen the inspection: it should open on the same face, enlarged where you left it. Quit and run the same command: still so.
5. **Plates.** On the shelf, find the handbook with plates in it. Look closely at a plate and come back to the same page.
6. **The demo inquiry.** Play or end the days until the post brings a parcel, and meet the visitor who comes the same day; take on the inquiry. Work it out from the cabinet and the shelf. Add faces to its findings, remove one, and use **Look again** in the notebook. Ask the visitor back by telephone, try a wrong or incomplete answer first, then the one you believe. The reward should come once.
7. **Restart at awkward moments:** while looking closely from the cabinet, from the desk and from the notebook, and just after adding a face. Run the same command again each time; nothing should be lost.
8. **Narrow window and touch.** Run once with `godot --path . --resolution 800x360 -- --save=user://playtest008.json` (or resize by hand) or on a touch screen: the cabinet, the inspection view (all its buttons), the plate and the notebook should be readable and pressable, and pinch/drag should work by touch.
9. **Completed inquiries.** With at least one inquiry resolved, open the notebook: it should list only the inquiries still under way (and anyone not yet heard). Press **Completed** beside Close, with the mouse and by touch if you can: each resolved inquiry should be there with its visitor, question, the findings you presented and what was said. Use **Look again** (or **Read in the Bible**) on one of them and close it: you should be back in the completed list. Press **Open inquiries** to return.
10. **Who to call.** With some inquiries open and some resolved (and, if you like, someone asked to come another time), open the telephone: the people with an open inquiry should come first, under "Open inquiries", whether they are at home, on their way, at the door or seated; everyone else follows under "Other contacts", with all their details. The usual calls should still be offered, and none for a resolved inquiry.
11. **Zoom, then move on at once.** Looking closely at something with two faces, enlarge it with the mouse wheel or a trackpad pinch and, without pausing, switch to the other face; switch back: the first face should be as you left it, and the other fitted. Do the same and close at once, then reopen: as you left it. Do it once more and quit straight away, then rerun the same command: still as you left it.
12. Please note whether you found the detail you needed without being told where to look, whether zooming felt natural with each input, whether anything (a name, a caption, a description) gave the answer away, and whether any of the rival plates felt unfairly close.

**A Build 007 save.** Copy `tests/fixtures/save_build007_open_inquiry.json` to the save folder as `build007_open.json` and run `godot --path . -- --save=user://build007_open.json`: it should open with the same progress and open inquiry, with the photograph in the cabinet and the handbook on the shelf, neither marked as looked at.

### Playtesting the Scriptures (Build 007)

This script gives no answers; the solution is in the developer notes linked above. Use a new slot so your ordinary progress is never touched:

1. `godot --path . -- --save=user://playtest007.json --fast-arrivals` (delete `playtest007.json` and `playtest007.backup.json` from the save folder first if they exist, or pick a new name).
2. **Free reading.** Before taking on any inquiry, find the Bible on the bookshelf and read it there; take it to the desk and open it again. Try **Books & chapters** in both testaments, a psalm, the end of one book and on into the next with the footer buttons, and **A−/A+**. Pressing a verse should do nothing yet. Close it, reopen it: it should open where you left it. Quit and run the same command: still there.
3. **The first days.** Play the first three days as you like (or simply end them). The third visitor comes on day 4. Take on the inquiry.
4. **Finding and choosing.** Work the inquiry out from the shelf, the Bible and the maps (**Next map** on the map view). In the Bible, select a single verse, extend it to a range, narrow it, clear it; add a passage, remove it, add it again. Check what the notebook shows for it and that **Read in the Bible** takes you there and back.
5. **More than one inquiry.** With another inquiry still open, use **Switch inquiry** in the Bible and add a passage to it; check each inquiry's findings in the notebook stay separate.
6. **Presenting.** Ask the visitor back by telephone, try an incomplete answer first, then a full one. The reward should come once.
7. **Restart at awkward moments:** with the Bible open from the shelf, from the desk and from the notebook, with verses selected, and just after adding a passage. Run the same command again each time; nothing collected should be lost.
8. **Narrow window and touch.** Run once with `godot --path . --resolution 800x360 -- --save=user://playtest007.json` (or resize the window by hand) or on a touch screen: reading, the chapter picker, selecting by tap, scrolling with a drag (which should not select), the notebook and the consultation should all be readable and pressable.
9. Please note whether finding your way around the Bible felt natural, whether selecting verses was clear by touch and by mouse, whether the text size range was enough, whether anything seemed to point at the answer, and whether day 4 felt like the right moment.

**A Build 006 save.** Copy `tests/fixtures/save_build006_open_inquiry.json` to the save folder as `build006_open.json` and run `godot --path . -- --save=user://build006_open.json`: it should open on day 2 with a book open from the shelf, the first inquiry still open with its findings intact, and the Bible on the shelf, unread.

### Playtesting the human encounter (Build 006)

This script gives no answers. Use a new slot so your ordinary progress is never touched:

1. `godot --path . -- --save=user://playtest006.json --fast-arrivals` (delete `playtest006.json` and `playtest006.backup.json` from the save folder first if they exist, or pick a new name).
2. **The empty chair.** Before anyone comes, find the low-backed chair across the desk, in front of the window. Books on the desk should still be reachable where the chair overlaps the top edge.
3. **The window and the door.** Wait at the desk. Note the figure passing the window; when the door knocks, answer it. The person in the doorway should be recognisably the one who passed. Press **Ask them to wait**, then answer again: nothing should have changed.
4. **Inviting in.** Press **Invite … in**. The doorway should fade into the office with the visitor seated in the chair, and their words beside them. Check the desk is exactly as you left it. Take on the inquiry and watch the chair empty as they leave.
5. **Another time.** End the day. When the second visitor knocks, answer and choose **Another time**. Note what they say about how to reach them. Check the notebook (under **Not yet heard**) and the telephone list them, with the same face. End another day: they should not come back on their own.
6. **Calling them.** Use the telephone to ask them to come and tell you about it; ask twice. Only one knock should follow. Invite them in, and this time try **Not now** in the chair, then call them again and take the inquiry on.
7. **Returns.** Ask a visitor back before you are sure, and also once send a returning visitor away at the door with **Another time**: their inquiry should stay open and callable. When seated, present what you have (even nothing), use **Open notebook** and come back, and finally solve both inquiries in either order. Each reward should arrive once.
8. **Restart at awkward moments:** with the door answered, just after inviting someone in, with a visitor seated, after asking someone to come another time, and just after a call. Run the same command again each time. Nobody should be lost, duplicated, or let in without being invited.
9. **Narrow window.** Run once with a small window (`godot --path . --resolution 800x360 -- --save=user://playtest006.json`, or resize the window by hand if your window manager overrides the size) or on a touch screen, and repeat steps 3–4 by touch: everything in the doorway and beside the seated visitor should be readable and pressable.
10. Please note whether the people felt distinct, whether the doorway and the chair made the visits feel more like meeting someone, whether the fade felt gentle or slow, and anything that felt like a dead end or gave too much away.

**Build 005 saves.** Copy `tests/fixtures/save_build005_seated_first.json` to the save folder as `build005_seated.json` (a new name, so no earlier playtest slot is overwritten) and run `godot --path . -- --save=user://build005_seated.json`: it should open with a visitor in the chair and another knocking at the door. `save_build005_door_and_open.json` opens on day 2 with a book open from the shelf and a visitor waiting to be met in the doorway.

### Playtesting the working office (Build 005)

This script gives no answers; the solutions are in the developer notes linked above. Use a new slot so your ordinary progress is never touched (`--fast-arrivals` shortens the wait before a knock; leave it off once to feel the default):

1. `godot --path . -- --save=user://playtest005.json --fast-arrivals`
2. **At the desk, wait.** A figure should pass the window, then the door knocks. Open a book or the shelf while someone is on the way: nobody should knock until you are back at the desk.
3. **First consultation.** Answer the door and invite the visitor in (Build 006 added the doorway). Take on the inquiry. Read the contact details the visitor leaves; check the telephone now lists them, and the notebook says they have gone home.
4. **Use the room.** Open the bookshelf, read a book there and come back to the shelf; take a few books to the desk, overlap them, move them, and **Put away** one you have collected a page from. Its page should stay in your findings, and it should reopen where you left it.
5. **Days and post.** End the day. Meet the second visitor whenever you like. On day 3, check where the calendar says the post went, open the tray, read a letter there, take one to the desk and put it back.
6. **Ask a visitor back** by telephone before you are sure, and present what you have (even nothing). They should leave without giving the answer away; call again later. Check that asking twice does not bring two visits.
7. **Restart at awkward moments:** while someone is passing the window, while someone waits at the door, while a visitor is seated, just after a call, and after putting things away. Run the same command again each time. Nothing should arrive, knock, or be delivered twice, and nothing you did should be lost.
8. Solve both inquiries, in whichever order you like. Each visitor's reward should arrive once, and the telephone should stop offering a solved inquiry.
9. Please note anything that felt like a dead end, anything given away too early, whether the knock delay felt right, and whether the room's layout made sense.

**Old saves.** Copy `tests/fixtures/save_build004_two_open.json` to the save folder above as `playtest004.json` and run `godot --path . -- --save=user://playtest004.json`: it should open on day 3 without a notice, with both visitors at home and reachable by telephone. The same works with `save_build003_in_progress.json`.

For a fresh start, delete `playtest005.json` and `playtest005.backup.json` from the save folder, or use a new name. For a throwaway session, use `-- --no-save`. To try recovery, truncate the slot file in a text editor and restart (the backup is restored with a notice); then also replace the `.backup.json` with `{}` and restart (you are offered the choice).
