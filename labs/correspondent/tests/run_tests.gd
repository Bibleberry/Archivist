extends SceneTree
## Checks for the Correspondent laboratory. From labs/correspondent:
##
##   godot --headless --path . --script res://tests/run_tests.gd
##
## Exit code 0 when every check passes. Covers content validation, the request
## lifecycle, host-supplied checkpoints, idempotent dispatch and delivery, saving and
## reloading, disclosure (nothing undiscovered or unopened reaches a node), and the
## real scene driven by pointer events pushed through the viewport, wide and narrow.

const BookScript := preload("res://lab/correspondence_book.gd")
const HostScript := preload("res://lab/mock_host.gd")
const ViewScript := preload("res://lab/correspondent_view.gd")
const SCENE := "res://correspondent.tscn"
const CONTENT := "res://content/correspondence.json"
const SCRATCH := "user://lab_tests"

const LETTER := "req_demo_registry_parish_entry"
const TELEGRAM := "req_demo_harbour_arrivals"
const HARBOUR_LETTER := "req_demo_harbour_letter"
const BINDERY := "req_demo_bindery_covers"
const LETTER_REPLY := "book_demo_reply_registry_copy"
const TELEGRAM_REPLY := "book_demo_reply_harbour_wire"

var _checks := 0
var _failures: PackedStringArray = []


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, what: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(what)
		printerr("FAIL: " + what)


func _run() -> void:
	root.size = Vector2i(1280, 800)
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCRATCH))
	_test_content_validates()
	_test_malformed_content()
	_test_lifecycle_and_idempotence()
	_test_unknown_and_ineligible()
	_test_save_reload_while_pending()
	_test_unconfirmed_delivery_survives_reload()
	_test_bad_saves_refused()
	_test_reply_relevant_later()
	await _test_scene_acceptance_path()
	await _test_narrow_landscape()
	_cleanup()
	print("%d checks, %d failures" % [_checks, _failures.size()])
	quit(0 if _failures.is_empty() else 1)


func _book():
	return BookScript.load_file(CONTENT)


func _test_content_validates() -> void:
	var b = _book()
	check(b.is_valid(), "demo correspondence validates: %s" % "; ".join(b.errors))
	check(b.recipients.size() == 3 and b.requests.size() == 4, "demo has 3 recipients and 4 requests")


func _test_malformed_content() -> void:
	var b = BookScript.load_file("res://tests/malformed.json")
	var all := "\n".join(b.errors)
	check(not b.is_valid(), "malformed file is refused")
	for needle in ["is a duplicate", "unknown medium pigeon", "must be a lower-case id starting rcp_", "name must be non-empty",
			"rcp_missing is not a known recipient", "cannot be reached by telegram", "after_checkpoints must be a whole number",
			"kind must be one of", "on_open.set_flags must be a list", "host_acknowledgement must be empty",
			"reply must be an object", "intention must be non-empty", "requests[3] is not an object", "all_flags holds a value"]:
		check(all.contains(needle), "malformed content reports '%s'" % needle)
	check(b.request("req_unknown_recipient").is_empty() and b.request("req_wrong_medium").is_empty(), "malformed requests are not loaded")
	var missing = BookScript.load_file("res://tests/absent.json")
	check(not missing.is_valid(), "a missing file is reported")


