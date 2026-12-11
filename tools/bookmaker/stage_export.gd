extends SceneTree
## Copies an export's trial artwork into res://assets/bookmaker_trial/ (ignored by Git)
## so that the game can import it, then prints the commands to try the document:
##
##   godot --headless --path . --script res://tools/bookmaker/stage_export.gd -- --document=user://bookmaker/exports/book_x/book_x.json
##
## It never replaces a different file and never writes anywhere else in the project.


func _initialize() -> void:
	var document := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--document="):
			document = argument.trim_prefix("--document=")
	if document.is_empty():
		printerr("Give the exported document: -- --document=PATH")
		quit(2)
		return
	var errors: PackedStringArray = []
	var staged := BookmakerFiles.stage_for_trial(document, errors)
	for message in errors:
		printerr(message)
	for path in staged:
		print("Staged " + path)
	if errors.is_empty():
		print("Next:")
		for command in BookmakerFiles.trial_commands(document):
			print("  " + command)
	quit(0 if errors.is_empty() else 1)
