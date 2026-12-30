extends Node
## Ships the Hub UI in the player's language.
##
## Labels keep the English source in their text property. Godot draws the translation.
## Locale.say() and Locale.fmt() return that same English fill, and remember how to
## draw the filled sentence, so a headless test and a Japanese computer both see the
## English source. Project names, article text, usernames, and anything the player
## typed are never passed through say().

signal locale_changed(code: String)

const MESSAGES_PATH := "res://localizations/messages.csv"
const SETTINGS_PATH := "user://hub_locale.cfg"
const FONT_UI := [
	"res://assets/DMSans-ExtraBold.ttf",
	"res://assets/DMSans-Light.ttf",
	"res://assets/DMSans_18pt-Regular.ttf",
	"res://assets/Inter_18pt-Regular.ttf",
	"res://assets/Inter_18pt-SemiBold.ttf",
]
const FONT_LATIN := "res://localizations/fonts/NotoSans-latin.ttf"
const FONT_JA := "res://localizations/fonts/NotoSans-ja.ttf"
const FONT_ZH_CN := "res://localizations/fonts/NotoSans-zh_CN.ttf"
const FONT_ZH_TW := "res://localizations/fonts/NotoSans-zh_TW.ttf"
const FONT_KO := "res://localizations/fonts/NotoSans-ko.ttf"
const SYSTEM_CHOICE := "system"
const PATTERN_CAP := 480

const LANGUAGE_ORDER := [
	"en", "ja", "zh_CN", "ko", "ru", "uk", "es_MX", "es_ES", "pt_BR", "de", "fr", "pl", "zh_TW", "vi", "tl",
]

const AUTONYMS := {
	"en": "English",
	"ja": "日本語",
	"zh_CN": "简体中文",
	"ko": "한국어",
	"ru": "Русский",
	"uk": "Українська",
	"es_MX": "Español (México)",
	"es_ES": "Español (España)",
	"pt_BR": "Português (Brasil)",
	"de": "Deutsch",
	"fr": "Français",
	"pl": "Polski",
	"zh_TW": "繁體中文",
	"vi": "Tiếng Việt",
	"tl": "Filipino",
}

const LOCALE_ALIASES := {
	"fil": "tl",
	"zh_hans": "zh_CN",
	"zh_hans_cn": "zh_CN",
	"zh_hans_sg": "zh_CN",
	"zh_hant": "zh_TW",
	"zh_hant_tw": "zh_TW",
	"zh_hant_hk": "zh_TW",
	"zh_hant_mo": "zh_TW",
	"zh_hk": "zh_TW",
	"zh_mo": "zh_TW",
	"zh_sg": "zh_CN",
	"zh": "zh_CN",
	"es": "es_ES",
	"pt": "pt_BR",
}

var _rows: Dictionary = {}
var _choice: String = SYSTEM_CHOICE
var _resolved: String = "en"
var _override := false
var _patterns: Array = []
var _static: Array[Translation] = []
var _live: Translation
var _codes: Dictionary = {}
var _rendering := {}
var _fallbacks: Array[Font] = []


func _init() -> void:
	# Tests and other autoloads read the catalog before this node's _ready.
	_load_catalog()


func _ready() -> void:
	_install_static()
	_install_font_fallbacks()
	var forced := _cmdline_locale()
	if forced != "":
		_override = true
		_choice = _normalize_choice(forced)
	else:
		_choice = _normalize_choice(_saved_choice())
	_resolved = _resolve(_choice)
	_replay()
	TranslationServer.set_locale(_resolved)


func menu_codes() -> PackedStringArray:
	var codes := PackedStringArray()
	for code in LANGUAGE_ORDER:
		if code != "en" and _codes.has(code):
			codes.append(code)
	return codes


func autonym(code: String) -> String:
	return str(AUTONYMS.get(code, code))


func choice() -> String:
	return _choice


func resolved() -> String:
	return _resolved


