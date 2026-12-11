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

signal return_requested(case_id: StringName)
signal outgoing_call_requested(call_id: StringName)

const EMPTY_TEXT := "No one has left word of how to reach them yet. Visitors leave their details when you take on their inquiries, or when you ask them to come another time."
const ACTIVE_HEADING := "Open inquiries"
const OTHERS_HEADING := "Other contacts"

var _request_buttons: Dictionary[StringName, Button] = {}
var _outgoing_buttons: Dictionary[StringName, Button] = {}
var _portraits: Dictionary[StringName, CharacterPortrait] = {}
var _confirmation: Label


func show_directory(session: GameSession, confirmation := "", telephone_host: TelephoneHost = null) -> void:
	_present("Telephone", "Ask someone who left word to come to the office.")
	_request_buttons.clear()
	_outgoing_buttons.clear()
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
	# Build 029: with the library's own calls, the session says which calls can be made.
	var world_calls := not session.content.calls.is_empty()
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
		if world_calls:
			for out_call in _world_calls_for(session, character_id):
				var label := ("Ring back: %s" if out_call.direction == TelephoneCallData.DIRECTION_INCOMING else "Telephone conversation: %s") % out_call.title
				var world_btn := _button(body, label, "Place a telephone call: %s" % out_call.title, 0)
				world_btn.size_flags_horizontal = Control.SIZE_FILL
				world_btn.pressed.connect(outgoing_call_requested.emit.bind(out_call.id))
				_outgoing_buttons[out_call.id] = world_btn
				if first == null:
					first = world_btn
		elif telephone_host != null:
			for out_call in telephone_host.outgoing_calls_for(character_id):
				var out_btn := _button(body, "Telephone conversation: %s" % out_call.title,
					"Place an outgoing telephone call: %s" % out_call.title, 0)
				out_btn.size_flags_horizontal = Control.SIZE_FILL
				out_btn.pressed.connect(outgoing_call_requested.emit.bind(out_call.id))
				_outgoing_buttons[out_call.id] = out_btn
				if first == null:
					first = out_btn
		body.add_child(HSeparator.new())
	if world_calls:
		# Build 029: calls to people known otherwise (met, or who telephoned) and calls
		# to ring back, for people not in the contact list.
		var others: Array[TelephoneCallData] = []
		for out_call in session.outgoing_calls():
			if not contacts.has(out_call.character_id) or session.content.character(out_call.character_id) == null \
					or session.content.character(out_call.character_id).contact == null:
				others.append(out_call)
		if not others.is_empty():
			_label(body, "Other calls", 22, Color(0.2, 0.3, 0.24))
		for out_call in others:
			var person := session.content.character(out_call.character_id)
			var label := ("Ring back %s" if out_call.direction == TelephoneCallData.DIRECTION_INCOMING else "Telephone %s") % (person.name if person else out_call.title)
			var other_btn := _button(body, label, "Place a telephone call: %s" % out_call.title, 0)
			other_btn.size_flags_horizontal = Control.SIZE_FILL
			other_btn.pressed.connect(outgoing_call_requested.emit.bind(out_call.id))
			_outgoing_buttons[out_call.id] = other_btn
			if first == null:
				first = other_btn
	_focus_default(first)


static func _world_calls_for(session: GameSession, character_id: StringName) -> Array[TelephoneCallData]:
	var out: Array[TelephoneCallData] = []
	for out_call in session.outgoing_calls():
		if out_call.character_id == character_id:
			out.append(out_call)
	return out


func request_button(case_id: StringName) -> Button:
	return _request_buttons.get(case_id) if is_open() else null


func outgoing_button(call_id: StringName) -> Button:
	return _outgoing_buttons.get(call_id) if is_open() else null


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
