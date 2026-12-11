# Archivist — Foundational Game Design Document

> **Status:** Foundational Vision (v0.3)
>
> **Genre:** 2D Point-and-Click Historical Investigation / Narrative Research Simulation
>
> **Target Platform:** Native desktop (Linux, Windows, macOS) and mobile (Android, iOS); not a web game
>
> **Development Name:** Archivist (commercial title undecided)

## 1. High Concept

*Archivist* is a tactile, 2D historical investigation game set in an early twentieth-century university office (1920s–1930s is the working period; exact year and institution remain open).

Hired as the assistant to a renowned biblical historian, you arrive on your first day to find your employer has abruptly departed for an archaeological excavation in the Near East. Left alone in a sprawling, cluttered archive—and knowing very little about the Bible yourself beyond basics—you must field research inquiries from students, faculty, museum curators, and the curious public.

Rather than bolting game mechanics onto Bible trivia, **biblical investigation is the game mechanic**. Players do not answer multiple-choice quizzes or level up stats; they develop genuine literacy in biblical geography, chronology, dynasties, and textual connections by physically digging through books, maps, artifacts, and correspondence.

## 2. Core Design Pillars

Every mechanical, narrative, and artistic decision in this project should serve three foundational pillars:

1. **Immersion (*The Office as the World*)**

   Inspired by the environmental design of *Strange Horticulture*, the office is the primary stationary world, and the outside world constantly arrives at its door. Close-up views of documents and objects are part of that office, not separate levels. The office is a cozy, atmospheric, tactile space that evolves over time and feels genuinely good to inhabit.

2. **Accumulation (*Growing Competence & Archive*)**

   Both the physical library and the player's mental model expand over time. A reference book acquired on Day 2 becomes indispensable on Day 12. Progression is measured by what the *player* actually understands, not by arbitrary XP bars.

3. **Recognition (*"Oh, that goes with THAT!"*)**

   The core emotional reward is the sudden click of recognition—realizing that an unexplained inscription from Day 1, a name in an expedition journal from Day 3, and a new atlas from Day 6 all illuminate one another. The game trusts the player to make connections. A task list records actual received inquiries, not hidden discoveries, undiscovered evidence, or a checklist of relationships. Optional player-requested hints are available. Players choose which open inquiries to pursue and may set one aside until more information arrives.

## 3. Premise, Setting & Tone

### The Setting: Interwar Academia (1920s–1930s)

Setting the game in the 1920s or 1930s solves a critical design problem: it eliminates modern digital shortcuts (*"Why don't they just Google or ChatGPT it?"*).

In this era, physical research is a necessity, information travels slowly by post and telegram, and Near Eastern archaeology is an active field of investigation. It provides a rich, tactile toolkit—printed atlases, card catalogs, typed field reports, sepia excavation photographs, and fountain-pen margin notes—while keeping the world grounded and believable.

The Scripture edition is the 1901 American Standard Version (ASV). Use a verified transcription of that edition, preserve its text, and record its source and distribution rights. Historical facts, fictional in-world documents and scholarly interpretations must remain distinguishable in our authoring records. Once the setting year is chosen, the office's knowledge and materials must be plausible for that year.

### The Protagonist: Learning Alongside the Player

You are not a seasoned scholar. You took an administrative research job and were immediately thrown into the deep end.

The protagonist is a **nameless, unspeaking intern**. The player inhabits this role without a named avatar, authored spoken replies or visible walking character. Interactions and submitted findings communicate the player's decisions.

* **Natural onboarding:** The protagonist's ignorance mirrors the player's. Teach controls through the job and provide accessible help where needed, without pretending the player already knows biblical history. When you don't know where Moab is or why there are multiple rulers named Herod, neither does your character.

* **Earned mastery:** Early in the game, you might struggle to distinguish the Sea of Galilee from the Dead Sea. Hours later, you are cross-referencing Assyrian invasions and untangling the divided monarchy—because you actually learned how the archive works.

### The Absent Historian

Your employer is unreachable except through occasional letters and crates shipped from the excavation site. They serve as a narrative anchor—sending rare artifacts, offering cryptic background on the archive, and shaping how visitors treat your office—without ever being available to hand you the answers.

### Educational & Thematic Focus

**This is a historical investigation game, not a devotional or spirituality app.**

The goal is to create an excellent deduction game through investigation of *what is actually in the Bible*, how its texts relate to one another, and the historical, geographical, cultural and political world in which its events occurred. Players explore Scripture to solve the puzzles; the puzzles are not designed as lessons about Scripture. Biblical literacy can emerge through enjoyable play, but the experience is exploration rather than a curriculum, evangelistic instrument or spiritual-formation program. The tone remains scholarly, curious, non-preachy and accessible to players of any background; see the puzzle design principles below. The author's perspective need not be erased to make the game accessible.

## 4. What It Feels Like (Player Experience)

### Fixed Perspectives & Navigation

