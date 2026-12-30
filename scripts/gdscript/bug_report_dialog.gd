extends ConfirmationDialog
## In-Hub "Report a Bug" dialog submitting to POST /api/v1/private/player/bugs
## (using games_service#736 first-party ownership bypass + include_log).
## The window stays open until the report has arrived, so an error can be read.

signal sent(note: String)

const MAX_MESSAGE := 4000
const MAX_LOG := 64 * 1024

var _title_edit: LineEdit
var _desc_edit: TextEdit
var _attach_log_check: CheckBox
var _status_label: Label


func _init() -> void:
	title = "Report a Bug (Blazium Hub)"
	ok_button_text = "Submit Bug Report"
	min_size = Vector2i(500, 360)
	dialog_hide_on_ok = false


func _ready() -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	add_child(vb)

	var t_lbl := Label.new()
	t_lbl.text = "Summary:"
	vb.add_child(t_lbl)
	_title_edit = LineEdit.new()
	_title_edit.placeholder_text = "Short description of the issue"
	vb.add_child(_title_edit)

	var d_lbl := Label.new()
	d_lbl.text = "Steps to reproduce & details:"
	vb.add_child(d_lbl)
	_desc_edit = TextEdit.new()
	_desc_edit.custom_minimum_size = Vector2(0, 140)
	vb.add_child(_desc_edit)

	_attach_log_check = CheckBox.new()
	_attach_log_check.text = "Attach the end of the Hub activity log"
	_attach_log_check.button_pressed = true
	vb.add_child(_attach_log_check)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_status_label)

	confirmed.connect(_on_submit)


func open_dialog() -> void:
	_status_label.text = ""
	popup_centered()


## POST /private/player/bugs reads these names. A message has 1 to 4000 characters.
static func build_payload(summary: String, details: String, include_log: bool, version: String) -> Dictionary:
	var footer := Locale.fmt("\n\nHub: %s | OS: %s", [version, OS.get_name()])
	var text := (Locale.fmt("%s\n\n%s", [summary.strip_edges(), details.strip_edges()])).strip_edges()
	return {
		"game_id": HubSession.HUB_ASSET_UID,
		"message": text.left(MAX_MESSAGE - footer.length()) + footer,
		"os": OS.get_name().to_lower(),
		"arch": Engine.get_architecture_name().to_lower(),
		"include_log": include_log,
	}


## The end of the activity log, without the path of the person's home folder.
## The upload service also removes tokens, email addresses and IP addresses.
static func log_tail(text: String, home: String) -> String:
	var tail := text.right(MAX_LOG)
	for path in [home, home.replace("\\", "/"), home.replace("/", "\\")]:
		if path.length() > 1:
			tail = tail.replacen(path, "~")
	return tail


func _on_submit() -> void:
	if not _signed_in():
		_status_label.text = "Sign in to Blazium Games before submitting a bug report."
		return
	if _title_edit.text.strip_edges().is_empty():
		_status_label.text = "Enter a short summary first."
		return
	var log_text := ""
	if _attach_log_check.button_pressed:
		log_text = log_tail(HubLog.get_text(), OS.get_environment("USERPROFILE" if OS.get_name() == "Windows" else "HOME"))
	var version := str(ProjectSettings.get_setting("application/config/version", "dev"))
	var payload := build_payload(_title_edit.text, _desc_edit.text, not log_text.is_empty(), version)
	_status_label.text = "Submitting bug report…"
	get_ok_button().disabled = true
	var res: Dictionary = await _send_report(payload)
	if not bool(res.get("ok", false)):
		get_ok_button().disabled = false
		_status_label.text = Locale.fmt("The report was not sent: %s", [str(res.get("error", "unknown error"))])
		return
	var note := "Bug report sent. Thank you."
	if not log_text.is_empty() and not await _upload_log(upload_url(res.get("data", null)), log_text):
		note = "Bug report sent. The activity log could not be attached."
	get_ok_button().disabled = false
	_title_edit.text = ""
	_desc_edit.text = ""
	hide()
	sent.emit(note)


static func upload_url(answer: Variant) -> String:
	if typeof(answer) != TYPE_DICTIONARY or typeof(answer.get("uploads")) != TYPE_DICTIONARY:
		return ""
	var upload: Variant = answer["uploads"].get("log")
	var url := str(upload.get("url", "")) if typeof(upload) == TYPE_DICTIONARY else ""
	return url if url.begins_with("https://") else ""


func _signed_in() -> bool:
	return HubSession != null and HubSession.is_authenticated()


func _send_report(payload: Dictionary) -> Dictionary:
	return await HubSession.api_request_async(HTTPClient.METHOD_POST, "/private/player/bugs", payload)


## The address works once and needs no sign-in, so the session token stays out of this request.
func _upload_log(url: String, text: String) -> bool:
	if HubDemo.active:
		return true
	if url.is_empty():
		return false
	var req := HTTPRequest.new()
	req.timeout = 30.0
	add_child(req)
	var ok := false
	if req.request(url, PackedStringArray(["Content-Type: text/plain; charset=utf-8"]), HTTPClient.METHOD_PUT, text) == OK:
		var done: Array = await req.request_completed
		ok = int(done[0]) == HTTPRequest.RESULT_SUCCESS and int(done[1]) >= 200 and int(done[1]) < 300
	req.queue_free()
	return ok
