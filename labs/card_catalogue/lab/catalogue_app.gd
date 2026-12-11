class_name CatalogueApp
extends Control
## The card catalogue close-up and a plain provisional office around it, enough to show
## where the catalogue sends the player and how they come back.
##
## Two modes: a room view (the desk, the bookshelf, the correspondence tray, the
## specimen cabinet or a found drawer) and the catalogue. The catalogue only reads the
## index; it never moves, opens or reads a resource. Finding a card's resource shows its
## fixture with the resource marked; taking it down is an ordinary room action there.
## "Back to the catalogue" restores the catalogue exactly; "Leave the catalogue"
## returns to the room the player opened it from.
##
## Presentation is provisional and replaceable: colours, sizes and wording live in the
## constants below and in _style().

const COLLECTION := "res://content/collection.json"
const CATALOGUE := "res://content/catalogue.json"
const STATE := "res://content/state_demo.json"

const MODE_ROOM := &"room"
const MODE_CATALOGUE := &"catalogue"
const ROOM_DESK := &"desk"
const ROOM_SHELF := &"bookshelf"
const ROOM_TRAY := &"correspondence"
const ROOM_CABINET := &"specimen_cabinet"
const ROOM_LABELS := {ROOM_DESK: "Desk", ROOM_SHELF: "Bookshelf", ROOM_TRAY: "Correspondence tray",
	ROOM_CABINET: "Specimen cabinet"}
## Width below which the catalogue shows a card's details in place of the tray.
const NARROW_WIDTH := 900.0
const TEXT_SIZES: Array[int] = [15, 17, 20, 24, 28]
const TOUCH_TARGET := 44.0
const SEARCH_FIELDS: Array[StringName] = [CatalogueIndex.ALL, CatalogueIndex.TITLE,
	CatalogueIndex.AUTHOR, CatalogueIndex.SUBJECT]
const SEARCH_FIELD_LABELS: PackedStringArray = ["All catalogue fields", "Title", "Author", "Subject"]

const C_WOOD := Color("2f2118")
const C_WOOD_LIGHT := Color("5a3f2c")
const C_CARD := Color("f3ead3")
const C_CARD_RULE := Color("b0413e")
const C_INK := Color("2a2622")
const C_BRASS := Color("c9a45c")
const C_MARK := Color("e8c15a")

signal mode_changed(mode: StringName)

var collection: Collection
var state: AccessState
var index: CatalogueIndex

var mode: StringName = MODE_ROOM
var room: StringName = ROOM_DESK
## The room the catalogue was opened from; leaving returns there.
var origin_room: StringName = ROOM_DESK
## The resource the current room view was asked to show, or &"".
var room_target: StringName = &""
## Whether the room view was reached from a card (then it offers "Back to the catalogue").
var room_from_catalogue := false

# Catalogue position, kept while the player is in a room so the return is exact.
var file: StringName = CatalogueIndex.TITLE
var selected := -1  # Index into the shown list.
var query := ""
var search_field: StringName = CatalogueIndex.ALL
var text_size_step := 1
var detail_open := false  # Narrow layout: details shown in place of the tray.

var _shown: Array = []  # Cards (browsing) or resource IDs (searching), as listed.
var _searching := false
var _tray_scroll := 0

# Nodes.
var _room_view: Control
var _room_title: Label
var _room_nav: HBoxContainer
var _room_items: VBoxContainer
var _room_note: Label
var _room_actions: HBoxContainer
var _catalogue_view: Control
var _file_buttons: Dictionary = {}
var _search: LineEdit
var _field_option: OptionButton
var _guides: HBoxContainer
var _guide_buttons: Dictionary = {}
var _tray_scroller: ScrollContainer
var _tray: VBoxContainer
var _tray_header: Label
var _detail: PanelContainer
var _detail_text: Label
var _detail_actions: HBoxContainer
var _body: BoxContainer
var _status: Label
var _demo_bar: HBoxContainer


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	collection = Collection.load_files(COLLECTION, CATALOGUE)
	state = AccessState.load_file(STATE)
	for e in collection.errors + state.errors:
		push_error(e)
	state.changed.connect(_on_state_changed)
	_build_ui()
	index = CatalogueIndex.build(collection, state)
	for a in args:
		if a.begins_with("--text-size="):
			text_size_step = clampi(int(a.get_slice("=", 1)), 0, TEXT_SIZES.size() - 1)
	_apply_text_size()
	resized.connect(_on_resized)
	_show_room(ROOM_DESK)
	if args.has("--open-catalogue"):
		open_catalogue()


