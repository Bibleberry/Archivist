class_name Catalogue
extends RefCounted
## Build 029: the professor's card catalogue (the Build 023 laboratory's model,
## labs/card_catalogue, integrated). Cards by title and by author for every book,
## letter and object the player can legitimately know of, built from the library and
## the session and rebuilt, never edited: a card holds no state, nothing is saved, and
## nothing about progress is duplicated.
##
## Known: available, not still sealed in an unopened parcel, and (if it lives in a desk
## drawer) its drawer discovered. A card says what the work is and where it is kept: its
## one home, and whether it is on the desk or in the drop box now. The catalogue never
## reads, moves or compares anything; "Find it" (the office) turns to the home fixture.
## Only titles and authors are filed and searched: never page text, evidence or answers.
## The lab's optional metadata layer (subjects, alternative titles) is not integrated.

const TITLE := &"title"
const AUTHOR := &"author"
const FILES: Array[StringName] = [TITLE, AUTHOR]
const FILE_LABELS := {TITLE: "Titles", AUTHOR: "Authors"}


class Card:
	extends RefCounted
	var file: StringName
	var heading: String
	var key: String
	var guide: String
	var resource_id: StringName
	var title: String

	func sort_tuple() -> Array:
		return [key, CatalogueFiling.key(title), String(resource_id)]


var session: GameSession
var _cards: Dictionary = {}
## Known resources with no author: filed by title only.
var unattributed_count := 0


static func build(p_session: GameSession) -> Catalogue:
	var catalogue := Catalogue.new()
	catalogue.session = p_session
	for f in FILES:
		catalogue._cards[f] = [] as Array[Card]
	var content := p_session.content
	for book in content.books:
		catalogue._file(book.id, book.title, book.author)
	for artifact in content.artifacts:
		catalogue._file(artifact.id, artifact.title, "")
	for f in FILES:
		(catalogue._cards[f] as Array).sort_custom(func(a: Card, b: Card) -> bool: return a.sort_tuple() < b.sort_tuple())
	return catalogue


## Whether the player can legitimately know of `resource_id` (the laboratory's rule).
static func is_known(p_session: GameSession, resource_id: StringName) -> bool:
	if not p_session.is_available(resource_id):
		return false
	if p_session.in_drop_box(resource_id) and not p_session.is_package_open(p_session.content.delivery_of(resource_id)):
		return false
	var drawer := p_session.home_drawer(resource_id)
	return drawer == &"" or p_session.is_drawer_unlocked(drawer)


func _file(resource_id: StringName, title: String, author: String) -> void:
	if title.strip_edges().is_empty() or not is_known(session, resource_id):
		return
	_add(TITLE, title, resource_id, title)
	if author.strip_edges().is_empty():
		unattributed_count += 1
	else:
		_add(AUTHOR, author, resource_id, title)


func _add(file: StringName, heading: String, resource_id: StringName, title: String) -> void:
	var card := Card.new()
	card.file = file
	card.heading = heading
	card.key = CatalogueFiling.key(heading)
	card.guide = CatalogueFiling.guide(card.key)
	card.resource_id = resource_id
	card.title = title
	(_cards[file] as Array).append(card)


func cards(file: StringName) -> Array[Card]:
	var list: Array[Card] = []
	list.assign(_cards.get(file, []))
	return list


## Resources whose title or author matches every word of the query (as word
## beginnings), in title order.
func search(query: String) -> Array[StringName]:
	var out: Array[StringName] = []
	if CatalogueFiling.words(query).is_empty():
		return out
	for card in cards(TITLE):
		if out.has(card.resource_id):
			continue
		if CatalogueFiling.matches(query, card.title + " " + _author_of(card.resource_id)):
			out.append(card.resource_id)
	return out


func title_of(resource_id: StringName) -> String:
	for card in cards(TITLE):
		if card.resource_id == resource_id:
			return card.title
	return ""


func _author_of(resource_id: StringName) -> String:
	var book := session.content.book(resource_id)
	return book.author if book != null else ""


## Where the resource is kept, in words ("the bookshelf"). Shelf locations are
## internal ids, not shown.
func home_label(resource_id: StringName) -> String:
	match session.home_storage(resource_id):
		BookData.STORAGE_BOOKSHELF:
			return "the bookshelf"
		BookData.STORAGE_CORRESPONDENCE:
			return "the correspondence tray"
		DeskData.STORAGE:
			return "a drawer of the desk"
		ArtifactData.STORAGE_CABINET:
			return "the specimen cabinet"
	return "the office"


## What the card says about where the resource is now: derived from its one home, the
## desk and the drop box; nothing else.
func whereabouts(resource_id: StringName) -> String:
	var home := home_label(resource_id)
	if session.is_on_desk(resource_id):
		return "On your desk now (kept: %s)" % home
	if session.in_drop_box(resource_id):
		return "In the drop box by the door (kept: %s)" % home
	return "Kept: %s" % home


func card_text(resource_id: StringName) -> String:
	var author := _author_of(resource_id)
	return "%s\n%s\n%s" % [title_of(resource_id), ("By " + author) if not author.is_empty() else "Author not recorded",
		whereabouts(resource_id)]
