extends SceneTree
## Headless checks for the Bookmaker (Production Laboratory 003):
##
##   godot --headless --path . --script res://tools/bookmaker/tests/run_bookmaker_tests.gd
##
## Exits 0 when every check passes. Drafts, exports and test pictures are written
## under user://bookmaker_test_runs/, and trial artwork under
## res://assets/bookmaker_trial/test_bookmaker_run/; both are removed at the end. The
## game's content files are compared before and after: the run fails if any changed.

const RUN_DIR := "user://bookmaker_test_runs/"
const TRIAL_DIR := "res://assets/bookmaker_trial/test_bookmaker_run/"
const MARKS := "res://content/books/book_demo_valley_marks.json"
const LETTER := "res://content/books/book_demo_carrow_letter.json"
## Exact text that must survive every round trip: leading and trailing spaces, blank
## lines, a tab, typographic quotes and dashes, accents, non-Latin letters.
const TRICKY := "  Two leading spaces, “curly quotes”, an em dash — and an ellipsis…\n\n\tA tab, Judæa, naïve, Ἰουδαία, אבג.\nTrailing spaces  \n"

var _checks := 0
var _failures: PackedStringArray = []
var _content_before := {}


func _initialize() -> void:
	Bookmaker.confirm_automatically = true
	_remove_tree(RUN_DIR)
	_remove_tree(TRIAL_DIR)
	BookmakerFiles.drafts_dir = RUN_DIR + "drafts/"
	BookmakerFiles.exports_dir = RUN_DIR + "exports/"
	_content_before = _content_state()
	_run.call_deferred()


