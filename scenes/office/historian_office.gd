class_name HistorianOffice
extends Control
## Placeholder historian's office, seen from the professor's desk: a bookshelf, a wall
## map, a calendar, a research notebook, the office door, the desk, and the focused
## reader, map, visitor, notebook and calendar views.
##
## Loads the library manifest and starts a GameSession (restored from the save slot
## when there is a usable one). The session owns every rule and fact; the office
## translates input into session actions and renders the result:
## - Books: one movable BookObject on the desk and one spine on the shelf per
##   available book. Books whose `shelf_location` is "desk" start on the desk.
##   Pressing a spine takes its book down, or brings it to the front if it is
##   already there. A book that is not available yet has neither.
## - Research: opening a book or map records what was examined. While an inquiry is
##   open, the reader can add the current page to the findings and the map can
##   propose the inspected place; both are explicit and reversible.
## - Research goes to the inquiry selected for research. The notebook, the reader and
##   the map all name it and let the player switch; nothing is ever moved between
##   inquiries.
## - The calendar shows the day. Ending the day is a deliberate, confirmed action;
##   the result says what arrived (visitors, post) without saying why it matters.
##   Books that arrived later are marked "New" until first opened.
## - The door shows a knock while a visitor waits to ask a question, or who is
##   waiting for findings. With several visitors the player chooses whom to see;
##   one visitor sits across the desk at a time. The visitor view receives the
##   inquiry and accepts a deliberate submission for that visitor's inquiry only.
## - Persistence: an Autosaver writes after every durable change, and the save is
##   validated against the content before it is used. A recovered or unusable save
##   is explained to the player; nothing is overwritten without their choice.
## If content cannot be loaded, the office runs with whatever did load and explains
## what did not.
##
## Command line (after `--`):
##   --library=res://path/to/library.json   other content (not saved by default)
##   --book=res://path/to/book.json         that one book only, no map (not saved)
##   --save=user://name.json                use this save slot instead of the
##                                          ordinary one (also saves overrides)
##   --no-save                              play without reading or writing a save

## Emitted when the player inspects a map location. This is not a findings answer.
signal location_selected(map_id: StringName, pin_id: StringName)

const DEFAULT_LIBRARY_PATH := "res://content/library.json"
const DEFAULT_SAVE_PATH := "user://save_slot_1.json"
const DESK := "desk"
const BOOK_OBJECT_SCENE := preload("res://scenes/objects/book_object.tscn")
const BOOK_SPINE_SCENE := preload("res://scenes/objects/book_spine.tscn")
## Vertical position of books on the desk (0 top .. 1 bottom of their travel).
const DESK_ROW := 0.45
## Books that arrive later (letters, post) are laid along the same row, between the
## starting books' spots, from the right, clear of the notices along the bottom edge.
const FIRST_ARRIVAL_X := 0.78
const ARRIVAL_STEP := 0.28

## False makes every office refuse the ordinary slot, whatever its settings: the
## test runner clears it first thing, so no test can read or write player progress.
## Isolated slots (any other path) still work.
static var ordinary_slot_allowed := true

@export_file("*.json") var library_path := DEFAULT_LIBRARY_PATH
## When set, loads only this book instead of the library (authoring/playtesting).
@export_file("*.json") var book_path := ""
## The save slot (a user://….json path). Empty plays without saving. Content
## overrides are not saved to the ordinary slot unless this is changed explicitly.
@export var save_path := DEFAULT_SAVE_PATH

var session: GameSession
var autosaver: Autosaver
## Null when this session is not saved.
var save_store: SaveStore
var _library: LibraryLoader.Result
var _books: Dictionary[StringName, BookData] = {}
var _book_objects: Dictionary[StringName, BookObject] = {}
var _spines: Dictionary[StringName, BookSpine] = {}
var _map: MapData
var _map_artwork: Texture2D
## The visitor's latest reply per inquiry, shown when the player returns (session only).
var _visitor_replies: Dictionary[StringName, String] = {}
var _pending_notice: Callable
var _notice_actions: Array[Callable] = [Callable(), Callable()]
## Old save files that "Start over" has moved to a set-aside path in this session.
var _reset_kept: PackedStringArray = []

