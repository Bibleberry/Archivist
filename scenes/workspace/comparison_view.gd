class_name ComparisonView
extends Control
## The comparative workspace: two sources side by side, each in a pane of its own,
## both visible and usable at once. Modal like the other views: it covers the office
## and consumes all pointer input, so nothing beneath can be activated.
##
## Each pane shows one source through the office's own production views, embedded
## (`set_embedded`): a book or letter in a BookReader, the Bible in a ScriptureReader,
## a photograph or object in an InspectionView, a map in a MapView. So a pane turns
## pages, moves by chapter and verse, scrolls, zooms and pans, turns an object over and
## inspects places exactly as the view does alone, with the same touch, mouse and key
## handling, and its own collect control. A page's illustration is looked at closely
## inside its pane ("Look closely", then "Back to page"), the other pane staying in view.
##
## Above both panes one bar names the inquiry findings go to, with "Switch inquiry", and
## the way back. Each pane has its own bar: which side it is, what it shows, "Change"
## (choose another source for that pane only; the chooser lists what the office
## offers, which is what lies on the desk, with a quiet note when that is nothing or
## only one thing) and "Enlarge" (that pane takes the whole width; "Back to both" returns,
## the other pane exactly as it was).
##
## The pane last pressed or focused is the active one: it takes the keyboard (Page Up
## and Page Down, + and −, arrows) and is outlined; Tab moves through both panes, and
## F6 makes the other pane active. Escape closes a pane's picker or selection or
## enlarged picture first (in the pane), then "Back to both", a chooser opened by
## "Change", and last the comparison itself.
##
## Like the other views it presents and requests only: every pane action is emitted
## with the pane's index (0 left, 1 right), and the office records it in the session.

signal closed
## "Change" on a pane: the office answers with `show_chooser`.
signal change_requested(pane: int)
## A source was chosen in a pane's chooser.
signal source_chosen(pane: int, resource_id: StringName)
signal switch_inquiry_requested
## The pane's book turned to a page.
signal page_changed(pane: int, page_id: StringName)
## The pane's Bible moved to another chapter (`verse_id` at the top).
signal verse_changed(pane: int, verse_id: StringName)
## The pane's Bible selection changed.
signal selection_changed(pane: int)
signal face_selected(pane: int, view_id: StringName)
signal frame_settled(pane: int, view_id: StringName, zoom: float, center: Vector2)
signal pin_selected(pane: int, pin_id: StringName)
## The pane's collect control: a page, a passage or a face.
signal collect_toggled(pane: int, evidence_id: StringName)
signal location_chosen(pane: int, map_id: StringName, pin_id: StringName)
signal location_cleared(pane: int, map_id: StringName)

const BOOK_READER_SCENE := preload("res://scenes/workspace/book_reader.tscn")
const MAP_VIEW_SCENE := preload("res://scenes/workspace/map_view.tscn")
const SCRIPTURE_READER_SCRIPT := preload("res://scenes/workspace/scripture_reader.gd")
const INSPECTION_VIEW_SCRIPT := preload("res://scenes/workspace/inspection_view.gd")
const SIDES: PackedStringArray = ["Left", "Right"]
const EDGE_MARGIN := 8
const INK := Color(0.13, 0.1, 0.07)
const MUTED_INK := Color(0.38, 0.28, 0.18)
const ACTIVE_EDGE := Color(0.86, 0.64, 0.2)
const IDLE_EDGE := Color(0.33, 0.25, 0.17)
## Kinds a pane can show (WorkspaceState view kinds), plus the chooser.
const SHOWING_NONE := &""
const SHOWING_CHOOSER := &"chooser"
## The chooser's note when it has nothing, or one thing, to offer.
const EMPTY_DESK_NOTE := "Nothing on your desk can be compared yet. Take books, letters, photographs or objects to your desk, and they will be listed here."
const ONE_SOURCE_NOTE := "Only one thing on your desk can be compared. Take another to your desk to set beside it."


