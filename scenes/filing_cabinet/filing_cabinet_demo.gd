class_name FilingCabinetDemo
extends Control
## Build 028 demonstration: the filing cabinet of completed inquiries
## (docs/filing_cabinet.md).
##
##   godot --path . res://scenes/filing_cabinet/filing_cabinet_demo.tscn
##
## A close-up of a wooden cabinet: press a drawer to pull it open, a folder to read its
## dossier, a cited source to revisit it in the game's own reader (BookReader,
## ScriptureReader, InspectionView, MapView), and its way back returns to the same
## dossier, scrolled where it was. Escape steps back one level.
##
## It reads the synthetic sample (content/filing_cabinet_sample/) through the accepted
## game structures: the sample library (LibraryLoader), a current-version save
## (SaveCodec.decode, then GameSession, as the office does) and the archival snapshot
## records (CaseArchive). It never writes anything: no save, no autosave, no record.
## Readers are opened read-only (no collecting, no inquiry line), and what they report
## (pages turned, faces chosen) is not recorded. After every return the state is
## compared with the state at start-up; the foot of the screen says whether it is
## unchanged.
##
## Options (after `--`): --archive-library=res://…json, --archive-save=res://… or
## user://…json, --archive-records=…json (an empty value for none).

const DEFAULT_LIBRARY := "res://content/filing_cabinet_sample/library.json"
const DEFAULT_SAVE := "res://content/filing_cabinet_sample/sample_save.json"
const DEFAULT_RECORDS := "res://content/filing_cabinet_sample/sample_archive_records.json"
const FILES_PER_DRAWER := 3
## The cabinet always has at least this many drawers; more appear when needed.
const MIN_DRAWERS := 3
const BACK_LABEL := "Back to the dossier"
const BACK_TO := "the dossier"
const BOOK_READER_SCENE := preload("res://scenes/workspace/book_reader.tscn")
const MAP_VIEW_SCENE := preload("res://scenes/workspace/map_view.tscn")
const SCRIPTURE_READER_SCRIPT := preload("res://scenes/workspace/scripture_reader.gd")
const INSPECTION_VIEW_SCRIPT := preload("res://scenes/workspace/inspection_view.gd")

const VIEW_CABINET := &"cabinet"
const VIEW_DRAWER := &"drawer"
const VIEW_DOSSIER := &"dossier"
const VIEW_REFERENCE := &"reference"

const INK := Color(0.13, 0.1, 0.07)
const MUTED := Color(0.4, 0.3, 0.2)
const WOOD := Color(0.36, 0.23, 0.13)
const WOOD_DARK := Color(0.22, 0.13, 0.07)
const MANILA := Color(0.9, 0.82, 0.62)
const PAPER := Color(0.97, 0.94, 0.86)

## Tests set these instead of command-line options.
static var library_override := ""
static var save_override := ""
static var records_override := ""
static var use_records_override := false

var content: LibraryLoader.Result
var session: GameSession
var records: Dictionary = {}
var dossiers: Array[CaseArchive.Dossier] = []
var problems: PackedStringArray = []
var view: StringName = VIEW_CABINET
var drawer_index := -1
var case_id: StringName
## What a reference was opened from, to come back to exactly.
var _return_scroll := 0
var _return_reference := -1
var _fingerprint := ""
var _unchanged := true
var _sample := true

var _cabinet_page: Control
var _cabinet_title: Label
var _drawer_box: VBoxContainer
var _drawer_buttons: Array[Button] = []
var _drawer_page: Control
var _drawer_title: Label
var _folder_list: VBoxContainer
var _drawer_close: Button
var _folder_buttons: Dictionary[StringName, Button] = {}
var _dossier_page: Control
var _dossier_scroll: ScrollContainer
var _dossier_body: VBoxContainer
var _dossier_back: Button
var _reference_buttons: Array[Button] = []
var _status: Label
var reader: BookReader
var scripture_reader: ScriptureReader
var inspection_view: InspectionView
var map_view: MapView


func _ready() -> void:
	_load()
	_build()
	_show_cabinet()


# --- Loading (the adapter to the accepted structures) ------------------------------

func _option(name: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % name):
			return arg.trim_prefix("--%s=" % name)
	return fallback