@onready var workspace: DeskWorkspace = %Workspace
@onready var reader: BookReader = %Reader
@onready var map_view: MapView = %MapView
@onready var wall_map: WallMap = %WallMap
@onready var door: OfficeDoor = %Door
@onready var notebook_button: Button = %NotebookButton
@onready var visitor_view: VisitorView = %VisitorView
@onready var notebook: ResearchNotebook = %Notebook
@onready var calendar: OfficeCalendar = %Calendar
@onready var calendar_view: CalendarView = %CalendarView
@onready var _office_objects: Control = %OfficeObjects
@onready var _spine_list: GridContainer = %Spines
@onready var _diagnostics: Control = %Diagnostics
@onready var _diagnostics_text: Label = %DiagnosticsText
@onready var _dismiss_button: Button = %DismissDiagnosticsButton
@onready var _save_notice: Control = %SaveNotice
@onready var _save_notice_title: Label = %SaveNoticeTitle
@onready var _save_notice_text: Label = %SaveNoticeText
@onready var _save_notice_buttons: Array[Button] = [%SaveNoticePrimary, %SaveNoticeSecondary]
@onready var _save_status: Label = %SaveStatus


func _ready() -> void:
	_diagnostics.hide()
	_save_notice.hide()
	_save_status.hide()
	wall_map.hide()
	workspace.object_activated.connect(_on_object_activated)
	reader.closed.connect(_on_reader_closed)
	reader.page_changed.connect(_on_page_changed)
	reader.collect_toggled.connect(_on_collect_toggled)
	reader.switch_inquiry_requested.connect(_on_switch_inquiry)
	map_view.pin_selected.connect(_on_pin_selected)
	map_view.closed.connect(_on_map_closed)
	map_view.findings_location_chosen.connect(_on_findings_location_chosen)
	map_view.findings_location_cleared.connect(_on_findings_location_cleared)
	map_view.switch_inquiry_requested.connect(_on_switch_inquiry)
	wall_map.pressed.connect(open_map)
	door.pressed.connect(open_visitor)
	notebook_button.pressed.connect(open_notebook)
	visitor_view.receive_requested.connect(_on_receive_requested)
	visitor_view.submit_requested.connect(_on_submit_requested)
	visitor_view.notebook_requested.connect(_on_visitor_notebook_requested)
	visitor_view.closed.connect(_on_visitor_closed)
	visitor_view.visitor_chosen.connect(open_visitor_for)
	visitor_view.chooser_requested.connect(_show_visitor_chooser)
	calendar.pressed.connect(open_calendar)
	calendar_view.advance_requested.connect(_on_advance_requested)
	calendar_view.closed.connect(_on_calendar_closed)
	notebook.remove_evidence_requested.connect(_on_remove_evidence)
	notebook.clear_location_requested.connect(_on_clear_location)
	notebook.hint_requested.connect(_on_hint_requested)
	notebook.visitor_requested.connect(_on_notebook_visitor_requested)
	notebook.select_requested.connect(_on_notebook_select_requested)
	notebook.closed.connect(_on_notebook_closed)
	_dismiss_button.pressed.connect(_dismiss_diagnostics)
	for i in _save_notice_buttons.size():
		_save_notice_buttons[i].pressed.connect(_on_save_notice_pressed.bind(i))

	_library = _load_library()
	var clean_start := _start_session(_library)
	_populate(_library)
	_apply_desk_layout()
	_refresh_inquiry_ui()
	_refresh_new_markers()
	if not _library.is_ok():
		_show_diagnostics(_library.errors)
	elif _pending_notice.is_valid():
		_run_pending_notice()
	elif clean_start:
		_restore_open_view()


# --- Queries ------------------------------------------------------------------

## Library books in manifest order, available or not.
func book_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for book_id: StringName in _books:
		ids.append(book_id)
	return ids


## Books currently in the office (shelf or desk), in manifest order.
func available_book_ids() -> Array[StringName]:
	return book_ids().filter(func(book_id: StringName) -> bool: return session.is_available(book_id))


func book_object_for(book_id: StringName) -> BookObject:
	return _book_objects.get(book_id)


func spine_for(book_id: StringName) -> BookSpine:
	return _spines.get(book_id)


func is_on_desk(book_id: StringName) -> bool:
	var object := book_object_for(book_id)
	return object != null and object.visible


func current_map() -> MapData:
	return _map


func last_viewed_page_id(book_id: StringName) -> StringName:
	return session.workspace.page_for(book_id)


