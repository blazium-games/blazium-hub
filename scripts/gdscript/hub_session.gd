extends Node
## Blazium Hub developer session controller (Autoload: HubSession).
## Uses Godot's WebSocketPeer against wss://login.blazium.online/api/v1/connect
## (subprotocols ["blazium", HUB_LOGIN_UID]) matching games_login and games_plugin,
## with OS keychain/DPAPI persistence, proactive JWT refresh, offline mode,
## async Blazium Games REST helpers, and async chauffeur publishing.

signal login_url_ready(url: String)
signal login_state_changed(state: int, error: String)
signal authenticated(profile: Dictionary)
signal signed_out
signal session_expired
## The service wants one step on the website before it answers for this account again. "" when nothing is open.
signal account_step_changed(text: String)

const HUB_LOGIN_UID := "00000000-0000-4000-8000-000000626c7b"
const HUB_ASSET_UID := "3bc330b6-0395-4c1b-a4f1-62559c174ed5"
const DEFAULT_LOGIN_WS := "wss://login.blazium.online/api/v1/connect"
const DEFAULT_LOGIN_BASE := "https://login.blazium.online"
const DEFAULT_API_BASE := "https://api.blazium.online/api/v1"
const SESSION_FILE_NAME := "hub_dev_session.enc"
const DEPLOY_KEYS_FILE_NAME := "hub_deploy_keys.enc"
const PING_INTERVAL_SEC := 25.0
const MAX_PINGS := 28
const REFRESH_CHECK_SEC := 300.0

## Refusals that a person ends on the website. The session stays valid meanwhile.
const ACCOUNT_STEPS := {
	4110: "Accept the updated terms on blazium.games to keep using your account.",
	4111: "Finish setting up your account on blazium.games to continue.",
	4112: "Set up an authenticator app, or skip it, on blazium.games to continue.",
}
const ACCOUNT_STEP_URL := "https://blazium.games/account/finish"
const ACCOUNT_STEP_RECHECK_MS := 5000
## What a sign-in that waits on the website is waiting for.
const GATE_NOTICES := {
	"legal_required": "Accept the updated terms in your browser to finish signing in.",
	"setup_required": "Finish setting up your account in your browser to finish signing in.",
	"authenticator_choice_required": "Choose an authenticator, or skip it, in your browser to finish signing in.",
}

# Login states:
# 0 = idle, 1 = connecting, 2 = waiting_browser, 3 = pending_setup, 4 = authenticated, 5 = error
var login_state: int = 0
var login_url: String = ""
var login_code: String = ""
var login_verification_url: String = ""
var login_expires_in: int = 0
var login_notice: String = ""
var login_error: String = ""
var browser_opened: bool = false
var offline_mode: bool = false
var profile: Dictionary = {}
var account_step: String = ""
var _account_step_checked_ms: int = 0

var _jwt: String = ""
var _conn_id: String = ""
var _socket: WebSocketPeer = null
var _ws_sent_getid: bool = false
var _ws_ping_elapsed: float = 0.0
var _ws_pings_sent: int = 0
var _refresh_elapsed: float = 0.0
var _chauffeur_thread: Thread = null
var _chauffeur_mutex := Mutex.new()
var _chauffeur_done: bool = false
var _chauffeur_result: Dictionary = {}


func _demo() -> Node:
	if not is_inside_tree():
		return null
	var demo := get_node_or_null("/root/HubDemo")
	return demo if demo != null and demo.active else null


func _ready() -> void:
	if HubSelfTest != null and HubSelfTest.active:
		return
	if _demo() != null:
		return
	if restore_session():
		call_deferred("_verify_restored_session")


func _process(delta: float) -> void:
	if _socket != null:
		_poll_websocket(delta)
	if is_authenticated():
		_refresh_elapsed += delta
		if _refresh_elapsed >= REFRESH_CHECK_SEC:
			_refresh_elapsed = 0.0
			call_deferred("refresh_token_async")


