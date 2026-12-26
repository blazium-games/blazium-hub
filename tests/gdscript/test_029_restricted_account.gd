extends AutoworkTest
## A student account without a confirmation of age sends nothing, whatever was answered before.

const Session := preload("res://scripts/gdscript/hub_session.gd")

var _before: Array = []


func _agree() -> void:
	_before = [HubSettings.data_collection_decided, HubSettings.data_collection_enabled, HubSettings.crash_reports_allowed]
	HubSettings.set_telemetry_restricted(false)
	HubSettings.set_data_collection_enabled(true)
	HubSettings.set_crash_reports_allowed(true)


func _restore() -> void:
	HubSettings.data_collection_decided = _before[0]
	HubSettings.data_collection_enabled = _before[1]
	HubSettings.crash_reports_allowed = _before[2]
	HubSettings.telemetry_restricted = false
	HubSettings._apply_data_collection()
	HubSettings.save_settings()


func _answer(value: Variant) -> Dictionary:
	return {"ok": true, "status": 200, "data": {"telemetry_restricted": value}}


func test_029_the_answer_of_the_service_turns_everything_off() -> void:
	_agree()
	Session.apply_telemetry_answer(_answer(true))
	assert_false(HubSettings.has_data_collection_consent(), "no usage events")
	assert_false(HubSettings.has_crash_report_consent(), "no crash reports")
	assert_false(bool(ProjectSettings.get_setting("application/crash_reporter/enabled")))
	var launch := HubCli._with_editor_launch_args(PackedStringArray(["open", "/proj"]))
	assert_true(launch.has("--no-crash-reporter") and launch.has("--analytics=declined"), " ".join(launch))
	assert_true(HubSettings.data_collection_enabled and HubSettings.crash_reports_allowed, "the person's own answers stay")
	HubSettings.telemetry_restricted = false
	HubSettings.load_settings()
	assert_true(HubSettings.telemetry_restricted, "kept for the next start")
	Session.apply_telemetry_answer(_answer(false))
	assert_true(HubSettings.has_data_collection_consent() and HubSettings.has_crash_report_consent(), "back to the own answers")
	_restore()


func test_029_without_a_clear_answer_the_last_one_stays() -> void:
	_agree()
	Session.apply_telemetry_answer(_answer(true))
	for res: Dictionary in [{"ok": false, "status": 0}, {"ok": false, "status": 500, "data": {}}, {"ok": true, "data": {}}, {"ok": true, "data": []}, _answer(null)]:
		Session.apply_telemetry_answer(res)
		assert_true(HubSettings.telemetry_restricted, str(res))
	_restore()


func test_029_waiting_events_are_deleted() -> void:
	_agree()
	var analytics := preload("res://scripts/gdscript/hub_analytics.gd")
	var kept := analytics.load_pending()
	analytics.save_pending([analytics.make_event("session_end", analytics.random_id(), {"seconds": 3})])
	Session.apply_telemetry_answer(_answer(true))
	# In the test run HubAnalytics does not listen yet.
	HubAnalytics._on_choice_changed()
	assert_eq(analytics.load_pending().size(), 0)
	analytics.save_pending(kept)
	_restore()
