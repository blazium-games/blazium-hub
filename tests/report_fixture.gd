extends SceneTree


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	var fixture = load("res://tests/report_window.gd")
	var passed := true
	var bug = fixture.new()
	bug.setup("bug", "game", "Fixture", {"uid": "ticket", "message": "Unable to jump"})
	root.add_child(bug)
	bug._load_log()
	passed = passed and bug.requests == ["/private/games/game/bugs/ticket/log", "/private/games/game/bugs/ticket/log?offset=4"]
	passed = passed and bug._log_text.text == "a\ntwo"
	passed = passed and bug._description.text == "Unable to jump"
	passed = passed and bug.website_url() == "https://blazium.games/edit/game/bugs/ticket"
	bug.detail = {"ok": true, "data": {"bug": {"uid": "ticket", "message": "Updated"}}}
	await bug._refresh()
	passed = passed and bug.requests.has("/private/games/game/bugs/ticket") and bug._description.text == "Updated"
	bug.detail = {"ok": true, "data": {"bug": {"uid": "wrong", "message": "Wrong ticket"}}}
	await bug._refresh()
	passed = passed and bug._description.text == "Updated" and "previous" in bug._status_label.text
	bug.free()
	var crash = fixture.new()
	crash.setup("crash", "game", "Fixture", {"id": "report"})
	root.add_child(crash)
	passed = passed and crash._stack_text.text == "#0 draw res://game.gd:9\n#1 update"
	passed = passed and crash._stack_tree.get_root().get_child_count() == 2
	passed = passed and crash.website_url() == "https://blazium.games/edit/game/crashes?view=reports&code=report"
	crash.fail_stack = true
	crash.detail = {"ok": true, "data": {"id": "report", "group_id": "a+b"}}
	await crash._refresh()
	passed = passed and crash.website_url() == "https://blazium.games/edit/game/crashes/a%2Bb?report=report"
	passed = passed and crash._stack_text.text.is_empty() and "offline" in crash._stack_text.placeholder_text
	passed = passed and crash._stack_tree.get_root() == null and crash._stack_data.is_empty()
	crash.detail = {"ok": false}
	await crash._refresh()
	passed = passed and "previous" in crash._status_label.text and crash.record.group_id == "a+b"
	crash.free()
	print("Dashboard fixture passed: ", passed)
	quit(0 if passed else 1)
