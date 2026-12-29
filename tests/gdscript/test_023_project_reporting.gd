extends AutoworkTest

const Wizard = preload("res://scripts/gdscript/connect_games_wizard.gd")
const PublishView = preload("res://scripts/gdscript/publish_view.gd")
const GAME := "11111111-1111-4111-8111-111111111111"
const OTHER := "22222222-2222-4222-8222-222222222222"
const POLICY := "https://example.org/privacy"


func test_023_project_reporting() -> void:
	var directory := OS.get_user_data_dir().path_join("reporting-%s" % Time.get_ticks_usec())
	assert_eq(DirAccess.make_dir_recursive_absolute(directory), OK, "create test directory")
	var file := directory.path_join("project.godot")
	var cfg := ConfigFile.new()
	cfg.set_value("application", "config/name", "Test project")
	assert_eq(cfg.save(file), OK, "create isolated project")

	# Linking without setup leaves both reporting toggles untouched.
	assert_eq(Wizard._configure_project(file, GAME, false, true, true, ""), "", "link only")
	cfg.load(file)
	assert_false(cfg.has_section_key("application", "analytics/enabled"), "no implicit analytics")
	assert_false(cfg.has_section_key("application", "crash_reporter/enabled"), "no implicit crashes")

	# Invalid privacy policies are rejected without overwriting existing game link.
	for bad in ["", "http://example.org", "https://a@b.org", "https://example.org/x?t=1", "https://localhost"]:
		assert_true(Wizard._configure_project(file, OTHER, true, true, true, bad).contains("HTTPS"), "reject unsafe policy")
	cfg.load(file)
	assert_eq(cfg.get_value("blazium", "game/game_uid"), GAME, "invalid policy leaves the original link")

	# Crash reports only, with scene/actions and logs left off by default.
	assert_eq(Wizard._configure_project(file, GAME, true, true, false, POLICY), "", "crashes only default")
	cfg.load(file)
	assert_eq(cfg.get_value("application", "crash_reporter/upload_mode"), 3, "window on desktop, the game itself elsewhere")
	assert_true(cfg.get_value("application", "crash_reporter/android_exit_record"), "read Android's record")
	assert_true(cfg.get_value("application", "crash_reporter/require_user_consent"), "crash consent")
	assert_false(cfg.get_value("application", "crash_reporter/capture_context"), "context off by default")
	assert_false(cfg.get_value("application", "crash_reporter/include_scene_tree"), "scene tree off by default")
	assert_false(cfg.get_value("application", "crash_reporter/include_logs"), "logs off by default")
	assert_false(cfg.get_value("application", "crash_reporter/include_screenshot"), "screenshots off")
	assert_false(cfg.get_value("application", "analytics/enabled"), "separate analytics choice")
	assert_eq(cfg.get_value("application", "config/version"), "0.1.0", "first version")
	assert_true(cfg.get_value("blazium", "game/export_build_manifest"), "generate upload manifest")

	# Separate opt-in for scene + recent actions vs log tail.
	assert_eq(Wizard._configure_project(file, GAME, true, true, false, POLICY, true, false), "", "context only")
	cfg.load(file)
	assert_true(cfg.get_value("application", "crash_reporter/capture_context"), "context enabled")
	assert_true(cfg.get_value("application", "crash_reporter/include_scene_tree"), "scene tree enabled")
	assert_false(cfg.get_value("application", "crash_reporter/include_logs"), "logs still off")
	assert_false(cfg.get_value("application", "crash_reporter/include_screenshot"), "screenshots still off")

	assert_eq(Wizard._configure_project(file, GAME, true, true, false, POLICY, false, true), "", "logs only")
	cfg.load(file)
	assert_false(cfg.get_value("application", "crash_reporter/capture_context"), "context off")
	assert_false(cfg.get_value("application", "crash_reporter/include_scene_tree"), "scene tree off")
	assert_true(cfg.get_value("application", "crash_reporter/include_logs"), "logs enabled")
	assert_false(cfg.get_value("application", "crash_reporter/include_screenshot"), "screenshots still off")

	assert_eq(Wizard._configure_project(file, GAME, true, true, true, POLICY, true, true), "", "all opt-ins enabled")
	cfg.load(file)
	assert_true(cfg.get_value("application", "crash_reporter/capture_context"), "context on")
	assert_true(cfg.get_value("application", "crash_reporter/include_scene_tree"), "scene tree on")
	assert_true(cfg.get_value("application", "crash_reporter/include_logs"), "logs on")
	assert_true(cfg.get_value("application", "analytics/enabled"), "analytics on")

	# Switching games without re-running reporting setup refuses stale target.
	assert_true(Wizard._configure_project(file, OTHER, false, false, false, "").contains("another game"), "no stale reporting target")

	# Analytics only preserves version, clears stale build_id, disables sidecar.
	cfg.set_value("application", "config/version", "2.0.0-beta")
	cfg.set_value("application", "analytics/build_id", "stale")
	cfg.save(file)
	assert_eq(Wizard._configure_project(file, OTHER, true, false, true, POLICY), "", "analytics only")
	cfg.load(file)
	assert_eq(cfg.get_value("application", "crash_reporter/upload_mode"), 0, "disable sending")
	assert_false(cfg.get_value("application", "crash_reporter/android_exit_record"), "leave Android's record alone")
	assert_true(cfg.get_value("application", "analytics/enabled"), "enable launch events")
	assert_true(cfg.get_value("application", "analytics/anonymous"), "anonymous")
	assert_true(cfg.get_value("application", "analytics/require_user_consent"), "analytics consent")
	assert_false(cfg.get_value("application", "analytics/install_health"), "no installation ID")
	assert_eq(cfg.get_value("application", "crash_reporter/app_id"), OTHER, "effective app")
	assert_eq(cfg.get_value("application", "analytics/app_id"), OTHER, "analytics app")
	assert_eq(cfg.get_value("application", "analytics/build_id"), "", "inherit the release version")
	assert_eq(cfg.get_value("application", "config/version"), "2.0.0-beta", "preserve existing version")
	assert_eq(cfg.get_value("application", "config/name"), "Test project", "unrelated settings")

	# Disabling both features stops writing manifests and turns off both switches.
	assert_eq(Wizard._configure_project(file, GAME, true, false, false, ""), "", "disable")
	cfg.load(file)
	assert_false(cfg.get_value("application", "crash_reporter/enabled"), "crashes off")
	assert_eq(cfg.get_value("application", "crash_reporter/upload_mode"), 0, "sending off")
	assert_false(cfg.get_value("application", "analytics/enabled"), "analytics off")
	assert_false(cfg.get_value("blazium", "game/export_build_manifest"), "stop writing manifests")

	# Preview summary documents minimum template versions, crash reporter 0.1.13+, and each opt-in.
	var preview_all := Wizard._build_preview_text("1.0.0", false, true, true, true, true)
	assert_true(preview_all.contains(Wizard.MIN_TEMPLATE_VERSION_48), "preview names 4.8 min template")
	assert_true(preview_all.contains(Wizard.MIN_TEMPLATE_VERSION_43), "preview names 4.3 min template")
	assert_true(preview_all.contains("0.1.13+"), "preview names min crash reporter version")
	assert_true(preview_all.contains("scene path"), "preview lists context option")
	assert_true(preview_all.contains("redacted game log"), "preview lists log option")
	assert_true(preview_all.contains("macOS, Android and iOS have no report window"), "preview explains the other systems")
	assert_true(preview_all.contains("if the player agreed"), "preview names the player's choice")
	var preview_off := Wizard._build_preview_text("1.0.0", false, false, false, false, false)
	assert_true(preview_off.contains("write and send nothing"), "preview states off-by-default behavior")

	# Version length guard.
	cfg.set_value("application", "config/version", "1".repeat(33))
	assert_eq(cfg.save(file), OK, "save a version too long to publish")
	assert_true(Wizard._configure_project(file, GAME, true, true, true, POLICY).contains("32"), "show the published version limit")

	DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(directory)


