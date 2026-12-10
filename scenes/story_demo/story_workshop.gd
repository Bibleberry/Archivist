class_name StoryWorkshop
extends Control
## Build 015 interactive demonstration: chapters and story occurrences over synthetic
## inquiries, with a harness-controlled phase (docs/story_workshop.md §6).
##
##   godot --path . res://scenes/story_demo/story_workshop.tscn
##   godot --path . res://scenes/story_demo/story_workshop.tscn -- --story-save=user://other.json
##
## Independent of the office: it never touches the production session or save slot.
## The harness column stands in for Build 013's day/night phase and for the office's
## reading views; everything else is the reusable story capability.

const MANIFEST := "res://content/story_demo/story_demo.json"
const BROKEN_FIXTURE := "res://tests/fixtures/story_broken.json"
const DEFAULT_SAVE := "user://story_workshop/demo_save.json"
const KIND_ACTION := {
	&"correspondence": "Open the letter", &"knock": "Answer the door",
	&"telephone": "Answer the telephone", &"sound": "Listen",
}
const KIND_MARK := {
	&"correspondence": "[Letter]", &"knock": "[Door]", &"telephone": "[Telephone]", &"sound": "[Sound]",
}

var book: StoryBook
var progress: ProgressState
var phase_source: StoryPhaseSource
var director: StoryDirector
## Synthetic research notes per inquiry (stands in for collected evidence).
var notes: Dictionary = {}
var save_path := DEFAULT_SAVE
var status_message := ""

var _header: Label
var _status: Label
var _cue_box: VBoxContainer
var _inquiry_box: VBoxContainer
var _journal: VBoxContainer
var _validation: Label
var _reading_button: Button
var _evening_button: Button
var _morning_button: Button
var _player: AudioStreamPlayer


func _ready() -> void:
	theme = load("res://scenes/ui/archivist_theme.tres")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--story-save="):
			save_path = arg.trim_prefix("--story-save=")
	var loaded := StoryBook.load_file(MANIFEST)
	if not loaded.is_ok():
		push_error("\n".join(loaded.errors))
		return
	book = loaded.book
	_build_ui()
	new_demo()


func new_demo() -> void:
	progress = ProgressState.new()
	phase_source = StoryPhaseSource.new()
	notes = {}
	director = StoryDirector.new(book, progress, phase_source)
	director.checkpoint()
	status_message = "A new demonstration has begun."
	refresh()


# --- Player and harness actions (also used by the tests) ---------------------------

func eligible_cases() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in progress.explicitly_unlocked_cases:
		if not progress.received_cases.has(id):
			out.append(id)
	return out


func open_cases() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in progress.received_cases:
		if not progress.resolved_cases.has(id):
			out.append(id)
	return out


func take_on(case_id: StringName) -> bool:
	if not eligible_cases().has(case_id):
		return false
	progress.received_cases.append(case_id)
	return _after_change("You took on %s." % book.known_cases[case_id])


func add_note(case_id: StringName) -> bool:
	if not open_cases().has(case_id):
		return false
	var list: Array = notes.get(String(case_id), [])
	list.append("Note %d (synthetic)" % (list.size() + 1))
	notes[String(case_id)] = list
	return _after_change("A note was added to %s." % book.known_cases[case_id])


func resolve(case_id: StringName) -> bool:
	if not open_cases().has(case_id) or (notes.get(String(case_id), []) as Array).is_empty():
		return false
	progress.resolved_cases.append(case_id)
	return _after_change("%s is resolved." % book.known_cases[case_id])


## Harness: day -> night (same day).
func evening() -> bool:
	if phase_source.phase != StoryPhaseSource.DAY:
		return false
	phase_source.phase = StoryPhaseSource.NIGHT
	return _after_change("Evening falls (harness phase input).")


## Harness: night -> the next day.
func morning() -> bool:
	if phase_source.phase != StoryPhaseSource.NIGHT:
		return false
	phase_source.phase = StoryPhaseSource.DAY
	progress.day += 1
	return _after_change("Morning of day %d (harness phase input)." % progress.day)


