extends VBoxContainer

const HubSanitize := preload("res://scripts/gdscript/hub_sanitize.gd")
const HubText := preload("res://scripts/gdscript/hub_text.gd")

@onready var channel_option: OptionButton = %ChannelOption
@onready var installed_list: ItemList = %InstalledList
@onready var available_list: ItemList = %AvailableList
@onready var available_label: Label = %AvailableLabel
@onready var refresh_btn: Button = %RefreshEditorsBtn
@onready var install_btn: Button = %InstallBtn
@onready var uninstall_btn: Button = %UninstallBtn
@onready var toggle_console_btn: Button = %ToggleConsoleButton
@onready var console_box: VBoxContainer = %ConsoleBox
@onready var copy_console_btn: Button = %CopyConsoleButton
@onready var clear_console_btn: Button = %ClearConsoleButton
@onready var status: Label = %EditorsStatus
@onready var console: TextEdit = %EditorsConsole
@onready var uninstall_dialog: ConfirmationDialog = %UninstallConfirmDialog

var _available_versions: Array = []
var _installed_keys: Dictionary = {}
var _busy := false
var _latest_version := ""
var _pending_uninstall: Dictionary = {}
var _pending_install_version := ""
var _pending_install_channel := ""

var _tools_menu: MenuButton = null
var _local_build_dialog: FileDialog = null
var _local_meta_dialog: ConfirmationDialog = null
var _local_path_pending: String = ""
var _local_version_edit: LineEdit = null
var _local_mono_check: CheckBox = null
var _components_dialog: ConfirmationDialog = null
var _comp_templates_check: CheckBox = null
var _comp_toolchain_check: CheckBox = null
var _comp_crash_check: CheckBox = null
var _comp_mono_check: CheckBox = null
var _comp_is_modify: bool = false
var _doctor_dialog: ConfirmationDialog = null
var _doctor_text: TextEdit = null


## Column titles read as headings, and the action buttons say what to do first.
func _style_column_headers() -> void:
	for lbl in [get_node_or_null("Split/InstalledCol/InstalledLabel"), available_label]:
		if lbl is Label:
			lbl.add_theme_font_override("font", preload("res://assets/DMSans-ExtraBold.ttf"))
			lbl.add_theme_font_size_override("font_size", 17)
	for b in [uninstall_btn, install_btn]:
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.custom_minimum_size.x = 120
	_update_buttons()


func _ready() -> void:
	if (HubSelfTest != null and HubSelfTest.active) or HubRemoteSecret.ensure_only:
		return
	_style_column_headers()
	channel_option.clear()
	channel_option.add_item("Stable", 0)
	channel_option.add_item("Preview", 1)
	channel_option.add_item("Nightly", 2)
	channel_option.select(0)
	refresh_btn.pressed.connect(_on_refresh)
	install_btn.pressed.connect(_on_install)
	uninstall_btn.pressed.connect(_on_uninstall)
	uninstall_dialog.confirmed.connect(_on_uninstall_confirmed)
	copy_console_btn.pressed.connect(_on_copy_console)
	clear_console_btn.pressed.connect(_on_clear_console)
	toggle_console_btn.toggled.connect(_on_toggle_console)
	installed_list.item_selected.connect(func(_i: int): _update_buttons())
	available_list.item_selected.connect(func(_i: int): _update_buttons())
	available_list.item_activated.connect(func(_i: int): _on_install())
	channel_option.item_selected.connect(func(_i): _load_available())
	_setup_extra_controls()
	if HubLog:
		HubLog.log_changed.connect(_refresh_console)
	reload_installed()
	_refresh_console()
	call_deferred("_load_available")


