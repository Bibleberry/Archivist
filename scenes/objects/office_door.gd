class_name OfficeDoor
extends Button
## The office door: where visitors arrive. It shows, and only shows, who is there:
## a knock badge when a visitor has arrived with a question, a quieter badge while
## visitors wait for findings, nothing otherwise. With several visitors it says how
## many. Pressing it asks the office to open the visitor view. No audio or timing;
## the badge is the knock.

enum State { QUIET, KNOCKING, WAITING }

var state: State = State.QUIET
## How many visitors are at the door (arriving or waiting).
var visitor_count := 0

@onready var _badge: PanelContainer = %Badge
@onready var _badge_label: Label = %BadgeLabel


func _ready() -> void:
	set_state(State.QUIET)


## `visitor_name` is the waiting visitor's name (WAITING with one visitor);
## `count` is how many visitors are at the door in all.
func set_state(new_state: State, visitor_name := "", count := 1) -> void:
	state = new_state
	visitor_count = 0 if state == State.QUIET else maxi(count, 1)
	_badge.visible = state != State.QUIET
	match state:
		State.KNOCKING:
			if visitor_count == 1:
				_badge_label.text = "Knock, knock!\nSomeone is at the door."
				accessibility_name = "Office door: someone is knocking"
			else:
				_badge_label.text = "Knock, knock!\n%d visitors are here." % visitor_count
				accessibility_name = "Office door: someone is knocking; %d visitors are here" % visitor_count
		State.WAITING:
			if visitor_count == 1:
				_badge_label.text = "%s is waiting." % visitor_name
				accessibility_name = "Office door: %s is waiting for your findings" % visitor_name
			else:
				_badge_label.text = "%d visitors are waiting." % visitor_count
				accessibility_name = "Office door: %d visitors are waiting for your findings" % visitor_count
		_:
			accessibility_name = "Office door"
	queue_redraw()


func _draw() -> void:
	# Door knob on the latch side.
	var knob := Vector2(size.x - 22.0, size.y * 0.58)
	draw_circle(knob, 9.0, Color(0.15, 0.09, 0.04))
	draw_circle(knob, 7.0, Color(0.85, 0.68, 0.3))
