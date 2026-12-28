extends AutoworkTest


func _products_hub_and_cli() -> Array:
	return [
		{"product": "hub", "update_available": true, "current_version": "0.1.0", "latest_version": "0.1.2", "error": ""},
		{"product": "cli", "update_available": true, "current_version": "0.0.40", "latest_version": "0.0.41", "error": ""},
		{"product": "crash_reporter", "update_available": true, "current_version": "0.1.0", "latest_version": "0.1.1", "error": ""},
		{"product": "toolchain", "update_available": true, "current_version": "0.1.0", "latest_version": "0.1.2", "error": ""},
		{"product": "editor", "update_available": false, "error": ""},
		{"product": "templates", "update_available": false, "error": ""},
	]


func _queue_names(queue: Array) -> PackedStringArray:
	var names := PackedStringArray()
	for item in queue:
		names.append(str(item.get("product", "")))
	return names


func test_011_portable_hub_updates_as_one_file() -> void:
	var products := _products_hub_and_cli()
	var queue := HubUpdates.build_update_queue(products, {}, [], true)
	assert_true(_queue_names(queue).has("hub"), "portable Hub offers the new image")
	products[0]["update_available"] = false
	queue = HubUpdates.build_update_queue(products, {}, [], true)
	var names := _queue_names(queue)
	assert_true(not names.has("cli") and not names.has("crash_reporter"), "portable tools stay bundled")


func test_011_hub_and_cli_queues_hub_only() -> void:
	assert_true(HubUpdates != null, "HubUpdates autoload")
	var queue: Array = HubUpdates.build_update_queue(_products_hub_and_cli(), {})
	var names := _queue_names(queue)
	assert_eq(names.size(), 2, "hub plus unbundled toolchain")
	assert_eq(names[0], "hub", "hub first")
	assert_eq(names[1], "toolchain", "toolchain not suppressed by hub")
	assert_true(HubUpdates.hub_update_outstanding(_products_hub_and_cli()), "hub outstanding")
	assert_true(names.find("cli") < 0, "cli suppressed")
	assert_true(names.find("crash_reporter") < 0, "crash_reporter suppressed")


func test_011_cli_only_when_hub_current() -> void:
	var products: Array = [
		{"product": "hub", "update_available": false, "error": ""},
		{"product": "cli", "update_available": true, "current_version": "0.0.40", "latest_version": "0.0.41", "error": ""},
	]
	var queue: Array = HubUpdates.build_update_queue(products, {})
	var names := _queue_names(queue)
	assert_eq(names.size(), 1, "cli queued")
	assert_eq(names[0], "cli", "cli alone")
	assert_false(HubUpdates.hub_update_outstanding(products), "hub not outstanding")


func test_011_dismissed_hub_still_suppresses_cli() -> void:
	var products := _products_hub_and_cli()
	var dismissed := {"hub": true}
	var queue: Array = HubUpdates.build_update_queue(products, dismissed)
	var names := _queue_names(queue)
	assert_eq(names.size(), 1, "toolchain remains when hub is dismissed")
	assert_eq(names[0], "toolchain", "toolchain not bundled with hub")
	assert_true(names.find("cli") < 0, "cli still suppressed")
	assert_true(names.find("crash_reporter") < 0, "crash_reporter still suppressed")
	assert_true(HubUpdates.hub_update_outstanding(products), "hub still outstanding in catalog")


func test_011_crash_reporter_only_when_hub_current() -> void:
	var products: Array = [
		{"product": "hub", "update_available": false, "error": ""},
		{"product": "crash_reporter", "update_available": true, "current_version": "0.1.0", "latest_version": "0.1.1", "error": ""},
	]
	var names := _queue_names(HubUpdates.build_update_queue(products, {}))
	assert_eq(names.size(), 1, "crash_reporter queued")
	assert_eq(names[0], "crash_reporter", "crash_reporter alone")


