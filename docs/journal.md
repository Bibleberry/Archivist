# The Intern's Journal (Build 024)

> **Status:** prototype, isolated from ordinary play. Issue: Bibleberry/Archivist#61.
>
> **Build 029:** integrated. The journal is saved in the one game save (`journal`, version 14) and opens from the seated view (**Journal**) in a library with the integrated systems; what people say in conversation is listed in it. See [integration.md](integration.md). The demonstration below still runs on its own.

A personal research notebook: the player writes down whatever they notice, remember, suspect or want to come back to, whether or not it belongs to an inquiry. It is not the research notebook (received inquiries and their findings), not a case record, not a contact directory and not a history of story occurrences (Build 015). Writing a note never collects evidence, proposes a place, solves or presents anything, unlocks anything or passes time. Nothing in it is generated: no summaries, deductions, task lists or suggestions.

## Pieces

| Piece | File | Role |
|---|---|---|
| State | `engine/journal_state.gd` | `JournalState` with `Entry` and `Reference`: the draft, set aside / restore / delete, ordering, filters, search, text safety, `to_dict` / `from_dict`. Pure data, no scene, no file. |
| References | `engine/journal_references.gd` | `JournalReferences`: one `Provider` per kind, supplied by the host. `for_session(GameSession)` builds read-only providers over the real session; `PendingProvider` stands for a system that does not exist yet. |
| Panel | `scenes/journal/journal_panel.gd` | The full-screen notebook. Every change goes through `JournalState`; it never touches game state and never saves. |
| Demonstration host | `scenes/journal/journal_demo.tscn` | A stand-in desk over a real `GameSession` and the demonstration library, with an isolated save. |
| Tests | `tests/journal_tests.gd` | Run by `tests/run_tests.gd`. |

Nothing in the production office, `GameSession`, `SaveCodec`, `SaveStore` or startup was changed, and the production save version is unchanged (11).

## Notes

- An entry has an optional **heading** (one line, 120 characters), a **body** (plain multiline text, 20 000 characters), an optional inquiry it is **filed under** (chosen by the player from received inquiries; its name is kept for when it can no longer be found), up to 24 **references**, the day it was written and the day it was last changed. At most 400 notes.
- **Text** is kept as typed (any Unicode, newlines, tabs), less control characters; CR/LF become newlines. It is never markup: it is shown in plain `Label`s and a `TextEdit`. Over the limit, the rest is not added and the editor says so.
- **Editing** goes through a draft. Typing changes only the draft, which is saved with the journal, so a relaunch mid-sentence reopens the editor with every word and the caret where it was. **Keep changes** (Ctrl+Enter), Escape, **◂ Notes**, choosing another note and **Close journal** all keep what was typed. **Discard changes…** is the only way to lose typing, and asks first. A new note left blank is not kept.
- **Deleting** is two steps: **Set aside** moves a note to the Set aside list (restorable, unchanged); only there does **Delete for good…** remove it, after a question.
- **Browsing**: by date (the order written) or as an **index** A–Z by heading (or first line); filter by all notes, notes filed under no inquiry, or one inquiry; search heading and body. The journal reopens at the note, scroll position and caret it was left at.

## References

The journal only points; the host decides what it may point at. A provider lists what the player has **legitimately encountered and can reach now**, and resolves a saved reference to one of:

| Status | Meaning | Shown as |
|---|---|---|
| `available` | encountered and at hand | label, **Open** |
| `unavailable` | in the content, but not encountered (or not accessible) | label, why; no Open |
| `missing` | no longer in the content (e.g. after a content update) | the label saved with it, "No longer in the library. Your note is kept." |
| `unsupported` | no provider for the kind, or a pending one | the saved label and the provider's reason |

`attach()` accepts only `available`. A reference keeps the label it had when attached; a stale one never crashes, never deletes the note and is never silently dropped (even an unknown kind is kept). Providers over a `GameSession` (`JournalReferences.for_session`) read only:

| Kind | Target | Offered when |
|---|---|---|
| `page` | page ID | the page was viewed and its book is available |
| `passage` | canonical reference (`asv_matthew_2_1-6`) | its chapter was opened in the available Bible; the picker narrows a chapter to verses |
| `face` | view ID | the face was looked at and its artifact is available |
| `place` | `map_id/pin_id` | the pin was inspected on an available map |
| `person` | character ID | their contact is known or their inquiry was received |
| `conversation` | case ID | the inquiry was received (its first consultation) |

Resolving and opening record nothing: no encounter, no reading position, nothing moved to the desk, nothing offered for comparison (as elsewhere, comparison is only at the board with what lies on the desk). The panel emits `open_requested(reference)` only for an available reference; the host shows it and calls `reopen()`.

## The host contract

```gdscript
var journal := JournalState.from_dict(saved_section).state   # or JournalState.new()
var references := JournalReferences.for_session(session)
journal.changed.connect(save_soon)                           # the host owns saving
panel.open(journal, references, session.progress.day, inquiries)          # or, from a reader:
panel.open(journal, references, day, inquiries, cited_reference, case_id) # "Note this"
panel.open_requested.connect(func(r): show_read_only(r); ...; panel.reopen())
panel.closed.connect(return_to_where_the_player_was)
```

The demonstration debounces typing (0.8 s) and writes at once on every kept change, on leaving the journal, on opening a reference, on a day change and when the window closes, loses focus or the app is paused. It writes one file through the ordinary `SaveStore` (temporary file, read back and validated, backup of the last good save, atomic replace): `{"demo_version": 1, "session": SaveCodec.encode(session), "journal": journal.to_dict(), "host": {...}}`.

`from_dict` refuses something that is not a journal and a journal from a later format (`newer`, so the host can refuse to overwrite it); anything else damaged is repaired and listed in `notices`, keeping the player's words (a duplicated note number is renumbered, an over-long note shortened, a draft whose note is missing kept as a new note).

## Integration notes

- **Persistence.** In production the journal is one more section of the authoritative save (`"journal": journal.to_dict()`, with its own `journal_version`), written by the existing autosaver in the same atomic write; no parallel autosaver. That needs a save version step and a migration that adds an empty journal; it is not done on this branch.
- **Opening.** The office would open the panel from the notebook, from a reader (with "Note this", citing what is open) and from the board, and restore its own view on `closed`, as the demo does.
- **Opening a reference** should open the ordinary reader where the thing is kept (shelf, tray, cabinet, drawer or map), as the research notebook's **Read** / **Look again** do: never at the board, never with **Compare**.
- **Pending systems.** Conversation history beyond the first consultation (Build 015's story occurrences) and town-map places (Build 020) would each register a `Provider` of their own; until then a `PendingProvider` keeps saved references of that kind readable. Options such as text size (Build 022) would feed the panel's font sizes.

## Limits

Headless tests cover the rules, the save contract, isolation from research state, layout at 1152×648 and 800×360, real clicks, taps and key presses. Screenshots were checked under a virtual display. Typing with a phone's on-screen keyboard or an input method (IME composition, autocorrect, dictation) has not been tested: that needs a device. The notebook art (ruled paper drawn in code) is provisional.
