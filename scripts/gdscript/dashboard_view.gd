extends VBoxContainer
## Blazium Games Developer Dashboard. Everything here needs a Blazium Games
## sign-in, so a signed-out Hub only sees the sign-in card.
##
## Sections (left sidebar):
## - Overview: channels, recent builds, store-listing checks
## - Publish: export + chauffeur upload, scans, promote/rollback, Steam & itch.io
## - Crashes: crash groups; click one to open it in its own window
## - Bug Tickets: player reports; click one to open it in its own window
##   (log, screenshot, mark fixed/closed/open). Any number can be open at once.
## - Analytics: headline numbers and a chart by day (dashboard_numbers.gd), custom events and their results, achievements, stats

signal connect_games_requested(project_path: String)

const PublishViewScript := preload("res://scripts/gdscript/publish_view.gd")
const DetailWindowScript := preload("res://scripts/gdscript/dashboard_detail_window.gd")
const Numbers := preload("res://scripts/gdscript/dashboard_numbers.gd")
const DayChart := preload("res://scripts/gdscript/dashboard_day_chart.gd")
const ICON := preload("res://small_icon.svg")
const HEADER_FONT := preload("res://assets/DMSans-ExtraBold.ttf")

const COLOR_CARD := Color(0.164706, 0.0784314, 0.207843, 0.85)
const COLOR_ACCENT := Color(0.678431, 0.254902, 0.870588, 1)
const COLOR_MUTED := Color(1, 1, 1, 0.65)
const SIDEBAR_WIDTH := 168.0

enum Section { OVERVIEW, PUBLISH, CRASHES, BUGS, ANALYTICS }
const SECTIONS := [
	[Section.OVERVIEW, "Overview"],
	[Section.PUBLISH, "Publish"],
	[Section.CRASHES, "Crashes"],
	[Section.BUGS, "Bug Tickets"],
	[Section.ANALYTICS, "Analytics"],
]
const WEB_LINKS := [
	["Web Dashboard", "https://blazium.games/dashboard"],
	["Deploy Keys", "https://blazium.games/dashboard/deploy-keys"],
	["Payouts", "https://blazium.games/dashboard/earnings"],
]

var _games: Array = []
var _game_uid: String = ""
var _bug_rows: Array = []
var _crash_rows: Array = []
var _crash_next := ""
var _crash_total := 0
var _crash_failed := false
var _crash_more: Button
var _game_request := 0
var _bug_filter: String = "open"
var _detail_windows: Dictionary = {} # window key -> Window
var _next_window_offset := 0
var _section: int = Section.OVERVIEW
var _loaded_for: String = ""
var _pending_publish_project: String = ""

# Sign-in gate
var _gate: CenterContainer
var _gate_body: Label
var _gate_code: Label
var _gate_btn: Button
var _gate_cancel: Button

# Signed-in content
var _content: HBoxContainer
var _profile_label: Label
var _section_buttons: Dictionary = {}
var _game_row: HFlowContainer
var _game_option: OptionButton
var _status_label: Label
var _step_row: HBoxContainer
var _step_label: Label
var _sections: TabContainer
var _publish_view: VBoxContainer

var _tiles: HFlowContainer
var _channels_tree: Tree
var _builds_tree: Tree
var _lint_label: Label
var _crashes_tree: Tree
var _crash_search: LineEdit
var _crash_count_label: Label
var _bugs_tree: Tree
var _bug_search: LineEdit
var _bug_filter_buttons: Dictionary = {}
var _bug_count_label: Label
var _analytics_tiles: HFlowContainer
var _numbers_label: Label
var _numbers_open_btn: Button
var _day_option: OptionButton
var _day_chart: DayChart
var _number_rows: Array = []
var _levels_summary_label: Label
var _levels_open_btn: Button
var _levels_tree: Tree
var _economy_alert_label: Label
var _economy_tree: Tree
var _events_note: Label
var _events_tree: Tree
var _event_title: Label
var _event_note: Label
var _event_builds_tree: Tree
var _event_days_tree: Tree
var _event_shown := ""
var _achievements_tree: Tree
var _stats_tree: Tree


func _ready() -> void:
	if HubSelfTest != null and HubSelfTest.active:
		return
	add_theme_constant_override("separation", 0)
	_build_gate()
	_build_content()
	var sess := _session()
	if sess != null:
		sess.authenticated.connect(func(_p): _refresh_gate())
		sess.signed_out.connect(_refresh_gate)
		sess.login_state_changed.connect(func(_s, _e): _refresh_gate())
		sess.session_expired.connect(_refresh_gate)
		sess.account_step_changed.connect(_on_account_step)
	_refresh_gate()


func _session() -> Node:
	return get_node_or_null("/root/HubSession")


func is_signed_in() -> bool:
	var sess := _session()
	return sess != null and sess.is_authenticated()


## Called by main whenever the Dashboard page is shown.
func on_shown() -> void:
	_refresh_gate()


func start_sign_in() -> void:
	var sess := _session()
	if sess != null and not sess.is_authenticated() and int(sess.login_state) not in [1, 2, 3]:
		sess.start_login()
	_refresh_gate()


func show_publish(project_path: String) -> void:
	_pending_publish_project = project_path
	_select_section(Section.PUBLISH)
	_refresh_gate()


# --- Sign-in gate ----------------------------------------------------------

func _build_gate() -> void:
	_gate = CenterContainer.new()
	_gate.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_gate)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(420, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_CARD
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(28)
	sb.border_color = Color(COLOR_ACCENT, 0.35)
	sb.set_border_width_all(1)
	card.add_theme_stylebox_override("panel", sb)
	_gate.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	card.add_child(col)
	var icon := TextureRect.new()
	icon.texture = ICON
	icon.custom_minimum_size = Vector2(48, 48)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	col.add_child(icon)
	var title := Label.new()
	title.text = "Sign in to Blazium Games"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", HEADER_FONT)
	title.add_theme_font_size_override("font_size", 24)
	col.add_child(title)
	_gate_body = Label.new()
	_gate_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gate_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gate_body.custom_minimum_size = Vector2(360, 0)
	_gate_body.add_theme_color_override("font_color", COLOR_MUTED)
	col.add_child(_gate_body)
	_gate_code = Label.new()
	_gate_code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gate_code.add_theme_font_override("font", HEADER_FONT)
	_gate_code.add_theme_font_size_override("font_size", 22)
	_gate_code.add_theme_color_override("font_color", COLOR_ACCENT)
	_gate_code.visible = false
	col.add_child(_gate_code)
	_gate_btn = Button.new()
	_gate_btn.theme_type_variation = &"FilledButton"
	_gate_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_gate_btn.pressed.connect(start_sign_in)
	col.add_child(_gate_btn)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	_gate_cancel = Button.new()
	_gate_cancel.text = "Cancel"
	_gate_cancel.flat = true
	_gate_cancel.pressed.connect(func():
		var sess := _session()
		if sess != null:
			sess.cancel_login()
		_refresh_gate())
	row.add_child(_gate_cancel)
	var create := LinkButton.new()
	create.text = "New to Blazium Games? Create an account"
	create.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
	create.pressed.connect(func():
		var sess := _session()
		if sess != null:
			sess.open_external_url("https://blazium.games/register"))
	row.add_child(create)


func _refresh_gate() -> void:
	if _gate == null:
		return
	var signed_in := is_signed_in()
	_gate.visible = not signed_in
	_content.visible = signed_in
	if signed_in:
		var sess := _session()
		var disp := str(sess.profile.get("display_name", ""))
		if disp.is_empty():
			disp = str(sess.profile.get("username", "Developer"))
		_profile_label.text = disp + (" (offline)" if bool(sess.get("offline_mode")) else "")
		if _games.is_empty() and _loaded_for != "loading":
			reload()
		if _section == Section.PUBLISH:
			_publish_view.reload(_pending_publish_project)
			_pending_publish_project = ""
		return
	close_detail_windows()
	_games.clear()
	_game_request += 1
	_loaded_for = ""
	var sess := _session()
	var state: int = int(sess.login_state) if sess != null else 0
	_gate_code.visible = false
	_gate_cancel.visible = state in [1, 2, 3]
	_gate_btn.disabled = state in [1, 2, 3]
	match state:
		1:
			_gate_body.text = "Connecting to Blazium Games…"
			_gate_btn.text = "Waiting for sign-in…"
		2:
			_gate_body.text = "Finish signing in in your browser. If it didn't open, use Sign in again."
			if sess != null and not str(sess.login_code).is_empty():
				_gate_code.text = str(sess.login_code)
				_gate_code.visible = true
			_gate_btn.text = "Waiting for your browser…"
		3:
			_gate_body.text = str(sess.login_notice) if sess != null else ""
			_gate_btn.text = "Waiting for your browser…"
		5:
			_gate_body.text = Locale.fmt("Sign-in didn't finish: %s", [(str(sess.login_error) if sess != null else "")])
			_gate_btn.text = "Try again"
		_:
			_gate_body.text = "Your Developer Dashboard lives on Blazium Games: publish builds, follow crashes and player bug reports, and see how your games are doing."
			_gate_btn.text = "Sign in"


# --- Signed-in layout ------------------------------------------------------

func _build_content() -> void:
	_content = HBoxContainer.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 14)
	add_child(_content)

	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(SIDEBAR_WIDTH, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_CARD
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(10)
	side.add_theme_stylebox_override("panel", sb)
	_content.add_child(side)
	# Scrolls on short windows so the sidebar never sets the page height.
	var side_scroll := ScrollContainer.new()
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(side_scroll)
	var side_col := VBoxContainer.new()
	side_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_col.add_theme_constant_override("separation", 4)
	side_scroll.add_child(side_col)
	var signed := Label.new()
	signed.text = "Signed in as"
	signed.add_theme_font_size_override("font_size", 12)
	signed.add_theme_color_override("font_color", COLOR_MUTED)
	side_col.add_child(signed)
	_profile_label = Label.new()
	_profile_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_profile_label.clip_text = true
	_profile_label.add_theme_font_override("font", HEADER_FONT)
	side_col.add_child(_profile_label)
	side_col.add_child(_spacer(6))
	var group := ButtonGroup.new()
	for s in SECTIONS:
		var b := Button.new()
		b.text = str(s[1])
		b.toggle_mode = true
		b.button_group = group
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(_select_section.bind(int(s[0])))
		side_col.add_child(b)
		_section_buttons[int(s[0])] = b
	side_col.add_child(_spacer(8))
	var web := Label.new()
	web.text = "Open on the website"
	web.add_theme_font_size_override("font_size", 12)
	web.add_theme_color_override("font_color", COLOR_MUTED)
	side_col.add_child(web)
	for link_def in WEB_LINKS:
		var lb := LinkButton.new()
		lb.text = str(link_def[0])
		lb.underline = LinkButton.UNDERLINE_MODE_ALWAYS
		lb.tooltip_text = Locale.fmt("Opens %s in your browser", [str(link_def[1])])
		var target_url: String = link_def[1]
		lb.pressed.connect(func():
			var sess := _session()
			if sess != null:
				sess.open_external_url(target_url))
		side_col.add_child(lb)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_col.add_child(fill)
	var out := Button.new()
	out.text = "Sign out"
	out.flat = true
	out.pressed.connect(func():
		var sess := _session()
		if sess != null:
			sess.clear_session(false))
	side_col.add_child(out)

	var main := VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 8)
	_content.add_child(main)
	_game_row = HFlowContainer.new()
	_game_row.add_theme_constant_override("h_separation", 8)
	_game_row.add_theme_constant_override("v_separation", 6)
	main.add_child(_game_row)
	var lbl := Label.new()
	lbl.text = "Game"
	_game_row.add_child(lbl)
	_game_option = OptionButton.new()
	_game_option.fit_to_longest_item = false
	_game_option.custom_minimum_size = Vector2(220, 0)
	_game_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_game_option.item_selected.connect(_on_game_selected)
	_game_row.add_child(_game_option)
	var refresh_btn := Button.new()
	refresh_btn.text = "Refresh"
	refresh_btn.pressed.connect(reload)
	_game_row.add_child(refresh_btn)
	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_color_override("font_color", COLOR_MUTED)
	main.add_child(_status_label)
	_step_row = HBoxContainer.new()
	_step_row.name = "AccountStep"
	_step_row.add_theme_constant_override("separation", 12)
	main.add_child(_step_row)
	_step_label = Label.new()
	_step_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_step_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_step_row.add_child(_step_label)
	var open_btn := Button.new()
	open_btn.text = "Open blazium.games"
	open_btn.theme_type_variation = &"FilledButton"
	open_btn.pressed.connect(func(): HubSession.open_external_url(HubSession.ACCOUNT_STEP_URL))
	open_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_step_row.add_child(open_btn)
	var check_btn := Button.new()
	check_btn.text = "Check again"
	check_btn.pressed.connect(func(): HubSession.check_account_step())
	check_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_step_row.add_child(check_btn)
	var sess := _session()
	_on_account_step(str(sess.account_step) if sess != null else "")

	_sections = TabContainer.new()
	_sections.tabs_visible = false
	_sections.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sections.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	main.add_child(_sections)
	_sections.add_child(_build_overview())
	_publish_view = PublishViewScript.new()
	_publish_view.name = "Publish"
	_publish_view.connect_games_requested.connect(func(p: String): connect_games_requested.emit(p))
	_sections.add_child(_publish_view)
	_sections.add_child(_build_crashes())
	_sections.add_child(_build_bugs())
	_sections.add_child(_build_analytics())
	_select_section(Section.OVERVIEW)


