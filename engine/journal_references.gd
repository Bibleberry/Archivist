class_name JournalReferences
extends RefCounted
## Build 024: what the journal may point at, as the host decides.
##
## The journal never looks at game state itself. A host registers one Provider per
## reference kind it supports; each provider lists the things of its kind the player
## has legitimately encountered (and that are accessible now), and resolves a saved
## reference to its current status. A kind with no provider is simply not offered; a
## system that does not exist yet is represented by a PendingProvider, which offers
## nothing and says why, rather than by invented state.
##
## Resolving never changes anything: it records no encounter, moves nothing to the
## desk and opens nothing for comparison. Opening a reference is the host's business
## (JournalPanel emits open_requested); the host must check the status first.

## Exists and may be attached and opened now.
const AVAILABLE := &"available"
## Exists in the content but has not been encountered, or is not accessible now.
const UNAVAILABLE := &"unavailable"
## No longer (or never) in the content, e.g. after a content update.
const MISSING := &"missing"
## This host has no provider for the kind, or its system is still pending.
const UNSUPPORTED := &"unsupported"


class Resolution:
	extends RefCounted
	var status: StringName = MISSING
	## Current name (or, when it cannot be found, the label it was saved with).
	var label := ""
	## A short, read-only preview for the reference's card (plain text).
	var detail := ""
	## An image path for a face, if any.
	var image := ""
	## Why it cannot be opened, for the player.
	var reason := ""

	func is_available() -> bool:
		return status == AVAILABLE


class Candidate:
	extends RefCounted
	var kind: StringName
	var target: StringName
	var label := ""
	## For grouping in the picker (the book, the map, the artifact).
	var group := ""

	func _init(p_kind: StringName, p_target: StringName, p_label: String, p_group := "") -> void:
		kind = p_kind
		target = p_target
		label = p_label
		group = p_group


## One kind of reference. Subclasses override candidates() and resolve().
class Provider:
	extends RefCounted
	var kind: StringName
	## How the picker names this kind ("Pages read").
	var title := ""

	func candidates() -> Array[Candidate]:
		return []

	func resolve(_target: StringName) -> Resolution:
		return Resolution.new()


## A kind whose owning system is not part of this host yet (for instance a fuller
## conversation history from the story-occurrence build). Offers nothing; saved
## references of this kind are kept and shown with `reason`.
class PendingProvider:
	extends Provider
	var reason := ""

	func _init(p_kind: StringName, p_title: String, p_reason: String) -> void:
		kind = p_kind
		title = p_title
		reason = p_reason

	func resolve(_target: StringName) -> Resolution:
		var resolution := Resolution.new()
		resolution.status = UNSUPPORTED
		resolution.reason = reason
		return resolution


var providers: Dictionary[StringName, Provider] = {}


func register(provider: Provider) -> void:
	providers[provider.kind] = provider


## Kinds this host offers for attaching, in the journal's order.
func kinds_offered() -> Array[StringName]:
	var kinds: Array[StringName] = []
	for kind in JournalState.KINDS:
		if providers.has(kind) and not providers[kind] is PendingProvider:
			kinds.append(kind)
	return kinds


func title_of(kind: StringName) -> String:
	return providers[kind].title if providers.has(kind) else String(kind).capitalize()


func candidates(kind: StringName) -> Array[Candidate]:
	return providers[kind].candidates() if providers.has(kind) else ([] as Array[Candidate])


## The current status of a saved reference. Never fails: an unknown kind or target
## comes back UNSUPPORTED or MISSING with the label it was saved with.
func resolve(reference: JournalState.Reference) -> Resolution:
	var resolution: Resolution
	if providers.has(reference.kind):
		resolution = providers[reference.kind].resolve(reference.target)
	else:
		resolution = Resolution.new()
		resolution.status = UNSUPPORTED
		resolution.reason = "This kind of reference is not offered here."
	if resolution.label.is_empty():
		resolution.label = reference.label if not reference.label.is_empty() else String(reference.target)
	if resolution.reason.is_empty():
		match resolution.status:
			MISSING:
				resolution.reason = "No longer in the library. Your note is kept."
			UNAVAILABLE:
				resolution.reason = "Not at hand just now."
			UNSUPPORTED:
				resolution.reason = "Not offered here."
	return resolution


