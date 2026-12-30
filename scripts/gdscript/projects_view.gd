extends VBoxContainer

## Asks main to switch to the Templates page.
signal browse_templates_requested()
signal connect_games_requested(project_path: String)
signal publish_project_requested(project_path: String)
signal manage_editors_requested()

const PROJECT_PANEL_SCENE: PackedScene = preload("res://scenes/views/project_panel.tscn")
const HubProject = preload("res://scripts/gdscript/hub_project.gd")
const HubStarters = preload("res://scripts/gdscript/hub_starters.gd")
const HubText = preload("res://scripts/gdscript/hub_text.gd")
const HubSanitize = preload("res://scripts/gdscript/hub_sanitize.gd")

@onready var project_list: VBoxContainer = %ProjectList
@onready var project_scroll: ScrollContainer = %ScrollContainer
@onready var empty_state: CenterContainer = %EmptyState
@onready var empty_title: Label = %EmptyTitle
@onready var empty_body: Label = %EmptyBody
@onready var empty_buttons: HBoxContainer = %EmptyButtons
@onready var empty_templates_btn: Button = %EmptyTemplatesBtn
@onready var empty_new_btn: Button = %EmptyNewBtn
@onready var empty_import_btn: Button = %EmptyImportBtn
@onready var new_btn: Button = %NewProjectButton
@onready var add_btn: Button = %AddProjectButton
@onready var scan_btn: Button = %ScanFolderButton
@onready var file_dialog: FileDialog = %ProjectFileDialog
@onready var scan_dialog: FileDialog = %ScanFileDialog
@onready var new_dialog: ConfirmationDialog = %NewProjectDialog
@onready var new_name_edit: LineEdit = %NewProjectNameEdit
@onready var new_path_edit: LineEdit = %NewProjectPathEdit
@onready var new_target_label: Label = %NewTargetLabel
@onready var new_problem_label: Label = %NewProblemLabel
@onready var templates_hint_btn: LinkButton = %TemplatesHintBtn
@onready var browse_new_btn: Button = %BrowseNewProjectBtn
@onready var new_dir_dialog: FileDialog = %NewProjectDirDialog
@onready var remove_dialog: ConfirmationDialog = %RemoveConfirmDialog
@onready var status: Label = %ProjectsStatus
@onready var filter_projects_line_edit: LineEdit = %FilterProjectsLineEdit

var _pending_remove: String = ""
var _pending_locate_old: String = ""
var _pending_pin_path: String = ""
var _pending_pin_version: String = ""
var _pending_missing_path: String = ""
var _pending_missing_version: String = ""
var _pending_missing_channel: String = ""
var _pending_missing_run: bool = false
var _active_tag_filter: String = ""

var _sort_option: OptionButton = null
var _tag_filter_bar: HBoxContainer = null
var _git_init_check: CheckBox = null
var _add_menu: MenuButton = null
var _locate_dialog: FileDialog = null
var _upgrade_backup_dialog: ConfirmationDialog = null
var _missing_editor_dialog: ConfirmationDialog = null
var _tags_dialog: ConfirmationDialog = null
var _tags_edit: LineEdit = null
var _tags_target_path: String = ""
var _launch_opts_dialog: ConfirmationDialog = null
var _launch_driver_opt: OptionButton = null
var _launch_args_edit: LineEdit = null
var _launch_target_path: String = ""
var _clone_dialog: ConfirmationDialog = null
var _clone_url_edit: LineEdit = null
var _clone_dir_edit: LineEdit = null


func _ready() -> void:
	if HubSelfTest != null and HubSelfTest.active:
		return
	new_btn.pressed.connect(_on_new_project)
	add_btn.pressed.connect(_on_add)
	scan_btn.pressed.connect(_on_scan)
	empty_new_btn.pressed.connect(_on_new_project)
	empty_import_btn.pressed.connect(_on_add)
	empty_templates_btn.pressed.connect(func(): browse_templates_requested.emit())
	templates_hint_btn.pressed.connect(_on_templates_hint)
	file_dialog.filters = HubProject.PROJECT_FILE_FILTERS
	file_dialog.file_selected.connect(_on_project_file_selected)
	scan_dialog.dir_selected.connect(_on_scan_dir_selected)
	browse_new_btn.pressed.connect(_on_browse_new_parent)
	new_dir_dialog.dir_selected.connect(func(dir: String):
		new_path_edit.text = dir
		_validate_new_form())
	new_name_edit.text_changed.connect(func(_t: String): _validate_new_form())
	new_path_edit.text_changed.connect(func(_t: String): _validate_new_form())
	new_dialog.confirmed.connect(_on_new_project_confirmed)
	remove_dialog.confirmed.connect(_on_remove_confirmed)
	filter_projects_line_edit.text_changed.connect(_update_projects_list)
	_setup_toolbar_enhancements()
	_setup_helper_dialogs()
	reload()


