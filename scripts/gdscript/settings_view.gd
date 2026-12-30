extends VBoxContainer

const HubSanitize := preload("res://scripts/gdscript/hub_sanitize.gd")
const HubText := preload("res://scripts/gdscript/hub_text.gd")

const TELEMETRY_RESTRICTED := "Off for this account, because your class has no confirmation that you are 18 or older. Ask your teacher."

@onready var cli_path_edit: LineEdit = %CliPathEdit
@onready var browse_cli_btn: Button = %BrowseCliBtn
@onready var install_path_edit: LineEdit = %InstallPathEdit
@onready var browse_install_btn: Button = %BrowseInstallBtn
@onready var set_install_btn: Button = %SetInstallPathBtn
@onready var close_tray_check: CheckBox = %CloseToTrayCheck
@onready var data_collection_check: CheckBox = %DataCollectionCheck
@onready var crash_reports_check: CheckBox = %CrashReportsCheck
@onready var check_upgrade_btn: Button = %CheckUpgradeBtn
@onready var status: Label = %SettingsStatus
@onready var cli_dialog: FileDialog = %CliFileDialog
@onready var install_dir_dialog: FileDialog = %InstallDirDialog
@onready var logs_edit: TextEdit = %LogsEdit
@onready var copy_logs_btn: Button = %CopyLogsBtn
@onready var clear_logs_btn: Button = %ClearLogsBtn


signal report_bug_requested()

var _about_label: Label = null
var _account_label: Label = null
var _account_sign_in_btn: Button = null
var _account_sign_out_btn: Button = null
var _test_event_btn: Button = null
var _restricted_hint: Label = null


func _ready() -> void:
	cli_path_edit.text = HubSettings.get_cli_path()
	close_tray_check.button_pressed = HubSettings.close_to_tray
	close_tray_check.visible = OS.get_name() == "Windows"
	for n in ["Scroll/Sections/AppHeader", "Scroll/Sections/HSep2"]:
		var c := get_node_or_null(n) as CanvasItem
		if c:
			c.visible = close_tray_check.visible
	data_collection_check.button_pressed = HubSettings.data_collection_enabled
	browse_cli_btn.pressed.connect(func(): cli_dialog.popup_centered_ratio(0.6))
	cli_dialog.file_selected.connect(_on_cli_selected)
	browse_install_btn.pressed.connect(func(): install_dir_dialog.popup_centered_ratio(0.6))
	install_dir_dialog.dir_selected.connect(_on_install_dir_selected)
	cli_path_edit.text_submitted.connect(_on_cli_submitted)
	set_install_btn.pressed.connect(_on_set_install)
	close_tray_check.toggled.connect(_on_tray_toggled)
	data_collection_check.toggled.connect(_on_data_collection_toggled)
	crash_reports_check.button_pressed = HubSettings.crash_reports_allowed
	crash_reports_check.toggled.connect(HubSettings.set_crash_reports_allowed)
	check_upgrade_btn.pressed.connect(_on_check_updates)
	copy_logs_btn.pressed.connect(_on_copy_logs)
	clear_logs_btn.pressed.connect(_on_clear_logs)
	visibility_changed.connect(_on_visibility_changed)
	if HubUpdates:
		HubUpdates.status_changed.connect(_on_update_status)
	if HubLog:
		HubLog.log_changed.connect(_refresh_logs)
	_build_extra_sections()
	_build_language_section()
	_polish_layout()
	_load_install_path()
	_refresh_logs()
	_refresh_about_and_account()


func _build_language_section() -> void:
	var sections := get_node_or_null("Scroll/Sections")
	if sections == null:
		return
	var header := Label.new()
	header.name = "LanguageHeader"
	header.text = "Language"
	header.theme_type_variation = &"SmallHeaderLabel"
	var hint := Label.new()
	hint.name = "LanguageHint"
	hint.text = "Buttons, settings, and messages in the Hub use this language."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var picker := Locale.make_picker()
	var sep := HSeparator.new()
	sections.add_child(header)
	sections.add_child(hint)
	sections.add_child(picker)
	sections.add_child(sep)
	sections.move_child(header, 0)
	sections.move_child(hint, 1)
	sections.move_child(picker, 2)
	sections.move_child(sep, 3)


## Section headings, a Save button for the blazium-cli path to match the editors row,
## and a reason when an option can't be changed yet.
func _polish_layout() -> void:
	var sections := get_node_or_null("Scroll/Sections")
	if sections == null:
		return
	for c in sections.get_children():
		if c is Label and (str(c.name).ends_with("Header") or (c as Label).theme_type_variation == &"SmallHeaderLabel"):
			c.theme_type_variation = &""
			c.add_theme_color_override("font_color", Color(0.85, 0.62, 0.98))
			c.add_theme_font_override("font", preload("res://assets/DMSans-ExtraBold.ttf"))
			c.add_theme_font_size_override("font_size", 18)
	var cli_row := get_node_or_null("Scroll/Sections/CliRow")
	if cli_row != null:
		var save := Button.new()
		save.text = "Save"
		save.theme_type_variation = &"FilledButton"
		save.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		save.tooltip_text = "Save this blazium-cli location (leave the box empty to find it automatically)"
		save.pressed.connect(func(): _on_cli_submitted(cli_path_edit.text))
		cli_row.add_child(save)
	cli_path_edit.tooltip_text = "Press Enter or Save to apply. Leave empty to find blazium-cli automatically."
	install_path_edit.tooltip_text = "Press Save to apply. Editors you already installed are moved there."
	install_path_edit.text_submitted.connect(func(_t): _on_set_install())
	_test_event_btn = Button.new()
	_test_event_btn.name = "TestEventBtn"
	_test_event_btn.text = "Send a test event"
	_test_event_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_test_event_btn.pressed.connect(_on_send_test_event)
	data_collection_check.add_sibling(_test_event_btn)
	data_collection_check.toggled.connect(func(_on): _sync_test_event_btn())
	_restricted_hint = Label.new()
	_restricted_hint.name = "TelemetryRestrictedHint"
	_restricted_hint.text = TELEMETRY_RESTRICTED
	_restricted_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	crash_reports_check.add_sibling(_restricted_hint)
	HubSettings.data_collection_changed.connect(_refresh_privacy_controls)
	_refresh_privacy_controls()


func _sync_test_event_btn() -> void:
	_test_event_btn.disabled = not HubSettings.has_data_collection_consent()
	_test_event_btn.tooltip_text = "Turn on usage statistics first" if _test_event_btn.disabled \
		else "Sends one event marked as a test and shows the answer"


func _build_extra_sections() -> void:
	var sections := get_node_or_null("Scroll/Sections")
	if sections == null:
		return

	# Blazium Games Account section
	var acc_sep := HSeparator.new()
	sections.add_child(acc_sep)
	var acc_hdr := Label.new()
	acc_hdr.text = "Blazium Games account (optional)"
	acc_hdr.theme_type_variation = &"SmallHeaderLabel"
	sections.add_child(acc_hdr)
	_account_label = Label.new()
	_account_label.text = "Not signed in. Sign in to publish games, view crash reports, and access the Developer Dashboard."
	_account_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sections.add_child(_account_label)
	var acc_row := HFlowContainer.new()
	acc_row.add_theme_constant_override("h_separation", 8)
	acc_row.add_theme_constant_override("v_separation", 6)
	_account_sign_in_btn = Button.new()
	_account_sign_in_btn.text = "Sign In to Blazium Games"
	_account_sign_in_btn.pressed.connect(_on_account_sign_in)
	acc_row.add_child(_account_sign_in_btn)
	_account_sign_out_btn = Button.new()
	_account_sign_out_btn.text = "Sign Out"
	_account_sign_out_btn.visible = false
	_account_sign_out_btn.pressed.connect(_on_account_sign_out)
	acc_row.add_child(_account_sign_out_btn)
	sections.add_child(acc_row)

	# Diagnostics, Repair & Bug Report section
	var diag_sep := HSeparator.new()
	sections.add_child(diag_sep)
	var diag_hdr := Label.new()
	diag_hdr.text = "Troubleshooting"
	diag_hdr.theme_type_variation = &"SmallHeaderLabel"
	sections.add_child(diag_hdr)
	_about_label = Label.new()
	_about_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sections.add_child(_about_label)
	var diag_row := HFlowContainer.new()
	diag_row.add_theme_constant_override("h_separation", 8)
	diag_row.add_theme_constant_override("v_separation", 6)
	var repair_btn := Button.new()
	repair_btn.text = "Run Health Check & Auto-Repair"
	repair_btn.pressed.connect(_on_run_repair)
	diag_row.add_child(repair_btn)
	var open_logs_btn := Button.new()
	open_logs_btn.text = "Open Hub Data Folder"
	open_logs_btn.pressed.connect(func(): OS.shell_show_in_file_manager(OS.get_user_data_dir()))
	diag_row.add_child(open_logs_btn)
	var diag_copy_btn := Button.new()
	diag_copy_btn.text = "Copy Redacted Diagnostics"
	diag_copy_btn.pressed.connect(_on_copy_diagnostics)
	diag_row.add_child(diag_copy_btn)
	var bug_btn := Button.new()
	bug_btn.text = "Report a Bug…"
	bug_btn.pressed.connect(func(): report_bug_requested.emit())
	diag_row.add_child(bug_btn)
	sections.add_child(diag_row)

	var sess := get_node_or_null("/root/HubSession")
	if sess != null:
		if sess.has_signal("authenticated"):
			sess.authenticated.connect(func(_p): _refresh_about_and_account())
		if sess.has_signal("signed_out"):
			sess.signed_out.connect(func(): _refresh_about_and_account())
		if sess.has_signal("login_state_changed"):
			sess.login_state_changed.connect(func(_s, _e): _refresh_about_and_account())


