class_name StudioPicker
extends PopupPanel
## A searchable list for choosing an existing ID (a page, a pin, a character...). The
## author picks what exists instead of typing it; where `allow_custom` is set (Scripture
## references, flags) a typed value can be used as well.

var _filter: LineEdit
var _list: ItemList
var _hint: Label
var _use_typed: Button
var _candidates: Array = []
var _on_pick: Callable
var _allow_custom := false


func _init() -> void:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(460, 380)
	add_child(box)
	_filter = LineEdit.new()
	_filter.placeholder_text = "Type to filter…"
	_filter.clear_button_enabled = true
	_filter.text_changed.connect(func(_t: String) -> void: _refill())
	_filter.text_submitted.connect(_submit_typed)
	box.add_child(_filter)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_activated.connect(_choose)
	box.add_child(_list)
	var row := HBoxContainer.new()
	box.add_child(row)
	_hint = Label.new()
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.add_theme_color_override("font_color", Color(0.65, 0.65, 0.65))
	row.add_child(_hint)
	_use_typed = Button.new()
	_use_typed.text = "Use typed value"
	_use_typed.pressed.connect(func() -> void: _submit_typed(_filter.text))
	row.add_child(_use_typed)
	var choose := Button.new()
	choose.text = "Choose"
	choose.pressed.connect(func() -> void:
		var selected := _list.get_selected_items()
		if not selected.is_empty():
			_choose(selected[0]))
	row.add_child(choose)


## candidates: [[id, label, group], ...]
func open_for(candidates: Array, on_pick: Callable, allow_custom := false, hint := "") -> void:
	_candidates = candidates
	_on_pick = on_pick
	_allow_custom = allow_custom
	_use_typed.visible = allow_custom
	_hint.text = hint
	_filter.text = ""
	_refill()
	popup_centered()
	_filter.grab_focus()


func _refill() -> void:
	_list.clear()
	var needle := _filter.text.strip_edges().to_lower()
	for candidate: Array in _candidates:
		var id: String = candidate[0]
		var label: String = candidate[1] if candidate.size() > 1 else ""
		var group: String = candidate[2] if candidate.size() > 2 else ""
		if not needle.is_empty() and not (needle in id.to_lower() or needle in label.to_lower() or needle in group.to_lower()):
			continue
		var text := id if label.is_empty() or label == id else "%s  —  %s" % [label, id]
		if not group.is_empty():
			text = "[%s]  %s" % [group, text]
		var index := _list.add_item(text)
		_list.set_item_metadata(index, id)
	if _list.item_count > 0:
		_list.select(0)


func _choose(index: int) -> void:
	var id: String = _list.get_item_metadata(index)
	hide()
	_on_pick.call(id)


func _submit_typed(text: String) -> void:
	var value := text.strip_edges()
	if value.is_empty():
		return
	if _allow_custom:
		hide()
		_on_pick.call(value)
	elif _list.item_count > 0:
		_choose(_list.get_selected_items()[0] if not _list.get_selected_items().is_empty() else 0)
