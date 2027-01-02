extends "res://tests/test_film_props.gd"
## Nobody in a scene goes through anything, every pip and character that walks has a floor under it, and no view is there for a
## single frame: every ending, opening and film of a
## talk, played in its level from where the pips stand then (tests/film_clips.gd says how it looks, and where a scene names what
## is meant to touch). An ending is walked by either pip in either part.
##
## AY_FILM_KEYS=a,b limits the levels; AY_FILM_PART=1/2 plays every other one, 2/2 the rest. Once the story ships
## (content/chapters/index.gd STORY) this run and test_story_film_clipping.gd's two would play the very same scenes, so each
## takes a third of the levels (part()); before that the two play the story's and this one what plays without it.
const FilmClips = preload("res://tests/film_clips.gd")
const EndingScene = preload("res://services/ending_scene.gd")
const LevelTalk = preload("res://presentation/level_talk.gd")
const TalkStock = preload("res://presentation/talk/talk_stock.gd")
const StaticBatch = preload("res://presentation/kit/static_batch.gd")
## Scenes being mended on branches of their own: what is found in them is printed and fails nothing. Take one off as its mend lands.
const OPEN := ["rolling_film_0", "rolling_film_1", "rolling_film_2", "house_film_0", "conservatory_film_1", "conservatory_film_2"]
## The script's names for the two pips (services/talk_script.gd).
const SLOTS := {"orange": "p0", "blue": "p1"}

## The share of the levels played by `run`: 0 this script's own, 1 and 2 the two runs for the story.
static func part(run: int) -> String:
	if Index.STORY: return "%d/3" % (run + 1)
	return "" if run == 0 else "%d/2" % run

## The levels of a `share` ("1/3" the first, the fourth and so on), all of them for none.
static func share_of(share: String) -> Array:
	var keys: Array = Registry.keys()
	var bits := share.split("/", false)
	return range(int(bits[0]) - 1, keys.size(), int(bits[1])).map(func(index: int) -> String: return keys[index]) if bits.size() == 2 else keys

## How many scenes of each kind were played through.
var looked := {"opening": 0, "in a talk": 0, "ending": 0}

func _run() -> void:
	# The scenery folds into big batches; every mesh is looked at on its own.
	StaticBatch.enabled = false
	await _floor_rule()
	var only := OS.get_environment("AY_FILM_KEYS")
	# Between them the runs with the story on play every level once.
	var all: Array = []
	for run: int in ([0, 1, 2] if Index.STORY else [1, 2]): all.append_array(share_of(part(run)))
	var every: Array = Registry.keys().duplicate()
	all.sort()
	every.sort()
	_check(all == every, "The runs with the story on play each level once: %s" % [all])
	var share := OS.get_environment("AY_FILM_PART")
	var keys: Array = share_of(share if not share.is_empty() or not only.is_empty() else part(0))
	for key: String in keys:
		var began := Time.get_ticks_msec()
		if only.is_empty() or key in only.split(","): await _level(key)
		if seen.has(key): print("%s: %.1f s" % [key, (Time.get_ticks_msec() - began) / 1000.0])
	# A run that found nothing to play proves nothing. Only a few levels have an opening.
	var opens: bool = keys.any(func(key: String) -> bool: return not str(Index.data(key).get("opening", "")).is_empty())
	for kind: String in looked:
		if kind == "ending" or (only.is_empty() and Index.story_on() and (kind != "opening" or opens)): _check(looked[kind] > 0, "no scene of the kind '%s' was played" % kind)
	print("FILM CLIPPING: %d scenes (%s), %d checks, %d failures" % [looked.values().reduce(func(all: int, some: int) -> int: return all + some, 0), ", ".join(looked.keys().map(func(kind: String) -> String: return "%d %s" % [looked[kind], kind])), checks, failures])
	quit(1 if failures else 0)

