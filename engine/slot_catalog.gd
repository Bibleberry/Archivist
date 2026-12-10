class_name SlotCatalog
extends RefCounted
## The title screen's view of the local save slots (Build 017). Menu bookkeeping only:
## it knows which slot files exist, what state they are in, and a little menu metadata
## (a player-chosen label per slot, the slot played last). It never writes, migrates or
## repairs a save: reading a slot goes through SaveStore.load_slot() (read-only), and
## replacing one through SaveStore.reset() (moves the old files aside, never deletes).
## Playing a slot is the office's job, with its ordinary Autosaver and recovery policy.
##
## Slot policy (provisional): SLOT_COUNT fixed slots, numbered from 1. Slot N is the file
## `save_slot_N.json` in the save folder, so slot 1 is the ordinary slot every earlier
## build used (HistorianOffice.DEFAULT_SAVE_PATH) and is recognized as it is. A slot's
## path comes only from its number; a label is display text and never touches a path.
##
## The menu metadata lives in `slots.json` beside the slots, a separate file the game's
## save format knows nothing about. It is written only when the player starts, opens or
## renames a slot, never by looking at the menu. A missing or damaged `slots.json` is
## ignored (labels fall back to "Slot N"); it is replaced, not repaired, at the next
## write.

const SLOT_COUNT := 3
const CATALOG_FILE := "slots.json"
const CATALOG_FORMAT := 1
const LABEL_MAX_LENGTH := 32
## A slot file larger than this is reported as damaged without being read: no save the
## game writes comes near it, and the menu must stay responsive.
const MAX_SAVE_BYTES := 16 * 1024 * 1024

enum State {
	EMPTY,        ## no save file (a new game here creates none until its first action)
	READY,        ## a readable save
	RECOVERABLE,  ## the save cannot be read, but its backup can (the office restores it)
	DAMAGED,      ## neither the save nor its backup can be read
	NEWER,        ## written by a newer version of the game; left untouched
	OTHER_CONTENT,## belongs to different archive content; left untouched
}


class SlotInfo:
	extends RefCounted
	var slot := 0
	var path := ""
	var state: State = State.EMPTY
	## The player's label, or "" for none (display_name() supplies "Slot N").
	var label := ""
	## From the readable save (READY or RECOVERABLE), else 0 / &"".
	var day := 0
	var phase: StringName = &""
	## Unix time the file that would be played was last written (0 when unknown).
	var saved_unix := 0
	var problems: PackedStringArray = []

	func display_name() -> String:
		return label if not label.is_empty() else "Slot %d" % slot

	func is_empty() -> bool:
		return state == State.EMPTY

	## A slot the game can resume as it is (possibly from its backup).
	func is_playable() -> bool:
		return state == State.READY or state == State.RECOVERABLE


## The folder holding the slots, ending in "/" (normally "user://").
var root: String
## Problems reading slots.json, for diagnostics (never shown as a save problem).
var catalog_problem := ""
## Test-only: passed to the SaveStore that replaces a slot (see SaveStore.fail_step).
var fail_step: StringName = &""
var _validate: Callable
var _labels: Dictionary[int, String] = {}
var _last_played := 0


## `validate` is SaveCodec.decode bound to the loaded content, as for SaveStore.
func _init(folder: String, validate: Callable) -> void:
	root = folder if folder.ends_with("/") else folder + "/"
	_validate = validate
	_load_catalog()


static func is_valid_slot(slot: int) -> bool:
	return slot >= 1 and slot <= SLOT_COUNT


## The save path of a slot, or "" for a number that is not a slot.
func path_for(slot: int) -> String:
	return root + "save_slot_%d.json" % slot if is_valid_slot(slot) else ""


func label_for(slot: int) -> String:
	return _labels.get(slot, "")


func last_played() -> int:
	return _last_played


## Reads one slot without changing anything on disk.
func describe(slot: int) -> SlotInfo:
	var info := SlotInfo.new()
	info.slot = slot
	info.path = path_for(slot)
	info.label = label_for(slot)
	if info.path.is_empty():
		info.state = State.DAMAGED
		info.problems.append("There is no slot %d." % slot)
		return info
	var store := SaveStore.new(info.path, _validate)
	for path in [store.primary_path, store.backup_path]:
		if FileAccess.file_exists(path) and _file_size(path) > MAX_SAVE_BYTES:
			info.state = State.DAMAGED
			info.problems.append("%s is too large to be a save." % path.get_file())
			return info
	var loaded := store.load_slot()
	info.problems = loaded.problems
	match loaded.status:
		SaveStore.LoadStatus.FRESH:
			info.state = State.EMPTY
		SaveStore.LoadStatus.LOADED, SaveStore.LoadStatus.RECOVERED:
			var recovered := loaded.status == SaveStore.LoadStatus.RECOVERED
			info.state = State.RECOVERABLE if recovered else State.READY
			info.day = loaded.decoded.progress.day
			info.phase = loaded.decoded.progress.phase
			info.saved_unix = FileAccess.get_modified_time(store.backup_path if recovered else store.primary_path)
		SaveStore.LoadStatus.BLOCKED:
			info.state = State.NEWER if loaded.blocked_status == SaveCodec.Status.NEWER_VERSION else State.OTHER_CONTENT
			info.saved_unix = FileAccess.get_modified_time(store.primary_path) if FileAccess.file_exists(store.primary_path) else 0
		_:
			info.state = State.DAMAGED
			info.saved_unix = FileAccess.get_modified_time(store.primary_path) if FileAccess.file_exists(store.primary_path) else 0
	return info


