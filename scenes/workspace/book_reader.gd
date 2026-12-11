class_name BookReader
extends Control
## Focused reading view for one BookData. It is modal: it covers the workspace and
## consumes all pointer input so nothing beneath it can be activated while reading.
## It presents content only; whoever opens it decides which page to start on and
## keeps the reading position (see `closed`).
##
## While an inquiry is open, the owner shows the collect control with
## `set_collect_state()`. Pressing it emits `collect_toggled` for the current page;
## the reader never decides whether a page is evidence, it only shows the state it
## is given. A line above the footer names the inquiry the page would go to, and,
## when more than one inquiry is open, offers "Switch inquiry" and says which other
## inquiries already have this page.
##
## A page with an illustration shows it between its heading and its text, with its
## printed caption and a "Look closely" button (`illustration_requested`), which the
## office answers with the inspection view. The picture belongs to the page: adding
## the page to findings adds what it shows.
##
## "Compare" (`compare_requested`) asks to set this page beside another source. It is
## shown only when the office offers it (`set_compare_offered`): comparison is done at
## the working board with what lies on the desk, so opening resets it to not offered. The
## same reader also runs embedded in a pane of the comparative workspace
## (`set_embedded`): no dimmer or outer margin, no way back of its own (the pane has
## it), no inquiry line (the comparison names the inquiry once for both panes), a
## narrower footer, and keys only while its pane is the active one.

signal page_changed(book_id: StringName, page_id: StringName)
signal closed(book_id: StringName, page_id: StringName)
## The player pressed the collect control on this page (add it, or remove it).
signal collect_toggled(book_id: StringName, page_id: StringName)
## The player asked to put research towards the next open inquiry.
signal switch_inquiry_requested
## "Look closely" under the page's illustration.
signal illustration_requested(book_id: StringName, page_id: StringName)
## "Compare": set this book, at this page, beside another source.
signal compare_requested(book_id: StringName, page_id: StringName)

const COLLECT_TEXT := "Add to findings"
const COLLECTED_TEXT := "In findings: remove"

## Widest the page grows on large screens, for comfortable line length.
const MAX_PAGE_WIDTH := 980.0
const EDGE_MARGIN := 16
const BODY_FONT_SIZES: PackedInt32Array = [20, 24, 28, 32, 38]
const DEFAULT_FONT_STEP := 2
## Steps from DEFAULT_FONT_STEP that every reader opens at: the player's reading text
## preference (Build 022). Set by the office; readers in the "text_scaled" group are
## told when it changes (`apply_text_offset`).
static var text_offset := 0
## Height of a page's illustration in the reader; "Look closely" shows it larger.
const ILLUSTRATION_HEIGHT := 260.0

var _book: BookData
var _page_index := 0
var _font_step := DEFAULT_FONT_STEP
var _inquiry_row: HBoxContainer
var _inquiry_label: Label
var _switch_button: Button
var _illustration_box: VBoxContainer
var _illustration: TextureRect
var _caption: Label
var _look_button: Button
var _compare_button: Button
var _compare_offered := false
## Shown in a comparison pane rather than over the office (see set_embedded).
var embedded := false
## Embedded: whether this pane takes the keyboard (the comparison's active pane).
var keys_enabled := true

@onready var _frame: MarginContainer = %Frame
@onready var _book_title: Label = %BookTitle
@onready var _heading: Label = %Heading
@onready var _body: Label = %Body
@onready var _scroll: ScrollContainer = %Scroll
@onready var _page_label: Label = %PageLabel
@onready var _previous_button: Button = %PreviousButton
@onready var _next_button: Button = %NextButton
@onready var _close_button: Button = %CloseButton
@onready var _smaller_button: Button = %SmallerTextButton
@onready var _larger_button: Button = %LargerTextButton
@onready var _collect_button: Button = %CollectButton


func _ready() -> void:
	hide()
	_previous_button.pressed.connect(previous_page)
	_next_button.pressed.connect(next_page)
	_close_button.pressed.connect(close)
	_smaller_button.pressed.connect(_change_font_step.bind(-1))
	_larger_button.pressed.connect(_change_font_step.bind(1))
	_collect_button.pressed.connect(_on_collect_pressed)
	resized.connect(_update_frame_margins)
	_update_frame_margins()
	add_to_group(&"text_scaled")
	_font_step = standard_font_step()
	_apply_font_size()
	_inquiry_row = HBoxContainer.new()
	_inquiry_row.name = "InquiryRow"
	_inquiry_row.add_theme_constant_override("separation", 10)
	_inquiry_label = Label.new()
	_inquiry_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inquiry_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_inquiry_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_inquiry_label.add_theme_font_size_override("font_size", 19)
	_inquiry_label.add_theme_color_override("font_color", Color(0.2, 0.3, 0.24))
	_inquiry_row.add_child(_inquiry_label)
	_switch_button = Button.new()
	_switch_button.text = "Switch inquiry"
	_switch_button.custom_minimum_size = Vector2(200, 56)
	_switch_button.pressed.connect(func() -> void: switch_inquiry_requested.emit())
	_inquiry_row.add_child(_switch_button)
	_collect_button.get_parent().add_sibling(_inquiry_row)
	_collect_button.get_parent().get_parent().move_child(_inquiry_row, _collect_button.get_parent().get_index())
	_inquiry_row.hide()
	_build_illustration()
	_compare_button = Button.new()
	_compare_button.name = "CompareButton"
	_compare_button.text = "Compare"
	_compare_button.custom_minimum_size = Vector2(150, 64)
	_compare_button.accessibility_name = "Compare this page with another source, side by side"
	_compare_button.tooltip_text = "Set this page beside another source"
	_compare_button.pressed.connect(func() -> void:
		if is_open() and not embedded and _compare_offered:
			compare_requested.emit(_book.id, current_page().id))
	_close_button.add_sibling(_compare_button)
	_close_button.get_parent().move_child(_compare_button, _close_button.get_index())