func _login_ws_url() -> String:
	var env := OS.get_environment("BLAZIUM_LOGIN_WS").strip_edges()
	if not env.is_empty():
		return env
	var base := _login_base()
	if base.begins_with("https://"):
		return "wss://" + base.trim_prefix("https://") + "/api/v1/connect"
	if base.begins_with("http://"):
		return "ws://" + base.trim_prefix("http://") + "/api/v1/connect"
	return DEFAULT_LOGIN_WS


func _login_base() -> String:
	var env := OS.get_environment("BLAZIUM_LOGIN_BASE").strip_edges().trim_suffix("/")
	return env if not env.is_empty() else DEFAULT_LOGIN_BASE


func _api_base() -> String:
	var env := OS.get_environment("BLAZIUM_API_BASE").strip_edges().trim_suffix("/")
	return env if not env.is_empty() else DEFAULT_API_BASE


func is_authenticated() -> bool:
	return not _jwt.is_empty()


func _notification(what: int) -> void:
	# Back from the browser, where the person may have finished the step.
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and not account_step.is_empty() and Time.get_ticks_msec() - _account_step_checked_ms >= ACCOUNT_STEP_RECHECK_MS:
		check_account_step()


## Remembers the step a refused answer names. A private answer that arrives says that nothing is open.
func note_account_step(path: String, status: int, answer: Variant) -> void:
	var step := ""
	if status == 403 and typeof(answer) == TYPE_DICTIONARY:
		var error: Variant = answer.get("error", {})
		var code: Variant = error.get("code", 0) if typeof(error) == TYPE_DICTIONARY else 0
		step = str(ACCOUNT_STEPS.get(int(str(code)), ""))
	if step.is_empty() and not (path.begins_with("/private/") and status >= 200 and status < 300):
		return
	_set_account_step(step)


func _set_account_step(step: String) -> void:
	if step == account_step:
		return
	account_step = step
	account_step_changed.emit(step)


## Asks the service once whether the step is still open.
func check_account_step() -> void:
	_account_step_checked_ms = Time.get_ticks_msec()
	await api_request_async(HTTPClient.METHOD_GET, "/private/settings")


func allowed_external_url(url: String) -> bool:
	var text := url.strip_edges()
	if not text.begins_with("https://") or text.length() >= 2048 or text.contains("\n") or text.contains(" "):
		return false
	var rest := text.trim_prefix("https://")
	var host := rest.split("/")[0].split("?")[0].split("#")[0].to_lower().split(":")[0]
	if host.is_empty() or host.contains("@") or host.begins_with("["):
		return false
	return host == "blazium.games" or host.ends_with(".blazium.games") \
		or host == "blazium.app" or host.ends_with(".blazium.app") \
		or host == "login.blazium.online" or host == "docs.blazium.games"


## Tests replace this, so that no real browser opens.
var url_opener: Callable = OS.shell_open


func open_external_url(url: String) -> bool:
	if not allowed_external_url(url):
		return false
	url_opener.call(url.strip_edges())
	return true


## Starts the login.blazium.online WebSocket sign-in flow using hubLoginUID.
func start_login() -> Error:
	cancel_login()
	if _demo() != null:
		_demo_login()
		return OK
	login_url = ""
	login_code = ""
	login_verification_url = ""
	login_expires_in = 0
	login_notice = ""
	login_error = ""
	browser_opened = false
	_conn_id = ""
	_ws_sent_getid = false
	_ws_ping_elapsed = 0.0
	_ws_pings_sent = 0

	_socket = WebSocketPeer.new()
	_socket.supported_protocols = PackedStringArray(["blazium", HUB_LOGIN_UID])
	var err := _socket.connect_to_url(_login_ws_url())
	if err != OK:
		_socket = null
		_set_login_state(5, Locale.fmt("Could not connect to Blazium Games login socket (error %d)", [err]))
		return err
	_set_login_state(1, "")
	return OK


