extends AutoworkTest

const Learn = preload("res://scripts/gdscript/learn_view.gd")


func test_022_uses_cli_profiles() -> void:
	var rows := Learn.agent_rows({"agents": [
		{"id": "new-client", "name": "New Client", "status": "installed"},
		null,
		{"id": "new-client", "name": "Duplicate"},
		{"id": "", "name": "Missing ID"},
		{"id": "another", "name": "Another"},
	]})
	assert_eq(rows.size(), 2)
	assert_eq(str(rows[0].name), "New Client")
	assert_eq(str(rows[1].id), "another")
	assert_eq(Learn.agent_rows(null).size(), 0)
	assert_eq(Learn.agent_rows({"agents": {}}).size(), 0)


func test_022_requires_project_directory() -> void:
	assert_eq(Learn.agent_args("install", "project", "", "codex").size(), 0)
	assert_eq(Learn.agent_args("mcp-setup", "project", ".", "codex").size(), 0)
	var path := ProjectSettings.globalize_path("res://")
	for action in ["list", "install", "remove", "mcp-setup"]:
		var args := Learn.agent_args(action, "project", path, "codex")
		assert_eq(args[4], "--project-dir")
		assert_eq(args[5], path)
		assert_eq(args[7], "codex")
	assert_eq(Learn.agent_args("list", "global", "").size(), 4)


func test_022_large_inventory_uses_distinct_rows_and_one_shared_format() -> void:
	var agents: Array = []
	for index in range(17):
		agents.append({"id": "client-%d" % index, "name": "Client %d" % index,
			"status": "installed", "mcp_config_path": "client-%d.json" % index})
	for version in ["opencode", "opencode-v1"]:
		agents.append({"id": version, "name": version, "status": "installed", "mcp_config_path": "same.json"})
	agents.append({"id": null, "name": "Invalid"})
	agents.append({"id": "broken", "name": null})
	agents.append({"id": " opencode ", "name": "Duplicate"})
	var rows := Learn.agent_rows({"agents": agents})
	assert_eq(rows.size(), 19)
	var view := Learn.new()
	view._build_ui()
	view._show_agent_rows(rows)
	view._set_busy(false)
	assert_eq(view._agent_row.get_child_count(), 19)
	assert_eq(view._opencode_format.visible, true)
	assert_eq(view._configure_button.disabled, true)
	for index in [1, 2, 3]:
		view._opencode_format.select(index)
		view._set_busy(false)
		assert_eq(view._selected_for_setup("opencode"), index == 1)
		assert_eq(view._selected_for_setup("opencode-v1"), index == 2)
		assert_eq(view._selected_for_setup("client-3"), true)
		assert_eq(view._configure_button.disabled, false)
	view.free()


func test_022_no_format_prompt_for_independent_targets() -> void:
	var view := Learn.new()
	view._build_ui()
	view._show_agent_rows(Learn.agent_rows({"agents": [
		{"id": "opencode", "name": "V2", "status": "installed", "mcp_config_path": "current.json"},
		{"id": "opencode-v1", "name": "V1", "status": "installed", "mcp_config_path": "legacy.json"},
	]}))
	view._set_busy(false)
	assert_eq(view._opencode_format.visible, false)
	assert_eq(view._configure_button.disabled, false)
	assert_eq(view._selected_for_setup("opencode"), true)
	assert_eq(view._selected_for_setup("opencode-v1"), true)
	view.free()


func test_022_picker_matches_cli_inventory() -> void:
	const CLI_CLIENT_COUNT := 19
	var directory := OS.get_environment("HUB_AGENT_INVENTORY")
	if directory.is_empty() and OS.get_environment("GITHUB_ACTIONS") != "true":
		pending("Set HUB_AGENT_INVENTORY to the CLI list directory to run this integration check")
		return
	if not assert_eq(directory.is_absolute_path(), true, "CLI inventories are required in CI"):
		return

	var global_labels := {}
	for scope in ["global", "project"]:
		var path := directory.path_join(scope + ".json")
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		var rows := Learn.agent_rows(data)
		if not assert_eq(rows.size(), CLI_CLIENT_COUNT, scope + " distinct CLI clients"):
			return
		if not assert_eq(data.agents.size(), CLI_CLIENT_COUNT, scope + " raw CLI entries"):
			return
		assert_eq(data.get("ok"), true, scope + " CLI list succeeded")

		var view := Learn.new()
		view._build_ui()
		view._scope_option.select(1 if scope == "project" else 0)
		assert_eq(view._current_scope(), scope)
		view._show_agent_rows(rows)
		view._set_busy(false)
		assert_eq(view._agent_row.get_child_count(), CLI_CLIENT_COUNT, scope + " controls")
		assert_eq(view._agent_checks.size(), CLI_CLIENT_COUNT, scope + " distinct controls")
		var labels := {}
		for entry in data.agents:
			var id := str(entry.id)
			assert_eq(entry.get("scope"), scope, id + " CLI scope")
			labels[id] = entry.name
			var box: CheckBox = view._agent_checks.get(id)
			var attached := box != null and box.get_parent() == view._agent_row
			assert_eq(attached and box.visible and not box.disabled, true, scope + " " + id)
			if box:
				assert_eq(box.text, entry.name, scope + " " + id + " label")
		if scope == "global":
			global_labels = labels
		else:
			assert_eq(labels, global_labels, "both scopes offer the same clients")
		view.free()
