extends VBoxContainer
## Learn & AI Setup page:
## - Local coding clients reported by the installed Blazium CLI
## - Unified docs search (Engine docs + docs.blazium.games)
## - Tutorial starters, blazium_examples quick cards, and video/quick-start guides

const ENGINE_DOCS_URL := "https://docs.blazium.app"
const GAMES_DOCS_URL := "https://docs.blazium.games"
const GAMES_LLMS_TXT := "https://docs.blazium.games/llms.txt"

var _scope_option: OptionButton
var _project_option: OptionButton
var _agent_row: HFlowContainer
var _configure_button: Button
var _opencode_format: OptionButton
var _format_hint: Label
var _reload_button: Button
var _busy := false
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
	ai_hdr.text = "Blazium Engine coding agents"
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
	_scope_option.tooltip_text = "All my projects: installs into your home folder (~/).\nOne project: choose a registered project."
	_scope_option.add_item("All my projects")
	_scope_option.add_item("One project")
	ai_row.add_child(_scope_option)

	_scope_option.item_selected.connect(func(_idx: int): _refresh_agent_states())
	_project_option = OptionButton.new()
	_project_option.fit_to_longest_item = false
	_project_option.custom_minimum_size.x = 195
	_project_option.visible = false
	_project_option.item_selected.connect(func(_idx: int): _refresh_agent_states())
	ai_row.add_child(_project_option)
	_reload_button = Button.new()
	_reload_button.text = "Refresh agents"
	_reload_button.pressed.connect(_refresh_agent_states)
	ai_row.add_child(_reload_button)
	_body.add_child(ai_row)

	_agent_row = HFlowContainer.new()
	_agent_row.add_theme_constant_override("h_separation", 8)
	_agent_row.add_theme_constant_override("v_separation", 4)
	_body.add_child(_agent_row)

	_format_hint = Label.new()
	_format_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_format_hint.text = "Both OpenCode versions use the same configuration file. Choose one format or skip OpenCode."
	_format_hint.visible = false
	_body.add_child(_format_hint)

	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 12)
	actions.add_theme_constant_override("v_separation", 6)
	_opencode_format = OptionButton.new()
	_opencode_format.visible = false
	_opencode_format.item_selected.connect(func(_index: int): _set_busy(_busy))
	actions.add_child(_opencode_format)
	_configure_button = Button.new()
	_configure_button.text = "Configure editor MCP"
	_configure_button.disabled = true
	_configure_button.pressed.connect(_on_setup_mcp_all)
	actions.add_child(_configure_button)
	var games_link := LinkButton.new()
	games_link.text = "Connect to Blazium Games"
	games_link.tooltip_text = "Open separate sign-in instructions for the developer and player servers."
	games_link.pressed.connect(func(): OS.shell_open(GAMES_DOCS_URL + "/docs/connectors"))
	actions.add_child(games_link)
	_body.add_child(actions)

	_ai_status = Label.new()
	_ai_status.text = "Loading coding clients from the Blazium CLI…"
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
		["Publishing with Chauffeur", "https://docs.blazium.games/docs/cli"],
	]:
		var b := Button.new()
		b.text = g[0]
		var url: String = g[1]
		b.pressed.connect(func(): OS.shell_open(url))
		cards.add_child(b)
	_body.add_child(cards)

	_seed_default_docs()


func ensure_loaded() -> void:
	if not _busy:
		_refresh_projects()
		_refresh_agent_states()
	if _docs_index.size() <= 6:
		_fetch_games_llms_index()


func _current_scope() -> String:
	return "project" if _scope_option.selected == 1 else "global"


func _project_dir() -> String:
	if _project_option.selected <= 0:
		return ""
	return str(_project_option.get_item_metadata(_project_option.selected))


func _refresh_projects() -> void:
	var selected := _project_dir()
	_project_option.clear()
	_project_option.add_item("Choose a project…")
	for project in HubState.projects_list:
		if typeof(project) != TYPE_DICTIONARY:
			continue
		var path := str(project.get("path", ""))
		if not path.is_absolute_path():
			continue
		if path.get_file() == "project.godot":
			path = path.get_base_dir()
		_project_option.add_item(str(project.get("name", path.get_file())))
		var idx := _project_option.item_count - 1
		_project_option.set_item_metadata(idx, path)
		_project_option.set_item_tooltip(idx, path)
		if selected == path:
			_project_option.select(idx)


