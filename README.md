# Archivist
An immersive historical research game exploring Scripture, biblical history and the ancient world.

## Project documentation

- [Game design](docs/game_design.md)
- [Technical architecture](docs/architecture.md)
- [Content schema](docs/schema.md)
- [Collaboration and continuity](docs/continuity.md)

## Development

Godot 4.7.2 (stable), typed GDScript. The project opens and runs at the repository root.

- Run the game: `godot --path .` (or open the project in the editor and press Play).
- Try other content: `godot --path . -- --library=res://path/to/library.json`, or a single book with `-- --book=res://path/to/book.json`
- First run after cloning: `godot --headless --path . --import` (imports the map artwork).
- Headless checks: `godot --headless --path . --script res://tests/run_tests.gd` (exit code 0 on success).

Authored, public-safe demonstration content lives under `content/`; `content/library.json` lists the books and map in the office. Every book, map location and geography in it is synthetic.

### Using the office

Everything works with a mouse or a touch screen; keyboard focus and Escape are extras, not requirements.

- **Bookshelf (top left).** Each book has a spine. Press a solid spine to take that book down to the desk. A spine drawn as an outline means the book is already on the desk; pressing it brings that book to the front, even if other books are on top of it.
- **Desk.** Press a book to open it. Drag it to move it, or press **Move** and then tap where it should go. Books stay on the desk, and in the same relative place, when the window is resized.
- **Reader.** **Previous/Next** turn pages; **A-/A+** change text size; **Close** or Escape returns to the office. Each book reopens at the page you last viewed in this session.
- **Wall map.** Press it to open the map. Press a marker to read that place's note. **Close** or Escape returns to the office; the map remembers your selected place for the session.