func _setup_extra_controls() -> void:
	var btn_parent := refresh_btn.get_parent()
	if btn_parent != null:
		# Less-used tools live in one menu so the header stays on one line.
		_tools_menu = MenuButton.new()
		_tools_menu.icon = preload("res://assets/icons/menu.svg")
		_tools_menu.tooltip_text = "More editor tools"
		_tools_menu.flat = false
		_tools_menu.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var pm := _tools_menu.get_popup()
		pm.add_item("Add a local editor build…", 0)
		pm.set_item_tooltip(0, "Register an existing Blazium editor binary on disk")
		pm.add_item("Modify components…", 1)
		pm.set_item_tooltip(1, "Install export templates, toolchain, or crash reporter for the selected editor")
		pm.add_item("Health check / repair", 2)
		pm.set_item_tooltip(2, "Run blazium-cli doctor to inspect and repair local setup")
		pm.id_pressed.connect(_on_tools_menu)
		btn_parent.add_child(_tools_menu)

	_local_build_dialog = FileDialog.new()
	_local_build_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_local_build_dialog.access = FileDialog.ACCESS_FILESYSTEM
	Locale.bind_title(_local_build_dialog, "Select Local Blazium Editor Executable")
	_local_build_dialog.file_selected.connect(_on_local_file_selected)
	add_child(_local_build_dialog)

	_local_meta_dialog = ConfirmationDialog.new()
	Locale.bind_title(_local_meta_dialog, "Register Local Blazium Build")
	var lm_vb := VBoxContainer.new()
	var ver_lbl := Label.new()
	ver_lbl.text = "Version label (optional, auto-detected if blank):"
	lm_vb.add_child(ver_lbl)
	_local_version_edit = LineEdit.new()
	_local_version_edit.placeholder_text = "0.6.927"
	lm_vb.add_child(_local_version_edit)
	_local_mono_check = CheckBox.new()
	_local_mono_check.text = "Mono / C# (.NET) build"
	lm_vb.add_child(_local_mono_check)
	_local_meta_dialog.add_child(lm_vb)
	_local_meta_dialog.confirmed.connect(_on_local_build_confirmed)
	add_child(_local_meta_dialog)

	_components_dialog = ConfirmationDialog.new()
	Locale.bind_title(_components_dialog, "Install Components")
	_components_dialog.ok_button_text = "Install"
	var c_vb := VBoxContainer.new()
	_comp_templates_check = CheckBox.new()
	_comp_templates_check.text = "Export Templates (.tpz) — required for exporting builds"
	_comp_templates_check.button_pressed = true
	c_vb.add_child(_comp_templates_check)
	_comp_toolchain_check = CheckBox.new()
	_comp_toolchain_check.text = "Retro & Platform Toolchain (blazium-toolchain: PS1, PS2, N64, DVD, Steam)"
	c_vb.add_child(_comp_toolchain_check)
	_comp_crash_check = CheckBox.new()
	_comp_crash_check.text = "Crash Reporter Sidecar (blazium_crash_reporter)"
	_comp_crash_check.button_pressed = not HubUpdates.is_portable_copy()
	_comp_crash_check.disabled = HubUpdates.is_portable_copy()
	c_vb.add_child(_comp_crash_check)
	_comp_mono_check = CheckBox.new()
	_comp_mono_check.text = "Mono / C# (.NET) editor variant"
	c_vb.add_child(_comp_mono_check)
	_components_dialog.add_child(c_vb)
	_components_dialog.confirmed.connect(_on_components_confirmed)
	add_child(_components_dialog)

	_doctor_dialog = ConfirmationDialog.new()
	Locale.bind_title(_doctor_dialog, "Blazium Health Check (doctor)")
	_doctor_dialog.ok_button_text = "Auto-Repair (--fix)"
	_doctor_dialog.cancel_button_text = "Close"
	_doctor_text = TextEdit.new()
	_doctor_text.editable = false
	_doctor_text.custom_minimum_size = Vector2(560, 280)
	_doctor_dialog.add_child(_doctor_text)
	_doctor_dialog.confirmed.connect(_on_doctor_fix_confirmed)
	add_child(_doctor_dialog)


func _selected_channel() -> String:
	var id := channel_option.get_selected_id()
	match id:
		1:
			return "prerelease"
		2:
			return "nightly"
		_:
			return "release"


func _set_status(msg: String) -> void:
	status.text = msg
	if HubLog:
		HubLog.append(msg)


func _on_toggle_console(on: bool) -> void:
	console_box.visible = on
	toggle_console_btn.text = "Hide activity log" if on else "Show activity log"
	if on:
		_refresh_console()


func _refresh_console() -> void:
	if console == null or not console_box.visible:
		return
	if HubLog:
		console.text = HubLog.get_text()
		console.scroll_vertical = INF


func _on_copy_console():
	var text: String = console.text
	if HubLog:
		text = HubLog.get_text()
	DisplayServer.clipboard_set(text)
	status.text = "Activity log copied to the clipboard"


func _on_clear_console():
	if HubLog:
		HubLog.clear()
	status.text = "Activity log cleared"
	_refresh_console()


static func installed_item_label(version: String, channel: String, badges: Array[String] = []) -> String:
	var parts: Array = [Locale.fmt("Blazium %s  ·  %s", [version, HubText.channel_label(channel)])]
	if not badges.is_empty():
		parts.append(Locale.fmt("  [%s]", [", ".join(badges)]))
	return Locale.glue(parts)