## One side of the comparison: a bar (side, title, Change, Enlarge) over the source.
class Pane:
	extends PanelContainer

	var index := 0
	var side_label: Label
	var title_label: Label
	var change_button: Button
	var enlarge_button: Button
	var holder: Control
	var book_reader: BookReader
	var scripture: ScriptureReader
	var inspection: InspectionView
	var map_view: MapView
	var chooser: ScrollContainer
	var chooser_list: VBoxContainer
	var chooser_buttons: Dictionary[StringName, Button] = {}
	var keep_button: Button
	var note_label: Label
	## What the pane shows: WorkspaceState.VIEW_BOOK / VIEW_ARTIFACT / VIEW_MAP, the
	## chooser, or nothing yet; and which source (the chooser may cover one).
	var showing: StringName = &""
	var source_kind: StringName = &""
	var resource_id: StringName = &""
	var scripture_shown := false
	## A page's illustration is enlarged in this pane, over its book.
	var picture := false


var _panes: Array[Pane] = []
var _active := 0
var _enlarged := -1
var _bar_label: Label
var _switch_button: Button
var _close_button: Button
var _layout: HBoxContainer
var _styles: Dictionary[bool, StyleBoxFlat] = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dimmer := ColorRect.new()
	dimmer.name = "Dimmer"
	dimmer.color = Color(0.05, 0.04, 0.03, 0.95)
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dimmer)
	var frame := MarginContainer.new()
	frame.name = "Frame"
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, EDGE_MARGIN)
	add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", EDGE_MARGIN)
	frame.add_child(column)

	var bar_panel := PanelContainer.new()
	bar_panel.name = "Bar"
	bar_panel.add_theme_stylebox_override("panel", _paper(10, IDLE_EDGE))
	column.add_child(bar_panel)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	bar_panel.add_child(bar)
	_bar_label = Label.new()
	_bar_label.name = "Findings"
	_bar_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bar_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_bar_label.add_theme_font_size_override("font_size", 20)
	_bar_label.add_theme_color_override("font_color", Color(0.2, 0.3, 0.24))
	bar.add_child(_bar_label)
	_switch_button = _button(bar, "Switch inquiry", "Put research towards another open inquiry", 190.0)
	_switch_button.name = "SwitchInquiry"
	_switch_button.pressed.connect(func() -> void: switch_inquiry_requested.emit())
	_close_button = _button(bar, "Close comparison", "", 220.0)
	_close_button.name = "CloseButton"
	_close_button.pressed.connect(close)

	_layout = HBoxContainer.new()
	_layout.name = "Panes"
	_layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_layout.add_theme_constant_override("separation", EDGE_MARGIN)
	column.add_child(_layout)
	for index in WorkspaceState.COMPARE_PANES:
		_panes.append(_make_pane(index))
	_set_active(0)
	get_viewport().gui_focus_changed.connect(_on_focus_changed)
	hide()


func _make_pane(index: int) -> Pane:
	var pane := Pane.new()
	pane.index = index
	pane.name = "Pane%s" % SIDES[index]
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pane.size_flags_stretch_ratio = 1.0
	_layout.add_child(pane)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	pane.add_child(stack)
	var bar := HBoxContainer.new()
	bar.name = "PaneBar"
	bar.add_theme_constant_override("separation", 8)
	stack.add_child(bar)
	pane.side_label = Label.new()
	pane.side_label.name = "Side"
	pane.side_label.text = SIDES[index]
	pane.side_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pane.side_label.add_theme_font_size_override("font_size", 18)
	pane.side_label.add_theme_color_override("font_color", Color(0.98, 0.94, 0.84))
	var chip := StyleBoxFlat.new()
	chip.bg_color = Color(0.36, 0.25, 0.14)
	chip.set_corner_radius_all(4)
	chip.set_content_margin_all(6)
	pane.side_label.add_theme_stylebox_override("normal", chip)
	bar.add_child(pane.side_label)
	pane.title_label = Label.new()
	pane.title_label.name = "Title"
	pane.title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pane.title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pane.title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	pane.title_label.add_theme_font_size_override("font_size", 20)
	pane.title_label.add_theme_color_override("font_color", Color(0.98, 0.94, 0.84))
	bar.add_child(pane.title_label)
	pane.change_button = _button(bar, "Change", "Choose another source for the %s pane" % SIDES[index].to_lower(), 120.0)
	pane.change_button.name = "Change"
	pane.change_button.pressed.connect(func() -> void:
		_set_active(index)
		change_requested.emit(index))
	pane.enlarge_button = _button(bar, "Enlarge", "", 150.0)
	pane.enlarge_button.name = "Enlarge"
	pane.enlarge_button.pressed.connect(func() -> void:
		if _enlarged == index:
			show_both()
		else:
			enlarge(index))
	pane.holder = Control.new()
	pane.holder.name = "Holder"
	pane.holder.clip_contents = true
	pane.holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(pane.holder)
	_update_enlarge_button(pane)
	return pane


