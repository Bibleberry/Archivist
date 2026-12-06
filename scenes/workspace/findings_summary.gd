class_name FindingsSummary
extends VBoxContainer
## A readable summary of one inquiry's findings: each collected page (book title,
## page heading and number, and the opening of its text) and the proposed place.
## Shown read-only to the visitor, and editable (Remove / Clear) in the notebook.
## It reads the session to render and only emits requests; it changes nothing.

signal remove_requested(page_id: StringName)
signal clear_location_requested

const PREVIEW_LENGTH := 170
const INK := Color(0.13, 0.1, 0.07)
const MUTED_INK := Color(0.38, 0.28, 0.18)

var _remove_buttons: Dictionary[StringName, Button] = {}
var _clear_button: Button
var _row_style: StyleBoxFlat


func _init() -> void:
	add_theme_constant_override("separation", 8)
	_row_style = StyleBoxFlat.new()
	_row_style.bg_color = Color(0.99, 0.96, 0.88)
	_row_style.border_color = Color(0.62, 0.52, 0.36)
	_row_style.set_border_width_all(1)
	_row_style.set_corner_radius_all(4)
	_row_style.set_content_margin_all(10)


func show_findings(session: GameSession, case_id: StringName, editable: bool) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_remove_buttons.clear()
	_clear_button = null
	var content := session.content
	var record := session.findings(case_id)

	_add_label("Pages collected (%d)" % record.evidence.size(), 22, INK)
	if record.evidence.is_empty():
		_add_label("None yet. Open a book and press \"Add to findings\" on any page you want to show.", 19, MUTED_INK)
	for page_id in record.evidence:
		var book := content.book(content.book_of_page(page_id))
		var page := content.page(page_id)
		if book == null or page == null:
			continue
		var heading := page.heading if not page.heading.is_empty() else "Untitled page"
		var body := page.body.replace("\n\n", " ").replace("\n", " ")
		var preview := body if body.length() <= PREVIEW_LENGTH else body.left(PREVIEW_LENGTH).strip_edges() + "..."
		var row := _add_row()
		_add_label("%s: %s (page %d)" % [book.title, heading, book.index_of_page(page_id) + 1], 20, INK, row)
		_add_label(preview, 18, MUTED_INK, row)
		if editable:
			var remove := _add_button("Remove", "Remove %s from findings" % heading, row)
			remove.pressed.connect(remove_requested.emit.bind(page_id))
			_remove_buttons[page_id] = remove

	_add_label("Place", 22, INK)
	if not record.has_location():
		_add_label("None chosen yet. Open the map, select a place and press \"Use in findings\".", 19, MUTED_INK)
		return
	var map := content.map(record.map_id)
	var pin := map.pin(record.pin_id) if map else null
	if pin == null:
		return
	var place_row := _add_row()
	var region := " (%s)" % pin.region if not pin.region.is_empty() else ""
	_add_label("%s%s, on %s" % [pin.label, region, map.title], 20, INK, place_row)
	if editable:
		_clear_button = _add_button("Clear place", "Clear %s from findings" % pin.label, place_row)
		_clear_button.pressed.connect(clear_location_requested.emit)


func remove_button(page_id: StringName) -> Button:
	return _remove_buttons.get(page_id)


func clear_button() -> Button:
	return _clear_button


## All text currently shown, for checks that nothing unearned is displayed.
func displayed_text() -> String:
	var parts: PackedStringArray = []
	_collect_text(self, parts)
	return "\n".join(parts)


func _collect_text(node: Node, parts: PackedStringArray) -> void:
	for child in node.get_children():
		if child is Label:
			parts.append((child as Label).text)
		elif child is Button:
			parts.append((child as Button).text)
		_collect_text(child, parts)


func _add_row() -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _row_style)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	return box


func _add_label(text: String, font_size: int, colour: Color, parent: Control = self) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	parent.add_child(label)
	return label


func _add_button(text: String, accessible: String, parent: Control) -> Button:
	var button := Button.new()
	button.text = text
	button.accessibility_name = accessible
	button.custom_minimum_size = Vector2(170, 64)
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	parent.add_child(button)
	return button
