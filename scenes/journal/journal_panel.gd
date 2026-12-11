class_name JournalPanel
extends Control
## Build 024: the intern's journal, as a full-screen notebook a host opens over its own
## view and closes back to it. Every change goes through JournalState; references are
## offered and checked by the host's JournalReferences. The panel never touches game
## state and never saves: the host listens to JournalState.changed (see journal_demo).
##
## Layout: a list of notes beside the open note; below NARROW_WIDTH only one of the two
## shows at a time (the note has "◂ Notes"). Keys: Ctrl+N new note, Ctrl+Enter keep,
## Escape steps back (a question, the picker, the editor — keeping what was typed —
## then the journal). Leaving the editor in any way keeps what was typed; only
## "Discard changes…" loses it, and asks first.

signal closed
## The player asked to open an available reference. The host shows it and, when done,
## calls reopen() so the journal returns to the same note and place.
signal open_requested(reference: JournalState.Reference)

const NARROW_WIDTH := 960.0
const PAPER := Color(0.95, 0.92, 0.84)
const INK := Color(0.2, 0.15, 0.1)
const FADED_INK := Color(0.42, 0.36, 0.3)
const RULE := Color(0.62, 0.72, 0.82, 0.35)
const MARGIN_RULE := Color(0.78, 0.38, 0.34, 0.45)
const COVER := Color(0.24, 0.29, 0.22)

var journal: JournalState
var references: JournalReferences
## The host's current day, for dating entries.
var day := 1
## Inquiries the player may file a note under: [{"id": StringName, "label": String}].
var inquiries: Array[Dictionary] = []
var notice := ""

var list: ItemList
var search_field: LineEdit
var order_button: Button
var filter_button: OptionButton
var set_aside_button: Button
var new_button: Button
var close_button: Button
var status_label: Label
var columns: HBoxContainer
var list_column: VBoxContainer
var page: Control
var page_column: VBoxContainer
var back_to_list: Button
var empty_label: Label

# Reading
var reader: VBoxContainer
var heading_label: Label
var meta_label: Label
var body_scroll: ScrollContainer
var body_label: Label
var reference_box: VBoxContainer
var edit_button: Button
var set_aside_entry_button: Button
var restore_button: Button
var purge_button: Button

# Editing
var editor: VBoxContainer
var heading_field: LineEdit
var case_button: OptionButton
var body_field: TextEdit
var count_label: Label
var edit_reference_box: VBoxContainer
var attach_button: Button
var keep_button: Button
var discard_button: Button

# Picker and question
var picker: PanelContainer
var picker_kind: OptionButton
var picker_list: ItemList
var picker_verses: HBoxContainer
var picker_first: SpinBox
var picker_last: SpinBox
var picker_message: Label
var picker_attach: Button
var picker_cancel: Button
var blocker: ColorRect
var question: PanelContainer
var question_label: Label
var question_yes: Button
var question_no: Button
var _question_action: Callable
var _picker_candidates: Array[JournalReferences.Candidate] = []
var _listed: Array[JournalState.Entry] = []
var _narrow_showing_page := false
## Controls sized for touch: control -> [base font size, base minimum height].
var _sized: Dictionary[int, Array] = {}
var touch_scale := 1.0
var _refreshing := false


func _ready() -> void:
	_build()
	resized.connect(_layout)
	hide()


## Opens the journal where it was left. `cite`, if given, starts a new note with that
## reference attached (the player pressed "Note this"); `file_under` files it.
func open(p_journal: JournalState, p_references: JournalReferences, p_day: int, p_inquiries: Array[Dictionary] = [],
		cite: JournalState.Reference = null, file_under: StringName = &"") -> void:
	journal = p_journal
	references = p_references
	day = p_day
	inquiries = p_inquiries
	notice = ""
	show()
	if cite != null and not journal.is_editing():
		var label := _inquiry_label(file_under)
		if journal.new_entry(day, file_under, label) != &"":
			var refusal := references.attach(journal, cite.kind, cite.target, day)
			if not refusal.is_empty():
				notice = "Not attached: %s." % refusal
		else:
			notice = "The journal is full: set aside and delete old notes to make room." if journal.is_full() else ""
	_narrow_showing_page = journal.view_entry != &""
	await reopen()