## Demo mode: walk through the same states as the real WebSocket sign-in.
func _demo_login() -> void:
	login_code = "BLZ-DEMO"
	login_url = "https://login.blazium.online/demo"
	_set_login_state(1, "")
	await get_tree().create_timer(0.5).timeout
	_set_login_state(2, "")
	await get_tree().create_timer(2.0).timeout
	if login_state != 2:
		return
	_jwt = "demo"
	profile = _demo().profile()
	offline_mode = false
	_set_login_state(4, "")
	authenticated.emit(profile.duplicate(true))


func cancel_login() -> void:
	if _socket != null:
		_socket.close(1000, "cancelled")
		_socket = null
	_ws_sent_getid = false
	if login_state in [1, 2, 3]:
		_set_login_state(0, "")


func _set_login_state(state: int, err: String) -> void:
	login_state = state
	login_error = err
	login_state_changed.emit(state, err)


func _ws_send_json(payload: Dictionary) -> void:
	if _socket == null or _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	_socket.send_text(JSON.stringify(payload))


func _poll_websocket(delta: float) -> void:
	if _socket == null:
		return
	_socket.poll()
	var st := _socket.get_ready_state()
	match st:
		WebSocketPeer.STATE_OPEN:
			if not _ws_sent_getid:
				_ws_sent_getid = true
				_ws_send_json({"action": "getid"})
			while _socket.get_available_packet_count() > 0:
				var pkt := _socket.get_packet()
				handle_ws_message(pkt.get_string_from_utf8())
			_ws_ping_elapsed += delta
			if _ws_ping_elapsed >= PING_INTERVAL_SEC and _ws_pings_sent < MAX_PINGS:
				_ws_ping_elapsed = 0.0
				_ws_pings_sent += 1
				_ws_send_json({"action": "ping"})
		WebSocketPeer.STATE_CLOSED:
			var code := _socket.get_close_code()
			var reason := _socket.get_close_reason()
			_socket = null
			if login_state in [1, 2, 3] and not is_authenticated():
				_set_login_state(5, Locale.fmt("Login socket closed (%d %s)", [code, reason]))


## Processes one JSON message from games_login. Public so Autowork tests can drive it directly.
func handle_ws_message(text: String) -> void:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var msg: Dictionary = parsed
	var action := str(msg.get("action", "")).strip_edges().to_lower()
	match action:
		"conn_id":
			_conn_id = str(msg.get("conn_id", msg.get("id", ""))).strip_edges()
			if not _conn_id.is_empty():
				_ws_send_json({"action": "getlogin"})
		"login_url":
			login_url = str(msg.get("login_url", msg.get("url", ""))).strip_edges()
			login_code = str(msg.get("user_code", msg.get("code", ""))).strip_edges()
			login_verification_url = str(msg.get("verification_url", "")).strip_edges()
			login_expires_in = int(msg.get("expires_in", 600))
			_set_login_state(2, "")
			login_url_ready.emit(login_url)
			if allowed_external_url(login_url):
				browser_opened = open_external_url(login_url)
		"login_pending":
			var gate := str(msg.get("gate", "account_setup")).strip_edges()
			login_notice = str(GATE_NOTICES.get(gate, "One more step is waiting in your browser. Finish it to sign in."))
			_set_login_state(3, "")
		"jwt":
			var tok := str(msg.get("jwt", msg.get("token", ""))).strip_edges()
			if tok.is_empty():
				_set_login_state(5, "Login response missing token")
				return
			_jwt = tok
			profile = {
				"user_id": msg.get("user_id", ""),
				"uid": str(msg.get("uid", "")),
				"display_name": str(msg.get("display_name", msg.get("username", ""))),
				"username": str(msg.get("username", "")),
			}
			offline_mode = false
			_set_account_step("")
			save_session()
			if _socket != null:
				_socket.close(1000, "done")
				_socket = null
			_set_login_state(4, "")
			authenticated.emit(profile.duplicate(true))
			_check_telemetry_restriction()
		"pong":
			pass
		"error":
			var err_msg := str(msg.get("error", msg.get("message", "Login failed"))).strip_edges()
			if msg.has("retry_after"):
				err_msg = Locale.glue([err_msg, Locale.fmt(" (retry in %ds)", [int(msg.get("retry_after", 60))])])
			_set_login_state(5, err_msg)


