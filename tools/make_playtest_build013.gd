extends SceneTree
## Writes the Build 013 playtest save (tests/fixtures/playtest_build013.json): a
## reproducible starting point for trying the day and the night. Run from the repository
## root:
##
##   godot --headless --path . --script res://tools/make_playtest_build013.gd
##
## The save is the morning of day 3, seated at the desk, reached through two ordinary
## evenings. One inquiry is open ("Kell's Crossing") with nothing read or collected; one
## visitor is still expected today; the professor's letter lies unread in the tray. The
## demonstration's night event has not happened yet (it can first happen this evening).
## Built only through GameSession rules and SaveCodec, so it is a valid current-version
## save; the tool never touches a player's save slot.

const OUT := "res://tests/fixtures/playtest_build013.json"
const OPEN := &"case_demo_kells_crossing"


func _initialize() -> void:
	var library := LibraryLoader.load_file("res://content/library.json")
	if not library.is_ok():
		printerr("The library did not load: %s" % "; ".join(library.errors))
		quit(1)
		return
	var session := GameSession.new(library)
	# Day 1: the visitor is seen and the inquiry taken on (they then go home).
	if not (session.announce_arrival(OPEN) and session.seat_visitor(OPEN) and session.receive_case(OPEN)):
		printerr("Could not take on %s" % OPEN)
		quit(1)
		return
	session.select_case(OPEN)
	for day in [1, 2]:
		if not (session.begin_night(day).ok and session.advance_day(day).ok):
			printerr("Could not pass the evening of day %d" % day)
			quit(1)
			return
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(JSON.stringify(SaveCodec.encode(session), "\t") + "\n")
	file.close()
	print("Wrote %s (day %d, %s, open: %s, expected: %s, in the tray: %s)" % [OUT, session.progress.day, session.phase(),
		", ".join(session.open_case_ids()), ", ".join(session.expected_arrivals()),
		", ".join(session.stored_resources(BookData.STORAGE_CORRESPONDENCE))])
	quit(0)
