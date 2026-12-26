extends AutoworkTest
## Results of custom events on the Developer Dashboard.

const DashboardView := preload("res://scripts/gdscript/dashboard_view.gd")

# The shape of GET /private/games/{game}/analytics/events/{event}. JSON numbers arrive as floats.
const EVENT := {
	"complete": true,
	"name": "match_end",
	"fields": [{"name": "score", "type": "int"}, {"name": "map", "type": "string"}],
	"count": 5.0,
	"unique_devices": 3.0,
	"daily": [{"day": "2026-12-23", "count": 2.0}, {"day": "2026-12-24", "count": 0.0}, {"day": "2026-12-25", "count": 3.0}],
	"builds": [{"build_id": "b2", "count": 4.0, "unique_devices": 2.0}, {"build_id": "", "count": 1.0, "unique_devices": 1.0}],
	"failures": {"stored": 1.0, "refused": 2.0},
	"results": [{
		"field": "score",
		"builds": [{"build_id": "b2", "count": 4.0, "avg": 12.5, "min": 1.0, "max": 30.0, "p50": 10.0, "p95": 29.0}],
		"daily": [{"day": "2026-12-25", "count": 3.0, "avg": 14.0, "min": 2.0, "max": 30.0, "p50": 10.0, "p95": null}],
	}],
}


func test_026_event_list_shows_counts_and_field_names() -> void:
	var rows := DashboardView.event_rows_from({"complete": true, "events": [EVENT]})
	assert_eq(rows, [{"name": "match_end", "count": "5", "devices": "3", "did_not_fit": "3", "fields": "score, map"}])


func test_026_numbers_that_are_not_known_are_not_shown_as_zero() -> void:
	var event := EVENT.duplicate(true)
	event["complete"] = false
	event["count"] = 0
	var rows := DashboardView.event_rows_from({"complete": false, "events": [event]})
	assert_eq(rows[0]["count"], "—")
	assert_eq(rows[0]["devices"], "—")
	assert_eq(DashboardView.event_result_rows(event, "builds"), [])
	assert_eq(DashboardView.event_result_rows(null, "daily"), [])
	assert_eq(DashboardView.event_rows_from(null), [])


func test_026_results_by_build() -> void:
	var rows := DashboardView.event_result_rows(EVENT, "builds")
	assert_eq(rows.size(), 3)
	assert_eq(rows[0]["group"], "b2")
	assert_eq(rows[0]["count"], "4")
	assert_eq(rows[0]["devices"], "2")
	assert_eq(rows[1]["value"], "score")
	assert_eq(rows[1]["avg"], "12.5")
	assert_eq(rows[1]["p95"], "29")
	assert_eq(rows[2]["group"], "No build given")


func test_026_results_by_day_start_with_the_newest() -> void:
	var rows := DashboardView.event_result_rows(EVENT, "daily")
	assert_eq(rows.map(func(r): return r["group"]), ["2026-12-25", "", "2026-12-23"])
	assert_eq(rows[1]["p95"], "—")
