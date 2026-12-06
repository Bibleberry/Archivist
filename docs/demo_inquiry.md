# Demo Inquiry: Kell's Crossing (developer notes)

> **Contains the solution.** This page is for developers and reviewers. Nothing here is shown in the game.
>
> All people, places and records are invented for the public demonstration (`"editorial_status": "synthetic_demo"`). Nothing here is a historical claim.

Files: `content/cases/case_demo_kells_crossing.json`, `content/characters/char_demo_edith_carrow.json`, `content/books/book_demo_market_daybook.json`, `content/books/book_demo_valley_survey_notebook.json`, `content/books/book_demo_carrow_letter.json`, `content/maps/map_demo_valley.json`.

## The question

Edith Carrow, a schoolteacher, has a school logbook saying the children "from across the water" missed a week of lessons "on account of Kell's Crossing". No map shows a Kell's Crossing, and her family guess it was the lake ferry. She wants to know **where** it was and **why** it kept the children away **so long**, with written records for each and the place on the map.

## Intended reasoning

1. **Who used Kell's Crossing, and what happened to it.** The Market Office Daybook, *Third Week of Spring* (`page_demo_daybook_spring_rains`), is the only starting source that names Kell. In a week of rain, no grain came from the northern farms because "Kell's water is over the stones again and the carters will not risk it". The same page rules out the family's theory: the far-shore boats came in as usual, and the lake "has never yet closed the harbour".
2. **Which crossing that is, and how long it stays closed.** The Survey Notebook describes the ford on the river road below the northern bend. Either of two pages gives the duration the daybook lacks:
   - *First Day* (`page_demo_survey_first_day`): the carter says the ford "is impassable for a week after heavy rain";
   - *Going Back North* (`page_demo_survey_return`): after rain the water was "over the stones" and they waited five days.
3. **The place.** On the Sketch Map the North Ford pin (`loc_demo_north_ford`) is where the river road crosses below the northern bend. Its note says the crossing floods after rain, but not for how long and not that it was called Kell's.

Neither book is enough alone. Only the daybook ties the name *Kell* to the carters, the northern road and the stones. Only the notebook says the ford stays closed for about a week. The map turns "the ford below the northern bend" into a pin.

## Accepted solutions

Two alternatives (OR); inside each, everything is required (AND). Order and harmless extra accessible pages do not matter.

| Solution | Evidence | Place | Connections recorded |
|---|---|---|---|
| A | `page_demo_daybook_spring_rains` + `page_demo_survey_first_day` | `map_demo_valley` / `loc_demo_north_ford` | `connection_demo_kells_crossing_is_north_ford`, `connection_demo_north_ford_closes_after_rain` |
| B | `page_demo_daybook_spring_rains` + `page_demo_survey_return` | same | `connection_demo_kells_crossing_is_north_ford`, `connection_demo_water_over_the_stones` |

If the findings satisfy both, solution A (first in authored order) is the one matched, and only its connections are recorded.

## Red herrings and wrong answers

- **Lake Harbour**: the family's theory. Edith's opening points to it; the daybook rules it out.
- **The Survey Notebook's *Lake Shore* page** fits a lake theory but proves nothing about Kell.
- **Old Watchtower** appears in *First Day* (seen from the far bank) as a distraction. It is the answer to the second inquiry, *An Honest Measure*, which also reuses this daybook (*Autumn Fair*); see [demo_inquiry_honest_measure.md](demo_inquiry_honest_measure.md).
- **On Reading Old Maps, *Names Move***: a general habit (names drift between places), useful framing but not evidence.

A wrong submission gets the authored `on_failure` reply, which says what kind of thing is missing ("where … and what kept the children away so long, with something written down for each") without naming a source, page or place.

## Hints (shown only when the player asks, one at a time)

1. Someone wrote down what did and did not arrive at market. A closed crossing would leave a gap there.
2. Once you know who relied on Kell's Crossing, follow their road in the surveyor's notes and on the map.

Neither hint names the ford, a page or a pin.

## Outcome

Success shows Edith's reply, records the matched solution's connections and the `demo_helped_edith_carrow` flag, and unlocks *A Letter from Edith Carrow* (`book_demo_carrow_letter`, not `unlocked_by_default`). The letter goes to the desk. It names Kell again and hints at a future record without opening a second inquiry.

## Guards in the regression suite

`tests/investigation_tests.gd` checks this design so content edits cannot quietly break it:

- each solution cites pages from at least two different books, and answers with a map pin;
- every page of any single starting book, with the right pin, does **not** resolve;
- every accessible page with the right pin does resolve (solution A), while every page with Lake Harbour does not;
- among starting books only the daybook says "Kell's", and only the notebook says "impassable" or "five days";
- the player-facing text before resolution (title, task summary, opening, waiting, hints, failure) never contains "ford" or "north".
