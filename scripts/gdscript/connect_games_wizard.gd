extends ConfirmationDialog
## Wizard to connect a local Blazium project to Blazium Games:
## picks/creates a game, installs games_plugin into addons/blazium_games/,
## enables the plugin, writes blazium/game/game_uid, and optionally configures reporting.

signal connected_game(project_path: String, game_uid: String)

const PLUGIN_RELEASE_API := "https://api.github.com/repos/blazium-games/games_plugin/releases/latest"
const PLUGIN_FOLDER := "addons/blazium_games/"
const PLUGIN_MAX_FILES := 2000
const PLUGIN_MAX_BYTES := 32 * 1024 * 1024
const CANNOT_WRITE := "It could not be unpacked. Check that you can write to the project folder and try again."
const SETUP_GUIDE_URL := "https://docs.blazium.games/docs/crash-reporting#connect-a-game-in-the-hub"
const CREATE_GAME_URL := "https://blazium.games/dashboard"
const MIN_CRASH_REPORTER_VERSION := "0.1.13"
const MIN_TEMPLATE_VERSION_48 := "0.9.99"
const MIN_TEMPLATE_VERSION_43 := "0.6.1012"
# The report window only exists on Windows and Linux. With Both, the game sends the report itself where there is none.
const UPLOAD_SIDECAR := 2
const UPLOAD_BOTH := 3
const SYSTEMS_TEXT := "macOS, Android and iOS have no report window. The game sends the report itself at its next start, if the player agreed to crash reports in your game. On Android 11 and newer, it also reads Android's own record of how the last run ended. Needs templates 0.9.155+ for macOS and Android, and 0.9.182+ for iOS (4.8 line)."

var _project_path: String = ""
var _games: Array = []

var _project_label: Label
var _game_option: OptionButton
var _refresh_btn: Button
var _create_btn: Button
var _install_plugin_check: CheckBox
var _config_telemetry_check: CheckBox
var _systems_check: CheckBox
var _systems_note: Label
var _systems_missing := false
var _status_label: Label
var _form: VBoxContainer
var _result: Label
var _reporting: VBoxContainer
var _crash_check: CheckBox
var _crash_options: VBoxContainer
var _context_check: CheckBox
var _context_note: Label
var _log_check: CheckBox
var _log_note: Label
var _analytics_check: CheckBox
var _privacy_label: Label
var _privacy: LineEdit
var _summary: Label
var _build: String
var _new_version: bool
var _saving := false
var _finished := false
var _connected_uid := ""
var _connected_name := ""


