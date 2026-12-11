extends SceneTree
## Checks for the card catalogue laboratory. From the repository root:
##
##   godot --headless --path labs/card_catalogue --script res://tests/run_tests.gd
##
## Exit code 0 when every check passes. Covers filing rules, deterministic indexing,
## the metadata layer and its validation, the access gates (unopened parcels, unfound
## and locked drawers, resources not yet available), newly accessible resources,
## search and empty results, the catalogue-to-room-and-back flow, accessibility labels
## and touch target sizes, the narrow landscape layout, pointer, touch and keyboard
## input pushed through the viewport, and that browsing changes no state.

const APP := "res://catalogue.tscn"
const HIDDEN_IDS: Array[StringName] = [&"bk_parcel_atlas", &"bk_parcel_gems", &"bk_later_bridges",
	&"dr_left_ledger", &"dr_left_letters", &"dr_locked_diary", &"bk_hidden_shelfmark"]

var _checks := 0
var _failures: PackedStringArray = []


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, what: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(what)
		printerr("FAIL: " + what)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 800)
	await process_frame
	var user_before := _list_user()
	_test_filing()
	_test_content()
	_test_validation()
	_test_determinism()
	_test_metadata()
	_test_hidden()
	_test_search()
	_test_newly_accessible()
	await _test_flow()
	await _test_no_mutation()
	await _test_accessibility()
	await _test_input()
	await _test_narrow()
	check(_list_user() == user_before, "the laboratory writes nothing to user://")
	check(FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../.gdignore")),
		"labs/.gdignore keeps the game project from importing the laboratory")
	print("%d checks, %d failed" % [_checks, _failures.size()])
	quit(1 if not _failures.is_empty() else 0)


func _load() -> Array:
	var c := Collection.load_files("res://content/collection.json", "res://content/catalogue.json")
	var s := AccessState.load_file("res://content/state_demo.json")
	return [c, s]


func _titles(index: CatalogueIndex, file: StringName) -> PackedStringArray:
	var out: PackedStringArray = []
	for card in index.cards(file):
		out.append("%s|%s" % [card.heading, card.resource_id])
	return out


# --- Filing ----------------------------------------------------------------------

func _test_filing() -> void:
	check(Filing.key("The Shepherds' Year") == "shepherds year", "leading article and apostrophe")
	check(Filing.key("O'Hara on Ancient Correspondence").begins_with("ohara "), "O'Hara files as ohara")
	check(Filing.key("Éels, Nets and the River Trade").begins_with("eels nets"), "accents fold")
	check(Filing.key("Wells & Cisterns") == "wells and cisterns", "& reads as and")
	check(Filing.key("“Gates Found”") == "gates found", "curly quotes dropped")
	check(Filing.key("An Atlas") == "atlas" and Filing.key("A Grammar") == "grammar", "a / an")
	check(Filing.key("A") == "a", "a lone article is kept")
	check(Filing.key("Survey, 1903–1905") == "survey 1903 1905", "dashes break words")
	check(Filing.guide(Filing.key("1001 Numerals")) == Filing.DIGITS_GUIDE, "numerals file under 0–9")
	check(Filing.guide("") == "", "empty key has no guide")
	check(Filing.all_guides().size() == 27 and Filing.all_guides()[0] == Filing.DIGITS_GUIDE, "27 guides, numerals first")
	check(Filing.matches("epig adv", "Epigraphy, Advanced"), "prefix match on every word")
	check(not Filing.matches("graphy", "Epigraphy"), "only word beginnings match")
	check(not Filing.matches("  ,, ", "anything"), "a query of punctuation matches nothing")


# --- Content and validation -------------------------------------------------------

func _test_content() -> void:
	var l := _load()
	var c: Collection = l[0]
	var s: AccessState = l[1]
	check(c.errors.is_empty(), "demo collection and catalogue layer load cleanly: %s" % "; ".join(c.errors))
	check(s.errors.is_empty(), "demo state loads")
	check(c.records.size() >= 50, "a substantial collection (%d records)" % c.records.size())
	var index := CatalogueIndex.build(c, s)
	check(index.cards(CatalogueIndex.TITLE).size() >= 45, "many title cards")
	check(index.guides(CatalogueIndex.TITLE).size() >= 15, "titles spread over many guides")