The normal home view is composed as though the player were seated at the professor's own desk, with the working surface in the foreground and the office beyond it. The professor has told the intern to "just use my desk." The desk is the primary research workspace and the place from which the player receives visitors. Visitors sit in a chair across the desk, rather than standing to deliver a quest. The arrangement should feel like consulting someone in a professor's office.

The office consists of interconnected, interactive fixed-perspective views. Selecting a bookshelf opens its own close-up frame; selecting a book opens the reading view. The same principle applies to other inspectable parts of the office. Navigation changes the view rather than depicting the intern walking, moving a free camera or simulating travel through physical space. Provide a clear way to return to the originating view and ultimately the desk; preserve useful research context across transitions. The precise compositions, transitions and controls remain subject to prototyping and mobile readability testing.

**As implemented (Build 011, provisional).** The office is one room seen from four fixed perspectives. The seated view, facing the desk, the window and the door, is home, and is the only view facing forward: there is no separate standing view of the same wall. From the chair the intern can turn to the left wall, the right wall, or turn around to the rear wall; from a wall, turn a quarter further either way or go straight back to the chair. Modest tabs at the side edges of the screen, each named for where it leads, do the turning; they stay off the desk, and the left edge always turns left, so the way back is always the opposite tab. Turning is quick (a short slide in the direction of the turn), moves nothing and takes no time. The storage fixtures stand against the walls: the bookshelf on the left, the correspondence tray and the telephone at the rear, the specimen cabinet on the right. The window, door, visitor's chair, calendar, notebook, wall map and desk drawers are in the seated view (Build 011 also had a reading stand there for the comparison; the Build 012 correction removed it). Each fixture still opens its ordinary close-up, which returns to the wall it was opened from; taking something to the desk lays it there and, since Build 012, leaves the intern where they are (Build 011 brought them back to the chair). Visitors belong to the seated view: an arrival waits while the intern stands at a wall (without its figure passing the window again), and with someone seated across the desk the intern stays in the chair. The walls' compositions are drawn placeholders, and which fixture stands on which wall is a test arrangement for playtesting, not an approved floor plan.

**As implemented (Build 012, provisional).** The desk is used in two ways, which are one desk. From the chair, the seated view shows the things actually lying on it, in perspective (farther things higher up and a little smaller), where they lie and overlapping as they overlap; it is part of the room and nothing on it is moved, opened or put away there. Pressing the desk (anywhere, or on one of the things lying there) looks down at the **working board**: the same desk seen from above, where things are arranged (dragged, or **Move** then a tap), opened (each closes back to the board) and put away (**Put away** sends a thing home and leaves the intern at the board, saying where it went). The notebook and the comparison are at the head of the board, never on it; the comparison sets side by side only what lies on the desk (see *Comparing Sources*); **Back to your chair** (or Escape) sits back up. The desk drawers are still reached from the seated view, separately. Moving an object never moves the intern: **Take to desk** at the shelf, tray, cabinet or a drawer lays the thing on the desk and leaves the intern where they are, so several things can be taken in a row; things already on the desk stay listed where they are kept, marked as being on the desk. An arrival waits while the intern works at the board, as it does at a wall; with someone seated across the desk the board is not opened (a provisional decision, for playtesting). The perspective and the proxies are drawn placeholders.

**Agreed direction, not implemented.** These were agreed in the Build 011 issue and are recorded here so later builds keep to them. The first three are implemented in Build 012 (above); the rest are not.

- The seated view shows the actual items lying on the desk in perspective, as part of the room. *(Build 012.)*
- A separate overhead **working board** is where items are arranged and used; it is reached from the seated view, not a second desk. *(Build 012.)*
- There is one authoritative arrangement of the desk: the perspective view and the working board show the same items in the same order and relative places, never two separate layouts. *(Build 012.)*
- Items stack deterministically: a dropped item snaps onto or beside what is under it by simple rules (no physics simulation, no settling, nothing sliding off).
- Every movable item is either in its one home (a shelf, a tray, a cabinet, a drawer) or on the desktop. There is no inventory and no carried hand.
- Incoming letters and parcels will arrive in a **drop box** by the door, from which the intern takes them to their homes or to the desk.
- Navigation controls are never placed on the usable workspace; the working area is the player's.

### Atmosphere & Tactility

The office should feel alive through the accumulation of small, grounded details (illustrative, not a required first-release asset list):

* **Visuals:** Warm lamplight on a heavy wooden desk, dust motes floating in afternoon sunbeams, rain streaking down university windows, and evening lighting transitions.

* **Interactions:** Physically dragging documents across the desk, unfolding large maps, flipping book pages, and hovering a magnifying glass over faded inscriptions.

* **Audio:** The soft tick of a wall clock, paper rustling, the scratch of a pen, muffled campus rain, and a sudden knock at the office door.

### Desktop and Mobile Experience

The same office, research materials, inquiries and consequences must work on both desktop and mobile. Do not shrink a desktop interface onto a phone. Landscape is the initial prototype orientation; validate it on actual phones and tablets before committing final artwork. A close-up reading or inspection view can occupy the screen on small devices, with an easy return to the desk and retained reading position. Desktop can offer simultaneous documents where space permits.

