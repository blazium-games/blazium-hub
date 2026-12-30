extends VBoxContainer
## Per-project Publish page:
## - Pre-flight checklist + export_presets.cfg multi-target inspector
## - Headless export with streaming logs
## - Async chauffeur upload (build, addfiles, addchangelog, builds symbols)
## - Post-upload virus scan + bundle-check polling, channel Promote & Rollback
## - Steam & itch.io deploy tabs (via blazium-cli deploy)
## - One-click GitHub Actions CI workflow generator

signal connect_games_requested(project_path: String)

const ConnectWizard := preload("res://scripts/gdscript/connect_games_wizard.gd")

var _selected_project: String = ""
var _selected_game_uid: String = ""
var _presets: Array[Dictionary] = []

var _project_option: OptionButton
var _status_label: Label
var _preflight_label: RichTextLabel
var _promote_btn: Button
var _presets_list: ItemList
var _channel_option: OptionButton
var _changelog_edit: TextEdit
var _symbols_check: CheckBox
var _output_log: TextEdit
var _builds_list: ItemList
var _tabs: TabContainer
var _steam_log: TextEdit
var _itch_log: TextEdit


func _ready() -> void:
	if HubSelfTest != null and HubSelfTest.active:
		return
	add_theme_constant_override("separation", 10)
	_build_ui()


