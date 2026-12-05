# The Biblical Archivist — Content Schema Specification

> **Status:** Foundational Schema (v0.1)
>
> **Format:** JSON (UTF-8)
>
> **Primary Scripture Dataset:** 1901 American Standard Version (ASV, Public Domain)

## 1. Global Conventions

All authorable game content lives under `/content` and adheres to the following rules so that `ContentLoader` and the `/tools` validation suite can parse it reliably:

* **IDs:** Lowercase `snake_case`, prefixed by entity type (e.g., `book_herodian_dynasty`, `doc_expedition_letter_01`, `artifact_coin_antipas`, `case_001`, `char_student_thomas`).
* **Asset Paths:** Relative to the Godot project root (`res://assets/...`).
* **Tags:** Freeform lowercase strings used for the Card Catalog search index and internal cross-referencing.
* **Schema Version:** Every root JSON file includes `"schema_version": 1` to support future migrations.

---

## 2. Scripture References (1901 ASV)

Rather than duplicating Bible verses inside every case or book, the 1901 ASV is stored as a standalone, indexed dataset in `/content/scripture/asv_1901.json`. Other files reference passages by canonical ID.

### Canonical Reference Format
`asv_{book}_{chapter}_{verse}` or `asv_{book}_{chapter}_{start_verse}-{end_verse}`

Example: `"asv_matthew_2_22"` or `"asv_1kings_12_1-16"`

### Dataset Entry Structure
```json
{
  "schema_version": 1,
  "translation": "ASV_1901",
  "verses": {
    "asv_matthew_2_22": {
      "book": "Matthew",
      "chapter": 2,
      "verse": 22,
      "text": "But when he heard that Archelaus was reigning over Judaea in the room of his father Herod, he was afraid to go thither; and being warned of God in a dream, he withdrew into the parts of Galilee,"
    }
  }
}
```

---

## 3. Books & Documents (`/content/books/`)

Covers reference books, commentaries, expedition journals, typed notes, and incoming letters. A document may be purely flavor ("apparently useless") or serve as evidence in multiple cases.

```json
{
  "schema_version": 1,
  "id": "book_herodian_dynasty",
  "type": "reference_book",
  "title": "The Division of Herod's Kingdom",
  "author": "Prof. A. H. Mercer",
  "year_published": 1918,
  "shelf_location": "bookshelf_history",
  "cover_artwork": "res://assets/sprites/books/herodian_cover.png",
  "unlocked_by_default": true,
  "tags": ["herod", "archelaus", "antipas", "judaea", "galilee", "roman_era"],
  "pages": [
    {
      "page_number": 1,
      "heading": "The Tetrarchy (4 B.C.)",
      "body": "Upon the death of Herod the Great, Augustus divided the realm among three surviving sons. Archelaus received Judaea, Samaria, and Idumaea as Ethnarch.",
      "illustration": null,
      "linked_scripture": ["asv_matthew_2_22"]
    },
    {
      "page_number": 2,
      "heading": "Galilee and Perea",
      "body": "Herod Antipas was appointed Tetrarch of Galilee and Perea, governing from Sepphoris and later Tiberias. His administration was notably more stable than that of Archelaus.",
      "illustration": "res://assets/sprites/diagrams/herod_tree.png",
      "linked_scripture": ["asv_luke_3_1"]
    }
  ]
}
```

* **`type` values:** `reference_book`, `letter`, `field_journal`, `newspaper_clipping`, `museum_catalog`.

---

## 4. Artifacts (`/content/artifacts/`)

Physical objects placed in the Display Cabinet or delivered in crates (coins, pottery shards, inscriptions, photographs).

The `attributes` object is critical: it powers the **Ambiguity Analyzer** (`tools/ambiguity_analyzer.py`) so we can ensure overlapping traits create fair, solvable discrimination puzzles.

```json
{
  "schema_version": 1,
  "id": "artifact_coin_antipas_01",
  "name": "Bronze Prutah (Unidentified)",
  "identified_name": "Bronze Coin of Herod Antipas",
  "artwork": "res://assets/sprites/artifacts/coin_antipas.png",
  "magnified_artwork": "res://assets/sprites/artifacts/coin_antipas_zoom.png",
  "unlocked_by_default": false,
  "description": "A worn bronze coin recovered near the western shore of the Sea of Galilee. No human portrait is visible.",
  "attributes": {
    "category": "coin",
    "metal": "bronze",
    "script": "greek",
    "portrait": "none",
    "iconography": "palm_branch",
    "title_inscription": "tetrarch",
    "era": "1st_century_ce",
    "region": "galilee"
  },
  "tags": ["coin", "herod_antipas", "galilee", "bronze"]
}
```

