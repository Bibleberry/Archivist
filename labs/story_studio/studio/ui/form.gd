class_name StudioForm
extends RefCounted
## Builds the contextual editors' rows, each bound to one key of a record's data. An
## edit writes the exact value straight into the dictionary (text exactly as typed;
## whole numbers as integers) and calls `changed`, which marks the workspace dirty and
## schedules validation. Nothing here knows about kinds; the inspector composes it.
##
## The host provides: candidates(group) -> [[id, label, group]], name_of(id), picker
## (a StudioPicker) and select(id) for "go to" links.

const MUTED := Color(0.62, 0.62, 0.6)
const PROVISIONAL := Color(0.86, 0.62, 0.2)
const ACCEPTED := Color(0.45, 0.72, 0.5)
const LABEL_WIDTH := 150

var host: Object
var changed: Callable


func _init(form_host: Object, on_change: Callable) -> void:
	host = form_host
	changed = on_change


# --- Layout -----------------------------------------------------------------------------

func section(parent: Control, title: String, badge := "", badge_color := PROVISIONAL) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	parent.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.92, 0.86, 0.72))
	head.add_child(label)
	if not badge.is_empty():
		head.add_child(make_badge(badge, badge_color))
	box.add_child(HSeparator.new())
	return box


static func make_badge(text: String, color := PROVISIONAL) -> Label:
	var badge := Label.new()
	badge.text = " %s " % text
	badge.add_theme_font_size_override("font_size", 11)
	badge.add_theme_color_override("font_color", color)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color, 0.14)
	style.border_color = Color(color, 0.7)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	badge.add_theme_stylebox_override("normal", style)
	return badge


func note(parent: Control, text: String, color := MUTED) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", 12)
	parent.add_child(label)
	return label


func _row(parent: Control, label_text: String, tooltip := "") -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size.x = LABEL_WIDTH
	label.tooltip_text = tooltip
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.78))
	row.add_child(label)
	return row


# --- Plain values -----------------------------------------------------------------------

func line(parent: Control, label: String, dict: Dictionary, key: String, placeholder := "", tooltip := "") -> LineEdit:
	var row := _row(parent, label, tooltip)
	var edit := LineEdit.new()
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.text = str(dict.get(key, "")) if dict.get(key) != null else ""
	edit.placeholder_text = placeholder
	edit.tooltip_text = tooltip
	edit.text_changed.connect(func(text: String) -> void:
		dict[key] = text
		changed.call())
	row.add_child(edit)
	return edit


func area(parent: Control, label: String, dict: Dictionary, key: String, height := 84, tooltip := "") -> TextEdit:
	var caption := Label.new()
	caption.text = label
	caption.tooltip_text = tooltip
	caption.mouse_filter = Control.MOUSE_FILTER_PASS
	caption.add_theme_color_override("font_color", Color(0.8, 0.8, 0.78))
	parent.add_child(caption)
	var edit := TextEdit.new()
	edit.custom_minimum_size.y = height
	edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit.text = str(dict.get(key, "")) if dict.get(key) != null else ""
	edit.text_changed.connect(func() -> void:
		dict[key] = edit.text
		changed.call())
	parent.add_child(edit)
	return edit


func check(parent: Control, label: String, dict: Dictionary, key: String, default := false, tooltip := "") -> CheckBox:
	var row := _row(parent, "", tooltip)
	var box := CheckBox.new()
	box.text = label
	box.tooltip_text = tooltip
	box.button_pressed = bool(dict.get(key, default)) if dict.get(key) is bool else default
	box.toggled.connect(func(on: bool) -> void:
		dict[key] = on
		changed.call())
	row.add_child(box)
	return box


## A whole number. `optional`: a box enables it; off removes the key.
func number(parent: Control, label: String, dict: Dictionary, key: String, low := 0, high := 999,
		optional := false, tooltip := "", fallback := 1) -> SpinBox:
	var row := _row(parent, label, tooltip)
	var spin := SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.step = 1
	spin.rounded = true
	spin.tooltip_text = tooltip
	var present: bool = dict.get(key) is int or dict.get(key) is float
	spin.value = int(dict[key]) if present else fallback
	if optional:
		var on := CheckBox.new()
		on.button_pressed = present
		on.tooltip_text = "Use this field"
		spin.editable = present
		on.toggled.connect(func(enabled: bool) -> void:
			spin.editable = enabled
			if enabled:
				dict[key] = int(spin.value)
			else:
				dict.erase(key)
			changed.call())
		row.add_child(on)
	spin.value_changed.connect(func(value: float) -> void:
		if spin.editable:
			dict[key] = int(value)
			changed.call())
	row.add_child(spin)
	return spin