## Shows the journal again at the saved note, scroll and caret (after a reference was
## opened, or a relaunch).
func reopen() -> void:
	show()
	_refresh()
	var scroll := journal.view_scroll
	var caret := journal.view_caret
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(body_scroll):
		return
	if journal.is_editing():
		var line := 0
		var column := caret
		var lines := body_field.text.split("\n")
		while line < lines.size() - 1 and column > lines[line].length():
			column -= lines[line].length() + 1
			line += 1
		body_field.set_caret_line(line)
		body_field.set_caret_column(clampi(column, 0, lines[line].length() if line < lines.size() else 0))
		body_field.scroll_vertical = scroll
		body_field.grab_focus()
	else:
		body_scroll.scroll_vertical = int(scroll)
		if list.item_count > 0 and not _is_narrow():
			list.grab_focus()


func close() -> void:
	if journal and journal.is_editing():
		_remember_place()
		journal.keep_draft(day)
	hide()
	closed.emit()


# --- Actions ---------------------------------------------------------------------------

func new_note() -> void:
	if journal.is_editing():
		keep_changes()
	if journal.is_full():
		_say("The journal is full (%d notes). Delete notes you have set aside to make room." % JournalState.MAX_ENTRIES)
		return
	var filed := journal.filter if journal.filter != JournalState.FILTER_ALL and journal.filter != JournalState.FILTER_UNFILED else &""
	journal.set_showing_set_aside(false)
	journal.new_entry(day, filed, _inquiry_label(filed))
	_narrow_showing_page = true
	_refresh()
	heading_field.grab_focus.call_deferred()


func edit_selected() -> void:
	if journal.view_entry != &"" and journal.begin_edit(journal.view_entry):
		_narrow_showing_page = true
		journal.view_caret = 0
		_refresh()
		body_field.grab_focus.call_deferred()


## Leaves the editor keeping everything typed.
func keep_changes() -> void:
	if not journal.is_editing():
		return
	var was_new := journal.draft_is_new
	var entry_id := journal.draft.id
	journal.keep_draft(day)
	_say("Kept." if journal.entry(entry_id) != null else ("Nothing written; the blank page was not kept." if was_new else ""))
	_refresh()


func discard_changes() -> void:
	if not journal.is_editing():
		return
	if not journal.draft_changed() and not journal.draft_is_new:
		journal.discard_draft()
		_refresh()
		return
	ask("Discard what you changed in this note since you began editing it? This cannot be undone." if not journal.draft_is_new
		else "Discard this new note? What you wrote in it will be lost.", "Discard", func() -> void:
			journal.discard_draft()
			_say("Changes discarded.")
			_refresh())


func set_aside_selected() -> void:
	var target := journal.entry(journal.view_entry)
	if target == null:
		return
	journal.set_aside(target.id, day)
	_say("\"%s\" was set aside. It can be restored from Set aside." % target.title())
	_narrow_showing_page = false
	_refresh()


func restore_selected() -> void:
	var target := journal.entry(journal.view_entry)
	if target and journal.restore(target.id):
		journal.set_showing_set_aside(false)
		journal.view_entry = target.id
		_say("Restored.")
		_refresh()


func purge_selected() -> void:
	var target := journal.entry(journal.view_entry)
	if target == null or not target.set_aside:
		return
	ask("Delete \"%s\" for good? It cannot be restored." % target.title(), "Delete for good", func() -> void:
		journal.purge(target.id)
		journal.view_entry = &""
		_narrow_showing_page = false
		_say("Deleted.")
		_refresh())


func open_reference(reference: JournalState.Reference) -> void:
	var resolution := references.resolve(reference)
	if not resolution.is_available():
		_say(resolution.reason)
		return
	_remember_place()
	open_requested.emit(reference)


func ask(text: String, confirm_label: String, action: Callable) -> void:
	question_label.text = text
	question_yes.text = confirm_label
	_question_action = action
	question.show()
	_update_blocker()
	_centre(question)
	question_no.grab_focus.call_deferred()


func _answer(yes: bool) -> void:
	question.hide()
	_update_blocker()
	var action := _question_action
	_question_action = Callable()
	if yes and action.is_valid():
		action.call()


# --- Picker ----------------------------------------------------------------------------

func open_picker() -> void:
	if not journal.is_editing():
		return
	picker_kind.clear()
	var kinds := references.kinds_offered()
	for kind in kinds:
		picker_kind.add_item(references.title_of(kind))
		picker_kind.set_item_metadata(picker_kind.item_count - 1, kind)
	picker_message.text = "Choose what this note refers to. Only what you have read, looked at or met is listed."
	if kinds.is_empty():
		picker_message.text = "Nothing can be attached here."
	picker.show()
	_update_blocker()
	_picker_kind_chosen(0)
	_centre(picker)
	picker_list.grab_focus.call_deferred()


func _picker_kind() -> StringName:
	return picker_kind.get_item_metadata(picker_kind.selected) if picker_kind.selected >= 0 else &""


