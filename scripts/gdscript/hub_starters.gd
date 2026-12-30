extends RefCounted
## Pure helpers for the Templates page: catalog parsing, friendly titles and tags,
## new-project folder checks, and thumbnail cache paths.
## Use via: const HubStarters = preload("res://scripts/gdscript/hub_starters.gd")

const HubSanitize := preload("res://scripts/gdscript/hub_sanitize.gd")

const CATALOG_PATH := "/starters/starters.json"
const MEDIA_PATH_PREFIX := "/starters/"
const GITHUB_PREFIX := "https://github.com/"
const MAX_STARTERS := 200
const MAX_NAME_LEN := 80
const MAX_PROJECT_NAME_LEN := 100
const THUMB_CACHE_DIR := "user://starter_thumbs"
const THUMB_CACHE_MAX_BYTES := 24 * 1024 * 1024
const THUMB_MAX_WIDTH := 640
## Headers are shown as a full-width banner in the detail view, so keep more pixels.
const HEADER_MAX_WIDTH := 960

const TAG_2D := "2D"
const TAG_3D := "3D"
const TAG_MOBILE := "Mobile"
const TAG_WEB := "Web"
const TAG_MULTIPLAYER := "Multiplayer"

## Category filter ids shown on the Templates page.
const CATEGORY_ALL := "all"
const CATEGORY_2D := "2d"
const CATEGORY_3D := "3d"
const CATEGORY_MOBILE_WEB := "mobile_web"

const _WORD_OVERRIDES := {
	"fps": "FPS",
	"lan": "LAN",
	"ios": "iOS",
	"ui": "UI",
	"coop": "Co-op",
	"rpg": "RPG",
}

const _INVALID_FOLDER_CHARS := ["<", ">", ":", "\"", "/", "\\", "|", "?", "*"]
const _RESERVED_WIN_NAMES := [
	"con", "prn", "aux", "nul",
	"com1", "com2", "com3", "com4", "com5", "com6", "com7", "com8", "com9",
	"lpt1", "lpt2", "lpt3", "lpt4", "lpt5", "lpt6", "lpt7", "lpt8", "lpt9",
]


static func is_valid_starter_name(starter_name: String) -> bool:
	var s := starter_name.strip_edges()
	if s.is_empty() or s.length() > MAX_NAME_LEN:
		return false
	var re := RegEx.new()
	if re.compile("^[a-z0-9]+(?:[_-][a-z0-9]+)*$") != OK:
		return false
	return re.search(s) != null


static func _name_words(starter_name: String) -> PackedStringArray:
	var s := starter_name.strip_edges().to_lower()
	if s.begins_with("template_"):
		s = s.substr(9)
	var out := PackedStringArray()
	for w in s.replace("-", "_").split("_", false):
		out.append(w)
	return out


## Tags derived from the starter name, e.g. template_2d_platformer -> ["2D"].
static func tags_for(starter_name: String) -> PackedStringArray:
	var words := _name_words(starter_name)
	var tags := PackedStringArray()
	if words.has("2d"):
		tags.append(TAG_2D)
	if words.has("3d"):
		tags.append(TAG_3D)
	if words.has("android") or words.has("ios") or (words.has("platform") and words.has("menu")):
		tags.append(TAG_MOBILE)
	if words.has("web") or (words.has("platform") and words.has("menu")):
		tags.append(TAG_WEB)
	if words.has("lan") or words.has("multiplayer") or words.has("online"):
		tags.append(TAG_MULTIPLAYER)
	return tags


## Friendly title, e.g. template_3d_fps_movement -> "FPS Movement".
static func display_title(starter_name: String) -> String:
	var words := _name_words(starter_name)
	var parts := PackedStringArray()
	for w in words:
		if w == "2d" or w == "3d":
			continue
		if _WORD_OVERRIDES.has(w):
			parts.append(_WORD_OVERRIDES[w])
		else:
			parts.append(w.capitalize())
	if parts.is_empty():
		# Only a dimension left (unlikely): fall back to it.
		for w in words:
			parts.append(w.to_upper())
	if parts.is_empty():
		return "Template"
	var title := " ".join(parts)
	# "Empty" alone is ambiguous next to its 2D/3D twin.
	if title == "Empty" or title == "Blank":
		var dim := ""
		if words.has("2d"):
			dim = "2D "
		elif words.has("3d"):
			dim = "3D "
		return "Blank %sProject" % dim
	return title