## Harness: stands in for an open reading or inspection view.
func set_reading(on: bool) -> void:
	phase_source.busy = on
	director.checkpoint()
	status_message = "Reading: nothing will interrupt." if on else "You look up from your reading."
	refresh()


func attend() -> bool:
	var o := director.presentable()
	if o == null:
		return false
	director.present(o.id)
	if o.has_sound and _player != null and is_inside_tree():
		_player.play()
	status_message = ""
	refresh()
	return true


func acknowledge() -> bool:
	var o := director.showing()
	if o == null or not director.acknowledge(o.id):
		return false
	status_message = "Set aside: %s." % o.heading
	refresh()
	return true


func let_pass() -> bool:
	var o := director.showing()
	if o == null or not director.let_pass(o.id):
		return false
	status_message = "You let it pass."
	refresh()
	return true


func save_game() -> Error:
	DirAccess.make_dir_recursive_absolute(save_path.get_base_dir())
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		status_message = "Could not save: %s" % error_string(FileAccess.get_open_error())
		refresh()
		return FileAccess.get_open_error()
	f.store_string(StorySave.to_json(director, {"notes": notes}))
	f.close()
	status_message = "Saved."
	refresh()
	return OK


func load_game() -> bool:
	if not FileAccess.file_exists(save_path):
		status_message = "There is no saved demonstration yet."
		refresh()
		return false
	var loaded := StorySave.from_json(FileAccess.get_file_as_string(save_path), book)
	if not loaded.is_ok():
		status_message = "The save was refused: %s" % "; ".join(loaded.errors)
		refresh()
		return false
	progress = loaded.progress
	phase_source = StoryPhaseSource.new()
	phase_source.phase = loaded.phase
	notes = (loaded.extra.get("notes", {}) as Dictionary).duplicate(true)
	director = StoryDirector.new(book, progress, phase_source, loaded.state)
	director.checkpoint()
	status_message = "Restored."
	refresh()
	return true


func validate_reports() -> String:
	var lines: PackedStringArray = []
	var demo := StoryValidator.validate(book)
	lines.append("Demonstration manifest: %s" % ("no problems found." if demo.is_ok() and demo.warnings.is_empty() else ""))
	lines.append_array(demo.lines())
	var broken := StoryBook.load_file(BROKEN_FIXTURE)
	lines.append("Deliberately broken fixture (expected failures):")
	if broken.is_ok():
		lines.append_array(StoryValidator.validate(broken.book).lines())
	else:
		lines.append_array(broken.errors)
	return "\n".join(lines)


func _after_change(message: String) -> bool:
	director.checkpoint()
	status_message = message
	refresh()
	return true


# --- Presentation -------------------------------------------------------------------

## Every piece of text the player can currently see (for the spoiler checks).
func visible_text() -> String:
	var parts: PackedStringArray = []
	_collect_text(self, parts)
	return "\n".join(parts)


func _collect_text(node: Node, parts: PackedStringArray) -> void:
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():
		return
	if node is Label:
		parts.append((node as Label).text)
	elif node is Button:
		parts.append((node as Button).text)
	for child in node.get_children():
		_collect_text(child, parts)


func refresh() -> void:
	if _header == null:
		return
	var chapter := director.current_chapter()
	_header.text = "Day %d · %s · %s" % [progress.day,
		"Daytime" if phase_source.phase == StoryPhaseSource.DAY else "Night",
		chapter.label if chapter != null else "Before the first chapter"]
	_status.text = status_message
	_reading_button.text = "Reading: on (press to look up)" if phase_source.busy else "Reading: off (press to open a book)"
	_evening_button.disabled = phase_source.phase != StoryPhaseSource.DAY
	_morning_button.disabled = phase_source.phase != StoryPhaseSource.NIGHT
	_fill_cue()
	_fill_inquiries()
	_fill_journal()


