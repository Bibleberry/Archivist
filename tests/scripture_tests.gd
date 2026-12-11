class_name ScriptureTests
extends RefCounted
## Build 007 (the Scriptures): the imported ASV 1901 dataset and its references, the
## Bible as an office resource (free reading, navigation, reading position), Scripture
## passages as evidence (selection, collecting, overlap and isolation between
## inquiries, mixed evidence in validation), save version 5 and the migration of
## every older save, and the demonstration inquiry that needs a passage, a history
## page and a map place. Office checks use real clicks and synthetic touch, at the
## base size and in phone landscape.

const BIBLE := &"book_asv_1901"
const HANDBOOK := &"book_demo_herodian_handbook"
const ARTHUR := &"case_demo_road_from_egypt"
const ARTHUR_VISITOR := &"char_demo_arthur_penrose"
const EDITH := &"case_demo_kells_crossing"
const HENRY := &"case_demo_honest_measure"
const P_DIVISION := &"page_demo_herods_division"
const P_ANTIPAS := &"page_demo_herods_antipas"
const P_HEROD := &"page_demo_herods_herod_the_great"
const P_SPRING := &"page_demo_daybook_spring_rains"
const P_FIRST_DAY := &"page_demo_survey_first_day"
const PALESTINE := &"map_demo_herodian_palestine"
const VALLEY := &"map_demo_valley"
const NAZARETH := &"loc_demo_nazareth"
const JERUSALEM := &"loc_demo_jerusalem"
const FORD := &"loc_demo_north_ford"
const MT_2_22_23 := &"asv_matthew_2_22-23"
const MT_2_22 := &"asv_matthew_2_22"
const MT_2_23 := &"asv_matthew_2_23"
const LK_2_39 := &"asv_luke_2_39"
const BUILD006 := "res://tests/fixtures/save_build006_open_inquiry.json"
const OLDER_SAVES: PackedStringArray = [
	"res://tests/fixtures/save_build003_in_progress.json",
	"res://tests/fixtures/save_build004_two_open.json",
	"res://tests/fixtures/save_build005_door_and_open.json",
	"res://tests/fixtures/save_build006_open_inquiry.json",
]
const PHONE_LANDSCAPE := Vector2i(800, 360)

var t
var _library: LibraryLoader.Result
var _corpus: ScriptureCorpus


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(t.LIBRARY)
	_corpus = _library.scripture()
	t._check(_corpus != null and _corpus.is_ok(), "the demo library has the Bible and its dataset loads")
	if _corpus == null:
		return
	_test_counts_and_boundaries()
	_test_exact_text()
	_test_references()
	_test_dataset_anomalies_are_refused()
	_test_library_and_case_checks()
	_test_mixed_evidence_validation()
	_test_collecting_rules()
	_test_overlap_and_isolation()
	_test_save_version5()
	_test_migrations_give_the_bible()
	_test_demo_inquiry_reachable_and_resolved_once()
	await _test_free_reading(t.BASE_SIZE)
	await _test_free_reading(PHONE_LANDSCAPE)
	for size: Vector2i in [t.BASE_SIZE, PHONE_LANDSCAPE]:
		await _test_selection_and_switching(size)
	await _test_notebook_and_consultation()
	await _test_position_and_findings_survive_restart()
	await _test_build006_save_in_office()


# --- The dataset --------------------------------------------------------------------

func _test_counts_and_boundaries() -> void:
	t._check(_corpus.books.size() == 66 and _corpus.counts.get("chapters") == 1189 and _corpus.total_verses() == 31102
		and _corpus.counts.get("omitted_verses") == 16, "66 books, 1,189 chapters and 31,102 verses, 16 of them omitted by the edition")
	var keys: PackedStringArray = []
	var chapters := 0
	var verses := 0
	for book in _corpus.books:
		keys.append(book.key)
		chapters += book.chapter_count()
		for chapter in range(1, book.chapter_count() + 1):
			verses += book.verse_count(chapter)
	t._check(keys == ScriptureCorpus.BOOK_KEYS and chapters == 1189 and verses == 31102,
		"the books are in canonical order under the documented keys, and the counts are what is there")
	t._check(_corpus.books_of("old").size() == 39 and _corpus.books_of("new").size() == 27
		and _corpus.books_of("new")[0].key == "matthew", "39 Old Testament books, then 27 New Testament books from Matthew")
	var expected_chapters := {"genesis": 50, "psalms": 150, "malachi": 4, "matthew": 28, "obadiah": 1, "3john": 1, "revelation": 22}
	for key: String in expected_chapters:
		t._check(_corpus.book(key).chapter_count() == expected_chapters[key], "%s has %d chapters" % [key, expected_chapters[key]])
	var expected_verses := {["genesis", 1]: 31, ["psalms", 119]: 176, ["psalms", 117]: 2, ["matthew", 2]: 23,
		["3john", 1]: 14, ["revelation", 22]: 21, ["malachi", 4]: 6}
	for at: Array in expected_verses:
		t._check(_corpus.book(at[0]).verse_count(at[1]) == expected_verses[at], "%s %d has %d verses" % [at[0], at[1], expected_verses[at]])
	t._check(_corpus.adjacent_chapter("malachi", 4, 1) == ["matthew", 1] and _corpus.adjacent_chapter("matthew", 1, -1) == ["malachi", 4]
		and _corpus.adjacent_chapter("genesis", 1, -1).is_empty() and _corpus.adjacent_chapter("revelation", 22, 1).is_empty()
		and _corpus.adjacent_chapter("psalms", 150, 1) == ["proverbs", 1], "chapters run on across books and the Testaments, and stop at both ends")


