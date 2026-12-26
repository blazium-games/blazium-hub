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
	bug.free()
	var crash = fixture.new()
	crash.setup("crash", "game", "Fixture", {"id": "report"})
	root.add_child(crash)
	passed = passed and crash._stack_text.text == "#0 draw res://game.gd:9\n#1 update"
	passed = passed and crash._stack_tree.get_root().get_child_count() == 2
	crash.free()
	print("Dashboard fixture passed: ", passed)
	quit(0 if passed else 1)