Every essential operation must be achievable using either mouse or touch; hover, right-click, keyboard shortcuts and precise dragging must not be the sole means of doing anything. Offer tap/select alternatives where necessary. Provide legible resizable text, adequate touch targets, high-contrast controls, and reduced-motion/audio options as the experience develops. Keep textual evidence as selectable or addressable content rather than baking essential text into artwork. 

### The Value of "Apparently Useless" Things

If every single book, letter, or artifact that enters the office is immediately required to solve the current visitor's problem, the player stops thinking like a researcher and starts thinking like a puzzle-gamer.

To make the archive feel real:

* Some items arrive with no immediate application—their relevance may not become clear for days.

* Some books and letters exist purely to enrich the world, build relationships with recurring visitors, or reward voluntary curiosity.

* The player should never be entirely sure whether a detail is flavor or a crucial piece of a much larger puzzle.

## 5. The Office as a Persistent World

**Beyond the office (accepted direction, December 10, 2026; first form in Build 016).** The office remains the home and principal research environment, but it is no longer the only place in the game: the player can travel to other locations. Each destination is an authored, fixed-perspective interactive environment in the same tradition as the office (a few fixed viewpoints, things to examine, people to speak with), never a free-roaming exploration game: no locomotion, free camera, pathfinding, open world, mandatory map screen or travel simulation. Places become reachable through authored conditions and the story. What is learned elsewhere comes home as the player's own notes, filed where such things are kept, and can open ways in the office; nothing is carried as an inventory. Leaving the office leaves it exactly as it was. Aaron authors the actual destinations, travel circumstances and narrative; how travel is presented, its time and cost, and travel at night remain undecided. This supersedes the assumption below that all play happens in one office; the fixed-camera, tactile, deduction-first principles stand.

Rather than building dozens of locations, we invest deeply in **one evolving environment**. The office on Day 1 will look noticeably different from the office on Day 20 as crates arrive, shelves fill, maps acquire annotations, and ongoing research piles up on the desk.

| Office Object | Functional Purpose | 
| ----- | ----- | 
| **Bookshelves** | Expanding reference library (Scripture, commentaries, histories, dictionaries). | 
| **Writing Desk** | Primary workspace for comparing documents, reading mail, assembling evidence and receiving seated visitors; also a source of the professor's secrets. | 
| **Wall Maps & Globe** | Geographical orientation, tracing journeys, and identifying shifting borders. | 
| **Card Catalog** | Searchable index of the library's accumulated knowledge. | 
| **Filing Cabinet** | Archived records and notes from previous investigations. | 
| **Display Cabinet** | Physical archaeological artifacts (coins, pottery shards, inscriptions). | 
| **Specimen Cabinet** | On the right wall (Build 011; provisional): a glass-fronted cabinet where photographs and objects are kept, and where new ones are put when they arrive (Build 008; a first, minimal form of the display cabinet). |
| **Calendar** | Tracks narrative progression, appointments, and incoming shipments. | 
| **Office Door & Mail Slot** | Brings the outside world in via visitors, letters, and telegrams. | 
| **Correspondence Tray** | On the rear wall (Build 011; provisional), not on the desk: where letters wait, read or unread, until taken to the desk. | 
| **Candlestick Telephone** | On the rear wall (Build 011; provisional): a directory of the contacts visitors have left, used to ask them back. People with an inquiry still under way are listed first. | 
| **Window** | Shows the world outside; a visitor's profile passes it before they knock. | 

### The Bible on the Shelf

From the first day the shelf holds a complete Bible, the 1901 American Standard Version: the edition the whole game uses, every book, chapter and verse of it, with nothing abridged or paraphrased. It is an ordinary resource of the office, not a menu: it can be taken to the desk, put back, and read whenever the intern likes. Reading it is free. It opens where it was last left, moves by testament, book, chapter and verse or simply on to the next chapter (across the end of a book), and its type can be made larger. It never points at an answer: no verse is highlighted, marked or suggested because an inquiry needs it, and opening it to the right chapter is the player's own finding.

A passage becomes evidence only when the player chooses it. With an inquiry under way, the intern selects a verse, or a run of verses within one chapter, and adds it to that inquiry's findings, exactly as a page or a place on the map is added. The notebook and the visitor's chair show the passage with its words and a way back to it in the Bible. A broader passage that includes what is needed serves as well as the exact verses; extra evidence costs nothing; and what was never read cannot be presented. Verses the 1901 edition leaves out of its text keep their numbers and show the edition's note, never the missing words.

The demo inquiry that uses it, "The Road from Egypt", comes on the fourth day, a day after the professor's letter, so that each new thing has a day of its own. It needs a passage of Matthew, a page of a history of the Herods and a place on a sketch map of Palestine, and it is independent of the other two demo inquiries. Its reasoning and sources are in [demo_inquiry_road_from_egypt.md](demo_inquiry_road_from_egypt.md).

### Looking Closely

