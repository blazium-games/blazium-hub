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


func _ready() -> void:
	if HubSelfTest != null and HubSelfTest.active:
		return
	add_theme_constant_override("separation", 10)
	_build_ui()
	_seed_first_party_catalog()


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
	_compat_option.add_item("All Versions")
	_compat_option.add_item("4.3")
	_compat_option.add_item("4.8")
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
	plbl.text = "Project"
	proj_row.add_child(plbl)
	_project_option = OptionButton.new()
	_project_option.fit_to_longest_item = false
	_project_option.custom_minimum_size = Vector2(200, 0)
	_project_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	proj_row.add_child(_project_option)
	var install_btn := Button.new()
	install_btn.text = "Install or update"
	install_btn.theme_type_variation = &"FilledButton"
	install_btn.pressed.connect(_on_install_selected)
	proj_row.add_child(install_btn)
	var remove_btn := Button.new()
	remove_btn.text = "Remove"
	remove_btn.pressed.connect(_on_remove_selected)
	proj_row.add_child(remove_btn)
	add_child(proj_row)

	_addons_list = ItemList.new()
	_addons_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_addons_list)

	_status_label = Label.new()
	_status_label.text = "Browse Blazium first-party and community add-ons."
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status_label)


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
	_project_option.clear()
	for p in (HubState.projects_list if HubState else []):
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var path := str(p.get("path", ""))
		_project_option.add_item(str(p.get("name", path.get_file())))
		_project_option.set_item_metadata(_project_option.item_count - 1, path)
		_project_option.set_item_tooltip(_project_option.item_count - 1, path)


func _render_list() -> void:
	_addons_list.clear()
	var q := _search_edit.text.strip_edges().to_lower()
	var compat := "" if _compat_option.selected == 0 else _compat_option.get_item_text(_compat_option.selected)
	for item in _catalog:
		var title := str(item.get("title", ""))
		var desc := str(item.get("description", ""))
		var c := str(item.get("compat", ""))
		if not q.is_empty() and not title.to_lower().contains(q) and not desc.to_lower().contains(q):
			continue
		if not compat.is_empty() and not c.contains(compat):
			continue
		var idx := _addons_list.add_item("%s  v%s  (%s · %s)" % [title, str(item.get("version", "")), str(item.get("author", "")), c])
		_addons_list.set_item_metadata(idx, item)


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


func _selected_project_dir() -> String:
	if _project_option.item_count == 0 or _project_option.selected < 0:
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
