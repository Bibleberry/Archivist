class_name StudioPreview
extends HSplitContainer
## Scenario preview with an isolated mock host: the studio's own simulation of days,
## phases, occurrences and inquiries (StudioExplorer), showing what the player would be
## presented, step by step. It writes nothing and never touches the game's saves.
##
## Scenario jump: name a day, phase and facts, then either
## - "Find a way there": the shortest sequence of ordinary steps that reaches it. This
##   is a reachable state, and the game can replay it (Make a game save), or
## - "Jump directly": a SYNTHETIC fixture, built by setting the facts. It is useful for
##   looking at a later moment, but nothing shows the player could reach it, so the
##   game is never given it.

const ACCENT := Color(0.92, 0.86, 0.72)
const SYNTHETIC := Color(0.95, 0.55, 0.3)
const REACHABLE := Color(0.5, 0.8, 0.55)

var host: Object
var path: Array = []
var state: StudioExplorer.State
var synthetic := false
var _status: RichTextLabel
var _moves: VBoxContainer
var _log: RichTextLabel
var _mode: Label
var _day: SpinBox
var _phase: OptionButton
var _want_resolved: ItemList
var _want_open: ItemList
var _want_flags: ItemList
var _want_happened: ItemList
var _game_status: Label
var _save_button: Button
var _play_button: Button
var _save_name := ""


func _init(app: Object) -> void:
	host = app
	var left_scroll := ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_scroll.custom_minimum_size.x = 380
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(left_scroll)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	left_scroll.add_child(left)
	var title := Label.new()
	title.text = "Preview: mock host (the studio's simulation of accepted rules plus provisional adapters)"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_color_override("font_color", ACCENT)
	left.add_child(title)
	_mode = Label.new()
	_mode.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_mode)
	_status = RichTextLabel.new()
	_status.fit_content = true
	_status.bbcode_enabled = true
	_status.meta_clicked.connect(func(meta: Variant) -> void: host.select(str(meta)))
	left.add_child(_status)
	var steps_title := Label.new()
	steps_title.text = "What the player can do now"
	steps_title.add_theme_color_override("font_color", ACCENT)
	left.add_child(steps_title)
	_moves = VBoxContainer.new()
	left.add_child(_moves)
	var nav := HBoxContainer.new()
	left.add_child(nav)
	var back := Button.new()
	back.text = "◀ Back one step"
	back.pressed.connect(_back)
	nav.add_child(back)
	var restart := Button.new()
	restart.text = "Restart at day 1"
	restart.pressed.connect(restart_preview)
	nav.add_child(restart)
	left.add_child(HSeparator.new())
	var jump_title := Label.new()
	jump_title.text = "Scenario jump"
	jump_title.add_theme_color_override("font_color", ACCENT)
	left.add_child(jump_title)
	var when := HBoxContainer.new()
	left.add_child(when)
	var day_label := Label.new()
	day_label.text = "Day"
	when.add_child(day_label)
	_day = SpinBox.new()
	_day.min_value = 1
	_day.max_value = 60
	_day.value = 3
	when.add_child(_day)
	_phase = OptionButton.new()
	_phase.add_item("day")
	_phase.add_item("night")
	when.add_child(_phase)
	var lists := GridContainer.new()
	lists.columns = 2
	left.add_child(lists)
	_want_resolved = _picklist(lists, "Resolved")
	_want_open = _picklist(lists, "Open (taken on, unresolved)")
	_want_flags = _picklist(lists, "Flags set (true)")
	_want_happened = _picklist(lists, "Occurrences happened")
	var jump_row := HFlowContainer.new()
	left.add_child(jump_row)
	var find := Button.new()
	find.text = "Find a way there"
	find.tooltip_text = "Search the explored progressions for the shortest ordinary way to that moment (reachable)."
	find.pressed.connect(_find_way)
	jump_row.add_child(find)
	var direct := Button.new()
	direct.text = "Jump directly (synthetic)"
	direct.tooltip_text = "Set the facts without playing: a synthetic fixture, not shown to be reachable."
	direct.pressed.connect(_jump_synthetic)
	jump_row.add_child(direct)
	left.add_child(HSeparator.new())
	var game_title := Label.new()
	game_title.text = "In the accepted game"
	game_title.add_theme_color_override("font_color", ACCENT)
	left.add_child(game_title)
	var game_row := HFlowContainer.new()
	left.add_child(game_row)
	_save_button = Button.new()
	_save_button.text = "Make a game save for this point"
	_save_button.tooltip_text = "Exports to the playtest folder, then plays these steps through the game's own rules into user://studio_<name>.json (never the player's save)."
	_save_button.pressed.connect(_make_save)
	game_row.add_child(_save_button)
	_play_button = Button.new()
	_play_button.text = "Play in game from here"
	_play_button.disabled = true
	_play_button.pressed.connect(func() -> void: host.play_in_game(_save_name))
	game_row.add_child(_play_button)
	_game_status = Label.new()
	_game_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_game_status)
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log.size_flags_stretch_ratio = 1.1
	_log.custom_minimum_size.x = 320
	_log.meta_clicked.connect(func(meta: Variant) -> void: host.select(str(meta)))
	add_child(_log)


