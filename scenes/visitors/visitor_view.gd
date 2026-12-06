class_name VisitorView
extends Control
## A visitor seated across the desk: a placeholder seated figure, their name and
## role, their dialogue, and the actions that fit the moment. Modal like BookReader:
## it covers the office and consumes all pointer input. One visitor sits across the
## desk at a time.
##
## The office tells it what to show (`show_chooser`, `show_arrival`, `show_open`,
## `show_departing`, `show_resolved`, `show_empty`) and handles the requests it
## emits. It never changes game state; closing it emits `closed`, and the office
## decides what that means for a seated visitor.
## - Chooser: several visitors are at the door; the player picks whom to see. No
##   one is forced to go first.
## - Arrival (initial consultation): the opening question; take on the inquiry, or
##   "Not now" (the visitor steps out and waits at the door). "See someone else"
##   appears when others are waiting.
## - Departing: the visitor is leaving (after the inquiry was taken on, or after
##   findings that did not settle it); a note says what happens next.
## - Open (return consultation): the visitor's greeting, a read-only summary of this
##   inquiry's findings, and "Present findings". Presenting is a deliberate press,
##   never automatic, and always for this visitor's inquiry. "Not yet" sees them out
##   without presenting anything.
## - Resolved / empty: dialogue and a way back to the desk.

signal receive_requested(case_id: StringName)
signal submit_requested(case_id: StringName)
signal notebook_requested
signal closed
## The player chose whom to see from the chooser.
signal visitor_chosen(case_id: StringName)
## The player asked to see another visitor at the door.
signal chooser_requested

enum Mode { EMPTY, ARRIVAL, OPEN, RESOLVED, CHOOSER, DEPARTING }

const MAX_SHEET_WIDTH := 1100.0
const EDGE_MARGIN := 16

var mode: Mode = Mode.EMPTY
var _case_id: StringName = &""
var _choices: VBoxContainer
var _choice_buttons: Dictionary[StringName, Button] = {}
var _others_button: Button
var _seat: SeatedFigure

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
	_choices = VBoxContainer.new()
	_choices.name = "Choices"
	_choices.add_theme_constant_override("separation", 10)
	_dialogue.add_sibling(_choices)
	_others_button = Button.new()
	_others_button.name = "OthersButton"
	_others_button.text = "See someone else"
	_others_button.custom_minimum_size = Vector2(200, 64)
	_others_button.pressed.connect(func() -> void: chooser_requested.emit())
	_secondary.add_sibling(_others_button)
	_seat = SeatedFigure.new()
	_seat.name = "SeatedFigure"
	_seat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.get_parent().add_child(_seat)
	_portrait.get_parent().move_child(_seat, 0)


## The seated figure drawn behind the visitor's initials.
func seated_figure() -> Control:
	return _seat


## Several visitors are at the door. Each entry: {case_id, name, role, arriving, title},
## where `arriving` means they bring a new question (otherwise they have come back).
func show_chooser(entries: Array[Dictionary]) -> void:
	_present(Mode.CHOOSER, null, null, "Who would you like to see? The others will wait.", "")
	_name.text = "Visitors at the door"
	_role.text = "%d people are waiting outside." % entries.size()
	_initials.text = ""
	_seat.visible = false
	_choice_buttons.clear()
	for entry in entries:
		var label: String = entry.name
		if entry.arriving:
			label += ": has a question" + (" (%s)" % (entry.role as String).to_lower() if not (entry.role as String).is_empty() else "")
		else:
			label += ": has come back about %s" % entry.title
		var button := Button.new()
		button.text = label
		button.accessibility_name = "See %s" % entry.name
		button.custom_minimum_size = Vector2(0, 64)
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(visitor_chosen.emit.bind(entry.case_id))
		_choices.add_child(button)
		_choice_buttons[entry.case_id] = button
	_close_button.text = "Back to the desk"
	_close_button.accessibility_name = "Back to the desk; everyone will wait"
	if not entries.is_empty():
		_focus(_choice_buttons[entries[0].case_id])


func choice_button(case_id: StringName) -> Button:
	return _choice_buttons.get(case_id)


func others_button() -> Button:
	return _others_button


func show_arrival(inquiry: CaseData, visitor: CharacterData, others := 0) -> void:
	_present(Mode.ARRIVAL, inquiry, visitor, inquiry.opening_dialogue, "", others)
	_primary.text = "Take on the inquiry"
	_primary.accessibility_name = "Take on %s's inquiry" % visitor.name
	_close_button.text = "Not now"
	_close_button.accessibility_name = "Not now: %s will step out and wait at the door" % visitor.name
	_focus(_primary)


## A return consultation. `note` is a short line from the office (not the visitor).
func show_open(session: GameSession, inquiry: CaseData, visitor: CharacterData, dialogue: String, note := "") -> void:
	_present(Mode.OPEN, inquiry, visitor, dialogue, note)
	_findings_heading.text = "Findings to show %s" % visitor.name
	_summary.show_findings(session, inquiry.id, false)
	_primary.text = "Present findings"
	_primary.accessibility_name = "Present these findings to %s" % visitor.name
	_secondary.text = "Open notebook"
	_close_button.text = "Not yet: see them out"
	_close_button.accessibility_name = "Not yet: %s goes home until you telephone again" % visitor.name
	_focus(_primary)


## The visitor is leaving: their words, and the office's note about what next.
func show_departing(inquiry: CaseData, visitor: CharacterData, dialogue: String, note := "") -> void:
	_present(Mode.DEPARTING, inquiry, visitor, dialogue, note)
	_close_button.text = "See them out"
	_close_button.accessibility_name = "See %s out and go back to the desk" % visitor.name
	_focus(_close_button)


func show_resolved(inquiry: CaseData, visitor: CharacterData, dialogue: String, note := "") -> void:
	_present(Mode.RESOLVED, inquiry, visitor, dialogue, note)
	_close_button.text = "See them out"
	_close_button.accessibility_name = "See %s out and go back to the desk" % visitor.name
	_focus(_close_button)


func show_empty() -> void:
	_present(Mode.EMPTY, null, null, "", "")
	_name.text = "No one is at the door"
	_role.text = ""
	_initials.text = ""
	_seat.visible = false
	_dialogue.text = "The corridor outside is quiet."
	_close_button.text = "Back to the desk"
	_close_button.accessibility_name = "Back to the desk"
	_focus(_close_button)


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


## Hides the consultation without ending it, e.g. while the notebook is consulted
## during a return visit. The visitor stays seated; the office shows them again.
func step_away() -> void:
	hide()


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


func _present(new_mode: Mode, inquiry: CaseData, visitor: CharacterData, dialogue: String, note: String, others := 0) -> void:
	mode = new_mode
	_case_id = inquiry.id if inquiry else &""
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	_choice_buttons.clear()
	_choices.visible = new_mode == Mode.CHOOSER
	_others_button.visible = others > 0 and new_mode == Mode.ARRIVAL
	_seat.visible = visitor != null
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
