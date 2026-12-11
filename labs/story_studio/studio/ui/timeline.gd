class_name StudioTimeline
extends Control
## The overview: days across, each split into day and night, one row per item, grouped
## into lanes. A solid card marks the earliest moment the preview saw the item happen
## (an occurrence), be offered (an inquiry, drawn as a bar to the earliest moment it can
## be resolved) or begin (a chapter); dots mark every other moment it was seen. Fixed-
## calendar items are "scheduled", items waiting on facts "conditional"; provisional
## items are dashed and orange. Click a card to edit it, a column head to list what can
## happen then.

signal cell_chosen(day: int, phase: String)
signal item_chosen(id: String)

const GUTTER := 220.0
const COLUMN := 62.0
const HEADER := 44.0
const ROW := 24.0
const LANE_GAP := 22.0
const LANES := [
	["chapter", "Chapters (provisional)"],
	["scheduled", "Scheduled occurrences (calendar only)"],
	["conditional", "Conditional occurrences (wait on facts)"],
	["case", "Inquiries (offered → earliest resolvable)"],
	["conversation", "Calls and encounters (pending)"],
]
const INK := Color(0.9, 0.88, 0.82)
const MUTED := Color(0.55, 0.55, 0.53)
const SCHEDULED := Color(0.38, 0.6, 0.85)
const CONDITIONAL := Color(0.55, 0.75, 0.45)
const INQUIRY := Color(0.78, 0.6, 0.85)
const CHAPTER := Color(0.85, 0.75, 0.45)
const PENDING := Color(0.9, 0.6, 0.2)
const ERROR := Color(0.92, 0.38, 0.33)

var host: Object
var days := 6
var selected_day := 0
var selected_phase := ""
var highlight_id := ""
var chapter_filter := ""
## [{"id", "lane", "row", "rect", "label", ...}]
var _rows: Array[Dictionary] = []
var _font: Font


func _init(app: Object) -> void:
	host = app
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = ThemeDB.fallback_font


func refresh() -> void:
	_rows.clear()
	var report: StudioValidator.Report = host.report
	if report == null or report.explorer == null:
		queue_redraw()
		return
	var explorer := report.explorer
	days = explorer.horizon + 1
	var lanes := {}
	for lane: Array in LANES:
		lanes[lane[0]] = []
	for n in report.campaign.chapters:
		lanes["chapter"].append(n)
	for n in report.campaign.events:
		lanes["conditional" if StudioConditions.is_conditional(n.condition) else "scheduled"].append(n)
	for n in report.campaign.cases:
		lanes["case"].append(n)
	for n in report.campaign.conversations:
		lanes["conversation"].append(n)
	var y := HEADER + 8.0
	for lane: Array in LANES:
		var items: Array = lanes[lane[0]]
		if items.is_empty():
			continue
		_rows.append({"title": lane[1], "y": y})
		y += LANE_GAP
		for n: StudioCampaign.Item in items:
			_rows.append({"id": n.id, "lane": lane[0], "y": y, "item": n})
			y += ROW
		y += 6.0
	custom_minimum_size = Vector2(GUTTER + days * 2 * COLUMN + 20, y + 20)
	queue_redraw()


