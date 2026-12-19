@tool
class_name ProjectPanel
extends PanelContainer

signal open_project(_path: String)
signal run_project(_path: String)
signal remove_project(_path: String)
signal show_in_folder(_path: String)
signal favorite_changed(_path: String, favorite: bool)
signal version_changed(_path: String, version: String)
signal locate_project(_path: String)
signal edit_tags_requested(_path: String)
signal launch_options_requested(_path: String)
signal open_in_terminal_requested(_path: String)
signal open_in_ide_requested(_path: String)
signal duplicate_project_requested(_path: String)
signal connect_games_requested(_path: String)
signal publish_project_requested(_path: String)

const MENU_REMOVE := 0
const MENU_SHOW_FOLDER := 1
const MENU_OPEN_TERMINAL := 2
const MENU_OPEN_IDE := 3
const MENU_EDIT_TAGS := 4
const MENU_LAUNCH_OPTIONS := 5
const MENU_DUPLICATE := 6
const MENU_CONNECT_GAMES := 7
const MENU_PUBLISH := 8

@export var project_name: String:
	set(v):
		project_name = v
		if is_node_ready():
			project_name_label.text = v

@export var project_path: String:
	set(v):
		project_path = v
		if is_node_ready():
			project_path_label.text = v
			project_path_label.tooltip_text = v
			var icon_path: String = project_path.path_join("icon.svg")
			if FileAccess.file_exists(icon_path):
				var _str: String = FileAccess.get_file_as_string(icon_path)
				var image = Image.new()
				image.load_svg_from_string(_str)
				var tex: ImageTexture = ImageTexture.create_from_image(image)
				project_icon_texture_rect.texture = tex

var pinned_version: String = ""
var last_opened: String = ""
var missing_dir: bool = false
var git_branch: String = ""
var uses_csharp: bool = false
var project_tags: Array[String] = []

var _version_values: Array[String] = []
var _populating_versions: bool = false
var _meta_row: HBoxContainer = null
var _meta_label: Label = null
var _locate_btn: Button = null

var focus_style: StyleBoxFlat
var draw_focus_border: bool = false
var busy: bool = false:
	set(v):
		busy = v
		if is_node_ready():
			open_project_button.disabled = busy or missing_dir
			run_project_button.disabled = busy or missing_dir
			project_settings_button.disabled = busy
			blazium_version_button.disabled = busy or missing_dir

@onready var project_icon_texture_rect: TextureRect = %ProjectIconTextureRect
@onready var project_name_label: Label = %ProjectNameLabel
@onready var project_path_label: Label = %ProjectPathLabel
@onready var blazium_version_button: OptionButton = %BlaziumVersionButton
@onready var open_project_button: Button = %OpenProjectButton
@onready var run_project_button: Button = %RunProjectButton
@onready var project_settings_button: MenuButton = %ProjectSettingsButton
@onready var favorite_button: TextureButton = %FavoriteButton


func _ready() -> void:
	project_path_label.mouse_filter = Control.MOUSE_FILTER_PASS
	get_viewport().gui_focus_changed.connect(_on_gui_focus_changed)
	project_name = project_name
	project_path = project_path
	busy = busy
	if HubSettings:
		favorite_button.button_pressed = HubSettings.is_favorite_project(project_path)
	favorite_button.toggled.connect(_on_favorite_toggled)
	open_project_button.pressed.connect(_on_open_project_pressed)
	run_project_button.pressed.connect(_on_run_project_pressed)
	blazium_version_button.item_selected.connect(_on_version_selected)
	_setup_context_menu()
	_ensure_meta_row()
	_refresh_meta_row()


func _setup_context_menu() -> void:
	var popup := project_settings_button.get_popup()
	popup.clear()
	popup.add_item("Show in folder", MENU_SHOW_FOLDER)
	popup.add_item("Open in Terminal", MENU_OPEN_TERMINAL)
	popup.add_item("Open in Code Editor", MENU_OPEN_IDE)
	popup.add_separator()
	popup.add_item("Edit Tags…", MENU_EDIT_TAGS)
	popup.add_item("Launch Options…", MENU_LAUNCH_OPTIONS)
	popup.add_item("Duplicate Project…", MENU_DUPLICATE)
	popup.add_separator()
	popup.add_item("Connect to Blazium Games…", MENU_CONNECT_GAMES)
	popup.add_item("Publish…", MENU_PUBLISH)
	popup.add_separator()
	popup.add_item("Remove from list", MENU_REMOVE)
	if not popup.id_pressed.is_connected(_on_settings_menu_id_pressed):
		popup.id_pressed.connect(_on_settings_menu_id_pressed)


func _ensure_meta_row() -> void:
	if _meta_row != null:
		return
	var parent_box := project_path_label.get_parent()
	if parent_box == null:
		return
	_meta_row = HBoxContainer.new()
	_meta_row.add_theme_constant_override("separation", 8)
	_meta_label = Label.new()
	_meta_label.add_theme_font_size_override("font_size", 12)
	_meta_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.92, 0.78))
	_meta_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_meta_label.clip_text = true
	_meta_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_meta_row.add_child(_meta_label)
	_locate_btn = Button.new()
	_locate_btn.text = "Locate Folder…"
	_locate_btn.visible = false
	_locate_btn.pressed.connect(func(): locate_project.emit(project_path))
	_meta_row.add_child(_locate_btn)
	parent_box.add_child(_meta_row)