## Returns the English fill. The drawn sentence is registered for the current language.
## printf_template uses %s and %d, in order. %% is a percent sign. The catalog key is the {0} form.
func fmt(printf_template: String, args: Array = [], gloss: Array = []) -> String:
	var indexes: Array = gloss.duplicate()
	for i in args.size():
		if _is_fill(str(args[i])) and not _has_index(indexes, i):
			indexes.append(i)
	return say(_braces(printf_template), args, indexes)


## The translation of a sentence Locale.say or Locale.fmt already registered.
func drawn(english: String) -> String:
	return _translate_piece(english)


## A window title is not drawn through auto-translate. The stored source stays English.
func bind_title(win: Window, english: String) -> void:
	if win == null:
		return
	win.set_meta(&"locale_title", english)
	win.title = _translate_piece(english)


func capture_window_titles(node: Node = null) -> void:
	var root := node if node != null else (get_tree().root if get_tree() != null else null)
	if root == null:
		return
	_capture_titles(root)


func make_picker() -> OptionButton:
	var menu := OptionButton.new()
	menu.name = "LanguagePicker"
	menu.custom_minimum_size = Vector2(168, 0)
	menu.tooltip_text = "Language"
	menu.add_item("System")
	menu.set_item_metadata(0, SYSTEM_CHOICE)
	menu.add_item("English")
	menu.set_item_metadata(1, "en")
	var index := 2
	for code in menu_codes():
		menu.add_item(autonym(code))
		menu.set_item_metadata(index, code)
		index += 1
	menu.item_selected.connect(func (which: int) -> void:
		set_choice(str(menu.get_item_metadata(which)))
	)
	locale_changed.connect(func (_code: String) -> void:
		if is_instance_valid(menu):
			_select_picker(menu)
	)
	_select_picker(menu)
	return menu


## Returns the English fill. The drawn sentence is registered for the current language.
func say(template: String, args: Array = [], gloss: Array = []) -> String:
	var filled_args: Array = args.duplicate()
	var gloss_indexes: Array = gloss.duplicate()
	var english := _fill(template, filled_args)
	if _rows.is_empty():
		return english
	_store({
		"kind": "say",
		"template": template,
		"args": filled_args,
		"gloss": gloss_indexes,
		"english": english,
	})
	_publish(english, _render_say(template, filled_args, gloss_indexes))
	return english


## The translated fill, for text that Godot will not translate on its own (chat log, tab titles).
func render(template: String, args: Array = [], gloss: Array = []) -> String:
	var filled_args: Array = args.duplicate()
	var gloss_indexes: Array = gloss.duplicate()
	if _rows.is_empty():
		return _fill(template, filled_args)
	return _render_say(template, filled_args, gloss_indexes)


## A catalog line. Missing and blank cells stay English.
func text(message: String) -> String:
	return _lookup(message)


## A stored system or invite line. Player-typed chat must not come through here.
func display(message: String) -> String:
	return _translate_piece(message)


## English join is always ", ". Known tokens are translated in the drawn join.
func note_csv(parts: Array, gloss_tokens: Array = []) -> String:
	var tokens: Array = gloss_tokens.duplicate()
	var pieces: Array = []
	for part in parts:
		pieces.append(str(part))
	var english := _join(pieces, ", ")
	if _rows.is_empty():
		return english
	_store({
		"kind": "csv",
		"parts": pieces,
		"tokens": tokens,
		"english": english,
	})
	_publish(english, _render_csv(pieces, tokens))
	return english


## Joins already-English pieces. Catalog lines and earlier say() fills are translated in the draw.
func glue(parts: Array) -> String:
	var pieces: Array = []
	for part in parts:
		pieces.append(str(part))
	var english := _join(pieces, "")
	if _rows.is_empty():
		return english
	_store({
		"kind": "glue",
		"parts": pieces,
		"english": english,
	})
	_publish(english, _render_glue(pieces))
	return english


