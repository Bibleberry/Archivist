class_name ScriptureReader
extends OfficeSheet
## The office Bible, open for reading: one chapter at a time, every verse of it, in
## a scrolling column. Modal like the other close-ups (see OfficeSheet).
##
## Getting about: "Books & chapters" opens a picker (Old or New Testament, then a
## book, a chapter, and optionally a verse to go straight to); the footer goes to the
## previous or next chapter, across the end of one book into the next; A− and A+
## change the text size. Page Up and Page Down change chapter, arrow keys move from
## verse to verse, Escape closes the picker, then a selection, then the Bible.
##
## Collecting. Only while the owner enables it (`set_selectable`: an inquiry is
## selected for research) can verses be selected: press a verse to select it, press
## another in the same chapter to select the whole range between them, press the
## first verse again to go back to it alone (or, alone, to clear it). The selection
## bar names the passage ("Matthew 2:22–23") and offers "Add to findings" (or "In
## findings: remove" for a passage already collected) and "Clear". With no inquiry,
## reading is just reading: verses are not selectable and nothing is collected.
##
## Like BookReader it presents and requests only. It never decides what is evidence,
## never marks anything the player has not collected themselves (`set_marked` shows
## the passages already in the current inquiry's findings) and never records
## anything: the office records the reading position and the chapters read.
##
## "Compare" (`compare_requested`) asks to set the chapter beside another source. It is
## shown only when the office offers it (`set_compare_offered`): comparison is done at
## the working board with what lies on the desk, so opening resets it to not offered. The
## same reader runs embedded in a comparison pane (`set_embedded`), with narrower
## controls and no inquiry line, the comparison naming the inquiry once for both panes.

## The chapter shown changed; `verse_id` is the verse now at the top of the page.
signal location_changed(verse_id: StringName)
## The selected passage changed (&"" when nothing is selected).
signal selection_changed(passage_id: StringName)
## "Add to findings" / "In findings: remove" for the selected passage.
signal collect_toggled(passage_id: StringName)
## The player asked to put research towards another open inquiry.
signal switch_inquiry_requested
## "Compare": set this chapter beside another source.
signal compare_requested(verse_id: StringName)

const COLLECT_TEXT := "Add to findings"
const COLLECTED_TEXT := "In findings: remove"
const BODY_FONT_SIZES: PackedInt32Array = [20, 24, 28, 32, 38]
const DEFAULT_FONT_STEP := 1
## Steps from DEFAULT_FONT_STEP for the player's reading text preference (Build 022);
## see BookReader.text_offset.
static var text_offset := 0
## Movement (in canvas pixels) beyond which a press is a scroll, not a tap.
const TAP_SLOP := 12.0
const TESTAMENTS := {"old": "Old Testament", "new": "New Testament"}
const SELECTED_FILL := Color(0.98, 0.9, 0.62)
const SELECTED_EDGE := Color(0.62, 0.43, 0.08)
const MARKED_EDGE := Color(0.2, 0.42, 0.28)
const VERSE_NUMBER_INK := Color(0.55, 0.3, 0.12)
const HEADING_INK := Color(0.35, 0.22, 0.12)


## One verse on the page: pressed (tap, click, Enter) to select it.
class VerseRow:
	extends PanelContainer

	signal activated(verse: int)

	var verse := 0
	var selectable := true
	var text_label: RichTextLabel
	var _pressed_at := Vector2.INF

	func _init(number: int) -> void:
		verse = number
		name = "Verse_%d" % number
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_PASS
		text_label = RichTextLabel.new()
		text_label.bbcode_enabled = true
		text_label.fit_content = true
		text_label.scroll_active = false
		text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_label.selection_enabled = false
		text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(text_label)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressed_at = event.global_position
			else:
				var tap: bool = _pressed_at.distance_to(event.global_position) <= ScriptureReader.TAP_SLOP
				_pressed_at = Vector2.INF
				if tap:
					accept_event()
					activated.emit(verse)
		elif event.is_action_pressed("ui_accept"):
			accept_event()
			activated.emit(verse)

	func _draw() -> void:
		if has_focus(true):
			draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2), Color(0.12, 0.25, 0.6), false, 2.0)


