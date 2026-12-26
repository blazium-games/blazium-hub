extends "res://scripts/gdscript/dashboard_detail_window.gd"
var requests := []
var fail_stack := false
var detail := {}
func _api(_method: int, path: String, _body: Variant = null) -> Dictionary:
	requests.append(path)
	if path.ends_with("/ticket") or path.ends_with("/report"):
		return detail
	if path.ends_with("/stack"):
		if fail_stack:
			return {"ok": false, "error": "offline"}
		return {"ok": true, "data": "#0 draw res://game.gd:9\r\n#1 update\n"}
	if path.ends_with("?offset=4"):
		return {"ok": true, "data": {"text": "o"}}
	return {"ok": true, "data": {"text": "a\ntw", "next_offset": 4}}
