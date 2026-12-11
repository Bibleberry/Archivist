extends SceneTree
## Story Studio bridge: shows one exported interlude in the ACCEPTED game's own
## InterludePlayer (Build 018 presentation), loaded by the accepted InterludeLoader.
## A viewer only: it keeps no save and changes nothing. Close the window or finish
## the sequence to quit. Optional --shot=<absolute .png> saves the first beat and quits
## (for documentation of synthetic content only).
##
##   godot --path <game> --script <studio>/bridge/show_interlude.gd -- \
##       --interludes=res://studio_playtest/<slug>/interludes --id=interlude_x [--reduced-motion]

var _shot := ""


func _initialize() -> void:
	var args := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var parts := arg.trim_prefix("--").split("=", true, 1)
			args[parts[0]] = parts[1]
	_shot = args.get("shot", "")
	var loaded := InterludeLoader.load_directory(args.get("interludes", ""))
	if not loaded.errors.is_empty():
		printerr("The game's interlude loader refused the export:\n  " + "\n  ".join(loaded.errors))
		quit(1)
		return
	var state := InterludeState.new(loaded.sequences)
	var refusal := state.request(StringName(args.get("id", "")))
	if not refusal.is_empty():
		printerr("Not shown: %s." % refusal)
		quit(1)
		return
	state.begin_next({})
	root.title = "Story Studio — interlude preview (accepted game player)"
	var player := InterludePlayer.new()
	if _shot.is_empty():
		player.finished.connect(func(_id: StringName, _origin: Dictionary) -> void: quit(0))
	else:
		InterludePlayer.transition_scale = 0.0
	root.add_child(player)
	player.open(state)
	if not _shot.is_empty():
		_capture.call_deferred()


func _capture() -> void:
	for i in 6:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(_shot)
	quit(0)
