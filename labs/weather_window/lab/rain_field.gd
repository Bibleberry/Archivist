class_name RainField
extends RefCounted
## A deterministic field of rain streaks. Drops are seeded once; their position at any
## time is computed, not simulated, so the same time always gives the same picture
## (tests, screenshots, reduced motion) and every segment lies inside the given rect.
## Drawn with one draw_multiline call per field: cheap on mobile GPUs.

var _x := PackedFloat32Array()
var _y := PackedFloat32Array()
var _speed := PackedFloat32Array()


func _init(count: int, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_x.resize(count)
	_y.resize(count)
	_speed.resize(count)
	for i in count:
		_x[i] = rng.randf()
		_y[i] = rng.randf()
		_speed[i] = rng.randf_range(0.8, 1.25)


func size() -> int:
	return _x.size()


## Pairs of points for draw_multiline. amount (0..1) chooses how many drops fall,
## wind slants them, time moves them (seconds; pass a constant for a still picture).
func segments(rect: Rect2, amount: float, time: float, wind: float, length: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := int(round(clampf(amount, 0.0, 1.0) * _x.size()))
	if n <= 0 or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return out
	var slant := wind * 0.45 * length
	var span := rect.size.y + length
	var fall := rect.size.y * 1.6
	for i in n:
		var head := fposmod(_y[i] * span + time * _speed[i] * fall, span) - length
		var top := maxf(head, 0.0)
		var bottom := minf(head + length, rect.size.y)
		if bottom - top < 1.0:
			continue
		var x0 := fposmod(_x[i] * rect.size.x - head * wind * 0.45, rect.size.x)
		var xa := x0 + slant * (top - head) / length
		var xb := x0 + slant * (bottom - head) / length
		xa = clampf(xa, 0.0, rect.size.x)
		xb = clampf(xb, 0.0, rect.size.x)
		out.append(rect.position + Vector2(xa, top))
		out.append(rect.position + Vector2(xb, bottom))
	return out
