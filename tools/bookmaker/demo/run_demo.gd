extends SceneTree
## The Bookmaker's end-to-end demonstration: authors a synthetic three-page book with
## a plate and a two-page letter through the editor's own controls, saves both
## drafts, exports them and stages the book's plate for a game trial.
##
##   godot --headless --path . --script res://tools/bookmaker/demo/run_demo.gd
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --script res://tools/bookmaker/demo/run_demo.gd -- --tour=/tmp/bookmaker_tour
##
## Everything is written under user://bookmaker/demo/ (outside the repository), except
## the staged plate, which goes to res://assets/bookmaker_trial/ (ignored by Git). Each
## run exports into a new folder; it prints the commands that open the result in the
## game. `--tour=DIR` also saves screenshots of each step (needs a display).

const DEMO_DIR := "user://bookmaker/demo/"

var _tour := ""
var _shot := 0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--tour="):
			_tour = argument.trim_prefix("--tour=")
	BookmakerFiles.drafts_dir = DEMO_DIR + "drafts/"
	BookmakerFiles.exports_dir = DEMO_DIR + "exports/"
	Bookmaker.confirm_automatically = true
	_run.call_deferred()


func _run() -> void:
	await process_frame
	root.size = Vector2i(1600, 900)
	var ui: Bookmaker = load("res://tools/bookmaker/bookmaker.tscn").instantiate()
	root.add_child(ui)
	await _settle()
	var failures := 0

	BookmakerDemo.author_book(ui, DEMO_DIR + "art")
	ui.select_page(1)
	ui.refresh_checks_and_preview()
	await _capture("01_book_with_plate")
	ui._size_option.select(2)
	ui._apply_preview_size()
	ui._tabs.current_tab = 0
	var report: Dictionary = await ui.check_overflow()
	await _capture("02_narrow_window_text_sizes")
	print("Text sizes at 800×360: ", report)
	ui._size_option.select(0)
	ui._apply_preview_size()
	var book_draft := BookmakerFiles.suggest_draft_path(ui.draft)
	failures += 0 if ui.save_as(book_draft) else 1
	var book := ui.export_to(BookmakerFiles.suggest_export_folder(ui.draft))
	failures += 0 if not book.is_empty() else 1
	var staged := ui.stage_last_export()
	await _capture("03_exported_and_staged")

	BookmakerDemo.author_letter(ui)
	ui._unlocked.button_pressed = true  # Alone in a trial, nothing else would deliver it.
	ui.select_page(0)
	ui.refresh_checks_and_preview()
	await _capture("04_letter")
	var letter_draft := BookmakerFiles.suggest_draft_path(ui.draft)
	failures += 0 if ui.save_as(letter_draft) else 1
	var letter := ui.export_to(BookmakerFiles.suggest_export_folder(ui.draft))
	failures += 0 if not letter.is_empty() else 1

	# Problems the editor reports, on a scratch copy: a duplicated page ID and missing art.
	ui.open_draft(book_draft)
	ui.select_page(2)
	BookmakerDemo.type_line(ui._page_id, str(ui.draft.page(0)["id"]))
	ui.draft.set_page_field(0, "illustration", "res://assets/illustrations/no_such_plate.png")
	ui.refresh_checks_and_preview()
	ui._tabs.current_tab = 1
	await _capture("05_problems")
	ui.draft.dirty = false

	print("")
	print("Book draft:   %s" % ProjectSettings.globalize_path(book_draft))
	print("Book export:  %s" % ProjectSettings.globalize_path(book))
	print("Staged:       %s" % ", ".join(staged))
	print("Letter draft: %s" % ProjectSettings.globalize_path(letter_draft))
	print("Letter export: %s" % ProjectSettings.globalize_path(letter))
	print("")
	print("Next, from the repository folder:")
	for command in BookmakerFiles.trial_commands(book):
		print("  " + command)
	print("  godot --path . -- --book=%s" % letter)
	print("PASS" if failures == 0 else "FAIL (%d steps)" % failures)
	quit(0 if failures == 0 else 1)


func _settle() -> void:
	for i in 4:
		await process_frame


func _capture(name: String) -> void:
	await _settle()
	if _tour.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_tour)
	_shot += 1
	root.get_texture().get_image().save_png(_tour.path_join("%s.png" % name))
