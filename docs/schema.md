# Archivist — Content Schema Specification

> **Status:** Foundational schema (v0.2); illustrative contract for the first playable slice. Books (§3), maps (§5), characters (§6), cases (§7, a supported subset), one-shot events (§8) and the library manifest (§10) have loaders with validation in `engine/`. Availability predicates, explicit case unlocks, days and the shared effect vocabulary (§8) are implemented, as is the reachability check (§9.2). Scripture (§2) and artifacts (§4) are not yet implemented.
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

Store a verified transcription of the chosen edition as a standalone indexed dataset under `content/scripture/asv_1901.json`. Preserve its text and verse boundaries; record the actual source, edition and rights in the corpus metadata before distribution. The original edition's public-domain status does not automatically establish the rights of every modern transcription or annotation in every distribution territory.

### Canonical reference format

`asv_{book}_{chapter}_{verse}` or `asv_{book}_{chapter}_{start_verse}-{end_verse}`. Use one documented canonical book-key vocabulary; e.g. `matthew`, `1kings`. Version 1 uses inclusive single-chapter ranges; cross-chapter selections can use multiple references. A range resolves to each constituent verse, not a separately duplicated text entry. Validate bounds, order and completeness. Normalize selected verse ranges to verse IDs when checking coverage so an accessible broader selection can satisfy a narrower required passage.

Illustrative single-entry dataset shape (not a complete transcription):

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

The full dataset must be verified before the example inquiry can run. Access through the Bible resource `book_asv_1901` is required to submit its verses; ordinary books may link to passages but do not grant access to a locked resource by themselves.

## 3. Books & Documents (`content/books/`)

Reference books, letters, field journals, clippings and museum catalogs share an addressable reading structure. Bible volumes can use a separate resource type pointing to the Scripture dataset instead of copying its text. A page can be relevant to several inquiries or none at all.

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

Implemented home storage (Build 005, `engine/book_loader.gd`): optional `storage` names where a resource is kept when it is not on the desk. `reference_book`, `field_journal` and `museum_catalog` are kept on the `"bookshelf"`; a `letter` in `"correspondence"` (the tray beside the desk); a `newspaper_clipping` on the bookshelf unless authored as correspondence. The first allowed storage is the default; any other combination is an error. `shelf_location: "desk"` means a resource available from the start begins on the desk; it is refused on a resource that arrives later (it is delivered to its storage) and correspondence takes no other `shelf_location`. A letter is never shown as a shelf spine. Letters keep the same reading, page and evidence contract as books.

## 4. Artifacts (`content/artifacts/`)

An artifact may have visible properties and separately authored historical identification. The player-facing description and artwork must not reveal the hidden answer unless the player has established it. Attributes support optional authoring analysis; they are not a universal identification mechanism.

```json
{
  "schema_version": 1,
  "id": "artifact_coin_antipas_01",
  "name": "Unidentified Bronze Coin",
  "identified_name": "Bronze Coin of Herod Antipas",
  "provenance": {
    "kind": "fictional_in_world",
    "editorial_status": "illustrative_unverified"
  },
  "artwork": null,
  "magnified_artwork": null,
  "unlocked_by_default": false,
  "description": "A worn bronze coin. No human portrait is visible.",
  "attributes": {
    "category": "coin",
    "metal": "bronze",
    "script": "greek",
    "portrait": "none",
    "iconography": "palm_branch",
    "title_inscription": "tetrarch"
  },
  "tags": ["coin", "bronze"]
}
```

The example is not an authenticated identification of a particular historical coin. Compare actual visible clues, inscriptions and source records before authoring a real inquiry. Similar attributes can be intentional; only a specific inquiry's evidence and permitted conclusions determine whether ambiguity is a defect.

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

Potential future validation types (not implemented requirements): `evidence_pair`, `artifact_identification`, `chronology_order`, and others justified by gameplay.

Implemented (`engine/case_loader.gd`, `engine/inquiry_validator.gd`). The loader accepts only what this build can run and reports everything else; a case with errors is not loaded:

