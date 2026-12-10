class_name AudioTests
extends RefCounted
## Build 021 (issue #58): the sound of Archivist. Catalog validation (missing assets,
## unknown or malformed entries, authored silence); the deterministic mix (contexts,
## overlays and returning from them, repeat and overlap prevention, priority, ducking,
## suspension, levels); the director driving real AudioStreamPlayers on the four buses
## (routing, crossfades, silence, special events, flooding, suspend/resume, missing
## sounds, an empty catalog, mute); and the office (knock on the SFX bus with its
## visible pulse kept, the context following day and night, nothing replayed on
## reload). These run on Godot's dummy audio driver: they check state and the commands
## given to the players, never what is heard.

const CATALOG := "res://content/audio/audio.json"

var t
var _catalog: AudioCatalog.Result


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	AudioDirector.ensure_buses()
	_catalog = AudioCatalog.load_file(CATALOG, SynthSounds.names())
	_test_shipped_catalog()
	_test_catalog_diagnostics()
	_test_mix_contexts()
	_test_mix_one_shots()
	_test_mix_levels()
	_test_synth_sounds()
	await _test_director_routing()
	await _test_director_contexts()
	await _test_director_crossfade()
	await _test_director_one_shots()
	await _test_director_suspend()
	await _test_director_without_audio()
	await _test_office_audio()


# --- Catalog ---------------------------------------------------------------------------

func _test_shipped_catalog() -> void:
	t._check(_catalog.is_ok() and _catalog.warnings.is_empty(),
		"the shipped audio catalog loads with no problems: %s" % "; ".join(_catalog.errors + _catalog.warnings))
	for id: StringName in _catalog.cues:
		t._check(_catalog.cues[id].available, "cue %s has a playable source" % id)
	for id: StringName in [&"office_day", &"office_late_afternoon", &"office_night"]:
		var c := _catalog.context(id)
		t._check(c != null and c.music == &"" and c.ambience == &"",
			"production context %s is authored silence until the music is decided" % id)
	t._check(_catalog.cue(&"sfx_knock").source == "synth:knock" and _catalog.cue(&"sfx_knock").bus() == AudioCatalog.BUS_SFX,
		"the knock is the existing synthesized knock, on the SFX bus")
	t._check(_catalog.cue(&"music_test_day").bus() == AudioCatalog.BUS_MUSIC
		and _catalog.cue(&"ambience_test_room").bus() == AudioCatalog.BUS_AMBIENCE
		and _catalog.cue(&"event_demo_marker").bus() == AudioCatalog.BUS_SFX, "each kind has its bus")