Some evidence has to be seen rather than read: a photograph and what is pencilled on the back of its mount, a carved token and its worn rim, a plate in a book of trade marks. Each is kept in the specimen cabinet, or lies on the desk like a book, and can be looked at closely whenever the intern likes, with or without an inquiry under way. Looking closely fills the screen with one face of the thing at a time: it can be enlarged to show fine detail that is genuinely in the picture (not a blurred enlargement), moved about, returned to the whole view, and turned over to its other faces. It opens again where it was left. Everything can be done with taps or clicks on large buttons; pinching, dragging and the mouse wheel are extras.

The description beside it only says what anyone can see. Nothing (its name, a caption, a label, a tooltip) says what it is or which inquiry it belongs to; recognising it is the player's work. Looking is not collecting: a face becomes evidence only when the intern adds it to an inquiry's findings, and a face never looked at cannot be presented. A plate in a book is part of its page: it can be looked at closely in the same way, and collecting the page collects it.

The demo inquiry that uses this, "The Grandmother's Token", comes on the fifth day with a small parcel. Its visitor wants to know where a carved wooden token came from; the answer is shown by matching the token's details against one of several similar plates, or against an old photograph already in the cabinet, and the other plates are plausible near-misses. It is independent of the other demo inquiries. Its reasoning is in [demo_inquiry_grandmothers_token.md](demo_inquiry_grandmothers_token.md).

### Comparing Sources

Much historical recognition happens with two things in view at once: a photograph beside a plate in a reference book, the front of an object beside its back, a verse beside a historian's account, a map beside a text. The intern can set any two sources side by side (Build 009) and work with each as freely as alone: turn pages, move through chapters, enlarge and pan, turn an object over, inspect places. Each side keeps its own place, apart from the bookmarks of ordinary reading, so comparing never loses the player's place elsewhere, and the same source may sit on both sides (two pages of one book, two faces of one object).

The workspace offers only what the intern already has, listed plainly by title. It never suggests a pairing, opens a matching page or marks a resemblance; deciding what to compare, and what the comparison shows, is the player's work. Comparing is free: it needs no inquiry, takes no time and does not move the day. Findings are added from either side to the inquiry named above both, exactly as in the ordinary reader, Bible, inspection and map, and nothing is collected by looking. The comparison is a working tool, not a new object on the desk; a later desk-level presentation (a magnifier, a reading stand with real artwork) can replace its look without changing its rules.

**Comparison is done at the desk (Build 012 acceptance correction).** Comparison is an activity at the working desk, with the materials physically there; it is not another way into the archive. Playtesting Build 012 showed that a comparison able to reach everything the intern had ever been given made fetching and arranging things pointless, and offered an overwhelming list. So the intern assembles what a comparison needs: each side offers only the books, letters, the Bible, photographs and objects lying on the desk just then, never what is still in its storage, merely available, read before or noted in the notebook. The comparison opens from the working board (its **Compare**), or from a book, letter or object opened from the board; it returns there. Read where it is kept (the shelf, the tray, the cabinet, a drawer) or from the notebook, a thing can still be read and looked at as before, but offers no **Compare**, and nothing is fetched or moved because comparison was wanted. The seated view has no comparison control. Putting something away takes it out of the comparison: a side that showed it offers the choice again, and the other side stays where it was; nothing learned, collected or read is lost. An empty desk, or one with a single thing, gets a quiet note in the list rather than a refusal. Fixed things in the room have no exemption: the wall map is not compared until it has a physical form that can lie on the desk, which is a later design question. *(As implemented; earlier builds compared from anywhere, with a reading stand in the seated view.)*

### A Working Desk, Not a Display

The desktop belongs to the player's research. Nothing fixed occupies it: no navigation hotspot, tray, telephone, lamp or decorative stationery may cover or intercept the usable surface. Fixed things (shelf, tray, telephone, calendar, window, door) stand around it or against the other walls of the room, and their placement is provisional, to be rearranged with final artwork. The ways to turn to the other walls are at the screen's edges, never on the desk. Books, letters, photographs and objects can be laid anywhere on the desk, stacked, moved, and put back in their home storage (the bookshelf, the correspondence tray or the specimen cabinet) with an explicit action that works with touch; dragging is an extra. Putting something away never loses what was learned from it. Whether a letter has been read is a fact about the letter, not about where it lies.

### Visitors, Consultations and the Telephone

