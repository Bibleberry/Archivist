# Build 026 laboratory — The Correspondent

> **Build 029:** this laboratory's model is integrated into the game (`engine/correspondence/`, the writing case in the office, replies through the one drop box; schema §14). The game still reads this lab's format. The lab remains as a workbench. See the game's [docs/integration.md](../../docs/integration.md).

A standalone Godot 4.7 project for trying out **outgoing correspondence**: the player writes to someone they legitimately know of, picks one of the authored things to ask, reviews the letter or telegram, dispatches it, and a reply comes back on a later day. The reply goes into a **drop box** and is read only when the player opens it. It is not part of the game. It has no autoloads, and its save is its own file (`user://correspondent.json`); `labs/.gdignore` keeps the game project from importing anything here. No production code or save format changed.

The unspeaking protagonist never writes free text or says invented lines. Each request is an authored *intention*, such as "Ask for a copy of an old register entry", with an authored summary of what the letter says.

All the content is synthetic (`content/correspondence.json`): an invented registry, harbour office and bindery. There is no artwork and there are no fonts: paper and telegram forms are drawn as flat panels, and the telegram uses the system monospace font. Nothing makes a historical claim.

See [docs/integration.md](docs/integration.md) for the authoring contract and how this would join the game.

## Commands

Run from the repository root. Godot 4.7.2 stable is required.

```bash
godot --headless --path labs/correspondent --import
```

```bash
godot --path labs/correspondent
```

Options after `--`: `--save=user://name.json` (another slot), `--no-save` (nothing read or written), `--fresh` (ignore the existing save, start on day 1).

Tests (104 headless checks):

```bash
godot --headless --path labs/correspondent --script res://tests/run_tests.gd
```

## Acceptance path (spoiler-free, about five minutes)

1. Start with `-- --fresh`. Only one correspondent is listed. Choose it, then the request. The letter is shown for review and nothing has been sent yet. Try **Put aside**, then choose the request again.
2. Press **Post letter**, twice in quick succession if you like. The outgoing record should show one letter, awaiting a reply.
3. **End the day (host)**. On day 2 nothing has come, and the letter is still awaiting a reply. A new correspondent is now listed, introduced by the host.
4. Send that correspondent the **telegram**. Note the telegram form. Two requests are now in flight.
5. Close the window and run the lab again (without `--fresh`), or press **Reload save**. Both requests should still be pending, and neither can be sent again.
6. End the day. Both replies should arrive, each once, sealed in the drop box. Their contents should not appear anywhere before you open them.
7. Open one. Read it, then put it down. The other reply should stay sealed. A further correspondent may now be listed: a reply can matter later rather than answer anything now. The outgoing record offers **Read the reply again**.
8. Narrow the window to a phone-landscape shape (around 800 × 450). The panels become tabs (**Write**, **Outgoing**, **Drop box**), and everything should stay legible and reachable.

Please note whether the drafted/sent/replied states read clearly, and whether a sealed reply felt like something you had to open.

## Verification status

The headless suite drives the real scene with pointer events pushed through the viewport, at 1280 × 800 and at 800 × 450. The screenshots were taken under a virtual display (Xvfb, OpenGL 3). Nobody has tried it on a phone or tablet, and nobody has yet played it at a real screen.
