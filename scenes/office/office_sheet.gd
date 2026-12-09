class_name OfficeSheet
extends Control
## A fixed close-up of one part of the office (the bookshelf, the correspondence
## tray, the telephone): a dimmer over the room, a sheet with a title, a scrolling
## body and a way back. Modal like the reader: the dimmer consumes all pointer input,
## so nothing beneath can be activated, and Escape or the return button closes it.
##
## Subclasses fill `body` from the session and emit semantic requests; the office
## decides what they do. A close-up never changes game state itself.
##
## Storage close-ups (Build 012) list what they keep in a stable order, whether each
## thing is in them or lying on the desk; "Take to desk" leaves the player here, so the
## office refills the list in place (`keep_place`) and moves focus on to the next thing
## that can still be taken (`after_take`), with a short note in place of the subtitle.

signal closed

const EDGE_MARGIN := 16
const INK := Color(0.13, 0.1, 0.07)
const MUTED_INK := Color(0.38, 0.28, 0.18)

## Widest the sheet grows on large screens.
var max_sheet_width := 980.0
## Shown in a comparison pane rather than over the office (see set_embedded).
var embedded := false
## Embedded: whether this pane takes the keyboard (the comparison's active pane).
var keys_enabled := true
var body: VBoxContainer
var _frame: MarginContainer
var _title: Label
var _subtitle: Label
var _scroll: ScrollContainer
var _footer: HBoxContainer
var _close_button: Button
## Storage close-ups: the things listed, in order, and the "Take to desk" of each that
## is here to take (not lying on the desk).
var _shown_order: Array[StringName] = []
var _take_buttons: Dictionary[StringName, Button] = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dimmer := ColorRect.new()
	dimmer.name = "Dimmer"
	dimmer.color = Color(0.05, 0.04, 0.03, 0.78)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dimmer)

	_frame = MarginContainer.new()
	_frame.name = "Frame"
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_frame)
	var sheet := PanelContainer.new()
	sheet.name = "Sheet"
	sheet.add_theme_stylebox_override("panel", _sheet_style())
	_frame.add_child(sheet)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	sheet.add_child(layout)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	layout.add_child(header)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 32)
	_title.add_theme_color_override("font_color", INK)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titles.add_child(_title)
	_subtitle = Label.new()
	_subtitle.add_theme_font_size_override("font_size", 19)
	_subtitle.add_theme_color_override("font_color", MUTED_INK)
	_subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titles.add_child(_subtitle)
	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = "Back to the desk"
	_close_button.custom_minimum_size = Vector2(220, 64)
	_close_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_close_button.pressed.connect(close)
	header.add_child(_close_button)
	layout.add_child(HSeparator.new())

	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Always reserve the scrollbar: one that appears and disappears can make wrapped
	# text re-layout endlessly (see the map view's details column).
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_scroll)
	body = VBoxContainer.new()
	body.name = "Body"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	_scroll.add_child(body)

	resized.connect(_update_frame_margins)
	_update_frame_margins()
	hide()


## The sheet's paper. Subclasses may give their close-up its own look.
func _sheet_style() -> StyleBox:
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(0.95, 0.91, 0.82)
	paper.set_border_width_all(3)
	paper.border_color = Color(0.4, 0.28, 0.16)
	paper.set_corner_radius_all(6)
	paper.set_content_margin_all(20)
	paper.shadow_color = Color(0, 0, 0, 0.45)
	paper.shadow_size = 12
	return paper


func is_open() -> bool:
	return visible


## Shows the sheet filling a comparison pane (true) instead of over the office: no
## dimmer, no outer margin and no way back of its own (the pane has its controls).
func set_embedded(on: bool) -> void:
	embedded = on
	(get_node("Dimmer") as CanvasItem).visible = not on
	_close_button.visible = not on
	_update_frame_margins()


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


func close_button() -> Button:
	return _close_button


func title_text() -> String:
	return _title.text


## All text currently shown in the body, for checks of what is displayed.
func displayed_text() -> String:
	var parts: PackedStringArray = []
	_collect_text(body, parts)
	return "\n".join(parts)


## Shows the sheet with a fresh, empty body; the subclass then fills it.
func _present(title: String, subtitle: String) -> void:
	_shown_order.clear()
	_take_buttons.clear()
	_title.text = title
	_subtitle.text = subtitle
	_subtitle.visible = not subtitle.is_empty()
	clear_body()
	show()
	move_to_front()


## Refills the body with `fill` (the subclass's show_… call) without losing the place:
## the list keeps its scroll position.
func keep_place(fill: Callable) -> void:
	var scrolled := _scroll.scroll_vertical
	fill.call()
	_scroll.scroll_vertical = scrolled
	_scroll.set_deferred("scroll_vertical", scrolled)


## After something was taken to the desk from here: says so in place of the subtitle,
## and focuses (hidden) the next "Take to desk" after it in the list, wrapping round, or
## the way back when nothing is left to take.
func after_take(resource_id: StringName, note: String) -> void:
	_subtitle.text = note
	_subtitle.visible = true
	var at := _shown_order.find(resource_id)
	for step in range(1, _shown_order.size() + 1):
		var candidate := _shown_order[(at + step) % _shown_order.size()]
		if _take_buttons.has(candidate):
			_take_buttons[candidate].grab_focus(true)
			return
	_close_button.grab_focus(true)


func subtitle_text() -> String:
	return _subtitle.text if _subtitle.visible else ""


## "Take to desk" of something listed here and here to take (null otherwise).
func take_button(resource_id: StringName) -> Button:
	return _take_buttons.get(resource_id) if is_open() else null


## The things listed, in order (in this storage or lying on the desk).
func shown_resources() -> Array[StringName]:
	return _shown_order.duplicate()


## A row's note that its thing is lying on the desk, where the actions would be: a
## status, not a button (nothing here leads to the desk).
func _on_desk_note(row: Control, width := 220.0) -> Label:
	var where := _label(row, "On the desk", 19, MUTED_INK)
	where.name = "OnDesk"
	where.autowrap_mode = TextServer.AUTOWRAP_OFF
	where.custom_minimum_size = Vector2(width, 0)
	where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	where.size_flags_horizontal = Control.SIZE_SHRINK_END
	where.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return where


func clear_body() -> void:
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()


func _focus_default(control: Control = null) -> void:
	# Hidden focus: keyboard users can act at once; the ring appears when they navigate.
	(control if control and control.visible else _close_button).grab_focus(true)


func _label(parent: Control, text: String, font_size := 21, colour := INK) -> Label:
	var label := Label.new()
	label.text = text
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


func _row(parent: Control = body) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	return row


func _collect_text(node: Node, parts: PackedStringArray) -> void:
	for child in node.get_children():
		if child is Label:
			parts.append((child as Label).text)
		elif child is Button:
			parts.append((child as Button).text)
		_collect_text(child, parts)


func _unhandled_key_input(event: InputEvent) -> void:
	if is_open() and not embedded and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _update_frame_margins() -> void:
	if _frame == null:
		return
	var side := 0 if embedded else maxi(EDGE_MARGIN, int((size.x - max_sheet_width) / 2.0))
	_frame.add_theme_constant_override("margin_left", side)
	_frame.add_theme_constant_override("margin_right", side)
	_frame.add_theme_constant_override("margin_top", 0 if embedded else EDGE_MARGIN)
	_frame.add_theme_constant_override("margin_bottom", 0 if embedded else EDGE_MARGIN)
