extends SceneTree
## Checks an exported document with the game's own loaders, exactly as `--book=` would
## open it, and exits 0 when the game accepts it:
##
##   godot --headless --path . --script res://tools/bookmaker/verify_export.gd -- --document=user://bookmaker/exports/book_x/book_x.json
##
## With `--expect=DRAFT.bookmaker.json` it also checks that the export holds exactly the
## draft's document (text, IDs and every other field).


func _initialize() -> void:
	var document := _argument("--document=")
	if document.is_empty():
		printerr("Give the exported document: -- --document=PATH")
		quit(2)
		return
	var failures := 0
	var loaded := BookLoader.load_file(document)
	if loaded.is_ok():
		print("BookLoader: accepted %s (%s, %d pages)." % [loaded.book.id, loaded.book.type, loaded.book.page_count()])
		for page in loaded.book.pages:
			print("  %d. %s  %s%s" % [page.page_number, page.id, page.heading,
				"  [illustration %s]" % page.illustration if not page.illustration.is_empty() else ""])
	else:
		failures += 1
		for message in loaded.errors:
			printerr("BookLoader: " + message)
	var library := LibraryLoader.single_book(document)
	if library.is_ok():
		print("LibraryLoader.single_book (the --book= entrypoint): accepted.")
	else:
		failures += 1
		for message in library.errors:
			printerr("LibraryLoader: " + message)
	var expect := _argument("--expect=")
	if not expect.is_empty():
		var errors: PackedStringArray = []
		var draft := BookmakerDraft.open_draft(expect, errors)
		if draft == null:
			failures += 1
			printerr("\n".join(errors))
		elif FileAccess.get_file_as_string(document) != draft.export_text():
			failures += 1
			printerr("The export differs from the draft %s." % expect)
		else:
			print("The export is exactly the draft's document.")
	print("PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)


func _argument(prefix: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(prefix):
			return argument.trim_prefix(prefix)
	return ""