func test_011_crash_reporter_prompt_is_not_editor_copy() -> void:
	var body := HubUpdates.prompt_body("crash_reporter", "0.1.1", "0.1.0")
	assert_true(body.contains("Blazium Crash Reporter"), "label")
	assert_true(body.contains("0.1.1"), "latest")
	assert_true(body.contains("0.1.0"), "current")
	assert_true(not body.contains("default editor"), "not editor wording")
	assert_eq(HubUpdates.prompt_title("crash_reporter"), "Blazium Crash Reporter Update Available")
	assert_eq(HubUpdates.prompt_title("hub"), "Blazium Hub Update Available")
	var unknown := HubUpdates.prompt_body("crash_reporter", "0.1.2", "")
	assert_true(unknown.contains("(unknown)"), "empty current stays unknown")


func test_011_editor_still_queued_with_hub() -> void:
	var products: Array = [
		{"product": "hub", "update_available": true, "latest_version": "0.2.0", "error": ""},
		{"product": "cli", "update_available": true, "latest_version": "0.0.41", "error": ""},
		{"product": "crash_reporter", "update_available": true, "latest_version": "0.1.1", "error": ""},
		{"product": "toolchain", "update_available": true, "current_version": "0.1.0", "latest_version": "0.1.2", "error": ""},
		{"product": "editor", "update_available": true, "latest_version": "0.6.725", "error": ""},
	]
	var names := _queue_names(HubUpdates.build_update_queue(products, {}))
	assert_eq(names.size(), 3, "hub + toolchain + editor")
	assert_eq(names[0], "hub")
	assert_eq(names[1], "toolchain")
	assert_eq(names[2], "editor")
	assert_true(names.find("cli") < 0, "cli suppressed")
	assert_true(names.find("crash_reporter") < 0, "crash_reporter suppressed")


func test_011_toolchain_queued_when_hub_outstanding() -> void:
	var products: Array = [
		{"product": "hub", "update_available": true, "latest_version": "0.2.0", "error": ""},
		{"product": "toolchain", "update_available": true, "current_version": "0.1.0", "latest_version": "0.1.2", "error": ""},
	]
	var names := _queue_names(HubUpdates.build_update_queue(products, {}))
	assert_eq(names.size(), 2, "hub and toolchain")
	assert_eq(names[0], "hub")
	assert_eq(names[1], "toolchain")


func test_011_toolchain_prompt_is_not_editor_copy() -> void:
	var body := HubUpdates.prompt_body("toolchain", "0.1.2", "0.1.0")
	assert_true(body.contains("Blazium Toolchain"), "label")
	assert_true(body.contains("0.1.2"), "latest")
	assert_true(not body.contains("default editor"), "not editor wording")


func _products_editor_and_templates(editor_latest: String, templates_latest: String) -> Array:
	return [
		{"product": "hub", "update_available": false, "error": ""},
		{"product": "editor", "update_available": true, "current_version": "0.6.700", "latest_version": editor_latest, "error": ""},
		{"product": "templates", "update_available": true, "current_version": "0.6.700", "latest_version": templates_latest, "error": ""},
	]


func test_011_editor_prompt_is_install_not_update() -> void:
	var body := HubUpdates.prompt_body("editor", "0.6.830", "0.6.700")
	assert_true(body.contains("Blazium editor"), "label")
	assert_true(body.contains("0.6.830"), "latest")
	assert_true(body.contains("0.6.700"), "current")
	assert_true(body.contains("install"), "asks to install")
	assert_true(not body.contains("update"), "does not say update")
	assert_eq(HubUpdates.prompt_title("editor"), "Install Blazium editor")
	assert_eq(HubUpdates.prompt_ok_button("editor"), "Install")
	assert_eq(HubUpdates.prompt_ok_button("hub"), "Update")
	var empty_cur := HubUpdates.prompt_body("editor", "0.6.830", "")
	assert_true(empty_cur.contains("0.6.830") and not empty_cur.contains("Current version"), "no editor yet, so no current version")
	var tpl := HubUpdates.prompt_body("templates", "0.6.830", "0.6.700")
	assert_true(tpl.contains("Install export templates"), "templates install wording")
	assert_true(not tpl.contains("default editor"), "templates not editor-update copy")


func test_011_declined_editor_version_skips_editor_and_templates() -> void:
	var products := _products_editor_and_templates("0.6.830", "0.6.830")
	var names := _queue_names(HubUpdates.build_update_queue(products, {}, ["0.6.830"]))
	assert_eq(names.size(), 0, "declined editor version skips editor and templates")