## The most recently inspected map location as {"map_id", "pin_id"}, or {}. Not the
## place proposed in any findings (see GameSession.findings()).
func selected_location() -> Dictionary:
	return session.workspace.last_location()


func is_modal_open() -> bool:
	return reader.is_open() or map_view.is_open() or visitor_view.is_open() or notebook.is_open() \
		or calendar_view.is_open() or _diagnostics.visible or _save_notice.visible


func save_status_text() -> String:
	return _save_status.text if _save_status.visible else ""


func save_notice_text() -> String:
	return _save_notice_text.text if _save_notice.visible else ""


func save_notice_button(index: int) -> Button:
	return _save_notice_buttons[index]


# --- Actions ------------------------------------------------------------------

## Takes a book from the shelf to the desk, or brings it to the front of the desk if
## it is already there. Either way it ends up on top, with focus.
func retrieve_book(book_id: StringName) -> bool:
	var object := book_object_for(book_id)
	if object == null or is_modal_open() or not session.is_available(book_id):
		return false
	workspace.cancel_placement()
	object.show()
	object.move_to_front()
	_spines[book_id].set_on_desk(true)
	# Visible focus marks which book just came forward; Enter opens it.
	object.grab_focus()
	_record_desk_layout()
	return true


func open_book(book_id: StringName) -> bool:
	var book: BookData = _books.get(book_id)
	if book == null or is_modal_open() or not session.is_available(book_id):
		return false
	_set_office_interactive(false)
	var page_id := session.workspace.page_for(book_id)
	reader.open_book(book, page_id)
	session.record_page_viewed(book_id, reader.current_page().id)
	session.set_open_view(WorkspaceState.VIEW_BOOK, book_id)
	_refresh_collect()
	_refresh_new_markers()
	return true


func open_map() -> bool:
	if _map == null or is_modal_open() or not session.is_available(_map.id):
		return false
	_set_office_interactive(false)
	session.record_map_viewed(_map.id)
	map_view.open_map(_map, _map_artwork, session.workspace.pin_for(_map.id))
	session.set_open_view(WorkspaceState.VIEW_MAP, _map.id)
	_refresh_map_findings()
	return true


## Opens the door: an empty corridor, the one visitor who is there, or a choice of
## whom to see when there are several.
func open_visitor() -> bool:
	if is_modal_open():
		return false
	var visitors := session.visitors_at_door()
	if visitors.size() == 1:
		return open_visitor_for(visitors[0].id)
	_set_office_interactive(false)
	if visitors.is_empty():
		visitor_view.show_empty()
	else:
		_show_visitor_chooser()
	return true


## Seats a particular visitor across the desk: one arriving with a question, or one
## waiting for findings on their open inquiry. Works from the door's choice, the
## notebook, or a restart; refuses a visitor who is not at the door.
func open_visitor_for(case_id: StringName) -> bool:
	var inquiry := session.content.inquiry(case_id)
	if inquiry == null or not session.is_at_door(case_id):
		return false
	if is_modal_open() and not visitor_view.is_open():
		return false
	_set_office_interactive(false)
	if session.is_awaiting_receipt(case_id):
		visitor_view.show_arrival(inquiry, session.content.character(inquiry.visitor_id), _others_at_door(case_id))
	else:
		_show_open_visitor(inquiry, "")
	session.set_open_view(WorkspaceState.VIEW_VISITOR, case_id)
	return true


## Opens the calendar: today's date and the choice to end the day.
func open_calendar() -> bool:
	if is_modal_open():
		return false
	_set_office_interactive(false)
	calendar_view.show_confirm(session.progress.day, session.open_case_ids().size(), session.visitors_at_door().size())
	return true


func open_notebook() -> bool:
	if is_modal_open():
		return false
	_set_office_interactive(false)
	notebook.open_notebook(session)
	session.set_open_view(WorkspaceState.VIEW_NOTEBOOK)
	return true


# --- Loading, saving and restoring ----------------------------------------------

func _load_library() -> LibraryLoader.Result:
	var single_book := _command_line_value("--book=", book_path)
	if not single_book.is_empty():
		return LibraryLoader.single_book(single_book)
	return LibraryLoader.load_file(_command_line_value("--library=", library_path))


