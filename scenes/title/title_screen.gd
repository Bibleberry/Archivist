class_name TitleScreen
extends Control
## The title screen and save selection (Build 017). Menu only: it shows the slots the
## SlotCatalog describes and reports the player's choice with `slot_chosen`; the app
## then opens the office on that slot. Looking at the menu changes no file. Starting
## a new game over a slot that holds anything is always confirmed, and moves the old
## files aside (SaveStore.reset) rather than deleting them.
##
## Pages: the main menu (Continue, New game, Load game, Quit where the platform has
## one), the slot list (in "new" or "load" mode), and a small dialog for naming,
## confirming or reporting. Escape (or Android's back) steps back one level. Every
## action is a plain button (mouse, touch, keyboard focus). After a choice the screen
## is inert, so repeated presses cannot start two games.

## The player chose a slot to play; the catalog already records it as played last.
signal slot_chosen(slot: int)
## The player chose Quit.
signal quit_requested

const THEME := preload("res://scenes/ui/archivist_theme.tres")
const INK := Color("f3e6c8")
const MUTED := Color("c9b994")
const PANEL := Color(0.08, 0.1, 0.09, 0.9)
const MODE_NEW := &"new"
const MODE_LOAD := &"load"
const BUTTON_FONT_SIZE := 22

var catalog: SlotCatalog
var reduced_motion := false
## Whether a Quit button is offered (desktop); set before entering the tree.
var quit_available := true
## A note shown once at the top of the main menu (for example a content problem).
var notice := ""

var infos: Array[SlotCatalog.SlotInfo] = []
var art: TitleArt
var page: StringName = &"main"
var mode: StringName = MODE_LOAD
var continue_button: Button
var continue_detail: Label
var new_button: Button
var load_button: Button
var quit_button: Button
var status_label: Label
var slot_list: VBoxContainer
var slots_heading: Label
var back_button: Button
var dialog: PanelContainer
var dialog_title: Label
var dialog_text: Label
var dialog_field: LineEdit
var dialog_confirm: Button
var dialog_cancel: Button
var _busy := false
var _continue_slot := 0
var _dialog_action: Callable
var _panel: PanelContainer
var _title_label: Label
var _subtitle: Label
var _main_page: VBoxContainer
var _slots_page: VBoxContainer
var _dim: ColorRect
## Labels and their base font sizes, enlarged on small windows (see _layout).
var _sized: Array[Array] = []
var _text_scale := 1.0


func _ready() -> void:
	theme = THEME
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art = TitleArt.new()
	art.name = "TitleArt"
	art.reduced_motion = reduced_motion
	add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_menu()
	_build_dialog()
	resized.connect(_layout)
	refresh()
	_layout()
	_show_page(&"main")


# --- Queries (also used by tests) --------------------------------------------------

func continue_target() -> int:
	return _continue_slot


func is_busy() -> bool:
	return _busy


func row_for(slot: int) -> Control:
	return slot_list.get_node_or_null("Slot%d" % slot) if slot_list else null


## The row's main action button (Open, Begin here or Replace…), or null.
func row_action(slot: int) -> Button:
	var row := row_for(slot)
	return row.find_child("Action", true, false) if row else null


func row_rename(slot: int) -> Button:
	var row := row_for(slot)
	return row.find_child("Rename", true, false) if row else null


func row_detail(slot: int) -> String:
	var row := row_for(slot)
	var label: Label = row.find_child("Detail", true, false) if row else null
	return label.text if label else ""


func info_for(slot: int) -> SlotCatalog.SlotInfo:
	for info in infos:
		if info.slot == slot:
			return info
	return null


# --- Building -----------------------------------------------------------------------

