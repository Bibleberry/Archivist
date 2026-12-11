class_name ExamPane
extends Control
## One examination: a specimen at one face on an ExamCanvas, its tools, and its notes
## (description, transcription, provenance). The studio shows one pane, or two side by
## side to compare sources; each keeps its own specimen, face and frames.
##
## Notes are docked beside the canvas when there is room, otherwise a drawer over the
## lower part of the canvas, opened with "Text".
##
## Transcription is the accessible alternative to reading the pixels, and it must not
## tell more than looking does: a line marked `reveal: close` is listed only once its
## writing has been on screen large enough to read, `reveal: raking` once it has been
## seen under raking light. The notes never say how much is still unread.

signal activated
## The specimen, face or frame changed (the studio may record the context).
signal context_changed
signal picker_requested

const MIN_TOUCH := 44.0
const NOTES_WIDTH := 340.0
const READ_MIN_PIXELS := 12.0
const READ_MIN_VISIBLE := 0.6

var cache: ExamTextureCache
## Lines already read, shared by both panes: "specimen/face/index" -> true.
var revealed: Dictionary = {}
var specimen: ExamSpecimen
var face_id: StringName
## "specimen:face" -> {"zoom", "center", "quarter"}
var frames: Dictionary = {}
var text_size := 20
var keys_enabled := true
var notes_docked := true
var show_picker_button := false
var treatment: ExamTreatment = ExamTreatment.presets()[0]
## The comparison's active side is outlined.
var outlined := false

var canvas: ExamCanvas
var _title: Label
var _picker_button: Button
var _faces_row: HBoxContainer
var _face_buttons: Dictionary[StringName, Button] = {}
var _zoom_out: Button
var _fit: Button
var _restore: Button
var _zoom_in: Button
var _turn: Button
var _loupe: Button
var _raking: Button
var _light: HSlider
var _regions: Button
var _text_toggle: Button
var _notes: PanelContainer
var _notes_body: VBoxContainer
var _lines_box: VBoxContainer
var _description: Label
var _provenance: Label
var _status: Label
var _body: HBoxContainer
var _canvas_holder: Control
var _waiting_for := ""
var _waiting_relief := ""
var _pin_key: StringName


