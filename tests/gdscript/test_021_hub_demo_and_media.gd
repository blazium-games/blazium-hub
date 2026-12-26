extends AutoworkTest

const HubDemo := preload("res://scripts/gdscript/hub_demo.gd")
const NewsFeed := preload("res://scripts/gdscript/news_feed.gd")
const MediaCache := preload("res://scripts/gdscript/media_cache.gd")
const DashboardView := preload("res://scripts/gdscript/dashboard_view.gd")
const NewsView := preload("res://scripts/gdscript/news_view.gd")
const DetailWindow := preload("res://scripts/gdscript/dashboard_detail_window.gd")


func test_021_demo_flag_parsing() -> void:
	assert_true(HubDemo.cmdline_has_demo(PackedStringArray(["--demo"])))
	assert_true(HubDemo.cmdline_has_demo(PackedStringArray(["--demo-tour=C:/tmp/tour"])))
	assert_false(HubDemo.cmdline_has_demo(PackedStringArray(["--self-test"])))
	assert_eq(HubDemo.cmdline_tour_dir(PackedStringArray(["--demo", "--demo-tour=C:/tmp/tour"])), "C:/tmp/tour")
	assert_eq(HubDemo.cmdline_tour_dir(PackedStringArray(["--demo"])), "")


func test_021_demo_cli_and_api_data() -> void:
	var demo := HubDemo.new()
	var projects: Variant = demo.cli_response(PackedStringArray(["--json", "projects"]))
	assert_true(typeof(projects) == TYPE_DICTIONARY and (projects["projects"] as Array).size() >= 5)
	var eds: Variant = demo.cli_response(PackedStringArray(["--json", "editors"]))
	assert_true((eds["editors"] as Array).size() >= 3)
	# Commands with side effects only report success.
	var opened: Variant = demo.cli_response(PackedStringArray(["--json", "open", "C:/x"]))
	assert_true(bool(opened.get("demo", false)))
	var games: Dictionary = demo.api_response(HTTPClient.METHOD_GET, "/private/games")
	assert_true(bool(games["ok"]))
	assert_eq((games["data"] as Array).size(), 3)
	var uid := str(games["data"][0]["uid"])
	for tail in ["lint", "channels", "builds", "crashes", "bugs", "analytics", "analytics/economy", "achievements", "stats", "analytics/events", "analytics/events/match_end"]:
		var res: Dictionary = demo.api_response(HTTPClient.METHOD_GET, "/private/games/%s/%s" % [uid, tail])
		assert_true(bool(res["ok"]), tail)
	var econ: Dictionary = demo.api_response(HTTPClient.METHOD_GET, "/private/games/%s/analytics/economy" % uid)["data"]
	var econ_rows: Array = DashboardView.economy_rows_from(econ)
	assert_eq(econ_rows.size(), 3)
	assert_eq(str(econ_rows[0]["currency"]), "Gold Coins (gold)")
	assert_eq(str(econ_rows[0]["source_label"]), "Server-verified")
	assert_eq(str(econ_rows[0]["earned"]), "142800")
	assert_eq(DashboardView.economy_number(1200.0), "1200")
	assert_eq(DashboardView.economy_number(418.5), "418.5")
	assert_eq(DashboardView.economy_number(0), "0")
	assert_eq(str(econ_rows[2]["currency"]), "gld")
	assert_true(str(econ_rows[2]["hint"]).contains("gold"))
	assert_true(DashboardView.economy_alert_text(econ).contains("exploit"))
	assert_eq(DashboardView.economy_web_url(uid), "https://blazium.games/edit/%s/analytics/economy" % uid.uri_encode())
	var events: Dictionary = demo.api_response(HTTPClient.METHOD_GET, "/private/games/%s/analytics/events?days=30" % uid)["data"]
	assert_eq(DashboardView.event_rows_from(events).map(func(e): return e["name"]), ["match_end", "boss_defeated", "photo_taken"])
	var put: Dictionary = demo.api_response(HTTPClient.METHOD_PUT, "/private/games/%s/bugs/bug-1" % uid, {"status": "fixed"})
	assert_true(bool(put["data"].get("demo", false)))
	demo.free()