## One of `options`; with `optional` the first entry "(none)" removes the key.
func choice(parent: Control, label: String, dict: Dictionary, key: String, options: PackedStringArray,
		optional := false, tooltip := "", labels := {}) -> OptionButton:
	var row := _row(parent, label, tooltip)
	var button := OptionButton.new()
	button.fit_to_longest_item = false
	button.clip_text = true
	button.tooltip_text = tooltip
	button.clip_text = true
	button.custom_minimum_size.x = 120
	var values: PackedStringArray = []
	if optional:
		values.append("")
		button.add_item("(any)")
	for option in options:
		values.append(option)
		button.add_item(str(labels.get(option, option)))
	var current := str(dict.get(key, "")) if dict.get(key) != null else ""
	if not values.has(current):
		values.append(current)
		button.add_item("%s (not recognised)" % current)
	button.selected = values.find(current)
	button.item_selected.connect(func(index: int) -> void:
		if values[index].is_empty() and optional:
			dict.erase(key)
		else:
			dict[key] = values[index]
		changed.call())
	row.add_child(button)
	return button


## Comma-separated words kept as an array (tags, connection names).
func words(parent: Control, label: String, dict: Dictionary, key: String, tooltip := "") -> LineEdit:
	var row := _row(parent, label, tooltip)
	var edit := LineEdit.new()
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.tooltip_text = tooltip
	var current: Variant = dict.get(key)
	edit.text = ", ".join(PackedStringArray(current)) if current is Array else ""
	edit.text_changed.connect(func(text: String) -> void:
		var items: Array = []
		for part in text.split(","):
			if not part.strip_edges().is_empty():
				items.append(part.strip_edges())
		dict[key] = items
		changed.call())
	row.add_child(edit)
	return edit


# --- References ---------------------------------------------------------------------------

## A single ID chosen from `group` (see StudioApp.candidates).
func id_field(parent: Control, label: String, dict: Dictionary, key: String, group: String,
		allow_custom := false, tooltip := "", on_set := Callable()) -> HBoxContainer:
	var row := _row(parent, label, tooltip)
	var shown := Button.new()
	shown.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shown.alignment = HORIZONTAL_ALIGNMENT_LEFT
	shown.clip_text = true
	shown.tooltip_text = "Choose…"
	var refresh := func() -> void:
		var value := str(dict.get(key, "")) if dict.get(key) != null else ""
		shown.text = "(choose…)" if value.is_empty() else "%s  ·  %s" % [host.name_of(value), value]
	refresh.call()
	shown.pressed.connect(func() -> void:
		host.picker.open_for(host.candidates(group), func(id: String) -> void:
			dict[key] = id
			refresh.call()
			if on_set.is_valid():
				on_set.call(id)
			changed.call(), allow_custom))
	row.add_child(shown)
	var go := Button.new()
	go.text = "→"
	go.tooltip_text = "Go to it"
	go.pressed.connect(func() -> void:
		if dict.get(key) is String:
			host.select(dict[key]))
	row.add_child(go)
	var clear := Button.new()
	clear.text = "×"
	clear.tooltip_text = "Clear"
	clear.pressed.connect(func() -> void:
		dict.erase(key)
		refresh.call()
		changed.call())
	row.add_child(clear)
	return row


## A list of IDs chosen from `group`, shown as removable chips. With `erase_empty` an
## empty list removes the key (conditions stay minimal).
func id_list(parent: Control, label: String, dict: Dictionary, key: String, group: String,
		allow_custom := false, erase_empty := false, tooltip := "") -> VBoxContainer:
	var box := VBoxContainer.new()
	parent.add_child(box)
	var row := _row(box, label, tooltip)
	var chips := HFlowContainer.new()
	chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(chips)
	var rebuild := func(self_ref: Callable) -> void:
		for child in chips.get_children():
			child.queue_free()
		var values: Array = dict.get(key, []) if dict.get(key) is Array else []
		for i in values.size():
			var value := str(values[i])
			var chip := HBoxContainer.new()
			var name := Button.new()
			var shown: String = host.name_of(value)
			name.text = shown if shown.length() <= 30 else shown.left(28) + "…"
			name.tooltip_text = value + "\n(click to go to it)"
			name.flat = false
			name.pressed.connect(func() -> void: host.select(value))
			chip.add_child(name)
			var remove := Button.new()
			remove.text = "×"
			remove.tooltip_text = "Remove %s" % value
			remove.pressed.connect(func() -> void:
				var list: Array = dict[key]
				list.remove_at(list.find(value))
				if list.is_empty() and erase_empty:
					dict.erase(key)
				changed.call()
				self_ref.call(self_ref))
			chip.add_child(remove)
			chips.add_child(chip)
		var add := Button.new()
		add.text = "+ Add"
		add.pressed.connect(func() -> void:
			host.picker.open_for(host.candidates(group), func(id: String) -> void:
				if not dict.get(key) is Array:
					dict[key] = []
				if not (dict[key] as Array).has(id):
					(dict[key] as Array).append(id)
				changed.call()
				self_ref.call(self_ref), allow_custom))
		chips.add_child(add)
	rebuild.call(rebuild)
	return box