## Decides where (and whether) to save, loads the slot and creates the session.
## Returns true when a saved game was restored without any problem.
func _start_session(library: LibraryLoader.Result) -> bool:
	autosaver = Autosaver.new()
	autosaver.name = "Autosaver"
	add_child(autosaver)
	autosaver.save_failed.connect(_on_save_failed)
	autosaver.save_succeeded.connect(_on_save_succeeded)

	var path := _resolve_save_path()
	if path.is_empty():
		_use_session(GameSession.new(library))
		return false
	save_store = SaveStore.new(path, SaveCodec.decode.bind(library))
	autosaver.store = save_store
	var loaded := save_store.load_slot()
	match loaded.status:
		SaveStore.LoadStatus.FRESH:
			_use_session(GameSession.new(library))
			autosaver.enabled = true
			return false
		SaveStore.LoadStatus.LOADED:
			_use_session(GameSession.new(library, loaded.decoded.progress, loaded.decoded.workspace))
			autosaver.enabled = true
			# Events that became eligible since the save (for example after a content
			# update) were applied on start; keep the file in step.
			if session.started_with_changes():
				autosaver.request_save()
			return true
		SaveStore.LoadStatus.RECOVERED:
			_use_session(GameSession.new(library, loaded.decoded.progress, loaded.decoded.workspace))
			var kept := save_store.set_aside(save_store.primary_path, "unreadable")
			autosaver.enabled = true
			autosaver.save_now()
			var text := "Your most recent save could not be read, so the previous save was restored from its backup. You may have lost your last few actions.\n\nProblem: %s" % loaded.problems[0]
			if not kept.is_empty():
				text += "\n\nThe unreadable file was kept, unchanged, at %s." % kept
			_pending_notice = _show_save_notice.bind("Save restored from backup", text, ["Continue"])
			return false
		_:
			_use_session(GameSession.new(library))
			_pending_notice = _show_recovery_choice.bind(loaded)
			return false


func _resolve_save_path() -> String:
	var args := OS.get_cmdline_user_args()
	if args.has("--no-save"):
		_set_save_status("Not saving: started with --no-save.")
		return ""
	var path := _command_line_value("--save=", save_path)
	var overridden := not _command_line_value("--book=", book_path).is_empty() \
		or _command_line_value("--library=", library_path) != DEFAULT_LIBRARY_PATH
	if overridden and path == DEFAULT_SAVE_PATH:
		_set_save_status("Not saving: playing with a content override. Add --save=user://<name>.json to keep progress.")
		return ""
	if path.is_empty():
		_set_save_status("Not saving this session.")
		return ""
	if path == DEFAULT_SAVE_PATH and not ordinary_slot_allowed:
		_set_save_status("Not saving: the ordinary save slot is disabled in this run.")
		return ""
	if not (path.begins_with("user://") and path.ends_with(".json")):
		_set_save_status("Not saving: the save slot must be a user://….json path (got %s)." % path)
		return ""
	return path


func _use_session(new_session: GameSession) -> void:
	session = new_session
	autosaver.session = session
	session.changed.connect(autosaver.request_save)
	session.availability_changed.connect(_on_availability_changed)


func _show_recovery_choice(loaded: SaveStore.LoadResult) -> void:
	var title: String
	var text: String
	match loaded.blocked_status:
		SaveCodec.Status.NEWER_VERSION:
			title = "Save from a newer version"
			text = "Your save was made by a newer version of Archivist, which this version cannot read. It has not been changed."
		SaveCodec.Status.OTHER_CONTENT:
			title = "Save for different content"
			text = "Your save belongs to different archive content than the one loaded now. It has not been changed."
		_:
			title = "Save could not be read"
			text = "Your save could not be read, and there was no usable backup. Nothing has been changed."
	text += "\n\nYou can play without saving (your files stay exactly as they are), or start over. Starting over moves the old files aside rather than deleting them.\n\nDetails:\n- " + "\n- ".join(loaded.problems.slice(0, 4))
	_show_save_notice(title, text, ["Play without saving", "Start over"],
		[_continue_without_saving, _start_over])


func _continue_without_saving() -> void:
	autosaver.enabled = false
	if _reset_kept.is_empty():
		_set_save_status("Not saving this session. Your save files were not changed.")
	else:
		_set_save_status("Not saving this session. Old save files are kept at: %s" % ", ".join(_reset_kept))


