extends Node
## Demo mode: `BlaziumHub --demo` (or `-- --demo` when run from the editor).
##
## Fills every page with dummy data so the Hub can be clicked through to check
## visuals without blazium-cli, a Blazium Games account, or network access to
## private APIs. Nothing in demo mode launches the CLI, chauffeur, or editors,
## and nothing touches the real Hub settings or the saved Blazium Games session.
##
## Optional: `--demo-tour=<folder>` walks every page at several window sizes,
## saves a PNG of each into <folder>, prints a layout report, and quits.
##
## Optional: `--demo-showcase=signed_out|signed_in|full` plays a scripted walk through
## the Hub for screen recordings (add `--write-movie <file.avi>` to record it).

const FLAG := "--demo"
const TOUR_FLAG := "--demo-tour="
const AUDIT_FLAG := "--demo-audit="
const SHOWCASE_FLAG := "--demo-showcase="
const SETTINGS_PATH := "user://demo/hub_settings.cfg"
const PROJECTS_DIR := "user://demo/projects"

var active: bool = false
var tour_dir: String = ""
var audit_dir: String = ""
var showcase: String = ""
var _bug_status: Dictionary = {} # bug uid -> status changed during this demo run

var _profile := {
	"user_id": 4242,
	"uid": "demo-0000-4000-8000-000000000042",
	"display_name": "Demo Developer",
	"username": "demo_dev",
}

const DEMO_PROJECTS := [
	["Starfall Arena", "4.3.2", "favorite", "main", false],
	["Moss & Lantern", "0.6.927", "", "dev", false],
	["Pocket Kart Rally", "0.6.927", "", "", true],
	["Dungeon Courier", "0.6.725", "", "feature/inventory-rework", false],
	["Tiny Orchard (very long project name to check that rows truncate nicely)", "0.6.927", "", "", false],
	["Neon Drift", "0.6.927", "", "main", false],
]

const DEMO_EDITORS := [
	{"version": "0.6.927", "channel": "release", "mono": false, "templates_installed": true},
	{"version": "0.6.927", "channel": "release", "mono": true, "templates_installed": false},
	{"version": "0.6.725", "channel": "release", "mono": false, "templates_installed": true},
	{"version": "0.9.36", "channel": "nightly", "mono": false, "templates_installed": false},
]

const DEMO_BUGS := [
	{"uid": "bug-17", "title": "Player falls through the floor on level 3", "status": "open", "reporter": "kiwi_fox", "created_at": "2026-12-19 14:06",
		"description": "After the second checkpoint the player drops through the bridge if they dash while landing.\n\nSteps: reach checkpoint 2, run onto the rope bridge, dash, land on the third plank.\nExpected: the player lands on the bridge.\nActual: the player falls out of the world and respawns.",
		"game_version": "1.5.0-beta.3", "build_id": "b-0147", "platform": "windows", "os": "Windows 11 (build 26100)", "gpu": "NVIDIA GeForce RTX 4070", "attachments": ["log", "screenshot"]},
	{"uid": "bug-16", "title": "Controller rumble never stops after pausing", "status": "open", "reporter": "anon", "created_at": "2026-12-18 21:40",
		"description": "Pause during an explosion: the rumble keeps going until the game is closed.",
		"game_version": "1.4.2", "build_id": "b-0142", "platform": "linux", "os": "SteamOS 3.6", "controller": "Steam Deck", "attachments": ["log"]},
	{"uid": "bug-14", "title": "Music cuts out after alt-tab", "status": "open", "reporter": "pixelmoth", "created_at": "2026-12-15 09:12",
		"description": "Alt-tab out and back in: sound effects play but the music stays silent.",
		"game_version": "1.4.2", "build_id": "b-0142", "platform": "windows", "os": "Windows 10", "attachments": []},
	{"uid": "bug-12", "title": "Typo in the settings menu", "status": "fixed", "reporter": "lexi", "created_at": "2026-12-12 17:30",
		"description": "\"Resoultion\" should be \"Resolution\".", "game_version": "1.4.1", "build_id": "b-0139", "platform": "web", "attachments": []},
	{"uid": "bug-9", "title": "Leaderboard shows my old name", "status": "closed", "reporter": "orbit", "created_at": "2026-12-08 11:02",
		"description": "Renamed my account but the leaderboard still shows the old one.", "game_version": "1.4.0", "build_id": "b-0135", "platform": "web", "attachments": []},
]

