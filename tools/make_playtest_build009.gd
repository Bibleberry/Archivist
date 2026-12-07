extends SceneTree
## Writes the Build 009 playtest save (tests/fixtures/playtest_build009.json): a
## reproducible starting point for trying the comparative workspace without replaying
## the demo inquiries. Run from the repository root:
##
##   godot --headless --path . --script res://tools/make_playtest_build009.gd
##
## The save is day 5, after the morning post: the parcel has put the wooden token in the
## specimen cabinet beside the photograph, every default book (the Bible, the handbook,
## the book of marks) is on the shelf and both maps are on the wall. Two inquiries are
## open, "The Road from Egypt" and "Grandmother's Token", with nothing read, looked at,
## collected or compared; two earlier visitors are still expected and will knock as
## usual. It holds no answers. Built only through GameSession rules and SaveCodec, so
## it is a valid current-version save; the tool never touches a player's save slot.

const OUT := "res://tests/fixtures/playtest_build009.json"
const OPEN: Array[StringName] = [&"case_demo_road_from_egypt", &"case_demo_grandmothers_token"]


func _initialize() -> void:
	var library := LibraryLoader.load_file("res://content/library.json")
	if not library.is_ok():
		printerr("The library did not load: %s" % "; ".join(library.errors))
		quit(1)
		return
	var session := GameSession.new(library)
	for day in [1, 2, 3, 4]:
		session.advance_day(day)
	for case_id in OPEN:
		# What happens when the visitor is seen and the inquiry taken on.
		if not (session.announce_arrival(case_id) and session.seat_visitor(case_id) and session.receive_case(case_id)):
			printerr("Could not take on %s" % case_id)
			quit(1)
			return
	session.select_case(OPEN[0])
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(JSON.stringify(SaveCodec.encode(session), "\t") + "\n")
	file.close()
	print("Wrote %s (day %d, open: %s)" % [OUT, session.progress.day, ", ".join(session.open_case_ids())])
	quit(0)
