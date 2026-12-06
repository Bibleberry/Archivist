class_name ScriptureCorpus
extends RefCounted
## The full text of the 1901 American Standard Version (docs/schema.md §2), read from
## the indexed dataset that tools/import_asv.py writes, validated, and addressed by
## canonical references. It is the text only: the Bible on the office shelf is a
## separate resource (a `scripture_volume` book) that points at this dataset.
##
## Canonical references (schema §2):
##   asv_{book}_{chapter}_{verse}           one verse, e.g. asv_matthew_2_22
##   asv_{book}_{chapter}_{first}-{last}    an inclusive range within one chapter,
##                                          first < last, e.g. asv_matthew_2_22-23
## `book` is one of BOOK_KEYS. Numbers are written without leading zeros. Anything
## else (a reversed or one-verse range, a verse or chapter that is not in this
## edition, a cross-chapter range) is not a reference. A range stands for each of its
## verses; nothing is stored for it.
##
## The dataset is checked completely when it is loaded: the 66 books in canonical
## order under these keys, chapters and verses numbered 1, 2, 3... without gaps,
## every verse with text except those the edition omits (empty text, marked
## `omitted`, with the edition's note), well-formed italic spans, headings and notes,
## and the declared counts. A dataset with any problem is not used.

const TRANSLATION := "ASV_1901"
const PREFIX := "asv"
const SCHEMA_VERSION := 1
## The book keys of canonical references, in canonical order.
const BOOK_KEYS: PackedStringArray = [
	"genesis", "exodus", "leviticus", "numbers", "deuteronomy", "joshua", "judges", "ruth",
	"1samuel", "2samuel", "1kings", "2kings", "1chronicles", "2chronicles", "ezra", "nehemiah",
	"esther", "job", "psalms", "proverbs", "ecclesiastes", "songofsolomon", "isaiah", "jeremiah",
	"lamentations", "ezekiel", "daniel", "hosea", "joel", "amos", "obadiah", "jonah", "micah",
	"nahum", "habakkuk", "zephaniah", "haggai", "zechariah", "malachi",
	"matthew", "mark", "luke", "john", "acts", "romans", "1corinthians", "2corinthians",
	"galatians", "ephesians", "philippians", "colossians", "1thessalonians", "2thessalonians",
	"1timothy", "2timothy", "titus", "philemon", "hebrews", "james", "1peter", "2peter",
	"1john", "2john", "3john", "jude", "revelation",
]
## The first New Testament book's index in BOOK_KEYS.
const FIRST_NEW_TESTAMENT := 39
const HEADING_KINDS: PackedStringArray = ["title", "division", "section"]
const VERSE_KEYS: PackedStringArray = ["v", "text", "italic", "para", "poetry", "before", "omitted", "notes"]

static var _reference_pattern := RegEx.create_from_string("^asv_([a-z0-9]+)_([0-9]+)_([0-9]+)(?:-([0-9]+))?$")
## Loaded datasets by path. The text never changes while the game runs, so every
## library (and every test) shares one parsed copy.
static var _cache: Dictionary[String, ScriptureCorpus] = {}


## One book of the edition.
class Book:
	extends RefCounted
	var key: String
	var name: String
	## "old" or "new".
	var testament: String
	## How one chapter is named in a reference: "Psalm" for the Psalms, else the name.
	var chapter_label: String
	var index := 0
	## Chapters in order; each an Array of verse Dictionaries (keys in VERSE_KEYS).
	var chapters: Array = []

	func chapter_count() -> int:
		return chapters.size()

	func verse_count(chapter: int) -> int:
		return (chapters[chapter - 1] as Array).size() if chapter >= 1 and chapter <= chapters.size() else 0


## A resolved reference: verses `first`..`last` of one chapter of one book. When
## `problem` is not empty the reference was not valid and nothing else is set.
class Passage:
	extends RefCounted
	var book: Book
	var chapter := 0
	var first := 0
	var last := 0
	var problem := ""

	func is_valid() -> bool:
		return problem.is_empty() and book != null

	## The canonical reference for exactly these verses.
	func id() -> StringName:
		return ScriptureCorpus.make_id(book.key, chapter, first, last)

	## Each verse's own single-verse reference, in order.
	func verse_ids() -> Array[StringName]:
		var ids: Array[StringName] = []
		for verse in range(first, last + 1):
			ids.append(ScriptureCorpus.make_id(book.key, chapter, verse))
		return ids

	## The reference of the whole chapter this passage lies in.
	func chapter_id() -> StringName:
		return ScriptureCorpus.make_id(book.key, chapter, 1, book.verse_count(chapter))

	## "Matthew 2:22", "Matthew 2:22–23", "Psalm 23:1–6".
	func label() -> String:
		var where := "%s %d:%d" % [book.chapter_label, chapter, first]
		return where if first == last else "%s–%d" % [where, last]

	func covers(other: Passage) -> bool:
		return other.book == book and other.chapter == chapter and other.first >= first and other.last <= last

	func verse_data(verse: int) -> Dictionary:
		return book.chapters[chapter - 1][verse - 1]


