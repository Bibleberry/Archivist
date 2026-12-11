class_name ExamSpecimenValidator
extends RefCounted
## Checks a specimen folder against the examination asset specification
## (docs/asset_spec.md): the JSON, every image's real size, alpha and thumbnail, relief
## maps, transcription regions and provenance. Run on all specimens with
##
##   godot --headless --path . --script res://tools/validate_specimens.gd
##
## Errors make a specimen unusable or misleading; warnings are costs or gaps to know
## about (a large texture, no physical size for a scale bar).

const MIN_LONG_SIDE := 1024
const GOOD_LONG_SIDE := 1600
## Larger textures are refused by some mobile GPUs; above this, plan to tile.
const PORTABLE_LONG_SIDE := 4096
const MAX_LONG_SIDE := 8192
const MAX_THUMB_LONG_SIDE := 512
const MAX_FACES := 6
const IMAGE_EXTENSIONS := ["png", "jpg", "jpeg", "webp"]
const ID_PATTERN := "^[a-z][a-z0-9_]*$"


class Report:
	extends RefCounted
	var folder: String
	var errors: PackedStringArray = []
	var warnings: PackedStringArray = []
	## Estimated video memory of all full-size faces and relief maps, with mipmaps.
	var vram_bytes := 0
	var specimen: ExamSpecimen

	func ok() -> bool:
		return errors.is_empty()

	func summary() -> String:
		var lines := PackedStringArray()
		lines.append("%s: %s (%d error(s), %d warning(s), ~%.1f MB video memory when every face is loaded)" % [
			folder, "OK" if ok() else "FAILED", errors.size(), warnings.size(), vram_bytes / 1048576.0])
		for e in errors:
			lines.append("  error: " + e)
		for w in warnings:
			lines.append("  warning: " + w)
		return "\n".join(lines)


## Video memory of an uncompressed texture with a full mipmap chain (4 bytes a pixel
## for colour, 1 for a greyscale relief map).
static func vram_estimate(size: Vector2i, bytes_per_pixel := 4) -> int:
	return int(size.x * size.y * bytes_per_pixel * 4.0 / 3.0)


static func validate_folder(folder: String) -> Report:
	var report := Report.new()
	report.folder = folder
	var load_errors := PackedStringArray()
	var s := ExamSpecimen.load_folder(folder, load_errors)
	report.errors.append_array(load_errors)
	if s == null:
		return report
	report.specimen = s
	var regex := RegEx.create_from_string(ID_PATTERN)
	if regex.search(String(s.id)) == null:
		report.errors.append("id \"%s\" must be lower-case letters, digits and _" % s.id)
	if String(s.id) != folder.get_file():
		report.errors.append("id \"%s\" must match its folder name \"%s\"" % [s.id, folder.get_file()])
	if s.title.strip_edges().is_empty():
		report.errors.append("title is empty")
	if not s.kind in ExamSpecimen.KINDS:
		report.errors.append("kind \"%s\" must be one of %s" % [s.kind, ", ".join(ExamSpecimen.KINDS)])
	if not s.test_material:
		report.errors.append("test_material must be true: this public repository holds only test material")
	for key: String in ["made_by", "method", "rights"]:
		if str(s.provenance.get(key, "")).strip_edges().is_empty():
			report.errors.append("provenance.%s is missing" % key)
	if s.physical_size_mm.x <= 0.0 or s.physical_size_mm.y <= 0.0:
		report.warnings.append("no physical_size_mm: no scale bar can be shown")
	if s.faces.size() > MAX_FACES:
		report.errors.append("%d faces; at most %d" % [s.faces.size(), MAX_FACES])
	var seen := {}
	for f in s.faces:
		_check_face(report, s, f, regex)
		if seen.has(f.id):
			report.errors.append("face id \"%s\" is repeated" % f.id)
		seen[f.id] = true
	return report


