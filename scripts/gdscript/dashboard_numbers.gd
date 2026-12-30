extends RefCounted
## The headline numbers of a game, from the same query as the website, MCP and chauffeur:
## POST /private/analytics/query. A number that is not known is shown with its reason, never as 0.

const DAYS := 30
const MIN_PLAYERS := 20
const NUMBERS := ["active_players", "new_players", "sessions", "playtime", "retention_day_1", "store_visitors", "downloads", "browser_plays"]
## Only people who may read the sales get these. The service refuses the whole question otherwise.
const SALES := ["purchases", "earnings"]
const TITLES := {
	"active_players": "Players", "new_players": "New players", "sessions": "Sessions", "playtime": "Time played",
	"retention_day_1": "Came back on day 1", "store_visitors": "Store visits", "downloads": "Downloads",
	"browser_plays": "Plays in the browser", "purchases": "Purchases", "earnings": "Your earnings",
}


static func day_text(unix: float) -> String:
	return Time.get_date_string_from_unix_time(int(unix))


## The last 30 whole UTC days. `to` is the first day that does not count.
static func query_body(game_uid: String, names: Array, now: float) -> Dictionary:
	return {"games": [game_uid], "metrics": names, "from": day_text(now - DAYS * 86400.0), "to": day_text(now), "step": "day"}


static func value_text(value: Variant, unit: String) -> String:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
		return "—"
	match unit:
		"cents":
			var cents := roundi(value)
			var cents_part := "%02d" % (absi(cents) % 100)
			return Locale.fmt("%s$%s.%s", ["-" if cents < 0 else "", grouped(absi(cents) / 100), cents_part])
		"seconds":
			var minutes := roundi(value / 60.0)
			if minutes >= 6000:
				return Locale.fmt("%sh", [grouped(minutes / 60)])
			return Locale.fmt("%sh %dm", [grouped(minutes / 60), minutes % 60]) if minutes >= 60 else Locale.fmt("%dm", [minutes])
		"ratio":
			return Locale.fmt("%s%%", ["%.1f" % (value * 100.0)])
	return grouped(roundi(value)) if is_equal_approx(value, roundf(value)) else "%.2f" % value


static func grouped(number: int) -> String:
	var digits := str(absi(number))
	var out := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += ","
		out += digits[i]
	return "-" + out if number < 0 else out


static func source_days(coverage: Variant, source: String) -> Dictionary:
	if typeof(coverage) == TYPE_DICTIONARY and typeof(coverage.get("sources")) == TYPE_ARRAY:
		for row: Variant in coverage["sources"]:
			if typeof(row) == TYPE_DICTIONARY and str(row.get("source", "")) == source:
				return row
	return {}


## [{name, title, unit, text, note, points: [{at, value}]}] in the order of the question.
static func rows_from(answer: Variant, coverage: Variant) -> Array:
	var rows: Array = []
	if typeof(answer) != TYPE_DICTIONARY or typeof(answer.get("metrics")) != TYPE_ARRAY:
		return rows
	var game := _first(answer.get("games"))
	var group := _first(game.get("groups"))
	for info: Variant in answer["metrics"]:
		if typeof(info) != TYPE_DICTIONARY:
			continue
		var name := str(info.get("name", ""))
		var source := str(info.get("source", ""))
		var unit := str(info.get("unit", ""))
		var days := source_days(coverage, source)
		var value := _value(group, name)
		var why := missing_reason(name, source, value, game, days, coverage)
		var points: Array = []
		if typeof(group.get("points")) == TYPE_ARRAY:
			for point: Variant in group["points"]:
				if typeof(point) == TYPE_DICTIONARY:
					var at := str(point.get("at", "")).left(10)
					var number: Variant = _value(point, name).get("value")
					points.append({"at": at, "value": number if why.is_empty() and _day_is_known(at, source, _value(point, name), days) else null})
		var note := why
		if note.is_empty() and not bool(value.get("complete", true)):
			note = "Not complete yet"
		rows.append({"name": name, "title": TITLES.get(name, name.replace("_", " ").capitalize()), "unit": unit,
			"text": value_text(value.get("value"), unit) if why.is_empty() else "—", "note": note, "points": points})
	return rows


