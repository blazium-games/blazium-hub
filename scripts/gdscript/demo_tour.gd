extends Node
## `--demo --demo-tour=<folder>`: visit every page at several window sizes, save a
## PNG of each, print any control that is wider or taller than the window, then quit.

const SIZES := [Vector2i(800, 520), Vector2i(1100, 720), Vector2i(1366, 768), Vector2i(1920, 1080)]

var _main: Control
var _out_dir: String
var _problems: PackedStringArray = []


func run(main: Control, out_dir: String) -> void:
	_main = main
	_out_dir = out_dir
	DirAccess.make_dir_recursive_absolute(_out_dir)
	# Let the background template/news loads settle first.
	await _wait(6.0)
	var sess := get_node_or_null("/root/HubSession")
	for sz in SIZES:
		DisplayServer.window_set_size(sz)
		await _frames(4)
		var tag := "%dx%d" % [sz.x, sz.y]
		if sess != null and sess.is_authenticated():
			sess.clear_session(false)
		for page in [_main.Page.PROJECTS, _main.Page.TEMPLATES, _main.Page.EDITORS, _main.Page.ADDONS,
				_main.Page.LEARN, _main.Page.NEWS, _main.Page.SETTINGS]:
			_main.select_page(page)
			await _shot(tag, _main.Page.keys()[page].to_lower())
		_main.select_page(_main.Page.PROJECTS)
		await _wait(0.5) # the page rebuilds its rows when shown
		var list: Node = _main.projects_view.project_list
		var panel: Node = null
		for row in list.get_children():
			if not row.is_queued_for_deletion():
				panel = row
				break
		if panel != null:
			panel.path_toggle_button.button_pressed = true
			await _shot(tag, "projects_full_path")
			panel.path_toggle_button.button_pressed = false
			panel.open_version_picker()
			await _shot(tag, "projects_version_picker")
			panel._version_dialog.hide()
		var tv: Node = _main.templates_view
		if tv.get("_entries") != null and not (tv._entries as Array).is_empty():
			_main.select_page(_main.Page.TEMPLATES)
			tv.open_detail(tv._entries[0])
			await _shot(tag, "templates_detail")
			tv._show_browse()
		var nv: Node = _main.news_view
		if nv.get("_items") != null and not (nv._items as Array).is_empty():
			_main.select_page(_main.Page.NEWS)
			await nv._open_article(nv._items[0])
			await _shot(tag, "news_article")
			nv._show_list()
		_main.select_page(_main.Page.DASHBOARD)
		await _shot(tag, "dashboard_signed_out")
		if sess != null:
			sess.start_login()
			await _wait(2.0)
		var dash: Node = _main._dashboard_view
		await _wait(2.5)
		for s in dash.SECTIONS:
			dash._select_section(int(s[0]))
			await _wait(0.6)
			await _shot(tag, "dashboard_%s" % str(s[1]).to_lower().replace(" ", "_"))
			if int(s[0]) == dash.Section.ANALYTICS:
				await dash.show_event("match_end")
				await _wait(0.4)
				(dash._sections.get_current_tab_control() as ScrollContainer).scroll_vertical = int(dash._events_tree.position.y) - 60
				await _wait(0.4)
				await _shot(tag, "dashboard_event_results")
				(dash._sections.get_current_tab_control() as ScrollContainer).scroll_vertical = 0
		if sz == SIZES[0]:
			await _shoot_detail_windows(dash)
		dash._select_section(0)
	var report := "\n".join(_problems) if not _problems.is_empty() else "no overflow found"
	print("demo tour layout report:\n" + report)
	var f := FileAccess.open(_out_dir.path_join("layout_report.txt"), FileAccess.WRITE)
	if f:
		f.store_string(report + "\n")
		f.close()
	get_tree().quit(0 if _problems.is_empty() else 2)


## Bug ticket and crash windows: every tab, at their default and minimum sizes.
func _shoot_detail_windows(dash: Node) -> void:
	dash._select_section(dash.Section.BUGS)
	await _wait(1.0)
	dash._select_section(dash.Section.CRASHES)
	await _wait(1.0)
	var bug_rows: Array = dash._bug_rows
	var crash_rows: Array = dash._crash_rows
	if bug_rows.is_empty() or crash_rows.is_empty():
		_problems.append("detail windows: no demo bugs or crashes to open")
		return
	var bw: Window = dash.open_detail_window("bug", bug_rows[0])
	var cw: Window = dash.open_detail_window("crash", crash_rows[0])
	if dash.open_detail_window("bug", bug_rows[0]) != bw:
		_problems.append("detail windows: opening the same ticket twice made a second window")
	if dash.open_window_count() != 2:
		_problems.append("detail windows: expected 2 open, found %d" % dash.open_window_count())
	await _wait(2.5)
	for size_tag in ["default", "min"]:
		for w in [bw, cw]:
			if size_tag == "min":
				w.size = w.min_size
			await _frames(6)
			var tabs: TabContainer = w._tabs
			for t in tabs.get_tab_count():
				tabs.current_tab = t
				await _wait(1.2)
				var label := "%s_%s_%s" % [w.kind, size_tag, str(tabs.get_tab_control(t).name).to_lower().replace(" ", "_")]
				var root: Control = w.get_child(1)
				var need := root.get_combined_minimum_size()
				if need.x > w.size.x + 0.5 or need.y > w.size.y + 0.5:
					_problems.append("window %s: needs %dx%d, window is %dx%d" % [label, int(need.x), int(need.y), w.size.x, w.size.y])
				var img: Image = (w as Window).get_texture().get_image()
				if img != null:
					img.save_png(_out_dir.path_join("window_%s.png" % label))
	dash.close_detail_windows()
	await _frames(3)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(tag: String, page_name: String) -> void:
	await _frames(4)
	_check_overflow(tag, page_name)
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(_out_dir.path_join("%s_%s.png" % [tag, page_name]))


func _check_overflow(tag: String, page_name: String) -> void:
	var win := Vector2(get_viewport().get_visible_rect().size)
	var root_min: Vector2 = _main.get_node("PanelContainer").get_combined_minimum_size()
	if root_min.x > win.x + 0.5 or root_min.y > win.y + 0.5:
		_problems.append("%s %s: needs %dx%d" % [tag, page_name, int(root_min.x), int(root_min.y)])
		for c in _culprits(_main, win):
			_problems.append("    %s" % c)


## Visible controls that are wider than the window although none of their children is.
func _culprits(node: Node, win: Vector2) -> PackedStringArray:
	var out := PackedStringArray()
	for child in node.get_children():
		if not (child is Control) or not (child as Control).is_visible_in_tree():
			continue
		var m := (child as Control).get_combined_minimum_size()
		if m.x <= win.x - 40.0 and m.y <= win.y - 120.0:
			continue
		var deeper := _culprits(child, win)
		if deeper.is_empty():
			out.append("%s (%s) min %dx%d" % [_main.get_path_to(child), child.get_class(), int(m.x), int(m.y)])
		else:
			out.append_array(deeper)
	return out