## Split "Does X. Next: `scenes/a.tscn`." into summary + the scene to start editing.
static func split_description(desc: String) -> Dictionary:
	var text := HubSanitize.clamp_text(desc.strip_edges(), HubSanitize.MAX_DESC_LEN)
	var start_at := ""
	var idx := text.rfind("Next:")
	if idx >= 0:
		var tail := text.substr(idx + 5).strip_edges()
		text = text.substr(0, idx).strip_edges()
		var a := tail.find("`")
		if a >= 0:
			var b := tail.find("`", a + 1)
			if b > a:
				start_at = tail.substr(a + 1, b - a - 1).strip_edges()
		else:
			start_at = tail.trim_suffix(".").strip_edges()
	text = text.replace("`", "")
	if not _is_safe_rel_path(start_at):
		start_at = ""
	return {"summary": text, "start_at": start_at}


static func _is_safe_rel_path(p: String) -> bool:
	if p.is_empty() or p.length() > 200:
		return false
	if p.contains("..") or p.begins_with("/") or p.contains(":") or p.contains("\\"):
		return false
	var re := RegEx.new()
	if re.compile("^[A-Za-z0-9_./-]+$") != OK:
		return false
	return re.search(p) != null


## A media URL from the catalog must be https on cdn.blazium.app under /starters/.
static func is_allowed_media_url(url: String, extensions: PackedStringArray) -> bool:
	var u := url.strip_edges()
	if not HubSanitize.is_allowed_cdn_url(u):
		return false
	var path := u.substr(("https://" + HubSanitize.CDN_HOST).length())
	var q := path.find("?")
	if q >= 0:
		path = path.substr(0, q)
	if not path.begins_with(MEDIA_PATH_PREFIX) or path.contains(".."):
		return false
	var lower := path.to_lower()
	for ext in extensions:
		if lower.ends_with(ext):
			return true
	return false


static func is_allowed_github_url(url: String) -> bool:
	var u := url.strip_edges()
	return u.begins_with(GITHUB_PREFIX) and HubSanitize.is_safe_external_url(u)


## Validate one catalog row. Returns {} when the row is unusable.
static func sanitize_entry(row: Variant) -> Dictionary:
	if typeof(row) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = row
	var starter_name := str(d.get("name", "")).strip_edges()
	if not is_valid_starter_name(starter_name):
		return {}
	var parts := split_description(str(d.get("description", "")))
	var entry := {
		"name": starter_name,
		"title": display_title(starter_name),
		"tags": tags_for(starter_name),
		"summary": str(parts["summary"]),
		"start_at": str(parts["start_at"]),
		"github": "",
		"header": "",
		"screenshot": "",
		"video": "",
		"size": 0,
	}
	var gh := str(d.get("github", "")).strip_edges()
	if is_allowed_github_url(gh):
		entry["github"] = gh
	var header := str(d.get("header", "")).strip_edges()
	if is_allowed_media_url(header, PackedStringArray([".png"])):
		entry["header"] = header
	var shot := str(d.get("screenshot", "")).strip_edges()
	if is_allowed_media_url(shot, PackedStringArray([".png"])):
		entry["screenshot"] = shot
	var video := str(d.get("video", "")).strip_edges()
	if is_allowed_media_url(video, PackedStringArray([".mp4", ".webm"])):
		entry["video"] = video
	var size_v: Variant = d.get("size", 0)
	if typeof(size_v) == TYPE_INT or typeof(size_v) == TYPE_FLOAT:
		entry["size"] = maxi(0, int(size_v))
	return entry


