extends SceneTree
## Checks the room against its asset contract and prints every problem found.
##
##   godot --headless --path labs/painted_world --script res://tools/validate.gd
##   godot --headless --path labs/painted_world --script res://tools/validate.gd -- --overrides=res://room/swap_example.json
##
## Exit code 0 when there are no errors (warnings allowed), 1 otherwise.


func _initialize() -> void:
	var manifest := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--overrides="):
			manifest = arg.get_slice("=", 1)
	var c := PwRoomContract.load_room("res://room/room.json", manifest)
	print(c.report())
	quit(0 if c.ok() else 1)
