class_name HistorianOffice
extends Control
## The historian's office, seen from the professor's desk (the home view): the
## desktop in front, the room beyond it, and focused views of its parts.
##
## Loads the library manifest and starts a GameSession (restored from the save slot
## when there is a usable one). The session owns every rule and fact; the office
## translates input into session actions and renders the result.
##
## The room (Build 011). The desk is the home view: the player seated in the
## professor's chair, facing the desk, the window and the door. The same room has three
## other fixed perspectives, seen standing: the left, rear and right walls (WallView,
## OfficeRoom). Tabs at the side edges turn a quarter left or right and, in the seated
## view, a third turns around; every wall has "Back to your chair" (and Escape). The
## way the player faces is session state (WorkspaceState.facing), saved and restored;
## turning moves nothing, takes no time and is refused while anything is open over the
## view or a visitor is seated. Storage fixtures stand against the walls (a provisional
## test arrangement; OfficeRoom.FIXTURE_WALLS): the bookcase on the left, the
## correspondence tray and the telephone at the rear, the specimen cabinet on the
## right. Their close-ups open over their wall and close back to it; anything read from
## them returns through them.
##
## The desk (Build 012): one desk, two perspectives. The seated view shows the things
## lying on the desk in perspective (DeskSurface, DeskProjection): where they lie, in the
## order they lie, read only. Pressing the desk (or anything on it) opens the working
## board (WorkingBoard, facing OfficeRoom.BOARD): the desktop from above, where things
## are arranged, opened and put away. Both draw the session's one desk record. Moving an
## object never moves the player: "Take to desk" in a storage close-up lays the thing on
## the desk and leaves the player in the close-up, at the same wall, ready to take
## another; "Put away" on the board sends it home and leaves the player at the board.
##
## Fixed views. Selecting a fixture opens its fixed close-up, and each close-up returns
## to where it was opened from:
## - Bookcase (left wall) -> ShelfView: titles; read a book there (the reader returns
##   to the shelf) or take it to the desk.
## - Correspondence tray (rear wall) -> InboxView: letters; read one there (the reader
##   returns to the tray) or take it to the desk.
## - Telephone (rear wall) -> TelephoneView: known contacts; ask a visitor back.
## - Specimen cabinet (right wall) -> CabinetView: photographs and objects; look at one
##   closely there (the inspection returns to the cabinet) or take it to the desk.
## - Wall map -> MapView, calendar -> CalendarView, notebook -> ResearchNotebook,
##   door -> DoorwayView (whoever is at the door; a chooser when several are).
## - An invited visitor sits in the visitor's chair across the desk, in this home
##   view; VisitorView lays the consultation beside them (one at a time).
## - The desk -> WorkingBoard (the desktop from above), with Notebook, Compare and "Back
##   to your chair" above the desk; it is refused while a visitor is seated.
## - A book or letter on the board -> its reader, which returns to the board.
## - An artifact on the board -> InspectionView (zoom, pan, its faces), which returns
##   to the board; the notebook, opened at the desk, can also open it at a collected
##   face ("Look again"), and stopping then returns to the notebook. A page's
##   illustration opens in the same view over the reader ("Look closely"), and
##   returns to the page.
## - The Bible (a book on the shelf or the desk) opens in the ScriptureReader instead;
##   the notebook, opened at the desk, can also open it at a collected passage, and
##   closing it then returns to the notebook.
## - With several maps, the wall map opens the one last looked at, and the map view
##   offers the next.
## - Comparison (Build 009; at the desk only since the Build 012 acceptance
##   correction): the board's Compare opens ComparisonView with the last pair as it was
##   left, and closing returns to the board. "Compare" in a book, letter, the Bible or
##   an inspection opened from the board sets that source, as shown, in the left pane,
##   beside whatever the right pane last held (or its chooser); closing returns to that
##   view. Each pane's chooser lists only what lies on the desk (GameSession.can_compare),
##   with a quiet note when that is nothing or one thing. Read from its storage, the
##   notebook or the wall, a source offers no Compare: nothing is fetched and the player
##   is not moved. Panes keep their own places (GameSession.compare_*): comparing never
##   moves an ordinary bookmark, face, frame or map selection.
## - The desk's front edge (Build 010) -> DeskDrawersView: the desk from the player's
##   side, every drawer in view. A locked drawer answers plainly; an accessible one
##   opens in DrawerView (opening it the first time finds what is in it), where a
##   book or letter is read and an artifact looked at closely (closing comes back to
##   that drawer), or taken to the desk (the drawer stays open). Closing the drawer
##   returns to the drawers, and "Back to your chair" to the seated view. Nothing on
##   the desk moves, no time passes and no visitor arrives while the player is there.
## One view is open at a time; everything beneath it is inert (pointer and focus).
## Which view is open, and what it returns to, is saved and restored.
##
## The desk is the player's: nothing fixed lies on it. On the board, books, letters and
## artifacts can be dragged, moved with Move then a tap, opened, and put back in their
## home storage with "Put away". Stacking order and positions are saved, and the seated
## view shows them as they lie.
##
## Visitors. An expected visitor's arrival is presented only at the desk (see
## ArrivalDirector): their own profile passes the window, then a knock; the door shows
## it until answered. Answering the door shows them on the threshold (portrait, name,
## a brief greeting); it changes nothing. "Invite … in" seats them: the doorway fades,
## and the home view returns with them already in the chair across the desk (no
## walking, no camera move). "Another time" sends them home; a first-time visitor
## leaves word of how to reach them, unreceived. Seated, a first visitor sets out
## their question: take it on (received; they leave their contact and go home) or
## "Not now" (they leave word and go home). Visitors not yet heard and open inquiries'
## visitors come back only when telephoned, through the same window, knock and
## doorway; at a return consultation the player presents findings (or not), and they
## leave. When a visitor leaves, the chair is empty again and the desk is as it was.
## Fades are presentation only: every state change happens at once, before them, so a
## restart mid-fade simply shows the result.
##
## Placement of fixtures is scene data (anchors in historian_office.tscn), so it can
## be rearranged around future artwork; no rule depends on where anything is drawn.
## Which wall a storage fixture stands against is OfficeRoom's logical placement (the
## scene's walls must agree with it).
##
## Persistence: an Autosaver writes after every durable change, and the save is
## validated against the content before it is used. A recovered or unusable save is
## explained to the player; nothing is overwritten without their choice. If content
## cannot be loaded, the office runs with whatever did load and explains what did not.
##
## Command line (after `--`):
##   --library=res://path/to/library.json   other content (not saved by default)
##   --book=res://path/to/book.json         that one book only, no map (not saved)
##   --artifact=res://path/to/artifact.json that one artifact only, in the cabinet
##                                          from the start (not saved)
##   --save=user://name.json                use this save slot instead of the
##                                          ordinary one (also saves overrides)
##   --no-save                              play without reading or writing a save
##   --arrival-seconds=N                    a visitor's whole arrival, from their
##                                          profile appearing at the window to the
##                                          knock (default 7.5: pass, then 4 s)
##   --fast-arrivals                        the same, 2 seconds (for playtesting)

## Emitted when the player inspects a map location. This is not a findings answer.
signal location_selected(map_id: StringName, pin_id: StringName)
## Emitted when the player leaves for the title screen (Build 017), after any pending
## save was written (or the player chose to leave without it). Only offices started
## from the title offer this (`title_return_enabled`).
signal title_requested

const DEFAULT_LIBRARY_PATH := "res://content/library.json"
const DEFAULT_SAVE_PATH := "user://save_slot_1.json"
const BOOK_OBJECT_SCENE := preload("res://scenes/objects/book_object.tscn")
const SCRIPTURE_READER_SCRIPT := preload("res://scenes/workspace/scripture_reader.gd")
const INSPECTION_VIEW_SCRIPT := preload("res://scenes/workspace/inspection_view.gd")
const COMPARISON_VIEW_SCRIPT := preload("res://scenes/workspace/comparison_view.gd")
const DESK_DRAWERS_VIEW_SCRIPT := preload("res://scenes/office/desk_drawers_view.gd")
const DRAWER_VIEW_SCRIPT := preload("res://scenes/office/drawer_view.gd")
const LOCATION_VIEW_SCRIPT := preload("res://scenes/locations/location_view.gd")
const TRAVEL_SHEET_SCRIPT := preload("res://scenes/locations/travel_sheet.gd")
const VIEW_DRAWERS := WorkspaceState.VIEW_DRAWERS
const VIEW_DRAWER := WorkspaceState.VIEW_DRAWER
const VIEW_COMPARE := WorkspaceState.VIEW_COMPARE
const VIEW_CABINET := WorkspaceState.VIEW_CABINET
const VIEW_ARTIFACT := WorkspaceState.VIEW_ARTIFACT
const VIEW_NONE := WorkspaceState.VIEW_NONE
const VIEW_SHELF := WorkspaceState.VIEW_SHELF
const VIEW_INBOX := WorkspaceState.VIEW_INBOX
const VIEW_VISITOR := WorkspaceState.VIEW_VISITOR
const VIEW_DOORWAY := WorkspaceState.VIEW_DOORWAY
const VIEW_DROP_BOX := WorkspaceState.VIEW_DROP_BOX

## Seconds for the gentle fade from the doorway to the visitor seated across the desk
## (and for the chair emptying when they leave). 0 shows the result at once; the test
## runner sets that, and checks the fade itself separately.
static var transition_seconds := 0.6
## Seconds for turning from one perspective of the room to the next (a short slide in
## the direction of the turn; turning around crossfades). 0 shows the result at once
## (the test runner sets that). Presentation only: the facing changes at once.
static var turn_seconds := 0.3
## The knock's own level, before the sound effects preference.
const KNOCK_DB := -4.0
## False makes every office refuse the ordinary slot, whatever its settings: the
## test runner clears it first thing, so no test can read or write player progress.
## Isolated slots (any other path) still work.
static var ordinary_slot_allowed := true

@export_file("*.json") var library_path := DEFAULT_LIBRARY_PATH
## When set, loads only this book instead of the library (authoring/playtesting).
@export_file("*.json") var book_path := ""
## When set, loads only this artifact, available from the start in the specimen
## cabinet, instead of the library (for authoring an object's art and views).
@export_file("*.json") var artifact_path := ""
## The save slot (a user://….json path). Empty plays without saving. Content
## overrides are not saved to the ordinary slot unless this is changed explicitly.
@export var save_path := DEFAULT_SAVE_PATH

## Set by the title screen before the office enters the tree (Build 017): shows the
## "Title" control and allows return_to_title(). Off for direct and test launches.
var title_return_enabled := false
## Content already loaded by the title screen, used instead of reading the default
## library again. Ignored when the command line overrides the content.
var preloaded_library: LibraryLoader.Result
## The "Title" control (null unless title_return_enabled).
var title_button: Button
var _leaving := false
var session: GameSession
var autosaver: Autosaver
## Null when this session is not saved.
var save_store: SaveStore
## Presents expected visitors' arrivals at the desk.
var arrivals: ArrivalDirector
var _library: LibraryLoader.Result
var _books: Dictionary[StringName, BookData] = {}
var _book_objects: Dictionary[StringName, BookObject] = {}
var _artifact_objects: Dictionary[StringName, ArtifactObject] = {}
## Each book's cover style, shared by its desk object and its shelf spine.
var _style_index: Dictionary[StringName, int] = {}
## The map the wall shows and opens (the one last looked at), and every map's artwork.
var _map: MapData
var _maps: Array[MapData] = []
var _map_artwork: Dictionary[StringName, Texture2D] = {}
## Where the open reader returns to (VIEW_NONE, VIEW_SHELF, VIEW_INBOX, or for the
## Bible also VIEW_NOTEBOOK).
var _reader_from: StringName = VIEW_NONE
## The Bible's reader (made in code, above the book reader).
var scripture_reader: ScriptureReader
## Close inspection of an artifact's faces, or of a page's illustration.
var inspection_view: InspectionView
## Where the open artifact inspection returns to: the desk, the cabinet or the notebook.
var _inspection_from: StringName = VIEW_NONE
## Where the open notebook returns to (VIEW_NONE or VIEW_VISITOR).
var _notebook_from: StringName = VIEW_NONE
var _knock_player: AudioStreamPlayer
## The player's application preferences (Build 022), shared by every save slot.
var player_preferences: PlayerPreferences
## The options screen, over everything else (Options in the seated view, or F10).
var options_screen: OptionsScreen
## Reduced motion in force: the preference or `--reduced-motion` (Build 022).
var _reduced_motion := false
var _pending_notice: Callable
var _notice_actions: Array[Callable] = [Callable(), Callable()]
## Old save files that "Start over" has moved to a set-aside path in this session.
var _reset_kept: PackedStringArray = []
## A fade between the doorway, the seated visitor and the empty chair is running.
var _transition: Tween
## The clean-up of the fade under way (called even if another fade replaces it).
var _transition_done := Callable()
## The visitor whose figure stays in the chair while they say goodbye (they have
## already left as far as the rules are concerned), or null.
var _departing: CharacterData
## A page's illustration is open for a closer look over the reader.
var _illustration_open := false
## Two sources side by side (made in code, above the inspection view).
var comparison_view: ComparisonView
## The desk from the player's side, and one drawer pulled open (Build 010).
var drawers_view: DeskDrawersView
var drawer_view: DrawerView
## The room's walls by facing (Build 011), and the one shown (it may be sliding in).
var _walls: Dictionary[StringName, WallView] = {}
var _shown_facing: StringName = OfficeRoom.DESK
var _turn: Tween
## Away from the office (Build 016): the place seen, the travel list, and the office's
## provisional way out (beside the door, in the seated view; only with an atlas).
var location_view: LocationView
var travel_sheet: TravelSheet
var go_out_button: Button

## The drop box by the door, and its close-up (Build 014; made in code).
var drop_box: DropBox
var drop_box_view: DropBoxView
## The list of a pile's things on the working board (Build 014; made in code).
var pile_panel: PilePanel

## Build 019 — The Ringing Telephone: prototype call lifecycle, ring banner & call view.
var telephone_host: TelephoneHost
var telephone_ring_banner: TelephoneRingBanner
var telephone_call_view: TelephoneCallView
var _ring_player: AudioStreamPlayer
var _click_player: AudioStreamPlayer
var _call_return_context: Dictionary = {}
var _telephone_demo_bar: PanelContainer
var _telephone_demo_status: Label
var _telephone_demo_save_path := "user://telephone_demo_state.json"

## Build 029 — one world: the story's moments, conversations, interludes, the writing
## case, the journal, the filing cabinet and the town plan. Present only when the
## library carries the integrated systems (the ordinary campaign); the classic demo
## library keeps the office exactly as before.
var world: WorldPresenter
var writing_case_view: WritingCaseView
var archive_view: ArchiveView
var catalogue_view: CatalogueView
var town_plan_sheet: TownPlanSheet
var journal_panel: JournalPanel
var world_buttons: VBoxContainer

