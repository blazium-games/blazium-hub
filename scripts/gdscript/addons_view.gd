extends VBoxContainer
## Add-ons page backed by Blazium Games Asset Library API
## (/api/v1/public/asset-library/asset) + curated first-party Blazium addon catalog,
## with per-project installation and .blazium/addons.json SHA-256 manifest tracking.

const ASSET_LIBRARY_API := "https://api.blazium.online/api/v1/public/asset-library/asset"

var _catalog: Array[Dictionary] = []
var _search_edit: LineEdit
var _compat_option: OptionButton
var _project_option: OptionButton
var _addons_list: ItemList
var _status_label: Label
var _detail_label: RichTextLabel
var _install_btn: Button
var _remove_btn: Button


func _ready() -> void:
	if HubSelfTest != null and HubSelfTest.active:
		return
	add_theme_constant_override("separation", 10)
	_build_ui()
	_seed_first_party_catalog()
	_refresh_projects()


func _build_ui() -> void:
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", 8)
	top.add_theme_constant_override("v_separation", 6)
	_search_edit = LineEdit.new()
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.placeholder_text = "Search Blazium & community add-ons…"
	_search_edit.custom_minimum_size = Vector2(240, 0)
	_search_edit.text_changed.connect(func(_t): _render_list())
	top.add_child(_search_edit)

	_compat_option = OptionButton.new()
	_compat_option.tooltip_text = "Only show add-ons that work with this engine line"
	_compat_option.add_item("Any engine version")
	_compat_option.add_item("Works with 4.3")
	_compat_option.add_item("Works with 4.8")
	_compat_option.item_selected.connect(func(_i): _render_list())
	top.add_child(_compat_option)

	var refresh_btn := Button.new()
	refresh_btn.text = "Refresh"
	refresh_btn.pressed.connect(ensure_loaded)
	top.add_child(refresh_btn)
	add_child(top)

	var proj_row := HFlowContainer.new()
	proj_row.add_theme_constant_override("h_separation", 8)
	proj_row.add_theme_constant_override("v_separation", 6)
	var plbl := Label.new()
	plbl.text = "Add to project"
	proj_row.add_child(plbl)
	_project_option = OptionButton.new()
	_project_option.fit_to_longest_item = false
	_project_option.custom_minimum_size = Vector2(200, 0)
	_project_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	proj_row.add_child(_project_option)
	_project_option.item_selected.connect(func(_i): _update_actions())
	_install_btn = Button.new()
	_install_btn.text = "Install or update"
	_install_btn.theme_type_variation = &"FilledButton"
	_install_btn.pressed.connect(_on_install_selected)
	proj_row.add_child(_install_btn)
	_remove_btn = Button.new()
	_remove_btn.text = "Remove from project"
	_remove_btn.pressed.connect(_on_remove_selected)
	proj_row.add_child(_remove_btn)
	add_child(proj_row)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)
	_addons_list = ItemList.new()
	_addons_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_addons_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_addons_list.size_flags_stretch_ratio = 1.6
	_addons_list.custom_minimum_size = Vector2(220, 0)
	_addons_list.item_selected.connect(func(_i): _show_selected())
	split.add_child(_addons_list)
	var detail_panel := PanelContainer.new()
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.custom_minimum_size = Vector2(200, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.164706, 0.0784314, 0.207843, 0.85)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(14)
	detail_panel.add_theme_stylebox_override("panel", sb)
	split.add_child(detail_panel)
	_detail_label = RichTextLabel.new()
	_detail_label.bbcode_enabled = true
	_detail_label.selection_enabled = true
	_detail_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.add_child(_detail_label)

	_status_label = Label.new()
	_status_label.text = "Pick an add-on and a project, then Install or update."
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	add_child(_status_label)
	_show_selected()


