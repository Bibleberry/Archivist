class_name TelephoneCallView
extends Control
## Restrained period-compatible telephone conversation view (Build 019).
##
## Presents an active or ended telephone call with:
## - Drawn candlestick telephone (receiver lifted off the hook)
## - Caller identity card that reveals name/portrait ONLY once established
## - Player-paced dialogue beats and optional simple response choices
## - Text scaling (A- / A+), audio mute toggle, and keyboard/touch controls.

signal continue_pressed
signal choice_selected(choice_id: StringName)
signal hang_up_pressed
signal text_scale_requested(delta: int)
signal mute_toggled(muted: bool)

const INK := Color(0.13, 0.1, 0.07)
const MUTED_INK := Color(0.4, 0.31, 0.22)
const PAPER := Color(0.95, 0.91, 0.82)
const BORDER := Color(0.36, 0.25, 0.15)

var _frame: MarginContainer
var _left_column: VBoxContainer
var _phone_drawing: Control
var _caller_card: PanelContainer
var _caller_holder: Control
var _caller_name: Label
var _caller_role: Label

var _header_title: Label
var _header_subtitle: Label
var _scale_down_btn: Button
var _scale_up_btn: Button
var _mute_btn: Button
var _hang_up_btn: Button

var _scroll: ScrollContainer
var _transcript_box: VBoxContainer
var _actions_box: VBoxContainer
var _continue_btn: Button
var _choice_buttons: Dictionary[StringName, Button] = {}

var _history_entries: Array[Dictionary] = []
var _last_call_id: StringName = &""
var _last_beat_id: StringName = &""


class ReceiverDrawing:
	extends Control
	func _ready() -> void:
		custom_minimum_size = Vector2(120, 140)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cx := w * 0.48
		var black := Color(0.09, 0.09, 0.1)
		var brass := Color(0.74, 0.58, 0.28)
		# Candlestick base, stem, mouthpiece, and empty hook (receiver lifted).
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx - 24, h - 10), Vector2(cx - 14, h - 22),
			Vector2(cx + 14, h - 22), Vector2(cx + 24, h - 10),
		]), black)
		draw_rect(Rect2(cx - 4, h * 0.24, 8, h * 0.6), black)
		draw_rect(Rect2(cx - 12, h * 0.14, 24, 12), black)
		draw_circle(Vector2(cx, h * 0.12), 9, black)
		# Empty brass receiver hook.
		draw_line(Vector2(cx + 4, h * 0.4), Vector2(cx + 22, h * 0.34), brass, 3.0)
		# Cord leading off to the lifted receiver on the right.
		draw_polyline(PackedVector2Array([
			Vector2(cx + 6, h * 0.72),
			Vector2(cx + 28, h * 0.84),
			Vector2(cx + 44, h * 0.58),
			Vector2(cx + 38, h * 0.28),
		]), Color(0.22, 0.19, 0.16), 2.5)
		# Lifted receiver tilted beside the stand.
		draw_rect(Rect2(cx + 32, h * 0.14, 12, 38), black)
		draw_circle(Vector2(cx + 38, h * 0.14), 8, black)


func _ready() -> void:
	name = "TelephoneCallView"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dimmer := ColorRect.new()
	dimmer.name = "Dimmer"
	dimmer.color = Color(0.04, 0.03, 0.02, 0.84)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dimmer)

	_frame = MarginContainer.new()
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_frame)

	var sheet := PanelContainer.new()
	var paper := StyleBoxFlat.new()
	paper.bg_color = PAPER
	paper.border_color = BORDER
	paper.set_border_width_all(3)
	paper.set_corner_radius_all(6)
	paper.set_content_margin_all(18)
	paper.shadow_color = Color(0, 0, 0, 0.5)
	paper.shadow_size = 14
	sheet.add_theme_stylebox_override("panel", paper)
	_frame.add_child(sheet)

	var root_col := VBoxContainer.new()
	root_col.add_theme_constant_override("separation", 10)
	sheet.add_child(root_col)

	# Header bar.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root_col.add_child(header)

	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)

	_header_title = Label.new()
	_header_title.add_theme_font_size_override("font_size", 28)
	_header_title.add_theme_color_override("font_color", INK)
	_header_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titles.add_child(_header_title)

	_header_subtitle = Label.new()
	_header_subtitle.add_theme_font_size_override("font_size", 17)
	_header_subtitle.add_theme_color_override("font_color", MUTED_INK)
	_header_subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titles.add_child(_header_subtitle)

	_scale_down_btn = Button.new()
	_scale_down_btn.text = "A−"
	_scale_down_btn.accessibility_name = "Decrease conversation text size"
	_scale_down_btn.custom_minimum_size = Vector2(52, 48)
	_scale_down_btn.pressed.connect(text_scale_requested.emit.bind(-1))
	header.add_child(_scale_down_btn)

	_scale_up_btn = Button.new()
	_scale_up_btn.text = "A+"
	_scale_up_btn.accessibility_name = "Increase conversation text size"
	_scale_up_btn.custom_minimum_size = Vector2(52, 48)
	_scale_up_btn.pressed.connect(text_scale_requested.emit.bind(1))
	header.add_child(_scale_up_btn)

	_mute_btn = Button.new()
	_mute_btn.text = "Mute"
	_mute_btn.toggle_mode = true
	_mute_btn.accessibility_name = "Mute telephone audio cues"
	_mute_btn.custom_minimum_size = Vector2(82, 48)
	_mute_btn.toggled.connect(func(on: bool) -> void:
		_mute_btn.text = "Muted" if on else "Mute"
		mute_toggled.emit(on))
	header.add_child(_mute_btn)

	_hang_up_btn = Button.new()
	_hang_up_btn.name = "HangUpButton"
	_hang_up_btn.text = "Hang up"
	_hang_up_btn.accessibility_name = "Hang up the telephone and return"
	_hang_up_btn.custom_minimum_size = Vector2(140, 48)
	_hang_up_btn.pressed.connect(hang_up_pressed.emit)
	header.add_child(_hang_up_btn)

	root_col.add_child(HSeparator.new())

	# Main split: left telephone/caller column + right conversation transcript/actions.
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	root_col.add_child(split)

	_left_column = VBoxContainer.new()
	_left_column.custom_minimum_size = Vector2(200, 0)
	_left_column.add_theme_constant_override("separation", 10)
	split.add_child(_left_column)

	_phone_drawing = ReceiverDrawing.new()
	_left_column.add_child(_phone_drawing)

	_caller_card = PanelContainer.new()
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.9, 0.85, 0.74)
	card_style.border_color = BORDER
	card_style.set_border_width_all(1)
	card_style.set_corner_radius_all(4)
	card_style.set_content_margin_all(10)
	_caller_card.add_theme_stylebox_override("panel", card_style)
	_left_column.add_child(_caller_card)

	var card_col := VBoxContainer.new()
	card_col.add_theme_constant_override("separation", 6)
	_caller_card.add_child(card_col)

	_caller_holder = CenterContainer.new()
	_caller_holder.custom_minimum_size = Vector2(80, 96)
	card_col.add_child(_caller_holder)

	_caller_name = Label.new()
	_caller_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caller_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caller_name.add_theme_font_size_override("font_size", 20)
	_caller_name.add_theme_color_override("font_color", INK)
	card_col.add_child(_caller_name)

	_caller_role = Label.new()
	_caller_role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caller_role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caller_role.add_theme_font_size_override("font_size", 15)
	_caller_role.add_theme_color_override("font_color", MUTED_INK)
	card_col.add_child(_caller_role)

	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 10)
	split.add_child(right_col)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	right_col.add_child(_scroll)

	_transcript_box = VBoxContainer.new()
	_transcript_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_transcript_box.add_theme_constant_override("separation", 10)
	_scroll.add_child(_transcript_box)

	right_col.add_child(HSeparator.new())

	_actions_box = VBoxContainer.new()
	_actions_box.add_theme_constant_override("separation", 8)
	right_col.add_child(_actions_box)

	resized.connect(_update_layout)
	_update_layout()
	hide()


