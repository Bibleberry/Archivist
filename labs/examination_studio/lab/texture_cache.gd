class_name ExamTextureCache
extends Node
## Loads full-size examination textures in the background and keeps recently used ones
## within a video-memory budget. A face is shown at once from its small thumbnail
## (stretched to the image's real size) and swapped for the full texture when it has
## loaded, so opening never blocks on a 20–40 MB upload.
##
## Textures in use (pinned by a pane) are never dropped; others are dropped, least
## recently used first, once the total passes the budget. Dropping only releases this
## cache's reference: Godot frees the texture when nothing else holds it.

signal loaded(path: String)

const DEFAULT_BUDGET_MB := 192

var budget_bytes := DEFAULT_BUDGET_MB * 1048576
## path -> Texture2D
var _textures: Dictionary[String, Texture2D] = {}
## path -> estimated bytes
var _bytes: Dictionary[String, int] = {}
## Least recently used first.
var _order: PackedStringArray = []
## Pin owner -> paths it uses.
var _pins: Dictionary[StringName, PackedStringArray] = {}
var _pending: Dictionary[String, int] = {}
## path -> milliseconds from request to ready, for the diagnostics.
var load_ms: Dictionary[String, float] = {}
var loads := 0
var evictions := 0


func _process(_delta: float) -> void:
	if _pending.is_empty():
		return
	for path: String in _pending.keys():
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var texture := ResourceLoader.load_threaded_get(path) as Texture2D
			_store(path, texture, (Time.get_ticks_usec() - _pending[path]) / 1000.0)
			_pending.erase(path)
			loaded.emit(path)
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_warning("cannot load %s" % path)
			_pending.erase(path)


## The texture if it is ready; otherwise starts loading it in the background (emitting
## `loaded` when done) and returns null.
func request(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _textures.has(path):
		_touch(path)
		return _textures[path]
	if not _pending.has(path):
		if ResourceLoader.load_threaded_request(path, "Texture2D", false, ResourceLoader.CACHE_MODE_REUSE) == OK:
			_pending[path] = Time.get_ticks_usec()
	return null


## Loads at once (thumbnails, tests, headless use).
func load_now(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _textures.has(path):
		_touch(path)
		return _textures[path]
	if _pending.has(path):
		var texture := ResourceLoader.load_threaded_get(path) as Texture2D
		_store(path, texture, (Time.get_ticks_usec() - _pending[path]) / 1000.0)
		_pending.erase(path)
		return texture
	var start := Time.get_ticks_usec()
	var t := ResourceLoader.load(path, "Texture2D") as Texture2D
	if t:
		_store(path, t, (Time.get_ticks_usec() - start) / 1000.0)
	return t


func is_pending(path: String) -> bool:
	return _pending.has(path)


## Declares the textures `owner_key` shows now; anything it pinned before is released.
func pin(owner_key: StringName, paths: PackedStringArray) -> void:
	_pins[owner_key] = paths
	_trim()


func unpin(owner_key: StringName) -> void:
	_pins.erase(owner_key)
	_trim()


func is_pinned(path: String) -> bool:
	for paths: PackedStringArray in _pins.values():
		if path in paths:
			return true
	return false


func has_texture(path: String) -> bool:
	return _textures.has(path)


func total_bytes() -> int:
	var total := 0
	for b: int in _bytes.values():
		total += b
	return total


func entry_count() -> int:
	return _textures.size()


func set_budget_mb(mb: int) -> void:
	budget_bytes = maxi(mb, 1) * 1048576
	_trim()


static func estimate_bytes(texture: Texture2D, path: String) -> int:
	if texture == null:
		return 0
	var per_pixel := 1 if path.get_basename().ends_with("_relief") else 4
	return int(texture.get_width() * texture.get_height() * per_pixel * 4.0 / 3.0)


func _store(path: String, texture: Texture2D, ms: float) -> void:
	if texture == null:
		return
	_textures[path] = texture
	_bytes[path] = estimate_bytes(texture, path)
	load_ms[path] = ms
	loads += 1
	_touch(path)
	_trim()


func _touch(path: String) -> void:
	var i := _order.find(path)
	if i >= 0:
		_order.remove_at(i)
	_order.append(path)


func _trim() -> void:
	var total := total_bytes()
	var i := 0
	# The texture just used is never the one dropped.
	while total > budget_bytes and i < _order.size() - 1:
		var path := _order[i]
		if is_pinned(path):
			i += 1
			continue
		total -= _bytes.get(path, 0)
		_textures.erase(path)
		_bytes.erase(path)
		_order.remove_at(i)
		evictions += 1