## The row stays in every section until the step on the website is done.
func _on_account_step(text: String) -> void:
	if _step_row == null:
		return
	var was_open := _step_row.visible
	_step_label.text = text
	_step_row.visible = not text.is_empty()
	if was_open and text.is_empty() and is_signed_in() and _publish_view != null:
		if _section == Section.PUBLISH:
			_publish_view.reload(_publish_view._selected_project)
		reload.call_deferred()


func _select_section(section: int) -> void:
	_section = section
	if _sections == null:
		return
	_sections.current_tab = section
	for k in _section_buttons:
		(_section_buttons[k] as Button).set_pressed_no_signal(k == section)
	# Publish works per project, the other sections per Blazium Games title.
	_game_row.visible = section != Section.PUBLISH
	_status_label.visible = section != Section.PUBLISH
	if section == Section.PUBLISH and is_signed_in():
		_publish_view.reload(_pending_publish_project)
		_pending_publish_project = ""


# --- Section builders -------------------------------------------------------

func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _scroll_page(section_name: String) -> Array:
	var scroll := ScrollContainer.new()
	scroll.name = section_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 10)
	scroll.add_child(col)
	return [scroll, col]


func _heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = &"SmallHeaderLabel"
	l.add_theme_font_size_override("font_size", 18)
	return l


func _make_tree(columns: Array, min_height: float) -> Tree:
	var t := Tree.new()
	t.columns = columns.size()
	t.hide_root = true
	t.column_titles_visible = true
	t.select_mode = Tree.SELECT_ROW
	t.custom_minimum_size = Vector2(0, min_height)
	# Tables on scrolling pages grow to fit their rows (no scroll box inside a scroll box).
	t.set_meta("fit_rows", true)
	for i in columns.size():
		t.set_column_title(i, str(columns[i][0]))
		t.set_column_expand(i, true)
		t.set_column_expand_ratio(i, int(columns[i][1]))
		t.set_column_clip_content(i, true)
	return t


func _tile(title: String, value: String, note: String = "") -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(150, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_CARD
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", sb)
	var col := VBoxContainer.new()
	p.add_child(col)
	var v := Label.new()
	v.text = value
	v.add_theme_font_override("font", HEADER_FONT)
	v.add_theme_font_size_override("font_size", 22)
	v.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(v)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 13)
	t.add_theme_color_override("font_color", COLOR_MUTED)
	col.add_child(t)
	if not note.is_empty():
		var n := Label.new()
		n.text = note
		n.custom_minimum_size.x = 190
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		n.add_theme_font_size_override("font_size", 12)
		n.add_theme_color_override("font_color", COLOR_MUTED)
		col.add_child(n)
	return p


func _build_overview() -> Control:
	var page := _scroll_page("Overview")
	var col: VBoxContainer = page[1]
	_tiles = HFlowContainer.new()
	_tiles.add_theme_constant_override("h_separation", 10)
	_tiles.add_theme_constant_override("v_separation", 10)
	col.add_child(_tiles)
	col.add_child(_heading("Release channels"))
	_channels_tree = _make_tree([["Channel", 2], ["Version", 3], ["Build", 2], ["Updated", 2]], 120)
	col.add_child(_channels_tree)
	col.add_child(_heading("Recent builds"))
	_builds_tree = _make_tree([["Version", 3], ["Platform", 2], ["Status", 2], ["Size", 2], ["Uploaded", 2]], 170)
	col.add_child(_builds_tree)
	col.add_child(_heading("Store page checks"))
	_lint_label = Label.new()
	_lint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_lint_label)
	return page[0]


func _build_crashes() -> Control:
	var col := VBoxContainer.new()
	col.name = "Crashes"
	col.add_theme_constant_override("separation", 8)
	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 8)
	bar.add_theme_constant_override("v_separation", 6)
	col.add_child(bar)
	_crash_search = LineEdit.new()
	_crash_search.placeholder_text = "Search loaded reports"
	_crash_search.clear_button_enabled = true
	_crash_search.custom_minimum_size = Vector2(220, 0)
	_crash_search.text_changed.connect(func(_t): _show_crashes())
	bar.add_child(_crash_search)
	_crash_more = Button.new()
	_crash_more.visible = false
	_crash_more.pressed.connect(_load_crashes)
	bar.add_child(_crash_more)
	_crashes_tree = _make_tree([["Crash", 6], ["OS", 1], ["Build", 2], ["Reported", 3]], 120)
	_crashes_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_crashes_tree.remove_meta("fit_rows")
	_crashes_tree.item_mouse_selected.connect(func(_pos, _btn): _open_selected(_crashes_tree, "crash"))
	_crashes_tree.item_activated.connect(func(): _open_selected(_crashes_tree, "crash"))
	col.add_child(_crashes_tree)
	_crash_count_label = _hint_label()
	col.add_child(_crash_count_label)
	return col


func _build_bugs() -> Control:
	var col := VBoxContainer.new()
	col.name = "Bug Tickets"
	col.add_theme_constant_override("separation", 8)
	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 8)
	bar.add_theme_constant_override("v_separation", 6)
	col.add_child(bar)
	var group := ButtonGroup.new()
	for f in [["open", "Open"], ["fixed", "Fixed"], ["unidentified", "Unidentified"], ["closed", "Closed"], ["all", "All"]]:
		var b := Button.new()
		b.text = str(f[1])
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = str(f[0]) == _bug_filter
		var key: String = f[0]
		b.pressed.connect(func():
			_bug_filter = key
			_show_bugs())
		bar.add_child(b)
		_bug_filter_buttons[key] = b
	_bug_search = LineEdit.new()
	_bug_search.placeholder_text = "Search tickets or reporters"
	_bug_search.clear_button_enabled = true
	_bug_search.custom_minimum_size = Vector2(220, 0)
	_bug_search.text_changed.connect(func(_t): _show_bugs())
	bar.add_child(_bug_search)
	_bugs_tree = _make_tree([["Status", 1], ["Title", 5], ["Reporter", 2], ["Reported", 2]], 120)
	_bugs_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bugs_tree.remove_meta("fit_rows")
	_bugs_tree.item_mouse_selected.connect(func(_pos, _btn): _open_selected(_bugs_tree, "bug"))
	_bugs_tree.item_activated.connect(func(): _open_selected(_bugs_tree, "bug"))
	col.add_child(_bugs_tree)
	_bug_count_label = _hint_label()
	col.add_child(_bug_count_label)
	return col