static func agent_args(action: String, scope: String, directory: String, id: String = "") -> PackedStringArray:
	var args := PackedStringArray(["skill", action, "--scope", scope])
	if scope == "project":
		if not directory.is_absolute_path() or not FileAccess.file_exists(directory.path_join("project.godot")):
			return PackedStringArray()
		args.append_array(PackedStringArray(["--project-dir", directory]))
	if not id.is_empty():
		args.append_array(PackedStringArray(["--agent", id]))
	return args


static func agent_rows(data: Variant) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("agents")) != TYPE_ARRAY:
		return rows
	var seen := {}
	for entry in data.agents:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if typeof(entry.get("id")) != TYPE_STRING or typeof(entry.get("name")) != TYPE_STRING:
			continue
		var id := str(entry.id).strip_edges()
		var label := str(entry.get("name", "")).strip_edges()
		if id.is_empty() or label.is_empty() or seen.has(id):
			continue
		seen[id] = true
		var row: Dictionary = entry.duplicate()
		row.id = id
		row.name = label
		rows.append(row)
	return rows


func _selected_for_setup(id: String) -> bool:
	if not _opencode_format.visible or id not in ["opencode", "opencode-v1"]:
		return true
	return _opencode_format.selected > 0 and _opencode_format.get_selected_metadata() == id


func _set_busy(value: bool) -> void:
	_busy = value
	_scope_option.disabled = value
	_project_option.disabled = value
	_reload_button.disabled = value
	_opencode_format.disabled = value
	var can_configure := false
	for id in _agent_checks:
		var cb: CheckBox = _agent_checks[id]
		cb.disabled = value
		if cb.button_pressed and cb.get_meta("can_configure", false) and _selected_for_setup(id):
			can_configure = true
	var needs_choice := _opencode_format.visible and _opencode_format.selected <= 0
	_configure_button.disabled = value or needs_choice or not can_configure


func _refresh_agent_states() -> void:
	if _busy:
		return
	_opencode_format.visible = false
	_format_hint.visible = false
	_opencode_format.clear()
	_agent_checks.clear()
	for child in _agent_row.get_children():
		_agent_row.remove_child(child)
		child.queue_free()
	_project_option.visible = _current_scope() == "project"
	var args := agent_args("list", _current_scope(), _project_dir())
	_set_busy(true)
	if args.is_empty():
		_ai_status.text = "Choose an existing Blazium project before installing skills or configuring the editor."
		_set_busy(false)
		return
	_ai_status.text = "Checking installed skills…"
	var data: Variant = await HubCli.run_json_async(args)
	var rows := agent_rows(data)
	if rows.is_empty():
		_ai_status.text = "No coding clients found. Install or update the Blazium CLI, then refresh. " + HubCli.get_last_error()
		_set_busy(false)
		return
	_show_agent_rows(rows)
	_ai_status.text = "Check a client to install the Engine skill. Uncheck to remove the skill. Editor MCP settings are applied separately."
	_set_busy(false)


func _show_agent_rows(rows: Array[Dictionary]) -> void:
	var formats := {}
	for row in rows:
		var id := str(row.id)
		var cb := CheckBox.new()
		cb.text = str(row.name)
		cb.set_pressed_no_signal(str(row.get("status", "")) == "installed")
		var target := str(row.mcp_config_path).strip_edges() if typeof(row.get("mcp_config_path")) == TYPE_STRING else ""
		var available := not target.is_empty()
		if cb.button_pressed and available and id in ["opencode", "opencode-v1"]:
			formats[id] = target.simplify_path()
		cb.set_meta("can_configure", available)
		cb.tooltip_text = "Install or remove this client's Engine skill."
		if not available:
			cb.tooltip_text += " Its MCP settings require the other scope."
		cb.toggled.connect(_on_agent_toggled.bind(id))
		_agent_checks[id] = cb
		_agent_row.add_child(cb)
	if formats.size() == 2 and formats["opencode"] == formats["opencode-v1"]:
		_opencode_format.add_item("Choose OpenCode format…")
		for id in formats:
			var cb: CheckBox = _agent_checks[id]
			_opencode_format.add_item(cb.text)
			_opencode_format.set_item_metadata(_opencode_format.item_count - 1, id)
		_opencode_format.add_item("Skip OpenCode")
		_opencode_format.set_item_metadata(_opencode_format.item_count - 1, "")
		_opencode_format.visible = true
		_format_hint.visible = true


