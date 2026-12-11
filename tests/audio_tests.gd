class_name AudioTests
extends RefCounted
## Build 021 (The Sound of Archivist): data-driven cues/contexts, deterministic
## AudioState command planning, AudioDirector bus routing & bounded player pool,
## HistorianOffice knock SFX bus proof, and playable AudioWorkshop scene checks.
## Note: Headless/Dummy audio tests verify state, routing, validation, and
## resource bounds; they do not verify audible fidelity (human listening on real
## hardware is required for acceptance).

const MANIFEST_PATH := AudioDirector.DEFAULT_MANIFEST_PATH
const BROKEN_MANIFEST := AudioWorkshop.BROKEN_FIXTURE_PATH
const WORKSHOP_SCENE := "res://scenes/audio/audio_workshop.tscn"

var t


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	var prev_instant := AudioDirector.instant_fades_default
	AudioDirector.instant_fades_default = true
	_test_manifest_and_validation()
	_test_deterministic_state_and_transitions()
	_test_overlap_priority_and_ducking()
	_test_reload_suspend_and_audio_off()
	await _test_director_buses_and_resources()
	await _test_office_knock_routing()
	await _test_audio_workshop_scene()
	AudioDirector.instant_fades_default = prev_instant
	_restore_bus_defaults()


func _restore_bus_defaults() -> void:
	AudioDirector.ensure_shared_buses()
	for bus: StringName in AudioCatalog.SHARED_BUSES:
		var idx := AudioServer.get_bus_index(bus)
		if idx != -1:
			var default_vol := float(AudioCatalog.DEFAULT_BUS_VOLUMES.get(bus, 1.0))
			AudioServer.set_bus_volume_db(idx, AudioState.linear_to_db_safe(default_vol))
			AudioServer.set_bus_mute(idx, false)


# --- 1. Manifest & validation ------------------------------------------------

func _test_manifest_and_validation() -> void:
	var loaded := AudioLoader.load_file(MANIFEST_PATH)
	t._check(loaded.is_ok(), "production audio manifest loads cleanly: %s" % "; ".join(loaded.errors))
	if not loaded.is_ok():
		return
	var cat := loaded.catalog
	t._check(cat.id == &"audio_demo_office", "manifest has expected stable ID")
	for expected_ctx: StringName in [
		&"ctx_title", &"ctx_office_day", &"ctx_office_late_afternoon",
		&"ctx_office_night", &"ctx_office_quiet_study", &"ctx_alternate_place", &"ctx_special_event"
	]:
		t._check(cat.has_context(expected_ctx), "manifest defines context %s" % expected_ctx)
	t._check(cat.context(&"ctx_office_night").music_cue == &"", "night context authors silence for music")
	t._check(cat.context(&"ctx_office_quiet_study").music_cue == &"" and cat.context(&"ctx_office_quiet_study").ambience_cue == &"",
		"quiet study context authors full silence")
	t._check(cat.cue(&"cue_music_silence").is_silence(), "cue_music_silence represents authored silence")
	for cue: AudioCatalog.Cue in cat.cues.values():
		if not cue.is_silence():
			t._check(ResourceLoader.exists(cue.asset_path, "AudioStream"),
				"cue %s asset %s imports as AudioStream" % [cue.id, cue.asset_path])

	# Broken manifest reports every violation and returns no catalog.
	var broken := AudioLoader.load_file(BROKEN_MANIFEST)
	t._check(not broken.is_ok() and broken.catalog == null, "broken audio manifest is rejected")
	for fragment: String in [
		"Unsupported schema_version 2",
		"starting with \"audio_\"",
		"does_not_exist.wav",
		"is duplicated",
		"UnknownBus",
		"unsupported_field is not supported",
		"starting with \"cue_\"",
		"kind must be one of",
		"unknown cue \"cue_nonexistent\"",
		"must reference a ambience cue",
		"crossfade_seconds must be between",
	]:
		t._check(t._any_contains(broken.errors, fragment),
			"broken manifest reports '%s': %s" % [fragment, "; ".join(broken.errors)])

	var missing := AudioLoader.load_file("res://content/audio/no_such_manifest.json")
	t._check(not missing.is_ok() and t._any_contains(missing.errors, "not found"),
		"missing audio manifest file is diagnosed")
	var malformed := AudioLoader.parse_text("{ \"id\": oops }", "inline_audio.json")
	t._check(not malformed.is_ok() and t._any_contains(malformed.errors, "malformed JSON at line"),
		"malformed audio manifest JSON is diagnosed with line number")


