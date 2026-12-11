# Archivist — Content Schema Specification

> **Status:** Foundational schema (v0.2); illustrative contract for the first playable slice. Books (§3), maps (§5), characters (§6), cases (§7, a supported subset), one-shot events (§8) and the library manifest (§10) have loaders with validation in `engine/`. Availability predicates, explicit case unlocks, days and the shared effect vocabulary (§8) are implemented, as is the reachability check (§9.2). Scripture (§2, the complete 1901 ASV, Build 007) is implemented, and so are artifacts (§4: photographs, illustrations and objects with several authored views, Build 008), page illustrations with captions (§3) and the `identification` validation type (§7). Build 009 (the comparative workspace) adds no content fields: any book, letter, the Bible, artifact or map can be compared as authored (since the Build 012 acceptance correction, only while it lies on the desk, which rules out maps for now; this is a rule, not content). Build 010 adds the desk (§11): drawers with authored access conditions, and the `desk_drawer` storage for books, letters and artifacts. Build 011 (the room) adds no content fields: which wall a storage fixture stands against is a provisional code-level arrangement (`OfficeRoom`), not content, and the storages keep their names. Build 012 (the working desktop) adds no content fields: the seated view's perspective and the working board are presentations of the desk's saved arrangement (save version 10), not content; its acceptance correction (comparison only of what lies on the desk) adds no content field and no save version either.
>
> **Format:** JSON (UTF-8)
>
> **Primary Scripture edition:** 1901 American Standard Version (ASV)

## 1. Global Conventions

The engine consumes authored JSON under `content/`. See [Game Design](game_design.md) and [Architecture](architecture.md). Implement only the record types and validation rules needed by the current playable increment; extend the contract deliberately as mechanics emerge.

- Use stable lowercase snake_case IDs, prefixed by entity type: `book_herodian_dynasty`, `page_herodian_division`, `case_001`, `char_student_thomas`. IDs are not display names, array indexes or file paths. Do not reuse IDs for different material.
- Each JSON root declares integer `schema_version: 1`. Track a content release/version separately from schema and save versions. Changing wording or art need not change identity; removing/replacing referenced IDs requires compatibility consideration.
- Asset references use Godot project-relative `res://assets/...` paths; null/omitted art is permitted for an explicitly placeholder-capable record. All non-null referenced assets must exist.
- Tags support discovery/catalog indexing, not implicit correctness or progression.
- Authoring metadata records actual historical sources, edition/transcription provenance, fictional in-world sources, dates and rights. Do not display internal solution IDs, identification attributes or authoring annotations as automatic clues.
- The examples below are related illustrative records, not a complete validated content package. Their historical wording, dates, fictional sources and art paths require editorial/asset verification before use. References to a full ASV dataset presume that dataset has actually been supplied.

### Identity, evidence and access

A resource is an accessible object (book, letter, map, artifact). Evidence is a specific addressable part of a resource or an entire object when appropriate. A book can have many pages; an inquiry should normally cite the relevant page or passage rather than an entire book. A page's ID survives repagination. Scripture references resolve to canonical passage IDs. A map pin has a stable map-local ID; use the pair of map and pin IDs for answers. Access to a resource authorizes its contained evidence, not unrelated evidence in locked resources.

Separate available resources, encountered evidence, demonstrated relationships and resolved inquiries. These are different facts, not stages of the same object. A connection ID describes a particular relationship, not a globally solved book. A case may record a connection as a consequence of valid submitted findings; independent connection interactions can be added later without making every discovery a case.

## 2. Scripture References (1901 ASV)

Implemented in Build 007 (`engine/scripture_corpus.gd`, imported by `tools/import_asv.py`).

The text is the complete 1901 American Standard Version as distributed by eBible.org (`eng-asv`), stored once as a standalone indexed dataset, `content/scripture/asv_1901.json`. It is generated, never edited by hand: `tools/import_asv.py` reads the distributor's USFX archive, keeps the wording, punctuation, verse boundaries and order exactly, and checks every verse against the same edition's USFM and verse-per-line distributions (README, "The Bible text"). Nothing is reconstructed, filled in, renumbered or taken from another translation; any markup, numbering or comparison anomaly stops the import.

Source record (in the dataset's `source` object): distributor eBible.org; edition `eng-asv`; archive `https://ebible.org/Scriptures/eng-asv_usfx.zip`, SHA-256 `ef54be42be5eba7a0a40a132007df00d0e1fd56fca3a7d172355a97d1b5ad7bd` (member `eng-asv_usfx.xml`, dated 2026-10-29), retrieved 2026-12-06; rights: public domain ("The American Standard Version of the Holy Bible is in the Public Domain. Copy freely.", eBible.org; the 1901 copyright of Thomas Nelson & Sons has expired). Limitations: the transcription is the distributor's and has not been checked here against a printed 1901 page; the 1901 marginal notes are absent from this distribution except the notes on the verses the text omits.

Counts: 66 books, 1,189 chapters, 31,102 verses (16 of them omitted by the edition), 143 headings, 4,283 italic spans. The verse count is what the edition has, not an assumed versification.

### Canonical reference format

`asv_{book}_{chapter}_{verse}` or `asv_{book}_{chapter}_{first}-{last}`: an inclusive range within one chapter, with `first < last`. Numbers have no leading zeros, and a one-verse range is written as a single verse, so every passage has exactly one ID. Anything else is refused with a reason: a malformed string, an unknown book, a reversed range, a chapter or verse the edition does not have, a range across chapters. A cross-chapter selection is several references. A range stands for each of its verses; no text is stored for it.

Book keys, in canonical order (`ScriptureCorpus.BOOK_KEYS`):
`genesis exodus leviticus numbers deuteronomy joshua judges ruth 1samuel 2samuel 1kings 2kings 1chronicles 2chronicles ezra nehemiah esther job psalms proverbs ecclesiastes songofsolomon isaiah jeremiah lamentations ezekiel daniel hosea joel amos obadiah jonah micah nahum habakkuk zephaniah haggai zechariah malachi` (Old Testament, 39), then `matthew mark luke john acts romans 1corinthians 2corinthians galatians ephesians philippians colossians 1thessalonians 2thessalonians 1timothy 2timothy titus philemon hebrews james 1peter 2peter 1john 2john 3john jude revelation` (New Testament, 27). References are shown to the player as people write them: "Matthew 2:22–23", "Psalm 23:1".

### Dataset shape

```json
{
  "schema_version": 1,
  "id": "scripture_asv_1901",
  "translation": "ASV_1901",
  "title": "American Standard Version (1901)",
  "source": {"distributor": "eBible.org", "archive_sha256": "…", "rights": "…", "…": "…"},
  "counts": {"books": 66, "chapters": 1189, "verses": 31102, "omitted_verses": 16, "headings": 143, "italic_spans": 4283},
  "books": [
    {"key": "matthew", "name": "Matthew", "code": "MAT", "testament": "new", "chapters": [
      [ {"v": 1, "text": "…", "para": true}, … ],
      [ …, {"v": 22, "text": "But when he heard that Archelaus was reigning over Judæa in the room of his father Herod, he was afraid to go thither; and being warned of God in a dream, he withdrew into the parts of Galilee,", "italic": [[136, 6]]}, … ]
    ]}
  ]
}
```

Books are in canonical order under their keys; a chapter's number is its position, and each verse's `v` must equal its position (no gaps, no renumbering). Per verse:

- `text`: the verse's words. A line break (`\n`) separates lines of poetry, or a paragraph that begins inside a verse.
- `italic`: `[start, length]` spans (in characters of `text`) of the words the edition supplies (printed in italics in 1901). They are presentation, not text.
- `para`: the verse begins a paragraph or stanza. `poetry`: it is set as poetry.
- `before`: headings that precede the verse and are not part of it: Psalm titles (`title`, e.g. "A Psalm of David." before Psalm 23:1), the Psalms' five book divisions (`division`, "BOOK II"), and the Hebrew letters of Psalm 119 (`section`, "ALEPH."). The direction that ends Habakkuk 3 stands inside verse 19 in the source and stays in its text.
- `omitted`, `notes`: the 16 verses the ASV omits from its text (Matthew 17:21, 18:11, 23:14; Mark 7:16, 9:44, 9:46, 11:26, 15:28; Luke 17:36, 23:17; John 5:4; Acts 8:37, 15:34, 24:7, 28:29; Romans 16:24) keep their number, have empty `text`, are marked `omitted`, and carry the edition's note: parts of kind `text` (the note's words) and `alternative` (the reading it quotes). Notes are annotation, never verse text, and only these verses have them.

