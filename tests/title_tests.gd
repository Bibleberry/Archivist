class_name TitleTests
extends RefCounted
## Build 017 (the threshold): the title screen, save slots and the way back to the title.
## Catalog: slot paths and policy, legacy ordinary slot, states (empty, readable,
## recoverable, damaged, newer, other content), labels and their sanitizing, a damaged
## slots.json, nothing written by looking. App: the acceptance path from no saves (new
## game, an action, back to title, continue, a second slot, switching, independent
## progress, a restart), replacement only after confirmation and never by deletion, a
## failed replacement, recovery from a backup through the office, repeated input,
## a failed save on the way out, and command-line bypass. Every slot lives under
## user://test_runs/; the ordinary slot is never touched (the runner checks it).

const ROOT := "user://test_runs/title/"

var t


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	var folder_before := ArchivistApp.slot_folder
	_test_paths_and_labels()
	_test_bypass_rules()
	_test_states_and_read_only()
	await _test_acceptance_path()
	await _test_replace_needs_confirmation()
	await _test_recovery_through_office()
	await _test_repeated_input()
	await _test_save_failure_on_the_way_out()
	await _test_bypass_launch()
	ArchivistApp.slot_folder = folder_before


func _folder(name: String) -> String:
	var path := ROOT + name + "/"
	t._remove_tree(path.trim_suffix("/"))
	DirAccess.make_dir_recursive_absolute(path)
	return path


## Slots are read as the title reads them: against the game's library (Build 029: the
## integrated campaign, which continues the classic library's saves).
func _validate() -> Callable:
	return SaveCodec.decode.bind(LibraryLoader.load_file(ArchivistApp.game_library_path))


func _snapshot(folder: String) -> Dictionary:
	var state := {}
	for file in DirAccess.get_files_at(folder):
		state[file] = FileAccess.get_md5(folder + file)
	return state


func _new_app(folder: String, args: PackedStringArray = []) -> ArchivistApp:
	ArchivistApp.slot_folder = folder
	t.root.size = t.BASE_SIZE
	var app: ArchivistApp = load("res://scenes/app/archivist_app.tscn").instantiate()
	app.arguments = args
	t.root.add_child(app)
	await t._frames(3)
	return app


func _close_app(app: ArchivistApp) -> void:
	app.queue_free()
	await t._frames(2)


func _confirm_dialog(app: ArchivistApp, label := "") -> void:
	app.title.dialog_field.text = label
	await t.click_visible(app.title.dialog_confirm)
	await t._frames(4)


func _to_title(app: ArchivistApp) -> void:
	await t.click_visible(app.office.title_button)
	await t._frames(4)


# --- Catalog --------------------------------------------------------------------

func _test_paths_and_labels() -> void:
	var catalog := SlotCatalog.new("user://", Callable())
	t._check(catalog.path_for(1) == HistorianOffice.DEFAULT_SAVE_PATH, "slot 1 is the ordinary save slot of earlier builds")
	t._check(catalog.path_for(0) == "" and catalog.path_for(SlotCatalog.SLOT_COUNT + 1) == "" and catalog.path_for(-1) == "",
		"numbers that are not slots have no path")
	var folder := _folder("labels")
	catalog = SlotCatalog.new(folder, Callable())
	t._check(catalog.set_label(2, "  ../../evil\n\tname" + char(1) + "  ") == OK, "a label is saved")
	t._check(catalog.label_for(2) == "../../evil name", "a label loses control characters and extra spaces")
	t._check(catalog.path_for(2) == folder + "save_slot_2.json", "a label never changes a slot's path")
	t._check(catalog.set_label(9, "x") != OK and catalog.mark_played(0) != OK, "labels and play records refuse non-slots")
	catalog.set_label(3, "x".repeat(200))
	t._check(catalog.label_for(3).length() == SlotCatalog.LABEL_MAX_LENGTH, "labels are cut to the maximum length")
	catalog.set_label(3, "   ")
	t._check(catalog.label_for(3) == "", "a blank label clears it")
	catalog.mark_played(2)
	var reread := SlotCatalog.new(folder, Callable())
	t._check(reread.label_for(2) == "../../evil name" and reread.last_played() == 2, "labels and the last slot survive a restart")
	t._check(DirAccess.get_files_at(folder.trim_suffix("/")) == PackedStringArray(["slots.json"]), "only slots.json was written")
	# A damaged slots.json is ignored, never fatal.
	var file := FileAccess.open(folder + "slots.json", FileAccess.WRITE)
	file.store_string("{\"format\": 1, \"labels\": {\"2\": 5, \"7\": \"x\", \"1\": \"ok\"}, \"last_played\": \"../2\"")
	file.close()
	var damaged := SlotCatalog.new(folder, Callable())
	t._check(damaged.label_for(1) == "" and damaged.last_played() == 0 and not damaged.catalog_problem.is_empty(),
		"a truncated slots.json is ignored")
	file = FileAccess.open(folder + "slots.json", FileAccess.WRITE)
	file.store_string("{\"format\": 1, \"labels\": {\"2\": 5, \"7\": \"x\", \"1\": \"ok\"}, \"last_played\": \"2\"}")
	file.close()
	var odd := SlotCatalog.new(folder, Callable())
	t._check(odd.label_for(1) == "ok" and odd.label_for(2) == "" and odd.last_played() == 0,
		"only well-formed labels of real slots are read")
	t._check(ArchivistApp.is_safe_folder("user://demo/") and not ArchivistApp.is_safe_folder("user://../x/")
		and not ArchivistApp.is_safe_folder("res://") and not ArchivistApp.is_safe_folder("/tmp/"),
		"--slot-folder accepts only user:// folders without parent references")