func is_open() -> bool:
	return visible


func clear_history() -> void:
	_history_entries.clear()
	_last_call_id = &""
	_last_beat_id = &""


func render_host(host: TelephoneHost, library: LibraryLoader.Result = null) -> void:
	var call := host.active_call()
	if call == null:
		hide()
		return
	if _last_call_id != call.id:
		_history_entries.clear()
		_last_call_id = call.id
		_last_beat_id = &""

	var dir_label := "Incoming call" if call.direction == TelephoneCallData.DIRECTION_INCOMING else "Outgoing call"
	_header_title.text = dir_label
	_header_subtitle.text = call.title if host.caller_revealed or call.direction == TelephoneCallData.DIRECTION_OUTGOING else "Line connected"
	_mute_btn.set_pressed_no_signal(host.audio_muted)
	_mute_btn.text = "Muted" if host.audio_muted else "Mute"

	_update_caller_card(call, host.caller_revealed, library)

	var scale := host.text_scale_multiplier()
	if host.state == TelephoneHost.STATE_ACTIVE:
		var beat := host.current_beat()
		if beat != null and beat.id != _last_beat_id:
			_last_beat_id = beat.id
			_history_entries.append({
				"speaker": host.current_speaker_attribution(library),
				"text": beat.text,
			})
		_rebuild_transcript(scale, "")
		_rebuild_actions(beat, false)
	elif host.state == TelephoneHost.STATE_ENDED:
		var outcome: Dictionary = host.completed_outcomes.get(call.id, {})
		var note := str(outcome.get("note", call.completion_note))
		_rebuild_transcript(scale, note)
		_rebuild_actions(null, true)
	show()


func _update_caller_card(call: TelephoneCallData, revealed: bool, library: LibraryLoader.Result) -> void:
	for child in _caller_holder.get_children():
		_caller_holder.remove_child(child)
		child.queue_free()
	var person := library.character(call.character_id) if (revealed and library != null and call.character_id != &"") else null
	if person != null:
		var portrait := CharacterPortrait.new(person, Vector2(76, 92))
		_caller_holder.add_child(portrait)
		_caller_name.text = person.name
		_caller_role.text = person.role
		_caller_role.visible = not person.role.is_empty()
	else:
		var mystery := Label.new()
		mystery.text = "?"
		mystery.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mystery.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mystery.custom_minimum_size = Vector2(76, 92)
		mystery.add_theme_font_size_override("font_size", 42)
		mystery.add_theme_color_override("font_color", MUTED_INK)
		_caller_holder.add_child(mystery)
		_caller_name.text = call.unknown_label
		_caller_role.text = "Identity not yet established"
		_caller_role.visible = true


