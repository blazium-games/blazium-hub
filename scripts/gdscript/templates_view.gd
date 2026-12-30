extends VBoxContainer
## Templates page: browse project starters from cdn.blazium.app/starters/starters.json
## and create a new project from one (download via blazium-cli, then register it).

signal show_projects_requested()

const HubSanitize := preload("res://scripts/gdscript/hub_sanitize.gd")
const HubStarters := preload("res://scripts/gdscript/hub_starters.gd")
const HubText := preload("res://scripts/gdscript/hub_text.gd")
const TemplateCardScript := preload("res://scripts/gdscript/template_card.gd")
const MediaCache := preload("res://scripts/gdscript/media_cache.gd")

## Last good catalog, shown instantly on the next start while we check for changes.
const CATALOG_CACHE := "user://cache/starters.json"
## How long a catalog check counts as fresh before reopening the page checks again.
const RECHECK_SEC := 600.0
const IMAGE_FETCHES_AT_ONCE := 4

const CARD_MIN_WIDTH := 290.0
const CATEGORIES := [
	[HubStarters.CATEGORY_ALL, "All"],
	[HubStarters.CATEGORY_2D, "2D"],
	[HubStarters.CATEGORY_3D, "3D"],
	[HubStarters.CATEGORY_MOBILE_WEB, "Mobile & Web"],
]

@onready var browse_page: VBoxContainer = %BrowsePage
@onready var search_edit: LineEdit = %SearchEdit
@onready var category_bar: HBoxContainer = %CategoryBar
@onready var refresh_btn: Button = %RefreshTemplatesBtn
@onready var state_box: CenterContainer = %StateBox
@onready var state_title: Label = %StateTitle
@onready var state_body: Label = %StateBody
@onready var retry_btn: Button = %RetryBtn
@onready var grid_scroll: ScrollContainer = %GridScroll
@onready var grid: GridContainer = %TemplateGrid
@onready var detail_page: VBoxContainer = %DetailPage
@onready var back_btn: Button = %BackBtn
@onready var detail_title: Label = %DetailTitle
@onready var video_btn: Button = %VideoBtn
@onready var github_btn: Button = %GitHubBtn
@onready var preview_frame: Control = %PreviewFrame
@onready var detail_preview: TextureRect = %DetailPreview
@onready var detail_banner: TextureRect = %DetailBanner
@onready var detail_tags: HBoxContainer = %DetailTags
@onready var detail_summary: Label = %DetailSummary
@onready var detail_start_at: Label = %DetailStartAt
@onready var detail_meta: Label = %DetailMeta
@onready var project_name_edit: LineEdit = %ProjectNameEdit
@onready var parent_dir_edit: LineEdit = %ParentDirEdit
@onready var browse_parent_btn: Button = %BrowseParentBtn
@onready var target_label: Label = %TargetLabel
@onready var problem_label: Label = %ProblemLabel
@onready var create_btn: Button = %CreateBtn
@onready var progress_label: Label = %ProgressLabel
@onready var done_panel: PanelContainer = %DonePanel
@onready var done_body: Label = %DoneBody
@onready var open_editor_btn: Button = %OpenEditorBtn
@onready var show_in_projects_btn: Button = %ShowInProjectsBtn
@onready var show_folder_btn: Button = %ShowFolderBtn
@onready var status: Label = %TemplatesStatus
@onready var parent_dir_dialog: FileDialog = %ParentDirDialog

var _entries: Array = []
var _category: String = HubStarters.CATEGORY_ALL
var _category_buttons: Dictionary = {}
var _cards: Dictionary = {}
var _textures: Dictionary = {}
var _loaded := false
var _loading := false
var _thumbs_running := false
var _catalog_text := ""
var _last_check_msec := 0
var _current: Dictionary = {}
var _detail_placeholder: Control
var _creating := false
var _created_path := ""
var _progress_base := ""
var _progress_tick := 0
var _progress_hint := ""
var _progress_timer: Timer


