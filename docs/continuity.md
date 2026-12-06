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

The playable character is a novice research assistant in an absent historian's office. The player acquires actual competence alongside the character. Private creative development has established a deeper narrative direction: the archive can tell a story through the same act of discovery as its academic investigations, rather than through separate exposition. Keep unpublished character biography, theological development, story revelations and puzzle content in Aaron's private writing corpus; request that reference when working on the story. This is a historical research game, not a devotional application or a collection of Bible trivia with game mechanics added. The office is part of the entertainment: opening a book, moving papers and consulting maps should become enjoyable interactions in their own right.

Lessons from prior development:

- Establish identity and intent before investing heavily in infrastructure, but validate ideas through actual use rather than trying to specify the entire product in advance.
- Separate reusable software mechanisms from authored content. Do not build elaborate content-management infrastructure until the experience requires it.
- Recognition, curiosity and the growing familiarity of a place are intrinsic sources of delight. Do not mistake completion counters or extrinsic rewards for the experience we are trying to create.
- Prefer a small number of durable records and coherent increments. Preserve the reasoning behind decisions, not exhaustive activity histories.
- Favor cost-conscious AI-assisted development, local experimentation and a simple verification workflow. Do not reproduce Bibleberry's former departmental operating model.

## 4. Current position — December 6, 2026

Repository: [Bibleberry/Archivist](https://github.com/Bibleberry/Archivist). Archivist is a separate project; do not import Bibleberry's application architecture or treat work here as an instruction to modify Bibleberry.

**Accepted development baseline**

- Foundational design, architecture and schema were accepted in [PR #1](https://github.com/Bibleberry/Archivist/pull/1). Godot 4, typed GDScript, native desktop/mobile, Compatibility rendering and landscape-first responsive interaction remain our direction. BigMac (Arch Linux) has Godot `4.7.2.stable.arch_linux.ed1daf0bf`; recheck local branch, toolchain and working tree as necessary.
- Builds 001–004 are merged and human-accepted: [#5](https://github.com/Bibleberry/Archivist/pull/5) interactive book, [#7](https://github.com/Bibleberry/Archivist/pull/7) multiple books and map, [#9](https://github.com/Bibleberry/Archivist/pull/9) investigation and safe persistence, [#12](https://github.com/Bibleberry/Archivist/pull/12) overlapping inquiries, explicit day advancement, one-shot events, later correspondence and save v2 with v1 migration. [PR #10](https://github.com/Bibleberry/Archivist/pull/10) establishes fixed perspectives and a seated home view. The architecture and schema describe the accepted implementation.
- Build 004's engineer reported 849 passing checks, fresh-clone Godot import and windowed/synthetic-touch verification. Aaron reported all manual checklist items successful, including both inquiries (solutions supplied for that final check). Do not confuse the engineer's reports with independent execution by the continuing collaborator or synthetic touch with real device verification.
- Earlier, in Build 003, Aaron independently recognized a relationship across two sources and the map, then successfully submitted his findings. This is our first observed example of the intended recognition experience, not merely a validator test. Build 004 confirmed the mechanical loop and accumulation, not independent solution discovery for both inquiries.

**How we work now**

Aaron commissions a bounded GitHub issue and dispatches a local engineering agent on BigMac. Each increment has its own branch, reviewable PR, local execution evidence and spoiler-free human acceptance instructions; Aaron alone merges. Keep fresh agent conversations for new assignments and use the existing conversation for targeted corrections. Review actual code and tests proportionately, especially save integrity and state transitions; use a separate reviewer when warranted. Do not mandate a new department, elaborate CI or additional paid agent for every change.

The most useful product lessons have come from actual play. Returning books, storing correspondence and separating inquiry state from visitor presence became necessary once Aaron inhabited the office. Design physical interactions as coherent working practices, not as a collection of buttons. Keep a flexible desktop free of fixed navigation fixtures; separate the physical placement of objects from game logic. An authored contact can describe a means of reaching a visitor, rather than assuming everyone has a personal telephone. Arranging a return visit must not reveal answer correctness. These decisions are commissioned in #13 and will be reconciled into the appropriate design and implementation documents by that assignment.

**Next useful work**

- [Build 005 / #13 — The Working Office](https://github.com/Bibleberry/Archivist/issues/13) is commissioned. As of this reconciliation, PR #12 is merged, #13 remains open and no Build 005 PR exists. Do not duplicate the assignment. Review its eventual PR and run Aaron's playtest before acceptance. It covers bookshelf/inbox return and retrieval, unobstructed desktop, fixed views, desk-only visitor arrival staging, functional candlestick telephone and return consultations, save compatibility and native export checkpoint. Full acceptance criteria live in the issue, not here.
- The reachability checker in Build 004 explores resolution of currently eligible cases; received inquiries may eventually remain open after a flag changes eligibility. Current demo predicates are monotonic, so this is not a demonstrated failure in the accepted demo. #13 asks for a narrow fix if required or explicit documentation of the authoring limitation.
- No exported native game or actual mobile-device run has yet been established. Linux export and Android toolchain verification are explicit Build 005 checkpoints; missing prerequisites should be reported separately, with no unapproved large installations or spending. iOS remains dependent on macOS/Xcode. Final art, exact setting, commercial title and distribution are open.
- Creative work has reached the writing stage. Aaron has a separate private writing reference, `Archivist-Private-Creative-Reference.md`. It is not part of this public repository. Use it (ask Aaron to provide it if unavailable) for biography, worldbuilding, narrative and writing; do not reproduce that material in Issues, PRs or public test fixtures. The authoring corpus is not an engineering backlog. Keep story work and the active engineering increment moving independently.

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
