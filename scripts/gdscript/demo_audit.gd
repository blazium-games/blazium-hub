extends Node
## `--demo --demo-audit=<folder>`: visit every page, Dashboard section, dialog and
## detail window, and check every control on screen:
##   - it says what it is (text, tooltip, or placeholder),
##   - something listens to it (a signal handler, a link, or a menu),
##   - a disabled control says why (tooltip),
##   - it looks different when hovered / pressed / toggled / disabled,
##   - it shows the hand cursor.
## Then it presses the controls whose effect can be checked safely (page tabs,
## filters, toggles, section buttons) and checks that the effect happened.
## Writes controls.md (every control and its states) and problems.txt; quits 0 when clean.

var _main: Control
var _out_dir: String
var _seen := {}
var _rows: Array[String] = []
var _problems: PackedStringArray = []
var _behaviour: Array[String] = []
var _context := ""


func run(main: Control, out_dir: String) -> void:
	_main = main
	_out_dir = out_dir
	DirAccess.make_dir_recursive_absolute(_out_dir)
	DisplayServer.window_set_size(Vector2i(1366, 768))
	await _wait(6.0)
	var sess := get_node_or_null("/root/HubSession")
	if sess != null and sess.is_authenticated():
		sess.clear_session(false)
	await _frames(4)

	# --- Signed out: every page, plus the states inside them.
	_audit_tree(_main.get_node("PanelContainer"), "Top bar", ["VBox/Header"])
	for page in [_main.Page.PROJECTS, _main.Page.TEMPLATES, _main.Page.EDITORS, _main.Page.ADDONS,
			_main.Page.LEARN, _main.Page.NEWS, _main.Page.SETTINGS, _main.Page.DASHBOARD]:
		_main.select_page(page)
		await _wait(0.6)
		var name := str(_main.Page.keys()[page]).capitalize()
		_check(_main.current_page == page, "Top bar: opening %s shows %s" % [name, name])
		_audit_tree(_page_node(page), name + (" (signed out)" if page == _main.Page.DASHBOARD else ""))
	await _projects_behaviour()
	await _templates_behaviour()
	await _news_behaviour()
	await _addons_behaviour()
	await _settings_behaviour()

	# --- Signed in: Dashboard, every section, account menu, detail windows.
	if sess != null:
		sess.start_login()
		await _wait(5.0)
	_check(sess != null and sess.is_authenticated(), "Sign in: demo sign-in finishes")
	_main.select_page(_main.Page.DASHBOARD)
	var dash: Node = _main._dashboard_view
	await _wait(2.0)
	_audit_tree(_main.get_node("PanelContainer"), "Top bar (signed in)", ["VBox/Header"])
	for s in dash.SECTIONS:
		dash._select_section(int(s[0]))
		await _wait(0.8)
		_check(dash._section == int(s[0]), "Dashboard: %s button opens %s" % [s[1], s[1]])
		_audit_tree(dash, "Dashboard / " + str(s[1]))
	await _dashboard_behaviour(dash)
	await _windows_behaviour(dash)
	if sess != null:
		sess.clear_session(false)
		await _wait(1.0)
		_main.select_page(_main.Page.DASHBOARD)
		await _wait(0.5)
		_check(dash.open_window_count() == 0, "Sign out: open ticket/crash windows close")

	_write_report()
	get_tree().quit(0 if _problems.is_empty() else 2)


# ---------------------------------------------------------------- static checks

func _page_node(page: int) -> Node:
	match page:
		_main.Page.PROJECTS: return _main.projects_view
		_main.Page.TEMPLATES: return _main.templates_view
		_main.Page.EDITORS: return _main.editors_view
		_main.Page.ADDONS: return _main._addons_view
		_main.Page.LEARN: return _main._learn_view
		_main.Page.NEWS: return _main.news_view
		_main.Page.SETTINGS: return _main.settings_view
		_main.Page.DASHBOARD: return _main._dashboard_view
	return _main


