class_name InspectionView
extends Control
## Close inspection of something visual: one face of an artifact (a photograph, an
## illustration, an object seen from one side), or a book page's illustration.
## Modal like the reader: it covers the office and consumes all pointer input.
##
## The image fills the larger part of the view (InspectionCanvas: tap, drag, wheel,
## pinch, keys). Beside it, a column holds the way back, the faces of an artifact
## ("Front", "Back"...), −, Fit and +, the neutral description, any writing on the
## face (transcribed), where the artifact came from and, while an inquiry is open,
## the control that adds this face to its findings. Looking is never collecting: the
## control only appears, and changes nothing until pressed.
##
## The view presents only what it is given and emits requests; the office records
## faces looked at, frames and findings in the session. It keeps each face's frame
## while open, so switching faces and back returns to the same detail.
##
## "Compare" (`compare_requested`) asks to set the artifact beside another source. It is
## shown only when the office offers it (`set_compare_offered`): comparison is done at
## the working board with what lies on the desk, so opening resets it to not offered. The
## same view runs embedded in a pane of the comparative workspace (`set_embedded`):
## no dimmer, a narrower column, no way back of its own except from a page's
## illustration, no inquiry line, and keys only while its pane is the active one.

signal closed
## The player switched to another face of the artifact.
signal face_selected(view_id: StringName)
## A gesture or command on a face finished: record how it is framed.
signal frame_settled(view_id: StringName, zoom: float, center: Vector2)
## Add this face to the findings of the inquiry research goes to (or remove it).
signal collect_toggled(view_id: StringName)
signal switch_inquiry_requested
## "Compare": set this artifact, at this face, beside another source.
signal compare_requested(artifact_id: StringName, view_id: StringName)

const COLLECT_TEXT := "Add this face to findings"
const COLLECTED_TEXT := "In findings: remove"
const EDGE_MARGIN := 16
const COLUMN_WIDTH := 360.0
## The column in a comparison pane: narrower, so the image keeps most of the pane.
const EMBEDDED_COLUMN_WIDTH := 290.0
## The collect control's label in a comparison pane's narrower column.
const EMBEDDED_COLLECT_TEXT := "Add to findings"
const INK := Color(0.13, 0.1, 0.07)
const MUTED_INK := Color(0.38, 0.28, 0.18)

var _artifact: ArtifactData
var _view_id: StringName
## Picture mode: a page's illustration, with no faces and no findings of its own.
var _picture := false
## Frames of faces looked at while open: view ID -> WorkspaceState.ViewFrame.
var _frames: Dictionary[StringName, WorkspaceState.ViewFrame] = {}

