extends VBoxContainer
## Learn & AI Setup page:
## - AI Agent Setup toggles (Claude, Cursor, Codex, Grok; Global vs Project scope; Skills + MCP)
## - Unified docs search (Engine docs + docs.blazium.games)
## - Tutorial starters, blazium_examples quick cards, and video/quick-start guides

const ENGINE_DOCS_URL := "https://docs.blazium.app"
const GAMES_DOCS_URL := "https://docs.blazium.games"
const GAMES_LLMS_TXT := "https://docs.blazium.games/llms.txt"

var _scope_option: OptionButton
var _agent_checks: Dictionary = {} # id -> CheckBox
var _ai_status: Label
var _docs_search: LineEdit
var _docs_results: ItemList
var _docs_index: Array[Dictionary] = []
var _body: VBoxContainer


func _ready() -> void:
	if HubSelfTest != null and HubSelfTest.active:
		return
	add_theme_constant_override("separation", 12)
	_build_ui()


func _build_ui() -> void:
	# Everything scrolls together so short windows never clip the page.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 12)
	scroll.add_child(_body)

	# 1. AI Agent Setup Card
	var ai_hdr := Label.new()
	ai_hdr.text = "Set up your AI coding agent"
	ai_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ai_hdr.theme_type_variation = &"SmallHeaderLabel"
	_body.add_child(ai_hdr)

	var ai_row := HFlowContainer.new()
	ai_row.add_theme_constant_override("h_separation", 12)
	ai_row.add_theme_constant_override("v_separation", 6)
	var scope_lbl := Label.new()
	scope_lbl.text = "Install for"
	ai_row.add_child(scope_lbl)
	_scope_option = OptionButton.new()
	_scope_option.fit_to_longest_item = false
	_scope_option.tooltip_text = "All my projects: installs into your home folder (~/).\nThis project only: installs into the current project's folder."
	_scope_option.add_item("All my projects")
	_scope_option.add_item("This project only")
	ai_row.add_child(_scope_option)

	for pair in [["claude", "Claude Code"], ["cursor", "Cursor"], ["codex", "Codex CLI"], ["grok", "Grok"]]:
		var cb := CheckBox.new()
		cb.text = pair[1]
		var aid: String = pair[0]
		cb.toggled.connect(func(on: bool): _on_agent_toggled(aid, on))
		_agent_checks[aid] = cb
		ai_row.add_child(cb)

	var mcp_btn := Button.new()
	mcp_btn.text = "Configure Engine + Games MCP"
	mcp_btn.pressed.connect(_on_setup_mcp_all)
	ai_row.add_child(mcp_btn)
	_body.add_child(ai_row)

	_ai_status = Label.new()
	_ai_status.text = "Tick an agent to install Blazium skills, subagents, and MCP config for it. Untick to remove them."
	_ai_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_ai_status)

	_body.add_child(HSeparator.new())

	# 2. Unified Docs Search
	var docs_hdr := Label.new()
	docs_hdr.text = "Search the docs"
	docs_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	docs_hdr.theme_type_variation = &"SmallHeaderLabel"
	_body.add_child(docs_hdr)

	var search_row := HFlowContainer.new()
	search_row.add_theme_constant_override("h_separation", 8)
	search_row.add_theme_constant_override("v_separation", 6)
	_docs_search = LineEdit.new()
	_docs_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_docs_search.placeholder_text = "Search docs, e.g. multiplayer, export, crash reporter"
	_docs_search.custom_minimum_size = Vector2(240, 0)
	_docs_search.text_changed.connect(_filter_docs)
	search_row.add_child(_docs_search)
	var eng_btn := Button.new()
	eng_btn.text = "Engine Docs"
	eng_btn.pressed.connect(func(): OS.shell_open(ENGINE_DOCS_URL))
	search_row.add_child(eng_btn)
	var games_btn := Button.new()
	games_btn.text = "Blazium Games Docs"
	games_btn.pressed.connect(func(): OS.shell_open(GAMES_DOCS_URL))
	search_row.add_child(games_btn)
	_body.add_child(search_row)

	_docs_results = ItemList.new()
	_docs_results.custom_minimum_size = Vector2(0, 180)
	_docs_results.tooltip_text = "Docs pages that match your search"
	_docs_results.item_activated.connect(_on_doc_activated)
	# Results are links: one click opens them.
	_docs_results.item_clicked.connect(func(idx: int, _pos: Vector2, button: int):
		if button == MOUSE_BUTTON_LEFT:
			_on_doc_activated(idx))
	_body.add_child(_docs_results)
	var docs_hint := Label.new()
	docs_hint.text = "Click a result to open it in your browser."
	docs_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.62))
	docs_hint.add_theme_font_size_override("font_size", 13)
	_body.add_child(docs_hint)

	# 3. Quick-Start Guides & Examples
	var guides_hdr := Label.new()
	guides_hdr.text = "Guides and examples"
	guides_hdr.theme_type_variation = &"SmallHeaderLabel"
	_body.add_child(guides_hdr)

	var cards := HFlowContainer.new()
	cards.add_theme_constant_override("h_separation", 8)
	cards.add_theme_constant_override("v_separation", 6)
	for g in [
		["Blazium Examples (GitHub)", "https://github.com/blazium-games/blazium_examples"],
		["Scripted API Examples", "https://github.com/blazium-games/scripted_api_examples"],
		["Scripted Lobby Examples", "https://github.com/blazium-games/scripted_lobby_examples"],
		["Publishing with Chauffeur", "https://docs.blazium.games/docs/chauffeur"],
	]:
		var b := Button.new()
		b.text = g[0]
		var url: String = g[1]
		b.pressed.connect(func(): OS.shell_open(url))
		cards.add_child(b)
	_body.add_child(cards)

	_seed_default_docs()


