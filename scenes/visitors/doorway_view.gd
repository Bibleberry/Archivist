class_name DoorwayView
extends OfficeSheet
## The office door, answered: whoever is standing there, before they come in.
##
## Answering the door is not inviting anyone in. The doorway shows the visitor's
## portrait, name and what they say on the threshold (a brief greeting and request on
## a first visit, or that they have come back), and offers two explicit choices:
## invite them in (the office then seats them across the desk) or ask them to come
## another time (they go home, leaving word of how to reach them). The header's way
## back ("Ask them to wait") leaves them waiting at the door, as before.
## With several visitors at the door, a chooser (portraits and names) comes first.
##
## Like every close-up, it renders what the office gives it and emits requests; it
## never changes game state. Nothing here receives an inquiry, records an encounter
## or looks at findings.

signal invite_requested(case_id: StringName)
signal defer_requested(case_id: StringName)
signal visitor_chosen(case_id: StringName)
## "Someone else" at the doorway: back to the chooser (this visitor keeps waiting).
signal chooser_requested

enum Mode { EMPTY, CHOOSER, DOORWAY, DEPARTING }

const PORTRAIT_SIZE := Vector2(200, 240)
const NOTE_INK := Color(0.12, 0.25, 0.5)

var mode: Mode = Mode.EMPTY
var _case_id: StringName = &""
var _portrait: CharacterPortrait
var _speech: Label
var _note: Label
var _invite_button: Button
var _defer_button: Button
var _others_button: Button
var _choice_buttons: Dictionary[StringName, Button] = {}
var _choice_portraits: Dictionary[StringName, CharacterPortrait] = {}


func _ready() -> void:
	max_sheet_width = 1000.0
	super._ready()


## Nobody is at the door.
func show_empty() -> void:
	_begin(Mode.EMPTY, "The office door", "")
	_label(body, "No one is at the door. The corridor outside is quiet.", 24)
	_set_back("Back to the desk", "Close the door and go back to the desk")
	_focus_default()


## Several visitors are at the door. Each entry: {case_id, character, arriving, title},
## where `arriving` means they bring a question not yet heard (otherwise they have
## come back about the inquiry titled `title`).
func show_chooser(entries: Array[Dictionary]) -> void:
	_begin(Mode.CHOOSER, "At the door", "%d people are waiting outside. Whom would you like to see? The others will wait." % entries.size())
	var first: Button = null
	for entry in entries:
		var person: CharacterData = entry.character
		var row := _row()
		row.add_theme_constant_override("separation", 14)
		var portrait := CharacterPortrait.new(person, Vector2(84, 100))
		row.add_child(portrait)
		var label := person.name
		if entry.arriving:
			label += ": has a question"
		else:
			label += ": has come back about “%s”" % entry.title
		var button := _button(row, label, "See %s" % person.name, 0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.pressed.connect(visitor_chosen.emit.bind(entry.case_id))
		_choice_buttons[entry.case_id] = button
		_choice_portraits[entry.case_id] = portrait
		if first == null:
			first = button
	_set_back("Back to the desk", "Back to the desk; everyone will wait")
	_focus_default(first)


## One visitor in the doorway: their portrait, name and what they say. `others` is how
## many more are waiting (offering "Someone else").
func show_doorway(inquiry: CaseData, person: CharacterData, speech: String, returning: bool, others := 0) -> void:
	_begin(Mode.DOORWAY, "At the door", "")
	_case_id = inquiry.id
	var column := _visitor_column(person, speech)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 10)
	column.add_child(row)
	_invite_button = _action(row, "Invite %s in" % person.name, "Invite %s in to sit across the desk" % person.name, 240)
	_invite_button.pressed.connect(func() -> void: invite_requested.emit(_case_id))
	_defer_button = _action(row, "Another time",
		("Ask %s to come another time; they will go home until you telephone" if returning
			else "Ask %s to come another time; they will leave word of how to reach them") % person.name, 200)
	_defer_button.pressed.connect(func() -> void: defer_requested.emit(_case_id))
	if others > 0:
		_others_button = _action(row, "Someone else", "See someone else at the door; %s will wait" % person.name, 200)
		_others_button.pressed.connect(func() -> void: chooser_requested.emit())
	_set_back("Ask them to wait", "Ask %s to wait at the door and go back to the desk" % person.name)
	_focus_default(_invite_button)


