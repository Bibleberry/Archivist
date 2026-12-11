class_name FeatureSheet
extends OfficeSheet
## A close look at one feature of a place (Build 016): the fixed reference or object
## examined, or what the person there says. If something can be learned here, "Write
## this down" records the discovery (once); afterwards the sheet says where the notes
## went. Looking collects nothing by itself, as in the office.

signal discovery_requested(feature_id: StringName)
## Build 029: the person here can be spoken with (their encounter).
signal conversation_requested(feature_id: StringName)

var _feature_id: StringName
var _write_button: Button
var _speak_button: Button


func show_feature(session: GameSession, item: LocationData.Feature, back_label: String) -> void:
	_feature_id = item.id
	var subtitle := item.person_name if item.is_person() else "Look closely."
	_present(item.label, subtitle)
	close_button().text = back_label
	for passage in item.passages:
		if not String(passage["heading"]).is_empty():
			_label(body, passage["heading"], 23)
		var text := _label(body, passage["body"], 20)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_write_button = null
	_speak_button = null
	if item.encounter != &"" and session.feature_encounter(item.id) != null:
		body.add_child(HSeparator.new())
		if session.is_conversation_over(item.id):
			_label(body, "You have spoken with them.", 19, MUTED_INK).name = "Spoken"
		else:
			_speak_button = _button(body, "Speak with them", "Speak with %s" % (item.person_name if not item.person_name.is_empty() else item.label), 260.0)
			_speak_button.name = "Speak"
			_speak_button.pressed.connect(conversation_requested.emit.bind(item.id))
	if item.discovery:
		body.add_child(HSeparator.new())
		if session.has_discovered(item.discovery.id):
			var done := _label(body, "In your notes: %s. %s" % [item.discovery.title, item.discovery.note], 19, MUTED_INK)
			done.name = "Discovered"
			done.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		else:
			_write_button = _button(body, "Write this down", "Write down: %s" % item.discovery.title, 260.0)
			_write_button.name = "WriteDown"
			_write_button.pressed.connect(discovery_requested.emit.bind(item.id))
	_focus_default(_speak_button if _speak_button != null else _write_button)


func feature_id() -> StringName:
	return _feature_id if is_open() else &""


func speak_button() -> Button:
	return _speak_button if is_open() else null


func write_button() -> Button:
	return _write_button if is_open() else null