func _rebuild_transcript(scale: float, end_note: String) -> void:
	for child in _transcript_box.get_children():
		_transcript_box.remove_child(child)
		child.queue_free()

	var speaker_size := int(round(17.0 * scale))
	var body_size := int(round(22.0 * scale))
	for i in _history_entries.size():
		var entry := _history_entries[i]
		var is_latest := (i == _history_entries.size() - 1) and end_note.is_empty()
		var card := PanelContainer.new()
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.98, 0.96, 0.91) if is_latest else Color(0.91, 0.87, 0.78)
		box.border_color = BORDER if is_latest else Color(0.75, 0.68, 0.56)
		box.set_border_width_all(1)
		box.set_corner_radius_all(4)
		box.set_content_margin_all(10)
		card.add_theme_stylebox_override("panel", box)

		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		card.add_child(col)

		var sp := str(entry.get("speaker", ""))
		if not sp.is_empty():
			var sp_label := Label.new()
			sp_label.text = sp
			sp_label.add_theme_font_size_override("font_size", speaker_size)
			sp_label.add_theme_color_override("font_color", Color(0.38, 0.22, 0.12) if is_latest else MUTED_INK)
			col.add_child(sp_label)

		var text_label := Label.new()
		text_label.text = str(entry.get("text", ""))
		text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_label.add_theme_font_size_override("font_size", body_size)
		text_label.add_theme_color_override("font_color", INK if is_latest else MUTED_INK)
		col.add_child(text_label)
		_transcript_box.add_child(card)

	if not end_note.is_empty():
		var note_label := Label.new()
		note_label.text = "Call ended — %s" % end_note
		note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note_label.add_theme_font_size_override("font_size", int(round(19.0 * scale)))
		note_label.add_theme_color_override("font_color", Color(0.14, 0.32, 0.19))
		_transcript_box.add_child(note_label)


func _rebuild_actions(beat: TelephoneCallData.CallBeat, ended: bool) -> void:
	for child in _actions_box.get_children():
		_actions_box.remove_child(child)
		child.queue_free()
	_continue_btn = null
	_choice_buttons.clear()

	if ended:
		var done_btn := Button.new()
		done_btn.name = "HangUpAndReturnButton"
		done_btn.text = "Hang up & return"
		done_btn.custom_minimum_size = Vector2(200, 48)
		done_btn.pressed.connect(hang_up_pressed.emit)
		_actions_box.add_child(done_btn)
		_continue_btn = done_btn
		done_btn.grab_focus()
		return

	if beat == null:
		return

	if not beat.choices.is_empty():
		var first_btn: Button = null
		for choice in beat.choices:
			var btn := Button.new()
			btn.text = choice.label
			btn.custom_minimum_size = Vector2(200, 46)
			btn.pressed.connect(choice_selected.emit.bind(choice.id))
			_actions_box.add_child(btn)
			_choice_buttons[choice.id] = btn
			if first_btn == null:
				first_btn = btn
		if first_btn:
			first_btn.grab_focus()
	else:
		_continue_btn = Button.new()
		_continue_btn.name = "ContinueCallButton"
		_continue_btn.text = "Continue"
		_continue_btn.custom_minimum_size = Vector2(180, 48)
		_continue_btn.pressed.connect(continue_pressed.emit)
		_actions_box.add_child(_continue_btn)
		_continue_btn.grab_focus()


func continue_button() -> Button:
	return _continue_btn


func choice_button(choice_id: StringName) -> Button:
	return _choice_buttons.get(choice_id)


func hang_up_button() -> Button:
	return _hang_up_btn


func scale_up_button() -> Button:
	return _scale_up_btn


func caller_name_text() -> String:
	return _caller_name.text


func displayed_transcript() -> String:
	var parts: PackedStringArray = []
	for entry in _history_entries:
		var sp := str(entry.get("speaker", ""))
		if not sp.is_empty():
			parts.append(sp + ": " + str(entry.get("text", "")))
		else:
			parts.append(str(entry.get("text", "")))
	return "\n".join(parts)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		hang_up_pressed.emit()


func _update_layout() -> void:
	var compact := size.x < 900.0 or size.y < 460.0
	var mx := 14 if compact else 48
	var my := 10 if compact else 28
	_frame.add_theme_constant_override("margin_left", mx)
	_frame.add_theme_constant_override("margin_right", mx)
	_frame.add_theme_constant_override("margin_top", my)
	_frame.add_theme_constant_override("margin_bottom", my)
	if _phone_drawing:
		_phone_drawing.visible = size.y >= 420.0
	if _left_column:
		_left_column.custom_minimum_size = Vector2(160 if compact else 210, 0)
