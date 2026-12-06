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
- Try other book content: `godot --path . -- --book=res://path/to/book.json`
- Headless checks: `godot --headless --path . --script res://tests/run_tests.gd` (exit code 0 on success).

Authored, public-safe demonstration content lives under `content/`.