func _test_bypass_rules() -> void:
	for args: PackedStringArray in [["--save=user://x.json"], ["--no-save"], ["--library=res://l.json"],
			["--book=res://b.json"], ["--artifact=res://a.json"], ["--fast-arrivals", "--no-save"]]:
		t._check(ArchivistApp.bypasses_title(args), "%s bypasses the title" % " ".join(args))
	for args: PackedStringArray in [[], ["--fast-arrivals"], ["--reduced-motion"], ["--arrival-seconds=3"],
			["--slot-folder=user://d/"], ["--saved"]]:
		t._check(not ArchivistApp.bypasses_title(args), "%s keeps the title" % " ".join(args))


func _test_states_and_read_only() -> void:
	var folder := _folder("states")
	var catalog := SlotCatalog.new(folder, _validate())
	var infos := catalog.describe_all()
	t._check(infos.size() == SlotCatalog.SLOT_COUNT and infos.all(func(i: SlotCatalog.SlotInfo) -> bool: return i.is_empty()),
		"with no files every slot is empty")
	t._check(SlotCatalog.continue_slot(infos, 0) == 0 and SlotCatalog.first_empty(infos) == 1, "nothing to continue; slot 1 is free")

	# Slot 1: a legacy (Build 011) save; slot 2: unreadable with a good backup; slot 3: unreadable, no backup.
	DirAccess.copy_absolute("res://tests/fixtures/save_build011_seated_notebook.json", folder + "save_slot_1.json")
	DirAccess.copy_absolute("res://tests/fixtures/playtest_build013.json", folder + "save_slot_2.backup.json")
	_write(folder + "save_slot_2.json", "{\"save_version\": 11, \"progress\": ")
	_write(folder + "save_slot_3.json", "not json at all")
	var before := _snapshot(folder)
	infos = catalog.describe_all()
	t._check(infos[0].state == SlotCatalog.State.READY and infos[0].day >= 1, "a save from an earlier build is recognized and readable")
	t._check(infos[1].state == SlotCatalog.State.RECOVERABLE and infos[1].day == 3, "a damaged save with a good backup is recoverable, at the backup's day")
	t._check(infos[2].state == SlotCatalog.State.DAMAGED and not infos[2].problems.is_empty(), "a damaged save without a backup is reported as such")
	t._check(TitleScreen.slot_text(infos[2]).contains("cannot be read"), "the damaged slot is described plainly")
	t._check(SlotCatalog.continue_slot(infos, 3) != 3, "Continue never picks a slot it cannot resume")
	t._check(SlotCatalog.continue_slot(infos, 2) == 2, "Continue picks the slot played last when it can be resumed")
	t._check(SlotCatalog.first_empty(infos) == 0, "no slot is free")

	# Newer and other-content saves are left alone.
	var newer: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/playtest_build013.json"))
	newer["save_version"] = SaveCodec.SAVE_VERSION + 1
	_write(folder + "save_slot_3.json", JSON.stringify(newer))
	t._check(catalog.describe(3).state == SlotCatalog.State.NEWER, "a save from a newer version is reported as newer")
	newer["save_version"] = SaveCodec.SAVE_VERSION
	newer["library_id"] = "some_other_library"
	_write(folder + "save_slot_3.json", JSON.stringify(newer))
	t._check(catalog.describe(3).state == SlotCatalog.State.OTHER_CONTENT, "a save for other content is reported as such")
	before = _snapshot(folder)
	catalog.describe_all()
	SlotCatalog.new(folder, _validate()).describe_all()
	t._check(_snapshot(folder) == before, "reading the slots changes no file")


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


