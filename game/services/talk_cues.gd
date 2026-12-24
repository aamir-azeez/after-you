extends RefCounted
## When a level's characters speak. A chapter's descriptor names its talk file ("talk", under content/talk/): one level of the
## story script as it is, and what sets each of its scenes off:
##   "scenes": [{"trigger", "lines": [...]}], each line {"speaker", "mood", "place" ("bubble", "panel" or "moment"), "text": [pages]},
##   with "text_without_name" (as many pages) when "text" uses {name}, or "variants" {personality: [pages]} for "text";
##   {"choice", "options": [{"text", "leads_to": [lines]}]}, the replies to the line before it; {"picture"}: a note for the art, or a
##   film shown there in a full talk ({"kind": "film", "look": a film of content/endings});
##   "cues": {trigger: what sets it off}, by default the trigger itself: "on" (below), "stage": only in that stage, "turn": only on
##   that turn of the stage, "after": seconds (for "still"), "before": an event that makes a "still" line pointless once it has
##   happened, "while": "at_goal" (the live pip stands at the lit goal), a true flag of the snapshot, a pad held ("pad:<id>") or an action on
##   offer ("action:take"), "hook": what to ask the game for (presentation/level_talk.gd HOOKS) before line "hook_at" (the first),
##   "points": the control shown with it ("stick", "action" or "finish", presentation/chapter_controls.gd point_at), on its own
##   when the scene has no lines, "needs_answer": that line is said only when it came back with something, "leaves": the reply that leaves the level.
## read() turns that into lines, each whole with its "id", its "replies" (services/talk_run.gd) and, on a scene's first, its cue;
## every page is a line of its own: one tap each in a full talk, one bubble after another in play ("then").
## `on` is "open" (the full talk before the level's very first turn), "done" (the full talk after its ending), "turn" (a live
## turn begins), "watch" (the friend's turn starts playing back), "still" (the player has not touched anything for `after`
## seconds), "walked" (the first step of a turn), "floor:<id>" (the live pip has
## come onto that floor from another), "pad:<id>" (the live pip steps on it), "action:<id>" (that action is on
## offer, as "action:throw"), "rests:<spot>" (an item is set down at that spot), "scene:<id>" (the ending's "say" step), or any event of the simulation as it is
## ("bridge_opened:plank", "dropped:p0").
## Each line in play speaks once per visit to the level. This only watches: it never pauses, steps or reads input for the game.
signal line_due(line: Dictionary)
const TICK_RATE := 30.0
const MOVED := 2
## The moments of a full talk; every other cue is a line in play.
const FULL := ["open", "done"]
## Which of a line's "variants" a pip says in solo play, until the player can pick their own.
const PERSONALITY := {"orange": "cheery", "blue": "curious"}
## Whether the live pip stands at the lit goal, asked only when a line waits for it (the screen's, it has the simulation).
var at_goal: Callable
var _cues: Array = []
var _said: Dictionary = {}
var _seen: Dictionary = {}
var _stage := ""
var _turn := 0
var _still := 0
var _spot := Vector2i.MAX
var _floor := ""
var _pads: Dictionary = {}
var _offered := ""
var _rests: Dictionary = {}

func setup(lines: Array) -> void:
	_cues = lines

## The lines of a talk file, [] when it does not load.
static func read(path: String) -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if not path.is_empty() else null
	return script_lines(parsed) if parsed is Dictionary else []

static func script_lines(level: Dictionary) -> Array:
	var result: Array = []
	for scene: Dictionary in level.get("scenes", []):
		var trigger := str(scene.trigger)
		var cue := {"on": trigger}
		cue.merge(level.get("cues", {}).get(trigger, {}), true)
		var said := _said_lines(scene.lines, trigger, str(cue.get("leaves", "")))
		if said.is_empty() and cue.has("points"): said = [{"id": trigger, "text": ""}]
		if said.is_empty(): continue
		if cue.has("hook"):
			var asks: Dictionary = said[int(cue.get("hook_at", 0))]
			for key: String in ["hook", "needs_answer"]: asks[key] = cue.get(key, false)
		for key: String in ["hook", "hook_at", "needs_answer", "leaves"]: cue.erase(key)
		if str(cue.on) in FULL:
			for line: Dictionary in said: line.on = cue.on
		else: said = [said[0].merged({"then": said.slice(1)})]
		said[0].merge(cue)
		result.append_array(said)
	return pages(result)

static func _said_lines(source: Array, id: String, leaves: String) -> Array:
	var result: Array = []
	for line: Dictionary in source:
		var line_id := "%s.%d" % [id, result.size()]
		if line.has("choice"):
			result[-1].replies = line.options.map(func(option: Dictionary) -> Dictionary:
				var words: Variant = _worded(option, str(line.choice))
				var reply := {"text": words, "then": _said_lines(option.get("leads_to", []), "%s:%s" % [line_id, words], leaves)}
				if words == leaves: reply.does = "leave"
				return reply)
		elif line.has("picture"):
			if line.picture is Dictionary: result.append({"id": line_id, "picture": line.picture, "text": ""})
		else:
			var said := {"id": line_id, "speaker": line.speaker, "mood": line.mood, "place": line.place, "text": _worded(line, str(line.speaker))}
			if line.has("text_without_name"): said.text_without_name = line.text_without_name
			result.append(said)
	return result