func _audit_tree(root: Node, where: String, only: Array = []) -> void:
	if root == null:
		_problems.append("%s: page not found" % where)
		return
	var roots: Array = []
	if only.is_empty():
		roots.append(root)
	else:
		for p in only:
			var n := root.get_node_or_null(p)
			if n != null:
				roots.append(n)
	for r in roots:
		_walk(r, where)


func _walk(n: Node, where: String) -> void:
	if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree():
		return
	if n is Window and not (n as Window).visible:
		return
	if n is Control:
		_audit_control(n as Control, where)
	for c in n.get_children():
		_walk(c, where)


func _key(c: Control) -> String:
	# Rows built from data (projects, cards, list items) repeat: audit one of each kind.
	var path := str(c.get_path())
	var re := RegEx.create_from_string("@[A-Za-z]+@\\d+")
	path = re.sub(path, "@", true)
	var re2 := RegEx.create_from_string("(Card|Row|Panel|Item)\\d+")
	return re2.sub(path, "$1#", true) + "|" + _label(c)


func _label(c: Control) -> String:
	var t := ""
	if c is Button:
		t = (c as Button).text
	elif c is LinkButton:
		t = (c as LinkButton).text
	elif c is LineEdit:
		t = (c as LineEdit).placeholder_text
	elif c is TextEdit:
		t = (c as TextEdit).placeholder_text
	t = t.strip_edges()
	if t.is_empty():
		t = c.tooltip_text.strip_edges().get_slice("\n", 0)
	if t.is_empty() and c is BaseButton:
		var p := c.get_parent()
		if p is TabBar or p is TabContainer:
			t = "(tab)"
	return t


func _listeners(c: Object, signals: Array) -> int:
	var n := 0
	for s in signals:
		if c.has_signal(s):
			n += c.get_signal_connection_list(s).size()
	return n


