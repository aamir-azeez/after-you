extends RefCounted
## When a level's characters speak. Its talk file (services/talk_script.gd):
## {"lines": [...]}, in order, each line whole with its words, its replies and what sets it off:
##   "id", "speaker", "mood", "place" ("bubble", "panel" or "big_moment"), "text", "text_without_name" (when "text" uses
##   {name}) and "replies" (services/talk_run.gd);
##   "on": what sets it off, "stage": only in that stage, "turn": only on that turn of the stage, "after": seconds (for
##   "still"), "before": an event that makes a "still" line pointless once it has happened, "while": "at_goal" (the live
##   pip stands at the lit goal), a true flag of the snapshot, a pad held ("pad:<id>"), a control at a value ("control:<id>:<value>") or an action on offer ("action:take"),
##   "items": {item: spot}, said only while those carried items lie at those spots,
##   "either": a "spot" talk the friend's pip sets off too, as its turn plays beside the live one,
##   "hook": what to ask the game for before the line (presentation/level_talk.gd HOOKS), "needs_answer": said only when that came back with something;
##   "louder": decibels the voices of a talk in play are up, beside something loud;
##   "then": the lines that answer a bubble at once, each a line like any other without an "on".
## "text" may be a list of pages: one tap each in a full talk, one bubble after another in play ("text_without_name" has as
## many). pages() turns every page into a line of its own, so nothing after it knows about pages, and takes the action tags out
## of its words (services/talk_actions.gd): they are the line's "acts" from there on (acts()).
## `on` is "open" (the full talk before the level's very first turn), "done" (the full talk after its ending), "turn" (a live
## turn begins), "watch" (the friend's turn starts playing back), "still" (the player has not touched anything for `after`
## seconds), "walked" (the first step of a turn), "floor:<id>" (the live pip has
## come onto that floor from another), "pad:<id>" (the live pip steps on it), "action:<id>" (that action is on
## offer, as "action:throw"), "rests:<spot>" (an item is set down at that spot), "scene:<id>" (the ending's "say" step), or any event of the simulation as it is
## ("bridge_opened:plank", "dropped:p0").
## "spot" (the live pip comes within "near" cm of "at" [x, z] cm, or of any of a list of them, on "surface" when that is given;
## with "both" the friend's pip is there too). Any other cue with a "surface" (one floor or a list) waits for the live pip to be on it: the one who
## rides says so, never the one who only watches. A "still" with an "at" waits for a pip standing still there. "ball:rolled" is the
## first push that moves a ball, "<kind>:*" any event of that kind ("selector:*"), "from_turn": not before that turn of the stage.
## A story script (services/talk_script.gd) gives its cues here too: each names its "talk", and a line that is "full" is part
## of a talk that holds the level, whatever sets it off.
## Each line in play speaks once per visit to the level. This only watches: it never pauses, steps or reads input for the game.
const TalkScript = preload("res://services/talk_script.gd")
const TalkActions = preload("res://services/talk_actions.gd")
const CastNames = preload("res://services/cast_names.gd")
const Seats = preload("res://content/story/seats.gd")
signal line_due(line: Dictionary)
## A talk that holds the level is due while the level plays: its id for talk().
signal talk_due(id: String)
## Something a "before" line waits for happened for the first time in this stage (waited_seen()).
signal waited_for
const TICK_RATE := 30.0
const MOVED := 2
## The moments of a full talk; every other cue is a line in play.
const FULL := ["open", "done"]
## The speaker that is read (presentation/talk/talk_cast.gd).
const CARD := "card"
const NEAR := 60
## Whether the live pip stands at the lit goal, asked only when a line waits for it (the screen's, it has the simulation).
var at_goal: Callable
## Watching the friend's turn: only a story's lines, and none that points at a button, which is for whoever holds the stick.
var story_only := false
var _cues: Array = []
var _said: Dictionary = {}
var _seen: Dictionary = {}
var _stage := ""
var _turn := 0
var _still := 0
var _spot := Vector2i.MAX
var _floor := ""
## The live pip's floor this very tick, before its events are told.
var _stands_on := ""
var _pads: Dictionary = {}
var _offered := ""
var _rests: Dictionary = {}
var _balls: Dictionary = {}