var _book: BookData
var _corpus: ScriptureCorpus
var _book_key := ""
var _chapter := 1
var _font_step := DEFAULT_FONT_STEP
var _rows: Dictionary[int, VerseRow] = {}
var _selectable := false
var _anchor := 0
var _first := 0
var _last := 0
var _marked: Dictionary[int, bool] = {}
var _scroll_target := 0
var _settle_frames := 0
## The reading position: the verse chosen, or the top verse once the reader scrolls.
var _place := 1
var _scrolling_to_target := false
var _picker_testament := "old"
var _picker_book := ""
var _picker_chapter := 0

var _contents_button: Button
var _compare_button: Button
var _compare_offered := false
var _smaller_button: Button
var _larger_button: Button
var _selection_bar: HBoxContainer
var _selection_label: Label
var _collect_button: Button
var _clear_button: Button
var _inquiry_row: HBoxContainer
var _inquiry_label: Label
var _switch_button: Button
var _chapter_footer: HBoxContainer
var _previous_button: Button
var _next_button: Button
var _picker: VBoxContainer
var _picker_title: Label
var _testament_buttons: Dictionary[String, Button] = {}
var _picker_back: Button
var _picker_grid: GridContainer
var _picker_scroll: ScrollContainer
var _picker_buttons: Dictionary[String, Button] = {}
var _row_styles: Dictionary[String, StyleBoxFlat] = {}


func _ready() -> void:
	super()
	# Made in code, not placed in a scene: fill the office.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.follow_focus = true
	var header := _close_button.get_parent() as HBoxContainer
	_contents_button = _make_button("Books & chapters", "Choose a book, chapter or verse", 210)
	_contents_button.pressed.connect(toggle_picker)
	header.add_child(_contents_button)
	_smaller_button = _make_button("A−", "Smaller text", 80)
	_smaller_button.pressed.connect(_change_font_step.bind(-1))
	header.add_child(_smaller_button)
	_larger_button = _make_button("A+", "Larger text", 80)
	_larger_button.pressed.connect(_change_font_step.bind(1))
	header.add_child(_larger_button)
	add_to_group(&"text_scaled")
	_font_step = standard_font_step()
	_smaller_button.disabled = _font_step == 0
	_larger_button.disabled = _font_step == BODY_FONT_SIZES.size() - 1
	_compare_button = _make_button("Compare", "Compare this chapter with another source, side by side", 150)
	_compare_button.name = "CompareButton"
	_compare_button.tooltip_text = "Set this chapter beside another source"
	_compare_button.pressed.connect(func() -> void:
		if is_open() and not embedded and _compare_offered:
			compare_requested.emit(position_id()))
	header.add_child(_compare_button)
	header.move_child(_close_button, -1)
	for button: Button in [_contents_button, _smaller_button, _larger_button, _compare_button]:
		button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	var layout := _scroll.get_parent() as VBoxContainer
	_build_picker(layout)

	_selection_bar = HBoxContainer.new()
	_selection_bar.name = "SelectionBar"
	_selection_bar.add_theme_constant_override("separation", 10)
	layout.add_child(_selection_bar)
	_selection_label = Label.new()
	_selection_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selection_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_selection_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_selection_label.add_theme_font_size_override("font_size", 21)
	_selection_label.add_theme_color_override("font_color", INK)
	_selection_bar.add_child(_selection_label)
	_collect_button = _make_button(COLLECT_TEXT, "", 240)
	_collect_button.toggle_mode = true
	_collect_button.pressed.connect(_on_collect_pressed)
	_selection_bar.add_child(_collect_button)
	_clear_button = _make_button("Clear", "Clear the selection", 130)
	_clear_button.pressed.connect(clear_selection)
	_selection_bar.add_child(_clear_button)
	_selection_bar.hide()

	# The footer: previous chapter, the inquiry research goes to (with Switch), next
	# chapter. While verses are selected, the selection bar above it takes over from
	# the chapter buttons (a new chapter would clear the selection anyway).
	_chapter_footer = HBoxContainer.new()
	_chapter_footer.name = "Footer"
	_chapter_footer.add_theme_constant_override("separation", 10)
	layout.add_child(_chapter_footer)
	_previous_button = _make_button("", "", 210)
	_previous_button.pressed.connect(previous_chapter)
	_chapter_footer.add_child(_previous_button)
	_inquiry_row = HBoxContainer.new()
	_inquiry_row.name = "InquiryRow"
	_inquiry_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inquiry_row.add_theme_constant_override("separation", 10)
	_chapter_footer.add_child(_inquiry_row)
	_inquiry_label = Label.new()
	_inquiry_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inquiry_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_inquiry_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_inquiry_label.add_theme_font_size_override("font_size", 19)
	_inquiry_label.add_theme_color_override("font_color", Color(0.2, 0.3, 0.24))
	_inquiry_row.add_child(_inquiry_label)
	_switch_button = _make_button("Switch inquiry", "Put research towards another open inquiry", 170)
	_switch_button.custom_minimum_size.y = 56
	_switch_button.pressed.connect(func() -> void: switch_inquiry_requested.emit())
	_inquiry_row.add_child(_switch_button)
	_inquiry_label.hide()
	_switch_button.hide()
	_next_button = _make_button("", "", 210)
	_next_button.pressed.connect(next_chapter)
	_chapter_footer.add_child(_next_button)
	for button: Button in [_previous_button, _next_button]:
		button.custom_minimum_size.y = 56
	resized.connect(_layout_picker_grid)
	_scroll.get_v_scroll_bar().value_changed.connect(_on_scrolled)
	set_process(false)