---

## 5. Maps (`/content/maps/`)

Interactive wall maps and atlas plates with selectable pins and optional historical eras.

```json
{
  "schema_version": 1,
  "id": "map_roman_palestine",
  "title": "Palestine in the Time of the Herods",
  "artwork": "res://assets/backgrounds/maps/roman_palestine.png",
  "unlocked_by_default": true,
  "pins": [
    {
      "id": "loc_nazareth",
      "label": "Nazareth",
      "region": "Galilee",
      "coordinates": { "x": 412, "y": 288 },
      "notes": "Small highland village in Lower Galilee."
    },
    {
      "id": "loc_bethlehem",
      "label": "Bethlehem",
      "region": "Judaea",
      "coordinates": { "x": 395, "y": 640 },
      "notes": "Town in the hill country of Judaea, south of Jerusalem."
    },
    {
      "id": "loc_jerusalem",
      "label": "Jerusalem",
      "region": "Judaea",
      "coordinates": { "x": 402, "y": 612 },
      "notes": "Capital of Judaea and site of the Second Temple."
    }
  ]
}
```

---

## 6. Characters (`/content/characters/`)

Visitors, faculty, students, and correspondents.

```json
{
  "schema_version": 1,
  "id": "char_student_thomas",
  "name": "Thomas Whitaker",
  "role": "Undergraduate History Student",
  "portraits": {
    "neutral": "res://assets/portraits/thomas_neutral.png",
    "curious": "res://assets/portraits/thomas_curious.png",
    "pleased": "res://assets/portraits/thomas_pleased.png"
  },
  "bio": "An earnest second-year student who frequently visits the archive with questions from his New Testament seminar."
}
```

---

## 7. Cases / Inquiries (`/content/cases/`)

Cases represent open research tasks. Players can accept and work on multiple active cases in any order. A case may become available *before* all of its required books/artifacts are in the office, encouraging the player to set it aside until new material arrives.

```json
{
  "schema_version": 1,
  "id": "case_001",
  "title": "A Question of Geography",
  "visitor_id": "char_student_thomas",
  "delivery_method": "visitor",
  "available_from_day": 1,
  "task_summary": "Thomas wants to know why Joseph avoided Judaea after returning from Egypt, and where he ultimately settled.",
  "opening_dialogue": "Good morning! I'm reading Matthew's account for seminar. Why did Joseph avoid Judaea when returning from Egypt, and where did he end up settling? Could you show me the records?",
  "validation": {
    "type": "evidence_and_location",
    "required_evidence": [
      "asv_matthew_2_22",
      "book_herodian_dynasty"
    ],
    "required_location": "loc_nazareth",
    "allow_extra_evidence": false
  },
  "hints": [
    {
      "tier": 1,
      "text": "Start by checking Matthew chapter 2 in the 1901 ASV to see who was ruling Judaea at the time."
    },
    {
      "tier": 2,
      "text": "Cross-reference the ruler's name in 'The Division of Herod's Kingdom' to see which northern territory lay outside his jurisdiction."
    }
  ],
  "on_success": {
    "dialogue": "Ah—Archelaus ruled Judaea, while Antipas governed Galilee! That explains Nazareth completely. Thank you!",
    "unlock_items": ["doc_expedition_letter_01"],
    "unlock_cases": ["case_002"],
    "set_flags": {
      "helped_thomas_first_time": true
    }
  },
  "on_failure": {
    "dialogue": "Hmm, I'm not sure that quite answers both why he avoided Judaea and where he settled. Mind checking the shelves again?"
  }
}
```

### Supported Validation Types (Extensible)
* `evidence_and_location`: Submit specific evidence IDs + a map pin.
* `evidence_pair`: Connect two or more texts/documents (e.g., Kings vs. Chronicles, OT allusion to NT passage).
* `artifact_identification`: Match an unidentified artifact to its historical identity using reference books.
* `chronology_order`: Arrange an array of event IDs in chronological sequence.

---

## 8. Automated Validation Rules ("The Workshop")

Before any content PR is merged, `/tools` scripts verify:

1. **Referential Integrity (`validate_schemas.py`):** Every `visitor_id`, `required_evidence`, `required_location`, `linked_scripture`, and `res://assets/...` path resolves to a real entry or file.
2. **Solvability & Dependency Graph (`check_dependencies.py`):** Every case's `required_evidence` is reachable without circular unlock loops.
3. **Attribute Uniqueness (`ambiguity_analyzer.py`):** No two artifacts of the same category share an identical `attributes` signature unless intentionally flagged as duplicates.