## A fresh save is written only after every existing save file has been moved
## aside. If that fails, saving stays off and the player is told where each file is.
func _start_over() -> void:
	var reset := save_store.reset()
	_reset_kept.append_array(reset.kept)
	if not reset.ok:
		autosaver.enabled = false
		_set_save_status("Not saving: your old save files could not be moved aside, so nothing new was written.")
		_show_save_notice("Could not start over", _reset_failure_text(reset),
			["Play without saving", "Try again"], [_continue_without_saving, _start_over])
		return
	autosaver.enabled = true
	if autosaver.save_now() == OK:
		_set_save_status("Started over. The previous save files were kept at: %s" % ", ".join(_reset_kept) if not _reset_kept.is_empty() else "")


func _reset_failure_text(reset: SaveStore.ResetResult) -> String:
	var lines: PackedStringArray = []
	for original in reset.locations:
		var now := reset.locations[original]
		lines.append("- %s: %s" % [original.get_file(), "unchanged, still at %s" % original if now == original else "moved to %s" % now])
	for earlier in _reset_kept:
		if not reset.kept.has(earlier):
			lines.append("- kept from an earlier attempt at %s" % earlier)
	var text := "Starting over first moves your old save files aside, and that did not work. Nothing new has been saved, and nothing was deleted.\n\nProblem: %s" % " ".join(reset.problems)
	text += "\n\nYour save files now:\n" + "\n".join(lines)
	text += "\n\nYou can try again (for example after freeing disk space or fixing the folder's permissions), or play without saving."
	return text


func _restore_open_view() -> void:
	var view := session.workspace.open_view
	var resource_id := session.workspace.open_view_id
	match view:
		WorkspaceState.VIEW_BOOK:
			open_book(resource_id)
		WorkspaceState.VIEW_MAP:
			open_map()
		WorkspaceState.VIEW_NOTEBOOK:
			open_notebook()
		WorkspaceState.VIEW_VISITOR:
			if not open_visitor_for(resource_id):
				session.set_open_view(WorkspaceState.VIEW_NONE)


func _populate(library: LibraryLoader.Result) -> void:
	var count := library.books.size()
	var starting := library.books.filter(func(book: BookData) -> bool: return book.unlocked_by_default).size()
	var placed_starting := 0
	var placed_later := 0
	for i in count:
		var book := library.books[i]
		_books[book.id] = book

		var object: BookObject = BOOK_OBJECT_SCENE.instantiate()
		object.name = "Book_%s" % book.id
		# Each starting book has its own spot along the desk, so none start on top of
		# another. Books that arrive later go between those spots, from the right.
		if book.unlocked_by_default:
			object.normalized_position = Vector2(0.5 if starting <= 1 else lerpf(0.08, 0.92, float(placed_starting) / (starting - 1)), DESK_ROW)
			placed_starting += 1
		else:
			object.normalized_position = Vector2(maxf(0.08, FIRST_ARRIVAL_X - ARRIVAL_STEP * placed_later), DESK_ROW)
			placed_later += 1
		workspace.add_child(object)
		object.set_book(book, i)
		workspace.register_object(object)
		object.moved.connect(_record_desk_layout)
		_book_objects[book.id] = object

		var spine: BookSpine = BOOK_SPINE_SCENE.instantiate()
		spine.name = "Spine_%s" % book.id
		_spine_list.add_child(spine)
		spine.set_book(book, i)
		spine.pressed.connect(retrieve_book.bind(book.id))
		_spines[book.id] = spine

		var available := session.is_available(book.id)
		var starts_on_desk := available and book.shelf_location == DESK
		object.visible = starts_on_desk
		spine.visible = available
		spine.set_on_desk(starts_on_desk)

	if library.maps.is_empty():
		return
	if library.maps.size() > 1:
		push_warning("This build hangs one map; showing %s and ignoring %d more." % [
			library.maps[0].id, library.maps.size() - 1])
	_map = library.maps[0]
	_map_artwork = load(_map.artwork) as Texture2D if not _map.artwork.is_empty() else null
	wall_map.set_map(_map, _map_artwork)
	wall_map.visible = session.is_available(_map.id)


## Puts saved books back where they were, in their saved stacking order.
func _apply_desk_layout() -> void:
	for entry in session.workspace.desk:
		var object := book_object_for(entry.book_id)
		if object == null:
			continue
		object.visible = entry.on_desk
		object.normalized_position = entry.position
		object.apply_normalized_position()
		object.move_to_front()
		_spines[entry.book_id].set_on_desk(entry.on_desk)