func _verify_restored_session() -> void:
	var res := await refresh_token_async()
	if not bool(res.get("ok", false)) and int(res.get("status", 0)) == 0:
		offline_mode = true


func refresh_token_async() -> Dictionary:
	if _jwt.is_empty():
		return {"ok": false, "status": 0, "error": "not signed in"}
	var res := await api_request_async(HTTPClient.METHOD_POST, "/public/token/refresh", {"token": _jwt})
	if bool(res.get("ok", false)):
		offline_mode = false
		var data: Variant = res.get("data", {})
		if typeof(data) == TYPE_DICTIONARY:
			var next_tok := str(data.get("token", data.get("jwt", ""))).strip_edges()
			if not next_tok.is_empty():
				_jwt = next_tok
				save_session()
		_check_telemetry_restriction()
	elif int(res.get("status", 0)) == 401:
		session_expired.emit()
	elif int(res.get("status", 0)) == 0:
		offline_mode = true
	return res


## Crash reports and usage events carry no account, so the service cannot hold back those of a
## restricted student. It tells the Hub instead. Without a clear answer the last one stays.
func _check_telemetry_restriction() -> void:
	if not is_inside_tree() or not is_authenticated():
		return
	apply_telemetry_answer(await api_request_async(HTTPClient.METHOD_GET, "/private/settings"))


static func apply_telemetry_answer(res: Dictionary) -> void:
	var data: Variant = res.get("data", {})
	if bool(res.get("ok", false)) and typeof(data) == TYPE_DICTIONARY and typeof(data.get("telemetry_restricted")) == TYPE_BOOL:
		HubSettings.set_telemetry_restricted(data["telemetry_restricted"])


## Performs an authenticated JSON request to api.blazium.online/api/v1<path>.
static func response_body(text: String, headers: PackedStringArray) -> Variant:
	for header in headers:
		if header.get_slice(":", 0).to_lower() == "content-type" and header.get_slice(":", 1).get_slice(";", 0).strip_edges().to_lower() == "text/plain":
			return text
	return JSON.parse_string(text) if not text.is_empty() else {}


func api_request_async(method: HTTPClient.Method, path: String, body: Variant = null) -> Dictionary:
	if _demo() != null:
		await get_tree().create_timer(0.15).timeout
		if _jwt.is_empty():
			return {"ok": false, "status": 401, "error": "Sign in to Blazium Games first"}
		return _demo().api_response(method, path, body)
	var req := HTTPRequest.new()
	req.timeout = 20.0
	add_child(req)
	var url := _api_base() + path
	var headers := PackedStringArray(["Accept: application/json"])
	if not _jwt.is_empty():
		headers.append("Authorization: Bearer %s" % _jwt)
	var body_str := ""
	if body != null:
		headers.append("Content-Type: application/json")
		body_str = JSON.stringify(body)
	var err := req.request(url, headers, method, body_str)
	if err != OK:
		req.queue_free()
		offline_mode = true
		return {"ok": false, "status": 0, "error": Locale.fmt("Network request failed (%d)", [err])}
	var completed: Array = await req.request_completed
	req.queue_free()
	var result_code: int = int(completed[0])
	var status_code: int = int(completed[1])
	var raw_body: PackedByteArray = completed[3]
	if result_code != HTTPRequest.RESULT_SUCCESS:
		offline_mode = true
		return {"ok": false, "status": 0, "error": Locale.fmt("Offline or network error (%d)", [result_code])}
	offline_mode = false
	var text := raw_body.get_string_from_utf8()
	var parsed: Variant = response_body(text, completed[2])
	note_account_step(path, status_code, parsed)
	if status_code == 401:
		session_expired.emit()
	if status_code >= 200 and status_code < 300:
		var data: Variant = parsed.get("data", parsed) if typeof(parsed) == TYPE_DICTIONARY else parsed
		return {"ok": true, "status": status_code, "data": data}
	return {"ok": false, "status": status_code, "error": error_text(parsed, status_code), "data": parsed}