func _setup_toolbar_enhancements() -> void:
	var filter_parent := filter_projects_line_edit.get_parent()
	if filter_parent != null:
		_sort_option = OptionButton.new()
		_sort_option.tooltip_text = "Sort projects"
		_sort_option.fit_to_longest_item = false
		_sort_option.custom_minimum_size = Vector2(130, 0)
		_sort_option.add_item("Favorites")
		_sort_option.add_item("Last opened")
		_sort_option.add_item("Name A–Z")
		_sort_option.add_item("Editor version")
		var mode := HubSettings.projects_sort_mode if HubSettings else "favorites"
		var mode_idx: int = {"favorites": 0, "last_opened": 1, "name": 2, "version": 3}.get(mode, 0)
		_sort_option.select(mode_idx)
		_sort_option.item_selected.connect(_on_sort_selected)
		filter_parent.add_child(_sort_option)
		filter_parent.move_child(_sort_option, filter_projects_line_edit.get_index() + 1)

		# Import, Scan Folder and Clone share one "Add" menu to keep the header on one line.
		add_btn.visible = false
		scan_btn.visible = false
		_add_menu = MenuButton.new()
		_add_menu.text = "Add existing"
		_add_menu.flat = false
		_add_menu.icon = preload("res://assets/icons/chevron_down.svg")
		_add_menu.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_add_menu.tooltip_text = "Add projects you already have"
		_add_menu.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var pm := _add_menu.get_popup()
		pm.add_item("Import a project…", 0)
		pm.set_item_tooltip(0, add_btn.tooltip_text)
		pm.add_item("Scan a folder for projects…", 1)
		pm.set_item_tooltip(1, scan_btn.tooltip_text)
		pm.add_item("Clone from Git…", 2)
		pm.set_item_tooltip(2, "Clone a Blazium project from a Git repository URL")
		pm.id_pressed.connect(_on_add_menu)
		filter_parent.add_child(_add_menu)

	_tag_filter_bar = HBoxContainer.new()
	_tag_filter_bar.add_theme_constant_override("separation", 6)
	_tag_filter_bar.visible = false
	var scroll_idx := project_scroll.get_index()
	add_child(_tag_filter_bar)
	move_child(_tag_filter_bar, scroll_idx)

	if new_problem_label != null and new_problem_label.get_parent() != null:
		_git_init_check = CheckBox.new()
		_git_init_check.text = "Initialize Git repository (+ Blazium .gitignore)"
		_git_init_check.button_pressed = true
		new_problem_label.get_parent().add_child(_git_init_check)


