class_name Bookmaker
extends Control
## Production Laboratory 003, the Bookmaker: a local workshop for authoring the
## game's readable documents (books, letters, journals, clippings, catalogues) in the
## existing schema (docs/schema.md §3), without editing JSON by hand.
##
##   godot --path . res://tools/bookmaker/bookmaker.tscn
##   godot --path . res://tools/bookmaker/bookmaker.tscn -- --draft=PATH.bookmaker.json
##   godot --path . res://tools/bookmaker/bookmaker.tscn -- --import=res://content/books/book_x.json
##
## The preview is the game's own BookReader, fed by the game's own BookLoader, at the
## window sizes the game is played in. It is not the final look of a book: see
## tools/bookmaker/README.md for what it does and does not show.
##
## Nothing is written except by Save, Save as, Export and Stage for game trial
## (BookmakerFiles holds their rules). Fields change the draft only when the author
## edits them, so untouched text and unknown fields pass through exactly.

const READER_SCENE := preload("res://scenes/workspace/book_reader.tscn")
const THEME := preload("res://scenes/ui/archivist_theme.tres")
const TYPE_NAMES := {
	"reference_book": "Reference book",
	"letter": "Letter",
	"field_journal": "Field journal",
	"newspaper_clipping": "Newspaper clipping",
	"museum_catalog": "Museum catalogue",
}
## Window sizes the game is played at (the project's base size, a wide screen and
## the narrow landscape the office is tested at).
const PREVIEW_SIZES: Array[Vector2i] = [Vector2i(1152, 648), Vector2i(1600, 900), Vector2i(800, 360)]
const NOTE_COLOUR := Color(0.55, 0.75, 1.0)
const LEVEL_COLOURS := {"error": Color(1.0, 0.45, 0.4), "warning": Color(1.0, 0.8, 0.35), "note": Color(0.75, 0.8, 0.85)}

## Tests set this so that no dialog waits for a person.
static var confirm_automatically := false

var draft: BookmakerDraft
var problems: Array[BookmakerChecks.Problem] = []
var selected_page := 0
var last_export := ""
var last_messages: PackedStringArray = []
## True while fields are being filled from the draft (so they do not write back).
var _filling := false
var _preview_book: BookData
var _pending_action: Callable

var _status: Label
var _save_button: Button
var _fields := {}
var _type_option: OptionButton
var _storage_option: OptionButton
var _drawer_row: Control
var _unlocked: CheckBox
var _doc_note: TextEdit
var _pages: ItemList
var _page_title: Label
var _page_id: LineEdit
var _heading: LineEdit
var _body: TextEdit
var _art_label: Label
var _art_remove: Button
var _caption: LineEdit
var _scripture: LineEdit
var _page_note: TextEdit
var _tabs: TabContainer
var _size_option: OptionButton
var _preview_viewport: SubViewport
var _preview_container: SubViewportContainer
var _preview_frame: Control
var _preview_message: Label
var _overflow_label: Label
var reader: BookReader
var _problem_list: ItemList
var _problem_detail: Label
var _asset_folder: LineEdit
var _export_log: TextEdit
var _file_dialog: FileDialog
var _confirm: ConfirmationDialog
var _message: AcceptDialog
var _refresh_timer: Timer
var _art_textures := {}
var _new_dialog: ConfirmationDialog
var _new_name: LineEdit
var _new_type := ""


func _ready() -> void:
	# The editor uses a plain, compact theme; only the preview uses the game's own.
	var editor_theme := Theme.new()
	editor_theme.default_font_size = 15
	theme = editor_theme
	# The game stretches its 1152×648 layout to the window; the editor uses real pixels
	# (the preview keeps the game's own size inside its viewport).
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().min_size = Vector2i(1280, 720)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	get_tree().auto_accept_quit = false
	_build()
	var errors: PackedStringArray = []
	var opened: BookmakerDraft = null
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--draft="):
			opened = BookmakerDraft.open_draft(argument.trim_prefix("--draft="), errors)
		elif argument.begins_with("--import="):
			opened = BookmakerDraft.import_document(argument.trim_prefix("--import="), errors)
	if not errors.is_empty():
		_show_message("Could not open", "\n".join(errors))
	set_draft(opened if opened != null else BookmakerDraft.create("reference_book", "untitled_document", "Untitled document"))
	if opened == null:
		draft.dirty = false
		_update_status()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_guard_unsaved(func() -> void: get_tree().quit())


# --- Building the window ----------------------------------------------------------

