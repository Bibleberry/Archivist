class_name ExamStudio
extends Control
## Production Laboratory 002 — the Examination Studio. A standalone demonstration for
## comparing ways of presenting things the player examines closely. Not the game: it
## owns no gameplay state and saves nothing.
##
## Wide layout: specimens on the left, one pane (canvas and its notes) in the middle.
## Compare sets two panes side by side, each with its own source, face and frames;
## closing it returns to the single view exactly as it was. In a compact layout (narrow
## or very wide-and-short windows, such as a phone held sideways) the list becomes a
## menu, notes become drawers, and a comparison can focus one side.
##
## Command line (after --): --treatment=museum|desk|lighttable|darkfield,
## --specimens=res://dir, --budget-mb=N, --diagnostics, --compare, --layout=compact|wide,
## --tour=DIR (take screenshots of a scripted walk-through into DIR, then quit).

const COMPACT_WIDTH := 1100.0
const COMPACT_ASPECT := 1.9
## In a compact layout everything is drawn larger, so touch targets keep a usable size
## on a phone held sideways (the canvas then has about 560 units of height).
const COMPACT_SCALE := 1.4
const SPECIMENS := "res://specimens"

var specimens: Array[ExamSpecimen] = []
var by_id: Dictionary = {}
var treatments: Array[ExamTreatment] = ExamTreatment.presets()
var treatment: ExamTreatment = treatments[0]
var cache: ExamTextureCache
var revealed: Dictionary = {}
var comparing := false
var compact := false
var forced_layout := ""
## Compare focus in a compact layout: 0 both, 1 left only, 2 right only.
var compare_focus := 0
var load_errors: PackedStringArray = []

var single: ExamPane
var left: ExamPane
var right: ExamPane
var active: ExamPane
var _single_context := {}
var _compare_contexts: Array[Dictionary] = [{}, {}]

var _sidebar: PanelContainer
var _list: VBoxContainer
var _list_buttons: Dictionary[StringName, Button] = {}
var _specimen_menu: OptionButton
var _treatment_menu: OptionButton
var _treatment_note: Label
var _compare_button: Button
var _focus_button: Button
var _wash_button: Button
var _diag_button: Button
var _texel_button: Button
var _overzoom_button: Button
var _main: Control
var _compare_box: HBoxContainer
var _diag: PanelContainer
var _diag_label: Label
var _picker: PanelContainer
var _picker_list: VBoxContainer
var _picker_for: ExamPane
var _base_theme: Theme


func _ready() -> void:
	var args := _args()
	cache = ExamTextureCache.new()
	cache.name = "TextureCache"
	if args.has("budget-mb"):
		cache.set_budget_mb(int(args["budget-mb"]))
	add_child(cache)
	forced_layout = args.get("layout", "")
	specimens = ExamSpecimen.load_all(args.get("specimens", SPECIMENS), load_errors)
	for e in load_errors:
		push_warning(e)
	for s in specimens:
		by_id[s.id] = s
	_build()
	set_treatment(StringName(args.get("treatment", "museum")))
	if not specimens.is_empty():
		show_specimen(specimens[0].id)
	_diag.visible = args.has("diagnostics")
	_diag_button.set_pressed_no_signal(_diag.visible)
	if args.has("compare"):
		open_comparison()
	get_viewport().size_changed.connect(_update_layout)
	_update_layout()
	if args.has("tour"):
		_tour.call_deferred(str(args["tour"]))


func _args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.trim_prefix("--").split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else true
	return out


# --- Building ---------------------------------------------------------------------

func _build() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	var top := HFlowContainer.new()
	top.name = "TopBar"
	top.add_theme_constant_override("h_separation", 8)
	top.add_theme_constant_override("v_separation", 6)
	root.add_child(top)
	var title := Label.new()
	title.text = "Examination Studio · Lab 002 · test material"
	title.add_theme_font_size_override("font_size", 18)
	title.custom_minimum_size.y = ExamPane.MIN_TOUCH
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(title)
	_specimen_menu = OptionButton.new()
	_specimen_menu.name = "SpecimenMenu"
	_specimen_menu.custom_minimum_size = Vector2(180, ExamPane.MIN_TOUCH)
	_specimen_menu.accessibility_name = "Choose a test object"
	for s in specimens:
		_specimen_menu.add_item(s.title)
	_specimen_menu.item_selected.connect(func(i: int) -> void: show_specimen(specimens[i].id))
	top.add_child(_specimen_menu)
	_treatment_menu = OptionButton.new()
	_treatment_menu.name = "TreatmentMenu"
	_treatment_menu.custom_minimum_size = Vector2(200, ExamPane.MIN_TOUCH)
	_treatment_menu.accessibility_name = "Presentation treatment"
	for t in treatments:
		_treatment_menu.add_item(t.name)
	_treatment_menu.item_selected.connect(func(i: int) -> void: set_treatment(treatments[i].key))
	top.add_child(_treatment_menu)
	_compare_button = _button(top, "Compare", "Set two sources side by side")
	_compare_button.name = "CompareButton"
	_compare_button.pressed.connect(func() -> void:
		if comparing:
			close_comparison()
		else:
			open_comparison())
	_focus_button = _button(top, "Both sides", "Show both sides, or only one")
	_focus_button.name = "FocusButton"
	_focus_button.pressed.connect(func() -> void: set_compare_focus((compare_focus + 1) % 3))
	_wash_button = _button(top, "Atmospheric filter", "A sepia, softened look over the object, to compare what it costs. Not for evidence.")
	_wash_button.toggle_mode = true
	_wash_button.toggled.connect(func(on: bool) -> void:
		for p in _panes():
			p.canvas.set_wash(on))
	_texel_button = _button(top, "Show texels", "Draw image pixels as squares, to see the real resolution")
	_texel_button.toggle_mode = true
	_texel_button.toggled.connect(func(on: bool) -> void:
		for p in _panes():
			p.canvas.set_show_texels(on))
	_overzoom_button = _button(top, "Allow over-zoom", "Let zoom go past the image's real resolution, to compare interpolation")
	_overzoom_button.toggle_mode = true
	_overzoom_button.toggled.connect(func(on: bool) -> void:
		for p in _panes():
			p.canvas.set_allow_overzoom(on))
	_diag_button = _button(top, "Diagnostics", "Texture, memory and resolution figures")
	_diag_button.toggle_mode = true
	_diag_button.toggled.connect(func(on: bool) -> void: _diag.visible = on)
	_treatment_note = Label.new()
	_treatment_note.name = "TreatmentNote"
	_treatment_note.add_theme_font_size_override("font_size", 14)
	root.add_child(_treatment_note)

	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	root.add_child(body)
	_sidebar = PanelContainer.new()
	_sidebar.name = "Sidebar"
	_sidebar.custom_minimum_size = Vector2(210, 0)
	body.add_child(_sidebar)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sidebar.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	for s in specimens:
		var b := Button.new()
		b.name = "Specimen_%s" % s.id
		b.text = s.title
		b.toggle_mode = true
		b.icon = cache.load_now(s.faces[0].thumbnail)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 64)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.accessibility_name = "Examine %s" % s.title
		b.pressed.connect(show_specimen.bind(s.id))
		_list.add_child(b)
		_list_buttons[s.id] = b

	_main = Control.new()
	_main.name = "Main"
	_main.size_flags_horizontal = SIZE_EXPAND_FILL
	_main.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(_main)
	single = _make_pane("Single")
	_main.add_child(single)
	_compare_box = HBoxContainer.new()
	_compare_box.name = "Comparison"
	_compare_box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_compare_box.add_theme_constant_override("separation", 10)
	_compare_box.hide()
	_main.add_child(_compare_box)
	left = _make_pane("Left")
	right = _make_pane("Right")
	for p in [left, right]:
		p.size_flags_horizontal = SIZE_EXPAND_FILL
		p.set_show_picker(true)
		_compare_box.add_child(p)
	active = single

	_diag = PanelContainer.new()
	_diag.name = "Diagnostics"
	_diag.mouse_filter = MOUSE_FILTER_IGNORE
	_diag.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT, PRESET_MODE_MINSIZE, 12)
	_diag.grow_vertical = GROW_DIRECTION_BEGIN
	_diag.custom_minimum_size = Vector2(420, 0)
	var dbox := StyleBoxFlat.new()
	dbox.bg_color = Color(0, 0, 0, 0.72)
	dbox.set_content_margin_all(10)
	_diag.add_theme_stylebox_override("panel", dbox)
	_diag_label = Label.new()
	_diag_label.add_theme_font_size_override("font_size", 13)
	_diag_label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.85))
	_diag.add_child(_diag_label)
	add_child(_diag)

	_picker = PanelContainer.new()
	_picker.name = "Picker"
	_picker.set_anchors_and_offsets_preset(PRESET_CENTER)
	_picker.custom_minimum_size = Vector2(460, 420)
	_picker.hide()
	add_child(_picker)
	var pscroll := ScrollContainer.new()
	pscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_picker.add_child(pscroll)
	_picker_list = VBoxContainer.new()
	_picker_list.size_flags_horizontal = SIZE_EXPAND_FILL
	pscroll.add_child(_picker_list)


func _make_pane(pane_name: String) -> ExamPane:
	var p := ExamPane.new()
	p.name = pane_name
	p.set_cache(cache)
	p.revealed = revealed
	p.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	p.activated.connect(set_active.bind(p))
	p.picker_requested.connect(open_picker.bind(p))
	return p


func _panes() -> Array[ExamPane]:
	return [single, left, right]


# --- Treatments and theme ---------------------------------------------------------

func set_treatment(key: StringName) -> void:
	treatment = ExamTreatment.by_key(key)
	for i in treatments.size():
		if treatments[i].key == treatment.key:
			_treatment_menu.select(i)
	_treatment_note.text = treatment.summary + "  The object itself is never filtered."
	theme = _theme_for(treatment)
	(get_node("Background") as ColorRect).color = treatment.panel.darkened(0.25) if treatment.panel.get_luminance() > 0.5 else treatment.panel.darkened(0.3)
	for p in _panes():
		p.set_treatment(treatment)
	_treatment_note.add_theme_color_override("font_color", treatment.muted if treatment.panel.get_luminance() < 0.5 else treatment.panel.darkened(0.7))


func _theme_for(t: ExamTreatment) -> Theme:
	var th := Theme.new()
	var light := t.panel.get_luminance() > 0.5
	var base := t.panel if not light else t.panel.darkened(0.06)
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(5)
		sb.set_content_margin_all(8)
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		sb.border_color = t.panel_edge
		sb.set_border_width_all(1)
		match state:
			"normal": sb.bg_color = base.lightened(0.08) if not light else base
			"hover": sb.bg_color = base.lightened(0.16) if not light else base.darkened(0.06)
			"pressed":
				sb.bg_color = t.accent.darkened(0.35) if not light else t.accent.lightened(0.7)
				sb.border_color = t.accent
			"focus":
				sb.draw_center = false
				sb.border_color = t.accent
				sb.set_border_width_all(2)
			"disabled": sb.bg_color = Color(base, 0.5)
		th.set_stylebox(state, "Button", sb)
		th.set_stylebox(state, "OptionButton", sb)
	th.set_color("font_color", "Button", t.ink)
	th.set_color("font_hover_color", "Button", t.ink)
	th.set_color("font_pressed_color", "Button", t.ink)
	th.set_color("font_hover_pressed_color", "Button", t.ink)
	th.set_color("font_focus_color", "Button", t.ink)
	th.set_color("font_disabled_color", "Button", Color(t.ink, 0.4))
	th.set_color("font_color", "OptionButton", t.ink)
	th.set_color("font_color", "Label", t.ink)
	th.set_font_size("font_size", "Button", 16)
	th.set_font_size("font_size", "OptionButton", 16)
	var panel := StyleBoxFlat.new()
	panel.bg_color = t.panel
	panel.border_color = t.panel_edge
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(6)
	panel.set_content_margin_all(8)
	th.set_stylebox("panel", "PanelContainer", panel)
	return th


# --- Specimens --------------------------------------------------------------------

func show_specimen(id: StringName, face: StringName = &"") -> void:
	var s: ExamSpecimen = by_id.get(id)
	if s == null:
		return
	var pane := active if comparing else single
	pane.open(s, face if face != &"" else _last_face(pane, s))
	_sync_selection()


func _last_face(pane: ExamPane, s: ExamSpecimen) -> StringName:
	return pane.face_id if pane.specimen == s else &""


func _sync_selection() -> void:
	var pane := active if comparing else single
	var id: StringName = pane.specimen.id if pane.specimen else &""
	for sid: StringName in _list_buttons:
		_list_buttons[sid].set_pressed_no_signal(sid == id)
	for i in specimens.size():
		if specimens[i].id == id:
			_specimen_menu.select(i)


func set_active(pane: ExamPane) -> void:
	if comparing and pane == single:
		return
	active = pane
	for p in _panes():
		p.keys_enabled = p == active
		p.canvas.queue_redraw()
	if comparing:
		for p: ExamPane in [left, right]:
			p.set_outlined(p == active)
	else:
		single.set_outlined(false)
	_sync_selection()


# --- Comparison -------------------------------------------------------------------

## Sets two sources side by side: the left starts with what was being examined (as it
## was), the right with what it last held or the next specimen.
func open_comparison() -> void:
	if comparing or specimens.is_empty():
		return
	_single_context = single.get_context()
	single.release()
	comparing = true
	single.hide()
	_compare_box.show()
	var left_ctx: Dictionary = _single_context.duplicate(true)
	left.set_context(left_ctx, by_id)
	if _compare_contexts[1].is_empty():
		var i := specimens.find(single.specimen)
		right.open(specimens[(i + 1) % specimens.size()] if specimens.size() > 1 else single.specimen)
	else:
		right.set_context(_compare_contexts[1], by_id)
	_compare_button.text = "Close comparison"
	set_active(left)
	_update_layout()


## Returns to the single view exactly as it was before comparing.
func close_comparison() -> void:
	if not comparing:
		return
	close_picker()
	_compare_contexts[1] = right.get_context()
	left.release()
	right.release()
	comparing = false
	_compare_box.hide()
	single.show()
	single.set_context(_single_context, by_id)
	_compare_button.text = "Compare"
	set_active(single)
	_update_layout()


func set_compare_focus(f: int) -> void:
	compare_focus = f
	_focus_button.text = ["Both sides", "Left only", "Right only"][f]
	_update_layout()


func open_picker(pane: ExamPane) -> void:
	_picker_for = pane
	set_active(pane)
	for c in _picker_list.get_children():
		_picker_list.remove_child(c)
		c.queue_free()
	var head := Label.new()
	head.text = "Choose a source for the %s side" % ("left" if pane == left else "right")
	head.add_theme_font_size_override("font_size", 20)
	_picker_list.add_child(head)
	for s in specimens:
		for f in s.faces:
			var b := Button.new()
			b.name = "Pick_%s_%s" % [s.id, f.id]
			b.text = "%s — %s" % [s.title, f.label]
			b.icon = cache.load_now(f.thumbnail)
			b.expand_icon = true
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.custom_minimum_size = Vector2(0, 56)
			b.pressed.connect(func() -> void:
				pane.open(s, f.id)
				close_picker())
			_picker_list.add_child(b)
	var keep := _button(_picker_list, "Keep %s" % (pane.specimen.title if pane.specimen else "as it is"), "Close this list without changing")
	keep.name = "KeepButton"
	keep.pressed.connect(close_picker)
	_picker.show()
	_picker.move_to_front()
	keep.grab_focus()


func close_picker() -> void:
	_picker.hide()
	_picker_for = null


# --- Layout -----------------------------------------------------------------------