@onready var workspace: DeskWorkspace = %Workspace
@onready var board: WorkingBoard = %WorkingBoard
@onready var desk_surface: DeskSurface = %DeskSurface
@onready var reader: BookReader = %Reader
@onready var map_view: MapView = %MapView
@onready var wall_map: WallMap = %WallMap
@onready var door: OfficeDoor = %Door
@onready var notebook_button: Button = %NotebookButton
@onready var visitor_view: VisitorView = %VisitorView
@onready var doorway_view: DoorwayView = %DoorwayView
@onready var visitor_chair: VisitorChair = %VisitorChair
@onready var notebook: ResearchNotebook = %Notebook
@onready var calendar: OfficeCalendar = %Calendar
@onready var calendar_view: CalendarView = %CalendarView
@onready var bookcase: Bookcase = %Bookcase
@onready var correspondence_tray: CorrespondenceTray = %CorrespondenceTray
@onready var telephone: CandlestickTelephone = %Telephone
@onready var specimen_cabinet: SpecimenCabinet = %SpecimenCabinet
@onready var desk_front: DeskFront = %DeskFront
@onready var turn_left_button: TurnButton = %TurnLeft
@onready var turn_right_button: TurnButton = %TurnRight
@onready var turn_around_button: TurnButton = %TurnAround
@onready var left_wall: WallView = %LeftWall
@onready var rear_wall: WallView = %RearWall
@onready var right_wall: WallView = %RightWall
@onready var office_window: OfficeWindow = %Window
## The light of the room (Build 013): over the room layers, beneath every view.
var office_light: OfficeLight
@onready var shelf_view: ShelfView = %ShelfView
@onready var inbox_view: InboxView = %InboxView
@onready var telephone_view: TelephoneView = %TelephoneView
@onready var cabinet_view: CabinetView = %CabinetView
@onready var _office_objects: Control = %OfficeObjects
@onready var _diagnostics: Control = %Diagnostics
@onready var _diagnostics_text: Label = %DiagnosticsText
@onready var _dismiss_button: Button = %DismissDiagnosticsButton
@onready var _save_notice: Control = %SaveNotice
@onready var _save_notice_title: Label = %SaveNoticeTitle
@onready var _save_notice_text: Label = %SaveNoticeText
@onready var _save_notice_buttons: Array[Button] = [%SaveNoticePrimary, %SaveNoticeSecondary]
@onready var _save_status: Label = %SaveStatus
@onready var options_button: Button = %OptionsButton


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--reduced-motion"):
		OfficeLight.reduced_motion_default = true
		turn_seconds = 0.0
	office_light = OfficeLight.new()
	office_light.name = "OfficeLight"
	board.add_sibling(office_light)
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
	bookcase.pressed.connect(open_shelf)
	correspondence_tray.pressed.connect(open_inbox)
	telephone.pressed.connect(open_telephone)
	specimen_cabinet.pressed.connect(open_cabinet)
	shelf_view.read_requested.connect(open_book.bind(VIEW_SHELF))
	shelf_view.take_requested.connect(retrieve_book)
	shelf_view.closed.connect(_on_close_up_closed.bind(bookcase))
	inbox_view.read_requested.connect(open_book.bind(VIEW_INBOX))
	inbox_view.take_requested.connect(retrieve_book)
	inbox_view.closed.connect(_on_close_up_closed.bind(correspondence_tray))
	telephone_view.return_requested.connect(_on_return_requested)
	telephone_view.outgoing_call_requested.connect(start_outgoing_telephone_call)
	telephone_view.closed.connect(_on_close_up_closed.bind(telephone))
	cabinet_view.inspect_requested.connect(open_artifact.bind(VIEW_CABINET))
	cabinet_view.take_requested.connect(retrieve_book)
	cabinet_view.closed.connect(_on_close_up_closed.bind(specimen_cabinet))
	visitor_view.spotlight = visitor_chair
	visitor_view.receive_requested.connect(_on_receive_requested)
	visitor_view.defer_requested.connect(_on_consultation_deferred)
	visitor_view.submit_requested.connect(_on_submit_requested)
	visitor_view.notebook_requested.connect(_open_notebook_from_visitor)
	visitor_view.closed.connect(_on_visitor_closed)
	doorway_view.visitor_chosen.connect(answer_door_for)
	doorway_view.chooser_requested.connect(_show_visitor_chooser)
	doorway_view.invite_requested.connect(invite_in)
	doorway_view.defer_requested.connect(_on_doorway_deferred)
	doorway_view.closed.connect(_on_doorway_closed)
	calendar.pressed.connect(open_calendar)
	calendar_view.advance_requested.connect(_on_advance_requested)
	calendar_view.evening_requested.connect(_on_evening_requested)
	calendar_view.closed.connect(_on_close_up_closed.bind(calendar))
	notebook.remove_evidence_requested.connect(_on_remove_evidence)
	notebook.clear_location_requested.connect(_on_clear_location)
	notebook.hint_requested.connect(_on_hint_requested)
	notebook.select_requested.connect(_on_notebook_select_requested)
	notebook.closed.connect(_on_notebook_closed)
	notebook.read_passage_requested.connect(_on_read_passage_requested)
	notebook.look_requested.connect(_on_look_requested)
	map_view.map_requested.connect(_on_map_requested)
	scripture_reader = SCRIPTURE_READER_SCRIPT.new()
	scripture_reader.name = "ScriptureReader"
	reader.add_sibling(scripture_reader)
	scripture_reader.location_changed.connect(_on_scripture_location_changed)
	scripture_reader.selection_changed.connect(_on_scripture_selection_changed)
	scripture_reader.collect_toggled.connect(_on_scripture_collect_toggled)
	scripture_reader.switch_inquiry_requested.connect(_on_switch_inquiry)
	scripture_reader.closed.connect(_on_scripture_closed)
	inspection_view = INSPECTION_VIEW_SCRIPT.new()
	inspection_view.name = "InspectionView"
	scripture_reader.add_sibling(inspection_view)
	inspection_view.face_selected.connect(_on_face_selected)
	inspection_view.frame_settled.connect(_on_frame_settled)
	inspection_view.collect_toggled.connect(_on_face_collect_toggled)
	inspection_view.switch_inquiry_requested.connect(_on_switch_inquiry)
	inspection_view.closed.connect(_on_inspection_closed)
	reader.illustration_requested.connect(_on_illustration_requested)
	comparison_view = COMPARISON_VIEW_SCRIPT.new()
	comparison_view.name = "ComparisonView"
	inspection_view.add_sibling(comparison_view)
	comparison_view.closed.connect(_on_comparison_closed)
	comparison_view.change_requested.connect(_on_comparison_change_requested)
	comparison_view.source_chosen.connect(_on_comparison_source_chosen)
	comparison_view.switch_inquiry_requested.connect(_on_switch_inquiry)
	comparison_view.page_changed.connect(_on_pane_moved)
	comparison_view.verse_changed.connect(_on_pane_moved)
	comparison_view.face_selected.connect(_on_pane_moved)
	comparison_view.pin_selected.connect(_on_pane_pin_selected)
	comparison_view.frame_settled.connect(_on_pane_frame_settled)
	comparison_view.selection_changed.connect(func(_pane: int) -> void: _refresh_comparison())
	comparison_view.collect_toggled.connect(_on_pane_collect_toggled)
	comparison_view.location_chosen.connect(func(_pane: int, map_id: StringName, pin_id: StringName) -> void:
		_on_findings_location_chosen(map_id, pin_id))
	comparison_view.location_cleared.connect(func(_pane: int, map_id: StringName) -> void: _on_findings_location_cleared(map_id))
	reader.compare_requested.connect(func(book_id: StringName, _page: StringName) -> void:
		_compare_from(WorkspaceState.VIEW_BOOK, book_id, _reader_from))
	scripture_reader.compare_requested.connect(func(_verse: StringName) -> void:
		_compare_from(WorkspaceState.VIEW_BOOK, scripture_reader.volume_id(), _reader_from))
	inspection_view.compare_requested.connect(func(artifact_id: StringName, _view: StringName) -> void:
		_compare_from(VIEW_ARTIFACT, artifact_id, _inspection_from))
	# The desk's drawers sit beneath every reader and close-up that opens from them.
	drawers_view = DESK_DRAWERS_VIEW_SCRIPT.new()
	drawers_view.name = "DeskDrawersView"
	add_child(drawers_view)
	move_child(drawers_view, reader.get_index())
	drawers_view.drawer_pressed.connect(open_drawer)
	drawers_view.closed.connect(_on_drawers_closed)
	drawer_view = DRAWER_VIEW_SCRIPT.new()
	drawer_view.name = "DrawerView"
	add_child(drawer_view)
	move_child(drawer_view, reader.get_index())
	drawer_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	drawer_view.read_requested.connect(open_book.bind(VIEW_DRAWER))
	drawer_view.inspect_requested.connect(open_artifact.bind(VIEW_DRAWER))
	drawer_view.take_requested.connect(retrieve_book)
	drawer_view.closed.connect(_on_drawer_closed)
	desk_front.pressed.connect(open_desk_drawers)
	# The drop box hangs on the door beneath its letter slot (a provisional placement).
	drop_box = DropBox.new()
	drop_box.name = "DropBox"
	_office_objects.add_child(drop_box)
	_office_objects.move_child(drop_box, door.get_index() + 1)
	drop_box.anchor_left = 0.835
	drop_box.anchor_right = 0.935
	drop_box.anchor_top = 0.285
	drop_box.anchor_bottom = 0.39
	drop_box.pressed.connect(open_drop_box)
	drop_box_view = DropBoxView.new()
	drop_box_view.name = "DropBoxView"
	add_child(drop_box_view)
	move_child(drop_box_view, reader.get_index())
	drop_box_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	drop_box_view.open_requested.connect(open_parcel)
	drop_box_view.take_requested.connect(take_from_drop_box)
	drop_box_view.closed.connect(_on_close_up_closed.bind(drop_box))
	pile_panel = PilePanel.new()
	pile_panel.name = "PilePanel"
	board.add_child(pile_panel)
	pile_panel.open_requested.connect(func(resource_id: StringName) -> void:
		pile_panel.close()
		_on_object_activated(desk_object_for(resource_id)))
	pile_panel.raise_requested.connect(_on_pile_raise)
	pile_panel.take_off_requested.connect(_on_pile_take_off)
	pile_panel.put_away_requested.connect(func(resource_id: StringName) -> void:
		pile_panel.close()
		put_away(resource_id))
	pile_panel.move_pile_requested.connect(_on_move_pile_requested)
	pile_panel.closed.connect(_focus_on_board)
	workspace.pile_placed.connect(_on_pile_placed)
	workspace.pile_requested.connect(func(object: DeskObject) -> void: open_pile(object.content_id))
	desk_surface.work_requested.connect(open_board)
	board.back_requested.connect(return_to_chair)
	board.notebook_requested.connect(open_notebook)
	board.compare_requested.connect(open_comparison)
	_walls = {OfficeRoom.LEFT: left_wall, OfficeRoom.REAR: rear_wall, OfficeRoom.RIGHT: right_wall}
	for wall: WallView in _walls.values():
		wall.turn_requested.connect(turn_to)
		wall.back_requested.connect(return_to_chair)
	turn_left_button.set_destination(OfficeRoom.turn_left(OfficeRoom.DESK))
	turn_right_button.set_destination(OfficeRoom.turn_right(OfficeRoom.DESK))
	turn_around_button.set_destination(OfficeRoom.turn_around(OfficeRoom.DESK))
	for tab: TurnButton in [turn_left_button, turn_right_button, turn_around_button]:
		tab.pressed.connect(func() -> void: turn_to(tab.destination))
	_dismiss_button.pressed.connect(_dismiss_diagnostics)
	for i in _save_notice_buttons.size():
		_save_notice_buttons[i].pressed.connect(_on_save_notice_pressed.bind(i))
	if title_return_enabled:
		_add_title_button()
	AudioDirector.ensure_shared_buses()
	_knock_player = AudioStreamPlayer.new()
	_knock_player.name = "KnockSound"
	_knock_player.bus = AudioDirector.BUS_SFX
	_knock_player.stream = KnockSound.stream()
	_knock_player.volume_db = KNOCK_DB
	add_child(_knock_player)
	_setup_preferences()

	location_view = LOCATION_VIEW_SCRIPT.new()
	location_view.name = "LocationView"
	add_child(location_view)
	move_child(location_view, _save_status.get_index())
	location_view.leave_requested.connect(open_travel)
	location_view.discovered.connect(_on_discovered)
	travel_sheet = TRAVEL_SHEET_SCRIPT.new()
	travel_sheet.name = "TravelSheet"
	add_child(travel_sheet)
	travel_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(travel_sheet, _diagnostics.get_index())
	travel_sheet.travel_requested.connect(travel_to)
	travel_sheet.closed.connect(_on_travel_closed)
	_setup_telephone_prototype()

	_library = _load_library()
	var clean_start := _start_session(_library)
	location_view.session = session
	if _library.atlas:
		go_out_button = Button.new()
		go_out_button.name = "GoOut"
		go_out_button.text = "Go out…"
		go_out_button.accessibility_name = "Go out of the office"
		# A plaque on the upper door panel, clear of the handle and of the drop box (Build 014)
		# on the lower panel: the two were merged onto the same spot.
		go_out_button.anchor_left = 0.83
		go_out_button.anchor_top = 0.125
		go_out_button.anchor_right = 0.94
		go_out_button.anchor_bottom = 0.21
		go_out_button.custom_minimum_size = Vector2(88, 44)
		go_out_button.pressed.connect(open_travel)
		_office_objects.add_child(go_out_button)
	_populate(_library)
	_load_telephone_calls()
	_setup_world()
	_render_room()
	_show_facing(session.workspace.facing)
	_set_office_interactive(true)
	location_view.refresh()
	_start_arrivals()
	if OS.get_cmdline_user_args().has("--telephone-demo"):
		enable_telephone_demo()
	if not _library.is_ok():
		_show_diagnostics(_library.errors)
	elif _pending_notice.is_valid():
		_run_pending_notice()
	elif clean_start:
		_restore_open_view()
	if world != null:
		world.resume()


# --- Preferences (Build 022) -------------------------------------------------------

func _setup_preferences() -> void:
	player_preferences = PlayerPreferences.new()
	player_preferences.name = "PlayerPreferences"
	player_preferences.setup()
	add_child(player_preferences)
	player_preferences.changed.connect(_apply_preferences)
	options_screen = OptionsScreen.new()
	add_child(options_screen)
	options_button.pressed.connect(open_options)
	player_preferences.apply()


## Applies the effective preferences to this office: motion, reading text, the knock.
## Presentation only: nothing in the session changes.
func _apply_preferences(effective: Preferences) -> void:
	_reduced_motion = effective.reduced_motion
	office_light.reduced_motion = OfficeLight.reduced_motion_default or effective.reduced_motion
	if _reduced_motion:
		_finish_turn()
		office_light.finish()
	BookReader.text_offset = effective.text_offset()
	ScriptureReader.text_offset = effective.text_offset()
	for node in get_tree().get_nodes_in_group(&"text_scaled"):
		if is_ancestor_of(node):
			node.call(&"apply_text_offset")
	SoundLevels.route(_knock_player, &"SFX", KNOCK_DB, effective)


## Opens the options over whatever is showing; closing returns to it unchanged.
func open_options() -> void:
	if options_screen.is_open() or _diagnostics.visible or _save_notice.visible:
		return
	options_screen.open(player_preferences)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == KEY_F10:
		open_options()
		get_viewport().set_input_as_handled()


# --- Queries ------------------------------------------------------------------

## Library books and letters in manifest order, available or not.
func book_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for book_id: StringName in _books:
		ids.append(book_id)
	return ids


## Books and letters currently in the office (desk or storage), in manifest order.
func available_book_ids() -> Array[StringName]:
	return book_ids().filter(func(book_id: StringName) -> bool: return session.is_available(book_id))


func book_object_for(book_id: StringName) -> BookObject:
	return _book_objects.get(book_id)


func artifact_object_for(artifact_id: StringName) -> ArtifactObject:
	return _artifact_objects.get(artifact_id)


## The desk object of a book, letter or artifact (null if there is none).
func desk_object_for(resource_id: StringName) -> DeskObject:
	var object: DeskObject = _book_objects.get(resource_id)
	return object if object else _artifact_objects.get(resource_id)


## Library artifacts in manifest order, available or not.
func artifact_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for artifact_id: StringName in _artifact_objects:
		ids.append(artifact_id)
	return ids


## The book's spine in the shelf close-up, while it is open (null otherwise).
func spine_for(book_id: StringName) -> BookSpine:
	return shelf_view.spine_for(book_id)


func is_on_desk(resource_id: StringName) -> bool:
	var object := desk_object_for(resource_id)
	return object != null and object.visible and session.is_on_desk(resource_id)


func current_map() -> MapData:
	return _map


func last_viewed_page_id(book_id: StringName) -> StringName:
	return session.workspace.page_for(book_id)


## The most recently inspected map location as {"map_id", "pin_id"}, or {}. Not the
## place proposed in any findings (see GameSession.findings()).
func selected_location() -> Dictionary:
	return session.workspace.last_location()


func is_modal_open() -> bool:
	return reader.is_open() or scripture_reader.is_open() or map_view.is_open() or visitor_view.is_open() or notebook.is_open() \
		or calendar_view.is_open() or shelf_view.is_open() or inbox_view.is_open() or telephone_view.is_open() \
		or cabinet_view.is_open() or inspection_view.is_open() or comparison_view.is_open() \
		or drawers_view.is_open() or drawer_view.is_open() or drop_box_view.is_open() or pile_panel.is_open() \
		or doorway_view.is_open() or (telephone_call_view != null and telephone_call_view.is_open()) \
		or is_transitioning() or _diagnostics.visible or _save_notice.visible \
		or (options_screen != null and options_screen.is_open()) \
		or (location_view != null and location_view.is_open()) or (travel_sheet != null and travel_sheet.is_open()) \
		or is_world_view_open()


## Build 029: a world view is over the office (conversation, interlude, writing case,
## filing cabinet, town plan or journal).
func is_world_view_open() -> bool:
	return world != null and (world.is_presenting() or writing_case_view.is_open() or archive_view.is_open()
		or catalogue_view.is_open() or town_plan_sheet.is_open() or journal_panel.visible)


## A fade between the doorway, the seated visitor and the empty chair is under way.
func is_transitioning() -> bool:
	return _transition != null and _transition.is_valid() and _transition.is_running()


## Whose figure is in the visitor's chair across the desk (&"" when it is empty).
func seated_figure_id() -> StringName:
	return visitor_chair.seated().character_id()


## The home view: seated at the desk, with no other view or notice open.
func is_at_desk() -> bool:
	return session != null and facing() == OfficeRoom.DESK and not is_modal_open()


## The working board is in front (Build 012), with nothing open over it.
func is_at_board() -> bool:
	return session != null and facing() == OfficeRoom.BOARD and not is_modal_open()


## Which way the player faces: OfficeRoom.DESK (the seated view), a wall, or the board.
func facing() -> StringName:
	return session.workspace.facing if session else OfficeRoom.DESK


## The view of a wall (OfficeRoom.LEFT, REAR or RIGHT), or null for the desk.
func wall_view(of: StringName) -> WallView:
	return _walls.get(of)


## The wall a fixture stands against (OfficeRoom.DESK for the seated view's fixtures).
func wall_of_fixture(fixture: Control) -> StringName:
	for wall: StringName in _walls:
		if _walls[wall].is_ancestor_of(fixture):
			return wall
	return OfficeRoom.DESK


## The seated view's way to turn towards a wall.
func turn_button_toward(wall: StringName) -> TurnButton:
	match OfficeRoom.turn_between(OfficeRoom.DESK, wall):
		-1:
			return turn_left_button
		1:
			return turn_right_button
		2:
			return turn_around_button
	return null


