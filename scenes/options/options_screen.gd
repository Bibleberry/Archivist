class_name OptionsScreen
extends Control
## The options screen (Build 022): a modal over whatever is showing, for the player's
## application preferences. Provisional presentation, built from the default theme so
## it can be styled later.
##
## Entry and exit API (for the title screen of Build 017, the office or a workshop):
##   var options := OptionsScreen.new()
##   add_child(options)                     # last, so it draws and takes keys on top
##   options.open(preferences)              # a PlayerPreferences node
##   options.closed.connect(...)            # Back, Escape: focus returns to the opener
## Every change applies at once and is saved shortly after (PlayerPreferences). While
## open, the screen takes every key and pointer event, and its siblings take no focus,
## so nothing underneath (an open reader, the room) is changed or closed.

signal closed

const MAX_WIDTH := 760.0
const SAMPLE_TEXT := "The ink of the second line has faded to brown, but the hand is steady and each letter is clear."

var preferences: PlayerPreferences

var _panel: PanelContainer
var _scroll: ScrollContainer
var _sections: VBoxContainer
var _sliders: Dictionary[StringName, HSlider] = {}
var _level_labels: Dictionary[StringName, Label] = {}
var _mutes: Dictionary[StringName, CheckButton] = {}
var _bus_notes: Dictionary[StringName, Label] = {}
var _motion: CheckButton
var _motion_note: Label
var _text_buttons: Dictionary[StringName, Button] = {}
var _sample: Label
var _display_heading: Label
var _window_buttons: Dictionary[StringName, Button] = {}
var _window_note: Label
var _status: Label
var _test_button: Button
var _test_player: AudioStreamPlayer
var _footer: HBoxContainer
var _confirm: HBoxContainer
var _restore_button: Button
var _back_button: Button
var _confirm_button: Button
var _cancel_button: Button
var _opener: Control
var _covered: Dictionary[Control, Array] = {}
var _updating := false


func _init() -> void:
	name = "OptionsScreen"
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func _ready() -> void:
	resized.connect(_fit_panel)
	_fit_panel()


func is_open() -> bool:
	return visible


## Shows the options for `controller`. The control with focus now gets it back on close.
func open(controller: PlayerPreferences) -> void:
	if preferences and preferences.saved.is_connected(_on_saved):
		preferences.saved.disconnect(_on_saved)
	preferences = controller
	preferences.saved.connect(_on_saved)
	_opener = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	_show_confirm(false)
	_refresh()
	_show_status(_load_message())
	_cover_siblings(true)
	show()
	move_to_front()
	_scroll.scroll_vertical = 0
	_sliders[&"Master"].grab_focus.call_deferred()


func close() -> void:
	if not visible:
		return
	if preferences:
		preferences.flush()
	hide()
	_cover_siblings(false)
	if _test_player:
		_test_player.stop()
	if is_instance_valid(_opener) and _opener.is_visible_in_tree() and _opener.focus_mode != FOCUS_NONE:
		_opener.grab_focus()
	_opener = null
	closed.emit()


func status_text() -> String:
	return _status.text


func slider(bus: StringName) -> HSlider:
	return _sliders.get(bus)


func mute_button(bus: StringName) -> CheckButton:
	return _mutes.get(bus)


func bus_note(bus: StringName) -> String:
	return _bus_notes[bus].text


func motion_button() -> CheckButton:
	return _motion


func motion_note() -> String:
	return _motion_note.text


func text_size_button(size: StringName) -> Button:
	return _text_buttons.get(size)


func sample_label() -> Label:
	return _sample


func window_button(mode: StringName) -> Button:
	return _window_buttons.get(mode)


func window_note() -> String:
	return _window_note.text


func test_sound_button() -> Button:
	return _test_button


func restore_button() -> Button:
	return _restore_button


func confirm_restore_button() -> Button:
	return _confirm_button


func cancel_restore_button() -> Button:
	return _cancel_button


func back_button() -> Button:
	return _back_button


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _confirm.visible:
			_show_confirm(false)
		else:
			close()