func set_choice(next: String) -> void:
	var picked := _normalize_choice(next)
	var language := _resolve(picked)
	if picked == _choice and language == _resolved:
		return
	_choice = picked
	_resolved = language
	if not _override:
		_save_choice()
	_replay()
	TranslationServer.set_locale(_resolved)
	if get_tree() != null:
		_capture_titles(get_tree().root)
	locale_changed.emit(_resolved)


func _load_catalog() -> void:
	_rows.clear()
	_codes.clear()
	if not FileAccess.file_exists(MESSAGES_PATH):
		for code in LANGUAGE_ORDER:
			_codes[code] = true
		return
	var parsed: Dictionary = _catalog_from_grid(_parse_csv(FileAccess.get_file_as_string(MESSAGES_PATH)))
	_rows = parsed.get("rows", {})
	for code in parsed.get("languages", []):
		_codes[str(code)] = true
	if _codes.is_empty():
		for code in LANGUAGE_ORDER:
			_codes[code] = true


func _install_static() -> void:
	for translation in _static:
		TranslationServer.remove_translation(translation)
	_static.clear()
	for code in LANGUAGE_ORDER:
		if code == "en" or not _codes.has(code):
			continue
		var translation := Translation.new()
		translation.locale = code
		for key in _rows.keys():
			var entry: Dictionary = _rows[key]
			var value := str(entry.get(code, ""))
			if value == "":
				value = str(entry.get("en", ""))
			if value == "":
				continue
			translation.add_message(str(key), value)
		TranslationServer.add_translation(translation)
		_static.append(translation)


func _replay() -> void:
	if _live != null:
		TranslationServer.remove_translation(_live)
	_live = Translation.new()
	_live.locale = _resolved
	for pattern in _patterns:
		var item: Dictionary = pattern
		var kind := str(item.get("kind", ""))
		var english := str(item.get("english", ""))
		var translated := english
		if kind == "say":
			translated = _render_say(str(item.get("template", "")), item.get("args", []), item.get("gloss", []))
		elif kind == "csv":
			translated = _render_csv(item.get("parts", []), item.get("tokens", []))
		elif kind == "glue":
			translated = _render_glue(item.get("parts", []))
		_live.add_message(english, translated)
	TranslationServer.add_translation(_live)


func _publish(english: String, translated: String) -> void:
	if _live == null or _live.locale != _resolved:
		_replay()
	if _live != null:
		_live.add_message(english, translated)


func _store(pattern: Dictionary) -> void:
	var english := str(pattern.get("english", ""))
	var kind := str(pattern.get("kind", ""))
	for i in range(_patterns.size() - 1, -1, -1):
		var old: Dictionary = _patterns[i]
		if str(old.get("kind", "")) == kind and str(old.get("english", "")) == english:
			_patterns.remove_at(i)
	_patterns.append(pattern)
	while _patterns.size() > PATTERN_CAP:
		_patterns.pop_front()


func _render_say(template: String, filled_args: Array, gloss_indexes: Array) -> String:
	var template_text := _lookup(template)
	var values: Array = []
	for i in filled_args.size():
		values.append(str(filled_args[i]))
	for index in gloss_indexes:
		var at := int(index)
		if at < 0 or at >= values.size():
			continue
		values[at] = _translate_piece(str(values[at]))
	return _fill(template_text, values)


func _render_csv(pieces: Array, tokens: Array) -> String:
	var allowed := {}
	for token in tokens:
		allowed[str(token)] = true
	var joiner := "、" if _resolved == "ja" or _resolved == "zh_CN" or _resolved == "zh_TW" else ", "
	var drawn: Array = []
	for part in pieces:
		var token := str(part)
		if allowed.has(token) and _rows.has(token):
			drawn.append(_lookup(token))
		else:
			drawn.append(token)
	return _join(drawn, joiner)