Strong's numbers, added by the distributor, are dropped. The dataset is validated completely on load (`ScriptureCorpus.parse_dictionary`): order and keys, numbering, non-empty text except for omitted verses, spans, headings, notes, the source record and the declared counts. A dataset with any problem is not used, and the Bible that points at it is not loaded.

### Access and coverage

The Bible is a `scripture_volume` book (§3), `book_asv_1901`; a library has at most one. Its passages are evidence like pages, and the volume must be available for them to be submitted. Reading a chapter in the Bible makes that whole chapter encountered (`encountered_scripture`, a whole-chapter reference such as `asv_matthew_2_1-23`); a passage can be collected and submitted only from an encountered chapter. Ordinary pages may cite passages in `linked_scripture`; with a Bible in the library each citation must resolve, and a citation never grants access.

Coverage is checked verse by verse: a required passage is satisfied when every one of its verses is in some submitted passage, so a broader passage (`asv_matthew_2_19-23` for `asv_matthew_2_22-23`) or several passages together (`asv_matthew_2_22` and `asv_matthew_2_23`) satisfy it. Content may not require an omitted verse.

## 3. Books & Documents (`content/books/`)

Reference books, letters, field journals, clippings and museum catalogs share an addressable reading structure. A Bible is a separate resource type pointing to the Scripture dataset instead of copying its text. A page can be relevant to several inquiries or none at all.

```json
{
  "schema_version": 1,
  "id": "book_herodian_dynasty",
  "type": "reference_book",
  "title": "The Division of Herod's Kingdom",
  "author": "Prof. A. H. Mercer",
  "year_published": 1918,
  "provenance": {
    "kind": "fictional_in_world",
    "editorial_status": "illustrative_unverified"
  },
  "shelf_location": "bookshelf_history",
  "cover_artwork": null,
  "unlocked_by_default": true,
  "tags": ["herod", "archelaus", "antipas", "judaea", "galilee"],
  "pages": [
    {
      "id": "page_herodian_division",
      "page_number": 1,
      "heading": "The Division of Herod's Kingdom",
      "body": "Archelaus governed Judaea, Samaria and Idumaea. Antipas governed Galilee and Perea.",
      "illustration": null,
      "linked_scripture": ["asv_matthew_2_22", "asv_luke_3_1"]
    }
  ]
}
```

Book/document types for future use: `reference_book`, `scripture_volume`, `letter`, `field_journal`, `newspaper_clipping`, `museum_catalog`. A Scripture volume points to an edition; other readable documents contain pages. Page numbers determine display order, not identity. In-game letters may arrive through events without being on a shelf.

Implemented Scripture volume (Build 007): `type: "scripture_volume"` with `edition`, the `res://` path of the dataset (§2), and no `pages`; `edition` is refused on any other type, and `pages` on a volume. The dataset is loaded and validated with the volume. A volume is kept on the bookshelf. At most one per library (a second is reported and not loaded). The demo's is `content/books/book_asv_1901.json`, available from the start.

```json
{
  "schema_version": 1,
  "id": "book_asv_1901",
  "type": "scripture_volume",
  "title": "The Holy Bible (American Standard Version, 1901)",
  "edition": "res://content/scripture/asv_1901.json",
  "storage": "bookshelf",
  "shelf_location": "bookshelf_scripture",
  "unlocked_by_default": true
}
```

Implemented home storage (Build 005, `engine/book_loader.gd`): optional `storage` names where a resource is kept when it is not on the desk. `reference_book`, `field_journal` and `museum_catalog` are kept on the `"bookshelf"`; a `letter` in `"correspondence"` (the correspondence tray; on the rear wall since Build 011, a provisional placement); a `newspaper_clipping` on the bookshelf unless authored as correspondence. The first allowed storage is the default; any other combination is an error. `shelf_location: "desk"` means a resource available from the start begins on the desk; it is refused on a resource that arrives later (it is delivered to its storage) and correspondence takes no other `shelf_location`. A letter is never shown as a shelf spine. Letters keep the same reading, page and evidence contract as books.

Desk drawers (Build 010): any paged type may instead be kept in a drawer of the professor's desk, with `"storage": "desk_drawer"` and `"drawer": "drawer_…"` naming exactly one drawer of the library's desk (§11). `drawer` is required with that storage and refused with any other. Such a resource is found by opening its drawer, so it cannot be `unlocked_by_default`, cannot have a `shelf_location`, and no effect may name it in `unlock_items`; it is put back in its own drawer. A drawer that is not on the desk is an error and the resource is not loaded.

Implemented page illustrations (Build 008): a page's `illustration` is `null` or an imported Texture2D under `res://assets/` (rendered at high resolution and imported with mipmaps, so it can be enlarged), and an optional `caption` is its printed caption; a caption on a page without an illustration is an error. The reader shows the picture between the heading and the text, with the caption and a **Look closely** button that opens it in the same inspection view as artifacts (zoom, pan, fit). The illustration is part of its page: collecting the page collects what it shows, and looking at it closely records nothing of its own.

```json
{
  "id": "page_demo_marks_mill",
  "page_number": 4,
  "heading": "The Mill at Northfold",
  "body": "…",
  "illustration": "res://assets/illustrations/marks_mill.png",
  "caption": "Plate III. The Northfold mill tally, face.",
  "linked_scripture": []
}
```

## 4. Artifacts (`content/artifacts/`)

An artifact may have visible properties and separately authored historical identification. The player-facing description and artwork must not reveal the hidden answer unless the player has established it. Attributes support optional authoring analysis; they are not a universal identification mechanism.