func _fill_cue() -> void:
	_clear(_cue_box)
	var shown := director.showing()
	if shown != null:
		_cue_box.add_child(_label("%s  %s" % [KIND_MARK[shown.kind], shown.heading], 22))
		_cue_box.add_child(_label(shown.body))
		var row := HBoxContainer.new()
		var ack := _button("Set it aside" if shown.lifecycle == StoryOccurrence.LIFECYCLE_ACKNOWLEDGE else "Look into it", acknowledge)
		row.add_child(ack)
		if shown.optional:
			row.add_child(_button("Let it pass", let_pass))
		_cue_box.add_child(row)
		return
	var next := director.presentable()
	if next != null:
		var caption := "%s  %s" % [KIND_MARK[next.kind], next.cue]
		if next.has_sound:
			caption += "  [sound]"
		_cue_box.add_child(_label(caption, 20))
		_cue_box.add_child(_button(KIND_ACTION[next.kind], attend))
		return
	_cue_box.add_child(_label("All is quiet in the office."))


func _fill_inquiries() -> void:
	_clear(_inquiry_box)
	var any := false
	for id in eligible_cases():
		any = true
		var row := HBoxContainer.new()
		row.add_child(_label("%s (not yet taken on)" % book.known_cases[id]))
		row.add_child(_button("Take on", take_on.bind(id)))
		_inquiry_box.add_child(row)
	for id in open_cases():
		any = true
		var count := (notes.get(String(id), []) as Array).size()
		var row := HBoxContainer.new()
		row.add_child(_label("%s · open · %d note%s" % [book.known_cases[id], count, "" if count == 1 else "s"]))
		row.add_child(_button("Add a note", add_note.bind(id)))
		var r := _button("Resolve", resolve.bind(id))
		r.disabled = count == 0
		row.add_child(r)
		_inquiry_box.add_child(row)
	for id in progress.resolved_cases:
		any = true
		_inquiry_box.add_child(_label("%s · resolved" % book.known_cases[id]))
	if not any:
		_inquiry_box.add_child(_label("No inquiries yet."))


func _fill_journal() -> void:
	_clear(_journal)
	for entry in director.journal():
		var prefix := "Day %d: " % entry["day"]
		_journal.add_child(_label(prefix + ("Began " if entry["what"] == &"entered" else "") + str(entry["text"])))


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.13, 0.11, 0.09)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	scroll.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)
	root.add_child(_label("Story workshop (Build 015 demonstration, synthetic)", 14))
	_header = _label("", 26)
	root.add_child(_header)
	_status = _label("")
	root.add_child(_status)
	var cols := HFlowContainer.new()
	cols.add_theme_constant_override("h_separation", 24)
	root.add_child(cols)

	var office := _column(cols, "The office")
	_cue_box = VBoxContainer.new()
	office.add_child(_cue_box)
	office.add_child(_label("Inquiries", 18))
	_inquiry_box = VBoxContainer.new()
	office.add_child(_inquiry_box)

	var harness := _column(cols, "Harness (stands in for Build 013 and the office views)")
	_evening_button = _button("Evening falls", evening)
	harness.add_child(_evening_button)
	_morning_button = _button("Next morning", morning)
	harness.add_child(_morning_button)
	_reading_button = _button("", func() -> void: set_reading(not phase_source.busy))
	harness.add_child(_reading_button)
	var row := HBoxContainer.new()
	row.add_child(_button("Save", save_game))
	row.add_child(_button("Restore", load_game))
	row.add_child(_button("New demonstration", new_demo))
	harness.add_child(row)
	harness.add_child(_button("Run authoring checks", func() -> void: _validation.text = validate_reports()))
	_validation = _label("", 13)
	harness.add_child(_validation)

	var journal_col := _column(cols, "Journal (what has happened)")
	_journal = VBoxContainer.new()
	journal_col.add_child(_journal)

	_player = AudioStreamPlayer.new()
	_player.stream = KnockSound.stream()
	add_child(_player)


func _column(parent: Control, title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(340, 0)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(_label(title, 18))
	return box


func _label(text: String, size := 16) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(160, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", size)
	return l


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(func() -> void: action.call())
	return b


func _clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
