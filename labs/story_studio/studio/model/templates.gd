class_name StudioTemplates
extends RefCounted
## Starting content for a new record of each kind: the fields the game (or, for
## provisional kinds, the studio) expects, empty, with a fresh stable ID. Provenance
## starts as "draft" so nothing new is mistaken for reviewed content.

const PROVENANCE := {"kind": "fictional_in_world", "editorial_status": "draft"}


static func make(kind: StringName, workspace: StudioWorkspace, label := "") -> StudioRecord:
	var text := label if not label.is_empty() else "new %s" % String(StudioSchema.KIND_LABEL.get(kind, kind)).to_lower()
	var record := StudioRecord.new(kind, workspace.new_id(kind, text))
	match kind:
		StudioSchema.KIND_CHAPTER:
			record.data = {"label": text.capitalize() if label.is_empty() else label, "summary": "", "entrance": {}}
		StudioSchema.KIND_EVENT:
			record.data = {"availability": {"min_day": 1}, "effects": {}, "arrival_notice": "",
				"provenance": PROVENANCE.duplicate(), "tags": []}
		StudioSchema.KIND_CASE:
			record.data = {"title": label if not label.is_empty() else "New inquiry", "visitor_id": "", "delivery_method": "visitor",
				"availability": {}, "task_summary": "", "opening_dialogue": "", "doorway_dialogue": "", "waiting_dialogue": "",
				"validation": {"type": "evidence_and_location", "solutions": [
					{"required_evidence": [], "location": {}, "establish_connections": []}]},
				"hints": [], "on_success": {"dialogue": ""}, "on_failure": {"dialogue": ""},
				"provenance": PROVENANCE.duplicate(), "tags": []}
		StudioSchema.KIND_CHARACTER:
			record.data = {"name": label if not label.is_empty() else "New character", "role": "", "portraits": {"neutral": null},
				"appearance": {}, "bio": "", "contact": {"via": "", "number": "", "instructions": ""},
				"provenance": PROVENANCE.duplicate()}
		StudioSchema.KIND_LETTER:
			var page_id := StudioIds.unique("page", record.id.trim_prefix("book_") + "_page_1", workspace.has_id)
			record.data = {"type": "letter", "title": label if not label.is_empty() else "New letter", "author": "",
				"year_published": null, "storage": "correspondence", "unlocked_by_default": false,
				"provenance": PROVENANCE.duplicate(), "tags": [],
				"pages": [{"id": page_id, "page_number": 1, "heading": "", "body": "", "illustration": null, "linked_scripture": []}]}
		StudioSchema.KIND_INTERLUDE:
			record.data = {"title": label if not label.is_empty() else "New interlude", "allow_back": true, "allow_skip": false,
				"repeatable": true, "end": {"label": "Return to the desk"},
				"beats": [{"id": "beat_1", "layout": "text", "text": ""}], "provenance": PROVENANCE.duplicate(), "tags": []}
		StudioSchema.KIND_CONVERSATION:
			record.data = {"mode": "telephone", "title": label if not label.is_empty() else "New call", "character": "",
				"condition": {}, "optional": true, "beats": [], "missed_text": "", "effects": {}}
	return record


## A copy of `source` with a fresh ID (and fresh page IDs for a letter), filed after it.
static func duplicate_record(source: StudioRecord, workspace: StudioWorkspace) -> StudioRecord:
	var copy := StudioRecord.from_dict(source.to_dict(), PackedStringArray(), "copy")
	copy.id = workspace.new_id(source.kind, source.display_name() + " copy")
	for key: String in ["title", "label", "name"]:
		if copy.data.get(key) is String:
			copy.data[key] = str(copy.data[key]) + " (copy)"
			break
	if copy.data.get("pages") is Array:
		var taken := {}
		for page: Variant in copy.data["pages"]:
			if page is Dictionary:
				var fresh := StudioIds.unique("page", str(page.get("id", "page")).trim_prefix("page_") + "_copy",
					func(candidate: String) -> bool: return taken.has(candidate) or workspace.has_id(candidate))
				taken[fresh] = true
				page["id"] = fresh
	return copy
