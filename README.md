# Archivist
An immersive historical research game exploring Scripture, biblical history and the ancient world.

## Project documentation

- [Game design](docs/game_design.md)
- [Technical architecture](docs/architecture.md)
- [Content schema](docs/schema.md)
- [Collaboration and continuity](docs/continuity.md)
- [Demo inquiry: intended reasoning](docs/demo_inquiry.md) (contains the solution)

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

Authored, public-safe demonstration content lives under `content/`. `content/library.json` lists the books, map, visitor and inquiry in the office. Every book, person, place and record in it is synthetic.

### Using the office

Everything works with a mouse or a touch screen. Keyboard focus and Escape are extras, not requirements.

- **Bookshelf (top left).** Each available book has a spine. Press a solid spine to take that book down to the desk. A spine drawn as an outline means the book is already on the desk; pressing it brings that book to the front, even if other books are on top of it.
- **Desk.** Press a book to open it. Drag it to move it, or press **Move** and then tap where it should go. Books stay on the desk, and in the same relative place, when the window is resized.
- **Reader.** **Previous/Next** turn pages; **A-/A+** change text size; **Close** or Escape returns to the office. Each book reopens at the page you last viewed. While an inquiry is open, **Add to findings** adds the current page to your findings; on a page already added it reads **In findings: remove**.
- **Wall map.** Press it to open the map. Press a marker to inspect that place's note. Inspecting does not answer anything: while an inquiry is open, **Use in findings** makes the inspected place the one in your findings (a blue frame and flag mark it), choosing another replaces it, and **Remove from findings** clears it.
- **Office door (top right).** A yellow "Knock, knock!" badge means someone is waiting. Press the door to meet the visitor. **Take on the inquiry** records it in your notebook; **Not now** leaves the visitor waiting. Later the door shows your findings, read-only, with **Submit findings**. A wrong submission leaves the inquiry open and your findings unchanged.
- **Research notebook (green, below the window).** Lists received inquiries and what was asked. Your findings show the book, page heading and the opening of each page's text, plus the chosen place; **Remove** and **Clear place** edit them. **Ask for a hint** reveals one authored hint at a time. **Present findings to …** goes back to the visitor. Nothing in the notebook shows which pages or place are correct.

### Saving

Progress saves automatically after each completed action (a page viewed or added, a place chosen, a book put down, an inquiry received or resolved), and anything still pending is written when the window closes, loses focus or the app is paused. A new game creates no file until the first such action. Saving never happens in the middle of a drag.

The ordinary slot is `user://save_slot_1.json`. On Linux that is `~/.local/share/godot/app_userdata/Archivist/`; on Windows `%APPDATA%\Godot\app_userdata\Archivist\`; on macOS `~/Library/Application Support/Godot/app_userdata/Archivist/`. Beside it:

- `save_slot_1.backup.json`: the previous known-good save, replaced only by a save that was itself readable.
- `save_slot_1.tmp`: exists only while a save is being written and checked.
- `save_slot_1.unreadable.json` and `save_slot_1.reset.json`: earlier files kept aside by recovery or by **Start over**. They are never deleted automatically.

If the save cannot be read, the office restores the backup and says so. If neither file can be used, or the save comes from a newer version or different content, nothing is changed: you choose **Play without saving** (the files stay exactly as they are) or **Start over** (the old files are moved aside, not deleted). If any old file cannot be moved aside, Start over saves nothing, puts back what it moved, and tells you where every file is; you can try again or play without saving. The bottom bar reports when saving is off or a save failed.

### Playtesting the first investigation

Use a separate slot so your ordinary progress is never touched:

1. `godot --path . -- --save=user://playtest.json`
2. The door knocks. Open it, read Edith Carrow's question, and take on the inquiry. Check that the notebook lists it without giving away the answer, and try a hint.
3. Read the shelf books, add pages with **Add to findings**, and choose a place on the map with **Use in findings**. Try a wrong submission at the door first; the inquiry should stay open with your findings intact.
4. Close the game halfway through and run the same command again: the inquiry, your findings, reading positions, desk layout and inspected place should all come back.
5. Solve it (the reasoning is in [docs/demo_inquiry.md](docs/demo_inquiry.md)). Edith's letter should appear on the desk, the door goes quiet, and restarting should not repeat anything.
6. For a fresh start, delete `playtest.json` and `playtest.backup.json` from the folder above, or use a new name such as `--save=user://playtest2.json`. For a throwaway session, use `-- --no-save`.

To try recovery, truncate `playtest.json` in a text editor and restart (the backup is restored with a notice). Then also replace `playtest.backup.json` with `{}` and restart (you are offered the choice).
