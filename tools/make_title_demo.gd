extends SceneTree
## Prepares an isolated set of save slots for trying the title screen (Build 017):
##
##   godot --headless --path . --script res://tools/make_title_demo.gd
##   godot --path . -- --slot-folder=user://title_demo/
##
## Writes only under user://title_demo/ (replacing what is there): slot 1 holds the
## Build 013 playtest save (day 3, morning) labelled "Demo morning"; slot 2 holds an
## unreadable save whose backup is the Build 012 playtest save (the office restores it
## and says so); slot 3 is empty. Your ordinary save is never read or written.

const FOLDER := "user://title_demo/"


func _initialize() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		for file in DirAccess.get_files_at(FOLDER):
			DirAccess.remove_absolute(FOLDER + file)
	DirAccess.make_dir_recursive_absolute(FOLDER)
	DirAccess.copy_absolute("res://tests/fixtures/playtest_build013.json", FOLDER + "save_slot_1.json")
	DirAccess.copy_absolute("res://tests/fixtures/playtest_build012.json", FOLDER + "save_slot_2.backup.json")
	var damaged := FileAccess.open(FOLDER + "save_slot_2.json", FileAccess.WRITE)
	damaged.store_string("{\"save_version\": 11, \"progress\": {\"day\": ")  # cut off mid-write
	damaged.close()
	var catalog := SlotCatalog.new(FOLDER, Callable())
	catalog.set_label(1, "Demo morning")
	print("Prepared %s (%s). Run: godot --path . -- --slot-folder=%s" % [FOLDER, ProjectSettings.globalize_path(FOLDER), FOLDER])
	quit(0)