func reload_installed() -> void:
	installed_list.clear()
	_installed_keys.clear()
	var has_sidecar := HubCli != null and not HubCli.sidecar_path().is_empty()
	for e in HubState.installed_editors:
		var version := str(e)
		var channel := "release"
		var path := ""
		var badges: Array[String] = []
		if typeof(e) == TYPE_DICTIONARY:
			version = str(e.get("version", e.get("Version", "")))
			channel = str(e.get("channel", e.get("Channel", "release"))).strip_edges()
			if channel.is_empty():
				channel = "release"
			path = str(e.get("path", e.get("Path", "")))
			if bool(e.get("mono", false)):
				badges.append(".NET")
			if bool(e.get("templates_installed", false)):
				badges.append("Templates")
		if has_sidecar:
			badges.append("CrashReporter")
		var idx := installed_list.add_item(installed_item_label(version, channel, badges))
		installed_list.set_item_metadata(idx, {"version": version, "channel": channel, "path": path})
		installed_list.set_item_tooltip(idx, path if not path.is_empty() else version)
		_installed_keys["%s|%s" % [channel, version]] = true
	if installed_list.item_count == 0:
		var idx := installed_list.add_item("No editors installed yet. Pick a version on the right and press Install.")
		installed_list.set_item_disabled(idx, true)
		installed_list.set_item_selectable(idx, false)
		installed_list.set_item_metadata(idx, null)
	_mark_installed_versions()
	_update_buttons()


func _installed_count() -> int:
	var n := 0
	for i in installed_list.item_count:
		if installed_list.get_item_metadata(i) != null:
			n += 1
	return n


func _mark_installed_versions() -> void:
	var channel := _selected_channel()
	for i in available_list.item_count:
		var ver := str(available_list.get_item_metadata(i))
		if ver.is_empty():
			continue
		var installed := _installed_keys.has("%s|%s" % [channel, ver])
		var label := ver
		if not _latest_version.is_empty() and ver == _latest_version:
			label += "  ·  newest"
		if installed:
			label += "  ·  installed"
		available_list.set_item_text(i, label)


func _update_buttons() -> void:
	var inst_sel := installed_list.get_selected_items()
	uninstall_btn.disabled = _busy or inst_sel.is_empty() or installed_list.get_item_metadata(inst_sel[0]) == null
	if not uninstall_btn.disabled:
		var meta: Dictionary = installed_list.get_item_metadata(inst_sel[0])
		uninstall_btn.text = Locale.fmt("Uninstall %s", [str(meta.get("version", ""))])
	else:
		uninstall_btn.text = "Pick an installed version to uninstall"
	var av_sel := available_list.get_selected_items()
	install_btn.disabled = _busy or av_sel.is_empty()
	if not av_sel.is_empty():
		install_btn.text = Locale.fmt("Install %s", [str(available_list.get_item_metadata(av_sel[0]))])
	else:
		install_btn.text = "Pick a version to install"


func _load_available() -> void:
	var channel := _selected_channel()
	var label := HubText.channel_label(channel)
	available_label.text = Locale.fmt("Available to download (%s)", [label])
	status.text = Locale.fmt("Looking for %s versions…", [label.to_lower()])
	var data: Variant = await CdnClient.versions(channel)
	available_list.clear()
	_available_versions.clear()
	_latest_version = ""
	if data == null:
		var raw := CdnClient.get_last_error()
		if HubLog:
			HubLog.append("ERROR: editor versions (%s): %s" % [channel, raw])
		status.text = HubText.friendly_error(raw)
		_update_buttons()
		return
	var versions: Array = []
	if typeof(data) == TYPE_ARRAY:
		versions = data
	elif typeof(data) == TYPE_DICTIONARY:
		if data.has("versions"):
			var v = data["versions"]
			if typeof(v) == TYPE_ARRAY:
				versions = v
			elif typeof(v) == TYPE_DICTIONARY:
				versions = v.keys()
		elif data.has("version"):
			versions = [data]
	for item in versions:
		var ver := ""
		if typeof(item) == TYPE_DICTIONARY:
			ver = str(item.get("version", ""))
		else:
			ver = str(item)
		if ver.is_empty():
			continue
		_available_versions.append(ver)
		var idx := available_list.add_item(ver)
		available_list.set_item_metadata(idx, ver)
	_mark_installed_versions()
	_update_buttons()
	if available_list.item_count == 0:
		status.text = Locale.fmt("No %s versions are available right now.", [label.to_lower()])
		return
	var latest: Variant = await CdnClient.latest(channel)
	if typeof(latest) == TYPE_DICTIONARY and latest.has("version"):
		_latest_version = str(latest["version"])
		_mark_installed_versions()
		status.text = Locale.fmt("Newest %s version: %s  ·  %s installed", [label.to_lower(), str(latest["version"]), HubText.plural(_installed_count(), "editor")])
	else:
		status.text = Locale.fmt("%s available  ·  %s installed", [HubText.plural(available_list.item_count, "version"), HubText.plural(_installed_count(), "editor")])