var id: StringName
var translation: String
var title: String
## How a reference names the edition, as in "Matthew 2:22 (ASV)".
var short_title := "ASV"
## Provenance recorded by the importer: distributor, archive and checksum, rights.
var source: Dictionary = {}
var counts: Dictionary = {}
var books: Array[Book] = []
var source_path: String
var errors: PackedStringArray = []
var _by_key: Dictionary[String, Book] = {}


func is_ok() -> bool:
	return errors.is_empty() and books.size() == BOOK_KEYS.size()


## The dataset at `path`, loaded and validated once per run. Check is_ok().
static func load_cached(path: String) -> ScriptureCorpus:
	if _cache.has(path):
		return _cache[path]
	var corpus := ScriptureCorpus.new()
	corpus.source_path = path
	var data: Variant = ContentChecks.load_json_object(path, corpus.errors, "Scripture")
	if data != null:
		corpus = parse_dictionary(data, path)
	_cache[path] = corpus
	return corpus


static func parse_dictionary(data: Dictionary, path: String) -> ScriptureCorpus:
	var corpus := ScriptureCorpus.new()
	corpus.source_path = path
	var errors: PackedStringArray = []
	ContentChecks.check_schema_version(data, errors)
	if ContentChecks.check_id(data.get("id"), "scripture", "id", errors):
		corpus.id = StringName(data["id"])
	if data.get("translation") != TRANSLATION:
		errors.append("translation must be \"%s\" (found %s); this build reads no other edition." % [
			TRANSLATION, ContentChecks.describe(data.get("translation"))])
	corpus.translation = TRANSLATION
	corpus.title = data.get("title") if data.get("title") is String else ""
	if not ContentChecks.is_non_empty_string(data.get("title")):
		errors.append("title must be a non-empty string.")
	if data.get("source") is Dictionary and ContentChecks.is_non_empty_string(data["source"].get("rights")) \
			and ContentChecks.is_non_empty_string(data["source"].get("archive_sha256")):
		corpus.source = data["source"]
	else:
		errors.append("source must record the distribution's rights and archive_sha256.")
	var raw_books: Variant = data.get("books")
	if not raw_books is Array:
		errors.append("books must be an array.")
	elif (raw_books as Array).size() != BOOK_KEYS.size():
		errors.append("books must hold the %d books of the canon (found %d)." % [BOOK_KEYS.size(), (raw_books as Array).size()])
	else:
		for i in BOOK_KEYS.size():
			var book := _parse_book(raw_books[i], i, errors)
			if book:
				corpus.books.append(book)
				corpus._by_key[book.key] = book
	corpus._check_counts(data.get("counts"), errors)
	corpus.errors = ContentChecks.prefixed(path, errors)
	return corpus


static func _parse_book(raw: Variant, index: int, errors: PackedStringArray) -> Book:
	var key := BOOK_KEYS[index]
	if not raw is Dictionary:
		errors.append("books[%d] must be an object." % index)
		return null
	var data: Dictionary = raw
	var count := errors.size()
	if data.get("key") != key:
		errors.append("books[%d] must be \"%s\" (found %s): books are in canonical order under the documented keys." % [
			index, key, ContentChecks.describe(data.get("key"))])
		return null
	var book := Book.new()
	book.key = key
	book.index = index
	if not ContentChecks.is_non_empty_string(data.get("name")):
		errors.append("%s: name must be a non-empty string." % key)
	else:
		book.name = data["name"]
	var testament := "old" if index < FIRST_NEW_TESTAMENT else "new"
	if data.get("testament") != testament:
		errors.append("%s: testament must be \"%s\"." % [key, testament])
	book.testament = testament
	book.chapter_label = data["chapter_label"] if ContentChecks.is_non_empty_string(data.get("chapter_label")) else book.name
	var chapters: Variant = data.get("chapters")
	if not (chapters is Array and not (chapters as Array).is_empty()):
		errors.append("%s: chapters must be a non-empty array." % key)
		return null
	for c in (chapters as Array).size():
		var chapter: Variant = chapters[c]
		var where := "%s %d" % [key, c + 1]
		if not (chapter is Array and not (chapter as Array).is_empty()):
			errors.append("%s: a chapter must be a non-empty array of verses (chapters are numbered by position, with no gaps)." % where)
			continue
		for v in (chapter as Array).size():
			_check_verse(chapter[v], v + 1, where, errors)
		book.chapters.append(chapter)
	return book if errors.size() == count else null