# --- Public API (used by the buttons, the keyboard and the tests) ---------------------

func open_catalogue() -> void:
	if mode == MODE_CATALOGUE:
		return
	if not room_from_catalogue:
		origin_room = room
	mode = MODE_CATALOGUE
	_say("")
	room_from_catalogue = false
	room_target = &""
	_refresh_catalogue()
	_room_view.visible = false
	_catalogue_view.visible = true
	_restore_focus()
	mode_changed.emit(mode)


## Leaves the catalogue for the room it was opened from.
func leave_catalogue() -> void:
	_show_room(origin_room)


func set_file(f: StringName) -> void:
	if not CatalogueIndex.FILES.has(f):
		return
	file = f
	query = ""
	_search.text = ""
	selected = -1
	_tray_scroll = 0
	detail_open = false
	_refresh_catalogue()


func jump_to_guide(guide: String) -> bool:
	if _searching:
		clear_search()
	var i := index.first_behind(file, guide)
	if i < 0:
		_say("No cards behind %s in the %s." % [guide, CatalogueIndex.FILE_LABELS[file].to_lower()])
		return false
	select_card(i, false)
	_say("%s: first card behind %s." % [CatalogueIndex.FILE_LABELS[file], guide])
	return true


## Selects a listed card. With open_details in a narrow layout, its details replace the tray.
func select_card(i: int, open_details := true) -> void:
	if i < 0 or i >= _shown.size():
		return
	selected = i
	detail_open = open_details and _is_narrow()
	_refresh_tray_marks()
	_refresh_detail()
	_apply_layout()
	var b := _card_button(i)
	if b:
		_focus_later(b)


func search(text: String, field: StringName = CatalogueIndex.ALL) -> Array[StringName]:
	query = text
	search_field = field
	if _search.text != text:
		_search.text = text
	_field_option.select(SEARCH_FIELDS.find(field))
	selected = -1
	detail_open = false
	_refresh_catalogue()
	var out: Array[StringName] = []
	if _searching:
		for v: Variant in _shown:
			out.append(v)
	return out


func clear_search() -> void:
	search("", search_field)


## The resource of the selected card, or &"".
func selected_resource() -> StringName:
	if selected < 0 or selected >= _shown.size():
		return &""
	var v: Variant = _shown[selected]
	return v if v is StringName else (v as CatalogueIndex.Card).resource_id


## Goes to where the selected card's resource is now: its home fixture, or the desk.
func find_selected() -> void:
	var rid := selected_resource()
	if rid == &"":
		return
	var rec := collection.record(rid)
	var target_room := ROOM_DESK if state.is_on_desk(rid) else _home_room(rec)
	_capture_scroll()
	room_from_catalogue = true
	_show_room(target_room, rid)


func back_to_catalogue() -> void:
	room_from_catalogue = true  # Keeps origin_room.
	open_catalogue()


func change_text_size(delta: int) -> void:
	text_size_step = clampi(text_size_step + delta, 0, TEXT_SIZES.size() - 1)
	_apply_text_size()


func shown_count() -> int:
	return _shown.size()


# --- Rooms --------------------------------------------------------------------------

func _home_room(rec: Collection.Record) -> StringName:
	match rec.storage:
		"bookshelf": return ROOM_SHELF
		"correspondence": return ROOM_TRAY
		"specimen_cabinet": return ROOM_CABINET
		"desk_drawer": return StringName("drawer:" + rec.drawer)
	return ROOM_DESK


func _room_label(r: StringName) -> String:
	if String(r).begins_with("drawer:"):
		return "Desk drawer: " + collection.drawers.get(StringName(String(r).substr(7)), "")
	return ROOM_LABELS.get(r, String(r))


