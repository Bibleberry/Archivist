class_name ExamSpecimen
extends RefCounted
## One test object for the examination studio, read from a specimen folder:
## `<folder>/specimen.json` plus the image files it names (see docs/asset_spec.md).
## This is lab data, not the game's ArtifactData: it carries only what examination
## needs (faces, their images, relief maps, addressable transcription, provenance).

const FORMAT := "archivist.examination_specimen"
const VERSION := 1
const KINDS := ["coin", "fragment", "photograph", "document", "map", "object"]
## When a transcription line is offered as text: always; once the writing has been
## looked at closely enough to read; or once it has been seen under raking light.
const REVEALS := ["always", "close", "raking"]


class Line:
	extends RefCounted
	var text: String
	## Normalized [x, y, w, h] of where the writing is on the face.
	var region: Rect2
	var note: String
	var reveal: String = "always"


class Face:
	extends RefCounted
	var id: StringName
	var label: String
	## res:// paths.
	var image: String
	var thumbnail: String
	var relief: String
	var pixel_size: Vector2i
	var alpha: bool
	## Clockwise degrees to turn the image so it stands upright (0, 90, 180, 270).
	var orientation_deg: int
	var lines: Array[Line] = []


var folder: String
var id: StringName
var title: String
var kind: String
var test_material: bool
var description: String
var physical_size_mm: Vector2
var provenance: Dictionary
var faces: Array[Face] = []


func face(face_id: StringName) -> Face:
	for f in faces:
		if f.id == face_id:
			return f
	return null


## Millimetres per image pixel along the long side, or 0 when unknown.
func mm_per_pixel(f: Face) -> float:
	if physical_size_mm == Vector2.ZERO or f.pixel_size == Vector2i.ZERO:
		return 0.0
	return maxf(physical_size_mm.x, physical_size_mm.y) / float(maxi(f.pixel_size.x, f.pixel_size.y))


## Reads `<folder>/specimen.json`. Returns null (and appends to `errors`) when the
## file cannot be read or lacks what examination needs; ExamSpecimenValidator checks
## everything else.
static func load_folder(path: String, errors: PackedStringArray = PackedStringArray()) -> ExamSpecimen:
	var json_path := path.path_join("specimen.json")
	if not FileAccess.file_exists(json_path):
		errors.append("%s: no specimen.json" % path)
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if not parsed is Dictionary:
		errors.append("%s: specimen.json is not a JSON object" % path)
		return null
	return from_dictionary(parsed, path, errors)


static func from_dictionary(data: Dictionary, path: String, errors: PackedStringArray) -> ExamSpecimen:
	var s := ExamSpecimen.new()
	s.folder = path
	if data.get("format") != FORMAT:
		errors.append("%s: format must be \"%s\"" % [path, FORMAT])
	if int(data.get("version", 0)) != VERSION:
		errors.append("%s: version must be %d" % [path, VERSION])
	s.id = StringName(str(data.get("id", "")))
	s.title = str(data.get("title", ""))
	s.kind = str(data.get("kind", ""))
	s.test_material = data.get("test_material", false) == true
	s.description = str(data.get("description", ""))
	var mm: Variant = data.get("physical_size_mm", [])
	if mm is Array and (mm as Array).size() == 2:
		s.physical_size_mm = Vector2(float(mm[0]), float(mm[1]))
	var prov: Variant = data.get("provenance", {})
	s.provenance = prov if prov is Dictionary else {}
	var raw_faces: Variant = data.get("faces", [])
	if not raw_faces is Array or (raw_faces as Array).is_empty():
		errors.append("%s: faces must be a non-empty array" % path)
		return null
	for raw: Variant in raw_faces:
		if not raw is Dictionary:
			errors.append("%s: each face must be an object" % path)
			return null
		var d: Dictionary = raw
		var f := Face.new()
		f.id = StringName(str(d.get("id", "")))
		f.label = str(d.get("label", ""))
		f.image = _resolve(path, d.get("image", ""))
		f.thumbnail = _resolve(path, d.get("thumbnail", ""))
		f.relief = _resolve(path, d.get("relief", ""))
		var px: Variant = d.get("pixel_size", [])
		if px is Array and (px as Array).size() == 2:
			f.pixel_size = Vector2i(int(px[0]), int(px[1]))
		f.alpha = d.get("alpha", false) == true
		f.orientation_deg = int(d.get("orientation_deg", 0))
		var raw_lines: Variant = d.get("transcription", [])
		if raw_lines is Array:
			for rl: Variant in raw_lines:
				if not rl is Dictionary:
					continue
				var line := Line.new()
				line.text = str(rl.get("text", ""))
				line.note = str(rl.get("note", ""))
				line.reveal = str(rl.get("reveal", "always"))
				var r: Variant = rl.get("region", [])
				if r is Array and (r as Array).size() == 4:
					line.region = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
				f.lines.append(line)
		s.faces.append(f)
	return s


static func _resolve(folder_path: String, file: Variant) -> String:
	var name := str(file) if file != null else ""
	if name.is_empty():
		return ""
	if name.begins_with("res://") or name.begins_with("user://"):
		return name
	return folder_path.path_join(name)


## Every specimen folder directly under `root` (each holding a specimen.json), in
## name order.
static func load_all(root: String, errors: PackedStringArray = PackedStringArray()) -> Array[ExamSpecimen]:
	var out: Array[ExamSpecimen] = []
	var dir := DirAccess.open(root)
	if dir == null:
		errors.append("%s: cannot open" % root)
		return out
	var names := Array(dir.get_directories())
	names.sort()
	for name: String in names:
		var path := root.path_join(name)
		if not FileAccess.file_exists(path.path_join("specimen.json")):
			continue
		var s := load_folder(path, errors)
		if s:
			out.append(s)
	return out
