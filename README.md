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
| `--arrival-seconds=N` | A visitor's whole arrival, from their profile appearing at the window to their knock (default 7.5: a pass of up to 3.5 seconds, then 4 seconds). |
| `--fast-arrivals` | The same, 2 seconds, for playtesting. |

Authored, public-safe demonstration content lives under `content/`. `content/library.json` lists the books, map, visitors, inquiries and events in the office. Every book, person, place and record in it is synthetic.

### Using the office

Everything works with a mouse or a touch screen. Keyboard focus and Escape are extras, not requirements. The home view is the professor's desk; everything else is a close-up you open from it, and each close-up has a clear way back.

- **Desk.** Press a book or letter to read it. Drag it to move it, or press **Move** and then tap where it should go. **Put away** returns it to the bookshelf (books) or the correspondence tray (letters); taking it out again puts it back where it lay. Nothing fixed sits on the desk.
- **Bookshelf (top left).** Opens the shelf close-up with every book's title. Press a book to read it there (closing it returns to the shelf), or **Take to desk**. A book already on the desk is drawn as an outline; pressing it goes back to the desk with that book on top.
- **Correspondence tray (left of the desk).** Opens the tray close-up. Letters arrive here, not on the desk, and are marked **Unread** until opened, wherever they are. Read one there or take it to the desk.
- **Reader.** **Previous/Next** turn pages; **A-/A+** change text size; the back button (or Escape) returns to where you opened it. Each book reopens at the page you last viewed. While an inquiry is open, **Add to findings** adds the current page to your findings; on a page already added it reads **In findings: remove**.
- **Wall map.** Press it to open the map. Press a marker to inspect that place's note. Inspecting does not answer anything: while an inquiry is open, **Use in findings** makes the inspected place the one in your findings (a blue frame and flag mark it), choosing another replaces it, and **Remove from findings** clears it.
- **Calendar.** Shows the day. Press it to end the day: it asks first, and **Not yet** changes nothing. A new day may bring visitors or post, and the calendar says what arrived and where it is. Days never close or fail an inquiry; nothing has a deadline.
- **Window and door (top right).** When someone is coming, and only while you are at the desk, a figure passes the window and, a few seconds later, the door shows "Knock, knock!" (with a knock sound). They wait until you answer; nothing interrupts your reading, and nobody else arrives while you are at the door or with a visitor. If you open something while someone is on the way, the knock waits until you are back at the desk; their profile passes the window only once per visit, so it does not pass again when you return.
- **The door.** Press the door to answer it: you see who is there (their portrait, name and a few words), with several waiting you choose whom to see first. Answering does not let them in. **Invite … in** shows them to the chair across the desk; **Another time** asks them to come back later (they leave word of how to reach them and go home); **Someone else** goes back to the others; **Ask them to wait** closes the door with them still outside.
- **A first consultation.** The visitor sits in the chair in front of the window and asks their question. **Take on the inquiry** records it in your notebook; they leave a way to reach them and go home. **Not now** lets them go home too, leaving word. Either way the chair is empty again when they have gone.
- **Telephone (right of the desk).** Lists the contacts visitors have left, with their portraits. For a question you have not yet heard, **Ask … to come and tell you about it** arranges a first consultation; for an open inquiry, **Ask … to come back** arranges a return. Either way they arrive at the office as above, once however often you ask. Asking checks nothing about your findings.
- **A return consultation.** They knock and are met at the door as before; nothing is judged at the door or on the telephone. Seated, the visitor sees your findings for their inquiry, read-only. **Present findings** shows them (a wrong or empty answer leaves the inquiry open and your findings unchanged; you can call again later); **Open notebook** lets you check first and comes back; **Not yet** sees them out.
- **More than one inquiry.** Each received inquiry keeps its own findings, place and hints. Pages you add and places you choose go to the inquiry named in the reader ("Findings for: …") and on the map ("For: …"); **Switch inquiry** there, or **Work on this inquiry** in the notebook, changes it. The same page can be added to more than one inquiry. Presenting findings to a visitor always presents that visitor's inquiry.
- **Research notebook (green, below the calendar).** Lists received inquiries with each visitor's portrait, what was asked, where each visitor is, and, separately under **Not yet heard**, people you asked to come another time (how to reach them, nothing about their question), and which inquiry research is going to. Your findings show the book, page heading and the opening of each page's text, plus the chosen place; **Remove** and **Clear place** edit them. **Ask for a hint** reveals one authored hint at a time. Nothing in the notebook shows which pages or place are correct.

### Saving

Progress saves automatically after each completed action (a page viewed or added, a place chosen, a book put down, an inquiry received, selected or resolved, a day ended), and anything still pending is written when the window closes, loses focus or the app is paused. A new game creates no file until the first such action. Saving never happens in the middle of a drag.

The ordinary slot is `user://save_slot_1.json`. On Linux that is `~/.local/share/godot/app_userdata/Archivist/`; on Windows `%APPDATA%\Godot\app_userdata\Archivist\`; on macOS `~/Library/Application Support/Godot/app_userdata/Archivist/`. Beside it:

- `save_slot_1.backup.json`: the previous known-good save, replaced only by a save that was itself readable.
- `save_slot_1.tmp`: exists only while a save is being written and checked.
- `save_slot_1.unreadable.json` and `save_slot_1.reset.json`: earlier files kept aside by recovery or by **Start over**. They are never deleted automatically.

Saves record the day, which deliveries have happened (so nothing arrives twice), what is on the desk and what is put away, which letters are unread, each inquiry's findings, the inquiry research is going to, which visitors are expected, at the door or seated, who you asked to come another time, whose contact details you have, and the view that was open (including an answered door). A visitor's walk past the window is not saved: after a restart it simply happens again, once. Saves from Build 003 and Build 004 load with everything they held: an open inquiry's visitor is at home with their contact known, so you can telephone them. Saves from Build 005 load too: a visitor who was seated is still in the chair, and one waiting at the door is met in the doorway when you answer it. The first new save writes the new format and keeps the older file as the backup. A build never overwrites a save from a newer version.

If the save cannot be read, the office restores the backup and says so. If neither file can be used, or the save comes from a newer version or different content, nothing is changed: you choose **Play without saving** (the files stay exactly as they are) or **Start over** (the old files are moved aside, not deleted). If any old file cannot be moved aside, Start over saves nothing, puts back what it moved, and tells you where every file is; you can try again or play without saving. The bottom bar reports when saving is off or a save failed.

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
