class_name TravelSheet
extends OfficeSheet
## The provisional travel list (Build 016): where the player can go from here now, one
## row per open destination with its one-line summary and a "Go" button. It decides
## nothing about how production travel is presented (a map, a timetable, a conversation
## with a driver...), and nothing here costs time. Places that are not open yet are not
## listed at all, so the list never hints at what is to come. Closing it stays put.

signal travel_requested(location_id: StringName)
## Build 029: the town plan (finding places heard of; going to places on the plan).
signal plan_requested

var _go_buttons: Dictionary[StringName, Button] = {}


func show_destinations(session: GameSession) -> void:
	var atlas := session.content.atlas
	var here := session.location_id()
	_present("Where to?", "From the office." if here == AtlasLoader.HOME_ID else "From %s." % atlas.name_of(here))
	close_button().text = "Stay here" if session.is_away() else "Stay in the office"
	_go_buttons.clear()
	var first: Control = null
	if session.content.town != null and session.progress.town != null:
		var plan := _button(body, "Open the town plan", "Open the town plan: find places you have heard of", 260.0)
		plan.name = "TownPlan"
		plan.pressed.connect(plan_requested.emit)
		_go_buttons[&"plan"] = plan
		first = plan
	var destinations := session.travel_destinations()
	if destinations.is_empty():
		_label(body, "There is nowhere else to go just now.", 22, MUTED_INK)
	for to in destinations:
		var row := _row()
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(words)
		var place := atlas.location(to)
		var heading := "Back to the office" if to == AtlasLoader.HOME_ID else atlas.name_of(to)
		_label(words, heading, 24)
		var summary := "Your desk, as you left it." if to == AtlasLoader.HOME_ID else place.summary
		if not summary.is_empty():
			var line := _label(words, summary, 18, MUTED_INK)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var problem := session.travel_problem(to)
		if problem != "":
			_label(row, problem, 18, MUTED_INK)
			continue
		var go := _button(row, "Go", "Go to %s" % heading, 140.0)
		go.name = "Go_%s" % to
		go.pressed.connect(travel_requested.emit.bind(to))
		_go_buttons[to] = go
		if first == null:
			first = go
	_focus_default(first)


func go_button(location_id: StringName) -> Button:
	return _go_buttons.get(location_id) if is_open() else null


func listed() -> Array[StringName]:
	var ids: Array[StringName] = []
	ids.assign(_go_buttons.keys())
	ids.erase(&"plan")
	return ids


func plan_button() -> Button:
	return _go_buttons.get(&"plan") if is_open() else null
