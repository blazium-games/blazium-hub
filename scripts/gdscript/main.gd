extends Control

const DATA_COLLECTION_PROMPT := preload("res://scenes/views/data_collection_prompt.tscn")
const HubText := preload("res://scripts/gdscript/hub_text.gd")
const DashboardViewScript := preload("res://scripts/gdscript/dashboard_view.gd")
const LearnViewScript := preload("res://scripts/gdscript/learn_view.gd")
const AddonsViewScript := preload("res://scripts/gdscript/addons_view.gd")
const ConnectGamesWizardScript := preload("res://scripts/gdscript/connect_games_wizard.gd")
const BugReportDialogScript := preload("res://scripts/gdscript/bug_report_dialog.gd")
const DemoTourScript := preload("res://scripts/gdscript/demo_tour.gd")
const DemoAuditScript := preload("res://scripts/gdscript/demo_audit.gd")
const DemoShowcaseScript := preload("res://scripts/gdscript/demo_showcase.gd")
const NAV_FONT := preload("res://assets/DMSans-ExtraBold.ttf")
const SETTINGS_ICON := preload("res://assets/icons/settings.svg")
const CHEVRON_ICON := preload("res://assets/icons/chevron_down.svg")

const COLOR_ACCENT := Color(0.752941, 0.482353, 0.878431, 1)
const COLOR_NAV := Color(0.941176, 0.913725, 1, 0.78)
const NAV_FONT_SIZE := 17
const ACCOUNT_NAME_MAX := 18

## Page order matches the children of %Pages.
enum Page { PROJECTS, TEMPLATES, EDITORS, NEWS, SETTINGS, DASHBOARD, LEARN, ADDONS }

## Main navigation, in priority order: the last ones move into "More" first on narrow windows.
const NAV_ITEMS := [
	[Page.PROJECTS, "Projects", "Your projects: open, run, or add new ones"],
	[Page.TEMPLATES, "Templates", "Start a new project from a ready-made template"],
	[Page.EDITORS, "Editors", "Install and remove Blazium editor versions"],
	[Page.ADDONS, "Add-ons", "Browse and install Blazium & community add-ons"],
	[Page.LEARN, "Learn", "Docs search, examples, and AI coding agent setup"],
	[Page.NEWS, "News", "Latest news from Blazium Engine & Blazium Games"],
]

enum AccountMenu { DASHBOARD, SETTINGS, SIGN_OUT }

@onready var header_row: HBoxContainer = %HeaderRow
@onready var brand_label: Label = %BrandLabel
@onready var nav_bar: HBoxContainer = %NavBar
@onready var right_bar: HBoxContainer = %RightBar
@onready var pages: TabContainer = %Pages
@onready var status_label: Label = %StatusLabel
@onready var projects_view: Control = %ProjectsView
@onready var templates_view: Control = %TemplatesView
@onready var editors_view: Control = %EditorsView
@onready var news_view: Control = %NewsView
@onready var settings_view: Control = %SettingsView
@onready var discord_button: Button = %DiscordButton

var current_page: int = Page.PROJECTS

var _nav_buttons: Dictionary = {} # page -> Button
var _nav_group := ButtonGroup.new()
var _more_btn: MenuButton = null
var _nav_dashboard: Button = null
var _nav_settings: Button = null
var _account_btn: Button = null
var _account_menu: PopupMenu = null
var _downloads_btn: Button = null
var _dashboard_view: VBoxContainer = null
var _learn_view: VBoxContainer = null
var _addons_view: VBoxContainer = null
var _connect_wizard: ConfirmationDialog = null
var _bug_dialog: BugReportDialogScript = null
var _data_question: ConfirmationDialog = null
var _layout_queued := false