func test_011_newer_editor_version_still_queued() -> void:
	var products := _products_editor_and_templates("0.6.900", "0.6.900")
	var names := _queue_names(HubUpdates.build_update_queue(products, {}, ["0.6.830"]))
	assert_eq(names.size(), 2, "newer engine still queued")
	assert_eq(names[0], "editor")
	assert_eq(names[1], "templates")


func test_011_session_dismiss_editor_drops_templates() -> void:
	var products := _products_editor_and_templates("0.6.830", "0.6.830")
	var names := _queue_names(HubUpdates.build_update_queue(products, {"editor": true}, []))
	assert_eq(names.size(), 0, "session editor dismiss skips templates")
	assert_true(names.find("templates") < 0, "templates not queued")


class CountingUpdates extends "res://scripts/gdscript/hub_updates.gd":
	var checks := 0

	func check_and_prompt(_clear_session_dismissals: bool = false) -> void:
		checks += 1


func test_011_first_start_asks_the_data_question_before_updates() -> void:
	var updates := CountingUpdates.new()
	var question: ConfirmationDialog = load("res://scenes/views/data_collection_prompt.tscn").instantiate()
	question.visible = true
	updates.check_after_question(question)
	assert_eq(updates.checks, 0, "no update window while the question is open")
	assert_true(question.is_connected("consent_given", updates._on_question_answered), "both answers start the check")
	question.free()
	updates.free()


func test_011_updates_are_checked_at_once_when_nothing_is_asked() -> void:
	var updates := CountingUpdates.new()
	updates.check_after_question(null)
	assert_eq(updates.checks, 1)
	updates.free()


func test_011_cli_without_start_right_is_repaired() -> void:
	if OS.get_name() == "Windows":
		assert_eq(HubCli.cli_without_start_right(), "", "Windows has no such right")
		return
	var before: String = HubCli.cli_path
	var path := ProjectSettings.globalize_path("user://repair_test/blazium-cli")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("#!/bin/sh\n")
	file.close()
	HubCli.cli_path = path
	FileAccess.set_unix_permissions(path, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
	assert_eq(HubCli.cli_without_start_right(), path, "found")
	assert_true(HubUpdates.repair_body(path).contains("sudo chmod 755 " + path), "command for the terminal")
	assert_true(await HubCli.repair_start_right_async(path), "repaired")
	assert_eq(HubCli.cli_without_start_right(), "", "starts again")
	HubCli.cli_path = before
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path.get_base_dir())


func _products_fresh_computer() -> Array:
	return [
		{"product": "hub", "update_available": false, "current_version": "0.1.46", "latest_version": "0.1.46", "error": ""},
		{"product": "cli", "update_available": false, "current_version": "0.1.49", "latest_version": "0.1.49", "error": ""},
		{"product": "crash_reporter", "update_available": false, "current_version": "0.1.16", "latest_version": "0.1.16", "error": ""},
		{"product": "toolchain", "update_available": true, "latest_version": "0.1.26", "error": ""},
		{"product": "editor", "update_available": true, "latest_version": "0.9.141", "error": ""},
		{"product": "templates", "update_available": true, "latest_version": "0.9.141", "error": ""},
	]


func test_011_fresh_computer_asks_one_question() -> void:
	var had := OS.get_environment("BLAZIUM")
	var root := OS.get_cache_dir().path_join("hub-fresh-%d" % OS.get_process_id())
	OS.set_environment("BLAZIUM", root)
	var names := _queue_names(HubUpdates.build_update_queue(_products_fresh_computer(), {}))
	assert_eq(names, PackedStringArray(["editor"]), "only the editor is offered")
	# A toolchain of unknown version is installed all the same.
	var path: String = HubUpdates.toolchain_path()
	assert_true(path.begins_with(root), "looks in the install folder")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("x")
	f.close()
	names = _queue_names(HubUpdates.build_update_queue(_products_fresh_computer(), {}))
	assert_eq(names, PackedStringArray(["toolchain", "editor"]), "an installed toolchain is offered")
	DirAccess.remove_absolute(path)
	if path.get_base_dir() != root:
		DirAccess.remove_absolute(path.get_base_dir())
	DirAccess.remove_absolute(root)
	if had.is_empty():
		OS.unset_environment("BLAZIUM")
	else:
		OS.set_environment("BLAZIUM", had)
