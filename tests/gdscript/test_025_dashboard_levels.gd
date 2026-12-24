extends AutoworkTest
## Level report summary helpers on the Hub Developer Dashboard.

const DashboardView := preload("res://scripts/gdscript/dashboard_view.gd")


func test_025_level_report_web_url() -> void:
	assert_eq(DashboardView.level_report_web_url(""), "", "empty uid yields empty url")
	assert_eq(
		DashboardView.level_report_web_url("starfall-drift"),
		"https://blazium.games/edit/starfall-drift/analytics/levels",
		"links straight to the Levels analytics page"
	)


func test_025_level_formatting_and_low_sample() -> void:
	assert_eq(DashboardView.level_display_name({"level": "cinder_spire", "name": "Cinder Spire"}), "Cinder Spire")
	assert_eq(DashboardView.level_display_name({"level": "bonus_rift"}), "bonus_rift")
	assert_eq(
		DashboardView.format_level_win_share({
			"win_share": {"numerator": 21, "denominator": 95, "percent": 22.1, "low_sample": false},
		}),
		"22.1% (21/95)",
		"shows percentage and player counts once at least 20 players started"
	)
	assert_eq(
		DashboardView.format_level_win_share({
			"win_share": {"numerator": 9, "denominator": 12, "percent": null, "low_sample": true},
		}),
		"9/12 (<20 players)",
		"suppresses percentage below 20 players while keeping player counts"
	)
	assert_eq(DashboardView.format_level_attempts({"avg_attempts_to_win": 4.91}), "4.91")
	assert_eq(DashboardView.format_level_attempts({"avg_attempts_to_win": null}), "—")


func test_025_level_highlight_summary() -> void:
	var empty_msg := DashboardView.level_highlight_summary({"has_events": false, "levels": [], "highlights": []})
	assert_true(empty_msg.contains("level_start"), "empty state names level_start")
	assert_true(empty_msg.contains("level_complete"), "empty state names level_complete")
	assert_true(empty_msg.contains("level_fail"), "empty state names level_fail")

	var hard_msg := DashboardView.level_highlight_summary({
		"has_events": true,
		"highlights": [{
			"level": "cinder_spire",
			"name": "Cinder Spire",
			"players_started": 95,
			"players_stopped": 74,
			"win_share": {"numerator": 21, "denominator": 95, "percent": 22.1, "low_sample": false},
		}],
	})
	assert_true(hard_msg.contains("Cinder Spire"), "names the hardest level")
	assert_true(hard_msg.contains("74 stopped of 95 started"), "shows exact player counts behind the drop-off")
	assert_true(hard_msg.contains("22.1% (21/95)"), "includes win share")
