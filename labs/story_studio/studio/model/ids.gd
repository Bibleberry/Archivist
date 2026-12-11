class_name StudioIds
extends RefCounted
## Stable identifier helpers. The rule is the game's (schema §1): lowercase snake_case,
## prefixed by the record type, never a display name, index or path.

static var _snake := RegEx.create_from_string("^[a-z0-9]+(_[a-z0-9]+)*$")
static var _non_word := RegEx.create_from_string("[^a-z0-9]+")


static func is_snake_case(value: Variant) -> bool:
	return value is String and _snake.search(value) != null


## True when value is `prefix` + "_" + snake_case (ContentChecks.is_stable_id).
static func is_stable_id(value: Variant, prefix: String) -> bool:
	return value is String and (value as String).begins_with(prefix + "_") \
		and is_snake_case((value as String).trim_prefix(prefix + "_"))


## The prefix of a stable ID ("page" for "page_demo_x"), or "" when it has none.
static func prefix_of(value: String) -> String:
	var cut := value.find("_")
	return value.substr(0, cut) if cut > 0 else ""


## A snake_case fragment made from free text ("The Ferry's Log!" -> "the_ferrys_log").
static func slug(text: String, fallback := "untitled") -> String:
	var lowered := text.to_lower().replace("'", "").replace("’", "")
	var result := _non_word.sub(lowered, "_", true).strip_edges()
	while result.begins_with("_"):
		result = result.substr(1)
	while result.ends_with("_"):
		result = result.left(-1)
	if result.length() > 40:
		result = result.substr(0, 40)
		while result.ends_with("_"):
			result = result.left(-1)
	return result if not result.is_empty() else fallback


## `prefix_slug`, made unique against `taken` by a numeric suffix.
static func unique(prefix: String, text: String, taken: Callable) -> String:
	var base := "%s_%s" % [prefix, slug(text)]
	var candidate := base
	var n := 2
	while taken.call(candidate):
		candidate = "%s_%d" % [base, n]
		n += 1
	return candidate
