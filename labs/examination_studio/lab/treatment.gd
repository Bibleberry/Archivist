class_name ExamTreatment
extends RefCounted
## A presentation treatment: everything around the evidence (the surround, the lamp,
## the shadow the object casts, the keyline at its edge, the notes column's colours)
## and nothing on it. Switching treatment never changes a pixel of the object.

var key: StringName
var name: String
var summary: String
var top: Color
var bottom: Color
## 0 plain, 1 woven baize, 2 light table (see shaders/surround.gdshader).
var style := 0
var vignette := 0.15
var lamp := Vector2(0.5, 0.4)
var shadow := Color(0, 0, 0, 0.35)
var shadow_offset := Vector2(6, 10)
var shadow_blur := 14.0
var keyline := Color(0, 0, 0, 0)
var panel := Color(0.2, 0.2, 0.21)
var panel_edge := Color(0.3, 0.3, 0.31)
var ink := Color(0.92, 0.92, 0.9)
var muted := Color(0.7, 0.7, 0.68)
var accent := Color(0.55, 0.75, 1.0)
## Colour for overlays drawn over the surround (scale bar, region outlines).
var overlay := Color(1, 1, 1, 0.85)


static func presets() -> Array[ExamTreatment]:
	var out: Array[ExamTreatment] = []
	var t := ExamTreatment.new()
	t.key = &"museum"
	t.name = "Museum neutral"
	t.summary = "Mid grey, soft even light, a quiet shadow. Colour judged against neutral."
	t.top = Color(0.49, 0.49, 0.5)
	t.bottom = Color(0.38, 0.38, 0.39)
	t.vignette = 0.12
	t.shadow = Color(0, 0, 0, 0.3)
	t.panel = Color(0.19, 0.19, 0.2)
	t.panel_edge = Color(0.32, 0.32, 0.34)
	out.append(t)

	t = ExamTreatment.new()
	t.key = &"desk"
	t.name = "Examination desk"
	t.summary = "A restrained period surface: green baize under a lamp from the upper left."
	t.top = Color(0.2, 0.3, 0.24)
	t.bottom = Color(0.12, 0.19, 0.15)
	t.style = 1
	t.vignette = 0.5
	t.lamp = Vector2(0.3, 0.2)
	t.shadow = Color(0.02, 0.04, 0.02, 0.5)
	t.shadow_offset = Vector2(10, 14)
	t.shadow_blur = 18.0
	t.panel = Color(0.93, 0.89, 0.8)
	t.panel_edge = Color(0.62, 0.5, 0.32)
	t.ink = Color(0.14, 0.1, 0.07)
	t.muted = Color(0.4, 0.31, 0.2)
	t.accent = Color(0.55, 0.32, 0.1)
	t.overlay = Color(0.95, 0.9, 0.75, 0.85)
	out.append(t)

	t = ExamTreatment.new()
	t.key = &"lighttable"
	t.name = "Light table"
	t.summary = "Near white and shadowless, a dark keyline at the edge. For writing and paper."
	t.top = Color(0.96, 0.96, 0.95)
	t.bottom = Color(0.92, 0.92, 0.9)
	t.style = 2
	t.vignette = 0.0
	t.shadow = Color(0, 0, 0, 0.08)
	t.shadow_offset = Vector2(0, 2)
	t.shadow_blur = 4.0
	t.keyline = Color(0.15, 0.15, 0.15, 0.6)
	t.panel = Color(1, 1, 1)
	t.panel_edge = Color(0.78, 0.78, 0.78)
	t.ink = Color(0.08, 0.08, 0.1)
	t.muted = Color(0.35, 0.35, 0.38)
	t.accent = Color(0.1, 0.35, 0.75)
	t.overlay = Color(0.1, 0.1, 0.1, 0.8)
	out.append(t)

	t = ExamTreatment.new()
	t.key = &"darkfield"
	t.name = "Dark field"
	t.summary = "Near black with a spot of light: edges and relief stand out. For coins and seals."
	t.top = Color(0.09, 0.09, 0.1)
	t.bottom = Color(0.04, 0.04, 0.05)
	t.vignette = 0.6
	t.lamp = Vector2(0.5, 0.45)
	t.shadow = Color(0, 0, 0, 0.6)
	t.panel = Color(0.1, 0.1, 0.11)
	t.panel_edge = Color(0.24, 0.24, 0.26)
	out.append(t)
	return out


static func by_key(key: StringName) -> ExamTreatment:
	for t in presets():
		if t.key == key:
			return t
	return presets()[0]
