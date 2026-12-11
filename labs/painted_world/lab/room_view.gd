class_name PwRoomView
extends Node2D
## Draws one viewpoint of the painted room from a contract and the shared state, and
## answers "what is under this point" with shape-aware (alpha) hit testing that respects
## occlusion: an opaque layer in front stops the query, whether or not it is interactive.
##
## Draw order is the contract's z values (z_index), not scene-tree order. The plate is
## z 0 (and a fading copy of the previous plate, z 1, during a lighting crossfade);
## masks sit at z 900 so additive light falls over props too; overlays at z 4000.

signal activated(kind: String, id: String)

const OVERLAY_Z := 4000
const MASK_Z := 900
const ALPHA_THRESHOLD := 0.5
## Extra reach for a touch that lands on nothing (canvas pixels).
const TOUCH_SLOP := 18.0

const CUTOUT_SHADER := """
shader_type canvas_item;
uniform sampler2D plate_a : filter_linear;
uniform sampler2D plate_b : filter_linear;
uniform float mix_t = 0.0;
uniform vec4 region; // x, y, w, h in plate UV
void fragment() {
	vec2 uv = region.xy + UV * region.zw;
	vec4 c = mix(texture(plate_a, uv), texture(plate_b, uv), mix_t);
	COLOR = vec4(c.rgb, texture(TEXTURE, UV).a) * COLOR;
}
"""

var contract: PwRoomContract
var state: PwRoomState
## Overrides the shared state's treatment (used by the side-by-side comparison).
var treatment_override: StringName = &""
var show_safe := false
var show_anchors := false
var show_hits := false
var show_order := false
var fade_seconds := -1.0  # < 0: use the contract's crossfade_seconds

var _textures := {}  # path -> ImageTexture
var _bitmaps := {}  # path -> BitMap
var _outlines := {}  # path -> Array[PackedVector2Array]
var _built_view := ""
var _plate: Sprite2D
var _plate_old: Sprite2D
var _plate_path := ""
var _layers: Array[Dictionary] = []  # {def, node, path, cutout}
var _masks: Array[Dictionary] = []  # {def, node}
var _visitor: Sprite2D
var _visitor_info := {}  # {visible, slot_z, pose, path}
var _overlay: Node2D
var _fade: Tween
var _hover_id := ""
var _cutout_shader: Shader


func setup(c: PwRoomContract, s: PwRoomState) -> void:
	contract = c
	if state != null and state.changed.is_connected(refresh):
		state.changed.disconnect(refresh)
	state = s
	state.changed.connect(refresh)
	_textures.clear()
	_bitmaps.clear()
	_outlines.clear()
	_built_view = ""
	refresh()


func treatment() -> StringName:
	return treatment_override if treatment_override != &"" else state.treatment


func texture(rel: String) -> Texture2D:
	var path := contract._abs(rel)
	if not _textures.has(path):
		var img := contract.image(rel)
		if img == null:
			return null
		_textures[path] = ImageTexture.create_from_image(img)
	return _textures[path]


func _bitmap(rel: String) -> BitMap:
	var path := contract._abs(rel)
	if not _bitmaps.has(path):
		var img := contract.image(rel)
		if img == null:
			return null
		var bm := BitMap.new()
		bm.create_from_image_alpha(img, ALPHA_THRESHOLD)
		_bitmaps[path] = bm
	return _bitmaps[path]


func _build() -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	_layers.clear()
	_masks.clear()
	_plate_path = ""
	_built_view = state.view
	var v := contract.view(state.view)
	_plate = _sprite(0)
	_plate_old = _sprite(1)
	_plate_old.visible = false
	for l: Dictionary in v.get("layers", []):
		var node := _sprite(int(l.get("z", 0)))
		node.name = "layer_" + String(l.id)
		var entry := {"def": l, "node": node, "path": "", "cutout": l.has("cutout")}
		if l.has("cutout"):
			if _cutout_shader == null:
				_cutout_shader = Shader.new()
				_cutout_shader.code = CUTOUT_SHADER
			var mat := ShaderMaterial.new()
			mat.shader = _cutout_shader
			node.material = mat
			node.texture = texture(l.cutout)
			node.position = PwRoomContract._vec(l.position)
			entry.path = l.cutout
		_layers.append(entry)
	for m: Dictionary in v.get("masks", []):
		var node := _sprite(MASK_Z + _masks.size())
		node.name = "mask_" + String(m.id)
		node.texture = texture(m.file)
		node.position = PwRoomContract._vec(m.position)
		node.scale = Vector2.ONE * float(m.get("scale", 1))
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD if m.get("blend", "add") == "add" else CanvasItemMaterial.BLEND_MODE_MIX
		node.material = mat
		node.modulate.a = 0.0
		_masks.append({"def": m, "node": node})
	_visitor = _sprite(0)
	_visitor.name = "visitor"
	_overlay = Node2D.new()
	_overlay.z_index = OVERLAY_Z
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)


