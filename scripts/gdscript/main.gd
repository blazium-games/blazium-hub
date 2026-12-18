extends Control

const DATA_COLLECTION_PROMPT := preload("res://scenes/views/data_collection_prompt.tscn")
const HubText := preload("res://scripts/gdscript/hub_text.gd")
const PublishViewScript := preload("res://scripts/gdscript/publish_view.gd")
const DashboardViewScript := preload("res://scripts/gdscript/dashboard_view.gd")
const LearnViewScript := preload("res://scripts/gdscript/learn_view.gd")
const AddonsViewScript := preload("res://scripts/gdscript/addons_view.gd")
const ConnectGamesWizardScript := preload("res://scripts/gdscript/connect_games_wizard.gd")
const BugReportDialogScript := preload("res://scripts/gdscript/bug_report_dialog.gd")

enum Page { PROJECTS, TEMPLATES, EDITORS, NEWS, SETTINGS, PUBLISH, DASHBOARD, LEARN, ADDONS }

@onready var nav_projects: Button = %NavProjects
@onready var nav_templates: Button = %NavTemplates
@onready var nav_editors: Button = %NavEditors
@onready var nav_news: Button = %NavNews
@onready var nav_settings: Button = %NavSettings
@onready var pages: TabContainer = %Pages
@onready var status_label: Label = %StatusLabel
@onready var projects_view: Control = %ProjectsView
@onready var templates_view: Control = %TemplatesView
@onready var editors_view: Control = %EditorsView
@onready var news_view: Control = %NewsView
@onready var settings_view: Control = %SettingsView
@onready var discord_button: Button = %DiscordButton

var _nav_publish: Button = null
var _nav_dashboard: Button = null
var _nav_learn: Button = null
var _nav_addons: Button = null
var _account_btn: Button = null
var _downloads_btn: Button = null
var _publish_view: VBoxContainer = null
var _dashboard_view: VBoxContainer = null
var _learn_view: VBoxContainer = null
var _addons_view: VBoxContainer = null
var _connect_wizard: ConfirmationDialog = null
var _bug_dialog: ConfirmationDialog = null


func _ready() -> void:
	if HubSelfTest != null and HubSelfTest.active:
		return
	nav_projects.pressed.connect(_select_tab.bind(Page.PROJECTS))
	nav_templates.pressed.connect(_select_tab.bind(Page.TEMPLATES))
	nav_editors.pressed.connect(_select_tab.bind(Page.EDITORS))
	nav_news.pressed.connect(_select_tab.bind(Page.NEWS))
	nav_settings.pressed.connect(_select_tab.bind(Page.SETTINGS))
	nav_projects.tooltip_text = "Your projects: open, run, or add new ones"
	nav_templates.tooltip_text = "Start a new project from a ready-made template"
	nav_editors.tooltip_text = "Install and remove Blazium editor versions"
	nav_news.tooltip_text = "Latest news from Blazium Engine & Blazium Games"
	nav_settings.tooltip_text = "Hub preferences, privacy, updates, and the activity log"
	_setup_extended_pages()
	if projects_view.has_signal("browse_templates_requested"):
		projects_view.browse_templates_requested.connect(_select_tab.bind(Page.TEMPLATES))
	if projects_view.has_signal("connect_games_requested"):
		projects_view.connect_games_requested.connect(_on_connect_games_requested)
	if projects_view.has_signal("publish_project_requested"):
		projects_view.publish_project_requested.connect(_on_publish_project_requested)
	if settings_view.has_signal("report_bug_requested"):
		settings_view.report_bug_requested.connect(func():
			if _bug_dialog:
				_bug_dialog.open_dialog())
	if templates_view.has_signal("show_projects_requested"):
		templates_view.show_projects_requested.connect(_select_tab.bind(Page.PROJECTS))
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
	_select_tab(Page.PROJECTS)
	call_deferred("_initial_refresh")
	call_deferred("_maybe_show_data_collection_prompt")
	DisplayServer.window_set_min_size(Vector2i(800, 520))


func _setup_extended_pages() -> void:
	_publish_view = PublishViewScript.new()
	_publish_view.name = "PublishView"
	_publish_view.connect_games_requested.connect(_on_connect_games_requested)
	pages.add_child(_publish_view)

	_dashboard_view = DashboardViewScript.new()
	_dashboard_view.name = "DashboardView"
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
	add_child(_bug_dialog)

	var nav_parent := nav_settings.get_parent()
	if nav_parent != null:
		_nav_publish = _make_nav_btn("Publish", "Export and publish to Blazium Games, Steam, or itch.io", Page.PUBLISH)
		_nav_dashboard = _make_nav_btn("Dashboard", "Blazium Games Developer Dashboard (crashes, bugs, analytics)", Page.DASHBOARD)
		_nav_learn = _make_nav_btn("Learn & AI", "Docs search, examples, and AI coding agent setup", Page.LEARN)
		_nav_addons = _make_nav_btn("Add-ons", "Browse and install Blazium & community add-ons", Page.ADDONS)
		for b in [_nav_publish, _nav_dashboard, _nav_learn, _nav_addons]:
			nav_parent.add_child(b)
		_downloads_btn = Button.new()
		_downloads_btn.text = "Downloads (0)"
		_downloads_btn.visible = false
		_downloads_btn.pressed.connect(func(): _select_tab(Page.EDITORS))
		nav_parent.add_child(_downloads_btn)
		_account_btn = Button.new()
		_account_btn.text = "Sign In"
		_account_btn.pressed.connect(_on_account_btn_pressed)
		nav_parent.add_child(_account_btn)