func _build() -> void:
	var background := ColorRect.new()
	background.color = Color(0.17, 0.18, 0.2)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	add_child(margin)
	var column := VBoxContainer.new()
	margin.add_child(column)
	column.add_child(_build_toolbar())
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(split)
	split.add_child(_build_document_panel())
	var inner := HSplitContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(inner)
	inner.add_child(_build_page_panel())
	inner.add_child(_build_side_tabs())
	_build_note_on_preview()
	_status = Label.new()
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.add_theme_font_size_override("font_size", 16)
	column.add_child(_status)

	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.use_native_dialog = false
	_file_dialog.size = Vector2i(900, 600)
	add_child(_file_dialog)
	_confirm = ConfirmationDialog.new()
	_confirm.confirmed.connect(func() -> void:
		if _pending_action.is_valid():
			_pending_action.call())
	add_child(_confirm)
	_message = AcceptDialog.new()
	add_child(_message)
	_new_dialog = ConfirmationDialog.new()
	var new_box := VBoxContainer.new()
	var new_label := Label.new()
	new_label.text = "A short name for its IDs, e.g. \"lower_road_stones\" makes book_lower_road_stones and page_lower_road_stones_1. IDs stay fixed once the document is in the game."
	new_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	new_label.custom_minimum_size = Vector2(520, 0)
	new_box.add_child(new_label)
	_new_name = LineEdit.new()
	_new_name.placeholder_text = "short name"
	new_box.add_child(_new_name)
	_new_dialog.add_child(new_box)
	_new_dialog.confirmed.connect(func() -> void:
		new_document(_new_type, _new_name.text if not _new_name.text.strip_edges().is_empty() else "untitled_" + _new_type))
	add_child(_new_dialog)
	_refresh_timer = Timer.new()
	_refresh_timer.one_shot = true
	_refresh_timer.wait_time = 0.35
	_refresh_timer.timeout.connect(refresh_checks_and_preview)
	add_child(_refresh_timer)


func _build_toolbar() -> Control:
	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 6)
	var new_menu := MenuButton.new()
	new_menu.text = "New…"
	new_menu.flat = false
	for type: String in BookmakerDraft.TYPES:
		new_menu.get_popup().add_item(TYPE_NAMES.get(type, type))
	new_menu.get_popup().index_pressed.connect(func(i: int) -> void:
		_guard_unsaved(func() -> void: _ask_new_document(BookmakerDraft.TYPES[i])))
	bar.add_child(new_menu)
	_tool_button(bar, "Open draft…", func() -> void: _guard_unsaved(_choose_draft_to_open), "Open a .bookmaker.json draft")
	_tool_button(bar, "Import document…", func() -> void: _guard_unsaved(_choose_document_to_import), "Read a game document (it is never written to)")
	_save_button = _tool_button(bar, "Save", save, "Save the draft to its own file")
	_tool_button(bar, "Save as…", _choose_save_as, "Save the draft under a new name (never replaces a file)")
	_tool_button(bar, "Export…", _choose_export_folder, "Write the game document, its artwork and a checklist into a new folder")
	_tool_button(bar, "Stage for game trial", stage_last_export, "Copy the last export's artwork into the Git-ignored trial folder")
	return bar