func _load() -> void:
	var library_path := library_override if not library_override.is_empty() else _option("archive-library", DEFAULT_LIBRARY)
	var save_path := save_override if not save_override.is_empty() else _option("archive-save", DEFAULT_SAVE)
	var records_path := records_override if use_records_override else _option("archive-records", DEFAULT_RECORDS)
	_sample = save_path == DEFAULT_SAVE
	content = LibraryLoader.load_file(library_path)
	if not content.is_ok():
		problems.append_array(content.errors)
		return
	if not FileAccess.file_exists(save_path):
		problems.append("There is no save at %s." % save_path)
		return
	var decoded := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(save_path)), content)
	if not decoded.is_ok():
		problems.append_array(decoded.errors)
		return
	session = GameSession.new(content, decoded.progress, decoded.workspace)
	records = CaseArchive.load_records(records_path, problems)
	dossiers = CaseArchive.dossiers(content, session.progress, session.workspace, records)
	_fingerprint = fingerprint()


## The whole game state as the save would hold it: compared after every return.
func fingerprint() -> String:
	return JSON.stringify(SaveCodec.encode(session)) if session else ""


func is_unchanged() -> bool:
	return session != null and fingerprint() == _fingerprint


# --- Building ----------------------------------------------------------------------

func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.17, 0.13, 0.1)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	var layout := VBoxContainer.new()
	layout.set_anchors_preset(Control.PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation", 0)
	add_child(layout)
	var pages := Control.new()
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(pages)
	_status = Label.new()
	_status.name = "Status"
	_status.add_theme_font_size_override("font_size", 15)
	_status.add_theme_color_override("font_color", Color(0.85, 0.78, 0.65))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y = 24
	var status_margin := MarginContainer.new()
	for side in ["left", "right"]:
		status_margin.add_theme_constant_override("margin_" + side, 14)
	status_margin.add_theme_constant_override("margin_bottom", 4)
	status_margin.add_child(_status)
	layout.add_child(status_margin)

	_cabinet_page = _page(pages, "CabinetPage")
	var cabinet_column := VBoxContainer.new()
	cabinet_column.alignment = BoxContainer.ALIGNMENT_CENTER
	cabinet_column.add_theme_constant_override("separation", 10)
	_cabinet_page.add_child(_centered(cabinet_column, 560))
	_cabinet_title = _label(cabinet_column, "Completed inquiries", 24, Color(0.93, 0.86, 0.72))
	_cabinet_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var cabinet := PanelContainer.new()
	cabinet.name = "Cabinet"
	cabinet.add_theme_stylebox_override("panel", _box(WOOD_DARK, Color(0.12, 0.07, 0.04), 4, 6, 14))
	cabinet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cabinet_column.add_child(cabinet)
	_drawer_box = VBoxContainer.new()
	_drawer_box.add_theme_constant_override("separation", 10)
	cabinet.add_child(_drawer_box)
	var cabinet_note := _label(cabinet_column, "", 15, Color(0.85, 0.78, 0.65))
	cabinet_note.name = "CabinetNote"
	cabinet_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cabinet_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cabinet_note.text = _cabinet_note()
	var drawers := maxi(MIN_DRAWERS, ceili(dossiers.size() / float(FILES_PER_DRAWER)))
	for index in drawers:
		var button := Button.new()
		button.name = "Drawer%d" % (index + 1)
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(320, 64)
		button.add_theme_font_size_override("font_size", 20)
		_style_button(button, WOOD, Color(0.46, 0.3, 0.17), Color(0.28, 0.17, 0.09), Color(0.95, 0.88, 0.72))
		var files := _drawer_dossiers(index)
		if files.is_empty():
			button.text = "(empty)"
			button.accessibility_name = "Drawer %d, empty" % (index + 1)
		else:
			button.text = "Nos. %d–%d" % [files[0].number, files[-1].number] if files.size() > 1 else "No. %d" % files[0].number
			button.accessibility_name = "Drawer %d: inquiries %s, %d folders" % [index + 1, button.text.trim_prefix("Nos. ").trim_prefix("No. "), files.size()]
		button.tooltip_text = "Pull the drawer open"
		button.pressed.connect(open_drawer.bind(index))
		button.draw.connect(_draw_drawer_front.bind(button))
		_drawer_box.add_child(button)
		_drawer_buttons.append(button)

	_drawer_page = _page(pages, "DrawerPage")
	var drawer := PanelContainer.new()
	drawer.add_theme_stylebox_override("panel", _box(WOOD, WOOD_DARK, 4, 6, 12))
	_drawer_page.add_child(_centered(drawer, 820))
	var drawer_column := VBoxContainer.new()
	drawer_column.add_theme_constant_override("separation", 8)
	drawer.add_child(drawer_column)
	_drawer_title = _label(drawer_column, "", 20, Color(0.95, 0.88, 0.72))
	var drawer_scroll := ScrollContainer.new()
	drawer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	drawer_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	drawer_column.add_child(drawer_scroll)
	_folder_list = VBoxContainer.new()
	_folder_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_folder_list.add_theme_constant_override("separation", 6)
	drawer_scroll.add_child(_folder_list)
	_drawer_close = Button.new()
	_drawer_close.name = "CloseDrawer"
	_drawer_close.text = "Close the drawer"
	_drawer_close.custom_minimum_size = Vector2(220, 60)
	_drawer_close.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_drawer_close.pressed.connect(close_drawer)
	drawer_column.add_child(_drawer_close)

	_dossier_page = _page(pages, "DossierPage")
	var sheet := PanelContainer.new()
	sheet.add_theme_stylebox_override("panel", _box(PAPER, Color(0.6, 0.5, 0.33), 2, 4, 16))
	_dossier_page.add_child(_centered(sheet, 900))
	var sheet_column := VBoxContainer.new()
	sheet_column.add_theme_constant_override("separation", 8)
	sheet.add_child(sheet_column)
	_dossier_scroll = ScrollContainer.new()
	_dossier_scroll.name = "DossierScroll"
	_dossier_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_dossier_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dossier_scroll.follow_focus = true
	sheet_column.add_child(_dossier_scroll)
	_dossier_body = VBoxContainer.new()
	_dossier_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dossier_body.add_theme_constant_override("separation", 6)
	_dossier_scroll.add_child(_dossier_body)
	_dossier_back = Button.new()
	_dossier_back.name = "BackToDrawer"
	_dossier_back.text = "Back to the drawer"
	_dossier_back.custom_minimum_size = Vector2(220, 60)
	_dossier_back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_dossier_back.pressed.connect(close_dossier)
	sheet_column.add_child(_dossier_back)

	# The game's own readers, unchanged, over everything.
	reader = BOOK_READER_SCENE.instantiate()
	reader.name = "Reader"
	add_child(reader)
	reader.closed.connect(func(_b: StringName, _p: StringName) -> void: _return_to_dossier())
	scripture_reader = SCRIPTURE_READER_SCRIPT.new()
	scripture_reader.name = "ScriptureReader"
	add_child(scripture_reader)
	scripture_reader.closed.connect(_return_to_dossier)
	inspection_view = INSPECTION_VIEW_SCRIPT.new()
	inspection_view.name = "InspectionView"
	add_child(inspection_view)
	inspection_view.closed.connect(_return_to_dossier)
	map_view = MAP_VIEW_SCENE.instantiate()
	map_view.name = "MapView"
	add_child(map_view)
	map_view.closed.connect(func(_m: StringName) -> void: _return_to_dossier())
	_update_status()


## A label card in a brass frame around the drawer's text, and a pull below it.
func _draw_drawer_front(button: Button) -> void:
	var centre := button.size / 2.0
	var font := button.get_theme_font("font")
	var text_width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
	var card := Rect2(centre - Vector2(text_width / 2.0 + 18, 20), Vector2(text_width + 36, 40))
	var brass := Color(0.72, 0.56, 0.28)
	button.draw_rect(card, Color(0.93, 0.88, 0.75, 0.2))
	button.draw_rect(card, brass, false, 2.0)
	var pull_y := minf(card.end.y + 14.0, button.size.y - 8.0)
	if pull_y > card.end.y + 4.0:
		button.draw_line(Vector2(centre.x - 34, pull_y), Vector2(centre.x + 34, pull_y), brass, 6.0)
		for x: float in [centre.x - 34, centre.x + 34]:
			button.draw_circle(Vector2(x, pull_y), 5.0, brass.darkened(0.2))


func _cabinet_note() -> String:
	if not problems.is_empty() and session == null:
		return "The archive could not be read:\n" + "\n".join(problems)
	if dossiers.is_empty():
		return "No inquiry has been completed yet."
	var still_open := session.open_case_ids().size()
	var note := "%d completed inquir%s, filed in the order they were resolved." % [dossiers.size(), "y" if dossiers.size() == 1 else "ies"]
	if still_open > 0:
		note += " Inquiries still open stay in the notebook."
	return note


func _page(parent: Control, page_name: String) -> Control:
	var page := MarginContainer.new()
	page.name = page_name
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		page.add_theme_constant_override("margin_" + side, 12)
	parent.add_child(page)
	page.hide()
	return page


## Centres `child` and lets it grow to at most `max_width`.
func _centered(child: Control, max_width: float) -> Control:
	var holder := HBoxContainer.new()
	holder.alignment = BoxContainer.ALIGNMENT_CENTER
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	child.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var limit := func() -> void:
		child.custom_minimum_size.x = minf(max_width, holder.size.x)
		child.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if holder.size.x > max_width else Control.SIZE_EXPAND_FILL
	holder.resized.connect(limit)
	holder.add_child(child)
	return holder


func _box(fill: Color, border: Color, border_width: int, radius: int, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	return style


func _style_button(button: Button, normal: Color, hover: Color, pressed: Color, font: Color) -> void:
	var edge := normal.darkened(0.4)
	button.add_theme_stylebox_override("normal", _box(normal, edge, 2, 4, 10))
	button.add_theme_stylebox_override("hover", _box(hover, edge, 2, 4, 10))
	button.add_theme_stylebox_override("pressed", _box(pressed, edge, 2, 4, 10))
	var focus := _box(Color(0, 0, 0, 0), Color(0.98, 0.84, 0.4), 3, 4, 10)
	focus.draw_center = false
	button.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, font)


func _label(parent: Control, text: String, font_size := 18, colour := INK) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	parent.add_child(label)
	return label


func _paragraph(text: String, font_size := 18, colour := INK) -> Label:
	var label := _label(_dossier_body, text, font_size, colour)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


# --- The cabinet and its drawers ---------------------------------------------------

func _drawer_dossiers(index: int) -> Array[CaseArchive.Dossier]:
	var files: Array[CaseArchive.Dossier] = []
	for i in range(index * FILES_PER_DRAWER, mini((index + 1) * FILES_PER_DRAWER, dossiers.size())):
		files.append(dossiers[i])
	return files


func _show_page(page: Control) -> void:
	for candidate in [_cabinet_page, _drawer_page, _dossier_page]:
		(candidate as Control).visible = candidate == page


func _show_cabinet() -> void:
	view = VIEW_CABINET
	_show_page(_cabinet_page)
	var target := _drawer_buttons[drawer_index] if drawer_index >= 0 and drawer_index < _drawer_buttons.size() else \
		(_drawer_buttons[0] if not _drawer_buttons.is_empty() else null)
	if target:
		target.grab_focus.call_deferred()
	_update_status()


func open_drawer(index: int) -> bool:
	if index < 0 or index >= _drawer_buttons.size() or view != VIEW_CABINET:
		return false
	drawer_index = index
	view = VIEW_DRAWER
	for child in _folder_list.get_children():
		child.queue_free()
	_folder_buttons.clear()
	var files := _drawer_dossiers(index)
	_drawer_title.text = "Drawer %d · %s" % [index + 1, _drawer_buttons[index].text]
	if files.is_empty():
		_label(_folder_list, "The drawer is empty.", 18, Color(0.95, 0.88, 0.72))
	for dossier in files:
		var button := Button.new()
		button.name = "Folder_%s" % dossier.case_id
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 64
		button.add_theme_font_size_override("font_size", 18)
		button.text = "No. %d  %s\n%s · %s" % [dossier.number, dossier.title, dossier.correspondent, dossier.day_text()]
		button.accessibility_name = "Folder %d, %s, from %s, %s" % [dossier.number, dossier.title, dossier.correspondent, dossier.day_text()]
		button.tooltip_text = "Take out the folder and read the dossier"
		_style_button(button, MANILA, Color(0.95, 0.88, 0.7), Color(0.82, 0.73, 0.53), INK)
		button.pressed.connect(open_dossier.bind(dossier.case_id))
		_folder_list.add_child(button)
		_folder_buttons[dossier.case_id] = button
	_show_page(_drawer_page)
	var target: Button = _folder_buttons.get(case_id, null)
	if target == null:
		target = _folder_buttons[files[0].case_id] if not files.is_empty() else _drawer_close
	target.grab_focus.call_deferred()
	_update_status()
	return true


func close_drawer() -> void:
	if view == VIEW_DRAWER:
		case_id = &""
		_show_cabinet()


func folder_button(id: StringName) -> Button:
	return _folder_buttons.get(id, null)


func drawer_button(index: int) -> Button:
	return _drawer_buttons[index]


# --- A dossier ---------------------------------------------------------------------

func dossier(id: StringName) -> CaseArchive.Dossier:
	for candidate in dossiers:
		if candidate.case_id == id:
			return candidate
	return null


func open_dossier(id: StringName) -> bool:
	var found := dossier(id)
	if found == null or view != VIEW_DRAWER:
		return false
	case_id = id
	view = VIEW_DOSSIER
	_fill_dossier(found)
	_show_page(_dossier_page)
	_dossier_scroll.scroll_vertical = 0
	_dossier_back.grab_focus.call_deferred()
	_update_status()
	return true


func close_dossier() -> void:
	if view != VIEW_DOSSIER:
		return
	view = VIEW_CABINET
	open_drawer(drawer_index)


func _fill_dossier(found: CaseArchive.Dossier) -> void:
	for child in _dossier_body.get_children():
		_dossier_body.remove_child(child)
		child.queue_free()
	_reference_buttons.clear()
	_paragraph("Inquiry No. %d · Resolved · %s" % [found.number, found.day_text()], 16, MUTED)
	var title := _paragraph(found.title, 26)
	title.name = "DossierTitle"
	_paragraph("From %s%s" % [found.correspondent, (", " + found.correspondent_role.to_lower()) if not found.correspondent_role.is_empty() else ""], 17, MUTED)
	if not found.has_day():
		_paragraph("The day it was resolved was not recorded when this inquiry was filed.", 15, MUTED).name = "DayNote"
	_heading("The question")
	_paragraph(found.question)
	_heading("Their response")
	_paragraph(found.response)
	_heading("Evidence presented and accepted")
	if not found.evidence_recorded():
		_paragraph("The evidence presented for this inquiry was not recorded when it was filed. Nothing is listed in its place.", 17, MUTED).name = "EvidenceNote"
	for index in found.references.size():
		_reference_row(found.references[index], index)


func _heading(text: String) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 6
	_dossier_body.add_child(spacer)
	_paragraph(text, 19, Color(0.3, 0.2, 0.1))


func _reference_row(reference: CaseArchive.Reference, index: int) -> void:
	var row := HFlowContainer.new()
	row.name = "Reference%d" % index
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 4)
	_dossier_body.add_child(row)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.custom_minimum_size.x = 260
	row.add_child(text)
	var prefix := {CaseArchive.KIND_PAGE: "Page", CaseArchive.KIND_FACE: "Face", CaseArchive.KIND_PASSAGE: "Passage",
		CaseArchive.KIND_PLACE: "Place"}.get(reference.kind, "Item") as String
	var label := _label(text, "%s: %s" % [prefix, reference.label], 18)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not reference.detail.is_empty():
		_label(text, reference.detail, 15, MUTED).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	match reference.status:
		CaseArchive.STATUS_OPEN:
			var button := Button.new()
			button.name = "Open%d" % index
			button.text = {CaseArchive.KIND_PAGE: "Read the page", CaseArchive.KIND_FACE: "Look again",
				CaseArchive.KIND_PASSAGE: "Read in the Bible", CaseArchive.KIND_PLACE: "Open the map"}.get(reference.kind, "Open")
			button.accessibility_name = "%s: %s" % [button.text, reference.label]
			button.custom_minimum_size = Vector2(190, 60)
			button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			button.pressed.connect(open_reference.bind(index))
			row.add_child(button)
			_reference_buttons.append(button)
		CaseArchive.STATUS_UNAVAILABLE:
			_label(text, "Not in the office now, so it cannot be opened. The reference is kept.", 15, Color(0.55, 0.2, 0.12)).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_reference_buttons.append(null)
		_:
			_label(text, "No longer in the library, so it cannot be opened. The reference is kept as it was filed.", 15, Color(0.55, 0.2, 0.12)).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_reference_buttons.append(null)