### As implemented (Build 008, `engine/artifact_loader.gd`)

An artifact is a flat visual document (`photograph`, `illustration`) or a physical specimen (`object`), seen through one or more authored **views**. A view is one face (a photograph's front, the back of its mount; a carved object's front and back) with its own artwork. Its stable `view_…` ID is the evidence unit, as a page is for a book; view IDs are unique across the library.

```json
{
  "schema_version": 1,
  "id": "artifact_demo_wooden_token",
  "type": "object",
  "title": "Wooden token",
  "description": "A round token of dark wood, a little larger than a crown piece and worn smooth by handling. A wheel is carved on one face.",
  "origin": "Came by post in a small parcel, wrapped in tissue.",
  "storage": "specimen_cabinet",
  "unlocked_by_default": false,
  "views": [
    {"id": "view_demo_wooden_token_front", "label": "Front",
     "artwork": "res://assets/artifacts/wooden_token_front.png",
     "thumbnail": "res://assets/artifacts/wooden_token_front_thumb.png", "transcription": ""},
    {"id": "view_demo_wooden_token_back", "label": "Back",
     "artwork": "res://assets/artifacts/wooden_token_back.png",
     "thumbnail": "res://assets/artifacts/wooden_token_back_thumb.png", "transcription": ""}
  ],
  "authoring": {"notes": "Identification and alternatives: docs/demo_inquiry_grandmothers_token.md"},
  "provenance": {"kind": "fictional_in_world", "editorial_status": "synthetic_demo",
                 "notes": "Original placeholder artwork; rights in assets/artifacts/README.md."},
  "tags": ["demo", "object"]
}
```

- Required: `schema_version`, `id` (`artifact_`), `type` (`photograph`, `illustration` or `object`), a non-empty neutral `title`, and a non-empty `views` array. An `object` has at least two views: a thing held in the hand is seen from more than one side.
- Optional player-facing text, all neutral: `description` (what is plainly visible), `origin` (how it came to the office). They must never name the identification.
- `storage` is `"specimen_cabinet"` (the default) or, from Build 010, `"desk_drawer"` with a `drawer`, under the same rules as books (§3). `unlocked_by_default` as for books (§8); a later artifact arrives through `unlock_items` and goes to the cabinet.
- Each view: `id` (`view_`), a neutral `label` naming the face ("Front", "Back"), `artwork` and `thumbnail` (each `null` for a placeholder or an imported Texture2D under `res://assets/`), and optional `transcription`: in-world writing on that face given as text (for example a pencilled note), not a description or an answer.
- `authoring` is an optional object for the author's own records; it is validated as an object and never displayed. `provenance` and `tags` follow the book convention; the provenance should record the art's source and rights.
- Any other field is an error and the artifact is not loaded, so unsupported ideas (hotspots, measurements, 3D) are never silently ignored.
- **Art.** The artwork is what the player inspects closely, so it is a high-resolution image (about 2400–3000 pixels on the long side in the demo) imported with mipmaps; the inspection view limits zoom to at most two screen pixels per artwork pixel, so enlarging shows real detail, never a stretched thumbnail. The thumbnail (about 320 pixels) is what the desk, the cabinet and the findings show; the large artwork is loaded only while inspecting. File names, like labels, must not give the answer away.
- **Adding another artifact** is a content and asset task: the JSON file, its images under `res://assets/`, a manifest entry (§10) and, if it arrives later, an event or success effect that unlocks it. No code changes. `--artifact=res://…json` opens the office with just that artifact in the cabinet, without saving, for checking its art and views.

Looking is not collecting: inspecting a face records it as seen (so it can be collected, §7) and remembers the face and framing for next time; it adds nothing to any findings.

## 5. Maps (`content/maps/`)

Map coordinates are normalized to the authored image's bounds (0–1 on both axes, origin top left). Convert to screen space using the same transform as the map image when zooming, panning or resizing. These are illustration-space positions, not latitude/longitude. Pin IDs are unique within a map; a map answer identifies both the map and pin. A place may have multiple historical representations. Map notes and labels are displayed only where the authored presentation permits.

```json
{
  "schema_version": 1,
  "id": "map_roman_palestine",
  "title": "Palestine in the Time of the Herods",
  "artwork": null,
  "unlocked_by_default": true,
  "pins": [
    {
      "id": "loc_nazareth",
      "label": "Nazareth",
      "region": "Galilee",
      "coordinates": {"x": 0.52, "y": 0.30}
    },
    {
      "id": "loc_bethlehem",
      "label": "Bethlehem",
      "region": "Judaea",
      "coordinates": {"x": 0.50, "y": 0.75}
    }
  ]
}
```

Coordinates here are placeholder positions, not historical cartographic data. Replace with verified positions when actual map artwork is provided.

Implemented in the first map increment:

- `artwork` is null (a plain placeholder sheet is drawn) or an imported image under `res://assets/`.
- A pin may carry `region` and `details` strings: player-visible authored notes shown when the location is selected. `label` is required.
- `provenance` follows the book convention. `"editorial_status": "synthetic_demo"` marks invented geography; the map view then says so. Any other map is presented with a caution that positions are not verified historical coordinates.
- Coordinates must be numbers within 0–1. Pin IDs use the `loc_` prefix and are unique within their map.

## 6. Characters (`content/characters/`)

Visitors and correspondents have stable identities independent of how their inquiries arrive.

```json
{
  "schema_version": 1,
  "id": "char_student_thomas",
  "name": "Thomas Whitaker",
  "role": "Undergraduate History Student",
  "portraits": {"neutral": null, "curious": null, "pleased": null},
  "bio": "An earnest second-year student who frequently visits the archive."
}
```

Illustrative fictional character, not a committed cast member. Dialogue may be inline in early inquiries; introduce branching dialogue records only once a real interaction requires them.

Implemented (`engine/character_loader.gd`):

- `id` (`char_` prefix) and a non-empty `name` are required. `role` and `bio` are optional strings; `provenance` follows the book convention.
- `portraits` is optional and maps a mood to `null` (placeholder) or an imported Texture2D under `res://assets/`. With no art, the visitor view draws the name's initials.
- `contact` (Build 005) is how the office sends word: an object with exactly `via` (non-empty: where the message goes, e.g. "The post office at Northfold"), `instructions` (non-empty: what happens to a message) and optional `number` (a period exchange name, e.g. "Northfold 3"; demonstration numbers must be obviously fictional). The visitor gives it when their inquiry is received, and it then appears in the telephone directory; nobody is listed before that. A case delivered by a visitor whose character has no contact is reported and not loaded, because a visitor comes back only when asked. The contact is also left by a visitor asked to come another time before their inquiry is received (Build 006).
- `appearance` (Build 006) is the person's one presentation definition: every view draws them from it (the window profile, the doorway and chooser portrait, the seated figure, the notebook and the telephone), so they are recognisably the same person everywhere. Placeholder art until final illustration; an imported `portraits.neutral` texture, when present, replaces the drawn portrait.

  ```json
  "appearance": {
    "skin": "#ecc9a8", "hair": "#7a4a2a", "coat": "#4d6b5c", "collar": "#f3ecdc", "hat": "#6e3346",
    "hair_style": "bun", "headwear": "cloche", "facial_hair": "none", "spectacles": true, "build": "slight"
  }
  ```

  `skin`, `hair` and `coat` are required colours written `"#rrggbb"`; `collar` and `hat` are optional colours. `hair_style` is `short` (default), `bun` or `none`; `headwear` `none` (default), `cloche`, `flat_cap` or `bowler`; `facial_hair` `none` (default), `moustache` or `beard`; `build` `slight`, `medium` (default) or `broad`; `spectacles` is `true` or `false` (default). Any other field or value is an error and the character is not loaded. A character without `appearance` is drawn as a neutral placeholder figure marked with their initials.

