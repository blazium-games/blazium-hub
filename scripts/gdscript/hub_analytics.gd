extends Node
## Sends the Hub's own session events, and only after the person agreed.
##
## The engine's Analytics.flush() adds /v1/events to the address compiled into
## the Hub, and the service has no such route. So the Hub sends its events itself.

const ENDPOINT := "https://api.blazium.online/api/v1/public/events"
const PENDING_PATH := "user://analytics/hub_events.json"
const ENGINE_QUEUE_PATH := "user://analytics/events.jsonl"
## A second Hub hands over to the first one and quits before this.
const START_DELAY_SEC := 5.0
const MAX_PENDING := 50
## The service refuses events older than seven days.
const MAX_AGE_SEC := 6 * 24 * 3600

var endpoint: String = ENDPOINT
var _session_id: String = ""
var _started_msec: int = 0
var _sending: bool = false


func _ready() -> void:
	HubSettings.data_collection_changed.connect(_on_choice_changed)
	_on_choice_changed()


func _exit_tree() -> void:
	end_session()


## Automatic events come from installed Hubs only. Demo, self-test, installer and editor runs send none.
func can_record() -> bool:
	return HubSettings.has_data_collection_consent() and OS.has_feature("template") and not _is_quiet_run()


func _is_quiet_run() -> bool:
	return HubDemo.active or HubSelfTest.active or HubRemoteSecret.ensure_only


func _on_choice_changed() -> void:
	if not HubSettings.has_data_collection_consent():
		_session_id = ""
		_stop_requests()
		if not _is_quiet_run():
			for path: String in [PENDING_PATH, ENGINE_QUEUE_PATH]:
				if FileAccess.file_exists(path):
					DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return
	if can_record() and _session_id.is_empty():
		get_tree().create_timer(START_DELAY_SEC).timeout.connect(start_session)


## cancel_request() emits nothing, so finish the waiting call here.
func _stop_requests() -> void:
	for child in get_children():
		if child is HTTPRequest and not child.is_queued_for_deletion():
			child.cancel_request()
			child.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED, 0, PackedStringArray(), PackedByteArray())


func start_session() -> void:
	if not can_record() or not _session_id.is_empty():
		return
	_session_id = random_id()
	_started_msec = Time.get_ticks_msec()
	save_pending(load_pending() + [make_event("session_start", _session_id)])
	_send_pending()


## Nothing can be sent while the Hub closes, so the next start sends this one.
func end_session() -> void:
	if _session_id.is_empty() or not can_record():
		return
	var seconds := int((Time.get_ticks_msec() - _started_msec) / 1000.0)
	save_pending(load_pending() + [make_event("session_end", _session_id, {"seconds": mini(seconds, 86400)})])
	_session_id = ""


## Sends one event marked as a test. Returns the answer in words.
func send_test() -> String:
	if _is_quiet_run():
		return "Demo mode sends nothing."
	if not HubSettings.has_data_collection_consent():
		return "Turn on crash reports and usage statistics first."
	var body := make_batch([make_event("ui_action", random_id(), {"action": "hub_test_event"})])
	body["editor_test"] = true
	var res := await _post(body)
	if not HubSettings.has_data_collection_consent():
		return "Stopped, because crash reports and usage statistics are turned off."
	return answer_text(res)


func _send_pending() -> void:
	var events := load_pending()
	if events.is_empty() or _sending:
		return
	_sending = true
	var res := await _post(make_batch(events))
	_sending = false
	if not is_settled(res) or not HubSettings.has_data_collection_consent():
		return
	# Keep what was added while the request was running.
	var sent: Array = events.map(func(e): return e["event_id"])
	save_pending(load_pending().filter(func(e): return not sent.has(e["event_id"])))


func _post(body: Dictionary) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = 15.0
	add_child(req)
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"X-App-Id: %s" % ProjectSettings.get_setting("application/crash_reporter/app_id", ""),
		"X-Build-Id: %s" % ProjectSettings.get_setting("application/crash_reporter/build_id", ""),
	])
	if req.request(endpoint, headers, HTTPClient.METHOD_POST, JSON.stringify(body)) != OK:
		req.queue_free()
		return {"code": 0, "body": {}}
	var res: Array = await req.request_completed
	req.queue_free()
	var parsed: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	return {
		"code": int(res[1]) if int(res[0]) == HTTPRequest.RESULT_SUCCESS else 0,
		"body": parsed if typeof(parsed) == TYPE_DICTIONARY else {},
	}


static func random_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


static func make_event(event: String, session: String, fields: Dictionary = {}) -> Dictionary:
	var out := {
		"event": event,
		"event_id": random_id(),
		"session_id": session,
		"client_time": int(Time.get_unix_time_from_system()),
		"anonymous": HubSettings.data_collection_anonymous,
	}
	out.merge(fields)
	return out


static func make_batch(events: Array) -> Dictionary:
	return {
		"events": events,
		"partial": true,
		"os": OS.get_name().to_lower(),
		"arch": Engine.get_architecture_name(),
		"channel": "stable",
	}


## No answer, a full service or a server error means the events are sent again later.
static func is_settled(res: Dictionary) -> bool:
	var code := int(res["code"])
	return code >= 200 and code < 500 and code != 408 and code != 429


static func answer_text(res: Dictionary) -> String:
	var code := int(res["code"])
	var body: Dictionary = res["body"]
	if code == 0:
		return "No answer from Blazium Games. Check your internet connection."
	if code < 200 or code >= 300:
		var error: Variant = body.get("error", {})
		var message := str(error.get("message", "")) if typeof(error) == TYPE_DICTIONARY else ""
		return "Blazium Games refused the test event (HTTP %d). %s" % [code, message]
	var rejected: Variant = body.get("rejected", [])
	if typeof(rejected) == TYPE_ARRAY and not rejected.is_empty():
		var first: Variant = rejected[0]
		return "Blazium Games refused the test event. %s" % (str(first.get("message", "")) if typeof(first) == TYPE_DICTIONARY else "")
	if int(body.get("count", 0)) != 1:
		return "Blazium Games answered, but did not store the test event."
	if bool(body.get("unregistered", false)):
		return "Blazium Games received the test event, but does not know this Hub build."
	return "Blazium Games received the test event."


static func load_pending() -> Array:
	if not FileAccess.file_exists(PENDING_PATH):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PENDING_PATH))
	if typeof(parsed) != TYPE_ARRAY:
		return []
	var oldest := Time.get_unix_time_from_system() - MAX_AGE_SEC
	var out: Array = []
	for e: Variant in parsed:
		if typeof(e) != TYPE_DICTIONARY or not e.has("event_id") or float(e.get("client_time", 0)) < oldest:
			continue
		# JSON numbers come back as floats. The service wants whole numbers.
		for key: String in ["client_time", "seconds"]:
			if e.has(key):
				e[key] = int(e[key])
		out.append(e)
	return out


static func save_pending(events: Array) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PENDING_PATH.get_base_dir()))
	var f := FileAccess.open(PENDING_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(events.slice(-MAX_PENDING)))