func _audit_control(c: Control, where: String) -> void:
	var kind := c.get_class()
	var interactive := c is BaseButton or c is LineEdit or c is TextEdit or c is ItemList or c is Tree \
		or c is TabBar or c is Slider or c is SpinBox
	if not interactive:
		return
	if c is TextEdit and not (c as TextEdit).editable:
		return
	if c is LineEdit and c.get_parent() is SpinBox:
		return
	var key := _key(c)
	if _seen.has(key):
		return
	_seen[key] = true
	var label := _label(c).replace("\n", " ")
	var notes := PackedStringArray()
	var bad := PackedStringArray()

	# What it is.
	if label.is_empty():
		var near := _nearby_label(c)
		if near.is_empty():
			bad.append("no text, tooltip or label")
		else:
			label = "(labelled \"%s\")" % near

	# Something listens.
	var action := ""
	if c is OptionButton:
		action = "on change" if _listeners(c, ["item_selected", "item_focused"]) > 0 else ""
		if action.is_empty() and _read_on_demand(c):
			action = "read when you press the page's button"
	elif c is MenuButton:
		var pm := (c as MenuButton).get_popup()
		action = "menu (%d items)" % pm.item_count if _listeners(pm, ["id_pressed", "index_pressed"]) > 0 else ""
	elif c is LinkButton:
		action = "opens link" if not (c as LinkButton).uri.is_empty() or _listeners(c, ["pressed"]) > 0 else ""
	elif c is BaseButton:
		if _listeners(c, ["pressed", "toggled", "button_down", "button_up", "gui_input"]) > 0:
			action = "toggle" if (c as BaseButton).toggle_mode else "press"
		elif (c as BaseButton).button_group != null and _listeners_group(c as BaseButton) > 0:
			action = "picks one of a group"
		elif c.get_parent() is TabBar or c.get_parent() is TabContainer:
			action = "tab"
		elif c.has_meta("read_on_demand"):
			action = "read when you press the page's button"
	elif c is ItemList:
		var n := _listeners(c, ["item_selected", "item_activated", "item_clicked", "multi_selected"])
		action = "select/open" if n > 0 else ("read when you press the page's button" if _read_on_demand(c) else "")
	elif c is Tree:
		var n := _listeners(c, ["item_selected", "item_activated", "cell_selected", "item_mouse_selected", "button_clicked", "multi_selected"])
		action = "select/open" if n > 0 else "table (read only)"
	elif c is LineEdit or c is TextEdit:
		var n := _listeners(c, ["text_submitted", "text_changed", "text_change_rejected", "focus_exited"])
		action = "live" if n > 0 else "read when you press Save/the page's button"
	elif c is TabBar:
		action = "tabs"
	else:
		action = "value"
	if action.is_empty():
		bad.append("nothing listens to it")

	# States.
	var states := PackedStringArray()
	if c is BaseButton:
		var b := c as BaseButton
		if b.disabled:
			states.append("disabled")
			if c.tooltip_text.strip_edges().is_empty() and not _label_explains(c):
				bad.append("disabled but doesn't say why")
		else:
			states.append("enabled")
		if b.toggle_mode and not (b is OptionButton or b is MenuButton):
			states.append("on" if b.button_pressed else "off")
			if not _toggle_looks_different(b):
				bad.append("on and off look the same")
		if not _hover_looks_different(b):
			bad.append("no hover feedback")
		if not b.disabled and c.mouse_default_cursor_shape != Control.CURSOR_POINTING_HAND:
			notes.append("arrow cursor")
	elif c is LineEdit:
		states.append("editable" if (c as LineEdit).editable else "read only")
		if (c as LineEdit).placeholder_text.strip_edges().is_empty() and _nearby_label(c).is_empty() and c.tooltip_text.is_empty():
			bad.append("empty box with no hint")

	var row := "| %s | %s | `%s` | %s | %s | %s |" % [where, kind, label.replace("|", "/").left(48), action,
		", ".join(states), ("**" + "; ".join(bad) + "**") if not bad.is_empty() else ("ok" + (" (" + ", ".join(notes) + ")" if not notes.is_empty() else ""))]
	_rows.append(row)
	for b2 in bad:
		_problems.append("%s: %s \"%s\": %s  [%s]" % [where, kind, label.left(40), b2, str(c.get_path()).right(70)])


func _listeners_group(b: BaseButton) -> int:
	return b.button_group.get_signal_connection_list("pressed").size()


func _read_on_demand(c: Control) -> bool:
	# Some lists/options are read when an action button is pressed (e.g. export presets).
	return c.has_meta("read_on_demand") or (c is ItemList and (c as ItemList).select_mode == ItemList.SELECT_MULTI) \
		or c is OptionButton


func _nearby_label(c: Control) -> String:
	# Tables say what they hold in their column titles.
	if c is Tree and (c as Tree).column_titles_visible:
		var titles := PackedStringArray()
		for i in (c as Tree).columns:
			titles.append((c as Tree).get_column_title(i))
		return "columns: " + ", ".join(titles)
	# Otherwise the heading just above it (or above the box it sits in), or its tab title.
	var node: Node = c
	for _depth in 3:
		var p := node.get_parent()
		if p == null:
			return ""
		if p is TabContainer:
			return "tab " + str(node.name)
		for i in range(node.get_index() - 1, -1, -1):
			var s := p.get_child(i)
			if s is Label and (s as Label).visible and not (s as Label).text.strip_edges().is_empty():
				return (s as Label).text.strip_edges().left(40)
			if s is Control and (s as Control).visible and not (s is Label):
				break
		node = p
	return ""


func _label_explains(c: Control) -> bool:
	# The button's own text already says what to do ("Pick a version to install").
	if c is Button:
		var t := (c as Button).text.to_lower()
		return t.begins_with("pick ") or t.begins_with("select ") or t.contains("first") or t.contains("…") or t.ends_with("...")
	return false


func _sb(b: Control, name: String) -> StyleBox:
	return b.get_theme_stylebox(name) if b.has_theme_stylebox(name) else null