func _unhandled_key_input(event: InputEvent) -> void:
	# Key shortcuts beneath (an open reader's Page Down) come before _unhandled_input;
	# the options are added last, so they see them first.
	if visible:
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	# Nothing beneath the options reacts while they are open (an open reader's keys,
	# the room's shortcuts).
	if visible:
		get_viewport().set_input_as_handled()


# --- Building --------------------------------------------------------------------

func _build() -> void:
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0, 0, 0, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.14, 0.13)
	style.border_color = Color(0.55, 0.5, 0.4)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	_panel.add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	margin.add_child(layout)
	var title := Label.new()
	title.text = "Options"
	title.add_theme_font_size_override("font_size", 26)
	layout.add_child(title)
	var subtitle := _note("These settings belong to this computer, not to a game: every save uses them, and no save is changed.")
	layout.add_child(subtitle)
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_scroll)
	_sections = VBoxContainer.new()
	_sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sections.add_theme_constant_override("separation", 10)
	_scroll.add_child(_sections)
	_build_sound()
	_build_motion_and_reading()
	_build_display()
	_status = _note("")
	_status.name = "Status"
	layout.add_child(_status)
	_footer = HBoxContainer.new()
	_footer.add_theme_constant_override("separation", 10)
	layout.add_child(_footer)
	_restore_button = _button("Restore defaults…", "Restore every option to its default")
	_restore_button.pressed.connect(_show_confirm.bind(true))
	_footer.add_child(_restore_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer.add_child(spacer)
	_back_button = _button("Back", "Close the options")
	_back_button.pressed.connect(close)
	_footer.add_child(_back_button)
	_confirm = HBoxContainer.new()
	_confirm.add_theme_constant_override("separation", 10)
	layout.add_child(_confirm)
	var question := Label.new()
	question.text = "Restore every option to its default? Your games are not affected."
	question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm.add_child(question)
	_confirm_button = _button("Restore", "Restore every option to its default")
	_confirm_button.pressed.connect(_on_restore_confirmed)
	_confirm.add_child(_confirm_button)
	_cancel_button = _button("Keep my options", "Keep the current options")
	_cancel_button.pressed.connect(_show_confirm.bind(false))
	_confirm.add_child(_cancel_button)
	_confirm.hide()


func _build_sound() -> void:
	_sections.add_child(_heading("Sound"))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	_sections.add_child(grid)
	for bus in Preferences.BUSES:
		var label := Label.new()
		label.text = Preferences.BUS_LABELS[bus]
		label.custom_minimum_size.x = 130
		grid.add_child(label)
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(row)
		var slider := HSlider.new()
		slider.name = "%sVolume" % bus
		slider.min_value = 0
		slider.max_value = 100
		slider.step = Preferences.VOLUME_STEP
		slider.custom_minimum_size = Vector2(160, 56)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.accessibility_name = "%s volume" % Preferences.BUS_LABELS[bus]
		slider.value_changed.connect(_on_volume_changed.bind(bus))
		row.add_child(slider)
		_sliders[bus] = slider
		var level := Label.new()
		level.custom_minimum_size.x = 52
		level.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(level)
		_level_labels[bus] = level
		var mute := CheckButton.new()
		mute.name = "%sMute" % bus
		mute.text = "Mute"
		mute.custom_minimum_size.y = 56
		mute.accessibility_name = "Mute %s" % Preferences.BUS_LABELS[bus].to_lower()
		mute.toggled.connect(_on_mute_toggled.bind(bus))
		grid.add_child(mute)
		_mutes[bus] = mute
		var note := _note("")
		_bus_notes[bus] = note
		_sections.add_child(note)
	_test_button = _button("Play the knock", "Play the knock at the door at the current levels")
	_test_button.pressed.connect(play_test_sound)
	_test_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_sections.add_child(_test_button)
	_test_player = AudioStreamPlayer.new()
	_test_player.name = "TestSound"
	_test_player.stream = KnockSound.stream()
	add_child(_test_player)


func _build_motion_and_reading() -> void:
	_sections.add_child(_heading("Motion"))
	_motion = CheckButton.new()
	_motion.name = "ReducedMotion"
	_motion.text = "Reduce motion"
	_motion.custom_minimum_size.y = 56
	_motion.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_motion.toggled.connect(_on_motion_toggled)
	_sections.add_child(_motion)
	_motion_note = _note("")
	_sections.add_child(_motion_note)
	_sections.add_child(_heading("Reading text"))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	_sections.add_child(row)
	var group := ButtonGroup.new()
	for size in Preferences.TEXT_SIZES:
		var button := _button(Preferences.TEXT_SIZE_LABELS[size], "Reading text: %s" % Preferences.TEXT_SIZE_LABELS[size])
		button.name = "Text%s" % String(size).capitalize()
		button.toggle_mode = true
		button.button_group = group
		button.pressed.connect(_on_text_size_chosen.bind(size))
		row.add_child(button)
		_text_buttons[size] = button
	var sample_panel := PanelContainer.new()
	_sections.add_child(sample_panel)
	_sample = Label.new()
	_sample.name = "Sample"
	_sample.text = SAMPLE_TEXT
	_sample.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sample_panel.add_child(_sample)
	_sections.add_child(_note("Books, letters and the Bible open at this size. Their A− and A+ buttons still adjust the one you are reading."))


func _build_display() -> void:
	_display_heading = _heading("Display")
	_sections.add_child(_display_heading)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.name = "WindowModes"
	_sections.add_child(row)
	var group := ButtonGroup.new()
	for mode: StringName in Preferences.WINDOW_MODES:
		var button := _button("In a window" if mode == Preferences.WINDOWED else "Full screen", "")
		button.toggle_mode = true
		button.button_group = group
		button.pressed.connect(_on_window_chosen.bind(mode))
		row.add_child(button)
		_window_buttons[mode] = button
	_window_note = _note("")
	_sections.add_child(_window_note)


func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 21)
	return label