func _tool_button(parent: Control, text: String, action: Callable, tip: String) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tip
	button.custom_minimum_size = Vector2(0, 34)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _build_document_panel() -> Control:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(300, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	_section(box, "Document")
	_type_option = OptionButton.new()
	for type: String in BookmakerDraft.TYPES:
		_type_option.add_item(TYPE_NAMES.get(type, type))
	_type_option.item_selected.connect(func(i: int) -> void: _on_type_chosen(BookmakerDraft.TYPES[i]))
	_row(box, "Type", _type_option)
	_line_field(box, "id", "Document ID", "book_…  (stable: do not change once it is in the game)")
	_line_field(box, "title", "Title", "")
	_line_field(box, "author", "Author", "as printed, or empty")
	_line_field(box, "year_published", "Year", "a whole number, or empty")
	_storage_option = OptionButton.new()
	_storage_option.item_selected.connect(func(i: int) -> void: _on_storage_chosen(_storage_option.get_item_text(i)))
	_row(box, "Kept in", _storage_option)
	_drawer_row = _line_field(box, "drawer", "Drawer", "drawer_…")
	_line_field(box, "shelf_location", "Place", "a shelf section, \"desk\", or empty")
	_unlocked = CheckBox.new()
	_unlocked.text = "Available from the start"
	_unlocked.toggled.connect(func(on: bool) -> void: _edit(func() -> void: draft.set_field("unlocked_by_default", on)))
	box.add_child(_unlocked)
	_line_field(box, "tags", "Tags", "comma-separated")
	_section(box, "Provenance (player cannot see this)")
	_line_field(box, "provenance.kind", "Kind", "fictional_in_world, historical_text…")
	_line_field(box, "provenance.editorial_status", "Status", "synthetic_demo…")
	_line_field(box, "provenance.notes", "Sources", "where the text and pictures come from")
	_section(box, "Authoring note (never exported)")
	_doc_note = _note_box(box)
	_doc_note.text_changed.connect(func() -> void: _edit(func() -> void: _set_note("", _doc_note.text)))
	return scroll


func _build_page_panel() -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(380, 0)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_section(box, "Pages")
	_pages = ItemList.new()
	_pages.custom_minimum_size = Vector2(0, 150)
	_pages.item_selected.connect(select_page)
	box.add_child(_pages)
	var buttons := HFlowContainer.new()
	box.add_child(buttons)
	_tool_button(buttons, "Add page", add_page, "Add a page after this one")
	_tool_button(buttons, "Move up", move_page.bind(-1), "Move this page earlier (its ID stays)")
	_tool_button(buttons, "Move down", move_page.bind(1), "Move this page later (its ID stays)")
	_tool_button(buttons, "Remove page", _confirm_remove_page, "Remove this page")
	_tool_button(buttons, "Renumber pages", renumber_pages, "Number the pages 1, 2, 3… in list order")
	_page_title = _section(box, "Page")
	_page_id = LineEdit.new()
	_page_id.placeholder_text = "page_…  (stable: do not change once it is in the game)"
	_page_id.text_changed.connect(func(text: String) -> void: _edit(func() -> void: draft.rename_page(selected_page, text)))
	_row(box, "Page ID", _page_id)
	_heading = LineEdit.new()
	_heading.text_changed.connect(func(text: String) -> void: _edit(func() -> void: draft.set_page_field(selected_page, "heading", text)))
	_row(box, "Heading", _heading)
	var text_label := Label.new()
	text_label.text = "Text (kept exactly as typed: spaces, line breaks and punctuation)"
	box.add_child(text_label)
	_body = TextEdit.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.custom_minimum_size = Vector2(0, 160)
	_body.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_body.text_changed.connect(func() -> void: _edit(func() -> void: draft.set_page_field(selected_page, "body", _body.text)))
	box.add_child(_body)
	var art_row := HBoxContainer.new()
	box.add_child(art_row)
	_art_label = Label.new()
	_art_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_art_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	art_row.add_child(_art_label)
	_tool_button(art_row, "Choose artwork…", _choose_artwork, "Pick a picture file for this page's illustration")
	_art_remove = _tool_button(art_row, "Remove artwork", func() -> void: _edit(func() -> void: draft.remove_artwork(selected_page)); _fill_page(), "Take the illustration off this page")
	_caption = LineEdit.new()
	_caption.placeholder_text = "printed under the illustration"
	_caption.text_changed.connect(func(text: String) -> void: _edit(func() -> void:
		if text.is_empty():
			draft.clear_page_field(selected_page, "caption")
		else:
			draft.set_page_field(selected_page, "caption", text)))
	_row(box, "Caption", _caption)
	_scripture = LineEdit.new()
	_scripture.placeholder_text = "asv_matthew_2_22, asv_luke_3_1-2"
	_scripture.text_changed.connect(func(text: String) -> void: _edit(func() -> void:
		draft.set_page_field(selected_page, "linked_scripture", split_list(text))))
	_row(box, "Scripture", _scripture)
	var note_label := Label.new()
	note_label.text = "Authoring note on this page (never exported)"
	note_label.add_theme_color_override("font_color", NOTE_COLOUR)
	box.add_child(note_label)
	_page_note = _note_box(box)
	_page_note.text_changed.connect(func() -> void: _edit(func() -> void: _set_note(str(draft.page(selected_page).get("id", "")), _page_note.text)))
	return box


func _build_side_tabs() -> Control:
	_tabs = TabContainer.new()
	_tabs.custom_minimum_size = Vector2(560, 0)
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var preview := VBoxContainer.new()
	preview.name = "Preview"
	_tabs.add_child(preview)
	var controls := HFlowContainer.new()
	preview.add_child(controls)
	_size_option = OptionButton.new()
	for size_option in PREVIEW_SIZES:
		_size_option.add_item("Game window %d×%d" % [size_option.x, size_option.y])
	_size_option.item_selected.connect(func(_i: int) -> void: _apply_preview_size())
	controls.add_child(_size_option)
	_tool_button(controls, "Check text sizes", check_overflow, "For every page, find the text sizes at which it has to scroll")
	_preview_message = Label.new()
	_preview_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_message.add_theme_color_override("font_color", LEVEL_COLOURS["error"])
	preview.add_child(_preview_message)
	# The reader is laid out at the game's real window size, then shown scaled to fit.
	_preview_frame = Control.new()
	_preview_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_frame.clip_contents = true
	_preview_frame.resized.connect(_fit_preview)
	preview.add_child(_preview_frame)
	_preview_container = SubViewportContainer.new()
	_preview_container.stretch = false
	_preview_frame.add_child(_preview_container)
	_preview_viewport = SubViewport.new()
	_preview_viewport.handle_input_locally = true
	_preview_container.add_child(_preview_viewport)
	var host := Control.new()
	host.theme = THEME
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	_preview_viewport.add_child(host)
	var desk := ColorRect.new()
	desk.color = Color(0.32, 0.22, 0.14)
	desk.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(desk)
	reader = READER_SCENE.instantiate()
	host.add_child(reader)
	reader.page_changed.connect(func(_book: StringName, page_id: StringName) -> void:
		_show_unimported_art()
		var index := draft.pages().find_custom(func(p: Variant) -> bool: return p is Dictionary and str(p.get("id")) == String(page_id))
		if index >= 0 and index != selected_page:
			select_page(index))
	reader.closed.connect(func(_book: StringName, _page: StringName) -> void: _open_preview.call_deferred())
	_overflow_label = Label.new()
	_overflow_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overflow_label.add_theme_font_size_override("font_size", 15)
	preview.add_child(_overflow_label)
	_apply_preview_size()

	var problem_box := VBoxContainer.new()
	problem_box.name = "Problems"
	_tabs.add_child(problem_box)
	_problem_list = ItemList.new()
	_problem_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_problem_list.item_selected.connect(func(i: int) -> void:
		_problem_detail.text = _problem_list.get_item_tooltip(i)
		if i < problems.size() and problems[i].page >= 0:
			select_page(problems[i].page))
	problem_box.add_child(_problem_list)
	_problem_detail = Label.new()
	_problem_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_problem_detail.custom_minimum_size = Vector2(0, 90)
	_problem_detail.text = "Select a problem to read it in full and go to its page."
	problem_box.add_child(_problem_detail)

	var export_box := VBoxContainer.new()
	export_box.name = "Export"
	_tabs.add_child(export_box)
	var folder_label := Label.new()
	folder_label.text = "Illustrations are exported as (res://assets/… folder):"
	export_box.add_child(folder_label)
	var folder_row := HBoxContainer.new()
	export_box.add_child(folder_row)
	_asset_folder = LineEdit.new()
	_asset_folder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	folder_row.add_child(_asset_folder)
	_tool_button(folder_row, "Use", func() -> void: _edit(func() -> void: draft.set_asset_folder(_asset_folder.text)); _fill_page(), "Point the illustrations at this folder")
	_export_log = TextEdit.new()
	_export_log.editable = false
	_export_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_export_log.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	export_box.add_child(_export_log)
	return _tabs


func _build_note_on_preview() -> void:
	var note := Label.new()
	note.text = "The preview is the game's own reader at the game's window size, scaled to fit. It is not a final book design."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	(_tabs.get_child(0) as VBoxContainer).add_child(note)
	(_tabs.get_child(0) as VBoxContainer).move_child(note, 1)


func _section(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.65))
	parent.add_child(label)
	return label