func _test_catalog_diagnostics() -> void:
	var missing := AudioCatalog.load_file("res://content/audio/does_not_exist.json")
	t._check(not missing.is_ok() and t._any_contains(missing.errors, "not found"), "a missing catalog is diagnosed")
	var malformed := AudioCatalog.parse_text("{ oops", "fixture.json")
	t._check(not malformed.is_ok() and t._any_contains(malformed.errors, "malformed JSON"), "malformed JSON is diagnosed")
	var version := AudioCatalog.parse_dictionary({"schema_version": 9}, "fixture.json")
	t._check(t._any_contains(version.errors, "Unsupported schema_version"), "an unknown schema version is refused")
	var data := {
		"schema_version": 1,
		"cues": [
			{"id": "sfx_ok", "kind": "sfx", "source": "synth:paper"},
			{"id": "sfx_gone", "kind": "sfx", "source": "res://assets/audio/placeholder/not_there.wav", "caption": "Gone."},
			{"id": "sfx_nosynth", "kind": "sfx", "source": "synth:no_such_sound"},
			{"id": "sfx_ok", "kind": "sfx", "source": "synth:paper"},
			{"id": "Bad Id", "kind": "sfx", "source": "synth:paper"},
			{"id": "sfx_kind", "kind": "fanfare", "source": "synth:paper"},
			{"id": "sfx_path", "kind": "sfx", "source": "http://example.invalid/x.wav"},
			{"id": "sfx_ext", "kind": "sfx", "source": "res://icon.svg"},
			{"id": "music_duck", "kind": "music", "source": "synth:music_test_day", "duck_db": -6},
			"not an object",
		],
		"contexts": [
			{"id": "ctx_silent", "music": "", "ambience": ""},
			{"id": "ctx_missing_cue", "music": "music_nowhere", "ambience": ""},
			{"id": "ctx_wrong_kind", "music": "sfx_ok", "ambience": ""},
			{"id": "ctx_no_layers"},
		],
	}
	var result := AudioCatalog.parse_dictionary(data, "fixture.json", SynthSounds.names())
	for expected: String in ["\"sfx_ok\" is duplicated", "id must be", "kind must be one of", "source must be res://",
			"source must be .wav", "only effects and events may duck", "cues[9] must be an object",
			"no cue \"music_nowhere\"", "\"sfx_ok\" is not music", "must name music and ambience"]:
		t._check(t._any_contains(result.errors, expected), "audio diagnostic reported: %s" % expected)
	t._check(t._any_contains(result.warnings, "missing asset") and not result.cue(&"sfx_gone").available,
		"a missing asset is a warning and leaves its cue silent, not an error")
	t._check(t._any_contains(result.warnings, "unknown synthesized sound") and not result.cue(&"sfx_nosynth").available,
		"an unknown synthesized sound is a warning")
	t._check(result.context(&"ctx_silent") != null and result.cue(&"sfx_ok").available, "the good entries survive the bad")


# --- Mix (no audio) --------------------------------------------------------------------

func _test_mix_contexts() -> void:
	var mix := AudioMix.new(_catalog)
	t._check(mix.context_id() == &"" and mix.music_cue() == &"" and mix.ambience_cue() == &"", "a new mix is silent")
	t._check(mix.set_base(&"workshop_office_day") and mix.music_cue() == &"music_test_day"
		and mix.ambience_cue() == &"ambience_test_room", "a context names its music and ambience")
	t._check(not mix.set_base(&"workshop_office_day"), "asking for the same context again changes nothing (no restart)")
	t._check(not mix.set_base(&"no_such_context") and mix.context_id() == &"workshop_office_day", "an unknown context is ignored")
	t._check(mix.set_base(&"workshop_silence") and mix.music_cue() == &"" and mix.ambience_cue() == &"", "authored silence")
	t._check(mix.set_base(&"workshop_study_quiet") and mix.music_cue() == &"" and mix.ambience_cue() == &"ambience_test_room",
		"quiet study: room tone without music")
	mix.set_base(&"workshop_office_night")
	t._check(mix.push_overlay(&"workshop_special_event") and mix.music_cue() == &"music_test_event",
		"a special event is laid over the night")
	t._check(not mix.push_overlay(&"workshop_special_event"), "pushing the same overlay twice does nothing")
	mix.set_base(&"workshop_office_late")
	t._check(mix.context_id() == &"workshop_special_event", "the base may change under an overlay without interrupting it")
	t._check(mix.pop_overlay(&"workshop_special_event") and mix.context_id() == &"workshop_office_late"
		and mix.music_cue() == &"music_test_late", "returning from the event finds the context as it now is")
	t._check(not mix.pop_overlay(), "returning with nothing laid over changes nothing")
	for i in AudioMix.MAX_OVERLAYS + 3:
		mix.push_overlay(&"workshop_special_event" if i % 2 == 0 else &"workshop_elsewhere")
	t._check(mix.overlays().size() == AudioMix.MAX_OVERLAYS, "overlays cannot pile up without bound")