## Records the desk after a completed change (a drop, a placement, a retrieval).
func _record_desk_layout() -> void:
	var entries: Array[WorkspaceState.DeskEntry] = []
	for child in workspace.get_children():
		var object := child as BookObject
		if object and session.is_available(object.content_id):
			entries.append(WorkspaceState.DeskEntry.new(object.content_id, object.visible, object.normalized_position))
	session.set_desk_layout(entries)


# --- Events -------------------------------------------------------------------

func _on_object_activated(object: DeskObject) -> void:
	if object is BookObject:
		open_book(object.content_id)


func _on_page_changed(book_id: StringName, page_id: StringName) -> void:
	session.record_page_viewed(book_id, page_id)
	_refresh_collect()


func _on_reader_closed(book_id: StringName, page_id: StringName) -> void:
	session.record_page_viewed(book_id, page_id)
	session.set_open_view(WorkspaceState.VIEW_NONE)
	_set_office_interactive(true)
	book_object_for(book_id).grab_focus(true)


func _on_collect_toggled(_book_id: StringName, page_id: StringName) -> void:
	var case_id := session.active_case_id()
	if session.is_collected(case_id, page_id):
		session.release_evidence(case_id, page_id)
	else:
		session.collect_evidence(case_id, page_id)
	_refresh_collect()


func _refresh_collect() -> void:
	if not reader.is_open():
		return
	var case_id := session.active_case_id()
	var page_id := reader.current_page().id
	var collected := session.is_collected(case_id, page_id)
	reader.set_collect_state(case_id != &"" and (collected or session.can_collect(case_id, page_id)), collected)
	var also: PackedStringArray = []
	for other in session.open_case_ids():
		if other != case_id and session.is_collected(other, page_id):
			also.append(session.content.inquiry(other).title)
	reader.set_inquiry_state(_case_title(case_id), session.open_case_ids().size(), also)


## The player asked to work on another open inquiry (from the reader or the map).
## Only the selection changes; every inquiry keeps its own findings.
func _on_switch_inquiry() -> void:
	session.select_next_case()
	_refresh_collect()
	_refresh_map_findings()


func _case_title(case_id: StringName) -> String:
	var inquiry := session.content.inquiry(case_id) if case_id != &"" else null
	return inquiry.title if inquiry else ""


func _on_pin_selected(map_id: StringName, pin_id: StringName) -> void:
	session.inspect_pin(map_id, pin_id)
	location_selected.emit(map_id, pin_id)


func _on_findings_location_chosen(map_id: StringName, pin_id: StringName) -> void:
	session.propose_location(session.active_case_id(), map_id, pin_id)
	_refresh_map_findings()


func _on_findings_location_cleared(_map_id: StringName) -> void:
	session.clear_location(session.active_case_id())
	_refresh_map_findings()


func _refresh_map_findings() -> void:
	if not map_view.is_open():
		return
	var case_id := session.active_case_id()
	var record := session.findings(case_id)
	map_view.set_findings_state(case_id != &"", record.pin_id if record.map_id == _map.id else &"",
		_case_title(case_id), session.open_case_ids().size())


func _on_map_closed(_map_id: StringName) -> void:
	session.set_open_view(WorkspaceState.VIEW_NONE)
	_set_office_interactive(true)
	wall_map.grab_focus(true)


func _show_open_visitor(inquiry: CaseData, note: String) -> void:
	var reply: String = _visitor_replies.get(inquiry.id, inquiry.waiting_dialogue)
	if reply.is_empty():
		reply = inquiry.task_summary
	visitor_view.show_open(session, inquiry, session.content.character(inquiry.visitor_id), reply, note,
		_others_at_door(inquiry.id))


## How many other visitors are at the door besides this one.
func _others_at_door(case_id: StringName) -> int:
	return session.visitors_at_door().filter(func(inquiry: CaseData) -> bool: return inquiry.id != case_id).size()