func _run() -> void:
	await process_frame
	root.size = Vector2i(1600, 900)
	var ui: Bookmaker = load("res://tools/bookmaker/bookmaker.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	await _test_book(ui)
	await _test_letter(ui)
	_test_exact_text_round_trip(ui)
	_test_import_existing_document(ui)
	_test_invalid_artwork(ui)
	_test_duplicate_and_colliding_ids(ui)
	_test_unknown_fields_and_numbering(ui)
	_test_safe_saving(ui)
	_test_staging(ui)
	_test_scripture_links(ui)
	_finish()


## A multi-page book with an illustration, authored through the editor's controls.
func _test_book(ui: Bookmaker) -> void:
	BookmakerDemo.author_book(ui, RUN_DIR + "art", "test_bookmaker_run")
	_check(ui.draft.page_count() == 3, "the book has three pages")
	_check(ui.draft.doc_id() == "book_test_bookmaker_run", "the document ID comes from the short name")
	var ids := _page_ids(ui.draft)
	_check(ids == ["page_test_bookmaker_run_1", "page_test_bookmaker_run_2", "page_test_bookmaker_run_3"], "new pages get stable IDs: %s" % [ids])
	ui.refresh_checks_and_preview()
	_check(BookmakerChecks.count(ui.problems, "error") == 0, "the demonstration book has no errors: %s" % _describe(ui.problems))
	_check(ui.draft.page(1).get("illustration") == TRIAL_DIR.trim_suffix("/") + "/page_test_bookmaker_run_2.png", "the plate is named into the trial folder: %s" % ui.draft.page(1).get("illustration"))
	_check(ui.draft.page(1).get("caption") == "Plate I. The stone at the ford.", "the caption is on its page")
	# Reorder: move the last page up. IDs stay with their pages; numbers follow the order.
	ui.select_page(2)
	ui.move_page(-1)
	_check(_page_ids(ui.draft) == [ids[0], ids[2], ids[1]], "moving a page keeps every ID")
	_check(ui.draft.pages().map(func(p: Dictionary) -> int: return p["page_number"]) == [1, 2, 3], "page numbers follow the new order")
	_check(ui.selected_page == 1 and ui.draft.page(1)["heading"] == "Reading Worn Numerals", "the moved page stays selected")
	ui.move_page(1)
	_check(_page_ids(ui.draft) == ids, "moving it back restores the order")
	# Preview: the game's reader, on the selected page, with the author's artwork.
	ui.select_page(1)
	ui.refresh_checks_and_preview()
	await process_frame
	_check(ui.reader.is_open(), "the preview opens the document in the game's reader")
	_check(String(ui.reader.current_page().id) == ids[1], "the preview shows the selected page")
	_check(ui.reader.has_illustration() and ui.reader._illustration.texture != null, "the preview shows the plate")
	_check(ui.reader._illustration.texture.get_width() == 1600, "the preview shows the author's own artwork, not a stand-in")
	_check(ui.reader.caption_text() == "Plate I. The stone at the ford.", "the preview shows the caption")
	# Text sizes: a long page must scroll at the largest size, a short one fit at the smallest.
	ui.select_page(2)
	BookmakerDemo.type_text(ui._body, "A long page.\n\n".repeat(60))
	ui.refresh_checks_and_preview()
	var report: Dictionary = await ui.check_overflow()
	_check((report.get(ids[2], []) as PackedInt32Array).size() == BookReader.BODY_FONT_SIZES.size(), "a very long page scrolls at every text size: %s" % [report])
	_check((report.get(ids[0], [0]) as PackedInt32Array).is_empty() or not (report[ids[0]] as PackedInt32Array).has(BookReader.BODY_FONT_SIZES[0]), "a short page fits at the smallest text size: %s" % [report])
	BookmakerDemo.type_text(ui._body, BookmakerDemo.BOOK_PAGES[2]["body"])
	# Authoring notes are kept in the draft, never in the export.
	_check(ui.draft.notes.size() == 2, "the document and page notes are recorded")
	_check(not ui.draft.export_text().contains("Only for authors"), "page notes are not exported")
	_check(not ui.draft.export_text().contains("Authoring note"), "document notes are not exported")
	# Save, export, reopen.
	_check(ui.save_as(RUN_DIR + "drafts/book_test.bookmaker.json"), "the book saves as a new draft: %s" % [ui.last_messages])
	var exported := ui.export_to(RUN_DIR + "exports/book/")
	_check(not exported.is_empty(), "the book exports: %s" % [ui.last_messages])
	_check(FileAccess.file_exists(RUN_DIR + "exports/book/assets/page_test_bookmaker_run_2.png"), "the export carries the plate under its exported name")
	_check(FileAccess.file_exists(RUN_DIR + "exports/book/INTEGRATION.md"), "the export carries an integration checklist")
	var saved_text := ui.draft.export_text()
	ui.new_document("letter", "scratch")
	_check(ui.open_draft(RUN_DIR + "drafts/book_test.bookmaker.json"), "the draft reopens")
	_check(ui.draft.export_text() == saved_text, "the reopened draft is exactly the saved one")
	_check(FileAccess.get_file_as_string(exported) == saved_text, "the export is exactly the draft's document")
	_check(ui.draft.artwork_source(ids[1]).ends_with("ford_stone.png"), "the artwork's source is remembered by the draft")
	_check(not FileAccess.get_file_as_string(exported).contains("ford_stone"), "the export does not name the author's own files")


func _test_letter(ui: Bookmaker) -> void:
	BookmakerDemo.author_letter(ui, "test_bookmaker_letter")
	_check(ui.draft.doc_type() == "letter" and ui.draft.document["storage"] == "correspondence", "a letter is kept in the correspondence tray")
	_check(ui.draft.document["unlocked_by_default"] == false, "a new letter arrives later by default")
	_check(ui.draft.page(0)["heading"] == "", "a letter's page may have no heading")
	ui.select_page(0)
	ui.refresh_checks_and_preview()
	await process_frame
	_check(BookmakerChecks.count(ui.problems, "error") == 0, "the letter has no errors: %s" % _describe(ui.problems))
	_check(ui.reader.is_open() and not ui.reader._heading.visible, "the preview shows a headless letter page without a heading")
	# A letter may not be put on a shelf: the game's loader says so.
	BookmakerDemo.type_line(ui._fields["shelf_location"], "bookshelf_reference")
	ui.refresh_checks_and_preview()
	_check(_has(ui.problems, "error", "correspondence is kept in the correspondence tray"), "the game's loader refuses a letter on a shelf")
	BookmakerDemo.type_line(ui._fields["shelf_location"], "")
	_check(not ui.draft.document.has("shelf_location"), "clearing the place removes the field")
	# For a trial on its own (--book=), the letter must be available from the start:
	# alone, nothing would ever deliver it.
	ui._unlocked.button_pressed = true
	_check(ui.draft.document["unlocked_by_default"] == true, "the checkbox makes it available from the start")
	_check(ui.save_as(RUN_DIR + "drafts/letter.bookmaker.json"), "the letter saves")
	var exported := ui.export_to(RUN_DIR + "exports/letter/")
	_check(not exported.is_empty(), "the letter exports")
	_check(LibraryLoader.single_book(exported).is_ok(), "the exported letter opens through the --book= entrypoint's loader: %s" % [LibraryLoader.single_book(exported).errors])
	var loaded := BookLoader.load_file(exported)
	_check(loaded.is_ok() and loaded.book.is_correspondence() and loaded.book.page_count() == 2, "BookLoader reads it as a two-page letter")
	_check(loaded.is_ok() and loaded.book.pages[0].body == BookmakerDemo.LETTER_PAGES[0]["body"], "the letter's text is exact in the game's own reading")


func _test_exact_text_round_trip(ui: Bookmaker) -> void:
	ui.new_document("field_journal", "test_bookmaker_exact", "  Title with spaces  ")
	BookmakerDemo.type_line(ui._heading, "  Héading “one” ")
	BookmakerDemo.type_text(ui._body, TRICKY)
	_check(ui.draft.page(0)["body"] == TRICKY, "the text box keeps the text exactly")
	_check(ui.save_as(RUN_DIR + "drafts/exact.bookmaker.json"), "saves")
	var exported := ui.export_to(RUN_DIR + "exports/exact/")
	var errors: PackedStringArray = []
	var reopened := BookmakerDraft.open_draft(RUN_DIR + "drafts/exact.bookmaker.json", errors)
	_check(reopened != null and reopened.page(0)["body"] == TRICKY, "the draft keeps the text exactly")
	_check(reopened != null and reopened.page(0)["heading"] == "  Héading “one” ", "the draft keeps the heading exactly")
	_check(reopened != null and reopened.document["title"] == "  Title with spaces  ", "the draft keeps the title exactly")
	ui.refresh_checks_and_preview()
	var loaded := BookLoader.load_file(exported)
	_check(loaded.is_ok() and loaded.book.pages[0].body == TRICKY and loaded.book.pages[0].heading == "  Héading “one” ", "the game reads the exported text exactly")
	_check(loaded.is_ok() and String(loaded.book.pages[0].id) == "page_test_bookmaker_exact_1", "the game reads the page ID exactly")
	_check(_has(ui.problems, "note", "tab characters"), "a tab is noted, not removed")


## An existing game document: imported read-only, exported unchanged.
func _test_import_existing_document(ui: Bookmaker) -> void:
	var before := FileAccess.get_md5(MARKS)
	_check(ui.import_document(MARKS), "an existing document imports")
	_check(ui.draft.draft_path.is_empty(), "an imported document has no draft file until Save as")
	_check(not ui.save(), "Save does not write an imported document back")
	ui.refresh_checks_and_preview()
	_check(BookmakerChecks.count(ui.problems, "error") == 0, "the game's own book has no errors: %s" % _describe(ui.problems))
	_check(_has(ui.problems, "warning", "already used by the game"), "it is noted that the ID is the game's own")
	var exported := ui.export_to(RUN_DIR + "exports/marks/")
	_check(not exported.is_empty(), "it exports")
	var original: Variant = JSON.parse_string(FileAccess.get_file_as_string(MARKS))
	var copy: Variant = JSON.parse_string(FileAccess.get_file_as_string(exported))
	_check(original == copy, "exporting an untouched document changes nothing in it")
	_check(_normalised(FileAccess.get_file_as_string(exported)) == _normalised(FileAccess.get_file_as_string(MARKS)), "it is written in the same form (numbers as written, keys in order)")
	_check(BookLoader.load_file(exported).is_ok(), "the game's loader accepts the export, plates and all")
	_check(DirAccess.get_files_at(RUN_DIR + "exports/marks/assets").is_empty(), "the document's own plates are not copied")
	_check(FileAccess.get_md5(MARKS) == before, "importing and exporting never writes the source document")
	# Editing one page changes that page only.
	ui.select_page(2)
	BookmakerDemo.type_line(ui._heading, "The Lake Ferry (revised)")
	var edited: Dictionary = ui.draft.export_dictionary()
	(original as Dictionary)["pages"][2]["heading"] = "The Lake Ferry (revised)"
	_check(JSON.parse_string(JSON.stringify(edited)) == original, "an edit changes only the field edited")


func _test_invalid_artwork(ui: Bookmaker) -> void:
	ui.new_document("reference_book", "test_bookmaker_bad_art")
	BookmakerDemo.type_text(ui._body, "A page.")
	ui.attach_artwork(RUN_DIR + "art/does_not_exist.png")
	_check(ui.draft.page(0).get("illustration") == null, "a missing artwork file is refused")
	var fake := RUN_DIR + "art/not_a_picture.png"
	var file := FileAccess.open(fake, FileAccess.WRITE)
	file.store_string("this is text, not a picture")
	file.close()
	ui.attach_artwork(fake)
	_check(ui.draft.page(0).get("illustration") == null, "a damaged picture is refused")
	var text_file := RUN_DIR + "art/plate.txt"
	DirAccess.copy_absolute(RUN_DIR + "art/ford_stone.png", text_file)
	ui.attach_artwork(text_file)
	_check(ui.draft.page(0).get("illustration") == null, "an unsupported format is refused")
	# Artwork that disappears after it was chosen.
	var vanishing := BookmakerDemo.make_plate(RUN_DIR + "art/vanishing.png", 1, Vector2i(400, 300))
	ui.attach_artwork(vanishing)
	ui.refresh_checks_and_preview()
	_check(_has(ui.problems, "warning", "looks soft"), "a small picture is warned about")
	DirAccess.remove_absolute(vanishing)
	ui.refresh_checks_and_preview()
	_check(_has(ui.problems, "error", "missing image"), "artwork removed from disk is reported as missing")
	_check(ui.export_to(RUN_DIR + "exports/bad_art/").is_empty(), "a document with errors is not exported")
	_check(not DirAccess.dir_exists_absolute(RUN_DIR + "exports/bad_art/assets"), "nothing is written when export is refused")
	# An illustration path that names no picture in the game.
	ui.draft.remove_artwork(0)
	ui.draft.set_page_field(0, "illustration", "res://assets/illustrations/no_such_plate.png")
	ui.refresh_checks_and_preview()
	_check(_has(ui.problems, "error", "missing image"), "an illustration naming no picture is an error")
	_check(_has(ui.problems, "error", "Game loader"), "the game's loader also refuses it")
	_check(ui._preview_message.text.contains("no preview"), "the preview says why it cannot show the document")
	ui.draft.set_page_field(0, "illustration", null)
	ui.draft.set_page_field(0, "caption", "A caption with no picture")
	ui.refresh_checks_and_preview()
	_check(_has(ui.problems, "error", "this page has none"), "a caption without an illustration is refused by the loader")


func _test_duplicate_and_colliding_ids(ui: Bookmaker) -> void:
	ui.new_document("reference_book", "test_bookmaker_ids")
	BookmakerDemo.type_text(ui._body, "First.")
	ui.add_page()
	BookmakerDemo.type_text(ui._body, "Second.")
	BookmakerDemo.type_line(ui._page_id, "page_test_bookmaker_ids_1")
	ui.refresh_checks_and_preview()
	_check(_has(ui.problems, "error", "is duplicated"), "a duplicated page ID is an error (from the game's loader)")
	BookmakerDemo.type_line(ui._page_id, "Page Two")
	ui.refresh_checks_and_preview()
	_check(_has(ui.problems, "error", "lowercase snake_case"), "an invalid page ID is an error")
	BookmakerDemo.type_line(ui._page_id, "page_demo_marks_mill")
	ui.refresh_checks_and_preview()
	_check(_has(ui.problems, "error", "already used in the game"), "a page ID used elsewhere in the game is an error")
	BookmakerDemo.type_line(ui._page_id, "page_test_bookmaker_ids_2")
	BookmakerDemo.type_line(ui._fields["id"], "book_demo_valley_marks")
	ui.refresh_checks_and_preview()
	_check(_has(ui.problems, "warning", "already used by the game"), "a document ID the game already uses is warned about")
	BookmakerDemo.type_line(ui._fields["id"], "Book Bad")
	ui.refresh_checks_and_preview()
	_check(_has(ui.problems, "error", "starting with \"book_\""), "an invalid document ID is an error")


func _test_unknown_fields_and_numbering(ui: Bookmaker) -> void:
	var source := RUN_DIR + "fixtures/odd_numbering.json"
	var data := {
		"schema_version": 1, "id": "book_test_bookmaker_odd", "type": "reference_book", "title": "Odd",
		"subtitle": "not a field the game reads", "unlocked_by_default": true,
		"pages": [
			{"id": "page_test_bookmaker_odd_a", "page_number": 1, "heading": "A", "body": "a", "linked_scripture": []},
			{"id": "page_test_bookmaker_odd_b", "page_number": 5, "heading": "B", "body": "b", "footnote": "x", "linked_scripture": []},
			{"id": "page_test_bookmaker_odd_c", "page_number": 9, "heading": "C", "body": "c", "linked_scripture": []},
		],
	}
	DirAccess.make_dir_recursive_absolute(source.get_base_dir())
	var file := FileAccess.open(source, FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "  ", false))
	file.close()
	_check(ui.import_document(source), "a document with unknown fields imports")
	_check(_has(ui.problems, "warning", "\"subtitle\" is not a field"), "an unknown document field is warned about")
	_check(_has(ui.problems, "warning", "\"footnote\" is not one the game reads"), "an unknown page field is warned about")
	_check(_has(ui.problems, "warning", "page numbers do not run"), "gaps in the page numbers are warned about")
	ui.renumber_pages()
	_check(ui.draft.pages().map(func(p: Dictionary) -> int: return p["page_number"]) == [1, 2, 3], "renumbering numbers the pages in order")
	_check(_page_ids(ui.draft) == ["page_test_bookmaker_odd_a", "page_test_bookmaker_odd_b", "page_test_bookmaker_odd_c"], "renumbering keeps every ID")
	_check(not _has(ui.problems, "warning", "page numbers do not run"), "the numbering warning goes")
	var exported := ui.export_to(RUN_DIR + "exports/odd/")
	var copy: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(exported))
	_check(copy.get("subtitle") == "not a field the game reads" and copy["pages"][1].get("footnote") == "x", "unknown fields are kept, not dropped")


