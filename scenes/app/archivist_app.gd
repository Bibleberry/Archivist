class_name ArchivistApp
extends Node
## The game's entry point (Build 017): the title screen, then the office on the chosen
## save slot, and back. It owns the application lifecycle only; the office is the
## same scene a direct launch or a test opens, unchanged unless the title enables its
## way back (HistorianOffice.title_return_enabled).
##
## Developer launches bypass the title and open the office exactly as before, reading
## the command line themselves: --save=, --no-save, --library=, --book=, --artifact=
## (and so prepared playtest saves). Options that only adjust play (--fast-arrivals,
## --arrival-seconds=, --reduced-motion) keep the title. Running the office scene
## directly never shows the title.
##
## --slot-folder=user://some/folder/ keeps the title's slots (and its slots.json) in
## that folder instead of the save folder itself, for trying the menu without touching
## real saves. It must be a user:// path; anything else is ignored with a warning.

const OFFICE_SCENE := "res://scenes/office/historian_office.tscn"
## Build 029: the content the title's slots play: the integrated campaign (office,
## town, telephone, letters, conversations, interludes, chapters). It continues the
## classic demonstration library (`succeeds`), so slots saved with it open here.
## Developer launches (--library= and the rest) and the office scene run directly
## still default to HistorianOffice.DEFAULT_LIBRARY_PATH.
static var game_library_path := "res://content/campaign/library.json"
const BYPASS_OPTIONS: PackedStringArray = ["--save=", "--no-save", "--library=", "--book=", "--artifact="]

## Where the slots and the menu's slots.json live. Tests point this at an isolated folder.
static var slot_folder := "user://"

var library: LibraryLoader.Result
var catalog: SlotCatalog
var title: TitleScreen
var office: HistorianOffice
## The slot being played (0 for a bypass launch).
var current_slot := 0
var reduced_motion := false
## Command-line arguments to decide from; defaults to the real ones (tests override).
var arguments: PackedStringArray = OS.get_cmdline_user_args()


static func bypasses_title(args: PackedStringArray) -> bool:
	for argument in args:
		for option in BYPASS_OPTIONS:
			if argument == option or (option.ends_with("=") and argument.begins_with(option)):
				return true
	return false


## A user:// folder without parent references ("..").
static func is_safe_folder(folder: String) -> bool:
	return folder.begins_with("user://") and not folder.trim_prefix("user://").split("/").has("..") \
		and not folder.contains("\\")


func _ready() -> void:
	reduced_motion = arguments.has("--reduced-motion")
	for argument in arguments:
		if argument.begins_with("--slot-folder="):
			var folder := argument.trim_prefix("--slot-folder=")
			if is_safe_folder(folder):
				slot_folder = folder if folder.ends_with("/") else folder + "/"
			else:
				push_warning("Ignoring --slot-folder=%s: it must be a user:// folder." % folder)
	if bypasses_title(arguments):
		_open_office(0)
		return
	library = LibraryLoader.load_file(game_library_path)
	show_title()


func show_title() -> void:
	if title:
		return
	catalog = SlotCatalog.new(slot_folder, SaveCodec.decode.bind(library))
	title = TitleScreen.new()
	title.name = "TitleScreen"
	title.catalog = catalog
	title.reduced_motion = reduced_motion
	title.quit_available = not (OS.has_feature("web") or OS.has_feature("mobile"))
	if not library.is_ok():
		title.notice = "Some archive content could not be loaded; the office will explain when a game is opened."
	add_child(title)
	title.slot_chosen.connect(_on_slot_chosen)
	title.quit_requested.connect(func() -> void: get_tree().quit())


func _on_slot_chosen(slot: int) -> void:
	if office != null:
		return
	if title:
		remove_child(title)
		title.queue_free()
		title = null
	_open_office(slot)


func _open_office(slot: int) -> void:
	current_slot = slot
	office = load(OFFICE_SCENE).instantiate()
	if slot != 0:
		office.save_path = catalog.path_for(slot)
		office.library_path = game_library_path
		office.title_return_enabled = true
		office.preloaded_library = library
		office.title_requested.connect(_on_title_requested, CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	add_child(office)


func _on_title_requested() -> void:
	if office == null:
		return
	remove_child(office)
	office.queue_free()
	office = null
	current_slot = 0
	show_title()