func _ready() -> void:
	if HubSelfTest != null and HubSelfTest.active:
		return
	# The package runs this once to write a file. It must not load news, templates or updates.
	if HubRemoteSecret.ensure_only:
		return
	_setup_extended_pages()
	_build_header()
	if projects_view.has_signal("browse_templates_requested"):
		projects_view.browse_templates_requested.connect(select_page.bind(Page.TEMPLATES))
	if projects_view.has_signal("connect_games_requested"):
		projects_view.connect_games_requested.connect(_on_connect_games_requested)
	if projects_view.has_signal("manage_editors_requested"):
		projects_view.manage_editors_requested.connect(select_page.bind(Page.EDITORS))
	if projects_view.has_signal("publish_project_requested"):
		projects_view.publish_project_requested.connect(_on_publish_project_requested)
	if settings_view.has_signal("report_bug_requested"):
		settings_view.report_bug_requested.connect(func():
			if _bug_dialog:
				_bug_dialog.open_dialog())
	if templates_view.has_signal("show_projects_requested"):
		templates_view.show_projects_requested.connect(select_page.bind(Page.PROJECTS))
	discord_button.pressed.connect(OS.shell_open.bind("https://discord.gg/XHUTvnxhDR"))
	if HubState:
		HubState.error_message.connect(_on_error)
		HubState.refreshed.connect(_on_refreshed)
	if UriRouter:
		UriRouter.toast.connect(_on_error)
	if HubUpdates:
		HubUpdates.status_changed.connect(_on_error)
	var sess := get_node_or_null("/root/HubSession")
	if sess != null:
		if sess.has_signal("authenticated"):
			sess.authenticated.connect(func(_p): _refresh_account_button())
		if sess.has_signal("signed_out"):
			sess.signed_out.connect(_refresh_account_button)
	var dls := get_node_or_null("/root/HubDownloads")
	if dls != null and dls.has_signal("queue_changed"):
		dls.queue_changed.connect(_refresh_downloads_button)
	_refresh_account_button()
	_refresh_downloads_button()
	resized.connect(_queue_header_layout)
	# Everything you can click shows the hand cursor, including controls built later.
	get_tree().node_added.connect(_use_hand_cursor)
	for n in find_children("*", "BaseButton", true, false):
		_use_hand_cursor(n)
	select_page(Page.PROJECTS)
	call_deferred("_initial_refresh")
	if not _is_demo():
		call_deferred("_maybe_show_data_collection_prompt")
	DisplayServer.window_set_min_size(Vector2i(800, 520))
	get_window().title = "Blazium Hub"
	Locale.capture_window_titles(get_tree().root)
	# Templates and news load quietly in the background so their pages open instantly.
	if templates_view.has_method("preload_in_background"):
		templates_view.call_deferred("preload_in_background")
	if news_view.has_method("preload_in_background"):
		news_view.call_deferred("preload_in_background")
	if _is_demo():
		status_label.text = "Demo mode: dummy data, nothing is installed, launched, or uploaded"
		var demo := get_node_or_null("/root/HubDemo")
		if demo != null and not str(demo.audit_dir).is_empty():
			var audit: Node = DemoAuditScript.new()
			add_child(audit)
			audit.call_deferred("run", self, str(demo.audit_dir))
		elif demo != null and not str(demo.tour_dir).is_empty():
			var tour: Node = DemoTourScript.new()
			add_child(tour)
			tour.call_deferred("run", self, str(demo.tour_dir))
		elif demo != null and not str(demo.showcase).is_empty():
			var show: Node = DemoShowcaseScript.new()
			add_child(show)
			show.call_deferred("run", self, str(demo.showcase))


static func _use_hand_cursor(n: Node) -> void:
	if n is BaseButton and (n as Control).mouse_default_cursor_shape == Control.CURSOR_ARROW:
		(n as Control).mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _is_demo() -> bool:
	var demo := get_node_or_null("/root/HubDemo")
	return demo != null and demo.active


func _setup_extended_pages() -> void:
	_dashboard_view = DashboardViewScript.new()
	_dashboard_view.name = "DashboardView"
	_dashboard_view.connect_games_requested.connect(_on_connect_games_requested)
	pages.add_child(_dashboard_view)

	_learn_view = LearnViewScript.new()
	_learn_view.name = "LearnView"
	pages.add_child(_learn_view)

	_addons_view = AddonsViewScript.new()
	_addons_view.name = "AddonsView"
	pages.add_child(_addons_view)

	_connect_wizard = ConnectGamesWizardScript.new()
	add_child(_connect_wizard)
	_bug_dialog = BugReportDialogScript.new()
	_bug_dialog.sent.connect(_on_error)
	add_child(_bug_dialog)


# --- Header ---------------------------------------------------------------