func _picklist(parent: Control, title: String) -> ItemList:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 12)
	box.add_child(label)
	var list := ItemList.new()
	list.select_mode = ItemList.SELECT_MULTI
	list.custom_minimum_size = Vector2(170, 96)
	box.add_child(list)
	return list


## Called after every validation: the campaign may have changed, so the current path is
## replayed on the new exploration (a synthetic state is rebuilt from its facts).
func refresh() -> void:
	var report: StudioValidator.Report = host.report
	if report == null or report.explorer == null:
		return
	_fill(_want_resolved, _ids(report.campaign.cases))
	_fill(_want_open, _ids(report.campaign.cases))
	var flag_names: Array = report.graph.flag_setters.keys() if report.graph else []
	flag_names.sort()
	var flags: Array = []
	for flag: Variant in flag_names:
		flags.append([str(flag), str(flag)])
	_fill(_want_flags, flags)
	_fill(_want_happened, _ids(report.campaign.events + report.campaign.conversations))
	_day.max_value = report.explorer.horizon + 1
	if synthetic:
		_jump_synthetic(false)
		return
	var replayed := report.explorer.replay(path)
	if replayed == null:
		path.clear()
		replayed = report.explorer.start_state()
		_say("[color=#e09b50]The campaign changed; the preview restarted at day 1.[/color]")
	state = replayed
	_show()


func _ids(items: Array) -> Array:
	var out: Array = []
	for n: StudioCampaign.Item in items:
		out.append([n.id, n.label])
	return out


func _fill(list: ItemList, entries: Array) -> void:
	var keep: Dictionary = {}
	for i in list.get_selected_items():
		keep[str(list.get_item_metadata(i))] = true
	var same := list.item_count == entries.size()
	if same:
		for i in entries.size():
			if str(list.get_item_metadata(i)) != entries[i][0]:
				same = false
				break
	if same:
		return
	list.clear()
	for entry: Array in entries:
		var index := list.add_item(entry[1])
		list.set_item_metadata(index, entry[0])
		list.set_item_tooltip(index, entry[0])
		if keep.has(entry[0]):
			list.select(index, false)


func _chosen(list: ItemList) -> Array:
	var out: Array = []
	for i in list.get_selected_items():
		out.append(str(list.get_item_metadata(i)))
	return out


func restart_preview() -> void:
	path.clear()
	synthetic = false
	_save_name = ""
	_play_button.disabled = true
	_game_status.text = ""
	_log.clear()
	var report: StudioValidator.Report = host.report
	if report == null or report.explorer == null:
		return
	state = report.explorer.start_state()
	_say("[b]Day 1 begins.[/b]")
	_present(StudioExplorer.State.new(), state)
	_show()


func _back() -> void:
	if synthetic or path.is_empty():
		restart_preview()
		return
	path.pop_back()
	var report: StudioValidator.Report = host.report
	state = report.explorer.replay(path)
	_say("[i]Stepped back.[/i]")
	_show()