## Attaches a reference to the journal's draft, if and only if the host offers it as
## available now (encountered and accessible). Returns "" or why it was refused.
func attach(journal: JournalState, kind: StringName, target: StringName, day: int) -> String:
	if not providers.has(kind) or providers[kind] is PendingProvider:
		return "this kind of reference is not offered here"
	var resolution := providers[kind].resolve(target)
	if resolution.status == MISSING:
		return "there is no such thing in the library"
	if resolution.status != AVAILABLE:
		return "only something you have actually read, looked at or met can be attached"
	return journal.add_draft_reference(JournalState.Reference.new(kind, target, resolution.label, day))


## For a passage candidate (a whole chapter): its last verse, or 0 if not a passage.
func passage_length(target: StringName) -> int:
	var provider: Provider = providers.get(KIND_PASSAGE_KEY)
	return provider.chapter_length(target) if provider != null and provider.has_method("chapter_length") else 0


## A passage within a chapter candidate, verses first..last; the chapter itself when
## that is the whole chapter.
func narrow_passage(target: StringName, first: int, last: int) -> StringName:
	var provider: Provider = providers.get(KIND_PASSAGE_KEY)
	return provider.narrow(target, first, last) if provider != null and provider.has_method("narrow") else target


const KIND_PASSAGE_KEY := JournalState.KIND_PASSAGE


# --- Providers over a GameSession ------------------------------------------------------

## Providers for every kind, reading (never changing) a GameSession: pages viewed in
## available books, chapters of the Bible opened (or passages within them), faces
## looked at of available artifacts, map pins inspected on available maps, people whose
## contact is known or whose inquiry was received, and the first consultation of each
## received inquiry.
static func for_session(session: GameSession) -> JournalReferences:
	var references := JournalReferences.new()
	references.register(PageProvider.new(session))
	references.register(PassageProvider.new(session))
	references.register(FaceProvider.new(session))
	references.register(PlaceProvider.new(session))
	references.register(PersonProvider.new(session))
	references.register(ConversationProvider.new(session))
	return references


class SessionProvider:
	extends Provider
	var session: GameSession

	func _available(label: String, detail: String) -> Resolution:
		var resolution := Resolution.new()
		resolution.status = AVAILABLE
		resolution.label = label
		resolution.detail = detail
		return resolution

	func _unavailable(label: String, reason := "") -> Resolution:
		var resolution := Resolution.new()
		resolution.status = UNAVAILABLE
		resolution.label = label
		resolution.reason = reason
		return resolution


class PageProvider:
	extends SessionProvider

	func _init(p_session: GameSession) -> void:
		session = p_session
		kind = JournalState.KIND_PAGE
		title = "Pages read"

	func candidates() -> Array[Candidate]:
		var found: Array[Candidate] = []
		for book in session.content.books:
			if book.is_scripture() or not session.is_available(book.id):
				continue
			for page in book.pages:
				if session.progress.encountered_evidence.has(page.id):
					found.append(Candidate.new(kind, page.id, _label(book, page), book.title))
		return found

	func resolve(target: StringName) -> Resolution:
		var book := session.content.book(session.content.book_of_page(target))
		if book == null:
			return Resolution.new()
		var page := book.pages[book.index_of_page(target)]
		if not session.is_available(book.id) or not session.progress.encountered_evidence.has(target):
			return _unavailable(_label(book, page), "Not read yet, or not at hand.")
		return _available(_label(book, page), page.body)

	static func _label(book: BookData, page: BookPage) -> String:
		var heading := " — %s" % page.heading if not page.heading.is_empty() else ""
		return "%s, p. %d%s" % [book.title, page.page_number, heading]