func setup(lines: Array) -> void:
	_cues = lines
	_said = {}

## The cue lines of a talk file's content: a story script keeps its pages until it is said, since each personality has its own.
static func of(parsed: Dictionary) -> Array:
	if parsed.get("scenes") is Array: return TalkScript.lines(parsed)
	return pages(parsed.lines) if parsed.get("lines") is Array else []

static func full(line: Dictionary) -> bool:
	return bool(line.get("full", false)) or str(line.get("on", "open")) in FULL

## `lines` with every page a line of its own: the first keeps what sets it off, the last keeps the replies.
static func pages(lines: Array) -> Array:
	var result: Array = []
	for line: Dictionary in lines:
		var texts: Array = line.text if line.get("text") is Array else [line.get("text", "")]
		# A card is read a page at a time, however much is on it.
		if line.get("speaker") == CARD: texts = ["\n".join(PackedStringArray(texts))]
		var plain: Variant = line.get("text_without_name", "")
		var parts: Array = []
		for index in texts.size():
			var part := line.duplicate()
			part.erase("replies")
			part.erase("then")
			if index > 0: part.erase("cue")
			part.text = str(texts[index])
			if plain is Array: part.text_without_name = str(plain[index]) if index < plain.size() else ""
			if index > 0:
				for key: String in ["hook", "needs_answer", "listeners", "window"]: part.erase(key)
				part.id = "%s.%d" % [line.get("id", ""), index + 1]
				part.page_of = line.get("page_of", line.get("id", ""))
			_untag(part)
			parts.append(part)
		if line.has("replies"):
			parts[-1].replies = line.replies.map(func(reply: Dictionary) -> Dictionary:
				var picked := reply.duplicate()
				picked.text = TalkActions.take(str(reply.get("text", ""))).text
				picked.then = pages(reply.get("then", []))
				return picked)
		# In play the first page is the cue and the rest follow it; a full talk is simply one line after another.
		var follow: Array = pages(line.get("then", []))
		if full(line): result.append_array(parts + follow)
		else:
			parts[0].then = parts.slice(1) + follow
			result.append(parts[0])
	return result

static func _untag(part: Dictionary) -> void:
	for key: String in ["text", "text_without_name"]:
		if not str(part.get(key, "")).contains("<"): continue
		var read := TalkActions.take(str(part[key]))
		part[key] = read.text
		part["acts" if key == "text" else "acts_without_name"] = read.acts

## The lines of the full talk at `moment` ("open" or "done", or a story talk's id), in order.
func talk(moment: String) -> Array:
	return _cues.filter(func(cue: Dictionary) -> bool: return str(cue.get("talk", cue.on)) == moment)

## The id of every talk that holds the level.
func full_ones() -> Array[String]:
	var ids: Array[String] = []
	for cue: Dictionary in _cues:
		var id := str(cue.get("talk", cue.on))
		if full(cue) and id not in ids: ids.append(id)
	return ids

## The held talks the screen starts itself, at `moment` ("open", "stage_open", "stage_done", "before_ending") of `stage`: their ids.
func held(moment: String, stage: String = "") -> Array[String]:
	var ids: Array[String] = []
	for cue: Dictionary in _cues:
		if str(cue.on) != moment or not full(cue) or (cue.has("stage") and str(cue.stage) != stage): continue
		var id := str(cue.get("talk", cue.on))
		if id not in ids: ids.append(id)
	return ids

## A retried turn may set `talk` off again.
func again(id: String) -> void:
	for index: int in _said.keys():
		if str(_cues[index].get("talk", "")) == id: _said.erase(index)

func active() -> bool:
	return not _cues.is_empty()

## A moment the screen knows ("watch").
func raise(event: String, stage: String = "", turn: int = 0) -> void:
	if not stage.is_empty() and stage != _stage: _seen = {}
	if not stage.is_empty(): _stage = stage
	if turn > 0: _turn = turn
	_happened(event)