# --- 2. Pure deterministic AudioState (separate from audible output) ---------

func _test_deterministic_state_and_transitions() -> void:
	var loaded := AudioLoader.load_file(MANIFEST_PATH)
	if not loaded.is_ok():
		return
	var st := AudioState.new(loaded.catalog)

	# Bus defaults, clamping, Build 022 apply_mix_settings, reset.
	t._check(is_equal_approx(st.get_bus_volume(&"Master"), 1.0) and not st.is_bus_muted(&"Master"),
		"Master starts at safe default 1.0 unmuted")
	var vol_cmds := st.set_bus_volume(&"Music", 1.5)
	t._check(vol_cmds.size() == 1 and is_equal_approx(st.get_bus_volume(&"Music"), 1.0),
		"bus volume clamps above 1.0")
	st.set_bus_volume(&"SFX", -0.25)
	t._check(is_equal_approx(st.get_bus_volume(&"SFX"), 0.0), "bus volume clamps below 0.0")
	var mute_cmds := st.set_bus_muted(&"Ambience", true)
	t._check(mute_cmds.size() == 1 and st.is_bus_muted(&"Ambience"), "bus mute toggles independently")
	t._check(not st.is_bus_muted(&"Music") and not st.is_bus_muted(&"SFX"), "muting one bus leaves others unmuted")

	# Build 022 batch settings interface
	st.apply_mix_settings({
		"Master": {"volume": 0.9, "muted": false},
		"Music": {"volume": 0.4, "muted": true},
		"IgnoredBus": {"volume": 0.1},
	})
	t._check(is_equal_approx(st.get_bus_volume(&"Master"), 0.9)
		and is_equal_approx(st.get_bus_volume(&"Music"), 0.4)
		and st.is_bus_muted(&"Music"),
		"apply_mix_settings applies known buses and ignores unknown ones")
	st.reset_mix_defaults()
	t._check(is_equal_approx(st.get_bus_volume(&"Music"), 0.75) and not st.is_bus_muted(&"Music"),
		"reset_mix_defaults restores safe defaults")

	# Context transitions: title -> day -> night (authored music silence) -> full silence
	var title_cmds := st.set_context(&"ctx_title")
	t._check(_has_cmd(title_cmds, AudioState.CommandKind.PLAY_MUSIC, &"cue_music_title"),
		"ctx_title starts title music test signal")
	t._check(st.active_ambience_cue == &"", "ctx_title has no ambience")

	var day_cmds := st.set_context(&"ctx_office_day")
	t._check(_has_cmd(day_cmds, AudioState.CommandKind.PLAY_MUSIC, &"cue_music_office_day")
		and _has_cmd(day_cmds, AudioState.CommandKind.PLAY_AMBIENCE, &"cue_amb_office_day"),
		"ctx_office_day starts daytime music and ambience")

	var night_cmds := st.set_context(&"ctx_office_night")
	t._check(_has_cmd(night_cmds, AudioState.CommandKind.STOP_MUSIC)
		and _has_cmd(night_cmds, AudioState.CommandKind.PLAY_AMBIENCE, &"cue_amb_office_night"),
		"day-to-night transition stops music into authored silence and crossfades to night ambience")
	t._check(st.active_music_cue == &"" and st.active_ambience_cue == &"cue_amb_office_night",
		"night state records silent music and active night ambience")

	var silence_cmds := st.set_context(&"ctx_office_quiet_study")
	t._check(_has_cmd(silence_cmds, AudioState.CommandKind.STOP_AMBIENCE)
		and st.active_music_cue == &"" and st.active_ambience_cue == &"",
		"quiet study context transitions cleanly to full silence")

	# Special event push & return restores prior context
	st.set_context(&"ctx_office_day")
	var push_cmds := st.push_special_event(&"ctx_special_event")
	t._check(st.effective_context_id() == &"ctx_special_event"
		and _has_cmd(push_cmds, AudioState.CommandKind.PLAY_MUSIC, &"cue_music_special_event")
		and _has_cmd(push_cmds, AudioState.CommandKind.STOP_AMBIENCE),
		"special event overlay replaces active beds")
	var pop_cmds := st.pop_special_event()
	t._check(st.effective_context_id() == &"ctx_office_day"
		and _has_cmd(pop_cmds, AudioState.CommandKind.PLAY_MUSIC, &"cue_music_office_day")
		and _has_cmd(pop_cmds, AudioState.CommandKind.PLAY_AMBIENCE, &"cue_amb_office_day"),
		"returning from special event restores prior office daytime beds")


