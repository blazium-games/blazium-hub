extends Window
## A separate OS window for one bug ticket or one crash group, opened from the
## Developer Dashboard. Several can be open at once, side by side with the Hub.
##
## Bug ticket: status actions, full report, attached log (with search), screenshot.
## Crash: stack trace as a table and as text, every reported field, copy/save.

signal record_changed(kind: String, record_id: String)

const HEADER_FONT := preload("res://assets/DMSans-ExtraBold.ttf")
const MediaCache := preload("res://scripts/gdscript/media_cache.gd")

const COLOR_BG := Color(0.105882, 0.0745098, 0.160784, 1)
const COLOR_CARD := Color(0.164706, 0.0784314, 0.207843, 0.85)
const COLOR_MUTED := Color(1, 1, 1, 0.65)
const COLOR_OPEN := Color(0.96, 0.62, 0.28)
const COLOR_FIXED := Color(0.42, 0.85, 0.55)
const COLOR_CLOSED := Color(0.65, 0.65, 0.72)
const SHOT_CACHE := "user://cache/bug_screenshots"

## Fields shown in the header or elsewhere, so the details table skips them.
const SKIP_FIELDS := ["title", "description", "body", "status", "uid", "id", "frames", "signature"]

var kind: String = "bug" # bug | crash
var game_uid: String = ""
var game_title: String = ""
var record: Dictionary = {}
var record_id: String = ""

var _status_chip: Label
var _title_label: Label
var _meta_label: Label
var _refresh_request := 0
var _status_label: Label
var _actions: HFlowContainer
var _tabs: TabContainer
var _details_grid: GridContainer
var _description: RichTextLabel
var _log_text: TextEdit
var _log_filter: LineEdit
var _log_lines: PackedStringArray = []
var _log_loaded := false
var _shot_rect: TextureRect
var _shot_note: Label
var _shot_url := ""
var _shot_loaded := false
var _stack_request := 0
var _stack_tree: Tree
var _stack_text: TextEdit
var _stack_data: Dictionary = {}
var _status_buttons: Dictionary = {}


static func window_key(p_kind: String, p_game_uid: String, p_id: String) -> String:
	return "%s:%s:%s" % [p_kind, p_game_uid, p_id]


static func record_id_of(r: Dictionary) -> String:
	return str(r.get("uid", r.get("id", "")))


func website_url() -> String:
	if game_uid.is_empty() or record_id.is_empty():
		return ""
	var base := "https://blazium.games/edit/" + game_uid.uri_encode()
	if kind == "bug":
		return base + "/bugs/" + record_id.uri_encode()
	var group: Variant = record.get("group_id", "")
	if group is String and not group.is_empty():
		return base + "/crashes/" + group.uri_encode() + "?report=" + record_id.uri_encode()
	return base + "/crashes?view=reports&code=" + record_id.uri_encode()


func _open_website() -> void:
	var url := website_url()
	if url.is_empty() or not HubSession.open_external_url(url):
		_set_status("Couldn't open this report in the browser.")


## Split "#0 Func() path/file.cpp:412" into [index, function, location].
static func parse_frame(line: String) -> Array:
	var s := line.strip_edges()
	var idx := ""
	if s.begins_with("#"):
		var sp := s.find(" ")
		if sp > 0:
			idx = s.substr(1, sp - 1)
			s = s.substr(sp + 1).strip_edges()
	var loc := ""
	var last_space := s.rfind(" ")
	if last_space > 0:
		var tail := s.substr(last_space + 1)
		if tail.contains(":") and (tail.contains("/") or tail.contains("\\") or tail.contains(".")):
			loc = tail
			s = s.substr(0, last_space).strip_edges()
	return [idx, s, loc]


static func bug_message(r: Dictionary) -> String:
	for key in ["message", "description", "body"]:
		var value: Variant = r.get(key)
		if value is String and not value.strip_edges().is_empty():
			return value.strip_edges()
	return ""


