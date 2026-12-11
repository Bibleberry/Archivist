class_name StudioInspector
extends ScrollContainer
## The contextual editor on the right: whatever is selected (a record, a game resource,
## or the campaign itself) is edited here, with its links ("depends on", "leads to",
## "used by") and its own diagnostics. Forms write straight into the record's data
## (see StudioForm); validation runs after a short pause and only refreshes the status
## parts, so typing is never interrupted by a rebuild.

var host: Object
var record: StudioRecord
var _body: VBoxContainer
var _status: VBoxContainer
var _links: VBoxContainer
var _form: StudioForm
var _game_entry := ""


func _init(app: Object) -> void:
	host = app
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	custom_minimum_size.x = 470
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_stretch_ratio = 0.5
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	add_child(_body)
	_form = StudioForm.new(host, func() -> void: host.record_edited())


func clear() -> void:
	record = null
	_game_entry = ""
	for child in _body.get_children():
		child.queue_free()
	_status = null
	_links = null


func show_nothing(text: String) -> void:
	clear()
	_form.note(_body, text)


func rebuild() -> void:
	if record != null:
		show_record(record)
	elif not _game_entry.is_empty():
		show_game(_game_entry)
	else:
		show_campaign()


# --- Records ---------------------------------------------------------------------------

func show_record(target: StudioRecord) -> void:
	var keep_scroll := scroll_vertical if target == record else 0
	clear()
	record = target
	_header()
	match record.kind:
		StudioSchema.KIND_CHAPTER:
			_chapter()
		StudioSchema.KIND_EVENT:
			_event()
		StudioSchema.KIND_CASE:
			_case()
		StudioSchema.KIND_CHARACTER:
			_character()
		StudioSchema.KIND_LETTER:
			_letter()
		StudioSchema.KIND_INTERLUDE:
			_interlude()
		StudioSchema.KIND_CONVERSATION:
			_conversation()
	var meta := _form.section(_body, "Organisation")
	if record.kind != StudioSchema.KIND_CHAPTER:
		_chapter_choice(meta)
	if record.data.has("tags") or record.kind in StudioSchema.EXPORTABLE_KINDS:
		_form.words(meta, "Tags", record.data, "tags", "Free labels, exported as tags.")
	var notes_proxy := {"notes": record.notes}
	var notes_record := record
	var notes_form := StudioForm.new(host, func() -> void:
		notes_record.notes = str(notes_proxy["notes"])
		host.record_edited())
	notes_form.area(meta, "Author notes (never exported)", notes_proxy, "notes", 60)
	if not record.data.get("provenance") is Dictionary and record.kind in StudioSchema.EXPORTABLE_KINDS:
		_form.note(meta, "No provenance yet; the export adds none. Content in a public repository needs provenance.", StudioForm.PROVISIONAL)
	refresh_status()
	await get_tree().process_frame
	scroll_vertical = keep_scroll


func _header() -> void:
	var head := VBoxContainer.new()
	_body.add_child(head)
	var title := Label.new()
	title.text = "%s: %s" % [StudioSchema.KIND_LABEL.get(record.kind, record.kind), record.display_name()]
	title.add_theme_font_size_override("font_size", 18)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(title)
	var id_row := HBoxContainer.new()
	head.add_child(id_row)
	var id_label := Label.new()
	id_label.text = "ID  %s" % record.id
	id_label.tooltip_text = "Stable ID: it never changes when you edit, retitle or reorder. Only Rename ID changes it, and that updates every reference."
	id_label.mouse_filter = Control.MOUSE_FILTER_PASS
	id_label.add_theme_color_override("font_color", StudioForm.MUTED)
	id_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_label.clip_text = true
	id_row.add_child(id_label)
	var refs := Label.new()
	refs.text = "named in %d place%s" % [host.workspace.reference_count(record.id), "" if host.workspace.reference_count(record.id) == 1 else "s"]
	refs.add_theme_color_override("font_color", StudioForm.MUTED)
	id_row.add_child(refs)
	var rename := Button.new()
	rename.text = "Rename ID…"
	rename.pressed.connect(func() -> void: host.ask_rename(record))
	id_row.add_child(rename)
	_status = VBoxContainer.new()
	head.add_child(_status)
	_links = VBoxContainer.new()
	head.add_child(_links)