func _sprite(z: int) -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	s.z_index = z
	add_child(s)
	return s


func refresh() -> void:
	if contract == null or state == null:
		return
	if _built_view != state.view:
		_build()
	var lighting: Dictionary = contract.data.get("lighting", {})
	var composite := treatment() == PwRoomState.TREATMENT_COMPOSITE
	var cond := state.condition
	# Plate: replacement treatment picks the painted plate for this condition (and lamp
	# state, if a specific plate exists); composite always uses the day plate and tints it.
	var plate_rel := contract.plate_path(state.view, "day" if composite else cond, state.lamp_on())
	var plate_tint := _col(lighting.composite_tint[cond]) if composite else Color.WHITE
	_set_plate(plate_rel)
	_plate.modulate = plate_tint
	_plate_old.modulate = plate_tint
	var room_tint := _col(lighting.composite_tint[cond]) if composite else _col(lighting.prop_tint[cond])
	var warm := _col(lighting.get("lamp_warmth", [1, 1, 1])) if state.lamp_on() and cond != "day" else Color.WHITE
	var floor_v := float(lighting.get("evidence_floor", 0.0))
	for e in _layers:
		var l: Dictionary = e.def
		var node: Sprite2D = e.node
		var group: String = l.get("light", "room")
		if not e.cutout:
			var frame := _frame(l)
			node.texture = texture(frame.file)
			node.position = frame.position
			e.path = frame.file
			group = frame.get("light", group)
		match group:
			"self_lit":
				node.modulate = Color.WHITE
			"evidence":
				var t := room_tint * warm
				node.modulate = Color(maxf(t.r, floor_v), maxf(t.g, floor_v), maxf(t.b, floor_v))
			_:
				node.modulate = plate_tint if e.cutout else room_tint
		if l.get("object", "") != "" and l.object == _hover_id and l.get("hit", "none") != "none":
			node.modulate = node.modulate.lightened(0.18)
	var strength_on := composite
	for m in _masks:
		var d: Dictionary = m.def
		var on := strength_on
		if d.has("requires"):
			var req := String(d.requires).split(":")
			on = on and state.state_of(req[0]) == req[1]
		m.node.modulate.a = float(d.strength.get(cond, 0.0)) if on else 0.0
	_place_visitor(lighting, warm)
	_overlay.queue_redraw()


func _col(a: Array) -> Color:
	return Color(a[0], a[1], a[2])


func _frame(l: Dictionary) -> Dictionary:
	if l.has("variants"):
		var st := state.state_of(l.get("object", ""))
		var vd: Dictionary = l.variants.get(st, l.variants.values()[0])
		var f := {"file": vd.file, "position": PwRoomContract._vec(vd.get("position", l.get("position")))}
		if vd.has("light"):
			f.light = vd.light
		return f
	return {"file": l.file, "position": PwRoomContract._vec(l.position)}


