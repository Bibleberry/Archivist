class_name DeskComparisonTests
extends RefCounted
## Build 012 acceptance correction (#32): comparison is an activity at the working desk
## with what lies on it, not another way into the archive.
##
## Rules: only what lies on the desk (books, letters, the Bible, artifacts) is offered or
## accepted; nothing in its storage, nothing merely available, read or noted, and never
## the wall map. Taking something to the desk makes it comparable; putting it away
## empties a pane showing it (the other pane and every finding, encounter and reading
## position stay). The comparison is open only at the board: from the board's Compare,
## or from a book, letter or artifact opened from the desk. Readers, inspections and the
## notebook offer no way round, and asking anyway fetches nothing and moves nobody.
## Saves: the format is unchanged (version 10); SaveCodec.settle_comparison empties panes
## and closes comparisons that a save from before the rule held, purely and
## idempotently, and real Build 011 saves and the Build 012 playtest are unchanged by it.
## Office: no Compare in the seated view at the base size and in phone landscape, the
## chooser following the desk through real takes and puts away, a quiet note for an
## empty or one-item desk, every storage's reader and inspection, the notebook and the
## map, and restarts.

const HANDLING := &"book_demo_handling_old_books"
const MAPS_BOOK := &"book_demo_reading_old_maps"
const DAYBOOK := &"book_demo_market_daybook"
const MARKS := &"book_demo_valley_marks"
const HANDBOOK := &"book_demo_herodian_handbook"
const SURVEY := &"book_demo_valley_survey_notebook"
const BIBLE := &"book_asv_1901"
const LETTER := &"book_demo_professor_letter"
const PHOTO := &"artifact_demo_mounted_photograph"
const P_FRONT := &"view_demo_mounted_photograph_front"
const P_BACK := &"view_demo_mounted_photograph_back"
const NOTICE := &"book_demo_office_notice"
const WIPER := &"artifact_demo_pen_wiper"
const CENTRE := &"drawer_demo_centre"
const VALLEY := &"map_demo_valley"
const PALESTINE := &"map_demo_herodian_palestine"
const EDITH := &"case_demo_kells_crossing"
const MT_2_1 := &"asv_matthew_2_1"
const PG_MILL := &"page_demo_marks_mill"
const PLAYTEST := "res://tests/fixtures/playtest_build012.json"
const BUILD011_SAVES: PackedStringArray = [
	"res://tests/fixtures/save_build011_desk_compare.json",
	"res://tests/fixtures/save_build011_desk_reading.json",
	"res://tests/fixtures/save_build011_drawer_inspection.json",
	"res://tests/fixtures/save_build011_seated_notebook.json",
	"res://tests/fixtures/save_build011_shelf_reading.json",
]
const PHONE_LANDSCAPE := Vector2i(800, 360)
const BOOK := WorkspaceState.VIEW_BOOK
const ARTIFACT := WorkspaceState.VIEW_ARTIFACT
const NONE := WorkspaceState.VIEW_NONE

var t
var _library: LibraryLoader.Result


func _init(runner: Object) -> void:
	t = runner


func run() -> void:
	_library = LibraryLoader.load_file(t.LIBRARY)
	_test_only_the_desk_is_offered()
	_test_put_away_empties_its_pane()
	_test_where_comparison_opens()
	_test_settling_saves()
	_test_real_saves_unchanged()
	for size: Vector2i in [t.BASE_SIZE, PHONE_LANDSCAPE]:
		await _test_no_compare_in_seated_view(size)
	await _test_chooser_follows_the_desk()
	await _test_put_away_clears_selection_in_office()
	await _test_no_way_round_from_storage()
	await _test_no_way_round_from_notebook_or_map()
	await _test_restart_keeps_valid_state()


# --- Rules ---------------------------------------------------------------------------------