# --- Opening and closing -------------------------------------------------------------

## Opens the volume at `verse_id` (a single-verse reference; its chapter is shown with
## that verse at the top), or at Genesis 1 when it is empty or not a verse.
func open_volume(book: BookData, verse_id: StringName = &"", back_label := "Back to desk", back_to := "the desk") -> void:
	_book = book
	_corpus = book.scripture
	set_compare_offered(false)
	_close_button.text = back_label
	_close_button.tooltip_text = "Close and go back to %s" % back_to
	_close_button.accessibility_name = "Close the Bible and go back to %s" % back_to
	_present("", "The Holy Bible (%s 1901)" % book.scripture.short_title)
	_marked.clear()
	_selectable = false
	var place := _corpus.resolve(verse_id)
	if place.is_valid():
		_show_chapter(place.book.key, place.chapter, place.first)
	else:
		_show_chapter(_corpus.books[0].key, 1, 1)
	_hide_picker()
	_focus_default(_next_button)


func close() -> void:
	if not is_open():
		return
	_hide_picker()
	super()


## Embedded in a comparison pane: no Compare or way back of its own, no inquiry line,
## and narrower picker buttons so everything fits half the screen.
func set_embedded(on: bool) -> void:
	super(on)
	_compare_button.visible = not on and _compare_offered
	# The row stays, empty, as the spacer between the chapter buttons.
	_inquiry_label.visible = _inquiry_label.visible and not on
	_switch_button.visible = _switch_button.visible and not on
	for button: Button in _testament_buttons.values():
		button.custom_minimum_size.x = 160.0 if on else 210.0
	_picker_back.custom_minimum_size.x = 120.0 if on else 220.0
	_picker_back.text = "Back" if on else "Back to reading"


## Hides the Bible without `closed`: the office has set its chapter beside another
## source, and will open it again when the comparison closes.
func dismiss() -> void:
	_hide_picker()
	hide()


func compare_button() -> Button:
	return _compare_button


## Offers "Compare" (true) for the chapter now open, or withdraws it.
func set_compare_offered(on: bool) -> void:
	_compare_offered = on
	if _compare_button:
		_compare_button.visible = on and not embedded


func is_open() -> bool:
	return visible and _book != null


func volume_id() -> StringName:
	return _book.id if _book else &""


## [book key, chapter] of the chapter shown.
func current_chapter() -> Array:
	return [_book_key, _chapter]


## "Matthew 2".
func chapter_title() -> String:
	return _title.text


## The reading position to keep, as a single-verse reference: the verse gone to (from
## the picker, or the first of a chapter), or, once the player scrolls, the verse at
## the top of the page.
func position_id() -> StringName:
	return ScriptureCorpus.make_id(_book_key, _chapter, _place) if _book else &""


func _on_scrolled(_value: float) -> void:
	if _scrolling_to_target or _settle_frames > 0 or _rows.is_empty():
		return
	for verse: int in _rows:
		var row := _rows[verse]
		if row.position.y + row.size.y > _scroll.scroll_vertical + 2:
			_place = verse
			return


# --- Navigation ------------------------------------------------------------------------

## Shows a chapter with `verse` at the top of the page. Returns false for a chapter
## the edition does not have.
func go_to(book_key: String, chapter: int, verse := 1) -> bool:
	if _corpus == null or _corpus.book(book_key) == null or chapter < 1 or chapter > _corpus.book(book_key).chapter_count():
		return false
	_hide_picker()
	_show_chapter(book_key, chapter, clampi(verse, 1, _corpus.book(book_key).verse_count(chapter)))
	location_changed.emit(position_id())
	return true


