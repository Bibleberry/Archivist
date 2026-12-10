class_name SynthSounds
extends RefCounted
## Placeholder sounds synthesized in code (Build 021). Engineering fixtures only: they
## prove the audio system and make each cue distinguishable while listening; they
## are not proposals for the game's music or sound design. No recorded, sampled or
## third-party audio is involved, and no existing composition is reproduced: the
## "music" signals are plain sustained test tones.
##
## A catalog cue can use one directly (`"source": "synth:page_turn"`).
## `tools/render_audio_placeholders.gd` also writes most of them to
## assets/audio/placeholder/ as WAV files, which is how the shipped catalog uses them:
## through the same path an authored recording will take.

const SFX_RATE := 22050
const LOOP_RATE := 16000
## Loops last exactly this long; every tone completes whole cycles in it, so the loop
## point is seamless.
const LOOP_SECONDS := 6.0

## The names that exist (each made by the function of the same name).
const SOUNDS := {
	&"knock": &"knock",
	&"page_turn": &"page_turn",
	&"drawer": &"drawer",
	&"door": &"door",
	&"paper": &"paper",
	&"telephone_ring": &"telephone_ring",
	&"event_chime": &"event_chime",
	&"music_test_title": &"music_test_title",
	&"music_test_day": &"music_test_day",
	&"music_test_late": &"music_test_late",
	&"music_test_night": &"music_test_night",
	&"music_test_elsewhere": &"music_test_elsewhere",
	&"music_test_event": &"music_test_event",
	&"ambience_test_room": &"ambience_test_room",
	&"ambience_test_outdoors": &"ambience_test_outdoors",
}

static var _cache: Dictionary[StringName, AudioStreamWAV] = {}


static func names() -> PackedStringArray:
	var out := PackedStringArray()
	for key: StringName in SOUNDS:
		out.append(String(key))
	return out


## The sound called `sound_name`, or null when there is none. Made once and shared.
static func stream(sound_name: StringName) -> AudioStreamWAV:
	if not SOUNDS.has(sound_name):
		return null
	if not _cache.has(sound_name):
		_cache[sound_name] = _make(sound_name)
	return _cache[sound_name]


static func _make(sound_name: StringName) -> AudioStreamWAV:
	match sound_name:
		&"knock": return KnockSound.stream()
		&"page_turn": return page_turn()
		&"drawer": return drawer()
		&"door": return door()
		&"paper": return paper()
		&"telephone_ring": return telephone_ring()
		&"event_chime": return event_chime()
		&"music_test_title": return music_test_title()
		&"music_test_day": return music_test_day()
		&"music_test_late": return music_test_late()
		&"music_test_night": return music_test_night()
		&"music_test_elsewhere": return music_test_elsewhere()
		&"music_test_event": return music_test_event()
		&"ambience_test_room": return ambience_test_room()
		&"ambience_test_outdoors": return ambience_test_outdoors()
	return null


# --- Effects ---------------------------------------------------------------------------

static func knock() -> AudioStreamWAV:
	return KnockSound.stream()


## A page lifted and laid over: a soft rising brush of noise, then a light slap.
static func page_turn() -> AudioStreamWAV:
	var rng := _rng(211)
	var n := int(SFX_RATE * 0.45)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / SFX_RATE
		var white := rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * 0.35
		var brush := sin(PI * clampf(t / 0.32, 0.0, 1.0)) * 0.35 * (white - lp)
		var slap := 0.0
		if t >= 0.33:
			slap = exp(-(t - 0.33) * 60.0) * 0.5 * lp
		out[i] = brush + slap
	return _wav(out, SFX_RATE)


## A wooden drawer sliding: low rumbling friction, then a soft stop.
static func drawer() -> AudioStreamWAV:
	var rng := _rng(337)
	var n := int(SFX_RATE * 0.7)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / SFX_RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.08
		var slide := clampf(t / 0.05, 0.0, 1.0) * clampf((0.55 - t) / 0.1, 0.0, 1.0)
		var rattle := 1.0 + 0.4 * sin(TAU * 31.0 * t)
		var stop := 0.0
		if t >= 0.55:
			var dt := t - 0.55
			stop = exp(-dt * 35.0) * 0.6 * sin(TAU * 90.0 * dt)
		out[i] = lp * 2.2 * slide * rattle + stop
	return _wav(out, SFX_RATE)


## A door: a short creak of the hinge, then a closing thud.
static func door() -> AudioStreamWAV:
	var rng := _rng(419)
	var n := int(SFX_RATE * 0.9)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / SFX_RATE
		var creak := 0.0
		if t < 0.5:
			phase += TAU * (380.0 + 140.0 * sin(TAU * 2.0 * t)) / SFX_RATE
			creak = sin(PI * t / 0.5) * 0.12 * signf(sin(phase)) * (0.6 + 0.4 * rng.randf())
		var thud := 0.0
		if t >= 0.6:
			var dt := t - 0.6
			thud = exp(-dt * 18.0) * (0.7 * sin(TAU * 70.0 * dt) + 0.2 * rng.randf_range(-1.0, 1.0) * exp(-dt * 80.0))
		out[i] = creak + thud
	return _wav(out, SFX_RATE)


