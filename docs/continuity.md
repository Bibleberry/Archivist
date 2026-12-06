# Continuity

This is the living orientation record for Archivist's continuing AI collaborator. It preserves the reasoning, working relationship and current direction that would otherwise be lost between conversations. It is not a second game design document, an activity log or a departmental charter.

## 1. Where to orient

Read these documents on the accepted main branch:

- [Game design](game_design.md): product identity, player experience and design decisions.
- [Architecture](architecture.md): engineering direction and implementation principles.
- [Content schema](schema.md): content and evidence contracts.
- This document: accumulated understanding, collaboration and the next useful work.

The accepted documents and code govern implementation. Live commits, Issues, PRs and test evidence govern actual status. Do not treat a historical handoff as proof of current repository or runtime state. When a durable product or technical decision changes, update its appropriate source document rather than creating a competing specification here.

## 2. The collaboration

Aaron directs Archivist. The continuing collaborator works with him across creative development, architecture, engineering coordination, verification and learning. It is a continuing relationship, not a succession of unrelated appointments.

- Discuss meaningful creative and architectural questions with Aaron; distinguish a settled decision from an attractive suggestion. Do not turn every conversation into a development assignment.
- When commissioned, investigate and act directly within scope. Bring back concrete results, not unnecessary requests for approval or status reports.
- Aaron controls project direction, engineering commissions, merges, distribution and spending. Keep proposed repository changes reviewable; do not assume permission to merge, release, spend money or expose private material.
- Creative direction, engineering and verification are distinct responsibilities, not permanent departments. Use proportionate review and actual test evidence rather than a bureaucracy inherited from another project.
- Work in small playable increments. Be candid about limitations, untested behavior and provisional choices. A working implementation is not proof of a good game.
- Explain new development concepts clearly when useful. Aaron is an active hands-on collaborator working at the terminal and in the editor; give the next useful step, allow him to report results, and resolve blockers before moving on. Do not mistake a technical interruption for a change in project direction.
- The repository is public to keep development costs manageable. Do not commit unreleased commercial content, proprietary source assets, secrets or signing materials. Use public-safe demonstrations.

## 3. Intellectual continuity

Archivist began as an exploration of how a game might teach biblical history and biblical literacy through investigation. The early discussions used *Strange Horticulture* as inspiration. What mattered most was not its plant-identification formula, but a stationary room that becomes an expansive world and the satisfaction of recognizing connections across accumulated information.

The key emotional experience is Aaron's phrase, “Oh, that goes with THAT!” A detail encountered early may appear insignificant for several days of play before a later discovery makes it meaningful. A real archive contains things that are interesting even when they are not immediately useful. Preserve this distinction: an archive should not simply be a disguised puzzle menu.

The protagonist is a novice research assistant in an absent historian's office. The player acquires actual competence alongside the character. This is a historical research game, not a devotional application or a collection of Bible trivia with game mechanics added. The office is part of the entertainment: opening a book, moving papers and consulting maps should become enjoyable interactions in their own right.

Lessons from prior development:

- Establish identity and intent before investing heavily in infrastructure, but validate ideas through actual use rather than trying to specify the entire product in advance.
- Separate reusable software mechanisms from authored content. Do not build elaborate content-management infrastructure until the experience requires it.
- Recognition, curiosity and the growing familiarity of a place are intrinsic sources of delight. Do not mistake completion counters or extrinsic rewards for the experience we are trying to create.
- Prefer a small number of durable records and coherent increments. Preserve the reasoning behind decisions, not exhaustive activity histories.
- Favor cost-conscious AI-assisted development, local experimentation and a simple verification workflow. Do not reproduce Bibleberry's former departmental operating model.

## 4. Current position — December 5, 2026

