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
	sess.handle_ws_message('{"action":"login_pending","gate":"legal_required"}')
	assert_eq(sess.login_state, 3)
	assert_eq(sess.login_notice, "Accept the updated terms in your browser to finish signing in.")
	sess.handle_ws_message('{"action":"login_pending","gate":"something_new"}')
	assert_eq(sess.login_notice, "One more step is waiting in your browser. Finish it to sign in.")
	sess.handle_ws_message('{"action":"jwt","jwt":"tok123","uid":"u-1","username":"dev","display_name":"Dev"}')
	assert_eq(sess.login_state, 4)
	assert_true(sess.is_authenticated())
	assert_eq(str(sess.profile.get("username", "")), "dev")
	sess.handle_ws_message('{"action":"error","error":"expired"}')
	assert_eq(sess.login_state, 5)
	sess.free()


func test_020_refused_answers_name_the_step_on_the_website() -> void:
	var sess := HubSession.new()
	var seen: Array[String] = []
	sess.account_step_changed.connect(func(text: String) -> void: seen.append(text))
	sess.note_account_step("/private/games", 403, {"error": {"code": 4110, "message": "Review and accept"}})
	assert_eq(sess.account_step, "Accept the updated terms on blazium.games to keep using your account.")
	sess.note_account_step("/private/games/g/builds", 403, {"error": {"code": 4110}})
	assert_eq(seen.size(), 1, "the same step is announced once")
	sess.note_account_step("/public/token/refresh", 200, {"success": true})
	sess.note_account_step("/private/games/g", 403, {"error": {"code": 4030}})
	sess.note_account_step("/private/games", 0, {})
	assert_false(sess.account_step.is_empty(), "only a private answer ends the step")
	sess.note_account_step("/private/settings", 200, {"success": true})
	assert_true(sess.account_step.is_empty())
	assert_eq(seen.size(), 2)
	assert_true(sess.allowed_external_url(HubSession.ACCOUNT_STEP_URL))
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


func test_020_jam_reader_snapshot() -> void:
	var roster := preload("res://scripts/gdscript/jam_roster.gd")
	var item := {"name": "Studio", "pitch": "A fantasy game", "detail": "Prototype", "links": []}
	var data := {"version": 1, "slug": roster.SLUG, "updated": "Today", "intro": ["a", "b", "c", "d"], "creators": [item]}
	assert_true(roster.valid(data))
	data.version = 2
	assert_false(roster.valid(data))
	data.version = 1
	item.links = "unexpected"
	assert_false(roster.valid(data))
