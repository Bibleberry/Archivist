# The Archivist — Foundational Game Design Document

> **Status:** Foundational Vision (v0.1)
>
> **Genre:** 2D Point-and-Click Historical Investigation / Narrative Research Simulation
>
> **Target Platform:** Standalone Desktop (Linux, Windows, macOS — itch.io / Steam)
>
> **Working Title:** *The Biblical Archivist*

## 1. High Concept

*The Biblical Archivist* is a tactile, 2D historical investigation game set in a 1920s–1930s university office.

Hired as the assistant to a renowned biblical historian, you arrive on your first day to find your employer has abruptly departed for an archaeological excavation in the Near East. Left alone in a sprawling, cluttered archive—and knowing very little about the Bible yourself beyond basics—you must field research inquiries from students, faculty, museum curators, and the curious public.

Rather than bolting game mechanics onto Bible trivia, **biblical investigation is the game mechanic**. Players do not answer multiple-choice quizzes or level up stats; they develop genuine literacy in biblical geography, chronology, dynasties, and textual connections by physically digging through books, maps, artifacts, and correspondence.

## 2. Core Design Pillars

Every mechanical, narrative, and artistic decision in this project should serve three foundational pillars:

1. **Immersion (*The Office as the World*)**

   Inspired by the environmental design of *Strange Horticulture*, the player never leaves a single stationary room—yet the outside world constantly arrives at their door. The office is a cozy, atmospheric, tactile space that evolves over time and feels genuinely good to inhabit.

2. **Accumulation (*Growing Competence & Archive*)**

   Both the physical library and the player's mental model expand over time. A reference book acquired on Day 2 becomes indispensable on Day 12. Progression is measured by what the *player* actually understands, not by arbitrary XP bars.

3. **Recognition (*"Oh, that goes with THAT!"*)**

   The core emotional reward is the sudden click of recognition—realizing that an unexplained inscription from Day 1, a name in an expedition journal from Day 3, and a new atlas from Day 6 all illuminate one another. The game trusts the player to make connections without an explicit quest log holding their hand. There will be a list of tasks given to a player, and a hint system available, but players will take on missions in the order they choose, and may find they don’t have everything to solve one in a given moment. 

## 3. Premise, Setting & Tone

### The Setting: Interwar Academia (1920s–1930s)

Setting the game in the 1920s or 1930s solves a critical design problem: it eliminates modern digital shortcuts (*"Why don't they just Google or ChatGPT it?"*).

In this era, physical research is a necessity, information travels slowly by post and telegram, and Near Eastern archaeology is in a golden age of discovery. It provides a rich, tactile toolkit—printed atlases, card catalogs, typed field reports, sepia excavation photographs, and fountain-pen margin notes—while keeping the world grounded and believable.

The Bible translation that we are going to use in this game is the 1901 ASV - copyright free. 

### The Protagonist: Learning Alongside the Player

You are not a seasoned scholar. You took an administrative research job and were immediately thrown into the deep end.

* **No artificial tutorials:** The protagonist's ignorance mirrors the player's. When you don't know where Moab is or why there are multiple rulers named Herod, neither does your character.

* **Earned mastery:** Early in the game, you might struggle to distinguish the Sea of Galilee from the Dead Sea. Hours later, you are cross-referencing Assyrian invasions and untangling the divided monarchy—because you actually learned how the archive works.

### The Absent Historian

Your employer is unreachable except through occasional letters and crates shipped from the excavation site. They serve as a narrative anchor—sending rare artifacts, offering cryptic background on the archive, and shaping how visitors treat your office—without ever being available to hand you the answers.

### Educational & Thematic Focus

**This is a historical investigation game, not a devotional or spirituality app.**

The goal is to teach *what is actually in the Bible*, how its texts relate to one another, and the historical, geographical, and political world in which its events occurred. Theology may emerge naturally when a historical question demands it, but the tone remains scholarly, curious, and accessible to players of any background.

## 4. What It Feels Like (Player Experience)

### Atmosphere & Tactility

The office should feel alive through the accumulation of small, grounded details:

* **Visuals:** Warm lamplight on a heavy wooden desk, dust motes floating in afternoon sunbeams, rain streaking down university windows, and evening lighting transitions.

* **Interactions:** Physically dragging documents across the desk, unfolding large maps, flipping book pages, and hovering a magnifying glass over faded inscriptions.

* **Audio:** The soft tick of a wall clock, paper rustling, the scratch of a pen, muffled campus rain, and a sudden knock at the office door.

### The Value of "Apparently Useless" Things

If every single book, letter, or artifact that enters the office is immediately required to solve the current visitor's problem, the player stops thinking like a researcher and starts thinking like a puzzle-gamer.

To make the archive feel real:

* Some items arrive with no immediate application—their relevance may not become clear for days.

* Some books and letters exist purely to enrich the world, build relationships with recurring visitors, or reward voluntary curiosity.

* The player should never be entirely sure whether a detail is flavor or a crucial piece of a much larger puzzle.

## 5. The Office as a Persistent World

Rather than building dozens of locations, we invest deeply in **one evolving environment**. The office on Day 1 will look noticeably different from the office on Day 20 as crates arrive, shelves fill, maps acquire annotations, and ongoing research piles up on the desk.

