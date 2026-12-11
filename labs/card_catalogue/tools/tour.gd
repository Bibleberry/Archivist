extends SceneTree
## Takes a scripted screenshot walk-through of the catalogue into a folder, then quits.
## Needs a display (for example xvfb-run). From the repository root:
##
##   xvfb-run -a godot --path labs/card_catalogue --rendering-driver opengl3 --script res://tools/tour.gd -- --out=/some/dir

var _out := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.get_slice("=", 1)
	if _out.is_empty():
		printerr("Give --out=DIR")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _shot(name: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	print("saved ", name)


func _run() -> void:
	var app: CatalogueApp = (load("res://catalogue.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await _shot("01_desk")
	app.open_catalogue()
	app.jump_to_guide("E")
	app.select_card(app.selected + 1)
	await _shot("02_titles")
	app.set_file(CatalogueIndex.AUTHOR)
	app.jump_to_guide("H")
	await _shot("03_authors")
	app.set_file(CatalogueIndex.SUBJECT)
	app.jump_to_guide("W")
	await _shot("04_subjects")
	app.search("gems")
	await _shot("05_no_results")
	app.state.open_parcel("parcel_demo_1")
	app.search("gems")
	app.select_card(0)
	await _shot("06_new_arrival")
	app.find_selected()
	await _shot("07_found_on_shelf")
	app.back_to_catalogue()
	app.change_text_size(2)
	await _shot("08_larger_text")
	app.queue_free()
	await process_frame
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(800, 400)
	var narrow: CatalogueApp = (load("res://catalogue.tscn") as PackedScene).instantiate()
	root.add_child(narrow)
	narrow.open_catalogue()
	await _shot("09_narrow")
	narrow.select_card(2)
	await _shot("10_narrow_card")
	quit()