func _build_header() -> void:
	for item in NAV_ITEMS:
		var b := _make_nav_btn(str(item[1]), str(item[2]))
		b.pressed.connect(select_page.bind(int(item[0])))
		nav_bar.add_child(b)
		_nav_buttons[int(item[0])] = b

	_more_btn = MenuButton.new()
	_more_btn.text = "More"
	_more_btn.tooltip_text = "More pages"
	_more_btn.icon = CHEVRON_ICON
	_more_btn.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_nav_button(_more_btn)
	_more_btn.get_popup().id_pressed.connect(func(page_id: int): select_page(page_id))
	_more_btn.visible = false
	nav_bar.add_child(_more_btn)

	var language_picker := Locale.make_picker()
	right_bar.add_child(language_picker)
	Locale.locale_changed.connect(func (_code: String) -> void: _queue_header_layout())

	_downloads_btn = Button.new()
	_downloads_btn.text = "Downloads (0)"
	_downloads_btn.tooltip_text = "Editor downloads in progress"
	_downloads_btn.visible = false
	_downloads_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_downloads_btn.pressed.connect(select_page.bind(Page.EDITORS))
	right_bar.add_child(_downloads_btn)

	_nav_dashboard = Button.new()
	_nav_dashboard.text = "Dashboard"
	_nav_dashboard.tooltip_text = "Blazium Games: publish, builds, crashes, bug reports, and analytics"
	_nav_dashboard.toggle_mode = true
	_nav_dashboard.button_group = _nav_group
	_nav_dashboard.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_nav_dashboard.pressed.connect(select_page.bind(Page.DASHBOARD))
	right_bar.add_child(_nav_dashboard)

	_account_btn = Button.new()
	_account_btn.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_account_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_account_btn.pressed.connect(_on_account_btn_pressed)
	right_bar.add_child(_account_btn)
	_account_menu = PopupMenu.new()
	_account_menu.add_item("Developer Dashboard", AccountMenu.DASHBOARD)
	_account_menu.add_item("Account settings", AccountMenu.SETTINGS)
	_account_menu.add_separator()
	_account_menu.add_item("Sign out", AccountMenu.SIGN_OUT)
	_account_menu.id_pressed.connect(_on_account_menu)
	add_child(_account_menu)

	_nav_settings = Button.new()
	_nav_settings.icon = SETTINGS_ICON
	_nav_settings.tooltip_text = "Settings: Hub preferences, privacy, updates, and the activity log"
	_nav_settings.toggle_mode = true
	_nav_settings.button_group = _nav_group
	_nav_settings.flat = true
	_nav_settings.expand_icon = false
	_nav_settings.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_nav_settings.pressed.connect(select_page.bind(Page.SETTINGS))
	right_bar.add_child(_nav_settings)
	_queue_header_layout()


func _make_nav_btn(label: String, tip: String) -> Button:
	var b := Button.new()
	b.text = label
	b.tooltip_text = tip
	b.toggle_mode = true
	b.button_group = _nav_group
	_style_nav_button(b)
	return b


func _style_nav_button(b: Button) -> void:
	# Not flat: flat buttons skip their styleboxes, and the underline is one.
	b.flat = false
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", NAV_FONT)
	b.add_theme_font_size_override("font_size", NAV_FONT_SIZE)
	b.add_theme_color_override("font_color", COLOR_NAV)
	b.add_theme_color_override("font_hover_color", COLOR_ACCENT)
	b.add_theme_color_override("font_focus_color", COLOR_NAV)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	var idle := StyleBoxFlat.new()
	idle.draw_center = false
	idle.content_margin_left = 10
	idle.content_margin_right = 10
	idle.content_margin_top = 4
	idle.content_margin_bottom = 6
	var hover := idle.duplicate() as StyleBoxFlat
	hover.draw_center = true
	hover.bg_color = Color(1, 1, 1, 0.06)
	hover.set_corner_radius_all(8)
	var pressed := idle.duplicate() as StyleBoxFlat
	pressed.border_width_bottom = 3
	pressed.border_color = COLOR_ACCENT
	var focus := idle.duplicate() as StyleBoxFlat
	focus.set_border_width_all(1)
	focus.border_color = Color(1, 1, 1, 0.5)
	focus.set_corner_radius_all(8)
	b.add_theme_stylebox_override("normal", idle)
	b.add_theme_stylebox_override("disabled", idle)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("focus", focus)


func _queue_header_layout() -> void:
	if _layout_queued:
		return
	_layout_queued = true
	call_deferred("_layout_header")


