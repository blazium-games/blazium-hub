extends AutoworkTest

const NewsFeed := preload("res://scripts/gdscript/news_feed.gd")
const HubDownloads := preload("res://scripts/gdscript/hub_downloads.gd")
const HubSession := preload("res://scripts/gdscript/hub_session.gd")
const PublishView := preload("res://scripts/gdscript/publish_view.gd")
const HubSanitize := preload("res://scripts/gdscript/hub_sanitize.gd")


func test_020_downloads_parse_progress_line() -> void:
	var ev := HubDownloads.parse_progress_line('{"type":"progress","phase":"downloading","bytes_done":512,"bytes_total":1024,"bps":256.0}')
	assert_eq(str(ev.get("phase", "")), "downloading")
	assert_eq(int(ev.get("bytes_done", 0)), 512)
	assert_eq(int(ev.get("bytes_total", 0)), 1024)
	assert_true(HubDownloads.parse_progress_line("not json").is_empty())


func test_020_rollback_names_the_main_app() -> void:
	assert_eq(PublishView.rollback_path("g1", "stable"), "/private/games/g1/channels/stable/rollback?app=")


func test_020_session_ws_state_machine() -> void:
	var sess := HubSession.new()
	var opened: Array[String] = []
	sess.url_opener = func(url: String) -> void: opened.append(url)
	sess.handle_ws_message('{"action":"conn_id","conn_id":"c-1"}')
	sess.handle_ws_message('{"action":"login_url","login_url":"https://blazium.games/login?code=abc","user_code":"ABC-123","expires_in":300}')
	assert_eq(sess.login_state, 2)
	assert_eq(sess.login_code, "ABC-123")
	assert_eq(opened, ["https://blazium.games/login?code=abc"] as Array[String], "the sign-in page opens once")
	assert_false(sess.is_authenticated())
	sess.handle_ws_message('{"action":"login_pending","gate":"email_verify"}')
	assert_eq(sess.login_state, 3)
	assert_true(sess.login_notice.contains("email verify"))
	sess.handle_ws_message('{"action":"jwt","jwt":"tok123","uid":"u-1","username":"dev","display_name":"Dev"}')
	assert_eq(sess.login_state, 4)
	assert_true(sess.is_authenticated())
	assert_eq(str(sess.profile.get("username", "")), "dev")
	sess.handle_ws_message('{"action":"error","error":"expired"}')
	assert_eq(sess.login_state, 5)
	sess.free()


func test_020_publish_ci_workflow_yaml() -> void:
	var yaml := PublishView.build_ci_workflow_yaml([{"name": "Windows Desktop", "export_path": "build/win/game.exe"}])
	assert_true(yaml.contains("BLAZIUM_ACCESS_TOKEN"))
	assert_true(yaml.contains("chauffeur"))
	assert_true(yaml.contains("Windows Desktop"))


func test_020_news_feed_merge_and_jams() -> void:
	var games_xml := """<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0"><channel>
  <item>
    <title>Blazium Summer Game Jam 2026</title>
    <link>https://cdn.blazium.online/articles/summer-jam-2026/meta.json</link>
    <guid>jam-2026</guid>
    <description>Join the annual Blazium Game Jam!</description>
  </item>
</channel></rss>"""
	var g_items := NewsFeed.parse_rss(games_xml, "games")
	assert_eq(g_items.size(), 1)
	assert_eq(str(g_items[0].get("source", "")), "games")
	assert_true(bool(g_items[0].get("is_jam", false)))
	var merged := NewsFeed.merge_feeds([], g_items)
	assert_eq(merged.size(), 1)
	assert_true(HubSanitize.is_allowed_cdn_url("https://cdn.blazium.online/articles/rss.xml"))