func _on_refresh() -> void:
	status.text = "Refreshing…"
	HubState.refresh_editors()
	reload_installed()
	await _load_available()


func _set_action_busy(busy: bool) -> void:
	_busy = busy
	refresh_btn.disabled = busy
	if _tools_menu:
		_tools_menu.disabled = busy
	_update_buttons()


func _on_install() -> void:
	if _busy:
		return
	var sels := available_list.get_selected_items()
	if sels.is_empty():
		status.text = "Pick a version from the list first."
		return
	var version := str(available_list.get_item_metadata(sels[0]))
	var channel := _selected_channel()
	if not HubSanitize.is_valid_channel(channel) or not HubSanitize.is_valid_version(version):
		_set_status("That version name looks wrong, so it was skipped.")
		return
	_pending_install_version = version
	_pending_install_channel = channel
	_comp_is_modify = false
	_comp_mono_check.visible = true
	Locale.bind_title(_components_dialog, Locale.fmt("Install Blazium %s — Optional Components", [version]))
	_components_dialog.popup_centered()


func _on_modify_components() -> void:
	if _busy:
		return
	var sels := installed_list.get_selected_items()
	if sels.is_empty() or installed_list.get_item_metadata(sels[0]) == null:
		status.text = "Pick an installed editor first to modify its components."
		return
	var meta: Dictionary = installed_list.get_item_metadata(sels[0])
	_pending_install_version = str(meta.get("version", ""))
	_pending_install_channel = str(meta.get("channel", "release"))
	_comp_is_modify = true
	_comp_mono_check.visible = false
	Locale.bind_title(_components_dialog, Locale.fmt("Modify Components for Blazium %s", [_pending_install_version]))
	_components_dialog.popup_centered()


func _on_components_confirmed() -> void:
	var version := _pending_install_version
	var channel := _pending_install_channel
	var want_tpl := _comp_templates_check.button_pressed
	var want_toolchain := _comp_toolchain_check.button_pressed
	var want_crash := _comp_crash_check.button_pressed
	var want_mono := _comp_mono_check.button_pressed and not _comp_is_modify
	_pending_install_version = ""
	if version.is_empty():
		return
	_set_action_busy(true)
	if not _comp_is_modify:
		_set_status(Locale.fmt("Installing Blazium %s (%s)… this can take a few minutes.", [version, HubText.channel_label(channel)]))
		var data: Variant = await HubCli.install_async_with_options(version, channel, want_tpl, want_mono)
		if data == null:
			_set_action_busy(false)
			status.text = HubText.friendly_error(HubCli.get_last_error())
			return
	elif want_tpl:
		_set_status(Locale.fmt("Downloading export templates for Blazium %s…", [version]))
		await HubCli.run_json_async(PackedStringArray(["templates", "download", version, "--tpz"]))
	if want_toolchain:
		_set_status("Installing Blazium Toolchain (PS1, PS2, N64, DVD, Steam)…")
		await HubCli.update_apply_product_async("toolchain")
	if want_crash:
		_set_status("Installing Crash Reporter sidecar…")
		await HubCli.update_apply_product_async("crash_reporter")
	_set_action_busy(false)
	_set_status(Locale.fmt("Blazium %s and selected components are ready.", [version]))
	HubState.refresh_editors()
	reload_installed()


func _on_add_local_build() -> void:
	if _busy:
		return
	_local_build_dialog.popup_centered_ratio(0.6)


func _on_local_file_selected(path: String) -> void:
	_local_path_pending = path
	_local_version_edit.text = ""
	_local_mono_check.button_pressed = path.to_lower().contains("mono")
	_local_meta_dialog.popup_centered()


