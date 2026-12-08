class_name ArtifactData
extends RefCounted
## A validated, read-only visual resource (docs/schema.md §4): a flat visual document
## (a photograph, an illustration) or a physical specimen (an object), presented
## through one or more authored views. Like a book it is available or not, lies on the
## desk or in its home storage, and is examined freely, with or without an inquiry.
##
## Everything shown to the player is neutral: the title, the description, where it came
## from, the face labels and any transcribed writing. What an object *is* (its
## identification) is never a field the game displays; it is established by the
## player's own comparison and, for an inquiry, by the case's authored solutions.

const TYPE_PHOTOGRAPH := "photograph"
const TYPE_ILLUSTRATION := "illustration"
const TYPE_OBJECT := "object"
const TYPES: PackedStringArray = [TYPE_PHOTOGRAPH, TYPE_ILLUSTRATION, TYPE_OBJECT]
## The specimen cabinet (on the right wall since Build 011): where artifacts are kept and delivered.
const STORAGE_CABINET := "specimen_cabinet"

var id: StringName
var type: String
## Neutral, player-facing name ("Wooden token", "Mounted photograph").
var title: String
## Neutral, player-facing description of what is plainly visible. May be empty.
var description: String
## Player-facing account of where it came from ("Sent to the office by post"). May be empty.
var origin: String
## STORAGE_CABINET, or DeskData.STORAGE for one kept in a desk drawer (`drawer`).
var storage: String = STORAGE_CABINET
## The desk drawer it is kept in (DeskData), or &"" when it is kept in the cabinet.
var drawer: StringName = &""
var unlocked_by_default := false
var views: Array[ArtifactView] = []
var source_path: String


## A flat document (photograph, illustration) rather than a dimensional object.
func is_flat() -> bool:
	return type != TYPE_OBJECT


func view(view_id: StringName) -> ArtifactView:
	for candidate in views:
		if candidate.id == view_id:
			return candidate
	return null


func index_of_view(view_id: StringName) -> int:
	for i in views.size():
		if views[i].id == view_id:
			return i
	return -1


## The small image that stands for the whole artifact: the first view's thumbnail,
## else its artwork, else "" (placeholder).
func cover_image() -> String:
	if views.is_empty():
		return ""
	return views[0].thumbnail if not views[0].thumbnail.is_empty() else views[0].artwork