func ensure_loaded() -> void:
	_refresh_agent_states()
	if _docs_index.size() <= 6:
		_fetch_games_llms_index()


func _current_scope() -> String:
	return "project" if _scope_option.selected == 1 else "global"


func _refresh_agent_states() -> void:
	var data: Variant = await HubCli.run_json_async(PackedStringArray(["skill", "list", "--scope", _current_scope()]))
	if typeof(data) != TYPE_DICTIONARY:
		return
	for a in data.get("agents", []):
		if typeof(a) != TYPE_DICTIONARY:
			continue
		var id := str(a.get("id", ""))
		if _agent_checks.has(id):
			var cb: CheckBox = _agent_checks[id]
			cb.set_pressed_no_signal(str(a.get("status", "")) == "installed")


func _on_agent_toggled(agent_id: String, enabled: bool) -> void:
	var scope := _current_scope()
	var action := "install" if enabled else "remove"
	_ai_status.text = "%s Blazium skills for %s (%s)…" % ["Installing" if enabled else "Removing", agent_id, scope]
	var data: Variant = await HubCli.run_json_async(PackedStringArray(["skill", action, "--agent", agent_id, "--scope", scope]))
	if data == null:
		_ai_status.text = "Skill %s failed: %s" % [action, HubCli.get_last_error()]
		return
	_ai_status.text = "%s Blazium skills for %s (%s)." % ["Installed" if enabled else "Removed", agent_id, scope]


func _on_setup_mcp_all() -> void:
	var scope := _current_scope()
	_ai_status.text = "Configuring Blazium MCP for selected agents…"
	for id in _agent_checks.keys():
		var cb: CheckBox = _agent_checks[id]
		if cb.button_pressed:
			await HubCli.run_json_async(PackedStringArray(["skill", "mcp-setup", "--agent", str(id), "--scope", scope]))
	_ai_status.text = "Configured Blazium MCP for selected agents."


func _seed_default_docs() -> void:
	_docs_index = [
		{"title": "Getting Started with Blazium Engine", "url": "https://docs.blazium.app/getting-started"},
		{"title": "GDScript & C# Scripting Guide", "url": "https://docs.blazium.app/scripting"},
		{"title": "Exporting Projects & Templates", "url": "https://docs.blazium.app/exporting"},
		{"title": "Blazium Games: Store & Publishing Overview", "url": "https://docs.blazium.games/docs/getting-started"},
		{"title": "Scriptable Functionality (Scripted API & Lobbies)", "url": "https://docs.blazium.games/docs/scriptable"},
		{"title": "Crash Reporter & Analytics Setup", "url": "https://docs.blazium.games/docs/crashes"},
	]
	_filter_docs("")


func _fetch_games_llms_index() -> void:
	var req := HTTPRequest.new()
	req.timeout = 12.0
	add_child(req)
	if req.request(GAMES_LLMS_TXT) != OK:
		req.queue_free()
		return
	var res: Array = await req.request_completed
	req.queue_free()
	if int(res[0]) != HTTPRequest.RESULT_SUCCESS or int(res[1]) != 200:
		return
	var text := (res[3] as PackedByteArray).get_string_from_utf8()
	var re := RegEx.new()
	if re.compile("\\[([^\\]]+)\\]\\((https://[^\\)]+)\\)") != OK:
		return
	for m in re.search_all(text):
		_docs_index.append({"title": m.get_string(1).strip_edges(), "url": m.get_string(2).strip_edges()})
	_filter_docs(_docs_search.text)


func _filter_docs(query: String) -> void:
	_docs_results.clear()
	var q := query.strip_edges().to_lower()
	for entry in _docs_index:
		var t := str(entry["title"])
		var u := str(entry["url"])
		if not q.is_empty() and not t.to_lower().contains(q) and not u.to_lower().contains(q):
			continue
		var host := u.trim_prefix("https://").get_slice("/", 0)
		var idx := _docs_results.add_item("%s      %s" % [t, host])
		_docs_results.set_item_metadata(idx, u)
		_docs_results.set_item_tooltip(idx, "Open %s in your browser" % u)


func _on_doc_activated(idx: int) -> void:
	var url := str(_docs_results.get_item_metadata(idx))
	if url.begins_with("https://"):
		OS.shell_open(url)