func _setup_helper_dialogs() -> void:
	_locate_dialog = FileDialog.new()
	_locate_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_locate_dialog.access = FileDialog.ACCESS_FILESYSTEM
	Locale.bind_title(_locate_dialog, "Locate Project Folder")
	_locate_dialog.dir_selected.connect(_on_locate_dir_selected)
	add_child(_locate_dialog)

	_upgrade_backup_dialog = ConfirmationDialog.new()
	Locale.bind_title(_upgrade_backup_dialog, "Back Up Before Changing Editor Version?")
	_upgrade_backup_dialog.ok_button_text = "Back Up & Switch"
	_upgrade_backup_dialog.cancel_button_text = "Switch Without Backup"
	_upgrade_backup_dialog.confirmed.connect(func(): _apply_version_pin(true))
	_upgrade_backup_dialog.canceled.connect(func():
		if not _pending_pin_path.is_empty():
			_apply_version_pin(false))
	add_child(_upgrade_backup_dialog)

	_missing_editor_dialog = ConfirmationDialog.new()
	Locale.bind_title(_missing_editor_dialog, "Pinned Editor Not Installed")
	_missing_editor_dialog.ok_button_text = "Install & Open"
	_missing_editor_dialog.confirmed.connect(_on_install_missing_confirmed)
	add_child(_missing_editor_dialog)

	_tags_dialog = ConfirmationDialog.new()
	Locale.bind_title(_tags_dialog, "Edit Project Tags")
	var tags_vb := VBoxContainer.new()
	var tags_lbl := Label.new()
	tags_lbl.text = "Comma-separated tags (e.g. jam, prototype, 3d):"
	tags_vb.add_child(tags_lbl)
	_tags_edit = LineEdit.new()
	_tags_edit.placeholder_text = "jam, prototype, release"
	tags_vb.add_child(_tags_edit)
	_tags_dialog.add_child(tags_vb)
	_tags_dialog.confirmed.connect(_on_tags_confirmed)
	add_child(_tags_dialog)

	_launch_opts_dialog = ConfirmationDialog.new()
	Locale.bind_title(_launch_opts_dialog, "Project Launch Options")
	var lo_vb := VBoxContainer.new()
	var drv_lbl := Label.new()
	drv_lbl.text = "Rendering driver override:"
	lo_vb.add_child(drv_lbl)
	_launch_driver_opt = OptionButton.new()
	_launch_driver_opt.add_item("Project Default")
	_launch_driver_opt.add_item("vulkan")
	_launch_driver_opt.add_item("opengl3")
	_launch_driver_opt.add_item("d3d12")
	lo_vb.add_child(_launch_driver_opt)
	var args_lbl := Label.new()
	args_lbl.text = "Extra CLI arguments (space-separated, e.g. --verbose --debug-collisions):"
	lo_vb.add_child(args_lbl)
	_launch_args_edit = LineEdit.new()
	_launch_args_edit.placeholder_text = "--verbose"
	lo_vb.add_child(_launch_args_edit)
	_launch_opts_dialog.add_child(lo_vb)
	_launch_opts_dialog.confirmed.connect(_on_launch_opts_confirmed)
	add_child(_launch_opts_dialog)

	_clone_dialog = ConfirmationDialog.new()
	Locale.bind_title(_clone_dialog, "Clone Project from Git URL")
	var cl_vb := VBoxContainer.new()
	var url_lbl := Label.new()
	url_lbl.text = "Git repository URL (https:// or git@...):"
	cl_vb.add_child(url_lbl)
	_clone_url_edit = LineEdit.new()
	_clone_url_edit.placeholder_text = "https://github.com/org/my-blazium-game.git"
	cl_vb.add_child(_clone_url_edit)
	var dir_lbl := Label.new()
	dir_lbl.text = "Destination parent folder:"
	cl_vb.add_child(dir_lbl)
	_clone_dir_edit = LineEdit.new()
	cl_vb.add_child(_clone_dir_edit)
	_clone_dialog.add_child(cl_vb)
	_clone_dialog.confirmed.connect(_on_clone_confirmed)
	add_child(_clone_dialog)


func _on_sort_selected(idx: int) -> void:
	var modes := ["favorites", "last_opened", "name", "version"]
	var mode: String = modes[idx] if idx >= 0 and idx < modes.size() else "favorites"
	if HubSettings:
		HubSettings.set_projects_sort_mode(mode)
	_build_projects_list(filter_projects_line_edit.text)


func _rebuild_tag_filter_bar() -> void:
	if _tag_filter_bar == null or HubSettings == null:
		return
	for c in _tag_filter_bar.get_children():
		_tag_filter_bar.remove_child(c)
		c.queue_free()
	var tags := HubSettings.all_project_tags()
	_tag_filter_bar.visible = not tags.is_empty()
	if tags.is_empty():
		_active_tag_filter = ""
		return
	var all_btn := Button.new()
	all_btn.text = "All"
	all_btn.toggle_mode = true
	all_btn.button_pressed = _active_tag_filter.is_empty()
	all_btn.pressed.connect(func():
		_active_tag_filter = ""
		_build_projects_list(filter_projects_line_edit.text))
	_tag_filter_bar.add_child(all_btn)
	for tag in tags:
		var b := Button.new()
		b.text = "#%s" % tag
		b.toggle_mode = true
		b.button_pressed = (_active_tag_filter == tag)
		b.pressed.connect(func():
			_active_tag_filter = "" if _active_tag_filter == tag else tag
			_build_projects_list(filter_projects_line_edit.text))
		_tag_filter_bar.add_child(b)


func _update_projects_list(_filter_text: String):
	_build_projects_list(_filter_text)


func reload() -> void:
	_build_projects_list(filter_projects_line_edit.text)


static func project_entries(raw: Array, query: String, tag_filter: String = "", tags_map: Dictionary = {}) -> Array[Dictionary]:
	var q: String = query.strip_edges().to_lower()
	var tf: String = tag_filter.strip_edges().to_lower()
	var entries: Array[Dictionary] = []
	for p in raw:
		var entry: Dictionary = {}
		if typeof(p) == TYPE_DICTIONARY:
			entry = p.duplicate()
		else:
			entry["name"] = str(p)
			entry["path"] = str(p)
		var label: String = str(entry.get("name", ""))
		var path: String = str(entry.get("path", ""))
		var ptags: Array = tags_map.get(path, [])
		if not tf.is_empty() and not ptags.has(tf):
			continue
		if not q.is_empty():
			var tag_match := false
			for t in ptags:
				if str(t).to_lower().contains(q):
					tag_match = true
					break
			if not label.to_lower().contains(q) and not path.to_lower().contains(q) and not tag_match:
				continue
		entries.append(entry)
	return entries


