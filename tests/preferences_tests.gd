class_name PreferencesTests
extends RefCounted
## Build 022 (the player's preferences): the preferences model (defaults, clamping,
## wrong types, unknown values, versions), the store (fresh, round trip, unreadable and
## newer files left alone until a change and then moved aside, refused object syntax,
## injected write failures leaving the old file), command-line overrides never written
## back, the audio adapter with missing buses and with the workshop's demo buses, and
## the office: options from the seated view and with F10 over an open reader, changes
## applied live (reading text, motion, the knock) and persisted to the next launch,
## restore defaults with its confirmation, a write failure shown to the player, no
## knock while the options are open, keyboard focus, a narrow window, and the game save
## untouched by all of it. The workshop: demo buses added and removed, levels applied,
## reduced motion. Headless audio is the dummy driver: levels are checked on the buses,
## nothing here is heard.

const HANDLING := &"book_demo_handling_old_books"
const WORKSHOP := "res://scenes/options/options_workshop.tscn"

var t


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_test_model()
	_test_store()
	_test_overrides()
	_test_sound_levels()
	await _test_office_options()
	await _test_office_persistence_and_defaults()
	await _test_write_failure_in_office()
	await _test_narrow_and_keyboard()
	await _test_workshop()
	BookReader.text_offset = 0
	ScriptureReader.text_offset = 0
	_remove(PlayerPreferences.default_path)


func _dir(name: String) -> String:
	var path: String = t.save_slot("prefs_" + name)
	return path.get_base_dir()


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _remove(path: String) -> void:
	for candidate in [path, path.get_basename() + ".tmp"]:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(candidate)


# --- Model -------------------------------------------------------------------------

func _test_model() -> void:
	var prefs := Preferences.new()
	t._check(prefs.volume[&"Master"] == 80 and prefs.volume[&"Music"] == 70 and not prefs.muted[&"SFX"]
		and not prefs.reduced_motion and prefs.text_size == &"standard" and prefs.window_mode == Preferences.WINDOWED,
		"preferences start at their documented defaults")
	prefs.set_volume(&"SFX", 140)
	prefs.muted[&"Music"] = true
	prefs.text_size = &"largest"
	prefs.reduced_motion = true
	prefs.window_mode = Preferences.FULLSCREEN
	t._check(prefs.volume[&"SFX"] == 100, "a volume is kept within 0-100")
	var back := Preferences.from_config(prefs.to_config())
	t._check(back.problems.is_empty() and back.preferences.equals(prefs), "preferences round-trip through their file format")
	t._check(prefs.volume_db(&"Music") == -80.0 and absf(prefs.volume_db(&"SFX")) < 0.01, "mute is silence; 100% is 0 dB")
	t._check(prefs.text_offset() == 2 and Preferences.new().text_offset() == 0, "text size is a step from each reader's standard")

	var config := ConfigFile.new()
	config.set_value("preferences", "version", 1)
	config.set_value("audio", "master_volume", 250)
	config.set_value("audio", "music_volume", -5)
	config.set_value("audio", "ambience_volume", "loud")
	config.set_value("audio", "sfx_volume", 42.6)
	config.set_value("audio", "sfx_muted", "yes")
	config.set_value("motion", "reduced_motion", 1)
	config.set_value("reading", "text_size", "enormous")
	config.set_value("display", "window_mode", "exclusive")
	var parsed := Preferences.from_config(config)
	var p := parsed.preferences
	t._check(p.volume[&"Master"] == 100 and p.volume[&"Music"] == 0 and p.volume[&"Ambience"] == 70 and p.volume[&"SFX"] == 43,
		"out-of-range volumes are clamped, wrong types reset, fractions rounded")
	t._check(not p.muted[&"SFX"] and not p.reduced_motion and p.text_size == &"standard" and p.window_mode == Preferences.WINDOWED,
		"unknown or mistyped settings fall back to their defaults")
	t._check(parsed.problems.size() == 7 and not parsed.unsupported, "each repaired setting is reported (%d)" % parsed.problems.size())

	var empty := Preferences.from_config(ConfigFile.new())
	t._check(empty.preferences.is_default() and empty.problems.size() == 1, "a file with nothing in it gives the defaults (no version noted)")
	var newer := ConfigFile.new()
	newer.set_value("preferences", "version", Preferences.VERSION + 1)
	newer.set_value("reading", "text_size", "largest")
	var future := Preferences.from_config(newer)
	t._check(future.unsupported and future.preferences.is_default(), "a newer version's file is not interpreted")