func _connected_project(settings: Dictionary) -> String:
	var directory := OS.get_user_data_dir().path_join("systems-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var cfg := ConfigFile.new()
	cfg.set_value("application", "config/name", "Moss Garden")
	cfg.set_value("application", "crash_reporter/enabled", true)
	cfg.set_value("application", "crash_reporter/upload_mode", 2)
	cfg.set_value("application", "crash_reporter/app_id", GAME)
	cfg.set_value("application", "crash_reporter/require_user_consent", true)
	cfg.set_value("application", "crash_reporter/include_logs", true)
	cfg.set_value("blazium", "game/game_uid", GAME)
	for key in settings:
		cfg.set_value("application", "crash_reporter/" + key, settings[key])
	cfg.save(directory.path_join("project.godot"))
	return directory.path_join("project.godot")


func _remove(file: String) -> void:
	DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(file.get_base_dir())


func test_023_connected_project_only_changes_when_the_person_says_so() -> void:
	var file := _connected_project({})
	var before := FileAccess.get_file_as_string(file)
	assert_true(PublishView.lacks_mobile_crash_reports(file.get_base_dir()), "Publish page offers it")

	var wizard = Wizard.new()
	add_child(wizard)
	# The suites run before the tree starts, so nothing calls this yet.
	if wizard._form == null:
		wizard._ready()
	var cfg := ConfigFile.new()
	cfg.load(file)
	wizard._systems_missing = Wizard.only_reports_on_desktop(cfg)
	wizard._update_preview()
	assert_true(wizard._systems_check.visible, "window offers it")
	assert_false(wizard._systems_check.button_pressed, "not ticked for the person")
	wizard._config_telemetry_check.button_pressed = true
	wizard._update_preview()
	assert_false(wizard._systems_check.visible, "Set up reporting includes it")
	wizard.queue_free()
	assert_eq(FileAccess.get_file_as_string(file), before, "looking changes nothing")

	assert_eq(Wizard._configure_project(file, GAME, false, true, false, ""), "", "connect again without the change")
	cfg.load(file)
	assert_eq(cfg.get_value("application", "crash_reporter/upload_mode"), 2, "mode stays")
	assert_false(cfg.has_section_key("application", "crash_reporter/android_exit_record"), "Android stays")

	assert_eq(Wizard._configure_project(file, GAME, false, true, false, "", false, false, true), "", "connect again with the change")
	cfg.load(file)
	assert_eq(cfg.get_value("application", "crash_reporter/upload_mode"), 3, "mode is Both")
	assert_true(cfg.get_value("application", "crash_reporter/android_exit_record"), "Android is on")
	assert_true(cfg.get_value("application", "crash_reporter/include_logs"), "other settings stay")
	assert_false(PublishView.lacks_mobile_crash_reports(file.get_base_dir()), "nothing left to offer")
	_remove(file)


func test_023_no_offer_and_no_change_where_it_does_not_fit() -> void:
	for settings in [{"enabled": false}, {"upload_mode": 0}, {"upload_mode": 1}, {"upload_mode": 3}, {"upload_mode.macos": 1}]:
		var file := _connected_project(settings)
		assert_false(PublishView.lacks_mobile_crash_reports(file.get_base_dir()), "no offer for %s" % settings)
		Wizard._configure_project(file, GAME, false, true, false, "", false, false, true)
		var cfg := ConfigFile.new()
		cfg.load(file)
		assert_eq(cfg.get_value("application", "crash_reporter/upload_mode"), settings.get("upload_mode", 2), "mode stays for %s" % settings)
		assert_false(cfg.has_section_key("application", "crash_reporter/android_exit_record"), "Android stays for %s" % settings)
		_remove(file)
	# Without the player's consent nothing is widened.
	var open := _connected_project({"require_user_consent": false})
	assert_true(Wizard._configure_project(open, GAME, false, true, false, "", false, false, true).contains("consent"), "consent comes first")
	_remove(open)
