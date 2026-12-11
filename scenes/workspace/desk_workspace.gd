class_name DeskWorkspace
extends Panel
## The desk surface. Hosts DeskObject children, relays their activation, and runs
## the tap/select/place alternative to dragging: an object's Move control selects
## it, then the next tap on the desk places it there (Cancel or Escape abandons).

signal object_activated(object: DeskObject)
## A whole pile was placed by a tap (Build 014): `object` is its base, now at the spot.
signal pile_placed(object: DeskObject)
## Opening the list of a pile (its top's pile button).
signal pile_requested(object: DeskObject)

var _placing: DeskObject
var _placing_pile := false

@onready var _placement_bar: Control = %PlacementBar
@onready var _placement_label: Label = %PlacementLabel
@onready var _cancel_button: Button = %CancelPlacementButton


func _ready() -> void:
	_placement_bar.hide()
	_cancel_button.pressed.connect(cancel_placement)
	for child in get_children():
		if child is DeskObject:
			register_object(child)


func register_object(object: DeskObject) -> void:
	object.activated.connect(_on_object_activated.bind(object))
	object.move_requested.connect(begin_placement.bind(object))
	object.pile_requested.connect(func() -> void: pile_requested.emit(object))


func begin_placement(object: DeskObject, whole_pile := false) -> void:
	cancel_placement()
	_placing = object
	_placing_pile = whole_pile
	object.cancel_press()
	object.set_highlighted(true)
	# Objects stop taking input so the next tap anywhere on the desk reaches us.
	_set_objects_input_enabled(false)
	_placement_label.text = "Tap the desk where the pile should go." if whole_pile else "Tap the desk where it should go."
	_placement_bar.show()
	_placement_bar.move_to_front()
	_cancel_button.grab_focus(true)


func cancel_placement() -> void:
	if _placing == null:
		return
	var object := _placing
	_finish_placement()
	object.grab_focus(true)


func is_placing() -> bool:
	return _placing != null


## Keeps the placement instructions above objects that were just restacked.
func keep_placement_bar_on_top() -> void:
	if _placement_bar.visible:
		_placement_bar.move_to_front()


## Enables or disables the whole desk, e.g. while a modal reader covers it.
func set_interactive(enabled: bool) -> void:
	if not enabled:
		cancel_placement()
		for child in get_children():
			if child is DeskObject:
				child.cancel_press()
	mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED if enabled else MOUSE_BEHAVIOR_DISABLED
	focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED if enabled else FOCUS_BEHAVIOR_DISABLED


func _gui_input(event: InputEvent) -> void:
	if _placing == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var object := _placing
		var pile := _placing_pile
		object.place_centered_at(event.position, not pile)
		_finish_placement()
		if pile:
			pile_placed.emit(object)
		object.grab_focus(true)
		accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	if _placing != null and event.is_action_pressed("ui_cancel"):
		cancel_placement()
		get_viewport().set_input_as_handled()


func _finish_placement() -> void:
	_placing.set_highlighted(false)
	_placing = null
	_placing_pile = false
	_placement_bar.hide()
	_set_objects_input_enabled(true)


func _set_objects_input_enabled(enabled: bool) -> void:
	for child in get_children():
		if child is DeskObject:
			child.mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED if enabled else MOUSE_BEHAVIOR_DISABLED


func _on_object_activated(object: DeskObject) -> void:
	if _placing == null:
		object_activated.emit(object)