func _test_validation() -> void:
	var base := {"id": "x", "shelves": {"s1": "Shelf"}, "drawers": {"d1": "Drawer"}, "resources": [
		{"id": "a", "type": "reference_book", "title": "Alpha", "storage": "bookshelf", "shelf": "s1"},
		{"id": "a", "type": "reference_book", "title": "Dup", "storage": "bookshelf", "shelf": "s1"},
		{"id": "b", "type": "reference_book", "title": "!!", "storage": "bookshelf", "shelf": "s1"},
		{"id": "c", "type": "reference_book", "title": "C", "storage": "bookshelf", "shelf": "nope"},
		{"id": "d", "type": "letter", "title": "D", "storage": "desk_drawer"},
		{"id": "e", "type": "spaceship", "title": "E", "storage": "bookshelf", "shelf": "s1", "colour": "red"},
		{"id": "f", "type": "letter", "title": "F", "storage": "correspondence", "shelf": "s1"},
	]}
	var c := Collection.from_data(base, {"entries": {"a": {"subjects": ["X", "x", ""], "alt_titles": ["Alpha"], "mood": 1}, "zz": {}}})
	var joined := "\n".join(c.errors)
	check(joined.contains("resource a: duplicate id"), "duplicate id reported")
	check(joined.contains("resource b: a title"), "title without letters reported")
	check(joined.contains("resource c: a bookshelf resource needs a known shelf"), "unknown shelf reported")
	check(joined.contains("resource d: a drawer resource needs a known drawer"), "missing drawer reported")
	check(joined.contains("unknown type spaceship") and joined.contains("unknown field colour"), "unknown type and field")
	check(joined.contains("resource f: only bookshelf"), "shelf on correspondence refused")
	check(joined.contains("catalogue entry zz: no such resource"), "layer entry for an unknown resource")
	check(joined.contains("unknown field mood"), "unknown layer field")
	check(joined.contains("empty heading") and joined.contains("files the same as the title"), "empty heading and redundant alternative title")
	check(c.records.size() == 1 and c.record(&"a").subjects.size() == 1, "invalid records are not loaded; subjects deduplicated by filing key")


func _test_determinism() -> void:
	var l := _load()
	var a := CatalogueIndex.build(l[0], l[1])
	var b := CatalogueIndex.build(l[0], l[1])
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/collection.json"))
	var layer: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/catalogue.json"))
	var reversed: Array = (raw["resources"] as Array).duplicate()
	reversed.reverse()
	raw["resources"] = reversed
	var c := CatalogueIndex.build(Collection.from_data(raw, layer), l[1])
	for f in CatalogueIndex.FILES:
		check(_titles(a, f) == _titles(b, f), "%s: identical on rebuild" % f)
		check(_titles(a, f) == _titles(c, f), "%s: independent of manifest order" % f)
		var keys: Array = []
		for card in a.cards(f):
			keys.append(card.sort_tuple())
		var sorted := keys.duplicate()
		sorted.sort()
		check(keys == sorted, "%s: cards in filing order" % f)


func _test_metadata() -> void:
	var l := _load()
	var c: Collection = l[0]
	var index := CatalogueIndex.build(c, l[1])
	var titles := index.cards(CatalogueIndex.TITLE)
	var refs := titles.filter(func(k: CatalogueIndex.Card) -> bool: return k.is_reference)
	check(refs.any(func(k: CatalogueIndex.Card) -> bool: return k.heading == "Weights and Measures" and k.resource_id == &"bk_weights"),
		"alternative title makes a see-card pointing at the same resource")
	var lamps := titles.filter(func(k: CatalogueIndex.Card) -> bool: return k.title.begins_with("Lamps of the Lowland"))
	check(lamps.size() == 2 and lamps[0].resource_id != lamps[1].resource_id, "two copies: two cards, two resources")
	check(index.card_text(&"bk_lamp_typology").contains("Copy 1") and index.card_text(&"bk_lamp_typology_2").contains("bay C"),
		"copies are told apart by copy note and home")
	check(index.card_text(&"bk_anon_travels").contains("Author not recorded"), "missing author shown honestly")
	check(index.unattributed_count >= 3, "unattributed works are counted (%d)" % index.unattributed_count)
	var authors := index.cards(CatalogueIndex.AUTHOR)
	check(not authors.any(func(k: CatalogueIndex.Card) -> bool: return k.resource_id == &"bk_anon_travels"), "no author card for an unattributed work")
	check(authors.filter(func(k: CatalogueIndex.Card) -> bool: return k.resource_id == &"bk_road_survey").size() == 2, "joint authors: a card each")
	var clip := titles.filter(func(k: CatalogueIndex.Card) -> bool: return k.resource_id == &"cl_gazette")
	check(clip.size() == 1 and clip[0].guide == "G", "filing title files the clipping under G, not under a quote mark")
	check(index.first_behind(CatalogueIndex.TITLE, Filing.DIGITS_GUIDE) >= 0, "numeral title behind 0–9")
	check(titles.filter(func(k: CatalogueIndex.Card) -> bool: return k.resource_id == &"bk_shepherds")[0].guide == "S", "article ignored for the guide")
	check(index.whereabouts(&"bk_epigraphy").begins_with("On your desk now") and index.whereabouts(&"bk_epigraphy").contains("bay A"),
		"desk status and the single home are both told")
	check(index.whereabouts(&"bk_coastal_grammar") == "Kept: Bookshelf, bay A (top)", "home only when at home")