func _row(parent: Control, label_text: String, field: Control) -> Control:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(84, 0)

	row.add_child(label)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	parent.add_child(row)
	return row


func _line_field(parent: Control, key: String, label_text: String, placeholder: String) -> Control:
	var line := LineEdit.new()
	line.placeholder_text = placeholder
	line.text_changed.connect(func(text: String) -> void: _edit(func() -> void: _set_document_text(key, text)))
	_fields[key] = line
	return _row(parent, label_text, line)


func _note_box(parent: Control) -> TextEdit:
	var note := TextEdit.new()
	note.custom_minimum_size = Vector2(0, 70)
	note.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	note.add_theme_color_override("font_color", NOTE_COLOUR)
	note.placeholder_text = "Only for you and other authors; the player never sees it."
	parent.add_child(note)
	return note


# --- The draft ------------------------------------------------------------------

func set_draft(new_draft: BookmakerDraft) -> void:
	draft = new_draft
	selected_page = 0
	last_export = ""
	_art_textures.clear()
	_fill_document()
	_fill_pages()
	_fill_page()
	refresh_checks_and_preview()


## A new document. `slug` names its IDs (book_<slug>, page_<slug>_1…), so choose it
## first: IDs are stable once the document is in the game.
func new_document(type: String, slug: String, title := "") -> void:
	set_draft(BookmakerDraft.create(type, slug, title if not title.is_empty() else "Untitled " + TYPE_NAMES.get(type, type).to_lower()))