func _hint_label() -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", COLOR_MUTED)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	return l


func _build_analytics() -> Control:
	var page := _scroll_page("Analytics")
	var col: VBoxContainer = page[1]
	var numbers_hdr := HBoxContainer.new()
	numbers_hdr.add_theme_constant_override("separation", 10)
	col.add_child(numbers_hdr)
	_numbers_label = Label.new()
	_numbers_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_numbers_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_numbers_label.add_theme_color_override("font_color", COLOR_MUTED)
	numbers_hdr.add_child(_numbers_label)
	_numbers_open_btn = Button.new()
	_numbers_open_btn.text = "Open Full Analytics on the Website"
	_numbers_open_btn.tooltip_text = "Funnels, economy, levels, groups, dashboards and alerts"
	_numbers_open_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_numbers_open_btn.disabled = true
	_numbers_open_btn.pressed.connect(func():
		var sess := _session()
		var url := Numbers.web_url(_game_uid)
		if sess != null and not url.is_empty():
			sess.open_external_url(url))
	numbers_hdr.add_child(_numbers_open_btn)
	_analytics_tiles = HFlowContainer.new()
	_analytics_tiles.add_theme_constant_override("h_separation", 10)
	_analytics_tiles.add_theme_constant_override("v_separation", 10)
	col.add_child(_analytics_tiles)
	_day_option = OptionButton.new()
	_day_option.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_day_option.tooltip_text = "The number that the chart shows for each day"
	_day_option.item_selected.connect(func(i: int): _day_chart.show_row(_number_rows[_day_option.get_item_id(i)]))
	col.add_child(_day_option)
	_day_chart = DayChart.new()
	col.add_child(_day_chart)
	var levels_hdr := HBoxContainer.new()
	levels_hdr.add_theme_constant_override("separation", 10)
	col.add_child(levels_hdr)
	var levels_title := _heading("Levels")
	levels_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	levels_hdr.add_child(levels_title)
	_levels_open_btn = Button.new()
	_levels_open_btn.text = "Open Level Report"
	_levels_open_btn.disabled = true
	_levels_open_btn.pressed.connect(func():
		var sess := _session()
		var url := level_report_web_url(_game_uid)
		if sess != null and not url.is_empty():
			sess.open_external_url(url))
	levels_hdr.add_child(_levels_open_btn)
	_levels_summary_label = Label.new()
	_levels_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_levels_summary_label.add_theme_color_override("font_color", COLOR_MUTED)
	col.add_child(_levels_summary_label)
	_levels_tree = _make_tree([["Level", 3], ["Started", 1], ["Completed", 1], ["Stopped", 1], ["Win share", 2], ["Avg attempts", 1]], 140)
	col.add_child(_levels_tree)
	var econ_head := HBoxContainer.new()
	econ_head.add_theme_constant_override("separation", 10)
	var econ_title := _heading("Economy")
	econ_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	econ_head.add_child(econ_title)
	var econ_web := Button.new()
	econ_web.text = "Open Economy report on web"
	econ_web.flat = true
	econ_web.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	econ_web.pressed.connect(func():
		var sess := _session()
		if sess != null and not _game_uid.is_empty():
			sess.open_external_url(economy_web_url(_game_uid)))
	econ_head.add_child(econ_web)
	col.add_child(econ_head)
	_economy_alert_label = _hint_label()
	_economy_alert_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_economy_alert_label.clip_text = false
	_economy_alert_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	col.add_child(_economy_alert_label)
	_economy_tree = _make_tree([["Currency", 2], ["Earned", 1], ["Spent", 1], ["Net", 1], ["Avg held", 1], ["Source", 2], ["Hint", 2]], 110)
	col.add_child(_economy_tree)
	col.add_child(_heading("Achievements"))
	_achievements_tree = _make_tree([["Achievement", 3], ["Unlocked by", 1]], 110)
	col.add_child(_achievements_tree)
	col.add_child(_heading("Stats"))
	_stats_tree = _make_tree([["Stat", 3], ["Value", 1]], 110)
	col.add_child(_stats_tree)
	col.add_child(_heading("Custom events"))
	_events_note = _hint_label()
	_events_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_events_note.clip_text = false
	_events_note.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	col.add_child(_events_note)
	_events_tree = _make_tree([["Event", 3], ["Count", 1], ["Devices", 1], ["Did not fit", 1], ["Fields", 4]], 110)
	_events_tree.item_mouse_selected.connect(func(_pos, _btn): _show_selected_event())
	_events_tree.item_activated.connect(_show_selected_event)
	col.add_child(_events_tree)
	_event_title = _heading("")
	col.add_child(_event_title)
	_event_note = _hint_label()
	col.add_child(_event_note)
	_event_builds_tree = _make_tree([["Build", 3], ["Value", 2], ["Count", 1], ["Devices", 1]] + EVENT_NUMBER_COLUMNS, 110)
	col.add_child(_event_builds_tree)
	_event_days_tree = _make_tree([["Day (UTC)", 3], ["Value", 2], ["Count", 1]] + EVENT_NUMBER_COLUMNS, 110)
	col.add_child(_event_days_tree)
	_clear_event_result()
	return page[0]


# --- Data -------------------------------------------------------------------

static func list_from(data: Variant, key: String) -> Array:
	if typeof(data) == TYPE_ARRAY:
		return data
	if typeof(data) == TYPE_DICTIONARY:
		for k in [key, "items", "data"]:
			if typeof(data.get(k)) == TYPE_ARRAY:
				return data[k]
	return []


static func human_size(n: Variant) -> String:
	var v := float(n)
	if v <= 0.0:
		return ""
	if v >= 1024.0 * 1024.0 * 1024.0:
		return "%.1f GB" % (v / (1024.0 * 1024.0 * 1024.0))
	if v >= 1024.0 * 1024.0:
		return "%.1f MB" % (v / (1024.0 * 1024.0))
	return "%.0f KB" % (v / 1024.0)