static func sort_project_entries(entries: Array[Dictionary], mode: String, favorites: Array[String]) -> void:
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return project_entry_before(a, b, mode, favorites))


## Sort order for the project list. Kept out of the sort lambda: older GDScript
## parsers reject a match block inside a lambda.
static func project_entry_before(a: Dictionary, b: Dictionary, mode: String, favorites: Array[String]) -> bool:
	var pa := str(a.get("path", ""))
	var pb := str(b.get("path", ""))
	var na := str(a.get("name", "")).to_lower()
	var nb := str(b.get("name", "")).to_lower()
	if mode == "last_opened":
		var la := str(a.get("last_opened", ""))
		var lb := str(b.get("last_opened", ""))
		if la != lb:
			return la > lb
		return na < nb
	if mode == "name":
		return na < nb
	if mode == "version":
		var va := str(a.get("editor_version", ""))
		var vb := str(b.get("editor_version", ""))
		if va != vb:
			return va > vb
		return na < nb
	var a_fav := favorites.has(pa)
	var b_fav := favorites.has(pb)
	if a_fav != b_fav:
		return a_fav
	return na < nb


func _build_projects_list(filter_text: String) -> void:
	_rebuild_tag_filter_bar()
	var query: String = filter_text.strip_edges()
	var tags_map: Dictionary = HubSettings.project_tags if HubSettings else {}
	var entries := project_entries(HubState.projects_list, query, _active_tag_filter, tags_map)
	var sort_mode: String = HubSettings.projects_sort_mode if HubSettings else "favorites"
	var favs: Array[String] = HubSettings.favorite_projects if HubSettings else []
	sort_project_entries(entries, sort_mode, favs)
	for child in project_list.get_children():
		project_list.remove_child(child)
		child.queue_free()
	var installed_editors: Array = HubState.installed_editors if HubState else []
	for entry in entries:
		var label: String = str(entry.get("name", ""))
		var path: String = str(entry.get("path", ""))
		var project_panel: ProjectPanel = PROJECT_PANEL_SCENE.instantiate()
		project_panel.project_path = path
		project_panel.project_name = label
		project_panel.open_project.connect(_on_open)
		project_panel.run_project.connect(_on_run)
		project_panel.remove_project.connect(_on_remove)
		project_panel.show_in_folder.connect(_on_show_in_folder)
		project_panel.favorite_changed.connect(_on_favorite_changed)
		project_panel.version_changed.connect(_on_version_changed)
		project_panel.locate_project.connect(_on_locate_project)
		project_panel.edit_tags_requested.connect(_on_edit_tags_requested)
		project_panel.launch_options_requested.connect(_on_launch_options_requested)
		project_panel.open_in_terminal_requested.connect(_on_open_in_terminal)
		project_panel.open_in_ide_requested.connect(_on_open_in_ide)
		project_panel.duplicate_project_requested.connect(_on_duplicate_project)
		project_panel.connect_games_requested.connect(func(p: String): connect_games_requested.emit(p))
		project_panel.publish_project_requested.connect(func(p: String): publish_project_requested.emit(p))
		project_panel.manage_editors_requested.connect(func(): manage_editors_requested.emit())
		project_list.add_child(project_panel)
		project_panel.configure_metadata(entry, installed_editors)
	var count := project_list.get_child_count()
	var total := HubState.projects_list.size()
	project_scroll.visible = count > 0
	empty_state.visible = count == 0
	if count == 0:
		if not query.is_empty() and total > 0:
			empty_title.text = Locale.fmt("No projects match \"%s\"", [query.substr(0, 60)])
			empty_body.text = Locale.fmt("Try a different name, or clear the search to see all %s.", [HubText.plural(total, "project")])
			empty_buttons.visible = false
		else:
			empty_title.text = "No projects yet"
			empty_body.text = "Start from a ready-made template, create an empty project, or import one you already have."
			empty_buttons.visible = true
		status.text = ""
	elif not query.is_empty():
		status.text = Locale.fmt("Showing %d of %s", [count, HubText.plural(total, "project")])
	else:
		status.text = Locale.fmt("%s · Double-click a project to open it in the editor", [HubText.plural(count, "project")])


