class_name BookData
extends RefCounted
## A validated, read-only book parsed from authored JSON (see docs/schema.md §3).
## Pages are held in display order (ascending page_number).

var id: StringName
var type: String
var title: String
var author: String
## Where the book is kept at the start of a session: "desk", or a shelf location ID.
var shelf_location: String
## Accessible from the start (schema §8). Otherwise it becomes available only
## through an effect such as a resolved inquiry's `unlock_items`. Absent means false.
var unlocked_by_default := false
var source_path: String
var pages: Array[BookPage] = []


func page_count() -> int:
	return pages.size()


## Returns the display index of the page with the given stable ID, or -1 if absent.
func index_of_page(page_id: StringName) -> int:
	for i in pages.size():
		if pages[i].id == page_id:
			return i
	return -1