func _init() -> void:
	title = "Connect Project to Blazium Games"
	ok_button_text = "Connect Project"
	min_size = Vector2i(500, 380)
	dialog_hide_on_ok = false


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(pages)
	_result = Label.new()
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result.focus_mode = Control.FOCUS_ACCESSIBILITY
	_result.hide()
	pages.add_child(_result)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	pages.add_child(vb)
	_form = vb

	_project_label = Label.new()
	_project_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_project_label)

	var game_row := HBoxContainer.new()
	game_row.add_theme_constant_override("separation", 8)
	_game_option = OptionButton.new()
	_game_option.fit_to_longest_item = false
	_game_option.clip_text = true
	_game_option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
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
	_install_plugin_check.text = "Download and enable the Blazium Games plugin"
	_install_plugin_check.button_pressed = true
	vb.add_child(_install_plugin_check)

	_config_telemetry_check = CheckBox.new()
	_config_telemetry_check.text = "Set up reporting for this project"
	_config_telemetry_check.toggled.connect(_update_preview)
	vb.add_child(_config_telemetry_check)

	_systems_check = CheckBox.new()
	_systems_check.text = "Also send crash reports from macOS, Android and iOS"
	vb.add_child(_systems_check)

	_systems_note = Label.new()
	_systems_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_systems_note.text = "This project only sends crash reports from Windows and Linux. Tick this to change the upload mode to Both and turn on Android's exit record. Your other settings stay as they are.\n" + SYSTEMS_TEXT
	_systems_note.modulate = Color(0.78, 0.82, 0.88, 1.0)
	vb.add_child(_systems_note)

	_reporting = VBoxContainer.new()
	_reporting.add_theme_constant_override("separation", 6)
	vb.add_child(_reporting)

	_crash_check = CheckBox.new()
	_crash_check.text = "Offer crash reports"
	_crash_check.toggled.connect(_update_preview)
	_reporting.add_child(_crash_check)

	var indent := MarginContainer.new()
	indent.add_theme_constant_override("margin_left", 24)
	_reporting.add_child(indent)
	_crash_options = VBoxContainer.new()
	_crash_options.add_theme_constant_override("separation", 4)
	indent.add_child(_crash_options)

	_context_check = CheckBox.new()
	_context_check.text = "Include scene and recent actions"
	_context_check.toggled.connect(_update_preview)
	_crash_options.add_child(_context_check)

	_context_note = Label.new()
	_context_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_context_note.text = "Adds the active scene path, scene tree outline, and recent breadcrumbs/actions before the crash (no screenshots)."
	_context_note.modulate = Color(0.78, 0.82, 0.88, 1.0)
	_crash_options.add_child(_context_note)

	_log_check = CheckBox.new()
	_log_check.text = "Include the log"
	_log_check.toggled.connect(_update_preview)
	_crash_options.add_child(_log_check)

	_log_note = Label.new()
	_log_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_note.text = "Adds the last 64 KB of the game log (redacted for tokens, emails, and secrets) so errors before the crash are visible."
	_log_note.modulate = Color(0.78, 0.82, 0.88, 1.0)
	_crash_options.add_child(_log_note)

	_analytics_check = CheckBox.new()
	_analytics_check.text = "Allow anonymous analytics after player consent"
	_analytics_check.toggled.connect(_update_preview)
	_reporting.add_child(_analytics_check)

	_privacy_label = Label.new()
	_privacy_label.text = "Privacy policy for this game"
	_reporting.add_child(_privacy_label)

	_privacy = LineEdit.new()
	_privacy.placeholder_text = "https://example.org/privacy"
	_privacy.accessibility_name = "Privacy policy URL"
	_reporting.add_child(_privacy)

	_summary = Label.new()
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reporting.add_child(_summary)
	_reporting.hide()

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
	_project_label.text = Locale.fmt("Project: %s", [project_path])
	_status_label.text = ""
	_show_form()
	var cfg := ConfigFile.new()
	cfg.load(_project_settings_file())
	_build = _project_version(cfg)
	_new_version = str(cfg.get_value("application", "config/version", "")).strip_edges().is_empty()
	_config_telemetry_check.set_pressed_no_signal(false)
	var crash_on := bool(cfg.get_value("application", "crash_reporter/enabled", false))
	_crash_check.set_pressed_no_signal(crash_on)
	var has_context := bool(cfg.get_value("application", "crash_reporter/capture_context", false)) or bool(cfg.get_value("application", "crash_reporter/include_scene_tree", false))
	_context_check.set_pressed_no_signal(crash_on and has_context)
	_log_check.set_pressed_no_signal(crash_on and bool(cfg.get_value("application", "crash_reporter/include_logs", false)))
	_analytics_check.set_pressed_no_signal(bool(cfg.get_value("application", "analytics/enabled", false)))
	_privacy.text = str(cfg.get_value("application", "crash_reporter/privacy_policy_url", ""))
	_systems_missing = only_reports_on_desktop(cfg)
	_systems_check.set_pressed_no_signal(false)
	_update_preview()
	popup_centered_clamped(Vector2i(600, 380), 0.91)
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
		_status_label.text = Locale.fmt("Could not load games: %s", [str(res.get("error", "unknown error"))])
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
		_game_option.add_item(Locale.fmt("%s · %s", [nm, uid.left(8)]))
		_game_option.set_item_tooltip(_games.size() - 1, Locale.fmt("%s (%s)", [nm, uid]))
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


func _show_form() -> void:
	_finished = false
	_connected_uid = ""
	_connected_name = ""
	_result.hide()
	_form.show()
	ok_button_text = "Connect Project"
	get_cancel_button().text = "Cancel"
	get_cancel_button().show()