var _canvas: InspectionCanvas
var _title: Label
var _close_button: Button
var _faces_row: HBoxContainer
var _face_buttons: Dictionary[StringName, Button] = {}
var _zoom_out_button: Button
var _fit_button: Button
var _zoom_in_button: Button
var _scroll: ScrollContainer
var _description: Label
var _transcription: Label
var _origin: Label
var _inquiry_row: HBoxContainer
var _inquiry_label: Label
var _switch_button: Button
var _collect_button: Button
var _frame: MarginContainer
var _layout: BoxContainer
var _compare_button: Button
var _compare_offered := false
var _dimmer: ColorRect
## Shown in a comparison pane rather than over the office (see set_embedded).
var embedded := false
## Embedded: whether this pane takes the keyboard (the comparison's active pane).
var keys_enabled := true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_dimmer = ColorRect.new()
	_dimmer.name = "Dimmer"
	_dimmer.color = Color(0.05, 0.04, 0.03, 0.85)
	_dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dimmer)
	_frame = MarginContainer.new()
	_frame.name = "Frame"
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		_frame.add_theme_constant_override("margin_" + side, EDGE_MARGIN)
	add_child(_frame)
	_layout = HBoxContainer.new()
	_layout.name = "Layout"
	_layout.add_theme_constant_override("separation", 12)
	_frame.add_child(_layout)

	_canvas = InspectionCanvas.new()
	_canvas.name = "Canvas"
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.frame_settled.connect(_on_frame_settled)
	# Every change of frame redraws the canvas, so − and + follow a wheel or pinch as it
	# happens, not only when it settles.
	_canvas.draw.connect(_update_zoom_buttons)
	_layout.add_child(_canvas)

	var column_panel := PanelContainer.new()
	column_panel.name = "Column"
	column_panel.custom_minimum_size = Vector2(COLUMN_WIDTH, 0)
	column_panel.add_theme_stylebox_override("panel", _paper())
	_layout.add_child(column_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column_panel.add_child(column)

	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 26)
	_title.add_theme_color_override("font_color", INK)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(_title)
	var way_row := HBoxContainer.new()
	way_row.name = "Ways"
	way_row.add_theme_constant_override("separation", 8)
	column.add_child(way_row)
	_close_button = _button(way_row, "Back to desk", "", 150.0)
	_close_button.name = "CloseButton"
	_close_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_close_button.pressed.connect(close)
	_compare_button = _button(way_row, "Compare", "Compare this face with another source, side by side", 130.0)
	_compare_button.name = "CompareButton"
	_compare_button.tooltip_text = "Set this beside another source"
	_compare_button.pressed.connect(func() -> void:
		if _artifact and not _picture and not embedded and visible and _compare_offered:
			flush_pending_frame()
			compare_requested.emit(_artifact.id, _view_id))

	_faces_row = HBoxContainer.new()
	_faces_row.name = "Faces"
	_faces_row.add_theme_constant_override("separation", 8)
	column.add_child(_faces_row)

	var zoom_row := HBoxContainer.new()
	zoom_row.name = "Zoom"
	zoom_row.add_theme_constant_override("separation", 8)
	column.add_child(zoom_row)
	_zoom_out_button = _button(zoom_row, "−", "Look less closely", 88.0)
	_zoom_out_button.pressed.connect(_canvas.zoom_out)
	_fit_button = _button(zoom_row, "Fit", "Show the whole image", 0.0)
	_fit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fit_button.pressed.connect(_canvas.fit)
	_zoom_in_button = _button(zoom_row, "+", "Look closer", 88.0)
	_zoom_in_button.pressed.connect(_canvas.zoom_in)

	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Always reserve the scrollbar: one that comes and goes can make wrapped text
	# re-layout endlessly.
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	var notes := VBoxContainer.new()
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notes.add_theme_constant_override("separation", 10)
	_scroll.add_child(notes)
	_description = _label(notes, 19, INK)
	_transcription = _label(notes, 19, Color(0.18, 0.24, 0.36))
	_origin = _label(notes, 17, MUTED_INK)

	_inquiry_row = HBoxContainer.new()
	_inquiry_row.name = "InquiryRow"
	_inquiry_row.add_theme_constant_override("separation", 8)
	column.add_child(_inquiry_row)
	_inquiry_label = Label.new()
	_inquiry_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inquiry_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_inquiry_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_inquiry_label.add_theme_font_size_override("font_size", 17)
	_inquiry_label.add_theme_color_override("font_color", Color(0.2, 0.3, 0.24))
	_inquiry_row.add_child(_inquiry_label)
	_switch_button = _button(_inquiry_row, "Switch", "Put research towards another open inquiry", 110.0)
	_switch_button.pressed.connect(func() -> void: switch_inquiry_requested.emit())
	_collect_button = _button(column, COLLECT_TEXT)
	_collect_button.name = "CollectButton"
	_collect_button.toggle_mode = true
	_collect_button.pressed.connect(_on_collect_pressed)

	resized.connect(_update_layout)
	hide()


## Opens an artifact at one of its faces. `frames` are the saved frames of its faces
## (view ID -> WorkspaceState.ViewFrame); faces without one are shown fitted.
func open_artifact(artifact: ArtifactData, view_id: StringName, frames: Dictionary[StringName, WorkspaceState.ViewFrame],
		back_label := "Back to desk", back_to := "the desk") -> void:
	flush_pending_frame()
	_artifact = artifact
	_picture = false
	_frames = frames.duplicate()
	_title.text = artifact.title
	_description.text = artifact.description
	_description.visible = not artifact.description.is_empty()
	_origin.text = artifact.origin
	_origin.visible = not artifact.origin.is_empty()
	_set_back(back_label, back_to, artifact.title)
	for child in _faces_row.get_children():
		_faces_row.remove_child(child)
		child.queue_free()
	_face_buttons.clear()
	for face in artifact.views:
		var button := _button(_faces_row, face.label, "Show the %s of %s" % [face.label.to_lower(), artifact.title], 0.0)
		button.name = "Face_%s" % face.id
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(select_face.bind(face.id))
		_face_buttons[face.id] = button
	_faces_row.visible = artifact.views.size() > 1
	_view_id = &""
	_close_button.visible = not embedded
	_compare_offered = false
	_compare_button.visible = false
	_title.visible = not embedded
	show()
	move_to_front()
	_show_face(view_id if artifact.view(view_id) else artifact.views[0].id)
	_update_layout()
	_focus_first()