# --- Opening and closing ---------------------------------------------------------------

## Shows the comparison. `back_to` names where closing it leads ("the desk", "the Bible"…).
func open(back_to := "the desk") -> void:
	_close_button.tooltip_text = "Close the comparison and go back to %s" % back_to
	_close_button.accessibility_name = "Close the comparison and go back to %s" % back_to
	show_both()
	show()
	move_to_front()


## Closes the comparison: what a pending gesture did is kept first, against its pane.
func close() -> void:
	if not visible:
		return
	flush_pending_frames()
	hide()
	for pane in _panes:
		if pane.inspection and pane.inspection.visible:
			pane.inspection.dismiss()
	closed.emit()


func is_open() -> bool:
	return visible


## Records now any pane's wheel or trackpad frame still waiting for its pause, against
## the face it was made on (before a pane changes, the comparison closes or the game
## saves on its way out).
func flush_pending_frames() -> void:
	for pane in _panes:
		flush_pane(pane.index)


func flush_pane(index: int) -> void:
	var pane := _pane(index)
	if pane and pane.inspection:
		pane.inspection.flush_pending_frame()


# --- What the panes show -------------------------------------------------------------

## Shows a book, letter or the Bible in a pane: a page ID, or for the Bible a verse.
func show_book(index: int, book: BookData, at: StringName) -> void:
	var pane := _pane(index)
	_clear(pane)
	pane.source_kind = WorkspaceState.VIEW_BOOK
	pane.resource_id = book.id
	pane.showing = WorkspaceState.VIEW_BOOK
	pane.scripture_shown = book.is_scripture()
	if book.is_scripture():
		_scripture(pane).open_volume(book, at)
		pane.title_label.text = "The Holy Bible"
	else:
		_book_reader(pane).open_book(book, at)
		pane.title_label.text = book.title
	_after_show(pane)


## Shows an artifact in a pane at a face, framed as this pane last framed its faces.
func show_artifact(index: int, artifact: ArtifactData, view_id: StringName, frames: Dictionary[StringName, WorkspaceState.ViewFrame]) -> void:
	var pane := _pane(index)
	_clear(pane)
	pane.source_kind = WorkspaceState.VIEW_ARTIFACT
	pane.resource_id = artifact.id
	pane.showing = WorkspaceState.VIEW_ARTIFACT
	_inspection(pane).open_artifact(artifact, view_id, frames)
	pane.title_label.text = artifact.title
	_after_show(pane)


## Shows a map in a pane, with `pin_id` inspected (&"" for none).
func show_map(index: int, map: MapData, artwork: Texture2D, pin_id: StringName) -> void:
	var pane := _pane(index)
	_clear(pane)
	pane.source_kind = WorkspaceState.VIEW_MAP
	pane.resource_id = map.id
	pane.showing = WorkspaceState.VIEW_MAP
	_map_view(pane).open_map(map, artwork, pin_id)
	pane.title_label.text = map.title
	_after_show(pane)