func _picker_kind_chosen(_index: int) -> void:
	picker_list.clear()
	var kind := _picker_kind()
	_picker_candidates = references.candidates(kind) if kind != &"" else ([] as Array[JournalReferences.Candidate])
	for candidate in _picker_candidates:
		var already := journal.draft.has_reference(candidate.kind, candidate.target)
		picker_list.add_item(("✓ " if already else "") + candidate.label)
	if _picker_candidates.is_empty() and kind != &"":
		picker_list.add_item("(nothing of this kind yet)")
		picker_list.set_item_disabled(0, true)
	picker_verses.visible = kind == JournalState.KIND_PASSAGE
	_picker_selection_changed()
	_centre(picker)


func _picker_selection_changed(_a: Variant = null, _b: Variant = null) -> void:
	var selected := picker_list.get_selected_items()
	picker_attach.disabled = selected.is_empty() or _picker_candidates.is_empty()
	if _picker_kind() == JournalState.KIND_PASSAGE and selected.size() == 1 and not _picker_candidates.is_empty():
		var length := references.passage_length(_picker_candidates[selected[0]].target)
		picker_first.max_value = maxi(length, 1)
		picker_last.max_value = maxi(length, 1)
		picker_first.value = 1
		picker_last.value = maxi(length, 1)
	picker_first.editable = selected.size() == 1
	picker_last.editable = selected.size() == 1


func attach_selected() -> void:
	var attached := 0
	var refusals: PackedStringArray = []
	var kind := _picker_kind()
	for index in picker_list.get_selected_items():
		if index >= _picker_candidates.size():
			continue
		var target := _picker_candidates[index].target
		if kind == JournalState.KIND_PASSAGE and picker_list.get_selected_items().size() == 1:
			target = references.narrow_passage(target, int(picker_first.value), int(picker_last.value))
		var refusal := references.attach(journal, kind, target, day)
		if refusal.is_empty():
			attached += 1
		else:
			refusals.append(refusal)
	picker.hide()
	_update_blocker()
	_say("Attached %d." % attached if refusals.is_empty() else "Attached %d; not attached: %s." % [attached, "; ".join(refusals)])
	_refresh()
	attach_button.grab_focus.call_deferred()


# --- Input -----------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key := event as InputEventKey
	if key.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		step_back()
	elif key.ctrl_pressed and key.keycode == KEY_N:
		get_viewport().set_input_as_handled()
		new_note()


func _input(event: InputEvent) -> void:
	# Ctrl+Enter inside the body field (which would otherwise take the newline).
	if visible and event is InputEventKey and event.pressed and (event as InputEventKey).ctrl_pressed \
			and ((event as InputEventKey).keycode == KEY_ENTER or (event as InputEventKey).keycode == KEY_KP_ENTER) \
			and journal and journal.is_editing() and not picker.visible and not question.visible:
		get_viewport().set_input_as_handled()
		keep_changes()


## Escape / back: one step at a time, never losing typed text.
func step_back() -> void:
	if question.visible:
		_answer(false)
	elif picker.visible:
		picker.hide()
		_update_blocker()
	elif journal.is_editing():
		keep_changes()
	elif _is_narrow() and _narrow_showing_page:
		_narrow_showing_page = false
		_layout()
	else:
		close()


# --- Refresh ---------------------------------------------------------------------------

func _refresh() -> void:
	if journal == null:
		return
	_refreshing = true
	order_button.text = "Order: by date" if journal.order == JournalState.ORDER_CHRONOLOGICAL else "Order: index A–Z"
	set_aside_button.text = "Back to notes" if journal.showing_set_aside else "Set aside (%d)" % (journal.entries.size() - journal.kept_count())
	_refresh_filter()
	filter_button.disabled = journal.showing_set_aside
	order_button.disabled = journal.showing_set_aside
	new_button.disabled = journal.is_full()
	_listed = journal.listed(search_field.text)
	list.clear()
	var selected := -1
	for candidate in _listed:
		var shown := journal.draft if journal.is_editing(candidate.id) else candidate
		var line := "%s  ·  %s%s" % [shown.title(), CalendarText.weekday(candidate.created_day),
			("  ·  " + _filed_label(candidate)) if candidate.case_id != &"" else ""]
		if candidate.references.size() > 0:
			line += "  ·  %d ref." % candidate.references.size()
		if journal.is_editing(candidate.id):
			line = "✎ " + line
		list.add_item(line)
		if candidate.id == journal.view_entry:
			selected = list.item_count - 1
	if selected >= 0:
		list.select(selected)
		list.ensure_current_is_visible()
	var current := journal.entry(journal.view_entry)
	if current != null and current.set_aside != journal.showing_set_aside:
		current = null
	empty_label.visible = current == null and not journal.is_editing()
	empty_label.text = _empty_text()
	if journal.is_editing():
		_show_editor()
	elif current != null:
		_show_reader(current)
	else:
		reader.hide()
		editor.hide()
	status_label.text = notice
	_refreshing = false
	_layout()