func _ready() -> void:
	if HubSelfTest != null and HubSelfTest.active:
		return
	var group := ButtonGroup.new()
	for c in CATEGORIES:
		var b := Button.new()
		b.text = c[1]
		b.toggle_mode = true
		b.button_group = group
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.tooltip_text = Locale.fmt("Show %s templates", [("all" if c[0] == HubStarters.CATEGORY_ALL else c[1])])
		b.pressed.connect(_on_category.bind(c[0]))
		category_bar.add_child(b)
		_category_buttons[c[0]] = b
	_sync_category_buttons()
	search_edit.text_changed.connect(func(_t: String): _rebuild_grid())
	refresh_btn.pressed.connect(func(): load_catalog(true))
	retry_btn.pressed.connect(func(): load_catalog(true))
	back_btn.pressed.connect(_show_browse)
	video_btn.pressed.connect(_on_watch_video)
	github_btn.pressed.connect(_on_github)
	browse_parent_btn.pressed.connect(_on_browse_parent)
	parent_dir_dialog.dir_selected.connect(_on_parent_dir_selected)
	project_name_edit.text_changed.connect(func(_t: String): _validate_form())
	parent_dir_edit.text_changed.connect(func(_t: String): _validate_form())
	project_name_edit.text_submitted.connect(func(_t: String): _on_create())
	create_btn.pressed.connect(_on_create)
	open_editor_btn.pressed.connect(_on_open_created)
	show_in_projects_btn.pressed.connect(func(): show_projects_requested.emit())
	show_folder_btn.pressed.connect(_on_show_folder)
	grid_scroll.resized.connect(_update_columns)
	_progress_timer = Timer.new()
	_progress_timer.wait_time = 0.4
	_progress_timer.timeout.connect(_on_progress_tick)
	add_child(_progress_timer)
	_show_browse()


## Called by main at startup: fill the page quietly so it opens instantly.
func preload_in_background() -> void:
	if not _loaded and not _loading:
		load_catalog(false)


## Called by main when the Templates tab is shown.
func ensure_loaded() -> void:
	if _loading:
		return
	if not _loaded:
		load_catalog(false)
	elif Time.get_ticks_msec() - _last_check_msec > int(RECHECK_SEC * 1000.0):
		load_catalog(true)


func _set_status(msg: String) -> void:
	status.text = msg


func _show_state(title: String, body: String, retry: bool) -> void:
	state_title.text = title
	state_body.text = body
	state_body.visible = not body.is_empty()
	retry_btn.visible = retry
	state_box.visible = true
	grid_scroll.visible = false


func _hide_state() -> void:
	state_box.visible = false
	grid_scroll.visible = true


## Shows the saved catalog right away, then checks the CDN. The grid is only
## rebuilt when the catalog actually changed; otherwise the page just keeps going.
func load_catalog(force: bool) -> void:
	if _loading:
		return
	if _loaded and not force:
		return
	_loading = true
	refresh_btn.disabled = true
	if _entries.is_empty() and _apply_catalog_text(_read_cached_catalog()):
		_set_status(Locale.fmt("%s · checking for new ones…", [HubText.plural(_entries.size(), "template")]))
		_load_thumbnails()
	if _entries.is_empty():
		_show_state("Loading templates…", "Fetching the latest list from the Blazium servers.", false)
		_set_status("Loading templates…")
	var text := await CdnClient.fetch_text(CdnClient.starters_catalog_path(), true)
	_loading = false
	_last_check_msec = Time.get_ticks_msec()
	refresh_btn.disabled = _creating
	if text.is_empty():
		var raw := CdnClient.get_last_error()
		if HubLog:
			HubLog.append("ERROR: templates catalog: %s" % raw)
		if _entries.is_empty():
			_show_state("Couldn't load templates", HubText.friendly_error(raw), true)
			_set_status(HubText.friendly_error(raw))
		else:
			_set_status(Locale.fmt("%s · couldn't check for new ones right now", [HubText.plural(_entries.size(), "template")]))
		return
	if text == _catalog_text:
		_set_status(Locale.fmt("%s available", [HubText.plural(_entries.size(), "template")]))
		_load_thumbnails()
		return
	if not _apply_catalog_text(text):
		if _entries.is_empty():
			_show_state("No templates available right now", "The template list came back empty. Please try again later.", true)
			_set_status("No templates available")
		return
	_write_cached_catalog(text)
	_set_status(Locale.fmt("%s available", [HubText.plural(_entries.size(), "template")]))
	_load_thumbnails()


func _apply_catalog_text(text: String) -> bool:
	if text.is_empty():
		return false
	var data: Variant = JSON.parse_string(text)
	if data == null:
		return false
	var parsed := HubStarters.parse_catalog(data)
	if parsed.is_empty():
		return false
	_catalog_text = text
	_entries = parsed
	_loaded = true
	_rebuild_grid()
	return true


func _read_cached_catalog() -> String:
	if not FileAccess.file_exists(CATALOG_CACHE):
		return ""
	var text := FileAccess.get_file_as_string(CATALOG_CACHE)
	return text if text.length() <= HubSanitize.MAX_CDN_TEXT_BYTES else ""


func _write_cached_catalog(text: String) -> void:
	DirAccess.make_dir_recursive_absolute(CATALOG_CACHE.get_base_dir())
	var f := FileAccess.open(CATALOG_CACHE, FileAccess.WRITE)
	if f:
		f.store_string(text)
		f.close()


func _on_category(category: String) -> void:
	_category = category
	_sync_category_buttons()
	_rebuild_grid()


func _sync_category_buttons() -> void:
	for key in _category_buttons:
		var b: Button = _category_buttons[key]
		b.set_pressed_no_signal(key == _category)
		b.theme_type_variation = &"FilledButton" if key == _category else &""


func _update_columns() -> void:
	var w := grid_scroll.size.x - 16.0
	grid.columns = clampi(int(floor(w / CARD_MIN_WIDTH)), 1, 4)


func _rebuild_grid() -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	_cards.clear()
	if _entries.is_empty():
		return
	var shown := HubStarters.filter_entries(_entries, _category, search_edit.text)
	if shown.is_empty():
		var q := search_edit.text.strip_edges()
		if q.is_empty():
			_show_state("Nothing in this category yet", "Try another category, or pick All.", false)
		else:
			_show_state(Locale.fmt("No templates match \"%s\"", [HubSanitize.clamp_text(q, 60)]), "Try a different word, or clear the search.", false)
		return
	_hide_state()
	for e in shown:
		var card: TemplateCard = TemplateCardScript.new(e)
		card.chosen.connect(_on_card_chosen)
		grid.add_child(card)
		_cards[e["name"]] = card
		var url := HubStarters.pick_card_image(e, _textures)
		if not url.is_empty():
			card.set_preview(_textures[url])
	_update_columns()


# --- Thumbnails -----------------------------------------------------------

## Cached images go on the cards straight away; only images we have never
## downloaded are fetched, a few at a time, in the background.
func _load_thumbnails() -> void:
	if _thumbs_running:
		return
	_thumbs_running = true
	var missing: Array = []
	for e in _entries:
		for url in HubStarters.media_urls(e):
			if _textures.has(url):
				continue
			var tex := MediaCache.load_cached(HubStarters.THUMB_CACHE_DIR, url)
			if tex != null:
				_on_texture_ready(url, tex)
			else:
				missing.append([e, url])
	var state := {"next": 0, "running": 0, "fetched": 0}
	while int(state["next"]) < missing.size() or int(state["running"]) > 0:
		while int(state["running"]) < IMAGE_FETCHES_AT_ONCE and int(state["next"]) < missing.size():
			var job: Array = missing[int(state["next"])]
			state["next"] = int(state["next"]) + 1
			state["running"] = int(state["running"]) + 1
			_fetch_one(job[0], str(job[1]), state)
		await get_tree().process_frame
	if int(state["fetched"]) > 0:
		MediaCache.prune(HubStarters.THUMB_CACHE_DIR, HubStarters.THUMB_CACHE_MAX_BYTES)
	_thumbs_running = false


func _fetch_one(e: Dictionary, url: String, state: Dictionary) -> void:
	var max_w := HubStarters.HEADER_MAX_WIDTH if url == str(e.get("header", "")) else HubStarters.THUMB_MAX_WIDTH
	var tex := await MediaCache.fetch(self, HubStarters.THUMB_CACHE_DIR, url, max_w)
	state["running"] = int(state["running"]) - 1
	if tex == null:
		return
	state["fetched"] = int(state["fetched"]) + 1
	_on_texture_ready(url, tex)


func _on_texture_ready(url: String, tex: Texture2D) -> void:
	_textures[url] = tex
	for e in _entries:
		if not HubStarters.media_urls(e).has(url):
			continue
		var card: TemplateCard = _cards.get(e["name"])
		var card_url := HubStarters.pick_card_image(e, _textures)
		if card != null and is_instance_valid(card) and not card_url.is_empty():
			card.set_preview(_textures[card_url])
	if not _current.is_empty() and HubStarters.media_urls(_current).has(url):
		_apply_detail_preview()


# --- Detail + create ------------------------------------------------------

func _find_entry(starter_name: String) -> Dictionary:
	for e in _entries:
		if str(e.get("name", "")) == starter_name:
			return e
	return {}


func _on_card_chosen(starter_name: String) -> void:
	var e := _find_entry(starter_name)
	if e.is_empty():
		return
	open_detail(e)


