class_name NewsCard
extends PanelContainer
## One article tile on the News page, built like a template card: header image
## (or a themed placeholder until it arrives), source and date, title, and summary.

signal chosen(item: Dictionary)

const NewsFeed := preload("res://scripts/gdscript/news_feed.gd")

const PREVIEW_HEIGHT := 140.0
const COLOR_CARD := Color(0.164706, 0.0784314, 0.207843, 0.85)
const COLOR_CARD_HOVER := Color(0.215686, 0.105882, 0.270588, 0.95)
const COLOR_ACCENT := Color(0.678431, 0.254902, 0.870588, 1)
const COLOR_MUTED := Color(1, 1, 1, 0.65)

var item: Dictionary = {}

var _style: StyleBoxFlat
var _preview: TextureRect
var _placeholder: Control
var _overlay: Label


static func source_label(it: Dictionary) -> String:
	if bool(it.get("is_jam", false)):
		return "Jam"
	return "Blazium Games" if str(it.get("source", "")) == "games" else "Engine"


func _init(p_item: Dictionary = {}) -> void:
	item = p_item
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_ALL
	var tip_title := str(item.get("title", ""))
	if tip_title.is_empty():
		tip_title = Locale.say("this article")
	tooltip_text = Locale.fmt("Read \"%s\"", [tip_title])
	_style = StyleBoxFlat.new()
	_style.bg_color = COLOR_CARD
	_style.set_corner_radius_all(10)
	_style.set_border_width_all(2)
	_style.border_color = Color(COLOR_ACCENT, 0.0)
	_style.content_margin_bottom = 12
	add_theme_stylebox_override("panel", _style)
	_build()
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))
	focus_entered.connect(_set_hover.bind(true))
	focus_exited.connect(_set_hover.bind(false))


func _build() -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)

	var frame := Control.new()
	frame.custom_minimum_size = Vector2(0, PREVIEW_HEIGHT)
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(frame)
	_placeholder = TemplateCard.make_placeholder(source_label(item), PackedStringArray())
	_placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_child(_placeholder)
	_preview = TextureRect.new()
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.visible = false
	frame.add_child(_preview)
	# Vector covers lose their baked-in text when rasterized, so the title goes on top.
	_overlay = Label.new()
	_overlay.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_overlay.text = str(item.get("title", ""))
	_overlay.theme_type_variation = &"SmallHeaderLabel"
	_overlay.add_theme_font_size_override("font_size", 20)
	_overlay.add_theme_constant_override("outline_size", 6)
	_overlay.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	_overlay.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay.max_lines_visible = 3
	_overlay.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_overlay.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.offset_left = 16
	_overlay.offset_right = -16
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.visible = false
	frame.add_child(_overlay)

	var body := MarginContainer.new()
	body.add_theme_constant_override("margin_left", 12)
	body.add_theme_constant_override("margin_right", 12)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 6)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(inner)

	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 8)
	meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(meta_row)
	meta_row.add_child(TemplateCard.make_tag_chip(source_label(item)))
	var date := Label.new()
	date.text = NewsFeed.short_date(str(item.get("pubDate", "")))
	date.add_theme_font_size_override("font_size", 13)
	date.add_theme_color_override("font_color", COLOR_MUTED)
	date.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	date.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	meta_row.add_child(date)

	var title := Label.new()
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var article_title := str(item.get("title", ""))
	title.text = article_title if not article_title.is_empty() else Locale.drawn(Locale.say("Untitled"))
	title.theme_type_variation = &"SmallHeaderLabel"
	title.add_theme_font_size_override("font_size", 18)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.max_lines_visible = 2
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.custom_minimum_size = Vector2(0, 46)
	inner.add_child(title)

	var summary := Label.new()
	summary.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	summary.text = str(item.get("description", ""))
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.max_lines_visible = 3
	summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	summary.add_theme_color_override("font_color", COLOR_MUTED)
	summary.add_theme_font_size_override("font_size", 14)
	summary.custom_minimum_size = Vector2(0, 58)
	summary.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inner.add_child(summary)


func set_preview(tex: Texture2D) -> void:
	if tex == null:
		return
	_preview.texture = tex
	_preview.visible = true
	_placeholder.visible = false
	_overlay.visible = str(item.get("cover", "")).to_lower().ends_with(".svg")


func _set_hover(on: bool) -> void:
	_style.border_color = Color(COLOR_ACCENT, 0.9 if on else 0.0)
	_style.bg_color = COLOR_CARD_HOVER if on else COLOR_CARD


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		chosen.emit(item)
	elif event.is_action_pressed("ui_accept"):
		accept_event()
		chosen.emit(item)