## Keeps the window open, so that the person sees what happened and what to do next.
func _show_result(addon_problem: String) -> void:
	_result.text = _result_text(_project_name(), _connected_name, addon_problem)
	_form.hide()
	_result.show()
	_finished = addon_problem.is_empty()
	ok_button_text = "Done" if _finished else "Try Again"
	get_cancel_button().text = "Close"
	get_cancel_button().visible = not _finished
	get_ok_button().disabled = false
	if get_ok_button().is_inside_tree():
		get_ok_button().grab_focus()


func _project_name() -> String:
	var cfg := ConfigFile.new()
	cfg.load(_project_settings_file())
	var found := str(cfg.get_value("application", "config/name", "")).strip_edges()
	return found if not found.is_empty() else _project_path.get_file()


static func _result_text(project: String, game: String, addon_problem: String) -> String:
	var text := Locale.fmt("“%s” is connected to “%s” on Blazium Games.", [project, game])
	if not addon_problem.is_empty():
		return text + "\n\nThe Blazium Games plugin was not installed. " + addon_problem
	return text + "\n\nNext: open the project in the editor. If it is open already, close it and open it again to load the new settings."


func _install_and_show(proj_file: String) -> void:
	_saving = true
	get_ok_button().disabled = true
	_status_label.text = "Installing the Blazium Games plugin…"
	_result.text = _status_label.text
	var problem := await _install_games_plugin(proj_file)
	_saving = false
	_show_result(problem)


func _on_confirmed() -> void:
	if _finished:
		hide()
		return
	if not _connected_uid.is_empty() and not _saving:
		await _install_and_show(_project_settings_file())
		return
	var idx := _game_option.selected
	if _saving or idx < 0 or idx >= _games.size():
		return
	var game_uid := str(_games[idx]["uid"])
	var proj_file := _project_settings_file()
	if proj_file.is_empty():
		_status_label.text = "Could not find project.blazium or project.godot."
		return

	var problem := _configure_project(
		proj_file,
		game_uid,
		_config_telemetry_check.button_pressed,
		_crash_check.button_pressed,
		_analytics_check.button_pressed,
		_privacy.text.strip_edges(),
		_context_check.button_pressed,
		_log_check.button_pressed,
		_systems_check.visible and _systems_check.button_pressed
	)
	if not problem.is_empty():
		_status_label.text = problem
		if problem.contains("HTTPS"):
			_privacy.grab_focus()
		var scroll := _status_label.get_parent().get_parent() as ScrollContainer
		if scroll:
			scroll.ensure_control_visible.call_deferred(_status_label)
		return
	_connected_uid = game_uid
	_connected_name = str(_games[idx]["name"])
	connected_game.emit(_project_path, game_uid)
	if _install_plugin_check.button_pressed:
		await _install_and_show(proj_file)
	else:
		_show_result("")


func _update_preview(_toggle := false) -> void:
	_reporting.visible = _config_telemetry_check.button_pressed
	# Setting up reporting includes this change.
	_systems_check.visible = _systems_missing and not _reporting.visible
	_systems_note.visible = _systems_check.visible
	var crash := _crash_check.button_pressed
	var analytics := _analytics_check.button_pressed
	_crash_options.get_parent().visible = crash
	_privacy.visible = crash or analytics
	_privacy_label.visible = _privacy.visible
	_summary.text = _build_preview_text(
		_build,
		_new_version,
		crash,
		_context_check.button_pressed,
		_log_check.button_pressed,
		analytics
	)
	if visible and get_parent() != null and get_parent().get_viewport() != null:
		var available := get_parent().get_viewport().get_visible_rect().size
		var height := 760 if (_reporting.visible and crash) else (640 if _reporting.visible else (500 if _systems_missing else 380))
		size.y = mini(height, int(available.y * 0.90))
		position = Vector2i((available - Vector2(size)) * 0.5)