A visitor comes for an **initial consultation**: their arrival is shown from the desk (their own profile passes the window, then a knock). Answering the door is a **doorway encounter**, not yet a consultation: the intern sees who is standing there (portrait, name, a brief greeting) and chooses to invite them in or to ask them to come another time. Invited in, they are seated in the visitor's chair across the desk, in the home view, and set out their question; taking it on is a separate, explicit choice, after which they leave contact details and go home. Someone asked to come another time, at the door or from the chair, also leaves word of how to reach them, so no question is ever lost: it waits, unheard and not yet an inquiry, until the intern telephones to ask them to come and tell it. Visitors do not come back on their own (an automatic reoffer is a possible later choice, not current behaviour). They do not wait outside while the intern researches for days. Each person is one recognisable figure everywhere: at the window, in the doorway, in the chair, in the notebook and beside the telephone. Dialogue stays economical: a greeting at the door, the question in the chair, a few words on leaving. When the intern is ready, the candlestick telephone asks them to come back for a **return consultation**; asking checks nothing and reveals nothing, and an empty or wrong presentation is allowed. A wrong presentation leaves the inquiry open and the visitor can be asked back again; a correct one resolves it once. Arrivals are presented only while the player is at the desk, never interrupt reading or other focused views, and wait at the door until answered. Each visit has one silhouette at the window: stepping away from the desk delays the knock but never replays the pass; there is no deadline or real-time schedule. One visitor sits across the desk at a time. Doorway greetings and returns say what the visitor has come about, never whether the findings are right: findings are judged only when presented in the chair. The intern stays nameless and unspeaking. A means of contact need not be a personal telephone (a school house, a post office, a porter's lodge).

Completed work stays out of the way without being lost. The research notebook opens on the inquiries still under way and the questions not yet heard; resolved inquiries are kept whole in its **Completed** list, one button away: who asked, the question, the findings presented, what the visitor said, and a way back to each piece of evidence. The telephone lists first the people whose inquiries are under way, wherever they are, and then everyone else who left word.

### The Desk as an Archive Within the Archive

The professor's invitation to use his desk does not mean the intern has unrestricted access to it. Most drawers are locked initially. The desk itself contains secrets to discover as the game unfolds, and is a focal point of the professor's absence and mystery as well as the everyday research experience. Visible but inaccessible features can foster curiosity without announcing a quest or revealing hidden evidence. The mechanisms, contents and timing of discoveries are not yet decided.

**As implemented (Build 010, provisional).** From the seated view, the desk's near edge below the working surface leads to a fixed view of the whole desk from the intern's side: two pedestals of five drawers each (two thin, one medium, two large, from the top) and a central pull-out drawer above the knee space. Every drawer can be tried by pointer, touch or keyboard. A locked drawer says plainly that it is locked and nothing more: no hint of why, of what would open it, or of what it holds. An accessible drawer opens in a close view of its own showing what lies in it, or that it is empty. Things found in a drawer are ordinary sources from then on: read or looked at closely with the usual reader and inspection, taken to the desk (and compared there), cited as evidence by the player's own choice, and put back in the drawer they came from. Finding something is not collecting it. Looking at the drawers takes no time; no visitor knocks meanwhile, and the drawers are not opened with a visitor seated across the desk. In the public demonstration only the central drawer and one thin drawer open, holding a neutral departmental notice and a felt pen-wiper (the thin drawer is empty); which drawers open, the desk's construction and its look are placeholder test choices, not narrative decisions. A drawer may become accessible later through an authored condition (a day, a resolved inquiry, a story flag); there are no keys, lock picking or clue trails in this build, and no story event opens a drawer in the demonstration.

A closet or a second room behind an initially locked door is a possible extension, not an established location or release requirement. If included, it follows the same fixed-vantage interaction model; there is no walking simulation. The precise room layout, desk construction, locks, secret contents and final visual assets remain open creative decisions.

## 6. Core Gameplay & Investigation Systems

### The Core Loop

1. **Inquiry Arrives:** A visitor knocks, or a letter/crate arrives with a question, artifact, or conflicting account.

2. **Investigation:** The player consults their library, inspects objects, cross-references passages, and checks maps or chronologies.

3. **Discrimination & Synthesis:** Rather than simple lookup, harder cases require *discrimination*—eliminating plausible alternatives by cross-referencing overlapping attributes (e.g., distinguishing three different Herods, or identifying an ancient coin by its script, metal, royal title, and iconography).

4. **Resolution:** The player submits their findings (arranging evidence, pinpointing a location, reconstructing a timeline, or linking texts).

5. **Expansion:** Solving cases—or simply advancing days—unlocks new books, artifacts, correspondence, and deeper mysteries.

### Progression Without Dead Ends

The loop above is one important pattern, not a requirement that every visitor, letter or discovery become a scored puzzle. A player may read for curiosity, revisit earlier materials and discover connections before an inquiry asks for them.

The task list distinguishes received/open and resolved inquiries; it does not reveal missing evidence or unencountered connections. Hints are optional and contextual. The initial pacing experiment uses explicit in-game day advancement and incoming material, not real-world waiting. An unresolved inquiry must not prevent the player from reaching its own prerequisites. Exact transition rules, visitor scheduling, narrative branching and the longer-term story remain design experiments.

### Day and Night — The Daily Rhythm

**Accepted design direction (December 10, 2026; not yet implemented).** Each in-game day has two distinct gameplay phases, expressed through the changing artwork and atmosphere of the same persistent office. This is a central gameplay mechanism, not merely a lighting effect.