func _empty_text() -> String:
	if journal.showing_set_aside:
		return "Nothing set aside." if _listed.is_empty() else "Choose a note to restore or delete it."
	if journal.kept_count() == 0:
		return "Your own pages. Write down whatever you notice, remember, suspect or mean to come back to.\n\nNew note (Ctrl+N) to begin."
	return "Choose a note from the list." if not _listed.is_empty() else "No notes here."


func _refresh_filter() -> void:
	filter_button.clear()
	filter_button.add_item("All notes")
	filter_button.set_item_metadata(0, JournalState.FILTER_ALL)
	filter_button.add_item("Not filed under an inquiry")
	filter_button.set_item_metadata(1, JournalState.FILTER_UNFILED)
	var seen := {}
	for inquiry in inquiries:
		seen[inquiry["id"]] = true
		filter_button.add_item("Inquiry: " + str(inquiry["label"]))
		filter_button.set_item_metadata(filter_button.item_count - 1, inquiry["id"])
	var filed := journal.filed_cases()
	for case_id: StringName in filed:
		if not seen.has(case_id):
			seen[case_id] = true
			filter_button.add_item("Inquiry: " + str(filed[case_id]))
			filter_button.set_item_metadata(filter_button.item_count - 1, case_id)
	if not seen.has(journal.filter) and journal.filter != JournalState.FILTER_ALL and journal.filter != JournalState.FILTER_UNFILED:
		journal.filter = JournalState.FILTER_ALL
	for i in filter_button.item_count:
		if filter_button.get_item_metadata(i) == journal.filter:
			filter_button.select(i)


func _show_reader(entry: JournalState.Entry) -> void:
	editor.hide()
	reader.show()
	heading_label.text = entry.title()
	# Build 029 (#81): weekdays, never an accumulating day number.
	var meta := "Written on %s" % CalendarText.weekday(entry.created_day)
	if entry.edited_day != entry.created_day or entry.revisions > 1:
		meta += ", last changed on %s" % CalendarText.weekday(entry.edited_day)
	if entry.case_id != &"":
		meta += "  ·  Filed under: " + _filed_label(entry)
	if entry.set_aside:
		meta += "  ·  Set aside on %s" % CalendarText.weekday(entry.set_aside_day)
	meta_label.text = meta
	body_label.text = entry.body if not entry.body.is_empty() else "(nothing written)"
	_fill_references(reference_box, entry.references, false)
	edit_button.visible = not entry.set_aside
	set_aside_entry_button.visible = not entry.set_aside
	restore_button.visible = entry.set_aside
	purge_button.visible = entry.set_aside


func _show_editor() -> void:
	reader.hide()
	editor.show()
	var draft := journal.draft
	if heading_field.text != draft.heading:
		heading_field.text = draft.heading
	if body_field.text != draft.body:
		body_field.text = draft.body
	case_button.clear()
	case_button.add_item("Not filed under an inquiry")
	case_button.set_item_metadata(0, &"")
	var found := draft.case_id == &""
	for inquiry in inquiries:
		case_button.add_item(str(inquiry["label"]))
		case_button.set_item_metadata(case_button.item_count - 1, inquiry["id"])
		if inquiry["id"] == draft.case_id:
			case_button.select(case_button.item_count - 1)
			found = true
	if not found:
		case_button.add_item(draft.case_label + " (no longer listed)")
		case_button.set_item_metadata(case_button.item_count - 1, draft.case_id)
		case_button.select(case_button.item_count - 1)
	if draft.case_id == &"":
		case_button.select(0)
	_update_count()
	_fill_references(edit_reference_box, draft.references, true)
	attach_button.disabled = draft.references.size() >= JournalState.MAX_REFERENCES or references.kinds_offered().is_empty()


func _update_count() -> void:
	count_label.text = "%d / %d characters" % [journal.draft.body.length(), JournalState.MAX_BODY]


