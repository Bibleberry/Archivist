extends "res://tests/run_tests.gd"
## Runs only the Build 020 town-map checks (the full suite also runs them):
##
##   godot --headless --path . --script res://tests/run_town_map_tests.gd


func _run() -> void:
	await process_frame
	root.size = BASE_SIZE
	var town_map := TownMapTests.new(self)
	await town_map.run()
	_remove_tree(TEST_SAVE_ROOT)
	print("")
	if _failures.is_empty():
		print("PASS: %d checks" % _checks)
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL: " + failure)
		print("FAILED: %d of %d checks" % [_failures.size(), _checks])
		quit(1)