## The button that opens reference `index` of the dossier shown, or null.
func reference_button(index: int) -> Button:
	return _reference_buttons[index] if index >= 0 and index < _reference_buttons.size() else null


func dossier_text() -> String:
	var parts := PackedStringArray()
	_collect_text(_dossier_body, parts)
	return "\n".join(parts)


func _collect_text(node: Node, parts: PackedStringArray) -> void:
	if node is Label:
		parts.append((node as Label).text)
	elif node is Button:
		parts.append("[%s]" % (node as Button).text)
	for child in node.get_children():
		_collect_text(child, parts)


func dossier_scroll() -> ScrollContainer:
	return _dossier_scroll


# --- Revisiting a source -----------------------------------------------------------

## Opens a cited source in the game's own reader, read-only. Refused for anything
## that is not available now.
func open_reference(index: int) -> bool:
	var found := dossier(case_id)
	if view != VIEW_DOSSIER or found == null or index < 0 or index >= found.references.size():
		return false
	var reference := found.references[index]
	if not reference.can_open():
		return false
	_return_scroll = _dossier_scroll.scroll_vertical
	_return_reference = index
	match reference.kind:
		CaseArchive.KIND_PAGE:
			reader.open_book(content.book(reference.resource_id), reference.id, BACK_LABEL, BACK_TO)
			reader.set_collect_state(false, false)
			reader.set_inquiry_state("", 0)
		CaseArchive.KIND_PASSAGE:
			var volume := content.book(reference.resource_id)
			var passage := volume.scripture.resolve(reference.id)
			scripture_reader.open_volume(volume, passage.verse_ids()[0], BACK_LABEL, BACK_TO)
			scripture_reader.set_selectable(false)
			scripture_reader.set_collect_state(false, false)
			scripture_reader.set_inquiry_state("", 0)
			# The cited verses are marked: they are this dossier's own citation.
			scripture_reader.set_marked([passage] as Array[ScriptureCorpus.Passage])
		CaseArchive.KIND_FACE:
			inspection_view.open_artifact(content.artifact(reference.resource_id), reference.id, {}, BACK_LABEL, BACK_TO)
			inspection_view.set_collect_state(false, false)
			inspection_view.set_inquiry_state("", 0)
		CaseArchive.KIND_PLACE:
			var map := content.map(reference.resource_id)
			map_view.open_map(map, load(map.artwork) as Texture2D if not map.artwork.is_empty() else null, reference.id)
			map_view.set_findings_state(false)
			map_view.set_other_map(&"")
		_:
			return false
	view = VIEW_REFERENCE
	_dossier_page.hide()
	_update_status()
	return true


