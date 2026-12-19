extends RefCounted
## Disk-backed image cache shared by the Templates and News pages.
##
## Images are keyed by URL. CDN media URLs carry a version folder, so a changed
## image arrives under a new URL: a cached file is reused as-is and only URLs we
## have never seen are downloaded. Decoding and resizing run on a worker thread
## so the UI keeps scrolling while images arrive.
## Use via: const MediaCache := preload("res://scripts/gdscript/media_cache.gd")

const HubSanitize := preload("res://scripts/gdscript/hub_sanitize.gd")


static func cache_path(cache_dir: String, url: String) -> String:
	return cache_dir.path_join(url.strip_edges().sha256_text() + ".png")


## Cached texture for url, or null. Synchronous: cached files are small PNGs.
static func load_cached(cache_dir: String, url: String) -> Texture2D:
	var p := cache_path(cache_dir, url)
	if not FileAccess.file_exists(p):
		return null
	var img := Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes(p)) != OK or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


static func sniff_format(bytes: PackedByteArray) -> String:
	if bytes.size() >= 8 and bytes[0] == 0x89 and bytes[1] == 0x50 and bytes[2] == 0x4E and bytes[3] == 0x47:
		return "png"
	if bytes.size() >= 3 and bytes[0] == 0xFF and bytes[1] == 0xD8 and bytes[2] == 0xFF:
		return "jpg"
	if bytes.size() >= 12 and bytes.slice(0, 4).get_string_from_ascii() == "RIFF" and bytes.slice(8, 12).get_string_from_ascii() == "WEBP":
		return "webp"
	var head := bytes.slice(0, mini(bytes.size(), 256)).get_string_from_utf8().strip_edges().to_lower()
	if head.begins_with("<svg") or (head.begins_with("<?xml") and head.contains("<svg")):
		return "svg"
	return ""


## Decode bytes (PNG, JPEG, WebP or SVG) and shrink to max_width. Thread-safe.
static func decode(bytes: PackedByteArray, max_width: int) -> Image:
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	match sniff_format(bytes):
		"png":
			err = img.load_png_from_buffer(bytes)
		"jpg":
			err = img.load_jpg_from_buffer(bytes)
		"webp":
			err = img.load_webp_from_buffer(bytes)
		"svg":
			# Rasterize at a size that fills max_width without a second resample.
			err = img.load_svg_from_buffer(bytes, 1.0)
			if err == OK and img.get_width() > 0 and img.get_width() < max_width:
				err = img.load_svg_from_buffer(bytes, float(max_width) / img.get_width())
	if err != OK or img.is_empty():
		return null
	if img.get_width() > max_width:
		var h := int(round(img.get_height() * float(max_width) / img.get_width()))
		img.resize(max_width, maxi(1, h), Image.INTERPOLATE_BILINEAR)
	return img


## Download url (CDN hosts only), decode it off the main thread, cache it as PNG.
## Returns null when the image can't be fetched or decoded.
static func fetch(node: Node, cache_dir: String, url: String, max_width: int) -> Texture2D:
	if not HubSanitize.is_allowed_cdn_url(url):
		return null
	var bytes: PackedByteArray = await CdnClient.fetch_bytes(url)
	if bytes.is_empty():
		if HubLog:
			HubLog.append("Image unavailable (%s): %s" % [url, CdnClient.get_last_error()])
		return null
	var holder := {"img": null}
	var task := WorkerThreadPool.add_task(func(): holder["img"] = decode(bytes, max_width))
	while not WorkerThreadPool.is_task_completed(task):
		await node.get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	var img: Image = holder["img"]
	if img == null:
		if HubLog:
			HubLog.append("Image could not be decoded: %s" % url)
		return null
	DirAccess.make_dir_recursive_absolute(cache_dir)
	img.save_png(cache_path(cache_dir, url))
	return ImageTexture.create_from_image(img)


## Keep cache_dir under max_bytes, removing the oldest files first.
static func prune(cache_dir: String, max_bytes: int) -> void:
	var dir := DirAccess.open(cache_dir)
	if dir == null:
		return
	var files: Array = []
	var total := 0
	for f in dir.get_files():
		if not f.ends_with(".png"):
			continue
		var p := cache_dir.path_join(f)
		var fa := FileAccess.open(p, FileAccess.READ)
		var sz := fa.get_length() if fa else 0
		fa = null
		total += sz
		files.append({"path": p, "size": sz, "mtime": FileAccess.get_modified_time(p)})
	if total <= max_bytes:
		return
	files.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["mtime"]) < int(b["mtime"]))
	for f in files:
		if total <= max_bytes:
			break
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(f["path"])))
		total -= int(f["size"])