func _show_visitor_chooser() -> void:
	var entries: Array[Dictionary] = []
	for inquiry in session.visitors_at_door():
		var visitor := session.content.character(inquiry.visitor_id)
		entries.append({
			"case_id": inquiry.id,
			"name": visitor.name if visitor else "A visitor",
			"role": visitor.role if visitor else "",
			"arriving": session.is_awaiting_receipt(inquiry.id),
			"title": inquiry.title,
		})
	visitor_view.show_chooser(entries)
	session.set_open_view(WorkspaceState.VIEW_NONE)


func _on_receive_requested(case_id: StringName) -> void:
	if not session.receive_case(case_id):
		return
	_refresh_inquiry_ui()
	var note := "Recorded in your research notebook. Explore the archive as you like, then come back through the door or the notebook to present your findings."
	var selected := session.selected_case_id()
	if selected != case_id and selected != &"":
		note = "Recorded in your research notebook. Your research is still going to %s; to work on this inquiry instead, select it in the notebook, or press \"Switch inquiry\" in a book or on the map." % _case_title(selected)
	_show_open_visitor(session.content.inquiry(case_id), note)


func _on_submit_requested(case_id: StringName) -> void:
	var inquiry := session.content.inquiry(case_id)
	var result := session.submit_findings(case_id)
	if result.outcome == GameSession.SubmitOutcome.NOT_OPEN:
		return
	_visitor_replies[case_id] = result.dialogue
	_refresh_inquiry_ui()
	var visitor := session.content.character(inquiry.visitor_id)
	match result.outcome:
		GameSession.SubmitOutcome.RESOLVED:
			var note := "Inquiry resolved. It stays in your research notebook."
			if not inquiry.effects.unlock_items.is_empty():
				note += " %s left something for you on the desk." % visitor.name
			for event in result.events:
				if not event.arrival_notice.is_empty():
					note += " " + event.arrival_notice
			var selected := session.selected_case_id()
			if selected != &"":
				note += " Your research now goes to %s." % _case_title(selected)
			visitor_view.show_resolved(inquiry, visitor, result.dialogue, note, _others_at_door(case_id))
		GameSession.SubmitOutcome.REJECTED:
			_show_open_visitor(inquiry, "Some of these findings refer to material that is not available in this archive. Nothing was changed.")
		_:
			_show_open_visitor(inquiry, "The inquiry is still open, and your findings are unchanged.")


func _on_visitor_notebook_requested() -> void:
	visitor_view.close()
	open_notebook()


func _on_visitor_closed() -> void:
	session.set_open_view(WorkspaceState.VIEW_NONE)
	_set_office_interactive(true)
	_refresh_inquiry_ui()
	door.grab_focus(true)


func _on_remove_evidence(case_id: StringName, page_id: StringName) -> void:
	session.release_evidence(case_id, page_id)
	notebook.refresh(session)


func _on_clear_location(case_id: StringName) -> void:
	session.clear_location(case_id)
	notebook.refresh(session)


func _on_hint_requested(case_id: StringName) -> void:
	session.reveal_next_hint(case_id)
	notebook.refresh(session)


func _on_notebook_visitor_requested(case_id: StringName) -> void:
	notebook.close()
	open_visitor_for(case_id)


func _on_notebook_select_requested(case_id: StringName) -> void:
	session.select_case(case_id)
	notebook.refresh(session)


# --- Days -------------------------------------------------------------------------

## The player confirmed ending `from_day`. A repeated confirmation (double press,
## touch plus emulated mouse) finds the day already changed and does nothing.
func _on_advance_requested(from_day: int) -> void:
	var change := session.advance_day(from_day)
	if not change.ok:
		return
	calendar.set_day(session.progress.day)
	_refresh_inquiry_ui()
	_refresh_new_markers()
	var lines: PackedStringArray = []
	if not change.new_arrivals.is_empty():
		lines.append("Someone is knocking at the office door." if change.new_arrivals.size() == 1
			else "%d visitors are knocking at the office door." % change.new_arrivals.size())
	for event in change.events:
		if not event.arrival_notice.is_empty():
			lines.append(event.arrival_notice)
	if lines.is_empty():
		lines.append("Nothing new arrived today.")
	lines.append("Your inquiries, findings and books are as you left them.")
	calendar_view.show_result(session.progress.day, lines)


func _on_calendar_closed() -> void:
	_set_office_interactive(true)
	calendar.grab_focus(true)


func _on_notebook_closed() -> void:
	session.set_open_view(WorkspaceState.VIEW_NONE)
	_set_office_interactive(true)
	notebook_button.grab_focus(true)


