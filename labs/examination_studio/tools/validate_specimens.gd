extends SceneTree
## Validates specimen folders against docs/asset_spec.md. From labs/examination_studio:
##
##   godot --headless --path . --script res://tools/validate_specimens.gd
##   godot --headless --path . --script res://tools/validate_specimens.gd -- --dir=res://specimens/test_coin
##
## With no --dir, every folder under res://specimens is checked. Exit code 0 when no
## folder has an error.


func _initialize() -> void:
	var folders: PackedStringArray = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dir="):
			folders.append(arg.trim_prefix("--dir="))
	if folders.is_empty():
		var dir := DirAccess.open("res://specimens")
		for name in dir.get_directories():
			folders.append("res://specimens".path_join(name))
		folders.sort()
	var failed := 0
	var total := 0
	for folder in folders:
		var report := ExamSpecimenValidator.validate_folder(folder)
		print(report.summary())
		total += report.vram_bytes
		if not report.ok():
			failed += 1
	print("%d folder(s), %d failed; ~%.1f MB video memory if everything were loaded at once" % [folders.size(), failed, total / 1048576.0])
	quit(1 if failed > 0 else 0)
