extends ConfirmationDialog
## In-Hub "Report a Bug" dialog submitting to POST /api/v1/private/player/bugs
## (using games_service#736 first-party ownership bypass + include_log).

var _title_edit: LineEdit
var _desc_edit: TextEdit
var _attach_log_check: CheckBox
var _status_label: Label


func _init() -> void:
	title = "Report a Bug (Blazium Hub)"
	ok_button_text = "Submit Bug Report"
	min_size = Vector2i(500, 360)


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
	_attach_log_check.text = "Attach redacted Hub activity log tail & version metadata"
	_attach_log_check.button_pressed = true
	vb.add_child(_attach_log_check)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_status_label)

	confirmed.connect(_on_submit)


func open_dialog() -> void:
	_status_label.text = ""
	popup_centered()


func _on_submit() -> void:
	if HubSession == null or not HubSession.is_authenticated():
		_status_label.text = "Sign in to Blazium Games before submitting a bug report."
		return
	var summary := _title_edit.text.strip_edges()
	var body := _desc_edit.text.strip_edges()
	if summary.is_empty():
		_status_label.text = "Enter a short summary first."
		return
	var hub_ver := str(ProjectSettings.get_setting("application/config/version", "dev"))
	var payload := {
		"game_uid": HubSession.HUB_LOGIN_UID,
		"title": summary,
		"description": "%s\n\nHub: %s | OS: %s" % [body, hub_ver, OS.get_name()],
		"include_log": _attach_log_check.button_pressed,
		"source": "blazium_hub",
	}
	_status_label.text = "Submitting bug report…"
	var res: Dictionary = await HubSession.api_request_async(HTTPClient.METHOD_POST, "/private/player/bugs", payload)
	if bool(res.get("ok", false)):
		_title_edit.text = ""
		_desc_edit.text = ""
		_status_label.text = "Bug report submitted! Thank you."
	else:
		_status_label.text = "Submit failed: %s" % str(res.get("error", "unknown error"))
