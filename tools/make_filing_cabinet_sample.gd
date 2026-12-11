extends SceneTree
## Writes the Build 028 filing cabinet sample (content/filing_cabinet_sample/):
##
##   godot --headless --path . --script res://tools/make_filing_cabinet_sample.gd
##
## - sample_save.json: a current-version save (SaveCodec) of the synthetic sample
##   library, reached only through GameSession rules: every resolved inquiry was
##   presented to its seated visitor and accepted by InquiryValidator.
## - sample_archive_records.json: the archival snapshot (CaseArchive.snapshot) taken
##   at the moment each of three inquiries was accepted, as GameSession would take it.
##
## Two deliberate, labelled departures, so the cabinet can show what older or changed
## data looks like (both are written by this tool and listed in "synthetic_notes"):
## - "The Moving Names" and "The Binder's Rule" have no snapshot, as every save made
##   before Build 028 has none: their resolution day is not recorded. The Binder's
##   Rule's findings are also removed from the save, standing in for a save that
##   kept no findings for it; the archive shows "evidence not recorded".
## - The snapshot of "A Photograph Without a Name" gains one page ID that this content
##   does not have, standing in for a page withdrawn by a later content revision.

const LIBRARY := "res://content/filing_cabinet_sample/library.json"
const SAVE_OUT := "res://content/filing_cabinet_sample/sample_save.json"
const RECORDS_OUT := "res://content/filing_cabinet_sample/sample_archive_records.json"
const BIBLE := &"book_asv_1901"
const WITHDRAWN := &"page_sample_withdrawn_receipt"
const UNRECORDED_FINDINGS := &"case_sample_binders_rule"
const NO_SNAPSHOT: Array[StringName] = [&"case_sample_moving_names", &"case_sample_binders_rule"]

var session: GameSession
var records: Array[Dictionary] = []


func _initialize() -> void:
	var library := LibraryLoader.load_file(LIBRARY)
	if not library.is_ok():
		_fail("The sample library did not load: %s" % "; ".join(library.errors))
		return
	session = GameSession.new(library)
	# Day 1: everyone is heard and every inquiry taken on.
	for inquiry in library.cases:
		if not (session.announce_arrival(inquiry.id) and session.seat_visitor(inquiry.id) and session.receive_case(inquiry.id)):
			_fail("Could not take on %s" % inquiry.id)
			return
	if not _research(&"case_sample_binders_rule", [[&"book_demo_handling_old_books", &"page_demo_handling_opening"]]):
		return
	if not _resolve(&"case_sample_binders_rule"):
		return
	if not _research(&"case_sample_ferry_tally", [[&"book_demo_valley_survey_notebook", &"page_demo_survey_lake"],
			[&"book_demo_valley_marks", &"page_demo_marks_ferry"]], &"map_demo_valley", &"loc_demo_lake_harbour"):
		return
	if not _resolve(&"case_sample_ferry_tally"):
		return
	_next_day()
	# A long dossier: several supporting pages and passages beyond what was needed.
	if not _research(&"case_sample_northeast_tetrarch", [
			[&"book_demo_herodian_handbook", &"page_demo_herods_foreword"],
			[&"book_demo_herodian_handbook", &"page_demo_herods_herod_the_great"],
			[&"book_demo_herodian_handbook", &"page_demo_herods_division"],
			[&"book_demo_herodian_handbook", &"page_demo_herods_philip"],
			[&"book_demo_herodian_handbook", &"page_demo_herods_antipas"],
			[&"book_demo_reading_old_maps", &"page_demo_maps_preface"],
			[&"book_demo_reading_old_maps", &"page_demo_maps_scale"],
			[&"book_demo_reading_old_maps", &"page_demo_maps_names"],
			[BIBLE, &"asv_luke_3_1-2"],
			[BIBLE, &"asv_mark_8_27"],
			[BIBLE, &"asv_matthew_16_13-16"]],
			&"map_demo_herodian_palestine", &"loc_demo_caesarea_philippi"):
		return
	if not _resolve(&"case_sample_northeast_tetrarch"):
		return
	_next_day()
	if not _research(&"case_sample_moving_names", [[&"book_demo_reading_old_maps", &"page_demo_maps_names"],
			[&"book_demo_valley_survey_notebook", &"page_demo_survey_market"]], &"map_demo_valley", &"loc_demo_market_town"):
		return
	if not _resolve(&"case_sample_moving_names"):
		return
	if not _research(&"case_sample_unnamed_photograph", [[&"artifact_demo_mounted_photograph", &"view_demo_mounted_photograph_front"],
			[&"artifact_demo_mounted_photograph", &"view_demo_mounted_photograph_back"],
			[&"book_demo_handling_old_books", &"page_demo_handling_margins"]]):
		return
	if not _resolve(&"case_sample_unnamed_photograph"):
		return
	_next_day()
	# Still open: it must never appear in the cabinet.
	if not _research(&"case_sample_post_office_clock", [[&"book_demo_valley_survey_notebook", &"page_demo_survey_first_day"]]):
		return
	session.select_case(&"case_sample_post_office_clock")

	var save := SaveCodec.encode(session)
	(save["workspace"]["findings"] as Dictionary).erase(String(UNRECORDED_FINDINGS))
	var check := SaveCodec.decode(save, library)
	if not check.is_ok():
		_fail("The sample save does not decode: %s" % "; ".join(check.errors))
		return
	for record in records:
		if record["case_id"] == "case_sample_unnamed_photograph":
			(record["evidence"] as Array).insert(2, String(WITHDRAWN))
	_write(SAVE_OUT, save)
	_write(RECORDS_OUT, {
		"format": "archivist_archive_records", "version": 1,
		"synthetic_notes": [
			"Written by tools/make_filing_cabinet_sample.gd from a play-through of the synthetic sample library.",
			"case_sample_moving_names and case_sample_binders_rule have no record, like any save made before Build 028.",
			"The findings of case_sample_binders_rule were removed from sample_save.json, standing in for a save that kept none.",
			"page_sample_withdrawn_receipt was added to the record of case_sample_unnamed_photograph, standing in for a page withdrawn by a later content revision.",
		],
		"records": records})
	print("Wrote %s and %s (day %d; resolved: %s; open: %s)" % [SAVE_OUT, RECORDS_OUT, session.progress.day,
		", ".join(session.progress.resolved_cases), ", ".join(session.open_case_ids())])
	quit(0)


