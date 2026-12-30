extends SceneTree
## Headless Autowork entry: GDScript + Luau Hub suites.


func _initialize() -> void:
	if not ClassDB.class_exists("Autowork"):
		push_error("Autowork module is required (use a Blazium editor build with module_autowork_enabled=yes)")
		quit(1)
		return

	var autowork = ClassDB.instantiate("Autowork")
	root.add_child(autowork)

	# Apply .autoworkconfig.json before extra dirs so include_subdirs is set first.
	# Config suffix is .gd only; Luau is added below with its own suffix.
	if ClassDB.class_exists("AutoworkConfig"):
		var cfg = ClassDB.instantiate("AutoworkConfig")
		cfg.load_options("res://.autoworkconfig.json")
		cfg.apply_options(autowork)

	# Luau AutoworkTest scripts (pure logic + require) when Luau is available.
	if ClassDB.class_exists("LuauScript") or ClassDB.class_exists("LuauScriptLanguage"):
		autowork.add_directory("res://tests/luau", "test_", ".luau")

	# Suites call HubSettings.save_settings(); keep the developer's real Hub settings intact.
	var settings_path := "user://hub_settings.cfg"
	var had_settings := FileAccess.file_exists(settings_path)
	var settings_backup := FileAccess.get_file_as_bytes(settings_path) if had_settings else PackedByteArray()
	var locale_path := "user://hub_locale.cfg"
	var had_locale := FileAccess.file_exists(locale_path)
	var locale_backup := FileAccess.get_file_as_bytes(locale_path) if had_locale else PackedByteArray()

	autowork.run_tests()
	# Newer engines pause between scripts, so run_tests() can return before the suites are done.
	if not autowork.is_finished():
		await autowork.tests_finished

	if had_settings:
		var f := FileAccess.open(settings_path, FileAccess.WRITE)
		if f:
			f.store_buffer(settings_backup)
			f.close()
	elif FileAccess.file_exists(settings_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))
	if had_locale:
		var locale_file := FileAccess.open(locale_path, FileAccess.WRITE)
		if locale_file:
			locale_file.store_buffer(locale_backup)
			locale_file.close()
	elif FileAccess.file_exists(locale_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(locale_path))
	var fails: int = autowork.get_fail_count()
	print("Autowork done: pass=%d fail=%d pending=%d" % [
		autowork.get_pass_count(), fails, autowork.get_pending_count()
	])
	quit(fails)