func _test_only_the_desk_is_offered() -> void:
	var session := _playtest_session()
	var desk := session.desk_resources()
	t._check(desk.size() == 4 and _same_set(session.comparable_resources(), desk),
		"the playtest desk offers exactly the four things lying on it (%s)" % str(session.comparable_resources()))
	t._check(not session.can_compare(DAYBOOK) and not session.can_compare(LETTER)
		and not session.can_compare(VALLEY) and not session.can_compare(PALESTINE),
		"nothing on the shelf or in the tray, and neither map, though all are available")
	for id in desk:
		session.return_to_storage(id)
	t._check(session.desk_resources().is_empty() and session.comparable_resources().is_empty(), "with the desk clear, nothing is offered")
	for id: StringName in [DAYBOOK, PHOTO, HANDLING]:
		t._check(not session.compare_source(0, id), "%s, in its storage, is not accepted in a pane" % id)
	t._check(session.retrieve_to_desk(DAYBOOK) and session.comparable_resources() == [DAYBOOK], "one thing taken to the desk is offered")
	session.retrieve_to_desk(LETTER)
	session.retrieve_to_desk(PHOTO)
	var offered := session.comparable_resources()
	t._check(_same_set(offered, [DAYBOOK, LETTER, PHOTO]) and offered.find(PHOTO) == offered.size() - 1,
		"several taken out are offered, exactly those, books and letters before artifacts (%s)" % str(offered))
	t._check(session.compare_source(0, LETTER) and session.compare_source(1, PHOTO), "and accepted in the panes")
	t._check(not session.compare_source(1, VALLEY) and session.compared(1).resource_id == PHOTO, "the wall map is never accepted")


func _test_put_away_empties_its_pane() -> void:
	var session := _playtest_session()
	session.record_page_viewed(MAPS_BOOK, _library.book(MAPS_BOOK).pages[1].id)
	session.record_face_viewed(PHOTO, P_FRONT)
	session.collect_evidence(EDITH, P_FRONT)
	t._check(session.compare_source(0, MAPS_BOOK) and session.compare_move(0, _library.book(MAPS_BOOK).pages[2].id)
		and session.compare_source(1, PHOTO), "the maps book on the left, at a page of its own; the photograph on the right")
	var left := session.compared(0)
	var kept := _research_record(session)
	t._check(session.return_to_storage(PHOTO) and session.compared(1) == null and session.compared(0).equals(left),
		"putting the photograph away empties its pane; the other keeps its book and page")
	t._check(_research_record(session) == kept and session.findings(EDITH).evidence == [P_FRONT],
		"findings, encounters and reading positions are untouched")
	t._check(not session.compare_frame(1, P_FRONT, 2.0, Vector2(0.5, 0.5)) and not session.compare_source(1, PHOTO),
		"nothing can be shown of it until it is taken out again")
	session.retrieve_to_desk(PHOTO)
	t._check(session.compare_source(1, PHOTO) and session.compared(1).at == P_FRONT, "taken out again, it can be chosen again")
	# Rearranging the whole desk (one action that leaves the photograph in its cabinet).
	var layout: Array[WorkspaceState.DeskEntry] = []
	for entry in session.workspace.desk:
		layout.append(WorkspaceState.DeskEntry.new(entry.resource_id, entry.on_desk and entry.resource_id != PHOTO, entry.position))
	t._check(session.set_desk_layout(layout) and session.compared(1) == null and session.compared(0).equals(left),
		"a layout that no longer has it on the desk empties its pane too")
	session.return_to_storage(MAPS_BOOK)
	t._check(session.compared(0) == null and session.compared(1) == null and _research_record(session) == kept,
		"with both put away, both panes offer the choice again; research is still intact")


func _test_where_comparison_opens() -> void:
	var session := _playtest_session()
	var before := SaveCodec.encode(session)
	t._check(not session.open_comparison_view() and not session.can_compare_from(BOOK, HANDLING, NONE),
		"in the chair, nothing compares: comparison is done at the board")
	t._check(SaveCodec.encode(session) == before, "and refusing moves nothing and nobody")
	session.turn_to(OfficeRoom.BOARD)
	t._check(session.can_compare_from(BOOK, HANDLING, NONE) and session.can_compare_from(ARTIFACT, PHOTO, NONE),
		"at the board, a book or artifact opened from the desk can be compared")
	t._check(not session.can_compare_from(BOOK, DAYBOOK, NONE) and not session.open_comparison_view(BOOK, DAYBOOK, NONE),
		"one not lying on the desk cannot, even named as if it were")
	t._check(not session.can_compare_from(BOOK, BIBLE, WorkspaceState.VIEW_NOTEBOOK) and not session.open_comparison_view(BOOK, BIBLE, WorkspaceState.VIEW_NOTEBOOK)
		and not session.can_compare_from(ARTIFACT, PHOTO, WorkspaceState.VIEW_NOTEBOOK),
		"nor from the notebook, though the Bible and the photograph lie on the desk")
	t._check(not session.can_compare_from(WorkspaceState.VIEW_MAP, VALLEY, NONE) and not session.open_comparison_view(WorkspaceState.VIEW_MAP, VALLEY),
		"nor from the map")
	t._check(session.open_comparison_view() and session.workspace.open_view == WorkspaceState.VIEW_COMPARE and session.workspace.facing == OfficeRoom.BOARD,
		"the board's Compare opens it there")
	session.set_open_view(NONE)
	var shelf := _playtest_session()
	shelf.turn_to(OfficeRoom.LEFT)
	t._check(shelf.set_open_view(BOOK, DAYBOOK, WorkspaceState.VIEW_SHELF) and not shelf.can_compare_from(BOOK, DAYBOOK, WorkspaceState.VIEW_SHELF)
		and not shelf.open_comparison_view(BOOK, DAYBOOK, WorkspaceState.VIEW_SHELF) and not shelf.is_on_desk(DAYBOOK)
		and shelf.workspace.facing == OfficeRoom.LEFT and shelf.workspace.open_view == BOOK,
		"a book read at the shelf is not compared: it is not fetched, and the player stays at the shelf reading it")


# --- Saves -----------------------------------------------------------------------------------

func _test_settling_saves() -> void:
	t._check(SaveCodec.SAVE_VERSION == 12, "the comparison settling did not change the format (Build 013 adds phase; Build 014 adds piles and post)")
	var session := _playtest_session()
	session.turn_to(OfficeRoom.BOARD)
	session.compare_source(0, HANDLING)
	session.compare_source(1, PHOTO)
	session.open_comparison_view()
	var valid := SaveCodec.encode(session)
	var text := JSON.stringify(valid)
	t._check(SaveCodec.settle_comparison(valid) == valid and JSON.stringify(valid) == text,
		"a save that meets the rule is unchanged by settling, and settling does not modify its input")
	var decoded := SaveCodec.decode(JSON.parse_string(text), _library)
	t._check(decoded.is_ok() and decoded.workspace.compared(0).resource_id == HANDLING and decoded.workspace.compared(1).resource_id == PHOTO
		and decoded.workspace.open_view == WorkspaceState.VIEW_COMPARE, "an open comparison of desk sources comes back as it was")

	# A pane showing something since put back in its storage (as a hand-kept save of the
	# working desktop before the correction could hold).
	var stored: Dictionary = JSON.parse_string(text)
	_set_on_desk(stored, PHOTO, false)
	var settled := SaveCodec.settle_comparison(stored)
	t._check(settled["workspace"]["comparison"]["panes"][1] == null and settled["workspace"]["comparison"]["panes"][0] == valid["workspace"]["comparison"]["panes"][0]
		and _without_comparison(settled) == _without_comparison(stored) and JSON.stringify(SaveCodec.settle_comparison(settled)) == JSON.stringify(settled),
		"a pane showing what is in its storage is emptied; the other pane and everything else are kept; settling twice changes nothing")
	var restored := SaveCodec.decode(stored, _library)
	t._check(restored.is_ok() and restored.workspace.compared(1) == null and restored.workspace.compared(0).resource_id == HANDLING
		and restored.workspace.open_view == WorkspaceState.VIEW_COMPARE, "such a save loads, comparing still, with that pane offering the choice again")

	# The former reading stand, over the chair.
	var stand: Dictionary = JSON.parse_string(text)
	stand["workspace"]["facing"] = ""
	var from_stand := SaveCodec.decode(stand, _library)
	t._check(from_stand.is_ok() and from_stand.workspace.open_view == NONE and from_stand.workspace.facing == OfficeRoom.DESK
		and from_stand.workspace.compared(0) != null and from_stand.workspace.compared(1) != null,
		"a comparison from the former reading stand is closed, in the chair; its desk pair is kept for the board")
	# From the notebook's Bible, over the chair.
	var notebook: Dictionary = JSON.parse_string(text)
	notebook["workspace"]["facing"] = ""
	notebook["workspace"]["comparison"]["back"] = {"kind": "book", "id": String(BIBLE), "from": "notebook"}
	notebook["progress"]["encountered_resources"] = _with(notebook["progress"]["encountered_resources"], BIBLE)
	var from_notebook := SaveCodec.decode(notebook, _library)
	t._check(from_notebook.is_ok() and from_notebook.workspace.open_view == BOOK and from_notebook.workspace.open_view_id == BIBLE
		and from_notebook.workspace.open_view_from == WorkspaceState.VIEW_NOTEBOOK and from_notebook.workspace.comparison_back_view == NONE,
		"one opened from the notebook's Bible is closed to that Bible: %s" % "; ".join(from_notebook.errors))
	# From the cabinet's inspection, at the right wall.
	var cabinet: Dictionary = JSON.parse_string(text)
	_set_on_desk(cabinet, PHOTO, false)
	cabinet["workspace"]["facing"] = "right"
	cabinet["workspace"]["comparison"]["back"] = {"kind": "artifact", "id": String(PHOTO), "from": "cabinet"}
	var from_cabinet := SaveCodec.decode(cabinet, _library)
	t._check(from_cabinet.is_ok() and from_cabinet.workspace.open_view == ARTIFACT and from_cabinet.workspace.open_view_from == WorkspaceState.VIEW_CABINET
		and from_cabinet.workspace.facing == OfficeRoom.RIGHT and from_cabinet.workspace.compared(1) == null,
		"one opened from the cabinet is closed to that inspection, at the right wall: %s" % "; ".join(from_cabinet.errors))
	# From the map.
	var map: Dictionary = JSON.parse_string(text)
	map["workspace"]["facing"] = ""
	map["workspace"]["comparison"]["back"] = {"kind": "map", "id": String(VALLEY), "from": ""}
	map["workspace"]["comparison"]["panes"][1] = {"kind": "map", "id": String(VALLEY), "at": "", "frames": {}}
	var from_map := SaveCodec.decode(map, _library)
	t._check(from_map.is_ok() and from_map.workspace.open_view == WorkspaceState.VIEW_MAP and from_map.workspace.open_view_id == VALLEY
		and from_map.workspace.compared(1) == null and from_map.workspace.compared(0) != null,
		"one opened from the map is closed to the map, and the map's pane is emptied: %s" % "; ".join(from_map.errors))

	# What no build wrote is still refused, never settled.
	var refused := {
		"a pane of an unknown source": func(d: Dictionary) -> void: d["workspace"]["comparison"]["panes"][0]["id"] = "book_demo_nothing",
		"a comparison at a wall, returning to the board": func(d: Dictionary) -> void: d["workspace"]["facing"] = "left",
		"a comparison in the chair, returning to a desk book": func(d: Dictionary) -> void:
			d["workspace"]["facing"] = ""
			d["workspace"]["comparison"]["back"] = {"kind": "book", "id": String(HANDLING), "from": ""},
	}
	for label: String in refused:
		var data: Dictionary = JSON.parse_string(text)
		(refused[label] as Callable).call(data)
		var result := SaveCodec.decode(data, _library)
		t._check(result.status == SaveCodec.Status.INVALID and result.progress == null, "a save with %s is refused as invalid" % label)


