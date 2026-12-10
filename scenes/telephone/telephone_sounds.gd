class_name TelephoneSounds
extends RefCounted
## Placeholder telephone sounds, synthesized in code (Build 019): no recorded or
## third-party audio is involved. Replace with authored sound when audio is produced.
##
## - ring(): one ring of a wall bell set: a hammer striking two small bells about
##   eighteen times a second, for RING_SECONDS, with a brass-like inharmonic decay.
## - ringback(): what the caller hears while the far telephone rings: a soft, low,
##   buzzing tone of about a second.
## - receiver(): the click of a receiver lifted or replaced.

const MIX_RATE := 22050
## One ring, then the pause until the next (a ring every RING_PERIOD seconds).
const RING_SECONDS := 1.6
const RING_PERIOD := 4.0
const STRIKES_PER_SECOND := 18.0

static var _ring: AudioStreamWAV
static var _ringback: AudioStreamWAV
static var _receiver: AudioStreamWAV


static func ring() -> AudioStreamWAV:
	if _ring == null:
		_ring = _render(RING_SECONDS, _ring_sample)
	return _ring


static func ringback() -> AudioStreamWAV:
	if _ringback == null:
		_ringback = _render(1.1, _ringback_sample)
	return _ringback


static func receiver() -> AudioStreamWAV:
	if _receiver == null:
		_receiver = _render(0.12, _receiver_sample)
	return _receiver


static func _ring_sample(t: float) -> float:
	var strike_period := 1.0 / STRIKES_PER_SECOND
	var since := fmod(t, strike_period)
	var which := int(t / strike_period) % 2
	# Two bells a little apart in pitch, struck alternately; inharmonic partials.
	var base := 1180.0 if which == 0 else 1320.0
	var tone := sin(TAU * base * since) * 0.55 + sin(TAU * base * 2.76 * since) * 0.25 + sin(TAU * base * 5.4 * since) * 0.1
	var envelope := exp(-since * 38.0)
	# Fade the whole ring in and out a little so it does not click.
	var edge := clampf(t / 0.03, 0.0, 1.0) * clampf((RING_SECONDS - t) / 0.08, 0.0, 1.0)
	return tone * envelope * edge * 0.6


static func _ringback_sample(t: float) -> float:
	var tone := sin(TAU * 400.0 * t) * (0.6 + 0.4 * sin(TAU * 25.0 * t))
	var edge := clampf(t / 0.05, 0.0, 1.0) * clampf((1.1 - t) / 0.1, 0.0, 1.0)
	return tone * edge * 0.25


static func _receiver_sample(t: float) -> float:
	return (sin(TAU * 180.0 * t) * 0.6 + sin(TAU * 900.0 * t) * 0.3) * exp(-t * 60.0) * 0.6


static func _render(seconds: float, sample: Callable) -> AudioStreamWAV:
	var count := int(MIX_RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var value: float = sample.call(float(i) / MIX_RATE)
		data.encode_s16(i * 2, clampi(int(value * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav
