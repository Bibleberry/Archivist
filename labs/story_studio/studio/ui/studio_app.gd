class_name StudioApp
extends Control
## Archivist Story Studio: the window. Outline on the left, overview and preview in the
## middle, the contextual editor on the right, diagnostics below.
##
## The studio is a separate Godot project. It reads the game's content as data (the
## catalog), keeps its own workspace files, and runs the accepted game only as a
## separate process (StudioBridge) to check exports, build scenario saves and play.
##
## Command line (after `--`): --open=<workspace>, --sample (open the sample as an
## unsaved copy), --game=<game folder>, --select=<id>, --tab=overview|preview,
## --find=<day>:<day|night> (preview: find an ordinary way to that moment),
## --screenshot=<png> (save the window once laid out, then quit).

const SAMPLE := "res://samples/miniature_campaign.storystudio.json"
## Tests point these elsewhere so they never touch an author's settings or recovery copy.
static var settings_file := "user://settings.cfg"
static var recovery_file := "user://recovery.storystudio.json"
const SEVERITY_COLOUR := {"error": Color(0.93, 0.4, 0.35), "warning": Color(0.92, 0.75, 0.3),
	"pending": Color(0.9, 0.6, 0.2), "info": Color(0.6, 0.7, 0.8)}

var workspace: StudioWorkspace
var catalog: StudioCatalog
var report: StudioValidator.Report
var picker: StudioPicker
var bridge: StudioBridge
var game_root := ""
var godot_path := ""
var last_export_folder := ""

var outline: StudioOutline
var inspector: StudioInspector
var timeline: StudioTimeline
var preview: StudioPreview
var tabs: TabContainer
var cell_detail: RichTextLabel
var diagnostics: Tree
var diag_filters: Dictionary = {}
var status_bar: Label
var _validate_timer: Timer
var _selected := ""
var _game_diagnostics: Array[StudioValidator.Diagnostic] = []
var _file_dialog: FileDialog
var _message: AcceptDialog
var _confirm: ConfirmationDialog
var _prompt: ConfirmationDialog
var _prompt_edit: LineEdit
var _prompt_note: Label
var _pending_confirm: Callable
var _pending_prompt: Callable
var _screenshot := ""


func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var args := _args()
	_load_settings()
	if args.has("game"):
		game_root = StudioFiles.clean(str(args["game"]))
	if game_root.is_empty():
		game_root = default_game_root()
	_build()
	_open_catalog()
	var recovered := false
	if args.has("open"):
		_open_path(ProjectSettings.globalize_path(str(args["open"])) if str(args["open"]).begins_with("res://") else str(args["open"]))
	elif args.has("sample"):
		open_sample()
	else:
		recovered = _offer_recovery()
		if not recovered:
			_set_workspace(StudioWorkspace.new())
	if args.has("tab"):
		tabs.current_tab = 1 if args["tab"] == "preview" else 0
	_validate_now()
	if args.has("select"):
		select(str(args["select"]))
	if args.has("find"):
		var parts := str(args["find"]).split(":")
		tabs.current_tab = 1
		preview.find_way(int(parts[0]), parts[1] if parts.size() > 1 else "day")
	if args.has("screenshot"):
		_screenshot = str(args["screenshot"])
		_take_screenshot.call_deferred()


func _args() -> Dictionary:
	var parsed := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--"):
			var parts := arg.trim_prefix("--").split("=", true, 1)
			parsed[parts[0]] = parts[1] if parts.size() > 1 else true
	return parsed


## The repository that holds this lab: labs/story_studio sits two levels down.
static func default_game_root() -> String:
	return StudioFiles.clean(ProjectSettings.globalize_path("res://").path_join("../.."))


# --- Layout ---------------------------------------------------------------------------------

func _build() -> void:
	var background := ColorRect.new()
	background.color = Color(0.13, 0.135, 0.145)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 4)
	add_child(root)
	root.add_child(_toolbar())
	var main := HSplitContainer.new()
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(main)
	outline = StudioOutline.new(self)
	main.add_child(outline)
	var right := HSplitContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.split_offset = -10
	main.add_child(right)
	var centre := VSplitContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.custom_minimum_size.x = 400
	centre.split_offset = 470
	right.add_child(centre)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	centre.add_child(tabs)
	var overview := VSplitContainer.new()
	overview.name = "Overview"
	overview.split_offset = 330
	tabs.add_child(overview)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overview.add_child(scroll)
	timeline = StudioTimeline.new(self)
	timeline.tooltip_text = " "
	timeline.cell_chosen.connect(_show_cell)
	timeline.item_chosen.connect(func(id: String) -> void: select(id))
	scroll.add_child(timeline)
	cell_detail = RichTextLabel.new()
	cell_detail.bbcode_enabled = true
	cell_detail.selection_enabled = true
	cell_detail.meta_clicked.connect(func(meta: Variant) -> void: select(str(meta)))
	cell_detail.text = "Click a day or night column to list what can happen then."
	overview.add_child(cell_detail)
	preview = StudioPreview.new(self)
	preview.name = "Preview"
	tabs.add_child(preview)
	centre.add_child(_diagnostics_panel())
	inspector = StudioInspector.new(self)
	right.add_child(inspector)
	status_bar = Label.new()
	status_bar.add_theme_color_override("font_color", Color(0.7, 0.7, 0.68))
	root.add_child(status_bar)
	picker = StudioPicker.new()
	add_child(picker)
	_validate_timer = Timer.new()
	_validate_timer.one_shot = true
	_validate_timer.wait_time = 0.35
	_validate_timer.timeout.connect(_validate_now)
	add_child(_validate_timer)
	_message = AcceptDialog.new()
	_message.dialog_autowrap = true
	_message.min_size = Vector2i(620, 200)
	add_child(_message)
	_confirm = ConfirmationDialog.new()
	_confirm.dialog_autowrap = true
	_confirm.min_size = Vector2i(560, 160)
	_confirm.confirmed.connect(func() -> void:
		if _pending_confirm.is_valid():
			_pending_confirm.call())
	add_child(_confirm)
	_prompt = ConfirmationDialog.new()
	_prompt.min_size = Vector2i(560, 170)
	var prompt_box := VBoxContainer.new()
	_prompt.add_child(prompt_box)
	_prompt_note = Label.new()
	_prompt_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_box.add_child(_prompt_note)
	_prompt_edit = LineEdit.new()
	prompt_box.add_child(_prompt_edit)
	_prompt.register_text_enter(_prompt_edit)
	_prompt.confirmed.connect(func() -> void:
		if _pending_prompt.is_valid():
			_pending_prompt.call(_prompt_edit.text))
	add_child(_prompt)
	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.use_native_dialog = false
	_file_dialog.min_size = Vector2i(900, 560)
	add_child(_file_dialog)


func _toolbar() -> Control:
	var bar := HFlowContainer.new()
	var actions := [
		["New", new_workspace], ["Open…", open_dialog], ["Open sample", open_sample], ["Save", save],
		["Save as…", save_as_dialog], ["|", null], ["Validate", _validate_now], ["Export…", export_dialog],
		["Check in game", check_in_game], ["Play in game", play_export_in_game], ["|", null], ["Settings…", settings_dialog],
	]
	for action: Array in actions:
		if action[0] == "|":
			bar.add_child(VSeparator.new())
			continue
		var button := Button.new()
		button.text = action[0]
		button.pressed.connect(action[1])
		bar.add_child(button)
	var title := Label.new()
	title.text = "   Archivist Story Studio (Lab 004)"
	title.add_theme_color_override("font_color", Color(0.92, 0.86, 0.72))
	bar.add_child(title)
	return bar


func _diagnostics_panel() -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size.y = 150
	var head := HFlowContainer.new()
	box.add_child(head)
	var label := Label.new()
	label.text = "Diagnostics"
	label.add_theme_color_override("font_color", Color(0.92, 0.86, 0.72))
	head.add_child(label)
	for severity in ["error", "warning", "pending", "info"]:
		var toggle := CheckBox.new()
		toggle.text = severity
		toggle.button_pressed = severity != "info"
		toggle.add_theme_color_override("font_color", SEVERITY_COLOUR[severity])
		toggle.toggled.connect(func(_on: bool) -> void: _fill_diagnostics())
		diag_filters[severity] = toggle
		head.add_child(toggle)
	var legend := Label.new()
	legend.text = "  error: proven, blocks export · warning: uncertain · pending: provisional, never exported"
	legend.add_theme_color_override("font_color", Color(0.55, 0.55, 0.53))
	legend.add_theme_font_size_override("font_size", 11)
	head.add_child(legend)
	diagnostics = Tree.new()
	diagnostics.size_flags_vertical = Control.SIZE_EXPAND_FILL
	diagnostics.hide_root = true
	diagnostics.columns = 3
	diagnostics.set_column_expand(0, false)
	diagnostics.set_column_custom_minimum_width(0, 80)
	diagnostics.set_column_expand(1, false)
	diagnostics.set_column_custom_minimum_width(1, 240)
	diagnostics.item_selected.connect(func() -> void:
		var item := diagnostics.get_selected()
		if item and not str(item.get_metadata(0)).is_empty():
			select(str(item.get_metadata(0))))
	box.add_child(diagnostics)
	return box


# --- Settings ---------------------------------------------------------------------------------

func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(settings_file) == OK:
		game_root = str(config.get_value("studio", "game_root", ""))
		godot_path = str(config.get_value("studio", "godot", ""))
		last_export_folder = str(config.get_value("studio", "last_export_folder", ""))


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("studio", "game_root", game_root)
	config.set_value("studio", "godot", godot_path)
	config.set_value("studio", "last_export_folder", last_export_folder)
	config.save(settings_file)


func _open_catalog() -> void:
	catalog = StudioCatalog.load_from(game_root)
	bridge = StudioBridge.new(game_root, godot_path)
	if not catalog.problems.is_empty():
		_show_message("The game folder could not be read",
			"Game folder: %s\n\n%s\n\nChoose the Archivist game folder in Settings." % [game_root, "\n".join(catalog.problems)])


func settings_dialog() -> void:
	_ask("Game folder (the accepted Archivist project; read only, except its studio_playtest/ folder)", game_root,
		func(text: String) -> void:
			game_root = StudioFiles.clean(text.strip_edges())
			_save_settings()
			_open_catalog()
			_validate_now(),
		"Godot executable used to run the game: %s\n(set by editing %s; empty uses this studio's own executable)" % [
			bridge.executable if bridge else OS.get_executable_path(), ProjectSettings.globalize_path(settings_file)])


# --- Workspace files ----------------------------------------------------------------------

func _set_workspace(ws: StudioWorkspace) -> void:
	if workspace and workspace.changed.is_connected(_on_workspace_changed):
		workspace.changed.disconnect(_on_workspace_changed)
	workspace = ws
	workspace.changed.connect(_on_workspace_changed)
	_selected = ""
	_game_diagnostics.clear()
	inspector.show_campaign()
	_validate_now()
	preview.restart_preview()
	_update_title()


func _guard(then: Callable) -> void:
	if workspace and workspace.dirty:
		_ask_confirm("Discard unsaved changes to “%s”?" % workspace.title, then)
	else:
		then.call()


func new_workspace() -> void:
	_guard(func() -> void:
		var ws := StudioWorkspace.new()
		_set_workspace(ws))


func open_sample() -> void:
	_guard(func() -> void:
		var problems: PackedStringArray = []
		var ws := StudioWorkspace.load_file(ProjectSettings.globalize_path(SAMPLE), problems)
		if ws == null:
			_show_message("The sample could not be opened", "\n".join(problems))
			return
		ws.path = ""
		ws.dirty = false
		_set_workspace(ws)
		_status("Opened the sample as an unsaved copy: Save as… to keep your changes (the sample itself is never overwritten)."))


func open_dialog() -> void:
	_guard(func() -> void:
		_choose_file(FileDialog.FILE_MODE_OPEN_FILE, ["*.storystudio.json ; Story Studio workspace"], func(path: String) -> void:
			_open_path(path)))


func _open_path(path: String) -> void:
	var problems: PackedStringArray = []
	var ws := StudioWorkspace.load_file(path, problems)
	if ws == null:
		_show_message("Could not open the workspace", "%s\n\n%s" % [path, "\n".join(problems)])
		if workspace == null:
			_set_workspace(StudioWorkspace.new())
		return
	_set_workspace(ws)
	if not problems.is_empty():
		_show_message("Opened with remarks", "\n".join(problems))
	_status("Opened %s" % path)


func save() -> void:
	if workspace.path.is_empty():
		save_as_dialog()
		return
	_save_to(workspace.path)


func save_as_dialog() -> void:
	_choose_file(FileDialog.FILE_MODE_SAVE_FILE, ["*.storystudio.json ; Story Studio workspace"], func(path: String) -> void:
		var target := path if path.ends_with(".storystudio.json") else path.trim_suffix(".json") + ".storystudio.json"
		if StudioFiles.clean(target) == StudioFiles.clean(ProjectSettings.globalize_path(SAMPLE)):
			_show_message("Not saved", "That is the lab's own sample. Save your copy somewhere else.")
			return
		_save_to(target))


func _save_to(path: String) -> void:
	var problem := workspace.save(path)
	if not problem.is_empty():
		_show_message("Not saved", "%s\n\nNothing was changed on disk except, at most, a temporary file next to it." % problem)
		return
	_clear_recovery()
	_update_title()
	_status("Saved %s (the previous version is kept as %s)." % [path, StudioFiles.backup_path(path).get_file()])


func _write_recovery() -> void:
	if workspace and workspace.dirty:
		var file := FileAccess.open(recovery_file, FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify({"path": workspace.path, "saved_at": Time.get_datetime_string_from_system(),
				"workspace": workspace.to_dict()}, "  ", false))
			file.close()


func _clear_recovery() -> void:
	if FileAccess.file_exists(recovery_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(recovery_file))


func _offer_recovery() -> bool:
	if not FileAccess.file_exists(recovery_file):
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(recovery_file))
	if not data is Dictionary or not (data as Dictionary).get("workspace") is Dictionary:
		return false
	var problems: PackedStringArray = []
	var ws := StudioWorkspace.from_dict(data["workspace"], problems)
	if ws == null:
		return false
	ws.path = str(data.get("path", ""))
	_set_workspace(StudioWorkspace.new())
	_ask_confirm("Unsaved work from %s was recovered (%s). Open it? It opens unsaved; nothing on disk was changed." % [
		data.get("saved_at", "an earlier session"), ws.title], func() -> void:
			_set_workspace(ws)
			ws.dirty = true
			_update_title())
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if workspace and workspace.dirty:
			_ask_confirm("Quit without saving “%s”? (A recovery copy is kept and offered next time.)" % workspace.title, func() -> void:
				get_tree().quit())
		else:
			_clear_recovery()
			get_tree().quit()


func _choose_file(mode: FileDialog.FileMode, filters: PackedStringArray, then: Callable) -> void:
	_file_dialog.file_mode = mode
	_file_dialog.filters = filters
	for connection in _file_dialog.file_selected.get_connections():
		_file_dialog.file_selected.disconnect(connection["callable"])
	for connection in _file_dialog.dir_selected.get_connections():
		_file_dialog.dir_selected.disconnect(connection["callable"])
	_file_dialog.file_selected.connect(then, CONNECT_ONE_SHOT)
	_file_dialog.dir_selected.connect(then, CONNECT_ONE_SHOT)
	_file_dialog.popup_centered()


# --- Editing ----------------------------------------------------------------------------------

func _on_workspace_changed() -> void:
	_update_title()
	_validate_timer.start()


## Forms call this after writing a value.
func record_edited() -> void:
	workspace.touch()


func select(id: String) -> void:
	_selected = id
	if id.is_empty():
		inspector.show_campaign()
		outline.select_id("")
		return
	if id.begins_with("game:"):
		inspector.show_game(id.trim_prefix("game:"))
		return
	var record := workspace.find(id)
	if record == null:
		var owner := workspace.page_owner(id)
		if owner:
			record = owner
	if record:
		_selected = record.id
		inspector.show_record(record)
		outline.select_id(record.id)
		timeline.highlight_id = record.id
		timeline.queue_redraw()
	elif catalog.has(id):
		inspector.show_game(id)
	else:
		_status("%s is not in this workspace or the game's library." % id)


func add_record(kind: StringName) -> void:
	var current := workspace.find(_selected)
	var record := StudioTemplates.make(kind, workspace)
	if current and current.kind == kind:
		workspace.add(record, current)
	else:
		workspace.add(record)
	var filter := outline.current_chapter()
	if not filter.is_empty() and filter != "-" and kind != StudioSchema.KIND_CHAPTER:
		record.chapter = filter
	_validate_now()
	select(record.id)


func outline_action(action: String) -> void:
	var record := workspace.find(_selected)
	if record == null:
		_status("Select a record first.")
		return
	match action:
		"duplicate":
			var copy := StudioTemplates.duplicate_record(record, workspace)
			workspace.add(copy, record)
			_validate_now()
			select(copy.id)
		"delete":
			var count := workspace.reference_count(record.id)
			_ask_confirm("Delete %s “%s” (%s)?%s" % [StudioSchema.KIND_LABEL[record.kind], record.display_name(), record.id,
				"" if count == 0 else "\n\nIt is named in %d place%s; those references will be reported as missing." % [count, "" if count == 1 else "s"]],
				func() -> void:
					workspace.remove(record)
					_validate_now()
					select(""))
		"up", "down":
			if workspace.move(record, -1 if action == "up" else 1):
				_validate_now()
				outline.select_id(record.id)


func ask_rename(record: StudioRecord) -> void:
	_ask("New ID for “%s” (now %s)" % [record.display_name(), record.id], record.id, func(text: String) -> void:
		var problem := workspace.rename_id(record, text.strip_edges())
		if not problem.is_empty():
			_show_message("Not renamed", problem)
			return
		_validate_now()
		select(record.id),
		"Every reference in this workspace is updated. Saves of earlier exports name the old ID, so rename before playtesting, not after.")


func ask_rename_page(page_id: String) -> void:
	_ask("New ID for page %s" % page_id, page_id, func(text: String) -> void:
		var problem := workspace.rename_page_id(page_id, text.strip_edges())
		if not problem.is_empty():
			_show_message("Not renamed", problem)
			return
		_validate_now()
		inspector.rebuild(),
		"Every reference (evidence, action triggers) is updated.")


func chapter_filter_changed(chapter: String) -> void:
	timeline.chapter_filter = chapter if chapter != "-" else ""
	timeline.queue_redraw()


# --- Validation ------------------------------------------------------------------------------

func _validate_now() -> void:
	if workspace == null or catalog == null:
		return
	_validate_timer.stop()
	var started := Time.get_ticks_msec()
	report = StudioValidator.run(workspace, catalog)
	for d in _game_diagnostics:
		report.diagnostics.append(d)
	outline.refresh()
	timeline.refresh()
	inspector.refresh_status()
	preview.refresh()
	_fill_diagnostics()
	_write_recovery()
	_update_title()
	_status("Validated in %d ms: %s, %s, %d pending, %s; %d progressions explored%s." % [
		Time.get_ticks_msec() - started, _count(report.count("error"), "error"), _count(report.count("warning"), "warning"),
		report.count("pending"), _count(report.count("info"), "remark"), report.explorer.explored,
		"" if report.explorer.complete else " (stopped at the limit)"])


static func _count(n: int, noun: String) -> String:
	return "%d %s%s" % [n, noun, "" if n == 1 else "s"]


func _fill_diagnostics() -> void:
	diagnostics.clear()
	var root := diagnostics.create_item()
	if report == null:
		return
	for d in report.diagnostics:
		if not diag_filters[d.severity].button_pressed:
			continue
		var item := diagnostics.create_item(root)
		item.set_text(0, d.severity + ("  (game)" if d.source == "game" else ""))
		item.set_custom_color(0, SEVERITY_COLOUR[d.severity])
		item.set_text(1, name_of(d.record_id) if not d.record_id.is_empty() else "(campaign)")
		item.set_tooltip_text(1, d.record_id)
		item.set_text(2, d.message + ("" if d.field.is_empty() else "  [%s]" % d.field))
		item.set_tooltip_text(2, "%s: %s" % [d.code, d.message])
		item.set_metadata(0, d.record_id)


func worst_severity(id: String) -> String:
	if report == null:
		return ""
	var worst := ""
	for d in report.for_record(id):
		if worst.is_empty() or StudioValidator.SEVERITY_ORDER[d.severity] < StudioValidator.SEVERITY_ORDER[worst]:
			worst = d.severity
	return worst


func severity_colour(severity: String) -> Color:
	return SEVERITY_COLOUR.get(severity, Color.WHITE)


func is_pending(id: String) -> bool:
	var record := workspace.find(id)
	if record == null:
		return false
	if not StudioSchema.is_exportable_kind(record.kind):
		return true
	return report != null and report.has_code("pending_capability", id)


## [text, colour] describing what export does with a record.
func export_status(record: StudioRecord) -> Array:
	if not StudioSchema.is_exportable_kind(record.kind):
		return ["Kept and previewed here; the game has no form for it, so it is never exported.", SEVERITY_COLOUR["pending"]]
	if report and report.blocking(record.id):
		return ["Held back from export until its errors are fixed.", SEVERITY_COLOUR["error"]]
	for d in (report.for_record(record.id) if report else []):
		if d.severity == "pending":
			return ["Not exported: it uses something the game cannot run as authored here (see below).", SEVERITY_COLOUR["pending"]]
	if StudioSchema.GAME_FORM.has(record.kind):
		return ["Exports as %s." % StudioSchema.GAME_FORM[record.kind], Color(0.5, 0.8, 0.55)]
	return ["Exports to the game's schema.", Color(0.5, 0.8, 0.55)]


func status_tooltip(record: StudioRecord) -> String:
	return export_status(record)[0]


func when_text(id: String) -> String:
	if report == null or report.explorer == null:
		return ""
	var explorer := report.explorer
	var n := report.campaign.node(id)
	var parts: PackedStringArray = []
	if n and n.kind != "chapter":
		parts.append("Condition: " + StudioConditions.describe(n.condition, Callable(self, "name_of")))
	if explorer.earliest.has(id):
		var first: Array = explorer.earliest[id]
		var verb := "offered" if n and n.kind == "case" else ("begins" if n and n.kind == "chapter" else "happens")
		parts.append("Earliest the preview saw it %s: day %d, %s (on %d moment%s)." % [verb, first[0], first[1],
			(explorer.cells[id] as Dictionary).size(), "" if (explorer.cells[id] as Dictionary).size() == 1 else "s"])
	elif n:
		parts.append("The preview never saw it happen within %d days." % explorer.horizon)
	if explorer.earliest_resolved.has(id):
		var done: Array = explorer.earliest_resolved[id]
		parts.append("Earliest resolvable: day %d, %s." % [done[0], done[1]])
	return "\n".join(parts)


func referrers(id: String) -> Array:
	var out: Array = []
	for record in workspace.records:
		if record.id != id and (StudioWorkspace._count_value(record.data, id) > 0 or record.chapter == id or record.interlude == id):
			out.append([record.id, "names it"])
	return out


# --- Overview -----------------------------------------------------------------------------------

func _show_cell(day: int, phase: String) -> void:
	if report == null:
		return
	var possible := report.explorer.possible_at(day, phase)
	var lines: PackedStringArray = ["[b]Day %d, %s[/b]: what can happen then on some explored progression" % [day, phase]]
	var groups := {"scheduled": [], "conditional": [], "case": [], "chapter": [], "conversation": []}
	for id in possible:
		var n := report.campaign.node(id)
		if n == null:
			continue
		var key := n.kind if n.kind in ["case", "chapter", "conversation"] else ("conditional" if StudioConditions.is_conditional(n.condition) else "scheduled")
		groups[key].append(n)
	var titles := {"chapter": "Chapters that can begin", "scheduled": "Scheduled (calendar only)", "conditional": "Conditional (depend on facts)",
		"case": "Inquiries that can be offered", "conversation": "Calls and encounters (pending)"}
	for key: String in ["chapter", "scheduled", "conditional", "case", "conversation"]:
		if (groups[key] as Array).is_empty():
			continue
		lines.append("\n[color=#ebdbb7]%s[/color]" % titles[key])
		for n: StudioCampaign.Item in groups[key]:
			var first: Array = report.explorer.earliest.get(n.id, [0, ""])
			var always := (report.explorer.cells[n.id] as Dictionary).size() == 1
			lines.append("  [url=%s]%s[/url]%s — %s%s" % [n.id, n.label.replace("[", "("), "  (game)" if n.source == "game" else "",
				StudioConditions.describe(n.condition, Callable(self, "name_of")) if n.kind != "chapter" else "chapter",
				"" if always else "  [color=#888](also possible at %d other moment%s; earliest day %d %s)[/color]" % [
					(report.explorer.cells[n.id] as Dictionary).size() - 1, "" if (report.explorer.cells[n.id] as Dictionary).size() == 2 else "s", first[0], first[1]]])
	if possible.is_empty():
		lines.append("Nothing new can happen then.")
	lines.append("\n[color=#888]From the studio's preview of %d progressions over %d days. It shows what is possible, not what is certain or required.[/color]" % [
		report.explorer.explored, report.explorer.horizon])
	cell_detail.text = "\n".join(lines)


# --- Candidates for pickers -------------------------------------------------------------------

func name_of(id: String) -> String:
	if id.is_empty():
		return ""
	var record := workspace.find(id) if workspace else null
	if record:
		return record.display_name()
	if workspace:
		var owner := workspace.page_owner(id)
		if owner:
			for page: Variant in owner.data.get("pages", []):
				if page is Dictionary and page.get("id") == id:
					var heading := str(page.get("heading", ""))
					return "%s, p. %s%s" % [owner.display_name(), page.get("page_number", "?"), "" if heading.is_empty() else " (%s)" % heading]
	var entry := catalog.entry(id) if catalog else null
	if entry:
		return entry.label
	return id