func next_chapter() -> bool:
	return _step_chapter(1)


func previous_chapter() -> bool:
	return _step_chapter(-1)


func _step_chapter(step: int) -> bool:
	var target := _corpus.adjacent_chapter(_book_key, _chapter, step) if _corpus else []
	if target.is_empty():
		return false
	return go_to(target[0], target[1])


# --- Selection ------------------------------------------------------------------------

## Whether verses can be selected (an inquiry is selected for research). Turning it
## off clears any selection.
func set_selectable(enabled: bool) -> void:
	_selectable = enabled
	if not enabled and _first > 0:
		_set_selection(0, 0, 0)
	for row: VerseRow in _rows.values():
		_style_row(row)


func is_selectable() -> bool:
	return _selectable


## A press on a verse (tap, click or Enter), as described in the class notes.
func press_verse(verse: int) -> bool:
	var row: VerseRow = _rows.get(verse)
	if not _selectable or row == null:
		return false
	if _first == 0:
		if not row.selectable:
			return false
		_set_selection(verse, verse, verse)
	elif verse == _anchor:
		if _first == _last:
			_set_selection(0, 0, 0)
		else:
			_set_selection(_anchor, _anchor, _anchor)
	else:
		_set_selection(_anchor, mini(_anchor, verse), maxi(_anchor, verse))
	return true


## Selects a passage in the chapter shown (going to its chapter first when another is
## shown). Returns false when selection is off or the reference is not a passage.
func select_passage(passage_id: StringName) -> bool:
	var passage := _corpus.resolve(passage_id) if _corpus else null
	if not _selectable or passage == null or not passage.is_valid():
		return false
	if passage.book.key != _book_key or passage.chapter != _chapter:
		go_to(passage.book.key, passage.chapter, passage.first)
	_set_selection(passage.first, passage.first, passage.last)
	return true


func clear_selection() -> void:
	if _first > 0:
		_set_selection(0, 0, 0)


## The selected passage's canonical reference, or &"".
func selection_id() -> StringName:
	return ScriptureCorpus.make_id(_book_key, _chapter, _first, _last) if _first > 0 else &""


func selection_label() -> String:
	return _selection_label.text if _selection_bar.visible else ""


## Shows the collect control's state for the selected passage, as the owner decides.
func set_collect_state(available: bool, collected: bool) -> void:
	_collect_button.visible = available
	_collect_button.set_pressed_no_signal(collected)
	_collect_button.text = COLLECTED_TEXT if collected else COLLECT_TEXT
	var label := _corpus.resolve(selection_id()).label() if _first > 0 else "the selection"
	_collect_button.accessibility_name = ("Remove %s from findings" if collected else "Add %s to findings") % label


## Marks the verses of the chapter shown that are in the current inquiry's findings
## (the player's own collecting; nothing else is ever marked).
func set_marked(passages: Array[ScriptureCorpus.Passage]) -> void:
	_marked.clear()
	for passage in passages:
		if passage.book.key == _book_key and passage.chapter == _chapter:
			for verse in range(passage.first, passage.last + 1):
				_marked[verse] = true
	for row: VerseRow in _rows.values():
		_style_row(row)


func is_marked(verse: int) -> bool:
	return _marked.has(verse)


## Names the inquiry research goes to, as in BookReader.
func set_inquiry_state(title: String, open_count: int, also_in: PackedStringArray = []) -> void:
	_inquiry_label.visible = open_count > 0 and not embedded
	var text := ("Findings for: %s" % title) if not title.is_empty() else "No inquiry selected for research"
	if not also_in.is_empty():
		text += " (also in %s)" % ", ".join(also_in)
	_inquiry_label.text = text
	_inquiry_label.tooltip_text = text
	_switch_button.visible = (open_count > 1 or (open_count == 1 and title.is_empty())) and not embedded
	_inquiry_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if _previous_button.visible else HORIZONTAL_ALIGNMENT_LEFT
	_switch_button.text = "Switch inquiry" if not title.is_empty() else "Choose inquiry"


func inquiry_text() -> String:
	return _inquiry_label.text if _inquiry_label.visible else ""


# --- Access for the office and tests ------------------------------------------------------

func verse_row(verse: int) -> Control:
	return _rows.get(verse)


