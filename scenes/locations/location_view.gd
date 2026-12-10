class_name LocationView
extends Control
## A place away from the office (Build 016), seen from one fixed viewpoint at a time,
## in the same tradition as the office: no walking, no free camera. It fills the
## screen over the office (which stays exactly as it was underneath) and consumes all
## input, so nothing in the office can be pressed while away.
##
## - The scene: the viewpoint's backdrop (its bound image, or the placeholder painter
##   in the bound style and colours) with each present feature as a framed thing to
##   press, a person drawn as a simple figure. "New" marks a feature not yet looked at,
##   never what it holds.
## - Tabs at the edges lead to the viewpoints linked from this one (a turn or a few
##   steps, not a journey), named for where they lead.
## - "Leave…" opens the travel list (the office's TravelSheet); journeys are the
##   office's to make, so this view only asks for it.
## - Pressing a feature opens it in a FeatureSheet; "Write this down" records its
##   discovery. Closing the sheet returns to the viewpoint. Escape closes the sheet.
##
## The view reads and changes the session through its travel API only (look_toward,
## open_feature, close_feature, record_discovery); everything it shows is rebuilt
## from the session, so a restart shows the same viewpoint and open feature.

signal leave_requested
## A discovery was written down (the office notes where it was filed).
signal discovered(discovery_id: StringName)

const INK := Color(0.97, 0.91, 0.78)
const PANEL := Color(0.08, 0.06, 0.05, 0.78)
const EDGE := Color(0.95, 0.86, 0.66, 0.6)
const HIGHLIGHT := Color(1.0, 0.85, 0.35)

var session: GameSession
var feature_sheet: FeatureSheet
var _backdrop: Control
var _features: Control
var _title: Label
var _subtitle: Label
var _note: Label
var _leave: Button
var _tabs: Dictionary[StringName, Button] = {}
var _hotspots: Dictionary[StringName, Button] = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop = Control.new()
	_backdrop.name = "Backdrop"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.draw.connect(_draw_backdrop)
	add_child(_backdrop)
	_features = Control.new()
	_features.name = "Features"
	_features.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_features.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_features)

	var header := PanelContainer.new()
	header.name = "Header"
	header.add_theme_stylebox_override("panel", _panel_style())
	header.anchor_left = 0.01
	header.anchor_top = 0.01
	header.anchor_right = 0.6
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header)
	var titles := VBoxContainer.new()
	titles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(titles)
	_title = _caption(titles, 26)
	_subtitle = _caption(titles, 18)
	_note = _caption(titles, 16)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_leave = Button.new()
	_leave.name = "Leave"
	_leave.text = "Leave…"
	_leave.accessibility_name = "Leave this place"
	_leave.anchor_left = 1.0
	_leave.anchor_top = 0.0
	_leave.anchor_right = 1.0
	_leave.offset_left = -190
	_leave.offset_top = 10
	_leave.offset_right = -10
	_leave.offset_bottom = 74
	_leave.pressed.connect(leave_requested.emit)
	add_child(_leave)

	feature_sheet = FeatureSheet.new()
	feature_sheet.name = "FeatureSheet"
	add_child(feature_sheet)
	feature_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	feature_sheet.closed.connect(_on_sheet_closed)
	feature_sheet.discovery_requested.connect(_on_discovery_requested)
	hide()


## Shows the session's current place and viewpoint (and its open feature, if any).
func refresh() -> void:
	var place := session.current_location() if session else null
	var view := session.current_viewpoint() if session else null
	if place == null or view == null:
		feature_sheet.hide()
		hide()
		return
	show()
	_title.text = place.name
	_subtitle.text = view.name
	_note.text = view.description
	_note.visible = not view.description.is_empty()
	_build_tabs(view)
	_build_features()
	_backdrop.queue_redraw()
	var open := session.open_feature_id()
	if open != &"" and session.is_feature_present(open):
		_show_sheet(place.feature(open))
	elif feature_sheet.is_open():
		feature_sheet.hide()
	if not feature_sheet.is_open():
		var first: Control = _hotspots.values()[0] if not _hotspots.is_empty() else _leave
		first.grab_focus.call_deferred()


func is_open() -> bool:
	return visible


func tab_to(viewpoint_id: StringName) -> Button:
	return _tabs.get(viewpoint_id)


func hotspot(feature_id: StringName) -> Button:
	return _hotspots.get(feature_id)


## The place's name and viewpoint, over the top left of the scene.
func header() -> Control:
	return get_node("Header")