## Keeps the header on one line: drop the brand text first, then move the
## lowest-priority pages into "More" until everything fits.
func _layout_header() -> void:
	_layout_queued = false
	if header_row == null or _more_btn == null:
		return
	# The row itself grows to its minimum width, so measure the window instead.
	var header := header_row.get_parent() as MarginContainer
	var avail := size.x - float(header.get_theme_constant("margin_left") + header.get_theme_constant("margin_right"))
	if avail <= 0.0:
		return
	var sep := float(header_row.get_theme_constant("separation"))
	var nav_sep := float(nav_bar.get_theme_constant("separation"))
	var fixed := 0.0
	var visible_fixed := 0
	for c in header_row.get_children():
		if c == nav_bar or c == brand_label or not (c is Control) or not c.visible:
			continue
		fixed += (c as Control).get_combined_minimum_size().x
		visible_fixed += 1
	fixed += right_bar.get_combined_minimum_size().x if right_bar.visible else 0.0
	fixed += sep * float(visible_fixed + 1)
	var widths: Array[float] = []
	var all_w := 0.0
	for item in NAV_ITEMS:
		var w := (_nav_buttons[int(item[0])] as Button).get_combined_minimum_size().x
		widths.append(w)
		all_w += w + nav_sep
	var brand_w := brand_label.get_combined_minimum_size().x + sep
	var more_w := _more_btn.get_combined_minimum_size().x + nav_sep
	var show_brand := fixed + brand_w + all_w <= avail
	var room := avail - fixed - (brand_w if show_brand else 0.0)
	var keep := NAV_ITEMS.size()
	if all_w > room:
		keep = 0
		var used := more_w
		for i in NAV_ITEMS.size():
			if used + widths[i] + nav_sep > room:
				break
			used += widths[i] + nav_sep
			keep += 1
		keep = maxi(keep, 1)
	brand_label.visible = show_brand
	var popup := _more_btn.get_popup()
	popup.clear()
	for i in NAV_ITEMS.size():
		var page_id := int(NAV_ITEMS[i][0])
		var b: Button = _nav_buttons[page_id]
		b.visible = i < keep
		if i >= keep:
			popup.add_radio_check_item(str(NAV_ITEMS[i][1]), page_id)
			popup.set_item_checked(popup.get_item_count() - 1, page_id == current_page)
	_more_btn.visible = keep < NAV_ITEMS.size()
	_sync_more_button()


func _sync_more_button() -> void:
	if _more_btn == null:
		return
	var hidden_current := false
	var popup := _more_btn.get_popup()
	for i in popup.get_item_count():
		var page_id := popup.get_item_id(i)
		popup.set_item_checked(i, page_id == current_page)
		if page_id == current_page:
			hidden_current = true
	_more_btn.text = "More"
	for item in NAV_ITEMS:
		if hidden_current and int(item[0]) == current_page:
			_more_btn.text = str(item[1])
	_more_btn.add_theme_color_override("font_color", Color.WHITE if hidden_current else COLOR_NAV)


func _refresh_account_button() -> void:
	if _account_btn == null:
		return
	var sess := get_node_or_null("/root/HubSession")
	if sess != null and sess.is_authenticated():
		var disp := str(sess.profile.get("display_name", ""))
		if disp.is_empty():
			disp = str(sess.profile.get("username", "Account"))
		if disp.length() > ACCOUNT_NAME_MAX:
			disp = disp.substr(0, ACCOUNT_NAME_MAX - 1) + "…"
		_account_btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_account_btn.text = disp
		_account_btn.icon = CHEVRON_ICON
		_account_btn.theme_type_variation = &""
		_account_btn.tooltip_text = "Signed in to Blazium Games"
	else:
		_account_btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT
		_account_btn.text = "Sign in"
		_account_btn.icon = null
		_account_btn.theme_type_variation = &"FilledButton"
		_account_btn.tooltip_text = "Sign in to Blazium Games to publish and see your Developer Dashboard"
	_queue_header_layout()


func _refresh_downloads_button() -> void:
	if _downloads_btn == null:
		return
	var dls := get_node_or_null("/root/HubDownloads")
	var cnt: int = dls.active_count() if dls != null else 0
	_downloads_btn.visible = cnt > 0
	_downloads_btn.text = Locale.fmt("Downloads (%d)", [cnt])
	_queue_header_layout()