const DEMO_GAMES := [
	{"uid": "6f1c2a9e-1111-4c1b-a4f1-000000000001", "title": "Starfall Arena"},
	{"uid": "6f1c2a9e-2222-4c1b-a4f1-000000000002", "title": "Moss & Lantern"},
	{"uid": "6f1c2a9e-3333-4c1b-a4f1-000000000003", "title": "Pocket Kart Rally"},
]


static func cmdline_has_demo(args: PackedStringArray = PackedStringArray()) -> bool:
	var all := args
	if all.is_empty():
		all = OS.get_cmdline_user_args()
		all.append_array(OS.get_cmdline_args())
	for a in all:
		if str(a) == FLAG or str(a).begins_with(TOUR_FLAG) or str(a).begins_with(SHOWCASE_FLAG) or str(a).begins_with(AUDIT_FLAG):
			return true
	return OS.get_environment("BLAZIUM_HUB_DEMO") == "1"


static func cmdline_tour_dir(args: PackedStringArray = PackedStringArray()) -> String:
	var all := args
	if all.is_empty():
		all = OS.get_cmdline_user_args()
		all.append_array(OS.get_cmdline_args())
	for a in all:
		var s := str(a)
		if s.begins_with(TOUR_FLAG):
			return s.substr(TOUR_FLAG.length()).strip_edges()
	return ""


static func cmdline_audit_dir(args: PackedStringArray = PackedStringArray()) -> String:
	var all := args
	if all.is_empty():
		all = OS.get_cmdline_user_args()
		all.append_array(OS.get_cmdline_args())
	for a in all:
		var s := str(a)
		if s.begins_with(AUDIT_FLAG):
			return s.substr(AUDIT_FLAG.length()).strip_edges()
	return ""


static func cmdline_showcase(args: PackedStringArray = PackedStringArray()) -> String:
	var all := args
	if all.is_empty():
		all = OS.get_cmdline_user_args()
		all.append_array(OS.get_cmdline_args())
	for a in all:
		var s := str(a)
		if s.begins_with(SHOWCASE_FLAG):
			var mode := s.substr(SHOWCASE_FLAG.length()).strip_edges()
			return mode if mode in ["signed_in", "full"] else "signed_out"
	return ""


func _init() -> void:
	# Decided in _init so later autoloads (settings, session) see it in their _ready.
	if OS.get_environment("HUB_AUTOWORK") == "1":
		return
	for a in OS.get_cmdline_args():
		if str(a).ends_with("run_tests.gd"):
			return
	active = cmdline_has_demo()
	tour_dir = cmdline_tour_dir()
	audit_dir = cmdline_audit_dir()
	showcase = cmdline_showcase()


func _ready() -> void:
	if not active:
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PROJECTS_DIR))
	for p in DEMO_PROJECTS:
		_ensure_demo_project(str(p[0]))
	print("Blazium Hub: demo mode (dummy data, no CLI or account calls)")


func _ensure_demo_project(project_name: String) -> void:
	var dir := project_dir(project_name)
	if FileAccess.file_exists(dir.path_join("project.godot")):
		return
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir.path_join("project.godot"), FileAccess.WRITE)
	if f == null:
		return
	f.store_string("config_version=5\n\n[application]\n\nconfig/name=\"%s\"\n" % project_name.replace("\"", ""))
	f.close()


static func project_dir(project_name: String) -> String:
	var safe := project_name.to_lower().replace(" ", "_").replace("&", "and")
	var cleaned := ""
	for ch in safe:
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_":
			cleaned += ch
	return ProjectSettings.globalize_path(PROJECTS_DIR).path_join(cleaned.substr(0, 40))


# --- blazium-cli ------------------------------------------------------------