# --- Store -------------------------------------------------------------------------

func _test_store() -> void:
	var dir := _dir("store")
	var path := dir + "/preferences.cfg"
	var store := PreferencesStore.new(path)
	var loaded := store.load_preferences()
	t._check(loaded.status == PreferencesStore.Status.FRESH and loaded.preferences.is_default() and not FileAccess.file_exists(path),
		"no file: defaults, and loading creates nothing")
	var prefs := Preferences.new()
	prefs.text_size = &"larger"
	prefs.set_volume(&"Ambience", 15)
	t._check(store.write(prefs) == "" and FileAccess.file_exists(path) and not FileAccess.file_exists(store.temp_path),
		"a write replaces the file and leaves no temporary file")
	loaded = PreferencesStore.new(path).load_preferences()
	t._check(loaded.status == PreferencesStore.Status.LOADED and loaded.preferences.equals(prefs), "what was written is read back")

	# Injected failures: the previous file stays exactly as it was.
	var before := FileAccess.get_file_as_string(path)
	var changed := prefs.copy()
	changed.reduced_motion = true
	for step: StringName in [&"temp", &"verify", &"replace"]:
		store.fail_step = step
		var error := store.write(changed)
		t._check(error.contains("could not be saved") and FileAccess.get_file_as_string(path) == before
			and not FileAccess.file_exists(store.temp_path), "a failed write (%s) leaves the previous file and says so" % step)
	store.fail_step = &""

	# A file that cannot be parsed: left alone until a change, then moved aside.
	var garbage := "[audio\nmaster_volume = = 3\n"
	_write(path, garbage)
	store = PreferencesStore.new(path)
	loaded = store.load_preferences()
	t._check(loaded.status == PreferencesStore.Status.UNREADABLE and loaded.preferences.is_default() and not loaded.problems.is_empty()
		and FileAccess.get_file_as_string(path) == garbage, "an unreadable file gives defaults and is not touched by loading")
	store.fail_step = &"aside"
	t._check(store.write(prefs).contains("moved aside") and FileAccess.get_file_as_string(path) == garbage,
		"if it cannot be moved aside, nothing is written")
	store.fail_step = &""
	t._check(store.write(prefs) == "" and FileAccess.get_file_as_string(dir + "/preferences.unreadable.cfg") == garbage
		and PreferencesStore.new(path).load_preferences().preferences.equals(prefs),
		"the first change keeps the unreadable file aside and writes a good one")
	_write(path, garbage)
	store = PreferencesStore.new(path)
	store.load_preferences()
	store.write(prefs)
	t._check(FileAccess.get_file_as_string(dir + "/preferences.unreadable.2.cfg") == garbage, "an earlier set-aside file is never overwritten")

	# Object syntax is refused rather than parsed.
	_write(path, "[preferences]\nversion=1\n[audio]\nmaster_volume=Object(Node,\"name\":\"x\")\n")
	t._check(PreferencesStore.new(path).load_preferences().status == PreferencesStore.Status.UNREADABLE,
		"object constructors in the file are refused")

	# A newer version's file: defaults, kept as it was, set aside on change.
	var newer := "[preferences]\nversion=99\n[reading]\ntext_size=\"largest\"\n"
	_write(path, newer)
	store = PreferencesStore.new(path)
	loaded = store.load_preferences()
	t._check(loaded.status == PreferencesStore.Status.UNSUPPORTED and loaded.preferences.is_default()
		and FileAccess.get_file_as_string(path) == newer, "a newer version's file gives defaults and is left as it was")
	store.write(prefs)
	t._check(FileAccess.get_file_as_string(dir + "/preferences.unsupported.cfg") == newer, "and is kept aside once the player changes something")

	# Repaired: usable with defaults where needed.
	_write(path, "[preferences]\nversion=1\n[audio]\nmusic_volume=500\n")
	loaded = PreferencesStore.new(path).load_preferences()
	t._check(loaded.status == PreferencesStore.Status.REPAIRED and loaded.preferences.volume[&"Music"] == 100,
		"a file with a bad value is used, with that value repaired")