## Opens a page's illustration for a closer look. Nothing about it is recorded: the
## page itself is the evidence, collected in the reader.
func open_picture(title: String, caption: String, image_path: String, back_label := "Back to page", back_to := "the page") -> void:
	flush_pending_frame()
	_artifact = null
	_picture = true
	_view_id = &""
	_frames.clear()
	_title.text = title
	_description.text = caption
	_description.visible = not caption.is_empty()
	_transcription.hide()
	_origin.hide()
	_set_back(back_label, back_to, title)
	for child in _faces_row.get_children():
		_faces_row.remove_child(child)
		child.queue_free()
	_face_buttons.clear()
	_faces_row.hide()
	_inquiry_row.hide()
	_collect_button.hide()
	_close_button.show()
	_compare_button.hide()
	_title.show()
	show()
	move_to_front()
	_canvas.show_image(load(image_path) as Texture2D if not image_path.is_empty() else null)
	_update_zoom_buttons()
	_update_layout()
	_focus_first()


## Shows another face of the open artifact, as it was last framed.
func select_face(view_id: StringName) -> void:
	if _artifact == null or _artifact.view(view_id) == null:
		return
	if view_id == _view_id:
		_face_buttons[view_id].set_pressed_no_signal(true)
		return
	_show_face(view_id)
	face_selected.emit(view_id)


func close() -> void:
	if not visible:
		return
	flush_pending_frame()
	_remember_frame()
	hide()
	# Release the large artwork; it is loaded again when next inspected.
	_canvas.show_image(null)
	closed.emit()


func is_open() -> bool:
	return visible


## Shows the view filling a comparison pane (true) instead of over the office: no
## dimmer or outer margin, a narrower column, and no way back of its own except from
## a page's illustration (the pane has its own controls).
func set_embedded(on: bool) -> void:
	embedded = on
	_dimmer.visible = not on
	for side: String in ["left", "right", "top", "bottom"]:
		_frame.add_theme_constant_override("margin_" + side, 0 if on else EDGE_MARGIN)
	_close_button.visible = _picture or not on
	_compare_button.visible = not on and not _picture and _compare_offered
	_inquiry_row.visible = _inquiry_row.visible and not on
	# The pane's bar names the artifact; − and + narrow so "Fit" keeps its word.
	_title.visible = _picture or not on
	for button: Button in [_zoom_out_button, _zoom_in_button]:
		button.custom_minimum_size.x = 80.0 if on else 88.0
	_update_layout()


## Hides the view without `closed`, keeping what a pending gesture did: the office has
## set this artifact beside another source (or replaced it in a pane).
func dismiss() -> void:
	flush_pending_frame()
	if visible:
		_remember_frame()
		hide()
	_canvas.show_image(null)


func compare_button() -> Button:
	return _compare_button


## Offers "Compare" (true) for the artifact now open, or withdraws it.
func set_compare_offered(on: bool) -> void:
	_compare_offered = on and _artifact != null and not _picture
	_compare_button.visible = _compare_offered and not embedded


func _focus_first() -> void:
	if _close_button.visible:
		_close_button.grab_focus(true)
	elif _faces_row.visible and _face_buttons.has(_view_id):
		_face_buttons[_view_id].grab_focus(true)
	else:
		_canvas.grab_focus(true)


## Records now a wheel or trackpad frame still waiting for its pause, against the face
## it was made on. Called before the face changes, the view closes or the game saves on
## its way out; the pause can then never end against another face.
func flush_pending_frame() -> void:
	_canvas.flush_settle()


func is_picture() -> bool:
	return visible and _picture


func artifact_id() -> StringName:
	return _artifact.id if _artifact and visible else &""


func current_view_id() -> StringName:
	return _view_id if visible else &""


func canvas() -> InspectionCanvas:
	return _canvas


func close_button() -> Button:
	return _close_button


func face_button(view_id: StringName) -> Button:
	return _face_buttons.get(view_id)


func zoom_in_button() -> Button:
	return _zoom_in_button


func zoom_out_button() -> Button:
	return _zoom_out_button


func fit_button() -> Button:
	return _fit_button


func collect_button() -> Button:
	return _collect_button


func switch_button() -> Button:
	return _switch_button


## Shows or hides the collect control and its state for the face shown.
func set_collect_state(available: bool, collected: bool) -> void:
	_collect_button.visible = available and not _picture
	_collect_button.set_pressed_no_signal(collected)
	_collect_button.text = COLLECTED_TEXT if collected else (EMBEDDED_COLLECT_TEXT if embedded else COLLECT_TEXT)
	var face := _artifact.view(_view_id) if _artifact else null
	var what := "the %s of %s" % [face.label.to_lower(), _artifact.title] if face else "this face"
	_collect_button.accessibility_name = ("Remove %s from findings" if collected else "Add %s to findings") % what