func _refresh_about_and_account() -> void:
	if _about_label != null:
		var hub_ver := str(ProjectSettings.get_setting("application/config/version", "dev"))
		var cli_bin := HubCli.resolve_cli() if HubCli else ""
		var sidecar := HubCli.sidecar_path() if HubCli else ""
		_about_label.text = Locale.glue([
			Locale.fmt("Hub Version: %s  |  OS: %s", [hub_ver, OS.get_name()]),
			"\n",
			Locale.fmt("blazium-cli: %s", [cli_bin if not cli_bin.is_empty() else Locale.say("not found")]),
			"\n",
			Locale.fmt("crash_reporter sidecar: %s", [sidecar if not sidecar.is_empty() else Locale.say("not installed")]),
		])
	var sess := get_node_or_null("/root/HubSession")
	if _account_label != null and sess != null:
		if sess.is_authenticated():
			var disp := str(sess.profile.get("display_name", sess.profile.get("username", "Signed-in Developer")))
			_account_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT
			if bool(sess.get("offline_mode")):
				_account_label.text = Locale.fmt("Signed in as %s (Offline mode)", [disp])
			else:
				_account_label.text = Locale.fmt("Signed in as %s", [disp])
			_account_sign_in_btn.text = "Switch Account"
			_account_sign_out_btn.visible = true
		else:
			_account_label.text = "Not signed in. Local engine & project workflows work without an account."
			_account_sign_in_btn.text = "Sign In to Blazium Games"
			_account_sign_out_btn.visible = false


func _on_account_sign_in() -> void:
	var sess := get_node_or_null("/root/HubSession")
	if sess != null and sess.has_method("start_login"):
		status.text = "Opening Blazium Games sign-in in your browser…"
		sess.start_login()


func _on_account_sign_out() -> void:
	var sess := get_node_or_null("/root/HubSession")
	if sess != null and sess.has_method("clear_session"):
		sess.clear_session()
		status.text = "Signed out of Blazium Games."


func _on_run_repair() -> void:
	status.text = "Running blazium-cli doctor --fix…"
	var res: Variant = await HubCli.doctor_async(true)
	if res == null:
		res = HubCli.get_last_json()
	if typeof(res) == TYPE_DICTIONARY:
		status.text = Locale.fmt("Health check complete (OK=%s, checks=%d).", [str(res.get("ok", false)), (res.get("checks", []) as Array).size()])
	else:
		status.text = HubText.friendly_error(HubCli.get_last_error())
	_refresh_about_and_account()


func _on_copy_diagnostics() -> void:
	var hub_ver := str(ProjectSettings.get_setting("application/config/version", "dev"))
	var raw_log := HubLog.get_text() if HubLog else ""
	# Redact any accidental bearer/token strings before copying.
	var re := RegEx.new()
	if re.compile("(Bearer\\s+[A-Za-z0-9._-]+|token=[A-Za-z0-9._-]+|BLAZIUM_[A-Z_]+TOKEN=[^\\s]+)") == OK:
		raw_log = re.sub(raw_log, "[REDACTED]", true)
	var tail := raw_log.substr(maxi(0, raw_log.length() - 6000))
	var bundle := Locale.fmt("Blazium Hub Diagnostics\nVersion: %s\nOS: %s\nCLI: %s\nSidecar: %s\n\n--- Recent Log ---\n%s", [
		hub_ver, OS.get_name(), HubCli.resolve_cli() if HubCli else "", HubCli.sidecar_path() if HubCli else "", tail])
	DisplayServer.clipboard_set(Locale.drawn(bundle))
	status.text = "Redacted diagnostics bundle copied to clipboard."


func _refresh_logs() -> void:
	if logs_edit == null or HubLog == null:
		return
	logs_edit.text = HubLog.get_text()
	logs_edit.scroll_vertical = INF