## Offers the sources the player can choose for a pane: `entries` are {id, title,
## group} in order (the office lists only what lies on the desk). With none, or only
## one, a quiet note says so. `keep` adds a way back to what the pane showed, which
## stays exactly as it was underneath.
func show_chooser(index: int, entries: Array[Dictionary], keep := false) -> void:
	var pane := _pane(index)
	flush_pane(index)
	_hide_views(pane, true)
	pane.showing = SHOWING_CHOOSER
	if not keep:
		pane.source_kind = SHOWING_NONE
		pane.resource_id = &""
	var list := _chooser(pane)
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	pane.chooser_buttons.clear()
	var heading := Label.new()
	heading.text = "Choose a source for the %s pane" % SIDES[index].to_lower()
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_theme_font_size_override("font_size", 21)
	heading.add_theme_color_override("font_color", INK)
	list.add_child(heading)
	pane.note_label = null
	if entries.size() < 2:
		pane.note_label = Label.new()
		pane.note_label.name = "Note"
		pane.note_label.text = EMPTY_DESK_NOTE if entries.is_empty() else ONE_SOURCE_NOTE
		pane.note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pane.note_label.add_theme_font_size_override("font_size", 18)
		pane.note_label.add_theme_color_override("font_color", MUTED_INK)
		list.add_child(pane.note_label)
	pane.keep_button = null
	if keep:
		pane.keep_button = _button(list, "Keep %s" % pane.title_label.text, "Keep %s in this pane" % pane.title_label.text, 0.0)
		pane.keep_button.name = "Keep"
		pane.keep_button.pressed.connect(cancel_chooser.bind(index))
	var group := ""
	for entry in entries:
		if entry["group"] != group:
			group = entry["group"]
			var label := Label.new()
			label.text = group
			label.add_theme_font_size_override("font_size", 18)
			label.add_theme_color_override("font_color", MUTED_INK)
			list.add_child(label)
		var id: StringName = entry["id"]
		var button := _button(list, entry["title"], "Show %s in the %s pane" % [entry["title"], SIDES[index].to_lower()], 0.0)
		button.name = "Choose_%s" % id
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(func() -> void: source_chosen.emit(index, id))
		pane.chooser_buttons[id] = button
	if not keep:
		pane.title_label.text = "Choose a source"
	pane.chooser.show()
	pane.chooser.scroll_vertical = 0
	_update_enlarge_button(pane)
	if visible and pane.keep_button:
		pane.keep_button.grab_focus(true)
	elif visible and not pane.chooser_buttons.is_empty():
		pane.chooser_buttons.values()[0].grab_focus(true)
	# Start at the heading, whatever focus scrolled to.
	pane.chooser.set_deferred("scroll_vertical", 0)


## Back from the chooser to what the pane showed, unchanged.
func cancel_chooser(index: int) -> void:
	var pane := _pane(index)
	if pane.showing != SHOWING_CHOOSER or pane.source_kind == SHOWING_NONE:
		return
	pane.chooser.hide()
	pane.showing = pane.source_kind
	match pane.source_kind:
		WorkspaceState.VIEW_BOOK:
			(pane.scripture if pane.scripture_shown else pane.book_reader).show()
		WorkspaceState.VIEW_ARTIFACT:
			pane.inspection.show()
		WorkspaceState.VIEW_MAP:
			pane.map_view.show()
	_update_enlarge_button(pane)
	pane.change_button.grab_focus(true)


## What a pane shows: WorkspaceState.VIEW_BOOK, VIEW_ARTIFACT, VIEW_MAP, SHOWING_CHOOSER
## or SHOWING_NONE.
func showing(index: int) -> StringName:
	var pane := _pane(index)
	return pane.showing if pane else SHOWING_NONE


## The source the pane holds (also while its chooser covers it), or &"".
func resource_in(index: int) -> StringName:
	var pane := _pane(index)
	return pane.resource_id if pane else &""


## Whether a pane shows the Bible (rather than a book of pages).
func is_scripture(index: int) -> bool:
	var pane := _pane(index)
	return pane != null and pane.showing == WorkspaceState.VIEW_BOOK and pane.scripture_shown


## Whether a page's illustration is enlarged in this pane.
func is_picture(index: int) -> bool:
	var pane := _pane(index)
	return pane != null and pane.picture


# --- The shared bar ----------------------------------------------------------------------

## Names the inquiry findings from either pane go to (`title` "" for none selected), out
## of `open_count` open inquiries.
func set_inquiry(title: String, open_count: int) -> void:
	if open_count == 0:
		_bar_label.text = "No inquiry is open: reading only, nothing is collected"
	elif title.is_empty():
		_bar_label.text = "No inquiry selected for research"
	else:
		_bar_label.text = "Findings from either side go to: %s" % title
	_bar_label.tooltip_text = _bar_label.text
	_switch_button.visible = open_count > 1 or (open_count == 1 and title.is_empty())
	_switch_button.text = "Switch inquiry" if not title.is_empty() else "Choose inquiry"