func open_detail(e: Dictionary) -> void:
	_current = e
	browse_page.visible = false
	detail_page.visible = true
	detail_title.text = str(e.get("title", ""))
	for c in detail_tags.get_children():
		c.queue_free()
	for tag in e.get("tags", PackedStringArray()):
		detail_tags.add_child(TemplateCard.make_tag_chip(tag))
	detail_tags.visible = not (e.get("tags", PackedStringArray()) as PackedStringArray).is_empty()
	detail_summary.text = str(e.get("summary", ""))
	var start_at := str(e.get("start_at", ""))
	detail_start_at.visible = not start_at.is_empty()
	detail_start_at.text = Locale.fmt("Start editing at: %s", [start_at])
	var meta := PackedStringArray()
	var size_text := HubStarters.human_size(int(e.get("size", 0)))
	if not size_text.is_empty():
		meta.append(Locale.fmt("Download size: %s", [size_text]))
	meta.append(Locale.fmt("Template id: %s", [str(e.get("name", ""))]))
	detail_meta.text = "  ·  ".join(meta)
	var has_video := not str(e.get("video", "")).is_empty()
	video_btn.visible = has_video
	github_btn.visible = not str(e.get("github", "")).is_empty()
	_apply_detail_preview()
	# Form defaults
	var parent := ""
	if HubSettings and not HubSettings.last_project_parent.is_empty():
		parent = HubSettings.last_project_parent
	if parent.is_empty():
		parent = HubStarters.default_parent_dir()
	parent_dir_edit.text = parent
	project_name_edit.text = HubStarters.unique_project_name(parent, HubStarters.default_project_name(e))
	done_panel.visible = false
	progress_label.visible = false
	create_btn.visible = true
	_set_form_busy(false)
	_validate_form()
	_set_status("")
	project_name_edit.grab_focus.call_deferred()
	project_name_edit.select_all.call_deferred()


func _apply_detail_preview() -> void:
	if _detail_placeholder != null and is_instance_valid(_detail_placeholder):
		_detail_placeholder.queue_free()
		_detail_placeholder = null
	var pick := HubStarters.pick_detail_images(_current, _textures)
	var banner_url := str(pick["banner"])
	detail_banner.visible = not banner_url.is_empty()
	if detail_banner.visible:
		detail_banner.texture = _textures[banner_url]
	var url := str(pick["main"])
	if not url.is_empty():
		detail_preview.texture = _textures[url]
		detail_preview.visible = true
		return
	detail_preview.visible = false
	_detail_placeholder = TemplateCard.make_placeholder(
		str(_current.get("title", "")), _current.get("tags", PackedStringArray()), true)
	_detail_placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview_frame.add_child(_detail_placeholder)
	preview_frame.move_child(_detail_placeholder, 0)


func _show_browse() -> void:
	if _creating:
		return
	detail_page.visible = false
	browse_page.visible = true
	_current = {}


func _on_watch_video() -> void:
	var url := str(_current.get("video", ""))
	if HubStarters.is_allowed_media_url(url, PackedStringArray([".mp4", ".webm"])) and HubSanitize.is_safe_external_url(url):
		OS.shell_open(url)
		_set_status("Opening the preview video in your browser…")


func _on_github() -> void:
	var url := str(_current.get("github", ""))
	if HubStarters.is_allowed_github_url(url):
		OS.shell_open(url)
		_set_status("Opening GitHub in your browser…")


func _on_browse_parent() -> void:
	var start := parent_dir_edit.text.strip_edges()
	if not start.is_empty() and DirAccess.dir_exists_absolute(start):
		parent_dir_dialog.current_dir = start
	parent_dir_dialog.popup_centered_ratio(0.6)


func _on_parent_dir_selected(dir: String) -> void:
	parent_dir_edit.text = dir
	_validate_form()


func _validate_form() -> bool:
	var parent := parent_dir_edit.text.strip_edges()
	var project_name := project_name_edit.text.strip_edges()
	var target := HubStarters.target_dir(parent, project_name)
	target_label.text = Locale.fmt("Your project will be created in:\n%s", [target]) if not target.is_empty() else ""
	target_label.visible = not target.is_empty()
	var problem := HubStarters.location_problem(parent, project_name)
	problem_label.text = problem
	problem_label.visible = not problem.is_empty()
	create_btn.disabled = _creating or not problem.is_empty()
	return problem.is_empty()