func _return_to_dossier() -> void:
	if view != VIEW_REFERENCE:
		return
	view = VIEW_DOSSIER
	_show_page(_dossier_page)
	_unchanged = is_unchanged()
	var scroll := _return_scroll
	var target := reference_button(_return_reference)
	# Restore the place after the layout settles, then focus where the player was.
	_restore_scroll.call_deferred(scroll, target)
	_update_status()


func _restore_scroll(scroll: int, target: Button) -> void:
	await get_tree().process_frame
	_dossier_scroll.scroll_vertical = scroll
	if target:
		var follow := _dossier_scroll.follow_focus
		_dossier_scroll.follow_focus = false
		target.grab_focus()
		_dossier_scroll.follow_focus = follow


func is_reference_open() -> bool:
	return reader.is_open() or scripture_reader.is_open() or inspection_view.is_open() or map_view.is_open()


# --- Keyboard and status -----------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel") or view == VIEW_REFERENCE:
		return
	match view:
		VIEW_DOSSIER:
			close_dossier()
		VIEW_DRAWER:
			close_drawer()
		_:
			return
	get_viewport().set_input_as_handled()


func _update_status() -> void:
	if session == null:
		_status.text = "Demonstration: the archive could not be read."
		return
	var source := "the synthetic sample archive" if _sample else "an archive read from a save"
	var check := "State unchanged since opening." if _unchanged else "WARNING: the game state changed while browsing."
	_status.text = "Demonstration: %s, read only. Nothing is saved. %s" % [source, check]