const EVENT_DAYS := 30
const EVENT_NUMBER_COLUMNS := [["Average", 1], ["p50", 1], ["p95", 1], ["Lowest", 1], ["Highest", 1]]
## The newest days of an event that fit on the page. The website shows all of them.
const EVENT_DAY_ROWS := 14


static func event_field_names(event: Dictionary) -> String:
	var names := PackedStringArray()
	for f in list_from(event.get("fields", []), "fields"):
		names.append(str(f.get("name", "")) if typeof(f) == TYPE_DICTIONARY else str(f))
	return ", ".join(names)


static func event_did_not_fit(event: Dictionary) -> int:
	var failures: Variant = event.get("failures", null)
	if typeof(failures) != TYPE_DICTIONARY:
		return 0
	return int(failures.get("stored", 0)) + int(failures.get("refused", 0))


## The service sends complete = false when it could not work out the numbers. They are not 0 then.
static func event_numbers_known(answer: Variant) -> bool:
	return typeof(answer) == TYPE_DICTIONARY and bool(answer.get("complete", true))


static func event_rows_from(answer: Variant) -> Array:
	var known := event_numbers_known(answer)
	var rows: Array = []
	for e in list_from(answer, "events"):
		if typeof(e) != TYPE_DICTIONARY:
			continue
		rows.append({
			"name": str(e.get("name", "")),
			"count": economy_number(e.get("count", 0)) if known else "—",
			"devices": economy_number(e.get("unique_devices", 0)) if known else "—",
			"did_not_fit": str(event_did_not_fit(e)) if known else "—",
			"fields": event_field_names(e),
		})
	return rows


static func event_number(value: Variant) -> String:
	return "—" if value == null else economy_number(value)


## One row for the event in each group ("builds" or "daily"), then one row for each number field.
static func event_result_rows(event: Variant, group: String) -> Array:
	if not event_numbers_known(event):
		return []
	var key := "build_id" if group == "builds" else "day"
	var fields := {}
	for r in list_from(event.get("results", []), "results"):
		if typeof(r) != TYPE_DICTIONARY:
			continue
		for part in list_from(r.get(group, []), group):
			if typeof(part) == TYPE_DICTIONARY:
				fields.get_or_add(str(part.get(key, "")), []).append([str(r.get("field", "")), part])
	var groups := list_from(event.get(group, []), group).filter(func(g): return typeof(g) == TYPE_DICTIONARY)
	if group == "daily":
		groups = groups.filter(func(g): return int(g.get("count", 0)) > 0)
		groups.reverse()
		groups = groups.slice(0, EVENT_DAY_ROWS)
	var rows: Array = []
	for g in groups:
		var id := str(g.get(key, ""))
		rows.append({
			"group": id if not id.is_empty() else "No build given",
			"value": "All events",
			"count": economy_number(g.get("count", 0)),
			"devices": economy_number(g.get("unique_devices", 0)),
			"avg": "", "p50": "", "p95": "", "min": "", "max": "",
		})
		for f in fields.get(id, []):
			var row := {"group": "", "value": f[0], "count": economy_number(f[1].get("count", 0)), "devices": ""}
			for k in ["avg", "p50", "p95", "min", "max"]:
				row[k] = event_number(f[1].get(k, null))
			rows.append(row)
	return rows


static func economy_web_url(game_uid: String) -> String:
	return "https://blazium.games/edit/%s/analytics/economy" % game_uid.uri_encode()


## JSON numbers arrive as floats: 1200.0 is shown as 1200, 1.5 stays 1.5.
static func economy_number(value: Variant) -> String:
	return ("%.2f" % float(value)).trim_suffix("0").trim_suffix("0").trim_suffix(".")


static func economy_rows_from(report: Variant) -> Array:
	if typeof(report) != TYPE_DICTIONARY:
		return []
	var rows: Array = []
	for c in list_from(report.get("currencies", []), "currencies"):
		if typeof(c) != TYPE_DICTIONARY:
			continue
		var code := str(c.get("currency", ""))
		var disp := str(c.get("display_name", ""))
		var label := Locale.fmt("%s (%s)", [disp, code]) if not disp.is_empty() and disp != code else code
		var hint_val: Variant = c.get("spelling_hint", null)
		var hint_text := ""
		if typeof(hint_val) == TYPE_DICTIONARY:
			hint_text = str(hint_val.get("message", ""))
		var avg_val: Variant = c.get("avg_balance", null)
		var avg_text := "—" if avg_val == null else economy_number(avg_val)
		var net := float(c.get("net_difference", 0))
		var net_text := ("+" if net > 0.0 else "") + economy_number(net)
		rows.append({
			"currency": label,
			"earned": economy_number(c.get("earned", 0)),
			"spent": economy_number(c.get("spent", 0)),
			"net": net_text,
			"avg_balance": avg_text,
			"source_label": str(c.get("source_label", "Reported by player game")),
			"hint": hint_text,
		})
	return rows


static func economy_alert_text(report: Variant) -> String:
	if typeof(report) != TYPE_DICTIONARY:
		return "Informational economy telemetry only. Never pay anything out from these numbers."
	var parts := PackedStringArray()
	for w in list_from(report.get("warnings", []), "warnings"):
		if typeof(w) == TYPE_DICTIONARY:
			var msg := str(w.get("message", "")).strip_edges()
			if not msg.is_empty():
				parts.append("Warning: " + msg)
	var note := str(report.get("payout_warning", "Informational economy telemetry only. Never pay anything out from these numbers.")).strip_edges()
	if not note.is_empty():
		parts.append(note)
	return "\n".join(parts)


const KEY_LABELS := {
	"daily_active_users": "Daily active players",
	"sessions_today": "Sessions today",
	"avg_session_minutes": "Average session (minutes)",
	"new_players_7d": "New players (last 7 days)",
	"crash_free_sessions": "Crash-free sessions",
	"retention_d1": "Came back the next day",
	"retention_d7": "Came back within a week",
}


static func pretty_key(k: String) -> String:
	if KEY_LABELS.has(k):
		return str(KEY_LABELS[k])
	return k.replace("_", " ").capitalize()


static func level_report_web_url(game_uid: String) -> String:
	var uid := game_uid.strip_edges()
	if uid.is_empty():
		return ""
	return "https://blazium.games/edit/%s/analytics/levels" % uid.uri_encode()


static func level_display_name(row: Dictionary) -> String:
	var nm := str(row.get("name", "")).strip_edges()
	if not nm.is_empty():
		return nm
	return str(row.get("level", "")).strip_edges()