func _test_lifecycle_and_idempotence() -> void:
	var h = HostScript.new(_book())
	var s = h.state
	check(s.dispatch(LETTER, h.flags) == "not_drafted", "cannot dispatch without drafting and review")
	check(s.draft(LETTER, h.flags) == "", "registry letter can be drafted on day 1")
	check(s.status(LETTER) == "drafted", "status drafted")
	check(s.outgoing().is_empty(), "a draft is not in the outgoing record")
	check(s.dispatch(LETTER, h.flags) == "", "letter dispatched")
	check(s.dispatch(LETTER, h.flags) == "already_sent", "second dispatch refused")
	check(s.draft(LETTER, h.flags) == "already_sent", "cannot redraft a sent request")
	check(s.status(LETTER) == "pending" and s.outgoing().size() == 1, "one pending record")
	check(h.advance_day().is_empty(), "day 2: letter still pending (after one checkpoint)")
	check(s.status(LETTER) == "pending", "pending through one checkpoint")
	check(s.draft(TELEGRAM, h.flags) == "" and s.dispatch(TELEGRAM, h.flags) == "", "telegram sent on day 2, concurrently")
	check(s.outgoing().size() == 2, "two concurrent requests")
	var arrived: Array[String] = h.advance_day()
	check(arrived.size() == 2, "day 3: both replies arrive")
	check(h.drop_box == [LETTER_REPLY, TELEGRAM_REPLY], "replies in the drop box in dispatch order")
	check(s.status(LETTER) == "delivered", "delivered, not opened")
	check(not h.flags.has("demo_knows_bindery"), "a delivered reply sets nothing until opened")
	for i in 3:
		h.deliver_due()
		s.reach_checkpoint(h.day)
	check(h.drop_box.size() == 2, "repeated delivery calls deliver nothing twice")
	check(s.reach_checkpoint(1).is_empty() and s.checkpoint == 3, "checkpoints never go backwards")
	var opened: Dictionary = h.open_from_drop_box(LETTER_REPLY)
	check(opened.get("first", false) and h.flags.get("demo_knows_bindery", false), "opening applies effects")
	check(h.open_from_drop_box(LETTER_REPLY).is_empty(), "a reply opens once from the box")
	check(h.read_again(LETTER_REPLY).get("set_flags", ["x"]).is_empty(), "reading again applies nothing")
	check(s.status(LETTER) == "opened", "status opened")
	check(h.open_from_drop_box("book_demo_reply_bindery_reply").is_empty(), "cannot open a reply that never came")


func _test_unknown_and_ineligible() -> void:
	var h = HostScript.new(_book())
	check(h.state.problem(TELEGRAM, h.flags) == "unknown_recipient", "harbour office unknown on day 1")
	check(h.state.draft(TELEGRAM, h.flags) != "", "cannot write to an unknown recipient")
	check(h.state.known_recipients(h.flags).size() == 1, "only the registry is known on day 1")
	check(h.state.problem("req_nonexistent", h.flags) == "unknown_request", "unknown request refused")
	h.advance_day()
	check(h.state.problem(BINDERY, h.flags) == "unknown_recipient", "bindery unknown until the registry reply is read")
	check(h.state.visible_requests("rcp_demo_bindery", h.flags).is_empty(), "no bindery request listed")


func _test_save_reload_while_pending() -> void:
	var path := SCRATCH + "/pending.json"
	var h = HostScript.new(_book(), path)
	h.state.draft(LETTER, h.flags)
	h.state.dispatch(LETTER, h.flags)
	h.advance_day()
	check(h.save(), "save written")
	var r = HostScript.new(_book(), path)
	check(r.load_save() == "", "save reloads")
	check(r.day == 2 and r.state.status(LETTER) == "pending", "reloaded: day 2, still pending")
	check(r.state.dispatch(LETTER, r.flags) == "already_sent", "no re-dispatch after reload")
	r.advance_day()
	check(r.drop_box == [LETTER_REPLY], "reply arrives after reload on day 3")
	r.save()
	var r2 = HostScript.new(_book(), path)
	r2.load_save()
	r2.deliver_due()
	check(r2.drop_box == [LETTER_REPLY], "reloading after delivery does not deliver again")
	r2.open_from_drop_box(LETTER_REPLY)
	r2.save()
	var r3 = HostScript.new(_book(), path)
	r3.load_save()
	check(r3.drop_box.is_empty() and r3.state.status(LETTER) == "opened", "opened stays opened after reload")
	check(r3.flags.get("demo_knows_bindery", false), "flags from opening survive reload")