## 7. Cases / Inquiries (`content/cases/`)

A case defines a received inquiry, optional hints, valid conclusions and effects. It may become available before all of its resources arrive. A task list records received inquiries, not hidden solution criteria. The first validator supports evidence and map location; other mechanics are prospective.

```json
{
  "schema_version": 1,
  "id": "case_001",
  "title": "A Question of Geography",
  "visitor_id": "char_student_thomas",
  "delivery_method": "visitor",
  "availability": {"min_day": 1},
  "task_summary": "Why did Joseph avoid Judaea after returning from Egypt, and where did he settle?",
  "opening_dialogue": "Could you show me the records that explain why Joseph avoided Judaea and where he settled?",
  "validation": {
    "type": "evidence_and_location",
    "solutions": [
      {
        "required_evidence": ["asv_matthew_2_22-23", "page_herodian_division"],
        "location": {"map_id": "map_roman_palestine", "pin_id": "loc_nazareth"},
        "establish_connections": ["connection_joseph_herodian_context"]
      }
    ]
  },
  "hints": [
    {"tier": 1, "text": "Start with Matthew chapter 2."},
    {"tier": 2, "text": "Compare the rulers' territories in the historical reference book."}
  ],
  "on_success": {
    "dialogue": "Ah—Archelaus ruled Judaea, while Antipas governed Galilee. That explains the historical context.",
    "unlock_items": [],
    "unlock_cases": [],
    "set_flags": {"helped_thomas_first_time": true}
  },
  "on_failure": {
    "dialogue": "I'm not sure that addresses both the reason and the location. Could we look again?"
  }
}
```

For a multi-source inquiry, each solution is an alternative (OR); within a solution all required evidence and answer fields must match (AND). Extra accessible evidence does not invalidate a correct answer. Reject malformed, unknown or inaccessible references; do not require an arbitrary encounter order. A submitted selection must be achievable through the interface. Scripture coverage uses normalized constituent verses; other evidence uses stable exact IDs. The example has one authored solution, but the contract allows multiple solutions from different legitimate sources. No free-text AI grading is required.

Only the selected accepted solution establishes its specified relationship IDs. Effects in `on_success` run once per resolved case. A case may resolve without establishing a reusable connection. Connection IDs are stable author-defined identifiers for specific demonstrated relationships; reuse an ID only for the same relationship. A dedicated connection catalog can be introduced when independent discoveries need it; do not require a graph framework for the slice.

The Matthew example explicitly includes verse 23, where the settlement is identified, rather than making verse 22 alone prove Nazareth. Its historical reference is a fictional example requiring factual verification. The first actual prototype may choose a different question.

Potential future validation types (not implemented requirements): `evidence_pair`, `chronology_order`, and others justified by gameplay. A first identification type is implemented (below).

Implemented (`engine/case_loader.gd`, `engine/inquiry_validator.gd`). The loader accepts only what this build can run and reports everything else; a case with errors is not loaded:

- Fields: `schema_version`, `id` (`case_`), `title`, `visitor_id` (`char_`), `delivery_method`, optional `availability`, `task_summary`, `opening_dialogue`, optional `waiting_dialogue` (what the visitor says while the inquiry is open), optional `doorway_dialogue` (Build 006: a brief greeting and request spoken on the threshold at the first visit, before they are invited in; the question itself stays in `opening_dialogue`, told once seated; without it the doorway uses a generic line), `validation`, optional `hints`, `on_success`, `on_failure`, optional `provenance` and `tags`. Any other field is an error ("… is not supported in this build"), as are unknown fields inside `availability`, solutions and `on_success`.
- `delivery_method`: `"visitor"` only. The case's visitor comes to the office door; the inquiry is received once, when the player accepts it.
- `availability` is the predicate of §8. Without it the case is eligible only through an explicit `unlock_cases` effect; `{}` makes it eligible at once. `min_day` is a positive integer, `required_resolved_cases` must name loaded cases and `required_flags` uses snake_case flag names with boolean, number or string values. Unknown predicate fields are errors.
- `validation.type`: `"evidence_and_location"` or `"identification"` (Build 008, below). `required_evidence` lists book page IDs (`page_…`), artifact view IDs (`view_…`, §4) and canonical Scripture passages (`asv_…`, §2), each once; mixed evidence is allowed. A Scripture reference must be canonically written (the case loader checks the form; the library checks it against the edition), the library must have a Bible, and the passage may not include a verse the edition omits. For `evidence_and_location`, `location` needs both `map_id` and `pin_id`. `establish_connections` are `connection_` IDs.
- `identification` (Build 008) is the smallest non-geographical contract: what something is, or whose mark it bears, shown by evidence alone. Its solutions have `required_evidence` and optional `establish_connections`, and no `location` (one is an error). The validation may add `competing_evidence`: page and view IDs that each support a *rival* identification (the plausible alternatives). None may also be required by a solution. Presenting any of them is naming another answer as well, so the submission is incorrect rather than "extra evidence". There is no free-text answer and no attribute matching: the authored evidence combinations are the whole contract.

  ```json
  "validation": {
    "type": "identification",
    "solutions": [
      {"required_evidence": ["view_demo_wooden_token_front", "page_demo_marks_mill"],
       "establish_connections": ["connection_demo_token_is_northfold_mill_tally"]},
      {"required_evidence": ["view_demo_wooden_token_back", "page_demo_marks_mill"],
       "establish_connections": ["connection_demo_token_is_northfold_mill_tally"]}
    ],
    "competing_evidence": ["page_demo_marks_carriers", "page_demo_marks_ferry", "page_demo_marks_market"]
  }
  ```
- `hints`: `{tier, text}` with unique positive tiers, shown in tier order and only when the player asks.
- `on_success`: `dialogue` (required) plus the effect vocabulary of §8: `unlock_items` (book, map or artifact IDs), `unlock_cases` (case IDs, not the case itself) and `set_flags`. `on_failure.dialogue` is required and should be non-revealing.