class PassageProvider:
	extends SessionProvider

	func _init(p_session: GameSession) -> void:
		session = p_session
		kind = JournalState.KIND_PASSAGE
		title = "Scripture (chapters you have opened)"

	func _corpus() -> ScriptureCorpus:
		return session.content.scripture()

	## Whole chapters opened, in canonical order.
	func candidates() -> Array[Candidate]:
		var found: Array[Candidate] = []
		var corpus := _corpus()
		if corpus == null or not session.is_available(session.content.scripture_volume_id):
			return found
		var read: Array[ScriptureCorpus.Passage] = []
		for chapter_id: StringName in session.progress.encountered_scripture:
			var passage := corpus.resolve(chapter_id)
			if passage.is_valid():
				read.append(passage)
		read.sort_custom(func(a: ScriptureCorpus.Passage, b: ScriptureCorpus.Passage) -> bool:
			return a.book.index < b.book.index if a.book.index != b.book.index else a.chapter < b.chapter)
		for passage in read:
			found.append(Candidate.new(kind, passage.id(), "%s %d (%s)" % [passage.book.chapter_label, passage.chapter, corpus.short_title],
				passage.book.name))
		return found

	func chapter_length(target: StringName) -> int:
		var corpus := _corpus()
		var passage := corpus.resolve(target) if corpus else null
		return passage.book.verse_count(passage.chapter) if passage and passage.is_valid() else 0

	func narrow(target: StringName, first: int, last: int) -> StringName:
		var corpus := _corpus()
		var passage := corpus.resolve(target) if corpus else null
		if passage == null or not passage.is_valid():
			return target
		var length := passage.book.verse_count(passage.chapter)
		var from := clampi(first, 1, length)
		var to := clampi(last, from, length)
		if from == 1 and to == length:
			return passage.chapter_id()
		return ScriptureCorpus.make_id(passage.book.key, passage.chapter, from, to)

	func resolve(target: StringName) -> Resolution:
		var corpus := _corpus()
		var passage := corpus.resolve(target) if corpus else null
		if passage == null or not passage.is_valid() or passage.id() != target:
			return Resolution.new()
		var label := "%s (%s)" % [passage.label(), corpus.short_title]
		if passage.first == 1 and passage.last == passage.book.verse_count(passage.chapter):
			label = "%s %d (%s)" % [passage.book.chapter_label, passage.chapter, corpus.short_title]
		if not session.is_available(session.content.scripture_volume_id) or not session.has_read_chapter(passage):
			return _unavailable(label, "That chapter has not been opened yet.")
		var lines: PackedStringArray = []
		for verse in range(passage.first, passage.last + 1):
			lines.append("%d %s" % [verse, passage.verse_data(verse).get("text", "")])
		return _available(label, "\n".join(lines))


class FaceProvider:
	extends SessionProvider

	func _init(p_session: GameSession) -> void:
		session = p_session
		kind = JournalState.KIND_FACE
		title = "Objects looked at"

	func candidates() -> Array[Candidate]:
		var found: Array[Candidate] = []
		for artifact in session.content.artifacts:
			if not session.is_available(artifact.id):
				continue
			for face in artifact.views:
				if session.progress.encountered_evidence.has(face.id):
					found.append(Candidate.new(kind, face.id, "%s — %s" % [artifact.title, face.label], artifact.title))
		return found

	func resolve(target: StringName) -> Resolution:
		var artifact := session.content.artifact(session.content.artifact_of_view(target))
		if artifact == null:
			return Resolution.new()
		var face := artifact.view(target)
		var label := "%s — %s" % [artifact.title, face.label]
		if not session.is_available(artifact.id) or not session.progress.encountered_evidence.has(target):
			return _unavailable(label, "Not looked at yet, or not at hand.")
		var resolution := _available(label, face.transcription if not face.transcription.is_empty() else artifact.description)
		resolution.image = face.thumbnail if not face.thumbnail.is_empty() else face.artwork
		return resolution