## The visitor is leaving from the doorway: their words and the office's note.
func show_departing(inquiry: CaseData, person: CharacterData, speech: String, note: String) -> void:
	_begin(Mode.DEPARTING, "At the door", "")
	_case_id = inquiry.id
	_visitor_column(person, speech)
	_note = _label(_speech.get_parent(), note, 20, NOTE_INK)
	_set_back("Close the door", "Close the door and go back to the desk")
	_focus_default()


## While the visitor is being shown in, nothing here can be pressed twice.
func set_busy(busy: bool) -> void:
	for button: Button in [_invite_button, _defer_button, _others_button, _close_button]:
		if button and is_instance_valid(button):
			button.disabled = busy


func case_id() -> StringName:
	return _case_id


func portrait() -> CharacterPortrait:
	return _portrait if _portrait and is_instance_valid(_portrait) else null


func speech_text() -> String:
	return _speech.text if _speech and is_instance_valid(_speech) else ""


func note_text() -> String:
	return _note.text if _note and is_instance_valid(_note) else ""


func invite_button() -> Button:
	return _invite_button if mode == Mode.DOORWAY else null


func defer_button() -> Button:
	return _defer_button if mode == Mode.DOORWAY else null


func others_button() -> Button:
	return _others_button if mode == Mode.DOORWAY and _others_button and is_instance_valid(_others_button) else null


func choice_button(choice: StringName) -> Button:
	return _choice_buttons.get(choice) if mode == Mode.CHOOSER else null


func choice_portrait(choice: StringName) -> CharacterPortrait:
	return _choice_portraits.get(choice) if mode == Mode.CHOOSER else null


func _begin(new_mode: Mode, title: String, subtitle: String) -> void:
	mode = new_mode
	_case_id = &""
	_portrait = null
	_speech = null
	_note = null
	_invite_button = null
	_defer_button = null
	_others_button = null
	_choice_buttons.clear()
	_choice_portraits.clear()
	_present(title, subtitle)
	set_busy(false)


## The doorway itself: the portrait in the door frame beside the visitor's name, role
## and words. Returns the column the words are in.
func _visitor_column(person: CharacterData, speech: String) -> VBoxContainer:
	var row := _row()
	row.add_theme_constant_override("separation", 20)
	var frame := PanelContainer.new()
	frame.name = "DoorFrame"
	var wood := StyleBoxFlat.new()
	wood.bg_color = Color(0.24, 0.15, 0.08)
	wood.set_border_width_all(0)
	wood.border_width_top = 10
	wood.set_content_margin_all(10)
	wood.content_margin_top = 16
	wood.set_corner_radius_all(3)
	frame.add_theme_stylebox_override("panel", wood)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(frame)
	_portrait = CharacterPortrait.new(person, PORTRAIT_SIZE)
	_portrait.name = "Portrait"
	frame.add_child(_portrait)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	row.add_child(column)
	_label(column, person.name, 30, Color(0.2, 0.12, 0.06))
	if not person.role.is_empty():
		_label(column, person.role, 20, MUTED_INK)
	_speech = _label(column, speech, 24)
	return column


func _set_back(text: String, accessible: String) -> void:
	_close_button.text = text
	_close_button.accessibility_name = accessible


## A choice button sized to its whole label (never trimmed).
func _action(parent: Control, text: String, accessible: String, width: float) -> Button:
	var button := _button(parent, text, accessible, width)
	button.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	return button


func _unhandled_key_input(event: InputEvent) -> void:
	if is_open() and event.is_action_pressed("ui_cancel"):
		if not _close_button.disabled:
			close()
		get_viewport().set_input_as_handled()
