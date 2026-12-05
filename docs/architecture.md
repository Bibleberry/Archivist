# The Biblical Archivist — Technical Architecture

> **Status:** Foundational Architecture (v0.1)
>
> **Engine:** Godot 4.x (GDScript)
>
> **Target Platform:** Standalone Desktop (Linux, Windows, macOS)
>
> **Architecture Style:** 2D, State-Driven, Data-Driven, Local-First

---

## 1. Architectural Philosophy

*The Biblical Archivist* is engineered as a **data-driven 2D application** where the user interface *is* the game world. There is no 3D locomotion, physics simulation, combat, or server-side backend.

Three core engineering principles govern this codebase:

1. **Strict Separation of Engine and Content:** No cases, books, Scripture excerpts (1901 ASV), artifacts, or visitor dialogues are hardcoded into GDScript. All game content lives in structured JSON/Resource files under `/content` and is loaded dynamically.
2. **Loose Coupling via Signals:** UI components and office objects do not directly manipulate game state or narrative logic. A book on a shelf only knows how to emit `book_opened(book_id)`; it does not know which visitor is at the door or what case is active.
3. **Local-First, Deterministic State:** The entire world state is serializable to a single lightweight JSON save file on disk. Puzzle validation is deterministic, making the game fully testable via automated scripts.

---

## 2. Repository Structure

```text
biblical-archivist/
├── project.godot
│
├── scenes/                     # Reusable Godot scenes (.tscn + local UI scripts)
│   ├── main/                   # Root scene, transitions, boot loader
│   ├── office/                 # HistorianOffice.tscn & environmental layers
│   ├── objects/                # Reusable interactables (BookItem, ArtifactItem, Letter)
│   ├── workspace/              # Desk, BookReader, MapViewer, MagnifyingGlass, TaskList
│   ├── visitors/               # VisitorPanel, CharacterPortrait, DialogueBox
│   └── menus/                  # Main menu, pause, settings, hint modal
│
├── engine/                     # Core logic & Autoload singletons (.gd)
│   ├── event_bus.gd            # Global signal relay for decoupled communication
│   ├── game_state.gd           # Runtime state container (day, flags, unlocks)
│   ├── content_loader.gd       # Loads and indexes JSON content & 1901 ASV text
│   ├── case_manager.gd         # Manages active inquiries, non-linear progression, hints
│   ├── knowledge_tracker.gd    # Tracks Available -> Encountered -> Connected -> Resolved
│   ├── puzzle_validator.gd     # Deterministic validation of submitted evidence
│   ├── dialogue_manager.gd     # Drives visitor conversations and branching flags
│   ├── save_manager.gd         # Local JSON serialization / deserialization
│   └── audio_manager.gd        # Ambient loops (rain, clock) & tactile SFX
│
├── content/                    # Authorable game data (JSON)
│   ├── scripture/              # 1901 ASV public-domain dataset
│   ├── books/                  # Reference books, dictionaries, journals
│   ├── maps/                   # Map definitions, regions, coordinate pins
│   ├── artifacts/              # Coins, inscriptions, photos & structured attributes
│   ├── cases/                  # Visitor inquiries, solutions, unlock triggers, hints
│   ├── characters/             # Visitor profiles, portraits, relationship flags
│   └── dialogue/               # Conversation trees
│
├── assets/                     # Art, typography, shaders, audio
│   ├── backgrounds/
│   ├── sprites/
│   ├── portraits/
│   ├── shaders/                # Magnifying glass, candlelight, rain
│   ├── fonts/
│   └── audio/
│
├── tools/                      # "The Workshop" — validation & authoring scripts
│   ├── validate_schemas.py     # JSON schema integrity checks
│   ├── check_dependencies.py   # Detects impossible unlock loops across cases
│   └── ambiguity_analyzer.py   # Flags overlapping artifact/item attributes
│
├── tests/                      # Automated unit & integration tests (GUT / GdUnit4)
│   ├── engine/
│   └── content_validation/
│
└── docs/
    ├── game-design.md
    ├── architecture.md
    └── content-schema.md
```

---

## 3. Scene Hierarchy (`HistorianOffice.tscn`)

Godot's scene-tree model allows the office to be composed of independent, reusable scenes. Each layer handles its own visual presentation and input events.

```text
HistorianOffice (Node2D / Control)
├── EnvironmentLayer (CanvasLayer)
│   ├── BackgroundWall (TextureRect)
│   ├── WindowView (AnimatedSprite2D)       # Rain, time-of-day lighting transitions
│   ├── AmbientParticles (GPUParticles2D)   # Dust motes in lamplight
│   └── Bookshelf (Control)
│       ├── BookItem_ASV (BookItem.tscn)
│       ├── BookItem_Atlas (BookItem.tscn)
│       └── BookItem_Herod (BookItem.tscn)
│
├── OfficeObjectsLayer (CanvasLayer)
│   ├── WallMap (TextureButton)
│   ├── DisplayCabinet (Control)            # Holds ArtifactItem.tscn instances
│   ├── CardCatalog (TextureButton)
│   ├── FilingCabinet (TextureButton)
│   ├── Calendar (Control)                  # Displays current day / advances time
│   └── OfficeDoor (TextureButton)          # Triggers visitor arrival
│
├── WorkspaceLayer (CanvasLayer)            # Active desk interactions
│   ├── DeskSurface (Control)               # Drag-and-drop dropzone
│   ├── DocumentTray (Control)              # Open letters, active inquiry slips
│   ├── BookReader (BookReader.tscn)        # Reusable paginated reader modal
│   ├── MapViewer (MapViewer.tscn)          # Pan/zoom map with selectable pins
│   └── MagnifyingGlass (Control + Shader)  # Optional inspection tool
│
├── VisitorLayer (CanvasLayer)
│   └── VisitorPanel (VisitorPanel.tscn)
│       ├── CharacterPortrait (TextureRect)
│       ├── DialogueBox (RichTextLabel)
│       └── SubmissionSlot (Control)        # Drop evidence/answers to resolve a case
│
└── UILayer (CanvasLayer)
    ├── ActiveTaskList (Control)            # Non-linear list of open inquiries (no GPS hand-holding)
    ├── HintButton (Button)                 # Optional, player-initiated nudge system
    └── MenuBar (Control)
```

