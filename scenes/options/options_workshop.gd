class_name OptionsWorkshop
extends Control
## The options workshop (Build 022): an isolated scene that shows every option taking
## real effect, including those the office cannot show yet.
##
##   godot --path . res://scenes/options/options_workshop.tscn
##
## It adds a demonstration bus layout (Music, Ambience, SFX sending to Master) for
## this scene only, because the production layout belongs to the audio director
## (Build 021); the office never adds buses. Its sounds are synthesized here (a short
## arpeggio, soft noise and the office's knock): no recorded or third-party audio.
## It uses the same preferences file as the game, so what you set here is what the
## office uses, and the next launch of either shows it again. No game save is read or
## written.

const BOOK := "res://content/books/book_demo_handling_old_books.json"
const MIX_RATE := 22050
const METER_FLOOR_DB := -60.0

var preferences: PlayerPreferences
var options_screen: OptionsScreen
var added_buses: Array[StringName] = []
var reader: BookReader
var light: OfficeLight

var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _knock: AudioStreamPlayer
var _meters: Dictionary[StringName, ProgressBar] = {}
var _cues: Dictionary[StringName, Label] = {}
var _card: ColorRect
var _card_lane: Control
var _card_right := false
var _card_tween: Tween
var _motion_label: Label
var _window_label: Label
var _reduced := false
var _options_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	added_buses = SoundLevels.add_demo_buses()
	preferences = PlayerPreferences.new()
	preferences.name = "PlayerPreferences"
	preferences.setup()
	add_child(preferences)
	preferences.changed.connect(_apply)
	_build()
	options_screen = OptionsScreen.new()
	add_child(options_screen)
	preferences.apply()


func _exit_tree() -> void:
	# Leave the bus layout as it was found (matters when run inside tests).
	for bus in added_buses:
		var index := AudioServer.get_bus_index(bus)
		if index >= 0:
			AudioServer.remove_bus(index)


func open_options() -> void:
	if not options_screen.is_open():
		options_screen.open(preferences)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == KEY_F10:
		open_options()
		get_viewport().set_input_as_handled()


func _apply(effective: Preferences) -> void:
	_reduced = effective.reduced_motion
	light.reduced_motion = _reduced
	if _reduced:
		light.finish()
		_finish_card()
	BookReader.text_offset = effective.text_offset()
	if reader:
		reader.apply_text_offset()
	_motion_label.text = "Reduced motion is %s%s." % ["on" if _reduced else "off",
		" (forced by --reduced-motion)" if preferences.reduced_motion_forced else ""]
	_update_window_label()


func _process(_delta: float) -> void:
	for bus: StringName in _meters:
		var index := AudioServer.get_bus_index(bus)
		var db := AudioServer.get_bus_peak_volume_left_db(index, 0) if index >= 0 else -200.0
		_meters[bus].value = clampf(db, METER_FLOOR_DB, 0.0)
	_cue(&"Music", "♪ music", _music.playing)
	_cue(&"Ambience", "≈ ambience", _ambience.playing)
	_cue(&"SFX", "Knock!", _knock.playing)


## A grid cell stays in place; only its words appear and go.
func _cue(bus: StringName, text: String, on: bool) -> void:
	_cues[bus].text = text if on else ""


func cue_text(bus: StringName) -> String:
	return _cues[bus].text


# --- Building ----------------------------------------------------------------------

