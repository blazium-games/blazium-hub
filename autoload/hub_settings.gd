extends Node
## Persisted Hub preferences (CLI path, tray behavior).

const HubSanitize := preload("res://scripts/gdscript/hub_sanitize.gd")

const CONFIG_PATH := "user://hub_settings.cfg"
## Saved with an answer the person gave. Older Windows installers wrote "yes"
## during silent updates without asking, and saved no such number.
const ANSWER_VERSION := 2

signal data_collection_changed()

var cli_path: String = ""
var minimize_to_tray: bool = true
var close_to_tray: bool = true
var data_collection_decided: bool = false
var data_collection_enabled: bool = false
## Asked apart from usage statistics. An older "yes" was given before crash reports were named.
var crash_reports_allowed: bool = false
## Blazium Games says this for a student account without a confirmation of age. The answers above
## stay as they are, but nothing is sent. Kept until the service says otherwise, also signed out.
var telemetry_restricted: bool = false
var favorite_projects: Array[String] = []
var declined_editor_versions: Array[String] = []
## Folder new projects were last created in (Templates page / New Project).
var last_project_parent: String = ""
## Sort mode for ProjectsView: "favorites", "last_opened", "name", "version".
var projects_sort_mode: String = "favorites"
## Map of project_path -> Array[String] tags.
var project_tags: Dictionary = {}
## Map of project_path -> {"rendering_driver": String, "extra_args": String}.
var project_launch_options: Dictionary = {}


func _ready() -> void:
	load_settings()


## Demo mode keeps its own settings file so clicking around never changes the real Hub.
func config_path() -> String:
	var demo := get_node_or_null("/root/HubDemo") if is_inside_tree() else null
	if demo != null and demo.active:
		return demo.SETTINGS_PATH
	return CONFIG_PATH


func get_cli_path() -> String:
	return cli_path


func set_cli_path_value(path: String) -> void:
	var p := path.strip_edges()
	if not HubSanitize.is_safe_cli_path(p):
		return
	cli_path = p
	save_settings()
	if HubCli:
		HubCli.set_cli_path(cli_path)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(config_path()) != OK:
		_apply_data_collection()
		return
	var loaded := str(cfg.get_value("paths", "cli_path", ""))
	cli_path = loaded if HubSanitize.is_safe_cli_path(loaded) else ""
	minimize_to_tray = bool(cfg.get_value("tray", "minimize_to_tray", true))
	close_to_tray = bool(cfg.get_value("tray", "close_to_tray", true))
	data_collection_decided = bool(cfg.get_value("privacy", "data_collection_decided", false))
	data_collection_enabled = bool(cfg.get_value("privacy", "data_collection_enabled", false))
	crash_reports_allowed = bool(cfg.get_value("privacy", "crash_reports_allowed", false))
	telemetry_restricted = bool(cfg.get_value("privacy", "telemetry_restricted", false))
	if data_collection_enabled and not is_personal_answer(int(cfg.get_value("privacy", "data_collection_answer", 0)), OS.get_name()):
		data_collection_decided = false
		data_collection_enabled = false
	var fav_raw: Variant = cfg.get_value("projects", "favorite_projects", PackedStringArray())
	var fav_arr: Array = []
	if typeof(fav_raw) == TYPE_PACKED_STRING_ARRAY:
		for s: String in fav_raw:
			fav_arr.append(s)
	elif typeof(fav_raw) == TYPE_ARRAY:
		for v: Variant in fav_raw:
			fav_arr.append(str(v))
	favorite_projects.assign(fav_arr)
	var declined_raw: Variant = cfg.get_value("updates", "declined_editor_versions", PackedStringArray())
	var declined_arr: Array = []
	if typeof(declined_raw) == TYPE_PACKED_STRING_ARRAY:
		for s: String in declined_raw:
			declined_arr.append(s)
	elif typeof(declined_raw) == TYPE_ARRAY:
		for v: Variant in declined_raw:
			declined_arr.append(str(v))
	declined_editor_versions.assign(declined_arr)
	last_project_parent = str(cfg.get_value("projects", "last_project_parent", "")).strip_edges()
	projects_sort_mode = str(cfg.get_value("projects", "projects_sort_mode", "favorites")).strip_edges()
	if projects_sort_mode.is_empty():
		projects_sort_mode = "favorites"
	var tags_raw: Variant = cfg.get_value("projects", "project_tags", {})
	project_tags = tags_raw.duplicate(true) if typeof(tags_raw) == TYPE_DICTIONARY else {}
	var launch_raw: Variant = cfg.get_value("projects", "project_launch_options", {})
	project_launch_options = launch_raw.duplicate(true) if typeof(launch_raw) == TYPE_DICTIONARY else {}
	if HubCli and not cli_path.is_empty():
		HubCli.set_cli_path(cli_path)
	_apply_data_collection()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("paths", "cli_path", cli_path)
	cfg.set_value("tray", "minimize_to_tray", minimize_to_tray)
	cfg.set_value("tray", "close_to_tray", close_to_tray)
	cfg.set_value("privacy", "data_collection_decided", data_collection_decided)
	cfg.set_value("privacy", "data_collection_enabled", data_collection_enabled)
	cfg.set_value("privacy", "crash_reports_allowed", crash_reports_allowed)
	cfg.set_value("privacy", "telemetry_restricted", telemetry_restricted)
	if data_collection_decided:
		cfg.set_value("privacy", "data_collection_answer", ANSWER_VERSION)
	cfg.set_value("projects", "favorite_projects", PackedStringArray(favorite_projects))
	cfg.set_value("updates", "declined_editor_versions", PackedStringArray(declined_editor_versions))
	cfg.set_value("projects", "last_project_parent", last_project_parent)
	cfg.set_value("projects", "projects_sort_mode", projects_sort_mode)
	cfg.set_value("projects", "project_tags", project_tags)
	cfg.set_value("projects", "project_launch_options", project_launch_options)
	cfg.save(config_path())


