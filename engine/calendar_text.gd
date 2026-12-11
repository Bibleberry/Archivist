class_name CalendarText
extends RefCounted
## Build 029 (issue #81): how the player sees time. Chapters govern the story;
## mornings and evenings govern the rhythm of play. The session still counts days
## (saves, predicates, delays in mornings), but the ordinary player interface never
## shows an accumulating day number: it names the weekday and the time of day. Day 1
## is a Monday. Authoring and debugging tools may still show the count.

const WEEKDAYS: PackedStringArray = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]


## The weekday of an internal day count (1 = Monday).
static func weekday(day: int) -> String:
	return WEEKDAYS[(maxi(day, 1) - 1) % WEEKDAYS.size()]


## "Monday" in daytime, "Monday evening" at night.
static func moment(day: int, night := false) -> String:
	return weekday(day) + (" evening" if night else "")


## The next morning's weekday ("Tuesday").
static func next_day(day: int) -> String:
	return weekday(day + 1)