func _all_text(index: CatalogueIndex) -> String:
	var t := ""
	for f in CatalogueIndex.FILES:
		for card in index.cards(f):
			t += card.heading + "|" + card.title + "|" + index.card_text(card.resource_id) + "\n"
	return t


func _test_hidden() -> void:
	var l := _load()
	var c: Collection = l[0]
	var s: AccessState = l[1]
	var index := CatalogueIndex.build(c, s)
	for rid in HIDDEN_IDS:
		var in_cards := false
		for f in CatalogueIndex.FILES:
			for card in index.cards(f):
				if card.resource_id == rid:
					in_cards = true
		check(not in_cards, "%s absent from every file" % rid)
		var words := c.record(rid).title
		check(not index.search(words).has(rid), "%s absent from search by its title" % rid)
		check(not index.is_known(rid), "%s not known" % rid)
	check(s.available.has(&"bk_parcel_atlas"), "the parcel's book is delivered (available) ...")
	check(s.in_unopened_parcel(&"bk_parcel_atlas"), "... but still in its unopened parcel")
	var text := _all_text(index)
	check(not text.contains("SECRET") and not text.contains("Locked Drawer") and not text.contains("Engraved Gems"),
		"hidden titles and alternative titles appear on no card")
	check(index.search("secret").is_empty() and index.search("drawer phrase").is_empty(), "locked drawer's metadata unsearchable")
	check(index.search("never catalogued").is_empty() and not text.contains("never catalogued"), "private text is never indexed")
	check(index.search("private commonplace").is_empty(), "unavailable resource unsearchable")


func _test_search() -> void:
	var l := _load()
	var index := CatalogueIndex.build(l[0], l[1])
	check(index.search("Halloran", CatalogueIndex.AUTHOR).size() == 3, "author search")
	check(index.search("Halloran", CatalogueIndex.TITLE).is_empty(), "field search keeps to its field")
	check(index.search("inscriptions").size() >= 3, "subject words found by all-field search")
	check(index.search("weights", CatalogueIndex.SUBJECT).has(&"ob_weight_disc"), "objects have subject cards")
	check(index.search("one thousand").has(&"bk_numbers"), "alternative titles are searched")
	check(index.search("ohara") == index.search("O’Hara") and not index.search("ohara").is_empty(), "punctuation-insensitive")
	check(index.search("eels").has(&"bk_eel"), "accent-insensitive")
	check(index.search("zzzz").is_empty() and index.search("").is_empty(), "no results and empty query")
	var r := index.search("pottery")
	check(r.has(&"bk_pottery_1") and r.has(&"bk_pottery_2"), "duplicate titles both found")
	var once := {}
	for rid in index.search("lamps"):
		check(not once.has(rid), "a resource is listed once in results")
		once[rid] = true


