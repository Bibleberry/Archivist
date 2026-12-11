extends SceneTree
## Frame cost of each configuration, in the renderer at hand. From labs/weather_window:
##
##   xvfb-run -a -s "-screen 0 1400x900x24" godot --path . --rendering-driver opengl3 --script res://tools/measure.gd
##
## Prints, per configuration: mean and 95th-percentile frame time over 240 frames,
## draw calls and canvas items in a frame, and texture memory. Vsync is turned off so
## the times are the renderer's, not the display's. In a cloud container this is
## software rendering (llvmpipe): read the numbers relative to one another.

const FRAMES := 240
const CONFIGS := [
	["both", "clear", "full", false],
	["both", "still", "full", false],
	["both", "overcast", "full", false],
	["both", "light_rain", "full", false],
	["both", "heavy_rain", "full", false],
	["both", "wind_rain", "full", false],
	["both", "mist", "full", false],
	["both", "heavy_rain", "full", true],
	["both", "heavy_rain", "reduced", false],
	["both", "heavy_rain", "off", false],
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var w: Control = load("res://workshop.tscn").instantiate()
	root.add_child(w)
	for i in 10:
		await process_frame
	print("renderer: %s · %s · window %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(), root.size])
	print("| view | weather | motion | plates | mean ms | p95 ms | draw calls | items | texture MB |")
	print("|---|---|---|---|---|---|---|---|---|")
	for c: Array in CONFIGS:
		w.set_view_mode(StringName(c[0]))
		w.set_weather_preset(StringName(c[1]), true)
		w.set_motion(StringName(c[2]))
		w.set_plates(bool(c[3]))
		for i in 20:
			await process_frame
		var times := PackedFloat32Array()
		var last := Time.get_ticks_usec()
		var calls := 0
		var items := 0
		for i in FRAMES:
			await process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			last = now
			calls = maxi(calls, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
			items = maxi(items, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
		var sorted := times.duplicate()
		sorted.sort()
		var mean := 0.0
		for t in times:
			mean += t
		mean /= times.size()
		print("| %s | %s | %s | %s | %.2f | %.2f | %d | %d | %.1f |" % [c[0], c[1], c[2], "yes" if c[3] else "no", mean,
			sorted[int(sorted.size() * 0.95)], calls, items,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0])
	w.queue_free()
	await process_frame
	quit(0)