func _fill_references(box: VBoxContainer, refs: Array[JournalState.Reference], editing: bool) -> void:
	for child in box.get_children():
		for grandchild in child.get_children():
			_sized.erase(grandchild.get_instance_id())
		_sized.erase(child.get_instance_id())
		box.remove_child(child)
		child.queue_free()
	var title := _ink_label(box, "ReferencesTitle", 17)
	title.text = "References" if not refs.is_empty() else ("No references attached." if editing else "")
	title.add_theme_color_override("font_color", FADED_INK)
	for reference in refs:
		var resolution := references.resolve(reference)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)
		var text := _ink_label(row, "Reference", 18)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_theme_color_override("font_color", INK if resolution.is_available() else FADED_INK)
		text.text = "%s  [%s]" % [resolution.label, _kind_word(reference.kind)]
		if not resolution.is_available():
			text.text += "\n" + resolution.reason
		if editing:
			var remove := _button(row, "Remove", "Remove", func() -> void:
				journal.remove_draft_reference(reference.kind, reference.target)
				_refresh())
			remove.tooltip_text = "Take this reference off the note (the source is not affected)."
		else:
			var open := _button(row, "Open", "Open", func() -> void: open_reference(reference))
			open.disabled = not resolution.is_available()
			open.tooltip_text = resolution.reason if not resolution.is_available() else "Read it, then come back here."


static func _kind_word(kind: StringName) -> String:
	match kind:
		JournalState.KIND_PAGE: return "page"
		JournalState.KIND_PASSAGE: return "Scripture"
		JournalState.KIND_FACE: return "object"
		JournalState.KIND_PLACE: return "place"
		JournalState.KIND_PERSON: return "person"
		JournalState.KIND_CONVERSATION: return "conversation"
	return String(kind)


func _filed_label(entry: JournalState.Entry) -> String:
	var current := _inquiry_label(entry.case_id)
	return current if not current.is_empty() else entry.case_label


func _inquiry_label(case_id: StringName) -> String:
	for inquiry in inquiries:
		if inquiry["id"] == case_id:
			return str(inquiry["label"])
	return ""


func _say(text: String) -> void:
	notice = text
	if status_label:
		status_label.text = text


func _remember_place() -> void:
	if journal.is_editing():
		var caret := 0
		var lines := body_field.text.split("\n")
		for i in mini(body_field.get_caret_line(), lines.size()):
			caret += lines[i].length() + 1
		caret += body_field.get_caret_column()
		journal.set_view(journal.draft.id, body_field.scroll_vertical, caret)
	elif journal.view_entry != &"":
		journal.set_view(journal.view_entry, body_scroll.scroll_vertical, 0)


# --- Signals from the controls ---------------------------------------------------------

func _on_list_selected(index: int) -> void:
	if _refreshing or index < 0 or index >= _listed.size():
		return
	var target := _listed[index]
	if journal.is_editing() and journal.draft.id != target.id:
		keep_changes()
	journal.set_view(target.id, 0.0, 0)
	_narrow_showing_page = true
	_refresh()


func _on_list_activated(index: int) -> void:
	_on_list_selected(index)
	if not journal.showing_set_aside:
		edit_selected()


func _on_heading_changed(text: String) -> void:
	if _refreshing or not journal.is_editing():
		return
	var kept := journal.set_draft_heading(text)
	if kept != text.strip_edges():
		_say("Headings are one line of at most %d characters." % JournalState.MAX_HEADING)


func _on_body_changed() -> void:
	if _refreshing or not journal.is_editing():
		return
	var kept := journal.set_draft_body(body_field.text)
	if kept != body_field.text:
		var line := body_field.get_caret_line()
		var column := body_field.get_caret_column()
		_refreshing = true
		body_field.text = kept
		body_field.set_caret_line(mini(line, body_field.get_line_count() - 1))
		body_field.set_caret_column(column)
		_refreshing = false
		_say("A note holds at most %d characters; the rest was not added." % JournalState.MAX_BODY if kept.length() >= JournalState.MAX_BODY
			else "Control characters are not kept.")
	_update_count()
	_remember_place()


func _on_case_chosen(index: int) -> void:
	if _refreshing or not journal.is_editing():
		return
	var case_id: StringName = case_button.get_item_metadata(index)
	journal.set_draft_case(case_id, _inquiry_label(case_id) if case_id != journal.draft.case_id else journal.draft.case_label)


func _on_search_changed(_text: String) -> void:
	_refresh()


func _toggle_order() -> void:
	journal.set_order(JournalState.ORDER_INDEX if journal.order == JournalState.ORDER_CHRONOLOGICAL else JournalState.ORDER_CHRONOLOGICAL)
	_refresh()


func _on_filter_chosen(index: int) -> void:
	if _refreshing:
		return
	journal.set_filter(filter_button.get_item_metadata(index))
	_refresh()