## Known resources kept in a room (by home), or on the desk for the desk.
func room_items(r: StringName) -> Array[Collection.Record]:
	var out: Array[Collection.Record] = []
	for rec in collection.records:
		if not state.is_known(rec):
			continue
		if r == ROOM_DESK:
			if state.is_on_desk(rec.id):
				out.append(rec)
		elif _home_room(rec) == r:
			out.append(rec)
	return out


func _show_room(r: StringName, target: StringName = &"") -> void:
	if mode == MODE_CATALOGUE:
		_capture_scroll()
	mode = MODE_ROOM
	_say("")
	room = r
	room_target = target
	_catalogue_view.visible = false
	_room_view.visible = true
	_refresh_room()
	mode_changed.emit(mode)


func go_to_room(r: StringName) -> void:
	room_from_catalogue = false
	_show_room(r)


func _refresh_room() -> void:
	_room_title.text = _room_label(room)
	for c in _room_nav.get_children():
		c.queue_free()
		_room_nav.remove_child(c)
	var rooms: Array[StringName] = [ROOM_DESK, ROOM_SHELF, ROOM_TRAY, ROOM_CABINET]
	for d: StringName in state.drawers_found:
		rooms.append(StringName("drawer:" + d))
	for r in rooms:
		var b := _button(_room_label(r), func() -> void: go_to_room(r))
		b.toggle_mode = true
		b.button_pressed = r == room
		b.accessibility_name = "Go to: " + _room_label(r)
		_room_nav.add_child(b)
	var cat := _button("Card catalogue", open_catalogue)
	cat.accessibility_name = "Open the card catalogue"
	_room_nav.add_child(cat)

	for c in _room_items.get_children():
		c.queue_free()
		_room_items.remove_child(c)
	var items := room_items(room)
	var marked: Button = null
	# Group by bay on the bookshelf (in the collection's bay order); one group elsewhere.
	var groups: Array = []
	if room == ROOM_SHELF:
		for bay: StringName in collection.shelves:
			groups.append([collection.shelves[bay], items.filter(func(r: Collection.Record) -> bool: return r.shelf == bay)])
	else:
		groups.append(["", items])
	for group: Array in groups:
		if (group[1] as Array).is_empty():
			continue
		if not str(group[0]).is_empty():
			_room_items.add_child(_label(group[0], C_CARD))
		var row := HFlowContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_room_items.add_child(row)
		for rec: Collection.Record in group[1]:
			var away := room != ROOM_DESK and state.is_on_desk(rec.id)
			var label := rec.title + ("\n(on the desk)" if away else "")
			var b := _button(label, func() -> void: _room_item_pressed(rec.id))
			b.custom_minimum_size = Vector2(150, 96)
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.add_theme_stylebox_override("normal", _box(C_WOOD_LIGHT.lightened(0.15) if not away else C_WOOD.lightened(0.05), 4,
				C_MARK if rec.id == room_target else Color.TRANSPARENT, 4))
			b.accessibility_name = rec.title + (", marked from the catalogue" if rec.id == room_target else "") + \
				(", away on the desk" if away else "")
			b.set_meta("resource_id", rec.id)
			row.add_child(b)
			if rec.id == room_target:
				marked = b
	if items.is_empty():
		var l := Label.new()
		l.text = "Nothing here." if room != ROOM_DESK else "The desk is clear."
		_room_items.add_child(l)
	_refresh_room_actions()
	if marked:
		_focus_later(marked)
	elif _room_nav.get_child_count() > 0:
		_focus_later(_room_nav.get_child(0))


func _room_item_pressed(rid: StringName) -> void:
	room_target = rid
	_refresh_room()