func inquiry_text() -> String:
	return _bar_label.text


# --- Enlarging -----------------------------------------------------------------------------

## One pane takes the whole width, to read or look at small detail; the other stays as
## it is, hidden, until "Back to both".
func enlarge(index: int) -> void:
	if _pane(index) == null:
		return
	_enlarged = index
	for pane in _panes:
		pane.visible = pane.index == index
		_update_enlarge_button(pane)
	_set_active(index)
	_pane(index).enlarge_button.grab_focus(true)


func show_both() -> void:
	var was := _enlarged
	_enlarged = -1
	for pane in _panes:
		pane.show()
		_update_enlarge_button(pane)
	if was >= 0 and visible:
		_pane(was).enlarge_button.grab_focus(true)


## Makes a pane the active one and puts the keyboard focus on its bar.
func focus_pane(index: int) -> void:
	var pane := _pane(index)
	if pane == null:
		return
	_set_active(index)
	if visible and pane.is_visible_in_tree():
		pane.change_button.grab_focus(true)


## The enlarged pane, or -1 when both are shown.
func enlarged_pane() -> int:
	return _enlarged


func active_pane() -> int:
	return _active


func _update_enlarge_button(pane: Pane) -> void:
	var enlarged := _enlarged == pane.index
	pane.enlarge_button.text = "Back to both" if enlarged else "Enlarge"
	pane.enlarge_button.accessibility_name = "Show both sources again" if enlarged \
		else "Enlarge the %s pane to the whole width" % SIDES[pane.index].to_lower()
	pane.enlarge_button.disabled = pane.showing == SHOWING_CHOOSER and not enlarged


# --- Access for the office and tests -----------------------------------------------------

func pane_control(index: int) -> Control:
	return _pane(index)


func book_reader(index: int) -> BookReader:
	var pane := _pane(index)
	return pane.book_reader if pane else null


func scripture_reader(index: int) -> ScriptureReader:
	var pane := _pane(index)
	return pane.scripture if pane else null


func inspection_view(index: int) -> InspectionView:
	var pane := _pane(index)
	return pane.inspection if pane else null


func map_view(index: int) -> MapView:
	var pane := _pane(index)
	return pane.map_view if pane else null


func change_button(index: int) -> Button:
	var pane := _pane(index)
	return pane.change_button if pane else null


func enlarge_button(index: int) -> Button:
	var pane := _pane(index)
	return pane.enlarge_button if pane else null


func chooser_button(index: int, resource_id: StringName) -> Button:
	var pane := _pane(index)
	return pane.chooser_buttons.get(resource_id) if pane and pane.showing == SHOWING_CHOOSER else null


func keep_button(index: int) -> Button:
	var pane := _pane(index)
	return pane.keep_button if pane and pane.showing == SHOWING_CHOOSER else null


## The note under a pane's chooser heading ("" when there is none).
func chooser_note(index: int) -> String:
	var pane := _pane(index)
	return pane.note_label.text if pane and pane.showing == SHOWING_CHOOSER and pane.note_label else ""


## The titles a pane's chooser offers, in order.
func chooser_titles(index: int) -> PackedStringArray:
	var titles: PackedStringArray = []
	var pane := _pane(index)
	if pane and pane.showing == SHOWING_CHOOSER:
		for button: Button in pane.chooser_buttons.values():
			titles.append(button.text)
	return titles


func pane_title(index: int) -> String:
	var pane := _pane(index)
	return pane.title_label.text if pane else ""


func side_text(index: int) -> String:
	var pane := _pane(index)
	return pane.side_label.text if pane else ""


func close_button() -> Button:
	return _close_button


func switch_button() -> Button:
	return _switch_button


# --- Panes: building and showing views -------------------------------------------------

func _pane(index: int) -> Pane:
	return _panes[index] if index >= 0 and index < _panes.size() else null


func _after_show(pane: Pane) -> void:
	pane.picture = false
	if pane.chooser:
		pane.chooser.hide()
	_update_enlarge_button(pane)
	_apply_keys()