func _default_parent_dir() -> String:
	if HubSettings and not HubSettings.last_project_parent.is_empty():
		return HubSettings.last_project_parent
	return HubStarters.default_parent_dir()


func _on_new_project() -> void:
	if new_path_edit.text.strip_edges().is_empty():
		new_path_edit.text = _default_parent_dir()
	new_name_edit.text = HubStarters.unique_project_name(new_path_edit.text, "My Game")
	_validate_new_form()
	new_dialog.popup_centered()
	new_name_edit.grab_focus.call_deferred()
	new_name_edit.select_all.call_deferred()


func _on_templates_hint() -> void:
	new_dialog.hide()
	browse_templates_requested.emit()


func _on_browse_new_parent() -> void:
	var start := new_path_edit.text.strip_edges()
	if not start.is_empty() and DirAccess.dir_exists_absolute(start):
		new_dir_dialog.current_dir = start
	new_dir_dialog.popup_centered_ratio(0.6)


func _validate_new_form() -> bool:
	var parent := new_path_edit.text.strip_edges()
	var project_name := new_name_edit.text.strip_edges()
	var target := HubStarters.target_dir(parent, project_name)
	new_target_label.text = Locale.fmt("Your project will be created in:\n%s", [target]) if not target.is_empty() else ""
	new_target_label.visible = not target.is_empty()
	var problem := HubStarters.location_problem(parent, project_name)
	new_problem_label.text = problem
	new_problem_label.visible = not problem.is_empty()
	new_dialog.get_ok_button().disabled = not problem.is_empty()
	return problem.is_empty()


func _on_new_project_confirmed() -> void:
	if not _validate_new_form():
		return
	var parent := new_path_edit.text.strip_edges()
	var project_name := new_name_edit.text.strip_edges()
	var target := HubStarters.target_dir(parent, project_name)
	if not DirAccess.dir_exists_absolute(parent):
		var mk := DirAccess.make_dir_recursive_absolute(parent)
		if mk != OK:
			new_problem_label.text = Locale.fmt("Couldn't create the folder %s. Choose a different location.", [parent])
			new_problem_label.visible = true
			return
	_set_action_busy(true)
	new_dialog.get_ok_button().disabled = true
	status.text = Locale.fmt("Creating %s…", [project_name])
	var do_git := _git_init_check != null and _git_init_check.button_pressed
	var data: Variant = await HubCli.projects_create_async(target, project_name, "", do_git)
	_set_action_busy(false)
	if data == null:
		var friendly := HubText.friendly_error(HubCli.get_last_error())
		new_problem_label.text = friendly
		new_problem_label.visible = true
		new_dialog.get_ok_button().disabled = false
		status.text = friendly
		return
	if HubSettings:
		HubSettings.set_last_project_parent(parent)
	new_dialog.hide()
	HubState.refresh_projects()
	reload()
	status.text = Locale.fmt("Created %s. Press Open Project to start working on it.", [project_name])


func _on_add() -> void:
	file_dialog.popup_centered_ratio(0.6)


func _on_scan() -> void:
	scan_dialog.popup_centered_ratio(0.6)


func _set_action_busy(busy: bool) -> void:
	new_btn.disabled = busy
	add_btn.disabled = busy
	scan_btn.disabled = busy
	if _add_menu:
		_add_menu.disabled = busy
	empty_new_btn.disabled = busy
	empty_import_btn.disabled = busy
	for child in project_list.get_children():
		child.busy = busy


func _report_cli_error() -> void:
	status.text = HubText.friendly_error(HubCli.get_last_error())


func _on_scan_dir_selected(_dir: String):
	status.text = Locale.fmt("Looking for projects in %s…", [_dir])
	_set_action_busy(true)
	var dir: DirAccess = DirAccess.open(_dir)
	if not dir:
		_set_action_busy(false)
		status.text = "Couldn't open that folder."
		return
	var found := 0
	var before := HubState.projects_list.size()
	if HubProject.is_project_dir(_dir):
		if await HubCli.projects_add_async(_dir) != null:
			found += 1
	dir.list_dir_begin()
	var next: String = dir.get_next()
	while next:
		if not dir.current_is_dir():
			next = dir.get_next()
			continue
		var _dir_path: String = _dir.path_join(next)
		if HubProject.is_project_dir(_dir_path):
			if await HubCli.projects_add_async(_dir_path) != null:
				found += 1
		next = dir.get_next()
	_set_action_busy(false)
	HubState.refresh_projects()
	reload()
	if found == 0:
		status.text = "No projects found in that folder. Projects have a project.godot or project.blazium file."
	else:
		var added := maxi(0, HubState.projects_list.size() - before)
		status.text = Locale.fmt("Found %s, %d new.", [HubText.plural(found, "project"), added])


