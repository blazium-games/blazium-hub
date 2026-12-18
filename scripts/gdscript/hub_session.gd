extends Node
## Blazium Hub developer session controller.
## Mirrors BlaziumLauncher's login.blazium.online relay flow (using plain HTTPS polling
## so Hub builds keep module_websocket_enabled=no) with developer-focused hubLoginUID.

signal login_url_ready(url: String)
signal login_state_changed(state: int, error: String)
signal authenticated(profile: Dictionary)
signal signed_out

const HUB_LOGIN_UID := "00000000-0000-4000-8000-000000626c7b"
const DEFAULT_LOGIN_BASE := "https://login.blazium.online"
const DEFAULT_API_BASE := "https://api.blazium.online/api/v1"
const SESSION_FILE_NAME := "hub_dev_session.dat"

# Login states matching BlaziumLauncher:
# 0 = idle, 1 = connecting, 2 = waiting_browser, 3 = pending_setup, 4 = authenticated, 5 = error
var login_state: int = 0
var login_url: String = ""
var login_code: String = ""
var login_verification_url: String = ""
var login_expires_in: int = 0
var login_notice: String = ""
var login_error: String = ""
var browser_opened: bool = false
var profile: Dictionary = {}

var _jwt: String = ""
var _cid: String = ""
var _poll_secret: String = ""
var _verifier: String = ""
var _refresh_not_before: int = 0


func _login_base() -> String:
	var env := OS.get_environment("BLAZIUM_LOGIN_BASE").strip_edges().trim_suffix("/")
	return env if not env.is_empty() else DEFAULT_LOGIN_BASE


func _api_base() -> String:
	var env := OS.get_environment("BLAZIUM_API_BASE").strip_edges().trim_suffix("/")
	return env if not env.is_empty() else DEFAULT_API_BASE


func is_authenticated() -> bool:
	return not _jwt.is_empty()


func allowed_external_url(url: String) -> bool:
	var text := url.strip_edges()
	if not text.begins_with("https://") or text.length() >= 2048 or text.contains("\n") or text.contains(" "):
		return false
	var rest := text.trim_prefix("https://")
	var host := rest.split("/")[0].split("?")[0].split("#")[0].to_lower().split(":")[0]
	if host.is_empty() or host.contains("@") or host.begins_with("["):
		return false
	return host == "blazium.games" or host.ends_with(".blazium.games") or host == "blazium.app" or host.ends_with(".blazium.app") or host == "login.blazium.online"


func open_external_url(url: String) -> bool:
	if not allowed_external_url(url):
		return false
	OS.shell_open(url.strip_edges())
	return true


func _generate_verifier() -> String:
	var crypto := Crypto.new()
	var bytes := crypto.generate_random_bytes(32)
	return bytes.hex_encode()


func _sha256_hex(text: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(text.to_utf8_buffer())
	return ctx.finish().hex_encode()


func _session_path() -> String:
	return OS.get_user_data_dir().path_join(SESSION_FILE_NAME)


func save_session() -> bool:
	if _jwt.is_empty():
		return false
	var path := _session_path()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(_jwt)
	f.close()
	if OS.get_name() != "Windows":
		OS.execute("/bin/chmod", PackedStringArray(["600", path]))
	return true


func restore_session() -> bool:
	var path := _session_path()
	if not FileAccess.file_exists(path):
		return false
	var token := FileAccess.get_file_as_string(path).strip_edges()
	if token.is_empty():
		return false
	_jwt = token
	login_state = 4
	login_state_changed.emit(4, "")
	return true


func clear_session() -> void:
	_jwt = ""
	profile = {}
	_refresh_not_before = 0
	var path := _session_path()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	login_state = 0
	login_state_changed.emit(0, "")
	signed_out.emit()


## Links a local Blazium project to a Blazium Games asset UID by writing
## blazium/game/game_uid into its project.godot without disturbing other keys.
static func link_project_game_uid(project_godot_path: String, game_uid: String) -> Error:
	var cfg := ConfigFile.new()
	var err := cfg.load(project_godot_path)
	if err != OK:
		return err
	cfg.set_value("blazium", "game/game_uid", game_uid.strip_edges())
	return cfg.save(project_godot_path)


## Invokes chauffeur to publish a build, passing the developer Bearer token via
## environment variable (never CLI argv).
func publish_with_chauffeur(args: PackedStringArray) -> Dictionary:
	if _jwt.is_empty():
		return {"ok": false, "error": "Sign in to Blazium Games before publishing."}
	var prev := OS.get_environment("BLAZIUM_BEARER_TOKEN")
	OS.set_environment("BLAZIUM_BEARER_TOKEN", _jwt)
	var out: Array = []
	var code := OS.execute("chauffeur", args, out, true)
	if prev.is_empty():
		OS.unset_environment("BLAZIUM_BEARER_TOKEN")
	else:
		OS.set_environment("BLAZIUM_BEARER_TOKEN", prev)
	return {"ok": code == 0, "exit_code": code, "output": "\n".join(out)}
