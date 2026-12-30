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
signal manage_editors_requested()

const MENU_REMOVE := 0
const MENU_SHOW_FOLDER := 1
const MENU_OPEN_TERMINAL := 2
const MENU_OPEN_IDE := 3
const MENU_EDIT_TAGS := 4
const MENU_LAUNCH_OPTIONS := 5
const MENU_DUPLICATE := 6
const MENU_CONNECT_GAMES := 7
const MENU_PUBLISH := 8

const EYE_ICON := preload("res://assets/icons/eye.svg")
const EYE_OFF_ICON := preload("res://assets/icons/eye_off.svg")
const EDIT_ICON := preload("res://assets/icons/edit.svg")
const HIDDEN_PATH_PREFIX := "****/"
const HubProject = preload("res://scripts/gdscript/hub_project.gd")
const DEFAULT_PROJECT_ICON := preload("res://icon.svg")

@export var project_name: String:
	set(v):
		project_name = v
		if is_node_ready():
			project_name_label.text = v

@export var project_path: String:
	set(v):
		project_path = v
		if is_node_ready():
			_refresh_path_label()
			var image := HubProject.load_project_icon(project_path)
			project_icon_texture_rect.texture = ImageTexture.create_from_image(image) if image != null else DEFAULT_PROJECT_ICON

var pinned_version: String = ""
var last_opened: String = ""
var missing_dir: bool = false
var git_branch: String = ""
var uses_csharp: bool = false
var project_tags: Array[String] = []

var _version_values: Array[String] = []
var _version_labels: Array[String] = []
var _version_index: int = 0
var _installed_editors: Array = []
var _version_dialog: ConfirmationDialog = null
var _version_list: ItemList = null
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
@onready var blazium_version_button: Button = %BlaziumVersionButton
@onready var path_toggle_button: TextureButton = %PathToggleButton
@onready var open_project_button: Button = %OpenProjectButton
@onready var run_project_button: Button = %RunProjectButton
@onready var project_settings_button: MenuButton = %ProjectSettingsButton
@onready var favorite_button: TextureButton = %FavoriteButton


func _ready() -> void:
	project_name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	project_path_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	project_path_label.mouse_filter = Control.MOUSE_FILTER_PASS
	path_toggle_button.texture_normal = EYE_ICON
	path_toggle_button.texture_pressed = EYE_OFF_ICON
	path_toggle_button.toggled.connect(func(_on): _refresh_path_label())
	blazium_version_button.icon = EDIT_ICON
	blazium_version_button.add_theme_constant_override("icon_max_width", 14)
	blazium_version_button.add_theme_constant_override("h_separation", 6)
	# A quiet outlined chip, so it reads as something you can click.
	var chip := StyleBoxFlat.new()
	chip.bg_color = Color(1, 1, 1, 0.04)
	chip.border_color = Color(1, 1, 1, 0.18)
	chip.set_border_width_all(1)
	chip.set_corner_radius_all(8)
	chip.content_margin_left = 10
	chip.content_margin_right = 8
	chip.content_margin_top = 4
	chip.content_margin_bottom = 4
	var chip_hover := chip.duplicate()
	chip_hover.bg_color = Color(0.75, 0.48, 0.88, 0.18)
	chip_hover.border_color = Color(0.75, 0.48, 0.88, 0.9)
	for st in ["normal", "focus"]:
		blazium_version_button.add_theme_stylebox_override(st, chip)
	for st in ["hover", "pressed", "hover_pressed"]:
		blazium_version_button.add_theme_stylebox_override(st, chip_hover)
	blazium_version_button.flat = false
	get_viewport().gui_focus_changed.connect(_on_gui_focus_changed)
	project_name = project_name
	project_path = project_path
	busy = busy
	if HubSettings:
		favorite_button.button_pressed = HubSettings.is_favorite_project(project_path)
	favorite_button.toggled.connect(_on_favorite_toggled)
	for tb in [favorite_button, path_toggle_button]:
		add_hover_tint(tb)
	open_project_button.pressed.connect(_on_open_project_pressed)
	run_project_button.pressed.connect(_on_run_project_pressed)
	blazium_version_button.pressed.connect(open_version_picker)
	_setup_context_menu()
	_ensure_meta_row()
	_refresh_meta_row()


## Icon buttons dim a little at rest and brighten under the mouse, so they read as clickable.
static func add_hover_tint(tb: TextureButton) -> void:
	if tb == null or tb.has_meta("hover_tint"):
		return
	tb.set_meta("hover_tint", true)
	tb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tb.self_modulate = Color(1, 1, 1, 0.72)
	tb.mouse_entered.connect(func(): tb.self_modulate = Color(1.25, 1.15, 1.35, 1))
	tb.mouse_exited.connect(func(): tb.self_modulate = Color(1, 1, 1, 0.72))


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
	var parent_box := project_path_label.get_parent().get_parent()
	if parent_box == null:
		return
	_meta_row = HBoxContainer.new()
	_meta_row.add_theme_constant_override("separation", 8)
	_meta_label = Label.new()
	_meta_label.add_theme_font_size_override("font_size", 13)
	_meta_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.92, 0.85))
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


