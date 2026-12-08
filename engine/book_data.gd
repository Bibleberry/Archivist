class_name BookData
extends RefCounted
## A validated, read-only readable resource parsed from authored JSON (see
## docs/schema.md §3): a book, journal or letter. Pages are held in display order
## (ascending page_number). Books and correspondence share this reading and evidence
## structure; `storage` says where each is kept in the office.
##
## A `scripture_volume` (the office Bible) has no pages of its own: it points at a
## Scripture dataset (`scripture`, the edition's ScriptureCorpus), so the text is
## stored once and the volume on the shelf is only where it is read. Its evidence
## is canonical passage references rather than page IDs.

const STORAGE_BOOKSHELF := "bookshelf"
const STORAGE_CORRESPONDENCE := "correspondence"
## `shelf_location` value for a resource that starts the game on the desk.
const START_ON_DESK := "desk"
const TYPE_SCRIPTURE_VOLUME := "scripture_volume"

var id: StringName
var type: String
var title: String
var author: String
## The resource's home storage in the office (schema §3): STORAGE_BOOKSHELF,
## STORAGE_CORRESPONDENCE or DeskData.STORAGE (a desk drawer, named by `drawer`). It is
## where the resource is kept whenever it is not on the desk, and where it is
## delivered when it arrives later (a drawer's contents are found there instead).
var storage: String = STORAGE_BOOKSHELF
## The desk drawer it is kept in (DeskData), or &"" when it is kept elsewhere.
var drawer: StringName = &""
## Where on its storage the resource is kept (a shelf section ID), or "desk" for a
## resource that starts the game lying on the desk. May be empty.
var shelf_location: String
## Accessible from the start (schema §8). Otherwise it becomes available only
## through an effect such as a resolved inquiry's `unlock_items`. Absent means false.
var unlocked_by_default := false
var source_path: String
var pages: Array[BookPage] = []
## For a scripture volume: the res:// path of its edition's dataset, and the dataset.
var edition_path: String
var scripture: ScriptureCorpus


func is_scripture() -> bool:
	return type == TYPE_SCRIPTURE_VOLUME and scripture != null


func is_correspondence() -> bool:
	return storage == STORAGE_CORRESPONDENCE


## True for a resource that lies on the desk when a new game starts.
func starts_on_desk() -> bool:
	return unlocked_by_default and shelf_location == START_ON_DESK


func page_count() -> int:
	return pages.size()


## Returns the display index of the page with the given stable ID, or -1 if absent.
func index_of_page(page_id: StringName) -> int:
	for i in pages.size():
		if pages[i].id == page_id:
			return i
	return -1
