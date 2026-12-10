extends SceneTree
## Writes the placeholder sounds (SynthSounds) used by content/audio/audio.json to
## assets/audio/placeholder/ as 16-bit mono WAV files. Engineering fixtures, not the
## game's sound: replace any file with an authored one of the same name, or point the
## cue at a new file (see docs/audio.md).
##
##   godot --headless --path . --script res://tools/render_audio_placeholders.gd
##   godot --headless --path . --import

const OUT := "res://assets/audio/placeholder/"
const FILES: PackedStringArray = [
	"page_turn", "drawer", "door", "paper", "telephone_ring", "event_chime",
	"music_test_title", "music_test_day", "music_test_late", "music_test_night",
	"music_test_elsewhere", "music_test_event", "ambience_test_room", "ambience_test_outdoors",
]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var failed := 0
	for sound_name in FILES:
		var wav := SynthSounds.stream(StringName(sound_name))
		var path := OUT + sound_name + ".wav"
		if wav == null or wav.save_to_wav(ProjectSettings.globalize_path(path)) != OK:
			printerr("could not write " + path)
			failed += 1
		else:
			print("wrote " + path)
	quit(1 if failed > 0 else 0)