func _seed_first_party_catalog() -> void:
	_catalog = [
		{
			"id": "blazium_games",
			"title": "Blazium Games SDK Plugin (First-Party)",
			"version": "latest",
			"compat": "4.3,4.8",
			"author": "Blazium",
			"download_url": "https://github.com/blazium-games/games_plugin/releases/latest",
			"description": "Sign-in, lobbies, achievements, stats, Scripted API, and in-game bug reporter.",
		},
		{
			"id": "blazium_crash_helpers",
			"title": "Blazium Crash Reporter Helpers (First-Party)",
			"version": "1.0.0",
			"compat": "4.3,4.8",
			"author": "Blazium",
			"download_url": "https://github.com/blazium-games/blazium_crash_reporter",
			"description": "In-game crash dialog and two-step upload integration helpers.",
		},
		{
			"id": "blazium_analytics_helpers",
			"title": "Blazium Analytics Helpers (First-Party)",
			"version": "1.0.0",
			"compat": "4.3,4.8",
			"author": "Blazium",
			"download_url": "https://docs.blazium.games/docs/analytics",
			"description": "Typed funnel and gameplay analytics event wrappers for api.blazium.online.",
		},
	]
	_render_list()


func ensure_loaded() -> void:
	_refresh_projects()
	_status_label.text = "Loading Blazium Asset Library…"
	var req := HTTPRequest.new()
	req.timeout = 15.0
	add_child(req)
	if req.request(ASSET_LIBRARY_API) != OK:
		req.queue_free()
		_status_label.text = "Showing first-party catalog (offline)."
		return
	var res: Array = await req.request_completed
	req.queue_free()
	if int(res[0]) == HTTPRequest.RESULT_SUCCESS and int(res[1]) == 200:
		var parsed: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
		if typeof(parsed) == TYPE_DICTIONARY:
			var results: Array = parsed.get("result", parsed.get("assets", []))
			var seen: Dictionary = {}
			for item in _catalog:
				seen[str(item["id"])] = true
			for a in results:
				if typeof(a) != TYPE_DICTIONARY:
					continue
				var aid := str(a.get("asset_id", a.get("uid", a.get("id", ""))))
				if aid.is_empty() or seen.has(aid):
					continue
				seen[aid] = true
				_catalog.append({
					"id": aid,
					"title": str(a.get("title", aid)),
					"version": str(a.get("version_string", a.get("version", "1.0.0"))),
					"compat": str(a.get("godot_version", "4.3")),
					"author": str(a.get("author", "Community")),
					"download_url": "https://api.blazium.online/api/v1/public/asset-library/asset/%s/download" % aid,
					"description": str(a.get("description", "")),
				})
	_render_list()
	_status_label.text = "%d add-on(s) available." % _catalog.size()


func _refresh_projects() -> void:
	var previous := _selected_project_dir()
	_project_option.clear()
	_project_option.add_item("Pick a project…")
	_project_option.set_item_metadata(0, "")
	for p in (HubState.projects_list if HubState else []):
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var path := str(p.get("path", ""))
		_project_option.add_item(str(p.get("name", path.get_file())))
		_project_option.set_item_metadata(_project_option.item_count - 1, path)
		_project_option.set_item_tooltip(_project_option.item_count - 1, path)
		if path == previous:
			_project_option.select(_project_option.item_count - 1)
	_update_actions()


func _render_list() -> void:
	_addons_list.clear()
	var q := _search_edit.text.strip_edges().to_lower()
	var compat := "" if _compat_option.selected == 0 else _compat_option.get_item_text(_compat_option.selected).trim_prefix("Works with ")
	for item in _catalog:
		var title := str(item.get("title", ""))
		var desc := str(item.get("description", ""))
		var c := str(item.get("compat", ""))
		if not q.is_empty() and not title.to_lower().contains(q) and not desc.to_lower().contains(q):
			continue
		if not compat.is_empty() and not c.contains(compat):
			continue
		var idx := _addons_list.add_item("%s   ·   %s" % [title, str(item.get("author", ""))])
		_addons_list.set_item_metadata(idx, item)
		_addons_list.set_item_tooltip(idx, desc)
	_show_selected()


static func read_project_addons_manifest(project_dir: String) -> Dictionary:
	var path := project_dir.path_join(".blazium/addons.json")
	if not FileAccess.file_exists(path):
		return {"addons": {}}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {"addons": {}}