func _ready() -> void:
	_pin_key = StringName("pane_%d" % get_instance_id())
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	var bar := HFlowContainer.new()
	bar.name = "Bar"
	bar.add_theme_constant_override("h_separation", 6)
	bar.add_theme_constant_override("v_separation", 6)
	root.add_child(bar)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 22)
	_title.custom_minimum_size = Vector2(140, MIN_TOUCH)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(_title)
	_picker_button = _button(bar, "Change", "Choose another source for this side")
	_picker_button.pressed.connect(func() -> void: picker_requested.emit())
	_faces_row = HBoxContainer.new()
	_faces_row.name = "Faces"
	bar.add_child(_faces_row)

	var tools := HFlowContainer.new()
	tools.name = "Tools"
	tools.add_theme_constant_override("h_separation", 6)
	tools.add_theme_constant_override("v_separation", 6)
	root.add_child(tools)
	_zoom_out = _button(tools, "−", "Look less closely")
	_zoom_out.pressed.connect(func() -> void: canvas.zoom_out())
	_fit = _button(tools, "Fit", "Show the whole face")
	_fit.pressed.connect(func() -> void: canvas.fit())
	_restore = _button(tools, "Restore", "Go back to where you were before Fit")
	_restore.pressed.connect(func() -> void: canvas.restore())
	_zoom_in = _button(tools, "+", "Look closer")
	_zoom_in.pressed.connect(func() -> void: canvas.zoom_in())
	_turn = _button(tools, "Turn ↻", "Turn the object a quarter clockwise")
	_turn.pressed.connect(func() -> void: canvas.turn(1))
	_loupe = _button(tools, "Magnifier", "A round magnifier: move it with the pointer, or press and drag")
	_loupe.toggle_mode = true
	_loupe.toggled.connect(func(on: bool) -> void: canvas.set_loupe(on))
	_raking = _button(tools, "Raking light", "Light from a low angle across the surface")
	_raking.toggle_mode = true
	_raking.toggled.connect(_on_raking)
	_light = HSlider.new()
	_light.name = "LightAngle"
	_light.min_value = -180.0
	_light.max_value = 180.0
	_light.value = rad_to_deg(2.4)
	_light.custom_minimum_size = Vector2(130, MIN_TOUCH)
	_light.tooltip_text = "Direction of the raking light"
	_light.accessibility_name = "Direction of the raking light"
	_light.value_changed.connect(func(v: float) -> void: canvas.set_raking(true, deg_to_rad(v)))
	_light.hide()
	tools.add_child(_light)
	_regions = _button(tools, "Text areas", "Outline the writing you have read")
	_regions.toggle_mode = true
	_regions.toggled.connect(func(on: bool) -> void:
		canvas.show_regions = on
		canvas._redraw())
	_text_toggle = _button(tools, "Text", "Show or hide the description and transcription")
	_text_toggle.toggle_mode = true
	_text_toggle.toggled.connect(func(_on: bool) -> void: _layout_notes())

	_body = HBoxContainer.new()
	_body.name = "Body"
	_body.size_flags_vertical = SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	root.add_child(_body)
	_canvas_holder = Control.new()
	_canvas_holder.name = "CanvasHolder"
	_canvas_holder.size_flags_horizontal = SIZE_EXPAND_FILL
	_canvas_holder.size_flags_vertical = SIZE_EXPAND_FILL
	_body.add_child(_canvas_holder)
	canvas = ExamCanvas.new()
	canvas.name = "Canvas"
	canvas.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	canvas.frame_settled.connect(_on_frame_settled)
	canvas.frame_changed.connect(_on_frame_changed)
	canvas.focus_entered.connect(func() -> void: activated.emit())
	_canvas_holder.add_child(canvas)

	_notes = PanelContainer.new()
	_notes.name = "Notes"
	_notes.custom_minimum_size = Vector2(NOTES_WIDTH, 0)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	_notes.add_child(scroll)
	_notes_body = VBoxContainer.new()
	_notes_body.size_flags_horizontal = SIZE_EXPAND_FILL
	_notes_body.add_theme_constant_override("separation", 10)
	scroll.add_child(_notes_body)
	var size_row := HBoxContainer.new()
	size_row.add_theme_constant_override("separation", 6)
	_notes_body.add_child(size_row)
	var heading := Label.new()
	heading.text = "Notes"
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_theme_font_size_override("font_size", 18)
	size_row.add_child(heading)
	_button(size_row, "A−", "Smaller text").pressed.connect(func() -> void: set_text_size(text_size - 2))
	_button(size_row, "A+", "Larger text").pressed.connect(func() -> void: set_text_size(text_size + 2))
	_description = _wrapped(_notes_body)
	var t_heading := Label.new()
	t_heading.text = "Writing on this face"
	t_heading.add_theme_font_size_override("font_size", 16)
	_notes_body.add_child(t_heading)
	_lines_box = VBoxContainer.new()
	_lines_box.name = "Lines"
	_lines_box.add_theme_constant_override("separation", 4)
	_notes_body.add_child(_lines_box)
	var hint := _wrapped(_notes_body)
	hint.text = "Writing is listed here once you have read it closely. Press a line to find it on the object."
	hint.add_theme_font_size_override("font_size", 14)
	hint.set_meta("muted", true)
	_provenance = _wrapped(_notes_body)
	_provenance.add_theme_font_size_override("font_size", 14)
	_provenance.set_meta("muted", true)
	_status = Label.new()
	_status.name = "Status"
	_status.add_theme_font_size_override("font_size", 13)
	_status.set_meta("muted", true)
	_notes_body.add_child(_status)
	_body.add_child(_notes)

	gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
			activated.emit())
	resized.connect(_layout_notes)
	set_show_picker(show_picker_button)
	if cache:
		cache.loaded.connect(_on_texture_loaded)


func set_cache(c: ExamTextureCache) -> void:
	cache = c
	if is_node_ready() and not cache.loaded.is_connected(_on_texture_loaded):
		cache.loaded.connect(_on_texture_loaded)