func _on_project_file_selected(_file: String):
	var project_dir: String = HubProject.dir_from_path(_file)
	if project_dir.is_empty():
		status.text = "That isn't a project. Pick the project.godot or project.blazium file inside the project folder."
		return
	status.text = "Importing…"
	_set_action_busy(true)
	var data: Variant = await HubCli.projects_add_async(project_dir)
	_set_action_busy(false)
	if data == null:
		_report_cli_error()
		return
	HubState.refresh_projects()
	reload()
	status.text = Locale.fmt("Imported %s.", [project_dir.get_file()])


func _project_name_for(path: String) -> String:
	for p in HubState.projects_list:
		if typeof(p) == TYPE_DICTIONARY and str(p.get("path", "")) == path:
			return str(p.get("name", path.get_file()))
	return path.get_file()


func _on_remove(_path: String) -> void:
	if _path.is_empty():
		return
	_pending_remove = _path
	remove_dialog.dialog_text = Locale.fmt("Remove \"%s\" from your project list?\n\nThe project's files stay on your computer, and you can import it again any time.", [_project_name_for(_path)])
	remove_dialog.popup_centered()


func _on_remove_confirmed() -> void:
	var _path := _pending_remove
	_pending_remove = ""
	if _path.is_empty():
		return
	var project_name := _project_name_for(_path)
	status.text = Locale.fmt("Removing %s from the list…", [project_name])
	_set_action_busy(true)
	var data: Variant = await HubCli.projects_remove_async(_path)
	_set_action_busy(false)
	if data == null:
		_report_cli_error()
		return
	HubState.refresh_projects()
	reload()
	status.text = Locale.fmt("Removed %s from the list. Its files were not touched.", [project_name])


func _on_show_in_folder(_path: String) -> void:
	if DirAccess.dir_exists_absolute(_path):
		OS.shell_show_in_file_manager(_path)
	else:
		status.text = "That folder doesn't exist anymore. It may have been moved or deleted."


func _on_favorite_changed(_path: String, _favorite: bool) -> void:
	HubSettings.set_favorite_project(_path, _favorite)
	_build_projects_list(filter_projects_line_edit.text)


func _launch_args_for(path: String) -> Dictionary:
	if HubSettings == null:
		return {"driver": "", "args": PackedStringArray()}
	var opts := HubSettings.get_project_launch_options(path)
	var extra := PackedStringArray()
	var raw_args := str(opts.get("extra_args", "")).strip_edges()
	if not raw_args.is_empty():
		for tok in raw_args.split(" ", false):
			if not tok.is_empty():
				extra.append(tok)
	return {"driver": str(opts.get("rendering_driver", "")), "args": extra}


func _maybe_prompt_missing_editor(path: String, is_run: bool) -> bool:
	var last: Dictionary = HubCli.get_last_json()
	if not bool(last.get("missing_editor", false)):
		return false
	var req_ver := str(last.get("required_version", "")).strip_edges()
	if req_ver.is_empty():
		return false
	_pending_missing_path = path
	_pending_missing_version = req_ver
	_pending_missing_channel = str(last.get("channel", "release")).strip_edges()
	_pending_missing_run = is_run
	_missing_editor_dialog.dialog_text = Locale.fmt("This project is pinned to Blazium %s, which is not installed.\n\nInstall Blazium %s now and %s the project?", [req_ver, req_ver, "run" if is_run else "open"])
	_missing_editor_dialog.popup_centered()
	return true


func _on_install_missing_confirmed() -> void:
	var path := _pending_missing_path
	var ver := _pending_missing_version
	var ch := _pending_missing_channel
	var is_run := _pending_missing_run
	_pending_missing_path = ""
	if ver.is_empty():
		return
	status.text = Locale.fmt("Installing Blazium %s…", [ver])
	_set_action_busy(true)
	var res: Variant = await HubCli.install_async(ver, ch)
	_set_action_busy(false)
	if res == null:
		_report_cli_error()
		return
	if HubState:
		HubState.refresh_editors()
	reload()
	if is_run:
		_on_run(path)
	else:
		_on_open(path)