func _refresh_room_actions() -> void:
	for c in _room_actions.get_children():
		c.queue_free()
		_room_actions.remove_child(c)
	var note := ""
	if room_target != &"":
		var rec := collection.record(room_target)
		if room == ROOM_DESK:
			note = "%s is on your desk. Its home: %s." % [rec.title, collection.home_label(rec)]
			_room_actions.add_child(_button("Put it back (%s)" % collection.home_label(rec),
				func() -> void: _put_back(rec)))
		elif state.is_on_desk(rec.id):
			note = "Its place is empty: %s is on your desk." % rec.title
			_room_actions.add_child(_button("Go to the desk", func() -> void: _show_room(ROOM_DESK, rec.id)))
		else:
			note = "%s — %s." % [rec.title, collection.home_label(rec)]
			_room_actions.add_child(_button("Take it to the desk", func() -> void: _take(rec)))
	if room_from_catalogue:
		var back := _button("Back to the catalogue", back_to_catalogue)
		back.accessibility_name = "Back to the card catalogue, where you were"
		_room_actions.add_child(back)
	_room_note.text = note


func _take(rec: Collection.Record) -> void:
	if state.take_to_desk(rec):
		_say("%s is now on the desk." % rec.title)
	_refresh_room()


func _put_back(rec: Collection.Record) -> void:
	if state.put_back(rec):
		_say("%s is back: %s." % [rec.title, collection.home_label(rec)])
		room_target = &""
	_refresh_room()


func _on_state_changed() -> void:
	index = CatalogueIndex.build(collection, state)
	if mode == MODE_CATALOGUE:
		_refresh_catalogue()
	else:
		_refresh_room()
	_refresh_demo_bar()


# --- Catalogue ----------------------------------------------------------------------

func _refresh_catalogue() -> void:
	for f: StringName in _file_buttons:
		(_file_buttons[f] as Button).set_pressed_no_signal(f == file and Filing.words(query).is_empty())
	_searching = not Filing.words(query).is_empty()
	_shown.clear()
	if _searching:
		for rid in index.search(query, search_field):
			_shown.append(rid)
	else:
		for card in index.cards(file):
			_shown.append(card)
	if selected >= _shown.size():
		selected = _shown.size() - 1
	var with_cards := index.guides(file)
	for g: String in _guide_buttons:
		var b: Button = _guide_buttons[g]
		b.disabled = not with_cards.has(g)
		b.accessibility_name = "Guide %s, %s" % [g, "has cards" if with_cards.has(g) else "no cards"]
	_rebuild_tray()
	_refresh_detail()
	_apply_layout()
	_tray_scroller.set_deferred("scroll_vertical", _tray_scroll)


