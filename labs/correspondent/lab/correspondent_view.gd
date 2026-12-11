extends Control
## The writing desk close-up: choose a correspondent you know, choose what to ask,
## review the letter or telegram, dispatch it; follow it in the outgoing record; open
## replies only at the drop box. Built in code; everything shown comes from the host
## and the correspondence state, and nothing undiscovered or unopened is put in a node.

const BookScript := preload("res://lab/correspondence_book.gd")
const HostScript := preload("res://lab/mock_host.gd")
const CONTENT := "res://content/correspondence.json"
const NARROW_WIDTH := 1000.0
const WIDE_BASE := Vector2i(1280, 800)
const SMALL_BASE := Vector2i(960, 540)

const INK := Color("2b2118")
const PAPER := Color("f3ead6")
const FORM := Color("f2dc9b")
const WOOD := Color("3b2a1e")
const FAINT := Color("6b5a48")

static var save_path_default := "user://correspondent.json"

var book
var host
var selected_recipient := ""
var selected_request := ""
var reading := ""
var message := ""

var _write_panel: PanelContainer
var _outgoing_panel: PanelContainer
var _box_panel: PanelContainer
var _layout_holder: Control
var _narrow := false
var _top_day: Label
var _notice: Label
var _reader: PanelContainer


func _ready() -> void:
	var path := save_path_default
	var fresh := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--save="):
			path = arg.trim_prefix("--save=")
		elif arg == "--no-save":
			path = ""
		elif arg == "--fresh":
			fresh = true
	book = BookScript.load_file(CONTENT)
	if not book.is_valid():
		for e in book.errors:
			push_error(e)
	get_window().size_changed.connect(_fit_window)
	_fit_window()
	start(path, fresh)
	resized.connect(_layout)


## On a short window (a phone held landscape) lay the desk out for a smaller base size,
## so text stays legible instead of shrinking with the 1280 × 800 design size.
func _fit_window() -> void:
	var w := get_window()
	w.content_scale_size = SMALL_BASE if w.size.y < 600 else WIDE_BASE


## (Re)starts against a save slot: loads it unless `fresh`, as a restart would.
func start(path: String, fresh: bool = false) -> void:
	host = HostScript.new(book, path)
	if not fresh and path != "":
		var err: String = host.load_save()
		if err != "" and err != "no save":
			message = "The saved correspondence could not be read (%s); starting afresh." % err
	selected_recipient = ""
	selected_request = ""
	reading = ""
	_rebuild()


func _persist() -> void:
	host.save()


# --- player actions (also driven by the tests) ---

func select_recipient(id: String) -> void:
	if _recipient_known(id):
		selected_recipient = id
		selected_request = ""
	_rebuild()


func choose_request(id: String) -> void:
	var err: String = host.state.draft(id, host.flags)
	if err == "":
		selected_request = id
		_persist()
	elif host.state.status(id) != "":
		selected_request = id
	_rebuild()


func put_aside() -> void:
	host.state.discard_draft(selected_request)
	selected_request = ""
	_persist()
	_rebuild()


func dispatch_selected() -> String:
	var err: String = host.state.dispatch(selected_request, host.flags)
	if err == "":
		var req: Dictionary = book.request(selected_request)
		message = ("Telegram sent to %s." if req.medium == "telegram" else "Letter posted to %s.") % book.recipient(req.recipient).name
		_persist()
	_rebuild()
	return err


func end_day() -> void:
	host.advance_day()
	message = " ".join(host.notices) if not host.notices.is_empty() else "Day %d. Nothing came for you by the post." % host.day
	_persist()
	_rebuild()


func open_reply(resource: String) -> void:
	var result: Dictionary = host.open_from_drop_box(resource)
	if result.is_empty():
		return
	reading = resource
	_persist()
	_rebuild()


func read_again(resource: String) -> void:
	if not host.read_again(resource).is_empty():
		reading = resource
	_rebuild()


func close_reader() -> void:
	reading = ""
	_rebuild()


func reload() -> void:
	var path: String = host.save_path
	start(path)
	message = "Reloaded the saved correspondence."
	_rebuild()


func _recipient_known(id: String) -> bool:
	for r in host.state.known_recipients(host.flags):
		if r.id == id:
			return true
	return false


# --- presentation ---

