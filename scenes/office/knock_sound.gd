class_name KnockSound
extends RefCounted
## A placeholder knock, synthesized in code: three short, damped low thumps with a
## little noise. No recorded or third-party audio is involved. Replace with an
## authored sound effect when audio is produced.

const MIX_RATE := 22050
const KNOCK_TIMES: PackedFloat32Array = [0.0, 0.2, 0.4]
const LENGTH := 0.65

static var _stream: AudioStreamWAV


static func stream() -> AudioStreamWAV:
	if _stream == null:
		_stream = _synthesize()
	return _stream


static func _synthesize() -> AudioStreamWAV:
	var samples := int(MIX_RATE * LENGTH)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 1927
	for i in samples:
		var t := float(i) / MIX_RATE
		var value := 0.0
		for start in KNOCK_TIMES:
			var dt := t - start
			if dt >= 0.0 and dt < 0.14:
				value += exp(-dt * 40.0) * (0.7 * sin(TAU * 105.0 * dt) + 0.3 * sin(TAU * 240.0 * dt)) \
					+ exp(-dt * 140.0) * 0.3 * noise.randf_range(-1.0, 1.0)
		data.encode_s16(i * 2, clampi(int(value * 0.55 * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav
