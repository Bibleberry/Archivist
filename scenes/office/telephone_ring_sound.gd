class_name TelephoneRingSound
extends RefCounted
## Original synthesized period-compatible candlestick telephone ring and receiver
## hook-click (Build 019). No recorded or third-party audio is involved.

const MIX_RATE := 22050
const RING_LENGTH := 0.85
const CLICK_LENGTH := 0.08

static var _ring_stream: AudioStreamWAV
static var _click_stream: AudioStreamWAV


static func ring_stream() -> AudioStreamWAV:
	if _ring_stream == null:
		_ring_stream = _synthesize_ring()
	return _ring_stream


static func click_stream() -> AudioStreamWAV:
	if _click_stream == null:
		_click_stream = _synthesize_click()
	return _click_stream


static func _synthesize_ring() -> AudioStreamWAV:
	var samples := int(MIX_RATE * RING_LENGTH)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		var t := float(i) / MIX_RATE
		# 22 Hz mechanical clapper striking twin brass bells (1180 Hz & 1265 Hz).
		var hammer := maxf(0.0, sin(TAU * 22.0 * t))
		var env := minf(1.0, t / 0.04) * minf(1.0, (RING_LENGTH - t) / 0.08)
		var bell_a := sin(TAU * 1180.0 * t) + 0.35 * sin(TAU * 2360.0 * t)
		var bell_b := sin(TAU * 1265.0 * t) + 0.35 * sin(TAU * 2530.0 * t)
		var value := env * (0.28 + 0.72 * hammer) * 0.5 * (bell_a + bell_b)
		data.encode_s16(i * 2, clampi(int(value * 0.32 * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


static func _synthesize_click() -> AudioStreamWAV:
	var samples := int(MIX_RATE * CLICK_LENGTH)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 1928
	for i in samples:
		var t := float(i) / MIX_RATE
		var value := exp(-t * 95.0) * (0.6 * sin(TAU * 320.0 * t) + 0.4 * noise.randf_range(-1.0, 1.0))
		data.encode_s16(i * 2, clampi(int(value * 0.45 * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav
