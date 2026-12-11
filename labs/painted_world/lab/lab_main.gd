class_name PwLab
extends Control
## Production Laboratory 001 — The Painted World. The demo's one scene: a toolbar of
## laboratory inputs over one viewpoint of the room (or two side by side, to compare the
## lighting treatments). Built in code so the scene file stays trivial.
##
## Command line (after `--`): --overrides=res://room/swap_example.json  --view=door
## --condition=night  --treatment=plates|composite|compare  --visitor=chair|doorway|...
## --lamp=on  --open=desk  --overlays  --screenshot=user://x.png
## (renders one frame, saves it and quits; needs a real renderer, not --headless).

const ROOM := "res://room/room.json"
const SWAP_MANIFEST := "res://room/swap_example.json"

## Seconds per route step when a visitor walks (tests set 0).
static var walk_seconds := 0.9

var contract: PwRoomContract
var state: PwRoomState
var views: Array[PwRoomView] = []
var manifest := ""
var compare := false
var last_hit := {}
var reading_open := ""

var _stage: HBoxContainer
var _containers: Array[Control] = []
var _status: Label
var _report: RichTextLabel
var _panel: PanelContainer
var _panel_title: Label
var _panel_body: Label
var _portrait: TextureRect
var _buttons := {}
var _walk: Tween
var _overlay_flags := {"safe": false, "anchors": false, "hits": false, "order": false}
var _screenshot := ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--overrides="):
			manifest = arg.get_slice("=", 1)
		elif arg.begins_with("--screenshot="):
			_screenshot = arg.get_slice("=", 1)
	_build_ui()
	load_room()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--view="):
			state.set_view(arg.get_slice("=", 1))
		elif arg.begins_with("--condition="):
			state.set_condition(arg.get_slice("=", 1))
		elif arg.begins_with("--treatment="):
			var t := arg.get_slice("=", 1)
			if t == "compare":
				set_compare(true)
			else:
				state.set_treatment(StringName(t))
		elif arg.begins_with("--visitor="):  # outside | doorway | threshold | chair
			var route: Array = contract.data.characters.visitor.route
			state.set_visitor(route.find(arg.get_slice("=", 1)))
			state.set_state("door", "open" if state.visitor_progress < route.size() - 1 else "closed")
		elif arg.begins_with("--lamp="):
			state.set_state("lamp", arg.get_slice("=", 1))
		elif arg.begins_with("--open="):  # an object id: switch it to its second state
			var obj := arg.get_slice("=", 1)
			state.set_state(obj, contract.data.objects[obj].states[1])
		elif arg == "--overlays":
			for f in ["safe", "anchors", "hits", "order"]:
				(_buttons["overlay_" + f] as CheckButton).button_pressed = true
	if _screenshot != "":
		_take_screenshot.call_deferred()


## (Re)reads room.json, the manifest and every image from disk. Object states, view,
## lighting and visitor survive a reload so a swapped asset is seen in place.
func load_room() -> void:
	contract = PwRoomContract.load_room(ROOM, manifest)
	var old := state
	state = PwRoomState.new(contract)
	if old != null:
		state.view = old.view
		state.condition = old.condition
		state.treatment = old.treatment
		state.visitor_progress = old.visitor_progress
		for k in old.objects:
			if state.objects.has(k):
				state.objects[k] = old.objects[k]
	state.changed.connect(_update_status)
	_report.text = contract.report()
	_report.get_parent().visible = not contract.ok() or _report.get_parent().visible
	if not contract.ok():
		push_warning("Room contract has errors:\n" + contract.report())
	_rebuild_stage()


func _rebuild_stage() -> void:
	for c in _containers:
		c.queue_free()
	_containers.clear()
	views.clear()
	if not contract.ok():
		_update_status()
		return
	var treatments: Array[StringName] = [&""]
	if compare:
		treatments = [PwRoomState.TREATMENT_PLATES, PwRoomState.TREATMENT_COMPOSITE]
	for t in treatments:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if compare:
			var cap := Label.new()
			cap.text = "A — replacement painted plates" if t == PwRoomState.TREATMENT_PLATES else "B — one day plate + tint + light masks"
			cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(cap)
		var arc := AspectRatioContainer.new()
		arc.ratio = contract.canvas().x / contract.canvas().y
		arc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(arc)
		var svc := SubViewportContainer.new()
		svc.stretch = true
		svc.mouse_filter = Control.MOUSE_FILTER_STOP
		arc.add_child(svc)
		var vp := SubViewport.new()
		vp.size_2d_override = Vector2i(contract.canvas())
		vp.size_2d_override_stretch = true
		vp.handle_input_locally = true
		svc.add_child(vp)
		var rv := PwRoomView.new()
		rv.treatment_override = t
		vp.add_child(rv)
		rv.setup(contract, state)
		_apply_overlay_flags(rv)
		svc.gui_input.connect(_on_stage_input.bind(rv, svc))
		views.append(rv)
		_stage.add_child(box)
		_containers.append(box)
	_update_status()


