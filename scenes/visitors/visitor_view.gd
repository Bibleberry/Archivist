class_name VisitorView
extends Control
## The visitor at the office door: a placeholder portrait, their name and role,
## their dialogue, and the actions that fit the moment. Modal like BookReader: it
## covers the office and consumes all pointer input.
##
## The office tells it what to show (`show_arrival`, `show_open`, `show_resolved`,
## `show_empty`) and handles the requests it emits. It never changes game state.
## - Arrival: the opening question; take on the inquiry, or "Not now".
## - Open: waiting or feedback dialogue, a read-only summary of the current
##   findings, and Submit. Submitting is a deliberate press, never automatic.
## - Resolved / empty: dialogue and Close.

signal receive_requested(case_id: StringName)
signal submit_requested(case_id: StringName)
signal notebook_requested
signal closed

enum Mode { EMPTY, ARRIVAL, OPEN, RESOLVED }

const MAX_SHEET_WIDTH := 1100.0
const EDGE_MARGIN := 16

var mode: Mode = Mode.EMPTY
var _case_id: StringName = &""

@onready var _frame: MarginContainer = %Frame
@onready var _portrait: TextureRect = %PortraitImage
@onready var _initials: Label = %Initials
@onready var _name: Label = %VisitorName
@onready var _role: Label = %VisitorRole
@onready var _scroll: ScrollContainer = %Scroll
@onready var _dialogue: Label = %Dialogue
@onready var _note: Label = %Note
@onready var _findings_heading: Label = %FindingsHeading
@onready var _summary: FindingsSummary = %Summary
@onready var _primary: Button = %PrimaryButton
@onready var _secondary: Button = %SecondaryButton
@onready var _close_button: Button = %CloseButton


func _ready() -> void:
	hide()
	_primary.pressed.connect(_on_primary)
	_secondary.pressed.connect(_on_secondary)
	_close_button.pressed.connect(close)
	resized.connect(_update_frame_margins)
	_update_frame_margins()


func show_arrival(inquiry: CaseData, visitor: CharacterData) -> void:
	_present(Mode.ARRIVAL, inquiry, visitor, inquiry.opening_dialogue, "")
	_primary.text = "Take on the inquiry"
	_close_button.text = "Not now"
	_close_button.accessibility_name = "Not now: %s will wait at the door" % visitor.name
	_focus(_primary)


## `note` is a short line from the office (not the visitor), e.g. where the
## inquiry was recorded.
func show_open(session: GameSession, inquiry: CaseData, visitor: CharacterData, dialogue: String, note := "") -> void:
	_present(Mode.OPEN, inquiry, visitor, dialogue, note)
	_findings_heading.text = "Findings to show %s" % visitor.name
	_summary.show_findings(session, inquiry.id, false)
	_primary.text = "Submit findings"
	_primary.accessibility_name = "Submit these findings to %s" % visitor.name
	_secondary.text = "Open notebook"
	_close_button.text = "Keep researching"
	_close_button.accessibility_name = "Keep researching; %s will wait" % visitor.name
	_focus(_primary)


func show_resolved(inquiry: CaseData, visitor: CharacterData, dialogue: String, note := "") -> void:
	_present(Mode.RESOLVED, inquiry, visitor, dialogue, note)
	_close_button.text = "Close"
	_close_button.accessibility_name = "Close"
	_focus(_close_button)


func show_empty() -> void:
	_present(Mode.EMPTY, null, null, "", "")
	_name.text = "No one is at the door"
	_role.text = ""
	_initials.text = ""
	_dialogue.text = "The corridor outside is quiet."
	_close_button.text = "Close"
	_close_button.accessibility_name = "Close"
	_focus(_close_button)


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


func is_open() -> bool:
	return visible


func case_id() -> StringName:
	return _case_id


func dialogue_text() -> String:
	return _dialogue.text


func note_text() -> String:
	return _note.text if _note.visible else ""


func summary() -> FindingsSummary:
	return _summary


func primary_button() -> Button:
	return _primary


func secondary_button() -> Button:
	return _secondary


func close_button() -> Button:
	return _close_button


func _present(new_mode: Mode, inquiry: CaseData, visitor: CharacterData, dialogue: String, note: String) -> void:
	mode = new_mode
	_case_id = inquiry.id if inquiry else &""
	if visitor:
		_name.text = visitor.name
		_role.text = visitor.role
		var portrait_path := visitor.portrait()
		_portrait.texture = load(portrait_path) as Texture2D if not portrait_path.is_empty() else null
		_initials.text = visitor.initials() if _portrait.texture == null else ""
	_dialogue.text = dialogue
	_note.text = note
	_note.visible = not note.is_empty()
	var showing_findings := new_mode == Mode.OPEN
	_findings_heading.visible = showing_findings
	_summary.visible = showing_findings
	_primary.visible = new_mode == Mode.ARRIVAL or new_mode == Mode.OPEN
	_secondary.visible = new_mode == Mode.OPEN
	_scroll.scroll_vertical = 0
	show()


func _focus(button: Button) -> void:
	# Hidden focus: keyboard users can act at once; the ring appears when they navigate.
	button.grab_focus(true)


func _on_primary() -> void:
	match mode:
		Mode.ARRIVAL:
			receive_requested.emit(_case_id)
		Mode.OPEN:
			submit_requested.emit(_case_id)


func _on_secondary() -> void:
	if mode == Mode.OPEN:
		notebook_requested.emit()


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