static func format_level_win_share(row: Dictionary) -> String:
	var ws: Variant = row.get("win_share", null)
	if typeof(ws) != TYPE_DICTIONARY:
		return "—"
	var num := int(ws.get("numerator", 0))
	var denom := int(ws.get("denominator", 0))
	if denom <= 0:
		return "—"
	if bool(ws.get("low_sample", false)) or ws.get("percent", null) == null:
		return Locale.fmt("%d/%d (<20 players)", [num, denom])
	var pct := "%.1f" % float(ws.get("percent", 0.0))
	return Locale.fmt("%s%% (%d/%d)", [pct, num, denom])


static func format_level_attempts(row: Dictionary) -> String:
	var avg: Variant = row.get("avg_attempts_to_win", null)
	if avg == null:
		return "—"
	return "%.2f" % float(avg)


static func level_highlight_summary(report: Variant) -> String:
	if typeof(report) != TYPE_DICTIONARY:
		return "Send level_start, level_complete, and level_fail events to see where players fail and stop."
	var highlights := list_from(report, "highlights")
	if highlights.is_empty():
		var rows := list_from(report, "levels")
		if rows.is_empty():
			return "Send level_start, level_complete, and level_fail events to see where players fail and stop."
		return Locale.fmt("%d levels tracked · no player drop-offs recorded in this window.", [rows.size()])
	var top: Variant = highlights[0]
	if typeof(top) != TYPE_DICTIONARY:
		return "Send level_start, level_complete, and level_fail events to see where players fail and stop."
	var title := level_display_name(top)
	var stopped := int(top.get("players_stopped", 0))
	var started := int(top.get("players_started", 0))
	var win := format_level_win_share(top)
	return Locale.fmt("Largest drop-off: %s — %d stopped of %d started · win share %s", [title, stopped, started, win])


## Height for a table that should show all its rows instead of scrolling inside the page.
static func fitted_tree_height(row_count: int) -> float:
	return 46.0 + 34.0 * maxi(1, row_count) + 10.0


func _fill_tree(tree: Tree, rows: Array, keys: Array, empty_text: String) -> void:
	if tree.has_meta("fit_rows"):
		tree.custom_minimum_size.y = fitted_tree_height(rows.size())
	tree.clear()
	var root := tree.create_item()
	if rows.is_empty():
		var it := tree.create_item(root)
		it.set_text(0, empty_text)
		it.set_custom_color(0, COLOR_MUTED)
		it.set_selectable(0, false)
		return
	for r in rows:
		if typeof(r) != TYPE_DICTIONARY:
			continue
		var it := tree.create_item(root)
		for i in keys.size():
			var cell: Variant = keys[i].call(r) if keys[i] is Callable else r.get(str(keys[i]), "")
			it.set_text(i, str(cell))
			it.set_tooltip_text(i, str(cell))
		it.set_metadata(0, r)


func reload() -> void:
	_game_request += 1
	var request := _game_request
	_game_option.clear()
	_games.clear()
	if not is_signed_in():
		return
	_loaded_for = "loading"
	_status_label.text = "Loading your games…"
	var res: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, "/private/games")
	if request != _game_request:
		return
	_loaded_for = ""
	if not bool(res.get("ok", false)):
		_status_label.text = Locale.fmt("Couldn't load your games: %s", [str(res.get("error", ""))])
		return
	for g in list_from(res.get("data", []), "games"):
		if typeof(g) != TYPE_DICTIONARY:
			continue
		var uid := str(g.get("uid", g.get("id", ""))).strip_edges()
		var nm := str(g.get("title", g.get("name", uid)))
		if uid.is_empty():
			continue
		_games.append({"uid": uid, "name": nm})
		_game_option.add_item(nm)
		_game_option.set_item_tooltip(_game_option.item_count - 1, uid)
	if _games.is_empty():
		_status_label.text = "No games on this account yet. Create one on blazium.games, then link a project from Publish."
		return
	_game_option.select(0)
	_on_game_selected(0)


func _on_game_selected(idx: int) -> void:
	if idx < 0 or idx >= _games.size():
		return
	_game_request += 1
	var request := _game_request
	_game_uid = str(_games[idx]["uid"])
	_loaded_for = _game_uid
	_crash_rows.clear()
	_crash_next = ""
	_crash_total = 0
	_crash_failed = false
	_crash_more.hide()
	_crash_more.disabled = false
	_crash_count_label.text = ""
	_crashes_tree.clear()
	_bug_rows.clear()
	_bugs_tree.clear()
	_bug_count_label.text = ""
	_status_label.text = Locale.fmt("Loading %s…", [_games[idx]["name"]])
	await _load_overview()
	if request != _game_request:
		return
	await _load_crashes()
	if request != _game_request:
		return
	await _load_bugs()
	if request != _game_request:
		return
	await _load_analytics()
	if request == _game_request:
		_status_label.text = str(_games[idx]["name"]) if _crash_failed else Locale.fmt("%s · up to date", [_games[idx]["name"]])


func _fetch(path: String) -> Variant:
	var res: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_GET, path % _game_uid)
	return res.get("data", null) if bool(res.get("ok", false)) else null


static func channel_build(channel: Dictionary) -> Dictionary:
	return channel.build if channel.get("build") is Dictionary else channel


func _load_overview() -> void:
	var request := _game_request
	var lint: Variant = await _fetch("/private/games/%s/lint")
	var chans := list_from(await _fetch("/private/games/%s/channels"), "channels")
	var builds := list_from(await _fetch("/private/games/%s/builds"), "builds")
	var tickets: Variant = await _fetch("/private/games/%s/bugs")
	var bugs := list_from(tickets, "bugs")
	var reports: Variant = await _fetch("/private/games/%s/crashes")
	if request != _game_request:
		return
	var crashes := list_from(reports, "crashes")
	for c in _tiles.get_children():
		c.queue_free()
	var live := ""
	for c in chans:
		if typeof(c) == TYPE_DICTIONARY and str(c.get("name", "")) in ["default", "stable", "live"]:
			var build := channel_build(c)
			live = str(build.get("version", build.get("build_id", "")))
	var open_bugs := bugs.filter(func(b): return typeof(b) == TYPE_DICTIONARY and str(b.get("status", "open")) == "open").size()
	if tickets is Dictionary and tickets.get("counts") is Dictionary:
		open_bugs = int(tickets.counts.get("open", 0))
	var total := int(reports.get("total", crashes.size())) if reports is Dictionary else crashes.size()
	_tiles.add_child(_tile("Live version", live if not live.is_empty() else "None yet"))
	_tiles.add_child(_tile("Builds", str(builds.size())))
	_tiles.add_child(_tile("Open bug tickets", str(open_bugs)))
	_tiles.add_child(_tile("Crash reports", str(total)))
	_fill_tree(_channels_tree, chans, ["name", func(c): return channel_build(c).get("version", ""), func(c): return channel_build(c).get("build_id", ""), "updated_at"], "No release channels yet")
	_fill_tree(_builds_tree, builds, [
		func(b): return b.get("version", b.get("uid", "")),
		func(b): return b.get("platform", ("%s %s" % [b.get("os", ""), b.get("arch", "")]).strip_edges()),
		func(b): return b.get("status", b.get("scan_status", "")),
		func(b): return human_size(b.get("size", 0)),
		"created_at",
	], "No builds uploaded yet")
	var lines := PackedStringArray()
	if typeof(lint) == TYPE_DICTIONARY:
		for e in list_from(lint.get("errors", []), "errors"):
			lines.append("Fix: " + (str(e.get("message", e)) if typeof(e) == TYPE_DICTIONARY else str(e)))
		for w in list_from(lint.get("warnings", []), "warnings"):
			lines.append("Tip: " + (str(w.get("message", w)) if typeof(w) == TYPE_DICTIONARY else str(w)))
	_lint_label.text = "\n".join(lines) if not lines.is_empty() else "Your store page passes every check."


