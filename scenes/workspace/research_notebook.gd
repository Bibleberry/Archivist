class_name ResearchNotebook
extends Control
## The research notebook: the player's record of received inquiries. Modal like
## BookReader. It lists only what the player actually has: each received inquiry's
## question, who asked, whether it is open or resolved, the findings the player
## collected (editable while open), and any hints the player asked for. It never
## lists required evidence, unencountered material or connections.
##
## Several inquiries can be open at once. Exactly one (or none) is selected for
## research: the reader's "Add to findings" and the map's "Use in findings" go to
## it. The notebook says which, and each other open inquiry has a "Work on this
## inquiry" button. Selecting changes only where new research goes; every inquiry
## keeps its own findings, hints and status.
##
## Each open inquiry also says where its visitor is: gone home (ask them back by
## telephone), expected, at the door, or seated across the desk. The notebook never
## summons anyone; opened during a return consultation, closing it goes back there.
## Each inquiry shows its visitor's portrait. Visitors asked to come another time
## before their question was taken on are listed apart, under "Not yet heard", with
## how to reach them: their inquiries are not received, so nothing of the question,
## findings or hints appears for them.
##
## Resolved inquiries leave the working list for the completed-inquiries archive,
## reached by the "Completed" button beside Close (shown once anything is resolved).
## The archive keeps each one whole: who asked, the question, the findings presented
## (with "Look again" and "Read in the Bible" as before), the visitor's answer and any
## hints. Which list is shown is presentation only, never saved: the inquiry's own
## resolved status decides where it is listed.
##
## It renders from the session and emits requests; the office applies them and
## calls `refresh()`.

signal remove_evidence_requested(case_id: StringName, evidence_id: StringName)
## "Read in the Bible" on a collected passage (offered while `can_read_scripture`).
signal read_passage_requested(case_id: StringName, passage_id: StringName)
## "Look again" at a face of an artifact collected for `case_id`.
signal look_requested(case_id: StringName, view_id: StringName)
signal clear_location_requested(case_id: StringName)
signal hint_requested(case_id: StringName)
signal select_requested(case_id: StringName)
signal closed

const MAX_SHEET_WIDTH := 1100.0
const EDGE_MARGIN := 16
const EMPTY_TEXT := "No inquiries yet. When someone brings a question to the office, it will be recorded here."
const INK := Color(0.13, 0.1, 0.07)
const MUTED_INK := Color(0.38, 0.28, 0.18)
const SELECTED_TEXT := "Selected for research: pages you add and places you choose go to this inquiry."
const WORKING_TITLE := "Research Notebook"
const ARCHIVE_TITLE := "Completed Inquiries"
const ARCHIVE_INTRO := "Inquiries you have resolved, with the findings you presented and what was said."
const NOTHING_OPEN_TEXT := "No open inquiries just now. The inquiries you have resolved are kept under Completed."

var _summaries: Dictionary[StringName, FindingsSummary] = {}
## Whether collected passages offer "Read in the Bible" (the office sets it: only
## for the notebook opened at the desk, not during a consultation).
var can_read_scripture := false
var _hint_buttons: Dictionary[StringName, Button] = {}
var _presence_labels: Dictionary[StringName, Label] = {}
var _select_buttons: Dictionary[StringName, Button] = {}
var _portraits: Dictionary[StringName, CharacterPortrait] = {}
var _selected_style: StyleBoxFlat
## Showing the completed-inquiries archive rather than the working list.
var _archive := false
var _session: GameSession
var _archive_button: Button

@onready var _frame: MarginContainer = %Frame
@onready var _scroll: ScrollContainer = %Scroll
@onready var _entries: VBoxContainer = %Entries
@onready var _close_button: Button = %CloseButton
@onready var _title: Label = $Frame/Sheet/Layout/Header/Title


