extends SceneTree
## Writes the Build 016 playtest save (tests/fixtures/playtest_build016.json): a
## reproducible starting point for trying travel. Run from the repository root:
##
##   godot --headless --path . --script res://tools/make_playtest_build016.gd
##
## The save is day 2, seated at the desk, nowhere visited yet. One inquiry is open
## ("Kell's Crossing"), with nothing read or collected, and is the one research goes to;
## another visitor is still expected. Three things lie on the desk in a deliberate,
## easily remembered arrangement (a book far left, the Bible near right, the photograph
## in the middle overlapping the book), so a return to the office can be checked at a
## glance. Day 2, so the hall keeper is at the Market Hall. Built only through
## GameSession rules and SaveCodec, so it is a valid current-version save; the tool never
## touches a player's save slot.

const OUT := "res://tests/fixtures/playtest_build016.json"
const OPEN := &"case_demo_kells_crossing"
const DESK: Array = [
	[&"book_demo_handling_old_books", Vector2(0.1, 0.12)],
	[&"artifact_demo_mounted_photograph", Vector2(0.24, 0.3)],
	[&"book_asv_1901", Vector2(0.86, 0.9)],
]


func _initialize() -> void:
	var session := build()
	if session == null:
		quit(1)
		return
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(JSON.stringify(SaveCodec.encode(session), "\t") + "\n")
	file.close()
	print("Wrote %s (day %d, open: %s, expected: %s, on the desk: %s)" % [OUT, session.progress.day,
		", ".join(session.open_case_ids()), ", ".join(session.expected_arrivals()), ", ".join(session.desk_resources())])
	quit(0)


## The playtest session, or null (after reporting) if the content does not allow it.
static func build() -> GameSession:
	var library := LibraryLoader.load_file("res://content/library.json")
	if not library.is_ok():
		printerr("The library did not load: %s" % "; ".join(library.errors))
		return null
	var session := GameSession.new(library)
	if not (session.announce_arrival(OPEN) and session.seat_visitor(OPEN) and session.receive_case(OPEN)):
		printerr("Could not take on %s" % OPEN)
		return null
	session.select_case(OPEN)
	session.advance_day(1)
	for entry: Array in DESK:
		var id: StringName = entry[0]
		if not session.is_on_desk(id) and not session.retrieve_to_desk(id):
			printerr("Could not lay %s on the desk" % id)
			return null
		session.move_on_desk(id, entry[1])
	return session
