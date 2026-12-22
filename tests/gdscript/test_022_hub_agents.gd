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