func _set_plate(rel: String) -> void:
	if rel == _plate_path:
		return
	var seconds := fade_seconds if fade_seconds >= 0.0 else float(contract.data.get("lighting", {}).get("crossfade_seconds", 0.0))
	var had := _plate_path != ""
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_plate_old.texture = _plate.texture
	_plate.texture = texture(rel)
	_plate_path = rel
	for e in _layers:
		if e.cutout:
			var mat: ShaderMaterial = e.node.material
			var cv := contract.canvas()
			var r := Rect2(e.node.position / cv, Vector2(e.node.texture.get_size()) / cv)
			mat.set_shader_parameter("region", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
			mat.set_shader_parameter("plate_a", _plate_old.texture if had else _plate.texture)
			mat.set_shader_parameter("plate_b", _plate.texture)
			mat.set_shader_parameter("mix_t", 0.0 if had and seconds > 0.0 else 1.0)
	if not had or seconds <= 0.0 or not is_inside_tree():
		_plate_old.visible = false
		return
	# Crossfade: the old plate (and the occluders cut from it) fade out over the new one.
	_plate_old.visible = true
	_plate_old.self_modulate.a = 1.0
	_fade = create_tween()
	_fade.tween_method(_fade_step, 0.0, 1.0, seconds)


func _fade_step(t: float) -> void:
	_plate_old.self_modulate.a = 1.0 - t
	_plate_old.visible = t < 1.0
	for e in _layers:
		if e.cutout:
			(e.node.material as ShaderMaterial).set_shader_parameter("mix_t", t)


## Where the visitor is drawn in this view: between two route slots, at the z of the
## slot nearer to it. A slot that is null in this view (off-picture) hides the visitor.
func visitor_placement() -> Dictionary:
	var out := {"visible": false}
	if not state.visitor_present():
		return out
	var ch: Dictionary = contract.data.characters.visitor
	var route: Array = ch.route
	var slots: Dictionary = contract.view(state.view).get("slots", {})
	var p := clampf(state.visitor_progress, 0.0, route.size() - 1.0)
	var i := mini(int(floor(p)), route.size() - 2)
	var t := p - i
	var a: Variant = slots.get(route[i])
	var b: Variant = slots.get(route[i + 1])
	var near: Variant = a if t < 0.5 else b
	if near == null:
		return out
	var from: Dictionary = a if a != null else b
	var to: Dictionary = b if b != null else a
	var at_slot: String = route[i] if t < 0.5 else route[i + 1]
	var pose := "standing"
	if is_equal_approx(t, 0.0) or is_equal_approx(t, 1.0):
		pose = ch.get("rest_pose", {}).get(at_slot, "standing")
	out.visible = true
	out.position = PwRoomContract._vec(from.anchor).lerp(PwRoomContract._vec(to.anchor), t)
	out.scale = lerpf(float(from.get("scale", 1)), float(to.get("scale", 1)), t)
	out.z = int(near.z)
	out.slot = at_slot
	out.pose = pose
	return out


func _place_visitor(lighting: Dictionary, warm: Color) -> void:
	_visitor_info = visitor_placement()
	_visitor.visible = _visitor_info.visible
	if not _visitor.visible:
		return
	var pose: Dictionary = contract.data.characters.visitor.poses[_visitor_info.pose]
	_visitor.texture = texture(pose.file)
	_visitor.offset = -PwRoomContract._vec(pose.pivot)
	_visitor.position = _visitor_info.position
	_visitor.scale = Vector2.ONE * _visitor_info.scale
	_visitor.z_index = _visitor_info.z
	_visitor_info.path = pose.file
	_visitor.modulate = _col(lighting.character_tint[state.condition]) * warm
	if _hover_id == "visitor" and _visitor_info.pose == "seated":
		_visitor.modulate = _visitor.modulate.lightened(0.15)


## What is drawn at a canvas point, front to back. Returns {} for nothing interactive
## (including a point where an opaque non-interactive layer, such as the desk, is in
## front), else {kind: "object"|"visitor", id, layer}.
func hit_at(p: Vector2) -> Dictionary:
	var items: Array[Dictionary] = []
	for e in _layers:
		items.append({"z": e.node.z_index, "node": e.node, "path": e.path, "kind": "object", "id": e.def.get("object", ""), "layer": e.def.id, "hit": e.def.get("hit", "none"), "cutout": e.cutout})
	if _visitor.visible:
		var hit := "alpha" if _visitor_info.pose == "seated" else "none"
		items.append({"z": _visitor.z_index, "node": _visitor, "path": _visitor_info.path, "kind": "visitor", "id": "visitor", "layer": "visitor", "hit": hit, "cutout": false})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.z > b.z)
	for it in items:
		var node: Sprite2D = it.node
		if not node.visible or node.texture == null:
			continue
		var local := (p - node.position) / node.scale - node.offset
		var size := Vector2(node.texture.get_size())
		if not Rect2(Vector2.ZERO, size).has_point(local):
			continue
		var opaque := true
		var bm := _bitmap(it.path)
		if bm != null:
			opaque = bm.get_bitv(Vector2i(local))
		if not opaque:
			continue
		if it.hit == "none":
			return {}  # something opaque and inert is in front
		if it.kind == "object" and contract.data.objects.get(it.id, {}).get("action", "none") == "none":
			return {}
		return {"kind": it.kind, "id": it.id, "layer": it.layer}
	return {}


