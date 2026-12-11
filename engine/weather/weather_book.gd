class_name WeatherBook
extends RefCounted
## Authored weather (Build 029, from the Build 027 laboratory): an ordered list of
## rules, each a weather and the shared availability predicate under which it holds.
## The weather at any moment is the first rule that holds (for the place the player
## is in), or clear when none does. There is no clock, no randomness and no forecast:
## weather follows the days, chapters, flags and places the author names, and it is
## independent of the phase of the day (the light is the phase's; the weather only
## changes the sky, rain and mist).
##
## Weather is presentation only. It is derived again from durable facts whenever it is
## needed, never saved, and nothing may depend on it: no predicate can name it, and it
## never hides, covers or delays anything the player can read or examine.

const KEYS: PackedStringArray = ["schema_version", "id", "rules", "provenance", "notes"]
const RULE_KEYS: PackedStringArray = ["id", "weather", "availability", "places"]


class Rule:
	extends RefCounted
	var id: StringName
	var weather: WeatherState
	## null = always.
	var availability: Availability
	## Empty = everywhere (the office and every place); otherwise only at these places.
	var places: Array[StringName] = []


var id: StringName
var source_path: String
var rules: Array[Rule] = []
var errors: PackedStringArray = []


func is_ok() -> bool:
	return errors.is_empty()


## The weather for these facts (StoryFacts carry the place). Clear when no rule holds.
func weather_for(facts: StoryFacts) -> WeatherState:
	for rule in rules:
		if not rule.places.is_empty() and not rule.places.has(facts.place):
			continue
		if rule.availability == null or rule.availability.holds_with(facts):
			return rule.weather.duplicate_state()
	return WeatherState.preset(&"clear")


## The rule that decides the weather for these facts, or null (clear by default).
func rule_for(facts: StoryFacts) -> Rule:
	for rule in rules:
		if (rule.places.is_empty() or rule.places.has(facts.place)) \
				and (rule.availability == null or rule.availability.holds_with(facts)):
			return rule
	return null


static func load_file(path: String) -> WeatherBook:
	var book := WeatherBook.new()
	book.source_path = path
	var data: Variant = ContentChecks.load_json_object(path, book.errors, "Weather")
	if data != null:
		var errors: PackedStringArray = []
		book._parse(data, errors)
		book.errors = ContentChecks.prefixed(path, errors)
	return book


static func parse_dictionary(data: Dictionary, source: String) -> WeatherBook:
	var book := WeatherBook.new()
	book.source_path = source
	var errors: PackedStringArray = []
	book._parse(data, errors)
	book.errors = ContentChecks.prefixed(source, errors)
	return book


func _parse(data: Dictionary, errors: PackedStringArray) -> void:
	ContentChecks.check_schema_version(data, errors)
	ContentChecks.check_known_keys(data, KEYS, "", errors)
	if ContentChecks.check_id(data.get("id"), "weather", "id", errors):
		id = StringName(data["id"])
	var raw: Variant = data.get("rules")
	if not raw is Array:
		errors.append("rules must be an array.")
		return
	var seen: Dictionary[StringName, bool] = {}
	for i in (raw as Array).size():
		var label := "rules[%d]" % i
		var item: Variant = raw[i]
		if not item is Dictionary:
			errors.append("%s must be an object." % label)
			continue
		var count := errors.size()
		ContentChecks.check_known_keys(item, RULE_KEYS, label + ".", errors)
		var rule := Rule.new()
		if ContentChecks.check_id(item.get("id"), "weather", label + ".id", errors):
			rule.id = StringName(item["id"])
			if seen.has(rule.id):
				errors.append("%s.id %s is used twice." % [label, rule.id])
			seen[rule.id] = true
		var weather: Variant = item.get("weather")
		if weather is String:
			rule.weather = WeatherState.preset(StringName(weather))
			if rule.weather == null:
				errors.append("%s.weather \"%s\" is not a named weather (%s)." % [label, weather, ", ".join(WeatherState.PRESET_ORDER)])
		elif weather is Dictionary:
			rule.weather = WeatherState.from_dict(weather, errors)
		else:
			errors.append("%s.weather must be a named weather or {condition, intensity, wind, still}." % label)
		if item.has("availability"):
			rule.availability = Availability.parse(item["availability"], label + ".availability", errors)
		var places: Variant = item.get("places", [])
		if not places is Array:
			errors.append("%s.places must be an array of place IDs." % label)
		else:
			for place: Variant in places:
				if ContentChecks.check_id(place, "loc", label + ".places entry", errors):
					rule.places.append(StringName(place))
		if errors.size() == count:
			rules.append(rule)