func _build_ui() -> void:
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", 8)
	top.add_theme_constant_override("v_separation", 6)
	var lbl := Label.new()
	lbl.text = "Project"
	top.add_child(lbl)
	_project_option = OptionButton.new()
	_project_option.fit_to_longest_item = false
	_project_option.custom_minimum_size = Vector2(220, 0)
	_project_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_project_option.item_selected.connect(_on_project_selected)
	top.add_child(_project_option)
	var connect_btn := Button.new()
	connect_btn.text = "Link to a game…"
	connect_btn.tooltip_text = "Link this project to a Blazium Games listing and store its deploy key"
	connect_btn.pressed.connect(func():
		if not _selected_project.is_empty():
			connect_games_requested.emit(_selected_project))
	top.add_child(connect_btn)
	var ci_btn := Button.new()
	ci_btn.text = "Generate CI workflow"
	ci_btn.tooltip_text = "Write .github/workflows/blazium-publish.yml for automated CI publishing"
	ci_btn.pressed.connect(_on_generate_ci_workflow)
	top.add_child(ci_btn)
	add_child(top)

	_status_label = Label.new()
	_status_label.text = "Select a project to run pre-flight checks, export, and publish."
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status_label)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_tabs)

	# Tab 1: Blazium Games (Export + Chauffeur), scrolls on short windows
	var bg_scroll := ScrollContainer.new()
	bg_scroll.name = "Blazium Games"
	bg_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(bg_scroll)
	var bg_tab := VBoxContainer.new()
	bg_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bg_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bg_tab.add_theme_constant_override("separation", 8)
	bg_scroll.add_child(bg_tab)

	bg_tab.add_child(_step_label("1. Before you publish"))
	_preflight_label = RichTextLabel.new()
	_preflight_label.bbcode_enabled = true
	_preflight_label.fit_content = true
	_preflight_label.scroll_active = false
	_preflight_label.add_theme_constant_override("line_separation", 6)
	_preflight_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bg_tab.add_child(_preflight_label)

	bg_tab.add_child(_step_label("2. What to build"))
	var preset_hdr := Label.new()
	preset_hdr.text = "Pick one or more export presets. Hold Ctrl to pick several."
	preset_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preset_hdr.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	bg_tab.add_child(preset_hdr)
	_presets_list = ItemList.new()
	_presets_list.select_mode = ItemList.SELECT_MULTI
	_presets_list.custom_minimum_size = Vector2(0, 90)
	bg_tab.add_child(_presets_list)

	var opts_row := HFlowContainer.new()
	opts_row.add_theme_constant_override("h_separation", 8)
	opts_row.add_theme_constant_override("v_separation", 6)
	var ch_lbl := Label.new()
	ch_lbl.text = "Release to channel"
	ch_lbl.tooltip_text = "default is what players get. beta, alpha and nightly are opt-in."
	opts_row.add_child(ch_lbl)
	_channel_option = OptionButton.new()
	for ch in ["default", "beta", "alpha", "nightly"]:
		_channel_option.add_item(ch)
	opts_row.add_child(_channel_option)
	_symbols_check = CheckBox.new()
	_symbols_check.text = "Upload debug symbols"
	_symbols_check.tooltip_text = "Also upload .pdb / .sym / .dSYM files so crash reports get readable stacktraces"
	_symbols_check.button_pressed = true
	_symbols_check.set_meta("read_on_demand", true) # read by Export & publish
	opts_row.add_child(_symbols_check)
	bg_tab.add_child(opts_row)

	bg_tab.add_child(_step_label("3. Release details"))
	bg_tab.move_child(opts_row, bg_tab.get_child_count() - 1)
	var cl_lbl := Label.new()
	cl_lbl.text = "Release notes (optional, players see these)"
	bg_tab.add_child(cl_lbl)
	_changelog_edit = TextEdit.new()
	_changelog_edit.custom_minimum_size = Vector2(0, 65)
	_changelog_edit.placeholder_text = "- Fixed crash on startup\n- Added new level"
	bg_tab.add_child(_changelog_edit)

	bg_tab.add_child(_step_label("4. Publish"))
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 6)
	var preflight_btn := Button.new()
	preflight_btn.text = "Run checks"
	preflight_btn.pressed.connect(_run_preflight)
	actions.add_child(preflight_btn)
	var export_pub_btn := Button.new()
	export_pub_btn.text = "Export & publish"
	export_pub_btn.theme_type_variation = &"FilledButton"
	export_pub_btn.pressed.connect(_on_export_and_publish)
	actions.add_child(export_pub_btn)
	var scan_btn := Button.new()
	scan_btn.text = "Check virus scan"
	scan_btn.pressed.connect(_on_check_scans)
	actions.add_child(scan_btn)
	bg_tab.add_child(actions)

	bg_tab.add_child(_step_label("Recent builds"))
	var hist_hint := Label.new()
	hist_hint.text = "Pick a build to put it live on the channel above, or roll the main app's channel back to its previous build."
	hist_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hist_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	bg_tab.add_child(hist_hint)
	_builds_list = ItemList.new()
	_builds_list.custom_minimum_size = Vector2(0, 80)
	_builds_list.item_selected.connect(func(_i): _update_release_buttons())
	bg_tab.add_child(_builds_list)
	var release_row := HFlowContainer.new()
	release_row.add_theme_constant_override("h_separation", 8)
	_promote_btn = Button.new()
	_promote_btn.text = "Put selected build live"
	_promote_btn.pressed.connect(_on_promote_selected)
	release_row.add_child(_promote_btn)
	var rollback_btn := Button.new()
	rollback_btn.text = "Roll back channel"
	rollback_btn.tooltip_text = "Put the main app's previous build back live. Roll back a demo or another app on the Builds page of the website."
	rollback_btn.pressed.connect(_on_rollback_channel)
	release_row.add_child(rollback_btn)
	bg_tab.add_child(release_row)
	_update_release_buttons()

	_output_log = TextEdit.new()
	_output_log.editable = false
	_output_log.placeholder_text = "Export and upload output shows up here."
	_output_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_output_log.custom_minimum_size = Vector2(0, 110)
	bg_tab.add_child(_output_log)

	# Tab 2: Steam
	var steam_tab := VBoxContainer.new()
	steam_tab.name = "Steam"
	steam_tab.add_theme_constant_override("separation", 8)
	_tabs.add_child(steam_tab)
	var s_row := HFlowContainer.new()
	s_row.add_theme_constant_override("h_separation", 8)
	s_row.add_theme_constant_override("v_separation", 6)
	for pair in [["Dry Run", ["deploy", "steam", "dry-run"]], ["Upload Build", ["deploy", "steam", "upload"]], ["Set Live", ["deploy", "steam", "set-live"]], ["Steam Guard", ["deploy", "steam", "guard"]]]:
		var b := Button.new()
		b.text = pair[0]
		var cmd_args: Array = pair[1]
		b.pressed.connect(func(): _run_deploy_cli(cmd_args, _steam_log))
		s_row.add_child(b)
	steam_tab.add_child(s_row)
	_steam_log = TextEdit.new()
	_steam_log.editable = false
	_steam_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	steam_tab.add_child(_steam_log)

	# Tab 3: itch.io
	var itch_tab := VBoxContainer.new()
	itch_tab.name = "itch"
	itch_tab.add_theme_constant_override("separation", 8)
	_tabs.add_child(itch_tab)
	var i_row := HFlowContainer.new()
	i_row.add_theme_constant_override("h_separation", 8)
	i_row.add_theme_constant_override("v_separation", 6)
	for pair in [["Login (butler)", ["deploy", "itch", "login"]], ["Push Build", ["deploy", "itch", "push"]]]:
		var b := Button.new()
		b.text = pair[0]
		var cmd_args: Array = pair[1]
		b.pressed.connect(func(): _run_deploy_cli(cmd_args, _itch_log))
		i_row.add_child(b)
	itch_tab.add_child(i_row)
	_itch_log = TextEdit.new()
	_itch_log.editable = false
	_itch_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	itch_tab.add_child(_itch_log)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, "itch.io")


