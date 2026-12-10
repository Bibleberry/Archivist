# The ringing telephone (Build 019 prototype)

Issue: [Bibleberry/Archivist#56](https://github.com/Bibleberry/Archivist/issues/56). A playable prototype of telephone conversations in the office: a call that rings while you study, is answered or let ring, is heard line by line and ends back where you were; calls you place from the existing directory; missed calls that leave a way on; and outcomes handed to the game. It is attached to the real office through a separate demo entry. The ordinary game is unchanged.

## Try it

```sh
godot --headless --path . --import
```

```sh
godot --path . res://scenes/telephone/telephone_demo.tscn
```

Add options after `--`, e.g. `godot --path . res://scenes/telephone/telephone_demo.tscn -- --ring-after=20 --fast-arrivals`.

| Option | Effect |
|---|---|
| `--ring-after=N` | The daytime call is offered N seconds after starting (once). |
| `--save-dir=user://somewhere` | Another directory for the demo's two save files (default `user://telephone_demo/`). |
| `--no-save` | Keep nothing between runs. |
| `--reduced-motion` | Neither the telephone nor the bell shakes. The ring marks and words still show. |
| `--text-scale=1.25` | Starting text size of the call (also A− / A+ in the call). |

The demo never touches the ordinary save slot. On first start it writes `office.json` in its directory: day 1, with Edith Carrow's inquiry already taken on (through ordinary `GameSession` rules) and Miss Carrow gone home, so her number is in the directory. It keeps the telephone's state in `telephone.json` beside it. The **Demo ▸** tab at the bottom left opens the host triggers: **Ring: daytime call (F6)**, **Ring: late call, night only (F7)** and **Reset the demonstration (F8)**. These triggers stand in for the scheduling that Build 015 will provide.

### Acceptance path (about ten minutes, spoiler-free)

1. **A call during study.** Turn left to the bookcase, open a book and turn a page (Page Down). Press **F6**, or open **Demo ▸** and choose the daytime call. The bell rings, the telephone on the rear wall shakes and a card at the top says *The telephone is ringing. Ring 1 of 8.* Keep reading: the book still turns its pages.
2. **Answer.** Press **Answer** or **T**. The room dims and the book stays faintly visible behind. Lines arrive one at a time: **Continue**, Space or Enter. The caller is only *A man's voice* until he says who he is. From then on he is named, but his earlier line keeps the label it had when you heard it. Choose replies by button or with the number keys.
3. **End and return.** At the closing line the button reads **Replace the receiver**. The summary says what the call left (a note on the telephone pad). **Back to your reading** returns you to the same book, at the same page, with focus where it was.
4. **The directory.** Close the book and the shelf, turn to the rear wall and open the telephone. Miss Carrow's ordinary return request is still there. Below it, **Place a call** lists *Telephone the county record office* (unlocked by the call) and *Telephone the school house by the lake* (her contact). The **Telephone pad** lists the note.
5. **An outgoing call and an appointment.** Telephone the school house. The operator asks for the number and the call is put through. Whoever answers is *A woman's voice* until she gives her name. Leave a message asking Miss Carrow to come. The summary reads *Appointment: Edith Carrow will come to the office about “Kell's Crossing”*, and the directory shows her as expected. She then arrives like any visitor, by window, knock and door.
6. **Let a call ring, at night.** End the day with the calendar (**Close for the evening**). Press **F7**. Choose **Let it ring**, or do nothing and wait eight rings. The card says the ringing has stopped and what remains: everyone who left word can still be telephoned. Pressing **F7** again offers nothing, because a call happens once.
7. **A missed call is not lost.** Reset (F8), then press F6 and let it ring. The notice says the exchange may know who rang. The directory now offers *Ask the exchange who rang this morning*. The operator gives the number, and the record office can then be rung for the same information.
8. **Held, not interrupted.** With a visitor at the door (doorway open) or seated across the desk, press F6. Nothing rings. Close the doorway or end the consultation, and the call rings at once.
9. **Restart mid-call.** Answer a call, hear two lines and quit. Run the demo again: the conversation is back at the same line with what you heard. A call that was ringing rings again from its first ring.
10. **Accessibility.** Use A− / A+ in the call, the keyboard throughout (Tab, Enter, Space, 1–4, T), touch (every button is at least 56 px high) and `--reduced-motion`. The ringing is always given in words as well as by sound.

## What was built

| Part | File | Role |
|---|---|---|
| Content | `content/telephone/calls_demo.json` | Five synthetic calls and four parties, as data. |
| Data, loader | `engine/call_data.gd`, `engine/call_loader.gd` | Parsing and validation: ids, speakers, beat links, reachability (every conversation can end), effects, the optional ring asset, and links to library characters and inquiries. |
| Rules | `engine/telephone_line.gd` | The call lifecycle, conversation progress, identity, once-only effects, queue and holding, and the save as plain data with validation. No nodes. |
| Host interface | `engine/telephone_host.gd`, `scenes/telephone/office_telephone_host.gd` | What the line asks of the game: phase of day, whether presentation is blocked, known contacts, character names, and arranging a visit. |
| Save | `engine/telephone_store.gd` | The prototype's own JSON file, written atomically. A save that fails validation is set aside as `.rejected`. |
| Presentation | `scenes/telephone/telephone_call_layer.gd`, `telephone_sounds.gd` | The ringing card, the conversation pad, the summary, keys, text size and synthesized sounds. |
| Demo entry | `scenes/telephone/telephone_demo.tscn/.gd` | The real office, the layer above it, the host triggers and the isolated saves. |
| Small production hooks | `historian_office.gd`, `telephone_view.gd`, `candlestick_telephone.gd` | `HistorianOffice.overlay_open` (a conversation counts as a modal view) and `is_call_presentation_blocked()`. `TelephoneView.extras` / `call_requested` add *Place a call* and *Telephone pad* only when a host supplies them. The fixture can show ringing and a lifted receiver. Without the demo, all of these are inert. |

## Presentation chosen

- **Ringing does not interrupt.** A real telephone rings in the room. It does not stop you reading. The card at the top is small and says it in words (with the ring count and a caption, *[bell ringing]*). Only the card takes the pointer, so the book, inspection or board stays usable. The fixture shakes on the rear wall (only the marks show with reduced motion). The bell is synthesized: two small bells struck about eighteen times a second, 1.6 s on in each 4 s cycle.
- **Answering is lifting the receiver.** The room dims to about 60%, and what was open stays visible behind. The conversation is laid out like a telephone pad beside a drawing of the candlestick with its receiver raised. The room's own telephone shows its receiver off the hook. Lines are attributed above the text: *Operator*, the party as far as known, and *You* (indented, in blue ink). Lines wait for the player. There is no typewriter effect and no timer.
- **Identity is earned.** The other party appears as their voice (*A man's voice*) until a beat with `reveal`. Earlier lines are not relabelled, so the moment of learning who it is stays visible on the pad. An outgoing call is headed by the number you asked for (*Calling The school house by the lake (Lakeside 47)*), because you know whom you rang but not who will answer.
- **Ending is explicit.** **Hang up** is always available. At the closing line it becomes **Replace the receiver**. The summary lists what the call left behind, and **Back to …** names what was open.

## Call lifecycle and rules

```
incoming: offered ─▶ held (while blocked) ─▶ ringing ─▶ connected ─▶ ended (completed | cut_short)
                                                 └──▶ missed (rang out) | let_ring
outgoing: placed from the directory ─▶ connected ─▶ ended
```

- **One call at a time.** An incoming call offered during another waits in a queue and rings when the line is free. Nothing can be placed while a call is ringing or connected.
- **Once only.** An incoming call is offered at most once. Re-offering a call that is ringing, queued or finished is refused. Outgoing calls can be made again.
- **Effects by id.** Effects are `note`, `offer_outgoing` and `request_visit`. Each is applied once, by id, across calls and restarts. A beat that was never reached applies nothing. Hanging up early keeps what was heard and nothing after it.
- **Repeated input.** Continue is refused while a reply is awaited. A second Continue within 0.18 s is ignored, so a double click advances once. Choosing disables all replies at once. Answer, Let it ring and Hang up act only in their own states.
- **Phase of day.** Each call has a `phase` (`day`, `night` or `any`), read from the host (Build 013's `GameSession.is_night()`). The line never changes time. A call held until its phase ends is missed, not rung in the wrong phase.

## Deferral policy (provisional)

**Chosen policy:** a call rings over any reader, close-up, inspection, comparison, map, notebook, calendar or the board. It is held (silent and unseen) while presentation is blocked: a seated consultation, the doorway, a fade, or a notice the player must read (diagnostics, a save problem). It rings as soon as the block clears. Implemented as `HistorianOffice.is_call_presentation_blocked()`.

Reasons: a consultation is the one place where an interruption would break a scene with a person in it. Notices must be read before anything else. Everything else is the player's own work, and a ringing card over it costs nothing, because the work stays open and usable.

Alternatives considered:
- **Ring anyway during a consultation, but refuse Answer**, so the ringing simply runs out. This is more realistic but punishes being busy. It needs authoring that tolerates missing.
- **Let the exchange take a message.** A blocked call is not rung at all, and a note ("Market Town 40 telephoned while you were engaged") goes on the pad with a call back. This is very gentle and loses the moment of the ring.
- **Hold only for the doorway.** A visitor seated across the desk would watch the professor take a call. This is possible as an authored moment, but not as a default.

## Missed calls

A missed call (rang out, or let ring) is recorded and never offered again. Its `on_missed` may leave a note and make an outgoing call available. In the demo, the exchange can say who rang, and that number can then be rung for the same information. Essential progress must never depend on answering. The late call offers only an appointment, and the directory's ordinary return request is always still there. Authoring rule: anything a call conveys that an inquiry needs must also be reachable through a call the player can place.

## Content format

One file of `parties` and `calls`:

- **Party:** `id` (`party_…`), and either `name` or `character_id` (a library character, whose name the library supplies), `role`, `unidentified` (required unless `known_from_start`), `via`, `number`.
- **Call:** `id` (`call_…`), `direction` (`incoming` | `outgoing`), `party`, `label` (outgoing, its directory line), `requires_contact` (outgoing: listed once that character's contact is known), `phase`, `rings` (incoming, 1–20), `ring_sound` (null, or an imported `res://assets/…` AudioStream), `beats`, and `on_missed {note, offer_outgoing}`.
- **Beat:** `id`, `speaker` (`operator` | `party` | `you`), and either `text` or `choices` (replies, `you` only, 1–4, each `{text, next}`). Optional: `next` (default: the following beat), `reveal`, `ringback`, `end` (an outcome such as `completed`), and `effects`.
- **Effects:** `{type: note, id: note_…, text}`, `{type: offer_outgoing, call}`, `{type: request_visit, id: visit_…, case}`.

The loader reports every problem: unknown links, replies spoken by anyone but the player, a last beat that runs off the end, a conversation that can never end, unknown effects, assets or parties. It also reports characters and inquiries missing from the library (`CallLoader.check_links`). Branching is deliberately shallow. There are no variables, conditions, relationship values or free-form input.

## Saving

The demo saves the line to its own `telephone.json` (version 1). The file holds outcomes, applied effect ids, notes, outgoing calls made available, the queue, and a conversation in progress (call, beat, identity established, transcript). A ringing or held call is saved as offered and rings again from its first ring after a restart, because ringing time is presentation. On load every id is validated against the loaded calls. Any problem rejects the whole file, sets it aside, and starts the line afresh with the reason shown in the demo panel. The game's own save format is untouched.

## How it will connect

- **One GameSession.** Joining the game proper will need two steps. First, the line's saved fields become part of `ProgressState`, as a new save version with a pure migration (absent means nothing has happened). Second, the call layer becomes a child of the office, constructed like the other views. `OfficeTelephoneHost` already reads and acts only through `GameSession`.
- **StoryDirector / Build 015.** Its occurrences would call `TelephoneLine.offer(call_id)` (the host trigger here) at their checkpoints. The phase and blocking checks stay here. A narrative "telephone" channel is then just an occurrence whose delivery is a call.
- **Contacts and appointments.** Outgoing calls use the same contacts (`requires_contact`) and the same rule for arranging a visit (`GameSession.request_visit`). The directory's request buttons remain the quick, wordless way to ask someone back. A conversation is the authored way, so nobody is ever reachable only by conversation.
- **Build 018** (illustrated sequences) could open from a call's end, as one more effect type, if wanted.

## Tests

`tests/telephone_tests.gd`, run by `tests/run_tests.gd`, has 150 checks. They cover content validation, the lifecycle, identity, repeated input, missed and let-ring outcomes, phase and blocking, the queue, outgoing calls, cutting short, the save round trip and its rejection, and the office through the demo entry. The office checks use real clicks and keys: a call during study leaves the book open and on its page, keys do not reach the book, a held call rings when the doorway closes, an appointment is arranged, the conversation survives a restart, and text size and accessible names are present. The screenshots in `docs/telephone/` were taken under a virtual display (Xvfb, OpenGL Compatibility renderer, no audio device).

**Not verified by a person:** how the bell sounds (it was rendered, not heard), whether the ringing card is noticed without the sound, screen reader output of the live regions, touch on a real device, and how the pacing feels.

## Evaluation and open creative choices

What works: the ring as an ambient, non-blocking card feels right for the office. The pad layout keeps a whole call readable, and lets the player scroll back to check a number. Withholding the name until the conversation gives it is a small, satisfying moment, and keeping earlier labels shows it happened. A call that ends by putting the receiver down, then *Back to your reading*, makes the return feel deliberate.

Open choices:
- **Art.** The instrument drawing and the dimmed room are placeholders. A close-up of hands and receiver, or of the desk telephone's own surroundings, would be warmer. The ringing card is plain and covers a strip of whatever is at the top of the screen.
- **Voice.** No voice acting. A short filtered "voice texture" (unintelligible murmur) under each party line could sell the line without voicing words.
- **The operator.** The operator is a useful narrator (identity, routing, missed calls). How chatty the exchange should be is a tone decision.
- **Length.** These calls are 5–9 lines. Longer calls may want headings or a pause beat.
- **Who may ring at night** (Build 013): currently only calls authored `night`.
- **Whether letting a call ring should be offered at all**, or only by waiting. Both work now.
- **Whether the pad's notes belong in the notebook.** They are kept apart here so as not to touch findings.

## Provenance

All parties, numbers and lines are invented for the demonstration (`editorial_status: synthetic_demo`). They bear on no inquiry's solution. All sounds are synthesized in code (`TelephoneSounds`). No recorded or third-party audio, art or services are used.
