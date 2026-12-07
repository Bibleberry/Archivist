class_name MapView
extends Control
## Focused view of one map. Like BookReader it is modal: it covers the office and
## consumes all pointer input. Selecting a pin shows its authored label, region and
## details and emits `pin_selected(map_id, pin_id)`; whoever opens the view keeps
## the selection between visits (see WorkspaceState).
##
## While an inquiry is open, the owner enables the findings controls with
## `set_findings_state()`. Selecting (inspecting) a pin never changes the findings:
## the player must press "Use in findings", and the chosen place is
## marked separately on the map. The view only requests the change. The findings
## box names the inquiry the place would go to and, when several inquiries are
## open, offers "Switch inquiry".
##
## "Compare" (`compare_requested`) asks to set the map beside another source. The same
## view runs embedded in a comparison pane (`set_embedded`): no dimmer or outer margin,
## no way back, next map or inquiry line of its own, and a narrower notes column.

signal pin_selected(map_id: StringName, pin_id: StringName)
signal closed(map_id: StringName)
signal findings_location_chosen(map_id: StringName, pin_id: StringName)
signal findings_location_cleared(map_id: StringName)
## The player asked to put research towards the next open inquiry.
signal switch_inquiry_requested
## The player asked to look at another of the office's maps.
signal map_requested(map_id: StringName)
## "Compare": set this map beside another source.
signal compare_requested(map_id: StringName)

const MAX_SHEET_WIDTH := 1500.0
const EDGE_MARGIN := 16
const SYNTHETIC_NOTICE := "Invented demonstration geography, not a historical map. Places and positions are illustrative."
const UNVERIFIED_NOTICE := "Positions are placements on the artwork, not verified historical coordinates."
const EMPTY_DETAILS := "Select a place on the map to read its note."

var _map: MapData
var _selected: MapPin
var _findings_enabled := false
var _chosen_pin: StringName = &""
var _inquiry_title := ""
var _open_count := 0
var _inquiry_label: Label
var _switch_button: Button
var _other_map_button: Button
var _other_map_id: StringName = &""
var _compare_button: Button
## Shown in a comparison pane rather than over the office (see set_embedded).
var embedded := false
## Embedded: whether this pane takes the keyboard (the comparison's active pane).
var keys_enabled := true

@onready var _frame: MarginContainer = %Frame
@onready var _title: Label = %MapTitle
@onready var _notice: Label = %Notice
@onready var _canvas: MapCanvas = %Canvas
@onready var _location_name: Label = %LocationName
@onready var _region: Label = %Region
@onready var _details: Label = %Details
@onready var _close_button: Button = %CloseButton
@onready var _findings_box: Control = %FindingsBox
@onready var _findings_label: Label = %FindingsLabel
@onready var _findings_button: Button = %FindingsButton


func _ready() -> void:
	hide()
	_close_button.pressed.connect(close)
	_findings_button.pressed.connect(_on_findings_pressed)
	_canvas.pin_pressed.connect(select_pin)
	resized.connect(_update_frame_margins)
	_update_frame_margins()
	# Unwrapped, trimmed texts only in this column (see _refresh_findings).
	_inquiry_label = Label.new()
	_inquiry_label.name = "InquiryLabel"
	_inquiry_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_inquiry_label.add_theme_font_size_override("font_size", 18)
	_inquiry_label.add_theme_color_override("font_color", Color(0.2, 0.3, 0.24))
	_findings_label.add_sibling(_inquiry_label)
	_findings_box.move_child(_inquiry_label, _findings_label.get_index())
	_switch_button = Button.new()
	_switch_button.name = "SwitchInquiryButton"
	_switch_button.text = "Switch inquiry"
	_switch_button.custom_minimum_size = Vector2(0, 56)
	_switch_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_switch_button.accessibility_name = "Put research towards another open inquiry"
	_switch_button.pressed.connect(func() -> void: switch_inquiry_requested.emit())
	_findings_box.add_child(_switch_button)
	_other_map_button = Button.new()
	_other_map_button.name = "OtherMapButton"
	_other_map_button.custom_minimum_size = Vector2(260, 64)
	_other_map_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_other_map_button.pressed.connect(func() -> void: map_requested.emit(_other_map_id))
	_close_button.add_sibling(_other_map_button)
	_close_button.get_parent().move_child(_other_map_button, _close_button.get_index())
	_other_map_button.hide()
	_compare_button = Button.new()
	_compare_button.name = "CompareButton"
	_compare_button.text = "Compare"
	_compare_button.custom_minimum_size = Vector2(150, 64)
	_compare_button.accessibility_name = "Compare this map with another source, side by side"
	_compare_button.tooltip_text = "Set this map beside another source"
	_compare_button.pressed.connect(func() -> void:
		if is_open() and not embedded:
			compare_requested.emit(_map.id))
	_close_button.add_sibling(_compare_button)
	_close_button.get_parent().move_child(_compare_button, _close_button.get_index())


## Shows the map filling a comparison pane (true) instead of over the office: no
## dimmer or outer margin, no Close, Compare, next map or inquiry line (the pane and
## the comparison have them), a smaller notice and a narrower notes column.
func set_embedded(on: bool) -> void:
	embedded = on
	($Dimmer as CanvasItem).visible = not on
	_close_button.visible = not on
	_compare_button.visible = not on
	_other_map_button.visible = _other_map_id != &"" and not on
	_notice.add_theme_font_size_override("font_size", 16 if on else 20)
	(_frame.get_node("Sheet/Layout/Body/DetailsPanel") as Control).custom_minimum_size.x = 230.0 if on else 300.0
	_canvas.custom_minimum_size = Vector2(200, 160) if on else Vector2(320, 200)
	_update_frame_margins()
	_refresh_findings()