## Hides every view of a pane (keeping what a pending gesture did). With `keep_source`
## the source stays the pane's, as it was, under the chooser; otherwise it is let go
## (an artifact's large artwork is released).
func _hide_views(pane: Pane, keep_source := false) -> void:
	flush_pane(pane.index)
	if pane.picture and pane.inspection:
		pane.inspection.dismiss()
	for view: Control in [pane.book_reader, pane.scripture, pane.inspection, pane.map_view]:
		if view == null:
			continue
		if keep_source:
			view.hide()
		else:
			view.call("dismiss")
	if pane.chooser:
		pane.chooser.hide()
	pane.picture = false
	if not keep_source:
		pane.showing = SHOWING_NONE


func _clear(pane: Pane) -> void:
	_hide_views(pane)


func _fill(pane: Pane, view: Control) -> void:
	pane.holder.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _book_reader(pane: Pane) -> BookReader:
	if pane.book_reader == null:
		var view: BookReader = BOOK_READER_SCENE.instantiate()
		view.name = "BookReader"
		_fill(pane, view)
		view.set_embedded(true)
		var index := pane.index
		view.page_changed.connect(func(_book: StringName, page_id: StringName) -> void: _touched(index); page_changed.emit(index, page_id))
		view.collect_toggled.connect(func(_book: StringName, page_id: StringName) -> void: _touched(index); collect_toggled.emit(index, page_id))
		view.illustration_requested.connect(func(_book: StringName, _page: StringName) -> void: _show_picture(index))
		pane.book_reader = view
	return pane.book_reader


func _scripture(pane: Pane) -> ScriptureReader:
	if pane.scripture == null:
		var view: ScriptureReader = SCRIPTURE_READER_SCRIPT.new()
		view.name = "ScriptureReader"
		_fill(pane, view)
		view.set_embedded(true)
		var index := pane.index
		view.location_changed.connect(func(verse_id: StringName) -> void: _touched(index); verse_changed.emit(index, verse_id))
		view.selection_changed.connect(func(_passage: StringName) -> void: selection_changed.emit(index))
		view.collect_toggled.connect(func(passage_id: StringName) -> void: _touched(index); collect_toggled.emit(index, passage_id))
		pane.scripture = view
	return pane.scripture


func _inspection(pane: Pane) -> InspectionView:
	if pane.inspection == null:
		var view: InspectionView = INSPECTION_VIEW_SCRIPT.new()
		view.name = "InspectionView"
		_fill(pane, view)
		view.set_embedded(true)
		var index := pane.index
		view.face_selected.connect(func(view_id: StringName) -> void: _touched(index); face_selected.emit(index, view_id))
		view.frame_settled.connect(func(view_id: StringName, zoom: float, center: Vector2) -> void: frame_settled.emit(index, view_id, zoom, center))
		view.collect_toggled.connect(func(view_id: StringName) -> void: _touched(index); collect_toggled.emit(index, view_id))
		view.closed.connect(_on_picture_closed.bind(index))
		pane.inspection = view
	return pane.inspection


func _map_view(pane: Pane) -> MapView:
	if pane.map_view == null:
		var view: MapView = MAP_VIEW_SCENE.instantiate()
		view.name = "MapView"
		_fill(pane, view)
		view.set_embedded(true)
		var index := pane.index
		view.pin_selected.connect(func(_map: StringName, pin_id: StringName) -> void: _touched(index); pin_selected.emit(index, pin_id))
		view.findings_location_chosen.connect(func(map_id: StringName, pin_id: StringName) -> void: _touched(index); location_chosen.emit(index, map_id, pin_id))
		view.findings_location_cleared.connect(func(map_id: StringName) -> void: _touched(index); location_cleared.emit(index, map_id))
		pane.map_view = view
	return pane.map_view


func _chooser(pane: Pane) -> VBoxContainer:
	if pane.chooser == null:
		pane.chooser = ScrollContainer.new()
		pane.chooser.name = "Chooser"
		pane.chooser.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		# Always reserve the scrollbar (see the map view's details column).
		pane.chooser.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
		pane.chooser.follow_focus = true
		var paper := PanelContainer.new()
		paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
		paper.add_theme_stylebox_override("panel", _paper(14, IDLE_EDGE))
		pane.chooser.add_child(paper)
		pane.chooser_list = VBoxContainer.new()
		pane.chooser_list.add_theme_constant_override("separation", 8)
		paper.add_child(pane.chooser_list)
		_fill(pane, pane.chooser)
	return pane.chooser_list