# --- Overrides -----------------------------------------------------------------------

func _test_overrides() -> void:
	var dir := _dir("overrides")
	var controller := PlayerPreferences.new()
	controller.setup(dir + "/p.cfg", PackedStringArray(["--reduced-motion"]), PackedStringArray(["--resolution", "800x360"]))
	t._check(controller.reduced_motion_forced and controller.effective().reduced_motion and not controller.preferences.reduced_motion,
		"--reduced-motion is in force without changing the stored choice")
	t._check(not controller.window_locked_reason.is_empty() and not controller.can_change_window(),
		"a window set on the command line is not changed by the preference")
	var updated := controller.preferences.copy()
	updated.set_volume(&"Music", 30)
	controller.change(updated)
	var stored := PreferencesStore.new(dir + "/p.cfg").load_preferences().preferences
	t._check(stored.volume[&"Music"] == 30 and not stored.reduced_motion, "saving under an override writes the player's own choice, not the override")
	controller.free()

	var chosen := PlayerPreferences.new()
	chosen.setup("", PackedStringArray(["--preferences=user://test_runs/prefs_overrides/other.cfg"]), PackedStringArray())
	t._check(chosen.store.path == "user://test_runs/prefs_overrides/other.cfg" and chosen.window_locked_reason.is_empty(),
		"--preferences= chooses another file")
	chosen.free()
	var refused := PlayerPreferences.new()
	refused.setup("", PackedStringArray(["--preferences=/etc/passwd"]), PackedStringArray())
	t._check(refused.store.path == PlayerPreferences.default_path, "a --preferences= path outside user:// is refused")
	refused.free()


# --- Audio ---------------------------------------------------------------------------

func _test_sound_levels() -> void:
	var original_layout := AudioServer.generate_bus_layout()
	AudioServer.bus_count = 1
	var prefs := Preferences.new()
	prefs.set_volume(&"Master", 50)
	prefs.set_volume(&"SFX", 25)
	var missing := SoundLevels.apply(prefs)
	t._check(missing == ([&"Music", &"Ambience", &"SFX"] as Array[StringName]), "missing buses are reported, not created")
	t._check(AudioServer.bus_count == 1 and is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.5)),
		"Master takes its level")
	var player := AudioStreamPlayer.new()
	SoundLevels.route(player, &"SFX", -4.0, prefs)
	t._check(player.bus == &"Master" and is_equal_approx(player.volume_db, -4.0 + linear_to_db(0.25)),
		"with no SFX bus, a sound effect goes to Master at the sound effects level")
	prefs.muted[&"SFX"] = true
	SoundLevels.route(player, &"SFX", -4.0, prefs)
	t._check(player.volume_db <= -80.0, "a muted sound effects level silences it")
	prefs.muted[&"Master"] = true
	SoundLevels.apply(prefs)
	t._check(AudioServer.is_bus_mute(0), "muting all sound mutes Master")

	var added := SoundLevels.add_demo_buses()
	SoundLevels.apply(prefs)
	SoundLevels.route(player, &"SFX", -4.0, prefs)
	var sfx := AudioServer.get_bus_index(&"SFX")
	t._check(added.size() == 3 and player.bus == &"SFX" and player.volume_db == -4.0 and AudioServer.is_bus_mute(sfx)
		and AudioServer.get_bus_send(sfx) == &"Master", "with the agreed buses present, levels go on the buses")
	for bus in added:
		AudioServer.remove_bus(AudioServer.get_bus_index(bus))
	player.free()
	AudioServer.set_bus_layout(original_layout)