## Hides the map without `closed`: the office has set it beside another source.
func dismiss() -> void:
	hide()


func compare_button() -> Button:
	return _compare_button


## Shows the map, with the pin of the given ID selected (none if empty or unknown).
func open_map(map: MapData, artwork: Texture2D, pin_id: StringName = &"") -> void:
	_map = map
	_selected = null
	_title.text = map.title
	_notice.text = SYNTHETIC_NOTICE if map.is_synthetic() else UNVERIFIED_NOTICE
	_canvas.show_map(map, artwork)
	_show_selection(map.pin(pin_id))
	show()
	var focus_target: Control = _canvas.marker(_selected.id) if _selected else (null if embedded else _close_button)
	if focus_target:
		focus_target.grab_focus(true)


## Offers a way to another map (`map_id` &"" for none), as "Next map: title".
func set_other_map(map_id: StringName, title := "") -> void:
	_other_map_id = map_id
	_other_map_button.visible = map_id != &"" and not embedded
	_other_map_button.text = "Next map: %s" % title
	_other_map_button.tooltip_text = title
	_other_map_button.accessibility_name = "Look at another map: %s" % title


func other_map_button() -> Button:
	return _other_map_button if _other_map_button.visible else null


func close() -> void:
	if not is_open():
		return
	hide()
	closed.emit(_map.id)


func is_open() -> bool:
	return visible and _map != null


func current_map() -> MapData:
	return _map


func selected_pin() -> MapPin:
	return _selected


func canvas() -> MapCanvas:
	return _canvas


## Shows the findings controls (when an inquiry is selected for research) and which
## pin of this map is its proposed place (&"" for none). `inquiry_title` names that
## inquiry; `open_count` is how many inquiries are open (more than one offers a switch).
func set_findings_state(enabled: bool, chosen_pin: StringName = &"", inquiry_title := "", open_count := 0) -> void:
	_findings_enabled = enabled
	_chosen_pin = chosen_pin if enabled else &""
	_inquiry_title = inquiry_title
	_open_count = maxi(open_count, 1 if enabled else 0)
	_canvas.set_chosen(_chosen_pin)
	_refresh_findings()


func chosen_pin() -> StringName:
	return _chosen_pin


func findings_button() -> Button:
	return _findings_button


func switch_button() -> Button:
	return _switch_button


func inquiry_text() -> String:
	return _inquiry_label.text if _findings_box.visible else ""


## Selects a pin of the open map by ID. Returns false if no map is open or the ID is unknown.
func select_pin(pin_id: StringName) -> bool:
	if not is_open():
		return false
	var pin := _map.pin(pin_id)
	if pin == null:
		return false
	_show_selection(pin)
	pin_selected.emit(_map.id, pin.id)
	return true


func _show_selection(pin: MapPin) -> void:
	_selected = pin
	_canvas.set_selected(pin.id if pin else &"")
	_location_name.text = pin.label if pin else ""
	_location_name.visible = pin != null
	_region.text = pin.region if pin else ""
	_region.visible = pin != null and not pin.region.is_empty()
	_details.text = (pin.details if not pin.details.is_empty() else "No note is written beside this place.") if pin else EMPTY_DETAILS
	_refresh_findings()


func _refresh_findings() -> void:
	_findings_box.visible = _open_count > 0
	_inquiry_label.visible = not embedded
	_inquiry_label.text = ("For: %s" % _inquiry_title) if not _inquiry_title.is_empty() else "No inquiry selected"
	_inquiry_label.tooltip_text = _inquiry_label.text
	_switch_button.visible = (_open_count > 1 or not _findings_enabled) and not embedded
	_switch_button.text = "Switch inquiry" if _findings_enabled else "Choose inquiry"
	_findings_label.visible = _findings_enabled
	_findings_button.visible = _findings_enabled
	if not _findings_enabled or _map == null:
		return
	# Short, unwrapped texts: an autowrapping label here sent Godot 4.7.2's layout
	# into an endless loop when a pin was selected.
	var chosen := _map.pin(_chosen_pin)
	_findings_label.text = ("Findings: %s" % chosen.label) if chosen else "Findings: no place yet"
	_findings_label.tooltip_text = ("The place in your findings is %s." % chosen.label) if chosen else "No place is chosen for your findings yet."
	_findings_button.disabled = _selected == null
	if _selected == null:
		_findings_button.text = "Select a place first"
		_findings_button.accessibility_name = "Select a place on the map first"
	elif _selected.id == _chosen_pin:
		_findings_button.text = "Remove from findings"
		_findings_button.accessibility_name = "Remove %s from your findings" % _selected.label
	else:
		_findings_button.text = "Use in findings"
		_findings_button.accessibility_name = "Use %s as the place in your findings" % _selected.label


func _on_findings_pressed() -> void:
	if not is_open() or _selected == null or not _findings_enabled:
		return
	if _selected.id == _chosen_pin:
		findings_location_cleared.emit(_map.id)
	else:
		findings_location_chosen.emit(_map.id, _selected.id)


func _unhandled_key_input(event: InputEvent) -> void:
	if is_open() and not embedded and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _update_frame_margins() -> void:
	var side := 0 if embedded else maxi(EDGE_MARGIN, int((size.x - MAX_SHEET_WIDTH) / 2.0))
	_frame.add_theme_constant_override("margin_left", side)
	_frame.add_theme_constant_override("margin_right", side)
	_frame.add_theme_constant_override("margin_top", 0 if embedded else EDGE_MARGIN)
	_frame.add_theme_constant_override("margin_bottom", 0 if embedded else EDGE_MARGIN)