func _test_newly_accessible() -> void:
	var l := _load()
	var c: Collection = l[0]
	var s: AccessState = l[1]
	check(s.open_parcel("parcel_demo_1"), "parcel opens")
	check(not s.open_parcel("parcel_demo_1"), "an opened parcel does not open again")
	var index := CatalogueIndex.build(c, s)
	check(index.search("river crossings").has(&"bk_parcel_atlas"), "opened parcel's book is catalogued")
	check(index.search("quist", CatalogueIndex.AUTHOR).has(&"bk_parcel_atlas"), "... under its author")
	check(index.search("gems", CatalogueIndex.SUBJECT).has(&"bk_parcel_gems"), "... and its subjects")
	check(index.is_new(&"bk_parcel_atlas"), "shown as new (from the state's unread list, not the card)")
	check(not index.is_known(&"dr_left_ledger"), "drawer item still unknown")
	check(s.apply_step(0) and not s.apply_step(0), "drawer found once")
	index = CatalogueIndex.build(c, s)
	check(index.is_known(&"dr_left_ledger") and index.whereabouts(&"dr_left_ledger").contains("drawer"), "found drawer's contents catalogued with their home")
	check(not index.is_known(&"dr_locked_diary"), "the other, locked drawer stays private")
	check(s.apply_step(1), "a later arrival")
	index = CatalogueIndex.build(c, s)
	check(index.search("bridges").has(&"bk_later_bridges"), "later arrival catalogued when it arrives")


# --- The application ---------------------------------------------------------------

func _app() -> CatalogueApp:
	var app: CatalogueApp = (load(APP) as PackedScene).instantiate()
	root.add_child(app)
	await _frames(3)
	return app


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _free(app: Node) -> void:
	app.queue_free()
	await _frames(2)


func _select_resource(app: CatalogueApp, rid: StringName) -> void:
	for i in app.shown_count():
		app.select_card(i, false)
		if app.selected_resource() == rid:
			return


func _test_flow() -> void:
	var app := await _app()
	check(app.mode == CatalogueApp.MODE_ROOM and app.room == CatalogueApp.ROOM_DESK, "starts at the desk")
	app.go_to_room(CatalogueApp.ROOM_SHELF)
	app.open_catalogue()
	check(app.mode == CatalogueApp.MODE_CATALOGUE and app.origin_room == CatalogueApp.ROOM_SHELF, "opened from the bookshelf")
	app.set_file(CatalogueIndex.TITLE)
	app.jump_to_guide("E")
	_select_resource(app, &"bk_epigraphy")
	var where_sel := app.selected
	app.find_selected()
	await _frames(2)
	check(app.mode == CatalogueApp.MODE_ROOM and app.room == CatalogueApp.ROOM_DESK and app.room_target == &"bk_epigraphy",
		"a book already on the desk is found on the desk")
	check(not app.state.is_on_desk(&"bk_coastal_grammar"), "precondition: grammar is on its shelf")
	app.back_to_catalogue()
	await _frames(2)
	check(app.mode == CatalogueApp.MODE_CATALOGUE and app.selected == where_sel and app.file == CatalogueIndex.TITLE,
		"back to the catalogue at the same card")
	app.jump_to_guide("G")
	_select_resource(app, &"bk_coastal_grammar")
	app.find_selected()
	await _frames(2)
	check(app.room == CatalogueApp.ROOM_SHELF and app.room_target == &"bk_coastal_grammar", "the shelf is shown with the book marked")
	var marked := false
	for b in app._room_items.find_children("*", "Button", true, false):
		if b is Button and b.get_meta("resource_id", &"") == &"bk_coastal_grammar":
			marked = (b as Button).accessibility_name.contains("marked")
	check(marked, "the marked spine says so")
	check(not app.room_items(CatalogueApp.ROOM_SHELF).any(func(r: Collection.Record) -> bool: return HIDDEN_IDS.has(r.id)),
		"the shelf shows no hidden resource")
	app._take(app.collection.record(&"bk_coastal_grammar"))
	check(app.state.is_on_desk(&"bk_coastal_grammar"), "taking it down is a room action")
	app.back_to_catalogue()
	await _frames(2)
	check(app.selected_resource() == &"bk_coastal_grammar" and app.index.whereabouts(&"bk_coastal_grammar").begins_with("On your desk"),
		"the card now says it is on the desk")
	# Repeated navigation is stable.
	for i in 5:
		app.find_selected()
		await _frames(1)
		app.back_to_catalogue()
		await _frames(1)
	check(app.selected_resource() == &"bk_coastal_grammar" and app.mode == CatalogueApp.MODE_CATALOGUE, "repeated find and return")
	app.search("halloran", CatalogueIndex.AUTHOR)
	app.select_card(0)
	var rid := app.selected_resource()
	app.find_selected()
	await _frames(1)
	app.back_to_catalogue()
	await _frames(1)
	check(app.query == "halloran" and app.selected_resource() == rid, "a search survives the round trip")
	app.search("no such thing at all")
	await _frames(1)
	check(app.shown_count() == 0 and app._tray_header.text.begins_with("No card matches"), "no-results message")
	app.leave_catalogue()
	check(app.mode == CatalogueApp.MODE_ROOM and app.room == CatalogueApp.ROOM_SHELF, "leaving returns to where it was opened")
	# New arrivals appear in the open catalogue.
	app.open_catalogue()
	app.clear_search()
	var before := app.index.cards(CatalogueIndex.TITLE).size()
	app.state.open_parcel("parcel_demo_1")
	await _frames(1)
	check(app.index.cards(CatalogueIndex.TITLE).size() == before + 2 and app.shown_count() == before + 2, "an unpacked parcel adds its cards at once")
	await _free(app)