## Whether a view of this kind (opened from `from`) can be opened now: nothing else is
## open, and the player faces where it is reached from (a storage fixture's wall; the
## board for what lies on the desk and for the comparison; the chair or the board for
## the notebook; else the seated view; OfficeRoom.allowed_facings).
func _can_open(kind: StringName, from: StringName = VIEW_NONE) -> bool:
	if session == null or is_modal_open():
		return false
	var allowed := OfficeRoom.allowed_facings(kind, from)
	return allowed.has(OfficeRoom.ANY) or allowed.has(facing())


func save_status_text() -> String:
	return _save_status.text if _save_status.visible else ""


func save_notice_text() -> String:
	return _save_notice_text.text if _save_notice.visible else ""


func save_notice_button(index: int) -> Button:
	return _save_notice_buttons[index]


## Whether the book, letter or artifact is shown as new/unread on the desk.
func is_marked_new(resource_id: StringName) -> bool:
	var book := book_object_for(resource_id)
	if book:
		return book.is_new()
	var artifact := artifact_object_for(resource_id)
	return artifact != null and artifact.is_new()


# --- Actions: the room ------------------------------------------------------------

## Turns to face `to`: OfficeRoom.DESK (back to the chair) or a wall. Works from the
## seated view or a wall with nothing open over it, never while a visitor is seated.
## Only the facing changes: nothing on the desk moves, no time passes, and an arrival
## under way waits (away from the chair the office is not at the desk). Focus goes,
## hidden, to the way back, so Enter undoes the turn.
func turn_to(to: StringName) -> bool:
	if session == null or is_modal_open() or not OfficeRoom.is_facing(to):
		return false
	var from := facing()
	if from == to:
		return true
	# Nothing is open over the room; a stale record (an unshown view after a recovered
	# save) must not hold the player in place.
	session.set_open_view(VIEW_NONE)
	if not session.turn_to(to):
		return false
	workspace.cancel_placement()
	_show_facing(to, true)
	_set_office_interactive(true)
	_render_markers()
	var back: Control
	if to == OfficeRoom.BOARD:
		back = board.back_button()
	elif to == OfficeRoom.DESK:
		back = desk_surface if from == OfficeRoom.BOARD else turn_button_toward(from)
	else:
		back = _walls[to].way_to(from)
	back.grab_focus(true)
	return true


## Opens the working board from the seated view (Build 012): the desktop from above,
## where the things on the desk are arranged, read and put away. Only from the chair
## with nothing open, and never while a visitor is seated (provisional: a consultation
## keeps the player in the chair). `focus_id`, something lying on the desk (as pressed in
## the seated view), is brought into focus there, visibly, without moving it.
func open_board(focus_id: StringName = &"") -> bool:
	if session == null or facing() != OfficeRoom.DESK or is_modal_open() or session.seated_case_id() != &"":
		return false
	if not turn_to(OfficeRoom.BOARD):
		return false
	board.set_status("")
	var object := desk_object_for(focus_id) if focus_id != &"" and session.is_on_desk(focus_id) else null
	if object:
		object.grab_focus()
	else:
		_focus_on_board()
	return true


## Focus (hidden) on the board: the thing on top of the desk, or the way back to the
## chair when the desk is clear.
func _focus_on_board() -> void:
	var on_desk := session.desk_resources()
	var top := desk_object_for(on_desk.back()) if not on_desk.is_empty() else null
	(top if top and top.visible else board.back_button()).grab_focus(true)


## "Back to your chair" (or Escape) from a wall: the seated view, as it was left.
func return_to_chair() -> bool:
	return turn_to(OfficeRoom.DESK)


## Shows the perspective `to`: its wall or the working board in front of the seated
## view, or neither. With `animate`, the new view slides in from the side the player
## turns towards (turning around crossfades, and so does looking down at the board or up
## from it); the state has already changed, so this is presentation only.
func _show_facing(to: StringName, animate := false) -> void:
	var from := _shown_facing
	_shown_facing = to
	_finish_turn()
	var seconds := 0.0 if _reduced_motion else HistorianOffice.turn_seconds
	if not animate or seconds <= 0.0 or from == to or not is_inside_tree():
		return
	if to == OfficeRoom.BOARD or from == OfficeRoom.BOARD:
		board.show()
		board.modulate.a = 0.0 if to == OfficeRoom.BOARD else 1.0
		_turn = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_turn.tween_property(board, "modulate:a", 1.0 if to == OfficeRoom.BOARD else 0.0, seconds * 0.7)
		_turn.tween_callback(_settle_walls)
		return
	var incoming: WallView = _walls.get(to)
	var outgoing: WallView = _walls.get(from)
	if outgoing:
		outgoing.show()
	_turn = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var step := OfficeRoom.turn_between(from, to)
	if step == 2:
		if incoming:
			incoming.modulate.a = 0.0
			_turn.tween_property(incoming, "modulate:a", 1.0, seconds)
		else:
			_turn.tween_property(outgoing, "modulate:a", 0.0, seconds)
	else:
		# Turning right brings into view what was on the right: the room moves left.
		var shift := -size.x * step
		if incoming:
			incoming.position.x = -shift
			_turn.tween_property(incoming, "position:x", 0.0, seconds)
		if outgoing:
			_turn.tween_property(outgoing, "position:x", shift, seconds)
	_turn.chain().tween_callback(_settle_walls)


## Ends a turn still sliding: every wall in place, only the current one shown.
func _finish_turn() -> void:
	if _turn and _turn.is_valid():
		_turn.kill()
	_settle_walls()


func _settle_walls() -> void:
	_turn = null
	for wall: StringName in _walls:
		var view := _walls[wall]
		view.position = Vector2.ZERO
		view.modulate.a = 1.0
		view.visible = wall == _shown_facing
	board.modulate.a = 1.0
	board.visible = _shown_facing == OfficeRoom.BOARD


## Back in the chair at once (a fallback when a view cannot be reopened on its wall).
func _sit_down_now() -> void:
	if facing() != OfficeRoom.DESK:
		session.set_open_view(VIEW_NONE)
		session.turn_to(OfficeRoom.DESK)
		_show_facing(OfficeRoom.DESK)


## At the board at once, by way of the chair (a fallback when something that lies on the
## desk cannot be reopened where it was opened from); in the chair if nobody can go there.
func _to_board_now() -> void:
	_sit_down_now()
	if session.seated_case_id() == &"" and session.turn_to(OfficeRoom.BOARD):
		_show_facing(OfficeRoom.BOARD)


## Focuses a fixture in view, or else the way towards the wall it stands on (from the
## board, the way back to the chair).
func _focus_fixture(fixture: Control) -> void:
	if fixture.is_visible_in_tree():
		fixture.grab_focus(true)
		return
	var wall := wall_of_fixture(fixture)
	var way: Control = null
	if facing() == OfficeRoom.BOARD:
		way = board.back_button()
	elif facing() == OfficeRoom.DESK:
		way = turn_button_toward(wall)
	elif _walls.has(facing()):
		way = _walls[facing()].way_to(wall)
	if way and way.is_visible_in_tree():
		way.grab_focus(true)


## A storage close-up's way back names the wall it was opened from.
func _label_way_back(sheet: OfficeSheet) -> void:
	sheet.close_button().text = "Back to the desk" if facing() == OfficeRoom.DESK else "Back to %s" % OfficeRoom.name_of(facing())


# --- Actions: the desk and storage ----------------------------------------------

## "Take to desk" in a storage close-up (the shelf, the tray, the cabinet or an opened
## drawer): lays the book, letter or artifact on the desk, on top of everything there,
## at the place it last lay (or a fresh one). Moving an object does not move the player
## (Build 012): the close-up stays open on the same wall, its list in place, with the
## thing now marked as lying on the desk and focus on the next thing that can be taken,
## so several can be taken in turn. Nothing else changes (no reading, no encounter).
## Refused unless the close-up that keeps it is open in front, and for anything already
## on the desk (there is one of each).
func retrieve_book(book_id: StringName) -> bool:
	if session == null or desk_object_for(book_id) == null or not session.is_available(book_id) \
			or session.is_on_desk(book_id) or is_transitioning():
		return false
	var close_up := _close_up_keeping(book_id)
	if close_up == null:
		return false
	session.retrieve_to_desk(book_id)
	_render_room()
	match close_up:
		shelf_view:
			shelf_view.keep_place(shelf_view.show_shelf.bind(session, _style_index))
		inbox_view:
			inbox_view.keep_place(inbox_view.show_inbox.bind(session))
		cabinet_view:
			cabinet_view.keep_place(cabinet_view.show_cabinet.bind(session))
		drawer_view:
			drawer_view.keep_place(drawer_view.show_drawer.bind(session, session.content.desk.drawer(drawer_view.drawer_id()), _style_index))
	close_up.after_take(book_id, "%s is on your desk now." % _title_of(book_id))
	return true


## The storage close-up open in front that keeps this resource, or null.
func _close_up_keeping(resource_id: StringName) -> OfficeSheet:
	var view: OfficeSheet = null
	match session.home_storage(resource_id):
		BookData.STORAGE_BOOKSHELF:
			view = shelf_view
		BookData.STORAGE_CORRESPONDENCE:
			view = inbox_view
		ArtifactData.STORAGE_CABINET:
			view = cabinet_view
		DeskData.STORAGE:
			view = drawer_view if drawer_view.drawer_id() == session.home_drawer(resource_id) else null
	# A close-up is hidden while anything opened from it is in front.
	return view if view and view.is_open() else null


## "Put away" on the working board: the book, letter or artifact goes back to its one
## home (its shelf, tray, cabinet or own drawer) at once. The player stays at the board
## (Build 012: no going to the home fixture); everything else on the desk stays exactly
## where it lies, and a short note says where it went. Focus moves to what is now on top.
func put_away(book_id: StringName) -> bool:
	if not is_at_board() or not session.is_on_desk(book_id):
		return false
	workspace.cancel_placement()
	session.return_to_storage(book_id)
	_render_room()
	board.set_status("%s is back %s." % [_title_of(book_id), _home_phrase(book_id)])
	_focus_on_board()
	return true


## Where a resource lives, for the player: "on the bookshelf", "in its desk drawer"...
func _home_phrase(resource_id: StringName) -> String:
	match session.home_storage(resource_id):
		BookData.STORAGE_CORRESPONDENCE:
			return "in the correspondence tray"
		ArtifactData.STORAGE_CABINET:
			return "in the specimen cabinet"
		DeskData.STORAGE:
			var drawer := session.content.desk.drawer(session.home_drawer(resource_id)) if session.content.desk else null
			return "in its drawer (%s)" % drawer.label.to_lower() if drawer else "in its desk drawer"
	return "on the bookshelf"


func _title_of(resource_id: StringName) -> String:
	var book := session.content.book(resource_id)
	if book:
		return book.title
	var artifact := session.content.artifact(resource_id)
	return artifact.title if artifact else String(resource_id)


## The fixture where a resource is kept when it is not on the desk.
func _storage_fixture(resource_id: StringName) -> Control:
	match session.home_storage(resource_id):
		BookData.STORAGE_CORRESPONDENCE:
			return correspondence_tray
		ArtifactData.STORAGE_CABINET:
			return specimen_cabinet
		DeskData.STORAGE:
			return desk_front
	return bookcase


## Opens a book or letter in the reader. From the desk (`from` VIEW_NONE) nothing
## else may be open; from the shelf or the tray, that close-up must be open and hold
## the resource, and closing the reader goes back to it. The Bible opens in the
## Scripture reader, at its reading position; it may also be opened from the notebook
## (opened at the desk), and closing it then goes back to the notebook.
func open_book(book_id: StringName, from: StringName = VIEW_NONE) -> bool:
	var book: BookData = _books.get(book_id)
	if book == null or not session.is_available(book_id):
		return false
	if book.is_scripture():
		return _open_scripture(book, from, session.workspace.page_for(book_id))
	match from:
		VIEW_NONE:
			if not _can_open(WorkspaceState.VIEW_BOOK):
				return false
		VIEW_SHELF:
			if not shelf_view.is_open() or book.storage != BookData.STORAGE_BOOKSHELF:
				return false
			shelf_view.hide()
		VIEW_INBOX:
			if not inbox_view.is_open() or book.storage != BookData.STORAGE_CORRESPONDENCE:
				return false
			inbox_view.hide()
		VIEW_DRAWER:
			if not drawer_view.is_open() or book.drawer == &"" or drawer_view.drawer_id() != book.drawer:
				return false
			drawer_view.hide()
		_:
			return false
	_set_office_interactive(false)
	_reader_from = from
	var back: Array = {VIEW_NONE: ["Back to desk", "the desk"], VIEW_SHELF: ["Back to shelf", "the bookshelf"],
		VIEW_INBOX: ["Back to tray", "the correspondence tray"], VIEW_DRAWER: ["Back to drawer", "the desk drawer"]}[from]
	reader.open_book(book, session.workspace.page_for(book_id), back[0], back[1])
	session.record_page_viewed(book_id, reader.current_page().id)
	session.set_open_view(WorkspaceState.VIEW_BOOK, book_id, from)
	reader.set_compare_offered(session.can_compare_from(WorkspaceState.VIEW_BOOK, book_id, from))
	_refresh_collect()
	_render_markers()
	return true


## Opens the Bible from the notebook at a passage collected for `case_id`. When that
## inquiry is the one research goes to, the passage is shown selected.
func open_passage(case_id: StringName, passage_id: StringName) -> bool:
	var corpus := session.content.scripture()
	var passage := corpus.resolve(passage_id) if corpus else null
	if passage == null or not passage.is_valid() or not notebook.is_open() or _notebook_from != VIEW_NONE:
		return false
	var book: BookData = _books.get(session.content.scripture_volume_id)
	if book == null or not session.is_available(book.id):
		return false
	if not _open_scripture(book, WorkspaceState.VIEW_NOTEBOOK, ScriptureCorpus.make_id(passage.book.key, passage.chapter, passage.first)):
		return false
	if case_id == session.active_case_id():
		scripture_reader.select_passage(passage.id())
	return true


func _open_scripture(book: BookData, from: StringName, verse_id: StringName) -> bool:
	match from:
		VIEW_NONE:
			if not _can_open(WorkspaceState.VIEW_BOOK):
				return false
		VIEW_SHELF:
			if not shelf_view.is_open():
				return false
			shelf_view.hide()
		WorkspaceState.VIEW_NOTEBOOK:
			if not notebook.is_open() or _notebook_from != VIEW_NONE:
				return false
			notebook.hide()
		_:
			return false
	_set_office_interactive(false)
	_reader_from = from
	var back: Array = {VIEW_NONE: ["Back to desk", "the desk"], VIEW_SHELF: ["Back to shelf", "the bookshelf"],
		WorkspaceState.VIEW_NOTEBOOK: ["Back to notebook", "the research notebook"]}[from]
	scripture_reader.open_volume(book, verse_id, back[0], back[1])
	session.record_scripture_viewed(book.id, scripture_reader.position_id())
	session.set_open_view(WorkspaceState.VIEW_BOOK, book.id, from)
	scripture_reader.set_compare_offered(session.can_compare_from(WorkspaceState.VIEW_BOOK, book.id, from))
	_refresh_scripture()
	_render_markers()
	return true


## Opens the bookshelf close-up, facing the wall it stands against.
func open_shelf() -> bool:
	if not _can_open(VIEW_SHELF):
		return false
	_set_office_interactive(false)
	shelf_view.show_shelf(session, _style_index)
	_label_way_back(shelf_view)
	session.set_open_view(VIEW_SHELF)
	return true


## Opens the correspondence tray's close-up, facing the wall it stands against.
func open_inbox() -> bool:
	if not _can_open(VIEW_INBOX):
		return false
	_set_office_interactive(false)
	inbox_view.show_inbox(session)
	_label_way_back(inbox_view)
	session.set_open_view(VIEW_INBOX)
	return true


## Opens the specimen cabinet's close-up, facing the wall it stands against.
func open_cabinet() -> bool:
	if not _can_open(VIEW_CABINET):
		return false
	_set_office_interactive(false)
	cabinet_view.show_cabinet(session)
	_label_way_back(cabinet_view)
	session.set_open_view(VIEW_CABINET)
	return true


## Opens the drop box by the door (Build 014), from the chair: the post that has come.
func open_drop_box() -> bool:
	if not _can_open(VIEW_DROP_BOX) or not session.is_valid_view(VIEW_DROP_BOX, &"", VIEW_NONE):
		return false
	_set_office_interactive(false)
	drop_box_view.show_drop_box(session)
	session.set_open_view(VIEW_DROP_BOX)
	return true


## "Open the parcel" in the drop box: its contents can now be seen there. Nothing is
## read or looked at. The player stays at the drop box.
func open_parcel(delivery_id: StringName) -> bool:
	if not drop_box_view.is_open() or not session.open_parcel(delivery_id):
		return false
	drop_box_view.keep_place(drop_box_view.show_drop_box.bind(session))
	var delivery := session.content.delivery(delivery_id)
	var inside: PackedStringArray = []
	for resource_id in session.package_contents(delivery):
		inside.append(_title_of(resource_id))
	drop_box_view.after_unpack("You opened it. Inside: %s." % ", ".join(inside))
	return true


