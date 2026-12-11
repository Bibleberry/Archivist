extends SceneTree
## Renders the placeholder artwork for inspectable objects and illustrated pages from
## its SVG sources into the PNG files the game loads. Run from the repository root:
##
##   godot --headless --path . --script res://tools/render_artwork.gd
##   godot --headless --path . --import      # then (re)import the PNGs
##
## The SVG sources (assets/artifacts/source/, assets/illustrations/source/,
## assets/interludes/source/) are the
## originals: edit them (Inkscape or a text editor), then run this. The source folders
## hold a .gdignore so Godot never imports or exports the SVGs themselves. The game
## needs only the committed PNGs, so a fresh clone does not run this tool.
##
## Why rendered PNGs rather than imported SVGs: an object is inspected close up, so its
## artwork must keep real detail when enlarged. Each view is rendered once at a high
## resolution (about 2400 to 3000 pixels on its long side) and imported with mipmaps;
## the inspection view limits zoom to what that resolution supports. A separate small
## thumbnail is rendered for the desk, the cabinet and the findings, so the large
## image is loaded only while the object is being inspected.
##
## Photographs get a fixed, seeded film grain, so the output is the same every run,
## and are written as JPEG (quality 88): grain does not compress as PNG. Everything
## else is PNG. Thumbnails take the format of their image.

const JOBS: Array[Dictionary] = [
	{"source": "res://assets/artifacts/source/wooden_token_front.svg", "out": "res://assets/artifacts/wooden_token_front.png", "scale": 2.0, "thumb": 320},
	{"source": "res://assets/artifacts/source/wooden_token_back.svg", "out": "res://assets/artifacts/wooden_token_back.png", "scale": 2.0, "thumb": 320},
	{"source": "res://assets/artifacts/source/mounted_photograph_front.svg", "out": "res://assets/artifacts/mounted_photograph_front.jpg", "scale": 2.0, "thumb": 360, "grain": 0.03, "seed": 1902},
	{"source": "res://assets/artifacts/source/mounted_photograph_back.svg", "out": "res://assets/artifacts/mounted_photograph_back.png", "scale": 1.6, "thumb": 360},
	{"source": "res://assets/artifacts/source/pen_wiper_front.svg", "out": "res://assets/artifacts/pen_wiper_front.png", "scale": 2.0, "thumb": 320},
	{"source": "res://assets/artifacts/source/pen_wiper_back.svg", "out": "res://assets/artifacts/pen_wiper_back.png", "scale": 2.0, "thumb": 320},
	{"source": "res://assets/illustrations/source/marks_carriers.svg", "out": "res://assets/illustrations/marks_carriers.png", "scale": 1.5},
	{"source": "res://assets/illustrations/source/marks_ferry.svg", "out": "res://assets/illustrations/marks_ferry.png", "scale": 1.5},
	{"source": "res://assets/illustrations/source/marks_mill.svg", "out": "res://assets/illustrations/marks_mill.png", "scale": 1.5},
	{"source": "res://assets/illustrations/source/marks_market.svg", "out": "res://assets/illustrations/marks_market.png", "scale": 1.5},
	{"source": "res://assets/interludes/source/road_at_dusk.svg", "out": "res://assets/interludes/road_at_dusk.png", "scale": 1.0},
	{"source": "res://assets/interludes/source/lamp_window.svg", "out": "res://assets/interludes/lamp_window.png", "scale": 1.0},
	{"source": "res://assets/interludes/source/harbour_morning.svg", "out": "res://assets/interludes/harbour_morning.png", "scale": 1.0},
	{"source": "res://assets/interludes/source/door_in_the_dark.svg", "out": "res://assets/interludes/door_in_the_dark.png", "scale": 1.0},
	{"source": "res://assets/interludes/source/sealed_letter.svg", "out": "res://assets/interludes/sealed_letter.png", "scale": 1.0},
	{"source": "res://assets/interludes/source/storm_over_hills.svg", "out": "res://assets/interludes/storm_over_hills.png", "scale": 1.0},
]


func _initialize() -> void:
	var failures := 0
	for job in JOBS:
		if not _render(job):
			failures += 1
	quit(1 if failures > 0 else 0)


func _render(job: Dictionary) -> bool:
	var source: String = job.source
	var svg := FileAccess.get_file_as_string(source)
	if svg.is_empty():
		printerr("cannot read %s" % source)
		return false
	var image := Image.new()
	var error := image.load_svg_from_string(svg, job.scale)
	if error != OK:
		printerr("cannot render %s: %s" % [source, error_string(error)])
		return false
	image.convert(Image.FORMAT_RGB8)
	if job.get("grain", 0.0) > 0.0:
		_add_grain(image, job.grain, job.get("seed", 1))
	if not _save(image, job.out):
		return false
	print("%s -> %s (%dx%d)" % [source, job.out, image.get_width(), image.get_height()])
	if job.has("thumb"):
		var thumb := image.duplicate() as Image
		var long_side: int = job.thumb
		var factor := float(long_side) / maxf(image.get_width(), image.get_height())
		thumb.resize(maxi(1, roundi(image.get_width() * factor)), maxi(1, roundi(image.get_height() * factor)), Image.INTERPOLATE_LANCZOS)
		var out: String = job.out
		var thumb_path := out.get_basename() + "_thumb." + out.get_extension()
		if not _save(thumb, thumb_path):
			return false
		print("  thumbnail %s (%dx%d)" % [thumb_path, thumb.get_width(), thumb.get_height()])
	return true


## Monochrome noise, the same for every run with the same seed.
func _add_grain(image: Image, amount: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var data := image.get_data()
	for i in range(0, data.size(), 3):
		var delta := int(rng.randfn(0.0, amount) * 255.0)
		for c in 3:
			data[i + c] = clampi(data[i + c] + delta, 0, 255)
	image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGB8, data)


func _save(image: Image, path: String) -> bool:
	var target := ProjectSettings.globalize_path(path)
	var error := image.save_jpg(target, 0.88) if path.ends_with(".jpg") else image.save_png(target)
	if error != OK:
		printerr("cannot write %s: %s" % [path, error_string(error)])
		return false
	return true