func verse_count() -> int:
	return _rows.size()


func collect_button() -> Button:
	return _collect_button


func is_collect_shown() -> bool:
	return _selection_bar.visible and _collect_button.visible


func is_collect_selected() -> bool:
	return _collect_button.button_pressed


func clear_button() -> Button:
	return _clear_button


func switch_button() -> Button:
	return _switch_button


func contents_button() -> Button:
	return _contents_button


func previous_button() -> Button:
	return _previous_button


func next_button() -> Button:
	return _next_button


func larger_button() -> Button:
	return _larger_button


func smaller_button() -> Button:
	return _smaller_button


func font_size() -> int:
	return BODY_FONT_SIZES[_font_step]


func is_picker_open() -> bool:
	return _picker.visible


## The picker's button for a book key, "chapter:N" or "verse:N" (null if not shown).
func picker_button(key: String) -> Button:
	return _picker_buttons.get(key) if _picker.visible else null


func testament_button(testament: String) -> Button:
	return _testament_buttons.get(testament)


func picker_title() -> String:
	return _picker_title.text if _picker.visible else ""


func scroll_container() -> ScrollContainer:
	return _scroll


# --- The page --------------------------------------------------------------------------

func _show_chapter(book_key: String, chapter: int, top_verse: int) -> void:
	var holder := _corpus.book(book_key)
	_book_key = book_key
	_chapter = chapter
	_anchor = 0
	_first = 0
	_last = 0
	_selection_bar.hide()
	_marked.clear()
	_title.text = _corpus.chapter_label(book_key, chapter)
	clear_body()
	_rows.clear()
	var verses: Array = holder.chapters[chapter - 1]
	for data: Dictionary in verses:
		for heading: Dictionary in data.get("before", []):
			_add_heading(heading)
		var row := VerseRow.new(int(data["v"]))
		row.selectable = not data.get("omitted", false)
		row.activated.connect(_on_row_activated)
		if data.get("para", false) and int(data["v"]) > 1:
			row.set_meta("para", true)
		body.add_child(row)
		_rows[row.verse] = row
		_render_row(row, data)
		_style_row(row)
	_update_footer()
	_place = top_verse
	_scroll_target = top_verse
	_settle_frames = 3
	_scroll.scroll_vertical = 0
	set_process(true)
	selection_changed.emit(&"")


func _add_heading(heading: Dictionary) -> void:
	var label := Label.new()
	label.text = heading["text"]
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", HEADING_INK)
	var base := BODY_FONT_SIZES[_font_step]
	label.add_theme_font_size_override("font_size", base + 4 if heading["kind"] == "division" else base - 2)
	label.set_meta("heading", heading["kind"])
	body.add_child(label)


func _render_row(row: VerseRow, data: Dictionary) -> void:
	var font_px := BODY_FONT_SIZES[_font_step]
	var label := row.text_label
	for kind: String in ["normal_font_size", "italics_font_size", "bold_font_size", "bold_italics_font_size"]:
		label.add_theme_font_size_override(kind, font_px)
	label.add_theme_color_override("default_color", INK)
	var number := "[color=#%s][font_size=%d]%d[/font_size][/color]  " % [VERSE_NUMBER_INK.to_html(false), int(font_px * 0.72), row.verse]
	var words: String
	if data.get("omitted", false):
		words = "[color=#%s][i]Not in the text of this edition.[/i] %s[/color]" % [MUTED_INK.to_html(false), _escape(ScriptureCorpus.note_text(data))]
		row.set_meta("spoken", "Verse %d, not in the text of this edition. Note: %s" % [row.verse, ScriptureCorpus.note_text(data)])
	else:
		words = _marked_up(data["text"], data.get("italic", []))
		row.set_meta("spoken", "Verse %d: %s" % [row.verse, (data["text"] as String).replace("\n", " ")])
	if data.get("poetry", false):
		words = words.replace("\n", "\n    ")
	label.text = number + words


## The verse text as BBCode: supplied words in italics, everything else literal.
static func _marked_up(text: String, spans: Array) -> String:
	var out := ""
	var at := 0
	for span: Array in spans:
		var start := int(span[0])
		var length := int(span[1])
		out += _escape(text.substr(at, start - at)) + "[i]" + _escape(text.substr(start, length)) + "[/i]"
		at = start + length
	return out + _escape(text.substr(at))


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")


