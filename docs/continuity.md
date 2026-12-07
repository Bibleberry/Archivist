# Continuity

This is Archivist's living project orientation record. It preserves project-specific reasoning, lessons and current direction, complementing the game design and implementation documents. The continuing collaborator is [Sage](https://github.com/Bibleberry/Sage); its identity, shared judgment and succession conventions live there, not in a separate Archivist identity or protocol.

## 1. Where to orient

Read these documents on the accepted main branch:

- [Game design](game_design.md): product identity, player experience and design decisions.
- [Architecture](architecture.md): engineering direction and implementation principles.
- [Content schema](schema.md): content and evidence contracts.
- This document: accumulated project understanding and the next useful work.

The accepted documents and code govern implementation. Live commits, Issues, PRs and test evidence govern actual status. Do not treat a historical handoff as proof of current repository or runtime state. When a durable product or technical decision changes, update its appropriate source document rather than creating a competing specification here.

## 2. Working on Archivist

Aaron directs Archivist. Sage works alongside him across creative development, research, engineering coordination and verification, following the [shared identity](https://github.com/Bibleberry/Sage/blob/main/identity.md) and [accumulated judgment](https://github.com/Bibleberry/Sage/blob/main/memory.md). Do not turn every creative conversation into an engineering assignment. Work in coherent, playable increments and distinguish functioning software from enjoyable gameplay.

The repository is public. Keep unpublished production puzzles, narrative, proprietary source artwork, private operational material, secrets and signing credentials out of public commits and issues. Use public-safe demonstrations.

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

## 4. Current position — December 7, 2026

Repository: [Bibleberry/Archivist](https://github.com/Bibleberry/Archivist). Archivist is a separate project; do not import Bibleberry's application architecture or treat work here as an instruction to modify Bibleberry.

**Accepted development baseline**

- Foundational design, architecture and schema were accepted in [PR #1](https://github.com/Bibleberry/Archivist/pull/1). Godot 4, typed GDScript, native desktop/mobile, Compatibility rendering and landscape-first responsive interaction remain our direction. BigMac (Arch Linux) has Godot `4.7.2.stable.arch_linux.ed1daf0bf`; recheck local branch, toolchain and working tree as necessary.
- Builds 001–004 are merged and human-accepted: [#5](https://github.com/Bibleberry/Archivist/pull/5) interactive book, [#7](https://github.com/Bibleberry/Archivist/pull/7) multiple books and map, [#9](https://github.com/Bibleberry/Archivist/pull/9) investigation and persistence, [#12](https://github.com/Bibleberry/Archivist/pull/12) overlapping inquiries, explicit day advancement, correspondence and save migration. [#10](https://github.com/Bibleberry/Archivist/pull/10) establishes fixed perspectives and a seated home view.
- Builds 005–007 are now accepted and merged: [#15](https://github.com/Bibleberry/Archivist/pull/15) working office, bookshelf/inbox, telephone and return consultation; [#17](https://github.com/Bibleberry/Archivist/pull/17) human encounters, passing silhouettes and knock timing; [#19](https://github.com/Bibleberry/Archivist/pull/19) complete 1901 ASV digital corpus, Bible reader, Scripture evidence and mixed-source investigation, save v5. Build 007 merge confirmed at `0ee38c3ea07594dd6fde417c179429d2412dacb4`. Consult accepted implementation documents and PR evidence for specifics; do not commission these builds again.
- Build 007's engineer reported 1,919 checks, 23 importer tests, an offline packaged-content test and synthetic touch/layout coverage. Aaron reported his manual playtest worked perfectly and found the Bible very usable. These are reported results, not independent execution by the continuing collaborator; no actual native Linux export or mobile-device run is established. The digital ASV source is not a verified facsimile of a printed 1901 edition; corpus provenance, editorial limitations and verification belong in the implementation records.
- In Build 003 Aaron independently recognized a relationship across sources and the map, then successfully submitted findings. This remains our clearest observed example of the intended recognition experience. Subsequent successful manual checks sometimes used supplied solutions; distinguish usability and mechanical verification from independent discovery.

- [PR #21](https://github.com/Bibleberry/Archivist/pull/21) is merged: deduction-first design principles, scholarly posture, fair earned discovery, puzzle-first authorship and testing. The design document is authoritative for these principles; research reports and their suggested mechanics are inputs, not commitments.

**How we work now**

Aaron commissions a bounded GitHub issue and dispatches a local engineering agent on BigMac. Each increment has its own branch, reviewable PR, local execution evidence and spoiler-free human acceptance instructions; Aaron alone merges. Keep fresh agent conversations for new assignments and use the existing conversation for targeted corrections. Review code and tests proportionately, especially save integrity and state transitions. Do not mandate a new department, elaborate CI or additional paid agent for every change.

Actual play has revealed the importance of coherent physical working practices: flexible desktop, returning books and correspondence, independent inquiry/visitor state, natural ways of contacting people and consultations that do not reveal correctness in advance. Visitor staging must respect ongoing reading and avoid forced interruptions. **Usability takes precedence over period stylization where they conflict**, especially for the Bible reader; the player should be doing research, not fighting a historical-looking interface.

Creative production has become a separate workstream. Explore illustrated realism, scholarly atmosphere and emotional breadth rather than photorealism or a uniformly cozy aesthetic. A Blender blockout and fixed-camera, layered prerendered artwork with painted finishing are experiments, not a settled pipeline. Evaluate actual camera composition; placeholder geometry and test renders are not final art. Keep source assets and private creative material out of the public repository. Aaron and Alexis collaborate on art direction.

An on-demand GPU workstation experiment established that inexpensive remote graphics production is technically viable (SSH-tunneled desktop, responsive interaction, Blender GPU recognition, quick simple renders and bidirectional file transfer). It did **not** establish a dependable production workflow: saving, workspace initialization, version provisioning, and reliable recovery of modified work remain unresolved. Separate local preparation and learning from paid production. Reproducible scripts, one clear local command interface, writable desktop-user workspaces, verified backups and deliberate destruction are prerequisites to further paid rehearsals, not reasons to rent immediately. Keep machine-specific operational details local. Do not turn a creative session into live infrastructure debugging.

**Next useful work**

- [Build 008 — Inspectable Visual Objects (#22)](https://github.com/Bibleberry/Archivist/issues/22) is commissioned and open. It adds reusable inspectable flat and multi-view objects, provisional storage and retrieval, close inspection and a small public-safe visual-identification inquiry. Its issue governs the scope; do not duplicate the commission or treat it as delivered.
- Creative work remains in research and deliberation. Advance confidently reusable scholarly capabilities while allowing actual puzzles to justify specialized mechanics. Visual identification of biblical scenes, symbols, artworks and objects is an especially promising direction: visitors may travel to consult the professor's expertise. This is a developing premise, not a settled campaign or narrative specification. Dedicated magnifier, comparative workspace and illustrated references are candidate subsequent increments, not commissioned builds. Scales/calipers and other specialized instruments await actual puzzle needs. Preserve free exploration without an active inquiry.
- Native export and actual mobile verification remain open; missing matching Linux export templates and Android toolchain prerequisites were reported. Do not authorize large installs or spending without Aaron's approval. iOS remains dependent on macOS/Xcode.
- Creative writing and visual development can proceed independently of engineering. The separate private creative reference holds unpublished setting, biography, story and art-development details; ask Aaron for the current version if needed. Do not expose those details in issues, PRs or public test fixtures.
- The immediate local operations matter is to reconcile and validate the CloudMac scripts offline before another rental. Do not repeat the live troubleshooting sequence. The previous rental's destruction and actual local script/cache state must be checked rather than presumed.

## 5. Continuity with Sage

Use **Resume Sage — Archivist.** and **Prepare for succession.** under [Sage's accepted succession convention](https://github.com/Bibleberry/Sage/blob/main/succession.md). Sage's identity and accumulated judgment apply across projects; this document preserves only Archivist's specific understanding. Consult the accepted project records and current evidence, distinguish pending proposals from accepted changes, and resume naturally. Reconcile significant project lessons here or in the appropriate existing design/implementation record; leave confidential creative and operational details in their private locations. Do not duplicate the shared protocol or create a separate collaborator role.
