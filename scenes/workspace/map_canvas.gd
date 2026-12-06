class_name MapCanvas
extends Control
## Draws a map's artwork and places its pin markers using one transform.
##
## The artwork is fitted inside this control, keeping its aspect ratio and centred
## (`image_rect()`). A pin at normalized coordinates (x, y) sits at
## image_rect().position + (x, y) * image_rect().size, recomputed on every resize,
## so pins stay on the same spot of the artwork at any window size. A map without
## artwork gets a plain placeholder sheet of PLACEHOLDER_ASPECT.

signal pin_pressed(pin_id: StringName)

const PIN_MARKER_SCENE := preload("res://scenes/workspace/map_pin_marker.tscn")
const PLACEHOLDER_ASPECT := Vector2(3, 2)

var _texture: Texture2D
var _markers: Dictionary[StringName, MapPinMarker] = {}
var _coordinates: Dictionary[StringName, Vector2] = {}


func _ready() -> void:
	resized.connect(_layout)


## Largest rect of `image` aspect that fits in `area`, centred.
static func fit_rect(area: Vector2, image: Vector2) -> Rect2:
	if image.x <= 0.0 or image.y <= 0.0 or area.x <= 0.0 or area.y <= 0.0:
		return Rect2(area / 2.0, Vector2.ZERO)
	var scale := minf(area.x / image.x, area.y / image.y)
	var fitted := image * scale
	return Rect2((area - fitted) / 2.0, fitted)


func show_map(map: MapData, artwork: Texture2D) -> void:
	_texture = artwork
	for marker: MapPinMarker in _markers.values():
		marker.queue_free()
	_markers.clear()
	_coordinates.clear()
	for pin in map.pins:
		var marker: MapPinMarker = PIN_MARKER_SCENE.instantiate()
		add_child(marker)
		marker.set_pin(pin)
		marker.pressed.connect(pin_pressed.emit.bind(pin.id))
		_markers[pin.id] = marker
		_coordinates[pin.id] = pin.coordinates
	_layout()


func image_size() -> Vector2:
	return _texture.get_size() if _texture else PLACEHOLDER_ASPECT


## Where the artwork is drawn, in this control's coordinates.
func image_rect() -> Rect2:
	return fit_rect(size, image_size())


## Where a pin's point is, in this control's coordinates.
func pin_point(pin_id: StringName) -> Vector2:
	var rect := image_rect()
	return rect.position + _coordinates.get(pin_id, Vector2.ZERO) * rect.size


func marker(pin_id: StringName) -> MapPinMarker:
	return _markers.get(pin_id)


func set_selected(pin_id: StringName) -> void:
	for id: StringName in _markers:
		_markers[id].selected = id == pin_id


## Marks the pin proposed in the open inquiry's findings (&"" for none).
func set_chosen(pin_id: StringName) -> void:
	for id: StringName in _markers:
		_markers[id].chosen = id == pin_id


func _layout() -> void:
	for id: StringName in _markers:
		var pin_marker := _markers[id]
		pin_marker.position = pin_point(id) - pin_marker.size / 2.0
	queue_redraw()


func _draw() -> void:
	var rect := image_rect()
	if _texture:
		draw_texture_rect(_texture, rect, false)
	else:
		draw_rect(rect, Color(0.91, 0.87, 0.73))
		draw_rect(rect, Color(0.48, 0.35, 0.2), false, 4.0)
