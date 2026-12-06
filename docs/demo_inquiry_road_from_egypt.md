# Demo Inquiry: The Road from Egypt (developer notes)

> **Contains the solution.** This page is for developers and reviewers. Nothing here is shown in the game.
>
> The visitor, his question, the handbook's wording and the sketch map are invented for the public demonstration (`"editorial_status": "synthetic_demo"` for the person, `"synthetic_demo_sourced"` for the case and the handbook). The Scripture is the ASV 1901 text as imported (schema §2). The handbook's historical statements follow Josephus and are listed below with the passages they rest on; they are summaries in our own words, not quotations.

Files: `content/cases/case_demo_road_from_egypt.json`, `content/characters/char_demo_arthur_penrose.json`, `content/books/book_demo_herodian_handbook.json`, `content/maps/map_demo_herodian_palestine.json` with `assets/maps/map_demo_herodian_palestine_placeholder.svg`, and the Bible, `content/books/book_asv_1901.json`.

## What this inquiry is for

Build 007's goal is that **Scripture is evidence like any other source**: the player finds the passage in a complete Bible that does not point at it, selects the verses themselves, and combines them with a history page and a place on a map. It is the first inquiry that needs a passage, and it keeps to the existing `evidence_and_location` validator.

## Pacing

| Day | What happens |
|---|---|
| 1 | Edith Carrow comes. The Bible and *The Herods and Their Kingdoms* are on the shelf, and both maps are available, from the start. |
| 2 | Henry Ashdown comes. |
| 3 | The professor's letter arrives. |
| 4 | Arthur Penrose comes (`availability: {"min_day": 4}`). |

Arthur depends on nothing: he comes on day 4 whether or not Edith's and Henry's inquiries have been received or solved, and those two need nothing from him. Day 4 rather than day 3 so that each day brings one new thing (the letter has day 3 to itself), and so that the player has met the shelf, the map and the notebook on the earlier inquiries before a Bible inquiry asks for all three at once. Everything Arthur needs is in the office from day 1, so a curious player may have read it all before he knocks; that is intended (game design, "Progression Without Dead Ends"). Days pass only when the player ends one, and nothing expires.

## The question

Arthur teaches the children's class at the chapel by the lake. A boy asked why the holy family, coming back from Egypt, did not go home to Judaea, and "afraid of whom? and why would going north help?" Arthur asks for (1) **the words of Scripture**, (2) **something that explains how the country was governed**, and (3) **where the family made their home**, on a map.

## Intended reasoning

1. **The passage.** The return from Egypt is at the end of Matthew 2 (hint 1 says so, without verse numbers). Matthew 2:22 says that Joseph heard "that Archelaus was reigning over Judæa in the room of his father Herod", was afraid to go there, and "withdrew into the parts of Galilee"; 2:23 says he "came and dwelt in a city called Nazareth". Selecting verses 22–23 answers both "afraid of whom" and "where".
2. **How the country was governed.** *The Herods and Their Kingdoms* explains that at Herod's death Augustus divided the kingdom: Archelaus received Judaea, Samaria and Idumaea; Antipas received Galilee and Perea (*The Division of Herod's Kingdom*). *Herod Antipas, Tetrarch of Galilee and Perea* says the same from Galilee's side. Either page shows that going to Galilee took the family out of Archelaus's territory. *Archelaus, Ethnarch of Judaea* shows why he was feared, but not where safety lay, so it is not enough alone.
3. **The place.** On *Palestine under the Sons of Herod (sketch)*, Nazareth, in Galilee.

## Accepted solutions

All four need Nazareth on `map_demo_herodian_palestine` (`loc_demo_nazareth`).

| Scripture | History page | Connections recorded |
|---|---|---|
| `asv_matthew_2_22-23` | `page_demo_herods_division` | `connection_demo_archelaus_ruled_judaea_not_galilee`, `connection_demo_matthew_names_nazareth` |
| `asv_matthew_2_22-23` | `page_demo_herods_antipas` | the same |
| `asv_matthew_2_22` + `asv_luke_2_39` | `page_demo_herods_division` | `connection_demo_archelaus_ruled_judaea_not_galilee`, `connection_demo_luke_names_nazareth` |
| `asv_matthew_2_22` + `asv_luke_2_39` | `page_demo_herods_antipas` | the same |

Luke 2:39 ("they returned into Galilee, to their own city Nazareth") is a legitimate second witness to the place, so a player who finds Nazareth in Luke and the reason in Matthew 2:22 is accepted; Matthew 2:22 is still needed, because only it names Archelaus. Coverage is verse by verse: any passage that includes the required verses serves (`asv_matthew_2_19-23`, the whole chapter, or 2:22 and 2:23 collected separately), and extra pages and passages are harmless. Matthew 2:22 alone, without a place-naming verse, does not resolve.