func _style_row(row: VerseRow) -> void:
	var key := "plain"
	if _first > 0 and row.verse >= _first and row.verse <= _last:
		key = "selected"
	elif _marked.has(row.verse):
		key = "marked"
	var para := row.has_meta("para")
	row.add_theme_stylebox_override("panel", _row_style(key, para))
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _selectable and row.selectable else Control.CURSOR_ARROW
	var spoken: String = row.get_meta("spoken", "")
	if key == "selected":
		spoken = "Selected. " + spoken
	elif key == "marked":
		spoken = "In findings. " + spoken
	row.accessibility_name = spoken


func _row_style(key: String, para: bool) -> StyleBoxFlat:
	var cache_key := "%s:%s" % [key, para]
	if _row_styles.has(cache_key):
		return _row_styles[cache_key]
	var box := StyleBoxFlat.new()
	box.content_margin_left = 14
	box.content_margin_right = 10
	box.content_margin_top = 14 if para else 3
	box.content_margin_bottom = 3
	box.draw_center = false
	match key:
		"selected":
			box.draw_center = true
			box.bg_color = SELECTED_FILL
			box.border_color = SELECTED_EDGE
			box.border_width_left = 6
			box.set_corner_radius_all(3)
		"marked":
			box.border_color = MARKED_EDGE
			box.border_width_left = 6
	_row_styles[cache_key] = box
	return box


func _set_selection(anchor: int, first: int, last: int) -> void:
	_anchor = anchor
	_first = first
	_last = last
	for row: VerseRow in _rows.values():
		_style_row(row)
	_selection_bar.visible = _first > 0
	_previous_button.visible = _first == 0
	_next_button.visible = _first == 0
	_inquiry_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if _first == 0 else HORIZONTAL_ALIGNMENT_LEFT
	if _first > 0:
		_keep_in_view.call_deferred(_last if _last != _anchor else _first)
		var passage := _corpus.resolve(selection_id())
		_selection_label.text = "%s (%s)" % [passage.label(), _corpus.short_title]
		_selection_label.tooltip_text = _selection_label.text
	selection_changed.emit(selection_id())


## Once the selection bar has taken its room, the verse just pressed stays in sight.
func _keep_in_view(verse: int) -> void:
	await get_tree().process_frame
	var row: VerseRow = _rows.get(verse)
	if row and is_instance_valid(row) and row.is_inside_tree():
		_scroll.ensure_control_visible(row)


func _on_row_activated(verse: int) -> void:
	press_verse(verse)


func _on_collect_pressed() -> void:
	_collect_button.set_pressed_no_signal(not _collect_button.button_pressed)
	if _first > 0:
		collect_toggled.emit(selection_id())


func _update_footer() -> void:
	var before := _corpus.adjacent_chapter(_book_key, _chapter, -1)
	var after := _corpus.adjacent_chapter(_book_key, _chapter, 1)
	_previous_button.disabled = before.is_empty()
	_next_button.disabled = after.is_empty()
	_previous_button.text = "← %s" % _corpus.chapter_label(before[0], before[1]) if not before.is_empty() else "Beginning"
	_next_button.text = "%s →" % _corpus.chapter_label(after[0], after[1]) if not after.is_empty() else "End"
	_previous_button.accessibility_name = "Previous chapter: %s" % _previous_button.text.trim_prefix("← ") if not before.is_empty() else "No earlier chapter"
	_next_button.accessibility_name = "Next chapter: %s" % _next_button.text.trim_suffix(" →") if not after.is_empty() else "No later chapter"
	_keep_focus_usable()


## Waits for the verses to be laid out, then scrolls the target verse to the top.
func _process(_delta: float) -> void:
	if _settle_frames <= 0:
		set_process(false)
		return
	_settle_frames -= 1
	var row: VerseRow = _rows.get(_scroll_target)
	_scrolling_to_target = true
	_scroll.scroll_vertical = 0 if row == null or _scroll_target <= 1 else int(row.position.y)
	_scrolling_to_target = false


static func standard_font_step() -> int:
	return clampi(DEFAULT_FONT_STEP + text_offset, 0, BODY_FONT_SIZES.size() - 1)


## The reading preference changed: back to the standard step for it.
func apply_text_offset() -> void:
	_change_font_step(standard_font_step() - _font_step)


