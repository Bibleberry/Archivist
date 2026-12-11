extends SceneTree
## Writes the prepared moments of the integrated campaign (tools/campaign_playtest.gd)
## into user://playtest_campaign/, one save per moment. It never touches the title's
## save slots, the ordinary save or any other playtest save. Run from the repository
## root:
##
##   godot --headless --path . --script res://tools/make_playtest_campaign.gd
##   godot --headless --path . --script res://tools/make_playtest_campaign.gd -- --scenario=telephone
##
## Then open one (a developer launch: the title and its slots are bypassed):
##
##   godot --path . -- --library=res://content/campaign/library.json --save=user://playtest_campaign/telephone.json
##
## Running it again resets the moments to their start (their .backup.json is removed).


func _initialize() -> void:
	var only := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--scenario="):
			only = argument.trim_prefix("--scenario=")
	var content := CampaignPlaytest.library()
	if not content.is_ok():
		printerr("The campaign did not load: %s" % "; ".join(content.errors))
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(CampaignPlaytest.FOLDER)
	var failed := false
	for scenario: String in CampaignPlaytest.SCENARIOS:
		if not only.is_empty() and scenario != only:
			continue
		var problems: PackedStringArray = []
		var session := CampaignPlaytest.build(scenario, content, problems)
		if session == null:
			printerr("%s: %s" % [scenario, "; ".join(problems)])
			failed = true
			continue
		var path := CampaignPlaytest.path_for(scenario)
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(SaveCodec.encode(session), "\t") + "\n")
		file.close()
		DirAccess.remove_absolute(path.trim_suffix(".json") + ".backup.json")
		print("%s -> %s\n    %s" % [scenario, ProjectSettings.globalize_path(path), CampaignPlaytest.SCENARIOS[scenario]])
	print("\nOpen one with:\n  godot --path . -- --library=%s --save=%s<name>.json" % [CampaignPlaytest.LIBRARY, CampaignPlaytest.FOLDER])
	quit(1 if failed else 0)