- Fields: `schema_version`, `id` (`case_`), `title`, `visitor_id` (`char_`), `delivery_method`, optional `availability`, `task_summary`, `opening_dialogue`, optional `waiting_dialogue` (what the visitor says while the inquiry is open), optional `doorway_dialogue` (Build 006: a brief greeting and request spoken on the threshold at the first visit, before they are invited in; the question itself stays in `opening_dialogue`, told once seated; without it the doorway uses a generic line), `validation`, optional `hints`, `on_success`, `on_failure`, optional `provenance` and `tags`. Any other field is an error ("… is not supported in this build"), as are unknown fields inside `availability`, solutions and `on_success`.
- `delivery_method`: `"visitor"` only. The case's visitor comes to the office door; the inquiry is received once, when the player accepts it.
- `availability` is the predicate of §8. Without it the case is eligible only through an explicit `unlock_cases` effect; `{}` makes it eligible at once. `min_day` is a positive integer, `required_resolved_cases` must name loaded cases and `required_flags` uses snake_case flag names with boolean, number or string values. Unknown predicate fields are errors.
- `validation.type`: `"evidence_and_location"` only. `required_evidence` lists book page IDs (`page_…`), each once. Scripture references (`asv_…`) are diagnosed as unsupported rather than treated as verified. `location` needs both `map_id` and `pin_id`. `establish_connections` are `connection_` IDs.
- `hints`: `{tier, text}` with unique positive tiers, shown in tier order and only when the player asks.
- `on_success`: `dialogue` (required) plus the effect vocabulary of §8: `unlock_items` (book or map IDs), `unlock_cases` (case IDs, not the case itself) and `set_flags`. `on_failure.dialogue` is required and should be non-revealing.

Submission rules as implemented: every submitted reference is checked first, and any malformed, unknown, unsupported (Scripture) or inaccessible page, or an unknown or inaccessible map/pin, **rejects** the submission even beside correct evidence. Otherwise solutions are tried in authored order (OR); the first whose evidence is all present (AND, any order, extras allowed) with the same map and pin resolves the case. A rejected or incorrect submission keeps the inquiry open and the findings unchanged, and gives `on_failure.dialogue`. Resolution records the case, only the matched solution's connections, and the success effects, once.

Pages can be added to findings only after they have been viewed, and a place only after it has been inspected on the map, so every submission is one the interface can produce. Findings, hints and status are kept per case: several inquiries can be open at once, the same page may be collected for more than one of them, and a submission is always judged by the case it is made to. The demo inquiries' intended reasoning is documented in [demo_inquiry.md](demo_inquiry.md) and [demo_inquiry_honest_measure.md](demo_inquiry_honest_measure.md).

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