func _test_exact_text() -> void:
	var anchors := {
		["genesis", 1, 1]: "In the beginning God created the heavens and the earth.",
		["john", 11, 35]: "Jesus wept.",
		["matthew", 2, 23]: "and came and dwelt in a city called Nazareth; that it might be fulfilled which was spoken through the prophets, that he should be called a Nazarene.",
		["luke", 2, 39]: "And when they had accomplished all things that were according to the law of the Lord, they returned into Galilee, to their own city Nazareth.",
		["revelation", 22, 21]: "The grace of the Lord Jesus be with the saints. Amen.",
		["psalms", 3, 8]: "Salvation belongeth unto Jehovah:\nThy blessing be upon thy people. [Selah",
	}
	for at: Array in anchors:
		t._check(_corpus.verse(at[0], at[1], at[2]).get("text") == anchors[at], "%s %d:%d is word for word the edition's text" % at)
	var mt_2_22 := _corpus.verse("matthew", 2, 22)
	var text: String = mt_2_22.get("text", "")
	t._check(text.begins_with("But when he heard that Archelaus was reigning over Judæa in the room of his father Herod")
		and text.ends_with("he withdrew into the parts of Galilee,"), "Matthew 2:22 keeps its spelling (Judæa) and ends where the verse ends")
	var spans: Array = mt_2_22.get("italic", [])
	t._check(spans.size() == 1 and text.substr(spans[0][0], spans[0][1]) == "of God", "the words the edition supplies are kept as italic spans, apart from the text")
	var psalm := _corpus.verse("psalms", 23, 1)
	t._check(psalm.get("text") == "Jehovah is my shepherd; I shall not want." and psalm.get("before") == [{"kind": "title", "text": "A Psalm of David."}],
		"a Psalm's title is a heading before verse 1, not part of the verse")
	t._check(_corpus.verse("psalms", 1, 1).get("before") == [{"kind": "division", "text": "BOOK I"}]
		and _corpus.verse("psalms", 119, 1).get("before", [{}])[0].get("kind") == "section", "the Psalms' book divisions and Hebrew letters are headings")
	t._check((_corpus.verse("habakkuk", 3, 19).get("text", "") as String).ends_with("\nFor the Chief Musician, on my stringed instruments."),
		"Habakkuk's closing direction, inside verse 19 in the source, stays in that verse")
	var omitted := _corpus.verse("matthew", 17, 21)
	t._check(omitted.get("omitted") == true and omitted.get("text") == "" and ScriptureCorpus.note_text(omitted).begins_with("Many authorities, some ancient, insert v. 21."),
		"a verse the edition omits keeps its number, has no text, and carries the edition's note")
	var omissions := 0
	for book in _corpus.books:
		for chapter: Array in book.chapters:
			for verse: Dictionary in chapter:
				if verse.get("omitted", false):
					omissions += 1
	t._check(omissions == 16, "exactly the 16 verses the edition omits are marked as omitted")


func _test_references() -> void:
	var good := _corpus.resolve(MT_2_22_23)
	t._check(good.is_valid() and good.label() == "Matthew 2:22–23" and good.verse_ids() == [MT_2_22, MT_2_23]
		and good.chapter_id() == &"asv_matthew_2_1-23", "a range resolves to its verses, its chapter and a readable label")
	t._check(_corpus.resolve(&"asv_psalms_23_1").label() == "Psalm 23:1" and _corpus.resolve(&"asv_3john_1_14").is_valid()
		and _corpus.resolve(&"asv_songofsolomon_8_14").is_valid(), "references read as people write them; the last verses of books resolve")
	var bad := {
		"Matthew 2:22": "not a canonical reference", "asv_matthew_2": "not a canonical reference",
		"asv_matthew_2_23-22": "reversed range", "asv_matthew_02_22": "not written canonically",
		"asv_matthew_2_22-22": "not written canonically", "asv_matthew_2_24": "has 23 verses",
		"asv_matthew_29_1": "has 28 chapters", "asv_matthew_0_1": "has 28 chapters", "asv_matthew_2_0": "has 23 verses",
		"asv_mathew_2_22": "names no book", "asv_matthew_2_23-3_1": "not a canonical reference", "kjv_matthew_2_22": "not a canonical reference",
	}
	for reference: String in bad:
		var passage := _corpus.resolve(reference)
		t._check(not passage.is_valid() and passage.problem.contains(bad[reference]), "%s is refused: %s" % [reference, passage.problem])
	t._check(not _corpus.resolve(42).is_valid() and not _corpus.resolve(null).is_valid(), "values that are not text are refused")
	t._check(ScriptureCorpus.make_id("matthew", 2, 22) == MT_2_22 and ScriptureCorpus.make_id("matthew", 2, 22, 22) == MT_2_22
		and ScriptureCorpus.make_id("matthew", 2, 22, 23) == MT_2_22_23, "canonical IDs are written one way only")
	var cover := _corpus.resolve(&"asv_matthew_2_19-23")
	t._check(cover.covers(good) and not good.covers(cover) and not good.covers(_corpus.resolve(LK_2_39)), "a broader passage covers a narrower one")


func _test_dataset_anomalies_are_refused() -> void:
	var original: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content/scripture/asv_1901.json"))
	t._check(original is Dictionary and ScriptureCorpus.parse_dictionary(original, "copy.json").is_ok(), "an unchanged copy of the dataset is accepted")
	if not original is Dictionary:
		return
	var matthew_2 := func(d: Dictionary) -> Array: return d["books"][39]["chapters"][1]
	var cases := {
		"a missing verse": [func(d: Dictionary) -> void: matthew_2.call(d).remove_at(21), "verse number"],
		"a renumbered verse": [func(d: Dictionary) -> void: matthew_2.call(d)[21]["v"] = 99, "verse number 99"],
		"an empty verse that is not marked omitted": [func(d: Dictionary) -> void: matthew_2.call(d)[21]["text"] = "", "has no text and is not marked"],
		"an omitted verse with text": [func(d: Dictionary) -> void: d["books"][39]["chapters"][16][20]["text"] = "Invented.", "empty text and the edition's note"],
		"an italic span past the text": [func(d: Dictionary) -> void: matthew_2.call(d)[21]["italic"] = [[300, 9]], "italic"],
		"a missing book": [func(d: Dictionary) -> void: (d["books"] as Array).remove_at(64), "66 books"],
		"books out of order": [func(d: Dictionary) -> void:
			var swap: Variant = d["books"][39]
			d["books"][39] = d["books"][40]
			d["books"][40] = swap, "matthew"],
		"a wrong total": [func(d: Dictionary) -> void: d["counts"]["verses"] = 31173, "31173"],
		"another translation": [func(d: Dictionary) -> void: d["translation"] = "KJV", "translation must be"],
		"no record of rights": [func(d: Dictionary) -> void: d["source"].erase("rights"), "rights"],
		"an unknown verse field": [func(d: Dictionary) -> void: matthew_2.call(d)[21]["strongs"] = ["G2532"], "strongs"],
		"a heading without a kind": [func(d: Dictionary) -> void: d["books"][18]["chapters"][22][0]["before"] = [{"text": "A Psalm"}], "heading"],
	}
	for label: String in cases:
		var copy: Dictionary = original.duplicate(true)
		(cases[label][0] as Callable).call(copy)
		var parsed := ScriptureCorpus.parse_dictionary(copy, "copy.json")
		t._check(not parsed.is_ok() and t._any_contains(parsed.errors, cases[label][1]),
			"a dataset with %s is refused (%s)" % [label, "; ".join(parsed.errors.slice(0, 2))])
	var volume := BookLoader.parse_dictionary({"schema_version": 1, "id": "book_x", "type": "scripture_volume", "title": "X",
		"edition": "res://tests/fixtures/missing_edition.json"}, "volume.json")
	t._check(not volume.is_ok() and volume.book == null, "a Bible whose dataset cannot be read is not loaded, never shown empty")


