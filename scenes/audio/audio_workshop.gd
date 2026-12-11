class_name AudioWorkshop
extends Control
## Standalone playable Audio Workshop for Build 021 — The Sound of Archivist.
##
## Demonstrates replaceable data-driven cues, contextual transitions (including
## day-to-night and authored silence), special-event push/return, independent
## bus volume/mute controls (temporary; Build 022 owns persistent settings),
## overlap/cooldown/priority handling, reload suppression, suspend/resume,
## audio-off operation with accessible visual cues, and manifest validation.

const BROKEN_FIXTURE_PATH := "res://tests/fixtures/audio_manifest_broken.json"
const MAX_LOG_LINES := 14

var director: AudioDirector

var status_label: Label
var visual_cue_label: Label
var visual_cue_panel: PanelContainer
var log_label: Label
var validation_label: Label

var context_buttons: Dictionary[StringName, Button] = {}
var cue_buttons: Dictionary[StringName, Button] = {}
var bus_sliders: Dictionary[StringName, HSlider] = {}
var bus_value_labels: Dictionary[StringName, Label] = {}
var bus_mute_buttons: Dictionary[StringName, Button] = {}

var day_to_night_button: Button
var silence_button: Button
var special_event_enter_button: Button
var special_event_return_button: Button
var burst_button: Button
var reset_mix_button: Button
var audio_off_button: Button
var suspend_button: Button
var reload_guard_button: Button
var validate_button: Button

var _log_lines: PackedStringArray = []
var _updating_sliders: bool = false


func _ready() -> void:
	director = AudioDirector.new()
	director.name = "AudioDirector"
	add_child(director)

	var load_result := director.load_manifest(AudioDirector.DEFAULT_MANIFEST_PATH)
	director.visual_cue_triggered.connect(_on_visual_cue)
	director.state_changed.connect(_refresh_ui)
	director.command_executed.connect(_on_command_executed)

	_build_ui()

	if load_result.is_ok():
		_append_log("Loaded manifest %s (%d cues, %d contexts)." % [
			load_result.catalog.id,
			load_result.catalog.cues.size(),
			load_result.catalog.contexts.size(),
		])
		director.set_context(&"ctx_office_day", 0.0)
	else:
		_append_log("Manifest errors: %s" % "; ".join(load_result.errors))

	_refresh_ui()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.14, 0.12, 0.10, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var outer_margin := MarginContainer.new()
	outer_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer_margin.add_theme_constant_override("margin_left", 16)
	outer_margin.add_theme_constant_override("margin_right", 16)
	outer_margin.add_theme_constant_override("margin_top", 12)
	outer_margin.add_theme_constant_override("margin_bottom", 12)
	add_child(outer_margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	outer_margin.add_child(root_vbox)

	# Header
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 2)
	root_vbox.add_child(header)

	var title := Label.new()
	title.text = "Archivist — Audio Workshop (Build 021)"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.95, 0.90, 0.80))
	header.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Neutral engineering fixtures only (not the game's soundtrack). Demo sliders are temporary; Build 022 owns persistent settings."
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color(0.78, 0.74, 0.66))
	header.add_child(subtitle)

	# Accessible Visual Cue Banner
	visual_cue_panel = PanelContainer.new()
	var cue_style := StyleBoxFlat.new()
	cue_style.bg_color = Color(0.22, 0.19, 0.15, 1.0)
	cue_style.border_color = Color(0.68, 0.56, 0.36, 1.0)
	cue_style.set_border_width_all(1)
	cue_style.set_corner_radius_all(4)
	cue_style.set_content_margin_all(8)
	visual_cue_panel.add_theme_stylebox_override("panel", cue_style)
	root_vbox.add_child(visual_cue_panel)

	visual_cue_label = Label.new()
	visual_cue_label.text = "Accessible visual cue: (waiting for a salient event)"
	visual_cue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	visual_cue_label.add_theme_color_override("font_color", Color(0.97, 0.91, 0.76))
	visual_cue_panel.add_child(visual_cue_label)

	# Scrollable body so both 1152x648 and narrow 800x360 work cleanly
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	var columns := HBoxContainer.new()
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 14)
	scroll.add_child(columns)

	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 12)
	columns.add_child(left_col)

	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 12)
	columns.add_child(right_col)

	_build_contexts_section(left_col)
	_build_cues_section(left_col)
	_build_mixer_section(right_col)
	_build_lifecycle_section(right_col)
	_build_status_section(right_col)