## "Put in …" or "Take to desk" in the drop box: the thing leaves the box, once, for its
## own home or for the desk (on top of everything); the player stays at the drop box,
## told where it went. A letter stays unread, an object not looked at.
func take_from_drop_box(resource_id: StringName, to_desk: bool) -> bool:
	if not drop_box_view.is_open() or not session.take_from_drop_box(resource_id, to_desk):
		return false
	_render_room()
	drop_box_view.keep_place(drop_box_view.show_drop_box.bind(session))
	drop_box_view.after_unpack("%s is %s now." % [_title_of(resource_id),
		"on your desk" if to_desk else _home_phrase(resource_id).trim_prefix("back ")])
	return true


## Opens an artifact for close inspection, at `view_id` if given, else at the face
## last looked at. From the desk (`from` VIEW_NONE) nothing else may be open; from the
## cabinet, its close-up must be open; from the notebook, the notebook must be open at
## the desk. Stopping goes back to where it was opened from. Looking at a face records
## it as seen, never as collected.
func open_artifact(artifact_id: StringName, from: StringName = VIEW_NONE, view_id: StringName = &"") -> bool:
	var artifact := session.content.artifact(artifact_id)
	if artifact == null or not session.is_available(artifact_id):
		return false
	match from:
		VIEW_NONE:
			if not _can_open(VIEW_ARTIFACT):
				return false
		VIEW_CABINET:
			if not cabinet_view.is_open() or artifact.storage != ArtifactData.STORAGE_CABINET:
				return false
			cabinet_view.hide()
		WorkspaceState.VIEW_NOTEBOOK:
			if not notebook.is_open() or _notebook_from != VIEW_NONE:
				return false
			notebook.hide()
		VIEW_DRAWER:
			if not drawer_view.is_open() or artifact.drawer == &"" or drawer_view.drawer_id() != artifact.drawer:
				return false
			drawer_view.hide()
		_:
			return false
	_set_office_interactive(false)
	_inspection_from = from
	var face := view_id if artifact.view(view_id) else session.face_to_show(artifact_id)
	var frames: Dictionary[StringName, WorkspaceState.ViewFrame] = {}
	for candidate in artifact.views:
		var frame := session.workspace.frame_for(candidate.id)
		if frame:
			frames[candidate.id] = frame
	var back: Array = {VIEW_NONE: ["Back to desk", "the desk"], VIEW_CABINET: ["Back to cabinet", "the specimen cabinet"],
		WorkspaceState.VIEW_NOTEBOOK: ["Back to notebook", "the research notebook"],
		VIEW_DRAWER: ["Back to drawer", "the desk drawer"]}[from]
	inspection_view.open_artifact(artifact, face, frames, back[0], back[1])
	session.record_face_viewed(artifact_id, inspection_view.current_view_id())
	session.set_open_view(VIEW_ARTIFACT, artifact_id, from)
	inspection_view.set_compare_offered(session.can_compare_from(VIEW_ARTIFACT, artifact_id, from))
	_refresh_inspection_collect()
	_render_markers()
	return true


## Opens the telephone's directory, facing the wall it stands against, or answers a ringing call.
func open_telephone() -> bool:
	if telephone_host != null and telephone_host.is_ringing() and not is_modal_open() and not _is_telephone_blocked():
		return answer_telephone_call()
	if not _can_open(WorkspaceState.VIEW_TELEPHONE):
		return false
	_set_office_interactive(false)
	telephone_view.show_directory(session, "", telephone_host)
	_label_way_back(telephone_view)
	session.set_open_view(WorkspaceState.VIEW_TELEPHONE)
	return true


## Opens a map: the one named, or the one the wall shows (the last looked at).
func open_map(map_id: StringName = &"") -> bool:
	var map := _map_named(map_id) if map_id != &"" else _map
	if map == null or not _can_open(WorkspaceState.VIEW_MAP) or not session.is_available(map.id):
		return false
	_set_office_interactive(false)
	_show_map(map)
	return true


## Maps available now, in manifest order.
func available_map_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for map in _maps:
		if session.is_available(map.id):
			ids.append(map.id)
	return ids


func _show_map(map: MapData) -> void:
	_map = map
	wall_map.set_map(map, _map_artwork.get(map.id))
	session.record_map_viewed(map.id)
	map_view.open_map(map, _map_artwork.get(map.id), session.workspace.pin_for(map.id))
	session.set_open_view(WorkspaceState.VIEW_MAP, map.id)
	var ids := available_map_ids()
	var next := ids[(ids.find(map.id) + 1) % ids.size()] if ids.size() > 1 else &""
	map_view.set_other_map(next, _map_named(next).title if next != &"" else "")
	_refresh_map_findings()


func _map_named(map_id: StringName) -> MapData:
	for map in _maps:
		if map.id == map_id:
			return map
	return null


## Opens the calendar: today's date and the choice to end the day.
func open_calendar() -> bool:
	if not _can_open(&"calendar"):
		return false
	_set_office_interactive(false)
	calendar_view.show_confirm(session.progress.day, session.open_case_ids().size(), session.visitors_at_door().size(),
		session.is_night(), session.expected_arrivals().size(), session.is_day_quiet())
	return true


## Opens the notebook at the desk; `keep_list` keeps the list it last showed (coming
## back to it from something opened from it).
func open_notebook(keep_list := false) -> bool:
	if not _can_open(WorkspaceState.VIEW_NOTEBOOK):
		return false
	_set_office_interactive(false)
	_notebook_from = VIEW_NONE
	notebook.can_read_scripture = true
	notebook.open_notebook(session, "Close", keep_list)
	session.set_open_view(WorkspaceState.VIEW_NOTEBOOK)
	return true


# --- Actions: the desk's drawers -----------------------------------------------------

## Looks at the desk from the player's side: every drawer in view. Only from the seated
## view with nothing else open, and never while a visitor is seated. Nothing on the
## desk moves; arrivals wait (the office is not at the desk).
func open_desk_drawers() -> bool:
	if not _can_open(VIEW_DRAWERS) or not session.has_desk() or not session.set_open_view(VIEW_DRAWERS):
		return false
	_set_office_interactive(false)
	drawers_view.show_desk(session.content.desk)
	return true


## Tries a drawer from the drawers view. A locked one answers plainly and stays shut
## (nothing about its contents is shown or recorded); an accessible one is opened (the
## first time, finding what is in it) and shown.
func open_drawer(drawer_id: StringName) -> bool:
	if not drawers_view.is_open() or drawers_view.is_covered() or is_transitioning() \
			or session.content.desk == null or session.content.desk.drawer(drawer_id) == null:
		return false
	if not session.open_drawer(drawer_id):
		drawers_view.show_locked(drawer_id)
		return false
	_show_drawer(drawer_id)
	return true


func _show_drawer(drawer_id: StringName) -> void:
	drawers_view.set_covered(true)
	drawer_view.show_drawer(session, session.content.desk.drawer(drawer_id), _style_index)
	session.set_open_view(VIEW_DRAWER, drawer_id)
	_render_markers()


## The drawer was closed: back to the desk's drawers, with that drawer focused.
func _on_drawer_closed() -> void:
	var drawer_id := session.workspace.open_view_id if session.workspace.open_view == VIEW_DRAWER else &""
	if not drawers_view.is_open():
		return
	drawers_view.set_covered(false)
	session.set_open_view(VIEW_DRAWERS)
	_render_markers()
	drawers_view.focus_drawer(drawer_id)


## "Back to your chair": the seated view, as it was left.
func _on_drawers_closed() -> void:
	drawer_view.hide()
	session.set_open_view(VIEW_NONE)
	_set_office_interactive(true)
	_render_markers()
	desk_front.grab_focus(true)


## Leaves the drawers without their own way back (going to the desk with something,
## or into a comparison): both views hide, nothing is recorded.
func _leave_drawers() -> void:
	drawer_view.hide()
	drawers_view.hide()
	drawers_view.set_covered(false)


# --- Actions: comparison -------------------------------------------------------------

## Opens the comparative workspace from the board ("Compare"): the last pair as it was
## left; an empty pane offers the choice of what lies on the desk. Closing returns to
## the board. Refused anywhere else.
func open_comparison() -> bool:
	if not _can_open(VIEW_COMPARE) or not session.open_comparison_view():
		return false
	_set_office_interactive(false)
	_show_comparison()
	return true


## "Compare" in a book, letter, the Bible or an inspection opened from the board: its
## source (lying on the desk) goes in the left pane, where that view shows it; the right
## pane keeps what it last showed (or offers the chooser). Closing the comparison
## returns to that view (`kind`, `resource_id`, opened from `from`). Refused for a view
## opened anywhere else (the session decides: GameSession.can_compare_from).
func _compare_from(kind: StringName, resource_id: StringName, from: StringName) -> bool:
	if comparison_view.is_open() or not session.can_compare_from(kind, resource_id, from) \
			or not session.open_comparison_view(kind, resource_id, from):
		return false
	# Closing the comparison reopens the drawers, the drawer and this view in turn.
	_leave_drawers()
	match kind:
		WorkspaceState.VIEW_BOOK:
			if scripture_reader.is_open():
				session.record_scripture_viewed(resource_id, scripture_reader.position_id())
				scripture_reader.dismiss()
			else:
				session.record_page_viewed(resource_id, reader.current_page().id)
				reader.dismiss()
			_reader_from = VIEW_NONE
		VIEW_ARTIFACT:
			inspection_view.dismiss()
			_inspection_from = VIEW_NONE
	session.compare_source(0, resource_id)
	_show_comparison()
	return true


func _show_comparison() -> void:
	var back := session.workspace.comparison_back_view
	var back_id := session.workspace.comparison_back_id
	var back_to := "the desk"
	if back == WorkspaceState.VIEW_BOOK:
		back_to = _books[back_id].title if _books.has(back_id) else "the book"
	elif back == VIEW_ARTIFACT:
		back_to = session.content.artifact(back_id).title
	comparison_view.open(back_to)
	for pane in WorkspaceState.COMPARE_PANES:
		_render_pane(pane)
	_refresh_comparison()
	comparison_view.focus_pane(0)


## Shows in a pane what the session says it holds, or the chooser when it holds nothing
## (as when its source was put away: the session has emptied it).
func _render_pane(pane: int) -> void:
	var source := session.compared(pane)
	if source == null:
		comparison_view.show_chooser(pane, _chooser_entries())
		return
	match source.kind:
		WorkspaceState.VIEW_BOOK:
			comparison_view.show_book(pane, _books[source.resource_id], source.at)
		VIEW_ARTIFACT:
			comparison_view.show_artifact(pane, session.content.artifact(source.resource_id), source.at, source.frames)
		WorkspaceState.VIEW_MAP:
			var map := _map_named(source.resource_id)
			comparison_view.show_map(pane, map, _map_artwork.get(map.id), source.at)


## What lies on the desk to compare, under plain headings (books, letters, then
## photographs and objects, each in manifest order). Titles only: nothing hints at an
## inquiry, and nothing in its storage or on the wall is listed.
func _chooser_entries() -> Array[Dictionary]:
	var groups: Dictionary[String, Array] = {"Books": [], "Letters": [], "Photographs and objects": []}
	for resource_id in session.comparable_resources():
		var book := session.content.book(resource_id)
		var artifact := session.content.artifact(resource_id)
		if book:
			groups["Letters" if book.is_correspondence() else "Books"].append({"id": resource_id, "title": book.title})
		elif artifact:
			groups["Photographs and objects"].append({"id": resource_id, "title": artifact.title})
	var entries: Array[Dictionary] = []
	for group: String in groups:
		for entry: Dictionary in groups[group]:
			entry["group"] = group
			entries.append(entry)
	return entries


## Keeps what the panes show in the session before anything changes: a wheel or
## trackpad frame still settling, and where each Bible pane has been scrolled to.
func _flush_comparison() -> void:
	if comparison_view == null:
		return
	comparison_view.flush_pending_frames()
	for pane in WorkspaceState.COMPARE_PANES:
		_sync_scripture_pane(pane)


func _sync_scripture_pane(pane: int) -> void:
	var source := session.compared(pane)
	var view := comparison_view.scripture_reader(pane)
	if source and view and view.volume_id() == source.resource_id and comparison_view.resource_in(pane) == source.resource_id:
		session.compare_move(pane, view.position_id())


func _on_comparison_change_requested(pane: int) -> void:
	_sync_scripture_pane(pane)
	comparison_view.show_chooser(pane, _chooser_entries(), session.compared(pane) != null)


func _on_comparison_source_chosen(pane: int, resource_id: StringName) -> void:
	comparison_view.flush_pane(pane)
	_sync_scripture_pane(pane)
	var current := session.compared(pane)
	if current == null or current.resource_id != resource_id:
		if not session.compare_source(pane, resource_id):
			return
	_render_pane(pane)
	_refresh_comparison()


## A pane turned a page, changed chapter or showed another face: that pane's place.
func _on_pane_moved(pane: int, at: StringName) -> void:
	session.compare_move(pane, at)
	_refresh_comparison()


func _on_pane_pin_selected(pane: int, pin_id: StringName) -> void:
	session.compare_move(pane, pin_id)
	var source := session.compared(pane)
	if source:
		location_selected.emit(source.resource_id, pin_id)
	_refresh_comparison()


func _on_pane_frame_settled(pane: int, view_id: StringName, zoom: float, center: Vector2) -> void:
	session.compare_frame(pane, view_id, zoom, center)


func _on_pane_collect_toggled(_pane: int, evidence_id: StringName) -> void:
	var case_id := session.active_case_id()
	if session.is_collected(case_id, evidence_id):
		session.release_evidence(case_id, evidence_id)
	else:
		session.collect_evidence(case_id, evidence_id)
	_refresh_comparison()


## Both panes' collect controls and the shared line naming the inquiry, from the
## session, with the same rules as the single views.
func _refresh_comparison() -> void:
	if not comparison_view.is_open():
		return
	var case_id := session.active_case_id()
	comparison_view.set_inquiry(_case_title(case_id), session.open_case_ids().size())
	for pane in WorkspaceState.COMPARE_PANES:
		match comparison_view.showing(pane):
			WorkspaceState.VIEW_BOOK:
				if comparison_view.is_scripture(pane):
					_refresh_scripture(comparison_view.scripture_reader(pane))
				else:
					_refresh_collect(comparison_view.book_reader(pane))
			VIEW_ARTIFACT:
				_refresh_inspection_collect(comparison_view.inspection_view(pane))
			WorkspaceState.VIEW_MAP:
				_refresh_map_findings(comparison_view.map_view(pane))


## The comparison closed: back to the view it was opened from (as it was before
## comparing), or to the desk.
func _on_comparison_closed() -> void:
	_flush_comparison()
	var back := session.workspace.comparison_back_view
	var back_id := session.workspace.comparison_back_id
	var back_from := session.workspace.comparison_back_from
	session.set_open_view(VIEW_NONE)
	_set_office_interactive(true)
	_render_markers()
	if back == VIEW_NONE or not _reopen_view(back, back_id, back_from, true):
		_focus_fixture(board.compare_button())


# --- Actions: visitors --------------------------------------------------------------

## Answers the door: the one visitor waiting, a choice of whom to see when several
## are waiting, or an empty corridor. Answering changes nothing about anyone. (With a
## visitor seated, their consultation is shown instead; it is normally already open.)
func open_visitor() -> bool:
	if not _can_open(VIEW_DOORWAY):
		return false
	if session.seated_case_id() != &"":
		return show_seated_visitor()
	var visitors := session.visitors_at_door()
	if visitors.size() == 1:
		return answer_door_for(visitors[0].id)
	_set_office_interactive(false)
	if visitors.is_empty():
		doorway_view.show_empty()
	else:
		_show_visitor_chooser()
	return true


## Opens the door to one visitor waiting there (from the door, the chooser or a
## restart): their portrait, name and greeting, and the choice to invite them in or
## ask them to come another time. Refuses anyone not at the door, and while someone
## is seated.
func answer_door_for(case_id: StringName) -> bool:
	var inquiry := session.content.inquiry(case_id)
	if inquiry == null or not session.is_at_door(case_id) or session.seated_case_id() != &"" or facing() != OfficeRoom.DESK:
		return false
	if is_modal_open() and not (doorway_view.is_open() and not is_transitioning()):
		return false
	_set_office_interactive(false)
	var person := session.content.character(inquiry.visitor_id)
	doorway_view.show_doorway(inquiry, person, _doorway_speech(inquiry), session.is_received(case_id), _others_at_door(case_id))
	session.set_open_view(VIEW_DOORWAY, case_id)
	return true


## "Invite … in" at the doorway: the visitor is seated at once (the only state change),
## then the doorway fades and the home view returns with them already in the chair
## across the desk, and their consultation opens beside them. Repeating it changes
## nothing.
func invite_in(case_id: StringName) -> bool:
	if not doorway_view.is_open() or doorway_view.case_id() != case_id or is_transitioning():
		return false
	if not session.invite_in(case_id):
		return false
	doorway_view.set_busy(true)
	# The consultation appears partway through the fade; it takes no input until the
	# fade has finished (pointer, touch, keyboard and Escape alike).
	visitor_view.set_busy(true)
	var inquiry := session.content.inquiry(case_id)
	var person := session.content.character(inquiry.visitor_id)
	_refresh_inquiry_ui()
	_departing = null
	visitor_chair.seated().show_character(person)
	_fade(_invitation_step, _finish_invitation)
	return true


