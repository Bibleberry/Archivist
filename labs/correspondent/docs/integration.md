# The Correspondent: authoring contract and integration

## Content (`content/correspondence.json`)

- **Recipients:** `id` (`rcp_…`), `name`, `address`, `media` (`letter` and/or `telegram`), `known_when: {"all_flags": [...]}`. A recipient is listed only when its condition holds against the host's flags. That is how the player comes to know of someone, through a card, a letterhead or a reply, so nobody is reachable before then.
- **Requests:** `id` (`req_…`), `recipient`, `medium` (it must be one the recipient accepts), `intention` (the selectable line), `summary` (what the letter or telegram says, shown for review), `eligible_when`, and `reply`.
- **Reply:** `after_checkpoints` (1–30, never 0: no reply comes at once), `sender`, `kind` (`document`, `information` or `acknowledgement`), `document` (`id` as a letter resource id, `book_…`, plus `title` and `body`), `on_open.set_flags`, and `host_acknowledgement` (`""` or `ack_…`).
- **Validation:** `CorrespondenceBook` reports every problem and loads none of the faulty entries. It checks for duplicate or badly formed IDs, unknown recipients, unsupported media, delays outside 1–30, unknown reply kinds, reply resources used twice, and malformed conditions or effects. `tests/malformed.json` exercises each of these.

## States

`drafted → pending → arriving → delivered → opened`

- **drafted** is the review step, and it can be put aside.
- **pending** means dispatched, with the reply due at `dispatched_at + after_checkpoints`.
- **arriving** means a delivery request was handed to the host but not yet confirmed. It is completed on the next call or the next load, so a crash between the request and the confirmation loses nothing and duplicates nothing.
- **delivered** means the reply is sealed in the drop box.
- **opened** means the effects were handed to the host exactly once. Reading the reply again applies nothing.

Dispatching anything that is not drafted is refused, so repeated input sends nothing more. Checkpoints never go back. Loading a save that does not fit the content (an unknown request or reply, a bad status, a day before the checkpoint) is refused whole and changes nothing.

## Disclosure

The view creates nodes only for known recipients and for requests that are eligible or already begun. A reply's title and body exist only in the reader, after the player has opened it. The drop box names only the sender. The tests scan every label, button, tooltip and tab title for undiscovered names and unopened reply text.

## Host surface (`lab/mock_host.gd` stands in for the game)

| Correspondence asks or offers | In production, owned by |
|---|---|
| `reach_checkpoint(day)` returns delivery requests `{request, resource, sender}` | the day/checkpoint from `GameSession` (Build 015 scheduling decides which checkpoint) |
| The host puts `resource` in its drop box, then calls `confirm_delivered(request)` | the Build 014 drop box (delivery semantics like an event's `unlock_items`, without reading the item for the player) |
| On the player's explicit opening, `open_reply` returns `set_flags` and `acknowledgement` once | `GameSession` flags. The acknowledgement is a token the host may turn into an expected visit (Build 025) or a call (Build 019) |
| Flags drive `known_when` and `eligible_when` | the existing availability predicates (`all_flags` maps onto a `flags` predicate) |

## Integration later (one session)

1. Move `correspondence.json` into `content/correspondence/` behind a manifest entry, and turn each reply `document` into a real `letter` resource in the `correspondence` storage with `unlocked_by_default: false`.
2. Hold `CorrespondenceState.to_dict()` inside the game save, as one new save version with a migration to an empty record.
3. Have the drop box (Build 014) call `reach_checkpoint` whenever the morning post is processed, and `confirm_delivered` as it accepts each item. Opening the item there calls `open_reply`.
4. Put the writing desk close-up at the desk (a drawer or the blotter), using `OfficeRoom` facings.

Production code is not touched by this build.