# --- 3. Overlap, cooldown, priority eviction, and ducking --------------------

func _test_overlap_priority_and_ducking() -> void:
	var loaded := AudioLoader.load_file(MANIFEST_PATH)
	if not loaded.is_ok():
		return
	var st := AudioState.new(loaded.catalog)
	st.set_context(&"ctx_office_day")

	# Cooldown & per-cue polyphony prevention
	var first_knock := st.play_cue(&"cue_sfx_visitor_knock")
	t._check(first_knock.accepted and _has_cmd(first_knock.commands, AudioState.CommandKind.PLAY_SFX, &"cue_sfx_visitor_knock"),
		"visitor knock plays")
	t._check(_has_cmd(first_knock.commands, AudioState.CommandKind.VISUAL_CUE, &"cue_sfx_visitor_knock"),
		"visitor knock emits accessible visual cue")
	t._check(st.current_music_duck_db < 0.0 and st.current_ambience_duck_db < 0.0,
		"salient visitor knock ducks music and ambience")

	var dup_knock := st.play_cue(&"cue_sfx_visitor_knock")
	t._check(not dup_knock.accepted and dup_knock.reason == "cooldown",
		"immediate repeated knock is blocked by cooldown (no double playback)")

	# Advance past duck hold & cooldown: duck restores to 0.0 dB
	var step_cmds := st.step(1.5)
	t._check(is_equal_approx(st.current_music_duck_db, 0.0) and is_equal_approx(st.current_ambience_duck_db, 0.0),
		"ducking releases back to 0 dB after hold duration")
	t._check(_has_cmd(step_cmds, AudioState.CommandKind.SET_DUCK),
		"releasing duck emits SET_DUCK command")

	# Per-cue polyphony cap on telephone ring (max_polyphony=1, duration=1.1s, cooldown=1.2s)
	var ring1 := st.play_cue(&"cue_sfx_telephone_ring", {"duration_override": 2.0})
	t._check(ring1.accepted, "first telephone ring accepted")
	st.step(1.3)  # past cooldown (1.2s), still playing (duration 2.0s)
	var ring2 := st.play_cue(&"cue_sfx_telephone_ring")
	t._check(not ring2.accepted and ring2.reason == "polyphony_cap",
		"overlapping telephone ring is prevented by max_polyphony=1")
	st.step(1.0)

	# Global voice cap (MAX_CONCURRENT_SFX = 8) & priority eviction
	var custom_cat := _make_pool_test_catalog()
	var pool_st := AudioState.new(custom_cat)
	for i in AudioState.MAX_CONCURRENT_SFX:
		var r := pool_st.play_cue(&"cue_low")
		t._check(r.accepted, "voice %d fills bounded SFX pool" % i)
	t._check(pool_st.active_voices.size() == AudioState.MAX_CONCURRENT_SFX,
		"SFX voice pool reaches cap cleanly")
	var low_rejected := pool_st.play_cue(&"cue_low_b")
	t._check(not low_rejected.accepted and low_rejected.reason == "voice_pool_full",
		"equal-priority cue is rejected when voice pool is full")
	var high_evict := pool_st.play_cue(&"cue_high")
	t._check(high_evict.accepted and _has_cmd(high_evict.commands, AudioState.CommandKind.STOP_VOICE),
		"higher-priority cue evicts lowest-priority oldest voice")
	t._check(pool_st.active_voices.size() == AudioState.MAX_CONCURRENT_SFX,
		"voice pool never exceeds MAX_CONCURRENT_SFX")