## The service answers {"error": {"code": 4003, "message": "..."}}. Show only the sentence.
static func error_text(answer: Variant, status_code: int) -> String:
	if typeof(answer) == TYPE_DICTIONARY:
		var error: Variant = answer.get("error", answer.get("message", ""))
		if typeof(error) == TYPE_DICTIONARY:
			error = error.get("message", "")
		if not str(error).strip_edges().is_empty():
			return str(error)
	return Locale.fmt("HTTP %d", [status_code])


# --- OS Keychain / DPAPI Encrypted Persistence ---

func _secret_path(file_name: String) -> String:
	return OS.get_user_data_dir().path_join(file_name)


func _protect_secret(plain: String) -> String:
	if OS.get_name() == "Windows":
		var b64 := Marshalls.utf8_to_base64(plain)
		var out: Array = []
		var ps := "Add-Type -AssemblyName System.Security; " \
			+ "$b=[Convert]::FromBase64String($env:BLZ_SEC_IN); " \
			+ "$p=[System.Security.Cryptography.ProtectedData]::Protect($b,$null,[System.Security.Cryptography.DataProtectionScope]::CurrentUser); " \
			+ "[Convert]::ToBase64String($p)"
		OS.set_environment("BLZ_SEC_IN", b64)
		var code := OS.execute("powershell.exe", PackedStringArray(["-NoProfile", "-NonInteractive", "-Command", ps]), out, true)
		OS.unset_environment("BLZ_SEC_IN")
		if code == 0 and not out.is_empty():
			var enc := str(out[0]).strip_edges()
			if not enc.is_empty():
				return "dpapi:" + enc
	return "raw:" + Marshalls.utf8_to_base64(plain)


func _unprotect_secret(stored: String) -> String:
	var s := stored.strip_edges()
	if s.begins_with("dpapi:") and OS.get_name() == "Windows":
		var enc := s.trim_prefix("dpapi:")
		var out: Array = []
		var ps := "Add-Type -AssemblyName System.Security; " \
			+ "$p=[Convert]::FromBase64String($env:BLZ_SEC_IN); " \
			+ "$b=[System.Security.Cryptography.ProtectedData]::Unprotect($p,$null,[System.Security.Cryptography.DataProtectionScope]::CurrentUser); " \
			+ "[Convert]::ToBase64String($b)"
		OS.set_environment("BLZ_SEC_IN", enc)
		var code := OS.execute("powershell.exe", PackedStringArray(["-NoProfile", "-NonInteractive", "-Command", ps]), out, true)
		OS.unset_environment("BLZ_SEC_IN")
		if code == 0 and not out.is_empty():
			return Marshalls.base64_to_utf8(str(out[0]).strip_edges())
		return ""
	if s.begins_with("raw:"):
		return Marshalls.base64_to_utf8(s.trim_prefix("raw:"))
	return s


func _write_protected_file(file_name: String, plain: String) -> bool:
	var path := _secret_path(file_name)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(_protect_secret(plain))
	f.close()
	if OS.get_name() != "Windows":
		OS.execute("/bin/chmod", PackedStringArray(["600", path]))
	return true


func _read_protected_file(file_name: String) -> String:
	var path := _secret_path(file_name)
	if not FileAccess.file_exists(path):
		return ""
	return _unprotect_secret(FileAccess.get_file_as_string(path))