## Why there is no number, or "". Player numbers that are not worked out yet arrive as 0.
static func missing_reason(name: String, source: String, value: Dictionary, game: Dictionary, days: Dictionary, coverage: Variant) -> String:
	if not str(game.get("reason", "")).is_empty() and value.get("value") == null:
		return str(game["reason"])
	match str(value.get("hidden", "")):
		"":
			pass
		"too_few_players":
			return Locale.fmt("Fewer than %d players are behind this number", [MIN_PLAYERS])
		_:
			return "Not shown, because it would say something about single players"
	if source == "daily_players":
		var last := _text(days.get("last_complete_day"))
		if not days.is_empty() and last.is_empty():
			return _text(days.get("reason")) if not _text(days.get("reason")).is_empty() else "The daily player numbers are not worked out yet"
		if not last.is_empty() and last < str(game.get("from", "")).left(10):
			return Locale.fmt("Player numbers are worked out through %s", [last])
		if typeof(coverage) == TYPE_DICTIONARY and not str(coverage.get("setup", "")).is_empty():
			return "No events from players yet. Turn on analytics in the game"
		if days.is_empty() and not bool(value.get("complete", false)) and not value.get("value"):
			return "Not worked out yet"
	if value.get("value") == null:
		if name.begins_with("retention_") and value.get("enough_data") == false:
			return Locale.fmt("Too few new players whose day has passed. It takes %d", [MIN_PLAYERS])
		return Locale.fmt("Fewer than %d players are behind this number", [MIN_PLAYERS]) if value.get("enough_data") == false else "No number for this period"
	if not days.is_empty() and _text(days.get("first_day")).is_empty() and not bool(days.get("older_days_hidden_by_plan", false)):
		return "Nothing recorded yet"
	return ""


## Days outside what was recorded are a gap in the chart, not a 0.
static func _day_is_known(at: String, source: String, value: Dictionary, days: Dictionary) -> bool:
	var first := _text(days.get("first_day"))
	if not first.is_empty() and at < first and not bool(days.get("older_days_hidden_by_plan", false)):
		return false
	if source == "daily_players":
		var last := _text(days.get("last_complete_day"))
		return at <= last if not last.is_empty() else bool(value.get("complete", false))
	return true


static func period_text(answer: Variant) -> String:
	var game := _first(answer.get("games")) if typeof(answer) == TYPE_DICTIONARY else {}
	if game.is_empty():
		return ""
	var parts: Array = [Locale.fmt("Last %d whole days (UTC).", [DAYS])]
	if bool(game.get("limited_by_plan", false)):
		parts.append(Locale.fmt(" Your plan shows days from %s.", [str(game.get("first_allowed_day", ""))]))
		if not str(game.get("more_history_on", "")).is_empty():
			parts.append(Locale.fmt(" %s shows more.", [str(game["more_history_on"])]))
	return Locale.glue(parts)


static func web_url(game_uid: String) -> String:
	var uid := game_uid.strip_edges()
	return "" if uid.is_empty() else "https://blazium.games/edit/%s/analytics" % uid.uri_encode()


static func _text(value: Variant) -> String:
	return "" if value == null else str(value)


static func _first(list: Variant) -> Dictionary:
	return list[0] if typeof(list) == TYPE_ARRAY and not list.is_empty() and typeof(list[0]) == TYPE_DICTIONARY else {}


static func _value(holder: Dictionary, name: String) -> Dictionary:
	var values: Variant = holder.get("values")
	var value: Variant = values.get(name) if typeof(values) == TYPE_DICTIONARY else null
	return value if typeof(value) == TYPE_DICTIONARY else {}