func _load_crashes() -> void:
	if _crash_more.disabled:
		return
	var request := _game_request
	_crash_more.disabled = true
	var path := "/private/games/%s/crashes"
	if not _crash_next.is_empty():
		path += "?next=" + _crash_next
	var data: Variant = await _fetch(path)
	if request != _game_request:
		return
	_crash_more.disabled = false
	_crash_failed = not (data is Array or (data is Dictionary and data.get("crashes") is Array))
	if not _crash_failed:
		var page := list_from(data, "crashes")
		_crash_rows.append_array(page)
		_crash_total = int(data.get("total", _crash_rows.size())) if data is Dictionary else _crash_rows.size()
		# The service uses the last row's unsigned decimal ID as an exclusive cursor.
		var cursor := str(data.get("next", "")) if data is Dictionary else ""
		var valid := cursor.is_valid_int() and not cursor.begins_with("-") and not cursor.begins_with("+")
		_crash_next = cursor if valid and cursor != _crash_next and not page.is_empty() else ""
	_crash_more.text = "Retry" if _crash_failed else "Load older reports"
	_crash_more.visible = _crash_failed or not _crash_next.is_empty()
	_show_crashes()


static func matches_search(r: Dictionary, query: String, keys: Array) -> bool:
	var q := query.strip_edges().to_lower()
	if q.is_empty():
		return true
	for k in keys:
		if str(r.get(k, "")).to_lower().contains(q):
			return true
	return false


func _show_crashes() -> void:
	var q := _crash_search.text
	var rows := _crash_rows.filter(func(c): return typeof(c) == TYPE_DICTIONARY and matches_search(c, q, ["title", "signature", "user_message", "os", "build_id", "uid", "id"]))
	var empty := "No crashes reported." if _crash_rows.is_empty() else "No matches in the loaded reports."
	if _crash_failed and _crash_rows.is_empty():
		empty = "Could not load crash reports."
	_fill_tree(_crashes_tree, rows, [
		func(c): return DetailWindowScript.report_title("crash", c),
		"os",
		"build_id",
		func(c): return c.get("timestamp", c.get("last_seen", c.get("created_at", ""))),
	], empty)
	var count := Locale.fmt("%d of %d reports loaded", [_crash_rows.size(), _crash_total])
	if not q.strip_edges().is_empty():
		count = Locale.fmt("Matches: %d · ", [rows.size()]) + count
	if _crash_failed:
		count = "Could not load more reports. " + count if not _crash_rows.is_empty() else ""
	_crash_count_label.text = count


static func bug_matches_filter(b: Dictionary, filter_key: String) -> bool:
	return filter_key == "all" or str(b.get("status", "open")).to_lower() == filter_key


func _load_bugs() -> void:
	var request := _game_request
	var rows := []
	var page := 1
	while true:
		var path := "/private/games/%s/bugs"
		if page > 1:
			path += "?page=" + str(page)
		var data: Variant = await _fetch(path)
		if request != _game_request:
			return
		rows.append_array(list_from(data, "bugs"))
		if not data is Dictionary or not data.has("next_page"):
			break
		var next := int(data.next_page)
		if next <= page:
			break
		page = next
	_bug_rows = rows
	_show_bugs()


func _show_bugs() -> void:
	var q := _bug_search.text
	var rows := _bug_rows.filter(func(b): return typeof(b) == TYPE_DICTIONARY \
			and bug_matches_filter(b, _bug_filter) and matches_search(b, q, ["title", "message", "reporter", "description", "uid", "id"]))
	var empty := "No bug tickets yet"
	if not _bug_rows.is_empty():
		empty = Locale.fmt("No %s tickets", [_bug_filter]) if q.strip_edges().is_empty() and _bug_filter != "all" else "No tickets match your search"
	_fill_tree(_bugs_tree, rows, [
		func(b): return str(b.get("status", "open")).capitalize(),
		func(b): return DetailWindowScript.report_title("bug", b),
		"reporter",
		"created_at",
	], empty)
	_bug_count_label.text = Locale.fmt("%d of %d tickets · click one to open it in its own window", [rows.size(), _bug_rows.size()]) if not rows.is_empty() else ""


func _open_selected(tree: Tree, kind: String) -> void:
	var it := tree.get_selected()
	if it == null or typeof(it.get_metadata(0)) != TYPE_DICTIONARY:
		return
	tree.deselect_all()
	open_detail_window(kind, it.get_metadata(0))


## Open a bug ticket or crash in its own window, or bring it forward if it is open already.
func open_detail_window(kind: String, record: Dictionary) -> Window:
	var rid := DetailWindowScript.record_id_of(record)
	var key := DetailWindowScript.window_key(kind, _game_uid, rid)
	var existing: Variant = _detail_windows.get(key)
	if existing != null and is_instance_valid(existing):
		var ew: Window = existing
		ew.grab_focus()
		return ew
	var w: Window = DetailWindowScript.new()
	w.setup(kind, _game_uid, _game_option.get_item_text(_game_option.selected) if _game_option.selected >= 0 else "", record)
	var main_win := get_window()
	var step := 32 * (_next_window_offset % 6)
	_next_window_offset += 1
	w.size = Vector2i(780, 640)
	w.position = main_win.position + Vector2i(80 + step, 60 + step)
	if not w.force_native:
		# Embedded (screen recordings): place it inside the Hub window, clear of the caption bar.
		var area := Vector2i(get_viewport().get_visible_rect().size)
		w.size = Vector2i(mini(860, area.x - 120), mini(560, area.y - 150))
		w.position = Vector2i((area.x - w.size.x) / 2 + step, 56 + step)
	w.record_changed.connect(_on_detail_record_changed)
	w.tree_exited.connect(func(): _detail_windows.erase(key))
	_detail_windows[key] = w
	add_child(w)
	w.show()
	_status_label.text = Locale.fmt("Opened %s in a new window.", [("the ticket" if kind == "bug" else "the crash")])
	return w