## Reads each [resource, item] (a page, a face, a passage) and adds it to the case's
## findings, then inspects and proposes the place, as a player would.
func _research(case_id: StringName, items: Array, map_id := &"", pin_id := &"") -> bool:
	session.select_case(case_id)
	for item: Array in items:
		var resource_id: StringName = item[0]
		var evidence_id: StringName = item[1]
		if resource_id == BIBLE:
			var passage := session.content.scripture().resolve(evidence_id)
			session.record_scripture_viewed(BIBLE, passage.verse_ids()[0] if passage.is_valid() else evidence_id)
		elif String(evidence_id).begins_with("view_"):
			session.record_face_viewed(resource_id, evidence_id)
		else:
			session.record_page_viewed(resource_id, evidence_id)
		if not session.collect_evidence(case_id, evidence_id):
			_fail("Could not add %s to %s" % [evidence_id, case_id])
			return false
	if map_id != &"":
		session.record_map_viewed(map_id)
		if not (session.inspect_pin(map_id, pin_id) and session.propose_location(case_id, map_id, pin_id)):
			_fail("Could not choose %s for %s" % [pin_id, case_id])
			return false
	return true


func _resolve(case_id: StringName) -> bool:
	var asked := session.request_return(case_id)
	if not (asked == GameSession.ReturnRequest.REQUESTED and session.announce_arrival(case_id) and session.seat_visitor(case_id)):
		_fail("Could not bring back the visitor of %s" % case_id)
		return false
	# The snapshot is taken with the findings as presented, at the accepted moment.
	var before := session.findings(case_id)
	var submission := session.submit_findings(case_id)
	if not submission.is_resolved():
		_fail("%s was not accepted" % case_id)
		return false
	if not NO_SNAPSHOT.has(case_id):
		var record := CaseArchive.snapshot(session, case_id, submission.verdict.solution_index)
		record.evidence = before.evidence.duplicate()
		records.append(record.to_dict())
	return true


func _next_day() -> void:
	var day := session.progress.day
	session.begin_night(day)
	session.advance_day(day)


func _write(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "\t") + "\n")
	file.close()


func _fail(message: String) -> void:
	printerr(message)
	quit(1)