func projects() -> Array:
	var out: Array = []
	var day := 0
	for p in DEMO_PROJECTS:
		var nm := str(p[0])
		out.append({
			"name": nm,
			"path": project_dir(nm),
			"editor_version": str(p[1]),
			"last_opened": "2026-12-%02d 18:%02d" % [19 - day, 10 + day * 7],
			"git_branch": str(p[3]),
			"uses_csharp": bool(p[4]),
		})
		day += 1
	return out


func editors() -> Array:
	var out: Array = []
	for e in DEMO_EDITORS:
		var d: Dictionary = e.duplicate()
		d["path"] = "C:/Blazium/Editors/%s/%s%s" % [d["channel"], d["version"], "-mono" if d["mono"] else ""]
		out.append(d)
	return out


## Canned answers for `blazium-cli --json <args>`.
func cli_response(args: PackedStringArray) -> Variant:
	var a := Array(args).filter(func(x): return str(x) != "--json")
	var cmd := str(a[0]) if a.size() > 0 else ""
	var sub := str(a[1]) if a.size() > 1 else ""
	match cmd:
		"editors":
			if sub.is_empty():
				return {"editors": editors()}
			return {"ok": true, "demo": true}
		"projects":
			if sub.is_empty() or sub == "list":
				return {"projects": projects()}
			return {"ok": true, "demo": true}
		"doctor":
			return {
				"ok": true,
				"fix_applied": sub == "--fix",
				"checks": [
					{"name": "blazium-cli", "status": "ok", "detail": "demo 0.1.32"},
					{"name": "Editors folder", "status": "ok", "detail": "C:/Blazium/Editors"},
					{"name": "Export templates 0.6.927", "status": "ok", "detail": "installed"},
					{"name": "Crash reporter", "status": "warn", "detail": "not installed", "fix_hint": "Run with --fix to install it"},
				],
			}
		"install-path":
			return {"path": "C:/Blazium/Editors"}
		"update":
			return {"products": []}
		"skill":
			if sub == "list":
				return {"skills": [{"agent": "claude", "installed": true}]}
			return {"ok": true, "demo": true}
		"starters":
			return {"ok": true, "demo": true}
	return {"ok": true, "demo": true}


# --- Blazium Games account --------------------------------------------------

func profile() -> Dictionary:
	return _profile.duplicate(true)


func api_response(method: int, path: String, body: Variant = null) -> Dictionary:
	var p := path.split("?")[0]
	var parts := p.trim_prefix("/").split("/")
	# /private/games
	if p == "/private/games":
		return _ok(DEMO_GAMES.duplicate(true))
	if p == "/private/analytics/query" and typeof(body) == TYPE_DICTIONARY:
		return _ok(_numbers(body))
	if parts.size() >= 4 and parts[0] == "private" and parts[1] == "games":
		var game_uid := parts[2]
		var tail := "/".join(parts.slice(3))
		if method != HTTPClient.METHOD_GET:
			if tail.begins_with("bugs/") and typeof(body) == TYPE_DICTIONARY and body.has("status"):
				_bug_status[tail.get_slice("/", 1)] = str(body["status"])
			return _ok({"ok": true, "demo": true, "request": body})
		return _game_endpoint(game_uid, tail)
	return _ok({})


func _ok(data: Variant) -> Dictionary:
	return {"ok": true, "status": 200, "data": data}


const DEMO_NUMBERS := {
	"active_players": ["players", "daily_players", 1240, 14300], "new_players": ["players", "daily_players", 210, 6300],
	"sessions": ["sessions", "daily_players", 3480, 104_400], "playtime": ["seconds", "daily_players", 4_900_000, 147_000_000],
	"retention_day_1": ["ratio", "daily_players", 0.41, 0.41], "store_visitors": ["visits", "store_visits", 920, 27_600],
	"downloads": ["downloads", "downloads", 260, 7800], "browser_plays": ["plays", "browser_plays", 340, 10_200],
	"purchases": ["purchases", "sales", 31, 930], "earnings": ["cents", "sales", 41_800, 1_254_000],
}