## "Look closely" under a page's illustration in a pane: the picture fills that pane,
## the other pane stays as it is; "Back to page" returns. Nothing is recorded: the page
## itself is the evidence.
func _show_picture(index: int) -> void:
	var pane := _pane(index)
	var page := pane.book_reader.current_page() if pane.book_reader else null
	if page == null or page.illustration.is_empty():
		return
	_touched(index)
	pane.picture = true
	pane.book_reader.hide()
	var title := page.heading if not page.heading.is_empty() else pane.title_label.text
	_inspection(pane).open_picture(title, page.caption, page.illustration)
	_apply_keys()


func _on_picture_closed(index: int) -> void:
	var pane := _pane(index)
	if not pane.picture:
		return
	pane.picture = false
	if pane.showing == WorkspaceState.VIEW_BOOK and pane.book_reader:
		pane.book_reader.show()
		pane.book_reader.illustration_button().grab_focus(true)


# --- The active pane and keys --------------------------------------------------------------

func _touched(index: int) -> void:
	if index != _active:
		_set_active(index)


func _set_active(index: int) -> void:
	_active = clampi(index, 0, _panes.size() - 1)
	for pane in _panes:
		pane.add_theme_stylebox_override("panel", _pane_style(pane.index == _active))
		pane.side_label.accessibility_name = "%s pane%s" % [SIDES[pane.index], ", active" if pane.index == _active else ""]
	_apply_keys()


## Only the active pane's views take the keyboard, so Page Down turns one page, not two.
func _apply_keys() -> void:
	for pane in _panes:
		var on := pane.index == _active
		for view: Variant in [pane.book_reader, pane.scripture, pane.inspection, pane.map_view]:
			if view:
				view.keys_enabled = on


func _on_focus_changed(control: Control) -> void:
	if not visible or control == null:
		return
	for pane in _panes:
		if pane.is_ancestor_of(control):
			_touched(pane.index)
			return


## A press or touch inside a pane makes it the active one (nothing is consumed).
func _input(event: InputEvent) -> void:
	if not visible:
		return
	var at := Vector2.INF
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		at = (event as InputEventMouseButton).position
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		at = (event as InputEventScreenTouch).position
	if at == Vector2.INF:
		return
	for pane in _panes:
		if pane.is_visible_in_tree() and pane.get_global_rect().has_point(at):
			_touched(pane.index)
			return


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		var pane := _pane(_active)
		if pane and pane.showing == SHOWING_CHOOSER and pane.source_kind != SHOWING_NONE:
			cancel_chooser(_active)
		elif _enlarged >= 0:
			show_both()
		else:
			close()
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_F6:
		var other := _pane((_active + 1) % _panes.size())
		if other.visible:
			_set_active(other.index)
			other.change_button.grab_focus(true)
	else:
		return
	get_viewport().set_input_as_handled()


# --- Helpers -----------------------------------------------------------------------------

func _pane_style(active: bool) -> StyleBoxFlat:
	if not _styles.has(active):
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.24, 0.18, 0.12)
		box.border_color = ACTIVE_EDGE if active else IDLE_EDGE
		box.set_border_width_all(4 if active else 2)
		box.set_corner_radius_all(6)
		box.set_content_margin_all(6)
		_styles[active] = box
	return _styles[active]


func _paper(margin: int, edge: Color) -> StyleBoxFlat:
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(0.95, 0.91, 0.82)
	paper.set_border_width_all(2)
	paper.border_color = edge
	paper.set_corner_radius_all(6)
	paper.set_content_margin_all(margin)
	return paper


func _button(parent: Control, text: String, accessible := "", width := 220.0) -> Button:
	var button := Button.new()
	button.text = text
	if not accessible.is_empty():
		button.accessibility_name = accessible
	button.custom_minimum_size = Vector2(width, 60)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(button)
	return button