func set_show_picker(on: bool) -> void:
	show_picker_button = on
	if _picker_button:
		_picker_button.visible = on


## Docked: notes beside the canvas; otherwise a drawer opened with "Text".
func set_notes_docked(on: bool) -> void:
	notes_docked = on
	_layout_notes()


func _layout_notes() -> void:
	if _notes == null:
		return
	_text_toggle.visible = not notes_docked
	if notes_docked:
		if _notes.get_parent() != _body:
			_notes.get_parent().remove_child(_notes)
			_body.add_child(_notes)
		_notes.set_anchors_preset(PRESET_TOP_LEFT)
		_notes.custom_minimum_size = Vector2(NOTES_WIDTH, 0)
		_notes.show()
	else:
		if _notes.get_parent() != _canvas_holder:
			_notes.get_parent().remove_child(_notes)
			_canvas_holder.add_child(_notes)
		_notes.custom_minimum_size = Vector2.ZERO
		_notes.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
		_notes.offset_top = -minf(_canvas_holder.size.y * 0.5, 320.0)
		_notes.visible = _text_toggle.button_pressed


func set_outlined(on: bool) -> void:
	outlined = on
	queue_redraw()


func _draw() -> void:
	if outlined:
		draw_rect(Rect2(Vector2.ZERO, size).grow(-1.5), treatment.accent, false, 3.0)


func set_treatment(t: ExamTreatment) -> void:
	treatment = t
	canvas.set_treatment(t)
	var box := StyleBoxFlat.new()
	box.bg_color = t.panel
	box.border_color = t.panel_edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(12)
	_notes.add_theme_stylebox_override("panel", box)
	_rebuild_lines()


func _refresh_ink() -> void:
	for node in _all_children(_notes):
		if node is Label:
			(node as Label).add_theme_color_override("font_color", treatment.muted if node.has_meta("muted") else treatment.ink)


func _all_children(n: Node) -> Array[Node]:
	var out: Array[Node] = []
	for c in n.get_children():
		out.append(c)
		out.append_array(_all_children(c))
	return out


# --- Opening ----------------------------------------------------------------------

func open(s: ExamSpecimen, at_face: StringName = &"") -> void:
	_remember_frame()
	specimen = s
	_title.text = s.title
	for c in _faces_row.get_children():
		_faces_row.remove_child(c)
		c.queue_free()
	_face_buttons.clear()
	for f in s.faces:
		var b := _button(_faces_row, f.label, "Turn to the %s" % f.label.to_lower())
		b.name = "Face_%s" % f.id
		b.toggle_mode = true
		b.pressed.connect(select_face.bind(f.id))
		_face_buttons[f.id] = b
	_description.text = s.description
	var p := s.provenance
	_provenance.text = "Test material. %s. %s" % [str(p.get("made_by", "")), str(p.get("rights", ""))]
	var target := at_face if s.face(at_face) else s.faces[0].id
	face_id = &""
	_show_face(target)
	context_changed.emit()


func select_face(id: StringName) -> void:
	if specimen == null or specimen.face(id) == null:
		return
	if id == face_id:
		_face_buttons[id].set_pressed_no_signal(true)
		return
	_remember_frame()
	_show_face(id)
	context_changed.emit()


func current_face() -> ExamSpecimen.Face:
	return specimen.face(face_id) if specimen else null


func _frame_key(f: StringName = face_id) -> String:
	return "%s:%s" % [specimen.id if specimen else &"", f]


func _remember_frame() -> void:
	if specimen == null or face_id == &"" or canvas.texture == null:
		return
	canvas.flush_settle()
	frames[_frame_key()] = {"zoom": canvas.zoom, "center": canvas.center, "quarter": canvas.quarter}


