# Card catalogue: model, authoring and integration

## Model

Three pieces, each in `lab/`:

- **`Collection`**: resource records and the optional catalogue metadata layer. A record carries a stable `id`, a `type`, a `title`, optional `authors`, and exactly one home: `storage` (`bookshelf` with a `shelf`, `correspondence`, `specimen_cabinet`, or `desk_drawer` with a `drawer`). These mirror the game's books, letters and artifacts (schema §3, §4, §11) so a later adapter maps them one-to-one. `private_text` stands in for everything a catalogue must never see (pages, evidence, answers); nothing reads it.
- **`AccessState`**: what the player can legitimately know, and the desk: `available` (the game's available resources), `drawers_found`, `parcels` (delivered, opened or not, with contents), `on_desk`, `unread`. A resource has a card only if it is available, not inside an unopened parcel, and (if kept in a drawer) its drawer has been found. The catalogue only reads this.
- **`CatalogueIndex`**: the cards of the three files, rebuilt from the two above whenever the state changes. A card holds no state, so no progress is duplicated per card; *new* is read from the state's unread list. Ordering is deterministic: filing key, then title key, then ID, independent of manifest order. `Filing` holds the filing rules (lower case, accents folded, punctuation dropped, `&` as *and*, one leading article ignored, numerals first).

A card's location line is derived from the one home and the desk: *Kept: home*, or *On your desk now (kept: home)*. There is no second ownership record.

`CatalogueApp` (the scene) is a provisional presentation. Its look is in the colour constants and style helpers and can be replaced wholesale.

## Authoring the catalogue layer

`content/catalogue.json` adds only what a resource record lacks:

```json
{"entries": {
  "bk_weights": {"subjects": ["Weights and measures", "Markets"], "alt_titles": ["Weights and Measures"]},
  "bk_lamp_typology": {"subjects": ["Lamps"], "copy": "Copy 1"},
  "cl_gazette": {"filing_title": "Gates Found Under Market Square"}
}}
```

- `subjects`: subject headings, authored as headings (not keywords from the text). Duplicates that file the same are dropped.
- `alt_titles`: other titles the work is known by; each gets a *see* card. One that files the same as the title is an error.
- `filing_title`: how the title files, when it begins with something that should not decide its place (a quotation, a label).
- `copy`: tells copies of the same work apart.

An entry for an unknown resource, an unknown field or an empty heading is reported. A resource with no entry still gets its title and author cards. Do not put in the layer anything the player should discover by reading: a subject heading is the kind of thing a librarian writes on the card, and is visible as soon as the work is.

## Integration boundaries (for later)

Nothing here changes the game. When the catalogue is integrated:

- **Records** come from `LibraryLoader.Result` (books, artifacts; maps if they are ever catalogued). Titles and authors from the existing fields; the layer becomes either an optional `catalogue` object on each resource or a separate manifest entry, keyed by stable IDs, validated by the loader. Storage and shelf/drawer come from the existing home storage fields; no new home.
- **Access** comes from the game's progress: available resources and found drawers (Build 010, `ProgressState`), and, once Build 014 merges, its record of delivered-but-unopened post. Until then there are no parcels in production, and the catalogue must treat an arrival as catalogued only when the game itself makes it available. The lab's `AccessState.is_known` is the rule to keep.
- **Desk status** comes from the desk arrangement (Build 012, `WorkspaceState`): read only. Taking a book to the desk stays the shelf's and desk's own action. The catalogue never opens a reader, never offers comparison and never moves anything; comparison-at-desk (Build 012 acceptance correction) is unaffected.
- **Room**: the catalogue would be a fixture in `OfficeRoom` (Build 011), opened from the room and returning to it. "Find it" turns to the home fixture and marks the resource there; it does not replace the bookshelf, tray or cabinet views.
- **Preferences**: text size is a lab-local setting here. Build 022 owns app preferences; the catalogue should read its text scale from there.
- **Saves**: none needed. The catalogue's position (file, card, search) is transient; if it is ever kept, it belongs in presentation state, not per card.