func _ask_new_document(type: String) -> void:
	_new_type = type
	_new_name.text = ""
	_new_dialog.title = "New " + TYPE_NAMES.get(type, type).to_lower()
	_new_dialog.popup_centered(Vector2i(560, 0))
	_new_name.grab_focus()


## Applies one edit from a field: never while fields are being filled.
func _edit(change: Callable) -> void:
	if _filling or draft == null:
		return
	change.call()
	_update_page_list_entry(selected_page)
	_update_status()
	_refresh_timer.start()


func _set_document_text(key: String, text: String) -> void:
	match key:
		"year_published":
			draft.set_field(key, null if text.strip_edges().is_empty() else (text.to_int() if text.strip_edges().is_valid_int() else text))
		"tags":
			draft.set_field(key, split_list(text))
		"drawer", "shelf_location", "author":
			if text.is_empty() and key != "author":
				draft.clear_field(key)
			else:
				draft.set_field(key, text)
		_:
			if key.begins_with("provenance."):
				var field := key.trim_prefix("provenance.")
				if not draft.document.get("provenance") is Dictionary:
					draft.document["provenance"] = {}
				var provenance: Dictionary = draft.document["provenance"]
				if text.is_empty():
					provenance.erase(field)
				else:
					provenance[field] = text
				draft.dirty = true
			else:
				draft.set_field(key, text)


func _set_note(key: String, text: String) -> void:
	if text.is_empty():
		draft.notes.erase(key)
	else:
		draft.notes[key] = text
	draft.dirty = true


func _on_type_chosen(type: String) -> void:
	if _filling:
		return
	_edit(func() -> void:
		draft.set_field("type", type)
		var allowed: PackedStringArray = BookLoader.STORAGE_BY_TYPE.get(type, PackedStringArray())
		if not allowed.has(str(draft.document.get("storage", ""))):
			draft.set_field("storage", allowed[0]))
	_fill_document()


func _on_storage_chosen(storage: String) -> void:
	_edit(func() -> void:
		draft.set_field("storage", storage)
		if storage != DeskData.STORAGE:
			draft.clear_field("drawer"))
	_fill_document()


func _fill_document() -> void:
	_filling = true
	var type := draft.doc_type()
	_type_option.select(maxi(BookmakerDraft.TYPES.find(type), 0) if BookmakerDraft.TYPES.has(type) else -1)
	for key: String in _fields:
		var value: Variant
		if key.begins_with("provenance."):
			var provenance: Variant = draft.document.get("provenance")
			value = provenance.get(key.trim_prefix("provenance.")) if provenance is Dictionary else null
		else:
			value = draft.document.get(key)
		var line: LineEdit = _fields[key]
		if key == "tags" and value is Array:
			line.text = ", ".join(PackedStringArray(value))
		elif key == "year_published" and ContentChecks.is_integer(value):
			line.text = str(int(value))
		else:
			line.text = "" if value == null else str(value)
	_storage_option.clear()
	for storage in BookLoader.STORAGE_BY_TYPE.get(type, PackedStringArray()):
		_storage_option.add_item(storage)
		if storage == str(draft.document.get("storage", "")):
			_storage_option.select(_storage_option.item_count - 1)
	_drawer_row.visible = str(draft.document.get("storage", "")) == DeskData.STORAGE
	_unlocked.button_pressed = draft.document.get("unlocked_by_default") == true
	_doc_note.text = str(draft.notes.get("", ""))
	_asset_folder.text = draft.asset_folder
	_filling = false
	_update_status()


func _fill_pages() -> void:
	_pages.clear()
	for i in draft.page_count():
		_pages.add_item("")
		_update_page_list_entry(i)
	if draft.page_count() > 0:
		_pages.select(clampi(selected_page, 0, draft.page_count() - 1))


func _update_page_list_entry(index: int) -> void:
	if index < 0 or index >= _pages.item_count:
		return
	var entry := draft.page(index)
	var heading := str(entry.get("heading", ""))
	var marks := ""
	if entry.get("illustration") is String:
		marks += "  [plate]"
	if draft.notes.has(str(entry.get("id", ""))):
		marks += "  [note]"
	_pages.set_item_text(index, "%s. %s%s" % [str(entry.get("page_number", "?")), heading if not heading.is_empty() else "(no heading)", marks])
	_pages.set_item_tooltip(index, str(entry.get("id", "")))