# --- Content checks ----------------------------------------------------------------------

func _test_library_and_case_checks() -> void:
	t._check(_library.is_ok() and _library.scripture_volume_id == BIBLE and _library.book(BIBLE).is_scripture()
		and _library.book(BIBLE).unlocked_by_default and _library.book(BIBLE).storage == BookData.STORAGE_BOOKSHELF,
		"the Bible is one book of the library, available from the start, kept on the bookshelf")
	t._check(_library.evidence_resource(MT_2_22_23) == BIBLE and _library.evidence_resource(P_DIVISION) == HANDBOOK
		and _library.evidence_resource(&"asv_matthew_2_24") == &"", "evidence is indexed to the resource that holds it")
	var broken := LibraryLoader.load_file("res://tests/fixtures/library_scripture_broken.json")
	for expected: String in [
		"already has a Bible", "includes Matthew 17:21, which this edition omits", "\"asv_matthew_2_24\": Matthew 2 has 23 verses",
		"\"asv_matthew_2_23-22\" is a reversed range", "linked_scripture \"asv_matthew_29_1\": Matthew has 28 chapters",
	]:
		t._check(t._any_contains(broken.errors, expected), "content check reported: %s" % expected)
	t._check(broken.inquiry(&"case_test_bad_scripture") == null and broken.scripture_volume_id == BIBLE,
		"a case requiring Scripture the edition cannot show is not loaded; the first Bible still is")
	var without := LibraryLoader.load_file("res://tests/fixtures/library_no_bible.json")
	t._check(t._any_contains(without.errors, "this library has no Bible") and without.inquiry(ARTHUR) == null,
		"a case requiring Scripture in a library without a Bible is reported and not loaded")
	t._check(ProgressionCheck.run(_library).is_empty(), "every book, map, case and event of the demo content can be reached")


func _test_mixed_evidence_validation() -> void:
	var inquiry := _library.inquiry(ARTHUR)
	t._check(inquiry != null and inquiry.validation_type == "evidence_and_location" and inquiry.solutions.size() >= 2,
		"the demo inquiry keeps the evidence_and_location validator, with more than one accepted answer")
	if inquiry == null:
		return
	var available := {}
	for resource_id in _library.default_resources():
		available[resource_id] = true
	var facts := ProgressState.new()
	for chapter: StringName in [&"asv_matthew_1_1-25", &"asv_matthew_2_1-23", &"asv_luke_2_1-52", &"asv_genesis_1_1-31"]:
		facts.encountered_scripture[chapter] = true
	for page_id: StringName in [P_DIVISION, P_ANTIPAS, P_HEROD]:
		facts.encountered_evidence[page_id] = true
	var nazareth := {"map_id": PALESTINE, "pin_id": NAZARETH}
	var verdict := func(evidence: Array, place := nazareth, with := available, known := facts) -> InquiryValidator.Verdict:
		return InquiryValidator.evaluate(inquiry, evidence, place, _library, with, known)
	var resolved := {
		"the passage, the history page and the place": [MT_2_22_23, P_DIVISION],
		"a broader passage": [&"asv_matthew_2_19-23", P_DIVISION],
		"the verses as two passages together": [MT_2_22, MT_2_23, P_DIVISION],
		"Matthew with Luke, and the page on Antipas": [MT_2_22, LK_2_39, P_ANTIPAS],
		"the right findings with extra valid evidence": [MT_2_22_23, P_DIVISION, P_HEROD, &"asv_genesis_1_1"],
	}
	for label: String in resolved:
		t._check((verdict.call(resolved[label]) as InquiryValidator.Verdict).is_resolved(), "resolves with %s" % label)
	var incorrect := {
		"too narrow a passage": [MT_2_22, P_DIVISION],
		"Scripture alone": [MT_2_22_23],
		"the history page alone": [P_DIVISION],
		"the wrong chapter": [&"asv_matthew_1_22-23", P_DIVISION],
	}
	for label: String in incorrect:
		t._check((verdict.call(incorrect[label]) as InquiryValidator.Verdict).outcome == InquiryValidator.Outcome.INCORRECT,
			"%s is incorrect, not rejected" % label)
	t._check((verdict.call([MT_2_22_23, P_DIVISION], {"map_id": PALESTINE, "pin_id": JERUSALEM}) as InquiryValidator.Verdict).outcome
		== InquiryValidator.Outcome.INCORRECT, "the right evidence with the wrong place is incorrect")
	var rejected := {
		"a reversed range": [[&"asv_matthew_2_23-22", P_DIVISION], "reversed range"],
		"a verse the chapter does not have": [[&"asv_matthew_2_24", P_DIVISION], "has 23 verses"],
		"a range across chapters": [[&"asv_matthew_2_23-3_1", P_DIVISION], "not a canonical reference"],
		"a non-canonical spelling": [[&"asv_matthew_02_22", MT_2_22_23, P_DIVISION], "not written canonically"],
	}
	for label: String in rejected:
		var result: InquiryValidator.Verdict = verdict.call(rejected[label][0])
		t._check(result.outcome == InquiryValidator.Outcome.REJECTED and t._any_contains(result.problems, rejected[label][1]),
			"%s is rejected even beside the right evidence (%s)" % [label, "; ".join(result.problems)])
	var no_bible := available.duplicate()
	no_bible.erase(BIBLE)
	t._check((verdict.call([MT_2_22_23, P_DIVISION], nazareth, no_bible) as InquiryValidator.Verdict).problems.has(
		"evidence \"%s\" is in %s, which is not accessible." % [MT_2_22_23, BIBLE]), "a passage from a Bible that is not accessible is rejected")
	var unread := ProgressState.new()
	unread.encountered_evidence[P_DIVISION] = true
	var never_read: InquiryValidator.Verdict = verdict.call([MT_2_22_23, P_DIVISION], nazareth, available, unread)
	t._check(never_read.outcome == InquiryValidator.Outcome.REJECTED and t._any_contains(never_read.problems, "Matthew 2, which was never read"),
		"a passage from a chapter the player never opened is rejected")


# --- Session rules -----------------------------------------------------------------------