Submission rules as implemented: every submitted reference is checked first, and any malformed, unknown or inaccessible page or artifact view, a view never looked at, any malformed, reversed, non-canonical or nonexistent Scripture reference, a passage when the Bible is not accessible, a page never viewed or a passage from a chapter never read, or an unknown or inaccessible map/pin, **rejects** the submission even beside correct evidence. Otherwise, for an identification, any competing evidence makes it incorrect. Then solutions are tried in authored order (OR); the first whose evidence is all present (AND, any order, extras allowed: pages and views by exact ID, Scripture by verse coverage, §2) with the same map and pin (for `evidence_and_location`) resolves the case. A valid place added to an identification's findings is a harmless extra. A rejected or incorrect submission keeps the inquiry open and the findings unchanged, and gives `on_failure.dialogue`. Resolution records the case, only the matched solution's connections, and the success effects, once.

Pages can be added to findings only after they have been viewed, an artifact's face only after it has been looked at (while the artifact is available), a Scripture passage only from a chapter opened in the Bible, and a place only after it has been inspected on the map, so every submission is one the interface can produce. Findings, hints and status are kept per case: several inquiries can be open at once, the same page or passage may be collected for more than one of them, overlapping passages are separate findings, and a submission is always judged by the case it is made to. The demo inquiries' intended reasoning is documented in [demo_inquiry.md](demo_inquiry.md), [demo_inquiry_honest_measure.md](demo_inquiry_honest_measure.md) and [demo_inquiry_road_from_egypt.md](demo_inquiry_road_from_egypt.md) and [demo_inquiry_grandmothers_token.md](demo_inquiry_grandmothers_token.md).

## 8. Availability, Events and Progression (`content/events/`)

Initial convention: a resource with `unlocked_by_default: true` is accessible at start; others become available through effects. A case's eligibility is either an explicit unlock or its authored availability predicate (omit the predicate for explicitly unlocked-only cases). Predicate fields are conjunctive: `min_day` (positive integer), `required_resolved_cases` (array of case IDs) and `required_flags` (object mapping flag names to required values), when present. Explicit unlock is an alternative eligibility route, not receipt; persist it until delivery. An explicitly present empty predicate is eligible immediately. A missing predicate is not an automatic unlock. An eligible inquiry is received only once when its delivery is applied; do not confuse eligibility with receipt. In the prototype, receive eligible cases at a deterministic progression checkpoint; more elaborate scheduling is deferred. Events use the same predicate evaluation and one-shot delivery semantics. Choose an explicit day-advance interaction for the prototype, not a clock tied to real time.

Illustrative delivery independent of an unresolved inquiry:

```json
{
  "schema_version": 1,
  "id": "event_day_2_delivery",
  "availability": {"min_day": 2},
  "effects": {
    "unlock_items": ["doc_expedition_letter_01"],
    "unlock_cases": [],
    "set_flags": {"received_expedition_letter": true}
  }
}
```


The referenced letter must exist in a real package. Both case success and delivery effects use the same effect vocabulary. `unlock_items` names accessible resources, `unlock_cases` grants case eligibility, and `set_flags` sets authored values. Apply once; persist applied event IDs. Avoid dependence on unspecified execution order: process eligible events consistently and reevaluate after state changes, with finite one-shot effects. A player must be able to reach required deliveries without first solving a case that depends on them. Specific visitor scheduling, conflict rules and complex branching are deferred until needed.

### As implemented (Build 004, with the visitor lifecycle of Builds 005 and 006)

`engine/availability.gd`, `engine/effects.gd`, `engine/event_loader.gd`, `engine/game_session.gd`:

