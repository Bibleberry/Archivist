extends SceneTree
## Writes the Build 014 playtest save (tests/fixtures/playtest_build014.json): a
## reproducible starting point for trying the working archive. Run from the repository
## root:
##
##   godot --headless --path . --script res://tools/make_playtest_build014.gd
##
## The save is day 5, seated at the desk, nothing open. The professor's letter and a
## still-wrapped parcel wait in the drop box by the door. On the desk lie a neat pile of
## three (two books with a mounted photograph on top) and two books lying free, one of
## them overlapping the pile's edge without stacking. Built only through GameSession
## rules and SaveCodec, so it is a valid current-version save; the tool never touches a
## player's save slot.

const OUT := "res://tests/fixtures/playtest_build014.json"
## Drops in order, as normalized desk positions; the second and third snap onto the first.
const DROPS: Array = [
	[&"book_demo_handling_old_books", Vector2(0.25, 0.45)],
	[&"book_demo_reading_old_maps", Vector2(0.26, 0.47)],
	[&"artifact_demo_mounted_photograph", Vector2(0.25, 0.45)],
	[&"book_asv_1901", Vector2(0.75, 0.8)],
	[&"book_demo_market_daybook", Vector2(0.48, 0.2)],
]


func _initialize() -> void:
	var library := LibraryLoader.load_file("res://content/library.json")
	if not library.is_ok():
		printerr("The library did not load: %s" % "; ".join(library.errors))
		quit(1)
		return
	var session := GameSession.new(library)
	for day in [1, 2, 3, 4]:
		session.advance_day(day)
	for entry: Array in DROPS:
		var id: StringName = entry[0]
		if not session.is_on_desk(id) and not session.retrieve_to_desk(id):
			printerr("Could not lay %s on the desk" % id)
			quit(1)
			return
		session.move_on_desk(id, entry[1])
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(JSON.stringify(SaveCodec.encode(session), "\t") + "\n")
	file.close()
	print("Wrote %s (day %d, pile: %s, desk: %s, waiting: %s)" % [OUT, session.progress.day,
		", ".join(session.pile_of(&"book_demo_handling_old_books")), ", ".join(session.desk_resources()),
		", ".join(session.drop_box_packages().map(func(d: DeliveryData) -> String: return String(d.id)))])
	quit(0)