func _test_safe_saving(ui: Bookmaker) -> void:
	ui.new_document("reference_book", "test_bookmaker_safe")
	BookmakerDemo.type_text(ui._body, "Safe.")
	var existing := RUN_DIR + "drafts/book_test.bookmaker.json"
	var before := FileAccess.get_md5(existing)
	_check(not ui.save_as(existing), "Save as refuses an existing file")
	_check(FileAccess.get_md5(existing) == before, "the existing file is untouched")
	_check(not ui.save_as("res://content/books/book_test_bookmaker_safe.bookmaker.json"), "Save as refuses a path inside the repository")
	_check(not FileAccess.file_exists("res://content/books/book_test_bookmaker_safe.bookmaker.json"), "nothing is written in the repository")
	_check(ui.save_as(RUN_DIR + "drafts/safe"), "Save as adds the draft suffix to a new name")
	_check(ui.draft.draft_path.ends_with("safe.bookmaker.json"), "the draft knows its own file")
	BookmakerDemo.type_text(ui._body, "Safe, and changed.")
	_check(ui.draft.dirty, "an edit marks the draft unsaved")
	_check(ui.save() and not ui.draft.dirty, "Save writes the draft's own file")
	_check(BookmakerDraft.open_draft(ui.draft.draft_path, PackedStringArray()).page(0)["body"] == "Safe, and changed.", "Save wrote the change")
	_check(ui.export_to(RUN_DIR + "exports/book/").is_empty(), "Export refuses a folder that is not empty")
	_check(ui.export_to("res://tools/bookmaker/should_not_exist/").is_empty(), "Export refuses a folder inside the repository")
	_check(not DirAccess.dir_exists_absolute("res://tools/bookmaker/should_not_exist"), "nothing is written there")
	_check(not BookmakerFiles.suggest_export_folder(ui.draft).is_empty() and not DirAccess.dir_exists_absolute(BookmakerFiles.suggest_export_folder(ui.draft)), "the suggested export folder is a new one")
	_check(BookmakerDraft.open_draft(MARKS, PackedStringArray()) == null, "a game document is not opened as a draft (it must be imported)")


