class_name StrokeFont
extends RefCounted
## A small single-stroke alphabet drawn for this laboratory, so test material can carry
## real, legible lettering without any third-party font. Capitals, figures and a few
## marks on a 4 × 6 grid (y = 0 at the cap line, 6 on the baseline). The output is SVG
## path data: engraved legends, incised letters, pencil and ink hands are the same
## strokes with a different slant, jitter, width and colour.

const CAP := 6.0
const ADVANCE := 5.6
const SPACE := 4.2

const _O := [[1, 0], [3, 0], [4, 1], [4, 5], [3, 6], [1, 6], [0, 5], [0, 1], [1, 0]]
const _P := [[0, 6], [0, 0], [3, 0], [4, 0.8], [4, 2.4], [3, 3.2], [0, 3.2]]

const GLYPHS := {
	"A": [[[0, 6], [2, 0], [4, 6]], [[0.7, 4], [3.3, 4]]],
	"B": [[[0, 6], [0, 0], [3, 0], [4, 0.8], [4, 2.2], [3, 3], [0, 3]], [[3, 3], [4, 3.8], [4, 5.2], [3, 6], [0, 6]]],
	"C": [[[4, 0.8], [3, 0], [1, 0], [0, 1], [0, 5], [1, 6], [3, 6], [4, 5.2]]],
	"D": [[[0, 0], [0, 6], [2.5, 6], [4, 4.5], [4, 1.5], [2.5, 0], [0, 0]]],
	"E": [[[4, 0], [0, 0], [0, 6], [4, 6]], [[0, 3], [3, 3]]],
	"F": [[[4, 0], [0, 0], [0, 6]], [[0, 3], [3, 3]]],
	"G": [[[4, 0.8], [3, 0], [1, 0], [0, 1], [0, 5], [1, 6], [3, 6], [4, 5], [4, 3.3], [2.3, 3.3]]],
	"H": [[[0, 0], [0, 6]], [[4, 0], [4, 6]], [[0, 3], [4, 3]]],
	"I": [[[1, 0], [3, 0]], [[2, 0], [2, 6]], [[1, 6], [3, 6]]],
	"J": [[[4, 0], [4, 5], [3, 6], [1, 6], [0, 5]]],
	"K": [[[0, 0], [0, 6]], [[4, 0], [0, 3.6]], [[1.4, 2.6], [4, 6]]],
	"L": [[[0, 0], [0, 6], [4, 6]]],
	"M": [[[0, 6], [0, 0], [2, 3.6], [4, 0], [4, 6]]],
	"N": [[[0, 6], [0, 0], [4, 6], [4, 0]]],
	"O": [_O],
	"P": [_P],
	"Q": [_O, [[2.4, 4.4], [4.3, 6.4]]],
	"R": [_P, [[2, 3.2], [4, 6]]],
	"S": [[[4, 0.8], [3, 0], [1, 0], [0, 0.8], [0, 2.2], [1, 3], [3, 3], [4, 3.8], [4, 5.2], [3, 6], [1, 6], [0, 5.2]]],
	"T": [[[0, 0], [4, 0]], [[2, 0], [2, 6]]],
	"U": [[[0, 0], [0, 5], [1, 6], [3, 6], [4, 5], [4, 0]]],
	"V": [[[0, 0], [2, 6], [4, 0]]],
	"W": [[[0, 0], [1, 6], [2, 2.4], [3, 6], [4, 0]]],
	"X": [[[0, 0], [4, 6]], [[4, 0], [0, 6]]],
	"Y": [[[0, 0], [2, 3], [4, 0]], [[2, 3], [2, 6]]],
	"Z": [[[0, 0], [4, 0], [0, 6], [4, 6]]],
	"0": [_O, [[0.6, 5], [3.4, 1]]],
	"1": [[[1, 1], [2, 0], [2, 6]], [[1, 6], [3, 6]]],
	"2": [[[0, 1], [1, 0], [3, 0], [4, 1], [4, 2.3], [0, 6], [4, 6]]],
	"3": [[[0, 0.8], [1, 0], [3, 0], [4, 0.8], [4, 2.2], [3, 3], [1.5, 3]], [[3, 3], [4, 3.8], [4, 5.2], [3, 6], [1, 6], [0, 5.2]]],
	"4": [[[3, 6], [3, 0], [0, 4], [4, 4]]],
	"5": [[[4, 0], [0, 0], [0, 2.8], [3, 2.8], [4, 3.7], [4, 5.2], [3, 6], [0, 6]]],
	"6": [[[3.5, 0], [1.5, 0], [0, 1.5], [0, 5], [1, 6], [3, 6], [4, 5], [4, 3.8], [3, 3], [0, 3]]],
	"7": [[[0, 0], [4, 0], [1.5, 6]]],
	"8": [[[1, 3], [0, 2.2], [0, 0.8], [1, 0], [3, 0], [4, 0.8], [4, 2.2], [3, 3], [1, 3], [0, 3.8], [0, 5.2], [1, 6], [3, 6], [4, 5.2], [4, 3.8], [3, 3]]],
	"9": [[[4, 3], [1, 3], [0, 2.2], [0, 1], [1, 0], [3, 0], [4, 1], [4, 4.5], [2.5, 6], [0.5, 6]]],
	".": [[[1.8, 5.6], [2.2, 5.6], [2.2, 6], [1.8, 6], [1.8, 5.6]]],
	",": [[[2.2, 5.5], [1.7, 7]]],
	"-": [[[0.8, 3], [3.2, 3]]],
	"'": [[[2.1, 0], [1.8, 1.6]]],
	":": [[[1.8, 1.8], [2.2, 1.8], [2.2, 2.2], [1.8, 2.2], [1.8, 1.8]], [[1.8, 5.6], [2.2, 5.6], [2.2, 6], [1.8, 6], [1.8, 5.6]]],
	"/": [[[0, 6], [4, 0]]],
	"?": [[[0, 1], [1, 0], [3, 0], [4, 1], [4, 2], [2, 3.4], [2, 4.4]], [[1.8, 5.6], [2.2, 5.6], [2.2, 6], [1.8, 6], [1.8, 5.6]]],
	"·": [[[1.7, 2.7], [2.3, 2.7], [2.3, 3.3], [1.7, 3.3], [1.7, 2.7]]],
	"—": [[[0, 3], [5.4, 3]]],
	"&": [[[4, 6], [0.6, 1.6], [1, 0.3], [2, 0], [3, 0.4], [3, 1.6], [0.4, 3.8], [0.4, 5.2], [1.4, 6], [2.6, 6], [4, 3.6]]],
}


