extends AutoworkTest


func test_015_sidecar_filename_for_os() -> void:
	assert_eq(HubCli.sidecar_filename_for("Windows"), "crash_reporter.exe", "windows name")
	assert_eq(HubCli.sidecar_filename_for("Linux"), "crash_reporter", "linux name")
	assert_eq(HubCli.sidecar_filename_for("macOS"), "crash_reporter", "macos name")


func test_015_project_does_not_require_reporter_sha() -> void:
	var sha := String(ProjectSettings.get_setting("crash_reporter/reporter_sha256", ""))
	assert_eq(sha, "", "sha left empty so the sidecar can update independently")


func test_015_sidecar_path_missing_is_empty() -> void:
	assert_eq(HubCli.sidecar_path_in(""), "", "empty dir")
	assert_eq(HubCli.sidecar_path_in("C:/no-such-hub-sidecar-dir-xyz"), "", "missing dir")
	var args := HubCli.crash_reporter_cli_args_for("C:/no-such-hub-sidecar-dir-xyz")
	assert_eq(args.size(), 0, "no flag when file missing")


func test_015_sidecar_path_and_launch_args_when_present() -> void:
	var dir := OS.get_cache_dir().path_join("hub_sidecar_launch_test")
	DirAccess.make_dir_recursive_absolute(dir)
	var dest := dir.path_join(HubCli.sidecar_filename())
	var f := FileAccess.open(dest, FileAccess.WRITE)
	assert_true(f != null, "wrote sidecar stub")
	f.store_string("ok")
	f.close()
	assert_eq(HubCli.sidecar_path_in(dir), dest, "found next to hub dir")
	var args := HubCli.crash_reporter_cli_args_for(dir)
	assert_eq(args.size(), 2, "flag + path")
	assert_eq(args[0], "--crash-reporter")
	assert_eq(args[1], dest)
	DirAccess.remove_absolute(dest)
	DirAccess.remove_absolute(dir)


## Every answer: decided, usage statistics, crash reports.
func test_015_the_editor_gets_only_what_was_agreed_for_it() -> void:
	var prev: Array = [HubSettings.data_collection_decided, HubSettings.data_collection_enabled, HubSettings.crash_reports_allowed]
	for answer: Array in [[false, false, false], [true, true, false], [true, true, true], [true, false, false], [true, false, true]]:
		HubSettings.data_collection_decided = answer[0]
		HubSettings.data_collection_enabled = answer[1]
		HubSettings.crash_reports_allowed = answer[2]
		for command: String in ["open", "run", "load"]:
			var launch := HubCli._with_editor_launch_args(PackedStringArray([command, "/proj"]))
			var line := " ".join(launch)
			assert_true(line.begins_with(command + " /proj"), line)
			assert_false(line.contains("accepted"), "never a yes for the editor: %s" % line)
			assert_false(line.contains("--analytics-mode"), line)
			assert_eq(launch.has("--analytics=declined"), answer[0] and not answer[1], line)
			assert_eq(launch.has("--no-crash-reporter"), not answer[2], line)
			if not answer[2]:
				assert_false(launch.has("--crash-reporter"), line)
	HubSettings.data_collection_decided = prev[0]
	HubSettings.data_collection_enabled = prev[1]
	HubSettings.crash_reports_allowed = prev[2]


func test_015_no_choice_that_contradicts_anonymous() -> void:
	var event: Dictionary = preload("res://scripts/gdscript/hub_analytics.gd").make_event("x", "s")
	assert_true(event["anonymous"], "always anonymous")
	for path: String in ["res://scenes/views/settings.tscn", "res://scenes/views/data_collection_prompt.tscn"]:
		assert_false(FileAccess.get_file_as_string(path).contains("nonymous"), path)