# --- 4. Reload guard, suspend/resume, and audio-off --------------------------

func _test_reload_suspend_and_audio_off() -> void:
	var loaded := AudioLoader.load_file(MANIFEST_PATH)
	if not loaded.is_ok():
		return
	var st := AudioState.new(loaded.catalog)
	st.set_context(&"ctx_office_day")

	# Reload guard suppresses surprise cues but allows ordinary physical SFX
	st.begin_reload_guard(1.0)
	var suppressed_knock := st.play_cue(&"cue_sfx_visitor_knock")
	t._check(not suppressed_knock.accepted and suppressed_knock.reason == "suppressed_on_reload"
		and suppressed_knock.commands.is_empty(),
		"reload guard suppresses surprise visitor knock with no sound or surprise visual cue")
	var suppressed_ring := st.play_cue(&"cue_sfx_telephone_ring")
	t._check(not suppressed_ring.accepted and suppressed_ring.reason == "suppressed_on_reload",
		"reload guard suppresses surprise telephone ring")
	var page_ok := st.play_cue(&"cue_sfx_book_page_turn")
	t._check(page_ok.accepted, "non-surprise physical interaction still allowed during reload guard")
	st.step(1.1)
	var after_guard := st.play_cue(&"cue_sfx_visitor_knock")
	t._check(after_guard.accepted, "visitor knock works once reload guard expires")
	st.step(1.5)

	# Suspend / resume
	var sus_cmds := st.suspend()
	t._check(st.suspended and _has_cmd(sus_cmds, AudioState.CommandKind.SUSPEND), "suspend emits SUSPEND")
	t._check(st.suspend().is_empty(), "suspend is idempotent")
	var during_sus := st.play_cue(&"cue_sfx_door_latch")
	t._check(not during_sus.accepted and during_sus.reason == "suspended", "cues rejected while suspended")
	var clock_before := st.clock_seconds
	st.step(5.0)
	t._check(is_equal_approx(st.clock_seconds, clock_before), "clock pauses while suspended")
	var res_cmds := st.resume()
	t._check(not st.suspended and _has_cmd(res_cmds, AudioState.CommandKind.RESUME), "resume emits RESUME")
	t._check(st.play_cue(&"cue_sfx_door_latch").accepted, "cues accepted again after resume")

	# Audio-off operation: stops all audio, still emits accessible visual cues
	var off_cmds := st.set_audio_enabled(false)
	t._check(not st.audio_enabled and _has_cmd(off_cmds, AudioState.CommandKind.STOP_ALL_AUDIO),
		"audio-off emits STOP_ALL_AUDIO")
	t._check(st.active_music_cue == &"" and st.active_ambience_cue == &"" and st.active_voices.is_empty(),
		"audio-off clears active beds and voices")
	var off_ring := st.play_cue(&"cue_sfx_telephone_ring")
	t._check(off_ring.accepted and off_ring.reason == "audio_off_visual_only",
		"audio-off accepts salient cue as visual-only")
	t._check(_has_cmd(off_ring.commands, AudioState.CommandKind.VISUAL_CUE, &"cue_sfx_telephone_ring")
		and not _has_cmd(off_ring.commands, AudioState.CommandKind.PLAY_SFX),
		"audio-off emits accessible visual cue without PLAY_SFX")
	var on_cmds := st.set_audio_enabled(true)
	t._check(st.audio_enabled and _has_cmd(on_cmds, AudioState.CommandKind.PLAY_MUSIC, &"cue_music_office_day"),
		"re-enabling audio restores active context beds")


# --- 5. Live AudioDirector: buses, bounded pool, missing-asset resilience ----

