extends "res://scripts/gdscript/dashboard_view.gd"

var requests := []
var response: Variant
var switch_game := false


func _fetch(path: String) -> Variant:
	requests.append(path)
	if switch_game:
		_game_request += 1
		_game_uid = "other"
	return response