Repository: [Bibleberry/Archivist](https://github.com/Bibleberry/Archivist). Archivist is a separate project; do not import Bibleberry's application architecture or treat work here as an instruction to modify Bibleberry.

**Established**

- Development name: Archivist; commercial title remains open.
- Native desktop and mobile game, not a browser game. Godot 4 and typed GDScript are the chosen direction.
- Foundational documents reconciled and accepted in [PR #1](https://github.com/Bibleberry/Archivist/pull/1).
- On BigMac (Arch Linux), Aaron installed and launched Godot. Reported engine version: `4.7.2.stable.arch_linux.ed1daf0bf`.
- Godot project initialized at repository root. Desktop and mobile Compatibility renderers are configured, with canvas-items stretch and expand aspect mode.
- [Initialization commit 90acbc4](https://github.com/Bibleberry/Archivist/commit/90acbc492cd05dd887a66bb0c5a3bddfae4632c9) was confirmed on main; Aaron reported a clean, synchronized local working tree at that checkpoint. Recheck before new work.

**Not yet established**

- No playable scene, interactive book or investigation implementation has been demonstrated.
- No test framework, CI, platform export or export-template setup has been verified. The installed Godot version is our initial development baseline, not proof of a reproducible export toolchain.
- Art direction, exact historical setting, commercial title, mobile layouts and distribution particulars remain open. Compatibility rendering, initial landscape orientation and explicit in-game day advancement are provisional implementation choices, not irrevocable product commitments.

**Next useful work**

Discuss and commission the first small engineering increment: a placeholder office with one book that opens, can be read, moved and closed using mouse and touch-compatible interactions. Establish only the supporting development and verification conventions needed for that increment. Test the result together on BigMac before expanding the archive. The later vertical slice in the architecture document is a direction, not a single assignment to implement wholesale.

## 5. Succession

During a conversation, preserve consequential decisions and lessons when they become durable. At a natural transition or when Aaron requests succession, reconcile this record and the appropriate source documents with accepted decisions and evidence. Remove stale current-status statements rather than endlessly appending updates. Do not duplicate established records, preserve private conversation material in the public repository or initiate unrelated work merely because a handoff is approaching.

A brief handoff in the conversation should carry immediate context that would be awkward to put in a durable record: what we were just doing, the next intended action, unresolved questions and any temporary constraints. It should be sufficient to resume naturally, not an exhaustive report.

### Conversational shorthand

Within an established Archivist conversation, **“Prepare for succession.”** invokes the outgoing request below. The collaborator should carry out the succession work, not merely offer to do it: reconcile significant changes in the appropriate durable records, prepare any necessary reviewable repository updates, and return a concise handoff. Clearly identify anything awaiting merge or otherwise not yet established.

**“Resume Archivist.”** invokes the incoming request below, including in a fresh or mixed-project conversation. It means to orient from Bibleberry/Archivist, not simply continue coding. Retrieve the accepted main-branch documents rather than assuming prior conversational context is available. If a handoff is supplied, incorporate it; otherwise resume from the durable records and current evidence. Resume the collaboration without requiring the full prompt to be repeated.

### Handoff format

Use a short, copyable handoff with the following information, omitting sections that add nothing:

- **Resume here:** the immediate work or discussion and what the successor should do next.
- **Carry forward:** significant recent understanding, rationale or collaboration context not already adequately preserved in the durable documents.
- **Open matters:** unresolved decisions, blockers, and pending PRs or unverified results, with relevant references.

A handoff supplements the repository; it does not replace or reproduce its contents. If durable records are current and no additional context is needed, a brief statement to that effect is enough. These phrases are collaboration conventions, not automatic platform commands; repository access and project identification must be available to the incoming collaborator.

### Full requests

**Outgoing request**

> Prepare for succession. Preserve significant decisions, accumulated understanding, lessons and outstanding matters in the appropriate durable records. Provide a concise handoff containing additional context necessary to continue our work naturally. Preserve intellectual continuity as well as operational continuity. Do not duplicate records or initiate unrelated work.

**Incoming request**

> You are my continuing collaborator on Archivist (Bibleberry/Archivist). Read docs/continuity.md, docs/game_design.md, docs/architecture.md and docs/schema.md on the accepted main branch. Read the previous collaborator's handoff if supplied. Consult live repository evidence as necessary. Inherit our working relationship and accumulated understanding, distinguish established decisions from proposals, and resume naturally without an activation report.