func reload(target_project: String = "") -> void:
	_project_option.clear()
	var projects: Array = HubState.projects_list if HubState else []
	var sel_idx := 0
	for i in projects.size():
		var p: Variant = projects[i]
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var path := str(p.get("path", ""))
		var nm := str(p.get("name", path.get_file()))
		_project_option.add_item(nm)
		_project_option.set_item_metadata(_project_option.item_count - 1, path)
		_project_option.set_item_tooltip(_project_option.item_count - 1, path)
		if not target_project.is_empty() and path == target_project:
			sel_idx = _project_option.item_count - 1
	if _project_option.item_count > 0:
		_project_option.select(sel_idx)
		_on_project_selected(sel_idx)
	else:
		_status_label.text = "Add a project on the Projects page first, then publish it from here."


func _on_project_selected(idx: int) -> void:
	_selected_project = str(_project_option.get_item_metadata(idx))
	_status_label.text = "Check the list below, pick export presets, then Export & publish."
	_selected_game_uid = HubSession.read_project_game_uid(_selected_project) if HubSession else ""
	_load_export_presets()
	_run_preflight()
	_load_builds()


static func parse_export_presets(project_dir: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var path := project_dir.path_join("export_presets.cfg")
	if not FileAccess.file_exists(path):
		return out
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return out
	for sec in cfg.get_sections():
		if sec.begins_with("preset.") and not sec.ends_with(".options"):
			out.append({
				"name": str(cfg.get_value(sec, "name", sec)),
				"platform": str(cfg.get_value(sec, "platform", "")),
				"export_path": str(cfg.get_value(sec, "export_path", "")),
			})
	return out


func _load_export_presets() -> void:
	_presets_list.clear()
	_presets = parse_export_presets(_selected_project)
	for p in _presets:
		_presets_list.add_item(Locale.fmt("%s (%s) -> %s", [p["name"], p["platform"], p["export_path"]]))
	if _presets.is_empty():
		var idx := _presets_list.add_item("No export presets yet. Add them in the editor: Project > Export.")
		_presets_list.set_item_disabled(idx, true)


func _run_preflight() -> void:
	if _selected_project.is_empty():
		return
	var checks: Array[String] = []
	if _selected_game_uid.is_empty():
		checks.append("Needs work: not linked to a Blazium Games listing yet (use Link to a game)")
	else:
		checks.append(Locale.fmt("OK: linked to game %s", [_selected_game_uid]))
	var has_presets := not _presets.is_empty()
	checks.append((Locale.fmt("OK: %d export preset(s)", [_presets.size()])) if has_presets else "Needs work: no export presets")
	var has_plugin := FileAccess.file_exists(_selected_project.path_join("addons/blazium_games/plugin.cfg"))
	checks.append("OK: Blazium Games add-on installed" if has_plugin else "Optional: Blazium Games add-on (sign-in, achievements, bug reporter)")
	var has_blaze := FileAccess.file_exists(_selected_project.path_join("game.blaze")) or FileAccess.file_exists(_selected_project.path_join("build.yml"))
	checks.append("OK: game.blaze / build.yml found" if has_blaze else "Optional: game.blaze / build.yml")
	if not _selected_game_uid.is_empty() and lacks_mobile_crash_reports(_selected_project):
		checks.append("Optional: crash reports from macOS, Android and iOS (use Link to a game)")
	if HubSession and HubSession.is_authenticated() and not _selected_game_uid.is_empty():
		var lint: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games/%s/lint" % _selected_game_uid)
		if bool(lint.get("ok", false)):
			var ldata: Variant = lint.get("data", {})
			var errs: Array = ldata.get("errors", []) if typeof(ldata) == TYPE_DICTIONARY else []
			checks.append("OK: store page passes its checks" if errs.is_empty() else Locale.fmt("Needs work: %d store page problem(s), see Overview", [errs.size()]))
	_preflight_label.text = preflight_bbcode(checks)


static func lacks_mobile_crash_reports(project_dir: String) -> bool:
	for fname in ["project.blazium", "project.godot"]:
		var path := project_dir.path_join(fname)
		if FileAccess.file_exists(path):
			var cfg := ConfigFile.new()
			return cfg.load(path) == OK and ConnectWizard.only_reports_on_desktop(cfg)
	return false


func _step_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", preload("res://assets/DMSans-ExtraBold.ttf"))
	l.add_theme_font_size_override("font_size", 17)
	return l


func _update_release_buttons() -> void:
	if _promote_btn == null:
		return
	var has_sel := not _builds_list.get_selected_items().is_empty()
	_promote_btn.disabled = not has_sel
	_promote_btn.tooltip_text = "Make this build what players on the channel get" if has_sel else "Pick a build in the list first"


## "OK: ..." / "Needs work: ..." / "Optional: ..." lines as colored, readable rows.
static func preflight_bbcode(checks: Array) -> String:
	var rows := PackedStringArray()
	for c in checks:
		var line := str(c)
		var tag := "[color=#ffffffa8]•[/color]"
		var text := line
		if line.begins_with("OK: "):
			tag = "[color=#6bd98c][b]Ready[/b][/color]"
			text = line.trim_prefix("OK: ")
		elif line.begins_with("Needs work: "):
			tag = "[color=#f5a047][b]To do[/b][/color]"
			text = line.trim_prefix("Needs work: ")
		elif line.begins_with("Optional: "):
			tag = "[color=#ffffff8c][b]Optional[/b][/color]"
			text = line.trim_prefix("Optional: ")
		rows.append(Locale.fmt("%s   %s", [tag, text.replace("[", "[lb]")]))
	return "\n".join(rows)


func _load_builds() -> void:
	_builds_list.clear()
	if HubSession == null or not HubSession.is_authenticated() or _selected_game_uid.is_empty():
		return
	var res: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games/%s/builds" % _selected_game_uid)
	if not bool(res.get("ok", false)):
		_status_label.text = Locale.fmt("Couldn't load your builds: %s", [str(res.get("error", ""))])
		return
	var data: Variant = res.get("data", [])
	var items: Array = data if typeof(data) == TYPE_ARRAY else (data.get("builds", []) if typeof(data) == TYPE_DICTIONARY else [])
	for b in items:
		if typeof(b) != TYPE_DICTIONARY:
			continue
		var bid := str(b.get("uid", b.get("id", "")))
		var ver := str(b.get("version", bid))
		var st := str(b.get("status", b.get("scan_status", "")))
		var idx := _builds_list.add_item(Locale.fmt("%s   ·   %s", [ver, st if not st.is_empty() else "status unknown"]))
		_builds_list.set_item_metadata(idx, bid)
	_update_release_buttons()


func _append_log(line: String) -> void:
	_output_log.text += line + "\n"
	_output_log.scroll_vertical = INF


func _on_export_and_publish() -> void:
	if _selected_project.is_empty():
		return
	if _selected_game_uid.is_empty():
		_status_label.text = "Link this project to a Blazium Games listing first."
		return
	_output_log.text = ""
	var export_dir := _selected_project.path_join(".blazium_export")
	DirAccess.make_dir_recursive_absolute(export_dir)

	var sel_indices := _presets_list.get_selected_items()
	if not sel_indices.is_empty() and not _presets.is_empty():
		_status_label.text = "Running headless export…"
		for idx in sel_indices:
			if idx < 0 or idx >= _presets.size():
				continue
			var p := _presets[idx]
			var preset_name := str(p["name"])
			var out_path := str(p["export_path"])
			if out_path.is_empty():
				out_path = export_dir.path_join(preset_name.replace(" ", "_"))
			_append_log(Locale.fmt("Exporting preset '%s' -> %s", [preset_name, out_path]))
			var exp_res: Variant = await HubCli.run_json_async(PackedStringArray(["open", _selected_project, "--headless", "--args", "--export-release", "--args", preset_name, "--args", out_path]))
			if exp_res == null:
				_append_log(Locale.fmt("Export warning/error: %s", [HubCli.get_last_error()]))

	_status_label.text = "Uploading build via chauffeur…"
	var res: Dictionary = await HubSession.publish_with_chauffeur_async(
		PackedStringArray(["addfiles", export_dir, "--json"]),
		_selected_game_uid
	)
	_append_log(str(res.get("output", "")))
	if not bool(res.get("ok", false)):
		_status_label.text = Locale.fmt("Upload failed: %s", [str(res.get("error", ""))])
		return

	var changelog := _changelog_edit.text.strip_edges()
	if not changelog.is_empty():
		_append_log("Uploading changelog…")
		var cl_res: Dictionary = await HubSession.publish_with_chauffeur_async(
			PackedStringArray(["addchangelog", "--text", changelog, "--json"]),
			_selected_game_uid
		)
		_append_log(str(cl_res.get("output", "")))

	if _symbols_check.button_pressed:
		_append_log("Checking for debug symbols (.pdb/.sym/.dSYM)…")
		var sym_res: Dictionary = await HubSession.publish_with_chauffeur_async(
			PackedStringArray(["builds", "symbols", "push", export_dir, "--json"]),
			_selected_game_uid
		)
		_append_log(str(sym_res.get("output", "")))

	_status_label.text = "Build uploaded! Polling virus scan status…"
	await _on_check_scans()
	await _load_builds()


func _on_check_scans() -> void:
	if HubSession == null or not HubSession.is_authenticated() or _selected_game_uid.is_empty():
		return
	var res: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games/%s/scans" % _selected_game_uid)
	if bool(res.get("ok", false)):
		_append_log("Scan status: " + JSON.stringify(res.get("data", {})))
		_status_label.text = "Updated virus scan status."
	else:
		_status_label.text = Locale.fmt("Could not fetch scan status: %s", [str(res.get("error", ""))])


func _on_promote_selected() -> void:
	var sel := _builds_list.get_selected_items()
	if sel.is_empty() or _selected_game_uid.is_empty():
		_status_label.text = "Select a build from Recent Builds first."
		return
	var build_id := str(_builds_list.get_item_metadata(sel[0]))
	var ch := _channel_option.get_item_text(_channel_option.selected)
	var res: Dictionary = await HubSession.api_request_async(
		HTTPClient.METHOD_POST,
		"/private/games/%s/channels/%s/promote" % [_selected_game_uid, ch],
		{"build_id": build_id}
	)
	_status_label.text = Locale.fmt("Promoted %s to %s.", [build_id, ch]) if bool(res.get("ok", false)) else (Locale.fmt("Promote failed: %s", [str(res.get("error", ""))]))


## The empty app is the main app. Without app the service refuses to roll back a channel that several apps use.
static func rollback_path(game_uid: String, channel: String) -> String:
	return "/private/games/%s/channels/%s/rollback?app=" % [game_uid, channel]


func _on_rollback_channel() -> void:
	if _selected_game_uid.is_empty():
		return
	var ch := _channel_option.get_item_text(_channel_option.selected)
	var res: Dictionary = await HubSession.api_request_async(
		HTTPClient.METHOD_POST,
		rollback_path(_selected_game_uid, ch),
		{}
	)
	_status_label.text = Locale.fmt("Rolled back the main app on channel %s.", [ch]) if bool(res.get("ok", false)) else (Locale.fmt("Rollback failed: %s", [str(res.get("error", ""))]))


func _run_deploy_cli(args: Array, target_log: TextEdit) -> void:
	var argv := PackedStringArray()
	for a in args:
		argv.append(str(a))
	target_log.text += "$ blazium-cli %s\n" % " ".join(argv)
	var data: Variant = await HubCli.run_json_async(argv)
	if data == null:
		target_log.text += Locale.fmt("ERROR: %s\n", [HubCli.get_last_error()])
	else:
		target_log.text += JSON.stringify(data, "  ") + "\n"
	target_log.scroll_vertical = INF


static func build_ci_workflow_yaml(presets: Array[Dictionary]) -> String:
	var preset_name := str(presets[0]["name"]) if not presets.is_empty() else "Linux/X11"
	return """name: Blazium Publish

on:
  workflow_dispatch:
  push:
    tags:
      - 'v*'

jobs:
  publish:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install blazium-cli & chauffeur
        run: |
          curl -fsSL https://cdn.blazium.app/tools/blazium-cli/install.sh | sh
          curl -fsSL https://cdn.blazium.online/tools/chauffeur/install.sh | sh
      - name: Install Blazium Editor + Export Templates
        run: blazium-cli install --templates
      - name: Export release build
        run: |
          mkdir -p dist
          blazium-cli open . --headless --args --export-release --args "%s" --args dist/game
      - name: Publish to Blazium Games
        env:
          BLAZIUM_ACCESS_TOKEN: ${{ secrets.BLAZIUM_ACCESS_TOKEN }}
          BLAZIUM_SECRET_KEY: ${{ secrets.BLAZIUM_SECRET_KEY }}
        run: chauffeur addfiles dist --json
""" % preset_name


func _on_generate_ci_workflow() -> void:
	if _selected_project.is_empty():
		_status_label.text = "Select a project first."
		return
	var wf_dir := _selected_project.path_join(".github/workflows")
	DirAccess.make_dir_recursive_absolute(wf_dir)
	var wf_path := wf_dir.path_join("blazium-publish.yml")
	var f := FileAccess.open(wf_path, FileAccess.WRITE)
	if f == null:
		_status_label.text = Locale.fmt("Could not write %s", [wf_path])
		return
	f.store_string(build_ci_workflow_yaml(_presets))
	f.close()
	_status_label.text = Locale.fmt("Generated %s", [wf_path])
	_append_log(Locale.fmt("Wrote GitHub Actions workflow: %s", [wf_path]))