func _test_collecting_rules() -> void:
	var session := _arthur_open()
	var changes: Array[int] = [0]
	session.changed.connect(func() -> void: changes[0] += 1)
	t._check(session.is_available(BIBLE) and not session.has_read_chapter(_corpus.resolve(MT_2_22)) and not session.can_collect(ARTHUR, MT_2_22_23),
		"nothing from a chapter that has not been opened can be collected")
	t._check(session.record_scripture_viewed(BIBLE, MT_2_22) and session.progress.encountered_scripture.keys() == [&"asv_matthew_2_1-23"]
		and session.workspace.page_for(BIBLE) == MT_2_22 and session.progress.encountered_resources.has(BIBLE) and session.findings(ARTHUR).evidence.is_empty(),
		"opening a chapter reads all of it and keeps the place; reading collects nothing")
	t._check(not session.record_scripture_viewed(BIBLE, MT_2_22_23) and not session.record_scripture_viewed(BIBLE, &"asv_matthew_2_24")
		and not session.record_scripture_viewed(HANDBOOK, MT_2_22), "a reading position is one verse of the Bible")
	for reference: StringName in [MT_2_22_23, MT_2_22, &"asv_matthew_2_1-23"]:
		t._check(session.can_collect(ARTHUR, reference), "%s can be collected once its chapter is open" % reference)
	for reference: StringName in [&"asv_matthew_2_23-22", &"asv_matthew_2_22-22", &"asv_matthew_2_24", &"asv_matthew_3_1", &"asv_matthew_2_22-3_1"]:
		t._check(not session.can_collect(ARTHUR, reference), "%s cannot be collected" % reference)
	t._check(not session.can_collect(HENRY, MT_2_22), "nothing can be collected for an inquiry that is not open")
	var before := changes[0]
	t._check(session.collect_evidence(ARTHUR, MT_2_22_23) and changes[0] == before + 1 and not session.collect_evidence(ARTHUR, MT_2_22_23)
		and session.findings(ARTHUR).evidence == [MT_2_22_23], "a passage is collected once")
	t._check(session.collected_passages(ARTHUR).size() == 1 and session.collected_passages(ARTHUR)[0].label() == "Matthew 2:22–23",
		"the inquiry's passages read back as references")
	t._check(session.release_evidence(ARTHUR, MT_2_22_23) and session.findings(ARTHUR).evidence.is_empty()
		and not session.release_evidence(ARTHUR, MT_2_22_23), "a passage can be removed, once")
	t._check(session.progress.encountered_scripture.has(&"asv_matthew_2_1-23"), "removing a passage does not forget the chapter was read")


func _test_overlap_and_isolation() -> void:
	var session := _arthur_open()
	t.take_on(session, EDITH)
	session.record_scripture_viewed(BIBLE, MT_2_22)
	session.record_scripture_viewed(BIBLE, LK_2_39)
	t._check(session.collect_evidence(ARTHUR, MT_2_22_23) and session.collect_evidence(ARTHUR, MT_2_22) and session.collect_evidence(ARTHUR, &"asv_matthew_2_1-23"),
		"overlapping passages are separate findings")
	t._check(session.collect_evidence(EDITH, MT_2_22) and session.findings(EDITH).evidence == [MT_2_22]
		and session.findings(ARTHUR).evidence == [MT_2_22_23, MT_2_22, &"asv_matthew_2_1-23"], "each inquiry keeps its own passages")
	t._check(session.release_evidence(EDITH, MT_2_22) and session.findings(ARTHUR).evidence.has(MT_2_22),
		"removing a passage from one inquiry leaves the other's alone")
	t._check(session.select_case(EDITH) and session.findings(ARTHUR).evidence.size() == 3, "switching inquiries moves nothing")


# --- Saves -------------------------------------------------------------------------------

func _test_save_version5() -> void:
	var session := _arthur_open()
	session.record_scripture_viewed(BIBLE, &"asv_psalms_23_1")
	session.record_scripture_viewed(BIBLE, MT_2_22)
	session.collect_evidence(ARTHUR, MT_2_22_23)
	session.collect_evidence(ARTHUR, &"asv_psalms_23_1-3")
	var encoded := SaveCodec.encode(session)
	t._check(encoded["save_version"] == SaveCodec.SAVE_VERSION and encoded["progress"]["encountered_scripture"] == ["asv_matthew_2_1-23", "asv_psalms_23_1-6"]
		and encoded["workspace"]["reading_positions"][String(BIBLE)] == String(MT_2_22), "the save records the chapters read, in a stable order, and the Bible's place")
	var text := JSON.stringify(encoded)
	t._check(JSON.stringify(SaveCodec.encode(session)) == text, "encoding is deterministic")
	var decoded := SaveCodec.decode(JSON.parse_string(text), _library)
	t._check(decoded.is_ok(), "a version 5 save decodes: %s" % "; ".join(decoded.errors))
	if decoded.is_ok():
		var restored := GameSession.new(_library, decoded.progress, decoded.workspace)
		t._check(restored.findings(ARTHUR).evidence == [MT_2_22_23, &"asv_psalms_23_1-3"] and restored.workspace.page_for(BIBLE) == MT_2_22
			and restored.has_read_chapter(_corpus.resolve(&"asv_psalms_23_4")), "passages, chapters read and the reading place come back")
		t._check(JSON.stringify(SaveCodec.encode(restored)) == text, "a decoded save re-encodes identically")
	var cases := {
		"chapters read that are not a list": [func(d: Dictionary) -> void: d["progress"]["encountered_scripture"] = "asv_matthew_2_1-23", "must be an array"],
		"a chapter read written as one verse": [func(d: Dictionary) -> void: d["progress"]["encountered_scripture"].append("asv_luke_2_39"), "not a whole chapter"],
		"a chapter read cut short": [func(d: Dictionary) -> void: d["progress"]["encountered_scripture"].append("asv_luke_2_1-40"), "not a whole chapter"],
		"a chapter of an unknown book": [func(d: Dictionary) -> void: d["progress"]["encountered_scripture"].append("asv_tobit_1_1-22"), "not a whole chapter"],
		"a chapter read twice": [func(d: Dictionary) -> void: d["progress"]["encountered_scripture"].append("asv_psalms_23_1-6"), "listed twice"],
		"chapters read in a Bible that is not available": [func(d: Dictionary) -> void: d["progress"]["available_resources"].erase(String(BIBLE)), "not available"],
		"a passage from a chapter never read": [func(d: Dictionary) -> void:
			d["workspace"]["findings"][String(ARTHUR)]["evidence"].append("asv_luke_2_39"), "never read"],
		"a reversed passage": [func(d: Dictionary) -> void:
			d["workspace"]["findings"][String(ARTHUR)]["evidence"].append("asv_matthew_2_23-22"), "not a passage of this archive's Bible"],
		"a passage spelt another way": [func(d: Dictionary) -> void:
			d["workspace"]["findings"][String(ARTHUR)]["evidence"].append("asv_matthew_2_22-22"), "not a passage of this archive's Bible"],
		"a passage listed twice": [func(d: Dictionary) -> void:
			d["workspace"]["findings"][String(ARTHUR)]["evidence"].append(String(MT_2_22_23)), "twice"],
		"a reading place that is a range": [func(d: Dictionary) -> void: d["workspace"]["reading_positions"][String(BIBLE)] = String(MT_2_22_23), "not a verse"],
		"a reading place that is a page": [func(d: Dictionary) -> void: d["workspace"]["reading_positions"][String(BIBLE)] = String(P_DIVISION), "not a verse"],
	}
	for label: String in cases:
		var mutated: Dictionary = JSON.parse_string(text)
		(cases[label][0] as Callable).call(mutated)
		var result := SaveCodec.decode(mutated, _library)
		t._check(result.status == SaveCodec.Status.INVALID and t._any_contains(result.errors, cases[label][1]) and result.progress == null,
			"a save with %s is refused (%s)" % [label, "; ".join(result.errors)])