func _build() -> void:
	var background := ColorRect.new()
	background.color = Color(0.17, 0.2, 0.18)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	add_child(margin)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	margin.add_child(columns)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 0.9
	columns.add_child(scroll)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	scroll.add_child(left)
	var title := Label.new()
	title.text = "Options workshop"
	title.add_theme_font_size_override("font_size", 24)
	left.add_child(title)
	left.add_child(_note("An isolated demonstration of the player's options. No game save is used. Buses added for this demo only: %s." \
		% (", ".join(added_buses.map(func(b: StringName) -> String: return String(b))) if not added_buses.is_empty() else "none")))
	_options_button = _button("Options (F10)")
	_options_button.name = "OptionsButton"
	_options_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_options_button.pressed.connect(open_options)
	left.add_child(_options_button)

	left.add_child(_heading("Sound"))
	var sounds := HFlowContainer.new()
	sounds.add_theme_constant_override("h_separation", 8)
	sounds.add_theme_constant_override("v_separation", 8)
	left.add_child(sounds)
	_music = _player("Music", _music_stream())
	_ambience = _player("Ambience", _ambience_stream())
	_knock = _player("SFX", KnockSound.stream())
	_knock.volume_db = -4.0
	var music_button := _button("Music: play")
	music_button.toggle_mode = true
	music_button.toggled.connect(func(on: bool) -> void:
		music_button.text = "Music: stop" if on else "Music: play"
		_music.play() if on else _music.stop())
	sounds.add_child(music_button)
	var ambience_button := _button("Ambience: play")
	ambience_button.toggle_mode = true
	ambience_button.toggled.connect(func(on: bool) -> void:
		ambience_button.text = "Ambience: stop" if on else "Ambience: play"
		_ambience.play() if on else _ambience.stop())
	sounds.add_child(ambience_button)
	var knock_button := _button("Knock")
	knock_button.pressed.connect(_knock.play)
	sounds.add_child(knock_button)
	var meters := GridContainer.new()
	meters.columns = 3
	meters.add_theme_constant_override("h_separation", 8)
	left.add_child(meters)
	for bus in Preferences.BUSES:
		var label := Label.new()
		label.text = Preferences.BUS_LABELS[bus]
		label.custom_minimum_size.x = 120
		meters.add_child(label)
		var meter := ProgressBar.new()
		meter.min_value = METER_FLOOR_DB
		meter.max_value = 0.0
		meter.show_percentage = false
		meter.custom_minimum_size = Vector2(120, 18)
		meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		meter.accessibility_name = "%s level" % Preferences.BUS_LABELS[bus]
		meters.add_child(meter)
		_meters[bus] = meter
		var cue := Label.new()
		cue.custom_minimum_size.x = 96
		meters.add_child(cue)
		_cues[bus] = cue
	left.add_child(_note("The bars show each level as it is mixed; the words beside them say what is sounding (a visible cue, with or without sound)."))

	left.add_child(_heading("Motion"))
	_motion_label = Label.new()
	left.add_child(_motion_label)
	var stage := Control.new()
	stage.custom_minimum_size = Vector2(0, 90)
	stage.clip_contents = true
	left.add_child(stage)
	var wall := ColorRect.new()
	wall.color = Color(0.45, 0.5, 0.42)
	wall.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(wall)
	_card_lane = stage
	_card = ColorRect.new()
	_card.color = Color(0.93, 0.88, 0.75)
	_card.size = Vector2(70, 50)
	_card.position = Vector2(10, 20)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(_card)
	light = OfficeLight.new()
	light.name = "OfficeLight"
	stage.add_child(light)
	var motion_row := HFlowContainer.new()
	motion_row.add_theme_constant_override("h_separation", 8)
	motion_row.add_theme_constant_override("v_separation", 8)
	left.add_child(motion_row)
	var evening := _button("Evening")
	evening.name = "EveningButton"
	evening.pressed.connect(light.play_twilight)
	motion_row.add_child(evening)
	var morning := _button("Morning")
	morning.pressed.connect(func() -> void:
		light.finish()
		light.show_look(OfficeLight.DAYLIGHT))
	motion_row.add_child(morning)
	var slide := _button("Turn")
	slide.name = "TurnButton"
	slide.pressed.connect(_move_card)
	motion_row.add_child(slide)
	left.add_child(_note("Evening uses the office's own light; Turn moves the card as turning in the room does. With reduced motion both happen at once."))

	left.add_child(_heading("Window"))
	_window_label = Label.new()
	_window_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_window_label)
	get_window().size_changed.connect(_update_window_label)

	var result := BookLoader.load_file(BOOK)
	var right := Control.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)
	if result.is_ok():
		reader = load("res://scenes/workspace/book_reader.tscn").instantiate()
		right.add_child(reader)
		reader.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		reader.set_embedded(true)
		reader.open_book(result.book)


func _player(bus: StringName, stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = "%sPlayer" % bus
	player.stream = stream
	player.bus = bus
	add_child(player)
	return player


func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 20)
	return label


func _note(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 14)
	return label


func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(96, 56)
	return button


func _move_card() -> void:
	_card_right = not _card_right
	var target := Vector2(_card_lane.size.x - _card.size.x - 10.0 if _card_right else 10.0, _card.position.y)
	_finish_card()
	if _reduced:
		_card.position = target
		return
	_card_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_card_tween.tween_property(_card, "position", target, 0.6)


func _finish_card() -> void:
	if _card_tween and _card_tween.is_valid():
		_card_tween.custom_step(10.0)
		_card_tween.kill()
	_card_tween = null


func card_position() -> Vector2:
	return _card.position


func _update_window_label() -> void:
	if not _window_label:
		return
	var mode_name := "full screen" if get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN] else "a window"
	var note := ""
	if not PlayerPreferences.window_supported():
		note = " There is no desktop window to change in this run."
	elif not preferences.window_locked_reason.is_empty():
		note = " " + preferences.window_locked_reason
	_window_label.text = "Showing in %s, %d × %d.%s" % [mode_name, get_window().size.x, get_window().size.y, note]


# --- Synthesized demo sounds ---------------------------------------------------------

## A gentle four-note arpeggio, four seconds, looping.
static func _music_stream() -> AudioStreamWAV:
	var notes: PackedFloat32Array = [220.0, 261.63, 329.63, 392.0, 329.63, 261.63, 220.0, 196.0]
	var length := 4.0
	var samples := int(MIX_RATE * length)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var per_note := length / notes.size()
	for i in samples:
		var t := float(i) / MIX_RATE
		var n := mini(int(t / per_note), notes.size() - 1)
		var dt := t - n * per_note
		var envelope := minf(dt * 30.0, 1.0) * exp(-dt * 2.5)
		var value := envelope * (0.6 * sin(TAU * notes[n] * dt) + 0.2 * sin(TAU * notes[n] * 2.0 * dt))
		data.encode_s16(i * 2, clampi(int(value * 0.4 * 32767.0), -32768, 32767))
	return _wav(data, samples)


## Soft, low noise (like a distant room), three seconds, looping.
static func _ambience_stream() -> AudioStreamWAV:
	var samples := int(MIX_RATE * 3.0)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 22
	var level := 0.0
	for i in samples:
		level = clampf(level * 0.985 + noise.randf_range(-1.0, 1.0) * 0.05, -1.0, 1.0)
		# Fade the ends together so the loop does not click.
		var edge := minf(minf(float(i), float(samples - i)) / (MIX_RATE * 0.1), 1.0)
		data.encode_s16(i * 2, clampi(int(level * edge * 0.5 * 32767.0), -32768, 32767))
	return _wav(data, samples)


static func _wav(data: PackedByteArray, samples: int) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = samples
	return wav