static func _check_verse(raw: Variant, number: int, chapter: String, errors: PackedStringArray) -> void:
	var where := "%s:%d" % [chapter, number]
	if not raw is Dictionary:
		errors.append("%s: a verse must be an object." % where)
		return
	var verse: Dictionary = raw
	ContentChecks.check_known_keys(verse, VERSE_KEYS, where + ": ", errors)
	if not (ContentChecks.is_integer(verse.get("v")) and int(verse["v"]) == number):
		errors.append("%s: verse number %s where %d was expected; verses are never skipped or renumbered." % [
			where, ContentChecks.describe(verse.get("v")), number])
	var text: Variant = verse.get("text")
	if not text is String:
		errors.append("%s: text must be a string." % where)
		return
	if verse.get("omitted") == true:
		var notes: Variant = verse.get("notes")
		if not (text as String).is_empty() or not (notes is Array and not (notes as Array).is_empty()):
			errors.append("%s: a verse the edition omits has empty text and the edition's note." % where)
	elif verse.has("omitted"):
		errors.append("%s: omitted must be true when present." % where)
	elif (text as String).strip_edges().is_empty():
		errors.append("%s: the verse has no text and is not marked as omitted by the edition." % where)
	_check_spans(verse.get("italic"), (text as String).length(), where, errors)
	for flag: String in ["para", "poetry"]:
		if verse.has(flag) and verse[flag] != true:
			errors.append("%s: %s must be true when present." % [where, flag])
	var before: Variant = verse.get("before")
	if before != null:
		if not (before is Array and not (before as Array).is_empty()):
			errors.append("%s: before must be a non-empty array of headings." % where)
		else:
			for heading: Variant in before:
				if not (heading is Dictionary and heading.get("kind") is String and HEADING_KINDS.has(heading["kind"]) \
						and ContentChecks.is_non_empty_string(heading.get("text"))):
					errors.append("%s: heading %s must have a kind (%s) and text." % [where, ContentChecks.describe(heading), ", ".join(HEADING_KINDS)])
				else:
					_check_spans(heading.get("italic"), (heading["text"] as String).length(), where + " heading", errors)
	var notes: Variant = verse.get("notes")
	if notes != null:
		var valid: bool = notes is Array and not (notes as Array).is_empty()
		for note: Variant in (notes if notes is Array else []):
			valid = valid and note is Dictionary and note.get("parts") is Array and not (note["parts"] as Array).is_empty()
			if valid:
				for part: Variant in note["parts"]:
					valid = valid and part is Dictionary and part.get("kind") in ["text", "alternative"] \
						and ContentChecks.is_non_empty_string(part.get("text"))
		if not valid:
			errors.append("%s: notes must be source notes made of text and alternative parts." % where)


static func _check_spans(raw: Variant, length: int, where: String, errors: PackedStringArray) -> void:
	if raw == null:
		return
	if not raw is Array:
		errors.append("%s: italic must be an array of [start, length] spans." % where)
		return
	var end := 0
	for span: Variant in raw:
		var valid: bool = span is Array and (span as Array).size() == 2 and ContentChecks.is_integer(span[0]) \
			and ContentChecks.is_integer(span[1]) and int(span[0]) >= end and int(span[1]) > 0 and int(span[0]) + int(span[1]) <= length
		if not valid:
			errors.append("%s: italic span %s is outside the text or out of order." % [where, ContentChecks.describe(span)])
			return
		end = int(span[0]) + int(span[1])


func _check_counts(raw: Variant, errors: PackedStringArray) -> void:
	var actual := {"books": books.size(), "chapters": 0, "verses": 0, "omitted_verses": 0}
	for book in books:
		actual["chapters"] += book.chapter_count()
		for chapter: Array in book.chapters:
			actual["verses"] += chapter.size()
			for verse: Dictionary in chapter:
				actual["omitted_verses"] += 1 if verse.get("omitted") == true else 0
	if not raw is Dictionary:
		errors.append("counts must be an object.")
		return
	for key: String in actual:
		if not (ContentChecks.is_integer(raw.get(key)) and int(raw[key]) == actual[key]):
			errors.append("counts.%s is %s, but the dataset holds %d: something is missing or extra." % [
				key, ContentChecks.describe(raw.get(key)), actual[key]])
	counts = actual


# --- Queries -----------------------------------------------------------------------

func book(key: String) -> Book:
	return _by_key.get(key)


func total_verses() -> int:
	return counts.get("verses", 0)


## Books of one testament ("old" or "new"), in canonical order.
func books_of(testament: String) -> Array[Book]:
	var found: Array[Book] = []
	for candidate in books:
		if candidate.testament == testament:
			found.append(candidate)
	return found


