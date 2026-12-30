extends Node
## Concurrent download manager for Blazium Hub.
## Runs blazium-cli installs with --progress-jsonl outside HubCli's single-flight lock,
## parses NDJSON progress lines, and supports Pause (retain .part), Resume, and Cancel.

signal download_updated(item: Dictionary)
signal download_finished(id: String, ok: bool, error: String)
signal queue_changed()

var downloads: Dictionary = {} # id -> Dictionary
var _threads: Dictionary = {}  # id -> Thread
var _pids: Dictionary = {}     # id -> int
var _mutex := Mutex.new()
var _pending_events: Array[Dictionary] = []


func _process(_delta: float) -> void:
	_mutex.lock()
	var batch := _pending_events.duplicate(true)
	_pending_events.clear()
	_mutex.unlock()
	for ev in batch:
		var kind := str(ev.get("_kind", ""))
		var id := str(ev.get("id", ""))
		if kind == "progress" and downloads.has(id):
			var d: Dictionary = downloads[id]
			d["phase"] = str(ev.get("phase", d.get("phase", "download")))
			d["bytes_done"] = int(ev.get("bytes_done", d.get("bytes_done", 0)))
			d["bytes_total"] = int(ev.get("bytes_total", d.get("bytes_total", 0)))
			d["bps"] = float(ev.get("bps", 0.0))
			d["state"] = "running"
			downloads[id] = d
			download_updated.emit(d.duplicate(true))
		elif kind == "done" and downloads.has(id):
			var ok := bool(ev.get("ok", false))
			var err := str(ev.get("error", ""))
			var d: Dictionary = downloads[id]
			if d.get("state", "") != "paused" and d.get("state", "") != "canceled":
				d["state"] = "completed" if ok else "failed"
				d["error"] = err
			downloads[id] = d
			if _threads.has(id):
				var t: Thread = _threads[id]
				t.wait_to_finish()
				_threads.erase(id)
			_pids.erase(id)
			download_updated.emit(d.duplicate(true))
			download_finished.emit(id, ok, err)
			queue_changed.emit()


static func parse_progress_line(line: String) -> Dictionary:
	var s := line.strip_edges()
	if not s.begins_with("{"):
		return {}
	var parsed: Variant = JSON.parse_string(s)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	if str(parsed.get("type", "")) == "progress":
		return parsed
	return {}


static func format_speed(bps: float) -> String:
	if bps <= 0.0:
		return ""
	if bps >= 1024.0 * 1024.0:
		return Locale.fmt("%s MB/s", ["%.1f" % (bps / (1024.0 * 1024.0))])
	if bps >= 1024.0:
		return Locale.fmt("%s KB/s", ["%.0f" % (bps / 1024.0)])
	return Locale.fmt("%s B/s", ["%.0f" % bps])


func start_editor_download(version: String, channel: String = "release", templates: bool = false, mono: bool = false) -> String:
	var id := "editor-%s-%s" % [channel, version]
	var args := PackedStringArray(["--json", "install", version, "--channel", channel, "--progress-jsonl"])
	if templates:
		args.append("--templates")
	if mono:
		args.append("--mono")
	return start_cli_download(id, Locale.fmt("Blazium %s (%s)", [version, channel]), args)


func start_cli_download(id: String, label: String, cli_args: PackedStringArray) -> String:
	var demo := get_node_or_null("/root/HubDemo") if is_inside_tree() else null
	var is_demo: bool = demo != null and demo.active
	var bin := "demo" if is_demo else (HubCli.resolve_cli() if HubCli else "")
	if bin.is_empty():
		return ""
	downloads[id] = {
		"id": id,
		"label": label,
		"args": cli_args,
		"state": "running",
		"phase": "download",
		"bytes_done": 0,
		"bytes_total": 0,
		"bps": 0.0,
		"error": "",
	}
	queue_changed.emit()
	if is_demo:
		_demo_download(id)
		return id
	var t := Thread.new()
	_threads[id] = t
	t.start(_download_worker.bind(id, bin, cli_args))
	return id


## Demo mode: fake a download so the progress UI can be checked without the CLI.
func _demo_download(id: String) -> void:
	var total := 180 * 1024 * 1024
	var done := 0
	while done < total:
		await get_tree().create_timer(0.25).timeout
		if not downloads.has(id) or str(downloads[id].get("state", "")) != "running":
			return
		done = mini(total, done + 9 * 1024 * 1024)
		_mutex.lock()
		_pending_events.append({"_kind": "progress", "id": id, "phase": "download",
			"bytes_done": done, "bytes_total": total, "bps": 36.0 * 1024 * 1024})
		_mutex.unlock()
	_mutex.lock()
	_pending_events.append({"_kind": "done", "id": id, "ok": true, "error": ""})
	_mutex.unlock()


func pause_download(id: String) -> void:
	if not downloads.has(id):
		return
	var d: Dictionary = downloads[id]
	d["state"] = "paused"
	downloads[id] = d
	if _pids.has(id) and int(_pids[id]) > 0:
		OS.kill(int(_pids[id]))
	download_updated.emit(d.duplicate(true))
	queue_changed.emit()


func resume_download(id: String) -> void:
	if not downloads.has(id):
		return
	var d: Dictionary = downloads[id]
	var args: PackedStringArray = d.get("args", PackedStringArray())
	if args.is_empty():
		return
	start_cli_download(id, str(d.get("label", id)), args)


func cancel_download(id: String) -> void:
	if not downloads.has(id):
		return
	var d: Dictionary = downloads[id]
	d["state"] = "canceled"
	downloads[id] = d
	if _pids.has(id) and int(_pids[id]) > 0:
		OS.kill(int(_pids[id]))
	download_updated.emit(d.duplicate(true))
	queue_changed.emit()


func active_count() -> int:
	var n := 0
	for k in downloads.keys():
		if str(downloads[k].get("state", "")) == "running":
			n += 1
	return n


func _download_worker(id: String, bin: String, args: PackedStringArray) -> void:
	var out: Array = []
	var code := OS.execute(bin, args, out, true, false)
	var last_err := ""
	for chunk in out:
		for line in str(chunk).split("\n", false):
			var ev := parse_progress_line(line)
			if not ev.is_empty():
				ev["_kind"] = "progress"
				ev["id"] = id
				_mutex.lock()
				_pending_events.append(ev)
				_mutex.unlock()
			elif line.strip_edges().begins_with("{"):
				var parsed: Variant = JSON.parse_string(line.strip_edges())
				if typeof(parsed) == TYPE_DICTIONARY and parsed.has("error"):
					last_err = str(parsed["error"])
	if code != 0 and last_err.is_empty():
		last_err = Locale.fmt("Download exited with code %d", [code])
	_mutex.lock()
	_pending_events.append({
		"_kind": "done",
		"id": id,
		"ok": code == 0,
		"error": last_err,
	})
	_mutex.unlock()
