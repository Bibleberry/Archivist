class_name WritingCaseView
extends OfficeSheet
## Build 029: the writing case beside the correspondence tray. The player writes to
## people and institutions they know of (CorrespondenceBook recipients whose authored
## condition holds), choosing what to ask (requests). A letter is drafted, then sent;
## its reply comes some mornings later into the drop box, sealed until opened. Nothing
## here says when a reply will come or what it holds. Presentation only: the session
## decides (GameSession.draft_letter / send_letter / discard_letter).

signal draft_requested(request_id: StringName)
signal send_requested(request_id: StringName)
signal discard_requested(request_id: StringName)

var _buttons: Dictionary[String, Button] = {}


func show_case(session: GameSession, confirmation := "") -> void:
	_present("Writing case", "Write to someone you know of. Replies come by post, in their own time.")
	close_button().text = "Close the writing case"
	_buttons.clear()
	if not confirmation.is_empty():
		var note := _label(body, confirmation, 20, Color(0.12, 0.3, 0.18))
		note.name = "Confirmation"
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var first: Control = null
	var recipients := session.known_recipients()
	if recipients.is_empty():
		_label(body, "There is nobody you know of to write to yet.", 22, MUTED_INK)
	for recipient in recipients:
		_label(body, recipient.name, 25)
		var address := _label(body, recipient.address, 18, MUTED_INK)
		address.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var letters := session.letters_for(recipient.id)
		if letters.is_empty():
			_label(body, "Nothing to ask just now.", 19, MUTED_INK)
		for request in letters:
			var row := _row()
			var words := VBoxContainer.new()
			words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(words)
			_label(words, request.intention, 21)
			var summary := _label(words, request.summary, 17, MUTED_INK)
			summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var status := session.letter_status(request.id)
			match status:
				CorrespondenceState.DRAFTED:
					var send := _button(row, "Send", "Send the %s: %s" % [request.medium, request.intention], 120.0)
					send.name = "Send_%s" % request.id
					send.pressed.connect(send_requested.emit.bind(request.id))
					_buttons["send:%s" % request.id] = send
					var discard := _button(row, "Put aside", "Put aside the draft: %s" % request.intention, 130.0)
					discard.name = "Discard_%s" % request.id
					discard.pressed.connect(discard_requested.emit.bind(request.id))
					_buttons["discard:%s" % request.id] = discard
					if first == null:
						first = send
				CorrespondenceState.SENT:
					_label(row, "Sent. Awaiting a reply.", 18, MUTED_INK)
				CorrespondenceState.DELIVERED:
					_label(row, "The reply is in the drop box.", 18, MUTED_INK)
				CorrespondenceState.OPENED:
					_label(row, "Answered.", 18, MUTED_INK)
				_:
					var problem := session.letter_problem(request.id)
					if problem != "":
						_label(row, problem, 18, MUTED_INK)
						continue
					var draft := _button(row, "Write", "Write a %s: %s" % [request.medium, request.intention], 120.0)
					draft.name = "Draft_%s" % request.id
					draft.pressed.connect(draft_requested.emit.bind(request.id))
					_buttons["draft:%s" % request.id] = draft
					if first == null:
						first = draft
		body.add_child(HSeparator.new())
	_focus_default(first)


## "draft", "send" or "discard" for a request, while the case is open.
func action_button(action: String, request_id: StringName) -> Button:
	return _buttons.get("%s:%s" % [action, request_id]) if is_open() else null