func _test_mix_one_shots() -> void:
	var mix := AudioMix.new(_catalog, 3)
	var first := mix.request(&"sfx_page_turn", 10.0, 0.45)
	t._check(first.ok and first.slot == 0, "an effect plays")
	t._check(mix.request(&"sfx_page_turn", 10.05, 0.45).reason == AudioMix.COOLDOWN, "a repeat within its cooldown is refused")
	t._check(mix.request(&"sfx_page_turn", 10.2, 0.45).ok, "after the cooldown it may overlap itself (max_voices 2)")
	t._check(mix.request(&"sfx_page_turn", 10.4, 0.45).reason == AudioMix.TOO_MANY, "but not beyond max_voices")
	t._check(mix.voice_count() == 2 and mix.request(&"sfx_drawer", 10.4, 0.7).ok and mix.voice_count() == 3, "voices are counted")
	t._check(mix.request(&"sfx_paper", 10.4, 0.5).reason == AudioMix.BUSY, "a full pool refuses an equal or lesser cue")
	var ring := mix.request(&"sfx_telephone_ring", 10.4, 2.2)
	t._check(ring.ok and ring.replaced == &"sfx_page_turn" and mix.voice_count() == 3,
		"a higher-priority cue takes the place of the weakest, oldest voice")
	t._check(is_equal_approx(mix.duck_db(), -6.0), "the ring ducks music and ambience while it sounds")
	t._check(mix.request(&"event_demo_marker", 10.5, 2.0).ok and is_equal_approx(mix.duck_db(), -12.0), "the deepest duck wins")
	mix.release(20.0)
	t._check(mix.voice_count() == 0 and mix.duck_db() == 0.0, "finished voices are released and the duck lifts")
	t._check(mix.request(&"music_test_day", 21.0).reason == AudioMix.NOT_ONE_SHOT, "music is not a one-shot")
	t._check(mix.request(&"nothing", 21.0).reason == AudioMix.UNKNOWN, "an unknown cue is refused")
	mix.suspended = true
	t._check(mix.request(&"sfx_door", 21.0).reason == AudioMix.SUSPENDED and mix.voice_count() == 0,
		"while suspended nothing starts, and nothing is queued")
	mix.suspended = false
	t._check(mix.request(&"sfx_door", 21.0).ok, "after resuming it may play")
	mix.stop_all()
	t._check(mix.voice_count() == 0, "stop_all forgets every voice")


func _test_mix_levels() -> void:
	var mix := AudioMix.new(_catalog)
	for bus in AudioCatalog.BUSES:
		t._check(mix.levels[bus] == 1.0 and not mix.muted[bus], "%s starts at full level, unmuted" % bus)
	t._check(mix.set_level(AudioCatalog.BUS_MUSIC, 2.0) and mix.levels[AudioCatalog.BUS_MUSIC] == 1.0
		and mix.set_level(AudioCatalog.BUS_MUSIC, -1.0) and mix.level_db(AudioCatalog.BUS_MUSIC) == -80.0, "levels are clamped")
	mix.set_level(AudioCatalog.BUS_SFX, 0.5)
	t._check(is_equal_approx(mix.level_db(AudioCatalog.BUS_SFX), linear_to_db(0.5)), "a level maps to decibels")
	t._check(not mix.set_level(&"Voice", 0.5) and not mix.set_muted(&"Voice", true), "unknown buses are refused")


func _test_synth_sounds() -> void:
	for sound_name in SynthSounds.names():
		var s := SynthSounds.stream(StringName(sound_name))
		t._check(s != null and s.get_length() > 0.1, "placeholder %s is made" % sound_name)
	t._check(SynthSounds.stream(&"knock") == KnockSound.stream(), "the knock is the existing synthesized knock, unchanged")
	t._check(SynthSounds.stream(&"music_test_day").loop_mode == AudioStreamWAV.LOOP_FORWARD
		and SynthSounds.stream(&"paper").loop_mode == AudioStreamWAV.LOOP_DISABLED, "loops loop, effects do not")
	t._check(SynthSounds.stream(&"nothing") == null, "an unknown synthesized sound is null")


# --- Director --------------------------------------------------------------------------

func _director(catalog: AudioCatalog.Result = null, fade_scale := 0.0) -> AudioDirector:
	var d := AudioDirector.new(catalog if catalog else _catalog)
	d.fade_scale = fade_scale
	d.set_clock(100.0)
	t.root.add_child(d)
	return d


