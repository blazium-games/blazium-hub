extends VBoxContainer
## News page: Blazium Engine articles (cdn.blazium.app) and Blazium Games posts
## (cdn.blazium.online) as cards with header images, like the Templates page.
## The saved list shows at once; the feeds are checked in the background and the
## cards are only rebuilt when something changed. Header images are cached on disk.

const JamRoster := preload("res://scripts/gdscript/jam_roster.gd")
const NewsFeed := preload("res://scripts/gdscript/news_feed.gd")
const HubSanitize := preload("res://scripts/gdscript/hub_sanitize.gd")
const HubText := preload("res://scripts/gdscript/hub_text.gd")
const MediaCache := preload("res://scripts/gdscript/media_cache.gd")
const NewsCardScript := preload("res://scripts/gdscript/news_card.gd")

const GAMES_RSS_URL := "https://cdn.blazium.online/articles/rss.xml"
const COVER_CACHE_DIR := "user://news_covers"
const COVER_CACHE_MAX_BYTES := 16 * 1024 * 1024
const COVER_MAX_WIDTH := 960
const CARD_MIN_WIDTH := 300.0
const RECHECK_SEC := 600.0
const IMAGE_FETCHES_AT_ONCE := 4
const FILTERS := [["all", "All"], ["engine", "Engine"], ["games", "Blazium Games"], ["jams", "Jams"]]

@onready var refresh_btn: Button = %RefreshNewsBtn
@onready var back_btn: Button = %BackNewsBtn
@onready var list_panel: Control = %NewsListPanel
@onready var detail_panel: Control = %NewsDetailPanel
@onready var news_scroll: ScrollContainer = %NewsScroll
@onready var news_list: GridContainer = %NewsList
@onready var article_banner: TextureRect = %ArticleBanner
@onready var article_title: Label = %ArticleTitle
@onready var article_hosts: RichTextLabel = %ArticleHosts
@onready var article_body: RichTextLabel = %ArticleBody
@onready var status: Label = %NewsStatus

var _jam_scroll: ScrollContainer
var _items: Array = []
var _items_key: String = ""
var _loading: bool = false
var _opening: bool = false
var _last_check_msec := 0
var _article_textures: Array[Texture2D] = []
var _covers: Dictionary = {} # url -> Texture2D
var _cards: Array = []
var _covers_running := false
var _active_filter: String = "engine" # all | engine | games | jams (Engine by default)
var _filter_buttons: Dictionary = {}


func _ready() -> void:
	refresh_btn.pressed.connect(func(): _on_refresh(true))
	back_btn.pressed.connect(_show_list)
	article_body.bbcode_enabled = true
	article_body.fit_content = false
	article_body.scroll_active = true
	article_body.meta_clicked.connect(_on_meta_clicked)
	article_hosts.bbcode_enabled = true
	article_hosts.fit_content = true
	article_hosts.scroll_active = false
	article_hosts.meta_clicked.connect(_on_meta_clicked)
	article_title.theme_type_variation = &"SmallHeaderLabel"
	article_title.add_theme_font_size_override("font_size", 26)
	news_scroll.resized.connect(_update_columns)
	_setup_filter_bar()
	_show_list()


func _setup_filter_bar() -> void:
	var bar_parent := refresh_btn.get_parent()
	if bar_parent == null:
		return
	var group := ButtonGroup.new()
	var at := back_btn.get_index()
	for pair in FILTERS:
		var btn := Button.new()
		btn.text = pair[1]
		btn.toggle_mode = true
		btn.button_group = group
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var fkey: String = pair[0]
		btn.pressed.connect(func(): _set_filter(fkey))
		_filter_buttons[fkey] = btn
		bar_parent.add_child(btn)
		bar_parent.move_child(btn, at)
		at += 1
	_sync_filter_buttons()


func _sync_filter_buttons() -> void:
	for k in _filter_buttons.keys():
		var b: Button = _filter_buttons[k]
		b.set_pressed_no_signal(k == _active_filter)
		b.theme_type_variation = &"FilledButton" if k == _active_filter else &""


func _set_filter(key: String) -> void:
	_active_filter = key
	_sync_filter_buttons()
	_populate_list()


## Called by main at startup: show saved news and check the feeds quietly.
func preload_in_background() -> void:
	if _items.is_empty() and not _loading:
		_on_refresh(false)


func reload() -> void:
	_on_refresh(true)


func ensure_loaded() -> void:
	if _loading:
		return
	if _items.is_empty() or Time.get_ticks_msec() - _last_check_msec > int(RECHECK_SEC * 1000.0):
		_on_refresh(false)


func _on_meta_clicked(meta: Variant) -> void:
	var url := str(meta).strip_edges()
	if HubSanitize.is_safe_external_url(url) or HubSanitize.is_allowed_cdn_url(url):
		OS.shell_open(url)


func _set_status(msg: String) -> void:
	status.text = msg
	if HubLog and not msg.is_empty():
		HubLog.append(msg)


func _show_list() -> void:
	if _jam_scroll != null:
		_jam_scroll.queue_free()
		_jam_scroll = null
	article_body.visible = true
	list_panel.visible = true
	detail_panel.visible = false
	back_btn.visible = false
	refresh_btn.visible = true
	for b in _filter_buttons.values():
		(b as Button).visible = true
	_set_hosts_bbcode("")


func _show_detail() -> void:
	list_panel.visible = false
	detail_panel.visible = true
	back_btn.visible = true
	refresh_btn.visible = false
	for b in _filter_buttons.values():
		(b as Button).visible = false


func _set_hosts_bbcode(bbcode: String) -> void:
	article_hosts.clear()
	if bbcode.is_empty():
		article_hosts.visible = false
		article_hosts.text = ""
		return
	article_hosts.visible = true
	article_hosts.append_text(bbcode)


func _fetch_games_rss() -> String:
	return await CdnClient.fetch_text(GAMES_RSS_URL, true)


static func sort_key(pub_date: String) -> String:
	## "Tue, 13 Oct 2026 12:00:00 GMT" -> "2026-10-13 12:00:00" for newest-first sorting.
	const MONTHS := ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
	var p := pub_date.strip_edges().split(" ", false)
	if p.size() < 5:
		return ""
	var m := MONTHS.find(p[2].to_lower().substr(0, 3)) + 1
	return "%s-%02d-%02d %s" % [p[3], m, int(p[1]), p[4]]


func _on_refresh(user_asked: bool) -> void:
	if _loading:
		return
	_loading = true
	refresh_btn.disabled = true
	if _items.is_empty():
		var cached := NewsFeed.read_cache()
		if not cached.is_empty():
			_apply_items(cached)
			_set_status("%s · checking for new ones…" % HubText.plural(_items.size(), "article"))
		else:
			_set_status("Loading news…")
	elif user_asked:
		_set_status("Checking for new articles…")
	var xml := await CdnClient.fetch_text(CdnClient.articles_rss_path(), true)
	var games_xml := await _fetch_games_rss()
	_loading = false
	refresh_btn.disabled = false
	_last_check_msec = Time.get_ticks_msec()
	var engine_items: Array = NewsFeed.parse_rss(xml, "engine") if not xml.is_empty() else []
	var games_items: Array = NewsFeed.parse_rss(games_xml, "games") if not games_xml.is_empty() else []
	var items: Array = NewsFeed.merge_feeds(engine_items, games_items)
	if items.is_empty():
		if _items.is_empty():
			_set_status(HubText.friendly_error(CdnClient.get_last_error()) if not CdnClient.get_last_error().is_empty() else "Couldn't load the news. Try Refresh.")
		else:
			_set_status("Showing news saved from last time (%d articles). Couldn't reach the server." % _items.size())
		return
	NewsFeed.write_cache(items)
	_apply_items(items)
	_set_status("%s · Click one to read it" % HubText.plural(_items.size(), "article"))


## Rebuild the cards only when the article list changed.
func _apply_items(items: Array) -> void:
	items.sort_custom(func(a, b): return sort_key(str(a.get("pubDate", ""))) > sort_key(str(b.get("pubDate", ""))))
	var key := JSON.stringify(items)
	if key == _items_key and not _cards.is_empty():
		_load_covers()
		return
	_items_key = key
	_items = items
	_populate_list()
	_load_covers()


func _update_columns() -> void:
	var w := news_scroll.size.x - 16.0
	news_list.columns = clampi(int(floor(w / CARD_MIN_WIDTH)), 1, 4)


