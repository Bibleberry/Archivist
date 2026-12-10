class_name TelephoneCallLayer
extends Control
## How a telephone call is presented (Build 019 prototype; docs/telephone.md).
##
## Ringing does not interrupt: the bell sounds, the telephone on the rear wall shakes,
## and a small card at the top of the screen says so in words ("The telephone is
## ringing", with the ring count) and offers Answer or Let it ring. Whatever was open,
## a book, an inspection, the board, stays open and usable underneath; the card covers
## only itself. If nobody answers, the ringing stops after the call's authored rings.
##
## Answering lifts the receiver: the room dims (what was open stays visible behind)
## and the conversation is laid out like a telephone pad beside the instrument. Lines
## arrive one at a time and wait for the player (Continue, Space or Enter; replies by
## button or number key). The other party is named only as their voice sounds until
## the conversation establishes who they are; earlier lines keep the description they
## had when they were heard. "Hang up" is always there; at the closing line it becomes
## "Replace the receiver". After the call, what it left (a note on the pad, a visit
## arranged) is summed up, and "Back to …" returns to exactly what was open, with focus
## where it was.
##
## The layer is drawn above everything in the office and takes keys only while a
## conversation (or its summary) is shown; while ringing it takes only T (answer).
## Ringing time is presentation: it is counted here, only while the call is actually
## ringing, and tests drive it with advance_time().

signal back_to_activity

const PAPER := Color(0.95, 0.92, 0.84)
const INK := Color(0.13, 0.1, 0.07)
const MUTED_INK := Color(0.42, 0.33, 0.24)
const PENCIL := Color(0.3, 0.3, 0.36)
const YOU_INK := Color(0.16, 0.24, 0.4)
const BASE_FONT := 22
const TEXT_SCALES: PackedFloat32Array = [0.85, 1.0, 1.25, 1.5, 1.8]
## Shortest gap between two accepted "continue" requests (a double-press advances once).
const ADVANCE_GUARD_SECONDS := 0.18
const MAX_SHEET := Vector2(940, 600)

static var automatic_default := true
static var reduced_motion_default := false
static var text_scale_default := 1.0

var line: TelephoneLine
## The telephone in the room, shaken while ringing (optional).
var fixture: CandlestickTelephone
## What "Back to …" names: () -> String (e.g. "the book"); optional.
var describe_activity: Callable
var automatic := automatic_default
var reduced_motion := reduced_motion_default
var text_scale := text_scale_default
## Rings heard so far in the current ringing (presentation only).
var rings_heard := 0

var _ring_clock := 0.0
var _ringing_call: StringName = &""
var _ring_player: AudioStreamPlayer
var _effect_player: AudioStreamPlayer
var _banner: PanelContainer
var _banner_title: Label
var _banner_detail: Label
var _answer_button: Button
var _let_ring_button: Button
var _dismiss_button: Button
var _dimmer: ColorRect
var _sheet: PanelContainer
var _who: Label
var _transcript: VBoxContainer
var _scroll: ScrollContainer
var _controls: HFlowContainer
var _continue_button: Button
var _hang_up_button: Button
var _done_button: Button
var _choice_buttons: Array[Button] = []
var _smaller: Button
var _larger: Button
var _illustration: Control
var _summary: Label
var _summary_lines: PackedStringArray = []
var _showing_summary := false
var _return_focus: Control
var _last_advance_msec := -100000
var _notes_before := 0
var _confirmations_before := 0
var _shown_lines := 0
var _missed_text := ""
var _follow_end := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring_player = AudioStreamPlayer.new()
	_ring_player.name = "RingSound"
	_ring_player.stream = TelephoneSounds.ring()
	_ring_player.volume_db = -6.0
	add_child(_ring_player)
	_effect_player = AudioStreamPlayer.new()
	_effect_player.name = "ReceiverSound"
	_effect_player.volume_db = -8.0
	add_child(_effect_player)
	_build_conversation()
	_build_banner()
	resized.connect(_layout)
	_layout()
	_layout.call_deferred()
	_render()


func attach(telephone_line: TelephoneLine) -> void:
	line = telephone_line
	line.state_changed.connect(_render)
	line.call_ended.connect(_on_call_ended)
	if is_node_ready():
		_render()


# --- Queries (also for tests) ---------------------------------------------------------

func is_banner_visible() -> bool:
	return _banner.visible


func is_conversation_open() -> bool:
	return _sheet.visible


func is_summary_shown() -> bool:
	return _showing_summary and _sheet.visible


func banner_text() -> String:
	return _banner_title.text + " " + _banner_detail.text


func answer_button() -> Button:
	return _answer_button


func let_ring_button() -> Button:
	return _let_ring_button


func dismiss_button() -> Button:
	return _dismiss_button


func continue_button() -> Button:
	return _continue_button


func hang_up_button() -> Button:
	return _hang_up_button


func done_button() -> Button:
	return _done_button


func choice_button(index: int) -> Button:
	return _choice_buttons[index] if index >= 0 and index < _choice_buttons.size() else null


func who_text() -> String:
	return _who.text


func summary_text() -> String:
	return _summary.text if _summary.visible else ""


## Lines shown on the pad, oldest first, as "Speaker: text".
func shown_lines() -> PackedStringArray:
	var out: PackedStringArray = []
	for row in _transcript.get_children():
		if row.has_meta("line"):
			out.append(row.get_meta("line"))
	return out


func font_size(base := BASE_FONT) -> int:
	return roundi(base * text_scale)


# --- Time -------------------------------------------------------------------------

func _process(delta: float) -> void:
	if line == null:
		return
	if line.update():
		pass
	if automatic:
		advance_time(minf(delta, 0.25))
	if fixture and not reduced_motion and line.is_ringing():
		fixture.queue_redraw()


## Counts ringing time (only while ringing): a ring sounds at the start of each period;
## after the call's authored rings the line rings out (missed).
func advance_time(seconds: float) -> void:
	if line == null or not line.is_ringing():
		return
	if _ringing_call != line.current:
		_ringing_call = line.current
		_ring_clock = 0.0
		rings_heard = 0
		_ring()
	_ring_clock += seconds
	var call := line.current_call()
	while _ring_clock >= TelephoneSounds.RING_PERIOD and line.is_ringing():
		_ring_clock -= TelephoneSounds.RING_PERIOD
		if rings_heard >= call.rings:
			line.ring_out()
			return
		_ring()


func _ring() -> void:
	rings_heard += 1
	if _ring_player.is_inside_tree():
		_ring_player.play()
	if fixture:
		fixture.ring_phase = rings_heard
	_render_banner()


# --- Actions ------------------------------------------------------------------------

func answer() -> bool:
	if line == null or not line.is_ringing():
		return false
	_return_focus = get_viewport().gui_get_focus_owner()
	_ring_player.stop()
	_click()
	_begin_conversation()
	return line.answer()


## Places an outgoing call (from the directory). The directory stays open beneath.
func place(call_id: StringName) -> bool:
	if line == null or not line.can_place(call_id):
		return false
	_return_focus = get_viewport().gui_get_focus_owner()
	_click()
	_begin_conversation()
	return line.place(call_id) == TelephoneLine.Place.PLACED


func let_ring() -> bool:
	if line == null or not line.is_ringing():
		return false
	_ring_player.stop()
	return line.let_ring()


## Continue: the next line, or at the closing line, replace the receiver. A second
## request within ADVANCE_GUARD_SECONDS (a double click, a held key) is ignored.
func request_continue() -> bool:
	if line == null or not line.in_conversation() or line.is_waiting_for_choice():
		return false
	var now := Time.get_ticks_msec()
	if now - _last_advance_msec < int(ADVANCE_GUARD_SECONDS * 1000.0):
		return false
	_last_advance_msec = now
	if line.at_end():
		return hang_up()
	return line.advance()


func choose(index: int) -> bool:
	if line == null or not line.is_waiting_for_choice():
		return false
	for button in _choice_buttons:
		button.disabled = true
	_last_advance_msec = Time.get_ticks_msec()
	return line.choose(index)


func hang_up() -> bool:
	if line == null or not line.in_conversation():
		return false
	_click()
	return line.hang_up()


## Leaves the summary: back to whatever was open, focus where it was.
func finish() -> bool:
	if not _showing_summary:
		return false
	_showing_summary = false
	_render()
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree() and _return_focus.focus_mode != FOCUS_NONE:
		_return_focus.grab_focus()
	_return_focus = null
	back_to_activity.emit()
	return true


func dismiss_missed() -> void:
	_missed_text = ""
	_render_banner()


func set_text_scale(value: float) -> void:
	text_scale = clampf(value, TEXT_SCALES[0], TEXT_SCALES[TEXT_SCALES.size() - 1])
	_apply_text_scale()


func _step_text_scale(direction: int) -> void:
	var index := 0
	for i in TEXT_SCALES.size():
		if absf(TEXT_SCALES[i] - text_scale) < absf(TEXT_SCALES[index] - text_scale):
			index = i
	set_text_scale(TEXT_SCALES[clampi(index + direction, 0, TEXT_SCALES.size() - 1)])


func _begin_conversation() -> void:
	_showing_summary = false
	_missed_text = ""
	_notes_before = line.notes.size()
	_confirmations_before = line.confirmations.size()
	_shown_lines = 0
	for child in _transcript.get_children():
		child.queue_free()
		_transcript.remove_child(child)


func _click() -> void:
	_effect_player.stream = TelephoneSounds.receiver()
	if _effect_player.is_inside_tree():
		_effect_player.play()


func _on_call_ended(call_id: StringName, outcome: StringName) -> void:
	_ring_player.stop()
	_ringing_call = &""
	rings_heard = 0
	if fixture:
		fixture.ring_phase = 0
		fixture.queue_redraw()
	if outcome == TelephoneLine.OUTCOME_MISSED or outcome == TelephoneLine.OUTCOME_LET_RING:
		var call := line.calls.call_data(call_id)
		_missed_text = (call.missed_note if call and not call.missed_note.is_empty() else "The telephone has stopped ringing.")
		_render_banner()
		return
	_summary_lines = PackedStringArray()
	if outcome == TelephoneLine.OUTCOME_CUT_SHORT:
		_summary_lines.append("You put the receiver down before the call was over.")
	else:
		_summary_lines.append("The call is over.")
	for i in range(_notes_before, line.notes.size()):
		_summary_lines.append("Noted on the telephone pad: " + str(line.notes[i]["text"]))
	for i in range(_confirmations_before, line.confirmations.size()):
		_summary_lines.append(line.confirmations[i])
	_showing_summary = true
	_render()


# --- Input --------------------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	if line == null or not event is InputEventKey:
		return
	var key := event as InputEventKey
	if _sheet.visible:
		# The conversation has the keyboard: nothing beneath reacts (the book does not
		# turn a page, Escape does not close it).
		if key.pressed and not key.echo:
			if _showing_summary:
				if key.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
					finish()
			elif line.is_waiting_for_choice():
				var n := key.keycode - KEY_1
				if n >= 0 and n < _choice_buttons.size():
					choose(n)
			elif key.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				request_continue()
		get_viewport().set_input_as_handled()
	elif line.is_ringing() and key.pressed and not key.echo and key.keycode == KEY_T:
		answer()
		get_viewport().set_input_as_handled()


# --- Rendering ----------------------------------------------------------------------

func _render() -> void:
	if not is_node_ready() or line == null:
		return
	var conversation := line.in_conversation() or _showing_summary
	_dimmer.visible = conversation
	_sheet.visible = conversation
	mouse_filter = Control.MOUSE_FILTER_STOP if conversation else Control.MOUSE_FILTER_IGNORE
	if fixture:
		fixture.receiver_lifted = line.in_conversation()
		fixture.queue_redraw()
	_render_banner()
	if conversation:
		_render_conversation()


func _render_banner() -> void:
	if line == null:
		_banner.visible = false
		return
	var ringing := line.is_ringing()
	_banner.visible = ringing or not _missed_text.is_empty()
	_answer_button.visible = ringing
	_let_ring_button.visible = ringing
	_dismiss_button.visible = not ringing
	if ringing:
		var call := line.current_call()
		_banner_title.text = "The telephone is ringing."
		_banner_detail.text = "Ring %d of %d. [bell ringing]" % [maxi(rings_heard, 1), call.rings] if call else ""
		_banner.accessibility_name = "The telephone is ringing. Answer, or let it ring."
	elif not _missed_text.is_empty():
		_banner_title.text = "The ringing has stopped."
		_banner_detail.text = _missed_text
		_banner.accessibility_name = _banner_title.text + " " + _missed_text


func _render_conversation() -> void:
	var call := line.current_call()
	if _showing_summary:
		_who.text = "The receiver is back on its hook."
	elif call:
		_who.text = header_for(call)
	# New lines (the transcript only grows during one call).
	while _shown_lines < line.transcript.size():
		_add_line(line.transcript[_shown_lines])
		_shown_lines += 1
	var beat := line.current_beat()
	for button in _choice_buttons:
		button.queue_free()
	_choice_buttons.clear()
	_continue_button.visible = false
	_hang_up_button.visible = false
	_done_button.visible = _showing_summary
	_summary.visible = _showing_summary
	if _showing_summary:
		_summary.text = "\n".join(_summary_lines)
		var where: String = describe_activity.call() if describe_activity.is_valid() else ""
		_done_button.text = "Back to %s" % where if not where.is_empty() else "Back"
		_done_button.grab_focus.call_deferred()
	elif beat and beat.has_choices():
		for i in beat.choices.size():
			var button := _make_button("%d. %s" % [i + 1, beat.choices[i].text], "Reply %d: %s" % [i + 1, beat.choices[i].text])
			button.pressed.connect(choose.bind(i))
			_controls.add_child(button)
			_controls.move_child(button, i)
			_choice_buttons.append(button)
		_hang_up_button.visible = true
		_hang_up_button.text = "Hang up"
		_choice_buttons[0].grab_focus.call_deferred()
	elif beat:
		_continue_button.visible = true
		_continue_button.text = "Replace the receiver" if beat.end != &"" else "Continue"
		_continue_button.accessibility_name = "End the call" if beat.end != &"" else "Continue: hear the next line"
		_hang_up_button.visible = beat.end == &""
		_hang_up_button.text = "Hang up"
		_continue_button.grab_focus.call_deferred()
	_apply_text_scale()
	_follow_end = true
	_scroll_to_end.call_deferred()


## The pad's heading. Incoming: who is on the line, as far as it is known. Outgoing:
## the number asked for (the player knows whom they rang, not who will answer), and
## the person once they have said who they are.
func header_for(call: CallData) -> String:
	if call.is_incoming():
		return "On the line: %s" % line.party_label(call.id, line.revealed)
	var party := line.calls.party(call.party_id)
	var rang := party.via if party and not party.via.is_empty() else line.party_label(call.id, true)
	if party and not party.number.is_empty():
		rang += " (%s)" % party.number
	if line.revealed and party and not party.known_from_start:
		return "Calling %s. Speaking: %s" % [rang, line.party_label(call.id, true)]
	return "Calling %s" % rang


func _add_line(entry: Dictionary) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var speaker := Label.new()
	speaker.text = str(entry["speaker"])
	speaker.set_meta("base", 17)
	speaker.add_theme_color_override("font_color", MUTED_INK if not entry.get("you", false) else YOU_INK)
	row.add_child(speaker)
	var text := Label.new()
	text.text = str(entry["text"]) if not entry.get("you", false) else "“%s”" % entry["text"]
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.set_meta("base", BASE_FONT)
	text.add_theme_color_override("font_color", INK if not entry.get("you", false) else YOU_INK)
	if entry.get("you", false):
		row.add_theme_constant_override("separation", 0)
		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 48)
		row.add_child(margin)
		row.remove_child(speaker)
		var inner := VBoxContainer.new()
		margin.add_child(inner)
		inner.add_child(speaker)
		inner.add_child(text)
	else:
		row.add_child(text)
	row.set_meta("line", "%s: %s" % [entry["speaker"], entry["text"]])
	row.accessibility_name = "%s says: %s" % [entry["speaker"], entry["text"]]
	text.accessibility_live = AccessibilityServer.LIVE_POLITE
	_transcript.add_child(row)


## Keeps the newest line in view: the scroll range grows only once the new line has
## been laid out, so the bar's `changed` follows it until the next frame is drawn.
func _scroll_to_end() -> void:
	if is_instance_valid(_scroll) and _follow_end:
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func _apply_text_scale() -> void:
	for node in _transcript.find_children("*", "Label", true, false):
		var label := node as Label
		label.add_theme_font_size_override("font_size", font_size(label.get_meta("base", BASE_FONT)))
	for button: Button in _choice_buttons + [_continue_button, _hang_up_button, _done_button]:
		button.add_theme_font_size_override("font_size", font_size(21))
	_summary.add_theme_font_size_override("font_size", font_size(20))
	_who.add_theme_font_size_override("font_size", font_size(24))
	_banner_title.add_theme_font_size_override("font_size", font_size(22))
	_banner_detail.add_theme_font_size_override("font_size", font_size(18))
	for button: Button in [_answer_button, _let_ring_button, _dismiss_button]:
		button.add_theme_font_size_override("font_size", font_size(20))
	_smaller.disabled = text_scale <= TEXT_SCALES[0] + 0.01
	_larger.disabled = text_scale >= TEXT_SCALES[TEXT_SCALES.size() - 1] - 0.01