func _chapter_choice(parent: Control) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = "Filed under chapter"
	label.custom_minimum_size.x = StudioForm.LABEL_WIDTH
	row.add_child(label)
	var choice := OptionButton.new()
	choice.fit_to_longest_item = false
	choice.clip_text = true
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice.tooltip_text = "A story occurrence (knock, telephone, sound, interlude, conversation) waits in the game for this chapter to begin. A post or notice event is only filed here: add an 'in chapter' condition to tie it to the chapter."
	var ids: PackedStringArray = [""]
	choice.add_item("(none)")
	for chapter in host.workspace.of_kind(StudioSchema.KIND_CHAPTER):
		ids.append(chapter.id)
		choice.add_item(chapter.display_name())
	if not ids.has(record.chapter):
		ids.append(record.chapter)
		choice.add_item("%s (missing)" % record.chapter)
	choice.selected = ids.find(record.chapter)
	choice.item_selected.connect(func(index: int) -> void:
		record.chapter = ids[index]
		host.record_edited())
	row.add_child(choice)


func _chapter() -> void:
	var main := _form.section(_body, "Chapter", "exports to the game's story")
	_form.note(main, "Chapters are exported as the game's story chapters (content/story). The next chapter begins at a checkpoint (a morning or an evening) where this chapter's exit and the next chapter's entrance both hold; elapsed days alone never move the story on unless a condition says so. The summary stays in the workspace.")
	_form.line(main, "Label", record.data, "label")
	_form.area(main, "Summary", record.data, "summary", 60)
	_form.condition(_body, "Entrance (when it can begin)", record.data, "entrance", true)
	_form.condition(_body, "Exit (when the next chapter may begin)", record.data, "exit", true, true, rebuild,
		"Last chapter: no exit")
	_form.effects(_body, "On entering", record.data, "on_enter", false)


func _event() -> void:
	var main := _form.section(_body, "Occurrence")
	var row := HBoxContainer.new()
	main.add_child(row)
	var label := Label.new()
	label.text = "Presented as"
	label.custom_minimum_size.x = StudioForm.LABEL_WIDTH
	row.add_child(label)
	var choice := OptionButton.new()
	choice.fit_to_longest_item = false
	choice.clip_text = true
	var values: PackedStringArray = [""]
	choice.add_item("automatic (post or notice)")
	choice.set_item_tooltip(0, "Post when it delivers a letter, otherwise a notice.")
	choice.clip_text = true
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for option in StudioSchema.PRESENTATIONS:
		values.append(option)
		var accepted := StudioSchema.ACCEPTED_PRESENTATIONS.has(option)
		choice.add_item(option + ("" if accepted else "  (not in the game)"))
		if not accepted:
			choice.set_item_tooltip(choice.item_count - 1, "Not in the game: %s" % StudioSchema.PRESENTATION_OWNER.get(option, "no form for it"))
	choice.selected = maxi(0, values.find(record.presentation))
	choice.item_selected.connect(func(index: int) -> void:
		record.presentation = values[index]
		host.record_edited()
		rebuild())
	row.add_child(choice)
	var shown := record.effective_presentation()
	if not StudioSchema.ACCEPTED_PRESENTATIONS.has(shown):
		main.add_child(StudioForm.make_badge("not in the game: %s · not exported" % StudioSchema.PRESENTATION_OWNER.get(shown, "no form for it")))
	elif StudioSchema.STORY_PRESENTATIONS.has(shown):
		_form.note(main, "In the game: %s (a story occurrence; the office presents it when nothing else is open)." % StudioSchema.PRESENTATION_IN_GAME[shown])
	if shown == "interlude" or not record.interlude.is_empty():
		var proxy := {"interlude": record.interlude}
		_form.id_field(main, "Interlude", proxy, "interlude", "interlude", false,
			"The illustrated interlude this occurrence plays in the office.",
			func(id: String) -> void: record.interlude = id)
	_form.area(main, "Arrival notice", record.data, "arrival_notice", 60,
		"What the office shows when it happens (accepted: arrival_notice).")
	_form.condition(_body, "When it happens (availability)", record.data, "availability", true)
	_form.effects(_body, "What it does (effects)", record.data, "effects", false, "",
		"Deliver a letter with Unlock items (it then arrives by post). Effects apply once.")