## Shows the consultation with the visitor already seated (after a restart, or a
## notice), with them in the chair. Refuses when nobody is seated.
func show_seated_visitor() -> bool:
	if session.seated_case_id() == &"" or facing() != OfficeRoom.DESK or (is_modal_open() and not visitor_view.is_open()):
		return false
	_set_office_interactive(false)
	_render_chair()
	_show_seated()
	_refresh_inquiry_ui()
	return true


# --- Loading, saving and restoring ----------------------------------------------

func _load_library() -> LibraryLoader.Result:
	var single_book := _command_line_value("--book=", book_path)
	if not single_book.is_empty():
		return LibraryLoader.single_book(single_book)
	var single_artifact := _command_line_value("--artifact=", artifact_path)
	if not single_artifact.is_empty():
		return LibraryLoader.single_artifact(single_artifact)
	var path := _command_line_value("--library=", library_path)
	if preloaded_library != null and path == library_path:
		return preloaded_library
	return LibraryLoader.load_file(path)


# --- Returning to the title (Build 017) --------------------------------------------

## A small control in the room's top-left corner, beneath every close-up and notice,
## so it is reachable from the chair, the walls and the board, never mid-reading.
func _add_title_button() -> void:
	title_button = Button.new()
	title_button.name = "TitleButton"
	title_button.text = "Title"
	title_button.tooltip_text = "Save and return to the title screen"
	title_button.custom_minimum_size = Vector2(88, 44)
	title_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	title_button.position = Vector2(120, 8)
	add_child(title_button)
	move_child(title_button, _save_status.get_index())
	title_button.pressed.connect(return_to_title)


## Writes anything pending and leaves for the title. A save that fails keeps the player
## in the office with a choice; nothing is lost silently. Returns true if it left.
func return_to_title() -> bool:
	if not title_return_enabled or _leaving or is_transitioning() or _save_notice.visible:
		return false
	if autosaver.enabled:
		autosaver.flushing.emit()
		# Also retry a save that failed earlier and has had no action since.
		var error := autosaver.save_now() if autosaver.is_pending() or autosaver.last_error != OK else OK
		if error != OK:
			_show_save_notice("Could not save",
				"Your latest progress could not be saved (%s). Your earlier progress is still on disk.\n\nIf you leave now, what you did since the last successful save is lost." % error_string(error),
				["Stay in the office", "Leave without saving"], [Callable(), _leave_for_title])
			return false
	_leave_for_title()
	return true


func _leave_for_title() -> void:
	if _leaving:
		return
	_leaving = true
	# Nothing more is written by this office: the title owns the slots from here.
	autosaver.enabled = false
	title_requested.emit()


## Decides where (and whether) to save, loads the slot and creates the session.
## Returns true when a saved game was restored without any problem.
func _start_session(library: LibraryLoader.Result) -> bool:
	autosaver = Autosaver.new()
	autosaver.name = "Autosaver"
	add_child(autosaver)
	autosaver.save_failed.connect(_on_save_failed)
	autosaver.save_succeeded.connect(_on_save_succeeded)
	autosaver.flushing.connect(inspection_view.flush_pending_frame)
	autosaver.flushing.connect(_flush_comparison)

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
			if not loaded.decoded.relocated.is_empty():
				autosaver.request_save()
				_pending_notice = _show_save_notice.bind("Where you are", loaded.decoded.relocated, ["Continue"])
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
		or not _command_line_value("--artifact=", artifact_path).is_empty() \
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
	session.changed.connect(_render_light)
	_render_light()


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


## Reopens the saved view, and the view it returns to. A seated visitor is always
## shown: they sit across the desk until the consultation ends. Nothing is faded on a
## restart: the room simply is as it was.
func _restore_open_view() -> void:
	var view := session.workspace.open_view
	var resource_id := session.workspace.open_view_id
	var from := session.workspace.open_view_from
	var seated := session.seated_case_id()
	match view:
		WorkspaceState.VIEW_BOOK, VIEW_ARTIFACT, WorkspaceState.VIEW_MAP:
			_reopen_view(view, resource_id, from)
		VIEW_COMPARE:
			if seated == &"":
				_set_office_interactive(false)
				_show_comparison()
		WorkspaceState.VIEW_NOTEBOOK:
			if from == VIEW_VISITOR and seated != &"":
				show_seated_visitor()
				_open_notebook_from_visitor()
			else:
				open_notebook()
		WorkspaceState.VIEW_VISITOR:
			show_seated_visitor()
		VIEW_DOORWAY:
			answer_door_for(resource_id)
		VIEW_SHELF:
			open_shelf()
		VIEW_INBOX:
			open_inbox()
		WorkspaceState.VIEW_TELEPHONE:
			open_telephone()
		VIEW_CABINET:
			open_cabinet()
		VIEW_DROP_BOX:
			open_drop_box()
		VIEW_DRAWERS:
			open_desk_drawers()
		VIEW_DRAWER:
			if open_desk_drawers() and not open_drawer(resource_id):
				drawers_view.focus_drawer(resource_id)
	if seated != &"" and not visitor_view.is_open() and not notebook.is_open():
		comparison_view.hide()
		reader.close()
		scripture_reader.close()
		map_view.close()
		shelf_view.close()
		inbox_view.close()
		telephone_view.close()
		cabinet_view.close()
		drop_box_view.close()
		inspection_view.close()
		doorway_view.hide()
		_leave_drawers()
		show_seated_visitor()


## Opens a book, an artifact or a map as it was opened before (from its storage, the
## notebook at the desk, or the desk), first opening what it returns to. Used on a
## restart and when the comparison closes. `keep_list`: the notebook keeps the list it
## showed. Returns false when it could not be opened at all.
func _reopen_view(kind: StringName, resource_id: StringName, from: StringName, keep_list := false) -> bool:
	var seated := session.seated_case_id()
	match kind:
		WorkspaceState.VIEW_BOOK:
			if from == VIEW_SHELF:
				open_shelf()
			elif from == VIEW_INBOX:
				open_inbox()
			elif from == WorkspaceState.VIEW_NOTEBOOK and seated == &"":
				open_notebook(keep_list)
			elif from == VIEW_DRAWER:
				_reopen_drawer_of(resource_id)
			if not open_book(resource_id, from):
				shelf_view.close()
				inbox_view.close()
				notebook.close()
				_leave_drawers()
				_to_board_now()
				return open_book(resource_id)
			return true
		VIEW_ARTIFACT:
			if from == VIEW_CABINET:
				open_cabinet()
			elif from == WorkspaceState.VIEW_NOTEBOOK and seated == &"":
				open_notebook(keep_list)
			elif from == VIEW_DRAWER:
				_reopen_drawer_of(resource_id)
			if not open_artifact(resource_id, from):
				cabinet_view.close()
				notebook.close()
				_leave_drawers()
				_to_board_now()
				return open_artifact(resource_id)
			return true
		WorkspaceState.VIEW_MAP:
			return open_map(resource_id) or open_map()
	return false


## Opens the drawers and the home drawer of a resource, as they were before reading it.
func _reopen_drawer_of(resource_id: StringName) -> void:
	var drawer_id := session.home_drawer(resource_id)
	if drawer_id != &"" and session.is_drawer_opened(drawer_id) and open_desk_drawers():
		open_drawer(drawer_id)


func _populate(library: LibraryLoader.Result) -> void:
	for i in library.books.size():
		var book := library.books[i]
		_books[book.id] = book
		_style_index[book.id] = BookObject.SCRIPTURE_STYLE_INDEX if book.is_scripture() else i
		var object: BookObject = BOOK_OBJECT_SCENE.instantiate()
		object.name = "Book_%s" % book.id
		object.visible = false
		workspace.add_child(object)
		object.set_book(book, _style_index[book.id])
		workspace.register_object(object)
		object.moved.connect(_on_object_moved.bind(object))
		object.put_away_requested.connect(put_away.bind(book.id))
		_book_objects[book.id] = object

	for artifact in library.artifacts:
		var object := ArtifactObject.new()
		object.name = "Artifact_%s" % artifact.id
		object.visible = false
		workspace.add_child(object)
		object.set_artifact(artifact)
		workspace.register_object(object)
		object.moved.connect(_on_object_moved.bind(object))
		object.put_away_requested.connect(put_away.bind(artifact.id))
		_artifact_objects[artifact.id] = object

	for map in library.maps:
		_maps.append(map)
		_map_artwork[map.id] = load(map.artwork) as Texture2D if not map.artwork.is_empty() else null
	_choose_wall_map()


## The wall shows the map last looked at, or else the first available one.
func _choose_wall_map() -> void:
	var ids := available_map_ids()
	if _map == null or not ids.has(_map.id):
		var first := _map_named(ids[0]) if not ids.is_empty() else (_maps[0] if not _maps.is_empty() else null)
		var saved := _map_named(session.workspace.open_view_id) if session.workspace.open_view == WorkspaceState.VIEW_MAP else null
		_map = saved if saved and ids.has(saved.id) else first
	if _map:
		wall_map.set_map(_map, _map_artwork.get(_map.id))


func _start_arrivals() -> void:
	arrivals = ArrivalDirector.new()
	arrivals.name = "Arrivals"
	arrivals.arrival_seconds = ArrivalDirector.seconds_from_command_line()
	arrivals.session = session
	arrivals.window = office_window
	arrivals.can_present = is_at_desk
	arrivals.knocked.connect(_on_knocked)
	add_child(arrivals)


# --- Rendering ------------------------------------------------------------------

## Renders everything in the room from the session.
func _render_room() -> void:
	_render_desk()
	_render_chair()
	_render_markers()
	_choose_wall_map()
	if _map:
		wall_map.visible = session.is_available(_map.id)
	_refresh_inquiry_ui()


## Shows exactly the resources on the desk, at their saved positions, in their saved
## stacking order (back to front): on the working board, and in perspective in the
## seated view.
func _render_desk() -> void:
	for book_id: StringName in _book_objects:
		_book_objects[book_id].visible = session.is_on_desk(book_id)
	for artifact_id: StringName in _artifact_objects:
		_artifact_objects[artifact_id].visible = session.is_on_desk(artifact_id)
	for book_id in session.desk_resources():
		var object := desk_object_for(book_id)
		if object == null:
			continue
		object.normalized_position = session.workspace.desk_entry(book_id).position
		object.apply_normalized_position()
		object.move_to_front()
		# In a pile only the top thing offers its buttons, and the pile's list.
		var pile := session.pile_of(book_id)
		object.set_pile_state(pile.find(book_id), pile.size())
	# The placement bar stays above whatever is on the desk.
	workspace.keep_placement_bar_on_top()
	_render_surface()


## The seated view's picture of the desk: the same record, through DeskProjection.
func _render_surface() -> void:
	var items: Array[DeskSurface.Item] = []
	for resource_id in session.desk_resources():
		var object := desk_object_for(resource_id)
		if object == null:
			continue
		var item := DeskSurface.Item.new()
		item.resource_id = resource_id
		item.position = session.workspace.desk_entry(resource_id).position
		item.object_size = object.size
		item.footprint = object.footprint()
		item.new = session.is_unread(resource_id)
		if object is BookObject:
			var colours: Dictionary = (object as BookObject).cover_colours()
			item.kind = &"letter" if (object as BookObject).is_letter else &"book"
			item.title = (object as BookObject).cover_title()
			item.cloth = colours.cloth
			item.edge = colours.edge
			item.ink = colours.ink
		else:
			item.kind = &"artifact"
			item.title = (object as ArtifactObject).title()
			item.texture = (object as ArtifactObject).picture()
			item.ink = Color(0.95, 0.9, 0.78)
		items.append(item)
	desk_surface.show_desk(items)


## New/unread marks on desk objects, and the bookcase's and tray's contents.
func _render_markers() -> void:
	for book_id: StringName in _book_objects:
		_book_objects[book_id].set_new(session.is_unread(book_id))
	var spines: Array[Color] = []
	var new_on_shelf := false
	for book_id in session.stored_resources(BookData.STORAGE_BOOKSHELF):
		spines.append(BookObject.cover_style(_style_index[book_id]).cloth)
		new_on_shelf = new_on_shelf or session.is_unread(book_id)
	bookcase.set_books(spines, new_on_shelf)
	# The tray shows what is in it; a letter on the desk carries its own unread mark.
	var in_tray := session.stored_resources(BookData.STORAGE_CORRESPONDENCE)
	correspondence_tray.set_counts(in_tray.size(), in_tray.filter(session.is_unread).size())
	var new_artifacts := 0
	for artifact_id: StringName in _artifact_objects:
		var new := session.is_unread(artifact_id)
		_artifact_objects[artifact_id].set_new(new)
		# The cabinet speaks only for its own things; the desk front for the drawers'.
		new_artifacts += 1 if new and session.home_storage(artifact_id) == ArtifactData.STORAGE_CABINET \
			and not session.in_drop_box(artifact_id) else 0
	specimen_cabinet.set_counts(session.stored_resources(ArtifactData.STORAGE_CABINET).size(), new_artifacts)
	# Something found in a drawer, lying there unlooked-at; nothing before it is found.
	var new_in_drawers := false
	if session.content.desk:
		for drawer_id in session.progress.opened_drawers:
			new_in_drawers = new_in_drawers or session.drawer_contents(drawer_id).any(session.is_unread)
	desk_front.visible = session.has_desk()
	desk_front.set_new(new_in_drawers)
	# The drop box shows that post is waiting, and how much; never what.
	var letters := 0
	var parcels := 0
	for delivery in session.drop_box_packages():
		if delivery.is_parcel():
			parcels += 1
		else:
			letters += 1
	drop_box.visible = not session.content.deliveries().is_empty()
	drop_box.set_waiting(letters, parcels)
	# The ways to turn say which wall holds something new (never what).
	var new_at := {}
	for storage: String in OfficeRoom.STORAGE_VIEWS:
		var wall := OfficeRoom.wall_of_storage(storage)
		if wall != OfficeRoom.DESK and session.stored_resources(storage).any(session.is_unread):
			new_at[wall] = true
	for tab: TurnButton in [turn_left_button, turn_right_button, turn_around_button]:
		tab.set_destination(tab.destination, new_at.get(tab.destination, false))
	for wall: WallView in _walls.values():
		wall.set_marks(new_at)
	_render_surface()


func _refresh_inquiry_ui() -> void:
	calendar.set_day(session.progress.day, session.is_night())
	_render_light()
	var waiting := session.visitors_at_door().size()
	door.set_state(OfficeDoor.State.KNOCKING if waiting > 0 else OfficeDoor.State.QUIET, waiting)


## Where things that just arrived can be found, from their authored home storage.
func _where_arrivals(items: Array[StringName]) -> PackedStringArray:
	var letters := false
	var books := false
	var specimens := false
	var posted := false
	for item in items:
		if session.in_drop_box(item):
			posted = true
			continue
		var book := session.content.book(item)
		if book:
			letters = letters or book.is_correspondence()
			books = books or not book.is_correspondence()
		specimens = specimens or session.content.artifact(item) != null
	var lines: PackedStringArray = []
	if letters:
		lines.append("New correspondence is in the tray %s." % OfficeRoom.place_of(VIEW_INBOX))
	if books:
		lines.append("A new book is on the bookshelf, %s." % OfficeRoom.place_of(VIEW_SHELF))
	if specimens:
		lines.append("It has been put in the specimen cabinet %s." % OfficeRoom.place_of(VIEW_CABINET))
	if posted:
		lines.append("The post is in the drop box by the door.")
	return lines


# --- Events: desk and reading -------------------------------------------------------

func _on_object_activated(object: DeskObject) -> void:
	if object is BookObject:
		open_book(object.content_id)
	elif object is ArtifactObject:
		open_artifact(object.content_id)


## A finished drag or a tap-to-place on the board: the object lies there, on top (and
## so it does in the seated view).
func _on_object_moved(object: DeskObject) -> void:
	var was_piled := session.is_piled(object.content_id)
	session.move_on_desk(object.content_id, object.normalized_position)
	_render_desk()
	_render_markers()
	var pile := session.pile_of(object.content_id)
	if pile.size() > 1:
		board.set_status("%s is on a pile of %d." % [_title_of(object.content_id), pile.size()])
	elif was_piled:
		board.set_status("%s is off the pile." % _title_of(object.content_id))
	else:
		board.set_status("")
	object.grab_focus(true)


# --- Events: piles on the board (Build 014) ----------------------------------------

## The pile button on a pile's top thing: the list of what is in the pile.
func open_pile(resource_id: StringName) -> bool:
	if not is_at_board() or is_modal_open() or not session.is_piled(resource_id):
		return false
	workspace.cancel_placement()
	pile_panel.show_pile(session, session.pile_of(resource_id), _title_of)
	return true


func _on_pile_raise(resource_id: StringName) -> void:
	if session.raise_in_pile(resource_id):
		_render_desk()
		_render_markers()
		board.set_status("%s is on top of its pile." % _title_of(resource_id))
	_refresh_pile_panel(resource_id)


func _on_pile_take_off(resource_id: StringName) -> void:
	var base := session.pile_of(resource_id)[0]
	if session.take_off_pile(resource_id):
		_render_desk()
		_render_markers()
		board.set_status("%s is beside the pile." % _title_of(resource_id))
	_refresh_pile_panel(base if base != resource_id else session.pile_of(resource_id).back())


func _refresh_pile_panel(member: StringName) -> void:
	var others := session.pile_of(member)
	if others.size() > 1:
		pile_panel.show_pile(session, others, _title_of)
	else:
		pile_panel.close()