func _test_migrations_give_the_bible() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(BUILD006))
	t._check(raw is Dictionary and raw["save_version"] == 4 and raw["content_version"] == "demo-4" and not raw["progress"].has("encountered_scripture"),
		"save_build006_open_inquiry.json is a real Build 006 save, written by the Build 006 encoder")
	if not raw is Dictionary:
		return
	var original := JSON.stringify(raw)
	var migrated := SaveCodec.migrate_v4(raw)
	t._check(JSON.stringify(raw) == original and JSON.stringify(SaveCodec.migrate_v4(raw)) == JSON.stringify(migrated)
		and migrated["save_version"] == 5 and migrated["progress"]["encountered_scripture"] == []
		and migrated["workspace"] == raw["workspace"], "migration from version 4 is pure and deterministic, and invents no reading")
	for path in OLDER_SAVES:
		var decoded := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(path)), _library)
		t._check(decoded.is_ok() and decoded.migrated_from < 5, "%s migrates to version 5: %s" % [path.get_file(), "; ".join(decoded.errors)])
		if not decoded.is_ok():
			continue
		var session := GameSession.new(_library, decoded.progress, decoded.workspace)
		t._check(session.is_available(BIBLE) and session.is_available(HANDBOOK) and session.is_available(PALESTINE)
			and session.home_storage(BIBLE) == BookData.STORAGE_BOOKSHELF and not session.is_on_desk(BIBLE),
			"%s: the Bible, handbook and new map are in the office, the Bible on its shelf" % path.get_file())
		t._check(session.progress.encountered_scripture.is_empty() and not session.progress.encountered_resources.has(BIBLE)
			and session.workspace.page_for(BIBLE) == &"", "%s: nothing in the Bible counts as read, and it has no place yet" % path.get_file())
	var build006 := SaveCodec.decode(raw, _library)
	if build006.is_ok():
		var session := GameSession.new(_library, build006.progress, build006.workspace)
		t._check(build006.migrated_from == 4 and session.is_open(EDITH) and session.findings(EDITH).evidence == [P_SPRING, P_FIRST_DAY]
			and session.findings(EDITH).pin_id == FORD and session.progress.day == 2 and session.is_on_desk(&"book_demo_market_daybook")
			and session.workspace.open_view == WorkspaceState.VIEW_BOOK and session.workspace.open_view_from == WorkspaceState.VIEW_SHELF
			and not session.started_with_changes(), "Build 006: the inquiry, findings, desk and open view are kept; loading changes nothing")
		t._check(not session.can_collect(EDITH, MT_2_22) and not session.can_collect(EDITH, &"asv_genesis_1_1"),
			"Build 006: no passage can be collected until its chapter is opened")


func _test_demo_inquiry_reachable_and_resolved_once() -> void:
	var session := GameSession.new(_library)
	for day in [1, 2, 3]:
		session.advance_day(day)
	t._check(session.progress.day == 4 and session.expected_arrivals().has(ARTHUR) and not session.is_resolved(EDITH) and not session.is_resolved(HENRY),
		"the Bible inquiry's visitor comes on day 4 whether or not the other inquiries are solved")
	t.take_on(session, ARTHUR)
	session.record_scripture_viewed(BIBLE, MT_2_22)
	session.record_page_viewed(HANDBOOK, P_DIVISION)
	session.inspect_pin(PALESTINE, NAZARETH)
	session.collect_evidence(ARTHUR, MT_2_22)
	session.collect_evidence(ARTHUR, P_DIVISION)
	session.propose_location(ARTHUR, PALESTINE, NAZARETH)
	var wrong: GameSession.Submission = t.present(session, ARTHUR)
	t._check(wrong.outcome == GameSession.SubmitOutcome.INCORRECT and session.is_open(ARTHUR) and session.findings(ARTHUR).evidence == [MT_2_22, P_DIVISION],
		"half the passage is not enough; the findings stay as they were")
	session.dismiss_visitor(ARTHUR)
	session.collect_evidence(ARTHUR, MT_2_23)
	var right: GameSession.Submission = t.present(session, ARTHUR)
	t._check(right.outcome == GameSession.SubmitOutcome.RESOLVED and session.is_resolved(ARTHUR) and session.progress.story_flags.get(&"demo_helped_arthur_penrose") == true,
		"the passage (as two verses), the division of the kingdom and Nazareth resolve the inquiry")
	var flags: Dictionary = session.progress.story_flags.duplicate()
	t._check(t.present(session, ARTHUR).outcome == GameSession.SubmitOutcome.NOT_OPEN and session.progress.story_flags == flags
		and not session.can_collect(ARTHUR, MT_2_22_23), "a resolved inquiry is resolved once; nothing more is collected for it")
	var case: CaseData = null
	for candidate: CaseData in _library.cases:
		if candidate.id == ARTHUR:
			case = candidate
	var told := " ".join([case.title, case.task_summary, case.doorway_dialogue, case.opening_dialogue, case.waiting_dialogue,
		case.failure_dialogue, " ".join(case.hints)]).to_lower()
	var given_away: Array[String] = []
	for word: String in ["nazareth", "archelaus", "antipas", "luke", "division", "2:2", "22", "23"]:
		if told.contains(word):
			given_away.append(word)
	t._check(given_away.is_empty(), "nothing the player is told before resolving names the place, the rulers or the verses: %s" % [given_away])


# --- The office: reading -------------------------------------------------------------------