func _test_real_saves_unchanged() -> void:
	for path in BUILD011_SAVES:
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var current := SaveCodec.migrate_v9(raw)
		t._check(SaveCodec.settle_comparison(current) == current, "%s is unchanged by settling" % path.get_file())
	var compare := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(BUILD011_SAVES[0])), _library)
	t._check(compare.is_ok() and compare.workspace.open_view == WorkspaceState.VIEW_COMPARE and compare.workspace.facing == OfficeRoom.BOARD
		and compare.workspace.compared(0) != null and compare.workspace.compared(1) != null,
		"the Build 011 save comparing desk sources is still comparing, at the board, with both panes")
	var playtest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLAYTEST))
	t._check(SaveCodec.settle_comparison(playtest) == playtest, "the Build 012 playtest save is unchanged by settling")


# --- Office: the seated view ---------------------------------------------------------------

func _test_no_compare_in_seated_view(window_size := Vector2i(1152, 648)) -> void:
	var office: HistorianOffice = await _playtest_office("desk_compare_seated_%d" % window_size.x)
	t.root.size = window_size
	await t._frames(3)
	t._check(office.is_at_desk() and office.find_child("CompareStand", true, false) == null, "the seated view has no reading stand at %s" % window_size)
	var offers := PackedStringArray()
	for node in office.get_node("OfficeObjects").find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree():
			continue
		var words := "%s %s %s" % [control.get("text") if "text" in control else "", control.tooltip_text, control.accessibility_name]
		if words.to_lower().contains("compar"):
			offers.append(String(control.name))
	t._check(offers.is_empty(), "nothing in the seated view offers to compare at %s (%s)" % [window_size, ", ".join(offers)])
	# Where the stand stood (the lower left corner), nothing is pressable.
	var corner := office.get_global_rect().position + office.get_global_rect().size * Vector2(0.065, 0.9)
	var under := PackedStringArray()
	for node in office.get_node("OfficeObjects").find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		if button.is_visible_in_tree() and button.get_global_rect().has_point(corner):
			under.append(String(button.name))
	t._check(under.is_empty(), "the lower left corner holds no control in its place at %s (%s)" % [window_size, ", ".join(under)])
	await t.open_board(office)
	await t.click_visible(office.board.compare_button())
	await t._frames(1)
	t._check(office.comparison_view.is_open() and office.facing() == OfficeRoom.BOARD, "the board's Compare remains, at %s" % window_size)
	await t.click_visible(office.comparison_view.close_button())
	await t._frames(1)
	t._check(office.is_at_board(), "and closes back to the board")
	await t._free(office)
	t.root.size = t.BASE_SIZE
	await t._frames(1)