func _change_font_step(delta: int) -> void:
	var keep := position_id()
	_font_step = clampi(_font_step + delta, 0, BODY_FONT_SIZES.size() - 1)
	_smaller_button.disabled = _font_step == 0
	_larger_button.disabled = _font_step == BODY_FONT_SIZES.size() - 1
	if _book == null:
		return
	var verses: Array = _corpus.book(_book_key).chapters[_chapter - 1]
	for row: VerseRow in _rows.values():
		_render_row(row, verses[row.verse - 1])
		_style_row(row)
	var base := BODY_FONT_SIZES[_font_step]
	for child in body.get_children():
		if child is Label and child.has_meta("heading"):
			(child as Label).add_theme_font_size_override("font_size", base + 4 if child.get_meta("heading") == "division" else base - 2)
	_scroll_target = _corpus.resolve(keep).first if _corpus.resolve(keep).is_valid() else 1
	_place = _scroll_target
	_settle_frames = 3
	set_process(true)
	_keep_focus_usable()


# --- The picker --------------------------------------------------------------------------

func _build_picker(layout: VBoxContainer) -> void:
	_picker = VBoxContainer.new()
	_picker.name = "Picker"
	_picker.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_picker.add_theme_constant_override("separation", 10)
	layout.add_child(_picker)
	layout.move_child(_picker, _scroll.get_index())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_picker.add_child(row)
	for testament: String in TESTAMENTS:
		var button := _make_button(TESTAMENTS[testament], "Books of the %s" % TESTAMENTS[testament], 210)
		button.toggle_mode = true
		button.pressed.connect(_show_books.bind(testament))
		row.add_child(button)
		_testament_buttons[testament] = button
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	_picker_back = _make_button("Back to reading", "Close the list and go back to the chapter", 220)
	_picker_back.pressed.connect(_hide_picker)
	row.add_child(_picker_back)
	_picker_title = Label.new()
	_picker_title.add_theme_font_size_override("font_size", 22)
	_picker_title.add_theme_color_override("font_color", HEADING_INK)
	_picker_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_picker.add_child(_picker_title)
	_picker_scroll = ScrollContainer.new()
	_picker_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_picker_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	_picker_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_picker_scroll.follow_focus = true
	_picker.add_child(_picker_scroll)
	_picker_grid = GridContainer.new()
	_picker_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker_grid.add_theme_constant_override("h_separation", 8)
	_picker_grid.add_theme_constant_override("v_separation", 8)
	_picker_scroll.add_child(_picker_grid)
	_picker.hide()


func toggle_picker() -> void:
	if _picker.visible:
		_hide_picker()
	else:
		open_picker()


## Opens the picker at the books of the testament being read.
func open_picker() -> bool:
	if not is_open():
		return false
	_picker.show()
	_scrolling_to_target = true
	_scroll.hide()
	_scrolling_to_target = false
	_selection_bar.hide()
	_chapter_footer.hide()
	_contents_button.set_pressed_no_signal(true)
	_show_books(_corpus.book(_book_key).testament)
	return true


## Book key of the picker's chosen book, then a chapter, then a verse: each step is a
## press on the matching picker button (see picker_button).
func _show_books(testament: String) -> void:
	_picker_testament = testament
	_picker_book = ""
	for key: String in _testament_buttons:
		_testament_buttons[key].set_pressed_no_signal(key == testament)
	_picker_title.text = "%s: choose a book" % TESTAMENTS[testament]
	_clear_picker_grid()
	for holder in _corpus.books_of(testament):
		var button := _picker_button(holder.name, "Open %s" % holder.name, 190)
		button.pressed.connect(_show_chapters.bind(holder.key))
		_picker_buttons[holder.key] = button
	_layout_picker_grid()
	_focus_picker(_picker_buttons.get(_book_key))


func _show_chapters(book_key: String) -> void:
	var holder := _corpus.book(book_key)
	_picker_book = book_key
	_picker_title.text = "%s: choose a %s" % [holder.name, "psalm" if holder.chapter_label == "Psalm" else "chapter"]
	_clear_picker_grid()
	var back := _picker_button("← Books", "Back to the books of the %s" % TESTAMENTS[holder.testament], 150)
	back.pressed.connect(_show_books.bind(holder.testament))
	_picker_buttons["books"] = back
	for chapter in range(1, holder.chapter_count() + 1):
		var button := _picker_button(str(chapter), "%s %d" % [holder.chapter_label, chapter], 72)
		button.pressed.connect(_show_verses.bind(book_key, chapter))
		_picker_buttons["chapter:%d" % chapter] = button
	_layout_picker_grid()
	_focus_picker(_picker_buttons.get("chapter:%d" % _chapter) if book_key == _book_key else _picker_buttons.get("chapter:1"))


