extends VBoxContainer
## Developer Dashboard per linked Blazium Games title:
## - Listing lint, channels & builds (+ rollback)
## - Crash groups, symbolicated stacktraces (copyable), private dump links
## - Actionable bug tickets (view screenshot/log, mark fixed/closed/open)
## - Analytics, schemas & usage, achievements/stats, SAPI status
## - Deep links to Store Page, Web Dashboard, Deploy Keys, and Payouts

var _games: Array = []
var _game_uid: String = ""
var _selected_bug_uid: String = ""
var _selected_crash_uid: String = ""

var _game_option: OptionButton
var _status_label: Label
var _tabs: TabContainer
var _overview_text: TextEdit
var _crashes_list: ItemList
var _crash_stack_text: TextEdit
var _bugs_list: ItemList
var _bug_detail_text: TextEdit
var _analytics_text: TextEdit


func _ready() -> void:
	if HubSelfTest != null and HubSelfTest.active:
		return
	add_theme_constant_override("separation", 10)
	_build_ui()


func _build_ui() -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = "Game:"
	top.add_child(lbl)
	_game_option = OptionButton.new()
	_game_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_game_option.item_selected.connect(_on_game_selected)
	top.add_child(_game_option)
	var refresh_btn := Button.new()
	refresh_btn.text = "Refresh"
	refresh_btn.pressed.connect(reload)
	top.add_child(refresh_btn)
	for link_def in [
		["Web Dashboard", "https://blazium.games/dashboard"],
		["Deploy Keys", "https://blazium.games/dashboard/deploy-keys"],
		["Payouts", "https://blazium.games/dashboard/earnings"],
	]:
		var b := Button.new()
		b.text = link_def[0]
		var target_url: String = link_def[1]
		b.pressed.connect(func():
			if HubSession:
				HubSession.open_external_url(target_url))
		top.add_child(b)
	add_child(top)

	_status_label = Label.new()
	_status_label.text = "Sign in to view your Blazium Games Developer Dashboard."
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status_label)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_tabs)

	# Overview / Lint / Channels / Builds
	_overview_text = TextEdit.new()
	_overview_text.name = "Overview & Channels"
	_overview_text.editable = false
	_tabs.add_child(_overview_text)

	# Crashes tab
	var crash_tab := VBoxContainer.new()
	crash_tab.name = "Crashes"
	crash_tab.add_theme_constant_override("separation", 8)
	_tabs.add_child(crash_tab)
	_crashes_list = ItemList.new()
	_crashes_list.custom_minimum_size = Vector2(0, 140)
	_crashes_list.item_selected.connect(_on_crash_selected)
	crash_tab.add_child(_crashes_list)
	var c_row := HBoxContainer.new()
	var copy_stack_btn := Button.new()
	copy_stack_btn.text = "Copy Stacktrace"
	copy_stack_btn.pressed.connect(func():
		DisplayServer.clipboard_set(_crash_stack_text.text)
		_status_label.text = "Copied crash stacktrace to clipboard.")
	c_row.add_child(copy_stack_btn)
	crash_tab.add_child(c_row)
	_crash_stack_text = TextEdit.new()
	_crash_stack_text.editable = false
	_crash_stack_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	crash_tab.add_child(_crash_stack_text)

	# Bug Tickets tab
	var bugs_tab := VBoxContainer.new()
	bugs_tab.name = "Bug Tickets"
	bugs_tab.add_theme_constant_override("separation", 8)
	_tabs.add_child(bugs_tab)
	_bugs_list = ItemList.new()
	_bugs_list.custom_minimum_size = Vector2(0, 140)
	_bugs_list.item_selected.connect(_on_bug_selected)
	bugs_tab.add_child(_bugs_list)
	var b_row := HBoxContainer.new()
	b_row.add_theme_constant_override("separation", 8)
	for st_action in [["Mark Fixed", "fixed"], ["Close Ticket", "closed"], ["Reopen", "open"]]:
		var btn := Button.new()
		btn.text = st_action[0]
		var next_st: String = st_action[1]
		btn.pressed.connect(func(): _update_bug_status(next_st))
		b_row.add_child(btn)
	var log_btn := Button.new()
	log_btn.text = "Load Attached Log"
	log_btn.pressed.connect(_load_bug_log)
	b_row.add_child(log_btn)
	var shot_btn := Button.new()
	shot_btn.text = "Open Screenshot"
	shot_btn.pressed.connect(_open_bug_screenshot)
	b_row.add_child(shot_btn)
	bugs_tab.add_child(b_row)
	_bug_detail_text = TextEdit.new()
	_bug_detail_text.editable = false
	_bug_detail_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bugs_tab.add_child(_bug_detail_text)

	# Analytics, Achievements, Stats & SAPI tab
	_analytics_text = TextEdit.new()
	_analytics_text.name = "Analytics & SAPI"
	_analytics_text.editable = false
	_tabs.add_child(_analytics_text)


func reload() -> void:
	_game_option.clear()
	_games.clear()
	if HubSession == null or not HubSession.is_authenticated():
		_status_label.text = "Sign in to Blazium Games to access the Developer Dashboard."
		return
	_status_label.text = "Loading games…"
	var res: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games")
	if not bool(res.get("ok", false)):
		_status_label.text = "Could not load games: %s" % str(res.get("error", ""))
		return
	var data: Variant = res.get("data", [])
	var items: Array = data if typeof(data) == TYPE_ARRAY else (data.get("games", []) if typeof(data) == TYPE_DICTIONARY else [])
	for g in items:
		if typeof(g) != TYPE_DICTIONARY:
			continue
		var uid := str(g.get("uid", g.get("id", ""))).strip_edges()
		var nm := str(g.get("title", g.get("name", uid)))
		if uid.is_empty():
			continue
		_games.append({"uid": uid, "name": nm})
		_game_option.add_item("%s (%s)" % [nm, uid])
	if _games.is_empty():
		_status_label.text = "No games on this account yet."
		return
	_game_option.select(0)
	_on_game_selected(0)


