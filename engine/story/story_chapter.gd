class_name StoryChapter
extends RefCounted
## An authored chapter (docs/story_workshop.md §2): a neutral label and explicit
## entrance and exit conditions. A chapter groups days and arcs; it owns no
## inquiries, evidence or characters, so nothing is reset or closed when it ends.
## Read-only after loading.

var id: StringName
## Shown to the player only once the chapter has been entered.
var label: String
var entrance: StoryCondition
## null for the final chapter: it never ends.
var exit: StoryCondition
## Applied once, when the chapter is entered (the shared effect vocabulary, schema §8).
var on_enter: Effects
var index := 0