# --- Office --------------------------------------------------------------------------

func _slot_bytes(path: String) -> String:
	return FileAccess.get_md5(path) if FileAccess.file_exists(path) else ""


func _test_office_options() -> void:
	_remove(PlayerPreferences.default_path)
	var seeded := Preferences.new()
	seeded.text_size = &"largest"
	seeded.set_volume(&"SFX", 50)
	PreferencesStore.new(PlayerPreferences.default_path).write(seeded)
	var path: String = t.save_slot("prefs_office")
	var office: HistorianOffice = await t._new_office(path)
	t._check(office.player_preferences.store.path == PlayerPreferences.default_path, "tests use their own preferences file")
	var knock := office.get_node("KnockSound") as AudioStreamPlayer
	var sfx := AudioServer.get_bus_index(&"SFX")
	t._check(knock.bus == &"SFX" and is_equal_approx(knock.volume_db, HistorianOffice.KNOCK_DB)
		and sfx >= 0 and is_equal_approx(AudioServer.get_bus_volume_db(sfx), linear_to_db(0.5)),
		"the knock at the door follows the sound effects level")
	await t.open_board(office)
	t._check(office.open_book(HANDLING), "the book opens from the board")
	await t._frames(2)
	t._check(office.reader.is_open() and office.reader.body_font_size() == BookReader.BODY_FONT_SIZES[4],
		"a book opens at the preferred reading size")
	var page := office.reader.current_page_index()
	office.reader.next_page()
	page = office.reader.current_page_index()
	await t._frames(2)
	var save_before := _slot_bytes(path)

	t._key(KEY_F10)
	await t._frames(2)
	var options := office.options_screen
	t._check(options.is_open() and office.reader.is_open(), "F10 opens the options over the open reader")
	t._check(options.slider(&"Master").has_focus(), "focus starts on the first option")
	t._key(KEY_PAGEDOWN)
	await t._frames(1)
	t._check(office.reader.current_page_index() == page, "the reader beneath takes no keys while the options are open")
	await t.click_visible(options.text_size_button(&"smaller"))
	await t._frames(2)
	t._check(office.reader.body_font_size() == BookReader.BODY_FONT_SIZES[1], "a new reading size applies to the open reader at once")
	await t.click_visible(options.mute_button(&"SFX"))
	await t._frames(1)
	t._check(AudioServer.is_bus_mute(sfx), "muting sound effects silences the knock")
	await t.click_visible(options.motion_button())
	await t._frames(1)
	t._check(office.office_light.reduced_motion and office.get("_reduced_motion") == true, "reduced motion applies to the light and to turning")
	t._check(office.arrivals.advance(1000.0) == &"" , "nobody knocks while the options are open")
	await t.click_visible(options.back_button())
	await t._frames(2)
	t._check(not options.is_open() and office.reader.is_open() and office.reader.current_page_index() == page,
		"Back returns to the reader, still at its page")
	t._check(_slot_bytes(path) == save_before, "changing options does not touch the game save")
	var stored := PreferencesStore.new(PlayerPreferences.default_path).load_preferences().preferences
	t._check(stored.text_size == &"smaller" and stored.muted[&"SFX"] and stored.reduced_motion and stored.volume[&"SFX"] == 50,
		"the changes are written to the preferences file")
	t._check(not FileAccess.get_file_as_string(path).contains("text_size") and not FileAccess.get_file_as_string(path).contains("muted"),
		"no preference is written into the save")
	office.reader.close()
	await t._frames(2)
	await t.back_to_chair(office)

	# From the seated view, by pointer; Escape closes and focus returns to the button.
	office.options_button.grab_focus()
	await t.click_visible(office.options_button)
	await t._frames(2)
	t._check(options.is_open() and not office.is_at_desk(), "the Options button in the seated view opens them; arrivals wait")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	t._check(not options.is_open() and office.is_at_desk() and office.options_button.has_focus(),
		"Escape closes the options and focus returns to where it was")
	await t._free(office)