## Names the inquiry research goes to ("" when none is selected); `also_in` lists
## other inquiries that hold this face.
func set_inquiry_state(title: String, open_count: int, also_in: PackedStringArray = []) -> void:
	_inquiry_row.visible = open_count > 0 and not _picture and not embedded
	var text := ("Findings for: %s" % title) if not title.is_empty() else "No inquiry selected for research"
	if not also_in.is_empty():
		text += " (also in %s)" % ", ".join(also_in)
	_inquiry_label.text = text
	_inquiry_label.tooltip_text = text
	_switch_button.visible = open_count > 1 or (open_count == 1 and title.is_empty())
	_switch_button.text = "Switch" if not title.is_empty() else "Choose"


func inquiry_text() -> String:
	return _inquiry_label.text if _inquiry_row.visible else ""


func is_collect_shown() -> bool:
	return _collect_button.visible


## Everything written in the view, for checks of what is displayed.
func displayed_text() -> String:
	var parts: PackedStringArray = [_title.text]
	for label: Label in [_description, _transcription, _origin, _inquiry_label]:
		if label.visible:
			parts.append(label.text)
	for button: Button in _face_buttons.values():
		parts.append(button.text)
	if _collect_button.visible:
		parts.append(_collect_button.text)
	return "\n".join(parts)


func _show_face(view_id: StringName) -> void:
	flush_pending_frame()
	_remember_frame()
	_view_id = view_id
	var face := _artifact.view(view_id)
	for id: StringName in _face_buttons:
		_face_buttons[id].set_pressed_no_signal(id == view_id)
	_transcription.text = face.transcription
	_transcription.visible = not face.transcription.is_empty()
	var frame: WorkspaceState.ViewFrame = _frames.get(view_id)
	var image := load(face.artwork) as Texture2D if not face.artwork.is_empty() else null
	_canvas.show_image(image, frame.zoom if frame else 1.0, frame.center if frame else Vector2(0.5, 0.5))
	_update_zoom_buttons()
	_canvas.accessibility_name = "%s, %s. Tap to look closer; drag to move it." % [_artifact.title, face.label.to_lower()]


func _remember_frame() -> void:
	if _artifact and _view_id != &"" and _canvas.texture:
		_frames[_view_id] = WorkspaceState.ViewFrame.new(_canvas.zoom, _canvas.center)


func _on_frame_settled() -> void:
	_update_zoom_buttons()
	if _picture or _artifact == null or _view_id == &"":
		return
	_remember_frame()
	frame_settled.emit(_view_id, _canvas.zoom, _canvas.center)


func _update_zoom_buttons() -> void:
	if not is_inside_tree():
		return
	_zoom_in_button.disabled = not _canvas.can_zoom_in()
	_zoom_out_button.disabled = not _canvas.can_zoom_out()
	_fit_button.disabled = _canvas.texture == null


func _on_collect_pressed() -> void:
	# Show the state the owner decides, not the toggle's own guess.
	_collect_button.set_pressed_no_signal(not _collect_button.button_pressed)
	if _artifact and _view_id != &"":
		collect_toggled.emit(_view_id)


func _set_back(back_label: String, back_to: String, title: String) -> void:
	_close_button.text = back_label
	_close_button.tooltip_text = "Stop looking and go back to %s" % back_to
	_close_button.accessibility_name = "Stop looking at %s and go back to %s" % [title, back_to]


## The column takes about a third of the width, within limits; the image the rest.
func _update_layout() -> void:
	if _layout == null:
		return
	var column := _layout.get_node("Column") as Control
	if embedded:
		column.custom_minimum_size.x = clampf(size.x * 0.4, 260.0, EMBEDDED_COLUMN_WIDTH)
	else:
		column.custom_minimum_size.x = minf(COLUMN_WIDTH, maxf(260.0, size.x * 0.34))
	if _canvas.texture or visible:
		_canvas.queue_redraw()
	_update_zoom_buttons.call_deferred()


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_open() or (embedded and not keys_enabled):
		return
	if event.is_action_pressed("ui_cancel"):
		if embedded and not _picture:
			# In a pane, Escape belongs to the comparison (back to both, or close).
			return
		close()
	elif event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_PLUS, KEY_EQUAL, KEY_KP_ADD:
				_canvas.zoom_in()
			KEY_MINUS, KEY_KP_SUBTRACT:
				_canvas.zoom_out()
			KEY_0, KEY_KP_0:
				_canvas.fit()
			_:
				return
	else:
		return
	get_viewport().set_input_as_handled()


func _paper() -> StyleBoxFlat:
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(0.95, 0.91, 0.82)
	paper.set_border_width_all(3)
	paper.border_color = Color(0.4, 0.28, 0.16)
	paper.set_corner_radius_all(6)
	paper.set_content_margin_all(16)
	return paper


func _label(parent: Control, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, accessible := "", width := 220.0) -> Button:
	var button := Button.new()
	button.text = text
	if not accessible.is_empty():
		button.accessibility_name = accessible
	button.custom_minimum_size = Vector2(width, 64)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(button)
	return button