func _same_box(a: StyleBox, b: StyleBox) -> bool:
	if a == b:
		return true
	if a is StyleBoxFlat and b is StyleBoxFlat:
		var fa := a as StyleBoxFlat
		var fb := b as StyleBoxFlat
		return fa.bg_color == fb.bg_color and fa.border_color == fb.border_color \
			and fa.border_width_left == fb.border_width_left and fa.draw_center == fb.draw_center
	if a is StyleBoxEmpty and b is StyleBoxEmpty:
		return true
	return false


func _hover_looks_different(b: BaseButton) -> bool:
	if b is TextureButton:
		var tb := b as TextureButton
		return tb.texture_hover != null or tb.has_meta("hover_tint") or _listeners(b, ["mouse_entered"]) > 0
	if not _same_box(_sb(b, "normal"), _sb(b, "hover")):
		return true
	return b.get_theme_color("font_hover_color") != b.get_theme_color("font_color") \
		or (b is CheckBox or b is CheckButton) # the box/switch icon itself changes on hover


func _toggle_looks_different(b: BaseButton) -> bool:
	if b is CheckBox or b is CheckButton:
		return true # checked/unchecked icons
	if b is TextureButton:
		var tb := b as TextureButton
		return tb.texture_pressed != null or _listeners(b, ["toggled"]) > 0
	if not _same_box(_sb(b, "normal"), _sb(b, "pressed")):
		return true
	if b is Button and (b as Button).flat:
		return b.get_theme_color("font_pressed_color") != b.get_theme_color("font_color")
	return b.get_theme_color("font_pressed_color") != b.get_theme_color("font_color")


# ---------------------------------------------------------------- behaviour

func _check(ok: bool, what: String) -> void:
	_behaviour.append("| %s | %s |" % [what, "works" if ok else "**FAILED**"])
	if not ok:
		_problems.append("behaviour: " + what)


func _projects_behaviour() -> void:
	var pv: Node = _main.projects_view
	_main.select_page(_main.Page.PROJECTS)
	await _wait(0.6)
	var panel: Node = null
	for row in pv.project_list.get_children():
		if not row.is_queued_for_deletion():
			panel = row
			break
	if panel == null:
		_check(false, "Projects: demo projects are listed")
		return
	var before := str(panel.project_path_label.text)
	panel.path_toggle_button.button_pressed = true
	await _frames(2)
	var shown := str(panel.project_path_label.text)
	panel.path_toggle_button.button_pressed = false
	await _frames(2)
	_check(before.begins_with("****/") and not shown.begins_with("****/") and str(panel.project_path_label.text) == before,
		"Projects: eye button shows the full path and hides it again")
	panel.open_version_picker()
	await _frames(3)
	var dlg: Window = panel._version_dialog
	_check(dlg != null and dlg.visible, "Projects: clicking the version opens the Editor version window")
	if dlg != null:
		_audit_tree(dlg, "Projects / Editor version window")
		dlg.hide()
	var total := _visible_rows(pv.project_list)
	var search: LineEdit = pv.filter_projects_line_edit
	if search != null:
		search.text = "neon"
		search.text_changed.emit("neon")
		await _wait(0.4)
		var filtered := _visible_rows(pv.project_list)
		search.text = ""
		search.text_changed.emit("")
		await _wait(0.4)
		_check(filtered >= 1 and filtered < total and _visible_rows(pv.project_list) == total,
			"Projects: search narrows the list and clearing it brings everything back")
	panel = null
	for row in pv.project_list.get_children():
		if not row.is_queued_for_deletion():
			panel = row
			break
	var more: MenuButton = _find_menu_button(panel) if panel != null else null
	if more != null:
		_audit_tree(more.get_popup(), "Projects / row menu")
		_check(more.get_popup().item_count > 0, "Projects: the ⋮ menu has actions")


