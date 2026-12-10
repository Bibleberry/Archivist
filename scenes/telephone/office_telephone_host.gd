class_name OfficeTelephoneHost
extends TelephoneHost
## The office as the telephone's host (Build 019 prototype): answers from the office's
## one GameSession, and arranges visits through the same rule as the directory's
## requests (GameSession.request_visit), so an appointment made in conversation is
## exactly an ordinary appointment: the visitor arrives like anyone else (Build 006),
## in the morning when it is night (Build 013).

var office: HistorianOffice


func _init(the_office: HistorianOffice) -> void:
	office = the_office


func is_night() -> bool:
	return office.session != null and office.session.is_night()


func is_presentation_blocked() -> bool:
	return office.is_call_presentation_blocked()


func knows_contact(character_id: StringName) -> bool:
	return office.session != null and office.session.knows_contact(character_id)


func character_name(character_id: StringName) -> String:
	var person := office.session.content.character(character_id) if office.session else null
	return person.name if person else String(character_id)


func request_visit(case_id: StringName) -> String:
	var session := office.session
	var inquiry := session.content.inquiry(case_id) if session else null
	if inquiry == null:
		return ""
	var visitor := session.content.character(inquiry.visitor_id)
	var who := visitor.name if visitor else "The visitor"
	match session.request_visit(case_id):
		GameSession.ReturnRequest.REQUESTED:
			return "Appointment: %s will come to the office%s about “%s”." % [who, " in the morning" if session.is_night() else "", inquiry.title]
		GameSession.ReturnRequest.ALREADY_EXPECTED:
			return "%s is already coming to the office about “%s”." % [who, inquiry.title]
		GameSession.ReturnRequest.NOT_OPEN, GameSession.ReturnRequest.NOT_DEFERRED:
			return "No visit was arranged: “%s” is not an open inquiry." % inquiry.title
		GameSession.ReturnRequest.NO_CONTACT:
			return "No visit was arranged: you have no way to reach %s." % who
	return ""
