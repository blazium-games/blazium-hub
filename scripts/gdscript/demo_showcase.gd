extends Node
## `--demo --demo-showcase=signed_out|signed_in`: a scripted walk through the Hub
## for screen recordings (pair it with `--write-movie <file.avi>`).
##
## A drawn cursor glides to real controls and clicks them with real input events,
## so hover and pressed styles show exactly as they would for a person. A caption
## at the bottom names what is on screen. Quits when the walk is done.

const CURSOR_SPEED := 1400.0 # pixels per second

var _main: Control
var _layer: CanvasLayer
var _cursor: Control
var _caption: Label
var _caption_panel: PanelContainer
var _pos := Vector2(640, 360)
var _active_win: Window = null
var _win_cursor: Control = null


class _Cursor:
	extends Control
	var pressed := false

	func _draw() -> void:
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(0, 22), Vector2(6, 17),
				Vector2(10, 26), Vector2(14, 24), Vector2(10, 16), Vector2(17, 16)])
		draw_colored_polygon(pts, Color(1, 1, 1))
		var outline := pts.duplicate()
		outline.append(pts[0])
		draw_polyline(outline, Color(0.08, 0.04, 0.12), 1.5, true)
		if pressed:
			draw_circle(Vector2.ZERO, 16.0, Color(0.75, 0.48, 0.88, 0.35))


func run(main: Control, mode: String) -> void:
	_main = main
	_build_overlay()
	await _wait(1.0)
	if mode == "signed_in":
		await _signed_in()
	elif mode == "full":
		await _signed_out()
		await _say("Next: the same Hub, signed in to Blazium Games")
		await _wait(2.5)
		await _visit_nav("Projects", "")
		await _signed_in()
	else:
		await _signed_out()
	await _say("")
	await _wait(1.0)
	get_tree().quit(0)


# --- The two walks -------------------------------------------------------------

func _signed_out() -> void:
	var sess := get_node_or_null("/root/HubSession")
	if sess != null and sess.is_authenticated():
		sess.clear_session(false)
	await _say("Blazium Hub, demo mode: dummy data, signed out")
	await _wait(1.5)
	await _say("Projects: search, sort, and open your projects")
	await _scroll_page(4, 1.0)
	await _scroll_page(-4, 0.6)
	await _project_row_tour()
	await _visit_nav("Templates", "Templates: list and images load in the background and are cached")
	await _wait(1.0)
	await _click_text(_main.templates_view, "2D", 1.0)
	await _click_text(_main.templates_view, "All", 1.0)
	await _scroll_page(5, 1.0)
	await _scroll_page(-5, 0.4)
	var tv: Node = _main.templates_view
	if tv.get("_cards") != null and not (tv._cards as Dictionary).is_empty():
		var first_card: Control = (tv._cards as Dictionary).values()[0]
		await _say("Template details: preview, description, and create a project")
		await _click(first_card, 2.5)
		await _scroll_page(4, 1.0)
		await _click_text(_main.templates_view, "← All templates", 1.0)
	await _visit_nav("Editors", "Editors: installed versions, with extra tools in a menu")
	await _wait(1.5)
	await _visit_nav("Add-ons", "Add-ons: buttons stay off until you pick an add-on and a project")
	await _addons_tour()
	await _visit_nav("Learn", "Learn: docs search, examples, and AI agent setup")
	await _scroll_page(6, 1.0)
	await _scroll_page(-6, 0.4)
	await _visit_nav("News", "News: opens on Engine, header images cached like templates")
	await _wait(1.5)
	await _scroll_page(4, 0.8)
	await _scroll_page(-4, 0.4)
	await _click_text(_main.news_view, "Blazium Games", 1.8, "Filter: Blazium Games blog posts")
	await _click_text(_main.news_view, "Engine", 1.0, "Back to Engine news")
	var nv: Node = _main.news_view
	if nv.get("_cards") != null and not (nv._cards as Array).is_empty():
		await _say("Articles open inside the Hub")
		await _click(nv._cards[0], 3.0)
		await _scroll_page(6, 1.2)
		await _click_text(_main.news_view, "← All news", 1.0)
	await _click(_main._nav_settings, 1.0, "Settings")
	await _scroll_page(6, 1.0)
	await _scroll_page(-6, 0.4)
	await _click(_main._nav_dashboard, 1.0, "Dashboard is locked until you sign in to Blazium Games")
	await _wait(3.0)
	await _resize_demo()


