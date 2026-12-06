class_name OfficeDoor
extends Button
## The office door: where visitors arrive. It shows, and only shows, who is there:
## a knock badge when a visitor has arrived with a question, a quieter badge while
## they wait for findings, nothing otherwise. Pressing it asks the office to open
## the visitor view. No audio or timing; the badge is the knock.

enum State { QUIET, KNOCKING, WAITING }

var state: State = State.QUIET

@onready var _badge: PanelContainer = %Badge
@onready var _badge_label: Label = %BadgeLabel


func _ready() -> void:
	set_state(State.QUIET)


func set_state(new_state: State, visitor_name := "") -> void:
	state = new_state
	_badge.visible = state != State.QUIET
	match state:
		State.KNOCKING:
			_badge_label.text = "Knock, knock!\nSomeone is at the door."
			accessibility_name = "Office door: someone is knocking"
		State.WAITING:
			_badge_label.text = "%s is waiting." % visitor_name
			accessibility_name = "Office door: %s is waiting for your findings" % visitor_name
		_:
			accessibility_name = "Office door"
	queue_redraw()


func _draw() -> void:
	# Door knob on the latch side.
	var knob := Vector2(size.x - 22.0, size.y * 0.58)
	draw_circle(knob, 9.0, Color(0.15, 0.09, 0.04))
	draw_circle(knob, 7.0, Color(0.85, 0.68, 0.3))