func _case() -> void:
	var data := record.data
	var main := _form.section(_body, "Inquiry")
	_form.line(main, "Title", data, "title")
	_form.id_field(main, "Visitor", data, "visitor_id", "character", false, "The character who brings the question (needs contact details).")
	_form.area(main, "Task summary", data, "task_summary", 48)
	_form.area(main, "At the door", data, "doorway_dialogue", 48, "doorway_dialogue: a brief greeting on the first visit.")
	_form.area(main, "Initial consultation", data, "opening_dialogue", 96, "opening_dialogue: the question, heard at the first consultation.")
	_form.area(main, "Return consultation", data, "waiting_dialogue", 60, "waiting_dialogue: said when the visitor comes back before it is resolved.")
	_form.condition(_body, "When it is offered (availability)", data, "availability", true, true, rebuild)
	if not data.get("validation") is Dictionary:
		data["validation"] = {"type": "evidence_and_location", "solutions": []}
	var validation: Dictionary = data["validation"]
	var solving := _form.section(_body, "Evidence requirements")
	_form.choice(solving, "Answer", validation, "type", StudioSchema.ACCEPTED_VALIDATION_TYPES, false,
		"evidence_and_location: evidence and a place on a map. identification: evidence only.", {})
	_form.note(solving, "Each solution is a complete acceptable answer. Several solutions are alternative paths: any one resolves the inquiry.")
	if not validation.get("solutions") is Array:
		validation["solutions"] = []
	var with_place: bool = validation.get("type") == "evidence_and_location"
	_list(solving, validation["solutions"], "Solution", func(box: VBoxContainer, item: Variant, _index: int) -> void:
		var solution: Dictionary = item
		if not solution.get("required_evidence") is Array:
			solution["required_evidence"] = []
		_form.id_list(box, "Evidence", solution, "required_evidence", "evidence", true, false,
			"Pages, artifact views, or a Scripture reference typed as asv_<book>_<chapter>_<verse>[-<verse>].")
		if with_place:
			if not solution.get("location") is Dictionary:
				solution["location"] = {}
			var location: Dictionary = solution["location"]
			_form.id_field(box, "Map", location, "map_id", "map", false, "", func(_id: String) -> void: rebuild())
			_form.id_field(box, "Place", location, "pin_id", "pin:" + str(location.get("map_id", "")), false)
		_form.words(box, "Connections", solution, "establish_connections", "Names of what this answer demonstrates (recorded when it resolves)."),
		func() -> Variant:
			return {"required_evidence": [], "location": {}, "establish_connections": []} if with_place else {"required_evidence": [], "establish_connections": []},
		"+ Alternative solution")
	var hints := _form.section(_body, "Hints")
	if not data.get("hints") is Array:
		data["hints"] = []
	_list(hints, data["hints"], "Hint", func(box: VBoxContainer, item: Variant, _index: int) -> void:
		_form.number(box, "Tier", item, "tier", 1, 9)
		_form.area(box, "Text", item, "text", 44),
		func() -> Variant: return {"tier": (data["hints"] as Array).size() + 1, "text": ""},
		"+ Hint")
	_form.effects(_body, "On resolution", data, "on_success", true)
	if not data.get("on_failure") is Dictionary:
		data["on_failure"] = {}
	var failure := _form.section(_body, "When the answer is not right")
	_form.area(failure, "Dialogue", data["on_failure"], "dialogue", 48)