func configure_metadata(entry: Dictionary, installed_editors: Array) -> void:
	pinned_version = str(entry.get("editor_version", "")).strip_edges()
	last_opened = str(entry.get("last_opened", "")).strip_edges()
	missing_dir = bool(entry.get("missing_dir", false))
	git_branch = str(entry.get("git_branch", "")).strip_edges()
	uses_csharp = bool(entry.get("uses_csharp", false))
	if HubSettings:
		project_tags = HubSettings.get_project_tags(project_path)
	if is_node_ready():
		populate_versions(installed_editors, pinned_version)
		_refresh_meta_row()
		busy = busy


func populate_versions(installed_editors: Array, current_pin: String) -> void:
	_populating_versions = true
	blazium_version_button.clear()
	_version_values.clear()
	blazium_version_button.add_item("Default Editor")
	_version_values.append("")
	var found_idx := 0
	var seen: Dictionary = {}
	var selected_is_mono := false
	for ed in installed_editors:
		if typeof(ed) != TYPE_DICTIONARY:
			continue
		var ver := str(ed.get("version", "")).strip_edges()
		if ver.is_empty() or seen.has(ver):
			continue
		seen[ver] = true
		var is_mono := bool(ed.get("mono", false))
		var label := "Blazium %s%s" % [ver, " (.NET)" if is_mono else ""]
		blazium_version_button.add_item(label)
		_version_values.append(ver)
		if ver == current_pin:
			found_idx = _version_values.size() - 1
			selected_is_mono = is_mono
	if not current_pin.is_empty() and found_idx == 0:
		blazium_version_button.add_item("Blazium %s (not installed)" % current_pin)
		_version_values.append(current_pin)
		found_idx = _version_values.size() - 1
	blazium_version_button.select(found_idx)
	blazium_version_button.visible = true
	if uses_csharp and not current_pin.is_empty() and seen.has(current_pin) and not selected_is_mono:
		blazium_version_button.tooltip_text = "Warning: C# project (.csproj) pinned to a non-Mono editor build"
	else:
		blazium_version_button.tooltip_text = "Pinned Blazium editor build for this project"
	_populating_versions = false


func _on_version_selected(index: int) -> void:
	if _populating_versions or index < 0 or index >= _version_values.size():
		return
	var chosen := _version_values[index]
	if chosen == pinned_version:
		return
	version_changed.emit(project_path, chosen)


func _refresh_meta_row() -> void:
	if _meta_label == null:
		return
	var parts: Array[String] = []
	if missing_dir:
		parts.append("Missing folder")
		_meta_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45, 0.95))
	else:
		_meta_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.92, 0.78))
	if not last_opened.is_empty():
		parts.append("Opened %s" % last_opened.substr(0, 10))
	if not git_branch.is_empty():
		parts.append("git:%s" % git_branch)
	if uses_csharp:
		parts.append("C#/.NET")
	for tag in project_tags:
		parts.append("#%s" % tag)
	_meta_label.text = " · ".join(parts)
	_meta_row.visible = not parts.is_empty() or missing_dir
	if _locate_btn:
		_locate_btn.visible = missing_dir


func _on_settings_menu_id_pressed(id: int) -> void:
	match id:
		MENU_REMOVE:
			remove_project.emit(project_path)
		MENU_SHOW_FOLDER:
			show_in_folder.emit(project_path)
		MENU_OPEN_TERMINAL:
			open_in_terminal_requested.emit(project_path)
		MENU_OPEN_IDE:
			open_in_ide_requested.emit(project_path)
		MENU_EDIT_TAGS:
			edit_tags_requested.emit(project_path)
		MENU_LAUNCH_OPTIONS:
			launch_options_requested.emit(project_path)
		MENU_DUPLICATE:
			duplicate_project_requested.emit(project_path)
		MENU_CONNECT_GAMES:
			connect_games_requested.emit(project_path)
		MENU_PUBLISH:
			publish_project_requested.emit(project_path)


func _on_favorite_toggled(pressed: bool) -> void:
	favorite_changed.emit(project_path, pressed)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.double_click:
		if not missing_dir:
			open_project.emit(project_path)


func _draw() -> void:
	if has_focus() or draw_focus_border:
		if focus_style != null:
			focus_style.draw(get_canvas_item(), Rect2(Vector2.ZERO, size))


func _on_open_project_pressed() -> void:
	open_project.emit(project_path)


func _on_run_project_pressed() -> void:
	run_project.emit(project_path)


func _on_gui_focus_changed(node: Control):
	if node == self:
		return
	draw_focus_border = is_ancestor_of(node)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_FOCUS_ENTER:
		pass
	elif what == NOTIFICATION_FOCUS_EXIT:
		pass
	elif what == NOTIFICATION_THEME_CHANGED:
		focus_style = get_theme_stylebox("focus", "Button").duplicate()
		focus_style.set_corner_radius_all(8)
		#focus_style.corner_radius_bottom_right = 0
		focus_style.set_border_width_all(2)