## The answer of POST /private/analytics/query for the demo games.
func _numbers(body: Dictionary) -> Dictionary:
	var uid := str(body["games"][0])
	var from := Time.get_unix_time_from_datetime_string(str(body["from"]))
	var count := (Time.get_unix_time_from_datetime_string(str(body["to"])) - from) / 86400
	var metrics: Array = []
	var total := {}
	var points: Array = []
	for i in count:
		points.append({"at": Time.get_datetime_string_from_unix_time(from + i * 86400) + "Z", "complete": true, "values": {}})
	for metric in body["metrics"]:
		var info: Array = DEMO_NUMBERS[metric]
		metrics.append({"name": metric, "metric": metric, "unit": info[0], "source": info[1]})
		total[metric] = {"value": info[3], "players": 1240, "enough_data": true, "complete": true}
		for i in count:
			var wave := 1.0 + 0.18 * sin(i * TAU / 7.0) + 0.0015 * (absi((uid + metric).hash() + i * 7919) % 100)
			var value: float = info[2] * wave
			points[i]["values"][metric] = {"value": value if info[0] == "ratio" else roundf(value), "players": 1240, "enough_data": true, "complete": true}
	return {"timezone": "UTC", "step": "day", "metrics": metrics, "complete": true, "games": [{
		"game_uid": uid, "from": str(body["from"]) + "T00:00:00Z", "to": str(body["to"]) + "T00:00:00Z", "complete": true, "plan": "Grow",
		"limited_by_plan": false, "first_allowed_day": "2026-01-01", "groups": [{"group": {}, "values": total, "points": points}]}]}


func _event_result(event_name: String) -> Dictionary:
	var field: String = {"match_end": "score", "boss_defeated": "seconds"}.get(event_name, "")
	var size := 1.0 + absi(event_name.hash()) % 5
	var daily: Array = []
	var field_daily: Array = []
	for i in 10:
		var n := int(size * (40 + (i * 37) % 23))
		var day := "2026-12-%02d" % (10 + i)
		daily.append({"day": day, "count": n})
		field_daily.append({"day": day, "count": n, "avg": 180.5 + i * 4, "min": 12, "max": 940, "p50": 171 + i * 3, "p95": 610 + i * 9})
	var builds: Array = []
	var field_builds: Array = []
	for i in 3:
		var n := int(size * [310, 150, 42][i])
		var id := "b-%04d" % (151 - i * 2)
		builds.append({"build_id": id, "count": n, "unique_devices": int(n / 3.0)})
		field_builds.append({"build_id": id, "count": n, "avg": 204.25 - i * 11, "min": 12, "max": 940 - i * 40, "p50": 190 - i * 8, "p95": 655 - i * 20})
	var total := int(size * 502)
	return {
		"complete": true,
		"name": event_name,
		"source": "registered",
		"fields": [{"name": field, "type": "float"}, {"name": "level", "type": "string"}] if not field.is_empty() else [{"name": "level", "type": "string"}],
		"count": total,
		"unique_devices": int(total / 3.0),
		"daily": daily,
		"builds": builds,
		"failures": {"stored": 3 if event_name == "match_end" else 0, "refused": 0},
		"results": [{"field": field, "builds": field_builds, "daily": field_daily}] if not field.is_empty() else [],
	}