func _render_glue(pieces: Array) -> String:
	var drawn: Array = []
	for part in pieces:
		drawn.append(_translate_piece(str(part)))
	return _join(drawn, "")


func _translate_piece(piece: String) -> String:
	if _rendering.has(piece):
		return piece
	if _rows.has(piece):
		var looked := _lookup(piece)
		if looked != "":
			return looked
	for pattern in _patterns:
		var item: Dictionary = pattern
		if str(item.get("english", "")) != piece:
			continue
		var kind := str(item.get("kind", ""))
		_rendering[piece] = true
		var drawn := piece
		if kind == "say":
			drawn = _render_say(str(item.get("template", "")), item.get("args", []), item.get("gloss", []))
		elif kind == "csv":
			drawn = _render_csv(item.get("parts", []), item.get("tokens", []))
		_rendering.erase(piece)
		return drawn
	return piece


func _lookup(message: String) -> String:
	if not _rows.has(message):
		return message
	var entry: Dictionary = _rows[message]
	var value := str(entry.get(_resolved, ""))
	if value == "":
		value = str(entry.get("en", ""))
	if value == "":
		return message
	return value


func _fill(template: String, filled_args: Array) -> String:
	var values := {}
	for i in filled_args.size():
		values[str(i)] = str(filled_args[i])
	return template.format(values)


func _join(pieces: Array, separator: String) -> String:
	var packed := PackedStringArray()
	for part in pieces:
		packed.append(str(part))
	return separator.join(packed)


func _normalize_choice(raw: String) -> String:
	var requested := raw.strip_edges().replace("-", "_")
	if requested == "" or requested.to_lower() == SYSTEM_CHOICE:
		return SYSTEM_CHOICE
	var matched := _match_catalog(requested)
	return matched


func _resolve(picked: String) -> String:
	if picked == SYSTEM_CHOICE:
		return _match_catalog(OS.get_locale())
	return _match_catalog(picked)


func _match_catalog(locale: String) -> String:
	var full := locale.strip_edges().replace("-", "_")
	var canonical := _canonical(full)
	if canonical != "":
		return canonical
	var prefix := full.split("_")[0]
	canonical = _canonical(prefix)
	if canonical != "":
		return canonical
	var aliased := _alias_locale(full, prefix)
	if aliased != "":
		return aliased
	return "en"


func _canonical(code: String) -> String:
	if _codes.has(code):
		return code
	var folded := code.to_lower()
	for known in _codes.keys():
		if str(known).to_lower() == folded:
			return str(known)
	return ""


func _alias_locale(full: String, prefix: String) -> String:
	var folded := full.to_lower()
	if LOCALE_ALIASES.has(folded):
		var aliased := _canonical(str(LOCALE_ALIASES[folded]))
		if aliased != "":
			return aliased
	var folded_prefix := prefix.to_lower()
	if LOCALE_ALIASES.has(folded_prefix):
		var aliased_prefix := _canonical(str(LOCALE_ALIASES[folded_prefix]))
		if aliased_prefix != "":
			return aliased_prefix
	if folded_prefix == "es":
		if _codes.has("es_ES"):
			return "es_ES"
		if _codes.has("es_MX"):
			return "es_MX"
	if folded_prefix == "pt" and _codes.has("pt_BR"):
		return "pt_BR"
	if folded_prefix == "zh":
		if ("hant" in folded or folded.ends_with("_tw") or folded.ends_with("_hk") or folded.ends_with("_mo")) and _codes.has("zh_TW"):
			return "zh_TW"
		if _codes.has("zh_CN"):
			return "zh_CN"
	return ""


func _cmdline_locale() -> String:
	var args := OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	for arg in args:
		var text := str(arg)
		if text.begins_with("--locale="):
			return text.trim_prefix("--locale=")
	return ""


func _saved_choice() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return SYSTEM_CHOICE
	return str(cfg.get_value("locale", "code", SYSTEM_CHOICE))


func _save_choice() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("locale", "code", _choice)
	cfg.save(SETTINGS_PATH)