## With no inquiry, the Bible is for reading: every way of getting about works and
## nothing can be selected or collected.
func _test_free_reading(window_size: Vector2i) -> void:
	var office: HistorianOffice = await t._new_office()
	t.root.size = window_size
	await t._frames(3)
	var reader := office.scripture_reader
	var screen := office.get_global_rect()
	t._check(office.session.open_case_ids().is_empty() and office.session.is_available(BIBLE), "a new game has the Bible and no inquiry at %s" % window_size)
	await t.take_out(office, BIBLE)
	await t.open_board(office, BIBLE)
	var cover := office.book_object_for(BIBLE)
	t._check(office.is_on_desk(BIBLE) and (cover.get_node("%TitleLabel") as Label).text == "HOLY\nBIBLE", "the Bible comes to the desk with its own cover at %s" % window_size)
	t._click(t._to_window(t._centre(cover)))
	await t._frames(3)
	t._check(reader.is_open() and not office.reader.is_open() and reader.chapter_title() == "Genesis 1" and reader.verse_count() == 31,
		"the Bible opens in its own reader, at the beginning, every verse of the chapter at %s" % window_size)
	t._check(office.session.progress.encountered_scripture.has(&"asv_genesis_1_1-31") and office.session.workspace.open_view == WorkspaceState.VIEW_BOOK,
		"opening it reads the chapter and is remembered as the open view at %s" % window_size)
	for control: Control in [reader.close_button(), reader.contents_button(), reader.next_button(), reader.previous_button(), reader.larger_button()]:
		t._check(t._inside(control.get_global_rect(), screen), "%s is on screen at %s" % [control.name if not control.name.is_empty() else control.text, window_size])
	t._check(not reader.is_selectable() and reader.inquiry_text().is_empty(), "with no inquiry, verses are not selectable and no inquiry is named")
	await _tap_verse(reader, 3)
	t._check(reader.selection_id() == &"" and not reader.is_collect_shown() and not office.session.workspace.has_findings(EDITH),
		"pressing a verse during free reading selects and collects nothing at %s" % window_size)
	t._check(reader.previous_button().disabled and reader.previous_button().text == "Beginning", "there is no chapter before Genesis 1")
	await t.click_visible(reader.next_button())
	await t._frames(2)
	t._check(reader.chapter_title() == "Genesis 2" and office.session.progress.encountered_scripture.has(&"asv_genesis_2_1-25")
		and office.session.workspace.page_for(BIBLE) == &"asv_genesis_2_1", "Next goes to Genesis 2, which is now read, and the place moves at %s" % window_size)
	# The picker: New Testament, Matthew, chapter 2, verse 22.
	await t.click_visible(reader.contents_button())
	t._check(reader.is_picker_open() and reader.picker_title().begins_with("Old Testament"), "Books & chapters opens on the Testament being read")
	await t.click_visible(reader.testament_button("new"))
	t._check(reader.picker_button("matthew") != null and reader.picker_button("genesis") == null, "the New Testament lists its own books")
	await t.click_visible(reader.picker_button("matthew"))
	t._check(reader.picker_button("chapter:28") != null and reader.picker_button("chapter:29") == null, "Matthew offers its 28 chapters")
	await t.click_visible(reader.picker_button("chapter:2"))
	t._check(reader.picker_button("verse:23") != null and reader.picker_button("verse:24") == null, "Matthew 2 offers its 23 verses")
	await t.click_visible(reader.picker_button("verse:22"))
	await t._frames(4)
	var row := reader.verse_row(22)
	t._check(not reader.is_picker_open() and reader.chapter_title() == "Matthew 2" and reader.position_id() == MT_2_22
		and row != null and t._inside(row.get_global_rect().grow(-2), reader.scroll_container().get_global_rect()),
		"choosing a verse opens its chapter with that verse in view at %s" % window_size)
	t._check(office.session.progress.encountered_scripture.has(&"asv_matthew_2_1-23") and office.session.workspace.page_for(BIBLE) == MT_2_22,
		"the chapter is read and the place is the verse chosen")
	# Previous chapter across the Testaments, by touch.
	reader.go_to("matthew", 1)
	await t._frames(2)
	t._touch(t._to_window(t._centre(reader.previous_button())), true)
	t._touch(t._to_window(t._centre(reader.previous_button())), false)
	await t._frames(2)
	t._check(reader.chapter_title() == "Malachi 4" and reader.next_button().text == "Matthew 1 →",
		"a touch on the previous chapter goes back from Matthew 1 to Malachi 4 at %s" % window_size)
	# Text size, Psalms, keyboard.
	var size_before := reader.font_size()
	await t.click_visible(reader.larger_button())
	t._check(reader.font_size() > size_before, "A+ makes the text larger")
	await t.click_visible(reader.smaller_button())
	t._check(reader.font_size() == size_before, "A− makes it smaller again")
	reader.go_to("psalms", 23)
	await t._frames(2)
	t._check(reader.chapter_title() == "Psalm 23" and reader.displayed_text().contains("A Psalm of David.")
		and reader.displayed_text().contains("Jehovah is my shepherd"), "a Psalm shows its title above verse 1")
	t._key(KEY_PAGEDOWN)
	await t._frames(2)
	t._check(reader.chapter_title() == "Psalm 24", "Page Down goes to the next chapter")
	reader.go_to("matthew", 17)
	await t._frames(2)
	t._check(reader.displayed_text().contains("Not in the text of this edition.") and reader.displayed_text().contains("But this kind goeth not out"),
		"an omitted verse shows its number and the edition's note, set apart from the text")
	await t.click_visible(reader.contents_button())
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(reader.is_open() and not reader.is_picker_open(), "Escape closes the picker first")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(not reader.is_open() and office.is_at_board() and office.session.workspace.open_view == WorkspaceState.VIEW_NONE
		and cover.has_focus(), "then Escape closes the Bible, back to the board with its cover focused")
	var place := office.session.workspace.page_for(BIBLE)
	t._check(_corpus.resolve(place).chapter_id() == &"asv_matthew_17_1-27", "the place kept is in the chapter last read")
	t._click(t._to_window(t._centre(cover)))
	await t._frames(3)
	t._check(reader.is_open() and reader.chapter_title() == "Matthew 17", "it reopens where it was left at %s" % window_size)
	reader.close()
	await t._frames(1)
	# From the shelf: back to the shelf.
	await t.click_visible(cover.put_away_button())
	await t.go_to(office, office.bookcase)
	t._click(t._to_window(t._centre(office.bookcase)))
	await t._frames(2)
	await t.click_visible(office.spine_for(BIBLE))
	await t._frames(2)
	t._check(reader.is_open() and office.session.workspace.open_view_from == WorkspaceState.VIEW_SHELF, "the Bible can be read at the shelf")
	await t.click_visible(reader.close_button())
	await t._frames(2)
	t._check(office.shelf_view.is_open() and not reader.is_open(), "and closing it goes back to the shelf at %s" % window_size)
	t.root.size = t.BASE_SIZE
	await t._free(office)