func _fill_page() -> void:
	_filling = true
	var entry := draft.page(selected_page)
	_page_title.text = "Page %d of %d" % [selected_page + 1, draft.page_count()]
	_page_id.text = str(entry.get("id", ""))
	_heading.text = str(entry.get("heading", ""))
	# Only replace the text box when it differs, so the caret stays put while typing.
	var body := str(entry.get("body", ""))
	if _body.text != body:
		_body.text = body
	var illustration: Variant = entry.get("illustration")
	var source := draft.artwork_source(str(entry.get("id", "")))
	if illustration is String:
		_art_label.text = "Illustration: %s%s" % [illustration, ("\n  from " + source) if not source.is_empty() else ""]
	else:
		_art_label.text = "No illustration"
	_art_remove.disabled = not illustration is String
	_caption.editable = illustration is String
	_caption.text = str(entry.get("caption", ""))
	var refs: Variant = entry.get("linked_scripture")
	_scripture.text = ", ".join(PackedStringArray(refs)) if refs is Array else ""
	_page_note.text = str(draft.notes.get(str(entry.get("id", "")), ""))
	_filling = false


func select_page(index: int) -> void:
	if index < 0 or index >= draft.page_count():
		return
	selected_page = index
	if _pages.item_count > index:
		_pages.select(index)
	_fill_page()
	if reader.is_open() and _preview_book != null and reader.current_page_index() != index:
		_open_preview()


func add_page() -> void:
	selected_page = draft.add_page(selected_page)
	_after_page_change()


func move_page(step: int) -> void:
	if draft.move_page(selected_page, selected_page + step):
		selected_page += step
		_after_page_change()


func _confirm_remove_page() -> void:
	if draft.page_count() <= 1:
		_show_message("Remove page", "A document needs at least one page.")
		return
	_ask("Remove page %d (%s) and its text? This cannot be undone except by not saving." % [
		selected_page + 1, draft.page(selected_page).get("id", "")], remove_page)


func remove_page() -> void:
	if draft.remove_page(selected_page):
		selected_page = clampi(selected_page, 0, draft.page_count() - 1)
		_after_page_change()


func renumber_pages() -> void:
	draft.renumber()
	draft.dirty = true
	_after_page_change()


func _after_page_change() -> void:
	_fill_pages()
	_fill_page()
	_update_status()
	refresh_checks_and_preview()


## Uses `source` (an image file anywhere on this computer) for the selected page.
func attach_artwork(source: String) -> void:
	var problem := BookmakerChecks.artwork_problem(source)
	if not problem.is_empty():
		_show_message("Artwork not attached", problem)
		return
	draft.attach_artwork(selected_page, source)
	_art_textures.erase(source)
	_after_page_change()


# --- Checks and preview ---------------------------------------------------------

func refresh_checks_and_preview() -> void:
	problems = BookmakerChecks.run(draft)
	_problem_list.clear()
	for p in problems:
		var where := ("Page %d: " % (p.page + 1)) if p.page >= 0 else ""
		var index := _problem_list.add_item("%s — %s%s" % [p.level.to_upper(), where, p.text])
		_problem_list.set_item_tooltip(index, "%s — %s%s" % [p.level.to_upper(), where, p.text])
		_problem_list.set_item_custom_fg_color(index, LEVEL_COLOURS[p.level])
	if problems.is_empty():
		_problem_list.add_item("No problems found.")
	var errors := BookmakerChecks.count(problems, BookmakerChecks.ERROR)
	var warnings := BookmakerChecks.count(problems, BookmakerChecks.WARNING)
	_tabs.set_tab_title(1, "Problems (%d errors, %d warnings)" % [errors, warnings] if errors + warnings > 0 else "Problems")
	_open_preview()
	_update_status()


## Builds the preview book with the game's loader and shows it in the game's reader.
func _open_preview() -> void:
	var data := draft.export_dictionary()
	for entry: Variant in data.get("pages", []):
		if entry is Dictionary and entry.get("illustration") is String and not ResourceLoader.exists(entry["illustration"], "Texture2D") \
				and not draft.artwork_source(str(entry.get("id", ""))).is_empty():
			entry["illustration"] = BookmakerChecks.STAND_IN
	var loaded := BookLoader.parse_dictionary(data, "preview")
	if not loaded.is_ok():
		_preview_book = null
		reader.hide()
		_preview_message.text = "The game would not open this document yet, so there is no preview. See Problems."
		return
	_preview_message.text = ""
	_preview_book = loaded.book
	var page_id := StringName(str(draft.page(selected_page).get("id", "")))
	reader.open_book(_preview_book, page_id, "Preview", "the preview")
	_show_unimported_art()


