class_name CatalogueView
extends OfficeSheet
## Build 029: the card catalogue in the office (the Build 023 laboratory, integrated).
## Two files of cards, by title and by author, behind letter guides, and a search by
## title or author. A card says what the work is and where it is kept; "Find it" asks
## the office to turn to that place (the catalogue never reads, moves or compares
## anything, and nothing here is saved). Rebuilt from the session each time it opens.

signal find_requested(resource_id: StringName)

var catalogue: Catalogue
var file: StringName = Catalogue.TITLE
var search_field: LineEdit
var _results: VBoxContainer
var _file_buttons: Dictionary[StringName, Button] = {}
var _find_buttons: Dictionary[StringName, Button] = {}


func show_catalogue(session: GameSession) -> void:
	catalogue = Catalogue.build(session)
	_present("Card catalogue", "Every book, letter and object you know of, by title and by author.")
	close_button().text = "Close the catalogue"
	var tabs := _row()
	_file_buttons.clear()
	for f in Catalogue.FILES:
		var tab := _button(tabs, Catalogue.FILE_LABELS[f], "The %s file" % Catalogue.FILE_LABELS[f].to_lower(), 160.0)
		tab.name = "File_%s" % f
		tab.toggle_mode = true
		tab.pressed.connect(show_file.bind(f))
		_file_buttons[f] = tab
	search_field = LineEdit.new()
	search_field.name = "Search"
	search_field.placeholder_text = "Search titles and authors"
	search_field.accessibility_name = "Search the catalogue by title or author"
	search_field.custom_minimum_size = Vector2(0, 56)
	search_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search_field.add_theme_font_size_override("font_size", 20)
	search_field.text_changed.connect(func(_text: String) -> void: _fill())
	tabs.add_child(search_field)
	_results = VBoxContainer.new()
	_results.name = "Cards"
	_results.add_theme_constant_override("separation", 8)
	body.add_child(_results)
	show_file(file)
	_focus_default(_file_buttons[file])


## Shows one file (titles or authors); a search in progress is cleared.
func show_file(which: StringName) -> void:
	file = which
	for f in _file_buttons:
		_file_buttons[f].button_pressed = f == which
	if search_field != null and not search_field.text.is_empty():
		search_field.text = ""
	_fill()


func search(query: String) -> void:
	search_field.text = query
	_fill()


func find_button(resource_id: StringName) -> Button:
	return _find_buttons.get(resource_id) if is_open() else null


## The resources whose cards are shown, in order.
func shown_cards() -> Array[StringName]:
	var ids: Array[StringName] = []
	ids.assign(_find_buttons.keys())
	return ids


func _fill() -> void:
	for child in _results.get_children():
		_results.remove_child(child)
		child.queue_free()
	_find_buttons.clear()
	var query := search_field.text
	if not CatalogueFiling.words(query).is_empty():
		var found := catalogue.search(query)
		_label(_results, "No card matches “%s”." % query.strip_edges() if found.is_empty()
			else "%d card%s match." % [found.size(), "" if found.size() == 1 else "s"], 18, MUTED_INK)
		for resource_id in found:
			_card(resource_id, catalogue.title_of(resource_id))
		return
	var cards := catalogue.cards(file)
	if cards.is_empty():
		_label(_results, "No cards yet. A card is filed for each thing you come to know of.", 19, MUTED_INK)
	if file == Catalogue.AUTHOR and catalogue.unattributed_count > 0:
		_label(_results, "%d item%s with no recorded author %s filed by title only." % [catalogue.unattributed_count,
			"" if catalogue.unattributed_count == 1 else "s", "is" if catalogue.unattributed_count == 1 else "are"], 16, MUTED_INK)
	var guide := ""
	for card in cards:
		if card.guide != guide:
			guide = card.guide
			_label(_results, guide, 24).name = "Guide_%s" % guide
		_card(card.resource_id, card.heading if file == Catalogue.AUTHOR else card.title,
			card.title if file == Catalogue.AUTHOR else "")


func _card(resource_id: StringName, heading: String, under := "") -> void:
	var row := _row(_results)
	row.name = "Card_%s_%d" % [resource_id, row.get_index()]
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	_label(text, heading, 20)
	if not under.is_empty():
		_label(text, under, 18)
	_label(text, catalogue.whereabouts(resource_id), 16, MUTED_INK)
	var find := _button(row, "Find it", "Find %s in the office" % catalogue.title_of(resource_id), 140.0)
	find.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	find.pressed.connect(find_requested.emit.bind(resource_id))
	if not _find_buttons.has(resource_id):
		_find_buttons[resource_id] = find