func _show_face(id: StringName) -> void:
	face_id = id
	var f := current_face()
	for fid: StringName in _face_buttons:
		_face_buttons[fid].set_pressed_no_signal(fid == id)
	var frame: Dictionary = frames.get(_frame_key(), {})
	var thumb := cache.load_now(f.thumbnail) if cache else null
	var full := cache.request(f.image) if cache else null
	var relief_tex := cache.request(f.relief) if cache and not f.relief.is_empty() else null
	_waiting_for = "" if full else f.image
	_waiting_relief = "" if relief_tex or f.relief.is_empty() else f.relief
	if cache:
		cache.pin(_pin_key, PackedStringArray([f.image, f.thumbnail, f.relief]))
	var quarter: int = frame.get("quarter", int(f.orientation_deg / 90))
	canvas.show_face(full if full else thumb, Vector2(f.pixel_size), quarter, frame.get("zoom", 1.0),
		frame.get("center", Vector2(0.5, 0.5)), relief_tex, f.alpha)
	canvas.mm_per_pixel = specimen.mm_per_pixel(f)
	_raking.disabled = f.relief.is_empty()
	_raking.tooltip_text = "Light from a low angle across the surface" if not f.relief.is_empty() \
			else "This face has no relief map, so raking light would show nothing real"
	if _raking.button_pressed and f.relief.is_empty():
		_raking.set_pressed_no_signal(false)
		_light.hide()
	elif _raking.button_pressed:
		canvas.set_raking(true, deg_to_rad(_light.value))
	canvas.set_loupe(_loupe.button_pressed)
	_rebuild_lines()
	_update_buttons()


func _on_texture_loaded(path: String) -> void:
	var f := current_face()
	if f == null:
		return
	if path == _waiting_for and path == f.image:
		_waiting_for = ""
		canvas.swap_texture(cache.request(path))
		canvas.set_loupe(_loupe.button_pressed)
	elif path == _waiting_relief and path == f.relief:
		_waiting_relief = ""
		canvas.set_relief(cache.request(path))
		if _raking.button_pressed:
			canvas.set_raking(true, deg_to_rad(_light.value))
	_update_status()


func is_showing_full_texture() -> bool:
	return _waiting_for.is_empty()


# --- Context ----------------------------------------------------------------------

func get_context() -> Dictionary:
	_remember_frame()
	return {"specimen": specimen.id if specimen else &"", "face": face_id, "frames": frames.duplicate(true)}


func set_context(ctx: Dictionary, specimens: Dictionary) -> void:
	frames = (ctx.get("frames", {}) as Dictionary).duplicate(true)
	var s: ExamSpecimen = specimens.get(ctx.get("specimen", &""))
	if s:
		specimen = null
		face_id = &""
		open(s, ctx.get("face", &""))


func release() -> void:
	_remember_frame()
	if cache:
		cache.unpin(_pin_key)


# --- Notes and reading ------------------------------------------------------------

func set_text_size(px: int) -> void:
	text_size = clampi(px, 14, 40)
	_rebuild_lines()
	_description.add_theme_font_size_override("font_size", text_size)


func _rebuild_lines() -> void:
	for c in _lines_box.get_children():
		_lines_box.remove_child(c)
		c.queue_free()
	var f := current_face()
	if f == null:
		return
	_description.add_theme_font_size_override("font_size", text_size)
	var regions: Array[Rect2] = []
	var shown := 0
	for i in f.lines.size():
		var line := f.lines[i]
		if not is_line_revealed(i):
			continue
		regions.append(line.region)
		shown += 1
		var b := Button.new()
		b.name = "Line_%d" % i
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(0, MIN_TOUCH)
		b.text = line.text + ("\n" + line.note if not line.note.is_empty() else "")
		b.add_theme_font_size_override("font_size", text_size)
		b.add_theme_color_override("font_color", treatment.ink)
		b.add_theme_color_override("font_hover_color", treatment.accent)
		b.add_theme_color_override("font_focus_color", treatment.accent)
		b.tooltip_text = "Find this writing on the object"
		b.accessibility_name = "%s. Find it on the object." % line.text
		b.pressed.connect(focus_line.bind(i))
		_lines_box.add_child(b)
	if shown == 0:
		var none := _wrapped(_lines_box)
		none.text = "Nothing read yet."
		none.set_meta("muted", true)
	canvas.regions = regions
	_refresh_ink()
	_update_status()


func is_line_revealed(index: int) -> bool:
	var f := current_face()
	if f == null or index >= f.lines.size():
		return false
	return f.lines[index].reveal == "always" or revealed.has(_line_key(index))


