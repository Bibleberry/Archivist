class_name MapView
extends Control
## Focused view of one map. Like BookReader it is modal: it covers the office and
## consumes all pointer input. Selecting a pin shows its authored label, region and
## details and emits `pin_selected(map_id, pin_id)`; whoever opens the view keeps
## the selection between visits (see WorkspaceState).

signal pin_selected(map_id: StringName, pin_id: StringName)
signal closed(map_id: StringName)

const MAX_SHEET_WIDTH := 1500.0
const EDGE_MARGIN := 16
const SYNTHETIC_NOTICE := "Invented demonstration geography, not a historical map. Places and positions are illustrative."
const UNVERIFIED_NOTICE := "Positions are placements on the artwork, not verified historical coordinates."
const EMPTY_DETAILS := "Select a place on the map to read its note."

var _map: MapData
var _selected: MapPin

@onready var _frame: MarginContainer = %Frame
@onready var _title: Label = %MapTitle
@onready var _notice: Label = %Notice
@onready var _canvas: MapCanvas = %Canvas
@onready var _location_name: Label = %LocationName
@onready var _region: Label = %Region
@onready var _details: Label = %Details
@onready var _close_button: Button = %CloseButton


func _ready() -> void:
	hide()
	_close_button.pressed.connect(close)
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