## Something became available (a resolved inquiry, an event): put it in the office.
func _on_availability_changed() -> void:
	for book_id: StringName in _books:
		var spine := _spines[book_id]
		if not session.is_available(book_id) or spine.visible:
			continue
		spine.show()
		if _books[book_id].shelf_location == DESK:
			var object := book_object_for(book_id)
			object.show()
			object.move_to_front()
			spine.set_on_desk(true)
	if _map:
		wall_map.visible = session.is_available(_map.id)
	_record_desk_layout()
	_refresh_new_markers()


## Marks books that arrived after the start and have not been opened yet. Derived
## from saved facts (availability, encounters), so it survives a restart and never
## hints at what a book is for.
func _refresh_new_markers() -> void:
	for book_id: StringName in _books:
		var fresh := session.is_available(book_id) and not _books[book_id].unlocked_by_default \
			and not session.progress.encountered_resources.has(book_id)
		_book_objects[book_id].set_new(fresh)
		_spines[book_id].set_new(fresh)


func is_marked_new(book_id: StringName) -> bool:
	var spine := spine_for(book_id)
	return spine != null and spine.is_new()


func _refresh_inquiry_ui() -> void:
	calendar.set_day(session.progress.day)
	var visitors := session.visitors_at_door()
	var arriving := visitors.filter(func(inquiry: CaseData) -> bool: return session.is_awaiting_receipt(inquiry.id))
	if visitors.is_empty():
		door.set_state(OfficeDoor.State.QUIET)
	elif not arriving.is_empty():
		door.set_state(OfficeDoor.State.KNOCKING, "", visitors.size())
	else:
		var visitor := session.content.character(visitors[0].visitor_id)
		door.set_state(OfficeDoor.State.WAITING, visitor.name if visitor else "A visitor", visitors.size())


func _on_save_failed(error: Error) -> void:
	_set_save_status("Could not save (%s). Your earlier progress is still on disk; saving will be retried after your next action." % error_string(error))


func _on_save_succeeded() -> void:
	if _save_status.text.begins_with("Could not save"):
		_set_save_status("")


func _set_save_status(text: String) -> void:
	_save_status.text = text
	_save_status.visible = not text.is_empty()


## Enables or disables everything in the room beneath a modal view: the desk and its
## books, the shelf, the wall map, the calendar, the notebook and the door (pointer
## and focus).
func _set_office_interactive(enabled: bool) -> void:
	workspace.set_interactive(enabled)
	_office_objects.mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED if enabled else MOUSE_BEHAVIOR_DISABLED
	_office_objects.focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED if enabled else FOCUS_BEHAVIOR_DISABLED


func _show_diagnostics(errors: PackedStringArray) -> void:
	for message in errors:
		push_error(message)
	var lines: PackedStringArray = ["Some archive content could not be loaded:", ""]
	for message in errors:
		lines.append("• " + message)
	lines.append("")
	lines.append("The office is running without it; nothing has been put in its place. Fix the content and restart.")
	_diagnostics_text.text = "\n".join(lines)
	_set_office_interactive(false)
	_diagnostics.show()
	_dismiss_button.grab_focus(true)


func _dismiss_diagnostics() -> void:
	_diagnostics.hide()
	_set_office_interactive(true)
	_run_pending_notice()


func _run_pending_notice() -> void:
	if _pending_notice.is_valid():
		var notice := _pending_notice
		_pending_notice = Callable()
		notice.call()


func _show_save_notice(title: String, text: String, labels: PackedStringArray, actions: Array[Callable] = []) -> void:
	_save_notice_title.text = title
	_save_notice_text.text = text
	for i in _save_notice_buttons.size():
		var button := _save_notice_buttons[i]
		button.visible = i < labels.size()
		if button.visible:
			button.text = labels[i]
		_notice_actions[i] = actions[i] if i < actions.size() else Callable()
	_set_office_interactive(false)
	_save_notice.show()
	_save_notice_buttons[0].grab_focus(true)


func _on_save_notice_pressed(index: int) -> void:
	_save_notice.hide()
	_set_office_interactive(true)
	var action := _notice_actions[index]
	_notice_actions = [Callable(), Callable()]
	if action.is_valid():
		action.call()


static func _command_line_value(prefix: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(prefix):
			return argument.trim_prefix(prefix)
	return fallback
