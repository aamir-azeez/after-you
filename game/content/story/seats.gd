extends RefCounted
## Where a character of a level stands ("talkers", content/dressing/catalog.gd): one spot a stage, or a list of them, of which the
## first that fits what is shown is its own. A spot fits when all it asks for holds, so the last one asks for nothing, or the
## character is not there at all:
##   "turn": n, "from_turn": n   that turn of the stage, or that one and every later one (as a cue's, services/talk_cues.gd)
##   "items": {item: spot}       those carried items lie at those spots
##   "until": a talk's id        that talk is still to come on this phone (presentation/level_talk.gd ahead()); never where nobody
##                               talks: a replay, a hard run, a level told before
##   "unless": a talk's id       that talk was not had here, in the level as it is open now
## "hides": true: it is behind something there on purpose, so a talk's camera does not go round to see its face until it has moved.
## The rest is read from the state the world is shown alone, so live play, playback, replay and both phones agree. Between two
## spots at the same place only the "parts" change ("Wet": it drips, kit/wet.gd). "wraps": {"item", "part"}: that carried item is inside that part of its
## model, and is not drawn by itself while the part shows. "gives": a clip it plays once as a part goes away in play, the
## hand-over where no talk has one. "carries": {a name: kit/props.gd rows}: what it has with it, cm from its feet,
## z ahead, and a part of it by that name.

## The spots of the stage: one, a list, or {}.
static func here(spots: Dictionary, stage: String) -> Variant:
	return spots.get(stage, spots.get("*", {}))

static func pick(spots: Variant, state: Dictionary, ahead: Array = [], had: Array = []) -> Dictionary:
	if spots is Dictionary: return spots
	for spot: Dictionary in spots:
		if fits(spot, state, ahead, had): return spot
	return {}

static func fits(spot: Dictionary, state: Dictionary, ahead: Array = [], had: Array = []) -> bool:
	if (spot.has("until") and str(spot.until) not in ahead) or str(spot.get("unless", "")) in had: return false
	var turn := int(state.get("turn_number", 1))
	if turn != int(spot.get("turn", turn)) or turn < int(spot.get("from_turn", 1)): return false
	var items: Dictionary = state.get("mechanisms", {}).get("items", {})
	var rests := {}
	for id: String in items: rests[id] = str(items[id].get("spot", ""))
	return lie(spot.get("items", {}), rests)

## Whether each item of `wanted` {item: spot} lies there, by `rests` {item: the spot it is at}; one that isn't about lies nowhere.
static func lie(wanted: Dictionary, rests: Dictionary) -> bool:
	return wanted.keys().all(func(id: String) -> bool: return rests.has(id) and str(rests[id]) == str(wanted[id]))

static func same_place(spot: Dictionary, other: Dictionary) -> bool:
	return ["at", "y", "yaw", "surface", "does", "sound", "carries"].all(func(field: String) -> bool: return spot.get(field) == other.get(field))
