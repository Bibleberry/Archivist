class_name StudioSchema
extends RefCounted
## What the studio knows about the game's content contracts, in one place.
##
## The ACCEPTED_* lists mirror the field lists of the accepted loaders on main
## (engine/case_loader.gd, event_loader.gd, character_loader.gd, book_loader.gd,
## interlude_loader.gd, availability.gd, effects.gd). They are a copy for the editor's
## benefit only: the game's own loaders, run by the bridge, are the authority, and the
## tests check that these lists still equal the loaders' constants where the loaders
## declare one. The character and book loaders do not refuse unknown top-level fields;
## their lists here are the fields those loaders read, and the studio writes no other.
##
## Build 029 integrated chapters, story occurrences (knock, telephone, sound,
## interlude), relative delays, calls and encounters into the game, so the studio now
## exports them through the game's own contracts (content/story, calls, encounters;
## see StudioExporter). PROVISIONAL_* fields are what the game still cannot run (a
## conversation at a place, player-action triggers): they are saved in the workspace
## and shown in the preview, never exported, and a record that uses one is reported
## as pending with its reason.

const FORMAT := "archivist_story_studio"
const FORMAT_VERSION := 1

# --- Record kinds -------------------------------------------------------------------

const KIND_CHAPTER := &"chapter"
const KIND_EVENT := &"event"
const KIND_CASE := &"case"
const KIND_CHARACTER := &"character"
const KIND_LETTER := &"letter"
const KIND_INTERLUDE := &"interlude"
const KIND_CONVERSATION := &"conversation"

## Display order of kinds in the outline.
const KINDS: Array[StringName] = [KIND_CHAPTER, KIND_EVENT, KIND_CASE, KIND_CONVERSATION,
	KIND_CHARACTER, KIND_LETTER, KIND_INTERLUDE]

## ID prefix of each kind. A letter is a game book (`book_`); a conversation is a
## provisional occurrence, named as Build 015 names its occurrences.
const PREFIX := {
	KIND_CHAPTER: "chapter", KIND_EVENT: "event", KIND_CASE: "case", KIND_CHARACTER: "char",
	KIND_LETTER: "book", KIND_INTERLUDE: "interlude", KIND_CONVERSATION: "occurrence",
}

const KIND_LABEL := {
	KIND_CHAPTER: "Chapter", KIND_EVENT: "Occurrence", KIND_CASE: "Inquiry", KIND_CHARACTER: "Character",
	KIND_LETTER: "Letter", KIND_INTERLUDE: "Interlude", KIND_CONVERSATION: "Call or encounter",
}

const KIND_PLURAL := {
	KIND_CHAPTER: "Chapters", KIND_EVENT: "Occurrences (game events)", KIND_CASE: "Inquiries",
	KIND_CHARACTER: "Cast", KIND_LETTER: "Correspondence", KIND_INTERLUDE: "Interludes",
	KIND_CONVERSATION: "Calls and encounters (provisional)",
}

## Kinds the game can load today (accepted main). The others are provisional.
const EXPORTABLE_KINDS: Array[StringName] = [
	KIND_CHAPTER, KIND_EVENT, KIND_CASE, KIND_CONVERSATION, KIND_CHARACTER, KIND_LETTER, KIND_INTERLUDE,
]

## How each integrated kind reaches the game (Build 029), for the inspector and reports.
const GAME_FORM := {
	KIND_CHAPTER: "a chapter of the game's story (content/story)",
	KIND_CONVERSATION: "a telephone call (calls/) rung by a story occurrence, or a conversation at the door (encounters/) after a knock",
}

# --- Accepted contracts (mirrors of the game's loaders) -----------------------------