func _character() -> void:
	var data := record.data
	var main := _form.section(_body, "Character")
	_form.line(main, "Name", data, "name")
	_form.line(main, "Role", data, "role")
	_form.area(main, "Biography", data, "bio", 60)
	if not data.get("contact") is Dictionary:
		data["contact"] = {}
	var contact := _form.section(_body, "Contact (for asking a visitor back)")
	_form.line(contact, "Via", data["contact"], "via")
	_form.line(contact, "Number", data["contact"], "number")
	_form.area(contact, "Instructions", data["contact"], "instructions", 44)
	if not data.get("appearance") is Dictionary:
		data["appearance"] = {}
	var look: Dictionary = data["appearance"]
	var appearance := _form.section(_body, "Appearance (drawn by the game's visitor figure)")
	for key in ["skin", "hair", "coat", "collar", "hat"]:
		_colour(appearance, key, look)
	for key: String in StudioSchema.APPEARANCE_CHOICES:
		_form.choice(appearance, key.capitalize(), look, key, PackedStringArray(StudioSchema.APPEARANCE_CHOICES[key]), true)
	_form.check(appearance, "Spectacles", look, "spectacles")
	if data.has("portraits"):
		_form.note(appearance, "Portraits are kept exactly as they are (no editor yet).")


func _colour(parent: Control, key: String, look: Dictionary) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = key.capitalize()
	label.custom_minimum_size.x = StudioForm.LABEL_WIDTH
	row.add_child(label)
	var on := CheckBox.new()
	on.button_pressed = look.get(key) is String
	row.add_child(on)
	var picker := ColorPickerButton.new()
	picker.custom_minimum_size = Vector2(80, 26)
	picker.edit_alpha = false
	picker.color = Color.html(look[key]) if look.get(key) is String and Color.html_is_valid(look[key]) else Color(0.5, 0.5, 0.5)
	picker.disabled = not on.button_pressed
	row.add_child(picker)
	on.toggled.connect(func(enabled: bool) -> void:
		picker.disabled = not enabled
		if enabled:
			look[key] = "#" + picker.color.to_html(false)
		else:
			look.erase(key)
		host.record_edited())
	picker.color_changed.connect(func(colour: Color) -> void:
		look[key] = "#" + colour.to_html(false)
		host.record_edited())


func _letter() -> void:
	var data := record.data
	var main := _form.section(_body, "Letter or document")
	_form.note(main, "Short correspondence authored here. Books and longer documents belong to Lab 003; link existing ones by ID instead of copying them.")
	_form.line(main, "Title", data, "title")
	_form.line(main, "Author", data, "author")
	_form.choice(main, "Type", data, "type", ["letter", "notebook", "report", "newspaper"], false)
	_form.choice(main, "Kept in", data, "storage", ["correspondence", "bookshelf"], false, "correspondence: the letter tray.")
	_form.check(main, "Available from the start", data, "unlocked_by_default", false, "Otherwise an occurrence or resolution delivers it (unlock_items).")
	if not data.get("pages") is Array:
		data["pages"] = []
	var pages := _form.section(_body, "Pages")
	_list(pages, data["pages"], "Page", func(box: VBoxContainer, item: Variant, _index: int) -> void:
		var page: Dictionary = item
		var id_row := HBoxContainer.new()
		box.add_child(id_row)
		var id_label := Label.new()
		id_label.text = "ID  %s" % page.get("id", "")
		id_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		id_label.add_theme_color_override("font_color", StudioForm.MUTED)
		id_row.add_child(id_label)
		var rename := Button.new()
		rename.text = "Rename page ID…"
		rename.pressed.connect(func() -> void: host.ask_rename_page(str(page.get("id", ""))))
		id_row.add_child(rename)
		_form.number(box, "Page number", page, "page_number", 1, 9999)
		_form.line(box, "Heading", page, "heading")
		_form.area(box, "Body", page, "body", 110)
		_form.line(box, "Caption", page, "caption")
		_form.id_field(box, "Illustration", page, "illustration", "asset", false, "An imported picture already in the game (res://assets/...)."),
		func() -> Variant:
			var used := {}
			for page: Variant in data["pages"]:
				used[str((page as Dictionary).get("id", ""))] = true
			var id := StudioIds.unique("page", record.id.trim_prefix("book_") + "_page", func(candidate: String) -> bool:
				return used.has(candidate) or host.workspace.has_id(candidate) or host.catalog.has(candidate))
			return {"id": id, "page_number": (data["pages"] as Array).size() + 1, "heading": "", "body": "", "illustration": null, "linked_scripture": []},
		"+ Page")


