extends SceneTree
## Writes the Build 011 playtest save (tests/fixtures/playtest_build011.json): a
## reproducible starting point for trying the room. Run from the repository root:
##
##   godot --headless --path . --script res://tools/make_playtest_build011.gd
##
## The save is day 3, seated at the desk. One inquiry is open ("Kell's Crossing"), with
## nothing read or collected; another visitor is still expected, so an arrival can be
## interrupted by turning away; the professor's letter has just come and lies unread in
## the correspondence tray on the rear wall. Built only through GameSession rules and
## SaveCodec, so it is a valid current-version save; the tool never touches a player's
## save slot.

const OUT := "res://tests/fixtures/playtest_build011.json"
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
	# Day 3 brings the professor's letter to the tray.
	session.advance_day(2)
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(JSON.stringify(SaveCodec.encode(session), "\t") + "\n")
	file.close()
	print("Wrote %s (day %d, open: %s, expected: %s, in the tray: %s)" % [OUT, session.progress.day,
		", ".join(session.open_case_ids()), ", ".join(session.expected_arrivals()),
		", ".join(session.stored_resources(BookData.STORAGE_CORRESPONDENCE))])
	quit(0)