func _rebuild() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var bg := ColorRect.new()
	bg.color = WOOD
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var root := VBoxContainer.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 8)
	add_child(root)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)
	col.add_child(_build_top_bar())
	_notice = _label(message, 17, PAPER)
	_notice.name = "Notice"
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_notice)
	_write_panel = _build_write_panel()
	_outgoing_panel = _build_outgoing_panel()
	_box_panel = _build_box_panel()
	_layout_holder = Control.new()
	_layout_holder.name = "Body"
	_layout_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_layout_holder)
	_narrow = false
	_place_panels(size.x < NARROW_WIDTH)
	if reading != "":
		_reader = _build_reader(reading)
		add_child(_reader)


func _layout() -> void:
	if _layout_holder != null and (size.x < NARROW_WIDTH) != _narrow:
		_place_panels(size.x < NARROW_WIDTH)


func _place_panels(narrow: bool) -> void:
	var current_tab := 0
	for c in _layout_holder.get_children():
		if c is TabContainer:
			current_tab = c.current_tab
		for p in [_write_panel, _outgoing_panel, _box_panel]:
			if p.get_parent() == c:
				c.remove_child(p)
		_layout_holder.remove_child(c)
		c.queue_free()
	_narrow = narrow
	var holder: Container
	if narrow:
		var tabs := TabContainer.new()
		tabs.name = "Tabs"
		tabs.add_theme_font_size_override("font_size", 18)
		holder = tabs
	else:
		var row := HBoxContainer.new()
		row.name = "Columns"
		row.add_theme_constant_override("separation", 10)
		holder = row
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layout_holder.add_child(holder)
	for p in [_write_panel, _outgoing_panel, _box_panel]:
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.add_child(p)
	if narrow:
		var tabs := holder as TabContainer
		tabs.set_tab_title(0, "Write")
		tabs.set_tab_title(1, "Outgoing (%d)" % host.state.outgoing().size())
		tabs.set_tab_title(2, "Drop box (%d)" % host.drop_box.size())
		tabs.current_tab = current_tab


func _build_top_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	var title := _label("The Correspondent", 22, PAPER)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(title)
	_top_day = _label("Day %d" % host.day, 20, PAPER)
	_top_day.name = "Day"
	bar.add_child(_top_day)
	var end_button := _button("EndDay", "End the day (host)", end_day)
	end_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	bar.add_child(end_button)
	var reload_button := _button("Reload", "Reload save", reload)
	reload_button.disabled = host.save_path == ""
	reload_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	bar.add_child(reload_button)
	return bar


func _paper_panel(name_: String, color: Color = PAPER) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = name_
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(14)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 4
	p.add_theme_stylebox_override("panel", sb)
	return p