func _interlude() -> void:
	var data := record.data
	var main := _form.section(_body, "Illustrated interlude")
	_form.note(main, "Authored in the game's interlude format and checked by its own loader. An occurrence presented as an interlude plays it in the office (or a recollection during a conversation).")
	_form.line(main, "Title", data, "title")
	_form.check(main, "Reader may go back", data, "allow_back", true)
	_form.check(main, "Reader may skip", data, "allow_skip", false)
	_form.check(main, "Can be read again", data, "repeatable", true)
	if not data.get("end") is Dictionary:
		data["end"] = {}
	_form.line(main, "Last button", data["end"], "label", "Return to the desk")
	var show := Button.new()
	show.text = "Show in the game's interlude player"
	show.tooltip_text = "Exports to the playtest folder and opens the accepted InterludePlayer on this sequence (a separate window)."
	show.pressed.connect(func() -> void: host.show_interlude(record.id))
	main.add_child(show)
	if not data.get("beats") is Array:
		data["beats"] = []
	var beats := _form.section(_body, "Beats")
	_list(beats, data["beats"], "Beat", func(box: VBoxContainer, item: Variant, _index: int) -> void:
		var beat: Dictionary = item
		_form.line(box, "Beat ID", beat, "id", "", "Local to this sequence; used by saves to resume.")
		_form.choice(box, "Layout", beat, "layout", ["illustration", "text"], true)
		_form.id_field(box, "Picture", beat, "image", "asset", false, "An imported picture already in the game.")
		_form.choice(box, "Fit", beat, "fit", ["contain", "cover"], true)
		_focus(box, beat)
		_form.choice(box, "Transition", beat, "transition", ["cut", "fade", "dissolve"], true)
		_form.choice(box, "Tone (text only)", beat, "tone", ["day", "night"], true)
		_form.line(box, "Caption", beat, "caption")
		_form.line(box, "Speaker", beat, "speaker")
		_form.area(box, "Text", beat, "text", 80),
		func() -> Variant:
			return {"id": "beat_%d" % ((data["beats"] as Array).size() + 1), "layout": "text", "text": ""},
		"+ Beat")


func _focus(parent: Control, beat: Dictionary) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = "Focus (cover only)"
	label.custom_minimum_size.x = StudioForm.LABEL_WIDTH
	row.add_child(label)
	var on := CheckBox.new()
	on.button_pressed = beat.get("focus") is Array
	row.add_child(on)
	var spins: Array[SpinBox] = []
	for i in 2:
		var spin := SpinBox.new()
		spin.min_value = 0.0
		spin.max_value = 1.0
		spin.step = 0.05
		spin.value = float(beat["focus"][i]) if beat.get("focus") is Array and (beat["focus"] as Array).size() == 2 else 0.5
		spin.editable = on.button_pressed
		spin.prefix = "x" if i == 0 else "y"
		row.add_child(spin)
		spins.append(spin)
	var write := func() -> void:
		if on.button_pressed:
			beat["focus"] = [spins[0].value, spins[1].value]
		else:
			beat.erase("focus")
		host.record_edited()
	on.toggled.connect(func(enabled: bool) -> void:
		for spin in spins:
			spin.editable = enabled
		write.call())
	for spin in spins:
		spin.value_changed.connect(func(_v: float) -> void: write.call())