func _rebuild_tray() -> void:
	for c in _tray.get_children():
		c.queue_free()
		_tray.remove_child(c)
	if _searching:
		var where: String = SEARCH_FIELD_LABELS[SEARCH_FIELDS.find(search_field)].to_lower()
		_tray_header.text = ("%d %s for “%s” (%s)" % [_shown.size(), "card matches" if _shown.size() == 1 else "cards match", query.strip_edges(), where]) \
			if not _shown.is_empty() else \
			"No card matches “%s” (%s). The catalogue lists only what is in the office now." % [query.strip_edges(), where]
	else:
		_tray_header.text = "%s — %d cards" % [CatalogueIndex.FILE_LABELS[file], _shown.size()]
		if file == CatalogueIndex.AUTHOR and index.unattributed_count > 0:
			_tray_header.text += " (%d without a recorded author are filed by title only)" % index.unattributed_count
	if _searching and _shown.is_empty():
		var clear := _button("Clear the search", clear_search)
		_tray.add_child(clear)
	var last_guide := ""
	for i in _shown.size():
		var v: Variant = _shown[i]
		var text := ""
		var rid: StringName
		if v is CatalogueIndex.Card:
			var card: CatalogueIndex.Card = v
			rid = card.resource_id
			if card.guide != last_guide:
				last_guide = card.guide
				var g := Label.new()
				g.text = card.guide
				g.add_theme_color_override("font_color", C_BRASS)
				_tray.add_child(g)
			if card.is_reference:
				text = "%s\n    see: %s" % [card.heading, card.title]
			elif card.file == CatalogueIndex.TITLE:
				text = card.heading
			else:
				text = "%s\n    %s" % [card.heading, card.title]
		else:
			rid = v
			text = collection.record(rid).title
		if index.is_new(rid):
			text += "   • new"
		var b := _button(text, func() -> void: select_card(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_color_override("font_color", C_INK)
		b.add_theme_color_override("font_hover_color", C_INK)
		b.add_theme_color_override("font_focus_color", C_INK)
		b.add_theme_color_override("font_pressed_color", C_INK)
		b.set_meta("card_index", i)
		b.set_meta("resource_id", rid)
		b.accessibility_name = text.replace("\n    ", ", ").replace("   • new", ", new")
		b.accessibility_description = index.card_text(rid)
		_tray.add_child(b)
	# Up and down walk the cards in filing order, even past the visible part of the tray.
	var buttons: Array[Button] = []
	for c in _tray.get_children():
		if c is Button:
			buttons.append(c)
	for i in buttons.size():
		var prev := buttons[i - 1] if i > 0 else buttons[i]
		var next := buttons[i + 1] if i + 1 < buttons.size() else buttons[i]
		buttons[i].focus_neighbor_top = buttons[i].get_path_to(prev)
		buttons[i].focus_neighbor_bottom = buttons[i].get_path_to(next)
		buttons[i].focus_entered.connect(func() -> void: _tray_scroller.ensure_control_visible(buttons[i]))
	_refresh_tray_marks()


func _card_button(i: int) -> Button:
	for c in _tray.get_children():
		if c is Button and c.has_meta("card_index") and int(c.get_meta("card_index")) == i:
			return c
	return null


func _refresh_tray_marks() -> void:
	for c in _tray.get_children():
		if c is Button and c.has_meta("card_index"):
			var on := int(c.get_meta("card_index")) == selected
			c.add_theme_stylebox_override("normal", _card_box(on))
			c.add_theme_stylebox_override("hover", _card_box(on, 0.04))
			c.add_theme_stylebox_override("pressed", _card_box(true))


func _refresh_detail() -> void:
	for c in _detail_actions.get_children():
		c.queue_free()
		_detail_actions.remove_child(c)
	var rid := selected_resource()
	if rid == &"":
		_detail_text.text = "Choose a card to read it. A card says what the work is and where it is kept; to read the work itself, fetch it to the desk."
		return
	_detail_text.text = index.card_text(rid)
	var rec := collection.record(rid)
	var label := "Go to the desk" if state.is_on_desk(rid) else "Find it: " + _room_label(_home_room(rec)).to_lower()
	var find := _button(label, find_selected)
	find.accessibility_name = label + ", for " + rec.title
	_detail_actions.add_child(find)
	if _is_narrow():
		_detail_actions.add_child(_button("Back to the cards", func() -> void:
			detail_open = false
			_apply_layout()
			_restore_focus()))


func _capture_scroll() -> void:
	if _tray_scroller:
		_tray_scroll = _tray_scroller.scroll_vertical


func _restore_focus() -> void:
	var b := _card_button(selected)
	if b and not detail_open:
		_focus_later(b)
	elif detail_open and _detail_actions.get_child_count() > 0:
		_focus_later(_detail_actions.get_child(0))
	else:
		_focus_later(_search)


# --- Layout ------------------------------------------------------------------------

func _is_narrow() -> bool:
	return size.x < NARROW_WIDTH


func _on_resized() -> void:
	if not _is_narrow():
		detail_open = false
	_refresh_detail()
	_apply_layout()


func _apply_layout() -> void:
	if not _body:
		return
	var narrow := _is_narrow()
	_tray_scroller.visible = not (narrow and detail_open)
	_tray_header.visible = _tray_scroller.visible
	_detail.visible = not narrow or detail_open
	_detail.custom_minimum_size.x = 0.0 if narrow else 360.0
	_demo_bar.visible = size.y >= 420.0 or not narrow


func _apply_text_size() -> void:
	var t := Theme.new()
	t.default_font_size = TEXT_SIZES[text_size_step]
	theme = t
	_style()


func _style() -> void:
	pass  # Styles are set per node; theme only scales text. Kept as the replacement point.


# --- Input -------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	var k := event as InputEventKey
	if k.keycode == KEY_ESCAPE:
		if mode == MODE_CATALOGUE:
			if detail_open:
				detail_open = false
				_apply_layout()
				_restore_focus()
			elif _searching:
				clear_search()
			else:
				leave_catalogue()
		elif room_from_catalogue:
			back_to_catalogue()
		accept_event()
	elif mode == MODE_CATALOGUE and k.keycode == KEY_F and k.ctrl_pressed:
		_search.grab_focus()
		accept_event()
	elif mode == MODE_CATALOGUE and k.alt_pressed and k.keycode >= KEY_1 and k.keycode <= KEY_3:
		set_file(CatalogueIndex.FILES[k.keycode - KEY_1])
		_restore_focus()
		accept_event()
	elif mode == MODE_CATALOGUE and not k.ctrl_pressed and not k.alt_pressed \
			and k.keycode >= KEY_A and k.keycode <= KEY_Z and not _search.has_focus():
		jump_to_guide(String.chr(k.keycode))
		accept_event()
	elif mode == MODE_CATALOGUE and k.keycode == KEY_ENTER and not _search.has_focus() and selected >= 0 \
			and get_viewport().gui_get_focus_owner() == _card_button(selected) and k.shift_pressed:
		find_selected()
		accept_event()


# --- Construction ------------------------------------------------------------------

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = C_WOOD
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var outer := VBoxContainer.new()
	margin.add_child(outer)

	# Room view.
	_room_view = VBoxContainer.new()
	_room_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(_room_view)
	var nav_scroll := ScrollContainer.new()
	nav_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	nav_scroll.custom_minimum_size.y = TOUCH_TARGET + 12
	_room_nav = HBoxContainer.new()
	nav_scroll.add_child(_room_nav)
	_room_view.add_child(nav_scroll)
	_room_title = _label("", C_BRASS)
	_room_view.add_child(_room_title)
	var items_scroll := ScrollContainer.new()
	items_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_room_items = VBoxContainer.new()
	_room_items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	items_scroll.add_child(_room_items)
	_room_view.add_child(items_scroll)
	_room_note = _label("", C_CARD)
	_room_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_room_view.add_child(_room_note)
	_room_actions = HBoxContainer.new()
	_room_view.add_child(_room_actions)

	# Catalogue view.
	_catalogue_view = VBoxContainer.new()
	_catalogue_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_catalogue_view.visible = false
	outer.add_child(_catalogue_view)
	var head := HBoxContainer.new()
	_catalogue_view.add_child(head)
	var title := _label("Card catalogue", C_BRASS)
	head.add_child(title)
	var group := ButtonGroup.new()
	group.allow_unpress = true
	for f in CatalogueIndex.FILES:
		var b := _button(CatalogueIndex.FILE_LABELS[f], func() -> void: set_file(f))
		b.toggle_mode = true
		b.button_group = group
		b.accessibility_name = "Browse by " + String(f)
		_file_buttons[f] = b
		head.add_child(b)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var smaller := _button("A−", func() -> void: change_text_size(-1))
	smaller.accessibility_name = "Smaller text"
	head.add_child(smaller)
	var larger := _button("A+", func() -> void: change_text_size(1))
	larger.accessibility_name = "Larger text"
	head.add_child(larger)
	var leave := _button("Leave the catalogue", leave_catalogue)
	leave.accessibility_name = "Leave the catalogue and return to where you were"
	head.add_child(leave)

	var search_row := HBoxContainer.new()
	_catalogue_view.add_child(search_row)
	_search = LineEdit.new()
	_search.placeholder_text = "Search titles, authors and subjects"
	_search.accessibility_name = "Search the catalogue"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size.y = TOUCH_TARGET
	_search.text_changed.connect(func(t: String) -> void:
		query = t
		selected = -1
		_tray_scroll = 0
		_refresh_catalogue())
	_search.text_submitted.connect(func(_t: String) -> void:
		if not _shown.is_empty():
			select_card(0, false))
	search_row.add_child(_search)
	_field_option = OptionButton.new()
	for l in SEARCH_FIELD_LABELS:
		_field_option.add_item(l)
	_field_option.custom_minimum_size = Vector2(0, TOUCH_TARGET)
	_field_option.accessibility_name = "Search in"
	_field_option.item_selected.connect(func(i: int) -> void:
		search_field = SEARCH_FIELDS[i]
		if _searching:
			_refresh_catalogue())
	search_row.add_child(_field_option)
	var clear := _button("Clear", clear_search)
	clear.accessibility_name = "Clear the search"
	search_row.add_child(clear)

	var guide_scroll := ScrollContainer.new()
	guide_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	guide_scroll.custom_minimum_size.y = TOUCH_TARGET + 12
	_guides = HBoxContainer.new()
	_guides.add_theme_constant_override("separation", 2)
	guide_scroll.add_child(_guides)
	_catalogue_view.add_child(guide_scroll)
	for g in Filing.all_guides():
		var b := _button(g, func() -> void: jump_to_guide(g))
		b.custom_minimum_size = Vector2(TOUCH_TARGET, TOUCH_TARGET)
		b.add_theme_stylebox_override("normal", _box(C_BRASS.darkened(0.35), 3))
		b.add_theme_stylebox_override("disabled", _box(C_WOOD_LIGHT.darkened(0.3), 3))
		_guide_buttons[g] = b
		_guides.add_child(b)

	_tray_header = _label("", C_CARD)
	_tray_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_catalogue_view.add_child(_tray_header)
	_body = HBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_catalogue_view.add_child(_body)
	_tray_scroller = ScrollContainer.new()
	_tray_scroller.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tray_scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tray_scroller.add_theme_stylebox_override("panel", _box(C_WOOD_LIGHT, 6))
	_tray = VBoxContainer.new()
	_tray.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tray_scroller.add_child(_tray)
	_body.add_child(_tray_scroller)
	_detail = PanelContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_stylebox_override("panel", _card_box(false))
	var dv := VBoxContainer.new()
	_detail.add_child(dv)
	_detail_text = _label("", C_INK)
	_detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dv.add_child(_detail_text)
	_detail_actions = HBoxContainer.new()
	dv.add_child(_detail_actions)
	_body.add_child(_detail)

	_status = _label("", C_CARD)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(_status)
	_demo_bar = HBoxContainer.new()
	outer.add_child(_demo_bar)
	_refresh_demo_bar()


## Laboratory-only controls that make more of the library accessible, standing in for
## the post (Build 014) and drawer discovery (Build 010).
func _refresh_demo_bar() -> void:
	if not _demo_bar:
		return
	for c in _demo_bar.get_children():
		c.queue_free()
		_demo_bar.remove_child(c)
	_demo_bar.add_child(_label("Demonstration:", C_BRASS))
	for parcel in state.parcels:
		if not parcel["opened"]:
			var pid: String = parcel["id"]
			_demo_bar.add_child(_button("Open: " + str(parcel.get("label", pid)), func() -> void:
				state.open_parcel(pid)
				_say("The parcel is unpacked onto its shelf.")))
	for i in state.demo_steps.size():
		if not state.demo_steps[i].get("done", false):
			_demo_bar.add_child(_button(str(state.demo_steps[i].get("label", "Step")), func() -> void:
				state.apply_step(i)))


func _focus_later(c: Control) -> void:
	_do_focus.call_deferred(c)


func _do_focus(c: Control) -> void:
	if is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree():
		c.grab_focus()
	# The tray's layout settles on the next frame; scroll the card into view then.
	await get_tree().process_frame
	if is_instance_valid(c) and c.is_inside_tree() and _tray_scroller.is_ancestor_of(c):
		_tray_scroller.ensure_control_visible(c)


func _say(text: String) -> void:
	_status.text = text


func _label(text: String, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", colour)
	return l


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = TOUCH_TARGET
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(action)
	return b


func _box(colour: Color, radius: int, border := Color.TRANSPARENT, border_width := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = colour
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(8)
	if border_width > 0:
		s.border_color = border
		s.set_border_width_all(border_width)
	return s


func _card_box(on: bool, lighten := 0.0) -> StyleBoxFlat:
	var s := _box(C_CARD.lightened(lighten) if not on else C_CARD.darkened(0.08), 2)
	s.border_color = C_CARD_RULE if not on else C_MARK.darkened(0.3)
	s.border_width_top = 3
	if on:
		s.border_width_left = 6
	s.set_content_margin_all(10)
	return s