func _toggle_set_aside() -> void:
	if journal.is_editing():
		keep_changes()
	journal.set_showing_set_aside(not journal.showing_set_aside)
	journal.view_entry = &""
	_narrow_showing_page = false
	_refresh()


# --- Layout ----------------------------------------------------------------------------

## How much larger than designed the controls are drawn, so that a small or short
## window (where the stretched canvas is scaled down) still gets touch-sized targets.
func _wanted_scale() -> float:
	var viewport := get_viewport()
	var canvas := viewport.get_final_transform().get_scale().y if viewport else 1.0
	return clampf(1.0 / canvas, 1.0, 1.6) if canvas > 0.0 else 1.0


func _is_narrow() -> bool:
	return size.x / touch_scale < NARROW_WIDTH


func _apply_scale() -> void:
	var wanted := _wanted_scale()
	if is_equal_approx(wanted, touch_scale):
		return
	touch_scale = wanted
	for id: int in _sized:
		var control := instance_from_id(id) as Control
		if control == null:
			continue
		var base: Array = _sized[id]
		control.add_theme_font_size_override("font_size", roundi(base[0] * touch_scale))
		if base[1] > 0:
			control.custom_minimum_size.y = base[1] * touch_scale


func _size(control: Control, font_size := 20, height := 0.0) -> Control:
	_sized[control.get_instance_id()] = [font_size, height]
	control.add_theme_font_size_override("font_size", roundi(font_size * touch_scale))
	if height > 0:
		control.custom_minimum_size.y = height * touch_scale
	return control


func _layout() -> void:
	if columns == null:
		return
	_apply_scale()
	var narrow := _is_narrow()
	var showing_page := journal != null and (journal.is_editing() or (_narrow_showing_page and journal.entry(journal.view_entry) != null))
	list_column.visible = not narrow or not showing_page
	page.visible = not narrow or showing_page
	back_to_list.visible = narrow and showing_page
	list_column.custom_minimum_size.x = 0.0 if narrow else clampf(size.x * 0.3, 260.0, 400.0 * touch_scale)
	# Short windows: smaller body field so the buttons stay on screen.
	body_field.custom_minimum_size.y = clampf(size.y * 0.3, 90.0, 360.0)
	if picker.visible:
		_centre(picker)
	if question.visible:
		_centre(question)
	page.queue_redraw()


func _centre(panel: PanelContainer) -> void:
	panel.size = Vector2.ZERO
	var wanted := panel.get_combined_minimum_size()
	panel.size = Vector2(minf(maxf(wanted.x, 420.0), size.x - 24.0), minf(wanted.y, size.y - 24.0))
	panel.position = ((size - panel.size) / 2.0).floor()


func _draw_page() -> void:
	# Provisional notebook art: ruled paper with a margin line, drawn, not imported.
	var rect := Rect2(Vector2.ZERO, page.size)
	page.draw_rect(rect, PAPER)
	var y := 64.0
	while y < rect.size.y:
		page.draw_line(Vector2(0, y), Vector2(rect.size.x, y), RULE, 1.0)
		y += 30.0
	page.draw_line(Vector2(34, 0), Vector2(34, rect.size.y), MARGIN_RULE, 2.0)


# --- Construction ----------------------------------------------------------------------