func _free_director(d: AudioDirector) -> void:
	for bus in AudioCatalog.BUSES:
		d.set_bus_mute(bus, false)
		d.set_bus_volume(bus, 1.0)
	d.queue_free()
	await t._frames(1)


func _test_director_routing() -> void:
	for bus in AudioCatalog.BUSES:
		t._check(AudioServer.get_bus_index(bus) >= 0, "bus %s exists" % bus)
	for bus in [AudioCatalog.BUS_MUSIC, AudioCatalog.BUS_AMBIENCE, AudioCatalog.BUS_SFX]:
		t._check(AudioServer.get_bus_send(AudioServer.get_bus_index(bus)) == AudioCatalog.BUS_MASTER, "%s sends to Master" % bus)
	var count := AudioServer.bus_count
	AudioDirector.ensure_buses()
	t._check(AudioServer.bus_count == count, "ensuring the buses twice adds none")
	var d := _director()
	await t._frames(1)
	t._check(d.music_players().all(func(p: AudioStreamPlayer) -> bool: return p.bus == AudioCatalog.BUS_MUSIC)
		and d.ambience_players().all(func(p: AudioStreamPlayer) -> bool: return p.bus == AudioCatalog.BUS_AMBIENCE)
		and d.effect_players().all(func(p: AudioStreamPlayer) -> bool: return p.bus == AudioCatalog.BUS_SFX),
		"music, ambience and effect players are on their buses")
	t._check(d.effect_players().size() == AudioDirector.POOL_SIZE and d.get_child_count() == 4 + AudioDirector.POOL_SIZE,
		"a fixed set of players: two per layer and a bounded effect pool")
	t._check(d.set_bus_volume(AudioCatalog.BUS_MUSIC, 0.5)
		and is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(AudioCatalog.BUS_MUSIC)), linear_to_db(0.5)),
		"a bus level reaches the AudioServer")
	t._check(d.set_bus_volume(AudioCatalog.BUS_AMBIENCE, 0.0)
		and AudioServer.get_bus_volume_db(AudioServer.get_bus_index(AudioCatalog.BUS_AMBIENCE)) == AudioDirector.SILENT_DB,
		"level 0 is silence")
	t._check(d.set_bus_mute(AudioCatalog.BUS_SFX, true) and AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioCatalog.BUS_SFX))
		and not AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioCatalog.BUS_MUSIC)), "buses mute independently")
	t._check(not d.set_bus_volume(&"Voice", 0.3) and not AudioDirector.apply_bus_mute(&"Voice", true), "an unknown bus is refused")
	t._check(AudioDirector.apply_bus_volume(AudioCatalog.BUS_MASTER, 0.8)
		and is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.8)), "the static interface for the settings build")
	await _free_director(d)
	AudioDirector.apply_bus_volume(AudioCatalog.BUS_MASTER, 1.0)