func is_compact() -> bool:
	if forced_layout == "compact":
		return true
	if forced_layout == "wide":
		return false
	# Judged as at scale 1: the canvas shrinks when the compact scale is applied, and
	# that must not switch the layout back.
	var w := Vector2(get_window().size)
	var unscaled_width := get_viewport_rect().size.x * get_window().content_scale_factor
	return w.x / maxf(w.y, 1.0) > COMPACT_ASPECT or unscaled_width < COMPACT_WIDTH


func _update_layout() -> void:
	compact = is_compact()
	var factor := COMPACT_SCALE if compact else 1.0
	if not is_equal_approx(get_window().content_scale_factor, factor):
		get_window().content_scale_factor = factor
	_sidebar.visible = not compact
	_specimen_menu.visible = compact
	_focus_button.visible = comparing and compact
	single.set_notes_docked(not compact)
	for p in [left, right]:
		p.set_notes_docked(false)
	if comparing:
		var f := compare_focus if compact else 0
		left.visible = f != 2
		right.visible = f != 1
		if f == 1:
			set_active(left)
		elif f == 2:
			set_active(right)
	_picker.position = (get_viewport_rect().size - _picker.custom_minimum_size) / 2.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _picker.visible:
			close_picker()
		elif comparing:
			close_comparison()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_F6 and comparing:
		set_active(right if active == left else left)
		active.canvas.grab_focus()
		get_viewport().set_input_as_handled()


# --- Diagnostics ------------------------------------------------------------------

func _process(_delta: float) -> void:
	if _diag.visible and Engine.get_frames_drawn() % 10 == 0:
		_diag_label.text = diagnostics_text()


func diagnostics_text() -> String:
	var p := active
	var lines := PackedStringArray()
	var v := get_viewport_rect().size
	lines.append("Godot %s · %s · %.0f fps" % [Engine.get_version_info().string, RenderingServer.get_current_rendering_driver_name(), Engine.get_frames_per_second()])
	lines.append("Window %d×%d (canvas %d×%d) · %s layout" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y, v.x, v.y, "compact" if compact else "wide"])
	lines.append("Treatment: %s" % treatment.name)
	if p and p.specimen:
		var f := p.current_face()
		var c := p.canvas
		lines.append("Showing: %s / %s%s" % [p.specimen.title, f.label, "" if p.is_showing_full_texture() else " (thumbnail while loading)"])
		lines.append("Image %d×%d px · relief %s · alpha %s" % [f.pixel_size.x, f.pixel_size.y, "yes" if not f.relief.is_empty() else "no", "yes" if f.alpha else "no"])
		lines.append("Zoom %.2f of max %.2f · %.2f screen px per image px%s" % [c.zoom, c.max_zoom(), c.screen_pixels_per_texel(),
			"  (interpolated)" if c.screen_pixels_per_texel() > ExamCanvas.MAX_SCREEN_PIXELS_PER_TEXEL + 0.01 else ""])
		lines.append("Evidence material: %s" % ("ON (%s)" % ", ".join(PackedStringArray((["raking light"] if c.raking else []) + (["atmospheric filter"] if c.wash else []))) if c.evidence_material_active() else "none (pixels as authored)"))
		var mm := p.specimen.mm_per_pixel(f)
		if mm > 0.0:
			lines.append("%.1f px per mm at the object · %.0f dpi equivalent" % [1.0 / mm, 25.4 / mm])
	lines.append("Cache: %d textures, %.1f of %.0f MB budget · %d loads, %d dropped" % [cache.entry_count(), cache.total_bytes() / 1048576.0, cache.budget_bytes / 1048576.0, cache.loads, cache.evictions])
	if p and p.specimen and cache.load_ms.has(p.current_face().image):
		lines.append("Last full image load: %.0f ms" % cache.load_ms[p.current_face().image])
	lines.append("Video memory in use (renderer): %.1f MB textures" % (RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0))
	lines.append("Static memory: %.1f MB" % (OS.get_static_memory_usage() / 1048576.0))
	return "\n".join(lines)