## "Move the whole pile" in the pile's list: the next tap on the desk places it there.
func _on_move_pile_requested(resource_id: StringName) -> void:
	pile_panel.close(false)
	var base := desk_object_for(session.pile_of(resource_id)[0])
	if base:
		workspace.begin_placement(base, true)


## The pile's base was placed by a tap: the whole pile goes there, in order, aligned.
func _on_pile_placed(object: DeskObject) -> void:
	session.move_pile(object.content_id, object.normalized_position)
	_render_desk()
	_render_markers()
	board.set_status("The pile is where you put it.")
	desk_object_for(session.pile_of(object.content_id).back()).grab_focus(true)


# --- Events: inspection -------------------------------------------------------------

func _on_face_selected(view_id: StringName) -> void:
	session.record_face_viewed(inspection_view.artifact_id(), view_id)
	_refresh_inspection_collect()


func _on_frame_settled(view_id: StringName, zoom: float, center: Vector2) -> void:
	session.record_frame(view_id, zoom, center)


func _on_face_collect_toggled(view_id: StringName) -> void:
	var case_id := session.active_case_id()
	if session.is_collected(case_id, view_id):
		session.release_evidence(case_id, view_id)
	else:
		session.collect_evidence(case_id, view_id)
	_refresh_inspection_collect()


## The collect control of an inspection (the office's own, or a comparison pane's).
func _refresh_inspection_collect(target: InspectionView = null) -> void:
	target = target if target else inspection_view
	if not target.is_open() or target.is_picture():
		return
	var case_id := session.active_case_id()
	var view_id := target.current_view_id()
	var collected := session.is_collected(case_id, view_id)
	target.set_collect_state(case_id != &"" and (collected or session.can_collect(case_id, view_id)), collected)
	var also: PackedStringArray = []
	for other in session.open_case_ids():
		if other != case_id and session.is_collected(other, view_id):
			also.append(session.content.inquiry(other).title)
	target.set_inquiry_state(_case_title(case_id), session.open_case_ids().size(), also)


func _on_inspection_closed() -> void:
	if inspection_view.is_picture() or _illustration_open:
		_illustration_open = false
		reader.focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED
		reader.illustration_button().grab_focus(true)
		return
	var artifact_id := session.workspace.open_view_id
	var from := _inspection_from
	_inspection_from = VIEW_NONE
	_render_markers()
	match from:
		VIEW_CABINET:
			cabinet_view.show_cabinet(session)
			session.set_open_view(VIEW_CABINET)
		WorkspaceState.VIEW_NOTEBOOK:
			notebook.open_notebook(session, "Close", true)
			session.set_open_view(WorkspaceState.VIEW_NOTEBOOK)
		VIEW_DRAWER:
			_show_drawer(session.home_drawer(artifact_id))
			drawer_view.focus_item(artifact_id)
		_:
			session.set_open_view(VIEW_NONE)
			_set_office_interactive(true)
			var object := artifact_object_for(artifact_id)
			if object and object.visible:
				object.grab_focus(true)
			else:
				_focus_fixture(_storage_fixture(artifact_id))


## "Look closely" under a page's illustration: the same inspection, over the reader.
## Nothing is recorded; closing it goes back to the page.
func _on_illustration_requested(book_id: StringName, page_id: StringName) -> void:
	var page := session.content.page(page_id)
	if page == null or page.illustration.is_empty() or not reader.is_open() or inspection_view.is_open():
		return
	_illustration_open = true
	reader.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	var title := page.heading if not page.heading.is_empty() else _books[book_id].title
	inspection_view.open_picture(title, page.caption, page.illustration)


func _on_look_requested(_case_id: StringName, view_id: StringName) -> void:
	open_artifact(session.content.artifact_of_view(view_id), WorkspaceState.VIEW_NOTEBOOK, view_id)


func _on_page_changed(book_id: StringName, page_id: StringName) -> void:
	session.record_page_viewed(book_id, page_id)
	_refresh_collect()


func _on_reader_closed(book_id: StringName, page_id: StringName) -> void:
	session.record_page_viewed(book_id, page_id)
	var from := _reader_from
	_reader_from = VIEW_NONE
	_render_markers()
	match from:
		VIEW_SHELF:
			shelf_view.show_shelf(session, _style_index)
			session.set_open_view(VIEW_SHELF)
		VIEW_INBOX:
			inbox_view.show_inbox(session)
			session.set_open_view(VIEW_INBOX)
		VIEW_DRAWER:
			_show_drawer(session.home_drawer(book_id))
			drawer_view.focus_item(book_id)
		_:
			session.set_open_view(VIEW_NONE)
			_set_office_interactive(true)
			var object := book_object_for(book_id)
			if object.visible:
				object.grab_focus(true)
			else:
				_focus_fixture(_storage_fixture(book_id))


## A close-up (shelf, tray, telephone, cabinet, calendar) was closed: back to the view
## it was opened from (the seated view, or the wall the fixture stands against), with
## focus on the fixture that opened it.
func _on_close_up_closed(fixture: Control) -> void:
	if is_modal_open():
		return
	session.set_open_view(VIEW_NONE)
	_set_office_interactive(true)
	_render_markers()
	_focus_fixture(fixture)


func _on_collect_toggled(_book_id: StringName, page_id: StringName) -> void:
	var case_id := session.active_case_id()
	if session.is_collected(case_id, page_id):
		session.release_evidence(case_id, page_id)
	else:
		session.collect_evidence(case_id, page_id)
	_refresh_collect()


## The collect control of a book reader (the office's own, or a comparison pane's).
func _refresh_collect(target: BookReader = null) -> void:
	target = target if target else reader
	if not target.is_open():
		return
	var case_id := session.active_case_id()
	var page_id := target.current_page().id
	var collected := session.is_collected(case_id, page_id)
	target.set_collect_state(case_id != &"" and (collected or session.can_collect(case_id, page_id)), collected)
	var also: PackedStringArray = []
	for other in session.open_case_ids():
		if other != case_id and session.is_collected(other, page_id):
			also.append(session.content.inquiry(other).title)
	target.set_inquiry_state(_case_title(case_id), session.open_case_ids().size(), also)


## The player asked to work on another open inquiry (from the reader or the map).
## Only the selection changes; every inquiry keeps its own findings.
func _on_switch_inquiry() -> void:
	session.select_next_case()
	_refresh_collect()
	_refresh_inspection_collect()
	_refresh_scripture()
	_refresh_map_findings()
	_refresh_comparison()


func _case_title(case_id: StringName) -> String:
	var inquiry := session.content.inquiry(case_id) if case_id != &"" else null
	return inquiry.title if inquiry else ""


func _on_pin_selected(map_id: StringName, pin_id: StringName) -> void:
	session.inspect_pin(map_id, pin_id)
	location_selected.emit(map_id, pin_id)


func _on_findings_location_chosen(map_id: StringName, pin_id: StringName) -> void:
	session.propose_location(session.active_case_id(), map_id, pin_id)
	_refresh_map_findings()
	_refresh_comparison()


func _on_findings_location_cleared(_map_id: StringName) -> void:
	session.clear_location(session.active_case_id())
	_refresh_map_findings()
	_refresh_comparison()


## The findings controls of a map view (the office's own, or a comparison pane's).
func _refresh_map_findings(target: MapView = null) -> void:
	target = target if target else map_view
	if not target.is_open():
		return
	var case_id := session.active_case_id()
	var record := session.findings(case_id)
	target.set_findings_state(case_id != &"", record.pin_id if record.map_id == target.current_map().id else &"",
		_case_title(case_id), session.open_case_ids().size())


func _on_map_requested(map_id: StringName) -> void:
	var map := _map_named(map_id)
	if map and map_view.is_open() and session.is_available(map_id):
		_show_map(map)


func _on_map_closed(_map_id: StringName) -> void:
	session.set_open_view(VIEW_NONE)
	_set_office_interactive(true)
	wall_map.grab_focus(true)


## The Bible's chapter changed: the new chapter is read, and the place kept.
func _on_scripture_location_changed(verse_id: StringName) -> void:
	session.record_scripture_viewed(scripture_reader.volume_id(), verse_id)
	_refresh_scripture()


func _on_scripture_selection_changed(_passage_id: StringName) -> void:
	_refresh_scripture_collect()


func _on_scripture_collect_toggled(passage_id: StringName) -> void:
	var case_id := session.active_case_id()
	if session.is_collected(case_id, passage_id):
		session.release_evidence(case_id, passage_id)
	else:
		session.collect_evidence(case_id, passage_id)
	_refresh_scripture()


## Selection is possible while an inquiry is selected for research; the passages
## already in its findings are marked; the collect control follows the selection.
## The Bible reader's selection, marks and collect control (the office's own, or a
## comparison pane's).
func _refresh_scripture(target: ScriptureReader = null) -> void:
	target = target if target else scripture_reader
	if not target.is_open():
		return
	var case_id := session.active_case_id()
	target.set_selectable(case_id != &"")
	target.set_marked(session.collected_passages(case_id))
	_refresh_scripture_collect(target)


func _refresh_scripture_collect(target: ScriptureReader = null) -> void:
	target = target if target else scripture_reader
	if not target.is_open():
		return
	var case_id := session.active_case_id()
	var passage_id := target.selection_id()
	var collected := passage_id != &"" and session.is_collected(case_id, passage_id)
	target.set_collect_state(passage_id != &"" and (collected or session.can_collect(case_id, passage_id)), collected)
	var also: PackedStringArray = []
	if passage_id != &"":
		for other in session.open_case_ids():
			if other != case_id and session.is_collected(other, passage_id):
				also.append(session.content.inquiry(other).title)
	target.set_inquiry_state(_case_title(case_id), session.open_case_ids().size(), also)
	target.set_marked(session.collected_passages(case_id))


func _on_scripture_closed() -> void:
	var volume_id := scripture_reader.volume_id()
	session.record_scripture_viewed(volume_id, scripture_reader.position_id())
	var from := _reader_from
	_reader_from = VIEW_NONE
	_render_markers()
	match from:
		VIEW_SHELF:
			shelf_view.show_shelf(session, _style_index)
			session.set_open_view(VIEW_SHELF)
		WorkspaceState.VIEW_NOTEBOOK:
			notebook.open_notebook(session, "Close", true)
			session.set_open_view(WorkspaceState.VIEW_NOTEBOOK)
		_:
			session.set_open_view(VIEW_NONE)
			_set_office_interactive(true)
			var object := book_object_for(volume_id)
			if object and object.visible:
				object.grab_focus(true)
			else:
				_focus_fixture(bookcase)


# --- Events: visitors ------------------------------------------------------------------

## A visitor knocked: the door shows it until answered, with a brief pulse and sound.
func _on_knocked(_case_id: StringName) -> void:
	_refresh_inquiry_ui()
	door.knock()
	if _knock_player.is_inside_tree():
		_knock_player.play()


## What a visitor says on the threshold: their authored greeting on a first visit, or
## that they have come back (asked by telephone).
func _doorway_speech(inquiry: CaseData) -> String:
	if session.is_received(inquiry.id):
		return "Good day again. I had your message about “%s”, so here I am." % inquiry.title
	if session.is_deferred(inquiry.id):
		return "Good day again. I had your message, so I've come back. Have you time to hear my question now?"
	if not inquiry.doorway_dialogue.is_empty():
		return inquiry.doorway_dialogue
	return "Good day. I have a question I hoped someone here might help me with."


## Shows the consultation with the seated visitor: an initial or a return consultation.
func _show_seated(note := "") -> void:
	var case_id := session.seated_case_id()
	var inquiry := session.content.inquiry(case_id)
	var visitor := session.content.character(inquiry.visitor_id)
	if session.is_received(case_id):
		var greeting := inquiry.waiting_dialogue if not inquiry.waiting_dialogue.is_empty() else inquiry.task_summary
		visitor_view.show_open(session, inquiry, visitor, greeting, note)
	else:
		visitor_view.show_arrival(inquiry, visitor)
	session.set_open_view(VIEW_VISITOR, case_id)


func _invitation_step(weight: float) -> void:
	doorway_view.modulate.a = clampf(1.0 - weight * 2.0, 0.0, 1.0)
	visitor_chair.seated().modulate.a = clampf(weight * 1.6 - 0.3, 0.0, 1.0)
	visitor_view.modulate.a = clampf(weight * 2.5 - 1.5, 0.0, 1.0)
	if weight >= 0.5 and doorway_view.visible:
		doorway_view.hide()
		if session.seated_case_id() != &"":
			_show_seated()


func _finish_invitation() -> void:
	_transition = null
	_transition_done = Callable()
	doorway_view.modulate.a = 1.0
	visitor_view.modulate.a = 1.0
	visitor_chair.seated().modulate.a = 1.0
	if doorway_view.visible:
		doorway_view.hide()
	if session.seated_case_id() != &"" and not visitor_view.is_open() and not notebook.is_open():
		_show_seated()
	visitor_view.set_busy(false)


## Runs `step` from 0 to 1 over the transition time, then `done`; at once when the
## time is 0. Presentation only: the state has already changed. A fade still running
## is finished at once first, so its clean-up (re-enabling input) always happens.
func _fade(step: Callable, done: Callable) -> void:
	if _transition and _transition.is_valid():
		_transition.kill()
		_transition = null
		if _transition_done.is_valid():
			var unfinished := _transition_done
			_transition_done = Callable()
			unfinished.call()
	_transition_done = done
	if transition_seconds <= 0.0 or not is_inside_tree():
		_transition_done = Callable()
		step.call(1.0)
		done.call()
		return
	_transition = create_tween()
	_transition.tween_method(step, 0.0, 1.0, transition_seconds)
	_transition.tween_callback(done)


## The chair shows whoever is seated, or the visitor still saying goodbye; otherwise
## it is empty.
func _render_chair() -> void:
	var seated := session.seated_case_id()
	if seated != &"":
		visitor_chair.seated().show_character(session.content.character(session.content.inquiry(seated).visitor_id))
	elif _departing:
		visitor_chair.seated().show_character(_departing)
	else:
		visitor_chair.seated().clear()
	visitor_chair.seated().modulate.a = 1.0


## The visitor has gone (or the consultation closed): the figure fades from the chair
## and the desk is the player's again, exactly as it was.
func _empty_chair() -> void:
	_departing = null
	_fade(func(weight: float) -> void: visitor_chair.seated().modulate.a = 1.0 - weight, _finish_departure)


func _finish_departure() -> void:
	_transition = null
	_transition_done = Callable()
	_render_chair()
	if not is_modal_open():
		_set_office_interactive(true)
		door.grab_focus(true)


## How many other visitors are at the door besides this one.
func _others_at_door(case_id: StringName) -> int:
	return session.visitors_at_door().filter(func(inquiry: CaseData) -> bool: return inquiry.id != case_id).size()


func _show_visitor_chooser() -> void:
	var entries: Array[Dictionary] = []
	for inquiry in session.visitors_at_door():
		var person := session.content.character(inquiry.visitor_id)
		if person == null:
			continue
		entries.append({
			"case_id": inquiry.id,
			"character": person,
			"arriving": not session.is_received(inquiry.id),
			"title": inquiry.title,
		})
	_set_office_interactive(false)
	doorway_view.show_chooser(entries)
	session.set_open_view(VIEW_NONE)


## How the office can send word to this person, as they write it down.
func _contact_lines(visitor: CharacterData) -> PackedStringArray:
	var lines: PackedStringArray = ["Before leaving, %s writes down how the office can send word:" % visitor.name, ""]
	if visitor.contact:
		lines.append(visitor.contact.via + (". Ask the operator for %s." % visitor.contact.number if not visitor.contact.number.is_empty() else "."))
		lines.append(visitor.contact.instructions)
	return lines


func _deferred_note(visitor: CharacterData) -> String:
	return "Their question has not been taken on, and nothing is lost. When you have time to hear it, use the telephone %s to ask %s to come back for a first consultation." % [
		OfficeRoom.place_of(WorkspaceState.VIEW_TELEPHONE), visitor.name]


## "Another time" at the doorway: the visitor goes home. A first-time visitor leaves
## word of how to reach them; a returning visitor's inquiry stays open.
func _on_doorway_deferred(case_id: StringName) -> void:
	var inquiry := session.content.inquiry(case_id)
	var returning := session.is_received(case_id)
	if inquiry == null or not session.defer_at_door(case_id):
		return
	_refresh_inquiry_ui()
	var visitor := session.content.character(inquiry.visitor_id)
	if returning:
		doorway_view.show_departing(inquiry, visitor, "Of course. Send word again whenever you're ready.",
			"%s goes home. The inquiry is still open and your findings are unchanged; telephone when you are ready." % visitor.name)
	else:
		doorway_view.show_departing(inquiry, visitor, "\n".join(_contact_lines(visitor)), _deferred_note(visitor))


## The doorway was closed: whoever is still at the door keeps waiting.
func _on_doorway_closed() -> void:
	if is_transitioning() or visitor_view.is_open():
		return
	session.set_open_view(VIEW_NONE)
	_set_office_interactive(true)
	_refresh_inquiry_ui()
	door.grab_focus(true)