## A walk off the edge is caught, one on a raft of the scene's own is not, and neither is a hop.
func _floor_rule() -> void:
	var world := await _world(KEY, 0)
	var clips := FilmClips.new(world)
	var at: Vector3 = world.actors.p0.position
	var walks := func(move: Dictionary, props: Dictionary) -> bool:
		var data := {"cast": {"holds": "", "fallback": "p0"}, "origin": "level", "props": props, "steps": [{"do": "move", "who": "carrier", "to": [at.x, at.y, at.z], "time": 0.0, "carried": true},
			{"do": "move", "who": "carrier", "to": [at.x, at.y, at.z + 40.0], "time": 2.0, "ease": "linear"}.merged(move, true), {"do": "wait", "time": 2.0}]}
		return clips.play(data, _started(KEY, 0).snapshot()).any(_floorless)
	var raft := {"raft": {"shape": "box", "size": [4.0, 0.2, 90.0], "at": [at.x, at.y - 0.1, at.z]}}
	_same([walks.call({}, {}), walks.call({}, raft), walks.call({"arc": 0.5}, {})], [true, false, false], "What a pip walks on")
	# Along the very edge of a floor half of its feet are over the drop, also in little hops; a step further in they are not.
	var deck := {"deck": {"shape": "box", "size": [6.0, 0.2, 2.0], "at": [at.x, at.y - 0.1, at.z + 40.0]}}
	var along := func(z: float, step := {}) -> bool:
		return clips.play({"cast": {"holds": "", "fallback": "p0"}, "origin": "level", "props": deck, "steps": [{"do": "move", "who": "carrier", "to": [at.x - 2.0, at.y, at.z + 40.0 + z], "time": 0.0, "carried": true},
			{"do": "walk", "who": "carrier", "to": [at.x + 2.0, at.y, at.z + 40.0 + z]}.merged(step), {"do": "wait", "time": 0.5}]}, _started(KEY, 0).snapshot()).any(_floorless)
	_same([along.call(0.96), along.call(0.96, {"hop": 0.1}), along.call(0.8), along.call(0.8, {"hop": 0.1})], [true, true, false, false], "Along the edge of a floor, and a step further in")
	world.free()

