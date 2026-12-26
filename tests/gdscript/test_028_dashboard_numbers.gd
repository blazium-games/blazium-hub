extends AutoworkTest
## Dashboard > Analytics: the headline numbers of POST /private/analytics/query.

const Numbers := preload("res://scripts/gdscript/dashboard_numbers.gd")


func _value(v: Variant, extra := {}) -> Dictionary:
	var out := {"value": v, "players": 100, "enough_data": true, "complete": true}
	out.merge(extra, true)
	return out


func _row(name: String, source: String, unit: String, value: Dictionary, days := {}, game := {}, more := {}) -> Dictionary:
	var g := {"from": "2026-12-01T00:00:00Z", "to": "2026-12-04T00:00:00Z", "groups": [{"group": {}, "values": {name: value}, "points": [
		{"at": "2026-12-01T00:00:00Z", "values": {name: _value(0.0)}},
		{"at": "2026-12-02T00:00:00Z", "values": {name: _value(5.0)}},
		{"at": "2026-12-03T00:00:00Z", "values": {name: _value(0.0, {"complete": false})}}]}]}
	g.merge(game, true)
	var coverage := {"sources": [days.merged({"source": source})] if not days.is_empty() else []}
	coverage.merge(more)
	return Numbers.rows_from({"metrics": [{"name": name, "unit": unit, "source": source}], "games": [g]}, coverage)[0]


func test_028_question() -> void:
	var now := Time.get_unix_time_from_datetime_string("2026-12-25T18:30:00")
	var body := Numbers.query_body("uid", ["sessions"], now)
	assert_eq(body["from"], "2026-11-25")
	assert_eq(body["to"], "2026-12-25", "today is not over, so it does not count")
	assert_eq(body["games"], ["uid"])
	assert_eq(body["step"], "day")


func test_028_values_by_unit() -> void:
	assert_eq(Numbers.value_text(1234567.0, "players"), "1,234,567")
	assert_eq(Numbers.value_text(1254005.0, "cents"), "$12,540.05")
	assert_eq(Numbers.value_text(-250.0, "cents"), "-$2.50")
	assert_eq(Numbers.value_text(11100.0, "seconds"), "3h 5m")
	assert_eq(Numbers.value_text(147000000.0, "seconds"), "40,833h")
	assert_eq(Numbers.value_text(0.125, "ratio"), "12.5%")
	assert_eq(Numbers.value_text(0.0, "players"), "0")
	assert_eq(Numbers.value_text(null, "players"), "—")


func test_028_a_missing_number_is_never_zero() -> void:
	var ready := {"first_day": "2026-11-01", "last_complete_day": "2026-12-03"}
	var few := _row("retention_day_1", "daily_players", "ratio", _value(null, {"enough_data": false}), ready)
	assert_eq(few["text"], "—")
	assert_true(few["note"].contains("Too few new players"), few["note"])
	var waiting := _row("active_players", "daily_players", "players", _value(0.0), {"last_complete_day": null, "reason": "The daily player numbers are not worked out yet"})
	assert_eq(waiting["text"], "—")
	assert_eq(waiting["note"], "The daily player numbers are not worked out yet")
	var late := _row("active_players", "daily_players", "players", _value(0.0), {"first_day": "2026-10-01", "last_complete_day": "2026-11-20"})
	assert_eq(late["text"], "—")
	assert_true(late["note"].contains("2026-11-20"), late["note"])
	assert_eq(_row("active_players", "daily_players", "players", _value(0.0, {"complete": false}))["text"], "—", "no list of days")
	var setup := _row("sessions", "daily_players", "sessions", _value(0.0), {"first_day": null, "last_complete_day": "2026-12-03"}, {}, {"setup": "No events"})
	assert_true(setup["note"].contains("Turn on analytics"), setup["note"])
	assert_eq(_row("downloads", "downloads", "downloads", _value(0.0), {"first_day": null})["note"], "Nothing recorded yet")
	assert_eq(_row("sessions", "daily_players", "sessions", _value(null, {"hidden": "too_few_players"}), ready)["note"], "Fewer than 20 players are behind this number")
	var plan := _row("downloads", "downloads", "downloads", {}, {}, {"reason": "The plan shows days from 2026-12-10", "groups": []})
	assert_eq(plan["note"], "The plan shows days from 2026-12-10")
	assert_eq(plan["points"], [])


func test_028_a_real_zero_stays_zero() -> void:
	var row := _row("downloads", "downloads", "downloads", _value(0.0), {"first_day": "2026-10-01", "last_complete_day": "2026-12-03"})
	assert_eq(row["text"], "0")
	assert_eq(row["note"], "")


func test_028_unknown_days_are_a_gap() -> void:
	var row := _row("sessions", "daily_players", "sessions", _value(5.0, {"complete": false}), {"first_day": "2026-12-02", "last_complete_day": "2026-12-02"})
	assert_eq(row["points"].map(func(p): return p["value"]), [null, 5.0, null])
	assert_eq(row["note"], "Not complete yet")


func test_028_plan_limit_and_link() -> void:
	var text := Numbers.period_text({"games": [{"limited_by_plan": true, "first_allowed_day": "2026-12-10", "more_history_on": "Grow"}]})
	assert_true(text.contains("days from 2026-12-10") and text.contains("Grow shows more"), text)
	assert_false(Numbers.period_text({"games": [{"limited_by_plan": false}]}).contains("plan"))
	assert_eq(Numbers.web_url("my game/ä"), "https://blazium.games/edit/my%20game%2F%C3%A4/analytics")
	assert_eq(Numbers.web_url(" "), "")
	assert_eq(Numbers.rows_from(null, null), [])


func test_028_demo_answer_has_every_number() -> void:
	var now := Time.get_unix_time_from_system()
	for names in [Numbers.NUMBERS, Numbers.SALES]:
		var res: Dictionary = HubDemo.api_response(HTTPClient.METHOD_POST, "/private/analytics/query", Numbers.query_body("demo", names, now))
		var coverage: Dictionary = HubDemo.api_response(HTTPClient.METHOD_GET, "/private/games/demo/analytics/coverage")
		var rows := Numbers.rows_from(res["data"], coverage["data"])
		assert_eq(rows.map(func(r): return r["name"]), names)
		for r in rows:
			assert_eq(r["note"], "", r["name"])
			assert_eq(r["points"].size(), 30, r["name"])
			assert_true(r["points"].all(func(p): return p["value"] != null), r["name"])