---

## 4. Core Engine Managers (Autoloads)

To keep scenes lightweight, core systems live in `/engine` as Godot Autoload singletons:

| Manager | Responsibility |
| :--- | :--- |
| **`EventBus`** | Central signal hub (`book_opened`, `document_examined`, `case_submitted`, `day_advanced`). Prevents spaghetti references between UI nodes. |
| **`ContentLoader`** | Parses `/content` JSON files at startup into fast in-memory dictionaries. Handles on-demand verse lookups from the 1901 ASV dataset. |
| **`GameState`** | Single source of truth for runtime state: current day, unlocked items/books, active/completed cases, and narrative `story_flags`. |
| **`CaseManager`** | Tracks all active inquiries. Players can select and work on open cases in any order. Evaluates whether a case's prerequisites are met and manages the tiered optional hint system. |
| **`KnowledgeTracker`** | Silently records four invisible states per piece of evidence: `available`, `encountered`, `connected`, and `resolved`. Enables organic narrative triggers without exposing a checklist to the player. |
| **`PuzzleValidator`** | Pure, deterministic validation engine. Accepts a player's submitted payload (e.g., evidence IDs + map pin + chronological order) and evaluates it against the active case's solution criteria. |
| **`SaveManager`** | Serializes `GameState` and `KnowledgeTracker` to a local versioned JSON file (`user://save_slot_1.json`) and restores the office state on load. |
| **`AudioManager`** | Manages crossfading ambient tracks (rain, ticking clock) and one-shot tactile SFX (page turns, paper rustle, door knock). |

---

## 5. Data Flow Example: Solving an Inquiry

To illustrate how loose coupling works in practice, here is the lifecycle of a player investigating a case:

1. **Interaction:** Player clicks a book on the `Bookshelf`. `BookItem` emits `EventBus.book_opened("book_herodian_dynasty")`.
2. **Display:** `BookReader` listens for `book_opened`, requests the book's text and artwork from `ContentLoader`, and opens on the desk.
3. **Silent Tracking:** `KnowledgeTracker` listens for `book_opened` and marks `"book_herodian_dynasty"` as `encountered`.
4. **Submission:** Player drags two evidence slips (e.g., `asv_matthew_2_22` and `doc_herodian_division`) and selects `"nazareth"` on the `MapViewer`, then submits them to the `VisitorPanel`.
5. **Validation:** `CaseManager` passes the submission to `PuzzleValidator`.
6. **Consequence:** On success, `CaseManager` marks the case `resolved`, updates `GameState` (unlocking new books/cases or setting story flags), triggers the visitor's success dialogue via `DialogueManager`, and calls `SaveManager.autosave()`.

---

## 6. Save File Architecture

The entire player world is represented by a small, human-readable JSON file:

```json
{
  "save_version": 1,
  "day": 4,
  "active_cases": ["case_003", "case_005", "case_008"],
  "completed_cases": ["case_001", "case_002"],
  "unlocked_items": ["book_asv_1901", "map_palestine", "doc_001"],
  "knowledge_states": {
    "doc_001": "connected",
    "artifact_coin_04": "encountered"
  },
  "hints_used": {
    "case_003": 1
  },
  "story_flags": {
    "received_first_expedition_letter": true,
    "curator_trust_level": 2
  }
}
```

---

## 7. "The Workshop" (Content & Validation Tooling)

Because non-linear mysteries and overlapping item attributes can easily break at scale, the `/tools` directory houses standalone Python scripts run in CI or locally before commits:

* **Schema Validation (`validate_schemas.py`):** Ensures every case, book, and artifact JSON conforms to `docs/content-schema.md` and that all referenced asset paths and Scripture citations exist.
* **Dependency Graph Checker (`check_dependencies.py`):** Builds a directed graph of all cases and unlocks to guarantee there are no circular dependencies or unreachable cases (e.g., Case 47 requiring a book only unlocked by Case 53).
* **Ambiguity Analyzer (`ambiguity_analyzer.py`):** Compares structured attributes across all artifacts/coins/figures to flag unintended duplicate solutions before manual playtesting.

---

## 8. Vertical Slice Build Plan (Milestone 1)

Before building final art or full office systems, we will implement a grey-boxed vertical slice to prove the architecture:

1. **Bootstrap:** Initialize Godot 4 project, folder structure, and `EventBus` / `GameState` / `ContentLoader` / `SaveManager`.
2. **Placeholder Office:** Render a static room with 3 clickable rectangle books and 1 clickable map.
3. **Reusable Reader & Map:** Load 3 JSON books (including 1901 ASV excerpts) into `BookReader` and 4 selectable pins into `MapViewer`.
4. **First Case Loop:** Implement `CaseManager` and `PuzzleValidator` for 1 multi-source case (e.g., *Why did Joseph settle in Galilee rather than Judaea?*).
5. **Persistence:** Verify that completing the case unlocks a second document, saves to `user://save.json`, and restores cleanly on restart.