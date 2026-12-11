class_name StudioCampaign
extends RefCounted
## One normalized view of a campaign, for validation, the overview, the preview and
## export: the workspace's records plus the game content they bring with them.
##
## Game content comes in by reference. Everything the workspace names (a page, a pin, a
## view, a character, a case) is included with what it needs in turn, exactly as the
## exported library will list it: a page brings its book, a case its visitor, evidence,
## map and what it unlocks; a resource that is not available from the start brings the
## game events and cases that deliver it. The game's demo content that nothing names is
## left out, so the campaign is not mixed with the demonstration's own story.

class Item:
	extends RefCounted
	var id: String
	## event, case, conversation, chapter
	var kind: String
	## "workspace" or "game"
	var source: String
	var record: StudioRecord
	## The condition (accepted predicate plus provisional fields), or null.
	var condition: Variant
	var effects: Dictionary = {}
	## Cases: each solution's needs: {"resources": [...], "evidence": [...], "map": "", "pin": ""}.
	var solutions: Array[Dictionary] = []
	## Chapters: exit condition (null for the last).
	var exit: Variant
	var label := ""
	var chapter := ""
	var order := 0


var workspace: StudioWorkspace
var catalog: StudioCatalog
## Ordered as the export orders them (and so as the game processes them): included game
## records first in library order, then the workspace's in authored order.
var events: Array[Item] = []
var cases: Array[Item] = []
var conversations: Array[Item] = []
var chapters: Array[Item] = []
var nodes: Dictionary[String, Item] = {}
## Game IDs (books, maps, artifacts, characters, cases, events) the export includes.
var included_game: PackedStringArray = []
## Resources available from the start (books, maps, artifacts).
var defaults: Dictionary[String, bool] = {}
## Every resource the campaign has (books incl. letters, maps, artifacts).
var resources: Dictionary[String, bool] = {}
var bible_id := ""
## Resources kept in a game desk drawer (found by opening it); treated as available from
## the start by the studio's preview, which does not simulate the desk.
var drawer_resources: Dictionary[String, bool] = {}


static func build(source_workspace: StudioWorkspace, source_catalog: StudioCatalog) -> StudioCampaign:
	var campaign := StudioCampaign.new()
	campaign.workspace = source_workspace
	campaign.catalog = source_catalog
	campaign._build()
	return campaign


func node(id: String) -> Item:
	return nodes.get(id)


func is_game(id: String) -> bool:
	return included_game.has(id)


## The resource that must be available to use a piece of evidence or place: a page's
## book (workspace letter or game book), a view's artifact, a pin's map, a Scripture
## passage's Bible. "" when nothing in the campaign holds it.
func resource_of(reference: String) -> String:
	if reference.begins_with("asv_"):
		return bible_id
	if reference.begins_with("page_"):
		var letter := workspace.page_owner(reference)
		if letter:
			return letter.id
	var item := catalog.entry(reference) if catalog else null
	if item and item.kind in ["page", "view", "pin"]:
		return item.parent
	if item and item.kind in ["book", "map", "artifact"]:
		return item.id
	if workspace.find(reference) and workspace.find(reference).kind == StudioSchema.KIND_LETTER:
		return reference
	return ""


func _build() -> void:
	_include_game_references()
	var order := 0
	# Resources.
	for record in workspace.of_kind(StudioSchema.KIND_LETTER):
		resources[record.id] = true
		if record.data.get("unlocked_by_default") == true:
			defaults[record.id] = true
	for id in included_game:
		var item := catalog.entry(id)
		if item.kind in ["book", "map", "artifact"]:
			resources[id] = true
			if item.raw.get("storage") == "desk_drawer":
				drawer_resources[id] = true
				defaults[id] = true
			elif item.raw.get("unlocked_by_default") == true:
				defaults[id] = true
			if item.kind == "book" and item.raw.get("type") == "scripture_volume":
				bible_id = id
	# Game records first (library order), as the export lists them.
	for kind: String in ["case", "event"]:
		for id in ((catalog.ids(kind) if catalog else PackedStringArray())):
			if included_game.has(id):
				var item := catalog.entry(id)
				var game_node := _node_from_raw(id, kind, item.raw)
				game_node.order = order
				order += 1
				_register(game_node)
	for record in workspace.records:
		var made: Item
		match record.kind:
			StudioSchema.KIND_EVENT, StudioSchema.KIND_CASE, StudioSchema.KIND_CONVERSATION, StudioSchema.KIND_CHAPTER:
				made = _node_from_record(record)
		if made:
			made.order = order
			order += 1
			_register(made)


func _register(made: Item) -> void:
	nodes[made.id] = made
	match made.kind:
		"event":
			events.append(made)
		"case":
			cases.append(made)
		"conversation":
			conversations.append(made)
		"chapter":
			chapters.append(made)


func _node_from_record(record: StudioRecord) -> Item:
	var made := Item.new()
	made.id = record.id
	made.kind = String(record.kind)
	made.source = "workspace"
	made.record = record
	made.label = record.display_name()
	made.chapter = record.chapter
	made.condition = record.condition()
	made.effects = record.effects()
	if record.kind == StudioSchema.KIND_CHAPTER:
		made.exit = record.data.get("exit")
	if record.kind == StudioSchema.KIND_CASE:
		made.solutions = _solutions(record.data)
	return made


func _node_from_raw(id: String, kind: String, raw: Dictionary) -> Item:
	var made := Item.new()
	made.id = id
	made.kind = kind
	made.source = "game"
	made.label = str(raw.get("title", id))
	made.condition = raw.get("availability")
	var effects: Variant = raw.get("effects") if kind == "event" else raw.get("on_success")
	made.effects = effects if effects is Dictionary else {}
	if kind == "case":
		made.solutions = _solutions(raw)
	return made


func _solutions(data: Dictionary) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var validation: Variant = data.get("validation")
	if not validation is Dictionary:
		return found
	var needs_place: bool = validation.get("type") == "evidence_and_location"
	for solution: Variant in validation.get("solutions", []):
		if not solution is Dictionary:
			continue
		var needed: PackedStringArray = []
		var evidence: PackedStringArray = []
		for reference: Variant in solution.get("required_evidence", []):
			if reference is String:
				evidence.append(reference)
				var holder := resource_of(reference)
				if not needed.has(holder):
					needed.append(holder)
		var map_id := ""
		var pin_id := ""
		var place: Variant = solution.get("location")
		if needs_place and place is Dictionary:
			map_id = str(place.get("map_id", ""))
			pin_id = str(place.get("pin_id", ""))
			if not needed.has(map_id):
				needed.append(map_id)
		found.append({"resources": needed, "evidence": evidence, "map": map_id, "pin": pin_id})
	return found


# --- Which game content comes with the workspace ---------------------------------------------

func _include_game_references() -> void:
	if catalog == null or not catalog.is_loaded():
		return
	var pending: Array[String] = []
	for record in workspace.records:
		_scan(record.data, pending)
		if not record.interlude.is_empty():
			pending.append(record.interlude)
	if workspace.include_bible and not catalog.bible_id.is_empty():
		pending.append(catalog.bible_id)
	var seen: Dictionary[String, bool] = {}
	while not pending.is_empty():
		var id: String = pending.pop_back()
		if seen.has(id):
			continue
		seen[id] = true
		var item := catalog.entry(id)
		if item == null:
			continue
		if item.kind in ["page", "pin", "view"]:
			pending.append(item.parent)
			continue
		if not (item.kind in ["book", "map", "artifact", "character", "case", "event"]):
			continue
		if not included_game.has(id):
			included_game.append(id)
		if item.kind in ["case", "event"]:
			_scan(item.raw, pending)
		if item.kind in ["book", "map", "artifact"] and item.raw.get("unlocked_by_default") != true \
				and item.raw.get("storage") != "desk_drawer":
			for deliverer in _game_deliverers(id):
				pending.append(deliverer)
	# Keep library order within each kind, for a stable export.
	var ordered: PackedStringArray = []
	for kind: String in ["book", "map", "artifact", "character", "case", "event"]:
		for id in catalog.ids(kind):
			if included_game.has(id):
				ordered.append(id)
	included_game = ordered


## Game cases and events whose effects unlock this resource.
func _game_deliverers(resource_id: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for kind: String in ["case", "event"]:
		for id in catalog.ids(kind):
			var raw := catalog.entry(id).raw
			var effects: Variant = raw.get("effects") if kind == "event" else raw.get("on_success")
			if effects is Dictionary and effects.get("unlock_items", []) is Array and (effects.get("unlock_items", []) as Array).has(resource_id):
				found.append(id)
	return found


## Every string anywhere in `value` that names a catalog entry is queued.
func _scan(value: Variant, pending: Array[String]) -> void:
	if value is String:
		if catalog.has(value):
			pending.append(value)
	elif value is Array:
		for item: Variant in value:
			_scan(item, pending)
	elif value is Dictionary:
		for key: Variant in value:
			_scan(value[key], pending)