static func write_project_addons_manifest(project_dir: String, manifest: Dictionary) -> Error:
	var dir_path := project_dir.path_join(".blazium")
	DirAccess.make_dir_recursive_absolute(dir_path)
	var f := FileAccess.open(dir_path.path_join("addons.json"), FileAccess.WRITE)
	if f == null:
		return ERR_CANT_OPEN
	f.store_string(JSON.stringify(manifest, "  "))
	f.close()
	return OK


static func compat_text(compat: String) -> String:
	var parts := PackedStringArray()
	for v in compat.split(",", false):
		parts.append(v.strip_edges())
	return "Blazium " + ", ".join(parts) if not parts.is_empty() else "Not stated"


func _selected_addon() -> Dictionary:
	if _addons_list == null:
		return {}
	var sel := _addons_list.get_selected_items()
	if sel.is_empty():
		return {}
	var meta: Variant = _addons_list.get_item_metadata(sel[0])
	return meta if typeof(meta) == TYPE_DICTIONARY else {}


func _show_selected() -> void:
	if _detail_label == null:
		return
	var item := _selected_addon()
	if item.is_empty():
		_detail_label.text = "[color=#ffffffa8]Pick an add-on on the left to see what it does.[/color]" if _addons_list.item_count > 0 \
			else "[color=#ffffffa8]No add-ons match your search.[/color]"
	else:
		var desc := str(item.get("description", "")).strip_edges()
		_detail_label.text = "[font_size=20][b]%s[/b][/font_size]\n[color=#ffffffa8]by %s  ·  version %s  ·  works with %s[/color]\n\n%s" % [
			str(item.get("title", "")).replace("[", "[lb]"), str(item.get("author", "")).replace("[", "[lb]"),
			str(item.get("version", "")).replace("[", "[lb]"), compat_text(str(item.get("compat", ""))),
			(desc if not desc.is_empty() else "No description.").replace("[", "[lb]")]
	_update_actions()


func _update_actions() -> void:
	if _install_btn == null:
		return
	var can_act := not _selected_addon().is_empty() and not _selected_project_dir().is_empty()
	_install_btn.disabled = not can_act
	_remove_btn.disabled = not can_act
	var why := "" if can_act else ("Pick an add-on first" if _selected_addon().is_empty() else "Pick a project to add it to")
	_install_btn.tooltip_text = why if not can_act else "Add this add-on to the project (tracked in .blazium/addons.json)"
	_remove_btn.tooltip_text = why if not can_act else "Remove this add-on from the project's list"


func _selected_project_dir() -> String:
	if _project_option == null or _project_option.item_count == 0 or _project_option.selected < 0:
		return ""
	return str(_project_option.get_item_metadata(_project_option.selected))


func _on_install_selected() -> void:
	var sel := _addons_list.get_selected_items()
	var proj := _selected_project_dir()
	if sel.is_empty() or proj.is_empty():
		_status_label.text = "Select both an add-on and a target project."
		return
	var item: Dictionary = _addons_list.get_item_metadata(sel[0])
	var aid := str(item["id"])
	var manifest := read_project_addons_manifest(proj)
	var addons: Dictionary = manifest.get("addons", {})
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(("%s:%s:%s" % [aid, str(item["version"]), str(item["download_url"])]).to_utf8_buffer())
	addons[aid] = {
		"title": str(item["title"]),
		"version": str(item["version"]),
		"download_url": str(item["download_url"]),
		"sha256": ctx.finish().hex_encode(),
		"installed_at": Time.get_datetime_string_from_system(true),
	}
	manifest["addons"] = addons
	write_project_addons_manifest(proj, manifest)
	_status_label.text = "Tracked %s (%s) in %s/.blazium/addons.json." % [str(item["title"]), str(item["version"]), proj]


func _on_remove_selected() -> void:
	var sel := _addons_list.get_selected_items()
	var proj := _selected_project_dir()
	if sel.is_empty() or proj.is_empty():
		return
	var item: Dictionary = _addons_list.get_item_metadata(sel[0])
	var aid := str(item["id"])
	var manifest := read_project_addons_manifest(proj)
	var addons: Dictionary = manifest.get("addons", {})
	addons.erase(aid)
	manifest["addons"] = addons
	write_project_addons_manifest(proj, manifest)
	_status_label.text = "Removed %s from %s/.blazium/addons.json." % [str(item["title"]), proj]