func _make_card(parent: Control, heading_text: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.18, 0.16, 0.13, 1.0)
	style.border_color = Color(0.36, 0.32, 0.27, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var heading := Label.new()
	heading.text = heading_text
	heading.add_theme_font_size_override("font_size", 16)
	heading.add_theme_color_override("font_color", Color(0.94, 0.87, 0.74))
	vbox.add_child(heading)

	return vbox


func _build_contexts_section(parent: Control) -> void:
	var box := _make_card(parent, "1. Contexts, Crossfades & Authored Silence")

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)

	var ctx_list: Array[StringName] = [
		&"ctx_title",
		&"ctx_office_day",
		&"ctx_office_late_afternoon",
		&"ctx_office_night",
		&"ctx_office_quiet_study",
		&"ctx_alternate_place",
	]
	for ctx_id in ctx_list:
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 36)
		var ctx := director.state.catalog.context(ctx_id) if director.state.catalog != null else null
		btn.text = ctx.label if ctx != null else String(ctx_id)
		btn.pressed.connect(_on_select_context.bind(ctx_id))
		grid.add_child(btn)
		context_buttons[ctx_id] = btn

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)

	day_to_night_button = Button.new()
	day_to_night_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	day_to_night_button.custom_minimum_size = Vector2(0, 36)
	day_to_night_button.text = "Day -> Night Transition"
	day_to_night_button.pressed.connect(_on_day_to_night)
	row.add_child(day_to_night_button)

	silence_button = Button.new()
	silence_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	silence_button.custom_minimum_size = Vector2(0, 36)
	silence_button.text = "Fade to Silence"
	silence_button.pressed.connect(_on_enter_silence)
	row.add_child(silence_button)

	var event_row := HBoxContainer.new()
	event_row.add_theme_constant_override("separation", 8)
	box.add_child(event_row)

	special_event_enter_button = Button.new()
	special_event_enter_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	special_event_enter_button.custom_minimum_size = Vector2(0, 36)
	special_event_enter_button.text = "Enter Special Event"
	special_event_enter_button.pressed.connect(_on_enter_special_event)
	event_row.add_child(special_event_enter_button)

	special_event_return_button = Button.new()
	special_event_return_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	special_event_return_button.custom_minimum_size = Vector2(0, 36)
	special_event_return_button.text = "Return from Special Event"
	special_event_return_button.pressed.connect(_on_return_special_event)
	event_row.add_child(special_event_return_button)


func _build_cues_section(parent: Control) -> void:
	var box := _make_card(parent, "2. One-Shot SFX, Salient Cues & Ducking")

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)

	var cue_labels: Array[Array] = [
		[&"cue_sfx_visitor_knock", "Visitor Knock (ducks)"],
		[&"cue_sfx_telephone_ring", "Telephone Ring (ducks)"],
		[&"cue_sfx_event_chime", "Salient Event Chime (ducks)"],
		[&"cue_sfx_book_page_turn", "Book Page Turn"],
		[&"cue_sfx_paper_handle", "Paper Handling"],
		[&"cue_sfx_door_latch", "Office Door Latch"],
		[&"cue_sfx_drawer_slide", "Desk Drawer Slide"],
	]
	for entry in cue_labels:
		var cue_id: StringName = entry[0]
		var label_text: String = entry[1]
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 36)
		btn.text = label_text
		btn.pressed.connect(_on_trigger_cue.bind(cue_id))
		grid.add_child(btn)
		cue_buttons[cue_id] = btn

	burst_button = Button.new()
	burst_button.custom_minimum_size = Vector2(0, 36)
	burst_button.text = "Overlap & Cooldown Burst Test (6x rapid triggers)"
	burst_button.pressed.connect(_on_burst_test)
	box.add_child(burst_button)


func _build_mixer_section(parent: Control) -> void:
	var box := _make_card(parent, "3. Shared Audio Buses (Temporary Demo Controls)")

	for bus: StringName in AudioCatalog.SHARED_BUSES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)

		var name_lbl := Label.new()
		name_lbl.text = String(bus)
		name_lbl.custom_minimum_size = Vector2(82, 0)
		row.add_child(name_lbl)

		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = director.get_bus_volume(bus)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.custom_minimum_size = Vector2(120, 32)
		slider.value_changed.connect(_on_bus_slider_changed.bind(bus))
		row.add_child(slider)
		bus_sliders[bus] = slider

		var pct_lbl := Label.new()
		pct_lbl.custom_minimum_size = Vector2(44, 0)
		pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(pct_lbl)
		bus_value_labels[bus] = pct_lbl

		var mute_btn := Button.new()
		mute_btn.toggle_mode = true
		mute_btn.custom_minimum_size = Vector2(76, 32)
		mute_btn.text = "Mute"
		mute_btn.toggled.connect(_on_bus_mute_toggled.bind(bus))
		row.add_child(mute_btn)
		bus_mute_buttons[bus] = mute_btn

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	box.add_child(actions)

	reset_mix_button = Button.new()
	reset_mix_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_mix_button.custom_minimum_size = Vector2(0, 34)
	reset_mix_button.text = "Reset Mix Defaults"
	reset_mix_button.pressed.connect(_on_reset_mix)
	actions.add_child(reset_mix_button)

	audio_off_button = Button.new()
	audio_off_button.toggle_mode = true
	audio_off_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	audio_off_button.custom_minimum_size = Vector2(0, 34)
	audio_off_button.text = "Audio Off (No-Audio Mode)"
	audio_off_button.toggled.connect(_on_audio_off_toggled)
	actions.add_child(audio_off_button)


