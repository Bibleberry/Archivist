class_name VisitorView
extends Control
## The consultation with the visitor seated across the desk: what they say and the
## actions that fit the moment, in a panel beside them. It is not a separate scene:
## the visitor sits in the office's own chair (VisitorChair, SeatedFigure) in the
## home perspective, and this view only lays a panel over the far side of the room
## and dims the rest, leaving the person (`spotlight`) in full light. It consumes all
## pointer input while open (modal), so the desk beneath is untouched: nothing on it
## moves or changes, and closing the view leaves it exactly as it was.
##
## The office tells it what to show (`show_arrival`, `show_open`, `show_departing`,
## `show_resolved`) and handles the requests it emits. It never changes game state;
## closing it emits `closed`, and the office decides what that means for a seated
## visitor. One visitor sits across the desk at a time.
## - Arrival (initial consultation): the visitor sets out their question in full.
##   "Take on the inquiry" receives it; "Not now" lets them go home, leaving word of
##   how to reach them.
## - Departing: the visitor is leaving (after the inquiry was taken on or deferred, or
##   after findings that did not settle it); a note says what happens next.
## - Open (return consultation): the visitor's greeting, a read-only summary of this
##   inquiry's findings, and "Present findings". Presenting is a deliberate press,
##   never automatic, and always for this visitor's inquiry. "Open notebook" consults
##   the notebook and comes back; "Not yet" sees them out without presenting anything.
## - Resolved: their reply and a way back to the desk.

signal receive_requested(case_id: StringName)
## "Not now" at an initial consultation: the visitor should leave word and go home.
signal defer_requested(case_id: StringName)
signal submit_requested(case_id: StringName)
signal notebook_requested
signal closed

enum Mode { ARRIVAL, OPEN, RESOLVED, DEPARTING }

## Where the panel starts, as a fraction of the width: right of the visitor's chair.
const PANEL_LEFT := 0.375
const MAX_PANEL_WIDTH := 820.0
const EDGE_MARGIN := 16
const DIM := Color(0.05, 0.04, 0.03, 0.55)

var mode: Mode = Mode.ARRIVAL
## The control left undimmed: the visitor's chair, with them in it.
var spotlight: Control
var _case_id: StringName = &""
## While the office's invitation fade is still running, the panel is shown but takes
## no input: its buttons are disabled, Escape is swallowed and nothing has focus.
var _busy := false
var _focus_target: Button

@onready var _frame: MarginContainer = %Frame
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
	mouse_filter = Control.MOUSE_FILTER_STOP
	_primary.pressed.connect(_on_primary)
	_secondary.pressed.connect(_on_secondary)
	_close_button.pressed.connect(_on_close_pressed)
	resized.connect(_on_resized)
	_on_resized()


func show_arrival(inquiry: CaseData, visitor: CharacterData) -> void:
	_present(Mode.ARRIVAL, inquiry, visitor, inquiry.opening_dialogue, "")
	_primary.text = "Take on the inquiry"
	_primary.accessibility_name = "Take on %s's inquiry" % visitor.name
	_close_button.text = "Not now"
	_close_button.accessibility_name = "Not now: %s will leave word of how to reach them and go home" % visitor.name
	_focus(_primary)


## A return consultation. `note` is a short line from the office (not the visitor).
func show_open(session: GameSession, inquiry: CaseData, visitor: CharacterData, dialogue: String, note := "") -> void:
	_present(Mode.OPEN, inquiry, visitor, dialogue, note)
	_findings_heading.text = "Findings to show %s" % visitor.name
	_summary.show_findings(session, inquiry.id, false)
	_primary.text = "Present findings"
	_primary.accessibility_name = "Present these findings to %s" % visitor.name
	_secondary.text = "Open notebook"
	_close_button.text = "Not yet"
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


func close() -> void:
	if not visible or _busy:
		return
	hide()
	closed.emit()


## Hides the consultation without ending it, e.g. while the notebook is consulted
## during a return visit. The visitor stays seated; the office shows them again.
func step_away() -> void:
	hide()


func is_open() -> bool:
	return visible


## Blocks (true) or restores (false) every input to the consultation. Restoring gives
## focus to the button the current mode offers first.
func set_busy(busy: bool) -> void:
	_busy = busy
	for button: Button in [_primary, _secondary, _close_button]:
		button.disabled = busy
	if busy:
		var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
		if focused and is_ancestor_of(focused):
			focused.release_focus()
	elif visible and _focus_target and _focus_target.is_visible_in_tree():
		_focus_target.grab_focus(true)


func is_busy() -> bool:
	return _busy


func case_id() -> StringName:
	return _case_id


func dialogue_text() -> String:
	return _dialogue.text


func note_text() -> String:
	return _note.text if _note.visible else ""


func summary() -> FindingsSummary:
	return _summary


## The consultation panel (for layout checks: it must leave the visitor in view).
func panel() -> Control:
	return _frame.get_child(0) as Control


func primary_button() -> Button:
	return _primary


func secondary_button() -> Button:
	return _secondary


func close_button() -> Button:
	return _close_button


func _present(new_mode: Mode, inquiry: CaseData, visitor: CharacterData, dialogue: String, note: String) -> void:
	mode = new_mode
	_case_id = inquiry.id
	_name.text = visitor.name
	_role.text = visitor.role
	_role.visible = not visitor.role.is_empty()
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
	queue_redraw()


func _focus(button: Button) -> void:
	# Hidden focus: keyboard users can act at once; the ring appears when they navigate.
	_focus_target = button
	if not _busy:
		button.grab_focus(true)


func _on_primary() -> void:
	if _busy:
		return
	match mode:
		Mode.ARRIVAL:
			receive_requested.emit(_case_id)
		Mode.OPEN:
			submit_requested.emit(_case_id)


func _on_secondary() -> void:
	if not _busy and mode == Mode.OPEN:
		notebook_requested.emit()


## The way out of the panel: "Not now" (a first consultation, deferred), otherwise
## closing it (the office then sees a seated visitor out).
func _on_close_pressed() -> void:
	if _busy:
		return
	if mode == Mode.ARRIVAL:
		defer_requested.emit(_case_id)
	else:
		close()


func _unhandled_key_input(event: InputEvent) -> void:
	if is_open() and event.is_action_pressed("ui_cancel"):
		_on_close_pressed()
		get_viewport().set_input_as_handled()


## Dims the room around the visitor's chair, which stays in full light.
func _draw() -> void:
	var hole := Rect2()
	if spotlight and spotlight.is_inside_tree():
		hole = Rect2(spotlight.global_position - global_position, spotlight.size).intersection(Rect2(Vector2.ZERO, size))
	if hole.has_area():
		draw_rect(Rect2(0, 0, size.x, hole.position.y), DIM)
		draw_rect(Rect2(0, hole.end.y, size.x, size.y - hole.end.y), DIM)
		draw_rect(Rect2(0, hole.position.y, hole.position.x, hole.size.y), DIM)
		draw_rect(Rect2(hole.end.x, hole.position.y, size.x - hole.end.x, hole.size.y), DIM)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), DIM)


func _on_resized() -> void:
	var left := int(size.x * PANEL_LEFT) + EDGE_MARGIN
	var width := size.x - left - EDGE_MARGIN
	_frame.add_theme_constant_override("margin_left", left)
	_frame.add_theme_constant_override("margin_right", EDGE_MARGIN + maxi(0, int(width - MAX_PANEL_WIDTH)))
	_frame.add_theme_constant_override("margin_top", EDGE_MARGIN)
	_frame.add_theme_constant_override("margin_bottom", EDGE_MARGIN)
	queue_redraw()