## Paper handled: two quick crisp rustles.
static func paper() -> AudioStreamWAV:
	var rng := _rng(503)
	var n := int(SFX_RATE * 0.5)
	var out := PackedFloat32Array()
	out.resize(n)
	var prev := 0.0
	for i in n:
		var t := float(i) / SFX_RATE
		var white := rng.randf_range(-1.0, 1.0)
		var high := white - prev  # crude high-pass: crisp
		prev = white
		var env := 0.0
		for start in [0.0, 0.22]:
			var dt: float = t - start
			if dt >= 0.0 and dt < 0.2:
				env += sin(PI * dt / 0.2) * (0.7 + 0.3 * sin(TAU * 45.0 * dt))
		out[i] = high * 0.22 * env
	return _wav(out, SFX_RATE)


## An old telephone bell: two bursts of a fast-struck two-tone bell.
static func telephone_ring() -> AudioStreamWAV:
	var n := int(SFX_RATE * 2.2)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / SFX_RATE
		var burst := (t < 0.8) or (t >= 1.2 and t < 2.0)
		var value := 0.0
		if burst:
			var strike := fmod(t, 1.0 / 20.0) * 20.0  # 20 strikes a second
			var env := exp(-strike * 3.0)
			value = env * (0.35 * sin(TAU * 1180.0 * t) + 0.25 * sin(TAU * 1490.0 * t))
		var edge := clampf(minf(t, 2.2 - t) / 0.01, 0.0, 1.0)
		out[i] = value * edge
	return _wav(out, SFX_RATE)


## A neutral marker for a significant happening: a soft three-tone rising signal.
static func event_chime() -> AudioStreamWAV:
	var n := int(SFX_RATE * 2.0)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / SFX_RATE
		var value := 0.0
		for k in 3:
			var start := k * 0.25
			var dt := t - start
			if dt >= 0.0:
				value += exp(-dt * 2.5) * 0.18 * sin(TAU * (440.0 * pow(1.5, k * 0.5)) * dt) * clampf(dt / 0.01, 0.0, 1.0)
		out[i] = value
	return _wav(out, SFX_RATE)


# --- Loops (test signals) --------------------------------------------------------------

static func music_test_title() -> AudioStreamWAV:
	return _tone_loop([110.0, 165.0, 220.0], 0.5, 0.25)


static func music_test_day() -> AudioStreamWAV:
	return _tone_loop([262.0, 330.0, 392.0], 1.0, 0.15)


static func music_test_late() -> AudioStreamWAV:
	return _tone_loop([247.0, 311.0, 370.0], 0.5, 0.2)


static func music_test_night() -> AudioStreamWAV:
	return _tone_loop([131.0, 196.0], 1.0 / 3.0, 0.35)


static func music_test_elsewhere() -> AudioStreamWAV:
	return _tone_loop([175.0, 233.0, 349.0], 2.0, 0.2)


static func music_test_event() -> AudioStreamWAV:
	return _tone_loop([294.0, 440.0], 4.0, 0.45)


## Steady room tone: soft low noise.
static func ambience_test_room() -> AudioStreamWAV:
	return _noise_loop(601, 0.02, 0.35)


## Open air: brighter, breathier noise that swells slowly.
static func ambience_test_outdoors() -> AudioStreamWAV:
	return _noise_loop(733, 0.2, 0.18, 1.0 / 3.0)


## Sustained tones with a gentle pulse `pulse_hz` (whole cycles per loop) of depth
## `depth`. Frequencies are whole cycles per loop too (they are integers and the loop
## lasts a whole number of seconds).
static func _tone_loop(freqs: Array, pulse_hz: float, depth: float) -> AudioStreamWAV:
	var n := int(LOOP_RATE * LOOP_SECONDS)
	var out := PackedFloat32Array()
	out.resize(n)
	var gain := 0.28 / freqs.size()
	for i in n:
		var t := float(i) / LOOP_RATE
		var value := 0.0
		for f: float in freqs:
			value += sin(TAU * f * t)
		out[i] = value * gain * (1.0 - depth * 0.5 * (1.0 - cos(TAU * pulse_hz * t)))
	return _wav(out, LOOP_RATE, true)


## Filtered noise; the last half-second is crossfaded into the first so the loop point
## is seamless.
static func _noise_loop(seed_value: int, brightness: float, level: float, swell_hz := 0.0) -> AudioStreamWAV:
	var rng := _rng(seed_value)
	var fade := int(LOOP_RATE * 0.5)
	var n := int(LOOP_RATE * LOOP_SECONDS)
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var lp := 0.0
	for i in raw.size():
		lp += (rng.randf_range(-1.0, 1.0) - lp) * brightness
		raw[i] = lp
	var out := PackedFloat32Array()
	out.resize(n)
	var norm := 1.0 / sqrt(brightness)  # keep perceived level similar
	for i in n:
		var v := raw[i]
		if i < fade:
			var w := float(i) / fade
			v = raw[i] * w + raw[n + i] * (1.0 - w)
		var t := float(i) / LOOP_RATE
		var swell := 1.0 if swell_hz == 0.0 else 0.7 + 0.3 * sin(TAU * swell_hz * t)
		out[i] = v * level * norm * swell * 0.25
	return _wav(out, LOOP_RATE, true)


static func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


static func _wav(samples: PackedFloat32Array, rate: int, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, clampi(int(samples[i] * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav
