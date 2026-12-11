class_name InterludePlayer
extends Control
## Presents the active sequence of an InterludeState full screen and lets the reader
## move through it at their own pace (Build 018). Presentation only: every move goes
## through the state's contract, so the player can be freed, rebuilt from a save and
## reopened on the same beat.
##
## Input: Next / Back / Skip buttons (mouse or touch); a click or tap on the picture
## turns the page; Right, Space or Enter for next; Left or Backspace for back; Up,
## Down, Page Up, Page Down and the wheel or a dragged finger scroll long text; Escape
## offers Skip where skipping is allowed. Next first scrolls text that has not been
## seen, so nothing is passed over by accident. Nothing advances on a timer.

signal position_changed
## Emitted once, when the state accepted the finish. The host restores `origin`.
signal finished(sequence_id: StringName, origin: Dictionary)

static var reduced_motion_default := false
## Scales every transition; tests set 0.
static var transition_scale := 1.0

const DISSOLVE_SECONDS := 0.45
const FADE_SECONDS := 0.7
const MARGIN := 16.0
const NAV_HEIGHT := 56.0
const READING_WIDTH := 820.0
const PANEL_PADDING := 18.0
const INK := Color(0.93, 0.89, 0.8)
const SOFT_INK := Color(0.78, 0.72, 0.62)
const TONES := {&"night": Color(0.09, 0.085, 0.11), &"day": Color(0.86, 0.8, 0.68)}
const TONE_INK := {&"night": Color(0.93, 0.89, 0.8), &"day": Color(0.16, 0.12, 0.09)}

var state: InterludeState
var reduced_motion := reduced_motion_default
var side_by_side := false

var background: ColorRect
var content: Control
var art: InterludeArt
var text_panel: PanelContainer
var text_scroll: ScrollContainer
var speaker_label: Label
var body_label: RichTextLabel
var caption_label: Label
var nav: HBoxContainer
var back_button: Button
var progress_label: Label
var skip_button: Button
var next_button: Button
var skip_confirm: PanelContainer
var skip_yes: Button
var skip_no: Button
var veil: ColorRect

var _tween: Tween
var _text_column: VBoxContainer
## Frames until a new page's text has been laid out and can be measured.
var _settling := 0
var _text_height := 0.0
var _textures := {}


func _init() -> void:
	name = "InterludePlayer"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if OS.get_cmdline_user_args().has("--reduced-motion"):
		reduced_motion = true
	_build()
	resized.connect(_layout)


## Shows the state's active sequence at its current beat. Returns false (and stays
## hidden) when nothing is active.
func open(interlude_state: InterludeState) -> bool:
	state = interlude_state
	if state == null or not state.is_active():
		hide()
		return false
	show()
	skip_confirm.hide()
	_show_beat(InterludeData.TRANSITION_CUT if reduced_motion else InterludeData.TRANSITION_FADE)
	_focus.call_deferred(next_button)
	return true


func is_transitioning() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()


## True when the current text runs past the bottom of its panel and has not been
## scrolled to the end yet.
func has_unseen_text() -> bool:
	if not text_panel.visible or _settling > 0:
		return false
	# Measured from the text itself, not the scroll bar, which lags a frame behind a
	# page change.
	var hidden := _text_column.get_parent_control().get_combined_minimum_size().y - text_scroll.size.y
	return hidden > 1.0 and text_scroll.scroll_vertical < hidden - 1.0


## Next: finish a running transition; else scroll unseen text; else turn the page or,
## at the last beat, finish.
func request_next() -> void:
	if not _ready_for_input():
		return
	if is_transitioning():
		_complete_transition()
		return
	if has_unseen_text():
		_scroll_text(text_scroll.size.y * 0.85)
		return
	if state.is_at_last_beat():
		_finish(false)
	elif state.advance():
		position_changed.emit()
		_show_beat(state.current_beat().transition)


func request_back() -> void:
	if not _ready_for_input():
		return
	_complete_transition()
	if state.back():
		position_changed.emit()
		_show_beat(InterludeData.TRANSITION_CUT)


## Offers skipping (with a confirmation that says plainly what it means).
func request_skip() -> void:
	if not _ready_for_input() or not state.can_skip():
		return
	skip_confirm.show()
	_focus.call_deferred(skip_no)


func confirm_skip() -> void:
	if not _ready_for_input() or not skip_confirm.visible:
		return
	skip_confirm.hide()
	_finish(true)


func cancel_skip() -> void:
	skip_confirm.hide()
	_focus.call_deferred(next_button)


func _ready_for_input() -> bool:
	return visible and state != null and state.is_active()


func _finish(skipped: bool) -> void:
	var id := state.active
	var origin_snapshot := state.finish(skipped)
	if state.is_active():
		return  # Refused (not at the end, or skipping not allowed): nothing changes.
	_complete_transition()
	hide()
	finished.emit(id, origin_snapshot)


func _show_beat(transition: StringName) -> void:
	var sequence := state.active_sequence()
	var beat := state.current_beat()
	var index := state.position()
	var is_text := beat.layout == InterludeData.LAYOUT_TEXT
	art.visible = not is_text
	if not is_text:
		art.texture = _texture(beat.image_path)
		art.fit = beat.fit
		art.focus = beat.focus
		_set_accessible(art, beat.caption if not beat.caption.is_empty() else "Illustration")
	var tone: StringName = beat.tone if is_text else &"night"
	background.color = TONES[tone] if is_text else InterludeArt.MAT
	var ink: Color = TONE_INK[tone] if is_text else INK
	speaker_label.text = beat.speaker
	speaker_label.visible = not beat.speaker.is_empty()
	speaker_label.add_theme_color_override("font_color", ink.darkened(0.15) if is_text and tone == &"day" else SOFT_INK)
	body_label.text = beat.text
	body_label.visible = not beat.text.is_empty()
	body_label.add_theme_color_override("default_color", ink)
	caption_label.text = beat.caption
	caption_label.visible = not is_text and not beat.caption.is_empty()
	text_panel.visible = not beat.text.is_empty() or not beat.speaker.is_empty() or caption_label.visible
	var panel_style := text_panel.get_theme_stylebox("panel") as StyleBoxFlat
	panel_style.bg_color = Color(TONES[tone], 0.0) if is_text else Color(0.1, 0.09, 0.1, 0.96)
	text_scroll.scroll_vertical = 0
	back_button.visible = sequence.allow_back
	back_button.disabled = not state.can_go_back()
	skip_button.visible = state.can_skip()
	progress_label.text = "%d of %d" % [index + 1, sequence.beat_count()]
	_set_accessible(self, sequence.title)
	_settling = 2
	_layout()
	_update_next_label.call_deferred()
	_play(transition)


func _process(_delta: float) -> void:
	if _settling > 0:
		_settling -= 1
		if _settling == 0:
			_fit_text_panel()
			_update_next_label()


func _texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if not _textures.has(path):
		_textures[path] = load(path) as Texture2D if ResourceLoader.exists(path, "Texture2D") else null
	return _textures[path]


func _update_next_label() -> void:
	if state == null or not state.is_active():
		return
	if has_unseen_text():
		next_button.text = "More ▾"
	elif state.is_at_last_beat():
		next_button.text = state.active_sequence().end_label
	else:
		next_button.text = "Next ▸"


func _play(transition: StringName) -> void:
	_complete_transition()
	var seconds := 0.0
	if not reduced_motion and transition != InterludeData.TRANSITION_CUT:
		seconds = (FADE_SECONDS if transition == InterludeData.TRANSITION_FADE else DISSOLVE_SECONDS) * transition_scale
	if seconds <= 0.0 or not is_inside_tree():
		content.modulate.a = 1.0
		veil.modulate.a = 0.0
		return
	_tween = create_tween()
	if transition == InterludeData.TRANSITION_FADE:
		veil.modulate.a = 1.0
		content.modulate.a = 1.0
		_tween.tween_property(veil, "modulate:a", 0.0, seconds)
	else:
		content.modulate.a = 0.0
		_tween.tween_property(content, "modulate:a", 1.0, seconds)


func _complete_transition() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	if content:
		content.modulate.a = 1.0
		veil.modulate.a = 0.0


func _scroll_text(by: float) -> void:
	text_scroll.scroll_vertical = int(text_scroll.scroll_vertical + by)
	_update_next_label.call_deferred()


func _input(event: InputEvent) -> void:
	if not _ready_for_input():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	if skip_confirm.visible:
		if key.keycode == KEY_ESCAPE:
			cancel_skip()
			get_viewport().set_input_as_handled()
		return
	var focused := get_viewport().gui_get_focus_owner()
	var on_other_button := focused is Button and focused != next_button and is_ancestor_of(focused)
	match key.keycode:
		KEY_RIGHT:
			request_next()
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			if on_other_button:
				return  # Let the focused button (Back, Skip) take its own press.
			request_next()
		KEY_LEFT, KEY_BACKSPACE:
			request_back()
		KEY_ESCAPE:
			request_skip()
		KEY_DOWN:
			_scroll_text(48.0)
		KEY_UP:
			_scroll_text(-48.0)
		KEY_PAGEDOWN:
			_scroll_text(text_scroll.size.y * 0.85)
		KEY_PAGEUP:
			_scroll_text(-text_scroll.size.y * 0.85)
		_:
			return
	get_viewport().set_input_as_handled()


func _on_art_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button and button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
		request_next()
		art.accept_event()


# --- Layout ------------------------------------------------------------------------

func _layout() -> void:
	if state == null or not state.is_active() or size.x <= 0.0:
		return
	var beat := state.current_beat()
	var area := Rect2(MARGIN, MARGIN, size.x - MARGIN * 2.0, size.y - MARGIN * 2.0 - NAV_HEIGHT - 8.0)
	var compact := size.y < 440.0
	body_label.add_theme_font_size_override("normal_font_size", 19 if compact else 23)
	speaker_label.add_theme_font_size_override("font_size", 16 if compact else 19)
	caption_label.add_theme_font_size_override("font_size", 15 if compact else 17)
	content.position = Vector2.ZERO
	content.size = size
	nav.position = Vector2(MARGIN, size.y - MARGIN - NAV_HEIGHT)
	nav.size = Vector2(size.x - MARGIN * 2.0, NAV_HEIGHT)
	veil.size = size
	if beat.layout == InterludeData.LAYOUT_TEXT:
		var width := minf(area.size.x, READING_WIDTH)
		var height := area.size.y if _text_height <= 0.0 else minf(_text_height, area.size.y)
		_place(text_panel, Rect2(area.position.x + (area.size.x - width) / 2.0,
			area.position.y + (area.size.y - height) / 2.0, width, height))
		return
	if not text_panel.visible:
		_place(art, area)
		return
	side_by_side = size.x / maxf(size.y, 1.0) >= 1.9 or compact
	if side_by_side:
		var text_width := clampf(area.size.x * 0.36, 240.0, 520.0)
		_place(art, Rect2(area.position, Vector2(area.size.x - text_width - 12.0, area.size.y)))
		_place(text_panel, Rect2(area.end.x - text_width, area.position.y, text_width, area.size.y))
	else:
		var text_height := clampf(_text_height if _text_height > 0.0 else area.size.y * 0.3, 110.0, area.size.y * 0.45)
		_place(art, Rect2(area.position, Vector2(area.size.x, area.size.y - text_height - 10.0)))
		var width := minf(area.size.x, READING_WIDTH + 120.0)
		_place(text_panel, Rect2(area.position.x + (area.size.x - width) / 2.0, area.end.y - text_height, width, text_height))
	_update_next_label.call_deferred()


## Gives the text panel the height its text needs (within limits), once the text
## has been laid out at the panel's width: beneath a picture, or centred on a text page.
func _fit_text_panel() -> void:
	if state == null or not state.is_active() or not text_panel.visible:
		return
	if side_by_side and state.current_beat().layout == InterludeData.LAYOUT_ILLUSTRATION:
		return
	var needed := _text_column.get_parent_control().get_combined_minimum_size().y + PANEL_PADDING * 2.0 + 2.0
	if absf(needed - _text_height) > 1.0:
		_text_height = needed
		_layout()


func _place(control: Control, rect: Rect2) -> void:
	control.position = rect.position
	control.size = rect.size


# --- Construction ------------------------------------------------------------------