func _ready() -> void:
	hide()
	_close_button.pressed.connect(close)
	_archive_button = Button.new()
	_archive_button.name = "ArchiveButton"
	_archive_button.custom_minimum_size = Vector2(200, 64)
	_archive_button.hide()
	_archive_button.pressed.connect(func() -> void: show_archive(not _archive))
	_close_button.add_sibling(_archive_button)
	_close_button.get_parent().move_child(_archive_button, _close_button.get_index())
	resized.connect(_update_frame_margins)
	_update_frame_margins()


## `back_label` names where closing leads, e.g. back to a seated visitor. It opens on
## the working list, unless `keep_list` (coming back from something opened from it,
## such as "Look again"), when it shows the list it was showing.
func open_notebook(session: GameSession, back_label := "Close", keep_list := false) -> void:
	if not keep_list:
		_archive = false
	_close_button.text = back_label
	_close_button.accessibility_name = "Close the notebook" if back_label == "Close" else back_label
	show()
	refresh(session)
	_scroll.scroll_vertical = 0
	_close_button.grab_focus(true)


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


func is_open() -> bool:
	return visible


## Shows the completed-inquiries archive (or, with false, the working list).
func show_archive(on: bool) -> void:
	_archive = on
	if _session:
		refresh(_session)
	_scroll.scroll_vertical = 0
	if is_open() and _archive_button.visible:
		_archive_button.grab_focus(true)


func is_showing_archive() -> bool:
	return _archive


## The button beside Close that switches between the working list and the archive
## (hidden while nothing is resolved).
func archive_button() -> Button:
	return _archive_button if _archive_button.visible else null


func summary_for(case_id: StringName) -> FindingsSummary:
	return _summaries.get(case_id)


func hint_button(case_id: StringName) -> Button:
	return _hint_buttons.get(case_id)


## What the notebook says about where this inquiry's visitor is ("" if nothing).
func presence_text(case_id: StringName) -> String:
	var label: Label = _presence_labels.get(case_id)
	return label.text if label else ""


func select_button(case_id: StringName) -> Button:
	return _select_buttons.get(case_id)


## The visitor's portrait shown with an inquiry (received or not yet heard).
func portrait_for(case_id: StringName) -> CharacterPortrait:
	return _portraits.get(case_id)


func close_button() -> Button:
	return _close_button


## All text currently shown, for checks that nothing unearned is displayed.
func displayed_text() -> String:
	var parts: PackedStringArray = []
	_collect_text(_entries, parts)
	return "\n".join(parts)


func refresh(session: GameSession) -> void:
	_session = session
	var focus_owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var had_focus := focus_owner != null and _entries.is_ancestor_of(focus_owner)
	for child in _entries.get_children():
		_entries.remove_child(child)
		child.queue_free()
	_summaries.clear()
	_hint_buttons.clear()
	_presence_labels.clear()
	_select_buttons.clear()
	_portraits.clear()
	var unheard: Array[StringName] = []
	for case_id in session.progress.deferred_cases:
		if session.is_deferred(case_id):
			unheard.append(case_id)
	var resolved: Array[StringName] = []
	for case_id in session.progress.received_cases:
		if session.is_resolved(case_id) and session.content.inquiry(case_id):
			resolved.append(case_id)
	if resolved.is_empty():
		_archive = false
	_update_header(resolved.size())
	if _archive:
		_label(_entries, ARCHIVE_INTRO, 20, MUTED_INK)
		for case_id in resolved:
			_add_inquiry(session, session.content.inquiry(case_id))
	else:
		var open_ids := session.open_case_ids()
		if session.progress.received_cases.is_empty() and unheard.is_empty():
			_label(_entries, EMPTY_TEXT, 22, MUTED_INK)
		elif open_ids.is_empty() and unheard.is_empty():
			_label(_entries, NOTHING_OPEN_TEXT, 22, MUTED_INK)
		elif open_ids.size() > 1:
			var selected := session.content.inquiry(session.selected_case_id())
			_label(_entries, "Research is going to: %s" % (selected.title if selected else "no inquiry yet; choose one below"),
				22, Color(0.2, 0.3, 0.24))
		for case_id in open_ids:
			var inquiry := session.content.inquiry(case_id)
			if inquiry:
				_add_inquiry(session, inquiry)
		if not unheard.is_empty():
			_label(_entries, "Not yet heard", 28, Color(0.35, 0.22, 0.12))
			for case_id in unheard:
				_add_unheard(session, case_id)
	if had_focus:
		_close_button.grab_focus(true)