# --- App ------------------------------------------------------------------------

func _test_acceptance_path() -> void:
	var folder := _folder("acceptance")
	var app := await _new_app(folder)
	t._check(app.title != null and app.office == null, "the game starts at the title")
	t._check(not app.title.continue_button.visible and not app.title.load_button.visible and app.title.new_button.visible,
		"with no saves only New game (and Quit) are offered")
	t._check(DirAccess.get_files_at(folder.trim_suffix("/")).is_empty(), "opening the title wrote nothing")

	# New game with no saves: name it and begin in slot 1.
	await t.click_visible(app.title.new_button)
	await t._frames(2)
	t._check(app.title.is_dialog_open(), "New game asks for an optional name")
	await _confirm_dialog(app, "First")
	t._check(app.office != null and app.title == null, "the office opens")
	t._check(app.office.save_path == folder + "save_slot_1.json" and app.current_slot == 1, "the office saves to slot 1")
	t._check(app.office.title_button != null and app.office.title_button.is_visible_in_tree(), "the office offers a way back to the title")
	t._check(not FileAccess.file_exists(folder + "save_slot_1.json"), "a new game writes no save before its first action")

	# An action, then back to the title: the save is written on the way.
	app.office.session.begin_night(1)
	await _to_title(app)
	t._check(app.office == null and app.title != null, "Title returns to the title screen")
	var slot1 := SlotCatalog.new(folder, _validate()).describe(1)
	t._check(slot1.state == SlotCatalog.State.READY and slot1.phase == ProgressState.PHASE_NIGHT, "the action was saved")
	t._check(app.title.continue_button.visible and app.title.continue_detail.text.contains("First")
		and app.title.continue_detail.text.contains("Monday, evening"), "Continue names the slot and its day")

	# Continue resumes it.
	await t.click_visible(app.title.continue_button)
	await t._frames(4)
	t._check(app.office != null and app.office.session.is_night() and app.current_slot == 1, "Continue resumes slot 1 where it was")
	var slot1_files := _snapshot(folder)
	await _to_title(app)

	# A second game in slot 2.
	await t.click_visible(app.title.new_button)
	await t._frames(2)
	t._check(not app.title.is_dialog_open() and app.title.page == &"slots", "with a save present, New game lists the slots")
	t._check(app.title.row_action(1).text == "Replace…" and app.title.row_action(2).text == "Begin here", "a used slot offers replacement, a free one a beginning")
	await t.click_visible(app.title.row_action(2))
	await t._frames(2)
	await _confirm_dialog(app, "Second")
	t._check(app.current_slot == 2 and not app.office.session.is_night(), "slot 2 starts a fresh game")
	app.office.session.begin_night(1)
	app.office.session.advance_day(1)
	await t._frames(2)
	var slot1_md5 := FileAccess.get_md5(folder + "save_slot_1.json")
	t._check(slot1_md5 == slot1_files["save_slot_1.json"], "playing slot 2 never writes slot 1")
	await _to_title(app)
	t._check(app.title.continue_target() == 2, "Continue now resumes the slot played last")

	# Switch to slot 1 via Load game.
	await t.click_visible(app.title.load_button)
	await t._frames(2)
	t._check(app.title.row_detail(1).contains("Monday, evening") and app.title.row_detail(2).contains("Tuesday, daytime"),
		"the slot list shows each slot's own progress")
	t._check(app.title.row_for(3) != null and app.title.row_action(3).disabled, "an empty slot cannot be opened")
	await t.click_visible(app.title.row_action(1))
	await t._frames(4)
	t._check(app.current_slot == 1 and app.office.session.progress.day == 1 and app.office.session.is_night(),
		"slot 1 kept its own progress")
	await _to_title(app)

	# Rename slot 2 from the list.
	await t.click_visible(app.title.load_button)
	await t._frames(2)
	await t.click_visible(app.title.row_rename(2))
	await t._frames(2)
	await _confirm_dialog(app, "Renamed")
	t._check(app.title.row_for(2).find_child("Name", true, false).text == "Renamed", "a slot can be renamed")
	t._check(app.title.go_back() and app.title.page == &"main", "Back returns to the main menu")

	# Restart the application.
	await _close_app(app)
	app = await _new_app(folder)
	t._check(app.title.continue_target() == 1 and app.title.continue_detail.text.contains("First"),
		"after a restart Continue resumes the slot played last")
	t._check(app.title.info_for(2).label == "Renamed" and app.title.info_for(2).day == 2, "labels and progress survive a restart")
	await _close_app(app)


