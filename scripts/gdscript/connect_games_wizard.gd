extends ConfirmationDialog
## Wizard to connect a local Blazium project to Blazium Games:
## picks/creates a game, installs games_plugin into addons/blazium_games/,
## enables the plugin, writes blazium/game/game_uid, and optionally configures telemetry.

signal connected_game(project_path: String, game_uid: String)

const PLUGIN_RELEASE_API := "https://api.github.com/repos/blazium-games/games_plugin/releases/latest"
const SETUP_GUIDE_URL := "https://docs.blazium.games/docs/getting-started"
const CREATE_GAME_URL := "https://blazium.games/dashboard"

var _project_path: String = ""
var _games: Array = []

var _project_label: Label
var _game_option: OptionButton
var _refresh_btn: Button
var _create_btn: Button
var _install_plugin_check: CheckBox
var _config_telemetry_check: CheckBox
var _status_label: Label


func _init() -> void:
	title = "Connect Project to Blazium Games"
	ok_button_text = "Connect Project"
	min_size = Vector2i(520, 340)


func _ready() -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	add_child(vb)

	_project_label = Label.new()
	_project_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_project_label)

	var game_row := HBoxContainer.new()
	game_row.add_theme_constant_override("separation", 8)
	_game_option = OptionButton.new()
	_game_option.fit_to_longest_item = false
	_game_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	game_row.add_child(_game_option)
	_refresh_btn = Button.new()
	_refresh_btn.text = "Refresh"
	_refresh_btn.pressed.connect(_load_games)
	game_row.add_child(_refresh_btn)
	_create_btn = Button.new()
	_create_btn.text = "Create on Web…"
	_create_btn.pressed.connect(func():
		if HubSession:
			HubSession.open_external_url(CREATE_GAME_URL))
	game_row.add_child(_create_btn)
	vb.add_child(game_row)

	_install_plugin_check = CheckBox.new()
	_install_plugin_check.text = "Download & enable Blazium Games plugin (addons/blazium_games)"
	_install_plugin_check.button_pressed = true
	vb.add_child(_install_plugin_check)

	_config_telemetry_check = CheckBox.new()
	_config_telemetry_check.text = "Configure crash reporter & analytics endpoints for api.blazium.online"
	_config_telemetry_check.button_pressed = true
	vb.add_child(_config_telemetry_check)

	var guide_btn := LinkButton.new()
	guide_btn.text = "Open Blazium Games setup guide"
	guide_btn.pressed.connect(func():
		if HubSession:
			HubSession.open_external_url(SETUP_GUIDE_URL))
	vb.add_child(guide_btn)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_status_label)

	confirmed.connect(_on_confirmed)


func open_for_project(project_path: String) -> void:
	_project_path = project_path
	_project_label.text = "Project: %s" % project_path
	_status_label.text = ""
	popup_centered()
	_load_games()


func _load_games() -> void:
	_game_option.clear()
	_games.clear()
	if HubSession == null or not HubSession.is_authenticated():
		_status_label.text = "Sign in to Blazium Games first (Settings or Account button)."
		get_ok_button().disabled = true
		return
	get_ok_button().disabled = true
	_status_label.text = "Loading your Blazium Games listings…"
	var res: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games")
	if not bool(res.get("ok", false)):
		_status_label.text = "Could not load games: %s" % str(res.get("error", "unknown error"))
		return
	var data: Variant = res.get("data", [])
	var items: Array = data if typeof(data) == TYPE_ARRAY else (data.get("games", []) if typeof(data) == TYPE_DICTIONARY else [])
	var existing_uid := HubSession.read_project_game_uid(_project_path)
	var select_idx := 0
	for g in items:
		if typeof(g) != TYPE_DICTIONARY:
			continue
		var uid := str(g.get("uid", g.get("id", ""))).strip_edges()
		var nm := str(g.get("title", g.get("name", uid))).strip_edges()
		if uid.is_empty():
			continue
		_games.append({"uid": uid, "name": nm})
		_game_option.add_item("%s (%s)" % [nm, uid])
		if uid == existing_uid:
			select_idx = _games.size() - 1
	if _games.is_empty():
		_status_label.text = "No games found on your account yet. Click 'Create on Web…' then Refresh."
		return
	_game_option.select(select_idx)
	get_ok_button().disabled = false
	_status_label.text = "Select a game and click Connect Project."