## The sheet is centred with at most MAX_SHEET (and a margin all round); the ringing
## card sits at the top centre. Both follow the window (anchors and offsets).
func _layout() -> void:
	if _sheet == null:
		return
	var width := minf(size.x - 32.0, MAX_SHEET.x)
	var height := minf(size.y - 32.0, MAX_SHEET.y)
	_sheet.set_anchors_preset(Control.PRESET_CENTER)
	_sheet.offset_left = -width / 2.0
	_sheet.offset_right = width / 2.0
	_sheet.offset_top = -height / 2.0
	_sheet.offset_bottom = height / 2.0
	_illustration.visible = width >= 760.0
	var banner_width := minf(size.x - 32.0, 480.0)
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -banner_width / 2.0
	_banner.offset_right = banner_width / 2.0
	_banner.offset_top = 16.0
	_banner.offset_bottom = 16.0


# --- Construction -------------------------------------------------------------------

func _build_banner() -> void:
	_banner = PanelContainer.new()
	_banner.name = "RingingCard"
	_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.17, 0.13, 0.1, 0.96)
	style.border_color = Color(0.85, 0.68, 0.3)
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(14)
	_banner.add_theme_stylebox_override("panel", style)
	add_child(_banner)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_banner.add_child(row)
	var bell := RingingBell.new()
	bell.layer = self
	bell.custom_minimum_size = Vector2(56, 56)
	row.add_child(bell)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	_banner_title = Label.new()
	_banner_title.add_theme_color_override("font_color", Color(0.98, 0.9, 0.7))
	_banner_title.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	words.add_child(_banner_title)
	_banner_detail = Label.new()
	_banner_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_detail.add_theme_color_override("font_color", Color(0.9, 0.84, 0.72))
	words.add_child(_banner_detail)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	words.add_child(buttons)
	_answer_button = _make_button("Answer (T)", "Answer the telephone")
	_answer_button.pressed.connect(answer)
	buttons.add_child(_answer_button)
	_let_ring_button = _make_button("Let it ring", "Let the telephone ring without answering")
	_let_ring_button.pressed.connect(let_ring)
	buttons.add_child(_let_ring_button)
	_dismiss_button = _make_button("All right", "Dismiss this notice")
	_dismiss_button.pressed.connect(dismiss_missed)
	buttons.add_child(_dismiss_button)


func _build_conversation() -> void:
	_dimmer = ColorRect.new()
	_dimmer.name = "CallDimmer"
	_dimmer.color = Color(0.04, 0.03, 0.02, 0.62)
	_dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dimmer)
	_sheet = PanelContainer.new()
	_sheet.name = "CallSheet"
	var paper := StyleBoxFlat.new()
	paper.bg_color = PAPER
	paper.border_color = Color(0.36, 0.26, 0.16)
	paper.set_border_width_all(3)
	paper.set_corner_radius_all(6)
	paper.set_content_margin_all(18)
	paper.shadow_color = Color(0, 0, 0, 0.5)
	paper.shadow_size = 14
	_sheet.add_theme_stylebox_override("panel", paper)
	add_child(_sheet)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	_sheet.add_child(columns)
	_illustration = HeldReceiver.new()
	_illustration.custom_minimum_size = Vector2(200, 0)
	columns.add_child(_illustration)
	var pad := VBoxContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("separation", 10)
	columns.add_child(pad)
	var header := HBoxContainer.new()
	pad.add_child(header)
	_who = Label.new()
	_who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_who.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_who.add_theme_color_override("font_color", Color(0.35, 0.22, 0.12))
	_who.accessibility_live = AccessibilityServer.LIVE_POLITE
	header.add_child(_who)
	_smaller = _make_button("A−", "Smaller text")
	_smaller.custom_minimum_size = Vector2(56, 56)
	_smaller.pressed.connect(_step_text_scale.bind(-1))
	header.add_child(_smaller)
	_larger = _make_button("A+", "Larger text")
	_larger.custom_minimum_size = Vector2(56, 56)
	_larger.pressed.connect(_step_text_scale.bind(1))
	header.add_child(_larger)
	pad.add_child(HSeparator.new())
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.get_v_scroll_bar().changed.connect(_scroll_to_end)
	# Scrolling back by hand stops following until the next line arrives.
	_scroll.get_v_scroll_bar().scrolling.connect(func() -> void: _follow_end = false)
	pad.add_child(_scroll)
	_transcript = VBoxContainer.new()
	_transcript.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_transcript.add_theme_constant_override("separation", 12)
	_scroll.add_child(_transcript)
	_summary = Label.new()
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.add_theme_color_override("font_color", PENCIL)
	_summary.accessibility_live = AccessibilityServer.LIVE_POLITE
	pad.add_child(_summary)
	_controls = HFlowContainer.new()
	_controls.add_theme_constant_override("h_separation", 10)
	_controls.add_theme_constant_override("v_separation", 8)
	pad.add_child(_controls)
	_continue_button = _make_button("Continue", "Continue")
	_continue_button.pressed.connect(request_continue)
	_controls.add_child(_continue_button)
	_hang_up_button = _make_button("Hang up", "Hang up: put the receiver down now")
	_hang_up_button.pressed.connect(hang_up)
	_controls.add_child(_hang_up_button)
	_done_button = _make_button("Back", "Back to what you were doing")
	_done_button.pressed.connect(finish)
	_controls.add_child(_done_button)