## Converts a position in a stage container to canvas pixels of the room.
static func container_to_canvas(svc: SubViewportContainer, p: Vector2, canvas: Vector2) -> Vector2:
	return p * canvas / svc.size


func _on_stage_input(event: InputEvent, rv: PwRoomView, svc: SubViewportContainer) -> void:
	var canvas := contract.canvas()
	if event is InputEventMouseMotion:
		var h := rv.hit_at(container_to_canvas(svc, event.position, canvas))
		for v in views:
			v.set_hover(h.get("id", ""))
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not h.is_empty() else Control.CURSOR_ARROW
		svc.mouse_default_cursor_shape = mouse_default_cursor_shape
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		activate(rv.hit_at(container_to_canvas(svc, event.position, canvas)))
		svc.accept_event()
	elif event is InputEventScreenTouch and not event.pressed:
		activate(rv.hit_at_touch(container_to_canvas(svc, event.position, canvas)))
		svc.accept_event()


## Applies what was hit. Pointer and touch both end here.
func activate(hit: Dictionary) -> void:
	last_hit = hit
	if hit.is_empty():
		_update_status()
		return
	if hit.kind == "visitor":
		show_portrait()
		return
	var id: String = hit.id
	var obj: Dictionary = contract.data.objects.get(id, {})
	var states: Array = obj.get("states", [])
	match obj.get("action", "none"):
		"toggle":
			state.set_state(id, states[(states.find(state.state_of(id)) + 1) % states.size()])
		"toggle_and_read":
			var opening: bool = state.state_of(id) == states[0]
			state.set_state(id, states[1] if opening else states[0])
			if opening:
				show_reading(id)
			else:
				close_panel()
		"read", "inspect":
			show_reading(id)
	_update_status()


const READING := {
	"letter": "Dear Sir,\n\nI write concerning the matter we spoke of on Tuesday. The bearer of this note will call upon you at the hour arranged.\n\n(Placeholder text. The reading panel is never darkened by room lighting.)",
	"book": "Chapter I — On the Keeping of Records\n\nA record is only as good as the hand that kept it, and the shelf that kept the hand.\n\n(Placeholder text.)",
	"inkwell": "An inkwell, nearly full. (Inspection placeholder.)",
}


func show_reading(id: String) -> void:
	reading_open = id
	_panel_title.text = String(contract.data.objects[id].get("name", id))
	_panel_body.text = READING.get(id, "")
	_panel_body.visible = true
	_portrait.visible = false
	_open_panel()


func show_portrait() -> void:
	reading_open = "visitor"
	_panel_title.text = String(contract.data.characters.visitor.get("name", "Visitor"))
	_portrait.texture = views[0].texture(contract.data.characters.visitor.portrait.file)
	_portrait.visible = true
	_panel_body.visible = false
	_open_panel()


func _open_panel() -> void:
	_panel.visible = true
	_panel.modulate.a = 0.0
	if walk_seconds > 0.0:
		create_tween().tween_property(_panel, "modulate:a", 1.0, 0.25)
	else:
		_panel.modulate.a = 1.0


func close_panel() -> void:
	reading_open = ""
	_panel.visible = false


## Visitor in: the door opens, they walk outside -> doorway -> threshold -> chair, the
## door closes behind them. Out is the reverse.
func bring_visitor_in() -> void:
	if state.visitor_present():
		return
	_kill_walk()
	state.set_state("door", "open")
	state.set_visitor(0.0)
	var last := float(contract.data.characters.visitor.route.size() - 1)
	if walk_seconds <= 0.0:
		state.set_visitor(last)
		state.set_state("door", "closed")
		return
	_walk = create_tween()
	_walk.tween_method(state.set_visitor, 0.0, last, walk_seconds * last)
	_walk.tween_callback(state.set_state.bind("door", "closed"))


func send_visitor_out() -> void:
	if not state.visitor_present():
		return
	_kill_walk()
	if reading_open == "visitor":
		close_panel()
	state.set_state("door", "open")
	var from := state.visitor_progress
	if walk_seconds <= 0.0:
		state.set_visitor(-1.0)
		state.set_state("door", "closed")
		return
	_walk = create_tween()
	_walk.tween_method(state.set_visitor, from, 0.0, walk_seconds * from)
	_walk.tween_callback(state.set_visitor.bind(-1.0))
	_walk.tween_callback(state.set_state.bind("door", "closed"))


func _kill_walk() -> void:
	if _walk != null and _walk.is_valid():
		_walk.kill()


func set_compare(on: bool) -> void:
	compare = on
	_rebuild_stage()


func toggle_swap() -> void:
	manifest = "" if manifest != "" else SWAP_MANIFEST
	load_room()