## Width of `text` at cap height `height` (SVG units), before any slant.
static func width(text: String, height: float, tracking := 1.0) -> float:
	var k := height / CAP
	var total := 0.0
	for c in text:
		total += (SPACE if c == " " else ADVANCE * tracking) * k
	return total


## SVG path data for `text` with its baseline starting at (x, y).
## Options: slant (x shift per unit of height above the baseline), jitter (random
## displacement of each point, in glyph units), seed, tracking, wobble (baseline drift
## along the line, in glyph units).
static func path_data(text: String, x: float, y: float, height: float, options := {}) -> String:
	var k := height / CAP
	var slant: float = options.get("slant", 0.0)
	var jitter: float = options.get("jitter", 0.0)
	var tracking: float = options.get("tracking", 1.0)
	var wobble: float = options.get("wobble", 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(options.get("seed", 7))
	var parts := PackedStringArray()
	var pen := x
	var index := 0
	for c in text:
		if c == " ":
			pen += SPACE * k
			index += 1
			continue
		var strokes: Array = GLYPHS.get(c, GLYPHS["?"])
		var drift := sin(index * 0.7 + rng.randf() * 0.5) * wobble
		for stroke: Array in strokes:
			var first := true
			for point: Array in stroke:
				var gx: float = point[0] + rng.randf_range(-jitter, jitter)
				var gy: float = point[1] + rng.randf_range(-jitter, jitter) + drift
				var px := pen + gx * k + (CAP - gy) * k * slant
				var py := y - (CAP - gy) * k
				parts.append("%s%.2f %.2f" % ["M" if first else "L", px, py])
				first = false
		pen += ADVANCE * tracking * k
		index += 1
	return " ".join(parts)


## A whole <path> element for `text`.
static func path(text: String, x: float, y: float, height: float, stroke: String, stroke_width: float, options := {}) -> String:
	var opacity: float = options.get("opacity", 1.0)
	return '<path d="%s" fill="none" stroke="%s" stroke-width="%.2f" stroke-linecap="round" stroke-linejoin="round" opacity="%.3f"/>' % [
		path_data(text, x, y, height, options), stroke, stroke_width, opacity]


## `text` set around a circle centred on (cx, cy), its middle at `angle_deg` (−90 is the
## top), letters standing outward with their baselines on radius `radius`.
static func arc(text: String, cx: float, cy: float, radius: float, angle_deg: float, height: float, stroke: String,
		stroke_width: float, options := {}) -> String:
	var total := width(text, height, options.get("tracking", 1.0))
	var sweep := rad_to_deg(total / radius)
	var k := height / CAP
	var out := PackedStringArray()
	var along := 0.0
	var tracking: float = options.get("tracking", 1.0)
	var opacity: float = options.get("opacity", 1.0)
	for c in text:
		var advance := (SPACE if c == " " else ADVANCE * tracking) * k
		if c != " ":
			var mid := along + 4.0 * k / 2.0
			var a := angle_deg - sweep / 2.0 + rad_to_deg(mid / radius)
			var r := deg_to_rad(a)
			var gx := cx + cos(r) * radius
			var gy := cy + sin(r) * radius
			out.append('<g transform="translate(%.2f %.2f) rotate(%.3f)"><path d="%s" fill="none" stroke="%s" stroke-width="%.2f" stroke-linecap="round" stroke-linejoin="round" opacity="%.3f"/></g>' % [
				gx, gy, a + 90.0, path_data(c, -2.0 * k, 0.0, height, options), stroke, stroke_width, opacity])
		along += advance
	return "\n".join(out)