func _build() -> void:
	background = ColorRect.new()
	background.name = "Background"
	background.color = InterludeArt.MAT
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	content = Control.new()
	content.name = "Content"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)

	art = InterludeArt.new()
	art.name = "Art"
	art.mouse_filter = Control.MOUSE_FILTER_STOP
	art.gui_input.connect(_on_art_input)
	content.add_child(art)

	text_panel = PanelContainer.new()
	text_panel.name = "TextPanel"
	var style := StyleBoxFlat.new()
	style.set_content_margin_all(PANEL_PADDING)
	style.set_corner_radius_all(4)
	text_panel.add_theme_stylebox_override("panel", style)
	content.add_child(text_panel)

	text_scroll = ScrollContainer.new()
	text_scroll.name = "TextScroll"
	text_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	text_scroll.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: _update_next_label.call_deferred())
	text_scroll.get_v_scroll_bar().changed.connect(func() -> void: _update_next_label.call_deferred())
	text_panel.add_child(text_scroll)

	var gutter := MarginContainer.new()
	gutter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gutter.add_theme_constant_override("margin_right", 14)  # Room for the scroll bar.
	text_scroll.add_child(gutter)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	gutter.add_child(column)
	_text_column = column

	speaker_label = Label.new()
	speaker_label.name = "Speaker"
	speaker_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	speaker_label.uppercase = true
	column.add_child(speaker_label)

	body_label = RichTextLabel.new()
	body_label.name = "Body"
	body_label.bbcode_enabled = false  # Authored text is shown as written, never as markup.
	body_label.fit_content = true
	body_label.scroll_active = false
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.selection_enabled = false
	body_label.mouse_filter = Control.MOUSE_FILTER_PASS
	body_label.add_theme_constant_override("line_separation", 6)
	body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(body_label)

	caption_label = Label.new()
	caption_label.name = "Caption"
	caption_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption_label.add_theme_color_override("font_color", SOFT_INK)
	column.add_child(caption_label)

	nav = HBoxContainer.new()
	nav.name = "Nav"
	nav.add_theme_constant_override("separation", 12)
	add_child(nav)
	back_button = _nav_button("BackButton", "◂ Back", request_back)
	progress_label = Label.new()
	progress_label.name = "Progress"
	progress_label.add_theme_color_override("font_color", SOFT_INK)
	progress_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	progress_label.custom_minimum_size.y = NAV_HEIGHT
	nav.add_child(progress_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav.add_child(spacer)
	skip_button = _nav_button("SkipButton", "Skip…", request_skip)
	next_button = _nav_button("NextButton", "Next ▸", request_next)
	next_button.custom_minimum_size.x = 170.0

	veil = ColorRect.new()
	veil.name = "Veil"
	veil.color = Color.BLACK
	veil.modulate.a = 0.0
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)

	skip_confirm = PanelContainer.new()
	skip_confirm.name = "SkipConfirm"
	skip_confirm.set_anchors_preset(Control.PRESET_CENTER)
	var confirm_style := StyleBoxFlat.new()
	confirm_style.bg_color = Color(0.13, 0.12, 0.13, 0.98)
	confirm_style.set_border_width_all(2)
	confirm_style.border_color = SOFT_INK
	confirm_style.set_content_margin_all(20.0)
	skip_confirm.add_theme_stylebox_override("panel", confirm_style)
	add_child(skip_confirm)
	var confirm_column := VBoxContainer.new()
	confirm_column.add_theme_constant_override("separation", 14)
	skip_confirm.add_child(confirm_column)
	var question := Label.new()
	question.text = "Skip to the end?\nThis sequence will count as read, with the same outcome as turning every page."
	question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question.custom_minimum_size.x = 360.0
	question.add_theme_color_override("font_color", INK)
	confirm_column.add_child(question)
	var confirm_row := HBoxContainer.new()
	confirm_row.add_theme_constant_override("separation", 12)
	confirm_row.alignment = BoxContainer.ALIGNMENT_END
	confirm_column.add_child(confirm_row)
	skip_no = Button.new()
	skip_no.name = "SkipNo"
	skip_no.text = "Keep reading"
	skip_no.custom_minimum_size = Vector2(150, 48)
	skip_no.pressed.connect(cancel_skip)
	confirm_row.add_child(skip_no)
	skip_yes = Button.new()
	skip_yes.name = "SkipYes"
	skip_yes.text = "Skip to the end"
	skip_yes.custom_minimum_size = Vector2(150, 48)
	skip_yes.pressed.connect(confirm_skip)
	confirm_row.add_child(skip_yes)
	skip_confirm.resized.connect(_centre_confirm)
	resized.connect(_centre_confirm)
	skip_confirm.hide()
	hide()


func _centre_confirm() -> void:
	skip_confirm.size = skip_confirm.get_combined_minimum_size()
	skip_confirm.position = (size - skip_confirm.size) / 2.0


func _nav_button(node_name: String, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = label
	button.custom_minimum_size = Vector2(110, NAV_HEIGHT)
	button.pressed.connect(action)
	nav.add_child(button)
	return button


func _focus(button: Button) -> void:
	if button.is_visible_in_tree():
		button.grab_focus()


func _set_accessible(control: Control, description: String) -> void:
	if "accessibility_name" in control:
		control.set("accessibility_name", description)