# --- Office: the chooser follows the desk ---------------------------------------------------

## Empty desk, one thing, then several taken out with "Take to desk" from the shelf, the
## tray, the cabinet and a drawer: each pane's chooser lists exactly what lies there.
func _test_chooser_follows_the_desk() -> void:
	var office: HistorianOffice = await _playtest_office("desk_compare_chooser")
	var session := office.session
	await t.open_board(office)
	for id in session.desk_resources():
		office.put_away(id)
	await t._frames(1)
	t._check(session.desk_resources().is_empty() and office.is_at_board(), "the desk is cleared at the board")
	var cv := office.comparison_view
	await t.click_visible(office.board.compare_button())
	await t._frames(1)
	t._check(cv.is_open() and cv.chooser_titles(0).is_empty() and cv.chooser_titles(1).is_empty()
		and cv.chooser_note(0) == ComparisonView.EMPTY_DESK_NOTE and cv.chooser_note(1) == ComparisonView.EMPTY_DESK_NOTE,
		"with an empty desk nothing is offered, and a quiet note says so")
	t._check(cv.change_button(0).visible and cv.close_button().visible, "the comparison is still usable: it can be closed")
	await t.click_visible(cv.close_button())
	await t._frames(1)
	await t.take_out(office, MARKS)
	await t.open_board(office)
	await t.click_visible(office.board.compare_button())
	await t._frames(1)
	t._check(cv.chooser_titles(0) == PackedStringArray([_library.book(MARKS).title]) and cv.chooser_note(0) == ComparisonView.ONE_SOURCE_NOTE,
		"one book taken out is offered alone, with a note that one more is needed to set beside it")
	await t.click_visible(cv.close_button())
	await t._frames(1)
	await t.take_out(office, LETTER)
	await t.lay_on_desk(office, [PHOTO])
	await t.back_to_chair(office)
	office.open_desk_drawers()
	office.open_drawer(CENTRE)
	await t._frames(1)
	await t.click_visible(office.drawer_view.take_button(NOTICE))
	await t._frames(1)
	t._check(session.is_on_desk(NOTICE) and office.drawer_view.is_open(), "the notice is taken out of its drawer, which stays open")
	office.drawer_view.close()
	await t._frames(1)
	office.drawers_view.close()
	await t._frames(1)
	await t.open_board(office)
	await t.click_visible(office.board.compare_button())
	await t._frames(1)
	var titles := cv.chooser_titles(1)
	# Under plain headings: books (the notice is one, kept in a drawer), then letters, then
	# photographs and objects.
	var expected := PackedStringArray([_library.book(MARKS).title, _library.book(NOTICE).title, _library.book(LETTER).title,
		_library.artifact(PHOTO).title])
	t._check(_same_set(session.comparable_resources(), [MARKS, LETTER, PHOTO, NOTICE]) and titles == expected and cv.chooser_titles(0) == expected
		and cv.chooser_note(1).is_empty(), "both choosers list exactly the four taken out, and no note (%s)" % ", ".join(titles))
	t._check(not titles.has(_library.book(HANDBOOK).title) and not titles.has(_library.book(HANDLING).title)
		and not titles.has(_library.map(VALLEY).title), "nothing left on the shelf, put away, or on the wall")
	await t.click_visible(cv.chooser_button(0, NOTICE))
	await t.click_visible(cv.chooser_button(1, PHOTO))
	t._check(cv.showing(0) == BOOK and cv.showing(1) == ARTIFACT and session.compared(0).resource_id == NOTICE,
		"the notice from a drawer beside the photograph from the cabinet")
	await t.click_visible(cv.close_button())
	await t._free(office)