func _show_verses(book_key: String, chapter: int) -> void:
	var holder := _corpus.book(book_key)
	_picker_chapter = chapter
	_picker_title.text = "%s: read from the start, or choose a verse" % _corpus.chapter_label(book_key, chapter)
	_clear_picker_grid()
	var back := _picker_button("← %s" % ("Psalms" if holder.chapter_label == "Psalm" else "Chapters"), "Back to the chapters of %s" % holder.name, 150)
	back.pressed.connect(_show_chapters.bind(book_key))
	_picker_buttons["chapters"] = back
	var whole := _picker_button("Read %s" % _corpus.chapter_label(book_key, chapter), "Read %s from the beginning" % _corpus.chapter_label(book_key, chapter), 220)
	whole.pressed.connect(go_to.bind(book_key, chapter, 1))
	_picker_buttons["read"] = whole
	for verse in range(1, holder.verse_count(chapter) + 1):
		var button := _picker_button(str(verse), "%s:%d" % [_corpus.chapter_label(book_key, chapter), verse], 72)
		button.pressed.connect(go_to.bind(book_key, chapter, verse))
		_picker_buttons["verse:%d" % verse] = button
	_layout_picker_grid()
	_focus_picker(whole)


func _hide_picker() -> void:
	if _picker == null or not _picker.visible:
		return
	_picker.hide()
	_scroll.show()
	_chapter_footer.show()
	_selection_bar.visible = _first > 0
	_contents_button.set_pressed_no_signal(false)
	_clear_picker_grid()
	if is_open():
		_contents_button.grab_focus(true)


func _clear_picker_grid() -> void:
	_picker_buttons.clear()
	for child in _picker_grid.get_children():
		_picker_grid.remove_child(child)
		child.queue_free()
	_picker_scroll.scroll_vertical = 0


func _picker_button(text: String, accessible: String, width: float) -> Button:
	var button := _make_button(text, accessible, width)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker_grid.add_child(button)
	return button


## As many columns as the widest button in the grid allows.
func _layout_picker_grid() -> void:
	if _picker_grid == null or _picker_grid.get_child_count() == 0:
		return
	var widest := 72.0
	for child: Control in _picker_grid.get_children():
		widest = maxf(widest, child.custom_minimum_size.x)
	# The sheet's own width (the picker may not have been laid out yet).
	var width := (_picker.get_parent() as Control).size.x - 24.0
	_picker_grid.columns = maxi(1, int((width + 8.0) / (widest + 8.0)))


func _focus_picker(button: Button) -> void:
	if button:
		button.grab_focus(true)
	elif not _picker_buttons.is_empty():
		_picker_buttons.values()[0].grab_focus(true)


# --- Input and helpers --------------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_open() or (embedded and not keys_enabled):
		return
	if event.is_action_pressed("ui_cancel"):
		if _picker.visible:
			_hide_picker()
		elif _first > 0:
			clear_selection()
		elif not embedded:
			close()
		else:
			# In a pane, Escape then belongs to the comparison (back to both, or close).
			return
	elif event.is_action_pressed("ui_page_down") and not _picker.visible:
		next_chapter()
	elif event.is_action_pressed("ui_page_up") and not _picker.visible:
		previous_chapter()
	else:
		return
	get_viewport().set_input_as_handled()


func _make_button(text: String, accessible: String, width: float) -> Button:
	var button := Button.new()
	button.text = text
	if not accessible.is_empty():
		button.accessibility_name = accessible
	button.custom_minimum_size = Vector2(width, 64)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return button


## Moves keyboard focus off a button that a boundary has just disabled.
func _keep_focus_usable() -> void:
	if not is_inside_tree():
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused is Button and (focused as Button).disabled and is_ancestor_of(focused):
		for candidate: Button in [_next_button, _previous_button, _close_button]:
			if not candidate.disabled:
				candidate.grab_focus(not focused.has_focus(true))
				return


func _collect_text(node: Node, parts: PackedStringArray) -> void:
	for child in node.get_children():
		if child is RichTextLabel:
			parts.append((child as RichTextLabel).get_parsed_text())
		elif child is Label:
			parts.append((child as Label).text)
		elif child is Button:
			parts.append((child as Button).text)
		_collect_text(child, parts)