## A live turn is at its first tick.
func turn_began(state: Dictionary) -> void:
	if not active(): return
	rest(state)
	raise("turn", str(state.get("stage_id", "")), int(state.get("turn_number", 1)))

## A turn goes on from its middle (a saved one, or after a replay was watched): nothing starts, and only what changes from
## here is news. `did`: what had already happened when the turn was left (waited_seen()).
func goes_on(state: Dictionary, did: Array = []) -> void:
	if not active(): return
	rest(state)
	var stage := str(state.get("stage_id", ""))
	if stage != _stage: _seen = {}
	_stage = stage
	_turn = int(state.get("turn_number", 1))
	for event: Variant in did: _seen[str(event)] = true

## What has happened in this stage that makes a line pointless.
func waited_seen() -> Array:
	return _seen.keys().filter(_waited)

func _waited(event: String) -> bool:
	return _cues.any(func(cue: Dictionary) -> bool: return str(cue.get("before", "")) == event)

## What already is as a turn (played or watched) starts, so only what changes from here is news.
func rest(state: Dictionary) -> void:
	_still = 0
	_spot = Vector2i.MAX
	_floor = ""
	_pads = state.get("hold_pads", {}).duplicate()
	_offered = str(state.get("context_action", {}).get("id", ""))
	_rests = {}
	_balls = _places(state)
	for id: Variant in state.get("mechanisms", {}).get("items", {}): _rests[id] = str(state.mechanisms.items[id].get("spot", ""))

## One shown tick of the live turn.
func step(state: Dictionary) -> void:
	if not active(): return
	var player: Dictionary = state.get("players", {}).get(str(state.get("active_slot", "")), {})
	var floor := str(player.get("surface_id", ""))
	_stands_on = floor
	for event: Variant in state.get("events", []):
		_happened(str(event), state)
		if str(event).contains(":"): _happened(str(event).get_slice(":", 0) + ":*", state)
	# "not_theirs": the friend's watcher takes in what the live pip did to the level without making it the friend's.
	var told := not bool(state.get("not_theirs", false))
	var balls := _places(state)
	if told and balls != _balls: _happened("ball:rolled", state)
	_balls = balls
	var spot := Vector2i(int(player.get("x", 0)), int(player.get("z", 0)))
	if not _floor.is_empty() and floor != _floor: _happened("floor:" + floor, state)
	_floor = floor
	var pads: Dictionary = state.get("hold_pads", {})
	for id: Variant in pads:
		if told and bool(pads[id]) and not bool(_pads.get(id, false)): _happened("pad:%s" % id, state)
	_pads = pads.duplicate()
	var items: Dictionary = state.get("mechanisms", {}).get("items", {})
	for id: Variant in items:
		var spot_id := str(items[id].get("spot", ""))
		if told and not spot_id.is_empty() and spot_id != str(_rests.get(id, "")): _happened("rests:" + spot_id, state)
		_rests[id] = spot_id
	var action: Dictionary = state.get("context_action", {})
	var offer := str(action.get("id", "")) if bool(action.get("enabled", false)) else ""
	if offer != _offered and not offer.is_empty(): _happened("action:" + offer, state)
	_offered = offer
	if _spot != Vector2i.MAX and (spot - _spot).length() >= MOVED:
		_still = 0
		_happened("walked", state)
	else: _still += 1
	_spot = spot
	for index in _cues.size():
		var cue: Dictionary = _cues[index]
		if str(cue.on) == "spot":
			if _there(cue, spot, floor) and (not cue.get("both", false) or _friend_there(cue, state)) or cue.get("either", false) and _friend_there(cue, state): _try(index)
		elif str(cue.on) == "still" and _still >= int(float(cue.get("after", 3.0)) * TICK_RATE) and (not cue.has("at") or _there(cue, spot, floor)): _try(index, state)