func save_session() -> bool:
	if _jwt.is_empty() or _demo() != null:
		return false
	var payload := JSON.stringify({"jwt": _jwt, "profile": profile})
	if OS.get_name() == "Linux":
		var out: Array = []
		OS.set_environment("BLZ_SECRET_VAL", payload)
		var code := OS.execute("sh", PackedStringArray(["-c", "printf '%s' \"$BLZ_SECRET_VAL\" | secret-tool store --label='Blazium Hub Session' service blazium-hub account session"]), out, true)
		OS.unset_environment("BLZ_SECRET_VAL")
		if code == 0:
			return true
	return _write_protected_file(SESSION_FILE_NAME, payload)


func restore_session() -> bool:
	var raw := ""
	if OS.get_name() == "Linux":
		var out: Array = []
		var code := OS.execute("secret-tool", PackedStringArray(["lookup", "service", "blazium-hub", "account", "session"]), out, true)
		if code == 0 and not out.is_empty():
			raw = str(out[0]).strip_edges()
	if raw.is_empty():
		raw = _read_protected_file(SESSION_FILE_NAME).strip_edges()
	if raw.is_empty():
		return false
	if raw.begins_with("{"):
		var parsed: Variant = JSON.parse_string(raw)
		if typeof(parsed) == TYPE_DICTIONARY:
			_jwt = str(parsed.get("jwt", "")).strip_edges()
			var prof: Variant = parsed.get("profile", {})
			profile = prof if typeof(prof) == TYPE_DICTIONARY else {}
	else:
		_jwt = raw
	if _jwt.is_empty():
		return false
	login_state = 4
	login_state_changed.emit(4, "")
	return true


func clear_session(clear_deploy_keys: bool = false) -> void:
	cancel_login()
	_jwt = ""
	profile = {}
	_set_account_step("")
	offline_mode = false
	# Demo mode never touches the real saved session or deploy keys.
	if _demo() == null:
		if OS.get_name() == "Linux":
			OS.execute("secret-tool", PackedStringArray(["clear", "service", "blazium-hub", "account", "session"]))
		var path := _secret_path(SESSION_FILE_NAME)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		if clear_deploy_keys:
			var dk_path := _secret_path(DEPLOY_KEYS_FILE_NAME)
			if FileAccess.file_exists(dk_path):
				DirAccess.remove_absolute(dk_path)
	login_state = 0
	login_state_changed.emit(0, "")
	signed_out.emit()

func save_deploy_key(game_uid: String, access_token: String, secret_key: String) -> bool:
	if _demo() != null:
		return true
	var all := _load_all_deploy_keys()
	all[game_uid.strip_edges()] = {
		"access": access_token.strip_edges(),
		"secret": secret_key.strip_edges(),
	}
	return _write_protected_file(DEPLOY_KEYS_FILE_NAME, JSON.stringify(all))


func load_deploy_key(game_uid: String) -> Dictionary:
	var all := _load_all_deploy_keys()
	var entry: Variant = all.get(game_uid.strip_edges(), {})
	return entry if typeof(entry) == TYPE_DICTIONARY else {}


func _load_all_deploy_keys() -> Dictionary:
	var raw := _read_protected_file(DEPLOY_KEYS_FILE_NAME).strip_edges()
	if raw.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


## Links a local Blazium project to a Blazium Games asset UID by writing
## blazium/game/game_uid into its project.blazium or project.godot without disturbing other keys.
static func link_project_game_uid(project_file_path: String, game_uid: String) -> Error:
	var cfg := ConfigFile.new()
	var err := cfg.load(project_file_path)
	if err != OK:
		return err
	cfg.set_value("blazium", "game/game_uid", game_uid.strip_edges())
	return cfg.save(project_file_path)


static func read_project_game_uid(project_dir: String) -> String:
	for fname in ["project.blazium", "project.godot"]:
		var p := project_dir.path_join(fname)
		if FileAccess.file_exists(p):
			var cfg := ConfigFile.new()
			if cfg.load(p) == OK:
				return str(cfg.get_value("blazium", "game/game_uid", "")).strip_edges()
	return ""