func _update_header(resolved_count: int) -> void:
	_title.text = ARCHIVE_TITLE if _archive else WORKING_TITLE
	_archive_button.visible = resolved_count > 0
	if _archive:
		_archive_button.text = "Open inquiries"
		_archive_button.tooltip_text = "Back to the inquiries you are working on"
		_archive_button.accessibility_name = "Show the open inquiries"
	else:
		_archive_button.text = "Completed (%d)" % resolved_count
		_archive_button.tooltip_text = "The inquiries you have resolved"
		_archive_button.accessibility_name = "Show the %d completed %s" % [resolved_count, "inquiry" if resolved_count == 1 else "inquiries"]


func _add_inquiry(session: GameSession, inquiry: CaseData) -> void:
	var open := session.is_open(inquiry.id)
	var visitor := session.content.character(inquiry.visitor_id)
	var visitor_name := visitor.name if visitor else "A visitor"
	var heading := _with_portrait(visitor, inquiry.id)
	_label(heading, "%s (%s)" % [inquiry.title, "open" if open else "resolved"], 28, Color(0.35, 0.22, 0.12))
	if open and session.selected_case_id() == inquiry.id:
		var marker := _label(_entries, SELECTED_TEXT, 20, Color(0.1, 0.25, 0.15))
		if _selected_style == null:
			_selected_style = StyleBoxFlat.new()
			_selected_style.bg_color = Color(0.82, 0.9, 0.8)
			_selected_style.border_color = Color(0.2, 0.4, 0.26)
			_selected_style.border_width_left = 6
			_selected_style.set_content_margin_all(8)
		marker.add_theme_stylebox_override("normal", _selected_style)
	elif open:
		var select := _button(_entries, "Work on this inquiry", "Select %s for research" % inquiry.title)
		select.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		select.pressed.connect(select_requested.emit.bind(inquiry.id))
		_select_buttons[inquiry.id] = select
	var asked := "Asked by %s" % visitor_name
	if visitor and not visitor.role.is_empty():
		asked += ", %s" % visitor.role.to_lower()
	_label(heading, asked + ".", 20, MUTED_INK)
	_label(_entries, inquiry.task_summary, 23, INK)
	if open:
		var presence := _presence(session, inquiry.id, visitor_name)
		if not presence.is_empty():
			_presence_labels[inquiry.id] = _label(_entries, presence, 20, Color(0.12, 0.25, 0.5))
	if not open:
		_label(_entries, "%s said: \"%s\"" % [visitor_name, inquiry.success_dialogue.replace("\n\n", " ")], 20, MUTED_INK)

	_label(_entries, "Your findings" if open else "The findings you presented", 24, Color(0.35, 0.22, 0.12))
	var summary := FindingsSummary.new()
	_entries.add_child(summary)
	summary.show_findings(session, inquiry.id, open, can_read_scripture)
	summary.remove_requested.connect(func(evidence_id: StringName) -> void: remove_evidence_requested.emit(inquiry.id, evidence_id))
	summary.read_passage_requested.connect(func(passage_id: StringName) -> void: read_passage_requested.emit(inquiry.id, passage_id))
	summary.look_requested.connect(func(view_id: StringName) -> void: look_requested.emit(inquiry.id, view_id))
	summary.clear_location_requested.connect(func() -> void: clear_location_requested.emit(inquiry.id))
	_summaries[inquiry.id] = summary

	var hints := session.revealed_hints(inquiry.id)
	if not hints.is_empty():
		_label(_entries, "Hints you asked for", 22, Color(0.35, 0.22, 0.12))
		for hint in hints:
			_label(_entries, "- " + hint, 20, INK)
	if not open:
		_entries.add_child(HSeparator.new())
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_entries.add_child(row)
	if session.has_more_hints(inquiry.id):
		var hint_button := _button(row, "Ask for a hint", "Ask for an optional hint about %s" % inquiry.title)
		hint_button.pressed.connect(hint_requested.emit.bind(inquiry.id))
		_hint_buttons[inquiry.id] = hint_button
	else:
		_label(row, "No more hints.", 20, MUTED_INK).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_entries.add_child(HSeparator.new())