func _conversation() -> void:
	var data := record.data
	var mode := str(data.get("mode", "telephone"))
	var main := _form.section(_body, "Conversation", "exports as a call" if mode == "telephone" else "exports as a conversation at the door")
	_form.note(main, "A telephone call rings in the office when its condition holds; an encounter comes as a knock at the door. A conversation at a place (at_place) is not exported: in the game it belongs to that place's feature in the atlas.")
	_form.choice(main, "Kind", data, "mode", StudioSchema.CONVERSATION_MODES, false)
	_form.line(main, "Title", data, "title")
	_form.id_field(main, "Character", data, "character", "character", false)
	_form.check(main, "Optional (can be missed)", data, "optional", true)
	_form.area(main, "If missed", data, "missed_text", 44)
	_form.condition(_body, "When it happens", data, "condition", true)
	if not data.get("beats") is Array:
		data["beats"] = []
	var beats := _form.section(_body, "Lines")
	_list(beats, data["beats"], "Line", func(box: VBoxContainer, item: Variant, _index: int) -> void:
		_form.line(box, "Speaker", item, "speaker", "(narration)")
		_form.area(box, "Text", item, "text", 50),
		func() -> Variant: return {"speaker": "", "text": ""},
		"+ Line")
	_form.effects(_body, "What it does", data, "effects")


## A list of dictionaries with move up/down and remove per item.
func _list(parent: Control, items: Array, noun: String, make: Callable, fresh: Callable, add_text: String) -> void:
	var box := VBoxContainer.new()
	parent.add_child(box)
	var rebuild_list := func(self_ref: Callable) -> void:
		for child in box.get_children():
			child.queue_free()
		for i in items.size():
			if not items[i] is Dictionary:
				_form.note(box, "%s %d is not an object; kept as it is." % [noun, i + 1], Color(0.9, 0.4, 0.35))
				continue
			var panel := PanelContainer.new()
			var style := StyleBoxFlat.new()
			style.bg_color = Color(1, 1, 1, 0.035)
			style.set_corner_radius_all(4)
			style.set_content_margin_all(8)
			panel.add_theme_stylebox_override("panel", style)
			box.add_child(panel)
			var inner := VBoxContainer.new()
			panel.add_child(inner)
			var head := HBoxContainer.new()
			inner.add_child(head)
			var title := Label.new()
			title.text = "%s %d" % [noun, i + 1]
			title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			head.add_child(title)
			for spec: Array in [["↑", -1], ["↓", 1]]:
				var move := Button.new()
				move.text = spec[0]
				move.disabled = (i == 0 and spec[1] == -1) or (i == items.size() - 1 and spec[1] == 1)
				var delta: int = spec[1]
				move.pressed.connect(func() -> void:
					var item: Variant = items[i]
					items.remove_at(i)
					items.insert(i + delta, item)
					host.record_edited()
					self_ref.call(self_ref))
				head.add_child(move)
			var remove := Button.new()
			remove.text = "Remove"
			remove.pressed.connect(func() -> void:
				items.remove_at(i)
				host.record_edited()
				self_ref.call(self_ref))
			head.add_child(remove)
			make.call(inner, items[i], i)
		var add := Button.new()
		add.text = add_text
		add.pressed.connect(func() -> void:
			items.append(fresh.call())
			host.record_edited()
			self_ref.call(self_ref))
		box.add_child(add)
	rebuild_list.call(rebuild_list)


# --- Status and links -----------------------------------------------------------------

func refresh_status() -> void:
	if _status == null or record == null or host.report == null:
		return
	for child in _status.get_children():
		child.queue_free()
	for child in _links.get_children():
		child.queue_free()
	var report: StudioValidator.Report = host.report
	var export_line := Label.new()
	export_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var status: Array = host.export_status(record)
	export_line.text = status[0]
	export_line.add_theme_color_override("font_color", status[1])
	_status.add_child(export_line)
	var item := report.campaign.node(record.id)
	if item and report.explorer:
		var when := Label.new()
		when.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		when.add_theme_color_override("font_color", Color(0.78, 0.84, 0.92))
		when.text = host.when_text(record.id)
		_status.add_child(when)
	for d in report.for_record(record.id):
		var line := Label.new()
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.text = "%s  %s%s" % [d.severity.to_upper(), d.message, "" if d.field.is_empty() else "  (%s)" % d.field]
		line.add_theme_color_override("font_color", host.severity_colour(d.severity))
		_status.add_child(line)
	_link_row("Depends on", report.graph.dependencies(record.id) if report.graph else [])
	_link_row("Leads to", report.graph.dependents(record.id) if report.graph else [])
	_link_row("Named by", host.referrers(record.id))


