class_name BookObject
extends DeskObject
## A closed book resting on the desk. Tap/click opens it (via `activated`); drag it to
## move it, or press its Move control and then tap a spot on the desk.

@onready var _title_label: Label = %TitleLabel
@onready var _move_button: Button = %MoveButton


func _ready() -> void:
	super()
	_move_button.pressed.connect(move_requested.emit)


func set_book(book: BookData) -> void:
	content_id = book.id
	_title_label.text = book.title
	accessibility_name = "Open %s" % book.title
	_move_button.accessibility_name = "Move %s" % book.title