func _cell_x(day: int, phase: String) -> float:
	return GUTTER + ((day - 1) * 2 + (1 if phase == "night" else 0)) * COLUMN


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.11, 0.115, 0.125))
	var height := size.y
	for day in range(1, days + 1):
		for phase in ["day", "night"]:
			var x := _cell_x(day, phase)
			var shade := Color(1, 1, 1, 0.025) if phase == "day" else Color(0.2, 0.25, 0.5, 0.12)
			if day == selected_day and phase == selected_phase:
				shade = Color(0.95, 0.8, 0.4, 0.13)
			draw_rect(Rect2(x, 0, COLUMN, height), shade)
			draw_line(Vector2(x, HEADER - 16), Vector2(x, height), Color(1, 1, 1, 0.05 if phase == "night" else 0.12))
			_text(Vector2(x + 6, HEADER - 4), "☀ day" if phase == "day" else "☾ night", MUTED, 11)
		_text(Vector2(_cell_x(day, "day") + 6, 18), "Day %d" % day, INK, 14)
	draw_line(Vector2(0, HEADER), Vector2(size.x, HEADER), Color(1, 1, 1, 0.18))
	var report: StudioValidator.Report = host.report
	if report == null or report.explorer == null:
		_text(Vector2(16, HEADER + 30), "Validating…", MUTED, 13)
		return
	var explorer := report.explorer
	for row in _rows:
		if row.has("title"):
			_text(Vector2(10, row["y"] + 15), row["title"], Color(0.92, 0.86, 0.72), 13)
			draw_line(Vector2(10, row["y"] + 19), Vector2(size.x - 10, row["y"] + 19), Color(1, 1, 1, 0.06))
			continue
		var n: StudioCampaign.Item = row["item"]
		var y: float = row["y"]
		var pending: bool = host.is_pending(n.id)
		var faded := not chapter_filter.is_empty() and n.chapter != chapter_filter and n.kind != "chapter" \
			and not (n.kind == "chapter" and n.id == chapter_filter)
		var alpha := 0.35 if faded else 1.0
		var colour: Color = _lane_colour(row["lane"])
		if pending:
			colour = PENDING
		var worst: String = host.worst_severity(n.id)
		var label_colour := ERROR if worst == "error" else (INK if n.source == "workspace" else MUTED)
		if n.id == highlight_id:
			draw_rect(Rect2(0, y, size.x, ROW), Color(0.95, 0.8, 0.4, 0.09))
		var name := n.label if not n.label.is_empty() else n.id
		if n.source == "game":
			name = "(game) " + name
		_text(Vector2(14, y + 16), _fit(name, GUTTER - 22), Color(label_colour, alpha), 12)
		var seen: Dictionary = explorer.cells.get(n.id, {})
		for cell: String in seen:
			var parts := cell.split(":")
			var cx := _cell_x(int(parts[0]), parts[1]) + COLUMN / 2
			draw_circle(Vector2(cx, y + ROW / 2), 3.0, Color(colour, 0.45 * alpha))
		if not explorer.earliest.has(n.id):
			var never := "never seen in the preview" + ("" if explorer.complete else " (preview incomplete)")
			if worst == "error":
				never = "cannot happen (see diagnostics)"
			_text(Vector2(GUTTER + 6, y + 16), never, Color(ERROR if worst == "error" else MUTED, alpha), 11)
			row["rect"] = Rect2(GUTTER, y + 2, 230, ROW - 4)
			continue
		var first: Array = explorer.earliest[n.id]
		var start_x := _cell_x(int(first[0]), str(first[1])) + 3
		var end_x := start_x + COLUMN - 6
		if row["lane"] == "case":
			if explorer.earliest_resolved.has(n.id):
				var done: Array = explorer.earliest_resolved[n.id]
				end_x = maxf(end_x, _cell_x(int(done[0]), str(done[1])) + COLUMN - 3)
			else:
				end_x = _cell_x(days, "night") + COLUMN - 3
		elif row["lane"] == "chapter":
			var index := report.campaign.chapters.find(n)
			end_x = _cell_x(days, "night") + COLUMN - 3
			if index >= 0 and index + 1 < report.campaign.chapters.size():
				var next_id := report.campaign.chapters[index + 1].id
				if explorer.earliest.has(next_id):
					var next: Array = explorer.earliest[next_id]
					end_x = _cell_x(int(next[0]), str(next[1])) - 3
		var rect := Rect2(start_x, y + 3, maxf(end_x - start_x, 20), ROW - 6)
		row["rect"] = rect
		var fill := Color(colour, (0.28 if pending else 0.5) * alpha)
		draw_rect(rect, fill)
		if pending:
			_dashed(rect, Color(PENDING, alpha))
		else:
			draw_rect(rect, Color(colour, alpha), false, 1.0)
		if n.id == highlight_id:
			draw_rect(rect.grow(2), Color(1, 0.9, 0.5), false, 2.0)
		var caption := _caption(n, row["lane"])
		_text(rect.position + Vector2(5, 13), _fit(caption, maxf(rect.size.x - 8, 60)), Color(INK, alpha), 11)


func _caption(n: StudioCampaign.Item, lane: String) -> String:
	match lane:
		"case":
			var report: StudioValidator.Report = host.report
			if not report.explorer.earliest_resolved.has(n.id):
				return "offered · not resolvable in the preview"
			return "offered → resolvable"
		"chapter":
			return n.label
	var condition := StudioConditions.describe(n.condition, Callable(host, "name_of"))
	return condition


func _lane_colour(lane: String) -> Color:
	match lane:
		"scheduled":
			return SCHEDULED
		"conditional":
			return CONDITIONAL
		"case":
			return INQUIRY
		"chapter":
			return CHAPTER
	return PENDING


func _dashed(rect: Rect2, colour: Color) -> void:
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in 4:
		draw_dashed_line(corners[i], corners[(i + 1) % 4], colour, 1.0, 4.0)


func _text(at: Vector2, text: String, colour: Color, font_size: int) -> void:
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)


func _fit(text: String, width: float) -> String:
	if _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x <= width:
		return text
	var out := text
	while out.length() > 3 and _font.get_string_size(out + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x > width:
		out = out.substr(0, out.length() - 1)
	return out + "…"


func _row_at(at: Vector2) -> Dictionary:
	for row in _rows:
		if row.has("id") and at.y >= row["y"] and at.y < row["y"] + ROW:
			return row
	return {}


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var at: Vector2 = event.position
		if at.y < HEADER and at.x >= GUTTER:
			var index := int((at.x - GUTTER) / COLUMN)
			selected_day = index / 2 + 1
			selected_phase = "day" if index % 2 == 0 else "night"
			queue_redraw()
			cell_chosen.emit(selected_day, selected_phase)
			accept_event()
			return
		var row := _row_at(at)
		if not row.is_empty():
			if at.x >= GUTTER:
				var index := int((at.x - GUTTER) / COLUMN)
				selected_day = index / 2 + 1
				selected_phase = "day" if index % 2 == 0 else "night"
				cell_chosen.emit(selected_day, selected_phase)
			highlight_id = row["id"]
			queue_redraw()
			item_chosen.emit(row["id"])
			accept_event()


func _get_tooltip(at: Vector2) -> String:
	var row := _row_at(at)
	if row.is_empty():
		if at.y < HEADER and at.x >= GUTTER:
			return "Click to list what can happen then."
		return ""
	var n: StudioCampaign.Item = row["item"]
	return "%s\n%s\n%s" % [n.label, n.id, host.when_text(n.id)]