func set_overlay(flag: String, on: bool) -> void:
	_overlay_flags[flag] = on
	for v in views:
		_apply_overlay_flags(v)


func _apply_overlay_flags(v: PwRoomView) -> void:
	v.show_safe = _overlay_flags.safe
	v.show_anchors = _overlay_flags.anchors
	v.show_hits = _overlay_flags.hits
	v.show_order = _overlay_flags.order
	v.redraw_overlay()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.08, 0.09)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(col)
	var bar := HFlowContainer.new()
	col.add_child(bar)
	_group(bar, "View", [["Seated", func() -> void: state.set_view("seated")], ["Door", func() -> void: state.set_view("door")]])
	_group(bar, "Light", [["Day", func() -> void: state.set_condition("day")], ["Twilight", func() -> void: state.set_condition("twilight")], ["Night", func() -> void: state.set_condition("night")]])
	_group(bar, "Treatment", [
		["A Plates", func() -> void: set_compare(false); state.set_treatment(PwRoomState.TREATMENT_PLATES)],
		["B Composite", func() -> void: set_compare(false); state.set_treatment(PwRoomState.TREATMENT_COMPOSITE)],
		["A|B", func() -> void: set_compare(true)]])
	_group(bar, "Visitor", [["In", bring_visitor_in], ["Out", send_visitor_out]])
	_group(bar, "Lamp", [["On/off", func() -> void: activate({"kind": "object", "id": "lamp", "layer": "toolbar"})]])
	var ov := HBoxContainer.new()
	var ovl := Label.new()
	ovl.text = "Overlays"
	ov.add_child(ovl)
	for f in ["safe", "anchors", "hits", "order"]:
		var cb := CheckButton.new()
		cb.text = f
		cb.toggled.connect(func(on: bool) -> void: set_overlay(f, on))
		ov.add_child(cb)
		_buttons["overlay_" + f] = cb
	bar.add_child(ov)
	_group(bar, "Assets", [["Swap demo", toggle_swap], ["Reload", load_room], ["Report", func() -> void: _report.get_parent().visible = not _report.get_parent().visible]])
	_stage = HBoxContainer.new()
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_stage)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_status)
	var rep_panel := PanelContainer.new()
	rep_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	rep_panel.offset_top = -260
	rep_panel.visible = false
	add_child(rep_panel)
	_report = RichTextLabel.new()
	_report.custom_minimum_size = Vector2(0, 240)
	_report.selection_enabled = true
	rep_panel.add_child(_report)
	# The reading / portrait panel: a UI layer above the room, outside the lighting.
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(520, 0)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.92, 0.84)
	sb.set_content_margin_all(24)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.visible = false
	add_child(_panel)
	var pv := VBoxContainer.new()
	_panel.add_child(pv)
	_panel_title = Label.new()
	_panel_title.add_theme_color_override("font_color", Color(0.1, 0.08, 0.06))
	_panel_title.add_theme_font_size_override("font_size", 26)
	pv.add_child(_panel_title)
	_panel_body = Label.new()
	_panel_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel_body.add_theme_color_override("font_color", Color(0.12, 0.1, 0.08))
	_panel_body.add_theme_font_size_override("font_size", 20)
	pv.add_child(_panel_body)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(300, 400)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pv.add_child(_portrait)
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(0, 48)
	close.pressed.connect(close_panel)
	pv.add_child(close)
	_buttons["close"] = close


func _group(bar: Container, title: String, items: Array) -> void:
	var box := HBoxContainer.new()
	var l := Label.new()
	l.text = title
	box.add_child(l)
	for it in items:
		var b := Button.new()
		b.text = it[0]
		b.custom_minimum_size = Vector2(0, 44)  # touch-sized
		b.pressed.connect(it[1])
		box.add_child(b)
		_buttons[title + "/" + it[0]] = b
	box.add_child(VSeparator.new())
	bar.add_child(box)


func button(key: String) -> BaseButton:
	return _buttons.get(key)


func _update_status() -> void:
	if _status == null or state == null:
		return
	var hit := "nothing" if last_hit.is_empty() else "%s (%s)" % [last_hit.id, last_hit.layer]
	var tr: String = "A|B compare" if compare else String(state.treatment)
	_status.text = "view %s · %s · treatment %s · lamp %s · door %s · drawer %s · visitor %s · last hit: %s · contract: %s%s" % [
		state.view, state.condition, tr, state.state_of("lamp"), state.state_of("door"), state.state_of("desk"),
		"absent" if not state.visitor_present() else "%.2f" % state.visitor_progress, hit,
		"OK" if contract.ok() else "%d error(s) — see Report" % contract.error_count(),
		" · swap manifest applied" if manifest != "" else ""]


func _take_screenshot() -> void:
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_screenshot)
	print("screenshot: ", ProjectSettings.globalize_path(_screenshot))
	get_tree().quit()
