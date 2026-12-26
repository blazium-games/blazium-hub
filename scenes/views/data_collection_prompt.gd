extends ConfirmationDialog

signal consent_given(enabled: bool, crash_reports: bool)

const MAX_WIDTH := 620
const MAX_HEIGHT := 460
const MIN_WIDTH := 480

const INFO_TEXT: String = "We'd like to collect a little bit of data to see what setups people are on and iron out bugs. It's totally optional, and you can switch it off any time in Settings. We don't connect it with your account. Here's what we'd get:"

const COLLECTED_DATA: Array = [
	["Operating system", "Whether you're on Windows, macOS, or Linux, and the type of your processor."],
	["Hub version", "Which version of the Hub you use."],
	["Session events", "When you open the Hub, and for how long. There's a random session id, but it's fresh each time you start the app."],
	["Country", "The country your connection comes from. We don't store your network address."],
]
const WINDOWS_SETUP: Array = ["Setup", "When you install, update or remove the Hub with its setup program."]

@onready var info_label: Label = %InfoLabel
@onready var scroll: ScrollContainer = %CollectedScroll
@onready var list_box: VBoxContainer = %CollectedList
@onready var crash_checkbox: CheckBox = %CrashCheckbox


func _ready() -> void:
	confirmed.connect(_on_allow)
	canceled.connect(_on_decline)
	_build_list()
	popup_centered()
	_clamp_size()


func _clamp_size() -> void:
	var target := Vector2i(
		maxi(mini(size.x, MAX_WIDTH), MIN_WIDTH),
		maxi(mini(size.y, MAX_HEIGHT), min_size.y)
	)
	set_size(target)


func _build_list() -> void:
	info_label.text = INFO_TEXT
	if OS.get_name() == "Windows":
		scroll.custom_minimum_size.y = 190 # The whole list shows without scrolling, also with the setup line.
	for item: Array in COLLECTED_DATA + ([WINDOWS_SETUP] if OS.get_name() == "Windows" else []):
		var name_text: String = str(item[0])
		var desc_text: String = str(item[1])
		var name_label := Label.new()
		name_label.text = name_text
		name_label.theme_type_variation = &"SmallHeaderLabel"
		list_box.add_child(name_label)
		var desc_label := Label.new()
		desc_label.text = desc_text
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list_box.add_child(desc_label)
	scroll.scroll_vertical = 0


func _on_allow() -> void:
	consent_given.emit(true, crash_checkbox.button_pressed)
	queue_free()


func _on_decline() -> void:
	consent_given.emit(false, false)
	queue_free()