func candidates(group: String) -> Array:
	var out: Array = []
	var records := func(kind: StringName, label: String) -> void:
		for record in workspace.of_kind(kind):
			out.append([record.id, record.display_name(), label])
	var game := func(kind: String, label: String) -> void:
		for id in catalog.ids(kind):
			var entry := catalog.entry(id)
			out.append([id, entry.label + ("" if entry.parent.is_empty() else " · " + name_of(entry.parent)), label])
	match group:
		"case":
			records.call(StudioSchema.KIND_CASE, "inquiry")
			game.call("case", "game inquiry")
		"character":
			records.call(StudioSchema.KIND_CHARACTER, "character")
			game.call("character", "game character")
		"chapter":
			records.call(StudioSchema.KIND_CHAPTER, "chapter")
		"interlude":
			records.call(StudioSchema.KIND_INTERLUDE, "interlude")
		"occurrence":
			records.call(StudioSchema.KIND_EVENT, "occurrence")
			records.call(StudioSchema.KIND_CONVERSATION, "call/encounter")
			game.call("event", "game event")
		"resource":
			records.call(StudioSchema.KIND_LETTER, "letter")
			game.call("book", "game book")
			game.call("map", "game map")
			game.call("artifact", "game artifact")
		"evidence":
			for record in workspace.of_kind(StudioSchema.KIND_LETTER):
				for page: Variant in record.data.get("pages", []):
					if page is Dictionary and page.get("id") is String:
						out.append([page["id"], name_of(page["id"]), "letter page"])
			game.call("page", "game page")
			game.call("view", "artifact view")
		"map":
			game.call("map", "map")
		"place":
			game.call("pin", "place")
		"asset":
			for id in catalog.ids("asset"):
				out.append([id, id.get_file(), "picture"])
		"flag":
			if report and report.graph:
				var names: Array = report.graph.flag_setters.keys()
				names.sort()
				for flag: Variant in names:
					out.append([str(flag), str(flag), "flag"])
		"action_target":
			for record in workspace.of_kind(StudioSchema.KIND_LETTER):
				for page: Variant in record.data.get("pages", []):
					if page is Dictionary and page.get("id") is String:
						out.append([page["id"], name_of(page["id"]), "letter page"])
			game.call("page", "page")
			game.call("view", "view")
			game.call("pin", "place")
			game.call("drawer", "drawer")
	if group.begins_with("pin:"):
		var map_id := group.trim_prefix("pin:")
		for id in catalog.ids("pin"):
			if map_id.is_empty() or catalog.entry(id).parent == map_id:
				out.append([id, catalog.entry(id).label, name_of(catalog.entry(id).parent)])
	return out


# --- Export and the game ----------------------------------------------------------------------

func playtest_folder() -> String:
	return StudioFiles.clean(game_root.path_join(StudioExporter.PLAYTEST_FOLDER).path_join(StudioIds.slug(workspace.slug, "campaign")))


func _plan() -> StudioExporter.Plan:
	return StudioExporter.make_plan(workspace, catalog, "res://%s/%s" % [StudioExporter.PLAYTEST_FOLDER, StudioIds.slug(workspace.slug, "campaign")])


func export_dialog() -> void:
	_validate_now()
	_choose_file(FileDialog.FILE_MODE_OPEN_DIR, [], func(folder: String) -> void:
		var plan := _plan()
		var result := StudioExporter.write(plan, folder, game_root)
		if not result.ok:
			_show_message("Nothing exported", "\n".join(result.problems))
			return
		last_export_folder = folder
		_save_settings()
		_show_message("Exported to %s" % folder, "%s\n\nThe checklist is in %s/%s." % [_export_summary(plan), folder, StudioExporter.SUMMARY_FILE]))
	if not last_export_folder.is_empty():
		_file_dialog.current_dir = last_export_folder


func _export_summary(plan: StudioExporter.Plan) -> String:
	var lines: PackedStringArray = ["Exported %d records; %d pending (kept, not exported); %d held back by errors." % [
		plan.count("exported"), plan.count("pending"), plan.count("blocked")]]
	for d in plan.decisions:
		if d.status != "exported":
			lines.append("• %s %s (%s): %s" % [d.status, d.label, d.id, "; ".join(d.reasons)])
	return "\n".join(lines)


## Writes the export into the game's studio_playtest/<slug>/ and checks it with the
## game's own loaders. Returns the bridge report (with "plan").
func export_to_game() -> Dictionary:
	_validate_now()
	var plan := _plan()
	var result := StudioExporter.write(plan, playtest_folder(), game_root)
	if not result.ok:
		return {"ok": false, "errors": result.problems}
	var check := bridge.check_export(plan.library_res_path, plan.interlude_res_folder if plan.files.keys().any(
		func(path: String) -> bool: return path.begins_with("interludes/")) else "")
	check["plan"] = plan
	_game_diagnostics.clear()
	for message: Variant in check.get("library_errors", []) + check.get("interlude_errors", []) + check.get("errors", []):
		var d := StudioValidator.Diagnostic.new()
		d.severity = "error"
		d.code = "game_refused"
		d.source = "game"
		d.message = "The game's loader: %s" % message
		for id in plan.exported_ids():
			if str(message).contains(id):
				d.record_id = id
				break
		_game_diagnostics.append(d)
	_validate_now()
	return check