- **Day:** The ordinary period for receiving and inviting visitors, consultations and other outward-facing activities. As the day's available activities are exhausted, the office passes through twilight into evening. The precise conditions for this transition remain open.
- **Night:** An unhurried period for solitary research, examining and comparing evidence, reflection and preparing for the following day. The player may remain in this phase as long as desired. The intended experience evokes the long, absorbing hours of scholarly study after dark; do not impose a real-time deadline or automatically end the player's study.
- **Occasional nighttime events:** Night is not guaranteed to be uneventful. Rare, unexpected occurrences exclusive to this phase may interrupt the ordinary quiet (for example, an unexpected visitor or an unfamiliar sound). Preserve their capacity to surprise rather than announcing a nightly event checklist. Specific events, frequency, triggering and narrative content remain to be authored.
- **Visual identity:** Daylight, twilight and lamplight should give the same office distinct emotional qualities while preserving its recognizable spatial identity and working continuity. The environment may be darker and more atmospheric at night, but the evidence and reading/inspection interfaces must remain comfortable and legible. The emerging painterly art direction is encouraging, not a finalized style or production pipeline.

The distinction does not establish that research is forbidden during the day or that all inquiries must be resolved before evening. Preserve the existing principle that unresolved inquiries cannot block their own prerequisites. How the player starts the next day, how availability is represented, the detailed treatment of exceptional nighttime arrivals and the technical state model remain to be designed. No implementation assignment is implied by this decision.