func _on_version_changed(path: String, new_version: String) -> void:
	if path.is_empty():
		return
	if not new_version.is_empty() and not HubSanitize.is_valid_version(new_version):
		status.text = "Invalid editor version."
		reload()
		return
	_pending_pin_path = path
	_pending_pin_version = new_version
	var old_ver := ""
	for p in HubState.projects_list:
		if typeof(p) == TYPE_DICTIONARY and str(p.get("path", "")) == path:
			old_ver = str(p.get("editor_version", "")).strip_edges()
			break
	if not new_version.is_empty() and not old_ver.is_empty() and new_version != old_ver:
		_upgrade_backup_dialog.dialog_text = Locale.fmt("Switch \"%s\" from Blazium %s to %s?\n\nCreating a backup copies project.blazium / project.godot before updating the version pin.", [_project_name_for(path), old_ver, new_version])
		_upgrade_backup_dialog.popup_centered()
	else:
		_apply_version_pin(false)


func _backup_project_settings(path: String) -> void:
	for fname in ["project.blazium", "project.godot"]:
		var src := path.path_join(fname)
		if FileAccess.file_exists(src):
			var stamp := Time.get_datetime_string_from_system().replace(":", "-")
			var dst := path.path_join("%s.bak.%s" % [fname, stamp])
			var content := FileAccess.get_file_as_string(src)
			var f := FileAccess.open(dst, FileAccess.WRITE)
			if f != null:
				f.store_string(content)
				f.close()
			break


func _apply_version_pin(make_backup: bool) -> void:
	var path := _pending_pin_path
	var ver := _pending_pin_version
	_pending_pin_path = ""
	_pending_pin_version = ""
	if path.is_empty():
		return
	if make_backup:
		_backup_project_settings(path)
	status.text = Locale.fmt("Updating editor pin for %s…", [_project_name_for(path)])
	_set_action_busy(true)
	var data: Variant = await HubCli.projects_set_version_async(path, ver)
	_set_action_busy(false)
	if data == null:
		_report_cli_error()
		reload()
		return
	HubState.refresh_projects()
	reload()
	status.text = Locale.fmt("Pinned %s to %s.", [_project_name_for(path), ver if not ver.is_empty() else "Default Editor"])


func _on_locate_project(old_path: String) -> void:
	_pending_locate_old = old_path
	_locate_dialog.popup_centered_ratio(0.6)


func _on_locate_dir_selected(new_dir: String) -> void:
	var old_path := _pending_locate_old
	_pending_locate_old = ""
	if not HubProject.is_project_dir(new_dir):
		status.text = "Selected folder does not contain project.blazium or project.godot."
		return
	_set_action_busy(true)
	if not old_path.is_empty():
		await HubCli.projects_remove_async(old_path)
	var data: Variant = await HubCli.projects_add_async(new_dir)
	_set_action_busy(false)
	if data == null:
		_report_cli_error()
		return
	HubState.refresh_projects()
	reload()
	status.text = Locale.fmt("Relocated project to %s.", [new_dir])


func _on_edit_tags_requested(path: String) -> void:
	_tags_target_path = path
	var existing := HubSettings.get_project_tags(path) if HubSettings else []
	_tags_edit.text = ", ".join(existing)
	_tags_dialog.popup_centered()


func _on_tags_confirmed() -> void:
	if _tags_target_path.is_empty() or HubSettings == null:
		return
	var raw := _tags_edit.text.split(",", false)
	var tags: Array = []
	for item in raw:
		tags.append(item.strip_edges())
	HubSettings.set_project_tags(_tags_target_path, tags)
	_tags_target_path = ""
	reload()


func _on_launch_options_requested(path: String) -> void:
	_launch_target_path = path
	var opts := HubSettings.get_project_launch_options(path) if HubSettings else {"rendering_driver": "", "extra_args": ""}
	var drv := str(opts.get("rendering_driver", ""))
	var drv_idx: int = {"": 0, "vulkan": 1, "opengl3": 2, "d3d12": 3}.get(drv, 0)
	_launch_driver_opt.select(drv_idx)
	_launch_args_edit.text = str(opts.get("extra_args", ""))
	_launch_opts_dialog.popup_centered()


func _on_launch_opts_confirmed() -> void:
	if _launch_target_path.is_empty() or HubSettings == null:
		return
	var drivers := ["", "vulkan", "opengl3", "d3d12"]
	var idx := _launch_driver_opt.selected
	var drv: String = drivers[idx] if idx >= 0 and idx < drivers.size() else ""
	HubSettings.set_project_launch_options(_launch_target_path, drv, _launch_args_edit.text)
	_launch_target_path = ""
	status.text = "Saved launch options."


