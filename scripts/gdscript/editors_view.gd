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


func _ready() -> void:
	if HubSelfTest != null and HubSelfTest.active:
		return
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
	if HubLog:
		HubLog.log_changed.connect(_refresh_console)
	reload_installed()
	_refresh_console()
	call_deferred("_load_available")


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


static func installed_item_label(version: String, channel: String) -> String:
	return "Blazium %s  ·  %s" % [version, HubText.channel_label(channel)]


func reload_installed() -> void:
	installed_list.clear()
	_installed_keys.clear()
	for e in HubState.installed_editors:
		var version := str(e)
		var channel := "release"
		var path := ""
		if typeof(e) == TYPE_DICTIONARY:
			version = str(e.get("version", e.get("Version", "")))
			channel = str(e.get("channel", e.get("Channel", "release"))).strip_edges()
			if channel.is_empty():
				channel = "release"
			path = str(e.get("path", e.get("Path", "")))
		var idx := installed_list.add_item(installed_item_label(version, channel))
		installed_list.set_item_metadata(idx, {"version": version, "channel": channel})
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
		uninstall_btn.text = "Uninstall %s" % str(meta.get("version", ""))
	else:
		uninstall_btn.text = "Uninstall"
	var av_sel := available_list.get_selected_items()
	install_btn.disabled = _busy or av_sel.is_empty()
	if not av_sel.is_empty():
		install_btn.text = "Install %s" % str(available_list.get_item_metadata(av_sel[0]))
	else:
		install_btn.text = "Install"


func _load_available() -> void:
	var channel := _selected_channel()
	var label := HubText.channel_label(channel)
	available_label.text = "Available to download (%s)" % label
	status.text = "Looking for %s versions…" % label.to_lower()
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
		status.text = "No %s versions are available right now." % label.to_lower()
		return
	var latest: Variant = await CdnClient.latest(channel)
	if typeof(latest) == TYPE_DICTIONARY and latest.has("version"):
		_latest_version = str(latest["version"])
		_mark_installed_versions()
		status.text = "Newest %s version: %s  ·  %s installed" % [label.to_lower(), str(latest["version"]), HubText.plural(_installed_count(), "editor")]
	else:
		status.text = "%s available  ·  %s installed" % [HubText.plural(available_list.item_count, "version"), HubText.plural(_installed_count(), "editor")]


func _on_refresh() -> void:
	status.text = "Refreshing…"
	HubState.refresh_editors()
	reload_installed()
	await _load_available()


func _set_action_busy(busy: bool) -> void:
	_busy = busy
	refresh_btn.disabled = busy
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
	_set_status("Installing Blazium %s (%s)… this can take a few minutes." % [version, HubText.channel_label(channel)])
	_set_action_busy(true)
	var data: Variant = await HubCli.install_async(version, channel)
	_set_action_busy(false)
	if data == null:
		status.text = HubText.friendly_error(HubCli.get_last_error())
		return
	_set_status("Blazium %s is installed and ready to use." % version)
	HubState.refresh_editors()
	reload_installed()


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
	uninstall_dialog.dialog_text = "Uninstall Blazium %s (%s)?\n\nYour projects are not affected. You can install it again later." % [
		version, HubText.channel_label(channel if not channel.is_empty() else "release")]
	uninstall_dialog.popup_centered()


func _on_uninstall_confirmed() -> void:
	var version := str(_pending_uninstall.get("version", ""))
	var channel := str(_pending_uninstall.get("channel", ""))
	_pending_uninstall = {}
	if version.is_empty():
		return
	_set_status("Uninstalling Blazium %s…" % version)
	_set_action_busy(true)
	var data: Variant = await HubCli.uninstall_async(version, channel)
	_set_action_busy(false)
	if data == null:
		status.text = HubText.friendly_error(HubCli.get_last_error())
		return
	_set_status("Blazium %s was uninstalled." % version)
	HubState.refresh_editors()
	reload_installed()