## Parse starters.json ({"latest": "...", "starters": [...]}) into clean entries.
static func parse_catalog(data: Variant) -> Array:
	var rows: Variant = []
	if typeof(data) == TYPE_DICTIONARY:
		rows = (data as Dictionary).get("starters", [])
	elif typeof(data) == TYPE_ARRAY:
		rows = data
	var out: Array = []
	if typeof(rows) != TYPE_ARRAY:
		return out
	var seen := {}
	for row in rows:
		if out.size() >= MAX_STARTERS:
			break
		var e := sanitize_entry(row)
		if e.is_empty() or seen.has(e["name"]):
			continue
		seen[e["name"]] = true
		out.append(e)
	return out


## Image URLs to download for an entry (header first, it is the card image).
static func media_urls(entry: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for key in ["header", "screenshot"]:
		var u := str(entry.get(key, ""))
		if not u.is_empty() and not out.has(u):
			out.append(u)
	return out


## Card image: header, then screenshot, else "" (placeholder). `loaded` maps url -> texture.
static func pick_card_image(entry: Dictionary, loaded: Dictionary) -> String:
	for key in ["header", "screenshot"]:
		var u := str(entry.get(key, ""))
		if not u.is_empty() and loaded.has(u):
			return u
	return ""


## Detail view: {"banner": url or "", "main": url or ""}.
## The header is a wide banner on top and the screenshot is the large image. When only one
## of them is available it becomes the large image (no duplicate banner); none -> placeholder.
static func pick_detail_images(entry: Dictionary, loaded: Dictionary) -> Dictionary:
	var header := str(entry.get("header", ""))
	var shot := str(entry.get("screenshot", ""))
	var has_header := not header.is_empty() and loaded.has(header)
	var has_shot := not shot.is_empty() and loaded.has(shot)
	if has_header and has_shot:
		return {"banner": header, "main": shot}
	if has_shot:
		return {"banner": "", "main": shot}
	if has_header:
		return {"banner": "", "main": header}
	return {"banner": "", "main": ""}


static func matches_category(entry: Dictionary, category: String) -> bool:
	var tags: PackedStringArray = entry.get("tags", PackedStringArray())
	match category:
		CATEGORY_2D:
			return tags.has(TAG_2D)
		CATEGORY_3D:
			return tags.has(TAG_3D)
		CATEGORY_MOBILE_WEB:
			return tags.has(TAG_MOBILE) or tags.has(TAG_WEB)
		_:
			return true


static func matches_query(entry: Dictionary, query: String) -> bool:
	var q := query.strip_edges().to_lower()
	if q.is_empty():
		return true
	var hay := "%s %s %s %s" % [
		str(entry.get("title", "")),
		str(entry.get("name", "")),
		str(entry.get("summary", "")),
		" ".join(entry.get("tags", PackedStringArray())),
	]
	hay = hay.to_lower()
	for word in q.split(" ", false):
		if not hay.contains(word):
			return false
	return true


static func filter_entries(entries: Array, category: String, query: String) -> Array:
	var out: Array = []
	for e in entries:
		if typeof(e) == TYPE_DICTIONARY and matches_category(e, category) and matches_query(e, query):
			out.append(e)
	return out


## Suggested project name for a template, e.g. "My Platformer".
static func default_project_name(entry: Dictionary) -> String:
	var title := str(entry.get("title", "")).strip_edges()
	if title.is_empty() or title.begins_with("Blank "):
		var tags: PackedStringArray = entry.get("tags", PackedStringArray())
		return "My %s Game" % tags[0] if not tags.is_empty() else "My Game"
	return "My %s" % title


## Problem with a project name used as a folder name, or "" when it is fine.
static func project_name_problem(project_name: String) -> String:
	var n := project_name.strip_edges()
	if n.is_empty():
		return "Give your project a name."
	if n.length() > MAX_PROJECT_NAME_LEN:
		return Locale.fmt("That name is a bit long. Keep it under %d characters.", [MAX_PROJECT_NAME_LEN])
	for ch in _INVALID_FOLDER_CHARS:
		if n.contains(ch):
			return "Names can't contain any of these characters: < > : \" / \\ | ? *"
	for i in n.length():
		if n.unicode_at(i) < 0x20:
			return "Names can't contain control characters."
	if n == "." or n == ".." or n.ends_with("."):
		return "Names can't end with a dot."
	if _RESERVED_WIN_NAMES.has(n.to_lower()):
		return Locale.fmt("\"%s\" is reserved by Windows. Try another name.", [n])
	return ""


## Full path of the new project folder.
static func target_dir(parent_dir: String, project_name: String) -> String:
	var p := parent_dir.strip_edges()
	var n := project_name.strip_edges()
	if p.is_empty() or n.is_empty():
		return ""
	return p.path_join(n)


static func is_dir_empty(dir_path: String) -> bool:
	var d := DirAccess.open(dir_path)
	if d == null:
		return true
	d.include_hidden = true
	d.list_dir_begin()
	var next := d.get_next()
	while not next.is_empty():
		if next != "." and next != "..":
			d.list_dir_end()
			return false
		next = d.get_next()
	d.list_dir_end()
	return true


## Problem with where the project would be created, or "" when it is fine.
static func location_problem(parent_dir: String, project_name: String) -> String:
	var name_problem := project_name_problem(project_name)
	if not name_problem.is_empty():
		return name_problem
	var p := parent_dir.strip_edges()
	if p.is_empty():
		return "Choose a folder to create the project in."
	if not p.is_absolute_path():
		return "Choose a full folder path, for example C:/Users/you/Documents."
	if FileAccess.file_exists(p):
		return "The location is a file, not a folder."
	var target := target_dir(p, project_name)
	if FileAccess.file_exists(target):
		return Locale.fmt("A file named \"%s\" is already there. Pick another name.", [project_name.strip_edges()])
	if DirAccess.dir_exists_absolute(target) and not is_dir_empty(target):
		return Locale.fmt("A folder named \"%s\" already exists there and isn't empty. Pick another name.", [project_name.strip_edges()])
	return ""


## Suggest a folder name that is not taken yet: "My Game", "My Game 2", ...
static func unique_project_name(parent_dir: String, base_name: String) -> String:
	var base := base_name.strip_edges()
	if base.is_empty():
		base = "My Game"
	var p := parent_dir.strip_edges()
	if p.is_empty() or not DirAccess.dir_exists_absolute(p):
		return base
	var candidate := base
	var i := 2
	while i < 1000:
		var t := p.path_join(candidate)
		if not FileAccess.file_exists(t) and (not DirAccess.dir_exists_absolute(t) or is_dir_empty(t)):
			return candidate
		candidate = "%s %d" % [base, i]
		i += 1
	return candidate


static func default_parent_dir() -> String:
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if docs.is_empty():
		docs = OS.get_environment("USERPROFILE") if OS.get_name() == "Windows" else OS.get_environment("HOME")
	if docs.is_empty():
		return ""
	return docs.path_join("Blazium Projects")


## Rewrite config/name in a project.godot / project.blazium text.
static func with_project_name(settings_text: String, project_name: String) -> String:
	var safe := project_name.strip_edges().replace("\\", "").replace("\"", "'")
	var re := RegEx.new()
	if re.compile("(?m)^config/name=\".*\"$") != OK:
		return settings_text
	if re.search(settings_text) != null:
		return re.sub(settings_text, "config/name=\"%s\"" % safe)
	var app := settings_text.find("[application]")
	if app < 0:
		return settings_text
	var eol := settings_text.find("\n", app)
	if eol < 0:
		return settings_text + "\nconfig/name=\"%s\"\n" % safe
	return settings_text.insert(eol + 1, "\nconfig/name=\"%s\"\n" % safe)


static func thumb_cache_path(url: String) -> String:
	return THUMB_CACHE_DIR.path_join(url.strip_edges().sha256_text() + ".png")


static func is_png(bytes: PackedByteArray) -> bool:
	if bytes.size() < 8:
		return false
	var sig := PackedByteArray([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
	return bytes.slice(0, 8) == sig


static func human_size(bytes: int) -> String:
	if bytes <= 0:
		return ""
	if bytes < 1024 * 1024:
		return Locale.fmt("%d KB", [maxi(1, int(round(bytes / 1024.0)))])
	return Locale.fmt("%s MB", ["%.1f" % (bytes / (1024.0 * 1024.0))])