func close_detail_windows() -> void:
	for w in _detail_windows.values():
		if is_instance_valid(w):
			w.queue_free()
	_detail_windows.clear()


func open_window_count() -> int:
	var n := 0
	for w in _detail_windows.values():
		if is_instance_valid(w):
			n += 1
	return n


func _on_detail_record_changed(kind: String, _record_id: String) -> void:
	if kind == "bug":
		await _load_bugs()
		if _section == Section.OVERVIEW:
			_load_overview()


func _ask_numbers(uid: String, names: Array) -> Dictionary:
	var body := Numbers.query_body(uid, names, Time.get_unix_time_from_system())
	return await HubSession.api_request_async(HTTPClient.METHOD_POST, "/private/analytics/query", body)


func _load_numbers() -> void:
	var uid := _game_uid
	var res: Dictionary = await _ask_numbers(uid, Numbers.NUMBERS)
	# People without access to the sales see the other numbers.
	var sales: Dictionary = await _ask_numbers(uid, Numbers.SALES)
	var coverage: Variant = await _fetch("/private/games/%s/analytics/coverage")
	if uid != _game_uid:
		return
	var answer: Variant = res.get("data", null) if bool(res.get("ok", false)) else null
	_number_rows = Numbers.rows_from(answer, coverage)
	if bool(sales.get("ok", false)):
		_number_rows.append_array(Numbers.rows_from(sales.get("data", null), coverage))
	_numbers_open_btn.disabled = uid.is_empty()
	_numbers_label.text = Numbers.period_text(answer) if answer != null else Locale.fmt("The numbers could not be loaded: %s", [str(res.get("error", "unknown error"))])
	for c in _analytics_tiles.get_children():
		c.queue_free()
	_day_option.clear()
	for i in _number_rows.size():
		var row: Dictionary = _number_rows[i]
		_analytics_tiles.add_child(_tile(row["title"], row["text"], row["note"]))
		if row["points"].any(func(p): return p["value"] != null):
			_day_option.add_item(Locale.fmt("%s by day", [row["title"]]), i)
	var drawn := _day_option.item_count > 0
	_day_option.visible = drawn
	_day_chart.visible = drawn
	_day_chart.show_row(_number_rows[_day_option.get_item_id(0)] if drawn else {})


func _load_analytics() -> void:
	await _load_numbers()
	var lv: Variant = await _fetch("/private/games/%s/analytics/levels")
	var econ: Variant = await _fetch("/private/games/%s/analytics/economy")
	var events: Variant = await _fetch("/private/games/%%s/analytics/events?days=%d" % EVENT_DAYS)
	var ach := list_from(await _fetch("/private/games/%s/achievements"), "achievements")
	var st := list_from(await _fetch("/private/games/%s/stats"), "stats")
	_levels_open_btn.disabled = _game_uid.is_empty()
	_levels_summary_label.text = level_highlight_summary(lv)
	var level_rows := list_from(lv, "levels")
	_fill_tree(_levels_tree, level_rows, [
		func(r): return level_display_name(r),
		"players_started",
		"players_completed",
		"players_stopped",
		func(r): return format_level_win_share(r),
		func(r): return format_level_attempts(r),
	], "No level events yet — send level_start, level_complete, and level_fail.")
	_economy_alert_label.text = economy_alert_text(econ)
	_fill_tree(_economy_tree, economy_rows_from(econ), ["currency", "earned", "spent", "net", "avg_balance", "source_label", "hint"], "No economy events yet (send currency_earned, currency_spent, item_acquired, or item_used)")
	_fill_tree(_achievements_tree, ach, [func(a): return a.get("name", a.get("title", "")), "unlocked_by"], "No achievements defined")
	_fill_tree(_stats_tree, st, [func(x): return pretty_key(str(x.get("name", ""))), "value"], "No stats defined")
	_fill_tree(_events_tree, event_rows_from(events), ["name", "count", "devices", "did_not_fit", "fields"], "No custom events yet" if events != null else "Couldn't load the custom events")
	_events_note.text = Locale.fmt("The last %d days. Click an event to see its results by build and by day.", [EVENT_DAYS])
	if events != null and not event_numbers_known(events):
		_events_note.text = "The service could not work out the numbers right now. Try again later."
	_clear_event_result()


func _clear_event_result() -> void:
	_event_shown = ""
	for c in [_event_title, _event_note, _event_builds_tree, _event_days_tree]:
		c.visible = false


func _show_selected_event() -> void:
	var it := _events_tree.get_selected()
	if it == null or typeof(it.get_metadata(0)) != TYPE_DICTIONARY:
		return
	await show_event(str(it.get_metadata(0).get("name", "")))


func show_event(event_name: String) -> void:
	_clear_event_result()
	_event_shown = event_name
	var game := _game_uid
	_event_title.text = Locale.fmt("Results of %s", [event_name])
	_event_title.visible = true
	_event_note.text = "Loading…"
	_event_note.visible = true
	var event: Variant = await _fetch("/private/games/%%s/analytics/events/%s?days=%d" % [event_name.uri_encode().replace("%", "%%"), EVENT_DAYS])
	# Another event or game was chosen while this one was loading.
	if _event_shown != event_name or _game_uid != game:
		return
	if not event_numbers_known(event):
		_event_note.text = "The results could not be loaded. Try again later."
		return
	_event_note.text = Locale.fmt("By build, and by day for the last %d days with events.", [EVENT_DAY_ROWS])
	var numbers := ["avg", "p50", "p95", "min", "max"]
	_fill_tree(_event_builds_tree, event_result_rows(event, "builds"), ["group", "value", "count", "devices"] + numbers, Locale.fmt("No events in the last %d days", [EVENT_DAYS]))
	_fill_tree(_event_days_tree, event_result_rows(event, "daily"), ["group", "value", "count"] + numbers, Locale.fmt("No events in the last %d days", [EVENT_DAYS]))
	_event_builds_tree.visible = true
	_event_days_tree.visible = true