func _link_row(title: String, links: Array) -> void:
	if links.is_empty():
		return
	var row := HFlowContainer.new()
	_links.add_child(row)
	var label := Label.new()
	label.text = title + ":"
	label.add_theme_color_override("font_color", StudioForm.MUTED)
	row.add_child(label)
	for link: Array in links:
		var button := Button.new()
		var id: String = link[0]
		var name: String = host.name_of(id)
		button.text = name if name.length() <= 42 else name.left(40) + "…"
		button.tooltip_text = "%s\n%s (%s)" % [name, id, link[1]]
		button.pressed.connect(func() -> void: host.select(id))
		row.add_child(button)


# --- Game resources and the campaign ----------------------------------------------------

func show_game(id: String) -> void:
	clear()
	_game_entry = id
	var entry: StudioCatalog.Entry = host.catalog.entry(id)
	if entry == null:
		show_nothing("%s is not in the game's library." % id)
		return
	var main := _form.section(_body, "Existing game %s (read only)" % entry.kind, "linked, not copied", StudioForm.ACCEPTED)
	_form.note(main, "%s\nID %s%s" % [entry.label, id, "" if entry.parent.is_empty() else "\nin %s" % host.name_of(entry.parent)],
		Color(0.85, 0.85, 0.82))
	if not entry.path.is_empty():
		_form.note(main, "File: %s" % entry.path)
	_form.note(main, "Records link to this by ID. The export lists the game's own file, so the content stays where Lab 003 and the game keep it.")
	var users: Array = host.referrers(id)
	if entry.kind in ["book", "map", "artifact"]:
		for child_id in host.catalog.ids({"book": "page", "map": "pin", "artifact": "view"}[entry.kind]):
			if host.catalog.entry(child_id).parent == id:
				users.append_array(host.referrers(child_id))
	_links = VBoxContainer.new()
	_body.add_child(_links)
	_link_row("Used by", users)
	if users.is_empty():
		_form.note(_body, "Nothing in this workspace uses it yet.")


func show_campaign() -> void:
	clear()
	var ws: StudioWorkspace = host.workspace
	var main := _form.section(_body, "Campaign")
	var proxy := {"title": ws.title, "slug": ws.slug, "library_id": ws.library_id, "content_version": ws.content_version,
		"horizon_days": ws.horizon_days, "include_bible": ws.include_bible, "notes": ws.notes}
	var form := StudioForm.new(host, func() -> void:
		ws.title = str(proxy["title"])
		ws.slug = str(proxy["slug"])
		ws.library_id = str(proxy["library_id"])
		ws.content_version = str(proxy["content_version"])
		ws.horizon_days = int(proxy["horizon_days"])
		ws.include_bible = bool(proxy["include_bible"])
		ws.notes = str(proxy["notes"])
		host.record_edited())
	form.line(main, "Title", proxy, "title")
	form.line(main, "Short name", proxy, "slug", "", "Used for the playtest folder and scenario save names.")
	form.line(main, "Library ID", proxy, "library_id", "library_…", "The exported library's id (saves are tied to it).")
	form.line(main, "Content version", proxy, "content_version")
	form.number(main, "Preview days", proxy, "horizon_days", 1, 60, false, "How many days the overview and preview explore (at least one past the latest fixed day).")
	form.check(main, "Include the Bible", proxy, "include_bible", true, "List the game's Bible in the export (needed for Scripture evidence).")
	form.area(main, "Notes", proxy, "notes", 80)
	if host.report:
		var r: StudioValidator.Report = host.report
		form.note(_body, "%d records · %d errors · %d warnings · %d pending · explored %d progressions%s" % [ws.records.size(),
			r.count("error"), r.count("warning"), r.count("pending"), r.explorer.explored if r.explorer else 0,
			"" if r.explorer == null or r.explorer.complete else " (stopped at its limit)"])