func test_021_news_games_links_and_dates() -> void:
	assert_eq(NewsFeed.slug_from_link("https://blazium.games/blog/a-release-is-a-channel"), "a-release-is-a-channel")
	assert_eq(NewsFeed.slug_from_link("https://evil.example/blog/x"), "")
	assert_eq(NewsFeed.article_base_url({"source": "games"}), "https://cdn.blazium.online")
	assert_eq(NewsFeed.article_base_url({"source": "engine"}), "https://cdn.blazium.app")
	assert_eq(NewsFeed.short_date("Tue, 13 Oct 2026 12:00:00 GMT"), "13 Oct 2026")
	assert_eq(NewsView.sort_key("Tue, 13 Oct 2026 12:00:00 GMT"), "2026-10-13 12:00:00")
	assert_true(NewsView.sort_key("Wed, 16 Dec 2026 12:00:00 GMT") > NewsView.sort_key("Tue, 13 Oct 2026 12:00:00 GMT"))
	var xml := """<?xml version="1.0"?><rss version="2.0"><channel><item>
<title>A release is a channel</title><link>https://blazium.games/blog/a-release-is-a-channel</link>
<guid>https://blazium.games/blog/a-release-is-a-channel</guid><pubDate>Wed, 16 Dec 2026 12:00:00 GMT</pubDate>
<description>Channels.</description>
<enclosure url="https://cdn.blazium.online/articles/a-release-is-a-channel/assets/cover.svg" type="image/svg+xml" />
</item></channel></rss>"""
	var items := NewsFeed.parse_rss(xml, "games")
	assert_eq(items.size(), 1)
	assert_eq(str(items[0]["cover"]), "https://cdn.blazium.online/articles/a-release-is-a-channel/assets/cover.svg")


func test_021_media_cache_decode() -> void:
	var img := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.2, 0.8))
	var png := img.save_png_to_buffer()
	assert_eq(MediaCache.sniff_format(png), "png")
	assert_eq(MediaCache.sniff_format("<svg xmlns='http://www.w3.org/2000/svg'></svg>".to_utf8_buffer()), "svg")
	assert_eq(MediaCache.sniff_format(PackedByteArray([0xFF, 0xD8, 0xFF, 0xE0])), "jpg")
	assert_eq(MediaCache.sniff_format("not an image".to_utf8_buffer()), "")
	var small := MediaCache.decode(png, 16)
	assert_not_null(small)
	assert_eq(small.get_width(), 16)
	assert_eq(small.get_height(), 8)
	assert_null(MediaCache.decode("junk".to_utf8_buffer(), 16))
	assert_eq(MediaCache.cache_path("user://x", "https://cdn.blazium.app/a.png"), MediaCache.cache_path("user://x", " https://cdn.blazium.app/a.png "))


func test_021_dashboard_helpers() -> void:
	assert_eq(DashboardView.list_from([1, 2], "x").size(), 2)
	assert_eq(DashboardView.list_from({"builds": [1]}, "builds").size(), 1)
	assert_eq(DashboardView.list_from({"items": [1, 2, 3]}, "builds").size(), 3)
	assert_eq(DashboardView.list_from("nope", "builds").size(), 0)
	assert_eq(DashboardView.human_size(48 * 1024 * 1024), "48.0 MB")
	assert_eq(DashboardView.human_size(0), "")
	assert_eq(DashboardView.pretty_key("daily_active_users"), "Daily active players")
	assert_eq(DashboardView.pretty_key("some_new_metric"), "Some New Metric")


func test_021_detail_window_helpers() -> void:
	assert_eq(DetailWindow.parse_frame("#2 Player::_on_died() res://player/player.gd:188"),
		["2", "Player::_on_died()", "res://player/player.gd:188"])
	assert_eq(DetailWindow.parse_frame("#4 Object::emit_signalp(StringName const&, int) core/object/object.cpp:1198"),
		["4", "Object::emit_signalp(StringName const&, int)", "core/object/object.cpp:1198"])
	assert_eq(DetailWindow.parse_frame("just a message"), ["", "just a message", ""])
	assert_eq(DetailWindow.record_id_of({"uid": "bug-1"}), "bug-1")
	assert_eq(DetailWindow.record_id_of({"id": 7}), "7")
	assert_eq(DetailWindow.window_key("bug", "g1", "bug-1"), "bug:g1:bug-1")
	assert_ne(DetailWindow.window_key("bug", "g1", "x"), DetailWindow.window_key("crash", "g1", "x"))
	assert_eq(DetailWindow.value_text(["windows", "linux"]), "windows, linux")
	assert_eq(DetailWindow.value_text(3.0), "3")
	var md := DetailWindow.markdown_for("bug", {"uid": "bug-17", "title": "Falls through floor", "status": "open",
		"description": "Dash on the bridge.", "platform": "windows"}, "Starfall Arena", "[13.05] out of bounds")
	assert_true(md.begins_with("## Falls through floor"))
	assert_true(md.contains("- Game: Starfall Arena"))
	assert_true(md.contains("- Ticket: bug-17"))
	assert_true(md.contains("- Platform: windows"))
	assert_true(md.contains("- Status: open"))
	assert_true(md.contains("Dash on the bridge."))
	assert_true(md.contains("[13.05] out of bounds"))


