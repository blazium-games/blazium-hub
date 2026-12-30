extends Control
## One bar for each day. A day without a number is a thin grey mark, so it does not look like 0.

const Numbers := preload("res://scripts/gdscript/dashboard_numbers.gd")
const BAR := Color(0.678431, 0.254902, 0.870588, 1)
const MUTED := Color(1, 1, 1, 0.65)
const LINE := Color(1, 1, 1, 0.2)
const FOOT := 20.0
const HEAD := 20.0

var _row: Dictionary = {}


func _init() -> void:
	custom_minimum_size = Vector2(0, 170)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = " " # The text comes from _get_tooltip().


func show_row(row: Dictionary) -> void:
	_row = row
	accessibility_name = Locale.fmt("%s by day", [str(row.get("title", ""))])
	queue_redraw()


static func highest(points: Array) -> float:
	var top := 0.0
	for p in points:
		if p["value"] != null:
			top = maxf(top, float(p["value"]))
	return top


func _get_tooltip(at: Vector2) -> String:
	var points: Array = _row.get("points", [])
	if points.is_empty() or size.x <= 0:
		return ""
	var p: Dictionary = points[clampi(int(at.x / size.x * points.size()), 0, points.size() - 1)]
	return Locale.fmt("%s: %s", [p["at"], Numbers.value_text(p["value"], str(_row["unit"])) if p["value"] != null else "no number"])


func _draw() -> void:
	var points: Array = _row.get("points", [])
	if points.is_empty():
		return
	var font := get_theme_default_font()
	var base := size.y - FOOT
	var top := highest(points)
	var step := size.x / points.size()
	draw_line(Vector2(0, base), Vector2(size.x, base), LINE)
	for i in points.size():
		var v: Variant = points[i]["value"]
		var h := 2.0 if v == null else maxf((base - HEAD) * float(v) / top if top > 0 else 0.0, 1.0)
		draw_rect(Rect2(i * step + step * 0.15, base - h, step * 0.7, h), LINE if v == null else BAR)
	if top > 0:
		draw_string(font, Vector2(0, 13), Locale.fmt("Highest day: %s", [Numbers.value_text(top, str(_row["unit"]))]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, MUTED)
	draw_string(font, Vector2(0, size.y - 4), points[0]["at"], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, MUTED)
	draw_string(font, Vector2(0, size.y - 4), points[-1]["at"], HORIZONTAL_ALIGNMENT_RIGHT, size.x, 12, MUTED)