- **Days.** The game starts on day 1. The day changes only when the player confirms the next day at the office calendar, by exactly one, and never because of an inquiry's state. Since Build 013 each day has a daytime and an evening (`progress.phase`): the calendar first offers **Close for the evening**, then, at night, **Turn to** the next weekday (Build 029, #81: the player sees weekdays, never the day count). Nothing has a deadline: open and declined inquiries, findings and books are unchanged by a new day.
- **Predicates.** `min_day`, `required_resolved_cases`, `required_flags` and (Build 013) `phase`, all of which must hold; any other field is an error. An empty predicate holds at once. `phase` is `"day"` or `"night"`: the predicate holds only in that phase of the day; without it, in either. It is meant mainly for events (a night-only occurrence); a case or drawer may use it too, and simply becomes expected or accessible at a checkpoint in that phase.
- **Eligibility.** A case is eligible when it has been explicitly unlocked (an `unlock_cases` effect) or its predicate holds. Eligible is not received. Explicit unlocks are saved until receipt.
- **Visits (Build 005).** Visitor presence is separate from inquiry state. At each checkpoint below, every eligible visitor case not yet received and not already visiting becomes *expected* (`arriving`); once expected, it stays so even if its predicate later stops holding. The office presents one arrival at a time, first come first served, and only at the desk; the knock makes the visitor *at the door*. Answering the door (Build 006) opens the doorway, which changes nothing; inviting them in seats them (*seated*, one at a time). At the initial consultation the player takes on the inquiry (it is received, the visitor's contact becomes known, and they go home) or says "Not now". Asking a first-time visitor to come another time, from the doorway or the chair, makes the case *deferred*: the visit ends, the contact becomes known, and the case is listed in `deferred_cases` until it is received. A deferred case is not expected again on its own; a telephone call (an initial consultation request) makes it expected once, and it is still not received until taken on in the chair. An open inquiry's visitor is *away* (no visit record) until the player asks them back by telephone, which makes them expected again; a request while they are expected, at the door or seated changes nothing, and resolved inquiries, or questions never heard and never deferred, are not offered. A returning visitor asked at the door to come another time goes home with the inquiry open and callable. At a return consultation, presenting findings (right, wrong or empty) or "Not yet" ends the visit. Saved: the ordered visit records, the deferred cases (save version 4) and the known contacts; nothing about the transient window and knock presentation, which simply starts again after a restart.
- **Effects.** Case `on_success` and event `effects` share one vocabulary: `unlock_items`, `unlock_cases`, `set_flags`. Unlocked books, maps and artifacts never become unavailable again. A resource that arrives later goes to its home storage (shelf, tray or specimen cabinet), not the desk, and the office says where. An available resource that is not a default and has never been opened (for an artifact, never looked at) is *unread* (shown as **New** for books and artifacts, **Unread** for letters), wherever it lies.
- **Events.** A file under `content/events/` with exactly `schema_version`, `id` (`event_`), `availability` (required), `effects` (required, non-empty) and optional `arrival_notice` (a short line shown when it happens; it should say what arrived, not why it matters), `provenance` and `tags`. Anything else, such as a delay, repeat or chance, is reported as unsupported and the event is not loaded.
- **Processing.** At four checkpoints only (when a session starts, after a day advance, when the evening begins (Build 013), after a resolution) the session repeatedly applies the first eligible, unapplied event in manifest order until none is left. Each event applies at most once, so processing always ends, and the same history always applies the same events in the same order. Applied event IDs are saved; nothing is delivered twice, including across restarts.

```json
{
  "schema_version": 1,
  "id": "event_demo_day_3_post",
  "availability": {"min_day": 3},
  "effects": {"unlock_items": ["book_demo_professor_letter"], "set_flags": {"demo_professor_letter_arrived": true}},
  "arrival_notice": "The morning post brought a letter from the professor."
}
```

### 8.x Deliveries (Build 014)

An event may declare `deliveries`: the packages its unlocks arrive in, by the drop box on the office door. Delivering or opening a package is not reading, finding or collecting anything.

```json
"deliveries": [
  {"id": "delivery_demo_token_parcel", "kind": "parcel",
   "label": "A small parcel in brown paper, tied with string",
   "contents": ["artifact_demo_wooden_token"]}
]
```

- `id`: `delivery_` prefix, unique in the library.
- `kind`: `letter` (exactly one item, a correspondence book; nothing to open) or `parcel` (one or more items, hidden until opened).
- `label`: non-empty, shown on the drop box close-up.
- `contents`: book or artifact IDs from the same event's `effects.unlock_items`, not available by default, in no other package.

A packaged thing is in the drop box from the event until the player takes it out, to its home (tray, cabinet or shelf) or to the desk, once. Unlocks not in any package arrive as before. Content with no `deliveries` behaves exactly as in earlier builds.

### 8.y The one predicate (Build 029)

`engine/availability.gd` is the only condition vocabulary in the game. It is used by cases, events, drawers, places, story chapters and occurrences, calls, encounters, correspondence recipients and requests, and weather rules. Build 015's separate story condition was retired into it. Besides `min_day`, `required_resolved_cases`, `required_flags` and `phase`, a predicate may hold:

- `max_day` (0 = no upper bound): the day count is at most this.
- `required_open_cases`: each case received and not yet resolved.
- `in_chapter`: that chapter is the current one. `chapter_reached`: it has been entered (chapters only move forward). `min_days_in_chapter`: at least that many days since the current chapter began.
- `after_occurrence: {"id": "occurrence_…", "days": N}`: that occurrence was acknowledged at least N days ago.
- `at_place`: the player is at that place (`loc_office` is the office).

Days are an internal scheduling count. They appear in predicates and saves, never in the ordinary player interface. No key makes the story move by elapsed time alone: chapter exits name what must have happened, and `min_days_in_chapter` is a minimum, never a deadline.

Every package arrives through the one drop box: an event's `deliveries`, a story letter (§14) or a correspondence reply (§14). A letter in the drop box can be seen; a parcel's contents are hidden until it is opened. Opening a reply or story letter applies its effects once.

## 9. Workshop: Automated and Editorial Validation

Introduce validation alongside the implemented content surface, not as a separate upfront software project.

Implemented: structural and referential checks in the loaders, and the reachability check in `engine/progression_check.gd`, run whenever a library loads. It explores every progression the rules allow (advance a day, or resolve any expected case whose solution's books, artifacts and map (if it needs a place) are available at that moment; events apply as in the game), capping days at the largest authored `min_day`. As in the game, a case becomes expected when it is eligible at a checkpoint and stays receivable afterwards. Build 004 instead required a case to be eligible when it was resolved, which wrongly reported a case such as: eligible only while a flag is set, the flag cleared by a day 2 event, the solution's book delivered on day 3 (its visitor came on day 1, so it is reachable). That example is in `tests/office_tests.gd`. A case whose predicate never holds at any checkpoint is still reported. It reports, with the reason and what is missing: books, maps and artifacts that never become available (and which unlocker can never happen); cases that can never become eligible (an unmet predicate, a flag nothing sets, no explicit unlock); cases none of whose solutions can be reached (a resource only the case itself unlocks, or one that arrives only after the case is resolved); and events that can never happen. A cycle with an independent way in is not reported.

1. **Structural and referential integrity:** reject malformed supported records, duplicate IDs in their respective scopes, missing pages/range verses, unknown validation types, unresolved required references and non-null missing assets. Validate normalized map coordinates and one-shot event identities. Check actual export inclusion separately.
2. **Reachability:** use availability rules, starting resources, day progression and possible success effects to check whether mandatory content and at least one intended solution per reachable inquiry can become accessible. Detect mutually dependent locks with no independent entry path; a cycle with another valid path is not necessarily broken. A branching story need not expose every case in every run. Report assumptions and review branches manually until richer analysis is justified.
3. **Ambiguity:** evaluate actual clues against viable candidates and authored alternatives. Do not ban identical artifact signatures merely because they are identical. Flag cases where required discrimination cannot be made with accessible evidence, or multiple plausible answers are unfairly rejected.
4. **Historical and editorial review:** verify Scripture transcription, historical facts, source/fiction distinctions, period plausibility and asset rights. Automated schema checks cannot establish accuracy, educational quality or enjoyment.

Only public-safe examples belong in this public repository. Production puzzle data and solutions must remain in the separate private corpus until release; exported offline games contain their own solution data. No CI, private content, or validators are implemented by this document.

## 10. Library Manifest (`content/library.json`)

An explicit list of the books, maps, artifacts, characters, cases and events present in the office. It is not a catalog or availability system: it names each record's expected stable ID and the file holding it.

```json
{
  "schema_version": 1,
  "id": "library_demo_office",
  "content_version": "demo-1",
  "books": [
    {"id": "book_demo_handling_old_books", "path": "res://content/books/book_demo_handling_old_books.json"}
  ],
  "maps": [
    {"id": "map_demo_valley", "path": "res://content/maps/map_demo_valley.json"}
  ],
  "characters": [
    {"id": "char_demo_edith_carrow", "path": "res://content/characters/char_demo_edith_carrow.json"}
  ],
  "cases": [
    {"id": "case_demo_kells_crossing", "path": "res://content/cases/case_demo_kells_crossing.json"}
  ]
}
```

- Entry IDs use the resource's prefix and appear once per list. Paths are `res://…json`.
- The file at `path` must declare the listed `id`. A mismatch is an error and that resource is not shown; a wrong path never silently substitutes other material.
- Invalid or missing entries are reported together. Valid entries still load, so one broken file does not hide the rest of the office.
- Order is presentation order (shelf order). A book's `shelf_location` decides where it starts: `"desk"` puts it on the desk, any other value on the bookshelf.
- `artifacts` (Build 008), `characters`, `cases` and `events` are optional lists in the same form. Artifact order is cabinet order. Event order is processing order (§8). `content_version` is an optional string recorded in saves; the library `id` must match a save's `library_id` for the save to load.
- `unlocked_by_default` is honoured (§8). Several maps may be listed (Build 007): the wall shows the one last looked at (at first, the first available), and the map view offers "Next map".
- At most one `scripture_volume` (§2, §3); a second is reported and not loaded.
- `desk` (Build 010) is an optional single entry `{"id": "desk_…", "path": "res://…json"}` (§11), loaded before the books so their drawers can be checked.
- `atlas` (Build 016) is an optional single entry `{"id": "atlas_…", "path": "res://…json"}` (§12), loaded after the events; a broken atlas is reported and not used, so the office still works.
- `succeeds` (Build 029) is an optional list of earlier library ids. A save of one of those libraries opens in this library (`migrated_from_library`), keeping everything that still resolves. The campaign `succeeds` `library_demo_office`, so slots saved before Build 029 continue in it.
- `calls`, `encounters` and `interludes` (lists), and `town`, `correspondence`, `weather` and `story` (single entries), are the integrated systems (Build 029, §14, `engine/integrated_content.gd`). Each is optional. A file with a broken reference is reported and not used, and the rest of the library still loads. A library without them plays exactly as before.
- Cross-file checks: page IDs are unique across all books (a later book reusing one is not loaded), and view IDs across all artifacts (likewise); a case's visitor, evidence pages, views and Scripture passages, competing evidence (which need the library's Bible), map and pin, and the items, cases and resolved cases named by its predicate and effects must exist (otherwise the case is not loaded); the same applies to an event's predicate and effects; the reachability check (§9) then reports anything that can never become available, eligible, solvable or happen.

## 11. The Desk (`content/desk/`, Build 010)

> **Provisional.** The construction of the desk, which drawers open, what they hold and when, and their look are placeholder test choices for the public demonstration, not narrative decisions.

The professor's desk seen from the player's side: drawers with stable logical IDs, their arrangement, and when each becomes accessible. What each drawer holds is authored on the resources (`storage: "desk_drawer"`, `drawer`, §3 and §4), never on the drawer, so an item has exactly one home.

```json
{
  "schema_version": 1,
  "id": "desk_demo_professor",
  "title": "The professor's desk",
  "drawers": [
    {"id": "drawer_demo_left_1", "label": "Left pedestal, first thin drawer", "bank": "left", "size": "thin"},
    {"id": "drawer_demo_centre", "label": "Centre drawer", "bank": "centre", "size": "thin", "unlock": {}},
    {"id": "drawer_demo_right_1", "label": "Right pedestal, first thin drawer", "bank": "right", "size": "thin", "unlock": {}}
  ],
  "provenance": {"kind": "fictional_in_world", "editorial_status": "synthetic_demo"},
  "tags": ["demo", "desk"]
}
```

As implemented (`engine/desk_loader.gd`; any other field is an error):

- `id` (`desk_…`) and `title` are required; `provenance` and `tags` follow the book convention.
- `drawers` is a non-empty array. Each drawer has a unique `id` (`drawer_…`, stable and independent of art or coordinates), a non-empty `label` (what the player is told, for example when it is locked), a `bank` (`left`, `right` or `centre`) and a `size` (`thin`, `medium` or `large`; presentation draws them in the ratio 1 : 1.55 : 2.2). A pedestal holds at most six drawers and the centre one. A bank's drawers are listed from the top.
- `unlock` is optional: an availability predicate (§8: `min_day`, `required_resolved_cases`, `required_flags`). It is evaluated at the same checkpoints as events (session start, after a day advance, inside a resolution); once it holds the drawer is accessible for the rest of the game, even if a flag later changes. `{}` means accessible from the start. Without `unlock` the drawer stays locked in this content. An unknown case in `required_resolved_cases` is reported and the drawer stays locked.
- Opening an accessible drawer for the first time finds (makes available) every resource kept in it. Before that nothing in it is listed, offered for comparison or accepted as evidence. Finding is not collecting: nothing is added to an inquiry's findings. An empty drawer is valid.
- The reachability check (§9.2) follows drawers: a drawer whose condition never holds, and any resource kept in it (or in a drawer with no `unlock`), is reported.
- Keys, lock picking, hidden compartments and clue chains are not part of this format.

## 12. Places Beyond the Office (`content/locations/`, Build 016)

> **Provisional.** The demonstration's two destinations, their people and what is learned there are neutral, synthetic placeholders. They decide nothing about the town's geography, how travel is presented, travel time or cost, night travel, or the story.

The office is home (`loc_office`); the atlas lists the other places, each an authored, fixed-perspective environment in the same tradition as the office. A change of viewpoint within a place is a **link**; a journey to another place is a **route**. The library names its atlas with an optional `"atlas": {"id": "atlas_…", "path": "res://….json"}` entry (§10); a library without one has no travel.

```json
{
  "schema_version": 1,
  "id": "atlas_demo_town",
  "home": {"id": "loc_office", "name": "The office", "routes": ["loc_demo_record_office", "loc_demo_market_hall"]},
  "locations": [{"id": "loc_demo_record_office", "path": "res://content/locations/loc_demo_record_office.json"}],
  "art": "res://content/locations/art_demo_placeholder.json"
}
```

A location file (`engine/atlas_loader.gd`; any other field is an error):

```json
{
  "schema_version": 1,
  "id": "loc_demo_market_hall",
  "name": "The Old Market Hall",
  "summary": "One line for the travel list: why one might go, never what will be found.",
  "availability": {"required_flags": {"travel_market_hall_known": true}},
  "arrival_viewpoint": "vp_demo_market_hall_square",
  "routes": ["loc_office", "loc_demo_record_office"],
  "viewpoints": [
    {
      "id": "vp_demo_market_hall_square",
      "name": "The square, facing the hall",
      "description": "One line shown with the view.",
      "links": [{"to": "vp_demo_market_hall_inside", "label": "Inside the hall", "side": "back"}],
      "features": [
        {
          "id": "feat_demo_market_hall_stone",
          "kind": "fixture",
          "label": "Foundation stone",
          "area": [0.4, 0.5, 0.2, 0.18],
          "passages": [{"heading": "Cut into the stone", "body": "…"}],
          "discovery": {"id": "disc_demo_hall_stone_notes", "title": "Your copy of the foundation stone",
            "note": "Filed with your correspondence in the office.", "unlock_items": ["book_demo_notes_hall_stone"]}
        }
      ]
    }
  ]
}
```

- **IDs.** `loc_`, `vp_`, `feat_` and `disc_`, unique across the whole atlas (a save names each alone). The file must declare the ID the atlas expects.
- **Availability.** `availability` (on a location or a feature) is the library's predicate (§8: `min_day`, `required_resolved_cases`, `required_flags`); absent means always. A closed place is not listed for travel at all, so the list never hints at what is to come; a feature that is not there (a person who comes only on market days) is simply not drawn.
- **Routes.** `home.routes` and each location's `routes` name the home or atlas locations, never the place itself. Every location must route to `loc_office`: there is always a way home. A location no route leads to is reported.
- **Viewpoints and links.** At least one viewpoint; `arrival_viewpoint` is one of them. A link names a viewpoint of the same place (a journey elsewhere is a route), with a `label` (where it leads) and a `side` (`left`, `right` or `back`, at most one each). Every viewpoint must be reachable from the arrival viewpoint.
- **Features.** `kind` is `fixture` (a reference or object to examine) or `person` (with a `person_name`). `area` is `[x, y, width, height]` in the view's normalized coordinates (within 0–1); keep it below the top fifth of the view and clear of the top-right corner, where the place's name and **Leave…** sit (the tests check the demo at the base and phone-landscape sizes). `passages` are what examining shows or what the person says.
- **Discoveries.** Optional, one per feature: something the player writes down. Its effects are the library's (§8), limited to `unlock_items` and `set_flags`: a book, letter or artifact that becomes available **in its own office home** (the player's notes are filed in the correspondence tray), and flags that open a place, a feature or a desk drawer (§11). A discovery may not unlock what a desk drawer keeps (that is found by opening the drawer) or what the library lacks. Nothing is carried as an inventory, and nothing is moved to the desk.
- **Reachability (§9).** The check treats every discovery whose place and feature can be reached as made (discoveries only add things). It reports discoveries that can never be made, and what only travel provides is reachable through them.