func _on_agent_toggled(enabled: bool, id: String) -> void:
	if _busy:
		return
	var cb: CheckBox = _agent_checks[id]
	var action := "install" if enabled else "remove"
	var args := agent_args(action, _current_scope(), _project_dir(), id)
	if args.is_empty():
		cb.set_pressed_no_signal(not enabled)
		_ai_status.text = "Select an existing project before changing skills."
		return
	_set_busy(true)
	_ai_status.text = Locale.fmt("Updating the Engine skill for %s…", [cb.text])
	var data: Variant = await HubCli.run_json_async(args)
	if typeof(data) != TYPE_DICTIONARY or not data.get("ok", false):
		cb.set_pressed_no_signal(not enabled)
		_ai_status.text = Locale.fmt("Could not %s the skill for %s. %s", [action, cb.text, HubCli.get_last_error()])
	else:
		var message := Locale.fmt("%s the Engine skill for %s.", ["Installed" if enabled else "Removed", cb.text])
		if enabled and not cb.get_meta("can_configure", false):
			message += " Select the other scope to configure editor MCP for this client."
		# A single skill directory may be shared by several CLI profiles.
		_set_busy(false)
		await _refresh_agent_states()
		if _agent_checks.has(id):
			_ai_status.text = message
			_agent_checks[id].grab_focus()
		return
	_set_busy(false)


func _on_setup_mcp_all() -> void:
	if _busy or _configure_button.disabled:
		return
	_set_busy(true)
	var done := 0
	var failures := PackedStringArray()
	for id in _agent_checks:
		var cb: CheckBox = _agent_checks[id]
		if not cb.button_pressed or not _selected_for_setup(id):
			continue
		var args := agent_args("mcp-setup", _current_scope(), _project_dir(), str(id))
		if args.is_empty():
			failures.append(cb.text + " (choose an existing project)")
			continue
		if not cb.get_meta("can_configure", false):
			var required := "all projects" if _current_scope() == "project" else "one project"
			failures.append(Locale.fmt("%s (select %s)", [cb.text, required]))
			continue
		_ai_status.text = Locale.fmt("Configuring the editor for %s…", [cb.text])
		var data: Variant = await HubCli.run_json_async(args)
		if typeof(data) == TYPE_DICTIONARY and data.get("ok", false):
			done += 1
		else:
			failures.append(Locale.fmt("%s (%s)", [cb.text, HubCli.get_last_error()]))
	_ai_status.text = Locale.fmt("Editor MCP configured for %d %s.", [done, "client" if done == 1 else "clients"])
	if not failures.is_empty():
		_ai_status.text += " Could not configure " + ", ".join(failures) + "."
	elif done > 0:
		_ai_status.text += " Set BLAZIUM_MCP_TOKEN in the client's private environment, then restart the client."
	_set_busy(false)


func _seed_default_docs() -> void:
	_docs_index = [
		{"title": "Getting Started with Blazium Engine", "url": "https://docs.blazium.app/getting_started/introduction/index.html"},
		{"title": "GDScript & C# Scripting Guide", "url": "https://docs.blazium.app/tutorials/scripting/index.html"},
		{"title": "Exporting Projects & Templates", "url": "https://docs.blazium.app/tutorials/export/index.html"},
		{"title": "Publish a game on Blazium Games", "url": "https://docs.blazium.games/docs/intro"},
		{"title": "Scripted APIs and lobbies", "url": "https://docs.blazium.games/docs/scriptable"},
		{"title": "Set up crash reporting", "url": "https://docs.blazium.games/docs/crash-reporting"},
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
		var idx := _docs_results.add_item(Locale.fmt("%s      %s", [t, host]))
		_docs_results.set_item_metadata(idx, u)
		_docs_results.set_item_tooltip(idx, Locale.fmt("Open %s in your browser", [u]))


func _on_doc_activated(idx: int) -> void:
	var url := str(_docs_results.get_item_metadata(idx))
	if url.begins_with("https://"):
		OS.shell_open(url)