func _test_director_buses_and_resources() -> void:
	var director := AudioDirector.new()
	director.suspend_on_focus_loss = false
	t.root.add_child(director)
	await t._frames(1)

	for bus: StringName in AudioCatalog.SHARED_BUSES:
		var idx := AudioServer.get_bus_index(bus)
		t._check(idx != -1, "AudioServer has shared bus %s" % bus)
		if bus != &"Master" and idx != -1:
			t._check(AudioServer.get_bus_send(idx) == &"Master", "bus %s routes to Master" % bus)

	var res := director.load_manifest(MANIFEST_PATH)
	t._check(res.is_ok(), "AudioDirector loads production manifest")
	t._check(director.player_count() == 12, "AudioDirector creates fixed pool of 12 players (2 music + 2 ambience + 8 SFX)")

	# Independent bus levels & mute propagate to AudioServer
	director.set_bus_volume(&"Music", 0.5)
	director.set_bus_muted(&"SFX", true)
	var m_idx := AudioServer.get_bus_index(&"Music")
	var s_idx := AudioServer.get_bus_index(&"SFX")
	t._check(absf(AudioServer.get_bus_volume_db(m_idx) - linear_to_db(0.5)) < 0.05,
		"AudioDirector applies Music bus volume to AudioServer")
	t._check(AudioServer.is_bus_mute(s_idx) and not AudioServer.is_bus_mute(m_idx),
		"AudioDirector applies SFX mute independently to AudioServer")
	director.reset_mix_defaults()

	# Drive transitions and repeated SFX triggers; confirm zero runaway players
	var visual_cues: Array[String] = []
	director.visual_cue_triggered.connect(func(_id: StringName, text: String) -> void: visual_cues.append(text))
	director.set_context(&"ctx_office_day")
	director.play_cue(&"cue_sfx_visitor_knock")
	for i in 12:
		director.play_cue(&"cue_sfx_book_page_turn")
		director.state.step(0.2)
	director.push_special_event(&"ctx_special_event")
	director.pop_special_event()
	director.set_context(&"ctx_office_night")
	director.suspend()
	director.resume()
	director.set_audio_enabled(false)
	director.play_cue(&"cue_sfx_telephone_ring")
	director.set_audio_enabled(true)
	await t._frames(1)

	t._check(director.player_count() == 12, "player count stays strictly fixed at 12 after stress triggers (no runaway players)")
	t._check(visual_cues.size() >= 2, "accessible visual_cue_triggered fires for knock and audio-off ring")

	director.queue_free()
	await t._frames(2)


# --- 6. Production proof: HistorianOffice knock routes through SFX bus -------

func _test_office_knock_routing() -> void:
	var office: HistorianOffice = await t._new_office()
	var knock_node: Node = office.get_node_or_null("KnockSound")
	t._check(knock_node is AudioStreamPlayer, "HistorianOffice keeps its KnockSound AudioStreamPlayer")
	if knock_node is AudioStreamPlayer:
		var player := knock_node as AudioStreamPlayer
		t._check(player.bus == AudioDirector.BUS_SFX, "existing visitor knock is routed through the SFX bus")
		t._check(player.stream == KnockSound.stream(), "existing synthesized KnockSound stream is preserved")

	# Verify accessible visual cue still fires even when SFX bus is muted
	var sfx_idx := AudioServer.get_bus_index(AudioDirector.BUS_SFX)
	t._check(sfx_idx != -1, "SFX bus exists when HistorianOffice is running")
	AudioServer.set_bus_mute(sfx_idx, true)
	office._on_knocked(&"case_demo_kells_crossing")
	await t._frames(1)
	t._check(office.door.visible, "door visual cue remains visible when SFX bus is muted")
	AudioServer.set_bus_mute(sfx_idx, false)

	await t._free(office)


# --- 7. Playable AudioWorkshop scene checks ----------------------------------