## The one availability predicate (engine/availability.gd, Build 029).
const ACCEPTED_PREDICATE_KEYS: PackedStringArray = [
	"min_day", "required_resolved_cases", "required_flags", "phase",
	"max_day", "required_open_cases", "in_chapter", "chapter_reached", "min_days_in_chapter",
	"after_occurrence", "at_place",
]
const ACCEPTED_EFFECT_KEYS: PackedStringArray = ["unlock_items", "unlock_cases", "set_flags"]
const ACCEPTED_EVENT_KEYS: PackedStringArray = [
	"schema_version", "id", "availability", "effects", "arrival_notice", "deliveries", "provenance", "tags",
]
const ACCEPTED_CASE_KEYS: PackedStringArray = [
	"schema_version", "id", "title", "visitor_id", "delivery_method", "availability",
	"task_summary", "opening_dialogue", "doorway_dialogue", "waiting_dialogue", "validation", "hints",
	"on_success", "on_failure", "provenance", "tags",
]
const ACCEPTED_SOLUTION_KEYS: PackedStringArray = ["required_evidence", "location", "establish_connections"]
const ACCEPTED_SUCCESS_KEYS: PackedStringArray = ["dialogue", "unlock_items", "unlock_cases", "set_flags"]
const ACCEPTED_VALIDATION_TYPES: PackedStringArray = ["evidence_and_location", "identification"]
const ACCEPTED_CHARACTER_KEYS: PackedStringArray = [
	"schema_version", "id", "name", "role", "portraits", "bio", "provenance", "contact", "appearance",
]
const ACCEPTED_CONTACT_KEYS: PackedStringArray = ["via", "number", "instructions"]
const ACCEPTED_APPEARANCE_KEYS: PackedStringArray = [
	"skin", "hair", "coat", "collar", "hat", "hair_style", "headwear", "facial_hair", "spectacles", "build",
]
const ACCEPTED_BOOK_KEYS: PackedStringArray = [
	"schema_version", "id", "type", "title", "author", "year_published", "provenance", "storage",
	"drawer", "shelf_location", "cover_artwork", "unlocked_by_default", "tags", "pages", "edition",
]
const ACCEPTED_PAGE_KEYS: PackedStringArray = ["id", "page_number", "heading", "body", "illustration", "caption", "linked_scripture"]
const ACCEPTED_INTERLUDE_KEYS: PackedStringArray = [
	"schema_version", "id", "title", "allow_back", "allow_skip", "repeatable", "end", "beats",
	"provenance", "tags",
]
const ACCEPTED_BEAT_KEYS: PackedStringArray = [
	"id", "layout", "image", "text", "speaker", "caption", "transition", "fit", "focus", "tone",
]
const INTERLUDE_MAX_BEATS := 40
const INTERLUDE_MAX_TEXT := 2400
const INTERLUDE_MAX_LABEL := 80
const PHASES: PackedStringArray = ["day", "night"]

## Hair, headwear and other appearance choices the game draws (schema §6).
const APPEARANCE_CHOICES := {
	"hair_style": ["short", "bun", "none"],
	"headwear": ["none", "cloche", "flat_cap", "bowler"],
	"facial_hair": ["none", "moustache", "beard"],
	"build": ["slight", "medium", "broad"],
}

# --- Provisional authoring adapters --------------------------------------------------

## Condition fields the studio understands that the game cannot yet run as authored
## here. `at_place` is part of the game's predicate, but the game presents occurrences
## only in the office, and a conversation at a place belongs to that place's feature in
## the atlas (location files), which the studio does not edit. None is exported.
const PROVISIONAL_CONDITION_KEYS: PackedStringArray = ["at_place", "after_action"]

const PROVISIONAL_CONDITION_OWNER := {
	"at_place": "the game presents occurrences in the office only; a conversation at a place is authored on that place's feature in the atlas, which the studio does not edit",
	"after_action": "a player-action trigger (the game has no action triggers)",
}

## What the player may do that an `after_action` trigger can wait for. Each names the
## kind of thing it acts on, so references can be checked.
const ACTIONS := {
	"read_page": "page",
	"look_at_view": "view",
	"inspect_pin": "loc",
	"open_drawer": "drawer",
}

## How an occurrence is presented. `post` and `notice` are game events (a resource
## arrives in its storage; the arrival notice is shown at the next checkpoint). The
## others are story occurrences the office presents (Build 029): a knock at the door, the
## telephone, a sound with its caption, an illustrated interlude.
const PRESENTATIONS: PackedStringArray = ["post", "notice", "knock", "telephone", "sound", "interlude"]
const ACCEPTED_PRESENTATIONS: PackedStringArray = ["post", "notice", "knock", "telephone", "sound", "interlude"]
const STORY_PRESENTATIONS: PackedStringArray = ["knock", "telephone", "sound", "interlude"]
## Presentations the game does not have (none since Build 029); kept for the inspector.
const PRESENTATION_OWNER := {}
## What the office does with each story presentation.
const PRESENTATION_IN_GAME := {
	"knock": "the door knocks and a banner captions it",
	"telephone": "the telephone rings (with a call, when a conversation provides one)",
	"sound": "a sound plays and its caption is shown",
	"interlude": "the illustrated interlude plays in the office",
}

const CONVERSATION_MODES: PackedStringArray = ["telephone", "encounter"]


static func prefix_of(kind: StringName) -> String:
	return PREFIX.get(kind, "")


static func is_exportable_kind(kind: StringName) -> bool:
	return EXPORTABLE_KINDS.has(kind)


## Provisional fields used in a condition dictionary, in a stable order.
static func provisional_keys_in(condition: Variant) -> PackedStringArray:
	var found: PackedStringArray = []
	if condition is Dictionary:
		for key in PROVISIONAL_CONDITION_KEYS:
			if (condition as Dictionary).has(key):
				found.append(key)
	return found