func _take(step: StudioExplorer.Move, after: StudioExplorer.State) -> void:
	var before := state
	path.append(step)
	state = after
	_say("\n[b]» %s[/b]%s" % [step.label, "" if step.accepted else "  [color=#e09b50](provisional step: the game cannot do this yet)[/color]"])
	_present(before, after)
	_play_button.disabled = true
	_show()


## What the player is shown between two states.
func _present(before: StudioExplorer.State, after: StudioExplorer.State) -> void:
	var report: StudioValidator.Report = host.report
	if after.chapter_index != before.chapter_index and after.chapter_index >= 0:
		var chapter := report.campaign.chapters[after.chapter_index]
		_say("[color=#d9bf73]Chapter begins: %s[/color]  [color=#999](provisional)[/color]" % _link(chapter.id))
	var order: Array = after.happened.keys()
	for id: Variant in order:
		if before.happened.has(id):
			continue
		var n := report.campaign.node(str(id))
		if n == null:
			continue
		if n.kind == "conversation":
			_conversation(n)
		else:
			_occurrence(n)
	for id: String in after.expected:
		if not before.expected.has(id):
			var n := report.campaign.node(id)
			var doorway := ""
			if n and n.record:
				doorway = str(n.record.data.get("doorway_dialogue", ""))
			_say("Visitor expected: %s%s" % [_link(id), "\n    “%s”" % doorway.strip_edges() if not doorway.strip_edges().is_empty() else ""])
	for id: String in after.resolved:
		if not before.resolved.has(id):
			var n := report.campaign.node(id)
			var said := ""
			if n and n.record and n.record.data.get("on_success") is Dictionary:
				said = str(n.record.data["on_success"].get("dialogue", ""))
			_say("[color=#8fcf95]Resolved[/color] %s%s" % [_link(id), "\n    “%s”" % said.strip_edges() if not said.strip_edges().is_empty() else ""])


func _occurrence(n: StudioCampaign.Item) -> void:
	var record := n.record
	var presentation := record.effective_presentation() if record else "notice"
	var pending: bool = host.is_pending(n.id)
	var tag := "[color=#e09b50](pending: %s)[/color] " % presentation if pending else ""
	var notice := str(record.data.get("arrival_notice", "")) if record else str(n.label)
	_say("%s[color=#7fa8d9]%s[/color] %s: %s" % [tag, presentation.capitalize(), _link(n.id), notice.strip_edges()])
	for item: Variant in n.effects.get("unlock_items", []):
		var letter: StudioRecord = host.workspace.find(str(item))
		if letter and letter.kind == StudioSchema.KIND_LETTER:
			var pages: Array = letter.data.get("pages", []) if letter.data.get("pages") is Array else []
			var first := ""
			if not pages.is_empty() and pages[0] is Dictionary:
				first = str(pages[0].get("body", ""))
			_say("    In the tray: %s  [color=#aaa]%s[/color]" % [_link(letter.id), first.left(160) + ("…" if first.length() > 160 else "")])
		elif host.catalog.has(str(item)):
			_say("    Now available: %s" % _link(str(item)))
	if record and not record.interlude.is_empty():
		var interlude: StudioRecord = host.workspace.find(record.interlude)
		if interlude:
			var beats: Array = interlude.data.get("beats", []) if interlude.data.get("beats") is Array else []
			_say("    [color=#e09b50]Interlude requested (provisional host):[/color] %s, %d beat%s" % [_link(interlude.id), beats.size(), "" if beats.size() == 1 else "s"])
			for beat: Variant in beats:
				if beat is Dictionary:
					_say("      · %s%s" % ["%s: " % beat["speaker"] if str(beat.get("speaker", "")) != "" else "", str(beat.get("text", beat.get("caption", ""))).left(120)])


func _conversation(n: StudioCampaign.Item) -> void:
	var data: Dictionary = n.record.data if n.record else {}
	_say("[color=#e09b50](pending: %s)[/color] %s with %s" % [data.get("mode", "conversation"), _link(n.id), host.name_of(str(data.get("character", "")))])
	for beat: Variant in data.get("beats", []):
		if beat is Dictionary:
			var speaker := str(beat.get("speaker", ""))
			_say("    %s%s" % ["%s: " % speaker if not speaker.is_empty() else "", str(beat.get("text", ""))])


