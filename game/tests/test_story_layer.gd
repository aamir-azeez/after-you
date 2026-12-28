extends SceneTree
## The story as a layer (content/story/layer.gd): off, every level is as if it had none; on, everything a level's story file
## names is really in the level, whoever stands there is in nobody's way, and no rule changes. It checks the state it is
## started in, and tests/test_story_on.gd starts it again with the story on.
const Index = preload("res://content/chapters/index.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Dressing = preload("res://content/dressing/catalog.gd")
const Layer = preload("res://content/story/layer.gd")
const EndingScene = preload("res://services/ending_scene.gd")
const TalkScript = preload("res://services/talk_script.gd")
const TalkCues = preload("res://services/talk_cues.gd")
const StoryRun = preload("res://tests/story_run.gd")
const Props = preload("res://presentation/kit/props.gd")
const Seats = preload("res://content/story/seats.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")
## The levels with a story, each in every version.
const LEVELS := ["pip-school", "first-steps", "relay-isles", "high-and-low", "the-falls", "rolling-home", "a-house-for-two", "conservatory", "the-wishing-well", "fog-marsh", "long-way-home", "sleeping-lighthouse", "turn-of-the-tide"]
## How far a character on a floor keeps from everything a pip comes there for (cm).
const CLEAR := 60
## Half of what a pip or a character takes up (cm).
const HALF := 30
var checks := 0
var failures := 0

func _initialize() -> void:
	_layer()
	_seats()
	_pictures()
	_marks()
	_cues()
	_check(not Index.STORY, "The game ships with the story off")
	var told: Array = []
	for key: String in Registry.keys():
		var file := _file(key)
		if file.is_empty(): continue
		told.append(key.get_slice("@", 0))
		_switched(key, file)
		_story(key, Registry.definition(key), load(file).DATA)
		_words(key, Registry.definition(key))
	_check(LEVELS.all(func(level: String) -> bool: return level in told), "Every level with a story names it: %s" % [told])
	for line: String in StoryRun.rules(): print(line)
	print("STORY LAYER: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## The story file a chapter's descriptors name, whether the story is on or not.
static func _file(key: String) -> String:
	var written := {}
	for script: Script in Index.CHAPTERS: written[script.DATA.key] = script.DATA
	while written.has(key):
		if written[key].has("story"): return written[key].story
		key = str(written[key].get("version_of", ""))
	return ""

func _check(okay: bool, label: String) -> void:
	checks += 1
	if okay: return
	failures += 1
	push_error(label)
	print("FAIL: " + label)

func _same(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s: %s, not %s" % [label, actual, expected])

func _layer() -> void:
	var dressing := {"look": "dusk", "talkers": {"gull": {"*": {"at": [0, 0]}}}, "props": {"*": [{"kind": "a"}], "one": [{"kind": "b"}]}}
	dressing.make_read_only()
	_check(is_same(Layer.laid(dressing, {}), dressing), "No story leaves the dressing itself")
	var laid := Layer.laid(dressing, {"talkers": {"elder": {"one": {"at": [1, 2]}}}, "props": {"one": [{"kind": "c"}], "two": [{"kind": "d"}]}})
	_same(laid, {"look": "dusk", "talkers": {"gull": {"*": {"at": [0, 0]}}, "elder": {"one": {"at": [1, 2]}}},
		"props": {"*": [{"kind": "a"}], "one": [{"kind": "b"}, {"kind": "c"}], "two": [{"kind": "d"}]}}, "A story adds to the dressing")
	_same(dressing.props.one.size(), 1, "and leaves it alone")
	_same(Layer.laid(dressing, {"looks": {"look": "x", "carried_item": "seed"}}), dressing.merged({"look": "x", "carried_item": "seed"}, true), "A story's own looks go over the dressing's")
	_check(is_same(Layer.laid(dressing, {"places": {"here": {"on": "drop"}}, "pictures": {}}), dressing), "One with words alone changes nothing that stands there")
	var desks := Layer.laid({"props": {"*": [{"kind": "a", "anchor": "desk"}, {"kind": "b", "anchor": "door"}], "one": [{"kind": "c", "anchor": "desk"}]}}, {"props": {"one": [{"kind": "d", "anchor": "desk"}]}})
	_same(desks.props, {"*": [{"kind": "b", "anchor": "door"}], "one": [{"kind": "d", "anchor": "desk"}]}, "One at an anchor takes the place of the dressing's there")

## Where someone who moves on stands.
func _seats() -> void:
	var spots := [{"at": [1, 0], "items": {"book": "desk"}}, {"at": [2, 0], "turn": 1}, {"at": [2, 0], "from_turn": 3, "parts": {"sock": true}}, {"at": [3, 0]}]
	var at := func(turn: int, lies: String) -> Array: return Seats.pick(spots, {"turn_number": turn, "mechanisms": {"items": {"book": {"spot": lies}}}}).at
	_same([at.call(1, ""), at.call(2, ""), at.call(3, ""), at.call(2, "desk")], [[2, 0], [3, 0], [2, 0], [1, 0]], "The first spot that fits is the one")
	_same(Seats.pick([{"at": [1, 0], "turn": 2}], {}), {}, "Nowhere when none fits")
	_same(Seats.pick(Seats.here({"*": {"at": [5, 0]}}, "one"), {}), {"at": [5, 0]}, "One spot is that spot")
	var waits := [{"at": [1, 0], "until": "open"}, {"at": [2, 0]}]
	_same([Seats.pick(waits, {}, ["done", "open"]).at, Seats.pick(waits, {}, ["done"]).at, Seats.pick(waits, {}).at], [[1, 0], [2, 0], [2, 0]], "One who waits for a talk stands there until it was had")
	_check(Seats.same_place(spots[1], spots[2]) and not Seats.same_place(spots[1], spots[3]), "Two spots at one place differ in parts alone")

func _pictures() -> void:
	var talk := {"scenes": [{"trigger": "open", "lines": [{"choice": "orange", "options": [{"text": "a", "leads_to": [{"picture": "x"}]}]}, {"picture": "y"}, {"speaker": "elder", "text": ["z"]}]}, {"trigger": "done", "lines": [{"picture": "w"}]}]}
	var told := Layer.told(talk, {"pictures": {"open": [{}, {"kind": "film", "look": "run"}, {"kind": "window", "look": "lid", "variant": 1}]}})
	var lines := TalkScript.lines(told)
	_same(lines[0].replies[0].then[1].picture, {"kind": "", "look": ""}, "The first picture in reading order is the answer's, which nothing draws")
	_same(lines[1].picture, {"kind": "film", "look": "run"}, "then the talk's own")
	_same(lines[3].picture, {"kind": "window", "look": "lid", "variant": 1}, "and one more than the script has comes last")
	_same(lines[4].picture, {"kind": "", "look": ""}, "Another talk's stay as they are")
	_check(not talk.scenes[0].lines[1].has("kind") and talk.scenes[0].lines.size() == 3, "The words themselves are not changed")
	var again := {"kind": "window", "look": "lid", "at": 2}
	lines = TalkScript.lines(Layer.told(talk, {"pictures": {"open": [again, {}, {"kind": "film", "look": "run"}]}}))
	_same([lines[1].picture.look, lines[2].get("window"), lines[2].id.get_slice(".", 0)], ["run", again, "open"], "A picture said to be up at a line is no picture of the script's")

## A story that goes by marks finds its lines wherever the words have moved to.
func _marks() -> void:
	var said := func(mark: String) -> Dictionary: return {"speaker": "elder", "text": ["z"], "mark": mark} if not mark.is_empty() else {"speaker": "elder", "text": ["z"]}
	var story := {"pictures": {"open": [{"kind": "film", "look": "run", "mark": "a"}, {"kind": "film", "look": "again", "mark": "b"}, {"kind": "window", "look": "lid", "at": "c"}, {"kind": "film", "look": "moved", "at": "d"}, {"kind": "film", "look": "gone", "mark": "nobody"}]},
		"airs": {"open": [{"tint": "000000"}, {"from": "c", "quiet": true}, {"from": "nobody"}]}, "places": {"open": {"hook": "ask", "hook_at": "c", "hook_to": "e"}}}
	var picture := func(mark: String) -> Dictionary: return {"picture": "x", "mark": mark}
	for extra in 3:
		var more: Array = range(extra).map(func(_line: int) -> Dictionary: return said.call(""))
		var talk := {"scenes": [{"trigger": "open", "lines": more + [{"choice": "orange", "options": [{"text": "a", "leads_to": [picture.call("b"), said.call("d")]}]}, {"picture": "nothing draws it"}, picture.call("a"), said.call("c"), said.call("e")]}]}
		var told := Layer.told(talk, story)
		var lines: Array = told.scenes[0].lines
		var answer: Array = lines[extra].options[0].leads_to
		_same([answer[0].look, answer[1].look, answer.size(), lines[extra + 1].has("look"), lines[extra + 2].look, lines[extra + 3].window.look, lines.size()], ["again", "moved", 3, false, "run", "lid", extra + 5], "Each is where its mark is, %d lines further on" % extra)
		_same(told.airs.open.map(func(air: Dictionary) -> int: return int(air.get("from", 0))), [0, extra + 3], "and so is what is in the air")
		var cued := TalkScript.lines(told)
		_same(cued.filter(func(line: Dictionary) -> bool: return line.has("hook")).map(func(line: Dictionary) -> String: return str(line.get("mark", ""))), ["c"], "and what the game is asked for")
		_same(cued.back().get("page_of"), cued[-2].id, "with the lines that go with it")
	_same(Layer.told({"scenes": [{"trigger": "open", "lines": [{"picture": "x", "mark": "a"}, picture.call("b")]}]}, {"pictures": {"open": [{"kind": "film", "look": "one"}, {"kind": "film", "look": "two"}]}}).scenes[0].lines.map(func(line: Dictionary) -> String: return line.look), ["one", "two"], "A story that goes by their order doesn't mind the marks")

func _state(x: int, more: Dictionary = {}) -> Dictionary:
	return {"stage_id": "one", "turn_number": 1, "active_slot": "p0", "players": {"p0": {"x": x, "z": 0, "surface_id": "a"}, "p1": {"x": 500, "z": 0, "surface_id": "a"}}, "events": []}.merged(more, true)

## The cues a story's places use, each due exactly when it should be.
func _cues() -> void:
	var up: Array = []
	var cues := TalkCues.new()
	cues.line_due.connect(func(line: Dictionary) -> void: up.append(line.id))
	var play := func(cue: Dictionary, states: Array) -> int:
		up.clear()
		cues.setup([cue.merged({"id": "x", "text": "x"})])
		cues.turn_began(states[0])
		for state: Dictionary in states: cues.step(state)
		return up.size()
	var two := {"on": "spot", "at": [[0, 0], [300, 0]], "near": 50}
	_same([play.call(two, [_state(150)]), play.call(two, [_state(10)]), play.call(two, [_state(290)])], [0, 1, 1], "A cue may have two places")
	var both := {"on": "spot", "at": [400, 0], "near": 120, "both": true}
	_same([play.call(both, [_state(100)]), play.call(both, [_state(390)]), play.call(both, [_state(390, {"players": {"p0": {"x": 390, "z": 0}, "p1": {"x": 900, "z": 0}}})])], [0, 1, 0], "One for both pips waits for the friend's")
	var still := {"on": "still", "at": [0, 0], "near": 50, "after": 0.1}
	_same([play.call(still, range(6).map(func(_i: int) -> Dictionary: return _state(200))), play.call(still, range(6).map(func(_i: int) -> Dictionary: return _state(20)))], [0, 1], "Standing still counts only at its place")
	var later := {"on": "turn", "from_turn": 3}
	_same([play.call(later, [_state(0)]), play.call(later, [_state(0, {"turn_number": 3})])], [0, 1], "A later turn's cue waits for it")
	_same(play.call({"on": "selector:*"}, [_state(0), _state(0, {"events": ["selector:mirror"]}), _state(0, {"events": ["selector:other"]})]), 1, "Any event of a kind, once")
	var ball := func(x: int) -> Dictionary: return _state(0, {"props": {"ball": {"x": x, "z": 0}}})
	_same([play.call({"on": "ball:rolled"}, [ball.call(5), ball.call(5)]), play.call({"on": "ball:rolled"}, [ball.call(5), ball.call(6), ball.call(7)])], [0, 1], "A ball that moves has rolled")
	var rode := {"on": "rode:wheel", "surface": ["low", "high"]}
	var on := func(floor: String) -> Dictionary: return _state(0, {"events": ["rode:wheel"], "players": {"p0": {"x": 0, "z": 0, "surface_id": floor}, "p1": {"x": 0, "z": 0, "surface_id": "high"}}})
	_same([play.call(rode, [on.call("a")]), play.call(rode, [on.call("a"), on.call("high")]), play.call(rode, [on.call("low")])], [0, 1, 1], "What a ride sets off waits for the live pip to ride")

## The one switch turns all of a level's story on or off.
func _switched(key: String, file: String) -> void:
	var data := Index.data(key)
	var story: Dictionary = load(file).DATA
	if Index.story_on():
		_same([data.story, Dressing.STORIES.get(key)], [file, story], "%s has its story" % key)
		for scene: String in ["opening", "ending"]:
			if story.has(scene): _same(data[scene], story[scene], "%s plays its story's %s" % [key, scene])
		return
	_same([data.story, Dressing.STORIES.has(key), Registry.talk(key)], ["", false, ""], "%s shows nothing of its story" % key)
	_check(is_same(Dressing.raw(key), Dressing.FILES[key].DATA), "%s is dressed as its dressing says" % key)
	for scene: String in ["opening", "ending"]: _check(not story.has(scene) or data[scene] != story[scene], "%s keeps its own %s" % [key, scene])

func _story(key: String, level: Dictionary, story: Dictionary) -> void:
	for field: String in story: _check(field in Layer.FIELDS, "%s's story has an unknown field %s" % [key, field])
	var stages: Array = level.stages.map(func(stage: Dictionary) -> String: return stage.id)
	for field: String in ["talkers", "props"]:
		var by_stage: Array = [story.get("props", {})] if field == "props" else story.get("talkers", {}).values()
		for entry: Dictionary in by_stage:
			for stage: String in entry: _check(stage == "*" or stage in stages, "%s's %s name a stage it has not: %s" % [key, field, stage])
	if Index.story_on(): _same(_left_out(key, story, stages), [], "%s shows every prop of its story: one that rests on nothing, or in another, is left out" % key)
	for id: String in story.get("talkers", {}):
		for stage: Dictionary in level.stages:
			var here: Variant = Seats.here(story.talkers[id], stage.id)
			for spot: Dictionary in (here if here is Array else [here]):
				if not spot.is_empty(): _same(in_the_way(level, stage, spot), "", "%s, %s: %s stands clear" % [key, stage.id, id])
	for trigger: String in story.get("places", {}):
		var cue: Dictionary = TalkScript.cue(trigger).merged(story.places[trigger], true)
		_due(key, level, trigger, cue)
		_same(too_near(level, cue), "", "%s: %s comes before its item is taken" % [key, trigger])
	for scene: String in ["opening", "ending"]:
		if story.has(scene): _same(EndingScene.check(load("res://content/endings/%s.gd" % story[scene]).DATA), "", "%s's %s plays" % [key, scene])
	for trigger: String in story.get("pictures", {}):
		_due(key, level, trigger, TalkScript.cue(trigger).merged(story.get("places", {}).get(trigger, {}), true))
		for look: Dictionary in story.pictures[trigger]: _check(look.is_empty() or look.keys() == ["at"] or str(look.get("kind", "")) == "sound" or (str(look.get("kind", "")) in ["film", "window"] and not str(look.get("look", "")).is_empty()), "%s, %s: a picture is a film or a window" % [key, trigger])

## The props of the story that placing left out of the level (content/dressing/placement.gd settle()), as "stage: kind at".
static func _left_out(key: String, story: Dictionary, stages: Array) -> Array:
	var found: Array = []
	for stage: String in story.get("props", {}):
		for shown: String in (stages if stage == "*" else [stage]):
			var there: Array = Dressing.stage_props(Dressing.for_key(key), shown)
			for prop: Dictionary in Props.expand(story.props[stage]):
				if prop.get("kind", "bank") != "bank" and not there.any(func(other: Dictionary) -> bool: return _same_prop(prop, other)): found.append("%s: %s at %s" % [shown, prop.kind, prop.get("at", prop.get("from", prop.get("points")))])
	return found

## `other` is `prop`, moved at most as far as placing moves one.
static func _same_prop(prop: Dictionary, other: Dictionary) -> bool:
	if other.kind != prop.kind: return false
	for field: String in ["at", "from"]:
		if prop.has(field): return other.has(field) and Vector2(prop[field][0], prop[field][1]).distance_to(Vector2(other[field][0], other[field][1])) <= 150.0
	return other.get("points") == prop.get("points")

## Whether what sets `trigger` off can happen in the level.
func _due(key: String, level: Dictionary, trigger: String, cue: Dictionary) -> void:
	var label := "%s, %s: nothing in the level is %s" % [key, trigger, cue]
	var stages: Array = level.stages.filter(func(stage: Dictionary) -> bool: return str(cue.get("stage", stage.id)) == stage.id)
	_check(not stages.is_empty(), label)
	var on := str(cue.on)
	var id := on.get_slice(":", 1)
	var has := func(lists: Array) -> bool:
		return ([level] + stages).any(func(part: Dictionary) -> bool: return lists.any(func(list: String) -> bool: return part.get(list, []).any(func(piece: Dictionary) -> bool: return id == "*" or str(piece.id) == id)))
	var floors := ["islands", "bridges", "stairs"]
	for floor: Variant in (cue.surface if cue.get("surface") is Array else [cue.surface] if cue.has("surface") else []):
		_check(([level] + stages).any(func(part: Dictionary) -> bool: return floors.any(func(list: String) -> bool: return part.get(list, []).any(func(piece: Dictionary) -> bool: return piece.id == floor))), label)
	match on.get_slice(":", 0):
		"open", "stage_open", "stage_done", "before_ending", "done", "turn": pass
		"spot", "still": _check(cue.has("at") or on == "still", label)
		"drop": _check(has.call(["drops"]) or not level.get("drops", []).is_empty(), label)
		"floor": _check(has.call(floors), label)
		"bridge_opened": _check(has.call(["bridges"]), label)
		"action": _check(id in ["take", "throw"], label)
		"dropped": _check(id in ["p0", "p1"], label)
		"scene": _check(load("res://content/endings/%s.gd" % Index.data(key).ending).DATA.steps.any(func(step: Dictionary) -> bool: return step.do == "say" and step.id == id), label)
		"pad": _check(has.call(["pressure_pads", "ball_pads"]), label)
		"selector": _check(has.call(["controls"]), label)
		"rode": _check(has.call(["platforms"]), label)
		"rests": _check(has.call(["item_spots"]), label)
		"item_taken", "item_landed": _check(has.call(["items"]), label)
		"ball": _check(not level.get("props", []).is_empty(), label)
		_: _check(false, label)

## The level's words, when this copy of the game has them: every talk has something to set it off, unless a page or an ending
## asks for it by its id ("asked"), and every place and picture has its talk.
func _words(key: String, level: Dictionary) -> void:
	var file := Registry.talk(key)
	if file.is_empty(): return
	var story: Dictionary = Dressing.STORIES[key]
	var talk := Layer.told(TalkScript.read(file), story)
	var ids: Array = talk.scenes.map(func(scene: Dictionary) -> String: return scene.trigger)
	for scene: Dictionary in talk.scenes:
		if not scene.get("asked", false): _due(key, level, scene.trigger, TalkScript.cue(scene.trigger).merged(talk.cues.get(scene.trigger, {}), true))
	for trigger: String in talk.cues.keys() + story.get("pictures", {}).keys() + story.get("airs", {}).keys(): _check(trigger in ids, "%s has something for a talk there is not: %s" % [key, trigger])
	for scene: Dictionary in talk.scenes:
		for look: Dictionary in story.get("pictures", {}).get(scene.trigger, []):
			if look.get("at") is int: _check(int(look.at) < scene.lines.size() and scene.lines[look.at].has("speaker"), "%s: a picture is up over a line somebody says: %s %d" % [key, scene.trigger, look.at])
		for air: Dictionary in story.get("airs", {}).get(scene.trigger, []):
			for lit: Variant in air.get("lit", []):
				_check(lit is Dictionary and lit.has("at") or lit is String and (lit in ["pips", "goal"] or lit in talk.get("spots", {}) or lit in story.get("talkers", {})), "%s: what stays bright is somewhere: %s" % [key, lit])

## What a character at `spot` is in the way of, "": nothing. Off the floors is best; on one it keeps clear of all a pip comes for.
static func in_the_way(level: Dictionary, stage: Dictionary, spot: Dictionary) -> String:
	var at := Vector2(spot.at[0], spot.at[1])
	var part := func(list: String) -> Array: return stage.get(list, []) + level.get(list, [])
	for route: Dictionary in part.call("bridges") + part.call("stairs"):
		if _reaches(route.rect_cm, at, HALF): return str(route.id)
	if not part.call("islands").any(func(floor: Dictionary) -> bool: return _reaches(floor.rect_cm, at, HALF)): return ""
	var starts: Dictionary = stage.get("starts", level.get("starts", {}))
	for slot: String in starts:
		if at.distance_to(_at(starts[slot])) < CLEAR: return "%s's start" % slot
	for list: String in ["pressure_pads", "ball_pads", "controls", "item_spots", "goals", "props"]:
		for piece: Dictionary in part.call(list):
			if _near(piece, at): return str(piece.get("id", list))
	return "the goal" if stage.get("goal") is Dictionary and _near(stage.goal, at) else ""

static func _near(piece: Dictionary, at: Vector2) -> bool:
	if piece.has("rect_cm"): return _reaches(piece.rect_cm, at, CLEAR)
	return piece.has("position_cm") and at.distance_to(_at(piece)) < CLEAR

static func _at(piece: Dictionary) -> Vector2:
	return Vector2(piece.position_cm[0], piece.position_cm[-1])

static func _reaches(rect: Array, at: Vector2, margin: float) -> bool:
	return Rect2(rect[0], rect[1], rect[2] - rect[0], rect[3] - rect[1]).grow(margin).has_point(at)

## A talk at a spot that comes "before" an item is taken starts where no pip can take it yet: how far short it falls, or "".
static func too_near(level: Dictionary, cue: Dictionary) -> String:
	if str(cue.on) != "spot" or not str(cue.get("before", "")).begins_with("item_taken:"): return ""
	var item := str(cue.before).get_slice(":", 1)
	for stage: Dictionary in level.stages:
		if str(cue.get("stage", stage.id)) != stage.id: continue
		var start := str(stage.get("item_starts", {}).get(item, ""))
		for spot: Dictionary in level.get("item_spots", []) + stage.get("item_spots", []):
			if spot.id != start: continue
			var needs := Vector2(cue.at[0], cue.at[1]).distance_to(_at(spot)) + CarriedItems.PICK_REACH_CM
			return "" if float(cue.near) >= needs else "%s can be taken %d cm away" % [item, ceili(needs)]
	return "%s has no place there" % item