func leave_button() -> Button:
	return _leave


## Presses a feature: opens it (marking it seen).
func open_feature(feature_id: StringName) -> bool:
	if not session.open_feature(feature_id):
		return false
	_show_sheet(session.current_location().feature(feature_id))
	_build_features()
	return true


func look_toward(viewpoint_id: StringName) -> bool:
	if feature_sheet.is_open() or not session.look_toward(viewpoint_id):
		return false
	refresh()
	return true


func _show_sheet(item: LocationData.Feature) -> void:
	feature_sheet.show_feature(session, item, "Back to %s" % session.current_viewpoint().name.to_lower())


func _on_sheet_closed() -> void:
	session.close_feature()
	refresh()


func _on_discovery_requested(feature_id: StringName) -> void:
	var item := session.current_location().feature(feature_id)
	if session.record_discovery(feature_id):
		_show_sheet(item)
		discovered.emit(item.discovery.id)


func _build_tabs(view: LocationData.Viewpoint) -> void:
	for tab: Button in _tabs.values():
		tab.queue_free()
	_tabs.clear()
	for link in view.links:
		var tab := Button.new()
		tab.name = "Tab_%s" % link.to
		tab.add_theme_stylebox_override("normal", _panel_style())
		tab.add_theme_color_override("font_color", INK)
		tab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tab.accessibility_name = "Go to %s" % link.label
		match link.side:
			&"left":
				tab.text = "◀\n%s" % link.label
				_place(tab, Rect2(0.005, 0.42, 0.12, 0.22))
			&"right":
				tab.text = "▶\n%s" % link.label
				_place(tab, Rect2(0.875, 0.42, 0.12, 0.22))
			_:
				tab.text = "▼ %s" % link.label
				_place(tab, Rect2(0.36, 0.89, 0.28, 0.1))
		tab.custom_minimum_size = Vector2(96, 64)
		tab.pressed.connect(look_toward.bind(link.to))
		add_child(tab)
		move_child(tab, _leave.get_index())
		_tabs[link.to] = tab


func _build_features() -> void:
	for spot: Button in _hotspots.values():
		spot.queue_free()
	_hotspots.clear()
	var art := session.content.atlas.art
	for item in session.present_features():
		var spot := Button.new()
		spot.name = "Feature_%s" % item.id
		var colour := art.feature_color(item.id, Color(0.55, 0.42, 0.28) if not item.is_person() else Color(0.3, 0.32, 0.4))
		spot.add_theme_stylebox_override("normal", _feature_style(colour, false))
		spot.add_theme_stylebox_override("hover", _feature_style(colour.lightened(0.12), true))
		spot.add_theme_stylebox_override("pressed", _feature_style(colour.darkened(0.1), true))
		spot.add_theme_stylebox_override("focus", _feature_style(colour, true))
		var seen := session.is_feature_seen(item.id)
		spot.accessibility_name = ("Speak with %s" if item.is_person() else "Look at %s") % item.label
		spot.tooltip_text = item.label
		var caption := Label.new()
		caption.name = "Caption"
		caption.text = item.label
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caption.add_theme_font_size_override("font_size", 17)
		caption.add_theme_color_override("font_color", INK)
		caption.add_theme_stylebox_override("normal", _strip_style())
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		caption.grow_vertical = Control.GROW_DIRECTION_BEGIN
		spot.add_child(caption)
		if not seen:
			var badge := Label.new()
			badge.name = "New"
			badge.text = "New"
			badge.add_theme_font_size_override("font_size", 15)
			badge.add_theme_color_override("font_color", Color(0.15, 0.1, 0.02))
			var gold := StyleBoxFlat.new()
			gold.bg_color = HIGHLIGHT
			gold.set_corner_radius_all(4)
			gold.set_content_margin_all(3)
			badge.add_theme_stylebox_override("normal", gold)
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.position = Vector2(4, 4)
			spot.add_child(badge)
		_place(spot, item.area)
		spot.custom_minimum_size = Vector2(72, 56)
		if item.is_person():
			spot.draw.connect(_draw_person.bind(spot, colour))
		spot.pressed.connect(open_feature.bind(item.id))
		_features.add_child(spot)
		_hotspots[item.id] = spot


func _place(control: Control, area: Rect2) -> void:
	control.anchor_left = area.position.x
	control.anchor_top = area.position.y
	control.anchor_right = area.end.x
	control.anchor_bottom = area.end.y
	control.offset_left = 0
	control.offset_top = 0
	control.offset_right = 0
	control.offset_bottom = 0