func _test_office_persistence_and_defaults() -> void:
	var path: String = t.save_slot("prefs_office_2")
	var office: HistorianOffice = await t._new_office(path)
	await t.open_board(office)
	t._check(office.open_book(HANDLING), "the book opens from the board")
	await t._frames(2)
	t._check(office.reader.body_font_size() == BookReader.BODY_FONT_SIZES[1] and office.office_light.reduced_motion,
		"the next launch (another save slot) uses the same preferences")
	var save_before := _slot_bytes(path)
	office.open_options()
	await t._frames(2)
	var options := office.options_screen
	await t.click_visible(options.restore_button())
	await t._frames(2)
	t._check(options.cancel_restore_button().is_visible_in_tree() and not options.restore_button().is_visible_in_tree(),
		"restoring defaults asks first")
	await t.click_visible(options.cancel_restore_button())
	await t._frames(2)
	t._check(not office.player_preferences.preferences.is_default(), "keeping them changes nothing")
	await t.click_visible(options.restore_button())
	await t._frames(2)
	await t.click_visible(options.confirm_restore_button())
	await t._frames(2)
	t._check(office.player_preferences.preferences.is_default()
		and PreferencesStore.new(PlayerPreferences.default_path).load_preferences().preferences.is_default(),
		"restore puts every option back to its default and saves it")
	t._check(office.reader.body_font_size() == BookReader.BODY_FONT_SIZES[BookReader.DEFAULT_FONT_STEP]
		and options.status_text().contains("default"), "the reader returns to its standard size, and the screen says so")
	t._check(_slot_bytes(path) == save_before, "restoring defaults leaves the game save untouched")
	options.close()
	await t._free(office)


func _test_write_failure_in_office() -> void:
	var path: String = t.save_slot("prefs_fail")
	var office: HistorianOffice = await t._new_office(path)
	office.player_preferences.store.fail_step = &"temp"
	office.open_options()
	await t._frames(2)
	var options := office.options_screen
	await t.click_visible(options.mute_button(&"Music"))
	office.player_preferences.flush()
	await t._frames(1)
	t._check(options.status_text().contains("could not be saved") and office.player_preferences.preferences.muted[&"Music"],
		"a failed write is shown on the screen; the choice still applies for this run")
	t._check(PreferencesStore.new(PlayerPreferences.default_path).load_preferences().preferences.is_default(), "and the file is as it was")
	office.player_preferences.store.fail_step = &""
	options.close()
	await t._free(office)
	_remove(PlayerPreferences.default_path)