static func _check_face(report: Report, s: ExamSpecimen, f: ExamSpecimen.Face, regex: RegEx) -> void:
	var where := "face \"%s\"" % f.id
	if regex.search(String(f.id)) == null:
		report.errors.append("%s: id must be lower-case letters, digits and _" % where)
	if f.label.strip_edges().is_empty():
		report.errors.append("%s: label is empty" % where)
	if not f.orientation_deg in [0, 90, 180, 270]:
		report.errors.append("%s: orientation_deg must be 0, 90, 180 or 270" % where)
	var image := _load_image(report, where, "image", f.image)
	if image:
		var size := image.get_size()
		var long_side := maxi(size.x, size.y)
		if f.pixel_size != size:
			report.errors.append("%s: pixel_size %s does not match the image (%s)" % [where, f.pixel_size, size])
		if long_side < MIN_LONG_SIDE:
			report.errors.append("%s: image is %d px on its long side; at least %d" % [where, long_side, MIN_LONG_SIDE])
		elif long_side < GOOD_LONG_SIDE:
			report.warnings.append("%s: image is %d px on its long side; fine detail needs about %d or more" % [where, long_side, GOOD_LONG_SIDE])
		if long_side > MAX_LONG_SIDE:
			report.errors.append("%s: image is %d px on its long side; at most %d" % [where, long_side, MAX_LONG_SIDE])
		elif long_side > PORTABLE_LONG_SIDE:
			report.warnings.append("%s: image is %d px on its long side; above %d some mobile GPUs refuse it (tile it)" % [where, long_side, PORTABLE_LONG_SIDE])
		report.vram_bytes += vram_estimate(size)
		var transparent := image.detect_alpha() != Image.ALPHA_NONE
		if f.alpha and not transparent:
			report.errors.append("%s: alpha is true but the image has no transparency" % where)
		elif not f.alpha and transparent:
			report.errors.append("%s: the image has transparency but alpha is false" % where)
		var thumb := _load_image(report, where, "thumbnail", f.thumbnail)
		if thumb:
			var tl := maxi(thumb.get_width(), thumb.get_height())
			if tl > MAX_THUMB_LONG_SIDE:
				report.errors.append("%s: thumbnail is %d px; at most %d" % [where, tl, MAX_THUMB_LONG_SIDE])
			var aspect := float(size.x) / size.y
			var thumb_aspect := float(thumb.get_width()) / thumb.get_height()
			if absf(aspect - thumb_aspect) / aspect > 0.02:
				report.errors.append("%s: thumbnail's proportions differ from the image's" % where)
		if not f.relief.is_empty():
			var relief := _load_image(report, where, "relief", f.relief)
			if relief:
				if relief.get_size() != size:
					report.errors.append("%s: relief map is %s; it must match the image (%s)" % [where, relief.get_size(), size])
				if relief.get_format() != Image.FORMAT_L8:
					report.warnings.append("%s: relief map is not greyscale; only its red channel is used" % where)
				report.vram_bytes += vram_estimate(relief.get_size(), 1 if relief.get_format() == Image.FORMAT_L8 else 4)
	for i in f.lines.size():
		var line := f.lines[i]
		var at := "%s, transcription line %d" % [where, i + 1]
		if line.text.strip_edges().is_empty():
			report.errors.append("%s: text is empty" % at)
		var r := line.region
		if r.size.x <= 0.0 or r.size.y <= 0.0 or r.position.x < -0.001 or r.position.y < -0.001 \
				or r.end.x > 1.001 or r.end.y > 1.001:
			report.errors.append("%s: region must lie within the face (normalized 0..1) and have a size" % at)
		if not line.reveal in ExamSpecimen.REVEALS:
			report.errors.append("%s: reveal must be one of %s" % [at, ", ".join(ExamSpecimen.REVEALS)])
		elif line.reveal == "raking" and f.relief.is_empty():
			report.errors.append("%s: reveal \"raking\" needs a relief map on the face" % at)


static func _load_image(report: Report, where: String, what: String, path: String) -> Image:
	if path.is_empty():
		report.errors.append("%s: %s is missing" % [where, what])
		return null
	if not path.get_extension().to_lower() in IMAGE_EXTENSIONS:
		report.errors.append("%s: %s \"%s\" must be PNG, JPEG or WebP" % [where, what, path.get_file()])
		return null
	var file_name := path.get_file()
	if file_name != file_name.to_lower() or " " in file_name:
		report.errors.append("%s: file name \"%s\" must be lower case without spaces" % [where, file_name])
	if not FileAccess.file_exists(path):
		report.errors.append("%s: %s \"%s\" does not exist" % [where, what, path])
		return null
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	if image == null or image.is_empty():
		report.errors.append("%s: %s \"%s\" cannot be read" % [where, what, path])
		return null
	return image