- **Days.** The game starts on day 1. The day changes only when the player confirms **End the day** at the office calendar, by exactly one, and never because of an inquiry's state. Nothing has a deadline: open and declined inquiries, findings and books are unchanged by a new day.
- **Predicates.** `min_day`, `required_resolved_cases` and `required_flags`, all of which must hold; any other field is an error. An empty predicate holds at once.
- **Eligibility.** A case is eligible when it has been explicitly unlocked (an `unlock_cases` effect) or its predicate holds. Eligible is not received. Explicit unlocks are saved until receipt.
- **Visits (Build 005).** Visitor presence is separate from inquiry state. At each checkpoint below, every eligible visitor case not yet received and not already visiting becomes *expected* (`arriving`); once expected, it stays so even if its predicate later stops holding. The office presents one arrival at a time, first come first served, and only at the desk; the knock makes the visitor *at the door*. Answering the door (Build 006) opens the doorway, which changes nothing; inviting them in seats them (*seated*, one at a time). At the initial consultation the player takes on the inquiry (it is received, the visitor's contact becomes known, and they go home) or says "Not now". Asking a first-time visitor to come another time, from the doorway or the chair, makes the case *deferred*: the visit ends, the contact becomes known, and the case is listed in `deferred_cases` until it is received. A deferred case is not expected again on its own; a telephone call (an initial consultation request) makes it expected once, and it is still not received until taken on in the chair. An open inquiry's visitor is *away* (no visit record) until the player asks them back by telephone, which makes them expected again; a request while they are expected, at the door or seated changes nothing, and resolved inquiries, or questions never heard and never deferred, are not offered. A returning visitor asked at the door to come another time goes home with the inquiry open and callable. At a return consultation, presenting findings (right, wrong or empty) or "Not yet" ends the visit. Saved: the ordered visit records, the deferred cases (save version 4) and the known contacts; nothing about the transient window and knock presentation, which simply starts again after a restart.
- **Effects.** Case `on_success` and event `effects` share one vocabulary: `unlock_items`, `unlock_cases`, `set_flags`. Unlocked books and maps never become unavailable again. A resource that arrives later goes to its home storage (shelf or tray), not the desk, and the office says where. An available resource that is not a default and has never been opened is *unread* (shown as **New** for books, **Unread** for letters), wherever it lies.
- **Events.** A file under `content/events/` with exactly `schema_version`, `id` (`event_`), `availability` (required), `effects` (required, non-empty) and optional `arrival_notice` (a short line shown when it happens; it should say what arrived, not why it matters), `provenance` and `tags`. Anything else, such as a delay, repeat or chance, is reported as unsupported and the event is not loaded.
- **Processing.** At three checkpoints only (when a session starts, after a day advance, after a resolution) the session repeatedly applies the first eligible, unapplied event in manifest order until none is left. Each event applies at most once, so processing always ends, and the same history always applies the same events in the same order. Applied event IDs are saved; nothing is delivered twice, including across restarts.

```json
{
  "schema_version": 1,
  "id": "event_demo_day_3_post",
  "availability": {"min_day": 3},
  "effects": {"unlock_items": ["book_demo_professor_letter"], "set_flags": {"demo_professor_letter_arrived": true}},
  "arrival_notice": "The morning post brought a letter from the professor."
}
```

## 9. Workshop: Automated and Editorial Validation

Introduce validation alongside the implemented content surface, not as a separate upfront software project.

Implemented: structural and referential checks in the loaders, and the reachability check in `engine/progression_check.gd`, run whenever a library loads. It explores every progression the rules allow (advance a day, or resolve any expected case whose solution's books and map are available at that moment; events apply as in the game), capping days at the largest authored `min_day`. As in the game, a case becomes expected when it is eligible at a checkpoint and stays receivable afterwards. Build 004 instead required a case to be eligible when it was resolved, which wrongly reported a case such as: eligible only while a flag is set, the flag cleared by a day 2 event, the solution's book delivered on day 3 (its visitor came on day 1, so it is reachable). That example is in `tests/office_tests.gd`. A case whose predicate never holds at any checkpoint is still reported. It reports, with the reason and what is missing: books and maps that never become available (and which unlocker can never happen); cases that can never become eligible (an unmet predicate, a flag nothing sets, no explicit unlock); cases none of whose solutions can be reached (a resource only the case itself unlocks, or one that arrives only after the case is resolved); and events that can never happen. A cycle with an independent way in is not reported.

1. **Structural and referential integrity:** reject malformed supported records, duplicate IDs in their respective scopes, missing pages/range verses, unknown validation types, unresolved required references and non-null missing assets. Validate normalized map coordinates and one-shot event identities. Check actual export inclusion separately.
2. **Reachability:** use availability rules, starting resources, day progression and possible success effects to check whether mandatory content and at least one intended solution per reachable inquiry can become accessible. Detect mutually dependent locks with no independent entry path; a cycle with another valid path is not necessarily broken. A branching story need not expose every case in every run. Report assumptions and review branches manually until richer analysis is justified.
3. **Ambiguity:** evaluate actual clues against viable candidates and authored alternatives. Do not ban identical artifact signatures merely because they are identical. Flag cases where required discrimination cannot be made with accessible evidence, or multiple plausible answers are unfairly rejected.
4. **Historical and editorial review:** verify Scripture transcription, historical facts, source/fiction distinctions, period plausibility and asset rights. Automated schema checks cannot establish accuracy, educational quality or enjoyment.

Only public-safe examples belong in this public repository. Production puzzle data and solutions must remain in the separate private corpus until release; exported offline games contain their own solution data. No CI, private content, or validators are implemented by this document.

## 10. Library Manifest (`content/library.json`)

An explicit list of the books, maps, characters, cases and events present in the office. It is not a catalog or availability system: it names each record's expected stable ID and the file holding it.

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
- `characters`, `cases` and `events` are optional lists in the same form. Event order is processing order (§8). `content_version` is an optional string recorded in saves; the library `id` must match a save's `library_id` for the save to load.
- `unlocked_by_default` is honoured (§8). The office hangs one map; additional maps are reported and ignored.
- Cross-file checks: page IDs are unique across all books (a later book reusing one is not loaded); a case's visitor, evidence pages, map and pin, and the items, cases and resolved cases named by its predicate and effects must exist (otherwise the case is not loaded); the same applies to an event's predicate and effects; the reachability check (§9) then reports anything that can never become available, eligible, solvable or happen.