func _same(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s: %s, not %s" % [label, actual, expected])

func _level(key: String) -> void:
	var level := Registry.definition(key)
	var story: Dictionary = Dressing.STORIES.get(key, {})
	var ending := str(Index.data(key).get("ending", ""))
	var by_stage := {}
	for each: Dictionary in _shown(key, level):
		if not by_stage.has(each.stage): by_stage[each.stage] = []
		if not by_stage[each.stage].any(func(other: Dictionary) -> bool: return other.film == each.film): by_stage[each.stage].append(each)
	for index: int in by_stage:
		seen[key] = true
		var world := await _world(key, index)
		var clips := FilmClips.new(world)
		# As they are seen: what comes before the ending, the ending, and what comes after.
		by_stage[index].sort_custom(func(one: Dictionary, other: Dictionary) -> bool: return _order(one, ending) < _order(other, ending))
		var snapshot: Dictionary = _started(key, index).snapshot()
		var finished: Dictionary = ChapterChain.read(key).checkpoints[index + 1]
		for each: Dictionary in by_stage[index]:
			var talk := str(each.get("talk", ""))
			# A film before the last turn is over is one in the middle of play, or the opening.
			var over: bool = each.film == ending or talk in ["before_ending", "done"] or talk.begins_with("stage_done")
			if over: snapshot.mechanisms.merge(finished.mechanisms, true)
			# Whoever waits for a talk still to come stands where they do then.
			var ahead: Array = by_stage[index].slice(by_stage[index].find(each)).map(func(later: Dictionary) -> String: return str(later.get("talk", "")))
			if "talks_ahead" in world: world.talks_ahead = ahead
			world.present(snapshot, true)
			_stand(world, story.get("places", {}).get(talk, {}), finished.players if over else {})
			var found := clips.play(load(ENDINGS + str(each.film) + ".gd").DATA, snapshot, over and str(story.get("places", {}).get(talk, "")).is_empty())
			looked["ending" if each.film == ending else "in a talk" if not talk.is_empty() else "opening"] += 1
			var floorless: Array = found.filter(_floorless)
			found = found.filter(func(hit: Dictionary) -> bool: return not _floorless(hit))
			_check(floorless.is_empty(), "%s, %s: %s" % [key, each.film, "; ".join(floorless.map(FilmClips.told))])
			var told := "%s, %s: %s" % [key, each.film, "; ".join(found.map(FilmClips.told))]
			if each.film in OPEN and not found.is_empty(): print("OPEN: " + told)
			else: _check(found.is_empty(), told)
		for slot: String in (["p0", "p1"] if by_stage[index].any(func(each: Dictionary) -> bool: return each.film == ending) else []):
			world.present(snapshot, true)
			_stand(world, {}, finished.players)
			var data: Dictionary = load(ENDINGS + ending + ".gd").DATA
			var floorless := clips.play(data.merged({"cast": data.get("cast", {}).merged({"holds": "", "fallback": slot}, true)}, true), snapshot).filter(_floorless)
			_check(floorless.is_empty(), "%s, %s, %s first: %s" % [key, ending, slot, "; ".join(floorless.map(FilmClips.told))])
		world.free()

static func _floorless(hit: Dictionary) -> bool:
	return hit.what in [FilmClips.NO_FLOOR, FilmClips.FLASH]

static func _order(each: Dictionary, ending: String) -> int:
	return 0 if str(each.get("talk", "")).is_empty() and each.film != ending else 1 if each.get("talk") == "before_ending" else 2 if each.film == ending else 3 if each.get("talk") == "done" else 1

## Puts the pips where they are as the film comes: where the stage was `finished`, at the place of its talk, or where it begins.
## Two in one spot are parted, as the talk does it (presentation/level_talk.gd).
func _stand(world: Node3D, place: Dictionary, finished: Dictionary) -> void:
	var spots := {}
	for slot: String in world.actors:
		spots[slot] = world.actor_targets[slot]
		if finished.has(slot): spots[slot] = Vector3(finished[slot].x, finished[slot].get("height", 0), finished[slot].z) / 100.0
	if place.has("at"): spots.p0 = _met(world, world._floor_point(place.at, str(place.surface)) if place.has("surface") else _spot(place.at, spots.p0.y), float(place.get("near", 0)) / 100.0)
	for name: String in place.get("walk", {}): spots[SLOTS[name]] = _spot(place.walk[name], spots[SLOTS[name]].y)
	var floored := func(_slot: String, spot: Vector3) -> bool: return world.has_floor(spot)
	var stock := TalkStock.new()
	stock.look_about(world, "", world.actors.values() + world.talkers.values())
	spots.merge(LevelTalk.apart(world, stock, world.camera, {"p0": [spots.p0, 1.0], "p1": [spots.p1, 1.0]}, ["p1", "p0"], floored), true)
	for slot: String in world.actors:
		world.actor_targets[slot] = spots[slot]
		world.actors[slot].position = spots[slot]
		world.actors[slot].reset_motion()

## `spot`, or where a pip coming up to it is once its talk starts (`near` m off, from the left first), when somebody stands on it.
func _met(world: Node3D, spot: Vector3, near: float) -> Vector3:
	if not world.talkers.values().any(func(who: Node3D) -> bool: return who.is_visible_in_tree() and who.global_position.distance_to(spot) < 0.5): return spot
	for turn in range(8):
		var to := spot + Vector3(-near * 0.95, 0.0, 0.0).rotated(Vector3.UP, turn * PI / 4.0)
		if world.has_floor(to): return to
	return spot

static func _spot(at: Array, height: float) -> Vector3:
	return Vector3(float(at[0]) / 100.0, height, float(at[-1]) / 100.0)