func _populate_list() -> void:
	for child in news_list.get_children():
		news_list.remove_child(child)
		child.queue_free()
	_cards.clear()
	for item in _items:
		var src := str(item.get("source", "engine"))
		if _active_filter == "engine" and src != "engine" and not _is_jam_feature(item):
			continue
		if _active_filter == "games" and src != "games":
			continue
		if _active_filter == "jams" and not bool(item.get("is_jam", false)):
			continue
		var card: NewsCard = NewsCardScript.new(item)
		card.chosen.connect(_on_item_activated)
		news_list.add_child(card)
		_cards.append(card)
		var cover := str(item.get("cover", ""))
		if _covers.has(cover):
			card.set_preview(_covers[cover])
	_update_columns()


# --- Cover images (same flow as template thumbnails) ------------------------

func _load_covers() -> void:
	if _covers_running:
		return
	_covers_running = true
	var missing: Array[String] = []
	for item in _items:
		var url := str(item.get("cover", ""))
		if url.is_empty() or _covers.has(url) or missing.has(url):
			continue
		var tex := MediaCache.load_cached(COVER_CACHE_DIR, url)
		if tex != null:
			_on_cover_ready(url, tex)
		else:
			missing.append(url)
	var state := {"next": 0, "running": 0, "fetched": 0}
	while int(state["next"]) < missing.size() or int(state["running"]) > 0:
		while int(state["running"]) < IMAGE_FETCHES_AT_ONCE and int(state["next"]) < missing.size():
			var url := missing[int(state["next"])]
			state["next"] = int(state["next"]) + 1
			state["running"] = int(state["running"]) + 1
			_fetch_cover(url, state)
		await get_tree().process_frame
	if int(state["fetched"]) > 0:
		MediaCache.prune(COVER_CACHE_DIR, COVER_CACHE_MAX_BYTES)
	_covers_running = false


func _fetch_cover(url: String, state: Dictionary) -> void:
	var tex := await MediaCache.fetch(self, COVER_CACHE_DIR, url, COVER_MAX_WIDTH)
	state["running"] = int(state["running"]) - 1
	if tex == null:
		return
	state["fetched"] = int(state["fetched"]) + 1
	_on_cover_ready(url, tex)


func _on_cover_ready(url: String, tex: Texture2D) -> void:
	_covers[url] = tex
	for card in _cards:
		if is_instance_valid(card) and str(card.item.get("cover", "")) == url:
			card.set_preview(tex)


# --- Article ----------------------------------------------------------------

func _on_item_activated(_item: Dictionary) -> void:
	if _opening:
		return
	_opening = true
	await _open_article(_item)
	_opening = false


func _is_jam_feature(item: Dictionary) -> bool:
	return item.get("source") == "games" and item.get("slug") == JamRoster.SLUG


func _show_jam(item: Dictionary, data: Dictionary) -> void:
	article_title.text = HubSanitize.clamp_text(str(item.get("title", "")), HubSanitize.MAX_TITLE_LEN)
	article_banner.visible = false
	article_body.visible = false
	_set_hosts_bbcode("")
	_jam_scroll = ScrollContainer.new()
	_jam_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_jam_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_jam_scroll.follow_focus = true
	detail_panel.add_child(_jam_scroll)
	var reader := JamRoster.new()
	_jam_scroll.add_child(reader)
	reader.follow.connect(func(_label: String, url: String) -> void: _on_meta_clicked(url))
	reader.populate(data)
	_show_detail()
	_set_status("")