static func report_title(p_kind: String, r: Dictionary) -> String:
	var message := bug_message(r) if p_kind == "bug" else str(r.get("user_message", "")).strip_edges()
	var title := str(r.get("title", r.get("signature", ""))).strip_edges()
	if title.is_empty():
		title = message
	return record_id_of(r) if title.is_empty() else title.get_slice("\n", 0).strip_edges().left(120)


static func markdown_for(p_kind: String, r: Dictionary, p_game_title: String, extra: String) -> String:
	var lines := PackedStringArray()
	var title := report_title(p_kind, r)
	lines.append("## %s" % title)
	lines.append("")
	lines.append(Locale.fmt("- Game: %s", [p_game_title]))
	lines.append(Locale.fmt("- %s: %s", ["Ticket" if p_kind == "bug" else "Crash", record_id_of(r)]))
	for k in r.keys():
		if str(k) in SKIP_FIELDS or (p_kind == "bug" and k == "message"):
			continue
		lines.append(Locale.fmt("- %s: %s", [pretty_key(str(k)), value_text(r[k])]))
	if p_kind == "bug":
		lines.append(Locale.fmt("- Status: %s", [str(r.get("status", "open"))]))
		var desc := bug_message(r)
		if not desc.is_empty():
			lines.append("")
			lines.append(desc)
	if not extra.is_empty():
		lines.append("")
		lines.append("```")
		lines.append(extra)
		lines.append("```")
	return "\n".join(lines)


static func pretty_key(k: String) -> String:
	return k.replace("_", " ").capitalize()


static func value_text(v: Variant) -> String:
	match typeof(v):
		TYPE_ARRAY:
			return ", ".join(PackedStringArray((v as Array).map(func(x): return value_text(x))))
		TYPE_DICTIONARY:
			var parts := PackedStringArray()
			for k in (v as Dictionary).keys():
				parts.append("%s %s" % [str(k), value_text(v[k])])
			return ", ".join(parts)
		TYPE_FLOAT:
			var f := float(v)
			return str(int(f)) if is_equal_approx(f, roundf(f)) else "%.2f" % f
	return str(v)


func setup(p_kind: String, p_game_uid: String, p_game_title: String, p_record: Dictionary) -> void:
	kind = p_kind
	game_uid = p_game_uid
	game_title = p_game_title
	record = p_record.duplicate(true)
	record_id = record_id_of(record)
	# A real OS window, even though the Hub embeds its popups. Must be set while hidden;
	# the dashboard calls show() after adding it to the tree.
	visible = false
	# Movie Maker only records the Hub's own window, so recordings keep these inside it.
	force_native = Engine.get_write_movie_path().is_empty()


func _ready() -> void:
	wrap_controls = false
	min_size = Vector2i(560, 480)
	if size.x < 600:
		size = Vector2i(780, 640)
	transient = false
	exclusive = false
	unresizable = false
	close_requested.connect(queue_free)
	_build()
	_refresh_header()
	if kind == "bug":
		_fill_bug_details()
	else:
		_fill_crash_details()
		_load_stack()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		queue_free()


# --- Layout -------------------------------------------------------------------

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = COLOR_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	col.add_child(top)
	_status_chip = Label.new()
	_status_chip.add_theme_font_size_override("font_size", 13)
	_status_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_status_chip)
	_title_label = Label.new()
	_title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title_label.add_theme_font_override("font", HEADER_FONT)
	_title_label.add_theme_font_size_override("font_size", 22)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.custom_minimum_size = Vector2(200, 0)
	top.add_child(_title_label)

	_meta_label = Label.new()
	_meta_label.add_theme_color_override("font_color", COLOR_MUTED)
	_meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_meta_label.custom_minimum_size = Vector2(200, 0)
	col.add_child(_meta_label)

	_actions = HFlowContainer.new()
	_actions.add_theme_constant_override("h_separation", 8)
	_actions.add_theme_constant_override("v_separation", 6)
	col.add_child(_actions)
	if kind == "bug":
		for st in [["Mark fixed", "fixed"], ["Unidentified", "unidentified"], ["Close", "closed"], ["Reopen", "open"]]:
			var b := _action(str(st[0]), _change_status.bind(str(st[1])))
			_status_buttons[str(st[1])] = b
		_action("Copy as Markdown", _copy_markdown)
		_action("Copy ticket ID", _copy_text.bind(record_id, "Copied the ticket ID."))
	else:
		_action("Copy stack trace", _copy_stack)
		_action("Copy as Markdown", _copy_markdown)
		_action("Save report…", _save_report)
		_action("Copy crash ID", _copy_text.bind(record_id, "Copied the crash ID."))
	_action("View on website", _open_website)
	_action("Refresh", _refresh)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_changed.connect(_on_tab_changed)
	col.add_child(_tabs)
	if kind == "bug":
		_tabs.add_child(_build_report_tab())
		_tabs.add_child(_build_log_tab())
		_tabs.add_child(_build_screenshot_tab())
	else:
		_tabs.add_child(_build_stack_tab())
		_tabs.add_child(_build_details_tab("Details"))

	_status_label = Label.new()
	_status_label.add_theme_color_override("font_color", COLOR_MUTED)
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status_label.clip_text = true
	col.add_child(_status_label)


