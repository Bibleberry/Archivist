class_name FindingsSummary
extends VBoxContainer
## A readable summary of one inquiry's findings: each collected page (book title,
## page heading and number, and the opening of its text), each Scripture passage (its
## reference and its text, which can be shown in full), each face of an artifact (a
## small picture, the artifact and the face, and any writing on it) and the proposed
## place. An inquiry that names no place shows the place section only if one was
## added anyway. Shown read-only to the visitor, and editable (Remove / Clear) in the
## notebook, where a passage can also be opened in the Bible, and a face looked at
## again, when the office allows it.
## It reads the session to render and only emits requests; it changes nothing.

## `evidence_id` is a page ID, an artifact view ID or a canonical Scripture reference.
signal remove_requested(evidence_id: StringName)
## "Look again" on a collected face of an artifact.
signal look_requested(view_id: StringName)
signal clear_location_requested
## "Read in the Bible" on a collected passage.
signal read_passage_requested(passage_id: StringName)

const PREVIEW_LENGTH := 170
const INK := Color(0.13, 0.1, 0.07)
const MUTED_INK := Color(0.38, 0.28, 0.18)

var _remove_buttons: Dictionary[StringName, Button] = {}
var _read_buttons: Dictionary[StringName, Button] = {}
var _look_buttons: Dictionary[StringName, Button] = {}
var _expand_buttons: Dictionary[StringName, Button] = {}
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


## `can_read`: offer "Read in the Bible" on each passage and "Look again" on each
## face (the notebook at the desk).
func show_findings(session: GameSession, case_id: StringName, editable: bool, can_read := false) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_remove_buttons.clear()
	_read_buttons.clear()
	_look_buttons.clear()
	_expand_buttons.clear()
	_clear_button = null
	var content := session.content
	var record := session.findings(case_id)

	_add_label("Evidence collected (%d)" % record.evidence.size(), 22, INK)
	if record.evidence.is_empty():
		_add_label("None yet. Open a book and press \"Add to findings\" on any page you want to show, select verses in the Bible, or add the face of something you are looking at closely.", 19, MUTED_INK)
	for page_id in record.evidence:
		if ScriptureCorpus.is_reference(page_id):
			_add_passage(content, page_id, editable, can_read and session.is_available(content.scripture_volume_id))
			continue
		if String(page_id).begins_with("view_"):
			_add_face(content, page_id, editable, can_read)
			continue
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

	var inquiry := content.inquiry(case_id)
	if inquiry and not inquiry.needs_location() and not record.has_location():
		return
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


func remove_button(evidence_id: StringName) -> Button:
	return _remove_buttons.get(evidence_id)


func read_button(passage_id: StringName) -> Button:
	return _read_buttons.get(passage_id)


func look_button(view_id: StringName) -> Button:
	return _look_buttons.get(view_id)


## A face of an artifact: its small picture, which artifact and face it is, and any
## writing transcribed from it.
func _add_face(content: LibraryLoader.Result, view_id: StringName, editable: bool, can_look: bool) -> void:
	var artifact := content.artifact(content.artifact_of_view(view_id))
	var face := artifact.view(view_id) if artifact else null
	if face == null:
		return
	var row := _add_row()
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	row.add_child(line)
	var picture := TextureRect.new()
	picture.custom_minimum_size = Vector2(96, 72)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var image := face.thumbnail if not face.thumbnail.is_empty() else face.artwork
	picture.texture = load(image) as Texture2D if not image.is_empty() else null
	line.add_child(picture)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(words)
	_add_label("%s: %s" % [artifact.title, face.label], 20, INK, words)
	if not face.transcription.is_empty():
		_add_label(face.transcription, 18, MUTED_INK, words)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(buttons)
	var what := "the %s of %s" % [face.label.to_lower(), artifact.title]
	if can_look:
		var look := _add_button("Look again", "Look closely at %s again" % what, buttons)
		look.pressed.connect(look_requested.emit.bind(view_id))
		_look_buttons[view_id] = look
	if editable:
		var remove := _add_button("Remove", "Remove %s from findings" % what, buttons)
		remove.pressed.connect(remove_requested.emit.bind(view_id))
		_remove_buttons[view_id] = remove
	if buttons.get_child_count() == 0:
		buttons.queue_free()


func expand_button(passage_id: StringName) -> Button:
	return _expand_buttons.get(passage_id)


## A Scripture passage: its reference, then its text (the opening, or all of it).
func _add_passage(content: LibraryLoader.Result, passage_id: StringName, editable: bool, can_read: bool) -> void:
	var corpus := content.scripture()
	var passage := corpus.resolve(passage_id) if corpus else null
	if passage == null or not passage.is_valid():
		return
	var row := _add_row()
	_add_label("%s (%s)" % [passage.label(), corpus.short_title], 20, INK, row)
	var full := passage_text(passage)
	var short := full if full.length() <= PREVIEW_LENGTH else full.left(PREVIEW_LENGTH).strip_edges() + "..."
	var text := _add_label(short, 18, MUTED_INK, row)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(buttons)
	if short != full:
		var expand := _add_button("Show all", "Show all of %s" % passage.label(), buttons)
		expand.toggle_mode = true
		expand.toggled.connect(func(on: bool) -> void:
			text.text = full if on else short
			expand.text = "Show less" if on else "Show all")
		_expand_buttons[passage_id] = expand
	if can_read:
		var read := _add_button("Read in the Bible", "Open the Bible at %s" % passage.label(), buttons)
		read.custom_minimum_size.x = 220
		read.pressed.connect(read_passage_requested.emit.bind(passage_id))
		_read_buttons[passage_id] = read
	if editable:
		var remove := _add_button("Remove", "Remove %s from findings" % passage.label(), buttons)
		remove.pressed.connect(remove_requested.emit.bind(passage_id))
		_remove_buttons[passage_id] = remove
	if buttons.get_child_count() == 0:
		buttons.queue_free()


## A passage's words as plain text, each verse after its number. An omitted verse
## shows its number and the edition's note in brackets.
static func passage_text(passage: ScriptureCorpus.Passage) -> String:
	var parts: PackedStringArray = []
	for verse in range(passage.first, passage.last + 1):
		var data := passage.verse_data(verse)
		var words: String = data.get("text", "")
		if data.get("omitted", false):
			words = "[%s]" % ScriptureCorpus.note_text(data)
		parts.append("%d %s" % [verse, words.replace("\n", " ")])
	return " ".join(parts)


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