## Story flags as name = value rows (true, false or text).
func flags(parent: Control, label: String, dict: Dictionary, key: String, erase_empty := true, tooltip := "") -> VBoxContainer:
	var box := VBoxContainer.new()
	parent.add_child(box)
	var caption := _row(box, label, tooltip)
	var add := Button.new()
	add.text = "+ Flag"
	caption.add_child(add)
	var rows := VBoxContainer.new()
	box.add_child(rows)
	var rebuild := func(self_ref: Callable) -> void:
		for child in rows.get_children():
			child.queue_free()
		var values: Dictionary = dict.get(key, {}) if dict.get(key) is Dictionary else {}
		for flag: Variant in values.keys():
			var row := HBoxContainer.new()
			rows.add_child(row)
			var spacer := Control.new()
			spacer.custom_minimum_size.x = 24
			row.add_child(spacer)
			var name_edit := LineEdit.new()
			name_edit.text = str(flag)
			name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_edit.tooltip_text = "Flag name (snake_case). Press Enter to rename."
			row.add_child(name_edit)
			var kind := OptionButton.new()
			kind.fit_to_longest_item = false
			kind.clip_text = true
			for option in ["true", "false", "text"]:
				kind.add_item(option)
			var value: Variant = values[flag]
			kind.selected = 0 if value is bool and value else (1 if value is bool else 2)
			row.add_child(kind)
			var text := LineEdit.new()
			text.custom_minimum_size.x = 90
			text.visible = not value is bool
			text.text = str(value) if not value is bool else ""
			row.add_child(text)
			var remove := Button.new()
			remove.text = "×"
			row.add_child(remove)
			var current_name := [str(flag)]
			name_edit.text_submitted.connect(func(new_name: String) -> void:
				var cleaned := new_name.strip_edges()
				if cleaned.is_empty() or cleaned == current_name[0] or values.has(cleaned):
					name_edit.text = current_name[0]
					return
				var kept: Variant = values[current_name[0]]
				values.erase(current_name[0])
				values[cleaned] = kept
				current_name[0] = cleaned
				changed.call())
			name_edit.focus_exited.connect(func() -> void: name_edit.text_submitted.emit(name_edit.text))
			kind.item_selected.connect(func(index: int) -> void:
				text.visible = index == 2
				values[current_name[0]] = true if index == 0 else (false if index == 1 else text.text)
				changed.call())
			text.text_changed.connect(func(t: String) -> void:
				values[current_name[0]] = t
				changed.call())
			remove.pressed.connect(func() -> void:
				values.erase(current_name[0])
				if values.is_empty() and erase_empty:
					dict.erase(key)
				changed.call()
				self_ref.call(self_ref))
	add.pressed.connect(func() -> void:
		host.picker.open_for(host.candidates("flag"), func(flag: String) -> void:
			if not dict.get(key) is Dictionary:
				dict[key] = {}
			if not (dict[key] as Dictionary).has(flag):
				dict[key][flag] = true
			changed.call()
			rebuild.call(rebuild), true, "Pick a flag that something sets, or type a new snake_case name."))
	rebuild.call(rebuild)
	return box


# --- Conditions and effects -----------------------------------------------------------------