func _signed_in() -> void:
	var sess := get_node_or_null("/root/HubSession")
	if sess != null and sess.is_authenticated():
		sess.clear_session(false)
	await _say("Blazium Hub, demo mode: signing in to Blazium Games")
	await _wait(1.2)
	await _click(_main._account_btn, 0.3, "Sign in from the top bar")
	await _wait(3.5)
	await _say("Signed in: the Developer Dashboard unlocks")
	await _wait(2.0)
	var dash: Node = _main._dashboard_view
	await _say("Overview: stats, release channels, builds, store checks")
	await _scroll_page(6, 1.2)
	await _scroll_page(-6, 0.4)
	if dash._game_option != null and dash._game_option.item_count > 1:
		await _say("Switch between your games")
		dash._game_option.select(1)
		dash._game_option.item_selected.emit(1)
		await _wait(2.0)
	for s in dash.SECTIONS:
		var sid := int(s[0])
		if sid == 0:
			continue
		var btn: Button = dash._section_buttons.get(sid)
		var label := str(s[1])
		await _click(btn, 1.6, _section_caption(label))
		match label:
			"Publish":
				await _scroll_page(5, 1.0)
				await _scroll_page(-5, 0.4)
			"Crashes":
				await _pick_tree_row(dash._crashes_tree, 0, "Click a crash: it opens in its own window")
				dash._open_selected(dash._crashes_tree, "crash")
				await _crash_window_tour(dash)
			"Bug Tickets":
				await _bug_list_tour(dash)
				await _pick_tree_row(dash._bugs_tree, 0, "Click a ticket: it opens in its own window")
				dash._open_selected(dash._bugs_tree, "bug")
				await _bug_window_tour(dash)
			"Analytics":
				await _scroll_page(6, 1.2)
				await _scroll_page(-6, 0.4)
	dash.close_detail_windows()
	await _click(dash._section_buttons.get(0), 1.2, "Back to the overview")
	await _say("Your account menu")
	await _click(_main._account_btn, 2.0)
	_main._account_menu.hide()
	await _wait(0.4)
	await _visit_nav("Projects", "Projects: publish straight from a project's menu")
	await _wait(1.5)
	await _visit_nav("News", "Everything else works the same while signed in")
	await _wait(2.0)
	await _click(_main._nav_dashboard, 2.0, "Dashboard")


## Project rows: the hidden path with its eye toggle, and the version picker.
func _project_row_tour() -> void:
	var list: Node = _main.projects_view.project_list
	var panel: Node = null
	for row in list.get_children():
		if not row.is_queued_for_deletion():
			panel = row
			break
	if panel == null:
		return
	await _click(panel.path_toggle_button, 2.0, "Paths show only the project folder; the eye shows the full path")
	await _click(panel.path_toggle_button, 1.0, "Click again to hide it")
	await _click(panel.blazium_version_button, 1.0, "The version has an edit icon: click it to switch editors")
	var dlg: Window = panel._version_dialog
	if dlg == null:
		return
	await _frames(3)
	_enter_window(dlg)
	var items: ItemList = panel._version_list
	var target := 1 if items.item_count > 1 and panel._version_index != 1 else 0
	var r := items.get_item_rect(target)
	await _move_to(Vector2(dlg.position) + items.get_global_rect().position + r.get_center())
	items.select(target)
	await _wait(1.6)
	await _say("Pick a version, or jump to Manage editors")
	await _wait(1.6)
	dlg.hide()
	_active_win = null
	await _wait(0.6)


## Embedded windows draw over the Hub's overlay, so give the window its own cursor.
func _enter_window(w: Window) -> void:
	if _active_win == w and _win_cursor != null and is_instance_valid(_win_cursor):
		return
	_active_win = w
	var layer := CanvasLayer.new()
	layer.layer = 120
	w.add_child(layer)
	_win_cursor = _Cursor.new()
	_win_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win_cursor.position = _pos - Vector2(w.position)
	layer.add_child(_win_cursor)


func _press_visual(on: bool) -> void:
	_cursor.pressed = on
	_cursor.queue_redraw()
	if _win_cursor != null and is_instance_valid(_win_cursor):
		_win_cursor.pressed = on
		_win_cursor.queue_redraw()


## Move the cursor to a control inside an embedded window and activate it.
func _click_in(w: Window, ctrl: Control, hold: float = 1.0, caption: String = "") -> void:
	if not caption.is_empty():
		await _say(caption)
	if ctrl == null or not is_instance_valid(w):
		await _wait(hold)
		return
	_enter_window(w)
	await _move_to(Vector2(w.position) + ctrl.get_global_rect().get_center())
	_press_visual(true)
	await _wait(0.12)
	_activate(ctrl)
	await _wait(0.08)
	_press_visual(false)
	await _wait(hold)


func _tab_in(w: Window, tabs: TabContainer, index: int, hold: float, caption: String = "") -> void:
	if not caption.is_empty():
		await _say(caption)
	_enter_window(w)
	var bar := tabs.get_tab_bar()
	var r := bar.get_tab_rect(index)
	await _move_to(Vector2(w.position) + bar.get_global_rect().position + r.get_center())
	_press_visual(true)
	await _wait(0.12)
	tabs.current_tab = index
	await _wait(0.08)
	_press_visual(false)
	await _wait(hold)


func _newest_window(dash: Node) -> Window:
	var found: Window = null
	for w in dash._detail_windows.values():
		if is_instance_valid(w):
			found = w
	return found


func _crash_window_tour(dash: Node) -> void:
	await _wait(1.5)
	var w := _newest_window(dash)
	if w == null:
		return
	await _say("Stack trace as a table, your game's own lines highlighted")
	await _wait(2.5)
	await _tab_in(w, w._tabs, 1, 2.5, "Details: everything the crash report sent")
	await _click_in(w, _find_button(w, "Copy as Markdown"), 1.5, "Copy as Markdown, save the report, or copy the stack trace")
	dash.close_detail_windows()
	_active_win = null
	await _wait(0.6)


func _bug_list_tour(dash: Node) -> void:
	await _click(dash._bug_filter_buttons.get("all"), 1.2, "Filter tickets: Open, Fixed, Closed, All")
	await _click(dash._bug_filter_buttons.get("open"), 0.8)
	await _click(dash._bug_search, 0.2, "Search tickets and reporters")
	for ch in "floor":
		dash._bug_search.text += ch
		dash._bug_search.text_changed.emit(dash._bug_search.text)
		await _wait(0.12)
	await _wait(1.2)
	dash._bug_search.text = ""
	dash._bug_search.text_changed.emit("")
	await _wait(0.6)