func _on_receive_requested(case_id: StringName) -> void:
	if is_transitioning():
		return
	var inquiry := session.content.inquiry(case_id)
	var visitor := session.content.character(inquiry.visitor_id)
	if not session.receive_case(case_id):
		return
	_departing = visitor
	_refresh_inquiry_ui()
	var note := "Recorded in your research notebook. Take as long as you need: when you are ready to show your findings, use the telephone %s to ask %s to come back." % [
		OfficeRoom.place_of(WorkspaceState.VIEW_TELEPHONE), visitor.name]
	var selected := session.selected_case_id()
	if selected != case_id and selected != &"":
		note += " Your research is still going to %s; to work on this inquiry instead, select it in the notebook, or press \"Switch inquiry\" in a book or on the map." % _case_title(selected)
	visitor_view.show_departing(inquiry, visitor, "\n".join(_contact_lines(visitor)), note)


## "Not now" at a first consultation: the visitor leaves word and goes home, unreceived.
func _on_consultation_deferred(case_id: StringName) -> void:
	if is_transitioning():
		return
	var inquiry := session.content.inquiry(case_id)
	if inquiry == null or not session.defer_consultation(case_id):
		return
	var visitor := session.content.character(inquiry.visitor_id)
	_departing = visitor
	_refresh_inquiry_ui()
	visitor_view.show_departing(inquiry, visitor, "\n".join(_contact_lines(visitor)), _deferred_note(visitor))


func _on_submit_requested(case_id: StringName) -> void:
	if is_transitioning():
		return
	var inquiry := session.content.inquiry(case_id)
	var visitor := session.content.character(inquiry.visitor_id)
	var result := session.submit_findings(case_id)
	if result.outcome == GameSession.SubmitOutcome.NOT_OPEN or result.outcome == GameSession.SubmitOutcome.NOT_SEATED:
		return
	_departing = visitor
	_refresh_inquiry_ui()
	_render_markers()
	match result.outcome:
		GameSession.SubmitOutcome.RESOLVED:
			var items: Array[StringName] = inquiry.effects.unlock_items.duplicate()
			var notes: PackedStringArray = ["Inquiry resolved. It stays in your research notebook."]
			if not items.is_empty():
				notes.append("%s left something for you." % visitor.name)
			for event in result.events:
				if not event.arrival_notice.is_empty():
					notes.append(event.arrival_notice)
				items.append_array(event.effects.unlock_items)
			notes.append_array(_where_arrivals(items))
			var selected := session.selected_case_id()
			if selected != &"":
				notes.append("Your research now goes to %s." % _case_title(selected))
			visitor_view.show_resolved(inquiry, visitor, result.dialogue, " ".join(notes))
		GameSession.SubmitOutcome.REJECTED:
			visitor_view.show_departing(inquiry, visitor, result.dialogue,
				"Some of these findings refer to material that is not available in this archive. Nothing was changed. The inquiry is still open; telephone %s when you are ready to try again." % visitor.name)
		_:
			visitor_view.show_departing(inquiry, visitor, result.dialogue,
				"The inquiry is still open, and your findings are unchanged. Telephone %s when you are ready to try again." % visitor.name)


## The consultation view closed. A visitor still seated leaves the chair: a returning
## visitor ("Not yet") goes home until telephoned again; a first visitor (closed
## without choosing) leaves word and goes home. Then the chair empties.
func _on_visitor_closed() -> void:
	var seated := session.seated_case_id()
	if seated != &"":
		if session.is_received(seated):
			session.dismiss_visitor(seated)
		else:
			session.defer_consultation(seated)
	session.set_open_view(VIEW_NONE)
	_refresh_inquiry_ui()
	_empty_chair()


## "Open notebook" during a return consultation: the visitor stays seated, and
## closing the notebook comes back to them.
func _open_notebook_from_visitor() -> void:
	var seated := session.seated_case_id()
	if seated == &"" or is_transitioning():
		return
	visitor_view.step_away()
	_notebook_from = VIEW_VISITOR
	notebook.can_read_scripture = false
	var visitor := session.content.character(session.content.inquiry(seated).visitor_id)
	notebook.open_notebook(session, "Back to %s" % visitor.name)
	session.set_open_view(WorkspaceState.VIEW_NOTEBOOK, &"", VIEW_VISITOR)


## A call from the telephone: a return consultation about an open inquiry, or a
## first consultation with someone asked to come another time.
func _on_return_requested(case_id: StringName) -> void:
	var inquiry := session.content.inquiry(case_id)
	var visitor := session.content.character(inquiry.visitor_id) if inquiry else null
	var first := not session.is_received(case_id)
	var confirmation := ""
	match session.request_visit(case_id):
		GameSession.ReturnRequest.REQUESTED:
			if session.is_night():
				confirmation = "Message left: %s. %s will come to the office in the morning%s." % [visitor.contact.via, visitor.name,
					" to tell you about their question" if first else " about “%s”" % inquiry.title]
			elif first:
				confirmation = "Message left: %s. %s will come to the office to tell you about their question." % [visitor.contact.via, visitor.name]
			else:
				confirmation = "Message left: %s. %s will come to the office about “%s”." % [
					visitor.contact.via, visitor.name, inquiry.title]
		GameSession.ReturnRequest.ALREADY_EXPECTED:
			confirmation = "%s is already coming%s." % [visitor.name, "" if first else " about “%s”" % inquiry.title]
	telephone_view.show_directory(session, confirmation)


func _on_remove_evidence(case_id: StringName, evidence_id: StringName) -> void:
	session.release_evidence(case_id, evidence_id)
	notebook.refresh(session)


func _on_read_passage_requested(case_id: StringName, passage_id: StringName) -> void:
	open_passage(case_id, passage_id)


func _on_clear_location(case_id: StringName) -> void:
	session.clear_location(case_id)
	notebook.refresh(session)


func _on_hint_requested(case_id: StringName) -> void:
	session.reveal_next_hint(case_id)
	notebook.refresh(session)


func _on_notebook_select_requested(case_id: StringName) -> void:
	session.select_case(case_id)
	notebook.refresh(session)


func _on_notebook_closed() -> void:
	var from := _notebook_from
	_notebook_from = VIEW_NONE
	if from == VIEW_VISITOR and session.seated_case_id() != &"":
		_show_seated()
		return
	session.set_open_view(VIEW_NONE)
	_set_office_interactive(true)
	(board.notebook_button() if facing() == OfficeRoom.BOARD else notebook_button).grab_focus(true)


# --- Days -------------------------------------------------------------------------

## The light of the room and the sky in the window follow the session: lamplight at
## night, a late-afternoon cast once nobody is left to come, daylight otherwise. A
## twilight passage under way finishes by itself.
func _render_light() -> void:
	if session == null or office_light == null:
		return
	var look := OfficeLight.DAYLIGHT
	if session.is_night():
		look = OfficeLight.LAMPLIGHT
	elif session.is_day_quiet():
		look = OfficeLight.LATE_AFTERNOON
	office_light.show_look(look, facing() == OfficeRoom.BOARD)
	office_window.set_light(look)


## The light the room shows now (an OfficeLight look).
func light_look() -> StringName:
	return office_light.look if office_light else OfficeLight.DAYLIGHT


## The player chose to close the office for the evening of `from_day`. A repeated
## confirmation finds it already night and does nothing.
func _on_evening_requested(from_day: int) -> void:
	var change := session.begin_night(from_day)
	if not change.ok:
		return
	if arrivals:
		arrivals.advance(0.0)  # an arrival under way is put off until the morning
	office_window.set_light(OfficeLight.TWILIGHT)
	office_light.play_twilight()
	_render_room()
	office_window.set_light(OfficeLight.LAMPLIGHT)
	var lines: PackedStringArray = ["The office is closed for the evening, and the lamp is lit."]
	var asked := change.asked_back_in_morning.size()
	if asked > 0:
		lines.append(("The visitor at the door was" if asked == 1 else "The %d visitors at the door were" % asked)
			+ " asked to come back in the morning.")
	var items: Array[StringName] = []
	for event in change.events:
		if not event.arrival_notice.is_empty():
			lines.append(event.arrival_notice)
		items.append_array(event.effects.unlock_items)
	lines.append_array(_where_arrivals(items))
	# Build 029: with an authored world, the evening may bring a knock or a call.
	lines.append(("" if is_world_library() else "Nobody will knock tonight. ")
		+ "Read, compare and prepare for as long as you like; the calendar turns to %s when you are ready." % CalendarText.next_day(session.progress.day))
	calendar_view.show_result(session.progress.day, lines, CalendarText.moment(session.progress.day, true))


## The player confirmed ending the night of `from_day` (or, from daytime, the day). A
## repeated confirmation (double press, touch plus emulated mouse) finds the day
## already changed and does nothing.
func _on_advance_requested(from_day: int) -> void:
	var change := session.advance_day(from_day)
	if not change.ok:
		return
	office_light.finish()
	_render_room()
	var lines: PackedStringArray = []
	var coming := change.new_arrivals.size()
	if coming > 0:
		lines.append("Someone will call at the office today." if coming == 1
			else "%d visitors will call at the office today." % coming)
	var items: Array[StringName] = []
	for event in change.events:
		if not event.arrival_notice.is_empty():
			lines.append(event.arrival_notice)
		items.append_array(event.effects.unlock_items)
	lines.append_array(_where_arrivals(items))
	if lines.is_empty():
		lines.append("Nothing new arrived today.")
	lines.append("Your inquiries, findings and books are as you left them.")
	var unheard := session.deferred_away_cases().size()
	if unheard > 0:
		lines.append(("Someone you asked to come another time is" if unheard == 1 else "%d people you asked to come another time are" % unheard)
			+ " waiting to hear from you. The telephone %s can ask them to come." % OfficeRoom.place_of(WorkspaceState.VIEW_TELEPHONE))
	calendar_view.show_result(session.progress.day, lines)


# --- Travel (Build 016) -----------------------------------------------------------

## Opens the travel list: from the chair with nothing open, or from a place away with
## nothing open over it. Each listed place says if it cannot be reached just now.
func open_travel() -> bool:
	if session == null or session.content.atlas == null or travel_sheet.is_open():
		return false
	if session.is_away():
		if not location_view.is_open() or location_view.feature_sheet.is_open():
			return false
	elif not is_at_desk():
		return false
	_set_office_interactive(false)
	travel_sheet.show_destinations(session)
	return true


## Sets out for a place (or home). The office stays exactly as it was; arriving home
## shows it again, facing the desk.
func travel_to(location_id: StringName) -> bool:
	if not session.travel_to(location_id):
		return false
	travel_sheet.hide()
	location_view.refresh()
	_set_office_interactive(true)
	if not session.is_away():
		_render_room()
		desk_surface.grab_focus.call_deferred()
	return true


func _on_travel_closed() -> void:
	_set_office_interactive(true)
	if session.is_away():
		location_view.refresh()
	elif go_out_button:
		go_out_button.grab_focus.call_deferred()


## A discovery was written down away from the office: what it made available is in its
## office home now (the room re-renders its "New" marks).
func _on_discovered(_discovery_id: StringName) -> void:
	_render_room()


## Something became available (a resolved inquiry, an event): it is in its storage.
func _on_availability_changed() -> void:
	_render_room()


func _on_save_failed(error: Error) -> void:
	_set_save_status("Could not save (%s). Your earlier progress is still on disk; saving will be retried after your next action." % error_string(error))


func _on_save_succeeded() -> void:
	if _save_status.text.begins_with("Could not save"):
		_set_save_status("")


func _set_save_status(text: String) -> void:
	_save_status.text = text
	_save_status.visible = not text.is_empty()


## Enables or disables everything in the room beneath a modal view (pointer and
## focus). Enabled, only the perspective the player faces responds: the seated view
## (the desk as a whole, the wall map, calendar, notebook, door, desk front and ways
## to turn), the wall faced, with its fixtures and ways around, or the
## working board, with the things on the desk and its header.
func _set_office_interactive(enabled: bool) -> void:
	enabled = enabled and not (session != null and session.is_away()) and not (travel_sheet != null and travel_sheet.is_open())
	var seated_view := enabled and facing() == OfficeRoom.DESK
	for part: Control in [_office_objects, desk_surface]:
		part.mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED if seated_view else MOUSE_BEHAVIOR_DISABLED
		part.focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED if seated_view else FOCUS_BEHAVIOR_DISABLED
	board.set_covered(not (enabled and facing() == OfficeRoom.BOARD))
	for wall: StringName in _walls:
		_walls[wall].set_covered(not (enabled and wall == facing()))
	if enabled and telephone_host != null:
		flush_deferred_telephone()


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
	# A visitor seated in the restored game sits across the desk until seen out.
	if not is_modal_open() and session.seated_case_id() != &"":
		show_seated_visitor()