func _make_nav_btn(label: String, tip: String, page_idx: int) -> Button:
	var b := Button.new()
	b.text = label
	b.tooltip_text = tip
	b.toggle_mode = true
	b.pressed.connect(_select_tab.bind(page_idx))
	return b


func _refresh_account_button() -> void:
	if _account_btn == null:
		return
	var sess := get_node_or_null("/root/HubSession")
	if sess != null and sess.is_authenticated():
		var disp := str(sess.profile.get("display_name", sess.profile.get("username", "Account")))
		_account_btn.text = disp if not disp.is_empty() else "Account"
		_account_btn.tooltip_text = "Signed in to Blazium Games (click to manage in Settings)"
	else:
		_account_btn.text = "Sign In"
		_account_btn.tooltip_text = "Sign in to Blazium Games via WebSocket login"


func _refresh_downloads_button() -> void:
	if _downloads_btn == null:
		return
	var dls := get_node_or_null("/root/HubDownloads")
	var cnt: int = dls.active_count() if dls != null else 0
	_downloads_btn.visible = cnt > 0
	_downloads_btn.text = "Downloads (%d)" % cnt


func _on_account_btn_pressed() -> void:
	var sess := get_node_or_null("/root/HubSession")
	if sess != null and not sess.is_authenticated():
		status_label.text = "Opening Blazium Games sign-in…"
		sess.start_login()
	else:
		_select_tab(Page.SETTINGS)


func _on_connect_games_requested(project_path: String) -> void:
	if _connect_wizard != null:
		_connect_wizard.open_for_project(project_path)


func _on_publish_project_requested(project_path: String) -> void:
	_select_tab(Page.PUBLISH)
	if _publish_view != null:
		_publish_view.reload(project_path)


func _maybe_show_data_collection_prompt() -> void:
	if HubSettings.data_collection_decided:
		return
	var prompt: ConfirmationDialog = DATA_COLLECTION_PROMPT.instantiate()
	add_child(prompt)
	prompt.consent_given.connect(_on_data_collection_consent)
	prompt.set_anonymous(HubSettings.data_collection_anonymous)


func _on_data_collection_consent(enabled: bool, anonymous: bool) -> void:
	HubSettings.set_data_collection_enabled(enabled)
	HubSettings.set_data_collection_anonymous(anonymous)
	if HubLog:
		HubLog.append("Data collection %s" % ("enabled" if enabled else "disabled"))
		if enabled:
			HubLog.append("Data collection %s" % ("anonymous" if anonymous else "identified"))


func _select_tab(idx: int) -> void:
	pages.current_tab = idx
	nav_projects.set_pressed_no_signal(idx == Page.PROJECTS)
	nav_templates.set_pressed_no_signal(idx == Page.TEMPLATES)
	nav_editors.set_pressed_no_signal(idx == Page.EDITORS)
	nav_news.set_pressed_no_signal(idx == Page.NEWS)
	nav_settings.set_pressed_no_signal(idx == Page.SETTINGS)
	if _nav_publish:
		_nav_publish.set_pressed_no_signal(idx == Page.PUBLISH)
	if _nav_dashboard:
		_nav_dashboard.set_pressed_no_signal(idx == Page.DASHBOARD)
	if _nav_learn:
		_nav_learn.set_pressed_no_signal(idx == Page.LEARN)
	if _nav_addons:
		_nav_addons.set_pressed_no_signal(idx == Page.ADDONS)
	if idx == Page.PROJECTS and projects_view.has_method("reload"):
		projects_view.reload()
	if idx == Page.TEMPLATES and templates_view and templates_view.has_method("ensure_loaded"):
		templates_view.ensure_loaded()
	if idx == Page.NEWS and news_view and news_view.has_method("ensure_loaded"):
		news_view.ensure_loaded()
	if idx == Page.PUBLISH and _publish_view and _publish_view.has_method("reload"):
		_publish_view.reload()
	if idx == Page.DASHBOARD and _dashboard_view and _dashboard_view.has_method("reload"):
		_dashboard_view.reload()
	if idx == Page.LEARN and _learn_view and _learn_view.has_method("reload"):
		_learn_view.reload()
	if idx == Page.ADDONS and _addons_view and _addons_view.has_method("reload"):
		_addons_view.reload()


func _initial_refresh() -> void:
	status_label.text = "Loading your projects and editors…"
	HubState.refresh_all()
	if SystemTray and SystemTray.has_method("refresh_menu"):
		SystemTray.refresh_menu()
	status_label.text = "Ready"
	call_deferred("_launch_update_check")


func _launch_update_check() -> void:
	if HubUpdates:
		HubUpdates.check_and_prompt(false)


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
	status_label.text = "Ready"
