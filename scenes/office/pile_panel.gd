class_name PilePanel
extends Control
## The list of one pile on the working board (Build 014): what lies in it, from the top
## down, each with Open, To the top, Take off (laid beside the pile) and Put away, and
## "Move the whole pile" (then a tap on the desk). The touch, click and keyboard
## alternative to pressing a thing's edge in a pile or dragging it out. It shows the
## desk record and asks the office to act; it changes nothing itself.
##
## A dimmer over the board takes every press while it is open; Escape or "Done" closes
## it, back to the board as it was.

signal open_requested(resource_id: StringName)
signal raise_requested(resource_id: StringName)
signal take_off_requested(resource_id: StringName)
signal put_away_requested(resource_id: StringName)
signal move_pile_requested(resource_id: StringName)
signal closed

const INK := Color(0.13, 0.1, 0.07)
const MUTED_INK := Color(0.38, 0.28, 0.18)

var _sheet: PanelContainer
var _title: Label
var _rows: VBoxContainer
var _done: Button
var _move: Button
var _members: Array[StringName] = []
var _buttons: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dimmer := ColorRect.new()
	dimmer.color = Color(0, 0, 0, 0.45)
	dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dimmer)
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet = PanelContainer.new()
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(0.93, 0.9, 0.82)
	paper.set_border_width_all(6)
	paper.border_color = Color(0.3, 0.2, 0.12)
	paper.set_corner_radius_all(6)
	paper.set_content_margin_all(18)
	_sheet.add_theme_stylebox_override("panel", paper)
	add_child(_sheet)
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_sheet.add_child(column)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 26)
	_title.add_theme_color_override("font_color", INK)
	column.add_child(_title)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 8)
	column.add_child(_rows)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	foot.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(foot)
	_move = _button(foot, "Move the whole pile", 260.0)
	_move.pressed.connect(func() -> void: move_pile_requested.emit(_members.back()))
	_done = _button(foot, "Done", 140.0)
	_done.pressed.connect(close)
	hide()


func is_open() -> bool:
	return visible


## Shows the pile `members` (base first, as the session lists it), top first.
func show_pile(session: GameSession, members: Array[StringName], title_of: Callable) -> void:
	_members = members.duplicate()
	_buttons.clear()
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_title.text = "A pile of %d, from the top down" % members.size()
	var first: Control = null
	for i in range(members.size() - 1, -1, -1):
		var resource_id := members[i]
		var title: String = title_of.call(resource_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_rows.add_child(row)
		var name_label := Label.new()
		name_label.text = ("Unread: " if session.is_unread(resource_id) else "") + title
		name_label.custom_minimum_size = Vector2(300, 0)
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.add_theme_font_size_override("font_size", 20)
		name_label.add_theme_color_override("font_color", INK if i == members.size() - 1 else MUTED_INK)
		name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(name_label)
		var open := _button(row, "Open", 110.0, "Open %s" % title)
		open.pressed.connect(open_requested.emit.bind(resource_id))
		var raise := _button(row, "To the top", 150.0, "Put %s on top of the pile" % title)
		raise.disabled = i == members.size() - 1 or not session.can_raise(resource_id)
		raise.pressed.connect(raise_requested.emit.bind(resource_id))
		var off := _button(row, "Take off", 140.0, "Take %s off the pile, beside it" % title)
		off.pressed.connect(take_off_requested.emit.bind(resource_id))
		var away := _button(row, "Put away", 140.0, "Put %s away" % title)
		away.pressed.connect(put_away_requested.emit.bind(resource_id))
		_buttons[resource_id] = {"open": open, "raise": raise, "off": off, "away": away}
		if first == null:
			first = open
	show()
	move_to_front()
	_sheet.reset_size()
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	(first if first else _done).grab_focus(true)


## The members shown, base first.
func members() -> Array[StringName]:
	return _members.duplicate()


## One of a member's buttons: "open", "raise", "off" or "away" (null if not shown).
func button(resource_id: StringName, which: String) -> Button:
	return _buttons.get(resource_id, {}).get(which) if is_open() else null


func move_button() -> Button:
	return _move if is_open() else null


func done_button() -> Button:
	return _done if is_open() else null


## Closes the list; `announce` false when the office goes straight on to something else.
func close(announce := true) -> void:
	if not visible:
		return
	hide()
	if announce:
		closed.emit()


func _button(parent: Control, text: String, width: float, accessible := "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 56)
	if not accessible.is_empty():
		b.accessibility_name = accessible
	parent.add_child(b)
	return b


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