func _build_lifecycle_section(parent: Control) -> void:
	var box := _make_card(parent, "4. Lifecycle, Reload Safety & Asset Validation")

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)

	suspend_button = Button.new()
	suspend_button.toggle_mode = true
	suspend_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	suspend_button.custom_minimum_size = Vector2(0, 36)
	suspend_button.text = "Simulate Suspend"
	suspend_button.toggled.connect(_on_suspend_toggled)
	row.add_child(suspend_button)

	reload_guard_button = Button.new()
	reload_guard_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reload_guard_button.custom_minimum_size = Vector2(0, 36)
	reload_guard_button.text = "Simulate Reload (No Surprise Replay)"
	reload_guard_button.pressed.connect(_on_simulate_reload)
	row.add_child(reload_guard_button)

	validate_button = Button.new()
	validate_button.custom_minimum_size = Vector2(0, 36)
	validate_button.text = "Validate Manifest & Missing-Asset Fixture"
	validate_button.pressed.connect(_on_validate_manifests)
	box.add_child(validate_button)

	validation_label = Label.new()
	validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	validation_label.add_theme_font_size_override("font_size", 12)
	validation_label.add_theme_color_override("font_color", Color(0.84, 0.80, 0.72))
	validation_label.text = "Press Validate to inspect production manifest and broken-asset diagnostics."
	box.add_child(validation_label)


func _build_status_section(parent: Control) -> void:
	var box := _make_card(parent, "5. Live Audio State & Command Log")

	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 13)
	box.add_child(status_label)

	var sep := HSeparator.new()
	box.add_child(sep)

	log_label = Label.new()
	log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_label.add_theme_font_size_override("font_size", 12)
	log_label.add_theme_color_override("font_color", Color(0.76, 0.74, 0.68))
	box.add_child(log_label)


# --- Handlers -----------------------------------------------------------------

func _on_select_context(ctx_id: StringName) -> void:
	director.set_context(ctx_id)
	_append_log("Context -> %s" % ctx_id)


func _on_day_to_night() -> void:
	director.set_context(&"ctx_office_day", 0.0)
	director.set_context(&"ctx_office_night", 2.4)
	_append_log("Transition: ctx_office_day -> ctx_office_night (2.4s crossfade, music -> silence)")


func _on_enter_silence() -> void:
	director.enter_silence(1.5)
	_append_log("Authored silence requested (1.5s fade).")


func _on_enter_special_event() -> void:
	director.push_special_event(&"ctx_special_event")
	_append_log("Entered special event overlay (ctx_special_event).")


func _on_return_special_event() -> void:
	director.pop_special_event()
	_append_log("Returned from special event -> %s." % (
		String(director.state.base_context_id) if director.state.base_context_id != &"" else "[Silence]"))


func _on_trigger_cue(cue_id: StringName) -> void:
	var res := director.play_cue(cue_id)
	if res.accepted:
		_append_log("Cue %s -> %s (voice %d)" % [cue_id, res.reason, res.voice_id])
	else:
		_append_log("Cue %s blocked (%s)" % [cue_id, res.reason])
	_refresh_ui()


func _on_burst_test() -> void:
	var accepted := 0
	var blocked := 0
	for i in 4:
		var r := director.play_cue(&"cue_sfx_book_page_turn")
		if r.accepted:
			accepted += 1
		else:
			blocked += 1
	for i in 2:
		var r := director.play_cue(&"cue_sfx_visitor_knock")
		if r.accepted:
			accepted += 1
		else:
			blocked += 1
	_append_log("Burst test (6 rapid requests): %d accepted, %d prevented (cooldown/overlap), players=%d" % [
		accepted, blocked, director.player_count()])
	_refresh_ui()


func _on_bus_slider_changed(value: float, bus: StringName) -> void:
	if _updating_sliders:
		return
	director.set_bus_volume(bus, value)