## The stand-in picture is the loader's; the reader is shown the author's own artwork.
func _show_unimported_art() -> void:
	if _preview_book == null or not reader.is_open():
		return
	var page_id := String(reader.current_page().id)
	var source := draft.artwork_source(page_id)
	var target: Variant = draft.page(draft.pages().find_custom(func(p: Variant) -> bool: return p is Dictionary and str(p.get("id")) == page_id)).get("illustration")
	if source.is_empty() or (target is String and ResourceLoader.exists(target, "Texture2D")):
		return
	if not _art_textures.has(source):
		var image := BookmakerChecks.load_image(source)
		_art_textures[source] = ImageTexture.create_from_image(image) if image != null else null
	reader._illustration.texture = _art_textures[source]


func _apply_preview_size() -> void:
	var chosen := PREVIEW_SIZES[maxi(_size_option.selected, 0)]
	_preview_viewport.size = chosen
	_preview_container.size = chosen
	_fit_preview()


func _fit_preview() -> void:
	var chosen := Vector2(_preview_viewport.size)
	var available := _preview_frame.size
	if available.x <= 0.0 or available.y <= 0.0:
		return
	var factor := minf(available.x / chosen.x, available.y / chosen.y)
	_preview_container.scale = Vector2(factor, factor)
	_preview_container.position = ((available - chosen * factor) / 2.0).floor()


## For each page, the reader text sizes at which the page must be scrolled to be
## read, at the chosen window size. Measured in the game's reader itself.
func check_overflow() -> Dictionary:
	var report := {}
	if _preview_book == null:
		_overflow_label.text = "No preview: fix the errors first."
		return report
	var keep_page := selected_page
	var keep_step: int = reader._font_step
	var sizes := BookReader.BODY_FONT_SIZES
	var lines: PackedStringArray = []
	for i in _preview_book.page_count():
		reader.open_book(_preview_book, _preview_book.pages[i].id, "Preview", "the preview")
		var scrolling: PackedInt32Array = []
		for step in sizes.size():
			reader._font_step = step
			reader._apply_font_size()
			await get_tree().process_frame
			await get_tree().process_frame
			var bar := reader._scroll.get_v_scroll_bar()
			if bar.max_value - reader._scroll.size.y > 1.0:
				scrolling.append(sizes[step])
		report[String(_preview_book.pages[i].id)] = scrolling
		var page := _preview_book.pages[i]
		if scrolling.is_empty():
			lines.append("Page %d fits at every text size." % page.page_number)
		elif scrolling.size() == sizes.size():
			lines.append("Page %d scrolls at every text size." % page.page_number)
		else:
			lines.append("Page %d scrolls from text size %d (of %s)." % [page.page_number, scrolling[0], ", ".join(Array(sizes).map(func(s: int) -> String: return str(s)))])
	reader._font_step = keep_step
	reader._apply_font_size()
	selected_page = keep_page
	_open_preview()
	var chosen := PREVIEW_SIZES[maxi(_size_option.selected, 0)]
	_overflow_label.text = "At %d×%d: %s Scrolling is normal in the game's reader; this shows where a page stops fitting on one screen. Default text size is %d." % [
		chosen.x, chosen.y, " ".join(lines), sizes[BookReader.DEFAULT_FONT_STEP]]
	return report


# --- Files ----------------------------------------------------------------------

func save() -> bool:
	if draft.draft_path.is_empty():
		_choose_save_as()
		return false
	var errors: PackedStringArray = []
	var ok := BookmakerFiles.save_draft(draft, errors)
	_report("Saved " + draft.draft_path if ok else "", errors)
	return ok


func save_as(path: String) -> bool:
	var errors: PackedStringArray = []
	var ok := BookmakerFiles.save_draft_as(draft, path, errors)
	_report("Saved as " + draft.draft_path if ok else "", errors)
	return ok


func export_to(folder: String) -> String:
	var errors: PackedStringArray = []
	var path := BookmakerFiles.export_to(draft, folder, errors)
	if not path.is_empty():
		last_export = path
		_export_log.text = "Exported %s\n(%s)\n\n%s" % [path, ProjectSettings.globalize_path(path), FileAccess.get_file_as_string(path.get_base_dir() + "/" + BookmakerFiles.CHECKLIST)]
		_tabs.current_tab = 2
	_report("Exported " + path if not path.is_empty() else "", errors)
	return path


func stage_last_export() -> PackedStringArray:
	if last_export.is_empty():
		_report("", ["Export first: staging copies the artwork of the last export."])
		return []
	var errors: PackedStringArray = []
	var staged := BookmakerFiles.stage_for_trial(last_export, errors)
	if errors.is_empty():
		_export_log.text = "Staged %d picture(s) for a trial:\n%s\n\nNow run, from the repository folder:\n%s\n\n%s" % [
			staged.size(), "\n".join(staged), "\n".join(BookmakerFiles.trial_commands(last_export)), _export_log.text]
		_tabs.current_tab = 2
	_report("Staged %d picture(s); see Export for the commands." % staged.size() if errors.is_empty() else "", errors)
	return staged