func _link(id: String) -> String:
	return "[url=%s]%s[/url]" % [id, host.name_of(id).replace("[", "(").replace("]", ")")]


func _say(text: String) -> void:
	_log.append_text(text + "\n")


func _show() -> void:
	var report: StudioValidator.Report = host.report
	if state == null or report == null:
		return
	if synthetic:
		_mode.text = "SYNTHETIC FIXTURE: these facts were set directly. Nothing shows a player can reach this moment, so it cannot be sent to the game."
		_mode.add_theme_color_override("font_color", SYNTHETIC)
	else:
		var provisional := 0
		for step: StudioExplorer.Move in path:
			if not step.accepted:
				provisional += 1
		_mode.text = "Reachable: reached from day 1 by %d ordinary step%s%s." % [path.size(), "" if path.size() == 1 else "s",
			"" if provisional == 0 else " (%d provisional, which the game cannot replay)" % provisional]
		_mode.add_theme_color_override("font_color", REACHABLE if provisional == 0 else SYNTHETIC)
	_save_button.disabled = synthetic
	var lines: PackedStringArray = []
	lines.append("[b]Day %d, %s[/b]" % [state.day, "daytime" if state.phase == "day" else "night"])
	if not report.campaign.chapters.is_empty():
		lines.append("Chapter: %s" % (_link(report.campaign.chapters[state.chapter_index].id) if state.chapter_index >= 0 else "(none yet)"))
	var open: PackedStringArray = []
	for id in state.received:
		if not state.resolved.has(id):
			open.append(_link(id))
	var resolved: PackedStringArray = []
	for id in state.resolved:
		resolved.append(_link(id))
	var expected: PackedStringArray = []
	for id: String in state.expected:
		if not state.received.has(id):
			expected.append(_link(id))
	lines.append("Open inquiries: %s" % (", ".join(open) if not open.is_empty() else "none"))
	lines.append("Resolved: %s" % (", ".join(resolved) if not resolved.is_empty() else "none"))
	lines.append("Visitors expected: %s" % (", ".join(expected) if not expected.is_empty() else "none"))
	var flags: PackedStringArray = []
	for flag: Variant in state.flags:
		flags.append("%s=%s" % [flag, JSON.stringify(state.flags[flag])])
	lines.append("Flags: %s" % (", ".join(flags) if not flags.is_empty() else "none"))
	_status.text = "\n".join(lines)
	for child in _moves.get_children():
		child.queue_free()
	if synthetic:
		var note := Label.new()
		note.text = "Steps from a synthetic fixture are not offered: restart, or find a way there."
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_moves.add_child(note)
		return
	for option: Array in report.explorer.moves(state):
		var step: StudioExplorer.Move = option[0]
		var button := Button.new()
		button.text = step.label
		if step.kind == "action":
			var parts := step.target.split(":", true, 1)
			button.text = step.label.replace(parts[1], host.name_of(parts[1])) if parts.size() > 1 else step.label
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size.x = 200
		if not step.accepted:
			button.add_theme_color_override("font_color", SYNTHETIC)
			button.tooltip_text = "Provisional: the accepted game has no such action yet."
		var after: StudioExplorer.State = option[1]
		button.pressed.connect(func() -> void: _take(step, after))
		_moves.add_child(button)
	if state.day > report.explorer.horizon and state.phase == "night":
		var end := Label.new()
		end.text = "End of the previewed days (raise Preview days in the campaign settings to look further)."
		end.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_moves.add_child(end)


func _goal_matches(s: StudioExplorer.State, day: int, phase: String, want_resolved: Array, want_open: Array,
		want_flags: Array, want_happened: Array) -> bool:
	if s.day != day or s.phase != phase:
		return false
	for id: String in want_resolved:
		if not s.resolved.has(id):
			return false
	for id: String in want_open:
		if not s.received.has(id) or s.resolved.has(id):
			return false
	for flag: String in want_flags:
		if s.flags.get(flag) != true:
			return false
	for id: String in want_happened:
		if not s.happened.has(id):
			return false
	return true


