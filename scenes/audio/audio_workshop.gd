class_name AudioWorkshop
extends Control
## The audio workshop (Build 021): explicit controls for hearing and checking the audio
## system with the placeholder catalog. Not part of the game and saves nothing; its
## sliders are temporary (persistent settings belong to Build 022).
##
##   godot --path . res://scenes/audio/audio_workshop.tscn
##   godot --path . res://scenes/audio/audio_workshop.tscn -- --mute-audio
##
## Context buttons stand in for hosts that have not merged (title, travel, phase):
## each just calls `AudioDirector.set_context`. Captions show the visual equivalent of
## every captioned cue.

const CATALOG_PATH := "res://content/audio/audio.json"
const SPECIAL := &"workshop_special_event"
const DAY_TO_NIGHT: Array[StringName] = [&"workshop_office_day", &"workshop_office_late", &"workshop_office_night"]
const DAY_TO_NIGHT_STEP_SECONDS := 6.0

var director: AudioDirector
var catalog: AudioCatalog.Result

var _status: Label
var _captions: RichTextLabel
var _problems: Label
var _sequence: Tween


func _ready() -> void:
	catalog = AudioCatalog.load_file(CATALOG_PATH, SynthSounds.names())
	director = AudioDirector.new(catalog if catalog.is_ok() else AudioCatalog.empty())
	director.name = "AudioDirector"
	add_child(director)
	director.cue_shown.connect(_on_cue_shown)
	_build()
	_problems.text = "\n".join(catalog.errors + catalog.warnings) if not (catalog.errors + catalog.warnings).is_empty() \
		else "Catalog: %d cues, %d contexts, no problems." % [catalog.cues.size(), catalog.contexts.size()]
	director.set_context(&"workshop_silence")


func _process(_delta: float) -> void:
	var playing := 0
	for p in director.effect_players():
		playing += 1 if p.playing else 0
	_status.text = "\n".join([
		"Context: %s%s" % [director.context_id(), "  (over %s)" % director.mix.base_context_id() if not director.mix.overlays().is_empty() else ""],
		"Music: %s   Ambience: %s" % [_or_silence(director.music_cue()), _or_silence(director.ambience_cue())],
		"Players playing: music %d, ambience %d, effects %d   Crossfading: %s" % [
			director.music_players_playing(), director.ambience_players_playing(), playing, "yes" if director.is_crossfading() else "no"],
		"Effect voices: %d of %d   Duck: %.1f dB   Suspended: %s" % [
			director.voice_count(), AudioDirector.POOL_SIZE, director.current_duck_db(), "yes" if director.is_suspended() else "no"],
		"Last cue request: %s" % ("played" if director.last_refusal == &"" else "refused (%s)" % director.last_refusal),
	])


func _or_silence(id: StringName) -> String:
	return "silence" if id == &"" else String(id)


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.11, 0.1, 0.09)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(scroll)
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 10)
	scroll.add_child(root)
	_heading(root, "Audio workshop — placeholder test signals, not the game's sound")

	_heading(root, "Contexts (set_context)")
	var contexts := HFlowContainer.new()
	root.add_child(contexts)
	for id: StringName in catalog.contexts:
		if String(id).begins_with("workshop_") and id != SPECIAL:
			_button(contexts, String(id).trim_prefix("workshop_"), func() -> void: _stop_sequence(); director.set_context(id),
				catalog.contexts[id].description)
	_button(contexts, "Day → late → night", _day_to_night, "Steps through the office's three contexts, %d s apart" % DAY_TO_NIGHT_STEP_SECONDS)
	var special := HFlowContainer.new()
	root.add_child(special)
	_button(special, "Begin special event", func() -> void: director.push_context(SPECIAL); director.play_cue(&"event_demo_marker"),
		"Lays the special-event context over the current one and sounds its marker (ducking)")
	_button(special, "Return from special event", func() -> void: director.pop_context(SPECIAL))

	_heading(root, "One-shots (play_cue)")
	var cues := HFlowContainer.new()
	root.add_child(cues)
	for id: StringName in catalog.cues:
		var cue: AudioCatalog.Cue = catalog.cues[id]
		if cue.kind == AudioCatalog.KIND_SFX or cue.kind == AudioCatalog.KIND_EVENT:
			_button(cues, String(id), func() -> void: director.play_cue(id))
	_button(cues, "Page turn ×5 at once", func() -> void:
		for i in 5: director.play_cue(&"sfx_page_turn"), "Repeat prevention: only the first is heard (cooldown)")
	_button(cues, "Everything at once", func() -> void:
		for id: StringName in catalog.cues:
			if catalog.cues[id].kind in [AudioCatalog.KIND_SFX, AudioCatalog.KIND_EVENT]:
				director.play_cue(id)
		for id: StringName in catalog.cues:
			if catalog.cues[id].kind == AudioCatalog.KIND_SFX:
				director.play_cue(id), "Overlap: the pool of voices is bounded; repeats are refused")

	_heading(root, "Levels (temporary; Build 022 owns settings)")
	var grid := GridContainer.new()
	grid.columns = 3
	root.add_child(grid)
	for bus: StringName in AudioCatalog.BUSES:
		var label := Label.new()
		label.text = String(bus)
		label.custom_minimum_size.x = 90
		grid.add_child(label)
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.value = director.bus_volume(bus)
		slider.custom_minimum_size.x = 260
		slider.accessibility_name = "%s level" % bus
		slider.value_changed.connect(func(v: float) -> void: director.set_bus_volume(bus, v))
		grid.add_child(slider)
		var mute := CheckBox.new()
		mute.text = "Mute"
		mute.button_pressed = director.is_bus_muted(bus)
		mute.toggled.connect(func(on: bool) -> void: director.set_bus_mute(bus, on))
		grid.add_child(mute)

	_heading(root, "Lifecycle")
	var life := HFlowContainer.new()
	root.add_child(life)
	_button(life, "Suspend", director.suspend, "As when the app goes to the background")
	_button(life, "Resume", director.resume)
	_button(life, "Stop all", func() -> void: _stop_sequence(); director.stop_all())
	_button(life, "Restore context", director.restore_context)

	_status = Label.new()
	root.add_child(_status)
	_heading(root, "Captions (visual equivalents)")
	_captions = RichTextLabel.new()
	_captions.custom_minimum_size = Vector2(0, 90)
	_captions.scroll_following = true
	root.add_child(_captions)
	_problems = Label.new()
	_problems.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_problems)


func _heading(parent: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.6))
	parent.add_child(label)


func _button(parent: Control, text: String, action: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _day_to_night() -> void:
	_stop_sequence()
	director.set_context(DAY_TO_NIGHT[0])
	_sequence = create_tween()
	for i in range(1, DAY_TO_NIGHT.size()):
		_sequence.tween_interval(DAY_TO_NIGHT_STEP_SECONDS)
		var id := DAY_TO_NIGHT[i]
		_sequence.tween_callback(func() -> void: director.set_context(id))


func _stop_sequence() -> void:
	if _sequence:
		_sequence.kill()
		_sequence = null


func _on_cue_shown(cue_id: StringName, caption: String) -> void:
	_captions.append_text("[%s] %s\n" % [cue_id, caption])