func _open_article(item: Dictionary) -> void:
	var slug := str(item.get("slug", ""))
	if slug.is_empty():
		slug = NewsFeed.slug_from_link(str(item.get("link", "")))
	if not HubSanitize.is_valid_slug(slug):
		_set_status("This article can't be opened.")
		return

	_set_status("Loading the article…")
	if _is_jam_feature(item):
		var snapshot := await CdnClient.fetch_text(JamRoster.BASE + "/reader.json", true)
		var data: Variant = JSON.parse_string(snapshot) if not snapshot.is_empty() else null
		if JamRoster.valid(data):
			_show_jam(item, data)
			return
		# During publication or on older mirrors, keep the normal BBCode reader.
	var base := NewsFeed.article_base_url(item)
	var meta_path := CdnClient.article_meta_path(slug)
	var bbcode_path := CdnClient.article_bbcode_path(slug)
	if meta_path.is_empty() or bbcode_path.is_empty():
		_set_status("This article can't be opened.")
		return
	var meta_text := await CdnClient.fetch_text(base + meta_path, true)
	var hosts_bb := ""
	if not meta_text.is_empty():
		var meta: Variant = JSON.parse_string(meta_text)
		hosts_bb = NewsFeed.format_hosts_bbcode(NewsFeed.hosts_from_meta(meta))

	var bbcode := await CdnClient.fetch_text(base + bbcode_path, true)
	if bbcode.is_empty():
		var link := str(item.get("link", ""))
		if HubSanitize.is_safe_external_url(link) and not link.ends_with(".json"):
			_set_status("Couldn't load this article here. Opening it in your browser…")
			OS.shell_open(link)
			return
		_set_status(HubText.friendly_error(CdnClient.get_last_error()) if not CdnClient.get_last_error().is_empty() else "Couldn't load this article. Try again.")
		return

	bbcode = NewsFeed.sanitize_bbcode(bbcode)
	bbcode = await _localize_images(bbcode)
	article_title.text = HubSanitize.clamp_text(str(item.get("title", slug)), HubSanitize.MAX_TITLE_LEN)
	var cover := str(item.get("cover", ""))
	article_banner.texture = _covers.get(cover)
	article_banner.visible = article_banner.texture != null
	_set_hosts_bbcode(hosts_bb)
	_render_article_bbcode(bbcode)
	_show_detail()
	article_body.scroll_to_line(0)
	_set_status("")


func _localize_images(bbcode: String) -> String:
	## Download CDN [img] URLs into local files RichTextLabel can display.
	var out := bbcode
	var re := RegEx.new()
	if re.compile("\\[img\\](https?://[^\\[]+)\\[/img\\]") != OK:
		return out
	var matches := re.search_all(bbcode)
	var cache_dir := "user://news_img_cache"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(cache_dir))
	var fetched := 0
	for m in matches:
		if fetched >= HubSanitize.MAX_IMAGES_PER_ARTICLE:
			break
		var url := m.get_string(1).strip_edges()
		if not HubSanitize.is_allowed_cdn_url(url):
			continue
		var local_path := await _cache_image(url, cache_dir)
		if local_path.is_empty():
			continue
		out = out.replace("[img]%s[/img]" % url, "[img]%s[/img]" % local_path)
		fetched += 1
	return out


func _cache_image(url: String, cache_dir: String) -> String:
	if not HubSanitize.is_allowed_cdn_url(url):
		return ""
	var local := MediaCache.cache_path(cache_dir, url)
	if not FileAccess.file_exists(local):
		var tex := await MediaCache.fetch(self, cache_dir, url, 1200)
		if tex == null:
			return ""
	return ProjectSettings.globalize_path(local).replace("\\", "/")


func _render_article_bbcode(bbcode: String) -> void:
	article_body.clear()
	_article_textures.clear()
	var re := RegEx.new()
	if re.compile("\\[img\\](.*?)\\[/img\\]") != OK:
		article_body.append_text(bbcode)
		return
	# The detail panel is hidden on first open, so its RichTextLabel can still
	# have zero width. Both panels fill the News view's reading column.
	var column_width := article_body.size.x if article_body.is_visible_in_tree() else size.x
	var max_w := maxf(200.0, column_width - 24.0)
	var pos := 0
	for m in re.search_all(bbcode):
		var start := m.get_start()
		if start > pos:
			article_body.append_text(bbcode.substr(pos, start - pos))
		var tex := _texture_from_local(m.get_string(1).strip_edges())
		if tex:
			_article_textures.append(tex)
			# Wide images shrink to the reading column instead of pushing the page wider.
			var w := mini(tex.get_width(), int(max_w))
			article_body.add_image(tex, w, 0)
		pos = m.get_end()
	if pos < bbcode.length():
		article_body.append_text(bbcode.substr(pos))


func _texture_from_local(path: String) -> Texture2D:
	if path.is_empty() or path.begins_with("http"):
		return null
	if not FileAccess.file_exists(path):
		return null
	var img := MediaCache.decode(FileAccess.get_file_as_bytes(path), 1200)
	return ImageTexture.create_from_image(img) if img != null else null
