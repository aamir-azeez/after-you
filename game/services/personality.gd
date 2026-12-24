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
## The pip the game answers for in solo play.
const SOLO_FRIEND := CURIOUS
## Used for a friend whose own is not known here.
const NEUTRAL := CALM

static func own(settings: Dictionary) -> String:
	var chosen := str(settings.get(SETTING, DEFAULT))
	return chosen if chosen in LIST else DEFAULT