## A pair is compared; the photograph is put away on the board (keyboard, as a covered
## button is reached); reopened, its pane offers the choice again, without it, and the
## other pane is where it was left. Findings are intact.
func _test_put_away_clears_selection_in_office() -> void:
	var office: HistorianOffice = await _playtest_office("desk_compare_put_away")
	var session := office.session
	await t.open_board(office)
	office.open_comparison()
	await t._frames(1)
	var cv := office.comparison_view
	await t.click_visible(cv.chooser_button(0, MAPS_BOOK))
	await t.click_visible(cv.book_reader(0).get_node("%NextButton") as Button)
	var page := cv.book_reader(0).current_page().id
	await t.click_visible(cv.chooser_button(1, PHOTO))
	await t.click_visible(cv.inspection_view(1).face_button(P_BACK))
	var findings := session.findings(EDITH).evidence.duplicate()
	var encountered := session.progress.encountered_evidence.duplicate()
	await t.click_visible(cv.close_button())
	await t._frames(1)
	var button: Button = office.desk_object_for(PHOTO).put_away_button()
	button.grab_focus()
	t._key(KEY_ENTER)
	await t._frames(2)
	t._check(not session.is_on_desk(PHOTO) and office.is_at_board(), "the photograph is put away; the player stays at the board")
	t._check(session.compared(1) == null and session.compared(0) != null and session.compared(0).at == page, "its pane is emptied, the other kept")
	await t.click_visible(office.board.compare_button())
	await t._frames(1)
	t._check(cv.showing(1) == ComparisonView.SHOWING_CHOOSER and cv.keep_button(1) == null and not cv.chooser_titles(1).has(_library.artifact(PHOTO).title)
		and not cv.chooser_titles(1).is_empty(), "reopened, the right pane is back to choosing, and the photograph is not offered")
	t._check(cv.showing(0) == BOOK and cv.book_reader(0).current_page().id == page, "the left pane is at its page, as it was left")
	await t.click_visible(cv.change_button(0))
	t._check(not cv.chooser_titles(0).has(_library.artifact(PHOTO).title) and cv.keep_button(0) != null,
		"the left pane's chooser no longer offers it either, and can keep its book")
	await t.click_visible(cv.keep_button(0))
	t._check(session.findings(EDITH).evidence == findings and session.progress.encountered_evidence == encountered
		and session.progress.encountered_evidence.has(P_BACK), "findings and what was read or looked at are intact")
	await t.click_visible(cv.close_button())
	await t._free(office)


# --- Office: no way round -------------------------------------------------------------------

## Read or inspected where it is kept (shelf, tray, cabinet, drawer), nothing offers
## Compare; asking anyway compares nothing, fetches nothing and moves nobody. Reading and
## inspecting there still work.
func _test_no_way_round_from_storage() -> void:
	var office: HistorianOffice = await _playtest_office("desk_compare_storage")
	var session := office.session
	var cv := office.comparison_view
	# The shelf: a book, read and turned.
	await t.go_to(office, office.bookcase)
	t._click(t._to_window(t._centre(office.bookcase)))
	await t._frames(2)
	await t.click_visible(office.shelf_view.spine_for(DAYBOOK))
	await t._frames(1)
	t._check(office.reader.is_open() and not office.reader.compare_button().visible, "a book read at the shelf offers no Compare")
	await t.click_visible(office.reader.get_node("%NextButton") as Button)
	t._check(office.reader.current_page_index() == 1 and session.workspace.page_for(DAYBOOK) == office.reader.current_page().id,
		"reading at the shelf works as before: the page turns and the place is kept")
	office.reader.compare_requested.emit(DAYBOOK, office.reader.current_page().id)
	await t._frames(1)
	t._check(not cv.is_open() and office.reader.is_open() and office.facing() == OfficeRoom.LEFT and not session.is_on_desk(DAYBOOK),
		"asked anyway, nothing is compared, the book is not fetched and the player stays at the shelf")
	await t.click_visible(office.reader.close_button())
	await t._frames(1)
	office.shelf_view.close()
	await t._frames(1)
	# The tray: a letter.
	await t.go_to(office, office.correspondence_tray)
	t._click(t._to_window(t._centre(office.correspondence_tray)))
	await t._frames(2)
	await t.click_visible(office.inbox_view.letter_button(LETTER))
	await t._frames(1)
	t._check(office.reader.is_open() and not office.reader.compare_button().visible, "a letter read at the tray offers no Compare")
	await t.click_visible(office.reader.close_button())
	await t._frames(1)
	office.inbox_view.close()
	await t._frames(1)
	# The cabinet: the photograph, put away first.
	await t.open_board(office)
	office.put_away(PHOTO)
	await t._frames(1)
	await t.go_to(office, office.specimen_cabinet)
	t._click(t._to_window(t._centre(office.specimen_cabinet)))
	await t._frames(2)
	await t.click_visible(office.cabinet_view.look_button(PHOTO))
	await t._frames(1)
	t._check(office.inspection_view.is_open() and not office.inspection_view.compare_button().visible,
		"the photograph inspected at the cabinet offers no Compare")
	await t.click_visible(office.inspection_view.face_button(P_BACK))
	t._check(office.inspection_view.current_view_id() == P_BACK and session.progress.encountered_evidence.has(P_BACK),
		"inspecting at the cabinet works as before: it turns over, and the back is looked at")
	office.inspection_view.compare_requested.emit(PHOTO, P_BACK)
	await t._frames(1)
	t._check(not cv.is_open() and office.inspection_view.is_open() and office.facing() == OfficeRoom.RIGHT and not session.is_on_desk(PHOTO),
		"asked anyway, nothing is compared, fetched or moved")
	await t.click_visible(office.inspection_view.close_button())
	await t._frames(1)
	office.cabinet_view.close()
	await t._frames(1)
	# The Bible, put away, read at the shelf.
	await t.open_board(office)
	office.put_away(BIBLE)
	await t._frames(1)
	await t.go_to(office, office.bookcase)
	t._click(t._to_window(t._centre(office.bookcase)))
	await t._frames(2)
	await t.click_visible(office.shelf_view.spine_for(BIBLE))
	await t._frames(1)
	t._check(office.scripture_reader.is_open() and not office.scripture_reader.compare_button().visible, "the Bible read at the shelf offers no Compare")
	office.scripture_reader.compare_requested.emit(office.scripture_reader.position_id())
	await t._frames(1)
	t._check(not cv.is_open() and office.scripture_reader.is_open() and not session.is_on_desk(BIBLE), "asked anyway, nothing happens")
	office.scripture_reader.close()
	await t._frames(1)
	office.shelf_view.close()
	await t._frames(1)
	# A drawer.
	await t.back_to_chair(office)
	office.open_desk_drawers()
	office.open_drawer(CENTRE)
	await t._frames(1)
	await t.click_visible(office.drawer_view.open_button(WIPER))
	await t._frames(1)
	t._check(office.inspection_view.is_open() and not office.inspection_view.compare_button().visible, "an object inspected in its drawer offers no Compare")
	await t.click_visible(office.inspection_view.close_button())
	await t._frames(1)
	office.drawer_view.close()
	await t._frames(1)
	office.drawers_view.close()
	await t._frames(1)
	# At the board, what lies there does offer it.
	await t.open_board(office)
	office.open_book(HANDLING)
	await t._frames(1)
	t._check(office.reader.compare_button().visible, "a book opened from the board does offer Compare")
	await t.click_visible(office.reader.compare_button())
	await t._frames(1)
	t._check(cv.is_open() and cv.showing(0) == BOOK and cv.book_reader(0).current_page() != null, "and it is set in the left pane")
	await t.click_visible(cv.close_button())
	await t._frames(1)
	office.reader.close()
	await t._free(office)


