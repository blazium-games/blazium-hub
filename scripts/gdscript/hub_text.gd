extends RefCounted
## Plain-language wording for errors and status messages shown in the Hub.
## Raw details still go to the activity log; people see the friendly line.
## Use via: const HubText = preload("res://scripts/gdscript/hub_text.gd")

const MAX_STATUS_LEN := 160


static func shorten(msg: String, max_len: int = MAX_STATUS_LEN) -> String:
	var s := msg.strip_edges()
	if s.length() > max_len:
		return s.substr(0, max_len - 1) + "…"
	return s


## Turn a raw CLI / CDN error into something a person can act on.
static func friendly_error(raw: String) -> String:
	var msg := raw.strip_edges()
	var lower := msg.to_lower()
	if msg.is_empty():
		return "Something went wrong. Settings > Activity log has the details."
	if lower.contains("blazium-cli not found") or lower.contains("rejected unsafe cli path"):
		return "Blazium Hub can't find blazium-cli. Set its location in Settings."
	if lower.contains("another cli operation is already running"):
		return "Another task is still running. Try again when it finishes."
	if lower.contains("no main scene"):
		return "This project has no main scene yet. Open it in the editor and pick one first."
	if lower.contains("did not become ready"):
		return "The editor started, but it took too long to respond. It may still be loading."
	if lower.contains("http result") or lower.contains("http request failed") or lower.contains("cannot resolve") \
			or lower.contains("no such host") or lower.contains("connection refused") or lower.contains("timeout"):
		return "Couldn't reach the Blazium servers. Check your internet connection and try again."
	if lower.begins_with("http 404"):
		return "That file isn't on the Blazium servers anymore. Try refreshing."
	if lower.begins_with("http "):
		return "The Blazium servers returned an error. Try again in a moment."
	if lower.contains("response too large"):
		return "The download was larger than expected, so it was skipped for safety."
	if lower.contains("not on allowed cdn host") or lower.contains("rejected"):
		return "That link was blocked because it doesn't come from a trusted Blazium address."
	if lower.contains("sha256") or lower.contains("checksum") or lower.contains("hash mismatch"):
		return "The download was damaged or changed on the way. Please try again."
	if lower.contains("access is denied") or lower.contains("permission denied"):
		return "Blazium Hub isn't allowed to write there. Choose a different folder."
	if lower.contains("not empty"):
		return "That folder already has files in it. Choose an empty or new folder."
	if lower.contains("failed to parse json") or lower.contains("empty cli output"):
		return "blazium-cli gave an answer Hub didn't understand. Check for a blazium-cli update in Settings."
	return shorten(msg)


static func plural(count: int, one: String, many: String = "") -> String:
	if count == 1:
		return "1 %s" % one
	return "%d %s" % [count, many if not many.is_empty() else one + "s"]


static func channel_label(channel: String) -> String:
	match channel.strip_edges().to_lower():
		"release":
			return "Stable"
		"prerelease", "pre-release":
			return "Preview"
		"nightly":
			return "Nightly"
		_:
			return channel.strip_edges().capitalize()
