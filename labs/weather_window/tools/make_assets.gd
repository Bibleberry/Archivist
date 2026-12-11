extends SceneTree
## Draws the lab's original synthetic image assets (no third-party material):
##   assets/study_window_mask.png  - the interior window's opening (alpha = glass)
##   assets/court_overcast_plate.png, assets/court_rain_plate.png - stand-ins for an
##     artist's painted replacement of the courtyard under that weather.
## The plates are rendered from CourtPainter into a SubViewport, then given a coarser,
## "painted" treatment (downsampled, posterized, washed) so they read differently from
## the layered runtime look they are compared with. From labs/weather_window:
##
##   godot --headless --path . --script res://tools/make_assets.gd
##   (then, with a display, the plates; see README)
##   godot --headless --path . --import

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var mask := Image.create(340, 430, false, Image.FORMAT_LA8)
	var radius := 170.0
	for y in 430:
		for x in 340:
			var inside := float(y) >= radius or Vector2(x + 0.5, y + 0.5).distance_to(Vector2(radius, radius)) <= radius
			mask.set_pixel(x, y, Color(1, 1, 1, 1.0 if inside else 0.0))
	mask.save_png("res://assets/study_window_mask.png")
	if DisplayServer.get_name() == "headless":
		print("mask written; plates need a display (xvfb-run), skipped")
		quit(0)
		return
	for spec: Array in [["court_overcast_plate", WeatherState.preset(&"overcast")], ["court_rain_plate", WeatherState.preset(&"heavy_rain")]]:
		var vp := SubViewport.new()
		vp.size = Vector2i(1280, 800)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var look := (spec[1] as WeatherState).look()
		var painter := Painter.new()
		painter.look = look
		vp.add_child(painter)
		root.add_child(vp)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.resize(320, 200, Image.INTERPOLATE_BILINEAR)
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				c = Color(snappedf(c.r, 0.07), snappedf(c.g, 0.07), snappedf(c.b, 0.07))
				# Painted wet: darker, bluer, with streaked verticals.
				var streak := 0.04 * sin(x * 0.9 + y * 0.05) if float(look[&"rain"]) > 0.0 else 0.0
				c = c.lerp(Color(0.42, 0.46, 0.52), 0.18 + streak)
				img.set_pixel(x, y, c)
		img.resize(640, 400, Image.INTERPOLATE_CUBIC)
		img.save_png("res://assets/%s.png" % spec[0])
		vp.queue_free()
	print("mask and plates written")
	quit(0)


class Painter extends Node2D:
	var look: Dictionary

	func _draw() -> void:
		var pal := AmbientPhase.palette(AmbientPhase.DAY)
		CourtPainter.draw_court(self, pal, look, null)
		CourtPainter.draw_clouds(self, pal, look, 3.0, 1.0)
		CourtPainter.draw_tree(self, pal, look, 0.0, 0.0)