func _on_account_btn_pressed() -> void:
	var sess := get_node_or_null("/root/HubSession")
	if sess != null and sess.is_authenticated():
		var r := _account_btn.get_global_rect()
		_account_menu.reset_size()
		var pos := Vector2(r.end.x - _account_menu.size.x, r.end.y + 4)
		_account_menu.popup_on_parent(Rect2i(Vector2i(pos), Vector2i.ZERO))
		return
	# Signed out: the Dashboard page carries the sign-in flow and its progress.
	select_page(Page.DASHBOARD)
	if _dashboard_view != null and _dashboard_view.has_method("start_sign_in"):
		_dashboard_view.start_sign_in()


func _on_account_menu(id: int) -> void:
	match id:
		AccountMenu.DASHBOARD:
			select_page(Page.DASHBOARD)
		AccountMenu.SETTINGS:
			select_page(Page.SETTINGS)
		AccountMenu.SIGN_OUT:
			var sess := get_node_or_null("/root/HubSession")
			if sess != null:
				sess.clear_session(false)
			status_label.text = "Signed out of Blazium Games"


func _on_connect_games_requested(project_path: String) -> void:
	if _connect_wizard != null:
		_connect_wizard.open_for_project(project_path)


func _on_publish_project_requested(project_path: String) -> void:
	select_page(Page.DASHBOARD)
	if _dashboard_view != null:
		_dashboard_view.show_publish(project_path)


func _maybe_show_data_collection_prompt() -> void:
	if HubSettings.data_collection_decided or HubSettings.telemetry_restricted:
		return
	var prompt: ConfirmationDialog = DATA_COLLECTION_PROMPT.instantiate()
	add_child(prompt)
	_data_question = prompt
	prompt.consent_given.connect(_on_data_collection_consent)


func _on_data_collection_consent(enabled: bool, crash_reports: bool) -> void:
	HubSettings.set_data_collection_enabled(enabled)
	HubSettings.set_crash_reports_allowed(crash_reports)
	if HubLog:
		HubLog.append("Data collection %s" % ("enabled" if enabled else "disabled"))


func select_page(idx: int) -> void:
	current_page = idx
	pages.current_tab = idx
	for page_id in _nav_buttons:
		(_nav_buttons[page_id] as Button).set_pressed_no_signal(page_id == idx)
	if _nav_dashboard:
		_nav_dashboard.set_pressed_no_signal(idx == Page.DASHBOARD)
	if _nav_settings:
		_nav_settings.set_pressed_no_signal(idx == Page.SETTINGS)
	_sync_more_button()
	if idx == Page.PROJECTS and projects_view.has_method("reload"):
		projects_view.reload()
	if idx == Page.TEMPLATES and templates_view and templates_view.has_method("ensure_loaded"):
		templates_view.ensure_loaded()
	if idx == Page.NEWS and news_view and news_view.has_method("ensure_loaded"):
		news_view.ensure_loaded()
	if idx == Page.DASHBOARD and _dashboard_view and _dashboard_view.has_method("on_shown"):
		_dashboard_view.on_shown()
	if idx == Page.LEARN and _learn_view and _learn_view.has_method("reload"):
		_learn_view.reload()
	if idx == Page.ADDONS and _addons_view and _addons_view.has_method("reload"):
		_addons_view.reload()


## Kept for older callers (tray menu, URI router).
func _select_tab(idx: int) -> void:
	select_page(idx)


func _initial_refresh() -> void:
	status_label.text = "Loading your projects and editors…"
	HubState.refresh_all()
	if SystemTray and SystemTray.has_method("refresh_menu"):
		SystemTray.refresh_menu()
	status_label.text = "Demo mode: dummy data, nothing is installed, launched, or uploaded" if _is_demo() else "Ready"
	call_deferred("_launch_update_check")


func _launch_update_check() -> void:
	if HubUpdates:
		HubUpdates.check_after_question(_data_question)


func _on_error(msg: String) -> void:
	if HubLog and not msg.is_empty():
		HubLog.append(msg)
	if msg.is_empty():
		return
	# Raw CLI / HTTP errors get plain wording; ordinary progress lines pass through.
	status_label.text = HubText.friendly_error(msg)


func _on_refreshed() -> void:
	if projects_view.has_method("reload"):
		projects_view.reload()
	if editors_view.has_method("reload_installed"):
		editors_view.reload_installed()
	if SystemTray and SystemTray.has_method("refresh_menu"):
		SystemTray.refresh_menu()
	status_label.text = "Demo mode: dummy data" if _is_demo() else "Ready"
