extends AutoworkTest
## "Report a Bug": the request the service reads, and what the person sees.

const BugReportDialog := preload("res://scripts/gdscript/bug_report_dialog.gd")


class TestDialog extends "res://scripts/gdscript/bug_report_dialog.gd":
	var answer := {}
	var upload_works := true
	var payload := {}
	var uploaded_to := ""

	func _signed_in() -> bool:
		return true

	func _send_report(p: Dictionary) -> Dictionary:
		payload = p
		return answer

	func _upload_log(url: String, _text: String) -> bool:
		uploaded_to = url
		return upload_works


var _notes: Array = []


func _dialog(answer: Dictionary) -> TestDialog:
	_notes = []
	var d := TestDialog.new()
	d.answer = answer
	d.sent.connect(func(note): _notes.append(note))
	d._ready() # Built by hand: the scene tree is still starting while the suites run.
	d._title_edit.text = "Editors page is empty"
	d._desc_edit.text = "Open it twice."
	d.visible = true
	HubLog.append("test line")
	return d


func test_027_payload_has_the_names_the_service_reads() -> void:
	var p := BugReportDialog.build_payload(" Title ", "Steps", true, "0.1.46")
	assert_eq(p["game_id"], HubSession.HUB_ASSET_UID)
	assert_true(p["message"].begins_with("Title\n\nSteps\n\nHub: 0.1.46"), p["message"])
	assert_eq(p["os"], OS.get_name().to_lower())
	assert_false(p["arch"].is_empty())
	assert_true(p["include_log"])
	var long := BugReportDialog.build_payload("Title", "x".repeat(9000), false, "0.1.46")
	assert_eq(long["message"].length(), 4000)
	assert_true(long["message"].contains("Hub: 0.1.46"), "the version stays in a long report")


func test_027_log_has_no_home_folder() -> void:
	var text := "C:\\Users\\Ann\\game and C:/Users/Ann/game"
	assert_eq(BugReportDialog.log_tail(text, "C:\\Users\\Ann"), "~\\game and ~/game")
	assert_eq(BugReportDialog.log_tail("/home/ann/game", "/home/ann"), "~/game")
	assert_eq(BugReportDialog.log_tail("text", ""), "text")
	assert_eq(BugReportDialog.log_tail("a".repeat(70000), "").length(), 65536)


func test_027_window_stays_open_on_an_error() -> void:
	var d := _dialog({"ok": false, "error": "Game not found"})
	d.confirmed.emit()
	assert_true(d.visible, "still open")
	assert_true(d._status_label.text.contains("Game not found"), d._status_label.text)
	assert_eq(d._title_edit.text, "Editors page is empty", "the text is kept")
	assert_false(d.get_ok_button().disabled, "can be sent again")
	assert_eq(_notes, [])
	d.free()


func test_027_log_goes_to_the_address_in_the_answer() -> void:
	var d := _dialog({"ok": true, "data": {"uploads": {"log": {"url": "https://upload.example/one", "method": "PUT"}}}})
	d.confirmed.emit()
	assert_true(d.payload["include_log"])
	assert_eq(d.uploaded_to, "https://upload.example/one")
	assert_false(d.visible, "closed after success")
	assert_eq(_notes, ["Bug report sent. Thank you."])
	d.free()


func test_027_a_missing_log_is_said() -> void:
	var d := _dialog({"ok": true, "data": {"uploads": {}}})
	d.upload_works = false
	d.confirmed.emit()
	assert_eq(_notes, ["Bug report sent. The activity log could not be attached."])
	d.free()


func test_027_only_https_addresses_are_used() -> void:
	assert_eq(BugReportDialog.upload_url({"uploads": {"log": {"url": "http://x/y"}}}), "")
	assert_eq(BugReportDialog.upload_url(null), "")


func test_027_a_refusal_shows_the_sentence_only() -> void:
	assert_eq(HubSession.error_text({"error": {"code": 4004, "message": "Game not found"}}, 404), "Game not found")
	assert_eq(HubSession.error_text({"error": "Slow down"}, 429), "Slow down")
	assert_eq(HubSession.error_text({"message": "Down for maintenance"}, 503), "Down for maintenance")
	assert_eq(HubSession.error_text(null, 502), "HTTP 502")
	assert_eq(HubSession.error_text({"error": {}}, 500), "HTTP 500")
