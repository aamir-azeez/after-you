extends RefCounted
## How a pip talks (services/talk_script.gd "variants"): one of four, all free. The player's own is a setting; the pip the game
## answers for has a set one. A talk reads it once, as it starts, so a change counts from the next talk.
const CHEERY := "cheery"
const CURIOUS := "curious"
const CALM := "calm"
const GRUMBLY := "grumbly"
const LIST: Array[String] = [CHEERY, CURIOUS, CALM, GRUMBLY]
const SETTING := "personality"
const DEFAULT := CHEERY
## The pip the game answers for in solo play, and a room partner whose own this phone wasn't told.
const SOLO_FRIEND := CURIOUS
## Whose words a line falls back on that has none for its speaker: also for the "" that notes of old turns keep for a friend
## (services/talk_notes.gd), so an old replay goes on talking as it did.
const NEUTRAL := CALM

static func own(settings: Dictionary) -> String:
	var chosen := str(settings.get(SETTING, DEFAULT))
	return chosen if chosen in LIST else DEFAULT

## The one write of the player's own, through the settings flow. False when `mood` isn't one of LIST or nothing was kept.
static func save(settings_flow: Variant, mood: String) -> bool:
	return mood in LIST and settings_flow != null and settings_flow.save_setting(SETTING, mood)

## A room partner's: `told` is the "partner_personality" that came beside the room (services/rooms_api.gd), one of LIST. A server
## that doesn't send it, or sends anything else, leaves the solo friend's.
static func of_friend(told: Variant) -> String:
	return told if told is String and told in LIST else SOLO_FRIEND

## Who talks how where the player has no room partner, by the script's speakers.
static func solo(settings: Dictionary) -> Dictionary:
	return {"orange": own(settings), "blue": SOLO_FRIEND, "pip": own(settings), "friend": SOLO_FRIEND, "both": own(settings)}