func _on_local_build_confirmed() -> void:
	var path := _local_path_pending
	_local_path_pending = ""
	if path.is_empty():
		return
	var ver := _local_version_edit.text.strip_edges()
	var mono := _local_mono_check.button_pressed
	_set_status(Locale.fmt("Registering local build %s…", [path.get_file()]))
	_set_action_busy(true)
	var data: Variant = await HubCli.editors_add_async(path, ver, mono)
	_set_action_busy(false)
	if data == null:
		status.text = HubText.friendly_error(HubCli.get_last_error())
		return
	_set_status("Registered local Blazium build.")
	HubState.refresh_editors()
	reload_installed()


func _format_doctor_report(data: Variant) -> String:
	if typeof(data) != TYPE_DICTIONARY:
		return "Health check returned no structured data."
	var lines: Array[String] = []
	lines.append(Locale.fmt("Overall OK: %s", [str(data.get("ok", false))]))
	if bool(data.get("fix_applied", false)):
		lines.append("Auto-repair applied.")
	lines.append("")
	var checks: Array = data.get("checks", [])
	for c in checks:
		if typeof(c) != TYPE_DICTIONARY:
			continue
		var st := str(c.get("status", "")).to_upper()
		var nm := str(c.get("name", ""))
		var dt := str(c.get("detail", ""))
		var hint := str(c.get("fix_hint", ""))
		var fx := " [FIXED]" if bool(c.get("fixed", false)) else ""
		lines.append(Locale.fmt("[%s]%s %s: %s", [st, fx, nm, dt]))
		if not hint.is_empty():
			lines.append(Locale.fmt("    Hint: %s", [hint]))
	var parts: Array = []
	for i in lines.size():
		if i > 0:
			parts.append("\n")
		parts.append(lines[i])
	return Locale.drawn(Locale.glue(parts))


func _on_run_doctor() -> void:
	if _busy:
		return
	_set_status("Running Blazium health check (doctor)…")
	_set_action_busy(true)
	var data: Variant = await HubCli.doctor_async(false)
	_set_action_busy(false)
	if data == null:
		data = HubCli.get_last_json()
	_doctor_text.text = _format_doctor_report(data)
	_doctor_dialog.popup_centered()
	_set_status("Health check complete.")


func _on_doctor_fix_confirmed() -> void:
	_set_status("Running auto-repair (doctor --fix)…")
	_set_action_busy(true)
	var data: Variant = await HubCli.doctor_async(true)
	_set_action_busy(false)
	if data == null:
		data = HubCli.get_last_json()
	_doctor_text.text = _format_doctor_report(data)
	_doctor_dialog.popup_centered()
	HubState.refresh_editors()
	HubState.refresh_projects()
	reload_installed()
	_set_status("Auto-repair complete.")


func _on_uninstall() -> void:
	if _busy:
		return
	var sels := installed_list.get_selected_items()
	if sels.is_empty() or installed_list.get_item_metadata(sels[0]) == null:
		status.text = "Pick an installed editor first."
		return
	var meta: Variant = installed_list.get_item_metadata(sels[0])
	var version := ""
	var channel := ""
	if typeof(meta) == TYPE_DICTIONARY:
		version = str(meta.get("version", ""))
		channel = str(meta.get("channel", "")).strip_edges()
	else:
		version = str(meta)
	if not HubSanitize.is_valid_version(version) or (not channel.is_empty() and not HubSanitize.is_valid_channel(channel)):
		_set_status("That editor entry looks wrong, so it was skipped.")
		return
	_pending_uninstall = {"version": version, "channel": channel}
	uninstall_dialog.dialog_text = Locale.fmt("Uninstall Blazium %s (%s)?\n\nYour projects are not affected. You can install it again later.", [
		version, HubText.channel_label(channel if not channel.is_empty() else "release")])
	uninstall_dialog.popup_centered()


func _on_uninstall_confirmed() -> void:
	var version := str(_pending_uninstall.get("version", ""))
	var channel := str(_pending_uninstall.get("channel", ""))
	_pending_uninstall = {}
	if version.is_empty():
		return
	_set_status(Locale.fmt("Uninstalling Blazium %s…", [version]))
	_set_action_busy(true)
	var data: Variant = await HubCli.uninstall_async(version, channel)
	_set_action_busy(false)
	if data == null:
		status.text = HubText.friendly_error(HubCli.get_last_error())
		return
	_set_status(Locale.fmt("Blazium %s was uninstalled.", [version]))
	HubState.refresh_editors()
	reload_installed()


func _on_tools_menu(id: int) -> void:
	if id == 0:
		_on_add_local_build()
	elif id == 1:
		_on_modify_components()
	elif id == 2:
		_on_run_doctor()