## Scenario jump by ordinary steps to `day`/`phase` with the facts chosen in the lists.
func find_way(day: int, phase: String) -> void:
	_day.value = day
	_phase.selected = 0 if phase == "day" else 1
	_find_way()


func _find_way() -> void:
	var report: StudioValidator.Report = host.report
	var day := int(_day.value)
	var phase := "day" if _phase.selected == 0 else "night"
	var wants := [_chosen(_want_resolved), _chosen(_want_open), _chosen(_want_flags), _chosen(_want_happened)]
	var found: Variant = report.explorer.find_path(func(s: StudioExplorer.State) -> bool:
		return _goal_matches(s, day, phase, wants[0], wants[1], wants[2], wants[3]))
	if found == null:
		_say("\n[color=#e07060]No way to day %d (%s) with those facts was found among %d explored progressions%s.[/color] You can still jump directly to a synthetic fixture." % [
			day, phase, report.explorer.explored, "" if report.explorer.complete else " (the search stopped at its limit, so this is not proof)"])
		return
	synthetic = false
	path = (found["moves"] as Array).duplicate()
	_log.clear()
	_say("[b]Found a way to day %d (%s) in %d steps:[/b]" % [day, phase, path.size()])
	var walk := report.explorer.start_state()
	_present(StudioExplorer.State.new(), walk)
	for step: StudioExplorer.Move in path:
		var next: StudioExplorer.State = null
		for option: Array in report.explorer.moves(walk):
			if option[0].kind == step.kind and option[0].target == step.target:
				next = option[1]
				break
		if next == null:
			break
		_say("\n[b]» %s[/b]" % step.label)
		_present(walk, next)
		walk = next
	state = walk
	_play_button.disabled = true
	_show()


func _jump_synthetic(announce := true) -> void:
	var report: StudioValidator.Report = host.report
	var explorer := report.explorer
	var s := explorer.start_state()
	s.day = int(_day.value)
	s.phase = "day" if _phase.selected == 0 else "night"
	for id in _chosen(_want_happened):
		s.happened[id] = s.day
		var n := report.campaign.node(id)
		if n:
			s.apply(n.effects)
	for id in _chosen(_want_resolved):
		if not s.resolved.has(id):
			s.resolved.append(id)
		if not s.received.has(id):
			s.received.append(id)
		var n := report.campaign.node(id)
		if n:
			s.apply(n.effects)
	for id in _chosen(_want_open):
		if not s.received.has(id):
			s.received.append(id)
	for flag in _chosen(_want_flags):
		s.flags[flag] = true
	explorer.settle(s)
	synthetic = true
	path.clear()
	state = s
	_play_button.disabled = true
	if announce:
		_log.clear()
		_say("[color=#f08c4d][b]Synthetic fixture[/b]: day %d (%s) with the chosen facts set directly, then the checkpoint applied.[/color]" % [s.day, s.phase])
	_show()


func _make_save() -> void:
	if synthetic:
		return
	for step: StudioExplorer.Move in path:
		if not step.accepted:
			_game_status.text = "This path uses a provisional step (%s); the game cannot replay it." % step.label
			return
	_save_name = "%s_day%d_%s" % [host.workspace.slug, state.day, state.phase]
	_game_status.text = "Working: exporting, then playing %d steps through the game's rules…" % path.size()
	await get_tree().process_frame
	var moves: Array = []
	for step: StudioExplorer.Move in path:
		moves.append(step.to_dict())
	var result: Dictionary = host.make_scenario_save(moves, _save_name)
	if result.get("ok", false):
		var final: Dictionary = result.get("state", {})
		_game_status.text = "Saved %s: the game reached day %s (%s), open %s, resolved %s. Valid for the exported library only." % [
			result.get("save", ""), final.get("day", "?"), final.get("phase", "?"), final.get("open", []), final.get("resolved", [])]
		_play_button.disabled = false
	else:
		_game_status.text = "The game could not build this save: %s" % "; ".join(PackedStringArray(result.get("errors", ["unknown problem"])))
		for step: Variant in result.get("steps", []):
			if step is Dictionary and not step.get("ok", true):
				_game_status.text += "\nStopped at: %s" % step.get("text", "")