static func _worded(line: Dictionary, speaker: String) -> Variant:
	return line.variants[PERSONALITY.get(speaker, "cheery")] if line.get("variants") is Dictionary else line.text

## `lines` with every page a line of its own: the first keeps what sets it off, the last keeps the replies.
static func pages(lines: Array) -> Array:
	var result: Array = []
	for line: Dictionary in lines:
		var texts: Array = line.text if line.get("text") is Array else [line.get("text", "")]
		var plain: Variant = line.get("text_without_name", "")
		var parts: Array = []
		for index in texts.size():
			var part := line.duplicate()
			part.erase("replies")
			part.erase("then")
			part.text = str(texts[index])
			if plain is Array: part.text_without_name = str(plain[index]) if index < plain.size() else ""
			if index > 0:
				for key: String in ["hook", "needs_answer"]: part.erase(key)
				part.id = "%s.%d" % [line.get("id", ""), index + 1]
				part.page_of = line.get("id", "")
			parts.append(part)
		if line.has("replies"):
			parts[-1].replies = line.replies.map(func(reply: Dictionary) -> Dictionary:
				var picked := reply.duplicate()
				picked.then = pages(reply.get("then", []))
				return picked)
		# In play the first page is the cue and the rest follow it; a full talk is simply one line after another.
		var follow: Array = pages(line.get("then", []))
		if str(line.get("on", "open")) in FULL: result.append_array(parts + follow)
		else:
			parts[0].then = parts.slice(1) + follow
			result.append(parts[0])
	return result

## The lines of the full talk at `moment` ("open" or "done"), in order.
func talk(moment: String) -> Array:
	return _cues.filter(func(cue: Dictionary) -> bool: return str(cue.on) == moment)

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
	_still = 0
	_spot = Vector2i.MAX
	_floor = ""
	_pads = state.get("hold_pads", {}).duplicate()
	_offered = str(state.get("context_action", {}).get("id", ""))
	_rests = {}
	for id: Variant in state.get("mechanisms", {}).get("items", {}): _rests[id] = str(state.mechanisms.items[id].get("spot", ""))
	raise("turn", str(state.get("stage_id", "")), int(state.get("turn_number", 1)))

## One shown tick of the live turn.
func step(state: Dictionary) -> void:
	if not active(): return
	for event: Variant in state.get("events", []): _happened(str(event))
	var player: Dictionary = state.get("players", {}).get(str(state.get("active_slot", "")), {})
	var spot := Vector2i(int(player.get("x", 0)), int(player.get("z", 0)))
	var floor := str(player.get("surface_id", ""))
	if not _floor.is_empty() and floor != _floor: _happened("floor:" + floor)
	_floor = floor
	var pads: Dictionary = state.get("hold_pads", {})
	for id: Variant in pads:
		if bool(pads[id]) and not bool(_pads.get(id, false)): _happened("pad:%s" % id)
	_pads = pads.duplicate()
	var items: Dictionary = state.get("mechanisms", {}).get("items", {})
	for id: Variant in items:
		var spot_id := str(items[id].get("spot", ""))
		if not spot_id.is_empty() and spot_id != str(_rests.get(id, "")): _happened("rests:" + spot_id)
		_rests[id] = spot_id
	var action: Dictionary = state.get("context_action", {})
	var offer := str(action.get("id", "")) if bool(action.get("enabled", false)) else ""
	if offer != _offered and not offer.is_empty(): _happened("action:" + offer)
	_offered = offer
	if _spot != Vector2i.MAX and (spot - _spot).length() >= MOVED:
		_still = 0
		_happened("walked")
	else: _still += 1
	_spot = spot
	for index in _cues.size():
		var cue: Dictionary = _cues[index]
		if str(cue.on) == "still" and _still >= int(float(cue.get("after", 3.0)) * TICK_RATE): _try(index, state)

func _holds(what: String, state: Dictionary) -> bool:
	if what == "at_goal": return at_goal.is_valid() and bool(at_goal.call())
	if what.begins_with("pad:"): return bool(_pads.get(what.trim_prefix("pad:"), false))
	return "action:" + _offered == what if what.begins_with("action:") else bool(state.get(what, false))

func _happened(event: String) -> void:
	for index in _cues.size():
		if str(_cues[index].on) == event: _try(index)
	_seen[event] = true

func _try(index: int, state: Dictionary = {}) -> void:
	if _said.has(index): return
	var cue: Dictionary = _cues[index]
	if cue.has("stage") and str(cue.stage) != _stage: return
	if cue.has("turn") and int(cue.turn) != _turn: return
	if cue.has("before") and _seen.has(str(cue.before)): return
	if cue.has("while") and not _holds(str(cue["while"]), state): return
	_said[index] = true
	line_due.emit(cue)

## `line`'s words for a player called `name`, or for one with no name to use.
static func words(line: Dictionary, name: String) -> String:
	var text := str(line.get("text", ""))
	if not text.contains("{name}"): return text
	return text.replace("{name}", name) if not name.is_empty() else str(line.get("text_without_name", ""))