## The verse Dictionary, or {} when the edition has no such verse.
func verse(key: String, chapter: int, number: int) -> Dictionary:
	var holder := book(key)
	if holder == null or number < 1 or number > holder.verse_count(chapter):
		return {}
	return holder.chapters[chapter - 1][number - 1]


## Resolves a canonical reference. Never fails silently: an invalid one comes back
## with `problem` saying why.
func resolve(reference: Variant) -> Passage:
	var passage := Passage.new()
	if not (reference is String or reference is StringName):
		passage.problem = "%s is not a Scripture reference." % ContentChecks.describe(reference)
		return passage
	var text := String(reference)
	var found := _reference_pattern.search(text)
	if found == null:
		passage.problem = "\"%s\" is not a canonical reference (asv_{book}_{chapter}_{verse} or asv_{book}_{chapter}_{first}-{last})." % text
		return passage
	var holder := book(found.get_string(1))
	if holder == null:
		passage.problem = "\"%s\" names no book of this edition (book keys such as matthew, 1kings)." % text
		return passage
	var chapter := found.get_string(2).to_int()
	var first := found.get_string(3).to_int()
	var last := found.get_string(4).to_int() if not found.get_string(4).is_empty() else first
	if last < first:
		passage.problem = "\"%s\" is a reversed range." % text
		return passage
	if make_id(holder.key, chapter, first, last) != StringName(text):
		passage.problem = "\"%s\" is not written canonically (no leading zeros; a range runs forward over more than one verse)." % text
		return passage
	if chapter < 1 or chapter > holder.chapter_count():
		passage.problem = "\"%s\": %s has %d chapters." % [text, holder.name, holder.chapter_count()]
		return passage
	var count := holder.verse_count(chapter)
	if first < 1 or last > count:
		passage.problem = "\"%s\": %s %d has %d verses (a range stays within one chapter)." % [text, holder.chapter_label, chapter, count]
		return passage
	passage.book = holder
	passage.chapter = chapter
	passage.first = first
	passage.last = last
	return passage


## The passage of one chapter's verses `first`..`last` (clamped to the chapter), or
## an invalid passage for a chapter the edition does not have.
func passage(key: String, chapter: int, first: int, last := -1) -> Passage:
	var holder := book(key)
	var count := holder.verse_count(chapter) if holder else 0
	if count == 0:
		var missing := Passage.new()
		missing.problem = "%s %d is not in this edition." % [key, chapter]
		return missing
	var low := clampi(first, 1, count)
	var high := clampi(last if last >= 0 else first, 1, count)
	return resolve(make_id(key, chapter, mini(low, high), maxi(low, high)))


## "Matthew 2", "Psalm 23".
func chapter_label(key: String, chapter: int) -> String:
	var holder := book(key)
	return "%s %d" % [holder.chapter_label, chapter] if holder else ""


## The chapter after (or before) this one, crossing into the next (previous) book,
## as [book key, chapter], or [] at the end (start) of the Bible.
func adjacent_chapter(key: String, chapter: int, step: int) -> Array:
	var holder := book(key)
	if holder == null:
		return []
	var target := chapter + step
	if target >= 1 and target <= holder.chapter_count():
		return [key, target]
	var neighbour := holder.index + step
	if neighbour < 0 or neighbour >= books.size():
		return []
	var other := books[neighbour]
	return [other.key, 1 if step > 0 else other.chapter_count()]


## The edition's notes on a verse as reading text: the note's words, with the wording
## it gives as an alternative in quotation marks.
static func note_text(verse_data: Dictionary) -> String:
	var notes: PackedStringArray = []
	for note: Dictionary in verse_data.get("notes", []):
		var parts: PackedStringArray = []
		for part: Dictionary in note["parts"]:
			parts.append("“%s”" % part["text"] if part["kind"] == "alternative" else part["text"])
		notes.append(" ".join(parts))
	return " ".join(notes)


## The canonical reference for verses `first`..`last` of a chapter (one verse when
## they are equal or `last` is omitted).
static func make_id(key: String, chapter: int, first: int, last := -1) -> StringName:
	if last < 0 or last == first:
		return StringName("%s_%s_%d_%d" % [PREFIX, key, chapter, first])
	return StringName("%s_%s_%d_%d-%d" % [PREFIX, key, chapter, first, last])


## True for anything written as a Scripture reference (it may still be invalid).
static func is_reference(value: Variant) -> bool:
	return (value is String or value is StringName) and String(value).begins_with(PREFIX + "_")


## True when the text has the shape of a canonical reference (format only).
static func has_reference_form(value: Variant) -> bool:
	return (value is String or value is StringName) and _reference_pattern.search(String(value)) != null
