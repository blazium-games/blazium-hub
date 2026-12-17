extends AutoworkTest
## Plain-language error wording.

const HubText = preload("res://scripts/gdscript/hub_text.gd")


func test_019_friendly_errors() -> void:
	assert_true(HubText.friendly_error("blazium-cli not found").contains("Settings"))
	assert_true(HubText.friendly_error("HTTP result 4").contains("internet"))
	assert_true(HubText.friendly_error("HTTP 404 for /x").contains("isn't on the Blazium servers"))
	assert_true(HubText.friendly_error("HTTP 500 for /x").contains("returned an error"))
	assert_true(HubText.friendly_error("project has no main scene").contains("main scene"))
	assert_true(HubText.friendly_error("Another CLI operation is already running").contains("still running"))
	assert_true(HubText.friendly_error("sha256 mismatch").contains("damaged"))
	assert_true(HubText.friendly_error("").contains("Activity log"))
	assert_eq(HubText.friendly_error("Everything is up to date"), "Everything is up to date", "plain lines pass through")
	assert_eq(HubText.friendly_error("x".repeat(400)).length(), HubText.MAX_STATUS_LEN)


func test_019_helpers() -> void:
	assert_eq(HubText.plural(1, "template"), "1 template")
	assert_eq(HubText.plural(3, "template"), "3 templates")
	assert_eq(HubText.plural(0, "entry", "entries"), "0 entries")
	assert_eq(HubText.channel_label("release"), "Stable")
	assert_eq(HubText.channel_label("prerelease"), "Preview")
	assert_eq(HubText.channel_label("nightly"), "Nightly")