func _test_replace_needs_confirmation() -> void:
	var folder := _folder("replace")
	DirAccess.copy_absolute("res://tests/fixtures/playtest_build013.json", folder + "save_slot_1.json")
	DirAccess.copy_absolute("res://tests/fixtures/playtest_build012.json", folder + "save_slot_2.json")
	DirAccess.copy_absolute("res://tests/fixtures/playtest_build012.json", folder + "save_slot_3.json")
	var app := await _new_app(folder)
	var before := _snapshot(folder)
	await t.click_visible(app.title.new_button)
	await t._frames(2)
	await t.click_visible(app.title.row_action(1))
	await t._frames(2)
	t._check(app.title.is_dialog_open() and app.title.dialog_title.text.begins_with("Replace"), "replacing a slot asks first")
	await t.click_visible(app.title.dialog_cancel)
	await t._frames(2)
	t._check(not app.title.is_dialog_open() and app.office == null and _snapshot(folder) == before, "Cancel changes nothing")

	# A replacement that cannot move the old files aside starts nothing.
	app.catalog.fail_step = &"reset_backup"
	DirAccess.copy_absolute("res://tests/fixtures/playtest_build013.json", folder + "save_slot_1.backup.json")
	before = _snapshot(folder)
	await t.click_visible(app.title.row_action(1))
	await t._frames(2)
	await _confirm_dialog(app)
	t._check(app.office == null and app.title.is_dialog_open() and app.title.dialog_title.text == "Could not replace the slot",
		"a failed replacement says so and starts nothing")
	t._check(_snapshot(folder) == before, "a failed replacement leaves every file as it was")
	await t.click_visible(app.title.dialog_confirm)
	await t._frames(2)

	app.catalog.fail_step = &""
	await t.click_visible(app.title.row_action(1))
	await t._frames(2)
	await _confirm_dialog(app, "Fresh")
	t._check(app.office != null and app.current_slot == 1 and app.office.session.progress.day == 1, "the replaced slot starts a new game")
	t._check(FileAccess.file_exists(folder + "save_slot_1.reset.json") and FileAccess.file_exists(folder + "save_slot_1.backup.reset.json"),
		"the old files were moved aside, not deleted")
	t._check(FileAccess.get_md5(folder + "save_slot_2.json") == before["save_slot_2.json"], "other slots are not affected")
	await _close_app(app)


func _test_recovery_through_office() -> void:
	var folder := _folder("recovery")
	DirAccess.copy_absolute("res://tests/fixtures/playtest_build013.json", folder + "save_slot_2.backup.json")
	_write(folder + "save_slot_2.json", "{\"save_version\": 11, \"progr")
	_write(folder + "save_slot_3.json", "{}")
	var app := await _new_app(folder)
	t._check(app.title.continue_target() == 2, "a recoverable slot can be continued")
	await t.click_visible(app.title.continue_button)
	await t._frames(4)
	t._check(app.office.save_notice_text().contains("restored from its backup"), "the office restores the backup and says so")
	t._check(FileAccess.file_exists(folder + "save_slot_2.unreadable.json"), "the unreadable file is kept aside")
	t._check(app.office.session.progress.day == 3, "the backup's game is resumed")
	await t.click_visible(app.office.save_notice_button(0))
	await _to_title(app)
	t._check(app.title.info_for(2).state == SlotCatalog.State.READY, "the recovered slot is readable again")

	# A slot with nothing usable opens to the existing choice, which changes nothing by itself.
	var before := FileAccess.get_md5(folder + "save_slot_3.json")
	await t.click_visible(app.title.load_button)
	await t._frames(2)
	t._check(not app.title.row_action(3).disabled, "a damaged slot can still be opened, to choose what to do")
	await t.click_visible(app.title.row_action(3))
	await t._frames(4)
	t._check(app.office.save_notice_text().contains("could not be read"), "the office offers its recovery choice")
	await t.click_visible(app.office.save_notice_button(0))  # Play without saving
	await t._frames(2)
	app.office.session.begin_night(1)
	await _to_title(app)
	t._check(FileAccess.get_md5(folder + "save_slot_3.json") == before, "playing without saving left the damaged file untouched")
	await _close_app(app)