| Office Object | Functional Purpose | 
| ----- | ----- | 
| **Bookshelves** | Expanding reference library (Scripture, commentaries, histories, dictionaries). | 
| **Writing Desk** | Primary workspace for comparing documents, reading mail, and assembling evidence. | 
| **Wall Maps & Globe** | Geographical orientation, tracing journeys, and identifying shifting borders. | 
| **Card Catalog** | Searchable index of the library's accumulated knowledge. | 
| **Filing Cabinet** | Archived records and notes from previous investigations. | 
| **Display Cabinet** | Physical archaeological artifacts (coins, pottery shards, inscriptions). | 
| **Calendar** | Tracks narrative progression, appointments, and incoming shipments. | 
| **Office Door & Mail Slot** | Brings the outside world in via visitors, letters, and telegrams. | 

## 6. Core Gameplay & Investigation Systems

### The Core Loop

1. **Inquiry Arrives:** A visitor knocks, or a letter/crate arrives with a question, artifact, or conflicting account.

2. **Investigation:** The player consults their library, inspects objects, cross-references passages, and checks maps or chronologies.

3. **Discrimination & Synthesis:** Rather than simple lookup, harder cases require *discrimination*—eliminating plausible alternatives by cross-referencing overlapping attributes (e.g., distinguishing three different Herods, or identifying an ancient coin by its script, metal, royal title, and iconography).

4. **Resolution:** The player submits their findings (arranging evidence, pinpointing a location, reconstructing a timeline, or linking texts).

5. **Expansion:** Solving cases—or simply advancing days—unlocks new books, artifacts, correspondence, and deeper mysteries.

### Five Knowledge Domains

Investigations draw from and interweave five overlapping pillars of biblical history:

* **Geography:** Ancient cities, terrain, trade routes, missionary journeys, and shifting empires.

* **People & Dynasties:** Untangling shared names, royal lineages, governors, and contemporaries.

* **Scripture & Textual Connections:** Comparing parallel accounts (e.g., Kings vs. Chronicles, Synoptic Gospels), tracing allusions, and linking Old and New Testament passages.

* **Chronology:** Ordering events, aligning biblical timelines with Near Eastern and Roman history.

* **Historical Context & Artifacts:** Ancient currencies, inscriptions, languages, materials, and cultural practices.

### The Interconnected Information Network

Cases are not strictly linear or isolated. Multiple mysteries can simmer simultaneously—some resolving in minutes, others spanning the entire game. A single document might contribute to three completely different discoveries.

Under the hood, the game tracks four distinct knowledge states (kept invisible to the player to preserve organic discovery):

1. **Available:** Exists somewhere in the player's office.

2. **Encountered:** The player has physically opened or examined it.

3. **Connected:** The player has recognized and demonstrated a relationship between pieces of evidence.

4. **Resolved:** A broader discovery or case has been fully established.

## 7. Technical & Architectural Foundation

### Engineering Philosophy

From a software perspective, *The Biblical Archivist* is a **2D, state-driven, data-driven application**. There is no 3D locomotion, complex physics, combat, or multiplayer networking. The interface *is* the game world.

* **Data-Driven Content:** Cases, books, artifacts, characters, and dialogue are defined in structured data (JSON / Godot Resources), completely decoupled from engine code. Writers and historians can author content without modifying core systems.

* **Local-First State:** The entire game state (current day, unlocked documents, active/completed cases, story flags) is stored as a lightweight local JSON save file. No backend servers or internet connection required.

### Provisional Tech Stack

* **Game Engine:** Godot 4 (GDScript) — native Linux support, dedicated 2D renderer, scene/node composability, open source.

* **Art & Animation:** Krita (2D illustration), Inkscape (vectors/maps), Blender (selective 3D animations like page turns or unfolding maps).

* **Audio:** Audacity.

* **Version Control:** Git / GitHub.

### The "Two-Software" Strategy

Because puzzle difficulty relies heavily on overlapping attributes and non-linear dependencies, we will build two complementary tools:

1. **The Game:** The player-facing investigation experience in Godot.

2. **The Workshop (Content & Validation Tooling):** Internal scripts/tools to validate case schemas, detect impossible dependency loops (e.g., Case 47 requiring a book unlocked in Case 53), and run *ambiguity analysis* on structured item attributes before manual playtesting.

## 8. Development Strategy: First Milestone

Before investing in final artwork, complex branching narratives, or the full office UI, our first milestone is a **grey-boxed vertical slice** to prove that the *intellectual experience* is genuinely fun.

### Vertical Slice Prototype Scope

* \[ \] Render a stationary placeholder room.

* \[ \] Implement 3 selectable, readable books (data-driven).

* \[ \] Implement 1 interactive map with selectable locations.

* \[ \] Present 1 visitor with a multi-source research question (e.g., *Why did Joseph settle in Galilee rather than Judaea?*).

* \[ \] Accept and deterministically validate submitted evidence + location.

* \[ \] Trigger a state change that unlocks a follow-up document/visitor.

* \[ \] Save and restore the complete game state locally via JSON.
