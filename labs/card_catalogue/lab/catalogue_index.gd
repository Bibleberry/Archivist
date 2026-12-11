class_name CatalogueIndex
extends RefCounted
## The cards in the catalogue's three files (by title, author and subject), built from
## the collection and what the player can legitimately know. Rebuilt, never edited:
## a card holds no state of its own, so nothing about progress is duplicated per card.
##
## Deterministic: the same collection and state always give the same cards in the same
## order (filing key, then title key, then resource ID).

const TITLE := &"title"
const AUTHOR := &"author"
const SUBJECT := &"subject"
const FILES: Array[StringName] = [TITLE, AUTHOR, SUBJECT]
const FILE_LABELS := {TITLE: "Titles", AUTHOR: "Authors", SUBJECT: "Subjects"}
## Search fields: one file, or &"all" for every catalogue field.
const ALL := &"all"


class Card:
	extends RefCounted
	var file: StringName
	## The heading the card is filed under (a title, an author or a subject).
	var heading: String
	var key: String
	var guide: String
	var resource_id: StringName
	## The resource's main title (for an alternative-title card, the title it refers to).
	var title: String
	## True for a "see" card filed under an alternative title.
	var is_reference := false

	func sort_tuple() -> Array:
		return [key, Filing.key(title), String(resource_id)]


var _cards: Dictionary = {}  # StringName -> Array[Card]
var _collection: Collection
var _state: AccessState
## Known resources that have no author: listed only by title.
var unattributed_count := 0


static func build(collection: Collection, state: AccessState) -> CatalogueIndex:
	var index := CatalogueIndex.new()
	index._collection = collection
	index._state = state
	for f in FILES:
		index._cards[f] = [] as Array[Card]
	for rec in collection.records:
		if not state.is_known(rec):
			continue
		var filed := rec.filing_title if not rec.filing_title.is_empty() else rec.title
		index._add(TITLE, rec.title, filed, rec, false)
		for alt in rec.alt_titles:
			index._add(TITLE, alt, alt, rec, true)
		if rec.authors.is_empty():
			index.unattributed_count += 1
		for author in rec.authors:
			index._add(AUTHOR, author, author, rec, false)
		for subject in rec.subjects:
			index._add(SUBJECT, subject, subject, rec, false)
	for f in FILES:
		var list: Array[Card] = index._cards[f]
		list.sort_custom(func(a: Card, b: Card) -> bool: return a.sort_tuple() < b.sort_tuple())
	return index


func _add(file: StringName, heading: String, filed_as: String, rec: Collection.Record, reference: bool) -> void:
	var card := Card.new()
	card.file = file
	card.heading = heading
	card.key = Filing.key(filed_as)
	card.guide = Filing.guide(card.key)
	card.resource_id = rec.id
	card.title = rec.title
	card.is_reference = reference
	(_cards[file] as Array).append(card)


func cards(file: StringName) -> Array[Card]:
	return _cards.get(file, [] as Array[Card])


## Guides (letter tabs) with at least one card in this file.
func guides(file: StringName) -> PackedStringArray:
	var out: PackedStringArray = []
	for card in cards(file):
		if not out.has(card.guide):
			out.append(card.guide)
	return out


## Index of the first card behind a guide, or -1 when the guide has none.
func first_behind(file: StringName, guide: String) -> int:
	var list := cards(file)
	for i in list.size():
		if list[i].guide == guide:
			return i
	return -1


## Resource IDs whose catalogue fields match every word of the query (as word
## beginnings), in title order. Only titles, alternative titles, authors and subject
## headings of known resources are searched.
func search(query: String, field: StringName = ALL) -> Array[StringName]:
	var out: Array[StringName] = []
	if Filing.words(query).is_empty():
		return out
	var ids: Array[StringName] = []
	for card in cards(TITLE):
		if not card.is_reference and not ids.has(card.resource_id):
			ids.append(card.resource_id)
	for rid in ids:
		var rec := _collection.record(rid)
		var text := ""
		if field == ALL or field == TITLE:
			text += rec.title + " " + " ".join(rec.alt_titles) + " " + rec.filing_title + " "
		if field == ALL or field == AUTHOR:
			text += " ".join(rec.authors) + " "
		if field == ALL or field == SUBJECT:
			text += " ".join(rec.subjects)
		if Filing.matches(query, text):
			out.append(rid)
	return out


func record(rid: StringName) -> Collection.Record:
	return _collection.record(rid)


func is_known(rid: StringName) -> bool:
	var rec := _collection.record(rid)
	return rec != null and _state.is_known(rec)


## What a card tells the player about where the resource is: its home, and whether it
## is on the desk now. Derived from the one home record and the desk; nothing else.
func whereabouts(rid: StringName) -> String:
	var rec := _collection.record(rid)
	var home := _collection.home_label(rec)
	if _state.is_on_desk(rid):
		return "On your desk now (kept: %s)" % home
	return "Kept: %s" % home


func is_new(rid: StringName) -> bool:
	return _state.unread.has(rid)


## The full text of a catalogue card, also used as its accessibility description.
func card_text(rid: StringName) -> String:
	var rec := _collection.record(rid)
	var lines: PackedStringArray = [rec.title]
	if not rec.alt_titles.is_empty():
		lines.append("Also called: " + "; ".join(rec.alt_titles))
	lines.append("By " + "; ".join(rec.authors) if not rec.authors.is_empty() else "Author not recorded")
	lines.append(_type_label(rec.type) + (" — " + rec.copy_note if not rec.copy_note.is_empty() else ""))
	if not rec.subjects.is_empty():
		lines.append("Subjects: " + "; ".join(rec.subjects))
	lines.append(whereabouts(rid))
	return "\n".join(lines)


static func _type_label(type: String) -> String:
	match type:
		"reference_book": return "Book"
		"field_journal": return "Field journal"
		"museum_catalog": return "Museum catalogue"
		"letter": return "Letter"
		"newspaper_clipping": return "Newspaper clipping"
		"scripture_volume": return "Bible"
		"object": return "Object"
		"photograph": return "Photograph"
		"illustration": return "Illustration"
	return type
