class_name TelephoneHost
extends RefCounted
## What the telephone needs from the game around it (Build 019 prototype). The line
## asks; the host answers from the one authoritative GameSession and carries out the
## effects that belong to the game (arranging a visit). This base answers as an empty
## world (daytime, nothing blocked, nobody known); OfficeTelephoneHost answers for the
## office, and tests use their own.


## Whether it is night (Build 013 owns the phase; the line only reads it).
func is_night() -> bool:
	return false


## Whether a ringing call must wait (a consultation, the doorway, a notice...). A held
## call rings as soon as this is false. See docs/telephone.md for the policy.
func is_presentation_blocked() -> bool:
	return false


## Whether the player has this character's contact details.
func knows_contact(_character_id: StringName) -> bool:
	return false


## A character's name, for a party who is a library character.
func character_name(character_id: StringName) -> String:
	return String(character_id)


## A call arranged a visit about this inquiry. Returns a short line for the player
## (e.g. "Miss Carrow will come in the morning."), or "" to say nothing.
func request_visit(_case_id: StringName) -> String:
	return ""