func check_in_game() -> void:
	_status("Exporting to %s and loading it in the game…" % playtest_folder())
	await get_tree().process_frame
	var check := export_to_game()
	var plan: StudioExporter.Plan = check.get("plan")
	if check.get("ok", false):
		var counts: Dictionary = check.get("counts", {})
		var start: Dictionary = check.get("start", {})
		_show_message("Accepted by the game", "The game's LibraryLoader (with its reachability check) and InterludeLoader accepted the export with no errors.\n\nLibrary %s: %d books, %d maps, %d characters, %d inquiries, %d events; interludes: %s.\nOn day 1 the game expects: %s.\n\n%s\n\nCommand: %s" % [
			check.get("library_id", "?"), counts.get("books", 0), counts.get("maps", 0), counts.get("characters", 0),
			counts.get("cases", 0), counts.get("events", 0), ", ".join(PackedStringArray(check.get("interludes", []))),
			", ".join(PackedStringArray(start.get("expected", []))), _export_summary(plan) if plan else "", check.get("command", "")])
	else:
		_show_message("The game refused the export", "%s\n\nThe game's messages are listed under Diagnostics (marked “game”).\n\nCommand: %s" % [
			"\n".join(PackedStringArray(check.get("errors", []) + check.get("library_errors", []) + check.get("interlude_errors", []))),
			check.get("command", "")])


func play_export_in_game() -> void:
	var check := export_to_game()
	if not check.get("ok", false):
		_show_message("Not started", "The game refused the export; see Diagnostics.")
		return
	var save_name := "%s_from_start" % workspace.slug
	bridge.remove_scenario_save(save_name)
	play_in_game(save_name)


func play_in_game(save_name: String) -> void:
	var plan := _plan()
	var pid := bridge.launch_game(plan.library_res_path, save_name)
	_status("Started the game (process %d): %s" % [pid, bridge.command_line(bridge.game_arguments(plan.library_res_path, save_name))])


func make_scenario_save(moves: Array, save_name: String) -> Dictionary:
	var check := export_to_game()
	if not check.get("ok", false):
		return {"ok": false, "errors": ["The game refused the export; see Diagnostics."]}
	var plan: StudioExporter.Plan = check["plan"]
	return bridge.play_scenario(plan.library_res_path, moves, save_name)


func show_interlude(interlude_id: String) -> void:
	var check := export_to_game()
	var plan: StudioExporter.Plan = check.get("plan")
	if plan == null or plan.decision(interlude_id) == null or plan.decision(interlude_id).status != "exported":
		_show_message("Not shown", "This interlude is not exported yet (see its diagnostics).")
		return
	if not (check.get("interlude_errors", []) as Array).is_empty():
		_show_message("Not shown", "The game's interlude loader refused it:\n" + "\n".join(PackedStringArray(check["interlude_errors"])))
		return
	var pid := bridge.show_interlude(plan.interlude_res_folder, interlude_id)
	_status("Opened the game's interlude player (process %d)." % pid)


# --- Small dialogs ------------------------------------------------------------------------------

func _show_message(title: String, text: String) -> void:
	_message.title = title
	_message.dialog_text = text
	_message.popup_centered()


func _ask_confirm(text: String, then: Callable) -> void:
	_pending_confirm = then
	_confirm.dialog_text = text
	_confirm.popup_centered()


func _ask(title: String, value: String, then: Callable, note := "") -> void:
	_pending_prompt = then
	_prompt.title = title
	_prompt_note.text = note
	_prompt_edit.text = value
	_prompt.popup_centered()
	_prompt_edit.grab_focus()
	_prompt_edit.select_all()


func _status(text: String) -> void:
	if status_bar:
		status_bar.text = text


func _update_title() -> void:
	if workspace == null:
		return
	var name := workspace.path.get_file() if not workspace.path.is_empty() else "(unsaved)"
	get_window().title = "%s%s — %s — Archivist Story Studio" % ["• " if workspace.dirty else "", workspace.title, name]


func _take_screenshot() -> void:
	for i in 12:
		await get_tree().process_frame
	var image := get_viewport().get_texture().get_image()
	image.save_png(_screenshot)
	get_tree().quit()