**As implemented (Build 013, provisional; issue #42).** The phase is a saved fact of the day, changed only by the player at the calendar on the wall:

- **Entering the evening.** In daytime the calendar offers **Close for the evening**. It is always available except while a visitor sits across the desk (a consultation is never cut short); it never asks that any inquiry be received, resolved or presented, or that anything be read. When nobody is left to come today (no visitor expected, at the door or seated), the room takes on a faint late-afternoon cast and the calendar notes that the day's callers have come and gone: a cue, not a push; the evening never begins by itself. Anyone still waiting at the door is asked to come back in the morning, and anyone expected comes in the morning, in the same order; nothing about their inquiry, deferral or contact changes.
- **The night.** A short twilight passes into lamplight (at once with `--reduced-motion`). Nobody knocks or passes the window; the telephone still takes messages, and those telephoned come in the morning. Everything else works as by day: reading, inspecting, comparing, the notebook, the drawers, taking things to the desk. There is no timer: the night lasts until the player turns the calendar to the next day.
- **Next day.** At night the calendar offers **Turn to** the next morning (named by its weekday since Build 029); the morning post and new visitors arrive as before.
- **Night events.** One-shot events may be restricted to the night (`"phase": "night"` in their availability). The demonstration has one, deliberately modest and early: on the first evening of day 3 or later, a note from the night porter is pushed under the door and appears, unread, in the correspondence tray. It happens once, is told on the evening sheet without saying why it matters, and is placeholder content.
- **Look.** Daylight, late afternoon, twilight and lamplight are placeholder treatments of the same room and window (a multiplied shade, a warm pool of lamplight, a changing sky). The working board, under the lamp, is darkened least; books, letters, objects, the Bible, maps, comparisons, the notebook and every notice are drawn above the light and are unchanged at night.

Alternatives considered and left open: entering the evening automatically once the day is exhausted (rejected for now: it takes the choice away and could interrupt reading); a separate lamp or door control instead of the calendar (possible later; the calendar already owns the passage of time); refusing the evening while someone waits at the door (rejected: it would make a waiting visitor a prerequisite); letting visitors queue at the door overnight (rejected: it contradicts "nobody knocks at night"). The policy is code in one place (`GameSession.begin_night`, `advance_day`) and can be changed without a save change.

### Puzzle Design Principles

Archivist must stand on its merits as a deduction game. Biblical scholarship supplies the substance of the puzzles; knowledge gained through play is a consequence of enjoyable investigation, not a lesson the player must complete. Atmosphere, art and narrative reinforce good puzzles but cannot compensate for weak ones.

**Scholarly posture and scope.** Approach Scripture as divine revelation within a Christian understanding, without requiring the player to share that conviction or preaching at them. Investigate the richness, meaning, connections and historical world of Scripture, not whether Scripture is trustworthy. Textual-variant adjudication, reconstruction of allegedly corrupted biblical passages, and disputes over biblical reliability or supernatural historicity are outside the puzzle direction. This is a creative scope decision, not a judgment against the legitimate study of textual transmission. Equally, do not make investigations apologetic exercises with predetermined doctrinal conclusions. Compare passages for literary, historical and thematic insight. Verify historical claims, distinguish evidence from inference and fiction in authoring records, and do not force contested scholarly claims into uniquely correct answers.

**Design for earned discovery.**

- Start with a compelling question, unexplained detail or apparent puzzle, not an academic topic dressed up as a task. Interesting information is not necessarily interesting to solve.
- Give the player the premises and accessible reference tools needed to reason independently, without requiring prior biblical knowledge, language study, outside searches or rote recall.
- Favor recognition, elimination, decipherment, reconstruction, association and recontextualization. A strong investigation asks the player to make a meaningful inference rather than merely locate the matching term. Let the player own the moment of discovery.
- Use multiple independent clues where they genuinely constrain plausible alternatives. Combine disciplines when the combination is meaningful; do not prescribe a minimum number of sources or steps for every case.
- Make revisiting and comparing encountered information cheap. Preserve tactile delight while minimizing navigation, forced transcription, repetitive lookup and bookkeeping. Organization should be enjoyable and optional where it does not itself constitute the deduction. Memory aids must not automatically expose undiscovered relationships or answers.
- Let players form, test and revise hypotheses without punitive failure. Validate the conclusion or demonstrated connection fairly, accepting equivalent supported findings and extra evidence. Avoid answer-by-cycling incentives without substituting mandatory batch submissions or repetitive forms for reasoning. Provide optional, nonpunitive hints that help reasoning without prematurely giving away the discovery.
- Build difficulty through richer evidence relationships, competing plausible hypotheses and combinations of familiar tools, not obscure prerequisites, poor legibility, time pressure or unrelated dexterity tasks.
- Progress through acquired understanding: recognizing a familiar name, script, place or pattern later should feel rewarding because the player has actually become more competent. Keep references available rather than forcing memorization. Preserve useful earlier evidence and allow discoveries before they are requested.
- Vary the rhythm and scale of play: small discoveries (such as a decoded word), complete investigations combining discoveries, and overarching mysteries developing across the campaign. Not every interaction must be a scored puzzle or advance the central plot. The office, correspondents and archive are worth inhabiting in their own right.

**Author before engineering.** A functioning instrument or validator is not proof of an enjoyable puzzle. Develop the question, evidence, plausible alternatives, reasoning path and intended discovery before committing to bespoke systems. Where practical, test the puzzle with paper reference materials or a minimal playable prototype before spending on polished implementation. Use blind playtesting with people unfamiliar with the answer, including those without biblical expertise. Observe whether they reason, recognize connections and want to keep investigating; distinguish deduction difficulty from interaction difficulty and answer-validation failures. A good puzzle need not produce an audible reaction or conform to arbitrary timing targets.

**Research directions, not commissioned mechanics.** Promising families include linguistic decoding and contextual word study; artifact and inscription identification or reconstruction; geography and itinerary reconstruction; people, kinship and other relationships; chronology; visual scene identification and material culture; and literary and intertextual deduction, including imagery, patterns and allusions. Provenance and forgery investigation may serve narrative mysteries without putting Scripture itself on trial. These families share reusable actions (inspect, compare, decode, arrange, measure and connect); do not mistake them for separate mandatory software systems. Research instruments and case concepts remain proposals pending authorship and playtesting.

The design draws qualitative lessons from two research reports, *Design and Player-Sentiment Analysis of Desk-Bound Deduction and Reference-Book Puzzle Games* and *Designing Compelling Deduction Puzzles for a Late-1920s Biblical Scholarship Game*. Their recommendations are research inputs, not accepted specifications. In particular, the latter's late-1929 chronology, textual-critical case proposals, validation panels, specific tool rollout and numerical playtest gates are not adopted. Its case-level historical claims require source and period verification before use. Unreleased puzzle concepts and solutions belong in the private authoring corpus.

### Five Knowledge Domains

Investigations draw from and interweave five overlapping pillars of biblical history:

* **Geography:** Ancient cities, terrain, trade routes, missionary journeys, and shifting empires.

* **People & Dynasties:** Untangling shared names, royal lineages, governors, and contemporaries.

* **Scripture & Textual Connections:** Comparing parallel accounts (e.g., Kings vs. Chronicles, Synoptic Gospels), tracing allusions, and linking Old and New Testament passages.

* **Chronology:** Ordering events, aligning biblical timelines with Near Eastern and Roman history.

* **Historical Context & Artifacts:** Ancient currencies, inscriptions, languages, materials, and cultural practices.

### The Interconnected Information Network

Cases are not strictly linear or isolated. Multiple mysteries can simmer simultaneously—some resolving in minutes, others spanning the entire game. A single document might contribute to three completely different discoveries.

Under the hood, the game distinguishes four kinds of facts, not four successive states of the same object:

1. **Available:** A resource is accessible in the office.
2. **Encountered:** The player has opened or examined a resource or evidence unit; this does not prove comprehension.
3. **Connected:** A specific relationship among evidence has been explicitly demonstrated by a player action. The same evidence can participate in multiple independent connections.
4. **Resolved:** A particular inquiry or discovery has been established.

Track only what gameplay can observe. A connection can remain meaningful across inquiries, and resolving one inquiry must not mark a shared resource globally resolved. These internal records are not a player-visible progress meter. No forced evidence click order or arbitrary exact set of documents when alternative authored evidence supports the same conclusion.

### Chapters and Rhythm (issue #81; implemented in Build 029)

**Chapters govern progression; mornings and evenings govern rhythm.**

- The story moves from chapter to chapter only on what the author names: an inquiry resolved, something learned, a minimum time spent in the chapter. It never moves just because days have passed, and a minimum is never a deadline.
- The rhythm of play is the morning and the evening: visitors and the post come in the morning, research and quiet occurrences happen in the evening.
- The player sees weekdays and the time of day ("Tuesday evening"), never an accumulating day number. Authoring and debugging tools may show the count.
- Something unanswered is not lost. A knock let pass, a call missed or a letter unopened waits and comes again, in a later chapter if need be.
- Occurrences (a call, a knock, a letter, a sound, an illustrated interlude) arrive at quiet moments. They never take over a conversation or a consultation, and an interlude waits while a book or map is open.
- The proposed safeguard against long inactivity in #81 is deliberately **not** implemented.

Ordinary encounters, telephone conversations and letters the player writes are narrative instruments, not quest or reputation systems. Nothing about them is scored. The demonstration campaign (`content/campaign/`) is a neutral engineering fixture, not story. See [integration.md](integration.md).

### Build 014: the working archive (implemented)

- **Stacking is a tidy, deterministic snap, never physics.** Closed books stack on books; letters and photographs rest on books or on each other; a dimensional object neither takes nor rests on anything. A drop snaps only when it mostly covers what is beneath (at least half); otherwise it lies exactly where dropped, so free arrangement is always possible. Piles are at most six high, offset a small step per level so each edge stays visible and pressable.
- **Nothing is forced.** There is no tidy-up, no sorting, no count of piles or post. A pile's list gives touch-friendly *To the top*, *Take off*, *Put away* and *Move the whole pile*.
- **The post comes to the door.** Deliveries wait in a drop box until the player takes them out, opening a parcel first. Taking something out puts it in its home or on the desk; neither counts as reading or finding anything.

## 7. Technical & Architectural Foundation

### Engineering Philosophy

From a software perspective, *Archivist* is a **2D, state-driven, data-driven application**. There is no player locomotion, pathfinding, free camera, complex physics, combat, or multiplayer networking. The interface *is* the game world: a collection of fixed-perspective interactive views anchored by the desk. This is a design constraint for future scene navigation and art direction, not a requirement to interrupt the current grey-box investigation build.

* **Data-Driven Content:** Cases, books, artifacts, characters, and dialogue are defined in structured data (JSON / Godot Resources), completely decoupled from engine code. Writers and historians can author content without modifying core systems.

* **Local-First State:** The entire game state (current day, unlocked documents, active/completed cases, story flags) is stored as a lightweight local JSON save file. No backend servers or internet connection required.

### Technical Direction

* **Game Engine (decided):** Godot 4, typed GDScript, developed on Linux. Compatibility renderer is the initial baseline; confirm against mobile and desktop performance before final art.

* **Art & Animation (provisional):** Krita (2D illustration), Inkscape (vectors/maps), Blender (selective 3D animations like page turns or unfolding maps).

* **Audio:** Audacity.

* **Version Control:** Git / GitHub.

### The "Two-Software" Strategy

As the content grows, non-linear dependencies and puzzle ambiguity will require authoring support. Two complementary concerns, not two applications to build up front:

1. **The Game:** The player-facing investigation experience in Godot.

2. **The Workshop (Content & Validation Tooling):** Internal scripts/tools to validate case schemas, detect impossible dependency loops (e.g., Case 47 requiring a book unlocked in Case 53), and run *ambiguity analysis* on structured item attributes before manual playtesting.

### Public Repository Boundary

The public repository contains engine code, documentation and redistributable synthetic/demo content. Unreleased narrative, puzzle solutions and proprietary source art remain in a separate private working corpus. Released game packages necessarily contain the offline content players need; packaging is not a security boundary. Preserve source/rights records and exclude private material, signing credentials and local saves from Git and public CI.

## 8. Development Strategy: First Milestone

Before investing in final artwork, complex branching narratives, or the full office UI, our first milestone is a **grey-boxed vertical slice** to test the tactile and intellectual experience, not merely to prove that a correct answer can be validated. Build it incrementally; exact systems and sample content are provisional.

### Vertical Slice Prototype Scope

* [ ] Render a stationary placeholder room and open, close and move one readable book using mouse and touch-equivalent actions.

* [ ] Implement 3 selectable, readable books (data-driven).

* [ ] Implement 1 interactive map with selectable locations.

* [ ] Present 1 visitor with a multi-source research question (e.g., *Why did Joseph settle in Galilee rather than Judaea?*).

* [ ] Accept and deterministically validate submitted evidence + location.

* [ ] Keep a second inquiry open while a later document becomes available through in-game progression. Reuse earlier evidence in a new relationship; no compulsory hidden clue checklist.

* [ ] Save and restore progress and useful workspace state, including an unfinished inquiry, with safe recovery from a failed write.

* [ ] Play the slice at desktop and narrow phone-landscape sizes, then run a native Android build early; iOS acceptance requires separate macOS/Xcode access. Check that text remains readable and the central recognition experience is enjoyable.
