extends VBoxContainer

## Asks main to switch to the Templates page.
signal browse_templates_requested()

const PROJECT_PANEL_SCENE: PackedScene = preload("res://scenes/views/project_panel.tscn")
const HubProject = preload("res://scripts/gdscript/hub_project.gd")
const HubStarters = preload("res://scripts/gdscript/hub_starters.gd")
const HubText = preload("res://scripts/gdscript/hub_text.gd")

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
	reload()


func _update_projects_list(_filter_text: String):
	_build_projects_list(_filter_text)


func reload() -> void:
	_build_projects_list(filter_projects_line_edit.text)


static func project_entries(raw: Array, query: String) -> Array[Dictionary]:
	var q: String = query.strip_edges().to_lower()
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
		if not q.is_empty() and not label.to_lower().contains(q) and not path.to_lower().contains(q):
			continue
		entries.append(entry)
	return entries


func _build_projects_list(filter_text: String) -> void:
	var query: String = filter_text.strip_edges()
	var entries := project_entries(HubState.projects_list, query)
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_fav: bool = HubSettings.is_favorite_project(str(a.get("path", "")))
		var b_fav: bool = HubSettings.is_favorite_project(str(b.get("path", "")))
		if a_fav == b_fav:
			return str(a.get("name", "")).to_lower() < str(b.get("name", "")).to_lower()
		return a_fav and not b_fav)
	for child in project_list.get_children():
		project_list.remove_child(child)
		child.queue_free()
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
		project_list.add_child(project_panel)
	var count := project_list.get_child_count()
	var total := HubState.projects_list.size()
	project_scroll.visible = count > 0
	empty_state.visible = count == 0
	if count == 0:
		if not query.is_empty() and total > 0:
			empty_title.text = "No projects match \"%s\"" % query.substr(0, 60)
			empty_body.text = "Try a different name, or clear the search to see all %s." % HubText.plural(total, "project")
			empty_buttons.visible = false
		else:
			empty_title.text = "No projects yet"
			empty_body.text = "Start from a ready-made template, create an empty project, or import one you already have."
			empty_buttons.visible = true
		status.text = ""
	elif not query.is_empty():
		status.text = "Showing %d of %s" % [count, HubText.plural(total, "project")]
	else:
		status.text = "%s · Double-click a project to open it in the editor" % HubText.plural(count, "project")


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
	new_target_label.text = "Your project will be created in:\n%s" % target if not target.is_empty() else ""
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
			new_problem_label.text = "Couldn't create the folder %s. Choose a different location." % parent
			new_problem_label.visible = true
			return
	_set_action_busy(true)
	new_dialog.get_ok_button().disabled = true
	status.text = "Creating %s…" % project_name
	var data: Variant = await HubCli.projects_create_async(target, project_name)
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
	status.text = "Created %s. Press Open Project to start working on it." % project_name


func _on_add() -> void:
	file_dialog.popup_centered_ratio(0.6)


func _on_scan() -> void:
	scan_dialog.popup_centered_ratio(0.6)


func _set_action_busy(busy: bool) -> void:
	new_btn.disabled = busy
	add_btn.disabled = busy
	scan_btn.disabled = busy
	empty_new_btn.disabled = busy
	empty_import_btn.disabled = busy
	for child in project_list.get_children():
		child.busy = busy


func _report_cli_error() -> void:
	status.text = HubText.friendly_error(HubCli.get_last_error())


func _on_scan_dir_selected(_dir: String):
	status.text = "Looking for projects in %s…" % _dir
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
		status.text = "Found %s, %d new." % [HubText.plural(found, "project"), added]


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
	status.text = "Imported %s." % project_dir.get_file()


func _project_name_for(path: String) -> String:
	for p in HubState.projects_list:
		if typeof(p) == TYPE_DICTIONARY and str(p.get("path", "")) == path:
			return str(p.get("name", path.get_file()))
	return path.get_file()


func _on_remove(_path: String) -> void:
	if _path.is_empty():
		return
	_pending_remove = _path
	remove_dialog.dialog_text = "Remove \"%s\" from your project list?\n\nThe project's files stay on your computer, and you can import it again any time." % _project_name_for(_path)
	remove_dialog.popup_centered()


func _on_remove_confirmed() -> void:
	var _path := _pending_remove
	_pending_remove = ""
	if _path.is_empty():
		return
	var project_name := _project_name_for(_path)
	status.text = "Removing %s from the list…" % project_name
	_set_action_busy(true)
	var data: Variant = await HubCli.projects_remove_async(_path)
	_set_action_busy(false)
	if data == null:
		_report_cli_error()
		return
	HubState.refresh_projects()
	reload()
	status.text = "Removed %s from the list. Its files were not touched." % project_name


func _on_show_in_folder(_path: String) -> void:
	if DirAccess.dir_exists_absolute(_path):
		OS.shell_show_in_file_manager(_path)
	else:
		status.text = "That folder doesn't exist anymore. It may have been moved or deleted."


func _on_favorite_changed(_path: String, _favorite: bool) -> void:
	HubSettings.set_favorite_project(_path, _favorite)
	_build_projects_list(filter_projects_line_edit.text)


func _on_open(_path: String) -> void:
	if _path.is_empty():
		return
	var project_name := _project_name_for(_path)
	status.text = "Opening %s in the editor…" % project_name
	_set_action_busy(true)
	var data: Variant = await HubCli.open_project_async(_path)
	_set_action_busy(false)
	if data == null:
		_report_cli_error()
		return
	status.text = "The editor is starting with %s. It can take a moment." % project_name
	HubState.refresh_projects()


func _on_run(_path: String) -> void:
	if _path.is_empty():
		return
	var project_name := _project_name_for(_path)
	status.text = "Starting %s…" % project_name
	_set_action_busy(true)
	var data: Variant = await HubCli.run_project_async(_path)
	_set_action_busy(false)
	if data == null:
		_report_cli_error()
		return
	status.text = "%s is running." % project_name
	HubState.refresh_projects()