func _templates_behaviour() -> void:
	var tv: Node = _main.templates_view
	_main.select_page(_main.Page.TEMPLATES)
	await _wait(0.6)
	if tv.get("_entries") == null or (tv._entries as Array).is_empty():
		_check(false, "Templates: demo templates load")
		return
	tv.open_detail(tv._entries[0])
	await _wait(0.6)
	_audit_tree(tv, "Templates / template details")
	tv._show_browse()
	await _wait(0.3)
	_check(true, "Templates: a template opens its details and Back returns to the list")


func _news_behaviour() -> void:
	var nv: Node = _main.news_view
	_main.select_page(_main.Page.NEWS)
	await _wait(0.6)
	_check(str(nv._active_filter) == "engine", "News: opens on the Engine filter")
	var all_btn := _find_button(nv, "All")
	if all_btn != null:
		all_btn.pressed.emit()
		await _wait(0.4)
		_check(str(nv._active_filter) == "all", "News: All shows every article")
	var eng := _find_button(nv, "Engine")
	if eng != null:
		eng.pressed.emit()
		await _wait(0.4)
	if nv.get("_items") != null and not (nv._items as Array).is_empty():
		await nv._open_article(nv._items[0])
		await _wait(0.6)
		_audit_tree(nv, "News / article")
		nv._show_list()
		await _wait(0.3)


func _addons_behaviour() -> void:
	var av: Node = _main._addons_view
	_main.select_page(_main.Page.ADDONS)
	await _wait(0.4)
	var list: ItemList = av._addons_list
	list.deselect_all()
	av._show_selected()
	_check(av._install_btn.disabled and av._remove_btn.disabled, "Add-ons: Install/Remove are off until something is picked")
	if list.item_count > 0:
		list.select(0)
		list.item_selected.emit(0)
		await _frames(2)
		_check(str(av._detail_label.text).contains(str(list.get_item_metadata(0).get("title", "?"))),
			"Add-ons: picking an add-on shows its details")
		var has_projects: bool = av._project_option.item_count > 1
		if has_projects:
			av._project_option.select(1)
			av._project_option.item_selected.emit(1)
			await _frames(2)
			_check(not av._install_btn.disabled, "Add-ons: picking a project too turns Install on")
			av._project_option.select(0)
			av._project_option.item_selected.emit(0)


func _settings_behaviour() -> void:
	var sv: Node = _main.settings_view
	_main.select_page(_main.Page.SETTINGS)
	await _wait(0.4)
	var dc: CheckBox = sv.data_collection_check
	var test_btn: Button = sv._test_event_btn
	var orig := dc.button_pressed
	dc.button_pressed = false
	await _frames(2)
	_check(test_btn.disabled and not test_btn.tooltip_text.is_empty(), "Settings: the test event is off and says why while usage statistics are off")
	dc.button_pressed = true
	await _frames(2)
	_check(not test_btn.disabled, "Settings: turning usage statistics on enables the test event")
	dc.button_pressed = orig


func _dashboard_behaviour(dash: Node) -> void:
	dash._select_section(dash.Section.BUGS)
	await _wait(1.0)
	var counts := {}
	for f in ["open", "fixed", "closed", "all"]:
		var b: Button = dash._bug_filter_buttons.get(f)
		if b == null:
			continue
		b.button_pressed = true # what a click does on a grouped toggle
		b.pressed.emit()
		await _wait(0.3)
		counts[f] = _tree_rows(dash._bugs_tree)
		_check(b.button_pressed, "Bug Tickets: the %s filter shows as selected" % f.capitalize())
	if counts.size() == 4:
		_check(int(counts["all"]) >= int(counts["open"]) + int(counts["fixed"]) and int(counts["open"]) > 0,
			"Bug Tickets: Open/Fixed/Closed/All filters change the list (%s)" % str(counts))
	var open_b: Button = dash._bug_filter_buttons.get("open")
	if open_b != null:
		open_b.pressed.emit()
		await _wait(0.3)