## Shows the reader in a comparison pane (true) or as the office's own modal view.
## Embedded, it fills its pane: no dimmer, no outer margin, no Close or Compare (the
## pane has its own controls), no inquiry line, and a footer that fits half a screen.
func set_embedded(on: bool) -> void:
	embedded = on
	($Dimmer as CanvasItem).visible = not on
	_close_button.visible = not on
	_compare_button.visible = not on and _compare_offered
	_inquiry_row.visible = _inquiry_row.visible and not on
	for button: Button in [_previous_button, _next_button]:
		button.custom_minimum_size.x = 104.0 if on else 180.0
	_previous_button.text = "‹ Previous" if on else "Previous"
	_next_button.text = "Next ›" if on else "Next"
	_collect_button.custom_minimum_size.x = 196.0 if on else 250.0
	_collect_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var page := _frame.get_node("Page") as PanelContainer
	var style := page.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	for side: Side in [SIDE_LEFT, SIDE_RIGHT]:
		style.set_content_margin(side, 14.0 if on else 28.0)
	style.shadow_size = 0 if on else 12
	page.add_theme_stylebox_override("panel", style)
	_update_frame_margins()
	if _book:
		_refresh()


## Hides the reader without `closed`: the office has set its page beside another
## source, and will open it again when the comparison closes.
func dismiss() -> void:
	hide()


func compare_button() -> Button:
	return _compare_button


## Offers "Compare" (true) for the book now open, or withdraws it.
func set_compare_offered(on: bool) -> void:
	_compare_offered = on
	_compare_button.visible = on and not embedded


func _build_illustration() -> void:
	_illustration_box = VBoxContainer.new()
	_illustration_box.name = "Illustration"
	_illustration_box.add_theme_constant_override("separation", 6)
	_heading.add_sibling(_illustration_box)
	_illustration = TextureRect.new()
	_illustration.name = "Picture"
	_illustration.custom_minimum_size = Vector2(0, ILLUSTRATION_HEIGHT)
	_illustration.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_illustration.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_illustration.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_illustration_box.add_child(_illustration)
	_caption = Label.new()
	_caption.name = "Caption"
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.add_theme_font_size_override("font_size", 18)
	_caption.add_theme_color_override("font_color", Color(0.35, 0.22, 0.12))
	_illustration_box.add_child(_caption)
	_look_button = Button.new()
	_look_button.name = "LookClosely"
	_look_button.text = "Look closely"
	_look_button.custom_minimum_size = Vector2(200, 56)
	_look_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_look_button.pressed.connect(func() -> void:
		if is_open():
			illustration_requested.emit(_book.id, current_page().id))
	_illustration_box.add_child(_look_button)
	_illustration_box.hide()


func illustration_button() -> Button:
	return _look_button


## Whether the current page shows an illustration.
func has_illustration() -> bool:
	return _illustration_box.visible


func caption_text() -> String:
	return _caption.text if _illustration_box.visible else ""


## Shows the book at the page with the given ID, or its first page if the ID is
## empty or unknown. `back_label` is the close button's short text and `back_to`
## names where closing leads ("the desk", "the bookshelf"...); the reader only
## labels the way back, the office decides it.
func open_book(book: BookData, page_id: StringName = &"", back_label := "Back to desk", back_to := "the desk") -> void:
	_book = book
	set_compare_offered(false)
	_close_button.text = back_label
	_close_button.tooltip_text = "Close and go back to %s" % back_to
	_close_button.accessibility_name = "Close %s and go back to %s" % [book.title, back_to]
	_page_index = maxi(book.index_of_page(page_id), 0)
	_book_title.text = book.title
	show()
	_refresh()
	# Hidden focus: keyboard users can act on it at once; the ring appears when they navigate.
	(_next_button if not _next_button.disabled else _close_button).grab_focus(true)


func close_button() -> Button:
	return _close_button


func close() -> void:
	if not is_open():
		return
	hide()
	closed.emit(_book.id, current_page().id)


func is_open() -> bool:
	return visible and _book != null


func current_page() -> BookPage:
	return _book.pages[_page_index] if _book else null