func describe_all() -> Array[SlotInfo]:
	var infos: Array[SlotInfo] = []
	for slot in range(1, SLOT_COUNT + 1):
		infos.append(describe(slot))
	return infos


## The slot Continue resumes: the one played last if it can be resumed, otherwise the
## most recently saved resumable slot. 0 when there is none.
static func continue_slot(infos: Array[SlotInfo], last: int) -> int:
	var best: SlotInfo = null
	for info in infos:
		if not info.is_playable():
			continue
		if info.slot == last:
			return info.slot
		if best == null or info.saved_unix > best.saved_unix:
			best = info
	return best.slot if best else 0


## The lowest-numbered empty slot, or 0 when every slot holds something.
static func first_empty(infos: Array[SlotInfo]) -> int:
	for info in infos:
		if info.is_empty():
			return info.slot
	return 0


## A label made safe for display: control characters removed, whitespace collapsed,
## at most LABEL_MAX_LENGTH characters. "" means "no label".
static func sanitize_label(text: String) -> String:
	var cleaned := ""
	for i in text.length():
		var code := text.unicode_at(i)
		cleaned += " " if code < 32 or code == 127 or (code >= 0x80 and code < 0xA0) or code == 0x2028 or code == 0x2029 else text[i]
	var words := cleaned.split(" ", false)
	return " ".join(words).substr(0, LABEL_MAX_LENGTH).strip_edges()


## Sets (or with "" clears) a slot's label. Writes slots.json only.
func set_label(slot: int, text: String) -> Error:
	if not is_valid_slot(slot):
		return ERR_INVALID_PARAMETER
	var label := sanitize_label(text)
	if label.is_empty():
		_labels.erase(slot)
	else:
		_labels[slot] = label
	return _write_catalog()


## Records the slot as the one played last (what Continue resumes). Writes slots.json only.
func mark_played(slot: int) -> Error:
	if not is_valid_slot(slot):
		return ERR_INVALID_PARAMETER
	_last_played = slot
	return _write_catalog()


## Moves a slot's files aside (SaveStore.reset: nothing deleted, all or nothing) so a
## new game can begin there. The label is cleared only if the reset succeeded.
func clear_for_new_game(slot: int) -> SaveStore.ResetResult:
	if not is_valid_slot(slot):
		var refused := SaveStore.ResetResult.new()
		refused.problems.append("There is no slot %d." % slot)
		return refused
	var store := SaveStore.new(path_for(slot), _validate)
	store.fail_step = fail_step
	var result := store.reset()
	if result.ok and _labels.has(slot):
		_labels.erase(slot)
		_write_catalog()
	return result


func _catalog_path() -> String:
	return root + CATALOG_FILE


func _load_catalog() -> void:
	var path := _catalog_path()
	if not FileAccess.file_exists(path):
		return
	if _file_size(path) > 64 * 1024:
		catalog_problem = "slots.json is too large; ignored."
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary) or int(data.get("format", 0)) != CATALOG_FORMAT:
		catalog_problem = "slots.json could not be read; labels were ignored."
		return
	var labels: Variant = data.get("labels", {})
	if labels is Dictionary:
		for key: Variant in labels:
			var slot := int(str(key)) if str(key).is_valid_int() else 0
			var value: Variant = labels[key]
			if is_valid_slot(slot) and value is String and not sanitize_label(value).is_empty():
				_labels[slot] = sanitize_label(value)
	var last: Variant = data.get("last_played", 0)
	if (last is int or last is float) and is_valid_slot(int(last)):
		_last_played = int(last)


func _write_catalog() -> Error:
	var labels := {}
	for slot: int in _labels:
		labels[str(slot)] = _labels[slot]
	var text := JSON.stringify({"format": CATALOG_FORMAT, "labels": labels, "last_played": _last_played}, "  ", true)
	var error := DirAccess.make_dir_recursive_absolute(root)
	if error != OK:
		return error
	var temp := root + "slots.tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.close()
	if FileAccess.get_file_as_string(temp) != text:
		DirAccess.remove_absolute(temp)
		return ERR_FILE_CORRUPT
	error = DirAccess.rename_absolute(temp, _catalog_path())
	if error != OK:
		DirAccess.remove_absolute(temp)
	return error


static func _file_size(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_length() if file else 0
