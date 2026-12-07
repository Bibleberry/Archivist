class_name BookPage
extends RefCounted
## One addressable page of a readable book. Its ID is its identity; page_number only orders it.

var id: StringName
var page_number: int
var heading: String
var body: String
var linked_scripture: PackedStringArray
## res:// path of the page's illustration (an imported texture), or "" for none. It is
## part of the page, not separate evidence: adding the page adds what it shows.
var illustration: String
## The printed caption under the illustration. May be empty.
var caption: String