## A simple figure behind a person's label: head and shoulders, placeholder only.
func _draw_person(spot: Button, colour: Color) -> void:
	var size := spot.size
	var r := minf(size.x * 0.5, size.y * 0.7) * 0.22
	var head := Vector2(size.x * 0.5, size.y * 0.22 + r)
	var shoulders := Rect2(head.x - r * 2.0, head.y + r * 1.15, r * 4.0, size.y * 0.75 - head.y - r * 1.15)
	spot.draw_rect(shoulders, colour.darkened(0.35))
	spot.draw_circle(Vector2(head.x, shoulders.position.y), r * 2.0, colour.darkened(0.35))
	spot.draw_circle(head, r, Color(0.86, 0.72, 0.6))


func _draw_backdrop() -> void:
	var view := session.current_viewpoint() if session else null
	if view == null:
		return
	var binding := session.content.atlas.art.binding(view.id)
	var area := _backdrop.size
	if binding.image:
		_backdrop.draw_texture_rect(binding.image, Rect2(Vector2.ZERO, area), false)
		return
	var horizon := area.y * (0.62 if binding.style != "outdoor" else 0.55)
	_backdrop.draw_rect(Rect2(0, 0, area.x, horizon), binding.wall)
	_backdrop.draw_rect(Rect2(0, horizon, area.x, area.y - horizon), binding.ground)
	match binding.style:
		"interior":
			# Panelling and a skirting line.
			var dado := horizon - area.y * 0.12
			_backdrop.draw_rect(Rect2(0, dado, area.x, horizon - dado), binding.wall.darkened(0.15))
			_backdrop.draw_line(Vector2(0, horizon), Vector2(area.x, horizon), binding.accent.darkened(0.3), 4)
			for i in 6:
				var x := area.x * (i + 0.5) / 6.0
				_backdrop.draw_line(Vector2(x, dado), Vector2(x, horizon), binding.wall.darkened(0.3), 2)
		"hall":
			# Columns and a high window band.
			_backdrop.draw_rect(Rect2(0, area.y * 0.06, area.x, area.y * 0.1), binding.accent.lightened(0.25))
			for i in 5:
				var x := area.x * (0.1 + 0.2 * i)
				_backdrop.draw_rect(Rect2(x - area.x * 0.018, area.y * 0.16, area.x * 0.036, horizon - area.y * 0.16), binding.wall.darkened(0.2))
			for i in 9:
				var y := horizon + (area.y - horizon) * (i / 9.0)
				_backdrop.draw_line(Vector2(0, y), Vector2(area.x, y), binding.ground.darkened(0.12), 1)
		"outdoor":
			# Sky, a far line of hills and a path.
			_backdrop.draw_rect(Rect2(0, 0, area.x, area.y * 0.35), binding.wall.lightened(0.2))
			var hills := PackedVector2Array([Vector2(0, horizon)])
			for i in 9:
				hills.append(Vector2(area.x * i / 8.0, horizon - area.y * (0.06 + 0.05 * sin(i * 1.7))))
			hills.append(Vector2(area.x, horizon))
			_backdrop.draw_colored_polygon(hills, binding.accent.darkened(0.25))
			_backdrop.draw_colored_polygon(PackedVector2Array([Vector2(area.x * 0.45, horizon), Vector2(area.x * 0.55, horizon),
				Vector2(area.x * 0.75, area.y), Vector2(area.x * 0.25, area.y)]), binding.ground.lightened(0.15))
	_backdrop.draw_string(get_theme_default_font(), Vector2(area.x - 330, area.y - 12), "Placeholder scene: not final art",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.45))


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _backdrop:
		_backdrop.queue_redraw()


func _caption(parent: Control, font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", INK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.border_color = EDGE
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	return style


func _strip_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.05, 0.04, 0.72)
	style.set_content_margin_all(4)
	return style


func _feature_style(colour: Color, lit: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(colour, 0.92)
	style.border_color = HIGHLIGHT if lit else colour.darkened(0.45)
	style.set_border_width_all(4 if lit else 3)
	style.set_corner_radius_all(4)
	style.content_margin_bottom = 8
	style.content_margin_left = 6
	style.content_margin_right = 6
	return style


func _unhandled_key_input(event: InputEvent) -> void:
	# Escape is the feature sheet's (it closes itself); over the scene it does nothing,
	# but it never reaches the office beneath.
	if is_open() and not feature_sheet.is_open() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
