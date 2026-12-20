extends RefCounted
## Detect Blazium/Godot project roots. Prefer project.blazium, then project.godot.

const FILE_BLAZIUM := "project.blazium"
const FILE_GODOT := "project.godot"

const PROJECT_FILE_FILTERS: PackedStringArray = [
	"project.blazium, project.godot ; Blazium / Godot project",
	"*.blazium, *.godot ; Project settings",
]


static func is_project_settings_file(path: String) -> bool:
	var name: String = path.get_file()
	return name == FILE_BLAZIUM or name == FILE_GODOT


static func settings_file_name(dir: String) -> String:
	if dir.is_empty():
		return ""
	if FileAccess.file_exists(dir.path_join(FILE_BLAZIUM)):
		return FILE_BLAZIUM
	if FileAccess.file_exists(dir.path_join(FILE_GODOT)):
		return FILE_GODOT
	return ""


static func is_project_dir(dir: String) -> bool:
	return not settings_file_name(dir).is_empty()


static func dir_from_path(path: String) -> String:
	var trimmed: String = path.strip_edges()
	if trimmed.is_empty():
		return ""
	if DirAccess.dir_exists_absolute(trimmed) and is_project_dir(trimmed):
		return trimmed
	if is_project_settings_file(trimmed) and is_project_dir(trimmed.get_base_dir()):
		return trimmed.get_base_dir()
	if is_project_dir(trimmed.get_base_dir()):
		return trimmed.get_base_dir()
	return ""


## Load the icon selected by the target project's Application settings, not Hub's.
static func load_project_icon(dir: String) -> Image:
	var settings_name := settings_file_name(dir)
	if settings_name.is_empty():
		return null
	var config := ConfigFile.new()
	if config.load(dir.path_join(settings_name)) != OK:
		return null
	var value: Variant = config.get_value("application", "config/icon", "")
	if not value is String or value.is_empty():
		return null
	var icon_path: String = value
	if icon_path.begins_with("uid://"):
		icon_path = _icon_path_from_uid_cache(dir, icon_path)
	if not icon_path.begins_with("res://"):
		return null
	var relative := icon_path.trim_prefix("res://").replace("\\", "/").simplify_path()
	if relative.is_empty() or relative == "." or relative == ".." or relative.begins_with("../") or relative.is_absolute_path() or relative.contains(":"):
		return null
	var absolute := dir.path_join(relative)
	if not FileAccess.file_exists(absolute):
		return null
	var image := Image.new()
	if image.load(absolute) != OK or image.is_empty():
		return null
	return image


## Read the other project's UID cache without changing Hub's own ResourceUID registry.
## Cache format: entry count (u32), followed by (u64 ID, u32 UTF-8 length, path bytes).
static func _icon_path_from_uid_cache(dir: String, uid: String) -> String:
	var id := ResourceUID.text_to_id(uid)
	if id == ResourceUID.INVALID_ID:
		return ""
	var cache := FileAccess.open(dir.path_join(".godot/uid_cache.bin"), FileAccess.READ)
	if cache == null or cache.get_length() < 4:
		return ""
	var count := cache.get_32()
	if count > (cache.get_length() - 4) / 12:
		return ""
	for i in range(count):
		if cache.get_length() - cache.get_position() < 12:
			return ""
		var entry_id := cache.get_64()
		var length := cache.get_32()
		if length > cache.get_length() - cache.get_position():
			return ""
		if entry_id == id:
			return cache.get_buffer(length).get_string_from_utf8()
		cache.seek(cache.get_position() + length)
	return ""