## "****/<folder>" until the eye button is toggled, then the full path.
static func short_path(path: String) -> String:
	var p := path.replace("\\", "/").trim_suffix("/")
	var folder := p.get_file()
	return HIDDEN_PATH_PREFIX + folder if not folder.is_empty() else p


func _refresh_path_label() -> void:
	var full := project_path
	var show_full := path_toggle_button != null and path_toggle_button.button_pressed
	project_path_label.text = full if show_full else short_path(full)
	project_path_label.tooltip_text = full
	if path_toggle_button != null:
		path_toggle_button.tooltip_text = "Hide the full path" if show_full else "Show the full path"


## Build the version choices: Default editor, every installed version, and the
## pinned one even when it isn't installed any more.
static func version_choices(installed_editors: Array, current_pin: String) -> Dictionary:
	var values: Array[String] = [""]
	var labels: Array[String] = ["Default editor"]
	var mono: Array[bool] = [false]
	var seen: Dictionary = {}
	for ed in installed_editors:
		if typeof(ed) != TYPE_DICTIONARY:
			continue
		var ver := str(ed.get("version", "")).strip_edges()
		if ver.is_empty() or seen.has(ver):
			continue
		seen[ver] = true
		var is_mono := bool(ed.get("mono", false))
		values.append(ver)
		labels.append(Locale.fmt("Blazium %s%s", [ver, Locale.say(" (.NET)") if is_mono else ""]))
		mono.append(is_mono)
	var index := values.find(current_pin) if not current_pin.is_empty() else 0
	if index < 0:
		values.append(current_pin)
		labels.append(Locale.fmt("Blazium %s (not installed)", [current_pin]))
		mono.append(false)
		index = values.size() - 1
	return {"values": values, "labels": labels, "mono": mono, "index": index, "installed": seen}


func populate_versions(installed_editors: Array, current_pin: String) -> void:
	_installed_editors = installed_editors
	var c := version_choices(installed_editors, current_pin)
	_version_values = c["values"]
	_version_labels = c["labels"]
	_version_index = int(c["index"])
	var label := _version_labels[_version_index]
	blazium_version_button.text = label.trim_prefix("Blazium ") if _version_index > 0 else label
	var selected_is_mono: bool = (c["mono"] as Array)[_version_index]
	if uses_csharp and not current_pin.is_empty() and (c["installed"] as Dictionary).has(current_pin) and not selected_is_mono:
		blazium_version_button.tooltip_text = "Warning: C# project (.csproj) pinned to a non-.NET editor build. Click to change it."
		blazium_version_button.add_theme_color_override("font_color", Color(1.0, 0.72, 0.4))
	else:
		blazium_version_button.tooltip_text = "Blazium editor version for this project. Click to change it."
		blazium_version_button.remove_theme_color_override("font_color")


func open_version_picker() -> void:
	if busy or missing_dir:
		return
	if _version_dialog == null:
		_version_dialog = ConfirmationDialog.new()
		Locale.bind_title(_version_dialog, "Editor version")
		_version_dialog.ok_button_text = "Use this version"
		_version_dialog.min_size = Vector2i(380, 340)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 8)
		_version_dialog.add_child(col)
		var hint := Label.new()
		hint.name = "Hint"
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size = Vector2(300, 0)
		col.add_child(hint)
		_version_list = ItemList.new()
		_version_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_version_list.custom_minimum_size = Vector2(300, 180)
		_version_list.item_activated.connect(func(_i): _confirm_version_choice())
		col.add_child(_version_list)
		_version_dialog.add_button("Manage editors…", false, "manage_editors")
		_version_dialog.custom_action.connect(func(action: StringName):
			if action == &"manage_editors":
				_version_dialog.hide()
				manage_editors_requested.emit())
		_version_dialog.confirmed.connect(_confirm_version_choice)
		add_child(_version_dialog)
	var hint_label := _find_hint()
	hint_label.text = Locale.fmt("Which Blazium editor opens \"%s\"? Default editor uses whatever is set as the default in Editors.", [project_name])
	_version_list.clear()
	for i in _version_labels.size():
		var text := _version_labels[i] + ("   (current)" if i == _version_index else "")
		_version_list.add_item(text)
	_version_list.select(_version_index)
	_version_list.ensure_current_is_visible()
	_version_dialog.popup_centered()
	_version_list.grab_focus()


func _find_hint() -> Label:
	for c in _version_dialog.get_children():
		if c is VBoxContainer:
			return c.get_node("Hint")
	return null


func _confirm_version_choice() -> void:
	var sel := _version_list.get_selected_items()
	if _version_dialog.visible:
		_version_dialog.hide()
	if sel.is_empty():
		return
	var index := int(sel[0])
	if index < 0 or index >= _version_values.size():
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
		_meta_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.92, 0.85))
	if not last_opened.is_empty():
		parts.append(Locale.fmt("Opened %s", [last_opened.substr(0, 10)]))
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
