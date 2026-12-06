# Demo Inquiry: An Honest Measure (developer notes)

> **Contains the solution.** This page is for developers and reviewers. Nothing here is shown in the game.
>
> All people, places and records are invented for the public demonstration (`"editorial_status": "synthetic_demo"`). Nothing here is a historical claim.

Files: `content/cases/case_demo_honest_measure.json`, `content/characters/char_demo_henry_ashdown.json`, `content/events/event_demo_day_3_post.json`, `content/books/book_demo_professor_letter.json`, `content/books/book_demo_market_daybook.json` (unchanged from Build 003), `content/maps/map_demo_valley.json` (unchanged).

## What this inquiry is for

Build 004's goal is that **something already read acquires new significance later**. The *Autumn Fair* page of the Market Office Daybook has been on the shelf since Build 003. While working on Kell's Crossing a player flips past it on the way to *Third Week of Spring*: a busy fair, a quarrel between grain sellers, an office weight "itself found to be light". It answers nothing then. On day 2 Henry Ashdown asks about a quarrel at "the big fair", and that page becomes the record he needs. On day 3 the professor's letter says where the light weight ended up.

## Timeline

| Day | What happens | Depends on |
|---|---|---|
| 1 | Edith Carrow at the door. The daybook (with *Autumn Fair* and *The New Weights*) is on the shelf. | nothing |
| 2 | Henry Ashdown arrives (`availability: {"min_day": 2}`). | nothing; Edith may be unreceived, open or resolved |
| 3 | `event_demo_day_3_post` unlocks *A Letter from the Professor* on the desk, marked New. | nothing; neither inquiry needs to be received or resolved |

Days only pass when the player ends one at the calendar. Nothing expires.

## The question

Henry's grandfather was accused at the big fair of giving short measure. The quarrel was settled at the market office and he never sold there again. Henry asks for (1) **a record** of what really happened that day and (2) **where the proof of his honesty could be found now**, shown on the map.

## Intended reasoning

1. **The record.** *Autumn Fair* (`page_demo_daybook_autumn_fair`): two grain sellers quarrelled over whose measure was short; it was settled by weighing against the office's iron weight, "which was itself found to be light". The quarrel was judged against a false standard. This is the reused page: available from day 1, read in a new relationship.
2. **What happened to that weight.** *The New Weights* (`page_demo_daybook_new_weights`, also from Build 003): new weights came from the city, and "the old light weight is kept in the drawer, so that nobody can say it was quietly lost". On day 1 this suggests the weight is still at the market office.
3. **Where it is now.** The letter's *A Box of Oddments* (`page_demo_professor_letter_oddments`, from day 3): the clerk cleared out an old drawer and gave the professor "an old iron weight that he said had been kept for years 'so that nobody could say it was quietly lost'". The echoed phrase identifies it as the light weight. The professor left the box "in the lower room of the old watchtower on the eastern hill".
4. **The place.** On the map, the Old Watchtower pin (`loc_demo_watchtower`, "Eastern hills") is the only tower on a hill in the east.

Neither source alone is enough: the daybook has the record but places the weight at the market; the letter has the location but says nothing of a quarrel. The answer cannot be reached before day 3, but the inquiry can be received and worked on from day 2, and the letter arrives whether or not anything has been solved.

## Accepted solution

| Evidence | Place | Connections recorded |
|---|---|---|
| `page_demo_daybook_autumn_fair` + `page_demo_professor_letter_oddments` | `map_demo_valley` / `loc_demo_watchtower` | `connection_demo_fair_quarrel_settled_with_light_weight`, `connection_demo_light_weight_kept_at_watchtower` |

*The New Weights* is the bridge that lets the player recognise the weight in the letter, so it is not required in the submission: Henry asks for what happened and where the proof is, and those are *Autumn Fair* and *A Box of Oddments*. Submitting it as well is a harmless extra and is accepted, as are other accessible pages. There is one authored solution; no other source in the demo records the quarrel or the weight's later location, so no fair alternative was left out.

## Red herrings and wrong answers

- **Market Town**: where *The New Weights* puts the weight. It is the natural day-2 guess and is wrong once the letter arrives. It keeps the inquiry open with the authored failure reply.
- **North Ford**: Edith's answer. Submitting Edith's correct findings for Henry is judged by Henry's case and fails.
- **The letter's other pages** (*From the Excavation*, *Postscript*) are flavour; the postscript ("half of scholarship is remembering where you saw something") nudges toward recalling the daybook without naming it.

The failure reply ("I need to see in writing what happened at the fair, and where the proof could be found today") says what kind of thing is missing without naming a source, page or place.

## Hints

1. The market office kept a daybook; a quarrel over measures is the kind of thing a clerk writes down. (Points to the reused source without naming the page.)
2. Things that once settled a quarrel are not always left where they were kept; keep an eye on what reaches the office. (Points toward the post without naming the letter, the professor or the tower.)

## Arrival indication

The day 3 result says "The morning post brought a letter from the professor. It is on your desk." and the letter carries a **New** tag on the desk and its shelf spine until opened. Neither mentions Henry, measures or weights: the player is told something arrived, not why it matters.

## Outcome

Success shows Henry's reply, records both connections and sets `demo_helped_henry_ashdown`. It unlocks nothing. The success dialogue deliberately makes no claim about which way a light weight would skew the reading; it says only that the judgement was made against a false weight.

## Guards in the regression suite

`tests/archive_tests.gd` checks this design:

- each solution combines a page from the starting daybook with the later letter, and a map place;
- the daybook page alone, the letter page alone, or the daybook pages without the letter do not resolve; Market Town and every page with North Ford do not resolve;
- before day 3 the letter's page is rejected even beside the right evidence;
- only the daybook and the letter contain "quietly lost", and no starting book ties the weight to a tower;
- the player-facing text before resolution (title, summary, opening, waiting, hints, failure) contains none of "tower", "light", "drawer", "professor", "letter", "weight" or "oddments"; the arrival notice names neither Henry nor the measure;
- the letter is delivered on day 3 with both inquiries unresolved, once, and survives restarts.