func _button(parent: Node, text: String, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.accessibility_name = tip
	b.custom_minimum_size = Vector2(ExamPane.MIN_TOUCH, ExamPane.MIN_TOUCH)
	parent.add_child(b)
	return b


# --- Screenshot tour (graphical verification) --------------------------------------

func _shot(dir: String, name: String) -> void:
	_diag_label.text = diagnostics_text()
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(dir.path_join(name + ".png"))
	print("tour: %s" % name)


func _wait_full(pane: ExamPane) -> void:
	for i in 300:
		if pane.is_showing_full_texture():
			return
		await get_tree().process_frame


func _tour(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	_diag.visible = true
	await _wait_full(single)
	for t in treatments:
		set_treatment(t.key)
		await _shot(dir, "01_coin_%s" % t.key)
	set_treatment(&"darkfield")
	var coin: ExamSpecimen = by_id.get(&"test_coin")
	if coin:
		show_specimen(coin.id, &"obverse")
		await _wait_full(single)
		single.focus_line(1)
		await _shot(dir, "02_coin_die_mark_closest")
		single.canvas.fit()
		single.tool_button("raking").button_pressed = true
		await _wait_full(single)
		for i in 20:
			await get_tree().process_frame
		await _shot(dir, "03_coin_raking_light")
		single.check_reading()
		single.canvas.focus_region(coin.faces[0].lines[3].region)
		await _shot(dir, "04_coin_raking_worn_legend")
		single.tool_button("raking").button_pressed = false
		single.canvas.fit()
		single.tool_button("loupe").button_pressed = true
		single.canvas.loupe_at = single.canvas.region_on_canvas(coin.faces[0].lines[1].region).get_center()
		single.canvas.set_loupe(true)
		await _shot(dir, "05_coin_magnifier")
		single.tool_button("loupe").button_pressed = false
		_overzoom_button.button_pressed = true
		_texel_button.button_pressed = true
		single.canvas.focus_region(coin.faces[0].lines[1].region)
		single.canvas.zoom_at(4.0, single.canvas.size / 2.0)
		await _shot(dir, "06_coin_overzoom_texels")
		_overzoom_button.button_pressed = false
		_texel_button.button_pressed = false
	set_treatment(&"lighttable")
	show_specimen(&"test_letter", &"page")
	await _wait_full(single)
	single.set_text_size(26)
	await _shot(dir, "07_letter_light_table")
	single.focus_line(4)
	await _shot(dir, "08_letter_line_focused")
	set_treatment(&"desk")
	show_specimen(&"test_photograph", &"back")
	await _wait_full(single)
	await _shot(dir, "09_photograph_back_desk")
	_wash_button.button_pressed = true
	show_specimen(&"test_photograph", &"front")
	await _wait_full(single)
	await _shot(dir, "10_photograph_front_atmospheric_filter")
	_wash_button.button_pressed = false
	await _shot(dir, "11_photograph_front_desk")
	show_specimen(&"test_fragment", &"front")
	await _wait_full(single)
	set_treatment(&"museum")
	await _shot(dir, "12_fragment_museum")
	show_specimen(&"test_map", &"front")
	await _wait_full(single)
	single.canvas.zoom_at(3.0, single.canvas.size * Vector2(0.45, 0.5))
	single.canvas.frame_settled.emit()
	await _shot(dir, "13_map_zoomed")
	open_comparison()
	right.open(by_id[&"test_photograph"], &"back")
	await _wait_full(right)
	await _wait_full(left)
	await _shot(dir, "14_compare_map_and_photograph")
	right.tool_button("text").button_pressed = true
	await _shot(dir, "15_compare_text_drawer")
	close_comparison()
	await _shot(dir, "16_back_to_single_as_before")
	forced_layout = "compact"
	# A phone held sideways (844 × 390 points) at 2 pixels a point.
	get_window().size = Vector2i(1688, 780)
	await get_tree().process_frame
	_update_layout()
	await _shot(dir, "17_compact_phone_landscape")
	open_comparison()
	await _wait_full(right)
	await _shot(dir, "18_compact_compare")
	set_compare_focus(2)
	await _shot(dir, "19_compact_compare_focus_right")
	print("tour: done")
	get_tree().quit()
