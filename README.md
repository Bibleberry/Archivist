# Archivist
An immersive historical research game exploring Scripture, biblical history and the ancient world.

## Project documentation

- [Game design](docs/game_design.md)
- [Technical architecture](docs/architecture.md)
- [Content schema](docs/schema.md)
- [Collaboration and continuity](docs/continuity.md)
- [Demo inquiry: intended reasoning](docs/demo_inquiry.md) (contains the solution)
- [Second demo inquiry: intended reasoning](docs/demo_inquiry_honest_measure.md) (contains the solution)

## Development

Godot 4.7.2 (stable), typed GDScript. The project opens and runs at the repository root.

- Run the game: `godot --path .` (or open the project in the editor and press Play). This uses the ordinary save slot (see [Saving](#saving)).
- First run after cloning: `godot --headless --path . --import` (imports the map artwork and registers script classes).
- Headless checks: `godot --headless --path . --script res://tests/run_tests.gd` (exit code 0 on success). The tests write only under `user://test_runs/`, delete it afterwards, and fail if the ordinary save slot changed.

Command-line options (after `--`):

| Option | Effect |
|---|---|
| `--save=user://name.json` | Use this save slot instead of the ordinary one. |
| `--no-save` | Play without reading or writing any save. |
| `--library=res://path/to/library.json` | Load other content. Not saved unless `--save=` is also given, so test content never touches your ordinary save. |
| `--book=res://path/to/book.json` | Show a single book. Not saved unless `--save=` is also given. |

Authored, public-safe demonstration content lives under `content/`. `content/library.json` lists the books, map, visitors, inquiries and events in the office. Every book, person, place and record in it is synthetic.

### Using the office

Everything works with a mouse or a touch screen. Keyboard focus and Escape are extras, not requirements.

- **Bookshelf (top left).** Each available book has a spine. Press a solid spine to take that book down to the desk. A spine drawn as an outline means the book is already on the desk; pressing it brings that book to the front, even if other books are on top of it.
- **Desk.** Press a book to open it. Drag it to move it, or press **Move** and then tap where it should go. Books stay on the desk, and in the same relative place, when the window is resized.
- **Reader.** **Previous/Next** turn pages; **A-/A+** change text size; **Close** or Escape returns to the office. Each book reopens at the page you last viewed. While an inquiry is open, **Add to findings** adds the current page to your findings; on a page already added it reads **In findings: remove**.
- **Wall map.** Press it to open the map. Press a marker to inspect that place's note. Inspecting does not answer anything: while an inquiry is open, **Use in findings** makes the inspected place the one in your findings (a blue frame and flag mark it), choosing another replaces it, and **Remove from findings** clears it.
- **Calendar (top, beside the map).** Shows the day. Press it to end the day: it asks first, and **Not yet** changes nothing. A new day may bring visitors or post, and the calendar says what arrived. Days never close or fail an inquiry; nothing has a deadline.
- **Office door (top right).** A yellow "Knock, knock!" badge means someone is waiting; the badge says how many. Press the door to meet the visitor, or, when several are there, choose whom to see (the others wait). The visitor sits across the desk. **Take on the inquiry** records it in your notebook; **Not now** leaves the visitor waiting; **See someone else** goes back to the choice. Later the door shows your findings for that visitor's inquiry, read-only, with **Submit findings**. A wrong submission leaves the inquiry open and your findings unchanged.
- **More than one inquiry.** Each received inquiry keeps its own findings, place and hints. Pages you add and places you choose go to the inquiry named in the reader ("Findings for: …") and on the map ("For: …"); **Switch inquiry** there, or **Work on this inquiry** in the notebook, changes it. The same page can be added to more than one inquiry. Presenting findings to a visitor always submits that visitor's inquiry.
- **New arrivals.** A book or letter that arrives later is laid on the desk with a **New** tag, which goes once you open it.
- **Research notebook (green, below the calendar).** Lists received inquiries and what was asked, and which one research is going to. Your findings show the book, page heading and the opening of each page's text, plus the chosen place; **Remove** and **Clear place** edit them. **Ask for a hint** reveals one authored hint at a time. **Present findings to …** goes back to the visitor. Nothing in the notebook shows which pages or place are correct.

### Saving

Progress saves automatically after each completed action (a page viewed or added, a place chosen, a book put down, an inquiry received, selected or resolved, a day ended), and anything still pending is written when the window closes, loses focus or the app is paused. A new game creates no file until the first such action. Saving never happens in the middle of a drag.

The ordinary slot is `user://save_slot_1.json`. On Linux that is `~/.local/share/godot/app_userdata/Archivist/`; on Windows `%APPDATA%\Godot\app_userdata\Archivist\`; on macOS `~/Library/Application Support/Godot/app_userdata/Archivist/`. Beside it:

- `save_slot_1.backup.json`: the previous known-good save, replaced only by a save that was itself readable.
- `save_slot_1.tmp`: exists only while a save is being written and checked.
- `save_slot_1.unreadable.json` and `save_slot_1.reset.json`: earlier files kept aside by recovery or by **Start over**. They are never deleted automatically.

Saves record the day, which deliveries have happened (so nothing arrives twice), each inquiry's findings, the inquiry research is going to, and the visitor seated across the desk. Saves from Build 003 load as day 1 with everything they held; the first new save writes the new format and keeps the Build 003 file as the backup. A build never overwrites a save from a newer version.

If the save cannot be read, the office restores the backup and says so. If neither file can be used, or the save comes from a newer version or different content, nothing is changed: you choose **Play without saving** (the files stay exactly as they are) or **Start over** (the old files are moved aside, not deleted). If any old file cannot be moved aside, Start over saves nothing, puts back what it moved, and tells you where every file is; you can try again or play without saving. The bottom bar reports when saving is off or a save failed.

### Playtesting the evolving archive (Build 004)

This script gives no answers; the solutions are in the developer notes linked above. Use a separate slot so your ordinary progress is never touched:

1. `godot --path . -- --save=user://playtest004.json`
2. **Day 1.** Meet Edith Carrow and take on her inquiry, or leave her waiting if you prefer. Read freely, including the shelf books' pages that do not seem to matter yet.
3. **End the day** at the calendar. Check that it asks first, that **Not yet** changes nothing, and that confirming moves exactly one day (try pressing twice quickly).
4. **Day 2.** The door should show two visitors. Choose one, then use **See someone else** to meet the other. Take on Henry Ashdown's inquiry whether or not Edith's is finished. Check the notebook lists only inquiries you took on and gives nothing away.
5. With both open, add pages and choose places for each. Watch the "Findings for" line in the reader and "For" on the map, and switch between inquiries there and in the notebook. Add one page to both inquiries; remove it from one and check the other keeps it.
6. **Day 3.** End the day again: something should arrive on the desk, marked **New**, even if neither inquiry is solved. Notice whether anything you read earlier now looks different.
7. Quit at any point and run the same command again. The day, both inquiries, their findings, which one research goes to, the visitor in the chair and any delivery should all come back, and nothing should arrive twice.
8. Try a wrong answer for each inquiry, then solve them in whichever order you like. Solving one should leave the other open with its findings.
9. Please note anything that felt like a dead end, anything given away too early, and whether the day 3 arrival changed how you saw an earlier page.

For a fresh start, delete `playtest004.json` and `playtest004.backup.json` from the save folder above, or use a new name. For a throwaway session, use `-- --no-save`. To try a Build 003 save, copy `tests/fixtures/save_build003_in_progress.json` to that folder as `playtest003.json` and run with `-- --save=user://playtest003.json`.

### Playtesting the first investigation

Use a separate slot so your ordinary progress is never touched:

1. `godot --path . -- --save=user://playtest.json`
2. The door knocks. Open it, read Edith Carrow's question, and take on the inquiry. Check that the notebook lists it without giving away the answer, and try a hint.
3. Read the shelf books, add pages with **Add to findings**, and choose a place on the map with **Use in findings**. Try a wrong submission at the door first; the inquiry should stay open with your findings intact.
4. Close the game halfway through and run the same command again: the inquiry, your findings, reading positions, desk layout and inspected place should all come back.
5. Solve it (the reasoning is in [docs/demo_inquiry.md](docs/demo_inquiry.md)). Edith's letter should appear on the desk, the door goes quiet, and restarting should not repeat anything.
6. For a fresh start, delete `playtest.json` and `playtest.backup.json` from the folder above, or use a new name such as `--save=user://playtest2.json`. For a throwaway session, use `-- --no-save`.

To try recovery, truncate `playtest.json` in a text editor and restart (the backup is restored with a notice). Then also replace `playtest.backup.json` with `{}` and restart (you are offered the choice).
