extends SceneTree
## Writes the Build 010 playtest save (tests/fixtures/playtest_build010.json): a
## reproducible starting point for trying the professor's desk. Run from the
## repository root:
##
##   godot --headless --path . --script res://tools/make_playtest_build010.gd
##
## The save is day 2. One inquiry is open ("Kell's Crossing"), with nothing read or
## collected, and another visitor is still expected, so a knock can be awaited while
## looking through the drawers. No drawer has been opened and nothing in one has been
## found. Built only through GameSession rules and SaveCodec, so it is a valid
## current-version save; the tool never touches a player's save slot.

const OUT := "res://tests/fixtures/playtest_build010.json"
const OPEN := &"case_demo_kells_crossing"


func _initialize() -> void:
	var library := LibraryLoader.load_file("res://content/library.json")
	if not library.is_ok():
		printerr("The library did not load: %s" % "; ".join(library.errors))
		quit(1)
		return
	var session := GameSession.new(library)
	session.advance_day(1)
	# What happens when the visitor is seen and the inquiry taken on (they then go home).
	if not (session.announce_arrival(OPEN) and session.seat_visitor(OPEN) and session.receive_case(OPEN)):
		printerr("Could not take on %s" % OPEN)
		quit(1)
		return
	session.select_case(OPEN)
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(JSON.stringify(SaveCodec.encode(session), "\t") + "\n")
	file.close()
	print("Wrote %s (day %d, open: %s, expected: %s)" % [OUT, session.progress.day, ", ".join(session.open_case_ids()),
		", ".join(session.expected_arrivals())])
	quit(0)
