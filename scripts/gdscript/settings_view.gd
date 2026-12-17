extends VBoxContainer

const HubSanitize := preload("res://scripts/gdscript/hub_sanitize.gd")
const HubText := preload("res://scripts/gdscript/hub_text.gd")

@onready var cli_path_edit: LineEdit = %CliPathEdit
@onready var browse_cli_btn: Button = %BrowseCliBtn
@onready var install_path_edit: LineEdit = %InstallPathEdit
@onready var browse_install_btn: Button = %BrowseInstallBtn
@onready var set_install_btn: Button = %SetInstallPathBtn
@onready var close_tray_check: CheckBox = %CloseToTrayCheck
@onready var data_collection_check: CheckBox = %DataCollectionCheck
@onready var anonymous_check: CheckBox = %AnonymousCheck
@onready var check_upgrade_btn: Button = %CheckUpgradeBtn
@onready var status: Label = %SettingsStatus
@onready var cli_dialog: FileDialog = %CliFileDialog
@onready var install_dir_dialog: FileDialog = %InstallDirDialog
@onready var logs_edit: TextEdit = %LogsEdit
@onready var copy_logs_btn: Button = %CopyLogsBtn
@onready var clear_logs_btn: Button = %ClearLogsBtn


func _ready() -> void:
	cli_path_edit.text = HubSettings.get_cli_path()
	close_tray_check.button_pressed = HubSettings.close_to_tray
	close_tray_check.visible = OS.get_name() == "Windows"
	for n in ["Scroll/Sections/AppHeader", "Scroll/Sections/HSep2"]:
		var c := get_node_or_null(n) as CanvasItem
		if c:
			c.visible = close_tray_check.visible
	data_collection_check.button_pressed = HubSettings.data_collection_enabled
	anonymous_check.button_pressed = HubSettings.data_collection_anonymous
	anonymous_check.disabled = not HubSettings.data_collection_enabled
	browse_cli_btn.pressed.connect(func(): cli_dialog.popup_centered_ratio(0.6))
	cli_dialog.file_selected.connect(_on_cli_selected)
	browse_install_btn.pressed.connect(func(): install_dir_dialog.popup_centered_ratio(0.6))
	install_dir_dialog.dir_selected.connect(_on_install_dir_selected)
	cli_path_edit.text_submitted.connect(_on_cli_submitted)
	set_install_btn.pressed.connect(_on_set_install)
	close_tray_check.toggled.connect(_on_tray_toggled)
	data_collection_check.toggled.connect(_on_data_collection_toggled)
	anonymous_check.toggled.connect(_on_anonymous_toggled)
	check_upgrade_btn.pressed.connect(_on_check_updates)
	copy_logs_btn.pressed.connect(_on_copy_logs)
	clear_logs_btn.pressed.connect(_on_clear_logs)
	visibility_changed.connect(_on_visibility_changed)
	if HubUpdates:
		HubUpdates.status_changed.connect(_on_update_status)
	if HubLog:
		HubLog.log_changed.connect(_refresh_logs)
	_load_install_path()
	_refresh_logs()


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
	if data_collection_check == null or anonymous_check == null or HubSettings == null:
		return
	data_collection_check.set_pressed_no_signal(HubSettings.data_collection_enabled)
	anonymous_check.set_pressed_no_signal(HubSettings.data_collection_anonymous)
	anonymous_check.disabled = not HubSettings.data_collection_enabled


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
	anonymous_check.disabled = not pressed
	status.text = "Thanks for helping improve Blazium!" if pressed else "Crash reports and usage statistics are turned off."
	if HubLog:
		HubLog.append("Data collection %s" % ("enabled" if pressed else "disabled"))


func _on_anonymous_toggled(pressed: bool) -> void:
	HubSettings.set_data_collection_anonymous(pressed)
	status.text = "Reports will be anonymous." if pressed else "Reports will not be anonymous."
	if HubLog:
		HubLog.append("Data collection %s" % ("anonymous" if pressed else "identified"))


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