func _on_visibility_changed() -> void:
	if visible:
		_refresh_privacy_controls()
		_refresh_logs()


func _refresh_privacy_controls() -> void:
	if data_collection_check == null or HubSettings == null:
		return
	var restricted := HubSettings.telemetry_restricted
	data_collection_check.set_pressed_no_signal(HubSettings.data_collection_enabled and not restricted)
	crash_reports_check.set_pressed_no_signal(HubSettings.has_crash_report_consent())
	data_collection_check.disabled = restricted
	crash_reports_check.disabled = restricted
	_restricted_hint.visible = restricted
	_sync_test_event_btn()


func _on_send_test_event() -> void:
	_test_event_btn.disabled = true
	status.text = "Sending a test event…"
	status.text = await HubAnalytics.send_test()
	_sync_test_event_btn()
	if HubLog:
		HubLog.append(status.text)


func _on_copy_logs() -> void:
	var text := logs_edit.text if logs_edit else ""
	if HubLog:
		text = HubLog.get_text()
	DisplayServer.clipboard_set(text)
	status.text = "Activity log copied to the clipboard"


func _on_clear_logs() -> void:
	if HubLog:
		HubLog.clear()
	status.text = "Activity log cleared"
	_refresh_logs()


func _load_install_path() -> void:
	var data: Variant = HubCli.install_path()
	if typeof(data) == TYPE_DICTIONARY:
		install_path_edit.text = str(data.get("path", data.get("install_path", "")))
	elif typeof(data) == TYPE_STRING:
		install_path_edit.text = str(data)


func _on_cli_selected(path: String) -> void:
	if not HubSanitize.is_safe_cli_path(path):
		status.text = "That file isn't blazium-cli. Pick the file named blazium-cli (or blazium-cli.exe)."
		return
	cli_path_edit.text = path
	HubSettings.set_cli_path_value(path)
	status.text = "Saved. Hub will use this blazium-cli from now on."
	if HubLog:
		HubLog.append("CLI path saved: %s" % path)


func _on_cli_submitted(text: String) -> void:
	if not HubSanitize.is_safe_cli_path(text):
		status.text = "That path doesn't point to blazium-cli. It should end in blazium-cli or blazium-cli.exe."
		return
	HubSettings.set_cli_path_value(text)
	status.text = "Saved. Hub will find blazium-cli automatically." if text.strip_edges().is_empty() else "Saved. Hub will use this blazium-cli from now on."
	if HubLog:
		HubLog.append("CLI path saved: %s" % text)


func _on_install_dir_selected(path: String) -> void:
	install_path_edit.text = path
	_on_set_install()


func _on_set_install() -> void:
	var path := install_path_edit.text.strip_edges()
	if path.is_empty():
		status.text = "Choose a folder for your editors first."
		return
	var current := ""
	var cur: Variant = HubCli.install_path()
	if typeof(cur) == TYPE_DICTIONARY:
		current = str(cur.get("path", cur.get("install_path", "")))
	var move_editors := not current.is_empty() and current.simplify_path() != path.simplify_path()
	var data: Variant = HubCli.install_path(path, move_editors)
	if data == null:
		status.text = HubText.friendly_error(HubCli.get_last_error())
		if HubLog:
			HubLog.append("ERROR: %s" % HubCli.get_last_error())
		return
	status.text = "Saved. New editors will be installed in this folder."
	if HubLog:
		HubLog.append("Install path updated: %s" % path)
	_load_install_path()


func _on_tray_toggled(pressed: bool) -> void:
	HubSettings.close_to_tray = pressed
	HubSettings.save_settings()
	status.text = "Closing the window keeps Hub in the system tray." if pressed else "Closing the window quits Hub."


func _on_data_collection_toggled(pressed: bool) -> void:
	HubSettings.set_data_collection_enabled(pressed)
	status.text = "Thanks for helping improve Blazium!" if pressed else "Usage statistics are turned off."
	if HubLog:
		HubLog.append("Data collection %s" % ("enabled" if pressed else "disabled"))


func _on_check_updates() -> void:
	status.text = "Checking for updates…"
	if HubLog:
		HubLog.append("Checking for updates…")
	if HubUpdates:
		HubUpdates.check_and_prompt(true)
	else:
		status.text = "Update checks aren't available in this build."


func _on_update_status(msg: String) -> void:
	status.text = HubText.friendly_error(msg) if not msg.is_empty() else ""
	if HubLog and not msg.is_empty():
		HubLog.append(msg)
