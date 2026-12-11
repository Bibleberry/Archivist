class_name StudioBridge
extends RefCounted
## Runs the accepted game, as a separate process, for the things only the game can
## judge: loading an export with its own loaders, playing a path through its own rules
## into a scenario save, showing an interlude in its own player, and launching it on
## an exported library. The studio never loads game scripts into its own process, so
## it cannot drift into a second runtime.
##
## The bridge scripts live in res://bridge/ (outside both projects' imports) and run
## with `--path <game> --script <absolute path>`.

## The Godot executable used to run the game. Defaults to the one running the studio.
var executable := ""
var game_root := ""
## Where reports are written (the studio's own user:// folder).
var scratch := ""


func _init(root: String, godot := "") -> void:
	game_root = StudioFiles.clean(root)
	executable = godot if not godot.is_empty() else OS.get_executable_path()
	scratch = ProjectSettings.globalize_path("user://bridge")
	DirAccess.make_dir_recursive_absolute(scratch)


static func script_path(name: String) -> String:
	return ProjectSettings.globalize_path("res://bridge/%s.gd" % name)


## The exact command line, for the guide and the log (shell-quoted where needed).
func command_line(arguments: PackedStringArray) -> String:
	var parts: PackedStringArray = [_quote(executable)]
	for argument in arguments:
		parts.append(_quote(argument))
	return " ".join(parts)


static func _quote(text: String) -> String:
	if text.is_empty() or text.contains(" ") or text.contains("'") or text.contains("\""):
		return "'%s'" % text.replace("'", "'\\''")
	return text


## Runs a bridge script headless and returns its JSON report ({"ok": false,
## "errors": [...]} when the process or its report failed).
func run(script: String, arguments: PackedStringArray) -> Dictionary:
	var out := scratch.path_join("%s_%d.json" % [script, Time.get_ticks_usec()])
	var command: PackedStringArray = ["--headless", "--path", game_root, "--script", script_path(script), "--"]
	command.append_array(arguments)
	command.append("--out=" + out)
	var output: Array = []
	var code := OS.execute(executable, command, output, true)
	var report: Variant = null
	if FileAccess.file_exists(out):
		report = JSON.parse_string(FileAccess.get_file_as_string(out))
		DirAccess.remove_absolute(out)
	if not report is Dictionary:
		var lines := "\n".join(output).strip_edges()
		return {"ok": false, "exit_code": code, "command": command_line(command),
			"errors": ["The game process gave no report (exit code %d)." % code] + ([lines.right(1600)] if not lines.is_empty() else [])}
	(report as Dictionary)["exit_code"] = code
	(report as Dictionary)["command"] = command_line(command)
	return report


func check_export(library_res: String, interludes_res: String) -> Dictionary:
	var arguments: PackedStringArray = ["--library=" + library_res]
	if not interludes_res.is_empty():
		arguments.append("--interludes=" + interludes_res)
	return run("check_export", arguments)


## Plays `moves` (StudioExplorer.Move.to_dict() values) through the game's rules and
## writes the scenario save `user://studio_<name>.json` in the game's user folder.
func play_scenario(library_res: String, moves: Array, save_name: String) -> Dictionary:
	var plan := scratch.path_join("plan_%d.json" % Time.get_ticks_usec())
	var file := FileAccess.open(plan, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "errors": ["Could not write the plan file %s." % plan]}
	file.store_string(JSON.stringify({"moves": moves}, "  ", false))
	file.close()
	var report := run("play_scenario", ["--library=" + library_res, "--plan=" + plan, "--save=" + save_slot(save_name)])
	DirAccess.remove_absolute(plan)
	return report


static func save_slot(save_name: String) -> String:
	return "user://studio_%s.json" % StudioIds.slug(save_name, "scenario")


## The command that starts the game on an exported library (and optionally a scenario
## save). Never the player's own save slot: without a scenario a fresh studio slot.
func game_arguments(library_res: String, save_name: String) -> PackedStringArray:
	return ["--path", game_root, "--", "--library=" + library_res, "--save=" + save_slot(save_name), "--fast-arrivals"]


func launch_game(library_res: String, save_name: String) -> int:
	return OS.create_process(executable, game_arguments(library_res, save_name))


func interlude_arguments(interludes_res: String, interlude_id: String) -> PackedStringArray:
	return ["--path", game_root, "--script", script_path("show_interlude"), "--",
		"--interludes=" + interludes_res, "--id=" + interlude_id]


func show_interlude(interludes_res: String, interlude_id: String) -> int:
	return OS.create_process(executable, interlude_arguments(interludes_res, interlude_id))


## Removes a scenario save (and its backup) from the game's user folder. Only
## studio_*.json files can be named.
func remove_scenario_save(save_name: String) -> void:
	var slot := save_slot(save_name)
	var folder := game_user_folder()
	if folder.is_empty():
		return
	for file in [slot.trim_prefix("user://"), slot.trim_prefix("user://").trim_suffix(".json") + ".backup.json"]:
		if FileAccess.file_exists(folder.path_join(file)):
			DirAccess.remove_absolute(folder.path_join(file))


## The game's user:// folder, worked out from its project name (as Godot does when
## no custom user directory is set), or "" when it cannot be read.
func game_user_folder() -> String:
	var config := ConfigFile.new()
	if config.load(game_root.path_join("project.godot")) != OK:
		return ""
	var name: String = config.get_value("application", "config/name", "")
	if name.is_empty():
		return ""
	var studio_user := ProjectSettings.globalize_path("user://")
	return studio_user.trim_suffix("/").get_base_dir().path_join(name)