func _bug_window_tour(dash: Node) -> void:
	await _wait(1.5)
	var w := _newest_window(dash)
	if w == null:
		return
	await _say("The full report and every field the player sent")
	await _wait(2.5)
	await _tab_in(w, w._tabs, 1, 1.0, "The attached log, with a filter")
	await _click_in(w, w._log_filter, 0.2)
	for ch in "player":
		w._log_filter.text += ch
		w._log_filter.text_changed.emit(w._log_filter.text)
		await _wait(0.12)
	await _wait(1.8)
	await _tab_in(w, w._tabs, 2, 2.8, "The player's screenshot")
	await _tab_in(w, w._tabs, 0, 0.6)
	await _click_in(w, w._status_buttons.get("fixed"), 2.0, "Mark fixed, close, or reopen right from the ticket")
	dash.close_detail_windows()
	_active_win = null
	await _wait(0.6)
	await _say("The list updates: the ticket moved to Fixed")
	await _click(dash._bug_filter_buttons.get("fixed"), 2.0)
	await _click(dash._bug_filter_buttons.get("open"), 0.6)


func _section_caption(label: String) -> String:
	match label:
		"Publish":
			return "Publish: preflight checks, then upload to Blazium Games or itch.io"
		"Crashes":
			return "Crashes reported by your players"
		"Bug Tickets":
			return "Bug tickets from your players"
		"Analytics":
			return "Analytics: players, sessions, achievements, stats"
	return label


## Shrink the window to the minimum size and back, to show the navbar folding into "More".
func _resize_demo() -> void:
	var start := DisplayServer.window_get_size()
	if not Engine.get_write_movie_path().is_empty():
		return # Movie Maker keeps the first frame size: skip the resize there.
	await _say("Narrow windows: pages fold into a More menu")
	DisplayServer.window_set_size(Vector2i(800, 520))
	await _wait(2.5)
	DisplayServer.window_set_size(start)
	await _wait(1.0)


# --- Helpers -------------------------------------------------------------------