func _test_staging(ui: Bookmaker) -> void:
	var document := RUN_DIR + "exports/book/book_test_bookmaker_run.json"
	var errors: PackedStringArray = []
	var staged := BookmakerFiles.stage_for_trial(document, errors)
	_check(errors.is_empty() and staged.size() == 1, "staging copies the trial plate: %s" % [errors])
	_check(FileAccess.file_exists(TRIAL_DIR + "page_test_bookmaker_run_2.png"), "the plate is in the trial folder")
	_check(FileAccess.get_md5(TRIAL_DIR + "page_test_bookmaker_run_2.png") == FileAccess.get_md5(RUN_DIR + "art/ford_stone.png"), "the staged plate is the author's file, byte for byte")
	errors.clear()
	BookmakerFiles.stage_for_trial(document, errors)
	_check(errors.is_empty(), "staging the same export again is harmless")
	# A different picture under the same name is never put over the staged one.
	var other := RUN_DIR + "exports/book/assets/page_test_bookmaker_run_2.png"
	BookmakerDemo.make_plate(other, 5)
	errors.clear()
	BookmakerFiles.stage_for_trial(document, errors)
	_check(not errors.is_empty() and errors[0].contains("not replaced"), "staging never replaces a different file")
	_check(FileAccess.get_md5(TRIAL_DIR + "page_test_bookmaker_run_2.png") == FileAccess.get_md5(RUN_DIR + "art/ford_stone.png"), "the staged plate is unchanged")
	# Artwork meant for production folders is placed by hand, never by staging.
	ui.new_document("reference_book", "test_bookmaker_production")
	BookmakerDemo.type_text(ui._body, "Production plate.")
	ui.draft.set_asset_folder("res://assets/illustrations/")
	ui.attach_artwork(RUN_DIR + "art/ford_stone.png")
	var exported := ui.export_to(RUN_DIR + "exports/production/")
	_check(not exported.is_empty(), "a document can be exported with production paths: %s" % [ui.last_messages])
	errors.clear()
	BookmakerFiles.stage_for_trial(exported, errors)
	_check(not errors.is_empty() and errors[0].contains("placed by hand"), "staging refuses production asset folders")
	_check(not FileAccess.file_exists("res://assets/illustrations/page_test_bookmaker_production_1.png"), "nothing was written to production artwork")
	ui.draft.set_asset_folder("res://assets/illustrations")
	ui.draft.set_page_field(0, "illustration", "res://assets/illustrations/marks_mill.png")
	ui.refresh_checks_and_preview()
	_check(_has(ui.problems, "warning", "never replaces it"), "a plate named over an existing production picture is warned about")