func _on_open_in_terminal(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		status.text = "Project folder does not exist."
		return
	if OS.get_name() == "Windows":
		OS.create_process("cmd.exe", PackedStringArray(["/c", "start", "cmd", "/k", "cd /d \"%s\"" % path]))
	elif OS.get_name() == "macOS":
		OS.create_process("open", PackedStringArray(["-a", "Terminal", path]))
	else:
		OS.create_process("x-terminal-emulator", PackedStringArray(["--working-directory", path]))


func _on_open_in_ide(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		status.text = "Project folder does not exist."
		return
	for bin in ["cursor", "code"]:
		var pid := OS.create_process(bin, PackedStringArray([path]))
		if pid > 0:
			status.text = Locale.fmt("Opened %s in %s.", [_project_name_for(path), bin])
			return
	status.text = "Could not find Cursor or VS Code on PATH."


func _on_duplicate_project(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		status.text = "Project folder does not exist."
		return
	var parent := path.get_base_dir()
	var base := path.get_file()
	var dest := parent.path_join(base + "_copy")
	var n := 2
	while DirAccess.dir_exists_absolute(dest):
		dest = parent.path_join("%s_copy%d" % [base, n])
		n += 1
	status.text = Locale.fmt("Duplicating %s…", [base])
	_set_action_busy(true)
	var code := -1
	if OS.get_name() == "Windows":
		code = OS.execute("robocopy", PackedStringArray([path, dest, "/E", "/XD", ".godot", ".git"]))
		code = 0 if code >= 0 and code < 8 else code
	else:
		code = OS.execute("cp", PackedStringArray(["-r", path, dest]))
	if code != 0:
		_set_action_busy(false)
		status.text = "Failed to duplicate project folder."
		return
	await HubCli.projects_add_async(dest)
	_set_action_busy(false)
	HubState.refresh_projects()
	reload()
	status.text = Locale.fmt("Duplicated project to %s.", [dest])


func _on_clone_git_pressed() -> void:
	_clone_url_edit.text = ""
	_clone_dir_edit.text = _default_parent_dir()
	_clone_dialog.popup_centered()


func _on_clone_confirmed() -> void:
	var url := _clone_url_edit.text.strip_edges()
	var parent := _clone_dir_edit.text.strip_edges()
	if url.is_empty() or parent.is_empty():
		status.text = "Enter both a Git URL and destination folder."
		return
	if not (url.begins_with("https://") or url.begins_with("git@")):
		status.text = "Only https:// or git@ repository URLs are allowed."
		return
	var repo_name := url.get_file().trim_suffix(".git")
	if repo_name.is_empty():
		repo_name = "cloned_project"
	var dest := parent.path_join(repo_name)
	status.text = Locale.fmt("Cloning %s…", [repo_name])
	_set_action_busy(true)
	var out: Array = []
	var code := OS.execute("git", PackedStringArray(["clone", "--depth", "1", url, dest]), out, true)
	if code != 0:
		_set_action_busy(false)
		status.text = Locale.fmt("git clone failed: %s", [("\n".join(out)).substr(0, 160)])
		return
	if HubProject.is_project_dir(dest):
		await HubCli.projects_add_async(dest)
	_set_action_busy(false)
	HubState.refresh_projects()
	reload()
	status.text = Locale.fmt("Cloned %s into %s.", [repo_name, dest])


func _on_open(_path: String) -> void:
	if _path.is_empty():
		return
	var project_name := _project_name_for(_path)
	status.text = Locale.fmt("Opening %s in the editor…", [project_name])
	_set_action_busy(true)
	var lopts := _launch_args_for(_path)
	var data: Variant = await HubCli.open_project_async(_path, "", lopts["driver"], lopts["args"])
	_set_action_busy(false)
	if data == null:
		if not _maybe_prompt_missing_editor(_path, false):
			_report_cli_error()
		return
	status.text = Locale.fmt("The editor is starting with %s. It can take a moment.", [project_name])
	HubState.refresh_projects()


func _on_run(_path: String) -> void:
	if _path.is_empty():
		return
	var project_name := _project_name_for(_path)
	status.text = Locale.fmt("Starting %s…", [project_name])
	_set_action_busy(true)
	var lopts := _launch_args_for(_path)
	var data: Variant = await HubCli.run_project_async(_path, "", lopts["driver"], lopts["args"])
	_set_action_busy(false)
	if data == null:
		if not _maybe_prompt_missing_editor(_path, true):
			_report_cli_error()
		return
	status.text = Locale.fmt("%s is running.", [project_name])
	HubState.refresh_projects()


func _on_add_menu(id: int) -> void:
	if id == 0:
		_on_add()
	elif id == 1:
		_on_scan()
	elif id == 2:
		_on_clone_git_pressed()