func _action(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(cb)
	_actions.add_child(b)
	return b


func _card() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_CARD
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(14)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _build_report_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Report"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 12)
	scroll.add_child(col)
	var desc_card := _card()
	col.add_child(desc_card)
	_description = RichTextLabel.new()
	_description.fit_content = true
	_description.selection_enabled = true
	_description.bbcode_enabled = false
	_description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_card.add_child(_description)
	col.add_child(_build_details_grid())
	return scroll


func _build_details_tab(tab_name: String) -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = tab_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	col.add_child(_build_details_grid())
	return scroll


func _build_details_grid() -> Control:
	var card := _card()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details_grid = GridContainer.new()
	_details_grid.columns = 2
	_details_grid.add_theme_constant_override("h_separation", 18)
	_details_grid.add_theme_constant_override("v_separation", 6)
	card.add_child(_details_grid)
	return card


func _build_log_tab() -> Control:
	var col := VBoxContainer.new()
	col.name = "Attached log"
	col.add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	_log_filter = LineEdit.new()
	_log_filter.placeholder_text = "Filter log lines"
	_log_filter.clear_button_enabled = true
	_log_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_filter.custom_minimum_size = Vector2(140, 0)
	_log_filter.text_changed.connect(func(_t): _apply_log_filter())
	row.add_child(_log_filter)
	var copy_btn := Button.new()
	copy_btn.text = "Copy log"
	copy_btn.pressed.connect(func(): _copy_text("\n".join(_log_lines), "Copied the log."))
	row.add_child(copy_btn)
	var save_btn := Button.new()
	save_btn.text = "Save…"
	save_btn.pressed.connect(func(): _save_text("\n".join(_log_lines), "%s_log.txt" % record_id))
	row.add_child(save_btn)
	_log_text = TextEdit.new()
	_log_text.editable = false
	_log_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_text.placeholder_text = "Loading the attached log…"
	col.add_child(_log_text)
	return col


func _build_screenshot_tab() -> Control:
	var col := VBoxContainer.new()
	col.name = "Screenshot"
	col.add_theme_constant_override("separation", 8)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	col.add_child(row)
	var open_btn := Button.new()
	open_btn.text = "Open in browser"
	open_btn.pressed.connect(func():
		if _shot_url.is_empty():
			_set_status("This ticket has no screenshot.")
		elif HubSession.open_external_url(_shot_url):
			_set_status("Opened the screenshot in your browser.")
		else:
			_set_status("This screenshot link can't be opened from the Hub."))
	row.add_child(open_btn)
	var copy_btn := Button.new()
	copy_btn.text = "Copy link"
	copy_btn.pressed.connect(func(): _copy_text(_shot_url, "Copied the screenshot link."))
	row.add_child(copy_btn)
	_shot_note = Label.new()
	_shot_note.text = "Loading the screenshot…"
	_shot_note.add_theme_color_override("font_color", COLOR_MUTED)
	col.add_child(_shot_note)
	_shot_rect = TextureRect.new()
	_shot_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shot_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_shot_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_shot_rect.custom_minimum_size = Vector2(0, 100)
	col.add_child(_shot_rect)
	return col


func _build_stack_tab() -> Control:
	var col := VSplitContainer.new()
	col.name = "Stack trace"
	_stack_tree = Tree.new()
	_stack_tree.columns = 3
	_stack_tree.hide_root = true
	_stack_tree.column_titles_visible = true
	_stack_tree.select_mode = Tree.SELECT_ROW
	_stack_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stack_tree.custom_minimum_size = Vector2(0, 110)
	for i in 3:
		_stack_tree.set_column_title(i, ["#", "Function", "Where"][i])
		_stack_tree.set_column_expand(i, i != 0)
		_stack_tree.set_column_clip_content(i, true)
	_stack_tree.set_column_custom_minimum_width(0, 44)
	_stack_tree.set_column_expand_ratio(1, 3)
	_stack_tree.set_column_expand_ratio(2, 2)
	_stack_tree.item_activated.connect(func():
		var it := _stack_tree.get_selected()
		if it != null:
			_copy_text(str(it.get_metadata(0)), "Copied that frame."))
	col.add_child(_stack_tree)
	_stack_text = TextEdit.new()
	_stack_text.editable = false
	_stack_text.custom_minimum_size = Vector2(0, 80)
	_stack_text.placeholder_text = "Loading the stack trace…"
	col.add_child(_stack_text)
	return col


# --- Content ------------------------------------------------------------------

func _refresh_header() -> void:
	var title_text := report_title(kind, record)
	_title_label.text = title_text
	if kind == "bug":
		var st := str(record.get("status", "open")).to_lower()
		title = Locale.fmt("Bug: %s — %s", [title_text, game_title])
		_status_chip.text = Locale.fmt(" %s ", [st.capitalize()])
		_status_chip.add_theme_color_override("font_color", {"open": COLOR_OPEN, "fixed": COLOR_FIXED}.get(st, COLOR_CLOSED))
		_meta_label.text = Locale.fmt("%s  ·  reported by %s on %s  ·  %s", [
			record_id, str(record.get("reporter", "a player")), str(record.get("created_at", "")), game_title])
		for k in _status_buttons:
			(_status_buttons[k] as Button).visible = k != st
	else:
		title = Locale.fmt("Crash: %s — %s", [title_text, game_title])
		_status_chip.text = Locale.fmt(" %s× ", [str(record.count)]) if record.has("count") else " Report "
		_status_chip.add_theme_color_override("font_color", COLOR_OPEN)
		var seen := str(record.get("timestamp", record.get("last_seen", record.get("created_at", ""))))
		_meta_label.text = Locale.fmt("%s  ·  build %s  ·  last seen %s  ·  %s", [
			record_id, str(record.get("build_id", "?")), seen, game_title])


func _fill_bug_details() -> void:
	var desc := bug_message(record)
	_description.text = desc if not desc.is_empty() else "The player didn't write a description."
	_fill_grid(record)


func _fill_crash_details() -> void:
	var merged := record.duplicate(true)
	for k in _stack_data.keys():
		if str(k) != "frames":
			merged[k] = _stack_data[k]
	_fill_grid(merged)


func _fill_grid(d: Dictionary) -> void:
	for c in _details_grid.get_children():
		c.queue_free()
	var added := 0
	for k in d.keys():
		if str(k) in SKIP_FIELDS or (kind == "bug" and k == "message"):
			continue
		var key := Label.new()
		key.text = pretty_key(str(k))
		key.add_theme_color_override("font_color", COLOR_MUTED)
		key.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_details_grid.add_child(key)
		var val := Label.new()
		val.text = value_text(d[k])
		val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		val.custom_minimum_size = Vector2(120, 0)
		_details_grid.add_child(val)
		added += 1
	if added == 0:
		var none := Label.new()
		none.text = "No other details were reported."
		none.add_theme_color_override("font_color", COLOR_MUTED)
		_details_grid.add_child(none)


func _api(method: int, path: String, body: Variant = null) -> Dictionary:
	return await HubSession.api_request_async(method, path, body)


func _base() -> String:
	return "/private/games/%s/%s/%s" % [game_uid, "bugs" if kind == "bug" else "crashes", record_id]


func _on_tab_changed(tab: int) -> void:
	if kind != "bug":
		return
	var tab_name := _tabs.get_tab_control(tab).name
	if tab_name == "Attached log" and not _log_loaded:
		_load_log()
	elif tab_name == "Screenshot" and not _shot_loaded:
		_load_screenshot()


static func log_chunk(data: Variant) -> String:
	if data is Dictionary:
		data = data.get("text", data.get("lines", []))
	if data is Array:
		return "\n".join(PackedStringArray(data))
	return data if data is String else ""


var _log_request := 0


func _load_log() -> void:
	_log_loaded = true
	_log_request += 1
	var request := _log_request
	var offset := 0
	var chunks := PackedStringArray()
	var error := ""
	# Offsets are byte positions. A page may end in the middle of a line.
	while true:
		var path := _base() + "/log"
		if offset > 0:
			path += "?offset=%d" % offset
		var res := await _api(HTTPClient.METHOD_GET, path)
		if not is_inside_tree() or request != _log_request:
			return
		if not res.get("ok", false):
			error = str(res.get("error", "unknown error"))
			break
		var data: Variant = res.get("data")
		chunks.append(log_chunk(data))
		if not data is Dictionary or not data.has("next_offset"):
			break
		var next := int(data.next_offset)
		if next <= offset or chunks.size() >= 64:
			error = "Incomplete log. Refresh to try again."
			break
		offset = next
	var text := "".join(chunks)
	_log_lines = text.split("\n") if not text.is_empty() else PackedStringArray()
	_log_text.placeholder_text = "This ticket has no attached log." if text.is_empty() else ""
	_apply_log_filter()
	if not error.is_empty():
		_log_loaded = false
		_log_text.placeholder_text = "Couldn't load the log: " + error
		_set_status("Log incomplete: " + error)


func _apply_log_filter() -> void:
	var q := _log_filter.text.strip_edges().to_lower()
	if q.is_empty():
		_log_text.text = "\n".join(_log_lines)
		return
	var shown := PackedStringArray()
	for l in _log_lines:
		if l.to_lower().contains(q):
			shown.append(l)
	_log_text.text = "\n".join(shown)
	_set_status(Locale.fmt("%d of %d log lines match.", [shown.size(), _log_lines.size()]))


func _load_screenshot() -> void:
	_shot_loaded = true
	var res := await _api(HTTPClient.METHOD_GET, _base() + "/screenshot")
	if not is_inside_tree():
		return
	var data: Variant = res.get("data", {})
	_shot_url = str(data.get("url", "")) if typeof(data) == TYPE_DICTIONARY else ""
	if _shot_url.is_empty():
		_shot_note.text = "This ticket has no screenshot."
		return
	var tex := MediaCache.load_cached(SHOT_CACHE, _shot_url)
	if tex == null:
		tex = await MediaCache.fetch(self, SHOT_CACHE, _shot_url, 1920)
	if not is_inside_tree():
		return
	if tex == null:
		_shot_note.text = "The screenshot can't be shown here. Use Open in browser."
		return
	_shot_note.text = Locale.fmt("%d × %d", [tex.get_width(), tex.get_height()])
	_shot_rect.texture = tex


func _load_stack() -> void:
	_stack_request += 1
	var request := _stack_request
	_stack_data = {}
	_stack_text.text = ""
	_stack_tree.clear()
	_stack_text.placeholder_text = "Loading the stack trace…"
	var res := await _api(HTTPClient.METHOD_GET, _base() + "/stack")
	if not is_inside_tree() or request != _stack_request:
		return
	if not bool(res.get("ok", false)):
		_stack_text.placeholder_text = Locale.fmt("Couldn't load the stack trace: %s", [str(res.get("error", "unknown error"))])
		return
	var data: Variant = res.get("data", {})
	if data is String:
		data = Array(data.replace("\r\n", "\n").split("\n", false))
	_stack_data = data if typeof(data) == TYPE_DICTIONARY else {"frames": data}
	var frames: Array = _stack_data.get("frames", []) if typeof(_stack_data.get("frames")) == TYPE_ARRAY else []
	var root := _stack_tree.create_item()
	var text := PackedStringArray()
	for f in frames:
		var line := str(f) if typeof(f) != TYPE_DICTIONARY else Locale.fmt("#%s %s %s", [
			str(f.get("index", "")), str(f.get("function", "")), str(f.get("location", f.get("file", "")))])
		text.append(line)
		var parts := parse_frame(line)
		var it := _stack_tree.create_item(root)
		for i in 3:
			it.set_text(i, str(parts[i]))
			it.set_tooltip_text(i, line)
		it.set_metadata(0, line)
		if str(parts[2]).begins_with("res://"):
			it.set_custom_color(1, Color(0.85, 0.7, 1.0))
	_stack_text.text = "\n".join(text)
	if frames.is_empty():
		_stack_text.placeholder_text = "No stack frames were reported for this crash."
	_fill_crash_details()


# --- Actions ------------------------------------------------------------------

func _set_status(msg: String) -> void:
	if _status_label != null:
		_status_label.text = msg


func _copy_text(text: String, msg: String) -> void:
	if text.is_empty():
		_set_status("Nothing to copy yet.")
		return
	DisplayServer.clipboard_set(text)
	_set_status(msg)


func _copy_stack() -> void:
	_copy_text(_stack_text.text, "Copied the stack trace.")


func _copy_markdown() -> void:
	var extra := _stack_text.text if kind == "crash" else "\n".join(_log_lines)
	_copy_text(markdown_for(kind, record, game_title, extra), "Copied as Markdown, ready to paste into an issue.")


func _save_report() -> void:
	_save_text(markdown_for(kind, record, game_title, _stack_text.text), "%s_crash.md" % record_id)


func _save_text(text: String, file_name: String) -> void:
	if text.is_empty():
		_set_status("Nothing to save yet.")
		return
	var dlg := FileDialog.new()
	dlg.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.use_native_dialog = true
	dlg.current_file = file_name.validate_filename()
	dlg.file_selected.connect(func(path: String):
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			_set_status(Locale.fmt("Couldn't save to %s.", [path]))
		else:
			f.store_string(text)
			f.close()
			_set_status(Locale.fmt("Saved to %s.", [path]))
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered_ratio(0.6)


func _change_status(next_status: String) -> void:
	for b in _status_buttons.values():
		(b as Button).disabled = true
	_set_status("Saving…")
	var res := await _api(HTTPClient.METHOD_PUT, _base(), {"status": next_status})
	if not is_inside_tree():
		return
	for b in _status_buttons.values():
		(b as Button).disabled = false
	if not bool(res.get("ok", false)):
		_set_status(Locale.fmt("Couldn't change the status: %s", [str(res.get("error", "unknown error"))]))
		return
	_refresh_request += 1
	record["status"] = next_status
	_refresh_header()
	_set_status({"fixed": "Marked fixed.", "closed": "Ticket closed.", "unidentified": "Marked unidentified.", "open": "Ticket reopened."}.get(next_status, "Saved."))
	record_changed.emit(kind, record_id)


func _refresh() -> void:
	_refresh_request += 1
	var request := _refresh_request
	_set_status("Refreshing…")
	var res := await _api(HTTPClient.METHOD_GET, _base())
	if not is_inside_tree() or request != _refresh_request:
		return
	var row: Variant = res.get("data")
	if kind == "bug" and row is Dictionary:
		row = row.get("bug")
	if not res.get("ok", false) or not row is Dictionary or record_id_of(row) != record_id:
		_set_status("Couldn't refresh this report. Showing the previous details.")
		return
	record = row.duplicate(true)
	_refresh_header()
	if kind == "bug":
		_fill_bug_details()
		if _log_loaded:
			_load_log()
	else:
		_fill_crash_details()
		_load_stack()
	_set_status("Report details refreshed.")