func _note(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.82))
	label.visible = not text.is_empty()
	return label


func _button(text: String, accessible: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(96, 56)
	if not accessible.is_empty():
		button.accessibility_name = accessible
	return button


func _fit_panel() -> void:
	var side := maxf(8.0, (size.x - MAX_WIDTH) / 2.0)
	_panel.offset_left = side
	_panel.offset_right = -side
	_panel.offset_top = 8.0
	_panel.offset_bottom = -8.0


# --- Showing the preferences -----------------------------------------------------

func _refresh() -> void:
	if preferences == null:
		return
	_updating = true
	var stored := preferences.preferences
	for bus in Preferences.BUSES:
		_sliders[bus].value = stored.volume[bus]
		_level_labels[bus].text = "%d%%" % stored.volume[bus]
		_mutes[bus].button_pressed = stored.muted[bus]
		var note := ""
		var both_quiet := not SoundLevels.has_bus(&"Music") and not SoundLevels.has_bus(&"Ambience")
		if not SoundLevels.has_bus(bus):
			if bus == &"SFX":
				note = "Sound effects: the knock at the door uses this level."
			elif both_quiet and bus == &"Ambience":
				note = "Music and ambience: nothing plays them here yet; their levels are kept for when something does (hear them in the options workshop)."
			elif not both_quiet:
				note = "%s: nothing plays it here yet; the level is kept for when something does." % Preferences.BUS_LABELS[bus]
		_bus_notes[bus].text = note
		_bus_notes[bus].visible = not note.is_empty()
	_motion.button_pressed = stored.reduced_motion or preferences.reduced_motion_forced
	_motion.disabled = preferences.reduced_motion_forced
	_motion_note.text = ("On for this run because Archivist was started with --reduced-motion; your saved choice (%s) is unchanged." \
		% ("on" if stored.reduced_motion else "off")) if preferences.reduced_motion_forced \
		else "The evening falls at once instead of through twilight, and turning in the room is instant."
	_motion_note.show()
	for size in Preferences.TEXT_SIZES:
		_text_buttons[size].set_pressed_no_signal(size == stored.text_size)
	var book_step := clampi(BookReader.DEFAULT_FONT_STEP + stored.text_offset(), 0, BookReader.BODY_FONT_SIZES.size() - 1)
	_sample.add_theme_font_size_override("font_size", BookReader.BODY_FONT_SIZES[book_step])
	var supported := PlayerPreferences.window_supported()
	_display_heading.visible = not (OS.has_feature("mobile") or OS.has_feature("web"))
	_window_buttons[Preferences.WINDOWED].get_parent().visible = _display_heading.visible
	for mode in Preferences.WINDOW_MODES:
		_window_buttons[mode].set_pressed_no_signal(mode == stored.window_mode)
		_window_buttons[mode].disabled = not preferences.can_change_window()
	if not _display_heading.visible:
		_window_note.text = ""
	elif not supported:
		_window_note.text = "There is no window to change in this run."
	elif not preferences.window_locked_reason.is_empty():
		_window_note.text = preferences.window_locked_reason + " Your saved choice applies next time."
	else:
		_window_note.text = "Full screen covers the whole screen without taking it over: other windows stay a switch away, and this option returns to a window."
	_window_note.visible = not _window_note.text.is_empty()
	_updating = false


func _load_message() -> String:
	if preferences.save_error != "":
		return preferences.save_error
	match preferences.load_status:
		PreferencesStore.Status.UNREADABLE, PreferencesStore.Status.UNSUPPORTED:
			var message := "\n".join(preferences.load_problems)
			if not preferences.store.pending_set_aside().is_empty():
				message += " It will be kept as %s when you change an option." % preferences.store.pending_set_aside().get_file()
			return message
		PreferencesStore.Status.REPAIRED:
			return "Some saved options could not be used and were reset: " + " ".join(preferences.load_problems)
	return ""


func _show_status(text: String) -> void:
	_status.text = text
	_status.visible = not text.is_empty()


func _edit(apply: Callable) -> void:
	if _updating or preferences == null:
		return
	var updated := preferences.preferences.copy()
	apply.call(updated)
	preferences.change(updated)
	_refresh()


func _on_volume_changed(value: float, bus: StringName) -> void:
	_edit(func(p: Preferences) -> void: p.set_volume(bus, roundi(value)))


func _on_mute_toggled(on: bool, bus: StringName) -> void:
	_edit(func(p: Preferences) -> void: p.muted[bus] = on)


func _on_motion_toggled(on: bool) -> void:
	_edit(func(p: Preferences) -> void: p.reduced_motion = on)


func _on_text_size_chosen(size: StringName) -> void:
	_edit(func(p: Preferences) -> void: p.text_size = size)


func _on_window_chosen(mode: StringName) -> void:
	_edit(func(p: Preferences) -> void: p.window_mode = mode)


## Plays the knock through the sound effects level, and says so on screen (a sound
## must never be the only sign that something happened).
func play_test_sound() -> void:
	var now := preferences.effective() if preferences else Preferences.new()
	SoundLevels.route(_test_player, &"SFX", -4.0, now)
	_test_player.play()
	var silent := now.volume_db(&"Master") <= -80.0 or now.volume_db(&"SFX") <= -80.0
	_show_status("Knock, knock! (played%s)" % (" silently: sound effects or all sound are muted or at 0%" if silent else ""))


func _on_saved(error: String) -> void:
	if visible:
		_show_status(error if not error.is_empty() else "Saved.")


func _show_confirm(on: bool) -> void:
	_footer.visible = not on
	_confirm.visible = on
	if not is_inside_tree():
		return
	if on:
		_cancel_button.grab_focus.call_deferred()
	else:
		_restore_button.grab_focus.call_deferred()


func _on_restore_confirmed() -> void:
	preferences.restore_defaults()
	_show_confirm(false)
	_refresh()
	_show_status(preferences.save_error if not preferences.save_error.is_empty() else "Every option is back to its default.")


## While open, nothing beside the options can take focus or the pointer.
func _cover_siblings(on: bool) -> void:
	var parent := get_parent()
	if parent == null:
		return
	if on:
		for child in parent.get_children():
			if child != self and child is Control and not _covered.has(child):
				var control := child as Control
				_covered[control] = [control.focus_behavior_recursive, control.mouse_behavior_recursive]
				control.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
				control.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	else:
		for control: Control in _covered:
			if is_instance_valid(control):
				control.focus_behavior_recursive = _covered[control][0]
				control.mouse_behavior_recursive = _covered[control][1]
		_covered.clear()