func _project_settings_file() -> String:
	for fname in ["project.blazium", "project.godot"]:
		var p := _project_path.path_join(fname)
		if FileAccess.file_exists(p):
			return p
	return ""


func _on_confirmed() -> void:
	var idx := _game_option.selected
	if idx < 0 or idx >= _games.size():
		return
	var game_uid := str(_games[idx]["uid"])
	var proj_file := _project_settings_file()
	if proj_file.is_empty():
		_status_label.text = "Could not find project.blazium or project.godot."
		return

	var err := HubSession.link_project_game_uid(proj_file, game_uid)
	if err != OK:
		_status_label.text = "Failed to write blazium/game/game_uid (%d)." % err
		return

	if _config_telemetry_check.button_pressed:
		_configure_telemetry(proj_file, game_uid)

	if _install_plugin_check.button_pressed:
		await _install_games_plugin(proj_file)

	connected_game.emit(_project_path, game_uid)


static func _configure_telemetry(proj_file: String, game_uid: String) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(proj_file) != OK:
		return
	cfg.set_value("application", "crash_reporter/enabled", true)
	cfg.set_value("application", "crash_reporter/app_id", game_uid)
	cfg.set_value("application", "crash_reporter/endpoint", "https://api.blazium.online/api/v1/public/crashes")
	cfg.set_value("application", "analytics/endpoint", "https://api.blazium.online/api/v1/public/events")
	cfg.save(proj_file)


static func enable_plugin_in_project(proj_file: String, plugin_cfg: String) -> Error:
	var cfg := ConfigFile.new()
	var err := cfg.load(proj_file)
	if err != OK:
		return err
	var raw: Variant = cfg.get_value("editor_plugins", "enabled", PackedStringArray())
	var arr := PackedStringArray()
	if typeof(raw) == TYPE_PACKED_STRING_ARRAY:
		arr = raw
	elif typeof(raw) == TYPE_ARRAY:
		for item in raw:
			arr.append(str(item))
	if not arr.has(plugin_cfg):
		arr.append(plugin_cfg)
	cfg.set_value("editor_plugins", "enabled", arr)
	return cfg.save(proj_file)


func _install_games_plugin(proj_file: String) -> void:
	var addons_dir := _project_path.path_join("addons")
	DirAccess.make_dir_recursive_absolute(addons_dir)
	var req := HTTPRequest.new()
	req.timeout = 20.0
	add_child(req)
	var headers := PackedStringArray(["Accept: application/vnd.github+json", "User-Agent: BlaziumHub"])
	if req.request(PLUGIN_RELEASE_API, headers) == OK:
		var completed: Array = await req.request_completed
		req.queue_free()
		if int(completed[0]) == HTTPRequest.RESULT_SUCCESS and int(completed[1]) == 200:
			var parsed: Variant = JSON.parse_string((completed[3] as PackedByteArray).get_string_from_utf8())
			if typeof(parsed) == TYPE_DICTIONARY:
				var zip_url := ""
				for asset in parsed.get("assets", []):
					if typeof(asset) == TYPE_DICTIONARY and str(asset.get("name", "")).ends_with(".zip"):
						zip_url = str(asset.get("browser_download_url", ""))
						break
				if not zip_url.is_empty():
					var dl := HTTPRequest.new()
					dl.timeout = 60.0
					var tmp_zip := OS.get_user_data_dir().path_join("blazium_games_plugin.zip")
					dl.download_file = tmp_zip
					add_child(dl)
					if dl.request(zip_url, PackedStringArray(["User-Agent: BlaziumHub"])) == OK:
						var dl_res: Array = await dl.request_completed
						dl.queue_free()
						if int(dl_res[0]) == HTTPRequest.RESULT_SUCCESS and int(dl_res[1]) == 200:
							_extract_zip(tmp_zip, _project_path)
							DirAccess.remove_absolute(tmp_zip)
	else:
		req.queue_free()
	enable_plugin_in_project(proj_file, "res://addons/blazium_games/plugin.cfg")


static func _extract_zip(zip_path: String, dest_dir: String) -> void:
	if OS.get_name() == "Windows":
		OS.execute("powershell.exe", PackedStringArray([
			"-NoProfile", "-NonInteractive", "-Command",
			"Expand-Archive -Force -Path '%s' -DestinationPath '%s'" % [zip_path.replace("'", "''"), dest_dir.replace("'", "''")]
		]))
	else:
		OS.execute("unzip", PackedStringArray(["-o", zip_path, "-d", dest_dir]))
