# Build 029 — The Great Reconciliation: the one game

> **Status:** proposed in one integration PR for [engineering commission #84](https://github.com/Bibleberry/Archivist/issues/84). It is **not merged and not accepted**. No human playtest of the integrated build has been done yet; the acceptance path below is for that.
>
> **Content boundary:** everything in `content/campaign/` is a neutral, synthetic demonstration made for engineering. There is no story, artwork, soundtrack or characterisation in it. The private story and art stay outside the repository (`/private/` is ignored and excluded from exports).

The December 10 production wave produced independent builds and laboratories (#49–#83). They were merged into main one at a time, but they did not yet work together as one game. Build 029 joins them. There is one session, one save, one clock and one story model. The title screen now plays an integrated campaign in which those systems meet. The authoring tools produce content that the game loads through the same loaders.

## 1. Launching

| What | Command |
|---|---|
| First run after cloning | `godot --headless --path . --import` |
| **The game** (title, slots, the integrated campaign) | `godot --path .` |
| Try the title without touching your saves | `godot --path . -- --slot-folder=user://title_demo/` |
| The classic office library, as before (developer launch) | `godot --path . -- --save=user://classic.json` |
| Prepare the campaign's playtest moments | `godot --headless --path . --script res://tools/make_playtest_campaign.gd` |
| Open one moment (bypasses the title and its slots) | `godot --path . -- --library=res://content/campaign/library.json --save=user://playtest_campaign/<moment>.json` |
| All game checks | `godot --headless --path . --script res://tests/run_tests.gd` |

**New game** and **Continue** on the title play `content/campaign/library.json`. That library `succeeds` the classic one (`content/library.json`), so a slot saved by an earlier build opens in the campaign. Nothing is lost: every inquiry, finding, desk position and reading place is kept. The campaign's chapters then begin from where that save stands. Developer launches (`--library=`, `--save=`, `--no-save`, `--book=`, `--artifact=`) and running `scenes/office/historian_office.tscn` directly still use the classic library unless `--library=` names another.

The playtest moments live in `user://playtest_campaign/`, which is separate from the title's slots, the ordinary save and every other playtest folder. Running the tool again resets them.

| Moment | What it is |
|---|---|
| `first_morning` | The first morning, as a new game begins. |
| `telephone` | Monday, one inquiry taken on; the telephone is about to ring. |
| `evening_knock` | Tuesday evening, nothing pending; someone is about to knock. |
| `second_chapter` | Wednesday, the first inquiry resolved: the second chapter, a letter waiting in the drop box, the second inquiry still open. |
| `evening_interlude` | Wednesday evening in the second chapter: the knock left unanswered comes first, then an illustrated interlude. |
| `town` | Wednesday, at the record office, with the town plan in hand. |

## 2. A short human acceptance path (spoiler-free)

About twenty minutes. It gives no answers to the inquiries. Use the prepared moments so you never need to replay from the start.

1. **Begin, save and resume.** Run `godot --path . -- --slot-folder=user://acceptance/`. Choose **New game** and **Begin here**. Take a book from the shelf, press **Title**, then **Continue**: the book is where you left it. The calendar names a weekday ("Monday"), never a day number.
2. **The telephone.** Open the `telephone` moment (an inquiry is already taken on). Take a book to the desk and open it on the working board. The telephone rings over whatever is open, with a banner. **Answer**, follow the conversation to its end and hang up: you are back exactly where you were. Restart the game: it does not ring again.
3. **A knock in the evening.** Open `evening_knock` and close for the evening. A knock comes, with the banner as its visual alternative (try it with sound off in **Options**). Answer it and have the conversation at the door. Close the game halfway through and reopen the same moment: the conversation resumes where it was. Finish it and you are back at your desk.
4. **Letters.** In any moment, turn to the rear wall and open the correspondence tray, then the writing case. Only people you have heard of can be written to. Write and send one letter. Then close for the evening and turn to the next morning: the reply is in the drop box by the door, sealed until you open it.
5. **The second chapter.** Open `second_chapter`. The drop box holds a letter. Your research from the first chapter (notes, desk, findings, the open inquiry) is all still there.
6. **An interlude.** Open `evening_interlude`. A knock comes first: let it pass with **Not now**. The illustrated interlude is then announced. Play it at your own pace: afterwards you are back exactly where you were, and its effects have happened once. An interlude waits while the map or a book is open.
7. **The town.** Open `town`. Speak with the clerk. Leave, open the town plan and find a place you have only heard of: mark where you believe it is, then go there. Speak with someone at a stall. Places that are only heard of, ones whose position is established, and ones you can actually visit all look different on the plan.
8. **The catalogue, journal and archive.** At your chair, use **Catalogue** to search for a word from a book's title. **Find it** turns you to where that book is kept. Also open **Journal** and **Archive**: the archive lists the inquiry resolved in `second_chapter`, with the evidence that was accepted.
9. **Small screens and motion.** Repeat any step with `--resolution 800x360`, and once with `-- --reduced-motion`.

Report anything that blocks, confuses or repeats itself (a doubled knock or ring, an occurrence that never comes, a view that does not return). The point is to find those, not to judge the placeholder content.

## 3. How the game fits together

### One session, one save, one clock

`GameSession` (`engine/game_session.gd`) is the only authority. It now owns everything the separate builds kept for themselves:

- the story (chapters and occurrences);
- telephone calls (completed and missed);
- conversations (encounters);
- interludes;
- the town plan's knowledge;
- outgoing correspondence;
- the post (one drop box for event deliveries, correspondence replies and story letters);
- the filing cabinet's records;
- what people said (heard information);
- the journal.

The weather is derived from authored rules each time it is needed, and never saved. The card catalogue is rebuilt from the session each time it is opened, and never saved.

Time moves only by explicit actions: **Close for the evening** and **Turn to (next weekday)**. Each action, and each action with effects (resolving an inquiry, finishing a call or conversation, opening a reply), runs one checkpoint (`GameSession._checkpoint`):

1. events;
2. the story's chapters and occurrences, with story letters delivered to the drop box;
3. correspondence replies that are due;
4. what the town plan learns.

This repeats until nothing changes. Visitors and desk drawers follow, as before. There is no second clock, scheduler or autosaver: the office's one `Autosaver` writes the one save after any durable change.

### Chapters govern progression; mornings and evenings govern rhythm (#81)

Chapters move forward only on authored conditions: an inquiry resolved, a flag, a chapter's minimum days. A chapter is never entered just because days pass. `min_days_in_chapter` sets a minimum, never a deadline.

The ordinary player interface never shows an accumulating day number. The calendar, the title's slot list, the filing cabinet and the banners name weekdays and the time of day (`engine/calendar_text.gd`). Authoring and debugging tools, such as the story workshop and the studio simulator, still show the count. The #81 inactivity safeguard is deliberately **not** implemented.

Something left unanswered in one chapter is not lost. An occurrence's `chapter` decides when it can become due (only while that chapter is current), but once due it is never dropped: a held knock still comes in a later chapter.

### One condition vocabulary

`Availability` (`engine/availability.gd`, schema §8) is the single predicate used by every system:

- cases, events, drawers and places;
- story chapters and occurrences;
- calls and encounters;
- correspondence recipients and requests;
- weather rules.

Build 015's separate `StoryCondition` is retired, and its keys are now part of `Availability`: `max_day`, `required_open_cases`, `in_chapter`, `chapter_reached`, `min_days_in_chapter`, `after_occurrence` and `at_place`.

### One canonical content schema

A library manifest may now name the integrated systems (`engine/integrated_content.gd`, schema §10): `calls`, `encounters`, `interludes`, `town`, `correspondence`, `weather` and `story`. `IntegratedContent` checks every cross-reference between them and the rest of the library: an occurrence's call, encounter or interlude; a reply's delivery contents; places in the town plan; weather places. A broken file is reported and is not used. A library without these entries plays exactly as before: the classic office library has none of them, and the office then shows no world buttons, banners or town plan.

### Saves (version 14)

`SaveCodec` writes version 14 and reads versions 1–14. `migrate_v13()` adds the new sections empty. Its one exception is `delivered_packages`, which lists the packages of the events already applied (what had arrived). Nothing is invented: no chapter entered, no call made, nobody met. All the real accepted fixtures in `tests/fixtures/` still decode, and every one that the classic library accepts also opens in the campaign (`tests/campaign_tests.gd`).

Title slots, backups and recovery are unchanged, as are the separate preferences file (`preferences.cfg`), the title's `slots.json` and the independent playtest folders.

### The office presents the world (`scenes/office/world_presenter.gd`)

At quiet moments the presenter asks the session for the next occurrence. A quiet moment means: at home, not in a conversation or interlude, nobody seated, nobody at the door, and no map, book or sheet open over the room in a way that would be interrupted. It presents the occurrence according to its kind:

- **Telephone.** The office telephone rings, with one ring sound on the effects bus and the ring banner as its visual alternative. Answered to the end, the call applies its effects once. If it is let ring or hung up early, it rings again when the time of day changes. A returnable call is offered in the telephone's directory, alongside outgoing calls.
- **Knock.** One knock sound, with the banner as its visual alternative. Answered, it becomes the authored conversation at the door. **Not now** holds it, and it knocks again later.
- **Sound.** The authored cue plays through the audio director and the banner captions it.
- **Interlude.** The illustrated, player-paced sequence plays. The exact context (the view, the facing, the open book or map) is restored afterwards, and the interlude's effects apply once.
- **Correspondence.** Story letters do not wait for a quiet moment: they arrive in the drop box at their checkpoint, sealed until opened.

A conversation or interlude under way when the game closes is resumed when it reopens.

The office's music and ambience follow the world: day, evening, away or a special event, through one `AudioDirector` and its four buses. The knock and the telephone use the effects bus, so the volume options and audio-off apply to them. Reduced motion is respected everywhere it was before.

### The world buttons

When a library has these systems, the seated view shows, beneath **Options**: **Journal**, **Letters** (the writing case), **Archive** (the filing cabinet of completed inquiries) and **Catalogue** (the card catalogue). They are provisional buttons: the fixtures have no artwork yet. **Go out…** on the door opens the town plan.

### The town

The town plan (`engine/town/`, `scenes/town/town_plan_sheet.gd`) distinguishes places that are **heard of**, **located** (position established) and **visitable**. Hearing of a place in conversation or a document adds it as heard of. The player establishes its position on the plan. A place is visitable when it is located and its authored availability holds.

Places are seen from fixed viewpoints (Build 016). People are met in conversation at the door, at a place, or on the telephone, and each person has one identity (the library's characters) on every channel.

### The card catalogue

The card catalogue (`engine/catalogue/`, `scenes/office/catalogue_view.gd`) is the Build 023 laboratory's filing rules and model, integrated. It holds cards by title and by author for every book, letter and object the player can legitimately know of: available, not sealed in an unopened parcel, and its drawer found. It also offers a word search.

A card says where the thing is now (on the desk, in the drop box) or where it is kept. **Find it** turns to that place and focuses the thing. The catalogue never reads, moves or compares anything, and it is never saved. The lab's optional subject and alternative-title layer is not integrated.

## 4. Authoring

### Story Studio (`labs/story_studio`)

Story Studio now exports through the game's integrated contracts rather than provisional adapters. An export from it writes:

- `story/story_<slug>.json`: chapters and occurrences;
- `calls/` and `encounters/` files for the conversations;
- interlude references;
- a manifest naming them under the game's keys.

The bridge check (`labs/story_studio/bridge/check_export.gd`) loads the export with the game's own `LibraryLoader` and reports its counts. Capabilities that the game does not support yet are shown honestly as diagnostics in the studio, not exported silently:

- `at_place` and `after_action` conditions are provisional: places are authored in the atlas, not in the studio;
- an `after_occurrence` that points at a post or notice event is flagged as pending.

```sh
godot --path labs/story_studio                                   # the studio
godot --headless --path labs/story_studio --script res://tests/run_tests.gd
```

Its guide is in [labs/story_studio/docs/guide.md](../labs/story_studio/docs/guide.md).

### The Bookmaker (`tools/bookmaker`)

The Bookmaker writes books and letters in the game's own schema (§3). A Bookmaker letter becomes part of the campaign in two steps:

1. List it in the library (`unlocked_by_default: false`).
2. Name it in a delivery: a story correspondence occurrence's `delivery`, an event's `deliveries`, or a correspondence reply's `delivery`.

`tests/campaign_tests.gd` (`_test_bookmaker_letter_in_the_campaign`) does exactly that: a letter made with `BookmakerDraft` is delivered by the story to the drop box, read, and the occurrence acknowledged.

```sh
godot --path . res://tools/bookmaker/bookmaker.tscn
godot --headless --path . --script res://tools/bookmaker/tests/run_bookmaker_tests.gd
```

### The demonstration campaign

`content/campaign/` reuses the demonstration office's books, inquiries and people (`succeeds` the classic library). It adds:

- three chapters;
- six occurrences: a telephone call, an evening knock, a story letter, an interlude, a late call, and a night sound;
- a writing case with two people to write to, one known from the start and one heard of later (one replies by letter, the other by parcel);
- authored weather;
- a town plan of the office and three places in town;
- a parish note that arrives by event.

It was generated with a script during this build, not authored in Story Studio. Story Studio's own sample exports the same kinds of content, and the bridge check proves that path.

### Private material

- `/private/`, `/studio_playtest/` and `/assets/bookmaker_trial/` are ignored by git.
- `private/*`, `studio_playtest/*` and `tests/*` are excluded from every export preset.
- `tests/campaign_tests.gd` checks all three.

Original story and art belong in `/private/` or outside the repository.

## 5. Implemented and future

**Implemented in this build:** everything in §3 and §4.

**Not implemented (future or deliberately left):**

- the #81 inactivity safeguard;
- artwork for the world fixtures (the buttons are provisional);
- the catalogue's subjects and alternative titles;
- a call's position within its lines (a call in progress restarts from its first line after a restart);
- places edited in Story Studio (they are authored in the atlas; `at_place` is provisional in the studio);
- the studio simulator's handling of `chapter_reached` and `min_days_in_chapter` (the game handles both);
- labs that remain labs: Painted World (#52), Examination Studio (#53), and the Correspondent (#71) and Weather Window (#75) workbenches (their engines are integrated; the labs stay as workbenches);
- native exports and physical mobile devices (still unverified).

## 6. Source pull requests

All of these were already merged into main before this build. Build 029 reconciles them; it does not reopen or replace them.

| PR | Build or lab | In the one game |
|---|---|---|
| [#49](https://github.com/Bibleberry/Archivist/pull/49) | 014 Working archive | Stacking and the drop box kept. The drop box is now the one post for events, replies and story letters (`delivered_packages`). |
| [#50](https://github.com/Bibleberry/Archivist/pull/50) | 016 Places | Places kept. Reached through the town plan; conversations at places. |
| [#51](https://github.com/Bibleberry/Archivist/pull/51) | 015 Story workshop | `StoryBook` and `StoryDirector` are the game's story. `StoryCondition` is folded into `Availability`. The workshop scene still runs. |
| [#52](https://github.com/Bibleberry/Archivist/pull/52) | Lab 001 Painted World | Remains a lab (art pipeline; creative boundary). |
| [#53](https://github.com/Bibleberry/Archivist/pull/53) | Lab 002 Examination Studio | Remains a lab. |
| [#66](https://github.com/Bibleberry/Archivist/pull/66) | 017 Title and slots | The title plays the campaign. Classic slots continue in it (`succeeds`). |
| [#67](https://github.com/Bibleberry/Archivist/pull/67) | 020 Town map | The town plan is in the library manifest and opens from **Go out…**. |
| [#68](https://github.com/Bibleberry/Archivist/pull/68) | 018 Interludes | Interlude occurrences, with the exact context restored and effects applied once. |
| [#69](https://github.com/Bibleberry/Archivist/pull/69) | 022 Preferences | Unchanged. Applies to every bus, including the ring and the knock. |
| [#71](https://github.com/Bibleberry/Archivist/pull/71) | 026 Correspondent | `CorrespondenceBook` and `CorrespondenceState` are in the engine, with the writing case and real replies through the drop box. The lab format is still read. |
| [#74](https://github.com/Bibleberry/Archivist/pull/74) | 023 Card catalogue | The catalogue in the office: filing rules unchanged, Find it. |
| [#75](https://github.com/Bibleberry/Archivist/pull/75) | 027 Weather | `WeatherBook` is in the engine, shown in the office window and at places. Authored, independent of the phase of the day, and never over evidence. |
| [#76](https://github.com/Bibleberry/Archivist/pull/76) | 025 Encounters | Conversations at the door and at places, the same people as the library's characters. |
| [#77](https://github.com/Bibleberry/Archivist/pull/77) | Lab 003 Bookmaker | Unchanged contract. Proven delivered by the campaign's story. |
| [#78](https://github.com/Bibleberry/Archivist/pull/78) | 024 Journal | `JournalState` in the save. The journal opens from the seated view. |
| [#79](https://github.com/Bibleberry/Archivist/pull/79) | 019 Telephone | Calls in the manifest: ringing over anything, missed calls held, returnable calls, outgoing calls. |
| [#80](https://github.com/Bibleberry/Archivist/pull/80) | 021 Audio | One `AudioDirector` following the world. The ring and knock on the effects bus, with visual alternatives. |
| [#82](https://github.com/Bibleberry/Archivist/pull/82) | 028 Filing cabinet | Archive records in the save. The cabinet opens from the seated view. |
| [#83](https://github.com/Bibleberry/Archivist/pull/83) | Lab 004 Story Studio | Exports through the integrated contracts, with unsupported capabilities shown as diagnostics. |

## 7. Verification

All runs used Godot 4.7.2 (`4.7.2.stable.official.ed1daf0bf`) in a Linux cloud container. "Headless" means `--headless`. "Virtual display" means Xvfb with the OpenGL 3 renderer, used only for screenshots. No human test was run.

The final counts are recorded in the integration PR. The baseline on main `9ac6e91` did not compile (a parse error in `engine/save_codec.gd`). With that fixed, 138 of 5,666 checks failed; after the baseline fixes in this build, all 5,774 passed.

| Suite | Command | Kind |
|---|---|---|
| Game | `godot --headless --path . --script res://tests/run_tests.gd` | headless; includes pressed controls and layout bounds |
| Town map runner | `godot --headless --path . --script res://tests/run_town_map_tests.gd` | headless |
| Bookmaker | `godot --headless --path . --script res://tools/bookmaker/tests/run_bookmaker_tests.gd` | headless |
| ASV importer | `python3 -I tools/test_import_asv.py` | Python |
| Story Studio and its bridge | `godot --headless --path labs/story_studio --script res://tests/run_tests.gd` | headless |
| Other labs | `godot --headless --path labs/<lab> --script res://tests/run_tests.gd` (Painted World: `res://tests/lab_tests.gd`) | headless; pixel checks skipped |

## 8. Known limitations

- **No human playtest yet.** The integrated build is verified by automated checks and screenshots only.
- **A call in progress restarts from its first line** after the game is closed. Its effects are still applied only once.
- **Unanswered occurrences carry forward.** A chapter-one occurrence left unanswered still comes in later chapters. This is intended (nothing essential is lost) but may feel out of place; authors can bound it with `max_day` or `in_chapter`.
- **The campaign was generated, not authored, in Story Studio.** Its content is a neutral engineering fixture.
- **The world fixtures are buttons.** Journal, Letters, Archive and Catalogue have no artwork or place in the room yet.
- **Story Studio does not edit places or conversations at places.** They are authored in the atlas and encounter files.
- **Native exports and mobile hardware are unverified**, as before.
