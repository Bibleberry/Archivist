class_name CharacterData
extends RefCounted
## A validated visitor or correspondent (docs/schema.md §6). Identity is independent
## of how their inquiries arrive.
##
## How a person looks is authored once, in `appearance`, and every view draws them
## from it (FigurePainter): the portrait (doorway, chooser, telephone directory,
## notebook), the profile that passes the office window, and the figure seated across
## the desk. Scenes never author a person's look themselves.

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
## How this person is drawn. Never null: a character without an authored appearance
## gets the neutral placeholder (Appearance.placeholder()).
var appearance: Appearance = Appearance.placeholder()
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


## The single authored description of how a person looks, from which the placeholder
## art draws every representation. Colours are Color values; the shape choices are
## from the constants below. `authored` is false for the neutral placeholder used
## when a character has no `appearance`: views then also show the initials, so
## two placeholder people can still be told apart.
class Appearance:
	extends RefCounted
	const HAIR_STYLES: PackedStringArray = ["short", "bun", "none"]
	const HEADWEAR: PackedStringArray = ["none", "cloche", "flat_cap", "bowler"]
	const FACIAL_HAIR: PackedStringArray = ["none", "moustache", "beard"]
	const BUILDS: PackedStringArray = ["slight", "medium", "broad"]

	var authored := true
	var skin := Color("#e0bc98")
	var hair := Color("#5a4636")
	var coat := Color("#4f5560")
	## Shirt or blouse at the neck.
	var collar := Color("#eee6d4")
	## The hat's colour (ignored without headwear).
	var hat := Color("#3a3a3a")
	var hair_style := "short"
	var headwear := "none"
	var facial_hair := "none"
	var spectacles := false
	var build := "medium"

	## The neutral figure for a character with no authored appearance.
	static func placeholder() -> Appearance:
		var neutral := Appearance.new()
		neutral.authored = false
		neutral.skin = Color("#d6c2ae")
		neutral.hair = Color("#6e6a66")
		neutral.coat = Color("#5d5f63")
		neutral.collar = Color("#d9d5cc")
		return neutral

	## Shoulder half-width relative to the head (used by every drawing).
	func shoulder_scale() -> float:
		return {"slight": 1.7, "medium": 1.95, "broad": 2.3}.get(build, 1.95)


## The named portrait's texture path, or "" when it is placeholder art.
func portrait(mood := "neutral") -> String:
	return portraits.get(mood, "")


## Initials for a placeholder portrait ("Edith Carrow" -> "EC").
func initials() -> String:
	var letters := ""
	for word in name.split(" ", false):
		letters += word.left(1).to_upper()
	return letters.left(3)