func _build_menu() -> void:
	_panel = PanelContainer.new()
	_panel.name = "MenuPanel"
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.border_color = Color(MUTED, 0.35)
	style.border_width_right = 2
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 20
	style.content_margin_bottom = 16
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_panel.add_child(column)

	_title_label = _label("Archivist", 52, INK)
	_title_label.name = "TitleLabel"
	column.add_child(_title_label)
	_subtitle = _label("A historical research game", 18, MUTED)
	column.add_child(_subtitle)

	_main_page = VBoxContainer.new()
	_main_page.name = "MainPage"
	_main_page.add_theme_constant_override("separation", 8)
	_main_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main_page.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(_main_page)
	continue_button = _button("Continue", "ContinueButton")
	continue_button.pressed.connect(_on_continue)
	_main_page.add_child(continue_button)
	continue_detail = _label("", 15, MUTED)
	continue_detail.name = "ContinueDetail"
	_main_page.add_child(continue_detail)
	new_button = _button("New game", "NewGameButton")
	new_button.pressed.connect(_on_new_game)
	_main_page.add_child(new_button)
	load_button = _button("Load game", "LoadGameButton")
	load_button.pressed.connect(_open_slots.bind(MODE_LOAD))
	_main_page.add_child(load_button)
	quit_button = _button("Quit", "QuitButton")
	quit_button.pressed.connect(func() -> void:
		if not _busy:
			quit_requested.emit())
	_main_page.add_child(quit_button)

	_slots_page = VBoxContainer.new()
	_slots_page.name = "SlotsPage"
	_slots_page.add_theme_constant_override("separation", 8)
	_slots_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_slots_page)
	slots_heading = _label("", 22, INK)
	_slots_page.add_child(slots_heading)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_slots_page.add_child(scroll)
	slot_list = VBoxContainer.new()
	slot_list.name = "SlotList"
	slot_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_list.add_theme_constant_override("separation", 8)
	scroll.add_child(slot_list)
	back_button = _button("Back", "BackButton")
	back_button.pressed.connect(go_back)
	_slots_page.add_child(back_button)

	status_label = _label("", 15, MUTED)
	status_label.name = "Status"
	column.add_child(status_label)


func _build_dialog() -> void:
	_dim = ColorRect.new()
	_dim.name = "DialogDim"
	_dim.color = Color(0, 0, 0, 0.55)
	add_child(_dim)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dialog = PanelContainer.new()
	dialog.name = "Dialog"
	var style := StyleBoxFlat.new()
	style.bg_color = Color("1d2622")
	style.border_color = MUTED
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(22)
	dialog.add_theme_stylebox_override("panel", style)
	_dim.add_child(dialog)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	dialog.add_child(box)
	dialog_title = _label("", 24, INK)
	box.add_child(dialog_title)
	dialog_text = _label("", 17, INK)
	box.add_child(dialog_text)
	dialog_field = LineEdit.new()
	dialog_field.name = "LabelField"
	dialog_field.max_length = SlotCatalog.LABEL_MAX_LENGTH
	dialog_field.custom_minimum_size = Vector2(0, 44)
	dialog_field.text_submitted.connect(func(_t: String) -> void: _on_dialog_confirm())
	box.add_child(dialog_field)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(buttons)
	dialog_cancel = _button("Cancel", "DialogCancel")
	dialog_cancel.custom_minimum_size.x = 120
	dialog_cancel.pressed.connect(close_dialog)
	buttons.add_child(dialog_cancel)
	dialog_confirm = _button("OK", "DialogConfirm")
	dialog_confirm.custom_minimum_size.x = 120
	dialog_confirm.pressed.connect(_on_dialog_confirm)
	buttons.add_child(dialog_confirm)
	_dim.hide()


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	# Wrapped labels need a width before they report a sensible height.
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 160
	label.add_theme_font_size_override("font_size", roundi(font_size * _text_scale))
	label.add_theme_color_override("font_color", color)
	_sized.append([label, font_size])
	return label