static func _build_preview_text(
	build_version: String,
	is_new_version: bool,
	crash: bool,
	include_context: bool,
	include_logs: bool,
	analytics: bool
) -> String:
	var lines := PackedStringArray()
	if crash or analytics:
		if is_new_version:
			lines.append("This sets your first project version to 0.1.0.")
		lines.append(
			Locale.fmt("Reopen the project and export version %s with official templates %s+ (4.8 line) or %s+ (4.3 line). Register the generated .blazium-build.yml with chauffeur build.", [
				build_version,
				MIN_TEMPLATE_VERSION_48,
				MIN_TEMPLATE_VERSION_43,
			])
		)
	if crash:
		var extras := PackedStringArray()
		if include_context:
			extras.append("scene path, scene outline, and recent actions")
		if include_logs:
			extras.append("the redacted game log tail")
		var detail_head := Locale.say("There, players review system and crash details before sending.")
		var detail_tail := Locale.say(" Scene context, logs, and screenshots stay off.")
		if not extras.is_empty():
			var extra_parts: Array = []
			for extra in extras:
				extra_parts.append(str(extra))
			detail_tail = Locale.fmt(" Also includes %s (screenshots stay off).", [Locale.note_csv(extra_parts, extra_parts)])
		var detail := Locale.glue([detail_head, detail_tail])
		lines.append(
			Locale.fmt("On Windows and Linux, the export bundles verified crash reporter %s+ beside the game. %s", [
				MIN_CRASH_REPORTER_VERSION,
				detail,
			])
		)
		lines.append(SYSTEMS_TEXT)
	if analytics:
		lines.append("Ask in game before calling Analytics.set_consent(true). Shares launch times, first input timing, play time, and a random session ID. Install tracking stays off.")
	if lines.is_empty():
		lines.append("Both reporting features will be turned off. Your exported game will write and send nothing.")
	var parts: Array = []
	for i in lines.size():
		if i > 0:
			parts.append("\n")
		parts.append(lines[i])
	return Locale.glue(parts)


static func _project_version(cfg: ConfigFile) -> String:
	var version := str(cfg.get_value("application", "config/version", "")).strip_edges()
	return "0.1.0" if version.is_empty() else version


## A connected project from before the Hub set the mode to Both. A mode of its own for a system is left alone.
static func only_reports_on_desktop(cfg: ConfigFile) -> bool:
	if not cfg.has_section("application") or not bool(cfg.get_value("application", "crash_reporter/enabled", false)):
		return false
	for key in cfg.get_section_keys("application"):
		if key.begins_with("crash_reporter/upload_mode."):
			return false
	return int(cfg.get_value("application", "crash_reporter/upload_mode", 0)) == UPLOAD_SIDECAR