## Wrong answers

- **Bethlehem** is not on the map: the question is where they went instead of Judaea.
- **Jerusalem**: Archelaus's city, the place they avoided.
- **Capernaum** is not on this map either (it was left off so that labels in Galilee stay legible); Jesus's later home is a different question.
- **Caesarea Philippi** (Philip's territory) and **Machaerus** (Antipas's fortress in Perea) are real places of the period whose notes are true but do not answer.
- A page about Herod the Great or Philip, or the foreword, does not say who ruled Judaea and who Galilee after Herod.

The failure reply ("I'd want the words of Scripture themselves, something that shows how the country was ruled, and the place where they lived") names the three kinds of thing without naming a book, passage or place.

## Hints

1. The Gospel according to Matthew tells of the return from Egypt, towards the end of its second chapter.
2. Matthew names the ruler Joseph feared. A history of the Herods will say what that man governed, and who governed Galilee.

No player-facing text before resolution (title, summary, doorway, opening, waiting, failure, hints) names Nazareth, Archelaus, Antipas, Luke or a verse number; `tests/scripture_tests.gd` guards this.

## Sources for the handbook

The handbook (attributed to "Archivist demonstration text, after Josephus", 1924) cites Josephus at the foot of each page in the book-and-chapter form a 1920s student would meet (Whiston's divisions). Below, each reference is given as book.chapter.section with the Niese section numbers (as in the Loeb edition). They are the authoring record for the page text, and like all historical content they are subject to editorial review (schema §9) before anything beyond the demonstration.

| Page | Statement | Josephus |
|---|---|---|
| Herod the Great | Named king by the Senate in 40 B.C., took Jerusalem in 37 B.C. | *Ant.* 14.14.4–5 (§§381–389); 14.16.2–4 (§§476–488) |
| | Rebuilt the Temple; built Caesarea; rebuilt Samaria as Sebaste | *Ant.* 15.11.1–3 (§§380–402); 15.9.6 (§§331–341); 15.8.5 (§§292–298) |
| | Changed his will; final will divides the kingdom | *Ant.* 17.6.1 (§§146–148); 17.8.1 (§§188–190) |
| The Division of Herod's Kingdom | Augustus gives Archelaus Judaea, Samaria and Idumaea as ethnarch; Antipas Galilee and Perea; Philip Batanea, Trachonitis, Auranitis | *Ant.* 17.11.4 (§§317–320); *War* 2.6.3 (§§93–100) |
| Archelaus | Passover massacre of about three thousand | *Ant.* 17.9.3 (§§213–218); *War* 2.1.3 (§§10–13) |
| | Accused by Judaeans and Samaritans, banished to Vienne in A.D. 6; Judaea under Roman governors | *Ant.* 17.13.2 (§§342–344); *War* 2.7.3 (§§111–113); *Ant.* 18.1.1 (§§1–2); *War* 2.8.1 (§117) |
| Herod Antipas | Rebuilt Sepphoris; founded Tiberias | *Ant.* 18.2.1, 18.2.3 (§§27, 36–38) |
| | Imprisoned and executed John the Baptist | *Ant.* 18.5.2 (§§116–119) |
| | Exiled by Gaius in A.D. 39 | *Ant.* 18.7.2 (§§252–255) |
| Philip | Rebuilt Paneas as Caesarea; died in the twentieth year of Tiberius (A.D. 34) | *Ant.* 18.2.1 (§28); 18.4.6 (§§106–108); *War* 2.9.1 (§168) |

Dates follow the usual reckoning (Herod's death in 4 B.C.), as the handbook's foreword says. Two pages also cite Luke 3:1 (`linked_scripture`), where Antipas ("Herod being tetrarch of Galilee") and Philip appear in the ASV; the citation is a cross-reference for reading, not access or a hint.

## The map

`map_demo_herodian_palestine` is an original placeholder sketch drawn for this repository from approximate modern latitudes and longitudes. It is **not to scale**: east-west distances are drawn about 1.6 times too wide, so that place names stay legible at the phone size. Coasts, the Jordan and the two lakes are simplified; region names mark rough areas only and no boundaries are drawn; it is marked `illustrative_unverified`, and the map view says pins are not verified coordinates. Its pins (Nazareth, Caesarea Philippi, Caesarea, Jerusalem, Machaerus) carry short notes of widely attested facts. It should be replaced by proper artwork before anything beyond a demonstration.

## Outcome

Success shows Arthur's reply, records the matched solution's two connections, and sets `demo_helped_arthur_penrose`. It unlocks nothing, and resolves once.