func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var cover := ColorRect.new()
	cover.color = COVER
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(cover)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	margin.add_child(outer)

	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 6)
	bar.add_theme_constant_override("v_separation", 4)
	outer.add_child(bar)
	var title := Label.new()
	title.text = "My journal"
	_size(title, 24)
	title.add_theme_color_override("font_color", PAPER)
	bar.add_child(title)
	new_button = _button(bar, "NewNote", "New note", new_note)
	order_button = _button(bar, "Order", "Order", _toggle_order)
	filter_button = OptionButton.new()
	filter_button.name = "Filter"
	filter_button.custom_minimum_size.x = 200
	_size(filter_button, 20, 44)
	filter_button.clip_text = true
	filter_button.fit_to_longest_item = false
	filter_button.item_selected.connect(_on_filter_chosen)
	bar.add_child(filter_button)
	search_field = LineEdit.new()
	search_field.name = "Search"
	search_field.placeholder_text = "Search notes"
	search_field.custom_minimum_size.x = 170
	_size(search_field, 20, 44)
	search_field.clear_button_enabled = true
	search_field.text_changed.connect(_on_search_changed)
	bar.add_child(search_field)
	set_aside_button = _button(bar, "SetAsideToggle", "Set aside", _toggle_set_aside)
	close_button = _button(bar, "CloseJournal", "Close journal", close)

	columns = HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 10)
	outer.add_child(columns)
	list_column = VBoxContainer.new()
	list_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_column.size_flags_stretch_ratio = 0.45
	columns.add_child(list_column)
	list = ItemList.new()
	list.name = "Entries"
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.max_text_lines = 2
	list.auto_height = false
	list.item_selected.connect(_on_list_selected)
	list.item_activated.connect(_on_list_activated)
	_size(list, 19)
	list_column.add_child(list)

	page = Control.new()
	page.name = "Page"
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.clip_contents = true
	page.draw.connect(_draw_page)
	columns.add_child(page)
	var page_margin := MarginContainer.new()
	page_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page_margin.add_theme_constant_override("margin_left", 48)
	page_margin.add_theme_constant_override("margin_right", 16)
	page_margin.add_theme_constant_override("margin_top", 12)
	page_margin.add_theme_constant_override("margin_bottom", 12)
	page.add_child(page_margin)
	page_column = VBoxContainer.new()
	page_margin.add_child(page_column)
	back_to_list = _button(page_column, "BackToList", "◂ Notes", func() -> void:
		if journal.is_editing():
			keep_changes()
		_narrow_showing_page = false
		_layout())
	back_to_list.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	empty_label = _ink_label(page_column, "Empty", 18)
	empty_label.size_flags_vertical = Control.SIZE_EXPAND_FILL

	reader = VBoxContainer.new()
	reader.name = "Reader"
	reader.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_column.add_child(reader)
	heading_label = _ink_label(reader, "Heading", 24)
	meta_label = _ink_label(reader, "Meta", 15)
	meta_label.add_theme_color_override("font_color", FADED_INK)
	body_scroll = ScrollContainer.new()
	body_scroll.name = "BodyScroll"
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void:
		if not _refreshing and journal and not journal.is_editing() and visible:
			_remember_place())
	reader.add_child(body_scroll)
	var body_column := VBoxContainer.new()
	body_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_scroll.add_child(body_column)
	body_label = _ink_label(body_column, "Body", 19)
	body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reference_box = VBoxContainer.new()
	reference_box.name = "References"
	body_column.add_child(reference_box)
	var reader_buttons := HFlowContainer.new()
	reader.add_child(reader_buttons)
	edit_button = _button(reader_buttons, "Edit", "Edit", edit_selected)
	set_aside_entry_button = _button(reader_buttons, "SetAside", "Set aside", set_aside_selected)
	set_aside_entry_button.tooltip_text = "Moves the note to Set aside, where it can be restored."
	restore_button = _button(reader_buttons, "Restore", "Restore", restore_selected)
	purge_button = _button(reader_buttons, "Purge", "Delete for good…", purge_selected)

	editor = VBoxContainer.new()
	editor.name = "Editor"
	editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_column.add_child(editor)
	var edit_scroll := ScrollContainer.new()
	edit_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	edit_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	editor.add_child(edit_scroll)
	var edit_column := VBoxContainer.new()
	edit_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit_scroll.add_child(edit_column)
	heading_field = LineEdit.new()
	heading_field.name = "HeadingField"
	heading_field.placeholder_text = "Heading (optional)"
	heading_field.max_length = JournalState.MAX_HEADING
	_size(heading_field, 22, 44)
	_paper_field(heading_field)
	heading_field.text_changed.connect(_on_heading_changed)
	edit_column.add_child(heading_field)
	case_button = OptionButton.new()
	case_button.name = "FiledUnder"
	_size(case_button, 19, 44)
	case_button.clip_text = true
	case_button.fit_to_longest_item = false
	case_button.item_selected.connect(_on_case_chosen)
	edit_column.add_child(case_button)
	body_field = TextEdit.new()
	body_field.name = "BodyField"
	body_field.placeholder_text = "Write freely…"
	body_field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	body_field.custom_minimum_size.y = 200
	body_field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_field.virtual_keyboard_enabled = true
	_size(body_field, 20)
	_paper_field(body_field)
	body_field.text_changed.connect(_on_body_changed)
	body_field.caret_changed.connect(func() -> void:
		if not _refreshing and journal and journal.is_editing():
			_remember_place())
	edit_column.add_child(body_field)
	count_label = _ink_label(edit_column, "Count", 14)
	count_label.add_theme_color_override("font_color", FADED_INK)
	edit_reference_box = VBoxContainer.new()
	edit_reference_box.name = "EditReferences"
	edit_column.add_child(edit_reference_box)
	var edit_buttons := HFlowContainer.new()
	editor.add_child(edit_buttons)
	attach_button = _button(edit_buttons, "Attach", "Attach a reference…", open_picker)
	keep_button = _button(edit_buttons, "Keep", "Keep changes", keep_changes)
	keep_button.tooltip_text = "Ctrl+Enter. Leaving the note any other way keeps them too."
	discard_button = _button(edit_buttons, "Discard", "Discard changes…", discard_changes)

	status_label = Label.new()
	status_label.name = "Status"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_color_override("font_color", PAPER)
	_size(status_label, 18)
	outer.add_child(status_label)

	blocker = ColorRect.new()
	blocker.name = "Blocker"
	blocker.color = Color(0, 0, 0, 0.45)
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	blocker.hide()
	add_child(blocker)
	picker = _modal("Picker")
	var picker_column := VBoxContainer.new()
	picker.add_child(picker_column)
	picker_message = Label.new()
	picker_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	picker_message.custom_minimum_size.x = 380
	_size(picker_message, 19)
	picker_column.add_child(picker_message)
	picker_kind = OptionButton.new()
	picker_kind.name = "PickerKind"
	_size(picker_kind, 20, 44)
	picker_kind.item_selected.connect(_picker_kind_chosen)
	picker_column.add_child(picker_kind)
	picker_list = ItemList.new()
	picker_list.name = "PickerList"
	picker_list.select_mode = ItemList.SELECT_MULTI
	picker_list.custom_minimum_size = Vector2(380, 180)
	picker_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_size(picker_list, 19)
	picker_list.multi_selected.connect(_picker_selection_changed)
	picker_list.item_selected.connect(_picker_selection_changed)
	picker_column.add_child(picker_list)
	picker_verses = HBoxContainer.new()
	picker_column.add_child(picker_verses)
	var verses_label := Label.new()
	verses_label.text = "Verses"
	picker_verses.add_child(verses_label)
	picker_first = SpinBox.new()
	picker_first.min_value = 1
	_size(picker_first, 20, 44)
	picker_verses.add_child(picker_first)
	var to_label := Label.new()
	to_label.text = "to"
	picker_verses.add_child(to_label)
	picker_last = SpinBox.new()
	picker_last.min_value = 1
	_size(picker_last, 20, 44)
	picker_verses.add_child(picker_last)
	var picker_buttons := HBoxContainer.new()
	picker_column.add_child(picker_buttons)
	picker_attach = _button(picker_buttons, "PickerAttach", "Attach", attach_selected)
	picker_cancel = _button(picker_buttons, "PickerCancel", "Cancel", func() -> void:
		picker.hide()
		_update_blocker())

	question = _modal("Question")
	var question_column := VBoxContainer.new()
	question.add_child(question_column)
	question_label = Label.new()
	question_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question_label.custom_minimum_size.x = 360
	_size(question_label, 20)
	question_column.add_child(question_label)
	var question_buttons := HBoxContainer.new()
	question_column.add_child(question_buttons)
	question_no = _button(question_buttons, "QuestionNo", "Keep it", func() -> void: _answer(false))
	question_yes = _button(question_buttons, "QuestionYes", "Confirm", func() -> void: _answer(true))


