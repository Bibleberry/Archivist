extends SceneTree
## Writes the Build 012 playtest save (tests/fixtures/playtest_build012.json): a
## reproducible starting point for trying the working desktop. Run from the repository
## root:
##
##   godot --headless --path . --script res://tools/make_playtest_build012.gd
##
## The save is day 3, seated at the desk. One inquiry is open ("Kell's Crossing"), with
## nothing read or collected; another visitor is still expected; the professor's letter
## lies unread in the correspondence tray on the rear wall; no desk drawer has been
## opened yet. Four things already lie on the desk, spread from the far edge to the near
## edge and from left to right, two of them overlapping, so the seated view and the
## working board can be compared at a glance. Built only through GameSession rules and
## SaveCodec, so it is a valid current-version save; the tool never touches a player's
## save slot.

const OUT := "res://tests/fixtures/playtest_build012.json"
const OPEN := &"case_demo_kells_crossing"
## Where each thing lies (normalized desk positions), back to front.
const DESK: Array = [
	[&"book_demo_handling_old_books", Vector2(0.08, 0.7)],
	[&"book_demo_reading_old_maps", Vector2(0.82, 0.06)],
	[&"artifact_demo_mounted_photograph", Vector2(0.5, 0.35)],
	[&"book_asv_1901", Vector2(0.2, 0.95)],
]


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
	for entry: Array in DESK:
		var id: StringName = entry[0]
		if not session.is_on_desk(id) and not session.retrieve_to_desk(id):
			printerr("Could not lay %s on the desk" % id)
			quit(1)
			return
		session.move_on_desk(id, entry[1])
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(JSON.stringify(SaveCodec.encode(session), "\t") + "\n")
	file.close()
	print("Wrote %s (day %d, open: %s, expected: %s, in the tray: %s, on the desk: %s)" % [OUT, session.progress.day,
		", ".join(session.open_case_ids()), ", ".join(session.expected_arrivals()),
		", ".join(session.stored_resources(BookData.STORAGE_CORRESPONDENCE)), ", ".join(session.desk_resources())])
	quit(0)