func _test_director_contexts() -> void:
	var d := _director()
	await t._frames(1)
	t._check(d.music_players_playing() == 0 and d.ambience_players_playing() == 0, "a director starts silent")
	var changes: Array[StringName] = []
	d.context_changed.connect(func(id: StringName) -> void: changes.append(id))
	t._check(d.set_context(&"workshop_office_day") and d.music_cue() == &"music_test_day" and d.ambience_cue() == &"ambience_test_room"
		and d.music_players_playing() == 1 and d.ambience_players_playing() == 1, "daytime: music and room tone play")
	var playing: AudioStreamPlayer = d.music_players().filter(func(p: AudioStreamPlayer) -> bool: return p.playing)[0]
	t._check(playing.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and playing.volume_db > -30.0, "the music loops, audibly")
	t._check(not d.set_context(&"workshop_office_day") and d.music_players_playing() == 1, "the same context again restarts nothing")
	t._check(d.set_context(&"workshop_office_late") and d.music_cue() == &"music_test_late" and d.ambience_cue() == &"ambience_test_room"
		and d.music_players_playing() == 1, "late afternoon: the music changes, the room tone carries on")
	t._check(d.set_context(&"workshop_office_night") and d.music_cue() == &"music_test_night", "night")
	t._check(d.set_context(&"workshop_silence") and d.music_players_playing() == 0 and d.ambience_players_playing() == 0,
		"a silent interval: nothing plays")
	t._check(d.set_context(&"workshop_elsewhere") and d.ambience_cue() == &"ambience_test_outdoors", "another place")
	t._check(d.push_context(&"workshop_special_event") and d.music_cue() == &"music_test_event" and d.ambience_cue() == &""
		and d.ambience_players_playing() == 0, "a special event takes over")
	t._check(d.pop_context(&"workshop_special_event") and d.music_cue() == &"music_test_elsewhere"
		and d.ambience_cue() == &"ambience_test_outdoors" and d.music_players_playing() == 1, "and returns to where it was")
	t._check(changes == [&"workshop_office_day", &"workshop_office_late", &"workshop_office_night", &"workshop_silence",
		&"workshop_elsewhere", &"workshop_special_event", &"workshop_elsewhere"], "each change is announced once")
	d.stop_all()
	t._check(d.music_players_playing() == 0 and d.music_cue() == &"", "stop_all silences the loops")
	d.restore_context()
	t._check(d.music_cue() == &"music_test_elsewhere" and d.music_players_playing() == 1, "restore_context brings them back")
	await _free_director(d)


func _test_director_crossfade() -> void:
	var d := _director(null, 0.1)  # the night's 4 s fade lasts 0.4 s
	await t._frames(1)
	d.set_context(&"workshop_office_day")
	await _until(func() -> bool: return not d.is_crossfading(), 3.0)
	d.set_context(&"workshop_office_night")
	await t._frames(2)
	t._check(d.is_crossfading() and d.music_players_playing() == 2, "day to night: both musics sound during the crossfade")
	await _until(func() -> bool: return not d.is_crossfading(), 3.0)
	await t._frames(1)
	t._check(d.music_players_playing() == 1 and d.music_cue() == &"music_test_night", "after it, only the night's music")
	# Back and forth faster than the fade: never more than two players.
	for id in [&"workshop_office_day", &"workshop_office_night", &"workshop_office_day", &"workshop_silence", &"workshop_office_day"]:
		d.set_context(id)
		await t._frames(1)
		t._check(d.music_players_playing() <= 2, "a quick change keeps at most two music players (%s)" % id)
	await _until(func() -> bool: return not d.is_crossfading(), 3.0)
	await t._frames(1)
	t._check(d.music_players_playing() == 1 and d.music_cue() == &"music_test_day", "and settles on the last context")
	d.set_context(&"workshop_silence")
	await t._frames(1)
	t._check(d.is_crossfading(), "silence fades in too, rather than cutting off")
	await _until(func() -> bool: return not d.is_crossfading(), 3.0)
	await t._frames(1)
	t._check(d.music_players_playing() == 0 and d.ambience_players_playing() == 0, "and then nothing plays")
	await _free_director(d)