class PlaceProvider:
	extends SessionProvider

	func _init(p_session: GameSession) -> void:
		session = p_session
		kind = JournalState.KIND_PLACE
		title = "Places inspected on maps"

	func candidates() -> Array[Candidate]:
		var found: Array[Candidate] = []
		for map in session.content.maps:
			if not session.is_available(map.id):
				continue
			for pin in map.pins:
				if session.progress.is_location_encountered(map.id, pin.id):
					found.append(Candidate.new(kind, StringName("%s/%s" % [map.id, pin.id]), "%s (%s)" % [pin.label, map.title], map.title))
		return found

	func resolve(target: StringName) -> Resolution:
		var parts := String(target).split("/")
		var map := session.content.map(StringName(parts[0])) if parts.size() == 2 else null
		var pin := map.pin(StringName(parts[1])) if map else null
		if pin == null:
			return Resolution.new()
		var label := "%s (%s)" % [pin.label, map.title]
		if not session.is_available(map.id) or not session.progress.is_location_encountered(map.id, pin.id):
			return _unavailable(label, "Not inspected on the map yet.")
		return _available(label, pin.details)


class PersonProvider:
	extends SessionProvider

	func _init(p_session: GameSession) -> void:
		session = p_session
		kind = JournalState.KIND_PERSON
		title = "People you have met"

	func _met(character_id: StringName) -> bool:
		if session.progress.known_contacts.has(character_id):
			return true
		for case_id in session.progress.received_cases:
			var inquiry := session.content.inquiry(case_id)
			if inquiry and inquiry.visitor_id == character_id:
				return true
		return false

	func candidates() -> Array[Candidate]:
		var found: Array[Candidate] = []
		for character in session.content.characters:
			if _met(character.id):
				found.append(Candidate.new(kind, character.id, _label(character)))
		return found

	func resolve(target: StringName) -> Resolution:
		var character := session.content.character(target)
		if character == null:
			return Resolution.new()
		if not _met(target):
			return _unavailable(_label(character), "Not met yet.")
		return _available(_label(character), character.role)

	static func _label(character: CharacterData) -> String:
		return character.name if character.role.is_empty() else "%s, %s" % [character.name, character.role]


## The first consultation of each received inquiry: the conversation in which the
## question was asked. Fuller conversation history belongs to the story-occurrence
## build and would be a provider of its own.
class ConversationProvider:
	extends SessionProvider

	func _init(p_session: GameSession) -> void:
		session = p_session
		kind = JournalState.KIND_CONVERSATION
		title = "Consultations"

	func candidates() -> Array[Candidate]:
		var found: Array[Candidate] = []
		for case_id in session.progress.received_cases:
			var inquiry := session.content.inquiry(case_id)
			if inquiry:
				found.append(Candidate.new(kind, case_id, _label(inquiry)))
		# Build 029: what people said in conversations (heard information).
		for item in session.progress.heard_information:
			found.append(Candidate.new(kind, StringName(str(item.get("id", ""))), _heard_label(item), "Heard in conversation"))
		return found

	func resolve(target: StringName) -> Resolution:
		var inquiry := session.content.inquiry(target)
		if inquiry == null:
			for item in session.progress.heard_information:
				if StringName(str(item.get("id", ""))) == target:
					var detail := str(item.get("summary", ""))
					if not str(item.get("detail", "")).is_empty():
						detail += "\n\n" + str(item["detail"])
					return _available(_heard_label(item), detail)
			return Resolution.new()
		if not session.progress.received_cases.has(target):
			return _unavailable(_label(inquiry), "That consultation has not taken place.")
		return _available(_label(inquiry), inquiry.task_summary)

	func _heard_label(item: Dictionary) -> String:
		var source: Dictionary = item.get("source", {}) if item.get("source") is Dictionary else {}
		var person := session.content.character(StringName(str(source.get("person", ""))))
		return "Heard from %s: %s" % [person.name if person else "someone", str(item.get("summary", ""))]

	func _label(inquiry: CaseData) -> String:
		var visitor := session.content.character(inquiry.visitor_id)
		return "Consultation with %s: %s" % [visitor.name if visitor else "a visitor", inquiry.title]