func _test_unconfirmed_delivery_survives_reload() -> void:
	var h = HostScript.new(_book())
	h.state.draft(LETTER, h.flags)
	h.state.dispatch(LETTER, h.flags)
	h.day = 3
	h.state.reach_checkpoint(3)  # the host asked but crashed before confirming
	check(h.state.status(LETTER) == "arriving", "delivery requested but unconfirmed")
	var data: Dictionary = h.to_dict()
	var r = HostScript.new(_book())
	check(r.from_dict(data) == "", "loads a save with an unconfirmed delivery")
	check(r.drop_box == [LETTER_REPLY] and r.state.status(LETTER) == "delivered", "unconfirmed delivery completed once on load")


func _test_bad_saves_refused() -> void:
	var h = HostScript.new(_book())
	h.state.draft(LETTER, h.flags)
	h.state.dispatch(LETTER, h.flags)
	var good: Dictionary = h.to_dict()
	var cases := {
		"wrong version": _with(good, ["version"], 99),
		"unknown request": _with(good, ["correspondence", "records"], {"req_forged": {"status": "opened", "order": 1, "dispatched_at": 1, "due_checkpoint": 2}}),
		"bad status": _with(good, ["correspondence", "records", LETTER, "status"], "answered"),
		"forged drop box": _with(good, ["drop_box"], ["book_demo_reply_secret"]),
		"day before checkpoint": _with(_with(good, ["correspondence", "checkpoint"], 5), ["day"], 2),
	}
	for name in cases:
		var r = HostScript.new(_book())
		check(r.from_dict(cases[name]) != "", "save refused: " + name)
		check(r.state.outgoing().is_empty() and r.day == 1, "refused save leaves state untouched: " + name)
	var r = HostScript.new(_book())
	check(r.from_dict("garbage") != "", "non-object save refused")


func _with(d: Dictionary, path: Array, value) -> Dictionary:
	var out: Dictionary = d.duplicate(true)
	var cur: Dictionary = out
	for i in path.size() - 1:
		cur = cur[path[i]]
	cur[path[-1]] = value
	return out


func _test_reply_relevant_later() -> void:
	var h = HostScript.new(_book())
	h.state.draft(LETTER, h.flags)
	h.state.dispatch(LETTER, h.flags)
	h.advance_day()
	h.advance_day()
	h.open_from_drop_box(LETTER_REPLY)
	check(h.state.visible_requests("rcp_demo_bindery", h.flags).size() == 1, "the registry reply makes the bindery reachable later")
	h.state.draft(HARBOUR_LETTER, h.flags)
	h.state.dispatch(HARBOUR_LETTER, h.flags)
	for i in 3:
		h.advance_day()
	h.open_from_drop_box("book_demo_reply_harbour_note")
	check(h.acknowledgements == ["ack_demo_pilot_books_visit"], "acknowledgement handed to the host once")
	h.read_again("book_demo_reply_harbour_note")
	check(h.acknowledgements.size() == 1, "reading again does not repeat the acknowledgement")


# --- the real scene ---

func _all_text(n: Node) -> String:
	var out := ""
	if n is Label or n is Button:
		out += n.text + "\n"
	if n is Control:
		out += n.tooltip_text + "\n"
	if n is TabContainer:
		for i in n.get_tab_count():
			out += n.get_tab_title(i) + "\n"
	for c in n.get_children():
		out += _all_text(c)
	return out


func _click(view: Control, node_name: String, times: int = 1) -> bool:
	var n := view.find_child(node_name, true, false) as Control
	if n == null or not n.is_visible_in_tree():
		return false
	var pos := n.get_global_rect().get_center()
	for i in times:
		for pressed in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = pressed
			e.position = pos
			e.global_position = pos
			root.push_input(e, true)
	await process_frame
	await process_frame
	await process_frame
	return true


func _make_view(path: String, fresh: bool) -> Control:
	ViewScript.save_path_default = path
	var view: Control = (load(SCENE) as PackedScene).instantiate()
	if fresh and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	root.add_child(view)
	await process_frame
	await process_frame
	return view