func _test_narrow_and_keyboard() -> void:
	var path: String = t.save_slot("prefs_narrow")
	var office: HistorianOffice = await t._new_office(path)
	t.root.size = Vector2i(800, 360)
	await t._frames(3)
	office.open_options()
	await t._frames(3)
	var options := office.options_screen
	var view := Rect2(Vector2.ZERO, office.size)
	t._check(t._inside(options.back_button().get_global_rect(), view) and t._inside(options.restore_button().get_global_rect(), view),
		"in a narrow window Back and Restore stay on screen")
	await t.click_visible(options.text_size_button(&"largest"))
	await t.click_visible(options.window_button(Preferences.FULLSCREEN))
	await t._frames(2)
	t._check(options.window_button(Preferences.FULLSCREEN).disabled and options.window_note().contains("no window"),
		"with no desktop window (headless) the window option is shown disabled, with the reason")
	t._check(options.sample_label().get_theme_font_size("font_size") == BookReader.BODY_FONT_SIZES[4]
		and options.sample_label().size.x <= options.size.x, "the sample text shows the chosen size and wraps within the screen")
	# Keyboard only: Tab moves within the options and never into the room beneath.
	options.slider(&"Master").grab_focus()
	var inside := true
	for i in 30:
		t._key(KEY_TAB)
		await t._frames(1)
		var owner := office.get_viewport().gui_get_focus_owner()
		inside = inside and owner != null and options.is_ancestor_of(owner)
	t._check(inside, "Tab cycles through the options without leaving them")
	options.slider(&"Master").grab_focus()
	t._key(KEY_LEFT)
	await t._frames(1)
	t._check(office.player_preferences.preferences.volume[&"Master"] == 75, "a volume can be changed with the arrow keys")
	t._key(KEY_ESCAPE)
	await t._frames(2)
	await t.open_board(office)
	t._check(office.open_book(HANDLING), "the book opens from the board")
	await t._frames(3)
	t._check(office.reader.body_font_size() == BookReader.BODY_FONT_SIZES[4], "the largest reading size in a narrow window")
	var close := office.reader.close_button()
	t._check(close.is_visible_in_tree() and t._inside(close.get_global_rect(), Rect2(Vector2.ZERO, office.size)),
		"the reader keeps its controls on screen at the largest size")
	office.reader.close()
	await t._free(office)
	_remove(PlayerPreferences.default_path)


func _test_workshop() -> void:
	var original_layout := AudioServer.generate_bus_layout()
	AudioServer.bus_count = 1
	var seeded := Preferences.new()
	seeded.set_volume(&"Music", 40)
	seeded.muted[&"Ambience"] = true
	PreferencesStore.new(PlayerPreferences.default_path).write(seeded)
	var workshop: OptionsWorkshop = load(WORKSHOP).instantiate()
	t.root.add_child(workshop)
	await t._frames(3)
	var music := AudioServer.get_bus_index(&"Music")
	t._check(workshop.added_buses.size() == 3 and music >= 0 and is_equal_approx(AudioServer.get_bus_volume_db(music), linear_to_db(0.4))
		and AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Ambience")), "the workshop's demo buses take the stored levels")
	workshop.open_options()
	await t._frames(2)
	t._check(workshop.options_screen.bus_note(&"Music").is_empty(), "with the buses present, no level is explained away")
	await t.click_visible(workshop.options_screen.mute_button(&"Music"))
	t._check(AudioServer.is_bus_mute(music), "muting music in the options mutes the music bus at once")
	workshop.options_screen.close()
	var start := workshop.card_position()
	workshop._move_card()
	await t._frames(1)
	t._check(workshop.card_position() != start and workshop.card_position().x < workshop._card_lane.size.x - 80.0 - 0.5,
		"without reduced motion the card slides")
	workshop.preferences.change(_with_motion(workshop.preferences.preferences, true))
	t._check(workshop.card_position().x == 10.0 or workshop.card_position().x > start.x, "turning reduced motion on finishes any slide")
	workshop._move_card()
	t._check(workshop.card_position().x == 10.0 or workshop.card_position().x >= workshop._card_lane.size.x - 80.5,
		"with reduced motion it moves at once")
	workshop.light.play_twilight()
	t._check(not workshop.light.is_passing() and workshop.light.look == OfficeLight.LAMPLIGHT, "and the evening falls at once")
	workshop.queue_free()
	await t._frames(1)
	t._check(AudioServer.bus_count == 1, "closing the workshop removes its demo buses")
	AudioServer.set_bus_layout(original_layout)
	_remove(PlayerPreferences.default_path)


func _with_motion(prefs: Preferences, on: bool) -> Preferences:
	var copy := prefs.copy()
	copy.reduced_motion = on
	return copy
