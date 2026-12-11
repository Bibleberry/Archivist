extends SceneTree
## Asset memory and load-time measurements for the laboratory room.
##
##   godot --headless --path labs/painted_world --script res://tools/measure.gd
##       (arithmetic from the real files, and CPU-side load time: no GPU)
##   godot --path labs/painted_world --rendering-driver opengl3 --script res://tools/measure.gd
##       (adds the renderer's own texture-memory counter and frame times per mode)
##
## Uncompressed sizes are exact for what this lab uploads (RGBA8, no mipmaps). The
## VRAM-compressed figures are estimates from block sizes (ETC2/ASTC 4x4/BPTC: 1 byte per
## pixel with alpha; ETC2 RGB/DXT1: 0.5 byte per pixel for opaque plates), not measured.

const MB := 1048576.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_usec()
	var c := PwRoomContract.load_room("res://room/room.json")
	var load_ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("Contract load + decode + validate of %d images: %.0f ms (CPU, this machine)" % [c.images.size(), load_ms])
	var total := 0.0
	var plates := 0.0
	var plates_opaque_c := 0.0
	var other_c := 0.0
	var hit_bits := 0.0
	var disk := 0
	for path: String in c.images:
		var img: Image = c.images[path]
		var px := float(img.get_width() * img.get_height())
		total += px * 4
		disk += FileAccess.get_file_as_bytes(path).size()
		if path.contains("/plate_"):
			plates += px * 4
			plates_opaque_c += px * 0.5
		else:
			other_c += px * 1.0
			hit_bits += px / 8.0
	print("All art, every view and condition: %d files, %.1f MB PNG on disk, %.1f MB as RGBA8" % [c.images.size(), disk / MB, total / MB])
	print("  of which plates: %.1f MB RGBA8 (%.1f MB per 1920x1080 plate)" % [plates / MB, 1920 * 1080 * 4 / MB])
	print("  estimate if VRAM-compressed: plates %.1f MB (opaque, 0.5 B/px), others %.1f MB (1 B/px)" % [plates_opaque_c / MB, other_c / MB])
	print("  alpha hit bitmaps (1 bit/px, CPU): %.2f MB if every prop is built" % (hit_bits / MB))
	for view_id: String in c.view_ids():
		var a := _view_bytes(c, view_id, true)
		var b := _view_bytes(c, view_id, false)
		print("View %-7s resident while shown: A plates %.1f MB (+%.1f MB during a crossfade), B composite %.1f MB  [RGBA8]" % [view_id, a.x / MB, 1920 * 1080 * 4 / MB, b.x / MB])
	if DisplayServer.get_name() == "headless":
		print("Headless: no renderer, so no GPU texture counter or frame timing. Re-run without --headless for those.")
		quit(0)
		return
	PwLab.walk_seconds = 0.0
	root.size = Vector2i(1600, 1000)
	var lab: PwLab = load("res://lab/lab_main.tscn").instantiate()
	root.add_child(lab)
	for mode in [["plates", false], ["composite", false], ["plates", true]]:
		lab.set_compare(mode[1])
		lab.state.set_treatment(StringName(mode[0]))
		for cond in ["day", "twilight", "night"]:
			lab.state.set_condition(cond)
			for i in 3:
				await process_frame
		var frames := 0
		var t := Time.get_ticks_usec()
		while Time.get_ticks_usec() - t < 2_000_000:
			lab.state.set_condition(["day", "twilight", "night"][frames % 3])
			await process_frame
			frames += 1
		var ms := (Time.get_ticks_usec() - t) / 1000.0 / frames
		print("Renderer %s, mode %s%s: texture memory %.1f MB, %.1f ms/frame while switching light every frame (software GL here; not a device figure)" % [
			RenderingServer.get_video_adapter_name(), mode[0], " (A|B compare)" if mode[1] else "",
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MB, ms])
	quit(0)


## Bytes of distinct images one view keeps on the GPU in one treatment (x), with every
## prop variant built.
func _view_bytes(c: PwRoomContract, view_id: String, plates_mode: bool) -> Vector2:
	var v := c.view(view_id)
	var files := {}
	if plates_mode:
		files[c.plate_path(view_id, "day", false)] = true  # one plate at a time
	else:
		files[v.plates.day] = true
		for m: Dictionary in v.get("masks", []):
			files[m.file] = true
	for l: Dictionary in v.get("layers", []):
		if l.has("variants"):
			for vd: Dictionary in l.variants.values():
				files[vd.file] = true
		else:
			files[l.get("file", l.get("cutout", ""))] = true
	for pose: Dictionary in c.data.characters.visitor.poses.values():
		files[pose.file] = true
	var bytes := 0.0
	for f: String in files:
		var img := c.image(f)
		if img != null:
			bytes += img.get_width() * img.get_height() * 4
	return Vector2(bytes, 0)