func _test_repeated_input() -> void:
	var folder := _folder("repeat")
	DirAccess.copy_absolute("res://tests/fixtures/playtest_build013.json", folder + "save_slot_1.json")
	var app := await _new_app(folder)
	var title := app.title
	var chosen := [0]
	title.slot_chosen.connect(func(_slot: int) -> void: chosen[0] += 1)
	title.continue_button.pressed.emit()
	title.continue_button.pressed.emit()
	title.choose(1)
	await t._frames(4)
	t._check(chosen[0] == 1, "repeated presses choose only once")
	t._check(app.get_children().filter(func(n: Node) -> bool: return n is HistorianOffice).size() == 1, "only one office opens")
	app._on_slot_chosen(1)
	t._check(app.get_children().filter(func(n: Node) -> bool: return n is HistorianOffice).size() == 1, "a late choice opens no second office")
	app.office.return_to_title()
	app.office.return_to_title()
	await t._frames(4)
	t._check(app.office == null and app.get_children().filter(func(n: Node) -> bool: return n is TitleScreen).size() == 1,
		"repeated Title presses return once")
	await _close_app(app)


func _test_save_failure_on_the_way_out() -> void:
	var folder := _folder("failure")
	var app := await _new_app(folder)
	await t.click_visible(app.title.new_button)
	await t._frames(2)
	await _confirm_dialog(app)
	var office := app.office
	office.autosaver.store.fail_step = &"temp"
	office.session.begin_night(1)
	await t._frames(2)
	t._check(office.autosaver.last_error != OK, "the save failed")
	await t.click_visible(office.title_button)
	await t._frames(3)
	t._check(app.office == office and office.save_notice_text().contains("could not be saved"),
		"leaving with a failed save stays and explains")
	await t.click_visible(office.save_notice_button(0))  # Stay
	await t._frames(3)
	t._check(app.office == office, "Stay keeps the player in the office")
	office.autosaver.store.fail_step = &""
	await t.click_visible(office.title_button)
	await t._frames(4)
	t._check(app.office == null and SlotCatalog.new(folder, _validate()).describe(1).phase == ProgressState.PHASE_NIGHT,
		"once saving works again, Title saves and leaves")

	await t.click_visible(app.title.continue_button)
	await t._frames(4)
	office = app.office
	office.autosaver.store.fail_step = &"temp"
	office.session.advance_day(1)
	await t._frames(2)
	await t.click_visible(office.title_button)
	await t._frames(3)
	await t.click_visible(office.save_notice_button(1))  # Leave without saving
	await t._frames(4)
	var info := SlotCatalog.new(folder, _validate()).describe(1)
	t._check(app.office == null and info.day == 1 and info.phase == ProgressState.PHASE_NIGHT,
		"Leave without saving leaves, keeping the last good save")
	await _close_app(app)


func _test_bypass_launch() -> void:
	var folder := _folder("bypass")
	var app := await _new_app(folder, ["--no-save"])
	t._check(app.title == null and app.office != null, "a developer launch opens the office directly")
	t._check(not app.office.title_return_enabled and app.office.title_button == null and not app.office.return_to_title(),
		"a developer launch has no title control")
	t._check(DirAccess.get_files_at(folder.trim_suffix("/")).is_empty(), "a developer launch wrote no slot file")
	await _close_app(app)
	var office: HistorianOffice = await t._new_office("")
	t._check(office.title_button == null, "opening the office scene directly shows no title control")
	await t._free(office)
