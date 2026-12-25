extends RefCounted
## Where leaving a chapter screen lands (relay_preview.gd _leave). Back goes to
## the page the player came from, Home goes Home. The leave itself (save, turn
## and retry handling) is the same for both; only the page after it differs.
const HOME := "home"
## Solo: the chapter list (presentation/journey_flow.gd).
const JOURNEY := "journey"
## A friend, queue, public or duel room: the room lobby (presentation/room_hub_flow.gd),
## where a duel's room is listed with its Duel tag.
const ROOMS := "rooms"

## A solo replay or a watched Hard run: the Replays list it was opened from
## (presentation/replays_flow.gd show_after_replay).
const REPLAYS := "replays"

## `online`: a room; `home`: the Home button; `replay_only`: a replay opened from Replays.
static func target(online: bool, home: bool, replay_only: bool = false) -> String:
	if home: return HOME
	if online: return ROOMS
	return REPLAYS if replay_only else JOURNEY
