class_name OfficeDoor
extends Button
## The office door: where visitors knock. It shows, and only shows, whether anyone is
## waiting outside: a knock badge (with how many, when there are several) from the
## moment a visitor knocks until the door is answered, nothing otherwise. It never
## says who is there or why. Pressing it asks the office to answer the door.
##
## When a visitor knocks, `knock()` gives a brief visible pulse as well as the sound,
## so nobody needs to hear (or be looking at the window) to notice; the badge then
## stays until the visitor is seen.

enum State { QUIET, KNOCKING }

var state: State = State.QUIET
## How many visitors are waiting at the door.
var visitor_count := 0
## Visible knocks so far (for checks; the pulse itself is transient).
var knock_count := 0
var _pulse: Tween

@onready var _badge: PanelContainer = %Badge
@onready var _badge_label: Label = %BadgeLabel


func _ready() -> void:
	set_state(State.QUIET)


## `count` is how many visitors are waiting at the door.
func set_state(new_state: State, count := 1) -> void:
	state = new_state
	visitor_count = 0 if state == State.QUIET else maxi(count, 1)
	_badge.visible = state != State.QUIET
	if state == State.KNOCKING:
		if visitor_count == 1:
			_badge_label.text = "Knock, knock!\nSomeone is at the door."
			accessibility_name = "Office door: someone is knocking"
		else:
			_badge_label.text = "Knock, knock!\n%d visitors are here." % visitor_count
			accessibility_name = "Office door: someone is knocking; %d visitors are here" % visitor_count
	else:
		accessibility_name = "Office door"
	queue_redraw()


## A visitor has just knocked: a short shake and flash of the badge.
func knock() -> void:
	knock_count += 1
	if _pulse:
		_pulse.kill()
	_badge.pivot_offset = _badge.size / 2.0
	_pulse = create_tween()
	for i in 3:
		_pulse.tween_property(_badge, "scale", Vector2(1.08, 1.08), 0.09)
		_pulse.tween_property(_badge, "scale", Vector2.ONE, 0.11)


func _draw() -> void:
	# Door knob on the latch side.
	var knob := Vector2(size.x - 22.0, size.y * 0.58)
	draw_circle(knob, 9.0, Color(0.15, 0.09, 0.04))
	draw_circle(knob, 7.0, Color(0.85, 0.68, 0.3))
