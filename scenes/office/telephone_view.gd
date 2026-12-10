class_name TelephoneView
extends OfficeSheet
## The telephone's directory: the people who have left word of how to reach them,
## and how, each with their portrait. It grows only as visitors leave their details:
## when their inquiry is taken on, or when they are asked to come another time before
## it is; nobody is listed before the player has met them.
##
## Each person's inquiries are listed by title, and two kinds of call are kept apart:
## - an open inquiry whose visitor has gone home: "Ask … to come back about …"
##   requests a return consultation for that inquiry;
## - a question not yet heard (the visitor was asked to come another time): "Ask … to
##   come and tell you about it" arranges a first consultation. That is an
##   appointment, not receipt: the inquiry is received only if it is taken on.
## A request is not a check: it says nothing about the findings, and the visitor will
## come whatever they contain. They then arrive at the office like anyone else, once
## the player is back at the desk. No dialling, operator or conversation is simulated.
##
## People with an inquiry the player has taken on and not yet resolved come first,
## wherever they are (at home, expected, at the door or seated), under "Open
## inquiries"; everyone else who left word follows under "Other contacts" (questions
## not yet heard, resolved inquiries). Within each group the order is the order they
## left word in (GameSession.contacts_by_priority).
##
## Telephone conversations (Build 019 prototype): when a host supplies `extras`, the
## directory also lists the calls that can be placed ("Place a call", each with the
## number to ask the operator for) and the notes taken on the telephone pad. Placing a
## call is a request (`call_requested`); the conversation itself is the call layer's.
## Without `extras` the directory is exactly as before.

signal return_requested(case_id: StringName)
signal call_requested(call_id: StringName)

const EMPTY_TEXT := "No one has left word of how to reach them yet. Visitors leave their details when you take on their inquiries, or when you ask them to come another time."
const ACTIVE_HEADING := "Open inquiries"
const OTHERS_HEADING := "Other contacts"

var _request_buttons: Dictionary[StringName, Button] = {}
var _portraits: Dictionary[StringName, CharacterPortrait] = {}
var _confirmation: Label
## () -> Dictionary {"calls": [{id, label, detail}], "notes": PackedStringArray}; optional.
var extras: Callable
var _call_buttons: Dictionary[StringName, Button] = {}


func show_directory(session: GameSession, confirmation := "") -> void:
	_present("Telephone", "Ask someone who left word to come to the office.")
	_request_buttons.clear()
	_portraits.clear()
	_confirmation = null
	if not confirmation.is_empty():
		_confirmation = _label(body, confirmation, 21, Color(0.12, 0.3, 0.18))
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.84, 0.91, 0.8)
		box.border_color = Color(0.2, 0.4, 0.26)
		box.border_width_left = 6
		box.set_content_margin_all(10)
		_confirmation.add_theme_stylebox_override("normal", box)
	var contacts := session.contacts_by_priority()
	if contacts.is_empty():
		_label(body, EMPTY_TEXT, 22, MUTED_INK)
	var active_count := 0
	for character_id in contacts:
		active_count += 1 if session.has_open_inquiry(character_id) else 0
	var first: Control = null
	for i in contacts.size():
		var character_id := contacts[i]
		# Headings only when there are both kinds to tell apart.
		if active_count > 0 and active_count < contacts.size() and (i == 0 or i == active_count):
			_label(body, ACTIVE_HEADING if i == 0 else OTHERS_HEADING, 22, Color(0.2, 0.3, 0.24))
		var person := session.content.character(character_id)
		if person == null or person.contact == null:
			continue
		var entry := _row()
		entry.add_theme_constant_override("separation", 14)
		var portrait := CharacterPortrait.new(person, Vector2(80, 96))
		portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		entry.add_child(portrait)
		_portraits[character_id] = portrait
		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		entry.add_child(details)
		var heading := person.name + (" (%s)" % person.role.to_lower() if not person.role.is_empty() else "")
		_label(details, heading, 26, Color(0.35, 0.22, 0.12))
		var reach := person.contact.via
		if not person.contact.number.is_empty():
			reach += ". Ask the operator for %s." % person.contact.number
		_label(details, reach, 21)
		_label(details, person.contact.instructions, 20, MUTED_INK)
		for inquiry in session.cases_of_contact(character_id):
			var button := _request_line(session, person, inquiry)
			if button and first == null:
				first = button
		body.add_child(HSeparator.new())
	var placed := _show_extras()
	_focus_default(first if first else placed)


## The calls that can be placed, and the telephone pad (Build 019). Returns the first
## call button, if any.
func _show_extras() -> Button:
	_call_buttons.clear()
	if not extras.is_valid():
		return null
	var data: Dictionary = extras.call()
	var first: Button = null
	var placeable: Array = data.get("calls", [])
	if not placeable.is_empty():
		_label(body, "Place a call", 22, Color(0.2, 0.3, 0.24))
		for entry: Dictionary in placeable:
			var button := _button(body, str(entry["label"]), "%s. %s" % [entry["label"], entry.get("detail", "")], 0)
			button.size_flags_horizontal = Control.SIZE_FILL
			button.pressed.connect(call_requested.emit.bind(StringName(entry["id"])))
			_call_buttons[StringName(entry["id"])] = button
			if not str(entry.get("detail", "")).is_empty():
				_label(body, str(entry["detail"]), 19, MUTED_INK)
			if first == null:
				first = button
		body.add_child(HSeparator.new())
	var notes: PackedStringArray = data.get("notes", PackedStringArray())
	if not notes.is_empty():
		_label(body, "Telephone pad", 22, Color(0.2, 0.3, 0.24))
		for note in notes:
			_label(body, "• " + note, 20, Color(0.3, 0.3, 0.36))
	return first


func call_button(call_id: StringName) -> Button:
	return _call_buttons.get(call_id) if is_open() else null


func request_button(case_id: StringName) -> Button:
	return _request_buttons.get(case_id) if is_open() else null


## The portrait shown beside a contact, while the directory is open.
func portrait_for(character_id: StringName) -> CharacterPortrait:
	return _portraits.get(character_id) if is_open() else null


func confirmation_text() -> String:
	return _confirmation.text if is_open() and _confirmation else ""


## One inquiry's line: a request button while its visitor is away, otherwise where
## they are. Returns the button, if any.
func _request_line(session: GameSession, person: CharacterData, inquiry: CaseData) -> Button:
	if not session.is_received(inquiry.id):
		return _first_consultation_line(session, person, inquiry)
	var about := "“%s”" % inquiry.title
	if session.is_resolved(inquiry.id):
		_label(body, "%s: resolved." % about, 19, MUTED_INK)
		return null
	if session.can_request_return(inquiry.id):
		var button := _button(body, "Ask %s to come back about %s" % [person.name, about],
			"Ask %s to come back to the office about %s" % [person.name, inquiry.title], 0)
		# Overrun text gives the button no width of its own: it takes the row's.
		button.size_flags_horizontal = Control.SIZE_FILL
		button.pressed.connect(return_requested.emit.bind(inquiry.id))
		_request_buttons[inquiry.id] = button
		return button
	var status := ""
	match session.visit_stage(inquiry.id):
		ProgressState.VISIT_ARRIVING:
			status = "%s: expected at the office." % about
		ProgressState.VISIT_AT_DOOR:
			status = "%s: waiting at the office door." % about
		ProgressState.VISIT_SEATED:
			status = "%s: seated across the desk." % about
	if not status.is_empty():
		_label(body, status, 20, Color(0.12, 0.3, 0.18))
	return null


## A question not yet heard: the visitor was asked to come another time.
func _first_consultation_line(session: GameSession, person: CharacterData, inquiry: CaseData) -> Button:
	var about := "“%s”" % inquiry.title
	_label(body, "%s: not yet taken on. You asked %s to come another time." % [about, person.name], 20, MUTED_INK)
	if session.can_request_initial_consultation(inquiry.id):
		var button := _button(body, "Ask %s to come and tell you about it" % person.name,
			"Ask %s to come to the office for a first consultation about %s" % [person.name, inquiry.title], 0)
		button.size_flags_horizontal = Control.SIZE_FILL
		button.pressed.connect(return_requested.emit.bind(inquiry.id))
		_request_buttons[inquiry.id] = button
		return button
	var status := ""
	match session.visit_stage(inquiry.id):
		ProgressState.VISIT_ARRIVING:
			status = "%s: expected at the office for a first consultation." % about
		ProgressState.VISIT_AT_DOOR:
			status = "%s: waiting at the office door." % about
		ProgressState.VISIT_SEATED:
			status = "%s: seated across the desk." % about
	if not status.is_empty():
		_label(body, status, 20, Color(0.12, 0.3, 0.18))
	return null