func _button(text: String, node_name: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(0, 44)
	button.add_theme_font_size_override("font_size", roundi(BUTTON_FONT_SIZE * _text_scale))
	_sized.append([button, BUTTON_FONT_SIZE])
	return button


func _layout() -> void:
	if _panel == null:
		return
	# The canvas keeps the project's base height (stretch "expand"), so a small window
	# (a phone in landscape, or 800×360) shrinks everything: give the menu more of the
	# width and larger text there.
	var window_height := float(get_window().size.y) if is_inside_tree() else size.y
	var compact := window_height < 480.0
	_text_scale = 1.3 if compact else 1.0
	var width := minf(size.x, size.x * 0.62 if compact else clampf(size.x * 0.5, 360.0, 560.0))
	_panel.position = Vector2.ZERO
	_panel.size = Vector2(width, size.y)
	_sized = _sized.filter(func(pair: Array) -> bool: return is_instance_valid(pair[0]))
	for pair in _sized:
		(pair[0] as Control).add_theme_font_size_override("font_size", roundi(pair[1] * _text_scale))
	_subtitle.visible = not compact or page == &"main"
	var dialog_width := minf(size.x - 32.0, 520.0 * _text_scale)
	dialog.custom_minimum_size = Vector2(dialog_width, 0)
	dialog.reset_size()
	dialog.position = ((size - dialog.size) / 2.0).floor()


# --- State -----------------------------------------------------------------------

## Re-reads every slot (read-only) and updates the menus.
func refresh() -> void:
	infos = catalog.describe_all() if catalog else []
	_continue_slot = SlotCatalog.continue_slot(infos, catalog.last_played() if catalog else 0)
	continue_button.visible = _continue_slot != 0
	continue_detail.visible = _continue_slot != 0
	if _continue_slot != 0:
		var info := info_for(_continue_slot)
		continue_detail.text = "%s — %s" % [info.display_name(), progress_text(info)]
	var any_saved := infos.any(func(info: SlotCatalog.SlotInfo) -> bool: return not info.is_empty())
	load_button.visible = any_saved
	quit_button.visible = quit_available
	status_label.text = notice
	if page == &"slots":
		_fill_slots()


func _show_page(which: StringName) -> void:
	page = which
	_main_page.visible = which == &"main"
	_slots_page.visible = which == &"slots"
	_layout()
	_focus_first()


func _focus_first() -> void:
	if _busy or _dim.visible:
		return
	if page == &"main":
		for button: Button in [continue_button, new_button, load_button, quit_button]:
			if button.visible:
				button.grab_focus.call_deferred()
				return
	else:
		for row in slot_list.get_children():
			var action: Button = row.find_child("Action", true, false)
			if action and not action.disabled:
				action.grab_focus.call_deferred()
				return
		back_button.grab_focus.call_deferred()


func _open_slots(which: StringName) -> void:
	if _busy:
		return
	mode = which
	refresh()
	_fill_slots()
	_show_page(&"slots")


func _fill_slots() -> void:
	slots_heading.text = "Begin a new game" if mode == MODE_NEW else "Load a game"
	for child in slot_list.get_children():
		slot_list.remove_child(child)
		child.queue_free()
	for info in infos:
		slot_list.add_child(_slot_row(info))


func _slot_row(info: SlotCatalog.SlotInfo) -> Control:
	var row := PanelContainer.new()
	row.name = "Slot%d" % info.slot
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.05)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	row.add_theme_stylebox_override("panel", style)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	row.add_child(line)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	var name_label := _label(info.display_name(), 19, INK)
	name_label.name = "Name"
	text.add_child(name_label)
	var detail := _label(slot_text(info), 14, MUTED)
	detail.name = "Detail"
	text.add_child(detail)
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	line.add_child(buttons)
	var action := _button("", "Action")
	action.custom_minimum_size = Vector2(132, 44)
	if mode == MODE_NEW:
		action.text = "Begin here" if info.is_empty() else "Replace…"
		action.pressed.connect(_ask_new_game.bind(info.slot))
	else:
		action.text = "Open"
		action.disabled = info.is_empty()
		action.pressed.connect(choose.bind(info.slot))
	buttons.add_child(action)
	if not info.is_empty():
		var rename := _button("Rename", "Rename")
		rename.custom_minimum_size = Vector2(132, 40)
		rename.pressed.connect(_ask_rename.bind(info.slot))
		buttons.add_child(rename)
	return row


## Non-spoiler progress: the day and the time of day.
static func progress_text(info: SlotCatalog.SlotInfo) -> String:
	if info.day <= 0:
		return ""
	# Build 029 (#81): the weekday and time of day, never an accumulating day number.
	return "%s, %s" % [CalendarText.weekday(info.day), "evening" if info.phase == ProgressState.PHASE_NIGHT else "daytime"]


static func slot_text(info: SlotCatalog.SlotInfo) -> String:
	match info.state:
		SlotCatalog.State.EMPTY:
			return "Empty"
		SlotCatalog.State.READY:
			return "%s · saved %s" % [progress_text(info), time_text(info.saved_unix)]
		SlotCatalog.State.RECOVERABLE:
			return "%s · The latest save could not be read; its backup (saved %s) will be restored." % [
				progress_text(info), time_text(info.saved_unix)]
		SlotCatalog.State.NEWER:
			return "Saved by a newer version of Archivist. It cannot be opened here and is left untouched."
		SlotCatalog.State.OTHER_CONTENT:
			return "Belongs to different archive content. It is left untouched."
		_:
			return "This save cannot be read and has no usable backup. Opening it lets you choose what to do; nothing changes until you do."


static func time_text(unix: int) -> String:
	if unix <= 0:
		return "at an unknown time"
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	var d := Time.get_datetime_dict_from_unix_time(unix + bias * 60)
	const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%d %s %d, %02d:%02d" % [d.day, MONTHS[d.month - 1], d.year, d.hour, d.minute]