func set_data_collection_enabled(enabled: bool) -> void:
	data_collection_enabled = enabled
	data_collection_decided = true
	_apply_data_collection()
	save_settings()


func set_crash_reports_allowed(allowed: bool) -> void:
	crash_reports_allowed = allowed
	_apply_data_collection()
	save_settings()


func set_telemetry_restricted(restricted: bool) -> void:
	if restricted == telemetry_restricted:
		return
	telemetry_restricted = restricted
	_apply_data_collection()
	save_settings()


func is_favorite_project(path: String) -> bool:
	return favorite_projects.has(path)


func set_favorite_project(path: String, favorite: bool) -> void:
	if favorite:
		if not favorite_projects.has(path):
			favorite_projects.append(path)
	else:
		favorite_projects.erase(path)
	save_settings()


func set_last_project_parent(path: String) -> void:
	var p := path.strip_edges()
	if p.is_empty() or not p.is_absolute_path() or p == last_project_parent:
		return
	last_project_parent = p
	save_settings()


func set_projects_sort_mode(mode: String) -> void:
	var m := mode.strip_edges().to_lower()
	if not ["favorites", "last_opened", "name", "version"].has(m):
		m = "favorites"
	projects_sort_mode = m
	save_settings()


func get_project_tags(path: String) -> Array[String]:
	var out: Array[String] = []
	var raw: Variant = project_tags.get(path, [])
	if typeof(raw) == TYPE_ARRAY or typeof(raw) == TYPE_PACKED_STRING_ARRAY:
		for item in raw:
			var t := str(item).strip_edges().to_lower()
			if not t.is_empty() and not out.has(t):
				out.append(t)
	return out


func set_project_tags(path: String, tags: Array) -> void:
	var clean: Array[String] = []
	for item in tags:
		var t := str(item).strip_edges().to_lower()
		if not t.is_empty() and t.length() <= 32 and not clean.has(t):
			clean.append(t)
	if clean.is_empty():
		project_tags.erase(path)
	else:
		project_tags[path] = clean
	save_settings()


func all_project_tags() -> Array[String]:
	var seen: Dictionary = {}
	for k in project_tags.keys():
		for t in get_project_tags(str(k)):
			seen[t] = true
	var out: Array[String] = []
	for t in seen.keys():
		out.append(str(t))
	out.sort()
	return out


func get_project_launch_options(path: String) -> Dictionary:
	var raw: Variant = project_launch_options.get(path, {})
	if typeof(raw) == TYPE_DICTIONARY:
		return {
			"rendering_driver": str(raw.get("rendering_driver", "")).strip_edges(),
			"extra_args": str(raw.get("extra_args", "")).strip_edges(),
		}
	return {"rendering_driver": "", "extra_args": ""}


func set_project_launch_options(path: String, rendering_driver: String, extra_args: String) -> void:
	var drv := rendering_driver.strip_edges()
	var args := extra_args.strip_edges()
	if drv.is_empty() and args.is_empty():
		project_launch_options.erase(path)
	else:
		project_launch_options[path] = {"rendering_driver": drv, "extra_args": args}
	save_settings()


func get_declined_editor_versions() -> Array:
	return declined_editor_versions.duplicate()


func has_declined_editor_version(version: String) -> bool:
	return declined_editor_versions.has(version.strip_edges())


func add_declined_editor_version(version: String) -> void:
	var v := version.strip_edges()
	if v.is_empty() or not HubSanitize.is_valid_version(v):
		return
	if declined_editor_versions.has(v):
		return
	declined_editor_versions.append(v)
	save_settings()


static func is_personal_answer(answer_version: int, os_name: String) -> bool:
	return answer_version >= ANSWER_VERSION or os_name != "Windows"


func has_data_collection_consent() -> bool:
	return data_collection_decided and data_collection_enabled and not telemetry_restricted


func has_crash_report_consent() -> bool:
	return crash_reports_allowed and not telemetry_restricted


## Engine --analytics= value. The question is about the Hub, so a yes is never passed on.
## Empty leaves the editor with its own setting, which sends nothing until somebody turns it on there.
func editor_analytics_consent() -> String:
	return "declined" if telemetry_restricted or (data_collection_decided and not data_collection_enabled) else ""


func _apply_data_collection() -> void:
	var agreed := has_data_collection_consent()
	ProjectSettings.set_setting("application/crash_reporter/enabled", has_crash_report_consent())
	if telemetry_restricted:
		_discard_crash_reports()
	# HubAnalytics sends the events. Since 0.9.125 the engine reaches the same address and would count every start twice.
	ProjectSettings.set_setting("application/analytics/enabled", false)
	data_collection_changed.emit()
	if not Engine.has_singleton("Analytics"):
		return
	var analytics: Object = Engine.get_singleton("Analytics")
	if analytics == null:
		return
	if analytics.has_method("set_consent"):
		analytics.call("set_consent", agreed)
	if analytics.has_method("set_anonymous"):
		analytics.call("set_anonymous", true)
	# The engine keeps no crash dump and starts no reporter without this answer.
	if analytics.has_method("set_category_consent"):
		analytics.call("set_category_consent", "crashes", has_crash_report_consent())


func _discard_crash_reports() -> void:
	if not Engine.has_singleton("CrashReporter"):
		return
	var reporter: Object = Engine.get_singleton("CrashReporter")
	if not reporter.has_method("get_pending_reports") or not reporter.has_method("discard_report"):
		return
	for report: Dictionary in reporter.call("get_pending_reports"):
		reporter.call("discard_report", str(report.get("id", "")))
