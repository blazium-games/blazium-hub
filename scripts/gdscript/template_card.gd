class_name TemplateCard
extends PanelContainer
## One template tile on the Templates page: preview image (or a themed placeholder),
## friendly title, tags, a short summary, and a "Use this template" button.

signal chosen(starter_name: String)

const PREVIEW_HEIGHT := 150.0
const SUMMARY_LINES := 3

const COLOR_CARD := Color(0.164706, 0.0784314, 0.207843, 0.85)
const COLOR_CARD_HOVER := Color(0.215686, 0.105882, 0.270588, 0.95)
const COLOR_ACCENT := Color(0.678431, 0.254902, 0.870588, 1)
const COLOR_MUTED := Color(1, 1, 1, 0.65)
const COLOR_TAG_BG := Color(0.678431, 0.254902, 0.870588, 0.22)
const COLOR_PLACEHOLDER_TOP := Color(0.262745, 0.160784, 0.407843, 1)
const COLOR_PLACEHOLDER_BOTTOM := Color(0.172549, 0.0823529, 0.215686, 1)
const HEADER_FONT := preload("res://assets/DMSans-ExtraBold.ttf")
const ICON := preload("res://small_icon.svg")

var entry: Dictionary = {}

var _style: StyleBoxFlat
var _preview: TextureRect
var _placeholder: Control
var _button: Button


static func make_tag_chip(text: String) -> PanelContainer:
	var chip := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_TAG_BG
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	chip.add_theme_stylebox_override("panel", sb)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 13)
	chip.add_child(l)
	return chip


## Themed stand-in used until (or instead of) a real screenshot.
static func make_placeholder(title: String, tags: PackedStringArray, big: bool = false) -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.clip_contents = true
	var bg := TextureRect.new()
	var grad := Gradient.new()
	grad.colors = PackedColorArray([COLOR_PLACEHOLDER_TOP, COLOR_PLACEHOLDER_BOTTOM])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 1)
	bg.texture = gt
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(col)
	var icon := TextureRect.new()
	icon.texture = ICON
	icon.custom_minimum_size = Vector2(48, 48) if big else Vector2(32, 32)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = Color(1, 1, 1, 0.85)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(icon)
	var t := Label.new()
	t.text = title
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", HEADER_FONT)
	t.add_theme_font_size_override("font_size", 30 if big else 20)
	col.add_child(t)
	if not tags.is_empty():
		var s := Label.new()
		s.text = " · ".join(tags)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s.add_theme_color_override("font_color", COLOR_MUTED)
		s.add_theme_font_size_override("font_size", 15 if big else 13)
		col.add_child(s)
	if not big:
		return root
	var hint := Label.new()
	hint.text = "No preview image yet"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.4))
	hint.add_theme_font_size_override("font_size", 12)
	col.add_child(hint)
	return root


func _init(p_entry: Dictionary = {}) -> void:
	entry = p_entry
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_ALL
	var tip_title := str(entry.get("title", ""))
	if tip_title.is_empty():
		tip_title = Locale.say("this template")
	tooltip_text = Locale.fmt("Click to see details and create a project from %s", [tip_title])
	_style = StyleBoxFlat.new()
	_style.bg_color = COLOR_CARD
	_style.set_corner_radius_all(10)
	_style.set_border_width_all(2)
	_style.border_color = Color(COLOR_ACCENT, 0.0)
	_style.content_margin_left = 0
	_style.content_margin_right = 0
	_style.content_margin_top = 0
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
	var tags: PackedStringArray = entry.get("tags", PackedStringArray())
	_placeholder = make_placeholder(str(entry.get("title", "")), tags)
	_placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_child(_placeholder)
	_preview = TextureRect.new()
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.visible = false
	frame.add_child(_preview)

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

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(title_row)
	var title := Label.new()
	title.text = str(entry.get("title", ""))
	title.theme_type_variation = &"SmallHeaderLabel"
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_row.add_child(title)
	for tag in tags:
		title_row.add_child(make_tag_chip(tag))

	var summary := Label.new()
	summary.text = str(entry.get("summary", ""))
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.max_lines_visible = SUMMARY_LINES
	summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	summary.add_theme_color_override("font_color", COLOR_MUTED)
	summary.add_theme_font_size_override("font_size", 14)
	summary.custom_minimum_size = Vector2(0, 58)
	summary.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inner.add_child(summary)

	_button = Button.new()
	_button.text = "Use this template"
	_button.theme_type_variation = &"FilledButton"
	_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_button.pressed.connect(_emit_chosen)
	inner.add_child(_button)


func set_preview(tex: Texture2D) -> void:
	if tex == null:
		return
	_preview.texture = tex
	_preview.visible = true
	_placeholder.visible = false


func _set_hover(on: bool) -> void:
	_style.border_color = Color(COLOR_ACCENT, 0.9 if on else 0.0)
	_style.bg_color = COLOR_CARD_HOVER if on else COLOR_CARD


func _emit_chosen() -> void:
	chosen.emit(str(entry.get("name", "")))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_emit_chosen()
	elif event.is_action_pressed("ui_accept"):
		accept_event()
		_emit_chosen()