## The notebook's "Look again" and passages open things whose sources lie on the desk,
## but over the notebook, not the board: no Compare. The map has none at all.
func _test_no_way_round_from_notebook_or_map() -> void:
	var path: String = t.save_slot("desk_compare_notebook")
	var session := _playtest_session()
	session.record_face_viewed(PHOTO, P_FRONT)
	session.collect_evidence(EDITH, P_FRONT)
	session.record_scripture_viewed(BIBLE, MT_2_1)
	session.collect_evidence(EDITH, MT_2_1)
	_write(path, JSON.stringify(SaveCodec.encode(session)))
	var office: HistorianOffice = await t._new_office(path)
	var cv := office.comparison_view
	t._check(office.session.findings(EDITH).evidence.has(P_FRONT) and office.session.findings(EDITH).evidence.has(MT_2_1)
		and office.session.is_on_desk(PHOTO) and office.session.is_on_desk(BIBLE), "a face and a passage are in Edith's findings; both lie on the desk")
	await t.open_board(office)
	t._check(office.open_notebook(), "the notebook opens at the board")
	office.notebook.look_requested.emit(EDITH, P_FRONT)
	await t._frames(1)
	t._check(office.inspection_view.is_open() and office.session.workspace.open_view_from == WorkspaceState.VIEW_NOTEBOOK
		and not office.inspection_view.compare_button().visible, "the photograph looked at again from the notebook offers no Compare")
	office.inspection_view.compare_requested.emit(PHOTO, P_FRONT)
	await t._frames(1)
	t._check(not cv.is_open() and office.inspection_view.is_open(), "asked anyway, nothing is compared")
	office.inspection_view.close()
	await t._frames(1)
	t._check(office.notebook.is_open(), "closing returns to the notebook")
	office.notebook.read_passage_requested.emit(EDITH, MT_2_1)
	await t._frames(1)
	t._check(office.scripture_reader.is_open() and not office.scripture_reader.compare_button().visible,
		"nor the Bible opened at a collected passage")
	office.scripture_reader.compare_requested.emit(office.scripture_reader.position_id())
	await t._frames(1)
	t._check(not cv.is_open() and office.scripture_reader.is_open(), "asked anyway, nothing is compared")
	office.scripture_reader.close()
	await t._frames(1)
	office.notebook.close()
	await t._frames(1)
	await t.back_to_chair(office)
	t._check(office.open_map(VALLEY) and office.map_view.find_child("CompareButton", true, false) == null, "the map has no Compare")
	office.map_view.close()
	await t._free(office)