## Whether a pip at `spot` on `floor` is where `cue` says.
static func _there(cue: Dictionary, spot: Vector2i, floor: String) -> bool:
	if not _on_floor(cue, floor): return false
	return (cue.at if cue.at[0] is Array else [cue.at]).any(func(at: Array) -> bool: return (spot - Vector2i(int(at[0]), int(at[1]))).length() <= float(cue.get("near", NEAR)))

## Whether the friend's pip, not the live one, is who is at an "either" talk: it speaks as whoever got there. Read from
## where the pips stand, so a talk taken up again after a pause needs nothing kept.
func friends(talk_id: String, state: Dictionary) -> bool:
	var player: Dictionary = state.get("players", {}).get(str(state.get("active_slot", "")), {})
	var spot := Vector2i(int(player.get("x", 0)), int(player.get("z", 0)))
	return _cues.any(func(cue: Dictionary) -> bool: return str(cue.get("talk", "")) == talk_id and cue.get("either", false) and not _there(cue, spot, str(player.get("surface_id", ""))) and _friend_there(cue, state))

static func _on_floor(cue: Dictionary, floor: String) -> bool:
	return not cue.has("surface") or floor in (cue.surface if cue.surface is Array else [cue.surface])

static func _friend_there(cue: Dictionary, state: Dictionary) -> bool:
	var pips: Dictionary = state.get("players", {})
	return pips.keys().any(func(slot: String) -> bool: return slot != str(state.get("active_slot", "")) and _there(cue, Vector2i(int(pips[slot].x), int(pips[slot].z)), str(pips[slot].get("surface_id", ""))))

static func _places(state: Dictionary) -> Dictionary:
	var found := {}
	for id: Variant in state.get("props", {}): found[id] = Vector2i(int(state.props[id].x), int(state.props[id].z))
	return found

func _holds(what: String, state: Dictionary) -> bool:
	if what == "at_goal": return at_goal.is_valid() and bool(at_goal.call())
	if what.begins_with("control:"): return str(state.get("controls", {}).get(what.get_slice(":", 1), "")) == what.get_slice(":", 2)
	if what.begins_with("pad:"): return bool(_pads.get(what.trim_prefix("pad:"), false))
	return "action:" + _offered == what if what.begins_with("action:") else bool(state.get(what, false))

func _happened(event: String, state: Dictionary = {}) -> void:
	for index in _cues.size():
		if str(_cues[index].on) == event: _try(index, state)
	if _seen.has(event): return
	_seen[event] = true
	if _waited(event): waited_for.emit()

func _try(index: int, state: Dictionary = {}) -> void:
	if _said.has(index): return
	var cue: Dictionary = _cues[index]
	if story_only and (not cue.has("talk") or cue.has("points")): return
	if cue.has("stage") and str(cue.stage) != _stage: return
	if cue.has("turn") and int(cue.turn) != _turn: return
	if cue.has("from_turn") and _turn < int(cue.from_turn): return
	if cue.has("before") and _seen.has(str(cue.before)): return
	if str(cue.on) not in ["spot", "still"] and not _on_floor(cue, _stands_on): return
	if cue.has("while") and not _holds(str(cue["while"]), state): return
	if not Seats.lie(cue.get("items", {}), _rests): return
	_said[index] = true
	if not cue.has("talk") or not full(cue):
		line_due.emit(cue)
		return
	for other in _cues.size():
		if _cues[other].get("talk") == cue.talk: _said[other] = true
	talk_due.emit(str(cue.talk))

## `line`'s words with the names of `called` (services/cast_names.gd called()), or its words for a player with no {name} to use.
static func words(line: Dictionary, called: Dictionary) -> String:
	return CastNames.put(str(line.get("text_without_name" if _nameless(line, called) else "text", "")), called)

static func _nameless(line: Dictionary, called: Dictionary) -> bool:
	return not called.has("name") and str(line.get("text", "")).contains("{name}")

## What `line` asks for as it is said with words(line, called): services/talk_actions.gd take().
static func acts(line: Dictionary, called: Dictionary) -> Array:
	var bare := _nameless(line, called)
	return TalkActions.moved(line.get("acts_without_name" if bare else "acts", []), str(line.get("text_without_name" if bare else "text", "")), called)