func _test_director_one_shots() -> void:
	var d := _director()
	await t._frames(1)
	var shown: Array[StringName] = []
	d.cue_shown.connect(func(id: StringName, _c: String) -> void: shown.append(id))
	t._check(d.play_cue(&"sfx_drawer") and d.voice_count() == 1, "an effect plays")
	var player: AudioStreamPlayer = d.effect_players()[0]
	t._check(player.playing and player.stream is AudioStreamWAV and player.bus == AudioCatalog.BUS_SFX, "on an SFX player")
	t._check(not d.play_cue(&"sfx_drawer") and d.last_refusal == AudioMix.COOLDOWN and d.voice_count() == 1,
		"a repeated request within the cooldown is refused")
	d.set_clock(100.5)
	t._check(not d.play_cue(&"sfx_drawer") and d.last_refusal == AudioMix.TOO_MANY, "and the drawer never overlaps itself")
	d.set_context(&"workshop_office_day")
	t._check(d.play_cue(&"event_demo_marker") and shown == [&"event_demo_marker"] and is_equal_approx(d.current_duck_db(), -12.0),
		"a significant event is shown and ducks the music")
	var music: AudioStreamPlayer = d.music_players().filter(func(p: AudioStreamPlayer) -> bool: return p.playing)[0]
	t._check(is_equal_approx(music.volume_db, _catalog.cue(&"music_test_day").volume_db - 12.0), "the music is lowered by the duck")
	d.set_clock(103.0)
	await t._frames(2)
	t._check(d.voice_count() == 0 and is_equal_approx(d.current_duck_db(), 0.0)
		and is_equal_approx(music.volume_db, _catalog.cue(&"music_test_day").volume_db), "when it ends the music comes back up")
	# A flood of requests: bounded voices, no runaway players.
	var now := 110.0
	for round in 20:
		now += 0.01
		d.set_clock(now)
		for id: StringName in _catalog.cues:
			d.play_cue(id)
	var playing := d.effect_players().filter(func(p: AudioStreamPlayer) -> bool: return p.playing).size()
	t._check(d.voice_count() <= AudioDirector.POOL_SIZE and playing <= AudioDirector.POOL_SIZE
		and d.get_child_count() == 4 + AudioDirector.POOL_SIZE, "a flood of cue requests stays within the pool (%d sounding)" % playing)
	t._check(shown.count(&"sfx_telephone_ring") == 1, "a repeated ring is shown once, not twenty times")
	t._check(d.mix.voices().any(func(v: AudioMix.Voice) -> bool: return v.cue_id == &"sfx_telephone_ring"),
		"the higher-priority ring holds its voice through the flood")
	d.set_bus_mute(AudioCatalog.BUS_MASTER, true)
	d.set_clock(200.0)
	shown.clear()
	t._check(d.play_cue(&"sfx_telephone_ring") and shown == [&"sfx_telephone_ring"], "muted, the ring is still shown")
	await _free_director(d)


func _test_director_suspend() -> void:
	var d := _director()
	await t._frames(1)
	d.set_context(&"workshop_office_night")
	d.play_cue(&"sfx_telephone_ring")
	var shown: Array[StringName] = []
	d.cue_shown.connect(func(id: StringName, _c: String) -> void: shown.append(id))
	var sounding := (d.music_players() + d.ambience_players() + d.effect_players()).filter(
		func(p: AudioStreamPlayer) -> bool: return p.playing)
	t._check(sounding.size() == 3, "night music, room tone and the ring sound")
	d.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	t._check(d.is_suspended() and sounding.all(func(p: AudioStreamPlayer) -> bool: return p.stream_paused and not p.playing),
		"the app paused: everything holds where it is")
	d.set_clock(150.0)
	t._check(not d.play_cue(&"event_demo_marker") and d.last_refusal == AudioMix.SUSPENDED and shown == [&"event_demo_marker"],
		"an event while suspended is not played later, but is still shown")
	d.set_context(&"workshop_office_day")
	t._check(d.music_cue() == &"music_test_day" and d.music_players_playing() == 0,
		"a context change while suspended does not start its music yet")
	d.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	t._check(not d.is_suspended() and d.music_players_playing() == 1 and d.ambience_players_playing() == 1
		and (d.music_players() + d.ambience_players()).all(func(p: AudioStreamPlayer) -> bool: return not p.stream_paused),
		"resumed: the day's music and the room tone continue")
	d.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t._check(not d.is_suspended(), "losing focus on the desktop keeps the sound by default")
	d.suspend_on_focus_loss = true
	d.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t._check(d.is_suspended(), "unless asked to suspend on focus loss")
	d.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	t._check(not d.is_suspended(), "and regaining focus resumes")
	d.suspend()
	d.suspend()
	d.resume()
	t._check(not d.is_suspended(), "suspend and resume are idempotent")
	await _free_director(d)