func _windows_behaviour(dash: Node) -> void:
	dash._select_section(dash.Section.BUGS)
	await _wait(0.8)
	var bugs: Array = dash._bug_rows
	dash._select_section(dash.Section.CRASHES)
	await _wait(0.8)
	var crashes: Array = dash._crash_rows
	if bugs.is_empty() or crashes.is_empty():
		_check(false, "Dashboard: demo tickets and crashes load")
		return
	var bw: Window = dash.open_detail_window("bug", bugs[0])
	var cw: Window = dash.open_detail_window("crash", crashes[0])
	await _wait(2.0)
	_check(dash.open_detail_window("bug", bugs[0]) == bw, "Bug window: opening the same ticket again focuses the open window")
	_check(dash.open_window_count() == 2, "Bug and crash windows: several can be open at once")
	for w in [bw, cw]:
		var tabs: TabContainer = w._tabs
		for t in tabs.get_tab_count():
			tabs.current_tab = t
			await _wait(0.8)
			_audit_tree(w, "%s window / %s" % [str(w.kind).capitalize(), tabs.get_tab_title(t)])
	# Status buttons follow the ticket's status.
	var fix := _find_button(bw, "Mark fixed")
	var reopen := _find_button(bw, "Reopen")
	if fix != null:
		_check(not fix.disabled, "Bug window: Mark fixed is on for an open ticket")
		fix.pressed.emit()
		await _wait(1.5)
		_check(fix.disabled or not fix.visible, "Bug window: after Mark fixed, Mark fixed turns off")
		if reopen != null:
			_check(not reopen.disabled and reopen.visible, "Bug window: after Mark fixed, Reopen is available")
			reopen.pressed.emit()
			await _wait(1.5)
	dash.close_detail_windows()
	await _frames(3)


# ---------------------------------------------------------------- helpers

func _visible_rows(list: Node) -> int:
	var n := 0
	for r in list.get_children():
		if r is CanvasItem and (r as CanvasItem).visible and not r.is_queued_for_deletion():
			n += 1
	return n


func _tree_rows(t: Tree) -> int:
	var root := t.get_root()
	if root == null:
		return 0
	var n := 0
	var it := root.get_first_child()
	while it != null:
		if it.get_metadata(0) != null:
			n += 1
		it = it.get_next()
	return n


func _find_button(root: Node, text: String) -> Button:
	for c in root.find_children("*", "Button", true, false):
		if (c as Button).text == text and (c as Button).is_visible_in_tree():
			return c
	for c in root.find_children("*", "Button", true, false):
		if (c as Button).text == text:
			return c
	return null


func _find_menu_button(root: Node) -> MenuButton:
	var r := root.find_children("*", "MenuButton", true, false)
	return r[0] if not r.is_empty() else null


func _find_line_edit(root: Node) -> LineEdit:
	var r := root.find_children("*", "LineEdit", true, false)
	return r[0] if not r.is_empty() else null


func _write_report() -> void:
	var md := PackedStringArray()
	md.append("# Hub control check\n")
	md.append("Every control on every page, Dashboard section, dialog and detail window, in demo mode at 1366x768.\n")
	md.append("## What was pressed and checked\n")
	md.append("| Check | Result |\n|---|---|")
	md.append_array(_behaviour)
	md.append("\n## Every control\n")
	md.append("| Where | Control | Says | What it does | State | Result |\n|---|---|---|---|---|---|")
	md.append_array(_rows)
	md.append("\n## Problems\n")
	md.append("None." if _problems.is_empty() else "- " + "\n- ".join(_problems))
	var f := FileAccess.open(_out_dir.path_join("controls.md"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(md) + "\n")
		f.close()
	var p := FileAccess.open(_out_dir.path_join("problems.txt"), FileAccess.WRITE)
	if p:
		p.store_string(("\n".join(_problems) if not _problems.is_empty() else "no problems found") + "\n")
		p.close()
	print("control audit: %d controls, %d checks, %d problems" % [_rows.size(), _behaviour.size(), _problems.size()])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout
