class_name CabinetView
extends OfficeSheet
## The specimen cabinet close-up: the photographs, illustrations and objects kept in
## it, in the cabinet's order, each with a small picture, and each either here or lying
## on the desk. One that arrived later and has not been looked at yet is marked "New"
## wherever it is.
##
## "Look closely" inspects it here (stopping comes back to the cabinet); "Take to desk"
## lays it on the desk and the player stays here (Build 012), so several can be taken in
## turn. One lying on the desk keeps its row, which says so instead of offering anything
## (nothing here leads to the desk).

signal inspect_requested(artifact_id: StringName)
signal take_requested(artifact_id: StringName)

const THUMB_SIZE := Vector2(120, 96)

var _look_buttons: Dictionary[StringName, Button] = {}


func _sheet_style() -> StyleBox:
	var cabinet := StyleBoxFlat.new()
	cabinet.bg_color = Color(0.9, 0.88, 0.8)
	cabinet.set_border_width_all(8)
	cabinet.border_color = Color(0.3, 0.2, 0.12)
	cabinet.set_corner_radius_all(4)
	cabinet.set_content_margin_all(22)
	cabinet.shadow_color = Color(0, 0, 0, 0.45)
	cabinet.shadow_size = 12
	return cabinet


func show_cabinet(session: GameSession) -> void:
	_present("Specimen cabinet", "Photographs and objects are kept here. Look at one closely, or take it to the desk.")
	_look_buttons.clear()
	var ids := session.content.artifacts_in_storage(ArtifactData.STORAGE_CABINET).filter(
		func(artifact_id: StringName) -> bool: return session.is_available(artifact_id))
	if ids.is_empty():
		_label(body, "The cabinet is empty. Things sent to the office are put here.", 22, MUTED_INK)
	elif session.stored_resources(ArtifactData.STORAGE_CABINET).is_empty():
		_label(body, "Everything kept here is on your desk just now.", 22, MUTED_INK)
	var first: Control = null
	for artifact_id: StringName in ids:
		var artifact := session.content.artifact(artifact_id)
		var row := _item_row(session, artifact)
		_shown_order.append(artifact_id)
		if session.is_on_desk(artifact_id):
			_on_desk_note(row, 410.0)
			continue
		var look := _button(row, "Look closely", "Look closely at %s" % artifact.title, 200.0)
		look.name = "Look_%s" % artifact_id
		look.pressed.connect(inspect_requested.emit.bind(artifact_id))
		_look_buttons[artifact_id] = look
		var take := _button(row, "Take to desk", "Take %s to the desk" % artifact.title, 200.0)
		take.name = "Take_%s" % artifact_id
		take.pressed.connect(take_requested.emit.bind(artifact_id))
		_take_buttons[artifact_id] = take
		if first == null:
			first = look
	_focus_default(first)


func look_button(artifact_id: StringName) -> Button:
	return _look_buttons.get(artifact_id) if is_open() else null


## A row with the artifact's small picture, its title and whether it is new.
func _item_row(session: GameSession, artifact: ArtifactData) -> HBoxContainer:
	var row := _row()
	var frame := PanelContainer.new()
	var felt := StyleBoxFlat.new()
	felt.bg_color = Color(0.2, 0.26, 0.22)
	felt.set_content_margin_all(4)
	felt.set_corner_radius_all(3)
	frame.add_theme_stylebox_override("panel", felt)
	frame.custom_minimum_size = THUMB_SIZE
	row.add_child(frame)
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var cover := artifact.cover_image()
	picture.texture = load(cover) as Texture2D if not cover.is_empty() else null
	frame.add_child(picture)
	var new := session.is_unread(artifact.id)
	var title := _label(row, ("New: %s" % artifact.title) if new else artifact.title, 22)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return row