func _line_key(index: int) -> String:
	return "%s/%s/%d" % [specimen.id, face_id, index]


## Pans and zooms to a line's writing.
func focus_line(index: int) -> void:
	var f := current_face()
	if f and index < f.lines.size():
		canvas.focus_region(f.lines[index].region)
		activated.emit()


## Marks lines as read when their writing is on screen large enough to read.
func check_reading() -> bool:
	var f := current_face()
	if f == null or canvas.texture == null:
		return false
	var changed := false
	var spc := canvas._screen_per_canvas()
	var view := Rect2(Vector2.ZERO, canvas.size)
	for i in f.lines.size():
		var line := f.lines[i]
		if line.reveal == "always" or revealed.has(_line_key(i)):
			continue
		if line.reveal == "raking" and not canvas.raking:
			continue
		var on_canvas := canvas.region_on_canvas(line.region)
		var area := on_canvas.get_area()
		if area <= 0.0:
			continue
		var seen := on_canvas.intersection(view).get_area() / area
		# Letters fill roughly the region's height less its padding.
		var letter := minf(on_canvas.size.x, on_canvas.size.y) * 0.55 * spc
		if seen >= READ_MIN_VISIBLE and letter >= READ_MIN_PIXELS:
			revealed[_line_key(i)] = true
			changed = true
	if changed:
		_rebuild_lines()
	return changed


func _on_frame_changed() -> void:
	_update_buttons()


func _on_frame_settled() -> void:
	check_reading()
	_update_status()
	context_changed.emit()


func _on_raking(on: bool) -> void:
	_light.visible = on
	canvas.set_raking(on, deg_to_rad(_light.value))
	check_reading()


func _update_buttons() -> void:
	if _zoom_in == null:
		return
	_zoom_in.disabled = not canvas.can_zoom_in()
	_zoom_out.disabled = not canvas.can_zoom_out()
	_fit.disabled = not canvas.can_zoom_out()
	_restore.disabled = not canvas.can_restore()


func _update_status() -> void:
	if _status == null or specimen == null:
		return
	var f := current_face()
	_status.text = "%d × %d px%s" % [f.pixel_size.x, f.pixel_size.y, " · loading full image…" if not _waiting_for.is_empty() else ""]


func _unhandled_key_input(event: InputEvent) -> void:
	if not keys_enabled or not is_visible_in_tree() or specimen == null:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	match key.keycode:
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD:
			canvas.zoom_in()
		KEY_MINUS, KEY_KP_SUBTRACT:
			canvas.zoom_out()
		KEY_0, KEY_KP_0:
			canvas.fit()
		KEY_R:
			canvas.restore()
		KEY_T:
			canvas.turn(1)
		KEY_M:
			_loupe.button_pressed = not _loupe.button_pressed
		KEY_L:
			if not _raking.disabled:
				_raking.button_pressed = not _raking.button_pressed
		KEY_PAGEDOWN:
			_cycle_face(1)
		KEY_PAGEUP:
			_cycle_face(-1)
		_:
			return
	get_viewport().set_input_as_handled()


func _cycle_face(step: int) -> void:
	if specimen == null:
		return
	var i := 0
	for j in specimen.faces.size():
		if specimen.faces[j].id == face_id:
			i = j
	select_face(specimen.faces[posmod(i + step, specimen.faces.size())].id)


func tool_button(which: String) -> Button:
	match which:
		"loupe": return _loupe
		"raking": return _raking
		"fit": return _fit
		"restore": return _restore
		"zoom_in": return _zoom_in
		"zoom_out": return _zoom_out
		"turn": return _turn
		"text": return _text_toggle
		"regions": return _regions
		"picker": return _picker_button
	return null


func face_button(id: StringName) -> Button:
	return _face_buttons.get(id)


func notes_panel() -> PanelContainer:
	return _notes


func _button(parent: Node, text: String, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.accessibility_name = tip
	b.custom_minimum_size = Vector2(MIN_TOUCH, MIN_TOUCH)
	b.focus_mode = FOCUS_ALL
	parent.add_child(b)
	return b


func _wrapped(parent: Node) -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(l)
	return l