## Resolves chauffeur binary from BLAZIUM_CHAUFFEUR_BIN, install root, or PATH.
static func resolve_chauffeur_bin() -> String:
	var env_bin := OS.get_environment("BLAZIUM_CHAUFFEUR_BIN").strip_edges()
	if not env_bin.is_empty() and FileAccess.file_exists(env_bin):
		return env_bin
	var exe_name := "chauffeur.exe" if OS.get_name() == "Windows" else "chauffeur"
	var exe_dir := OS.get_executable_path().get_base_dir()
	var beside := exe_dir.path_join(exe_name)
	if FileAccess.file_exists(beside):
		return beside
	return exe_name


## Invokes chauffeur asynchronously off the main thread, passing credentials via
## environment variables only (never CLI argv). Prefers per-game deploy key if stored,
## otherwise uses BLAZIUM_BEARER_TOKEN + BLAZIUM_GAME_UID.
func publish_with_chauffeur_async(args: PackedStringArray, game_uid: String = "") -> Dictionary:
	if _demo() != null:
		await get_tree().create_timer(1.2).timeout
		return {"ok": true, "exit_code": 0, "error": "",
			"output": "[demo] chauffeur %s\n[demo] uploaded 3 files (142.6 MB) to %s" % [" ".join(args), game_uid]}
	var dk := load_deploy_key(game_uid) if not game_uid.is_empty() else {}
	var has_dk := not str(dk.get("access", "")).is_empty() and not str(dk.get("secret", "")).is_empty()
	if not has_dk and _jwt.is_empty():
		return {"ok": false, "exit_code": 1, "output": "", "error": "Sign in to Blazium Games or configure a deploy key before publishing."}
	if _chauffeur_thread != null:
		return {"ok": false, "exit_code": 1, "output": "", "error": "A publish upload is already running."}
	var bin := resolve_chauffeur_bin()
	var env_map := {}
	if has_dk:
		env_map["BLAZIUM_ACCESS_TOKEN"] = str(dk["access"])
		env_map["BLAZIUM_SECRET_KEY"] = str(dk["secret"])
	else:
		env_map["BLAZIUM_BEARER_TOKEN"] = _jwt
		if not game_uid.is_empty():
			env_map["BLAZIUM_GAME_UID"] = game_uid.strip_edges()
	_chauffeur_mutex.lock()
	_chauffeur_done = false
	_chauffeur_result = {}
	_chauffeur_mutex.unlock()
	_chauffeur_thread = Thread.new()
	_chauffeur_thread.start(_chauffeur_worker.bind(bin, args, env_map))
	while true:
		_chauffeur_mutex.lock()
		var done := _chauffeur_done
		_chauffeur_mutex.unlock()
		if done:
			break
		await get_tree().process_frame
	_chauffeur_thread.wait_to_finish()
	_chauffeur_thread = null
	_chauffeur_mutex.lock()
	var res := _chauffeur_result.duplicate(true)
	_chauffeur_mutex.unlock()
	return res


func _chauffeur_worker(bin: String, args: PackedStringArray, env_map: Dictionary) -> void:
	var prev := {}
	for k in env_map.keys():
		prev[k] = OS.get_environment(str(k))
		OS.set_environment(str(k), str(env_map[k]))
	var out: Array = []
	var code := OS.execute(bin, args, out, true)
	for k in env_map.keys():
		var p := str(prev[k])
		if p.is_empty():
			OS.unset_environment(str(k))
		else:
			OS.set_environment(str(k), p)
	_chauffeur_mutex.lock()
	_chauffeur_result = {
		"ok": code == 0,
		"exit_code": code,
		"output": "\n".join(out),
		"error": "" if code == 0 else (Locale.fmt("chauffeur exited with code %d", [code])),
	}
	_chauffeur_done = true
	_chauffeur_mutex.unlock()
