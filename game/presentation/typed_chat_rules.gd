extends RefCounted
## What the typed chat screens decide from the server's answers, as plain functions (no nodes), so the in-game bar, the
## room drawer and the tests read one rulebook: which field to show, the calm line for a refusal, the end date of a pause.
## Nothing here shows while the server's typed chat flag is off (RoomsApi.typed_chat_supported).
const PlayerCopy = preload("res://presentation/player_copy.gd")
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
## The quick lines on the slim row (phrase ids of core/physical/chat_lines.gd): Follow me, Wait here, Let's go, Nice, Oops, Thanks.
const CHIPS: Array[int] = [14, 13, 17, 6, 7, 5]
const MODE_FIELD := "field"
const MODE_RESTRICTED := "restricted"
const MODE_QUICK_ONLY := "quick_only"

## Whether typing exists at all: the server said so (RoomsApi.typed_chat_supported, passed in by the screen) and this room is a chat room.
static func available(supported: bool, room_chat: bool) -> bool:
	return supported and room_chat

## Which field the status asks for. `tier` is the room's ("friends", "strangers" or "" before the server judged it).
static func mode(status: Dictionary, tier: String) -> String:
	if status.get("restricted") is Dictionary and not status.restricted.is_empty(): return MODE_RESTRICTED
	if tier == "strangers" and bool(status.get("age_set", false)) and not bool(status.get("strangers", false)): return MODE_QUICK_ONLY
	return MODE_FIELD

## The stricter rules of a stranger room (the small shield).
static func shielded(tier: String) -> bool:
	return tier == "strangers"

## "Dec 23" from the server's end time (milliseconds, or seconds when small).
static func until_text(until: int) -> String:
	var seconds := until / 1000 if until >= 100000000000 else until
	var day := Time.get_date_dict_from_unix_time(seconds)
	return "%s %d" % [MONTHS[int(day.month) - 1], int(day.day)]

static func back_on(restricted: Dictionary) -> String:
	return PlayerCopy.TYPED_BACK_ON % until_text(int(restricted.get("until", 0)))

## The short reason a paused field shows.
static func paused_line(restricted: Dictionary) -> String:
	match str(restricted.get("reason", "")):
		"filter": return PlayerCopy.TYPED_PAUSED_FILTER
		"reports", "report_upheld": return PlayerCopy.TYPED_PAUSED_REPORTS
	return PlayerCopy.TYPED_PAUSED_SAFETY

## What a refusal from TypedChat.send says. "" for a code that has its own screen (the age card).
static func refusal_line(code: String) -> String:
	match code:
		"chat_filtered", "chat_filtered_contact", "invalid_chat_text": return PlayerCopy.TYPED_CANT_SEND
		"chat_rate_limited": return PlayerCopy.TYPED_SLOW_DOWN
		"chat_quick_only": return PlayerCopy.TYPED_QUICK_ONLY
		"chat_age_required": return ""
	return PlayerCopy.TYPED_UNAVAILABLE

## What stays in a field once its message went: the words written after the ones that were `sent`. Anything that no longer
## starts with those whole words was rewritten, so all of it stays.
static func typed_since(sent: String, now: String) -> String:
	var said := sent.strip_edges(false, true)
	if not now.begins_with(said): return now
	var rest := now.substr(said.length())
	var left := rest.strip_edges(true, false)
	return left if left.is_empty() or left.length() < rest.length() else now

## Messages from the friend that arrived after `seen_id`.
static func unread(messages: Array, seen_id: int) -> int:
	var count := 0
	for message: Dictionary in messages:
		if not bool(message.get("mine", false)) and int(message.id) > seen_id: count += 1
	return count

## The newest friend message, or {}.
static func last_from_friend(messages: Array) -> Dictionary:
	for index in range(messages.size() - 1, -1, -1):
		if not bool(messages[index].get("mine", false)): return messages[index]
	return {}