# --- Actions -----------------------------------------------------------------------

func _on_continue() -> void:
	if _continue_slot != 0:
		choose(_continue_slot)


func _on_new_game() -> void:
	if _busy:
		return
	refresh()
	# With no saves at all there is nothing to choose between: name it and begin.
	if infos.all(func(info: SlotCatalog.SlotInfo) -> bool: return info.is_empty()) and not infos.is_empty():
		_ask_new_game(infos[0].slot)
	else:
		_open_slots(MODE_NEW)


func _ask_new_game(slot: int) -> void:
	if _busy:
		return
	var info := info_for(slot)
	if info == null:
		return
	if info.is_empty():
		_open_dialog("Begin a new game", "Slot %d. You can give this game a name to recognize it by (optional)." % slot,
			"", "Begin", _begin_new.bind(slot))
	else:
		var what := progress_text(info)
		what = "Its save (%s)" % what if not what.is_empty() else "Its save files"
		_open_dialog("Replace %s?" % info.display_name(),
			"%s will be moved aside in the save folder, not deleted, and a new game begins in this slot. The other slots are not affected." % what,
			"", "Replace and begin", _begin_new.bind(slot))


func _begin_new(slot: int) -> void:
	var label := dialog_field.text
	close_dialog()
	refresh()
	var info := info_for(slot)
	if info == null:
		return
	if not info.is_empty():
		var reset := catalog.clear_for_new_game(slot)
		if not reset.ok:
			refresh()
			show_message("Could not replace the slot",
				"Starting a new game here first moves the old save files aside, and that did not work. Nothing was deleted and no new game was started.\n\n%s" % " ".join(reset.problems))
			return
	catalog.set_label(slot, label)
	choose(slot, true)


func _ask_rename(slot: int) -> void:
	if _busy:
		return
	var info := info_for(slot)
	_open_dialog("Rename %s" % info.display_name(), "A name for this slot, shown only in this menu. Leave it empty for \"Slot %d\"." % slot,
		info.label, "Save name", _rename.bind(slot))


func _rename(slot: int) -> void:
	var error := catalog.set_label(slot, dialog_field.text)
	close_dialog()
	if error != OK:
		status_label.text = "The name could not be saved (%s)." % error_string(error)
	refresh()
	_focus_first()


## Plays a slot. Ignored once a choice has been made (repeated presses, double taps).
## An empty slot is played only as a new game (`new_game`).
func choose(slot: int, new_game := false) -> void:
	if _busy or not SlotCatalog.is_valid_slot(slot):
		return
	var info := info_for(slot)
	if info == null or (info.is_empty() and not new_game):
		return
	_busy = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	for button: Button in [continue_button, new_button, load_button, quit_button, back_button]:
		button.disabled = true
	for row in slot_list.get_children():
		for button in row.find_children("*", "Button", true, false):
			(button as Button).disabled = true
	if catalog.mark_played(slot) != OK:
		push_warning("Could not record the last played slot in %s." % catalog.root)
	slot_chosen.emit(slot)


# --- Dialog and navigation -----------------------------------------------------------

func is_dialog_open() -> bool:
	return _dim.visible


func _open_dialog(title: String, text: String, field: Variant, confirm: String, action: Callable) -> void:
	dialog_title.text = title
	dialog_text.text = text
	dialog_field.visible = field is String
	dialog_field.text = field if field is String else ""
	dialog_field.placeholder_text = "Name (optional)"
	dialog_confirm.text = confirm
	dialog_cancel.visible = true
	_dialog_action = action
	_dim.show()
	_layout()
	(dialog_field if dialog_field.visible else dialog_confirm).grab_focus.call_deferred()


func show_message(title: String, text: String) -> void:
	_open_dialog(title, text, null, "OK", close_dialog)
	dialog_cancel.visible = false


func close_dialog() -> void:
	_dim.hide()
	_dialog_action = Callable()
	_focus_first()


func _on_dialog_confirm() -> void:
	if not _dim.visible or _busy:
		return
	var action := _dialog_action
	_dialog_action = Callable()
	if action.is_valid():
		action.call()


## Escape / back: closes the dialog, then leaves the slot list. Returns true if it did.
func go_back() -> bool:
	if _busy:
		return false
	if _dim.visible:
		close_dialog()
		return true
	if page == &"slots":
		refresh()
		_show_page(&"main")
		return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and go_back():
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not go_back() and page == &"main" and not _busy:
		quit_requested.emit()
