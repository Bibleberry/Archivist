class_name CharacterData
extends RefCounted
## A validated visitor or correspondent (docs/schema.md §6). Identity is independent
## of how their inquiries arrive.

var id: StringName
var name: String
var role: String
var bio: String
## Portrait name ("neutral", "pleased", ...) -> res://assets/ Texture2D path. A
## portrait authored as null is placeholder art and is absent here.
var portraits: Dictionary[String, String] = {}
## How the office can reach this person (null if no means is authored). Learned by
## the player when the person leaves it at an initial consultation.
var contact: Contact
var source_path: String


## A means of reaching a person: not necessarily their own telephone. Fictional,
## authored text: `via` names the place or person reached (a school house, a
## neighbour, a departmental office), `number` the fictional exchange and number to
## ask the operator for (may be empty), and `instructions` how word is passed on.
class Contact:
	extends RefCounted
	var via: String
	var number: String
	var instructions: String


## The named portrait's texture path, or "" when it is placeholder art.
func portrait(mood := "neutral") -> String:
	return portraits.get(mood, "")


## Initials for a placeholder portrait ("Edith Carrow" -> "EC").
func initials() -> String:
	var letters := ""
	for word in name.split(" ", false):
		letters += word.left(1).to_upper()
	return letters.left(3)