func current_page_index() -> int:
	return _page_index


## Shows or hides the collect control and its selected state for the current page.
func set_collect_state(available: bool, collected: bool) -> void:
	_collect_button.visible = available
	_collect_button.set_pressed_no_signal(collected)
	_collect_button.text = COLLECTED_TEXT if collected else COLLECT_TEXT
	var title := current_page().heading if current_page() and not current_page().heading.is_empty() else "this page"
	_collect_button.accessibility_name = ("Remove %s from findings" if collected else "Add %s to findings") % title


## Names the inquiry research goes to ("" when none is open). `open_count` is how
## many inquiries are open; `also_in` lists other inquiries that have this page.
func set_inquiry_state(title: String, open_count: int, also_in: PackedStringArray = []) -> void:
	_inquiry_row.visible = open_count > 0 and not embedded
	var text := ("Findings for: %s" % title) if not title.is_empty() else "No inquiry selected for research"
	if not also_in.is_empty():
		text += " (also in %s)" % ", ".join(also_in)
	_inquiry_label.text = text
	_inquiry_label.tooltip_text = text
	_switch_button.visible = open_count > 1 or (open_count == 1 and title.is_empty())
	_switch_button.text = "Switch inquiry" if not title.is_empty() else "Choose inquiry"
	_switch_button.accessibility_name = "Put research towards another open inquiry"


func inquiry_text() -> String:
	return _inquiry_label.text if _inquiry_row.visible else ""


func switch_button() -> Button:
	return _switch_button


func is_collect_shown() -> bool:
	return _collect_button.visible


func is_collect_selected() -> bool:
	return _collect_button.button_pressed


func next_page() -> bool:
	return _go_to(_page_index + 1)


func previous_page() -> bool:
	return _go_to(_page_index - 1)


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_open() or (embedded and not keys_enabled):
		return
	if event.is_action_pressed("ui_cancel") and not embedded:
		close()
	elif event.is_action_pressed("ui_page_down"):
		next_page()
	elif event.is_action_pressed("ui_page_up"):
		previous_page()
	else:
		return
	get_viewport().set_input_as_handled()


func _on_collect_pressed() -> void:
	# Show the state the owner decides, not the toggle's own guess.
	_collect_button.set_pressed_no_signal(not _collect_button.button_pressed)
	if is_open():
		collect_toggled.emit(_book.id, current_page().id)


func _go_to(index: int) -> bool:
	if _book == null or index < 0 or index >= _book.page_count() or index == _page_index:
		return false
	_page_index = index
	_refresh()
	page_changed.emit(_book.id, current_page().id)
	return true


func _refresh() -> void:
	var page := current_page()
	_heading.text = page.heading
	_heading.visible = not page.heading.is_empty()
	_body.text = page.body
	_illustration_box.visible = not page.illustration.is_empty()
	_illustration.texture = load(page.illustration) as Texture2D if not page.illustration.is_empty() else null
	_caption.text = page.caption
	_caption.visible = not page.caption.is_empty()
	_look_button.accessibility_name = "Look closely at the illustration%s" % (": %s" % page.caption if not page.caption.is_empty() else "")
	_page_label.text = ("%d of %d" if embedded else "Page %d of %d") % [_page_index + 1, _book.page_count()]
	_page_label.tooltip_text = "Page %d of %d" % [_page_index + 1, _book.page_count()]
	_scroll.scroll_vertical = 0
	_previous_button.disabled = _page_index == 0
	_next_button.disabled = _page_index == _book.page_count() - 1
	_keep_focus_usable()


func _change_font_step(delta: int) -> void:
	_font_step = clampi(_font_step + delta, 0, BODY_FONT_SIZES.size() - 1)
	_apply_font_size()


## The step the reader opens at: its standard size moved by the reading preference.
static func standard_font_step() -> int:
	return clampi(DEFAULT_FONT_STEP + text_offset, 0, BODY_FONT_SIZES.size() - 1)


## The reading preference changed: back to the standard step for it.
func apply_text_offset() -> void:
	_font_step = standard_font_step()
	_apply_font_size()


func body_font_size() -> int:
	return BODY_FONT_SIZES[_font_step]


func _apply_font_size() -> void:
	var body_size := BODY_FONT_SIZES[_font_step]
	_body.add_theme_font_size_override("font_size", body_size)
	_heading.add_theme_font_size_override("font_size", body_size + 8)
	_smaller_button.disabled = _font_step == 0
	_larger_button.disabled = _font_step == BODY_FONT_SIZES.size() - 1
	_keep_focus_usable()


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


func _update_frame_margins() -> void:
	var side := 0 if embedded else maxi(EDGE_MARGIN, int((size.x - MAX_PAGE_WIDTH) / 2.0))
	_frame.add_theme_constant_override("margin_left", side)
	_frame.add_theme_constant_override("margin_right", side)
	_frame.add_theme_constant_override("margin_top", 0 if embedded else EDGE_MARGIN)
	_frame.add_theme_constant_override("margin_bottom", 0 if embedded else EDGE_MARGIN)