func _test_director_without_audio() -> void:
	# An empty catalog (audio switched off, or the catalog unusable): everything is quiet.
	var d := _director(AudioCatalog.empty())
	await t._frames(1)
	t._check(not d.set_context(&"office_day") and not d.play_cue(&"sfx_knock") and d.last_refusal == AudioMix.UNKNOWN
		and d.music_players_playing() == 0, "with no catalog every request is refused quietly")
	await _free_director(d)
	# A catalog whose files are missing: those cues are silent but shown.
	var broken := AudioCatalog.parse_dictionary({"schema_version": 1, "cues": [
		{"id": "music_gone", "kind": "music", "source": "res://assets/audio/placeholder/gone.ogg"},
		{"id": "event_gone", "kind": "event", "source": "res://assets/audio/placeholder/gone.wav", "caption": "Shown anyway."},
	], "contexts": [{"id": "ctx", "music": "music_gone", "ambience": ""}]}, "fixture.json", SynthSounds.names())
	t._check(broken.is_ok() and broken.warnings.size() == 2, "missing files are warnings")
	d = _director(broken)
	await t._frames(1)
	var shown: Array[String] = []
	d.cue_shown.connect(func(_id: StringName, caption: String) -> void: shown.append(caption))
	t._check(d.set_context(&"ctx") and d.music_cue() == &"" and d.music_players_playing() == 0, "missing music is silence")
	t._check(not d.play_cue(&"event_gone") and d.last_refusal == AudioMix.UNAVAILABLE and shown == ["Shown anyway."],
		"a missing event sound is refused, and its caption still shown")
	await _free_director(d)
	# Started muted (--mute-audio).
	AudioDirector.start_muted_default = true
	d = _director()
	await t._frames(1)
	t._check(d.is_bus_muted(AudioCatalog.BUS_MASTER) and AudioServer.is_bus_mute(0), "--mute-audio starts with Master muted")
	AudioDirector.start_muted_default = false
	await _free_director(d)
	t._check(not AudioServer.is_bus_mute(0), "and the tests leave it unmuted")


# --- Office ----------------------------------------------------------------------------

func _test_office_audio() -> void:
	var path: String = t.save_slot("audio_office")
	var office: HistorianOffice = await t._new_office(path)
	var audio := office.audio
	t._check(audio != null and audio.context_id() == &"office_day" and audio.music_players_playing() == 0
		and audio.ambience_players_playing() == 0, "the office starts in its daytime context: silent")
	t._check(office.get_node_or_null("KnockSound") == null, "the knock no longer has a player of its own")
	var knocks := office.door.knock_count
	audio.set_clock(1000.0)
	t._check(await t.arrive_all(office) == 1 and office.door.knock_count == knocks + 1, "a visitor knocks: the door pulses as before")
	var knock_players := audio.effect_players().filter(func(p: AudioStreamPlayer) -> bool: return p.stream == KnockSound.stream())
	t._check(knock_players.size() == 1 and knock_players[0].bus == AudioCatalog.BUS_SFX and audio.last_refusal == &"",
		"and the knock sounds once, through the SFX bus")
	t._check(knock_players[0].volume_db == -4.0, "at the knock's former level")
	office.session.seat_visitor(&"case_demo_kells_crossing")
	office.session.receive_case(&"case_demo_kells_crossing")
	office._render_room()
	t._check(audio.context_id() == &"office_late_afternoon", "late afternoon follows the light")
	office._on_evening_requested(office.session.progress.day)
	t._check(office.session.is_night() and audio.context_id() == &"office_night", "the evening brings the night's context")
	office.calendar_view.close()
	await t._frames(2)
	await t._free(office)
	# Reloaded at night: the context comes back; no one-shot is replayed.
	var again: HistorianOffice = await t._new_office(path)
	t._check(again.audio.context_id() == &"office_night" and again.audio.voice_count() == 0
		and again.audio.effect_players().all(func(p: AudioStreamPlayer) -> bool: return not p.playing),
		"a reload at night restores the context and replays no cue")
	await t._free(again)


func _until(condition: Callable, seconds: float) -> void:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await t._frames(1)
