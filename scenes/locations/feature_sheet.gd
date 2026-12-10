class_name FeatureSheet
extends OfficeSheet
## A close look at one feature of a place (Build 016): the fixed reference or object
## examined, or what the person there says. If something can be learned here, "Write
## this down" records the discovery (once); afterwards the sheet says where the notes
## went. Looking collects nothing by itself, as in the office.

signal discovery_requested(feature_id: StringName)

var _feature_id: StringName
var _write_button: Button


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
	_focus_default(_write_button)


func feature_id() -> StringName:
	return _feature_id if is_open() else &""


func write_button() -> Button:
	return _write_button if is_open() else null