## A row with the visitor's portrait; returns the column beside it for text.
func _with_portrait(visitor: CharacterData, case_id: StringName) -> VBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_entries.add_child(row)
	if visitor:
		var portrait := CharacterPortrait.new(visitor, Vector2(72, 86))
		portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(portrait)
		_portraits[case_id] = portrait
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(column)
	return column


## A visitor asked to come another time before their question was taken on.
func _add_unheard(session: GameSession, case_id: StringName) -> void:
	var inquiry := session.content.inquiry(case_id)
	var visitor := session.content.character(inquiry.visitor_id) if inquiry else null
	if visitor == null:
		return
	var column := _with_portrait(visitor, case_id)
	var who := visitor.name + (", %s" % visitor.role.to_lower() if not visitor.role.is_empty() else "")
	_label(column, "%s called with a question. You asked them to come another time." % who, 21, INK)
	var where := ""
	match session.visit_stage(case_id):
		ProgressState.VISIT_ARRIVING:
			where = "%s is expected at the office." % visitor.name
		ProgressState.VISIT_AT_DOOR:
			where = "%s is waiting at the door." % visitor.name
		ProgressState.VISIT_SEATED:
			where = "%s is seated across the desk." % visitor.name
		_:
			where = "When you have time to hear it, ask %s to come with the telephone %s." % [visitor.name,
				OfficeRoom.place_of(WorkspaceState.VIEW_TELEPHONE)]
	_presence_labels[case_id] = _label(column, where, 20, Color(0.12, 0.25, 0.5))
	_entries.add_child(HSeparator.new())


static func _presence(session: GameSession, case_id: StringName, visitor_name: String) -> String:
	match session.visit_stage(case_id):
		ProgressState.VISIT_ARRIVING:
			return "%s is expected at the office." % visitor_name
		ProgressState.VISIT_AT_DOOR:
			return "%s is waiting at the door." % visitor_name
		ProgressState.VISIT_SEATED:
			return "%s is seated across the desk." % visitor_name
	if session.is_visitor_away(case_id):
		return "%s has gone home. When you are ready to show your findings, ask them back with the telephone %s." % [visitor_name,
			OfficeRoom.place_of(WorkspaceState.VIEW_TELEPHONE)]
	return ""


func _label(parent: Control, text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, accessible: String) -> Button:
	var button := Button.new()
	button.text = text
	if not accessible.is_empty():
		button.accessibility_name = accessible
	button.custom_minimum_size = Vector2(200, 64)
	parent.add_child(button)
	return button


func _collect_text(node: Node, parts: PackedStringArray) -> void:
	for child in node.get_children():
		if child is Label:
			parts.append((child as Label).text)
		elif child is Button:
			parts.append((child as Button).text)
		_collect_text(child, parts)


func _unhandled_key_input(event: InputEvent) -> void:
	if is_open() and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _update_frame_margins() -> void:
	var side := maxi(EDGE_MARGIN, int((size.x - MAX_SHEET_WIDTH) / 2.0))
	_frame.add_theme_constant_override("margin_left", side)
	_frame.add_theme_constant_override("margin_right", side)
	_frame.add_theme_constant_override("margin_top", EDGE_MARGIN)
	_frame.add_theme_constant_override("margin_bottom", EDGE_MARGIN)
