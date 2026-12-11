class_name ArchiveView
extends OfficeSheet
## Build 029: the filing cabinet of completed inquiries, in the office. One folder per
## resolved inquiry, numbered in the order resolved; a folder shows the question, the
## response and the evidence that was presented and accepted, from the snapshot taken
## when the inquiry was resolved (CaseArchive). Nothing here changes the game: a
## reference whose item is in the office can be opened from the notebook as before.
## Days are shown as weekdays (#81).

signal folder_requested(case_id: StringName)
signal back_requested

var _folders: Dictionary[StringName, Button] = {}
var showing: StringName = &""


func show_archive(session: GameSession) -> void:
	showing = &""
	_present("Filing cabinet", "Completed inquiries, filed when they were resolved.")
	close_button().text = "Close the cabinet"
	_folders.clear()
	var dossiers := session.archive_dossiers()
	if dossiers.is_empty():
		_label(body, "No inquiry has been completed yet. Each one is filed here when it is resolved.", 21, MUTED_INK)
	var first: Control = null
	for dossier in dossiers:
		var folder := _button(body, "No. %d  %s\n%s · %s" % [dossier.number, dossier.title, dossier.correspondent, dossier.day_text()],
			"Folder %d, %s, from %s" % [dossier.number, dossier.title, dossier.correspondent], 0)
		folder.name = "Folder_%s" % dossier.case_id
		folder.alignment = HORIZONTAL_ALIGNMENT_LEFT
		folder.size_flags_horizontal = Control.SIZE_FILL
		folder.pressed.connect(folder_requested.emit.bind(dossier.case_id))
		_folders[dossier.case_id] = folder
		if first == null:
			first = folder
	_focus_default(first)


func show_dossier(session: GameSession, case_id: StringName) -> bool:
	var found: CaseArchive.Dossier = null
	for dossier in session.archive_dossiers():
		if dossier.case_id == case_id:
			found = dossier
	if found == null:
		return false
	showing = case_id
	_present(found.title, "Inquiry No. %d · Resolved · %s" % [found.number, found.day_text()])
	close_button().text = "Close the cabinet"
	var back := _button(body, "Back to the folders", "Back to the folders", 240.0)
	back.name = "BackToFolders"
	back.pressed.connect(back_requested.emit)
	_label(body, "From %s%s" % [found.correspondent, (", " + found.correspondent_role.to_lower()) if not found.correspondent_role.is_empty() else ""], 18, MUTED_INK)
	_label(body, "The question", 22)
	_label(body, found.question, 19).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(body, "Their response", 22)
	_label(body, found.response, 19).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(body, "Evidence presented and accepted", 22)
	if not found.evidence_recorded():
		_label(body, "The evidence presented for this inquiry was not recorded when it was filed.", 18, MUTED_INK).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for reference in found.references:
		var line := _label(body, "• %s" % reference.label, 18)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if not reference.detail.is_empty():
			_label(body, reference.detail, 16, MUTED_INK).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_focus_default(back)
	return true


func folder_button(case_id: StringName) -> Button:
	return _folders.get(case_id) if is_open() and showing == &"" else null
