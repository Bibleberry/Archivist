# Demo Inquiry: Grandmother's Token (developer notes)

> **Contains the solution.** This page is for developers and reviewers. Nothing here is shown in the game.
>
> Everything is invented for the public demonstration (`"editorial_status": "synthetic_demo"`): the visitor, the token, the photograph, the valley's trades and their marks, and the handbook *Marks and Tallies of the Valley Trades*. The artwork is original placeholder art made for Archivist (see `assets/artifacts/README.md` and `assets/illustrations/README.md`). No real token, mill or photograph is depicted.

Files: `content/cases/case_demo_grandmothers_token.json`, `content/characters/char_demo_mabel_hurst.json`, `content/artifacts/artifact_demo_wooden_token.json`, `content/artifacts/artifact_demo_mounted_photograph.json`, `content/books/book_demo_valley_marks.json`, `content/events/event_demo_day_5_parcel.json`, with the art under `assets/artifacts/` and `assets/illustrations/`.

## What this inquiry is for

Build 008's goal is that **looking is research**: an object and a photograph are evidence like pages, the decisive detail is visible only on close inspection, and the answer is shown by what is seen, not by a label. It is the first `identification` inquiry: no map, no place, just evidence. It is deliberately small and independent of the three earlier inquiries.

## Pacing

| Day | What happens |
|---|---|
| 1 | The handbook is on the shelf and the mounted photograph in the specimen cabinet, from the start. |
| 5 | A small parcel arrives (`event_demo_day_5_parcel`): the token, put in the specimen cabinet and marked **New**. Mabel Hurst comes the same day (`availability: {"min_day": 5}`). |

Day 5 gives the token a day of its own after Arthur Penrose's day 4. Mabel depends on nothing, and nothing depends on her. Everything she needs is in the office by the time she knocks.

## The question

Mabel's grandmother always said the token was her grandfather's, from driving for the carriers on the river road ("there's a wheel on it"). Her aunt says he never drove a cart. Mabel asks **which trade gave the token out**, and to be shown **what on the token tells you and what you compared it with**.

## Intended reasoning

1. **The token.** Its front shows an eight-spoked wheel. At arm's length it looks like a cart wheel, as the family believed. Close up, the small marks standing off the rim are **short square blades** (paddles), worn down unevenly, not round nail-heads. Faint wavy lines below the wheel are almost worn away. The back is plain wood with **a hole at the top** and **notches along the lower edge in groups of five**.
2. **The handbook.** *To the Reader* warns that several marks are wheels and that worn tokens must be compared closely. *On Worn Marks* says how to tell a nail-head (round) from a paddle (a short square blade), and to turn the token over.
3. **The comparison.** Plate I (carriers): eight spokes and nail-heads; the back is a burnt carter's mark and the tokens are seldom holed. Plate III (the Northfold mill): eight spokes, paddles all round the rim, two waves; the back is the miller's account, notched in fives, and the tally is holed to hang by the mill door. The token matches Plate III on its face (paddles) and on its back (notches in fives, the hole). It is a mill tally from Northfold.
4. **Another way.** The mounted photograph, in the cabinet from day 1, shows a stone building with a paddled water-wheel and a sign above the door bearing the same mark. On its back is pencilled "Northfold. The new wheel, 1902." The token's front beside both faces of the photograph is also a full answer, without the book.

## Accepted solutions

All three record `connection_demo_token_is_northfold_mill_tally`. Extra evidence that names no rival (another page of the handbook such as *On Worn Marks*, both faces of the token, a page from another book) is harmless.

| Evidence | Why it is enough |
|---|---|
| token front (`view_demo_wooden_token_front`) + Plate III (`page_demo_marks_mill`) | the paddled rim matches the mill's mark and not the carriers'. |
| token back (`view_demo_wooden_token_back`) + Plate III | the notches in fives and the hole match the mill tally's account and not a carrier's token. |
| token front + photograph front + photograph back | the same paddled wheel is on the mill in the photograph, and the back of the mount names it. |

## Plausible alternatives (rejected)

`competing_evidence` lists the three rival plates. Presenting any of them (even alongside a correct pair) says "it might be this instead", so the answer is not accepted, the inquiry stays open and the findings are kept.

- **The carriers (Plate I).** The family story, and the general look: a wheel of eight spokes with things on the rim. The rim marks are square, not round, and the back is notched and holed, not burnt. This is the intended red herring.
- **The ferry (Plate II).** Waves appear on the token, faintly, and on the ferry mark; but the ferry mark is a boat, not a wheel.
- **The market office (Plate IV).** A token from Market Town, where Mabel works; but its mark is a balance and its backs are stamped with a year.

The token front alone, the photograph alone, or Plate III alone are incomplete (Mabel's failure line asks to see what on the token tells you and what it was compared with).

## Fine detail

The decisive detail, the shape of the rim marks, is drawn at roughly 2400 × 2400 pixels for the token; at the fitted view the marks are a few screen pixels and read as bumps, and they become clearly square blades when enlarged two or three steps. The inspection view can enlarge to two screen pixels per artwork pixel, so the detail is drawn, not interpolated. The photograph's sign and the plates' paddles are likewise visible only when enlarged.

## Hints

1. A wheel at a glance is not the same as a wheel close up; there is a book of the valley's marks to compare with.
2. Look along the rim as close as you can, and turn the token over.

Neither names the mill or a plate.

## Review notes

- The trades, the river road, Northfold and Market Town belong to the demonstration valley already used by the earlier demo inquiries; nothing here is a real place.
- File names, titles, descriptions, face labels and tooltips are neutral ("Wooden token", "Front", "Back"). The identification appears only in the case's success dialogue, the connection ID and this page.