static func _command_line_value(prefix: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(prefix):
			return argument.trim_prefix(prefix)
	return fallback


# --- Build 019: The Ringing Telephone -----------------------------------------

func _setup_telephone_prototype() -> void:
	telephone_host = TelephoneHost.new()
	telephone_host.ringing_started.connect(_on_telephone_ringing_started)
	telephone_host.call_answered.connect(_on_telephone_call_answered)
	telephone_host.beat_changed.connect(_on_telephone_beat_changed)
	telephone_host.call_ended.connect(_on_telephone_call_ended)
	telephone_host.call_missed.connect(_on_telephone_call_missed)
	telephone_host.appointment_requested.connect(_on_telephone_appointment_requested)
	telephone_host.state_changed.connect(_sync_telephone_presentation)

	_ring_player = AudioStreamPlayer.new()
	_ring_player.name = "TelephoneRingSound"
	_ring_player.stream = TelephoneRingSound.ring_stream()
	_ring_player.volume_db = -6.0
	_ring_player.bus = AudioDirector.BUS_SFX  # Build 029: the effects volume and audio-off apply
	add_child(_ring_player)

	_click_player = AudioStreamPlayer.new()
	_click_player.name = "TelephoneClickSound"
	_click_player.stream = TelephoneRingSound.click_stream()
	_click_player.volume_db = -6.0
	_click_player.bus = AudioDirector.BUS_SFX
	add_child(_click_player)

	telephone_ring_banner = TelephoneRingBanner.new()
	telephone_ring_banner.answer_pressed.connect(answer_telephone_call)
	telephone_ring_banner.decline_pressed.connect(decline_telephone_call)
	telephone_ring_banner.mute_toggled.connect(telephone_host.set_audio_muted)
	add_child(telephone_ring_banner)

	telephone_call_view = TelephoneCallView.new()
	telephone_call_view.continue_pressed.connect(func() -> void: telephone_host.advance_beat())
	telephone_call_view.choice_selected.connect(func(cid: StringName) -> void: telephone_host.advance_beat(cid))
	telephone_call_view.hang_up_pressed.connect(_on_telephone_hang_up)
	telephone_call_view.text_scale_requested.connect(telephone_host.adjust_text_scale)
	telephone_call_view.mute_toggled.connect(telephone_host.set_audio_muted)
	add_child(telephone_call_view)


func _load_telephone_calls() -> void:
	if telephone_host == null:
		return
	if _library != null and not _library.calls.is_empty():
		# Build 029: the library's own calls (the session decides when they ring).
		telephone_host.calls = _library.calls_by_id()
		return
	var lib := _library if (_library != null and not _library.characters.is_empty()) else null
	var errs := telephone_host.load_catalog("res://content/calls", lib)
	for err in errs:
		push_error("Telephone call load: " + err)


func _is_telephone_blocked() -> bool:
	return visitor_view.is_open() or doorway_view.is_open() or is_transitioning() \
		or _diagnostics.visible or _save_notice.visible or (session != null and session.seated_case_id() != &"")


func offer_telephone_call(call_id: StringName) -> StringName:
	if telephone_host == null:
		return &"invalid"
	return telephone_host.offer_incoming_call(call_id, _is_telephone_blocked())


func flush_deferred_telephone() -> bool:
	if telephone_host == null:
		return false
	return telephone_host.flush_deferred(_is_telephone_blocked())


func answer_telephone_call() -> bool:
	if telephone_host == null or _is_telephone_blocked():
		return false
	if not telephone_host.is_ringing():
		return false
	_capture_and_suspend_for_call()
	if not telephone_host.answer_call():
		_restore_call_return_context()
		return false
	if not telephone_host.audio_muted and _click_player.is_inside_tree():
		_click_player.play()
	return true


func decline_telephone_call() -> bool:
	if telephone_host == null:
		return false
	var ok := telephone_host.decline_call()
	if ok:
		telephone_host.dismiss_ended_or_missed()
	return ok


func start_outgoing_telephone_call(call_id: StringName) -> bool:
	if telephone_host == null or _is_telephone_blocked():
		return false
	_capture_and_suspend_for_call()
	var call := telephone_host.calls.get(call_id) as TelephoneCallData
	var returning := world != null and call != null and call.direction == TelephoneCallData.DIRECTION_INCOMING
	if not telephone_host.start_outgoing_call(call_id, returning):
		_restore_call_return_context()
		return false
	if not telephone_host.audio_muted and _click_player.is_inside_tree():
		_click_player.play()
	return true


func _capture_and_suspend_for_call() -> void:
	_call_return_context = {
		"facing": facing(),
		"kind": session.workspace.open_view if session else VIEW_NONE,
		"id": session.workspace.open_view_id if session else &"",
		"from": session.workspace.open_view_from if session else VIEW_NONE,
		"keep_list": notebook._archive if notebook else false,
	}
	if reader.is_open():
		if session and reader.current_page():
			session.record_page_viewed(_call_return_context.get("id", &""), reader.current_page().id)
		reader.dismiss()
	elif scripture_reader.is_open():
		if session:
			session.record_scripture_viewed(_call_return_context.get("id", &""), scripture_reader.position_id())
		scripture_reader.dismiss()
	elif inspection_view.is_open():
		inspection_view.dismiss()
	elif map_view.is_open():
		map_view.dismiss()
	elif telephone_view.is_open():
		telephone_view.hide()
	elif shelf_view.is_open():
		shelf_view.hide()
	elif inbox_view.is_open():
		inbox_view.hide()
	elif cabinet_view.is_open():
		cabinet_view.hide()
	elif notebook.is_open():
		notebook.hide()
	elif calendar_view.is_open():
		calendar_view.hide()
	elif comparison_view.is_open():
		comparison_view.hide()
	elif drawer_view.is_open() or drawers_view.is_open():
		_leave_drawers()
	_set_office_interactive(false)


func _on_telephone_hang_up() -> void:
	if telephone_host == null:
		return
	if telephone_host.state == TelephoneHost.STATE_ACTIVE:
		# Hanging up early ends/misses cleanly without applying unreached outcomes.
		if world != null:
			world.on_call_missed(telephone_host.active_call_id)
		telephone_host.state = TelephoneHost.STATE_ENDED
	telephone_host.dismiss_ended_or_missed()
	if not telephone_host.audio_muted and _click_player.is_inside_tree():
		_click_player.play()
	telephone_call_view.hide()
	telephone_call_view.clear_history()
	_restore_call_return_context()


func _restore_call_return_context() -> void:
	var ctx := _call_return_context
	_call_return_context = {}
	var prev_facing: StringName = ctx.get("facing", OfficeRoom.DESK)
	var kind: StringName = ctx.get("kind", VIEW_NONE)
	var rid: StringName = ctx.get("id", &"")
	var from: StringName = ctx.get("from", VIEW_NONE)
	var keep_list: bool = bool(ctx.get("keep_list", false))

	if session and facing() != prev_facing:
		session.set_open_view(VIEW_NONE)
		session.turn_to(prev_facing)
		_show_facing(prev_facing)

	var reopened := false
	match kind:
		WorkspaceState.VIEW_BOOK, VIEW_ARTIFACT, WorkspaceState.VIEW_MAP:
			reopened = _reopen_view(kind, rid, from, keep_list)
		WorkspaceState.VIEW_TELEPHONE:
			reopened = open_telephone()
		WorkspaceState.VIEW_SHELF:
			reopened = open_shelf()
		WorkspaceState.VIEW_INBOX:
			reopened = open_inbox()
		WorkspaceState.VIEW_CABINET:
			reopened = open_cabinet()
		WorkspaceState.VIEW_NOTEBOOK:
			reopened = open_notebook(keep_list)
		WorkspaceState.VIEW_COMPARE:
			_show_comparison()
			reopened = true
		WorkspaceState.VIEW_DRAWERS:
			reopened = open_desk_drawers()
		WorkspaceState.VIEW_DRAWER:
			reopened = open_desk_drawers() and open_drawer(rid)
	if not reopened:
		if session:
			session.set_open_view(VIEW_NONE)
		_set_office_interactive(true)
	_sync_telephone_presentation()


func _on_telephone_ringing_started(_call_id: StringName) -> void:
	if not telephone_host.audio_muted and _ring_player.is_inside_tree():
		_ring_player.play()
	_sync_telephone_presentation()


func _on_telephone_call_answered(_call_id: StringName) -> void:
	telephone_ring_banner.hide_ring()
	telephone.set_ringing(false)
	telephone_call_view.render_host(telephone_host, _library)


func _on_telephone_beat_changed(_call_id: StringName, _beat_id: StringName) -> void:
	telephone_call_view.render_host(telephone_host, _library)


func _on_telephone_call_ended(_call_id: StringName, outcome_id: StringName, note: String) -> void:
	telephone_call_view.render_host(telephone_host, _library)
	_update_telephone_demo_status("Ended (%s): %s" % [outcome_id, note])


func _on_telephone_call_missed(call_id: StringName, outcome_id: StringName) -> void:
	telephone_ring_banner.hide_ring()
	telephone.set_ringing(false)
	_update_telephone_demo_status("Missed %s (%s). Recoverable via telephone." % [call_id, outcome_id])


func _on_telephone_appointment_requested(case_id: StringName) -> void:
	if session == null:
		return
	if session.is_received(case_id) or session.is_deferred(case_id):
		session.request_visit(case_id)
	_update_telephone_demo_status("Appointment requested for %s." % case_id)


func _sync_telephone_presentation() -> void:
	if telephone_host == null:
		return
	var ringing := telephone_host.is_ringing()
	telephone.set_ringing(ringing)
	if ringing:
		var call := telephone_host.active_call()
		var summary := call.ring_summary if call else "The telephone is ringing."
		telephone_ring_banner.show_ring(summary, telephone_host.audio_muted)
	else:
		telephone_ring_banner.hide_ring()
	if telephone_host.is_call_open():
		telephone_call_view.render_host(telephone_host, _library)
	_update_telephone_demo_status("")


func enable_telephone_demo(demo_save_path := "") -> void:
	if not demo_save_path.is_empty():
		_telephone_demo_save_path = demo_save_path
	else:
		_telephone_demo_save_path = _command_line_value("--telephone-demo-save=", _telephone_demo_save_path)
	if _telephone_demo_bar != null:
		_telephone_demo_bar.show()
		return
	_telephone_demo_bar = PanelContainer.new()
	_telephone_demo_bar.name = "TelephoneDemoBar"
	_telephone_demo_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_telephone_demo_bar.offset_top = -54
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.14, 0.12, 0.1, 0.92)
	style.border_color = Color(0.55, 0.44, 0.28)
	style.border_width_top = 2
	style.set_content_margin_all(6)
	_telephone_demo_bar.add_theme_stylebox_override("panel", style)
	add_child(_telephone_demo_bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_telephone_demo_bar.add_child(row)

	var time_btn := Button.new()
	time_btn.name = "DemoTimeButton"
	time_btn.text = "Time: Day"
	time_btn.pressed.connect(func() -> void:
		var next := TelephoneCallData.TIME_NIGHT if telephone_host.time_of_day == TelephoneCallData.TIME_DAY else TelephoneCallData.TIME_DAY
		telephone_host.set_time_of_day(next)
		time_btn.text = "Time: Night" if next == TelephoneCallData.TIME_NIGHT else "Time: Day"
		flush_deferred_telephone())
	row.add_child(time_btn)

	var ring_btn := Button.new()
	ring_btn.name = "DemoRingButton"
	ring_btn.text = "Trigger Incoming Call"
	ring_btn.pressed.connect(func() -> void:
		var cid := &"call_demo_night_station" if telephone_host.time_of_day == TelephoneCallData.TIME_NIGHT else &"call_demo_carrow_followup"
		var res := offer_telephone_call(cid)
		_update_telephone_demo_status("Trigger %s -> %s" % [cid, res]))
	row.add_child(ring_btn)

	var save_btn := Button.new()
	save_btn.name = "DemoSaveButton"
	save_btn.text = "Save Call State"
	save_btn.pressed.connect(func() -> void:
		var err := telephone_host.save_to_file(_telephone_demo_save_path)
		_update_telephone_demo_status("Saved demo state" if err == OK else "Save failed (%s)" % err))
	row.add_child(save_btn)

	var load_btn := Button.new()
	load_btn.name = "DemoLoadButton"
	load_btn.text = "Reload Call State"
	load_btn.pressed.connect(func() -> void:
		var res := telephone_host.load_from_file(_telephone_demo_save_path, _library)
		_update_telephone_demo_status("Reloaded demo state" if res.get("ok", false) else "Reload: %s" % res.get("error", "")))
	row.add_child(load_btn)

	_telephone_demo_status = Label.new()
	_telephone_demo_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_telephone_demo_status.add_theme_font_size_override("font_size", 15)
	_telephone_demo_status.add_theme_color_override("font_color", Color(0.92, 0.87, 0.76))
	_telephone_demo_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_telephone_demo_status)
	_update_telephone_demo_status("Ready (Day)")


func _update_telephone_demo_status(msg: String) -> void:
	if _telephone_demo_status == null or telephone_host == null:
		return
	if not msg.is_empty():
		_telephone_demo_status.text = msg
	elif _telephone_demo_status.text.is_empty():
		_telephone_demo_status.text = "State: %s | Time: %s" % [telephone_host.state, telephone_host.time_of_day]


# --- Build 029: one world ---------------------------------------------------------------

## Whether the library carries the integrated systems (story, calls, correspondence or
## a town plan): then the office presents the world (WorldPresenter and its views).
func is_world_library() -> bool:
	var lib := session.content if session else _library
	return lib != null and (lib.story != null or not lib.calls.is_empty() or lib.correspondence != null or lib.town != null)


func _setup_world() -> void:
	if session == null or not is_world_library():
		return
	world = WorldPresenter.new()
	add_child(world)
	world.setup(self)
	telephone_host.call_ended.connect(func(call_id: StringName, outcome_id: StringName, _note: String) -> void:
		world.on_call_ended(call_id, outcome_id))
	telephone_host.call_missed.connect(func(call_id: StringName, _outcome: StringName) -> void:
		world.on_call_missed(call_id))

	writing_case_view = WritingCaseView.new()
	writing_case_view.name = "WritingCaseView"
	add_child(writing_case_view)
	writing_case_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	writing_case_view.draft_requested.connect(func(request_id: StringName) -> void:
		session.draft_letter(request_id)
		writing_case_view.keep_place(writing_case_view.show_case.bind(session, "Drafted. Send it when you are ready.")))
	writing_case_view.send_requested.connect(func(request_id: StringName) -> void:
		var sent := session.send_letter(request_id)
		writing_case_view.keep_place(writing_case_view.show_case.bind(session, "Sent. The reply will come by post." if sent else "")))
	writing_case_view.discard_requested.connect(func(request_id: StringName) -> void:
		session.discard_letter(request_id)
		writing_case_view.keep_place(writing_case_view.show_case.bind(session, "Put aside.")))
	writing_case_view.closed.connect(_on_world_view_closed)
	inbox_view.write_requested.connect(open_writing_case)

	archive_view = ArchiveView.new()
	archive_view.name = "ArchiveView"
	add_child(archive_view)
	archive_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	archive_view.folder_requested.connect(func(case_id: StringName) -> void: archive_view.show_dossier(session, case_id))
	archive_view.back_requested.connect(func() -> void: archive_view.show_archive(session))
	archive_view.closed.connect(_on_world_view_closed)

	catalogue_view = CatalogueView.new()
	catalogue_view.name = "CatalogueView"
	add_child(catalogue_view)
	catalogue_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catalogue_view.find_requested.connect(find_in_room)
	catalogue_view.closed.connect(_on_world_view_closed)

	town_plan_sheet = TownPlanSheet.new()
	add_child(town_plan_sheet)
	town_plan_sheet.go_requested.connect(func(location_id: StringName) -> void:
		town_plan_sheet.hide()
		travel_to(location_id))
	town_plan_sheet.closed.connect(func() -> void:
		if travel_sheet.is_open():
			return
		_on_travel_closed())
	travel_sheet.plan_requested.connect(open_town_plan)
	location_view.feature_sheet.conversation_requested.connect(func(feature_id: StringName) -> void:
		location_view.feature_sheet.close()
		world.speak_with(feature_id))

	journal_panel = JournalPanel.new()
	journal_panel.name = "JournalPanel"
	add_child(journal_panel)
	journal_panel.closed.connect(_on_world_view_closed)

	# The world's fixtures, provisional: buttons in the seated view beneath Options.
	world_buttons = VBoxContainer.new()
	world_buttons.name = "WorldButtons"
	world_buttons.position = Vector2(8, 60)
	world_buttons.add_theme_constant_override("separation", 6)
	_office_objects.add_child(world_buttons)
	for entry: Array in [["Journal", "Your journal: notes and what you have heard", open_journal],
			["Letters", "The writing case: write to people you know of", open_writing_case],
			["Archive", "The filing cabinet of completed inquiries", open_archive],
			["Catalogue", "The card catalogue: everything you know of, by title and author", open_catalogue]]:
		if entry[0] == "Letters" and session.content.correspondence == null:
			continue
		var b := Button.new()
		b.name = "World%s" % entry[0]
		b.text = entry[0]
		b.tooltip_text = entry[1]
		b.accessibility_name = entry[1]
		b.custom_minimum_size = Vector2(104, 44)
		b.pressed.connect(entry[2])
		world_buttons.add_child(b)

	session.changed.connect(_update_weather)
	_update_weather()


func _on_world_view_closed() -> void:
	if is_modal_open():
		return
	session.set_open_view(VIEW_NONE)
	_set_office_interactive(true)
	_render_room()


## The weather from the authored rules, now and here: shown in the office window.
## Never over the desk, a book or a map (evidence is never obscured).
func _update_weather() -> void:
	if world != null:
		office_window.set_weather(session.weather())


## The opening of the writing case (from the correspondence tray, or the seated view).
func open_writing_case() -> bool:
	if writing_case_view == null or session.is_away():
		return false
	if inbox_view.is_open():
		inbox_view.hide()
	elif is_modal_open():
		return false
	_set_office_interactive(false)
	writing_case_view.show_case(session)
	return true


func open_archive() -> bool:
	if archive_view == null or session.is_away() or is_modal_open():
		return false
	_set_office_interactive(false)
	archive_view.show_archive(session)
	return true


## The card catalogue (Build 023 laboratory, integrated): cards built from the session.
func open_catalogue() -> bool:
	if catalogue_view == null or session.is_away() or is_modal_open():
		return false
	_set_office_interactive(false)
	catalogue_view.show_catalogue(session)
	return true


## "Find it" from the catalogue: closes it and turns to where the thing is now (the
## desk, the drop box) or is kept (its fixture's wall and close-up, or its drawer, if
## that can be opened), with focus, visibly, on the thing. Nothing is taken, read or
## moved, and no time passes. False when the place cannot be opened from here.
func find_in_room(resource_id: StringName) -> bool:
	if session == null or not Catalogue.is_known(session, resource_id):
		return false
	if catalogue_view.is_open():
		catalogue_view.hide()
		_on_world_view_closed()
	if is_modal_open() or not turn_to(OfficeRoom.DESK):
		return false
	var target: Control = null
	if session.is_on_desk(resource_id):
		if not open_board(resource_id):
			return false
		target = desk_object_for(resource_id)
	elif session.in_drop_box(resource_id):
		if not open_drop_box():
			return false
		target = drop_box_view.home_button(resource_id)
	else:
		var storage := session.home_storage(resource_id)
		if storage == DeskData.STORAGE:
			if not open_desk_drawers() or not open_drawer(session.home_drawer(resource_id)):
				return false
			target = drawer_view.open_button(resource_id)
		else:
			if not turn_to(OfficeRoom.wall_of_storage(storage)):
				return false
			match storage:
				BookData.STORAGE_BOOKSHELF:
					if open_shelf():
						target = shelf_view.spine_for(resource_id)
				BookData.STORAGE_CORRESPONDENCE:
					if open_inbox():
						target = inbox_view.letter_button(resource_id)
				ArtifactData.STORAGE_CABINET:
					if open_cabinet():
						target = cabinet_view.look_button(resource_id)
			if target == null:
				return false
	if target != null and target.is_visible_in_tree():
		target.grab_focus()
	return true


func open_journal() -> bool:
	if journal_panel == null or session.is_away() or is_modal_open():
		return false
	_set_office_interactive(false)
	var inquiries: Array[Dictionary] = []
	for case_id in session.progress.received_cases:
		var inquiry := session.content.inquiry(case_id)
		if inquiry:
			inquiries.append({"id": case_id, "label": inquiry.title})
	journal_panel.open(session.progress.journal, JournalReferences.for_session(session), session.progress.day, inquiries)
	return true


func open_town_plan() -> bool:
	if town_plan_sheet == null or session.progress.town == null:
		return false
	travel_sheet.hide()
	_set_office_interactive(false)
	return town_plan_sheet.open(session)


## The exact context to come back to after a conversation or an interlude, in a form
## the save keeps (strings only). Closes what is open over the office, as a call does.
func capture_context() -> Dictionary:
	_capture_and_suspend_for_call()
	var ctx := _call_return_context
	_call_return_context = {}
	return {"facing": String(ctx.get("facing", OfficeRoom.DESK)), "kind": String(ctx.get("kind", VIEW_NONE)),
		"id": String(ctx.get("id", &"")), "from": String(ctx.get("from", VIEW_NONE)), "keep_list": bool(ctx.get("keep_list", false))}


## Returns to a context from capture_context(): the same facing, and the same book,
## map, close-up or notebook open again where it was.
func restore_context(ctx: Dictionary) -> void:
	_call_return_context = {"facing": StringName(str(ctx.get("facing", OfficeRoom.DESK))), "kind": StringName(str(ctx.get("kind", ""))),
		"id": StringName(str(ctx.get("id", ""))), "from": StringName(str(ctx.get("from", ""))), "keep_list": bool(ctx.get("keep_list", false))}
	_restore_call_return_context()


## The door's knock, once (the banner is its visual alternative).
func play_knock() -> void:
	if _knock_player and _knock_player.is_inside_tree():
		_knock_player.play()


## After a conversation or interlude: what it brought is in its place in the room.
func render_after_world() -> void:
	_render_room()
	_update_weather()