func _test_scene_acceptance_path() -> void:
	var path := SCRATCH + "/scene.json"
	var view := await _make_view(path, true)
	var text := _all_text(view)
	check(not text.contains("Harbour") and not text.contains("Bindery"), "day 1 shows no undiscovered correspondent")
	for r in view.book.requests:
		check(not text.contains(r.reply.document.body.left(30)), "no reply text before opening: " + r.id)
	check(await _click(view, "Recipient_rcp_demo_county_registry"), "click the registry")
	check(await _click(view, "Request_" + LETTER), "choose the request")
	check(view.find_child("Sheet", true, false) != null, "the letter is shown for review")
	check(view.host.state.outgoing().is_empty(), "choosing does not send")
	check(await _click(view, "Dispatch", 2), "double-click Post letter")
	check(view.host.state.outgoing().size() == 1 and view.host.state.status(LETTER) == "pending", "double click sends exactly once")
	check(view.find_child("Dispatch", true, false) == null, "no dispatch button once sent")
	await _click(view, "EndDay")
	check(view.host.day == 2 and view.host.drop_box.is_empty(), "day 2: letter pending, box empty")
	check(_all_text(view).contains("awaiting a reply"), "outgoing record says awaiting a reply")
	await _click(view, "Recipient_rcp_demo_harbour_master")
	await _click(view, "Request_" + TELEGRAM)
	check(_all_text(view).contains("TELEGRAM"), "telegram presentation shown")
	await _click(view, "Dispatch")
	check(view.host.state.outgoing().size() == 2, "telegram sent: two requests in flight")
	# Reload while pending, as a restart.
	view.queue_free()
	await process_frame
	view = await _make_view(path, false)
	check(view.host.day == 2 and view.host.state.outgoing().size() == 2, "restart keeps both pending requests")
	await _click(view, "EndDay")
	await _click(view, "EndDay")
	check(view.host.drop_box.size() == 2, "both replies arrive by day 3, exactly once")
	text = _all_text(view)
	check(text.contains("Open it") and not text.contains("Entry no. 41"), "replies sealed until opened")
	await _click(view, "Open_" + LETTER_REPLY, 2)
	check(view.reading == LETTER_REPLY and _all_text(view).contains("Entry no. 41"), "explicit opening shows the reply")
	check(view.host.flags.get("demo_knows_bindery", false), "the reply's information reaches the host")
	await _click(view, "CloseReader")
	check(view.find_child("Reader", true, false) == null, "reader closed")
	check(view.host.drop_box == [TELEGRAM_REPLY], "the telegram reply stays sealed in the box")
	check(_all_text(view).contains("Fenwick"), "the bindery is now a known correspondent")
	view.queue_free()
	await process_frame


func _test_narrow_landscape() -> void:
	var path := SCRATCH + "/narrow.json"
	root.size = Vector2i(800, 450)
	var view := await _make_view(path, true)
	var tabs := view.find_child("Tabs", true, false) as TabContainer
	check(tabs != null, "narrow landscape uses tabs")
	await _click(view, "Recipient_rcp_demo_county_registry")
	await _click(view, "Request_" + LETTER)
	await _click(view, "Dispatch")
	check(view.host.state.status(LETTER) == "pending", "sending works in narrow landscape")
	var visible := root.get_visible_rect()
	check(view.size.x <= visible.size.x + 0.5, "nothing widens the view past the window")
	var body := view.find_child("Body", true, false) as Control
	check(body.get_global_rect().end.x <= visible.end.x + 0.5 and body.get_global_rect().end.y <= visible.end.y + 0.5, "the body fits the window")
	check(root.content_scale_size == Vector2i(960, 540), "a short window uses the smaller base size")
	var dispatch_text := _all_text(view)
	check(dispatch_text.contains("Outgoing (1)"), "the outgoing tab counts the sent letter")
	root.size = Vector2i(1280, 800)
	await process_frame
	await process_frame
	check(view.find_child("Columns", true, false) != null, "wide window uses columns")
	view.queue_free()
	await process_frame


func _cleanup() -> void:
	var dir := ProjectSettings.globalize_path(SCRATCH)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + f)
	DirAccess.remove_absolute(dir)
