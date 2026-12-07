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
- Builds 001–004 are merged and human-accepted: [#5](https://github.com/Bibleberry/Archivist/pull/5) interactive book, [#7](https://github.com/Bibleberry/Archivist/pull/7) multiple books and map, [#9](https://github.com/Bibleberry/Archivist/pull/9) investigation and persistence, [#12](https://github.com/Bibleberry/Archivist/pull/12) overlapping inquiries, explicit day advancement, correspondence and save migration. [#10](https://github.com/Bibleberry/Archivist/pull/10) establishes fixed perspectives and a seated home view.
- Builds 005–007 are now accepted and merged: [#15](https://github.com/Bibleberry/Archivist/pull/15) working office, bookshelf/inbox, telephone and return consultation; [#17](https://github.com/Bibleberry/Archivist/pull/17) human encounters, passing silhouettes and knock timing; [#19](https://github.com/Bibleberry/Archivist/pull/19) complete 1901 ASV digital corpus, Bible reader, Scripture evidence and mixed-source investigation, save v5. Build 007 merge confirmed at `0ee38c3ea07594dd6fde417c179429d2412dacb4`. Consult accepted implementation documents and PR evidence for specifics; do not commission these builds again.
- Build 007's engineer reported 1,919 checks, 23 importer tests, an offline packaged-content test and synthetic touch/layout coverage. Aaron reported his manual playtest worked perfectly and found the Bible very usable. These are reported results, not independent execution by the continuing collaborator; no actual native Linux export or mobile-device run is established. The digital ASV source is not a verified facsimile of a printed 1901 edition; corpus provenance, editorial limitations and verification belong in the implementation records.
- In Build 003 Aaron independently recognized a relationship across sources and the map, then successfully submitted findings. This remains our clearest observed example of the intended recognition experience. Subsequent successful manual checks sometimes used supplied solutions; distinguish usability and mechanical verification from independent discovery.

**How we work now**

Aaron commissions a bounded GitHub issue and dispatches a local engineering agent on BigMac. Each increment has its own branch, reviewable PR, local execution evidence and spoiler-free human acceptance instructions; Aaron alone merges. Keep fresh agent conversations for new assignments and use the existing conversation for targeted corrections. Review code and tests proportionately, especially save integrity and state transitions. Do not mandate a new department, elaborate CI or additional paid agent for every change.

Actual play has revealed the importance of coherent physical working practices: flexible desktop, returning books and correspondence, independent inquiry/visitor state, natural ways of contacting people and consultations that do not reveal correctness in advance. Visitor staging must respect ongoing reading and avoid forced interruptions. **Usability takes precedence over period stylization where they conflict**, especially for the Bible reader; the player should be doing research, not fighting a historical-looking interface.

Creative production has become a separate workstream. Explore illustrated realism, scholarly atmosphere and emotional breadth rather than photorealism or a uniformly cozy aesthetic. A Blender blockout and fixed-camera, layered prerendered artwork with painted finishing are experiments, not a settled pipeline. Evaluate actual camera composition; placeholder geometry and test renders are not final art. Keep source assets and private creative material out of the public repository. Aaron and Alexis collaborate on art direction.

An on-demand GPU workstation experiment established that inexpensive remote graphics production is technically viable (SSH-tunneled desktop, responsive interaction, Blender GPU recognition, quick simple renders and bidirectional file transfer). It did **not** establish a dependable production workflow: saving, workspace initialization, version provisioning, and reliable recovery of modified work remain unresolved. Separate local preparation and learning from paid production. Reproducible scripts, one clear local command interface, writable desktop-user workspaces, verified backups and deliberate destruction are prerequisites to further paid rehearsals, not reasons to rent immediately. Keep machine-specific operational details local. Do not turn a creative session into live infrastructure debugging.

**Next useful work**

- No Build 008 is commissioned. Independent research/bookmarks, desk and artifact inspection and more flexible inquiry patterns are candidates for discussion, not commitments. Preserve the ability to read and explore without an active inquiry.
- Native export and actual mobile verification remain open; missing matching Linux export templates and Android toolchain prerequisites were reported. Do not authorize large installs or spending without Aaron's approval. iOS remains dependent on macOS/Xcode.
- Creative writing and visual development can proceed independently of engineering. The separate private creative reference holds unpublished setting, biography, story and art-development details; ask Aaron for the current version if needed. Do not expose those details in issues, PRs or public test fixtures.
- The immediate local operations matter is to reconcile and validate the CloudMac scripts offline before another rental. Do not repeat the live troubleshooting sequence. The previous rental's destruction and actual local script/cache state must be checked rather than presumed.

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