func test_021_dashboard_list_filters() -> void:
	var b := {"title": "Music cuts out", "reporter": "pixelmoth", "status": "open"}
	assert_true(DashboardView.matches_search(b, "", ["title"]))
	assert_true(DashboardView.matches_search(b, "MUSIC", ["title"]))
	assert_true(DashboardView.matches_search(b, "pixel", ["title", "reporter"]))
	assert_false(DashboardView.matches_search(b, "pixel", ["title"]))
	assert_true(DashboardView.bug_matches_filter(b, "open"))
	assert_true(DashboardView.bug_matches_filter(b, "all"))
	assert_false(DashboardView.bug_matches_filter(b, "fixed"))
	assert_true(DashboardView.bug_matches_filter({}, "open"), "a ticket without a status counts as open")


func test_021_demo_bug_status_changes_stick() -> void:
	var demo := HubDemo.new()
	var before: Array = demo.api_response(HTTPClient.METHOD_GET, "/private/games/g1/bugs")["data"]
	assert_eq(str(before[0]["status"]), "open")
	demo.api_response(HTTPClient.METHOD_PUT, "/private/games/g1/bugs/%s" % str(before[0]["uid"]), {"status": "fixed"})
	var after: Array = demo.api_response(HTTPClient.METHOD_GET, "/private/games/g1/bugs")["data"]
	assert_eq(str(after[0]["status"]), "fixed")
	var stack: Dictionary = demo.api_response(HTTPClient.METHOD_GET, "/private/games/g1/crashes/c-090/stack")["data"]
	assert_true((stack["frames"] as Array).size() >= 3)
	demo.free()


func test_021_project_row_path_and_versions() -> void:
	assert_eq(ProjectPanel.short_path("C:/Users/me/Projects/Neon Drift"), "****/Neon Drift")
	assert_eq(ProjectPanel.short_path("C:\\Users\\me\\neon_drift\\"), "****/neon_drift")
	assert_eq(ProjectPanel.short_path("/home/me/games/kart/"), "****/kart")
	var eds := [{"version": "0.6.927", "mono": false}, {"version": "0.6.927", "mono": false}, {"version": "0.9.36", "mono": true}]
	var c := ProjectPanel.version_choices(eds, "")
	assert_eq(c["labels"], ["Default editor", "Blazium 0.6.927", "Blazium 0.9.36 (.NET)"])
	assert_eq(int(c["index"]), 0)
	c = ProjectPanel.version_choices(eds, "0.9.36")
	assert_eq(int(c["index"]), 2)
	c = ProjectPanel.version_choices(eds, "0.5.1")
	assert_eq(int(c["index"]), 3)
	assert_eq(str((c["labels"] as Array)[3]), "Blazium 0.5.1 (not installed)")
	assert_eq(str((c["values"] as Array)[3]), "0.5.1")


func test_021_live_report_payloads() -> void:
	var bug := {"uid": "b1", "message": "Door stuck\nAfter loading", "status": "open"}
	assert_eq(DetailWindow.report_title("bug", bug), "Door stuck")
	assert_eq(DetailWindow.bug_message(bug), bug.message)
	assert_eq(DetailWindow.report_title("crash", {"id": "c1", "user_message": "On start"}), "On start")
	assert_eq(DetailWindow.report_title("bug", {"uid": "b2", "message": " "}), "b2")
	var md := DetailWindow.markdown_for("bug", bug, "Test", "")
	assert_true(md.begins_with("## Door stuck"))
	assert_eq(md.count("After loading"), 1)
	assert_eq(DetailWindow.log_chunk({"text": "one\ntwo", "next_offset": 7}), "one\ntwo")
	assert_eq(DetailWindow.log_chunk({"lines": ["one", "two"]}), "one\ntwo")
	assert_eq(DashboardView.channel_build({"build": {"version": "v2"}}).version, "v2")
	assert_eq(DashboardView.channel_build({"version": "v1"}).version, "v1")
	assert_eq(HubSession.response_body("#0 main", PackedStringArray(["Content-Type: text/plain; charset=utf-8"])), "#0 main")
	assert_eq(HubSession.response_body('{"data":42}', PackedStringArray(["content-type: application/json"])).data, 42.0)