# --- Office: restarts ------------------------------------------------------------------------

## A comparison of desk sources survives a restart exactly; a save comparing something
## since put away loads with that pane choosing again, and the rest kept.
func _test_restart_keeps_valid_state() -> void:
	var slot: String = t.save_slot("desk_compare_restart")
	var office: HistorianOffice = await _playtest_office("desk_compare_restart")
	await t.open_board(office)
	office.open_comparison()
	await t._frames(1)
	var cv := office.comparison_view
	await t.click_visible(cv.chooser_button(0, HANDLING))
	await t.click_visible(cv.book_reader(0).get_node("%NextButton") as Button)
	var page := cv.book_reader(0).current_page().id
	await t.click_visible(cv.chooser_button(1, BIBLE))
	await t.click_visible(cv.scripture_reader(1).next_button())
	var chapter := cv.scripture_reader(1).current_chapter()
	await t._frames(3)
	await t._free(office)
	office = await t._new_office(slot)
	cv = office.comparison_view
	t._check(cv.is_open() and office.facing() == OfficeRoom.BOARD and cv.book_reader(0).current_page().id == page
		and cv.is_scripture(1) and cv.scripture_reader(1).current_chapter() == chapter,
		"after a restart the comparison is open at the board, both panes where they were")
	await t._free(office)
	# The same save, with the Bible since put back on the shelf.
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(slot))
	_set_on_desk(data, BIBLE, false)
	var findings := JSON.stringify(data["workspace"]["findings"])
	_write(slot, JSON.stringify(data))
	DirAccess.remove_absolute(slot.get_basename() + ".backup.json")
	office = await t._new_office(slot)
	cv = office.comparison_view
	t._check(office.save_notice_text().is_empty() and cv.is_open() and cv.showing(1) == ComparisonView.SHOWING_CHOOSER
		and not cv.chooser_titles(1).has(_library.book(BIBLE).title) and cv.book_reader(0).current_page().id == page,
		"loaded without a notice: the Bible's pane offers the choice again, without it; the other pane is where it was")
	await t._frames(3)
	var written: Variant = JSON.parse_string(FileAccess.get_file_as_string(slot))
	t._check(written is Dictionary and written["save_version"] == SaveCodec.SAVE_VERSION and findings == JSON.stringify(written["workspace"]["findings"]),
		"findings are written back unchanged, at the same version")
	await t._free(office)


# --- Helpers ---------------------------------------------------------------------------------

func _playtest_session() -> GameSession:
	var decoded := SaveCodec.decode(JSON.parse_string(FileAccess.get_file_as_string(PLAYTEST)), _library)
	if not decoded.is_ok():
		t._check(false, "the playtest save decodes: %s" % "; ".join(decoded.errors))
		return GameSession.new(_library)
	return GameSession.new(_library, decoded.progress, decoded.workspace)


func _playtest_office(slot_name: String) -> HistorianOffice:
	var path: String = t.save_slot(slot_name)
	_write(path, FileAccess.get_file_as_string(PLAYTEST))
	return await t._new_office(path)


## Every research record a comparison must not touch: findings, encounters, reading places.
func _research_record(session: GameSession) -> String:
	var encoded := SaveCodec.encode(session)
	return JSON.stringify([encoded["progress"], encoded["workspace"]["findings"], encoded["workspace"]["reading_positions"],
		encoded["workspace"]["inspections"], encoded["workspace"]["map_selections"]])


func _set_on_desk(data: Dictionary, id: StringName, on: bool) -> void:
	for entry: Dictionary in data["workspace"]["desk"]:
		if entry["resource_id"] == String(id):
			entry["on_desk"] = on


func _without_comparison(data: Dictionary) -> String:
	var copy: Dictionary = JSON.parse_string(JSON.stringify(data))
	copy["workspace"].erase("comparison")
	return JSON.stringify(copy)


func _with(list: Array, id: StringName) -> Array:
	var copy := list.duplicate()
	if not copy.has(String(id)):
		copy.append(String(id))
	copy.sort()
	return copy


static func _same_set(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for item: Variant in a:
		if not b.has(item):
			return false
	return true


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