## Like hit_at, but a touch that lands on nothing reaches a little further (fingers
## are not cursors). Mouse input uses hit_at directly.
func hit_at_touch(p: Vector2) -> Dictionary:
	var h := hit_at(p)
	if not h.is_empty():
		return h
	for r in [TOUCH_SLOP * 0.5, TOUCH_SLOP]:
		for k in 8:
			h = hit_at(p + Vector2.from_angle(k * TAU / 8.0) * r)
			if not h.is_empty():
				return h
	return {}


func set_hover(id: String) -> void:
	if id != _hover_id:
		_hover_id = id
		refresh()


func layer_node(layer_id: String) -> Sprite2D:
	for e in _layers:
		if e.def.id == layer_id:
			return e.node
	return null


func visitor_node() -> Sprite2D:
	return _visitor


func mask_node(mask_id: String) -> Sprite2D:
	for m in _masks:
		if m.def.id == mask_id:
			return m.node
	return null


func plate_texture() -> Texture2D:
	return _plate.texture


func redraw_overlay() -> void:
	if _overlay != null:
		_overlay.queue_redraw()


func _draw_overlay() -> void:
	var font := ThemeDB.fallback_font
	var cv := contract.canvas()
	if show_safe:
		_overlay.draw_rect(Rect2(Vector2.ZERO, cv), Color(1, 0.3, 0.3, 0.9), false, 4.0)
		_overlay.draw_rect(contract.safe_rect(), Color(0.3, 1, 0.4, 0.9), false, 3.0)
		_overlay.draw_string(font, contract.safe_rect().position + Vector2(8, 26), "safe rect (4:3 core)", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.3, 1, 0.4))
	if show_anchors:
		for s: String in contract.view(state.view).get("slots", {}):
			var sd: Variant = contract.view(state.view).slots[s]
			if sd == null:
				continue
			var a := PwRoomContract._vec(sd.anchor)
			_overlay.draw_line(a - Vector2(18, 0), a + Vector2(18, 0), Color.CYAN, 3)
			_overlay.draw_line(a - Vector2(0, 18), a + Vector2(0, 18), Color.CYAN, 3)
			_overlay.draw_string(font, a + Vector2(10, -10), "%s z%d ×%.2f" % [s, sd.z, sd.get("scale", 1)], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.CYAN)
	if show_hits:
		for e in _layers:
			if e.def.get("hit", "none") == "none" or e.path == "":
				continue
			_outline(e.node, e.path, Color(1, 0.9, 0.2))
		if _visitor.visible and _visitor_info.pose == "seated":
			_outline(_visitor, _visitor_info.path, Color(0.4, 0.8, 1))
	if show_order:
		var y := 90.0
		var rows: Array = []
		for e in _layers:
			rows.append([e.node.z_index, String(e.def.id) + (" (cut from plate)" if e.cutout else ""), e.node.position])
		if _visitor.visible:
			rows.append([_visitor.z_index, "visitor @ " + String(_visitor_info.slot), _visitor.position + _visitor.offset * _visitor.scale])
		rows.append([0, "plate " + _plate_path.get_file(), Vector2.ZERO])
		rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		_overlay.draw_rect(Rect2(cv.x - 470, y - 30, 460, 30 + rows.size() * 26), Color(0, 0, 0, 0.6))
		for r in rows:
			_overlay.draw_string(font, Vector2(cv.x - 460, y), "z%3d  %s" % [r[0], r[1]], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
			if r[0] > 0:
				_overlay.draw_string(font, r[2] + Vector2(4, 20), "z%d" % r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 0.6, 1))
			y += 26


func _outline(node: Sprite2D, path: String, colour: Color) -> void:
	if not _outlines.has(path):
		var bm := _bitmap(path)
		_outlines[path] = bm.opaque_to_polygons(Rect2i(Vector2i.ZERO, bm.get_size()), 3.0) if bm != null else []
	var xf := Transform2D(0, node.scale, 0, node.position) * Transform2D(0, node.offset)
	for poly: PackedVector2Array in _outlines[path]:
		var pts := xf * poly
		pts.append(pts[0])
		_overlay.draw_polyline(pts, colour, 3.0)