func _on_bus_mute_toggled(pressed: bool, bus: StringName) -> void:
	if _updating_sliders:
		return
	director.set_bus_muted(bus, pressed)
	_append_log("Bus %s %s" % [bus, "muted" if pressed else "unmuted"])


func _on_reset_mix() -> void:
	director.reset_mix_defaults()
	_append_log("Bus mix reset to safe defaults.")


func _on_audio_off_toggled(pressed: bool) -> void:
	director.set_audio_enabled(not pressed)
	_append_log("Audio output %s (visual cues stay active)." % ("OFF" if pressed else "ON"))


func _on_suspend_toggled(pressed: bool) -> void:
	if pressed:
		director.suspend()
		_append_log("Audio suspended (focus loss / background pause).")
	else:
		director.resume()
		_append_log("Audio resumed cleanly.")


func _on_simulate_reload() -> void:
	director.begin_reload_guard(1.0)
	var res := director.play_cue(&"cue_sfx_visitor_knock")
	_append_log("Reload guard active: visitor knock -> %s (no surprise replay)." % res.reason)
	_refresh_ui()


func _on_validate_manifests() -> void:
	var good := AudioLoader.load_file(AudioDirector.DEFAULT_MANIFEST_PATH)
	var broken := AudioLoader.load_file(BROKEN_FIXTURE_PATH)
	var summary := "Production manifest: %s (%d cues, %d contexts).\nBroken fixture (%d diagnostics): %s" % [
		"OK" if good.is_ok() else "ERRORS",
		good.catalog.cues.size() if good.catalog != null else 0,
		good.catalog.contexts.size() if good.catalog != null else 0,
		broken.errors.size(),
		"; ".join(broken.errors.slice(0, 4)) + (" ..." if broken.errors.size() > 4 else ""),
	]
	validation_label.text = summary
	_append_log("Validated manifests: prod=%s, broken_errors=%d" % ["OK" if good.is_ok() else "FAIL", broken.errors.size()])


func _on_visual_cue(cue_id: StringName, text: String) -> void:
	visual_cue_label.text = "Accessible visual cue [%s]: %s" % [cue_id, text]


func _on_command_executed(_cmd: AudioState.Command) -> void:
	pass


func _append_log(line: String) -> void:
	_log_lines.append(line)
	while _log_lines.size() > MAX_LOG_LINES:
		_log_lines.remove_at(0)
	if log_label != null:
		log_label.text = "\n".join(_log_lines)


func _refresh_ui() -> void:
	if status_label == null or director == null or director.state == null:
		return
	var st := director.state

	_updating_sliders = true
	for bus: StringName in AudioCatalog.SHARED_BUSES:
		if bus_sliders.has(bus):
			bus_sliders[bus].value = st.get_bus_volume(bus)
		if bus_value_labels.has(bus):
			bus_value_labels[bus].text = "%d%%" % int(round(st.get_bus_volume(bus) * 100.0))
		if bus_mute_buttons.has(bus):
			bus_mute_buttons[bus].button_pressed = st.is_bus_muted(bus)
			bus_mute_buttons[bus].text = "Muted" if st.is_bus_muted(bus) else "Mute"
	_updating_sliders = false

	special_event_return_button.disabled = (st.overlay_context_id == &"")
	suspend_button.text = "Resume Audio" if st.suspended else "Simulate Suspend"

	var base_name := String(st.base_context_id) if st.base_context_id != &"" else "[Silence]"
	var overlay_name := String(st.overlay_context_id) if st.overlay_context_id != &"" else "none"
	var music_name := String(st.active_music_cue) if st.active_music_cue != &"" else "[Authored Silence]"
	var amb_name := String(st.active_ambience_cue) if st.active_ambience_cue != &"" else "[Authored Silence]"

	status_label.text = (
		"Base context: %s   |   Special overlay: %s\n"
		+ "Music cue: %s   |   Ambience cue: %s\n"
		+ "Ducking: Music %.1f dB, Ambience %.1f dB\n"
		+ "SFX voices: %d / %d   |   Total fixed players: %d   |   Cached streams: %d\n"
		+ "Audio enabled: %s   |   Suspended: %s   |   Reload guard: %s"
	) % [
		base_name,
		overlay_name,
		music_name,
		amb_name,
		st.current_music_duck_db,
		st.current_ambience_duck_db,
		st.active_voices.size(),
		AudioState.MAX_CONCURRENT_SFX,
		director.player_count(),
		director.cached_stream_count(),
		"ON" if st.audio_enabled else "OFF (visual cues active)",
		"YES" if st.suspended else "NO",
		"ACTIVE" if st.is_reload_guard_active() else "off",
	]