func _test_audio_workshop_scene() -> void:
	var workshop: AudioWorkshop = load(WORKSHOP_SCENE).instantiate()
	t.root.add_child(workshop)
	await t._frames(2)

	t._check(workshop.director != null and workshop.director.state.base_context_id == &"ctx_office_day",
		"AudioWorkshop opens in ctx_office_day")

	# Day -> Night button
	workshop.day_to_night_button.pressed.emit()
	await t._frames(1)
	t._check(workshop.director.state.base_context_id == &"ctx_office_night"
		and workshop.director.state.active_music_cue == &"",
		"Day -> Night button transitions to night with authored music silence")

	# Special event enter & return
	workshop.special_event_enter_button.pressed.emit()
	await t._frames(1)
	t._check(workshop.director.state.overlay_context_id == &"ctx_special_event"
		and not workshop.special_event_return_button.disabled,
		"Enter Special Event activates overlay and enables Return button")
	workshop.special_event_return_button.pressed.emit()
	await t._frames(1)
	t._check(workshop.director.state.overlay_context_id == &""
		and workshop.director.state.effective_context_id() == &"ctx_office_night",
		"Return from Special Event restores ctx_office_night")

	# Trigger knock & burst test
	workshop.cue_buttons[&"cue_sfx_visitor_knock"].pressed.emit()
	await t._frames(1)
	t._check(workshop.visual_cue_label.text.contains("Knock at the office door"),
		"workshop displays accessible visual cue for knock")
	workshop.burst_button.pressed.emit()
	await t._frames(1)
	t._check(workshop.director.player_count() == 12, "burst test keeps fixed player count")

	# Audio-off mode still updates visual cue banner
	workshop.audio_off_button.button_pressed = true
	await t._frames(1)
	t._check(not workshop.director.state.audio_enabled, "Audio Off button disables audio output")
	workshop.cue_buttons[&"cue_sfx_telephone_ring"].pressed.emit()
	await t._frames(1)
	t._check(workshop.visual_cue_label.text.contains("telephone rings"),
		"Audio Off mode still presents accessible visual cue for telephone ring")
	workshop.audio_off_button.button_pressed = false

	# Suspend / resume & reload guard & validation
	workshop.suspend_button.button_pressed = true
	t._check(workshop.director.state.suspended, "Suspend toggle suspends director")
	workshop.suspend_button.button_pressed = false
	t._check(not workshop.director.state.suspended, "Suspend toggle resumes director")

	workshop.reload_guard_button.pressed.emit()
	t._check(workshop.director.state.is_reload_guard_active(), "Simulate Reload activates reload guard")

	workshop.validate_button.pressed.emit()
	t._check(workshop.validation_label.text.contains("Production manifest: OK")
		and workshop.validation_label.text.contains("Broken fixture"),
		"Validate button reports production OK and broken fixture diagnostics")

	# Narrow landscape layout sanity check (800x360)
	t.root.size = Vector2i(800, 360)
	await t._frames(2)
	t._check(workshop.size.x >= 800.0 and workshop.size.y >= 360.0,
		"AudioWorkshop lays out cleanly at 800x360")
	t.root.size = t.BASE_SIZE
	await t._frames(1)

	workshop.queue_free()
	await t._frames(2)


# --- Helpers -----------------------------------------------------------------

func _has_cmd(cmds: Array[AudioState.Command], kind: AudioState.CommandKind, cue_id := &"") -> bool:
	for c in cmds:
		if c.kind == kind and (cue_id == &"" or c.cue_id == cue_id):
			return true
	return false


func _make_pool_test_catalog() -> AudioCatalog:
	var cat := AudioCatalog.new()
	cat.id = &"audio_pool_test"
	var low := AudioCatalog.Cue.new()
	low.id = &"cue_low"
	low.kind = AudioCatalog.KIND_SFX
	low.bus = AudioCatalog.BUS_SFX
	low.asset_path = "res://assets/audio/sfx/sfx_paper_handle.wav"
	low.duration_seconds = 2.0
	low.max_polyphony = 8
	low.priority = 20
	cat.cues[low.id] = low

	var low_b := AudioCatalog.Cue.new()
	low_b.id = &"cue_low_b"
	low_b.kind = AudioCatalog.KIND_SFX
	low_b.bus = AudioCatalog.BUS_SFX
	low_b.asset_path = "res://assets/audio/sfx/sfx_paper_handle.wav"
	low_b.duration_seconds = 2.0
	low_b.max_polyphony = 2
	low_b.priority = 20
	cat.cues[low_b.id] = low_b

	var high := AudioCatalog.Cue.new()
	high.id = &"cue_high"
	high.kind = AudioCatalog.KIND_EVENT
	high.bus = AudioCatalog.BUS_SFX
	high.asset_path = "res://assets/audio/sfx/sfx_telephone_ring.wav"
	high.duration_seconds = 1.0
	high.max_polyphony = 1
	high.priority = 95
	cat.cues[high.id] = high
	return cat