## While a question or the picker is open, nothing behind it can be pressed.
func _update_blocker() -> void:
	blocker.visible = picker.visible or question.visible


func _paper_field(field: Control) -> void:
	for state in ["normal", "focus", "read_only"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(1, 0.99, 0.95, 0.92) if state != "read_only" else Color(0.9, 0.87, 0.8)
		style.set_border_width_all(2 if state == "focus" else 1)
		style.border_color = Color(0.36, 0.42, 0.55) if state == "focus" else Color(0.7, 0.64, 0.55)
		style.set_content_margin_all(8)
		field.add_theme_stylebox_override(state, style)
	for colour in ["font_color", "font_uneditable_color"]:
		field.add_theme_color_override(colour, INK)
	field.add_theme_color_override("font_placeholder_color", Color(0.5, 0.45, 0.4))
	field.add_theme_color_override("caret_color", INK)
	field.add_theme_color_override("selection_color", Color(0.62, 0.72, 0.86, 0.6))


func _ink_label(parent: Control, node_name: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_size(label, font_size)
	label.add_theme_color_override("font_color", INK)
	parent.add_child(label)
	return label


func _modal(node_name: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.15, 0.13, 0.98)
	style.set_border_width_all(2)
	style.border_color = Color(0.78, 0.72, 0.62)
	style.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", style)
	panel.hide()
	add_child(panel)
	return panel


func _button(parent: Control, node_name: String, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = label
	button.custom_minimum_size.x = 44
	_size(button, 20, 44)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