func _on_game_selected(idx: int) -> void:
	if idx < 0 or idx >= _games.size():
		return
	_game_uid = str(_games[idx]["uid"])
	_status_label.text = "Loading dashboard for %s…" % _games[idx]["name"]
	await _load_overview()
	await _load_crashes()
	await _load_bugs()
	await _load_analytics()
	_status_label.text = "Loaded dashboard for %s." % _games[idx]["name"]


func _load_overview() -> void:
	var lint: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games/%s/lint" % _game_uid)
	var chans: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games/%s/channels" % _game_uid)
	var builds: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games/%s/builds" % _game_uid)
	_overview_text.text = "=== Listing Lint ===\n%s\n\n=== Channels ===\n%s\n\n=== Builds ===\n%s" % [
		JSON.stringify(lint.get("data", {}), "  "),
		JSON.stringify(chans.get("data", {}), "  "),
		JSON.stringify(builds.get("data", {}), "  "),
	]


func _load_crashes() -> void:
	_crashes_list.clear()
	_crash_stack_text.text = ""
	var res: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games/%s/crashes" % _game_uid)
	if not bool(res.get("ok", false)):
		return
	var data: Variant = res.get("data", [])
	var items: Array = data if typeof(data) == TYPE_ARRAY else (data.get("crashes", []) if typeof(data) == TYPE_DICTIONARY else [])
	for c in items:
		if typeof(c) != TYPE_DICTIONARY:
			continue
		var cid := str(c.get("uid", c.get("id", "")))
		var idx := _crashes_list.add_item("%s  ·  build=%s  ·  %s" % [cid, str(c.get("build_id", "")), str(c.get("created_at", ""))])
		_crashes_list.set_item_metadata(idx, cid)


func _on_crash_selected(idx: int) -> void:
	_selected_crash_uid = str(_crashes_list.get_item_metadata(idx))
	if _selected_crash_uid.is_empty():
		return
	var res: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games/%s/crashes/%s/stack" % [_game_uid, _selected_crash_uid])
	_crash_stack_text.text = JSON.stringify(res.get("data", {}), "  ") if bool(res.get("ok", false)) else str(res.get("error", ""))


func _load_bugs() -> void:
	_bugs_list.clear()
	_bug_detail_text.text = ""
	var res: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games/%s/bugs" % _game_uid)
	if not bool(res.get("ok", false)):
		return
	var data: Variant = res.get("data", [])
	var items: Array = data if typeof(data) == TYPE_ARRAY else (data.get("bugs", []) if typeof(data) == TYPE_DICTIONARY else [])
	for b in items:
		if typeof(b) != TYPE_DICTIONARY:
			continue
		var buid := str(b.get("uid", b.get("id", "")))
		var idx := _bugs_list.add_item("[%s] %s" % [str(b.get("status", "open")), str(b.get("title", buid))])
		_bugs_list.set_item_metadata(idx, b)


func _on_bug_selected(idx: int) -> void:
	var b: Variant = _bugs_list.get_item_metadata(idx)
	if typeof(b) != TYPE_DICTIONARY:
		return
	_selected_bug_uid = str(b.get("uid", b.get("id", "")))
	_bug_detail_text.text = JSON.stringify(b, "  ")


func _update_bug_status(next_status: String) -> void:
	if _selected_bug_uid.is_empty() or _game_uid.is_empty():
		return
	var res: Dictionary = await HubSession.api_request_async(
		HTTPClient.METHOD_PUT,
		"/private/games/%s/bugs/%s" % [_game_uid, _selected_bug_uid],
		{"status": next_status}
	)
	_status_label.text = "Bug %s marked %s." % [_selected_bug_uid, next_status] if bool(res.get("ok", false)) else str(res.get("error", ""))
	await _load_bugs()


func _load_bug_log() -> void:
	if _selected_bug_uid.is_empty() or _game_uid.is_empty():
		return
	var res: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games/%s/bugs/%s/log" % [_game_uid, _selected_bug_uid])
	if bool(res.get("ok", false)):
		_bug_detail_text.text += "\n\n--- Attached Log ---\n" + JSON.stringify(res.get("data", {}), "  ")


func _open_bug_screenshot() -> void:
	if _selected_bug_uid.is_empty() or _game_uid.is_empty():
		return
	var res: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games/%s/bugs/%s/screenshot" % [_game_uid, _selected_bug_uid])
	if bool(res.get("ok", false)):
		var data: Variant = res.get("data", {})
		var url := str(data.get("url", "")) if typeof(data) == TYPE_DICTIONARY else ""
		if not url.is_empty():
			OS.shell_open(url)


func _load_analytics() -> void:
	var an: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games/%s/analytics" % _game_uid)
	var sch: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games/%s/analytics/schemas" % _game_uid)
	var ach: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games/%s/achievements" % _game_uid)
	var st: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games/%s/stats" % _game_uid)
	_analytics_text.text = "=== Analytics ===\n%s\n\n=== Event Schemas ===\n%s\n\n=== Achievements ===\n%s\n\n=== Stats ===\n%s" % [
		JSON.stringify(an.get("data", {}), "  "),
		JSON.stringify(sch.get("data", {}), "  "),
		JSON.stringify(ach.get("data", {}), "  "),
		JSON.stringify(st.get("data", {}), "  "),
	]