func _scroll_column(panel: PanelContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	scroll.add_child(v)
	return v


func _build_write_panel() -> PanelContainer:
	var panel := _paper_panel("Write")
	var v := _scroll_column(panel)
	v.add_child(_heading("Write to"))
	var known: Array[Dictionary] = host.state.known_recipients(host.flags)
	for r in known:
		var b := _button("Recipient_" + r.id, r.name, select_recipient.bind(r.id))
		b.toggle_mode = true
		b.button_pressed = r.id == selected_recipient
		b.tooltip_text = r.address
		v.add_child(b)
	if selected_recipient == "":
		v.add_child(_body("Choose someone you know of. New correspondents appear here once you learn of them."))
		return panel
	v.add_child(_heading("What to ask"))
	var visible: Array[Dictionary] = host.state.visible_requests(selected_recipient, host.flags)
	for req in visible:
		var s: String = host.state.status(req.id)
		var label: String = "%s (%s)" % [req.intention, req.medium]
		if s != "" and s != "drafted":
			label += " — sent"
		var b := _button("Request_" + req.id, label, choose_request.bind(req.id))
		b.toggle_mode = true
		b.button_pressed = req.id == selected_request
		v.add_child(b)
	if visible.is_empty():
		v.add_child(_body("Nothing to ask them yet."))
	if selected_request != "":
		var review := _build_review(book.request(selected_request))
		v.add_child(review)
		var target: Control = review.get_child(review.get_child_count() - 1)
		_reveal.call_deferred(panel.get_child(0), target)
	return panel


## Scrolls the review into view once it has a size, so the dispatch step is never hidden.
func _reveal(scroll: ScrollContainer, target: Control) -> void:
	if is_instance_valid(scroll) and is_instance_valid(target) and scroll.is_inside_tree():
		await get_tree().process_frame
		if is_instance_valid(scroll) and is_instance_valid(target):
			scroll.ensure_control_visible(target)


func _build_review(req: Dictionary) -> Control:
	var v := VBoxContainer.new()
	v.name = "Review"
	var telegram: bool = req.medium == "telegram"
	var sheet := _paper_panel("Sheet", FORM if telegram else Color("fffaf0"))
	var sv := VBoxContainer.new()
	sheet.add_child(sv)
	var rcp: Dictionary = book.recipient(req.recipient)
	if telegram:
		sv.add_child(_label("TELEGRAM — INLAND", 16, Color("7a2e12")))
		sv.add_child(_mono("TO: " + rcp.address.to_upper()))
		sv.add_child(_mono(req.summary))
	else:
		sv.add_child(_body("To: " + rcp.address))
		var s := _body(req.summary)
		s.add_theme_font_size_override("font_size", 18)
		sv.add_child(s)
		sv.add_child(_label("— your letter, in your own words", 15, FAINT))
	v.add_child(sheet)
	var s: String = host.state.status(req.id)
	if s == "drafted":
		var row := HBoxContainer.new()
		row.add_child(_button("Dispatch", "Send telegram" if telegram else "Post letter", dispatch_selected))
		row.add_child(_button("PutAside", "Put aside", put_aside))
		v.add_child(row)
	else:
		v.add_child(_body(_status_text(req.id)))
	return v


func _build_outgoing_panel() -> PanelContainer:
	var panel := _paper_panel("Outgoing")
	var v := _scroll_column(panel)
	v.add_child(_heading("Outgoing record"))
	var items: Array[Dictionary] = host.state.outgoing()
	if items.is_empty():
		v.add_child(_body("Nothing sent yet."))
	for o in items:
		var req: Dictionary = book.request(o.request)
		var line := _body("%s %s: %s\n%s" % ["Telegram to" if req.medium == "telegram" else "Letter to", book.recipient(req.recipient).name, req.intention, _status_text(o.request)])
		line.name = "Record_" + o.request
		v.add_child(line)
		if o.status == "opened":
			v.add_child(_button("ReadAgain_" + o.request, "Read the reply again", read_again.bind(req.reply.document.id)))
	return panel


func _status_text(request_id: String) -> String:
	var rec: Dictionary = host.state.records.get(request_id, {})
	match rec.get("status", ""):
		"drafted":
			return "Drafted, not sent."
		"pending", "arriving":
			return "Sent on day %d · awaiting a reply." % rec.dispatched_at
		"delivered":
			return "A reply has come: it is in the drop box, unopened."
		"opened":
			return "Replied · opened."
	return ""


func _build_box_panel() -> PanelContainer:
	var panel := _paper_panel("DropBox")
	var v := _scroll_column(panel)
	v.add_child(_heading("Drop box"))
	if host.drop_box.is_empty():
		v.add_child(_body("Empty."))
	for res in host.drop_box:
		var req: Dictionary = book.request(host.request_for_resource(res))
		var kind := "A telegram" if req.medium == "telegram" else "A sealed envelope"
		v.add_child(_body("%s from %s." % [kind, req.reply.sender]))
		v.add_child(_button("Open_" + res, "Open it", open_reply.bind(res)))
	if not host.acknowledgements.is_empty():
		v.add_child(_label("Arrangements noted by the office: %d" % host.acknowledgements.size(), 15, FAINT))
	return panel


func _build_reader(resource: String) -> PanelContainer:
	var req: Dictionary = book.request(host.request_for_resource(resource))
	var doc: Dictionary = req.reply.document
	var holder := PanelContainer.new()
	holder.name = "Reader"
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := StyleBoxFlat.new()
	dim.bg_color = Color(0, 0, 0, 0.6)
	dim.set_content_margin_all(40)
	holder.add_theme_stylebox_override("panel", dim)
	var sheet := _paper_panel("Document", FORM if req.medium == "telegram" else Color("fffaf0"))
	holder.add_child(sheet)
	var v := _scroll_column(sheet)
	v.add_child(_heading(doc.title))
	v.add_child(_label("From " + req.reply.sender, 15, FAINT))
	v.add_child(_mono(doc.body) if req.medium == "telegram" else _body(doc.body))
	var close := _button("CloseReader", "Put it down", close_reader)
	v.add_child(close)
	close.call_deferred("grab_focus")
	return holder


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _heading(text: String) -> Label:
	return _label(text, 20, INK)


func _body(text: String) -> Label:
	var l := _label(text, 17, INK)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 200
	return l


func _mono(text: String) -> Label:
	var l := _body(text)
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Courier New", "Liberation Mono", "DejaVu Sans Mono", "monospace"])
	l.add_theme_font_override("font", f)
	return l


func _button(name_: String, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.name = name_
	b.text = text
	b.add_theme_font_size_override("font_size", 17)
	b.custom_minimum_size.y = 40
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size.x = 150
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(action)
	return b