func _parse_csv(raw: String) -> Array:
	raw = raw.trim_prefix("\ufeff")
	var grid: Array = []
	var row := PackedStringArray()
	var cell := ""
	var quoted := false
	var i := 0
	while i < raw.length():
		var ch := raw[i]
		if quoted:
			if ch == "\"":
				if i + 1 < raw.length() and raw[i + 1] == "\"":
					cell += "\""
					i += 1
				else:
					quoted = false
			else:
				cell += ch
		elif ch == "\"":
			quoted = true
		elif ch == ",":
			row.append(cell)
			cell = ""
		elif ch == "\n":
			row.append(cell)
			cell = ""
			if row.size() > 1 or (row.size() == 1 and row[0] != ""):
				grid.append(row)
			row = PackedStringArray()
		elif ch != "\r":
			cell += ch
		i += 1
	if cell != "" or not row.is_empty():
		row.append(cell)
		if row.size() > 1 or (row.size() == 1 and row[0] != ""):
			grid.append(row)
	return grid


func _catalog_from_grid(grid: Array) -> Dictionary:
	var rows := {}
	var languages := PackedStringArray()
	if grid.is_empty():
		return {"rows": rows, "languages": languages}
	var header: PackedStringArray = grid[0]
	for column in header:
		var name := str(column).strip_edges()
		if name != "" and name != "key":
			languages.append(name)
	for r in range(1, grid.size()):
		var line: PackedStringArray = grid[r]
		if line.is_empty():
			continue
		var key := str(line[0])
		if key == "":
			continue
		var entry := {}
		for c in header.size():
			var column_name := str(header[c]).strip_edges()
			var value := str(line[c]) if c < line.size() else ""
			if column_name != "":
				entry[column_name] = value
		rows[key] = entry
	return {"rows": rows, "languages": languages}


func _is_fill(value: String) -> bool:
	if value == "":
		return false
	for pattern in _patterns:
		var item: Dictionary = pattern
		if str(item.get("english", "")) == value:
			return true
	return false


func _has_index(indexes: Array, wanted: int) -> bool:
	for index in indexes:
		if int(index) == wanted:
			return true
	return false


func _braces(template: String) -> String:
	var out := ""
	var n := 0
	var i := 0
	while i < template.length():
		if template[i] == "%" and i + 1 < template.length():
			var nxt := template[i + 1]
			if nxt == "%":
				out += "%"
				i += 2
				continue
			if nxt == "s" or nxt == "d":
				out += "{%d}" % n
				n += 1
				i += 2
				continue
		out += template[i]
		i += 1
	return out


func _select_picker(menu: OptionButton) -> void:
	var picked := choice()
	for i in menu.item_count:
		if str(menu.get_item_metadata(i)) == picked:
			menu.select(i)
			return


func _install_font_fallbacks() -> void:
	_fallbacks.clear()
	for path in [FONT_LATIN, FONT_JA, FONT_ZH_CN, FONT_ZH_TW, FONT_KO]:
		_fallbacks.append(_fallback_font(path))
	for path in FONT_UI:
		var font := load(path) as FontFile
		if font != null:
			font.fallbacks = _fallbacks
	var theme := load("res://default_theme.tres") as Theme
	if theme != null and theme.default_font is FontFile:
		(theme.default_font as FontFile).fallbacks = _fallbacks


func _fallback_font(path: String) -> FontFile:
	var font := FontFile.new()
	font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	font.hinting = TextServer.HINTING_LIGHT
	font.data = FileAccess.get_file_as_bytes(path)
	return font


func _capture_titles(node: Node) -> void:
	if node is Window:
		var win := node as Window
		if win.has_meta(&"locale_title"):
			win.title = _translate_piece(str(win.get_meta(&"locale_title")))
		elif win.title != "":
			bind_title(win, win.title)
	for child in node.get_children():
		_capture_titles(child)