## Selecting verses (taps, clicks, touch), collecting for the inquiry research goes
## to, switching inquiries inside the Bible, in both Testaments.
func _test_selection_and_switching(window_size: Vector2i) -> void:
	var session := _arthur_open()
	t.take_on(session, EDITH)
	session.select_case(ARTHUR)
	var path: String = t.save_slot("scripture_select_%d" % window_size.x)
	_write(path, session)
	var office: HistorianOffice = await t._new_office(path)
	t.root.size = window_size
	await t._frames(3)
	var reader := office.scripture_reader
	var live := office.session
	t._check(office.save_notice_text().is_empty() and live.is_open(ARTHUR) and live.is_open(EDITH) and live.active_case_id() == ARTHUR,
		"two open inquiries, research going to the Bible inquiry at %s" % window_size)
	await t.go_to(office, office.bookcase)
	t._click(t._to_window(t._centre(office.bookcase)))
	await t._frames(2)
	await t.click_visible(office.spine_for(BIBLE))
	await t._frames(2)
	reader.go_to("matthew", 2, 20)
	await t._frames(4)
	t._check(reader.is_selectable() and reader.inquiry_text() == "Findings for: The Road from Egypt" and reader.switch_button().visible,
		"with an inquiry selected, verses can be selected; the inquiry is named, with Switch")
	for verse in range(1, 24):
		t._check(not reader.is_marked(verse), "Matthew 2:%d is not marked before anything is collected" % verse)
	await _tap_verse(reader, 22)
	t._check(reader.selection_id() == MT_2_22 and reader.selection_label() == "Matthew 2:22 (ASV)" and reader.is_collect_shown()
		and not reader.is_collect_selected(), "a tap selects one verse, named in the selection bar at %s" % window_size)
	await _tap_verse(reader, 23, true)
	t._check(reader.selection_id() == MT_2_22_23 and reader.selection_label() == "Matthew 2:22–23 (ASV)", "a touch on another verse selects the range")
	await _tap_verse(reader, 20)
	t._check(reader.selection_id() == &"asv_matthew_2_20-22", "the range always runs from the first verse pressed")
	await _tap_verse(reader, 22)
	t._check(reader.selection_id() == MT_2_22, "pressing the first verse again goes back to it alone")
	await _tap_verse(reader, 22)
	t._check(reader.selection_id() == &"" and not reader.is_collect_shown(), "and pressing it once more clears the selection")
	await _tap_verse(reader, 22)
	await _tap_verse(reader, 23)
	await t.click_visible(reader.collect_button())
	await t._frames(1)
	t._check(live.findings(ARTHUR).evidence == [MT_2_22_23] and reader.is_collect_selected() and reader.collect_button().text == "In findings: remove"
		and live.findings(EDITH).evidence.is_empty(), "Add to findings collects the passage for the inquiry named, and only that one at %s" % window_size)
	await t.click_visible(reader.clear_button())
	t._check(reader.selection_id() == &"" and reader.is_marked(22) and reader.is_marked(23) and not reader.is_marked(21),
		"Clear cancels the selection; the collected verses stay marked as in findings")
	# The Old Testament, by touch and keyboard.
	reader.go_to("psalms", 23)
	await t._frames(3)
	t._check(reader.selection_id() == &"" and not reader.is_marked(1), "a new chapter starts with nothing selected")
	await _tap_verse(reader, 1, true)
	reader.verse_row(3).grab_focus()
	t._key(KEY_ENTER)
	await t._frames(1)
	t._check(reader.selection_id() == &"asv_psalms_23_1-3" and reader.selection_label() == "Psalm 23:1–3 (ASV)", "Enter on a focused verse extends the selection")
	await t.click_visible(reader.collect_button())
	t._check(live.findings(ARTHUR).evidence == [MT_2_22_23, &"asv_psalms_23_1-3"], "passages from both Testaments are collected together")
	t._key(KEY_ESCAPE)
	await t._frames(1)
	t._check(reader.is_open() and reader.selection_id() == &"", "Escape clears a selection before closing anything")
	# Switching inquiries inside the Bible.
	reader.go_to("matthew", 2, 20)
	await t._frames(3)
	await t.click_visible(reader.switch_button())
	await t._frames(1)
	t._check(live.active_case_id() == EDITH and reader.inquiry_text() == "Findings for: Kell's Crossing" and not reader.is_marked(22),
		"Switch inquiry puts research towards the other inquiry; its findings, not the first's, are marked at %s" % window_size)
	await _tap_verse(reader, 22)
	t._check(reader.is_collect_shown() and not reader.is_collect_selected(), "the same verse is not yet in this inquiry's findings")
	await t.click_visible(reader.collect_button())
	t._check(live.findings(EDITH).evidence == [MT_2_22] and live.findings(ARTHUR).evidence == [MT_2_22_23, &"asv_psalms_23_1-3"],
		"each inquiry keeps its own passages")
	await t.click_visible(reader.switch_button())
	await t._frames(1)
	t._check(live.active_case_id() == ARTHUR and reader.is_marked(22) and reader.is_marked(23) and reader.selection_id() == MT_2_22
		and not reader.is_collect_selected(), "switching back marks the first inquiry's passage again; the selection stays, to be added here too")
	await t.click_visible(reader.clear_button())
	await _tap_verse(reader, 22)
	await _tap_verse(reader, 23)
	await t.click_visible(reader.collect_button())
	t._check(live.findings(ARTHUR).evidence == [&"asv_psalms_23_1-3"] and live.findings(EDITH).evidence == [MT_2_22],
		"In findings: remove takes the passage out of this inquiry only")
	t.root.size = t.BASE_SIZE
	await t._free(office)


