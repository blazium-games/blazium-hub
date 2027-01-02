extends VBoxContainer
## Shared reader.json v1 format published by games_articles. Keep remote
## strings in plain labels. Each host decides how to open external links.

signal follow(label: String, url: String)

const SLUG := "whos-building-for-asmongolds-ai-game-jam"
const BASE := "https://cdn.blazium.online/articles/" + SLUG
const ARTICLE := "https://blazium.games/blog/" + SLUG
const PAGE_SIZE := 6

var _creators: Array = []
var _matches: Array = []
var _offset := 0
var _search := LineEdit.new()
var _count := Label.new()
var _previous := Button.new()
var _next := Button.new()
var _results := VBoxContainer.new()


static func valid(data: Variant) -> bool:
	if not data is Dictionary or data.get("slug") != SLUG or data.get("version") != 1:
		return false
	if not data.get("updated") is String or not data.get("intro") is Array or data.intro.size() != 4:
		return false
	for paragraph in data.intro:
		if not paragraph is String:
			return false
	if not data.get("creators") is Array or data.creators.is_empty():
		return false
	for entry in data.creators:
		if not entry is Dictionary or not entry.get("links") is Array:
			return false
		for field in ["name", "pitch", "detail"]:
			if not entry.get(field) is String:
				return false
	return true


func populate(data: Dictionary) -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)
	_creators = data.creators
	var author := str(data.get("author", "")).strip_edges().left(100)
	var byline := author + "   ·   " if not author.is_empty() else ""
	_text(self, byline + "Community roster   ·   Updated " + data.updated)
	for i in data.intro.size():
		if i == 2:
			_text(self, "What we’re building", 20)
		_text(self, data.intro[i])
	var actions := HFlowContainer.new()
	add_child(actions)
	_link(actions, "Open live tracker", ARTICLE + "#jam-tracker")
	_link(actions, "Watch Randolph", "https://www.twitch.tv/blazikin_dev")
	_link(actions, "Send a correction", ARTICLE + "#comments")
	add_child(HSeparator.new())
	_text(self, "Creator directory", 21)
	_search.placeholder_text = "Search by creator, game or genre"
	_search.clear_button_enabled = true
	_search.text_changed.connect(_filter)
	add_child(_search)
	var pager := HBoxContainer.new()
	add_child(pager)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pager.add_child(_count)
	_previous.text = "Previous"
	_previous.pressed.connect(_page.bind(-1))
	pager.add_child(_previous)
	_next.text = "Next"
	_next.pressed.connect(_page.bind(1))
	pager.add_child(_next)
	_results.add_theme_constant_override("separation", 8)
	add_child(_results)
	_filter("")


func _filter(query: String) -> void:
	_matches = []
	var term := query.strip_edges()
	for c in _creators:
		if term.is_empty() or (str(c.name) + " " + c.detail + " " + c.pitch).findn(term) >= 0:
			_matches.append(c)
	_offset = 0
	_page(0)


func _page(direction: int) -> void:
	_offset = maxi(0, _offset + direction * PAGE_SIZE)
	var end := mini(_offset + PAGE_SIZE, _matches.size())
	_previous.disabled = _offset == 0
	_next.disabled = end >= _matches.size()
	_previous.visible = _matches.size() > PAGE_SIZE
	_next.visible = _previous.visible
	_count.text = "%d–%d of %d creators" % [_offset + 1, end, _matches.size()]
	if _matches.size() <= PAGE_SIZE:
		_count.text = "%d creators" % end if end > 1 else ("1 creator" if end else "No matches")
	for child in _results.get_children():
		_results.remove_child(child)
		child.queue_free()
	for i in range(_offset, end):
		var c: Dictionary = _matches[i]
		_results.add_child(HSeparator.new())
		_text(_results, c.name, 19)
		_text(_results, c.detail)
		if not c.pitch.is_empty():
			_text(_results, c.pitch)
		var links := HFlowContainer.new()
		_results.add_child(links)
		for link in c.links:
			if link is Dictionary and link.get("url") is String and link.get("label") is String:
				_link(links, link.label, link.url)


func _text(parent: Control, content: String, font_size := 0) -> void:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = content
	if font_size:
		label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)


func _link(parent: Control, caption: String, url: String) -> void:
	if not url.begins_with("https://") or caption.is_empty() or caption.length() > 32:
		return
	var button := Button.new()
	button.text = caption
	button.tooltip_text = url
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(func() -> void: follow.emit(caption, url))
	parent.add_child(button)
