extends SceneTree
## Opens an exported document in the real office, through the same single-book
## library the `--book=` option uses, reads each page in the game's reader and
## checks that each illustration is the imported picture. It never saves (a `--book=`
## office is not saved, and the ordinary save slot is refused outright).
##
##   godot --headless --path . --script res://tools/bookmaker/demo/game_trial.gd -- --document=user://bookmaker/demo/exports/book_x/book_x.json
##
## With a display and `--shots=DIR`, it also saves a screenshot of each page.

const OFFICE := "res://scenes/office/historian_office.tscn"

var _shots := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var document := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--document="):
			document = argument.trim_prefix("--document=")
		elif argument.begins_with("--shots="):
			_shots = argument.trim_prefix("--shots=")
	HistorianOffice.ordinary_slot_allowed = false
	HistorianOffice.transition_seconds = 0.0
	HistorianOffice.turn_seconds = 0.0
	ArrivalDirector.automatic_default = false
	await process_frame
	root.size = Vector2i(1152, 648)
	var office: HistorianOffice = load(OFFICE).instantiate()
	office.book_path = document
	root.add_child(office)
	for i in 6:
		await process_frame
	var failures: PackedStringArray = []
	var loaded := BookLoader.load_file(document)
	if not loaded.is_ok():
		failures.append_array(loaded.errors)
	elif not await _open_as_a_player(office, loaded.book):
		failures.append("The office would not open %s from its %s." % [loaded.book.id, loaded.book.storage])
	else:
		for i in loaded.book.page_count():
			var page := office.reader.current_page()
			var shown := "%d. %s" % [page.page_number, page.heading]
			if page.illustration.is_empty():
				print("Read in the game: %s" % shown)
			elif office.reader.has_illustration() and office.reader._illustration.texture != null:
				print("Read in the game: %s, with its plate (%s, %d×%d)" % [shown, page.illustration,
					office.reader._illustration.texture.get_width(), office.reader._illustration.texture.get_height()])
			else:
				failures.append("Page %s shows no picture for %s." % [page.id, page.illustration])
			await _shoot(_shots, "game_page_%d" % page.page_number)
			office.reader.next_page()
	for failure in failures:
		printerr(failure)
	print("PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)


## Turns to where the document is kept and opens it there, as a player would.
func _open_as_a_player(office: HistorianOffice, book: BookData) -> bool:
	await _shoot(_shots, "game_office")
	if book.is_correspondence():
		office.turn_to(OfficeRoom.REAR)
		office.open_inbox()
		await _shoot(_shots, "game_tray")
		return office.open_book(book.id, HistorianOffice.VIEW_INBOX)
	office.turn_to(OfficeRoom.LEFT)
	office.open_shelf()
	await _shoot(_shots, "game_shelf")
	return office.open_book(book.id, HistorianOffice.VIEW_SHELF)


func _shoot(dir: String, name: String) -> void:
	for i in 3:
		await process_frame
	if dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(dir)
	root.get_texture().get_image().save_png(dir.path_join(name + ".png"))