func open_draft(path: String) -> bool:
	var errors: PackedStringArray = []
	var opened := BookmakerDraft.open_draft(path, errors)
	if opened != null:
		set_draft(opened)
	_report("Opened " + path if opened != null else "", errors)
	return opened != null


func import_document(path: String) -> bool:
	var errors: PackedStringArray = []
	var imported := BookmakerDraft.import_document(path, errors)
	if imported != null:
		set_draft(imported)
	_report("Imported %s (read only; Save as makes a draft of it)" % path if imported != null else "", errors)
	return imported != null


func _choose_draft_to_open() -> void:
	_pick(FileDialog.FILE_MODE_OPEN_FILE, ["*.bookmaker.json ; Bookmaker drafts"], BookmakerFiles.drafts_dir, open_draft)


func _choose_document_to_import() -> void:
	_pick(FileDialog.FILE_MODE_OPEN_FILE, ["*.json ; Game documents"], "res://content/books/", import_document)


func _choose_save_as() -> void:
	DirAccess.make_dir_recursive_absolute(BookmakerFiles.drafts_dir)
	_pick(FileDialog.FILE_MODE_SAVE_FILE, ["*.bookmaker.json ; Bookmaker drafts"], BookmakerFiles.suggest_draft_path(draft), save_as)


func _choose_export_folder() -> void:
	var suggested := BookmakerFiles.suggest_export_folder(draft)
	DirAccess.make_dir_recursive_absolute(suggested)
	_pick(FileDialog.FILE_MODE_OPEN_DIR, [], suggested, export_to)


func _choose_artwork() -> void:
	_pick(FileDialog.FILE_MODE_OPEN_FILE, ["*.png, *.jpg, *.jpeg, *.webp, *.svg ; Pictures"], OS.get_system_dir(OS.SYSTEM_DIR_PICTURES), attach_artwork)


func _pick(mode: FileDialog.FileMode, filters: PackedStringArray, start: String, then: Callable) -> void:
	_file_dialog.file_mode = mode
	_file_dialog.filters = filters
	var global := ProjectSettings.globalize_path(start)
	if mode == FileDialog.FILE_MODE_SAVE_FILE:
		_file_dialog.current_path = global
	else:
		_file_dialog.current_dir = global if DirAccess.dir_exists_absolute(global) else global.get_base_dir()
	for connection in _file_dialog.file_selected.get_connections():
		_file_dialog.file_selected.disconnect(connection["callable"])
	for connection in _file_dialog.dir_selected.get_connections():
		_file_dialog.dir_selected.disconnect(connection["callable"])
	_file_dialog.file_selected.connect(then, CONNECT_ONE_SHOT)
	_file_dialog.dir_selected.connect(then, CONNECT_ONE_SHOT)
	_file_dialog.popup_centered()


## Runs `action`, first asking to discard unsaved changes when there are some.
func _guard_unsaved(action: Callable) -> void:
	if draft == null or not draft.dirty:
		action.call()
		return
	_ask("This draft has unsaved changes. Discard them?", action)


func _ask(question: String, action: Callable) -> void:
	if confirm_automatically:
		action.call()
		return
	_pending_action = action
	_confirm.dialog_text = question
	_confirm.popup_centered()


func _report(success: String, errors: PackedStringArray) -> void:
	last_messages = errors.duplicate()
	if not errors.is_empty():
		_show_message("Not done", "\n\n".join(errors))
		_status.text = errors[0]
		return
	if not success.is_empty():
		last_messages.append(success)
	_update_status(success)


func _show_message(title: String, text: String) -> void:
	if confirm_automatically:
		return
	_message.title = title
	_message.dialog_text = text
	_message.popup_centered()


func _update_status(extra := "") -> void:
	if _status == null or draft == null:
		return
	var file := draft.draft_path if not draft.draft_path.is_empty() else ("not saved yet (imported from %s)" % draft.imported_from if not draft.imported_from.is_empty() else "not saved yet")
	_status.text = "%s%s  ·  %s  ·  %s%s" % [
		draft.doc_id(), " (unsaved changes)" if draft.dirty else "", TYPE_NAMES.get(draft.doc_type(), draft.doc_type()), file,
		("  ·  " + extra) if not extra.is_empty() else ""]
	_save_button.disabled = draft.draft_path.is_empty()


static func split_list(text: String) -> Array:
	var out: Array = []
	for part in text.split(","):
		var item := part.strip_edges()
		if not item.is_empty():
			out.append(item)
	return out