## The condition editor: accepted predicate fields first, then the provisional adapters
## (each badged with its owner). `nullable`: an inquiry may have no predicate at all
## (then only an unlock_cases effect makes it eligible).
func condition(parent: Control, title: String, data: Dictionary, key: String, allow_provisional := true,
		nullable := false, refresh := Callable(), none_text := "No predicate: eligible only when an effect unlocks it (unlock_cases)") -> VBoxContainer:
	var box := section(parent, title)
	if nullable:
		var none := CheckBox.new()
		none.text = none_text
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.button_pressed = not data.has(key) or data[key] == null
		none.toggled.connect(func(on: bool) -> void:
			if on:
				data.erase(key)
			else:
				data[key] = {}
			changed.call()
			if refresh.is_valid():
				refresh.call())
		box.add_child(none)
		if none.button_pressed:
			return box
	if not data.get(key) is Dictionary:
		data[key] = {}
	var c: Dictionary = data[key]
	var summary := note(box, "", Color(0.78, 0.84, 0.92))
	var update := func() -> void:
		summary.text = "Happens: " + StudioConditions.describe(c, Callable(host, "name_of"))
	update.call()
	var on_change := changed
	var local := StudioForm.new(host, func() -> void:
		update.call()
		on_change.call())
	local.number(box, "From day", c, "min_day", 1, 999, true, "min_day (accepted): the earliest day.")
	local.choice(box, "Phase", c, "phase", StudioSchema.PHASES, true, "phase (accepted): day or night; any if unset.")
	local.id_list(box, "After resolving", c, "required_resolved_cases", "case", false, true,
		"required_resolved_cases (accepted): every listed inquiry must be resolved. Never assumes every open inquiry must be.")
	local.flags(box, "When flags", c, "required_flags", true, "required_flags (accepted)")
	if not allow_provisional:
		return box
	var provisional := VBoxContainer.new()
	box.add_child(provisional)
	var head := HBoxContainer.new()
	provisional.add_child(head)
	var caption := Label.new()
	caption.text = "Story conditions"
	caption.add_theme_color_override("font_color", PROVISIONAL)
	head.add_child(caption)
	head.add_child(make_badge("chapters, open inquiries, delays · exported; at place and after an action are not"))
	local.number(provisional, "Until day", c, "max_day", 1, 999, true, "max_day: the last day it can happen")
	local.id_list(provisional, "While open", c, "required_open_cases", "case", false, true, "required_open_cases: every listed inquiry is taken on and not yet resolved")
	local.id_field(provisional, "In chapter", c, "in_chapter", "chapter", false, "in_chapter: that chapter is the current one")
	var after_box := HBoxContainer.new()
	provisional.add_child(after_box)
	var after: Dictionary = c.get("after_occurrence") if c.get("after_occurrence") is Dictionary else {}
	var after_on := CheckBox.new()
	after_on.text = "Relative delay"
	after_on.tooltip_text = "after_occurrence: N days after another story occurrence was taken in (a knock, call, sound, interlude or conversation)."
	after_on.button_pressed = c.has("after_occurrence")
	after_box.add_child(after_on)
	var after_fields := VBoxContainer.new()
	after_fields.visible = after_on.button_pressed
	provisional.add_child(after_fields)
	local.id_field(after_fields, "   after", after, "id", "occurrence", false)
	local.number(after_fields, "   days later", after, "days", 0, 365, false, "", 1)
	after_on.toggled.connect(func(on: bool) -> void:
		after_fields.visible = on
		if on:
			if not after.has("days"):
				after["days"] = 1
			c["after_occurrence"] = after
		else:
			c.erase("after_occurrence")
		update.call()
		on_change.call())
	local.id_field(provisional, "At place", c, "at_place", "place", true, "at_place (not exported): the game presents occurrences only in the office; a conversation at a place belongs to that place's feature in the atlas.")
	var action: Dictionary = c.get("after_action") if c.get("after_action") is Dictionary else {}
	var action_on := CheckBox.new()
	action_on.text = "After a player action"
	action_on.tooltip_text = "after_action (not exported; the game has no action triggers): after the player reads a page, looks at a view, inspects a pin or opens a drawer."
	action_on.button_pressed = c.has("after_action")
	provisional.add_child(action_on)
	var action_fields := VBoxContainer.new()
	action_fields.visible = action_on.button_pressed
	provisional.add_child(action_fields)
	var targets := local.id_field(action_fields, "   target", action, "target", "action_target", false)
	local.choice(action_fields, "   action", action, "action", PackedStringArray(StudioSchema.ACTIONS.keys()), false, "", {})
	action_on.toggled.connect(func(on: bool) -> void:
		action_fields.visible = on
		if on:
			if not action.has("action"):
				action["action"] = "read_page"
			c["after_action"] = action
		else:
			c.erase("after_action")
		update.call()
		on_change.call())
	targets.tooltip_text = "Choose the action first, then its target."
	return box


func effects(parent: Control, title: String, data: Dictionary, key: String, with_dialogue := false,
		badge := "", tooltip := "") -> VBoxContainer:
	var box := section(parent, title, badge)
	if not tooltip.is_empty():
		note(box, tooltip)
	if not data.get(key) is Dictionary:
		data[key] = {}
	var e: Dictionary = data[key]
	if with_dialogue:
		area(box, "Dialogue", e, "dialogue", 60)
	id_list(box, "Unlock items", e, "unlock_items", "resource", false, true, "unlock_items: books, letters, maps or artifacts that become available.")
	id_list(box, "Unlock inquiries", e, "unlock_cases", "case", false, true, "unlock_cases: inquiries made eligible regardless of their predicate.")
	flags(box, "Set flags", e, "set_flags", true, "set_flags: story flags this sets.")
	return box