static func _configure_project(
	proj_file: String,
	game_uid: String,
	configure: bool,
	crash: bool,
	analytics: bool,
	policy: String,
	include_context: bool = false,
	include_logs: bool = false,
	all_systems: bool = false
) -> String:
	var cfg := ConfigFile.new()
	if cfg.load(proj_file) != OK:
		return "Could not open the project settings. Check the file and try again."
	if game_uid.is_empty():
		return "Choose a game before connecting."
	if configure:
		var version := _project_version(cfg)
		if crash or analytics:
			var web := RegEx.create_from_string("^https://([A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?\\.)+[A-Za-z]{2,63}(/[A-Za-z0-9._~/%+-]*)?$")
			if policy.length() > 512 or not web.search(policy):
				return "Use an HTTPS privacy link without credentials, a query or a fragment."
			if not RegEx.create_from_string("^[A-Za-z0-9][A-Za-z0-9._+-]{0,31}$").search(version):
				return "Use up to 32 characters for the version, such as 1.0.0, in Project Settings, then reopen Connect Project."
			cfg.set_value("application", "config/version", version)
			for feature in ["crash_reporter", "analytics"]:
				cfg.set_value("application", feature + "/app_id", game_uid)
				# Export resolves the current version, even after the project is updated.
				cfg.set_value("application", feature + "/build_id", "")
				cfg.set_value("application", feature + "/app_version", "")
				cfg.set_value("application", feature + "/require_user_consent", true)
				cfg.set_value("application", feature + "/verify_tls", true)
				cfg.set_value("application", feature + "/build_channel", "stable")
			cfg.set_value("application", "crash_reporter/privacy_policy_url", policy)
			cfg.set_value("application", "crash_reporter/endpoint", "https://api.blazium.online/api/v1/public/crashes")
			cfg.set_value("application", "analytics/endpoint", "https://api.blazium.online/api/v1/public/events")
		cfg.set_value("blazium", "game/export_build_manifest", crash or analytics)
		cfg.set_value("application", "crash_reporter/enabled", crash)
		cfg.set_value("application", "crash_reporter/upload_mode", UPLOAD_BOTH if crash else 0)
		cfg.set_value("application", "crash_reporter/android_exit_record", crash)
		if crash:
			cfg.set_value("application", "crash_reporter/capture_context", include_context)
			cfg.set_value("application", "crash_reporter/include_scene_tree", include_context)
			cfg.set_value("application", "crash_reporter/include_logs", include_logs)
			cfg.set_value("application", "crash_reporter/include_screenshot", false)
		cfg.set_value("application", "analytics/enabled", analytics)
		if analytics:
			cfg.set_value("application", "analytics/anonymous", true)
			cfg.set_value("application", "analytics/install_health", false)
			cfg.set_value("application", "analytics/record_crash_events", false)
	else:
		for feature in ["analytics", "crash_reporter"]:
			var app := str(cfg.get_value("application", feature + "/app_id", ""))
			if not cfg.get_value("application", feature + "/enabled", false):
				continue
			if not app.is_empty() and app != game_uid:
				return "Reporting still points to another game. Choose Set up reporting to update or disable it."
			if not cfg.get_value("application", feature + "/require_user_consent", feature == "crash_reporter"):
				return "This project does not require player consent. Choose Set up reporting to update or disable it."
		if all_systems and only_reports_on_desktop(cfg):
			cfg.set_value("application", "crash_reporter/upload_mode", UPLOAD_BOTH)
			cfg.set_value("application", "crash_reporter/android_exit_record", true)
	cfg.set_value("blazium", "game/game_uid", game_uid)
	if cfg.save(proj_file) != OK:
		return "Could not save the project settings. Check that the file is writable."
	return ""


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


## Returns "" when the plugin is in the project and turned on, or what went wrong.
func _install_games_plugin(proj_file: String) -> String:
	const OFFLINE := "It could not be downloaded. Check your internet connection and try again."
	DirAccess.make_dir_recursive_absolute(_project_path.path_join("addons"))
	var req := HTTPRequest.new()
	req.timeout = 20.0
	add_child(req)
	var headers := PackedStringArray(["Accept: application/vnd.github+json", "User-Agent: BlaziumHub"])
	if req.request(PLUGIN_RELEASE_API, headers) != OK:
		req.queue_free()
		return OFFLINE
	var completed: Array = await req.request_completed
	req.queue_free()
	if int(completed[0]) != HTTPRequest.RESULT_SUCCESS or int(completed[1]) != 200:
		return OFFLINE
	var parsed: Variant = JSON.parse_string((completed[3] as PackedByteArray).get_string_from_utf8())
	var zip_url := ""
	if typeof(parsed) == TYPE_DICTIONARY:
		for asset in parsed.get("assets", []):
			if typeof(asset) == TYPE_DICTIONARY and str(asset.get("name", "")).ends_with(".zip"):
				zip_url = str(asset.get("browser_download_url", ""))
				break
	if zip_url.is_empty():
		return OFFLINE
	var dl := HTTPRequest.new()
	dl.timeout = 60.0
	dl.body_size_limit = PLUGIN_MAX_BYTES
	var tmp_zip := OS.get_user_data_dir().path_join("blazium_games_plugin.zip")
	dl.download_file = tmp_zip
	add_child(dl)
	if dl.request(zip_url, PackedStringArray(["User-Agent: BlaziumHub"])) != OK:
		dl.queue_free()
		return OFFLINE
	var dl_res: Array = await dl.request_completed
	dl.queue_free()
	if int(dl_res[0]) != HTTPRequest.RESULT_SUCCESS or int(dl_res[1]) != 200:
		DirAccess.remove_absolute(tmp_zip)
		return OFFLINE
	var problem := _unpack_plugin(tmp_zip, _project_path)
	DirAccess.remove_absolute(tmp_zip)
	return problem if not problem.is_empty() else _turn_on_plugin(proj_file, true)


