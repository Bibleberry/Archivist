class_name BookPage
extends RefCounted
## One addressable page of a readable book. Its ID is its identity; page_number only orders it.

var id: StringName
var page_number: int
var heading: String
var body: String
var linked_scripture: PackedStringArray