func _set_form_busy(busy: bool) -> void:
	_creating = busy
	project_name_edit.editable = not busy
	parent_dir_edit.editable = not busy
	browse_parent_btn.disabled = busy
	back_btn.disabled = busy
	create_btn.disabled = busy
	refresh_btn.disabled = busy or _loading


func _start_progress(msg: String, hint: String = "") -> void:
	_progress_base = msg
	_progress_hint = hint
	_progress_tick = 0
	_on_progress_tick()
	progress_label.visible = true
	_set_status(msg + "…")
	_progress_timer.start()


func _on_progress_tick() -> void:
	_progress_tick = (_progress_tick % 3) + 1
	progress_label.text = _progress_base + ".".repeat(_progress_tick)
	if not _progress_hint.is_empty():
		progress_label.text += "\n" + _progress_hint


func _stop_progress() -> void:
	_progress_timer.stop()
	progress_label.visible = false


func _fail(friendly: String, raw: String) -> void:
	_stop_progress()
	_set_form_busy(false)
	_validate_form()
	problem_label.text = friendly
	problem_label.visible = true
	_set_status(friendly)
	if HubLog and not raw.is_empty():
		HubLog.append("ERROR: create from template: %s" % raw)


func _on_create() -> void:
	if _creating or _current.is_empty() or not _validate_form():
		return
	var starter_name := str(_current.get("name", ""))
	if not HubStarters.is_valid_starter_name(starter_name):
		_fail("This template has an invalid name and can't be used.", starter_name)
		return
	var parent := parent_dir_edit.text.strip_edges()
	var project_name := project_name_edit.text.strip_edges()
	var target := HubStarters.target_dir(parent, project_name)
	_set_form_busy(true)
	done_panel.visible = false
	problem_label.visible = false
	if not DirAccess.dir_exists_absolute(parent):
		var mk := DirAccess.make_dir_recursive_absolute(parent)
		if mk != OK:
			_fail(Locale.fmt("Couldn't create the folder %s. Choose a different location.", [parent]), error_string(mk))
			return
	_start_progress(Locale.fmt("Downloading %s", [str(_current.get("title", "the template"))]), "This usually takes a few seconds.")
	var data: Variant = await HubCli.starters_download_async(starter_name, target)
	if data == null:
		_fail(HubText.friendly_error(HubCli.get_last_error()), HubCli.get_last_error())
		return
	_rename_project(target, project_name)
	_start_progress("Adding it to your projects")
	data = await HubCli.projects_add_async(target)
	if data == null:
		_fail(Locale.fmt("The files were downloaded, but Hub couldn't add the project to your list. Use Import on the Projects page. (%s)", [HubText.friendly_error(HubCli.get_last_error())]), HubCli.get_last_error())
		return
	_stop_progress()
	if HubSettings:
		HubSettings.set_last_project_parent(parent)
	if HubLog:
		HubLog.append("Created %s from template %s at %s" % [project_name, starter_name, target])
	HubState.refresh_projects()
	_created_path = target
	_set_form_busy(false)
	create_btn.visible = false
	target_label.visible = false
	var done_parts: Array = [Locale.fmt("%s is in your project list now.", [project_name])]
	var start_at := str(_current.get("start_at", ""))
	if not start_at.is_empty():
		done_parts.append(Locale.fmt("\nTip: start by opening %s.", [start_at]))
	done_body.text = Locale.glue(done_parts)
	done_panel.visible = true
	_set_status(Locale.fmt("Created %s from the %s template", [project_name, str(_current.get("title", ""))]))


func _rename_project(target: String, project_name: String) -> void:
	for file_name in ["project.blazium", "project.godot"]:
		var p := target.path_join(file_name)
		if not FileAccess.file_exists(p):
			continue
		var text := FileAccess.get_file_as_string(p)
		if text.is_empty():
			continue
		var updated := HubStarters.with_project_name(text, project_name)
		if updated == text:
			continue
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f:
			f.store_string(updated)
			f.close()


func _on_open_created() -> void:
	if _created_path.is_empty():
		return
	open_editor_btn.disabled = true
	_set_status("Opening your project in the editor…")
	var data: Variant = await HubCli.open_project_async(_created_path)
	open_editor_btn.disabled = false
	if data == null:
		_set_status(HubText.friendly_error(HubCli.get_last_error()))
		return
	_set_status("The editor is starting. It can take a moment the first time.")


func _on_show_folder() -> void:
	if not _created_path.is_empty() and DirAccess.dir_exists_absolute(_created_path):
		OS.shell_show_in_file_manager(_created_path)