func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 120
	add_child(_layer)
	_caption_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.05, 0.14, 0.88)
	sb.border_color = Color(0.75, 0.48, 0.88, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_caption_panel.add_theme_stylebox_override("panel", sb)
	_caption = Label.new()
	_caption.add_theme_font_size_override("font_size", 18)
	_caption.add_theme_color_override("font_color", Color(0.97, 0.95, 1))
	_caption_panel.add_child(_caption)
	_caption_panel.visible = false
	_layer.add_child(_caption_panel)
	_cursor = _Cursor.new()
	_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor.position = _pos
	_layer.add_child(_cursor)


func _say(text: String) -> void:
	_caption.text = text
	_caption_panel.visible = not text.is_empty()
	_caption_panel.reset_size()
	var win := Vector2(get_viewport().get_visible_rect().size)
	_caption_panel.position = Vector2((win.x - _caption_panel.size.x) * 0.5, win.y - _caption_panel.size.y - 44)
	await _frames(1)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _move_to(target: Vector2) -> void:
	var dist := _pos.distance_to(target)
	var dur: float = clampf(dist / CURSOR_SPEED, 0.25, 0.9)
	var start := _pos
	var t := 0.0
	while t < dur:
		await get_tree().process_frame
		t += get_process_delta_time()
		var k := clampf(t / dur, 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		_set_pos(start.lerp(target, k))
	_set_pos(target)


func _set_pos(p: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = p
	motion.global_position = p
	motion.relative = p - _pos
	_pos = p
	_cursor.position = p
	if _win_cursor != null and is_instance_valid(_win_cursor) and is_instance_valid(_active_win):
		_win_cursor.position = p - Vector2(_active_win.position)
	Input.parse_input_event(motion)


func _click(ctrl: Control, hold: float = 1.0, caption: String = "") -> void:
	if not caption.is_empty():
		await _say(caption)
	if ctrl == null or not ctrl.is_visible_in_tree():
		await _wait(hold)
		return
	await _move_to(ctrl.get_global_rect().get_center())
	await _wait(0.15)
	_cursor.pressed = true
	_cursor.queue_redraw()
	await _wait(0.12)
	_activate(ctrl)
	await _wait(0.08)
	_cursor.pressed = false
	_cursor.queue_redraw()
	await _wait(hold)


## Synthetic mouse clicks are not delivered reliably, so trigger the control the
## way a click would: buttons emit pressed, cards emit chosen.
func _activate(ctrl: Control) -> void:
	if ctrl is BaseButton:
		var b := ctrl as BaseButton
		if b.toggle_mode and not b.button_pressed:
			b.button_pressed = true
		b.pressed.emit()
	elif ctrl.has_signal("chosen"):
		if ctrl.get("item") != null:
			ctrl.chosen.emit(ctrl.item)
		elif ctrl.has_method("_emit_chosen"):
			ctrl._emit_chosen()


func _addons_tour() -> void:
	var view: Node = _main.get("_addons_view")
	if view == null:
		return
	var list: ItemList = view.get("_addons_list")
	var proj: OptionButton = view.get("_project_option")
	if list != null and list.item_count > 0:
		await _say("Pick an add-on to see what it does")
		await _move_to(list.global_position + Vector2(160, 18))
		list.select(0)
		list.item_selected.emit(0)
		await _wait(2.0)
	if proj != null and proj.item_count > 1:
		await _say("Pick a project and Install or update turns on")
		await _move_to(proj.global_position + proj.size * 0.5)
		proj.select(1)
		proj.item_selected.emit(1)
		await _wait(2.2)


func _click_text(root: Node, text: String, hold: float = 1.0, caption: String = "") -> void:
	await _click(_find_button(root, text), hold, caption)


func _find_button(root: Node, text: String) -> Button:
	for child in root.get_children():
		if child is Button and (child as Button).is_visible_in_tree() and (child as Button).text.strip_edges() == text:
			return child
		var deeper := _find_button(child, text)
		if deeper != null:
			return deeper
	return null


func _visit_nav(label: String, caption: String) -> void:
	var btn: Control = null
	for page_id in _main._nav_buttons:
		var b: Button = _main._nav_buttons[page_id]
		if b.text == label and b.is_visible_in_tree():
			btn = b
	if btn == null:
		btn = _find_button(_main.right_bar, label)
	await _click(btn, 1.2, caption)


## Wheel-scroll whatever scroll container is under the middle of the current page.
func _scroll_page(ticks: int, hold: float) -> void:
	var page: Control = _main.pages.get_current_tab_control()
	if page == null:
		return
	var sc := _largest_scroll(page)
	if sc == null:
		await _wait(hold)
		return
	await _move_to(sc.get_global_rect().get_center())
	for i in absi(ticks):
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_WHEEL_DOWN if ticks > 0 else MOUSE_BUTTON_WHEEL_UP
		ev.pressed = true
		ev.factor = 1.0
		ev.position = _pos
		ev.global_position = _pos
		Input.parse_input_event(ev)
		await _wait(0.16)
	await _wait(hold)


func _largest_scroll(root: Node) -> ScrollContainer:
	var best: ScrollContainer = null
	var best_area := 0.0
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is ScrollContainer and (n as Control).is_visible_in_tree():
			var r := (n as Control).get_global_rect()
			if r.get_area() > best_area:
				best = n
				best_area = r.get_area()
		stack.append_array(n.get_children())
	return best


func _pick_tree_row(tree: Tree, row: int, caption: String) -> void:
	await _say(caption)
	if tree == null or tree.get_root() == null:
		await _wait(1.5)
		return
	var item := tree.get_root().get_first_child()
	for i in row:
		if item != null:
			item = item.get_next()
	if item == null:
		await _wait(1.5)
		return
	var r := tree.get_item_area_rect(item, 0)
	var p := tree.get_global_rect().position + r.get_center() - Vector2(0, tree.get_scroll().y)
	p.x = tree.get_global_rect().position.x + minf(160.0, tree.size.x * 0.3)
	await _move_to(p)
	_cursor.pressed = true
	_cursor.queue_redraw()
	await _wait(0.12)
	item.select(0)
	tree.scroll_to_item(item)
	await _wait(0.08)
	_cursor.pressed = false
	_cursor.queue_redraw()
	await _wait(2.5)