func _game_endpoint(game_uid: String, tail: String) -> Dictionary:
	var seed := game_uid.hash()
	match tail:
		"lint":
			return _ok({"errors": [], "warnings": [
				{"field": "screenshots", "message": "Add at least 3 screenshots (you have 2)"},
				{"field": "short_description", "message": "Keep the short description under 140 characters"},
			]})
		"channels":
			return _ok([
				{"name": "default", "build_id": "b-0142", "version": "1.4.2", "updated_at": "2026-12-18"},
				{"name": "beta", "build_id": "b-0147", "version": "1.5.0-beta.3", "updated_at": "2026-12-19"},
				{"name": "nightly", "build_id": "b-0151", "version": "1.5.0-nightly.51", "updated_at": "2026-12-19"},
			])
		"builds":
			var builds: Array = []
			var versions := ["1.5.0-nightly.51", "1.5.0-beta.3", "1.5.0-beta.2", "1.4.2", "1.4.1", "1.4.0"]
			var statuses := ["scanning", "clean", "clean", "clean", "clean", "clean"]
			for i in versions.size():
				builds.append({"uid": "b-%04d" % (151 - i * 2), "version": versions[i], "status": statuses[i],
					"platform": ["windows", "linux", "web"][i % 3], "size": 48_000_000 + i * 1_250_000,
					"created_at": "2026-12-%02d" % (19 - i)})
			return _ok(builds)
		"scans":
			return _ok({"latest": {"build_id": "b-0151", "status": "scanning", "engines": 64, "detections": 0}})
		"crashes":
			var crashes: Array = []
			var sigs := [
				"SIGSEGV in Node::_propagate_exit_tree",
				"Access violation in RenderingServer::free",
				"Assertion failed: p_index < size()",
				"Stack overflow in Player::_physics_process",
			]
			for i in sigs.size():
				crashes.append({"uid": "c-%03d" % (90 + i), "title": sigs[i], "count": [128, 41, 9, 3][i],
					"build_id": "b-%04d" % (151 - i * 2), "created_at": "2026-12-%02d 1%d:2%d" % [19 - i, i, i],
					"first_seen": "2026-12-%02d" % (12 - i), "last_seen": "2026-12-%02d 1%d:2%d" % [19 - i, i, i],
					"affected_players": [97, 33, 8, 3][i], "platforms": [["windows", "linux"], ["windows"], ["web"], ["windows", "macos"]][i],
					"game_versions": [["1.5.0-nightly.51", "1.5.0-beta.3"], ["1.4.2"], ["1.5.0-beta.3"], ["1.4.1"]][i]})
			return _ok(crashes)
		"analytics/coverage":
			var day := Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) - 86400)
			var sources: Array = []
			for source in ["events", "daily_players", "store_visits", "downloads", "browser_plays", "sales"]:
				sources.append({"source": source, "first_day": "2026-01-10", "last_day": day, "last_complete_day": day,
					"older_days_hidden_by_plan": false, "complete": true})
			return _ok({"plan": "Grow", "first_allowed_day": "2026-01-01", "sources": sources})
		"analytics/levels":
			return _ok({
				"has_events": true,
				"highlights": [
					{
						"rank": 1,
						"level": "cinder_spire",
						"name": "Cinder Spire",
						"players_started": 95,
						"players_completed": 21,
						"players_failed": 88,
						"players_stopped": 74,
						"win_share": {"numerator": 21, "denominator": 95, "percent": 22.1, "low_sample": false},
						"drop_off_share": {"numerator": 74, "denominator": 95, "percent": 77.9, "low_sample": false},
						"avg_attempts_to_win": 4.91,
					},
				],
				"levels": [
					{
						"progression_order": 1,
						"level": "orbital_dock",
						"name": "Orbital Dock",
						"players_started": 140,
						"players_completed": 132,
						"players_failed": 14,
						"players_stopped": 8,
						"win_share": {"numerator": 132, "denominator": 140, "percent": 94.3, "low_sample": false},
						"drop_off_share": {"numerator": 8, "denominator": 140, "percent": 5.7, "low_sample": false},
						"avg_attempts_to_win": 1.12,
					},
					{
						"progression_order": 2,
						"level": "cinder_spire",
						"name": "Cinder Spire",
						"players_started": 95,
						"players_completed": 21,
						"players_failed": 88,
						"players_stopped": 74,
						"win_share": {"numerator": 21, "denominator": 95, "percent": 22.1, "low_sample": false},
						"drop_off_share": {"numerator": 74, "denominator": 95, "percent": 77.9, "low_sample": false},
						"avg_attempts_to_win": 4.91,
					},
				],
			})
		"analytics/events":
			return _ok({"complete": true, "events": ["match_end", "boss_defeated", "photo_taken"].map(_event_result)})
		"analytics/economy":
			return _ok({
				"game_uid": game_uid,
				"timezone": "UTC",
				"payout_warning": "Informational economy telemetry only. Never use these figures to calculate or issue real-money payouts.",
				"warnings": [{
					"currency": "gold",
					"severity": "critical",
					"kind": "inflation_spike",
					"build_id": "b-0151",
					"previous_build_id": "b-0149",
					"message": "gold net difference surged from +1200/day on build b-0149 to +14000/day on build b-0151. Check for a currency exploit or reward bug.",
				}],
				"currencies": [
					{"currency": "gold", "display_name": "Gold Coins", "earned": 142800, "spent": 94200, "net_difference": 48600, "avg_balance": 418.5, "source": "server", "source_label": "Server-verified", "server_verified": true, "spelling_hint": null},
					{"currency": "gems", "display_name": "Starlight Gems", "earned": 3420, "spent": 2690, "net_difference": 730, "avg_balance": 34.2, "source": "player_reported", "source_label": "Reported by player game", "server_verified": false, "spelling_hint": null},
					{"currency": "gld", "earned": 1400, "spent": 0, "net_difference": 1400, "avg_balance": null, "source": "player_reported", "source_label": "Reported by player game", "server_verified": false, "spelling_hint": {"suggested_currency": "gold", "reason": "typo", "distance": 1, "message": "Possible misspelling of \"gold\" — kept separate and not merged."}},
				],
			})
		"achievements":
			return _ok([
				{"name": "First Blood", "unlocked_by": "72%"},
				{"name": "Untouchable", "unlocked_by": "6%"},
				{"name": "Collector", "unlocked_by": "18%"},
			])
		"stats":
			return _ok([
				{"name": "total_kills", "value": 1_820_331},
				{"name": "matches_played", "value": 94_112},
				{"name": "longest_streak", "value": 37},
			])
		"bugs":
			var bugs: Array = DEMO_BUGS.duplicate(true)
			for b in bugs:
				if _bug_status.has(b["uid"]):
					b["status"] = _bug_status[b["uid"]]
			return _ok(bugs)
	if tail.begins_with("analytics/events/"):
		return _ok(_event_result(tail.get_slice("/", 2)))
	if tail.begins_with("crashes/") and tail.ends_with("/stack"):
		return _ok({
			"signal": "SIGSEGV",
			"engine_version": "Blazium 0.6.927.stable",
			"os": "Windows 11 (build 26100)",
			"gpu": "NVIDIA GeForce RTX 4070 (Vulkan 1.3)",
			"cpu": "AMD Ryzen 7 7800X3D",
			"memory": "32 GB",
			"frames": [
				"#0 Node::_propagate_exit_tree() scene/main/node.cpp:412",
				"#1 Node::remove_child(Node*) scene/main/node.cpp:1702",
				"#2 Player::_on_died() res://player/player.gd:188",
				"#3 Health::_set_hp(int) res://player/health.gd:42",
				"#4 Object::emit_signalp(StringName const&, Variant const**, int) core/object/object.cpp:1198",
				"#5 SceneTree::physics_process(double) scene/main/scene_tree.cpp:512",
				"#6 Main::iteration() main/main.cpp:4120",
			]})
	if tail.begins_with("bugs/") and tail.ends_with("/log"):
		return _ok({"lines": [
			"[00.00] Blazium 0.6.927.stable - Vulkan 1.3 - NVIDIA GeForce RTX 4070",
			"[00.41] Loaded main_menu.tscn",
			"[08.12] Loaded level_3.tscn (2.1 s)",
			"[11.90] Checkpoint 2 reached",
			"[12.40] Player state: RUN -> DASH",
			"[13.02] Player state: DASH -> LAND",
			"[13.03] WARNING: CharacterBody3D moved through collider 'Bridge/Plank_07'",
			"[13.05] Player position y=-412 (out of bounds)",
			"[13.06] Respawn at checkpoint 2",
			"[14.80] Bug report opened by player",
		]})
	if tail.begins_with("bugs/") and tail.ends_with("/screenshot"):
		return _ok({"url": "https://cdn.blazium.app/starters/0.1.4/template_3d_empty/screenshot.png" if tail.begins_with("bugs/bug-17") else ""})
	return _ok({})
