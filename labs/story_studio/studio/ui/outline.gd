class_name StudioOutline
extends VBoxContainer
## The campaign outline on the left: every record by kind, in authored order (which is
## also the order the game processes occurrences), with a chapter filter, each line
## marked with its worst diagnostic. Below, the existing game resources the author can
## link to. Reordering swaps places only: IDs never change.

const SECTIONS: Array[StringName] = [StudioSchema.KIND_CHAPTER, StudioSchema.KIND_EVENT, StudioSchema.KIND_CASE,
	StudioSchema.KIND_CONVERSATION, StudioSchema.KIND_CHARACTER, StudioSchema.KIND_LETTER, StudioSchema.KIND_INTERLUDE]
const MARK := {"error": "✖ ", "warning": "⚠ ", "pending": "◌ ", "info": "", "": ""}

var host: Object
var tree: Tree
var chapter_filter: OptionButton
var _chapter_ids: PackedStringArray = []
var _selected := ""
var _refreshing := false


func _init(app: Object) -> void:
	host = app
	custom_minimum_size.x = 270
	var campaign := Button.new()
	campaign.text = "Campaign settings"
	campaign.alignment = HORIZONTAL_ALIGNMENT_LEFT
	campaign.pressed.connect(func() -> void: host.select(""))
	add_child(campaign)
	var filter_row := HBoxContainer.new()
	add_child(filter_row)
	var label := Label.new()
	label.text = "Chapter"
	filter_row.add_child(label)
	chapter_filter = OptionButton.new()
	chapter_filter.fit_to_longest_item = false
	chapter_filter.clip_text = true
	chapter_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chapter_filter.item_selected.connect(func(_i: int) -> void:
		refresh()
		host.chapter_filter_changed(current_chapter()))
	filter_row.add_child(chapter_filter)
	tree = Tree.new()
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.hide_root = true
	tree.select_mode = Tree.SELECT_ROW
	tree.set_column_clip_content(0, true)
	tree.custom_minimum_size.x = 240
	tree.item_selected.connect(_on_selected)
	add_child(tree)
	var buttons := HFlowContainer.new()
	add_child(buttons)
	var add := MenuButton.new()
	add.text = "+ New"
	add.flat = false
	for i in SECTIONS.size():
		add.get_popup().add_item(StudioSchema.KIND_LABEL[SECTIONS[i]], i)
	add.get_popup().id_pressed.connect(func(index: int) -> void: host.add_record(SECTIONS[index]))
	buttons.add_child(add)
	for spec: Array in [["Duplicate", "duplicate"], ["Delete", "delete"], ["↑", "up"], ["↓", "down"]]:
		var button := Button.new()
		button.text = spec[0]
		var action: String = spec[1]
		button.tooltip_text = {"duplicate": "Copy with a new ID", "delete": "Delete (asks first)",
			"up": "Move up among its kind (the ID stays)", "down": "Move down among its kind (the ID stays)"}[action]
		button.pressed.connect(func() -> void: host.outline_action(action))
		buttons.add_child(button)


func current_chapter() -> String:
	var index := chapter_filter.selected
	return _chapter_ids[index] if index >= 0 and index < _chapter_ids.size() else ""


func select_id(id: String) -> void:
	_selected = id
	_refreshing = true
	var found := _find(tree.get_root(), id)
	if found:
		found.select(0)
		tree.scroll_to_item(found)
	else:
		tree.deselect_all()
	_refreshing = false


func _find(item: TreeItem, id: String) -> TreeItem:
	if item == null:
		return null
	if str(item.get_metadata(0)) == id and not id.is_empty():
		return item
	var child := item.get_first_child()
	while child:
		var found := _find(child, id)
		if found:
			return found
		child = child.get_next()
	return null


func refresh() -> void:
	var ws: StudioWorkspace = host.workspace
	var keep := current_chapter()
	chapter_filter.clear()
	_chapter_ids = [""]
	chapter_filter.add_item("All chapters")
	for chapter in ws.of_kind(StudioSchema.KIND_CHAPTER):
		_chapter_ids.append(chapter.id)
		chapter_filter.add_item(chapter.display_name())
	_chapter_ids.append("-")
	chapter_filter.add_item("Not filed under a chapter")
	chapter_filter.selected = maxi(0, _chapter_ids.find(keep))
	var filter := current_chapter()
	_refreshing = true
	tree.clear()
	var root := tree.create_item()
	for kind in SECTIONS:
		var section := tree.create_item(root)
		var records := ws.of_kind(kind)
		section.set_text(0, "%s (%d)" % [StudioSchema.KIND_PLURAL[kind], records.size()])
		section.set_metadata(0, "")
		section.set_selectable(0, false)
		section.set_custom_color(0, Color(0.92, 0.86, 0.72))
		for record in records:
			if kind != StudioSchema.KIND_CHAPTER and kind != StudioSchema.KIND_CHARACTER and kind != StudioSchema.KIND_LETTER:
				if filter == "-" and not record.chapter.is_empty():
					continue
				if not filter.is_empty() and filter != "-" and record.chapter != filter:
					continue
			var line := tree.create_item(section)
			var worst: String = host.worst_severity(record.id)
			line.set_text(0, MARK[worst] + record.display_name())
			line.set_tooltip_text(0, "%s\n%s" % [record.id, host.status_tooltip(record)])
			line.set_metadata(0, record.id)
			if not worst.is_empty() and worst != "info":
				line.set_custom_color(0, host.severity_colour(worst))
			if not record.kind in StudioSchema.EXPORTABLE_KINDS:
				line.set_suffix(0, "  provisional")
	var game := tree.create_item(root)
	game.set_text(0, "Existing game resources (link, do not copy)")
	game.set_selectable(0, false)
	game.set_metadata(0, "")
	game.set_custom_color(0, Color(0.6, 0.78, 0.62))
	game.collapsed = true
	var catalog: StudioCatalog = host.catalog
	for kind: String in ["book", "map", "artifact", "character", "case", "event"]:
		var group := tree.create_item(game)
		group.set_text(0, kind.capitalize() + "s")
		group.set_selectable(0, false)
		group.set_metadata(0, "")
		group.collapsed = true
		for id in catalog.ids(kind):
			var line := tree.create_item(group)
			line.set_text(0, catalog.entry(id).label)
			line.set_tooltip_text(0, id)
			line.set_metadata(0, "game:" + id)
	_refreshing = false
	select_id(_selected)


func _on_selected() -> void:
	if _refreshing:
		return
	var item := tree.get_selected()
	if item == null:
		return
	var id := str(item.get_metadata(0))
	if id.is_empty():
		return
	_selected = id
	host.select(id)