## A project that names a plugin without having its files shows an error each time it opens.
static func _turn_on_plugin(proj_file: String, unpacked: bool) -> String:
	if not unpacked or not FileAccess.file_exists(proj_file.get_base_dir().path_join("addons/blazium_games/plugin.cfg")):
		return CANNOT_WRITE
	if enable_plugin_in_project(proj_file, "res://addons/blazium_games/plugin.cfg") != OK:
		return "Could not save the project settings. Check that the file is writable."
	return ""


## Puts the files of the plugin into its own folder and leaves the rest of the project alone.
## Everything is checked before the first file is written. Returns "" or what went wrong.
## The Hub is built without ZIPReader, so the list of files at the end of the ZIP is read here.
static func _unpack_plugin(zip_path: String, project_dir: String) -> String:
	const BAD := "The download is damaged or has unexpected files. None of it was installed. Try again later."
	var zip := FileAccess.get_file_as_bytes(zip_path)
	var end := zip.size() - 22
	while end >= 0 and zip.decode_u32(end) != 0x06054b50:
		end -= 1
	if end < 0 or zip.size() > PLUGIN_MAX_BYTES or zip.decode_u16(end + 10) > PLUGIN_MAX_FILES:
		return BAD
	var files := {}
	var total := 0
	var pos := zip.decode_u32(end + 16)
	for _i in zip.decode_u16(end + 10):
		if pos + 46 > end or zip.decode_u32(pos) != 0x02014b50:
			return BAD
		var method := zip.decode_u16(pos + 10)
		var packed := zip.decode_u32(pos + 20)
		var size := zip.decode_u32(pos + 24)
		var local := zip.decode_u32(pos + 42)
		var name_end := pos + 46 + zip.decode_u16(pos + 28)
		if name_end > end or local + 30 > end:
			return BAD
		var name := zip.slice(pos + 46, name_end).get_string_from_utf8()
		var checksum := zip.slice(pos + 16, pos + 20)
		pos = name_end + zip.decode_u16(pos + 30) + zip.decode_u16(pos + 32)
		if name == "LICENSE":
			name = PLUGIN_FOLDER + name
		if name.ends_with("/") or not name.begins_with(PLUGIN_FOLDER):
			continue
		var data := local + 30 + zip.decode_u16(local + 26) + zip.decode_u16(local + 28)
		total += size
		if not _plugin_name_ok(name) or files.has(name.to_lower()) or total > PLUGIN_MAX_BYTES or data + packed > end:
			return BAD
		var body := zip.slice(data, data + packed)
		if method == 8 and size > 0:
			# With this start and end, the packed data of a ZIP is a gzip file.
			var length := PackedByteArray([0, 0, 0, 0])
			length.encode_u32(0, size)
			body = (PackedByteArray([0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 255]) + body + checksum + length).decompress(size, FileAccess.COMPRESSION_GZIP)
		elif size == 0:
			body = PackedByteArray()
		elif method != 0:
			return BAD
		if body.size() != size:
			return BAD
		files[name.to_lower()] = [name, body]
	if not files.has(PLUGIN_FOLDER + "plugin.cfg"):
		return BAD
	for entry in files.values():
		var path := project_dir.path_join(entry[0])
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			return CANNOT_WRITE
		file.store_buffer(entry[1])
		if file.get_error() != OK:
			return CANNOT_WRITE
	return ""


## Every part is a plain name that also works on Windows.
static func _plugin_name_ok(path: String) -> bool:
	for part in path.split("/"):
		if part in ["", ".", ".."] or part.ends_with(".") or not part.is_valid_filename():
			return false
		if part.get_slice(".", 0).to_lower() in ["con", "prn", "aux", "nul"]:
			return false
	return true
