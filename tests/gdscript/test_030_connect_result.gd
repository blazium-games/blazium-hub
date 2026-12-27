extends AutoworkTest

const Wizard = preload("res://scripts/gdscript/connect_games_wizard.gd")


func _project(with_plugin: bool) -> String:
	var directory := OS.get_user_data_dir().path_join("connect-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory.path_join("addons/blazium_games") if with_plugin else directory)
	var file := directory.path_join("project.godot")
	var cfg := ConfigFile.new()
	cfg.set_value("application", "config/name", "Moss Garden")
	cfg.save(file)
	if with_plugin:
		FileAccess.open(directory.path_join("addons/blazium_games/plugin.cfg"), FileAccess.WRITE).store_string("[plugin]\n")
	return file


func _enabled(file: String) -> Array:
	var cfg := ConfigFile.new()
	cfg.load(file)
	return Array(cfg.get_value("editor_plugins", "enabled", PackedStringArray()))


func test_030_plugin_is_only_turned_on_when_its_files_are_there() -> void:
	var file := _project(false)
	assert_true(Wizard._turn_on_plugin(file, true).contains("could not be unpacked"), "files are missing")
	assert_eq(_enabled(file), [], "missing plugin stays off")
	file = _project(true)
	assert_true(Wizard._turn_on_plugin(file, false).contains("could not be unpacked"), "unpacking failed")
	assert_eq(_enabled(file), [], "half unpacked plugin stays off")
	assert_eq(Wizard._turn_on_plugin(file, true), "", "installed")
	assert_eq(_enabled(file), ["res://addons/blazium_games/plugin.cfg"], "plugin is on")


func test_030_window_says_what_is_connected_and_what_comes_next() -> void:
	var wizard = Wizard.new()
	add_child(wizard)
	# The suites run before the tree starts, so nothing calls this yet.
	if wizard._form == null:
		wizard._ready()
	wizard._project_path = _project(false).get_base_dir()
	wizard._connected_name = "Moss Garden Online"
	wizard._connected_uid = "11111111-1111-4111-8111-111111111111"

	wizard._show_result("It could not be downloaded.")
	assert_true(wizard._result.text.contains("“Moss Garden” is connected to “Moss Garden Online”"), "names both")
	assert_true(wizard._result.text.contains("plugin was not installed. It could not be downloaded."), "names the failure")
	assert_false(wizard._result.text.contains("Next:"), "no next step after a failure")
	assert_eq(wizard.ok_button_text, "Try Again", "can try again")
	assert_true(wizard.get_cancel_button().visible, "can close")

	wizard._show_result("")
	assert_true(wizard._result.visible and not wizard._form.visible, "result replaces the form")
	assert_true(wizard._result.text.contains("Next: open the project in the editor."), "says what to do next")
	assert_eq(wizard.ok_button_text, "Done", "one way out")

	wizard._show_form()
	assert_true(wizard._form.visible and not wizard._result.visible, "next project starts with the form")
	assert_eq(wizard.ok_button_text, "Connect Project", "button is back")
	assert_eq(wizard._connected_uid, "", "nothing left of the last project")
	wizard.queue_free()