**Art binding** (`art`, a separate file, `engine/location_art.gd`): `{"schema_version": 1, "id": "art_…", "viewpoints": {vp_id: {"style": "interior" | "hall" | "outdoor", "wall": "#rrggbb", "ground": "#rrggbb", "accent": "#rrggbb", "image": null}}, "features": {feat_id: {"color": "#rrggbb"}}, "provenance": {…}}`. Every viewpoint must be bound; `image`, when given, is an imported texture under `res://assets/` that replaces the placeholder painter. Rules never read this file, so painted scenes replace the placeholders without touching a location file.
## 13. Illustrated Interludes (`content/interludes/`, Build 018)

Authored picture-and-text sequences shown outside ordinary play. The schema, validation rules and host contract are in [Illustrated Interludes](interludes.md). Interludes carry no effects or predicates: whatever requests one owns its consequences.

## 13. The Town Plan (`content/town/`, Build 020 prototype)

The town travel map is separate from the scholarly maps of §5: it records where destinations are, not evidence. Its format (places with acceptance regions, direction sources and their deduce or transfer policy, artwork kept apart, and the mock host's bindings), its validation and its contract for travel are in [town_map.md](town_map.md). It is an isolated prototype and is not loaded through `library.json`.


## 14. The Integrated Systems (Build 029)

These files are named by the library manifest (§10). They are loaded and cross-checked by `engine/integrated_content.gd`, and they use the one predicate (§8.y) and the one effect vocabulary (§8). The game's working example is `content/campaign/`; see [integration.md](integration.md) for how they behave in play.

### Story: chapters and occurrences (`story`, `engine/story/`)

```json
{
  "schema_version": 1, "id": "story_campaign_demo", "label": "…",
  "chapters": [
    {"id": "chapter_campaign_two", "label": "The market and the river",
     "entrance": {"min_day": 3},
     "exit": {"required_resolved_cases": ["case_demo_honest_measure"], "min_days_in_chapter": 1},
     "on_enter": {"set_flags": {"campaign_second_chapter": true}}}
  ],
  "occurrences": [
    {"id": "occurrence_campaign_carrow_rings", "chapter": "chapter_campaign_one",
     "condition": {"required_open_cases": ["case_demo_kells_crossing"]},
     "presentation": {"kind": "telephone", "cue": "The telephone is ringing.", "sound": true,
                      "call": "call_demo_carrow_followup"},
     "text": {"heading": "A call from the lake road", "body": "…"}}
  ]
}
```

**Chapters**

- At least one chapter is required. Chapter keys: `id`, `label`, `entrance` (required), `exit` and `on_enter`.
- The story starts in the first chapter. It moves to the next chapter when the current one's `exit` and the next one's `entrance` both hold. Chapters only move forward, and they never move because days pass alone.

**Occurrences**

- Occurrence keys: `id`, `chapter`, `condition` (required), `sequence`, `presentation`, `text` (`heading` required, `body`), `lifecycle` (`acknowledge` or `ambient`), `optional`, `effects` and `repeat`.
- An occurrence with a `chapter` becomes due only while that chapter is current. Once due, it stays due until presented and acknowledged, even in later chapters.
- `presentation.kind` is one of the following, and `cue` (required) is its visual text:
  - `correspondence`: optional `delivery`, a package (§8.x) that arrives in the drop box;
  - `knock`: optional `encounter`, a door conversation;
  - `telephone`: optional `call`;
  - `sound`: optional `audio`, a `cue_…` from the audio manifest;
  - `interlude`: required `interlude`.
- Effects apply once, on acknowledgement (ambient: when presented).

### Telephone calls (`calls`, `engine/telephone_call_data.gd`)

These are Build 019's call files. Incoming calls are presented by a `telephone` occurrence. Outgoing calls (`direction: "outgoing"`, naming the `character_id` called) are offered in the telephone's directory once available. A call's `effects` and the chosen outcome's effects apply once, when it is completed. The caller is the library's character, the same person as at the door.

### Encounters (`encounters`, `engine/encounter_data.gd`)

These are Build 025's conversation files. Their people are the library's characters. A door encounter is played by a `knock` occurrence. A place encounter is reached from a feature at a place in the atlas (§12). What is said may add to heard information and to the town plan. Effects apply once, when the conversation ends.

### Interludes (`interludes`)

These are Build 018's interlude files (see [interludes.md](interludes.md)), played by an `interlude` occurrence. The exact context is restored afterwards.

### The town plan (`town`, `engine/town/town_map.gd`)

This is Build 020's town plan, with its places tied to atlas locations. A place is **heard of** from conversation or documents. It becomes **located** once its position is established on the plan, and **visitable** once located and available.

### Correspondence (`correspondence`, `engine/correspondence/correspondence_book.gd`)

```json
{
  "schema_version": 1, "id": "corr_campaign_writing_case",
  "recipients": [{"id": "rcp_campaign_university", "name": "The University Library", "address": "…",
                  "media": ["letter", "telegram"], "known_when": {"chapter_reached": "chapter_campaign_two"}}],
  "requests": [{"id": "req_campaign_university_query", "recipient": "rcp_campaign_university",
                "medium": "letter", "intention": "Ask the university what it holds", "summary": "…",
                "reply": {"after_mornings": 7, "sender": "The University Library", "kind": "document",
                          "delivery": {"id": "delivery_campaign_university_reply", "kind": "parcel",
                                       "label": "…", "contents": ["book_campaign_university_reply"]},
                          "effects": {}}}]
}
```

- A recipient is listed once `known_when` holds, and a request once `eligible_when` holds.
- A reply arrives `after_mornings` mornings after sending (1–60; never at once), as a real package in the drop box. Its contents must be library books or artifacts that are not available by default. Several replies may be pending at once.
- The reply's `effects` apply once, when it is first opened.
- The Build 026 laboratory's format is still read: `after_checkpoints` counts mornings, and `all_flags` becomes required flags. An inline `document` is refused with an explanation, because a reply's letter must be a library book.

### Weather (`weather`, `engine/weather/weather_book.gd`)

```json
{"schema_version": 1, "id": "weather_campaign_rules", "rules": [
  {"id": "weather_campaign_river_mist", "weather": "mist", "places": ["loc_campaign_river_path"]},
  {"id": "weather_campaign_second_night_rain", "weather": "light_rain",
   "availability": {"chapter_reached": "chapter_campaign_two", "phase": "night"}}]}
```

- The first rule that holds, for the place the player is in, gives the weather; with none, it is clear.
- `weather` is a preset (`clear`, `still`, `overcast`, `light_rain`, `heavy_rain`, `wind_rain`, `mist`) or `{condition, intensity, wind, still}`.
- Weather is presentation only and independent of the phase of the day. It is never saved, no predicate can name it, and it never covers a book, map or object being read or examined.