## Passages in the notebook (review, expand, remove, read in the Bible and come back)
## and at the consultation, ending in a single resolution.
func _test_notebook_and_consultation() -> void:
	var session := _arthur_open()
	for reference: StringName in [MT_2_22, LK_2_39]:
		session.record_scripture_viewed(BIBLE, reference)
	session.record_page_viewed(HANDBOOK, P_DIVISION)
	session.inspect_pin(PALESTINE, NAZARETH)
	for evidence: StringName in [MT_2_22_23, LK_2_39, P_DIVISION]:
		session.collect_evidence(ARTHUR, evidence)
	session.propose_location(ARTHUR, PALESTINE, NAZARETH)
	session.record_scripture_viewed(BIBLE, &"asv_genesis_1_1")
	var path: String = t.save_slot("scripture_notebook")
	_write(path, session)
	var office: HistorianOffice = await t._new_office(path)
	var live := office.session
	t._click(t._centre(office.notebook_button))
	await t._frames(2)
	var summary := office.notebook.summary_for(ARTHUR)
	t._check(summary != null and summary.displayed_text().contains("Matthew 2:22–23 (ASV)") and summary.displayed_text().contains("Luke 2:39 (ASV)")
		and summary.displayed_text().contains("22 But when he heard that Archelaus"), "the notebook lists each passage by reference, with its words")
	if summary == null:
		await t._free(office)
		return
	var expand := summary.expand_button(MT_2_22_23)
	t._check(expand != null and not summary.displayed_text().contains("called a Nazarene."), "a long passage is shown in part, with Show all")
	await t.click_visible(expand)
	t._check(summary.displayed_text().contains("that he should be called a Nazarene."), "Show all shows the whole passage")
	await t.click_visible(summary.read_button(MT_2_22_23))
	await t._frames(4)
	var reader := office.scripture_reader
	t._check(reader.is_open() and not office.notebook.is_open() and reader.chapter_title() == "Matthew 2" and reader.selection_id() == MT_2_22_23
		and reader.close_button().text == "Back to notebook" and live.workspace.open_view_from == WorkspaceState.VIEW_NOTEBOOK,
		"Read in the Bible opens the passage's chapter with the passage selected")
	await t.click_visible(reader.close_button())
	await t._frames(2)
	t._check(office.notebook.is_open() and not reader.is_open() and live.workspace.open_view == WorkspaceState.VIEW_NOTEBOOK,
		"closing the Bible goes back to the notebook")
	summary = office.notebook.summary_for(ARTHUR)
	await t.click_visible(summary.remove_button(LK_2_39))
	t._check(live.findings(ARTHUR).evidence == [MT_2_22_23, P_DIVISION], "Remove in the notebook takes a passage out of the findings")
	t._click(t._centre(office.notebook.close_button()))
	await t._frames(1)
	# The consultation: the visitor reads the passage; the notebook there cannot leave for the Bible.
	await t.call_back(office, ARTHUR)
	var view := office.visitor_view
	t._check(view.is_open() and view.summary().displayed_text().contains("Matthew 2:22–23 (ASV)") and view.summary().read_button(MT_2_22_23) == null
		and view.summary().remove_button(MT_2_22_23) == null, "the consultation shows the passage, read-only")
	t._click(t._centre(view.secondary_button()))
	await t._frames(2)
	t._check(office.notebook.is_open() and office.notebook.summary_for(ARTHUR).read_button(MT_2_22_23) == null,
		"the notebook opened from the consultation offers no way to the Bible (the visitor is waiting)")
	t._click(t._centre(office.notebook.close_button()))
	await t._frames(2)
	t._click(t._centre(view.primary_button()))
	await t._frames(2)
	t._check(live.is_resolved(ARTHUR) and view.dialogue_text().contains("Antipas"), "presenting the passage, the history page and Nazareth resolves the inquiry")
	await t._free(office)


func _test_position_and_findings_survive_restart() -> void:
	var session := _arthur_open()
	var path: String = t.save_slot("scripture_restart")
	_write(path, session)
	var office: HistorianOffice = await t._new_office(path)
	await t.go_to(office, office.bookcase)
	t._click(t._centre(office.bookcase))
	await t._frames(2)
	await t.click_visible(office.spine_for(BIBLE))
	await t._frames(2)
	var reader := office.scripture_reader
	reader.go_to("luke", 2, 39)
	await t._frames(4)
	await _tap_verse(reader, 39)
	await t.click_visible(reader.collect_button())
	await t._frames(2)
	await t._free(office)
	var again: HistorianOffice = await t._new_office(path)
	await t._frames(3)
	reader = again.scripture_reader
	t._check(reader.is_open() and reader.chapter_title() == "Luke 2" and _corpus.resolve(reader.position_id()).first >= 30
		and again.session.workspace.open_view_from == WorkspaceState.VIEW_SHELF, "after a restart the Bible is open where it was, over the shelf")
	t._check(again.session.findings(ARTHUR).evidence == [LK_2_39] and reader.is_marked(39) and reader.selection_id() == &"",
		"the collected passage is kept and marked; a selection is not part of the save")
	await t.click_visible(reader.close_button())
	await t._frames(2)
	t._check(again.shelf_view.is_open() and again.facing() == OfficeRoom.LEFT, "closing it after the restart goes back to the shelf, on the left wall")
	await t._free(again)


## A Build 006 game opens in this build without a notice, with the Bible on the shelf.
func _test_build006_save_in_office() -> void:
	var path: String = t.save_slot("build006")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(BUILD006))
	file.close()
	var office: HistorianOffice = await t._new_office(path)
	t._check(office.save_notice_text().is_empty() and office.reader.is_open() and office.reader.current_page() != null,
		"a Build 006 save reopens its open book without a notice")
	# Reopening the saved view (the shelf, then the book over it) is itself saved.
	await t._frames(2)
	var written: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var backup: Variant = JSON.parse_string(FileAccess.get_file_as_string(path.get_basename() + ".backup.json"))
	t._check(written is Dictionary and written["save_version"] == SaveCodec.SAVE_VERSION and written["progress"]["encountered_scripture"] == []
		and backup is Dictionary and backup["save_version"] == 4, "the first save writes the current version, with nothing read, keeping the Build 006 file as the backup")
	office.reader.close()
	await t._frames(2)
	t._check(office.shelf_view.is_open() and office.shelf_view.shown_books().has(BIBLE) and not office.shelf_view.spine_for(BIBLE).is_on_desk(),
		"the Bible stands on the shelf, ready to read")
	await t.click_visible(office.spine_for(BIBLE))
	await t._frames(2)
	written = JSON.parse_string(FileAccess.get_file_as_string(path))
	t._check(written is Dictionary and written["progress"]["encountered_scripture"] == ["asv_genesis_1_1-31"], "opening the Bible then records Genesis 1 as read")
	await t._free(office)


# --- Helpers -----------------------------------------------------------------------------------

## A new game on day 4 with the Bible inquiry received; its visitor has gone home.
func _arthur_open() -> GameSession:
	var session := GameSession.new(_library)
	for day in [1, 2, 3]:
		session.advance_day(day)
	t.take_on(session, ARTHUR)
	return session


func _write(path: String, session: GameSession) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(SaveCodec.encode(session)))
	file.close()


## Scrolls a verse into view and presses it: a mouse click, or a touch tap.
func _tap_verse(reader: ScriptureReader, verse: int, touch := false) -> void:
	var row := reader.verse_row(verse)
	if row == null:
		t._check(false, "verse %d is shown" % verse)
		return
	reader.scroll_container().ensure_control_visible(row)
	await t._frames(2)
	var at: Vector2 = t._to_window(t._centre(row))
	if touch:
		t._touch(at, true)
		t._touch(at, false)
	else:
		t._click(at)
	await t._frames(1)