func _test_scripture_links(ui: Bookmaker) -> void:
	ui.new_document("reference_book", "test_bookmaker_scripture")
	BookmakerDemo.type_text(ui._body, "See the passages.")
	BookmakerDemo.type_line(ui._scripture, "asv_matthew_2_22, asv_luke_3_1-2")
	ui.refresh_checks_and_preview()
	_check(ui.draft.page(0)["linked_scripture"] == ["asv_matthew_2_22", "asv_luke_3_1-2"], "Scripture links are recorded as written")
	_check(BookmakerChecks.count(ui.problems, "error") == 0, "valid links pass: %s" % _describe(ui.problems))
	BookmakerDemo.type_line(ui._scripture, "asv_matthew_99_1, Matthew 2:22")
	ui.refresh_checks_and_preview()
	_check(_has(ui.problems, "error", "Matthew has 28 chapters"), "a chapter the edition lacks is an error")
	_check(_has(ui.problems, "error", "not a canonical reference"), "a reference not in the canonical form is an error")


# --- Helpers ------------------------------------------------------------------

func _finish() -> void:
	var after := _content_state()
	_check(after == _content_before, "no file under content/ or assets/ (outside the trial folder) changed")
	_remove_tree(RUN_DIR)
	_remove_tree(TRIAL_DIR)
	if DirAccess.dir_exists_absolute(BookmakerDraft.TRIAL_ASSET_ROOT) and DirAccess.get_files_at(BookmakerDraft.TRIAL_ASSET_ROOT).is_empty() \
			and DirAccess.get_directories_at(BookmakerDraft.TRIAL_ASSET_ROOT).is_empty():
		DirAccess.remove_absolute(BookmakerDraft.TRIAL_ASSET_ROOT)
	if _failures.is_empty():
		print("PASS: %d Bookmaker checks" % _checks)
	else:
		for failure in _failures:
			printerr("FAIL: " + failure)
		print("FAILED: %d of %d Bookmaker checks" % [_failures.size(), _checks])
	quit(0 if _failures.is_empty() else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(label)


func _has(problems: Array[BookmakerChecks.Problem], level: String, fragment: String) -> bool:
	return problems.any(func(p: BookmakerChecks.Problem) -> bool: return p.level == level and p.text.contains(fragment))


func _describe(problems: Array[BookmakerChecks.Problem]) -> String:
	return "; ".join(PackedStringArray(problems.map(func(p: BookmakerChecks.Problem) -> String: return p.describe())))


## Text with insignificant JSON whitespace removed (indentation and line breaks between tokens).
func _normalised(text: String) -> String:
	var out := ""
	var in_string := false
	var escaped := false
	for c in text:
		if in_string:
			out += c
			if escaped:
				escaped = false
			elif c == "\\":
				escaped = true
			elif c == "\"":
				in_string = false
		elif c == "\"":
			in_string = true
			out += c
		elif not c in [" ", "\n", "\t", "\r"]:
			out += c
	return out


func _page_ids(draft: BookmakerDraft) -> Array:
	return draft.pages().map(func(p: Dictionary) -> String: return str(p["id"]))


## MD5 of every file under content/ and assets/ (but the trial folder).
func _content_state() -> Dictionary:
	var state := {}
	for root_dir in ["res://content/", "res://assets/"]:
		_collect(root_dir, state)
	return state


func _collect(dir: String, state: Dictionary) -> void:
	if dir.begins_with(BookmakerDraft.TRIAL_ASSET_ROOT):
		return
	for name in DirAccess.get_files_at(dir):
		state[dir + name] = FileAccess.get_md5(dir + name)
	for sub in DirAccess.get_directories_at(dir):
		_collect(dir + sub + "/", state)


func _remove_tree(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	var base := dir if dir.ends_with("/") else dir + "/"
	for name in DirAccess.get_files_at(base):
		DirAccess.remove_absolute(base + name)
	for sub in DirAccess.get_directories_at(base):
		_remove_tree(base + sub + "/")
	DirAccess.remove_absolute(base)
