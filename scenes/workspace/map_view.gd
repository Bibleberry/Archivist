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
## marked separately on the map. The view only requests the change.

signal pin_selected(map_id: StringName, pin_id: StringName)
signal closed(map_id: StringName)
signal findings_location_chosen(map_id: StringName, pin_id: StringName)
signal findings_location_cleared(map_id: StringName)

const MAX_SHEET_WIDTH := 1500.0
const EDGE_MARGIN := 16
const SYNTHETIC_NOTICE := "Invented demonstration geography, not a historical map. Places and positions are illustrative."
const UNVERIFIED_NOTICE := "Positions are placements on the artwork, not verified historical coordinates."
const EMPTY_DETAILS := "Select a place on the map to read its note."

var _map: MapData
var _selected: MapPin
var _findings_enabled := false
var _chosen_pin: StringName = &""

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


## Shows the map, with the pin of the given ID selected (none if empty or unknown).
func open_map(map: MapData, artwork: Texture2D, pin_id: StringName = &"") -> void:
	_map = map
	_selected = null
	_title.text = map.title
	_notice.text = SYNTHETIC_NOTICE if map.is_synthetic() else UNVERIFIED_NOTICE
	_canvas.show_map(map, artwork)
	_show_selection(map.pin(pin_id))
	show()
	var focus_target: Control = _canvas.marker(_selected.id) if _selected else _close_button
	focus_target.grab_focus(true)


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


## Shows the findings controls (when an inquiry is open) and which pin of this map
## is the proposed place (&"" for none).
func set_findings_state(enabled: bool, chosen_pin: StringName = &"") -> void:
	_findings_enabled = enabled
	_chosen_pin = chosen_pin if enabled else &""
	_canvas.set_chosen(_chosen_pin)
	_refresh_findings()


func chosen_pin() -> StringName:
	return _chosen_pin


func findings_button() -> Button:
	return _findings_button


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
	_findings_box.visible = _findings_enabled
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
	if is_open() and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _update_frame_margins() -> void:
	var side := maxi(EDGE_MARGIN, int((size.x - MAX_SHEET_WIDTH) / 2.0))
	_frame.add_theme_constant_override("margin_left", side)
	_frame.add_theme_constant_override("margin_right", side)
	_frame.add_theme_constant_override("margin_top", EDGE_MARGIN)
	_frame.add_theme_constant_override("margin_bottom", EDGE_MARGIN)