func _make_button(text: String, accessible: String) -> Button:
	var button := Button.new()
	button.text = text
	button.accessibility_name = accessible
	button.custom_minimum_size = Vector2(120, 56)
	if text.length() > 30:
		# A reply: wraps within the pad's width, one per row.
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.x = 400
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button


## The small bell on the ringing card: still when reduced motion is asked for.
class RingingBell:
	extends Control
	var layer: TelephoneCallLayer

	func _process(_delta: float) -> void:
		if is_visible_in_tree():
			queue_redraw()

	func _draw() -> void:
		var c := size / 2.0
		var swing := 0.0
		if layer and layer.line and layer.line.is_ringing() and not layer.reduced_motion:
			swing = sin(Time.get_ticks_msec() / 1000.0 * TAU * 9.0) * 0.25
		draw_set_transform(c, swing, Vector2.ONE)
		var brass := Color(0.86, 0.68, 0.3)
		draw_circle(Vector2(0, 2), 18.0, brass)
		draw_circle(Vector2(0, 2), 12.0, Color(0.6, 0.45, 0.18))
		draw_rect(Rect2(-3, -22, 6, 8), brass)
		draw_circle(Vector2(0, 14), 4.0, Color(0.3, 0.22, 0.1))
		draw_set_transform(Vector2.ZERO)


## The candlestick telephone held in the conversation: receiver lifted to the ear,
## drawn in the same placeholder style as the room's telephone.
class HeldReceiver:
	extends Control

	func _draw() -> void:
		var black := Color(0.08, 0.08, 0.09)
		var brass := Color(0.75, 0.6, 0.3)
		var w := size.x
		var h := size.y
		var cx := w * 0.42
		var base := h * 0.92
		draw_colored_polygon(PackedVector2Array([Vector2(cx - 60, base), Vector2(cx - 34, base - 26),
			Vector2(cx + 34, base - 26), Vector2(cx + 60, base)]), black)
		draw_rect(Rect2(cx - 6, h * 0.3, 12, base - h * 0.3 - 20), black)
		draw_rect(Rect2(cx - 26, h * 0.24, 52, 22), black)
		draw_circle(Vector2(cx, h * 0.2), 22.0, black)
		draw_circle(Vector2(cx, h * 0.2), 9.0, Color(0.25, 0.25, 0.27))
		# The empty hook, raised.
		draw_line(Vector2(cx + 6, h * 0.42), Vector2(cx + 40, h * 0.36), brass, 4.0)
		# The receiver, held up beside the pad, and its cord.
		var receiver := Vector2(w * 0.78, h * 0.18)
		draw_rect(Rect2(receiver.x - 12, receiver.y, 24, 86), black)
		draw_circle(receiver, 22.0, black)
		draw_circle(receiver, 10.0, Color(0.25, 0.25, 0.27))
		var cord := PackedVector2Array()
		for i in 13:
			var k := i / 12.0
			cord.append(Vector2(lerpf(receiver.x, cx + 8, k) + sin(k * TAU * 3.0) * 6.0, lerpf(receiver.y + 86, h * 0.7, k) + k * (1.0 - k) * 60.0))
		draw_polyline(cord, Color(0.2, 0.18, 0.16), 2.5)