func _test_no_mutation() -> void:
	var app := await _app()
	var before := app.state.snapshot()
	var col_before := JSON.stringify(app.collection.records.map(func(r: Collection.Record) -> Array:
		return [r.id, r.title, r.subjects, r.alt_titles, r.storage]))
	app.open_catalogue()
	for f in CatalogueIndex.FILES:
		app.set_file(f)
		for g in Filing.all_guides():
			app.jump_to_guide(g)
		for i in range(0, app.shown_count(), 7):
			app.select_card(i)
			app.find_selected()
			await _frames(1)
			app.back_to_catalogue()
	app.search("roads")
	app.search("roads", CatalogueIndex.SUBJECT)
	app.change_text_size(2)
	app.change_text_size(-3)
	app.leave_catalogue()
	await _frames(1)
	check(app.state.snapshot() == before, "browsing, searching and finding change no state")
	check(JSON.stringify(app.collection.records.map(func(r: Collection.Record) -> Array:
		return [r.id, r.title, r.subjects, r.alt_titles, r.storage])) == col_before, "nor the collection")
	await _free(app)


func _test_accessibility() -> void:
	var app := await _app()
	app.open_catalogue()
	await _frames(2)
	var ok_names := true
	var ok_desc := true
	var ok_size := true
	var cards := 0
	for b in app._tray.get_children():
		if b is Button:
			var btn := b as Button
			if btn.has_meta("card_index"):
				cards += 1
				ok_desc = ok_desc and not btn.accessibility_description.is_empty()
			ok_names = ok_names and not btn.accessibility_name.is_empty()
			ok_size = ok_size and btn.size.y >= CatalogueApp.TOUCH_TARGET
	check(cards > 40, "cards listed")
	check(ok_names, "every card has an accessibility name")
	check(ok_desc, "every card has its full text as a description")
	check(ok_size, "every card is at least a 44-pixel touch target")
	for g: String in app._guide_buttons:
		var b: Button = app._guide_buttons[g]
		check(b.size.x >= CatalogueApp.TOUCH_TARGET and b.size.y >= CatalogueApp.TOUCH_TARGET and b.accessibility_name.begins_with("Guide " + g),
			"guide %s: size and label" % g)
	check(app._guide_buttons["Q"].disabled == (app.index.first_behind(CatalogueIndex.TITLE, "Q") < 0), "empty guides are disabled")
	check(not app._search.accessibility_name.is_empty() and not app._field_option.accessibility_name.is_empty(), "search controls labelled")
	var base := app.theme.default_font_size
	app.change_text_size(2)
	check(app.theme.default_font_size > base, "text scales up")
	app.change_text_size(-10)
	check(app.theme.default_font_size == CatalogueApp.TEXT_SIZES[0], "text size has a floor")
	await _free(app)


func _key(keycode: Key, shift := false, ctrl := false, alt := false) -> void:
	var e := InputEventKey.new()
	e.keycode = keycode
	e.pressed = true
	e.shift_pressed = shift
	e.ctrl_pressed = ctrl
	e.alt_pressed = alt
	root.push_input(e)
	var up := e.duplicate() as InputEventKey
	up.pressed = false
	root.push_input(up)


