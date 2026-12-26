extends AutoworkTest

const HubAnalyticsScript := preload("res://scripts/gdscript/hub_analytics.gd")


func _write_settings(body: String) -> void:
	var f := FileAccess.open(HubSettings.CONFIG_PATH, FileAccess.WRITE)
	f.store_string("[privacy]\n\n" + body)
	f.close()


func test_024_only_the_hub_sends_after_a_yes() -> void:
	var before := [HubSettings.data_collection_decided, HubSettings.data_collection_enabled]
	HubSettings.set_data_collection_enabled(true)
	assert_true(HubSettings.has_data_collection_consent(), "yes lets HubAnalytics send")
	assert_false(bool(ProjectSettings.get_setting("application/analytics/enabled")), "the engine must not send the same start again")
	HubSettings.set_data_collection_enabled(false)
	assert_false(HubSettings.has_data_collection_consent(), "no stops HubAnalytics")
	assert_false(bool(ProjectSettings.get_setting("application/analytics/enabled")), "the engine stays off")
	assert_false(bool(ProjectSettings.get_setting("application/crash_reporter/enabled")), "no turns crash reports off")
	assert_true(bool(ProjectSettings.get_setting("application/analytics/require_user_consent")), "the module also needs consent")
	HubSettings.data_collection_decided = before[0]
	HubSettings.data_collection_enabled = before[1]
	HubSettings.save_settings()


func test_024_only_a_personal_yes_counts() -> void:
	HubSettings.save_settings()
	var saved := FileAccess.get_file_as_string(HubSettings.CONFIG_PATH)
	var yes := "data_collection_decided=true\ndata_collection_enabled=true\n"
	_write_settings(yes)
	HubSettings.load_settings()
	assert_eq(HubSettings.has_data_collection_consent(), OS.get_name() != "Windows", "a yes from an old silent Windows install is asked again")
	_write_settings(yes + "data_collection_answer=2\n")
	HubSettings.load_settings()
	assert_true(HubSettings.has_data_collection_consent(), "a yes the person gave is kept")
	_write_settings("data_collection_decided=true\ndata_collection_enabled=false\n")
	HubSettings.load_settings()
	assert_true(HubSettings.data_collection_decided, "an old no is kept")
	assert_false(HubSettings.has_data_collection_consent(), "an old no stays a no")
	assert_false(HubSettings.is_personal_answer(0, "Windows"), "old Windows answer")
	assert_true(HubSettings.is_personal_answer(0, "Linux"), "the Linux package never wrote an answer")
	assert_true(HubSettings.is_personal_answer(2, "Windows"), "new Windows answer")
	var f := FileAccess.open(HubSettings.CONFIG_PATH, FileAccess.WRITE)
	f.store_string(saved)
	f.close()
	HubSettings.load_settings()


func test_024_editor_runs_record_nothing() -> void:
	var before := [HubSettings.data_collection_decided, HubSettings.data_collection_enabled]
	HubSettings.data_collection_decided = true
	HubSettings.data_collection_enabled = true
	assert_false(HubAnalytics.can_record(), "an editor run is not a player")
	HubSettings.data_collection_decided = before[0]
	HubSettings.data_collection_enabled = before[1]


func test_024_event_shape() -> void:
	var id := HubAnalyticsScript.random_id()
	assert_eq(id.length(), 32, "ids are 32 hex characters")
	var event := HubAnalyticsScript.make_event("session_end", id, {"seconds": 12})
	assert_eq(event["seconds"], 12, "session_end carries whole seconds at the top level")
	assert_ne(event["event_id"], id, "the delivery id is its own")
	assert_false(event.has("device_uid"), "no device id")
	var batch := HubAnalyticsScript.make_batch([event])
	assert_true(batch["partial"], "one refused event does not lose the others")
	assert_false(batch.has("editor_test"), "real events are not marked as tests")


func test_024_pending_events_survive_and_age_out() -> void:
	var before := HubAnalyticsScript.load_pending()
	HubAnalyticsScript.save_pending([])
	var fresh := HubAnalyticsScript.make_event("session_end", HubAnalyticsScript.random_id(), {"seconds": 3})
	var old := fresh.duplicate()
	old["client_time"] = int(Time.get_unix_time_from_system()) - 8 * 24 * 3600
	HubAnalyticsScript.save_pending([old, fresh])
	var loaded := HubAnalyticsScript.load_pending()
	assert_eq(loaded.size(), 1, "an event the service would refuse is dropped")
	assert_eq(typeof(loaded[0]["seconds"]), TYPE_INT, "whole numbers stay whole")
	HubAnalytics._on_choice_changed()
	if not HubSettings.has_data_collection_consent():
		assert_eq(HubAnalyticsScript.load_pending().size(), 0, "without consent nothing is kept")
	HubAnalyticsScript.save_pending(before)


func test_024_retry_only_when_it_can_help() -> void:
	for code: int in [0, 408, 429, 500, 503]:
		assert_false(HubAnalyticsScript.is_settled({"code": code, "body": {}}), "%d is sent again" % code)
	for code: int in [202, 400, 403]:
		assert_true(HubAnalyticsScript.is_settled({"code": code, "body": {}}), "%d is final" % code)


func test_024_answers_in_words() -> void:
	var ok := {"ok": true, "count": 1, "unregistered": false, "rejected": []}
	assert_eq(HubAnalyticsScript.answer_text({"code": 202, "body": ok}), "Blazium Games received the test event.")
	ok["unregistered"] = true
	assert_true(HubAnalyticsScript.answer_text({"code": 202, "body": ok}).contains("does not know this Hub build"))
	assert_true(HubAnalyticsScript.answer_text({"code": 202, "body": {"count": 0, "rejected": [{"message": "unknown event"}]}}).contains("unknown event"))
	assert_true(HubAnalyticsScript.answer_text({"code": 403, "body": {"error": {"message": "Unknown build id for this app"}}}).contains("HTTP 403). Unknown build id"))
	assert_true(HubAnalyticsScript.answer_text({"code": 0, "body": {}}).contains("No answer"))


func test_024_addons_list_has_no_missing_helpers() -> void:
	assert_false(FileAccess.get_file_as_string("res://scripts/gdscript/addons_view.gd").contains("blazium_analytics_helpers"), "the add-on does not exist yet")


func test_024_crash_reports_need_their_own_answer() -> void:
	var before := [HubSettings.data_collection_decided, HubSettings.data_collection_enabled, HubSettings.crash_reports_allowed]
	HubSettings.crash_reports_allowed = false
	HubSettings.set_data_collection_enabled(true)
	assert_false(bool(ProjectSettings.get_setting("application/crash_reporter/enabled")), "usage statistics alone never allow crash reports")
	HubSettings.set_crash_reports_allowed(true)
	assert_true(bool(ProjectSettings.get_setting("application/crash_reporter/enabled")))
	HubSettings.crash_reports_allowed = false
	HubSettings.load_settings()
	assert_true(HubSettings.crash_reports_allowed, "the answer is saved")
	HubSettings.data_collection_decided = before[0]
	HubSettings.data_collection_enabled = before[1]
	HubSettings.crash_reports_allowed = before[2]
	HubSettings.save_settings()