func _click(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = at
		e.global_position = at
		root.push_input(e)


func _tap(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	for pressed in [true, false]:
		var e := InputEventScreenTouch.new()
		e.pressed = pressed
		e.position = at
		root.push_input(e)
	await _frames(1)


func _test_input() -> void:
	var app := await _app()
	# Pointer: open the catalogue from the room's own button.
	var cat_button: Button = null
	for b in app._room_nav.get_children():
		if b is Button and (b as Button).text == "Card catalogue":
			cat_button = b
	_click(cat_button)
	await _frames(2)
	check(app.mode == CatalogueApp.MODE_CATALOGUE, "pointer: the catalogue opens")
	# Keyboard: a letter jumps to its guide; Alt+2 changes file; Escape leaves.
	app.get_viewport().gui_release_focus()
	_key(KEY_P)
	await _frames(2)
	var p_card: CatalogueIndex.Card = app._shown[app.selected]
	check(p_card.guide == "P", "keyboard: P jumps to the first card behind P")
	_key(KEY_DOWN)
	await _frames(2)
	var focus := app.get_viewport().gui_get_focus_owner()
	check(focus is Button and focus.has_meta("card_index") and int(focus.get_meta("card_index")) == app.selected + 1, "keyboard: down moves to the next card")
	_key(KEY_ENTER)
	await _frames(2)
	check(app.selected == p_card_index(app, focus), "keyboard: Enter selects the focused card")
	_key(KEY_ENTER, true)
	await _frames(2)
	check(app.mode == CatalogueApp.MODE_ROOM and app.room_from_catalogue, "keyboard: Shift+Enter finds the selected card's resource")
	_key(KEY_ESCAPE)
	await _frames(2)
	check(app.mode == CatalogueApp.MODE_CATALOGUE, "keyboard: Escape returns to the catalogue from a found resource")
	_key(KEY_2, false, false, true)
	await _frames(2)
	check(app.file == CatalogueIndex.AUTHOR, "keyboard: Alt+2 browses by author")
	_key(KEY_F, false, true)
	await _frames(1)
	check(app._search.has_focus(), "keyboard: Ctrl+F focuses the search")
	# Touch: tap a guide and then a card.
	await _tap(app._guide_buttons["H"])
	await _frames(1)
	var h_card: CatalogueIndex.Card = app._shown[app.selected]
	check(h_card.guide == "H", "touch: a tapped guide jumps")
	var next := app._card_button(app.selected + 1)
	var next_index := int(next.get_meta("card_index"))
	app._tray_scroller.ensure_control_visible(next)
	await _frames(2)
	var state_before := app.state.snapshot()
	await _tap(next)
	await _frames(1)
	check(app.selected == next_index and app.state.snapshot() == state_before, "touch: a tapped card is selected")
	app.get_viewport().gui_release_focus()
	_key(KEY_ESCAPE)
	await _frames(2)
	check(app.mode == CatalogueApp.MODE_ROOM and app.room == CatalogueApp.ROOM_DESK, "keyboard: Escape leaves the catalogue for the desk")
	await _free(app)


func p_card_index(_app: CatalogueApp, focus: Control) -> int:
	return int(focus.get_meta("card_index")) if focus and focus.has_meta("card_index") else -2


func _test_narrow() -> void:
	var old := root.size
	root.size = Vector2i(800, 400)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := await _app()
	app.open_catalogue()
	await _frames(2)
	check(app._tray_scroller.visible and not app._detail.visible, "narrow landscape: the tray fills the width")
	app.select_card(3)
	await _frames(2)
	check(app.detail_open and app._detail.visible and not app._tray_scroller.visible, "narrow: a card's details replace the tray")
	var back: Button = null
	for b in app._detail_actions.get_children():
		if (b as Button).text == "Back to the cards":
			back = b
	check(back != null, "narrow: a way back to the cards")
	_click(back)
	await _frames(2)
	check(app._tray_scroller.visible and app.selected == 3, "narrow: back to the cards at the same card")
	var fits := true
	for g: String in app._guide_buttons:
		fits = fits and (app._guide_buttons[g] as Button).size.y >= CatalogueApp.TOUCH_TARGET
	check(fits, "narrow: guides keep their touch size (they scroll)")
	check(app._catalogue_view.get_global_rect().end.y <= 401, "narrow: the catalogue fits the height")
	await _free(app)
	root.size = old
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS


# --- Helpers -----------------------------------------------------------------------

func _list_user() -> PackedStringArray:
	var out: PackedStringArray = []
	var d := DirAccess.open("user://")
	if d:
		for f in d.get_files():
			out.append(f)
		for f in d.get_directories():
			out.append(f + "/")
	out.sort()
	return out
