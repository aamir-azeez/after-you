extends SceneTree
## Every film finds what it moves: each "placed" prop of an ending, an opening or a talk's film (services/ending_scene.gd)
## stands in its level, built as a player gets it and with its scenery folded (kit/static_batch.gd), with everything it draws
## still on it. A part made to move (kit/models.gd moving()) never folds; one made to stand (still()) does, and a film naming
## that fails here, as does one naming nothing there is.
const Registry = preload("res://services/chapter_registry.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Index = preload("res://content/chapters/index.gd")
const EndingPlayer = preload("res://presentation/ending_player.gd")
const Dressing = preload("res://content/dressing/catalog.gd")
const TalkScript = preload("res://services/talk_script.gd")
const ChapterChain = preload("res://tests/chapter_chain.gd")
const Models = preload("res://presentation/kit/models.gd")
const FilmHandle = preload("res://presentation/kit/film_handle.gd")
const ENDINGS := "res://content/endings/"
## A real level for the rule itself, and a model with a part to move and one to leave standing.
const KEY := "first-steps@2"
const MODEL := "res://tests/fixtures/models/kit_sample.glb"
var checks := 0
var failures := 0
## Each film some level shows.
var seen := {}

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	await _rule()
	await _stages()
	_shown_somewhere()
	print("FILM PROPS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check(value: bool, message: String) -> void:
	checks += 1
	if value: return
	failures += 1
	push_error(message)
	print("FAIL: " + message)

## `key`'s level at stage `index`, as its recorded chain stands there; not folded yet.
func _world(key: String, index: int) -> Node3D:
	var chain := ChapterChain.read(key)
	var level: Dictionary = chain.definition
	var world: Node3D = Registry.world_script(key).new()
	root.add_child(world)
	world.process_mode = Node.PROCESS_MODE_DISABLED
	world.load_level(level)
	await world.show_stage(level.stages[index])
	# The characters its talk file adds (presentation/level_talk.gd stands them).
	var talk: Variant = JSON.parse_string(FileAccess.get_file_as_string(Registry.talk(key))) if not Registry.talk(key).is_empty() else null
	if talk is Dictionary and "talk_cast" in world: world.talk_cast = talk.get("cast", {})
	world.present_history(chain.checkpoints[index])
	world.present(_started(key, index).snapshot(), true)
	return world

## The game of `key`'s stage `index` as its recorded chain begins it.
func _started(key: String, index: int) -> RefCounted:
	var chain := ChapterChain.read(key)
	var first: Dictionary = chain.pairs[index].a
	var sim: RefCounted = Registry.simulation_script(key).new()
	_check(Registry.reset_simulation(sim, key, chain.definition, str(first.stage_id), chain.checkpoints[index], {}, str(first.role), first), "%s stage %d starts" % [key, index + 1])
	return sim

func _fold(world: Node3D) -> int:
	world.fold_over_frames = false
	return int(world._fold_static_scenery().get("folded", 0))

## The corners of all the triangles `node` draws.
func _drawn(node: Node3D) -> int:
	var count := 0
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false) + ([node] if node is MeshInstance3D else []):
		if mesh.mesh != null: count += mesh.mesh.get_faces().size()
	return count

## Folds `world` once and says what is wrong with the "placed" props of each of `films` then, one line each.
func _lost(world: Node3D, films: Dictionary) -> Dictionary:
	var drew := {}
	for film: String in films:
		drew[film] = {}
		for id: String in films[film]:
			var node := EndingPlayer.standing(world, films[film][id])
			drew[film][id] = _drawn(node) if node != null else 0
	var folded := _fold(world)
	_check(folded > 0 or not world._folds_static_scenery(), "The scenery folds")
	var lost := {}
	for film: String in films:
		lost[film] = []
		for id: String in films[film]:
			var node := EndingPlayer.standing(world, films[film][id])
			if node == null or (int(drew[film][id]) == 0 and not node is FilmHandle): lost[film].append("%s is not there" % id)
			elif _drawn(node) != int(drew[film][id]): lost[film].append("%s is folded into the scenery" % id)
	return lost

func _rule() -> void:
	var world := await _world(KEY, 0)
	var part := "sample_rim"
	var colors := {}
	for slot: String in Models.slots(MODEL, part): colors[slot] = Color.WHEAT
	Models.moving(MODEL, part, colors, world.terrain).name = "FilmMoves"
	# Two, so there is a batch for them to go into.
	Models.still(MODEL, part, colors, world.terrain).name = "FilmStands"
	Models.still(MODEL, part, colors, world.terrain)
	var specs := {"moves": {"shape": "placed", "node": "FilmMoves"}, "stands": {"shape": "placed", "node": "FilmStands"}, "nothing": {"shape": "placed", "node": "FilmNothing"}}
	var lost := ", ".join(_lost(world, {"rule": specs}).rule)
	# Somebody who moves on to another spot takes their shadow along.
	world._seat("elder", {"at": [0, 0], "y": 0})
	var first: Node3D = world.talkers.elder
	var asked := ContactShadows._touches
	world._seat("elder", {"at": [100, 0], "y": 0})
	_check(ContactShadows._touches > asked and not first.visible and world.talkers.elder != first, "One who moves on is gone from the old spot at once, shadow and all")
	_check(lost == "stands is folded into the scenery, nothing is not there", "A part made to move outlives the fold; a standing one and a name of nothing are caught (%s)" % lost)
	world.free()

## [{film, stage}]: what `key` shows, each in the stage it plays in.
func _shown(key: String, level: Dictionary) -> Array:
	var last: int = level.stages.size() - 1
	var shown: Array = [{"film": str(Index.data(key).get("opening", "")), "stage": 0}, {"film": str(Index.data(key).get("ending", "")), "stage": last}]
	var story: Dictionary = Dressing.STORIES.get(key, {})
	for talk: String in story.get("pictures", {}):
		for picture: Dictionary in story.pictures[talk]:
			# One that is still to be made is passed over in the game too.
			if str(picture.get("kind", "")) != "film" or not ResourceLoader.exists(ENDINGS + str(picture.look) + ".gd"): continue
			shown.append({"film": str(picture.look), "stage": stage_of(talk, story, level), "talk": str(story.get("places", {}).get(talk, {}).get("talk", talk))})
	return shown.filter(func(each: Dictionary) -> bool: return not str(each.film).is_empty())

## The index of the stage a talk is told in.
static func stage_of(talk: String, story: Dictionary, level: Dictionary) -> int:
	var when: Dictionary = story.get("places", {}).get(talk, TalkScript.cue(talk))
	var ids: Array = level.stages.map(func(stage: Dictionary) -> String: return str(stage.id))
	var at := ids.find(str(when.get("stage", "")))
	return at if at >= 0 else 0 if str(when.on) == "open" else ids.size() - 1

## Every stage with something to look at, each built once.
func _stages() -> void:
	for key: String in Registry.keys():
		var level := Registry.definition(key)
		var shown := _shown(key, level)
		for each: Dictionary in shown: seen[each.film] = true
		for index in level.stages.size():
			var stage := str(level.stages[index].id)
			var films := {}
			for each: Dictionary in shown:
				var placed := _places(each.film)
				if int(each.stage) == index and not placed.is_empty(): films[each.film] = placed
			var holders := _holders(key, stage)
			var stood_for := Dressing.stage_props(Dressing.for_key(key), stage).filter(func(prop: Dictionary) -> bool: return prop.has("stands_for")).size()
			if films.is_empty() and holders.is_empty() and stood_for == 0:
				if Index.story_on() and Dressing.STORIES.has(key): _started(key, index)
				continue
			var world := await _world(key, index)
			var stand_ins: Array = world.terrain.find_children("Prop_*", "Node3D", true, false).filter(func(prop: Node) -> bool: return prop.get_meta("dressing_spec", {}).has("stands_for"))
			var drew: Array = stand_ins.map(_drawn)
			var lost := _lost(world, films)
			for film: String in lost: _check(lost[film].is_empty(), "%s in %s stage %d: %s" % [film, key, index + 1, ", ".join(lost[film])])
			# A prop that a scene plays with its own double of keeps all it draws under itself, so putting it away leaves nothing behind.
			_check(stand_ins.size() == stood_for, "%s stage %d: %d of %d props with a double" % [key, index + 1, stand_ins.size(), stood_for])
			for at in stand_ins.size():
				_check(drew[at] > 0 and _drawn(stand_ins[at]) == drew[at], "%s stage %d: %s folds under itself (%d of %d)" % [key, index + 1, stand_ins[at].name, _drawn(stand_ins[at]), drew[at]])
			for stand_in: Node3D in stand_ins:
				for each: Dictionary in shown.filter(func(film: Dictionary) -> bool: return int(film.stage) == index): _starts_there(world, stand_in, str(each.film))
			for id: String in holders: _given(world, key, id, holders[id])
			world.free()

## A film whose double is the same dressing prop (shape "kit") has it start right where the level's stands, so nothing jumps.
func _starts_there(world: Node3D, stand_in: Node3D, film: String) -> void:
	var scene: Dictionary = load(ENDINGS + film + ".gd").DATA if ResourceLoader.exists(ENDINGS + film + ".gd") else {}
	var spec: Dictionary = stand_in.get_meta("dressing_spec")
	var double: Dictionary = scene.get("props", {}).get(str(spec.stands_for), {})
	if str(double.get("spec", {}).get("kind", "")) != str(spec.kind): return
	var from: Variant = world.ending_anchor(str(scene.origin))
	var at: Vector3 = world.to_local(stand_in.global_position)
	var starts: Vector3 = (from if from is Vector3 else Vector3.INF) + Vector3(double.at[0], double.at[1], double.at[2])
	_check(at.distance_to(starts) < 0.02, "%s starts its %s where the level's stands (%s, %s)" % [film, spec.kind, starts, at])

## Who has an item shown inside something in this stage (content/story/seats.gd "wraps"): character -> its spot.
func _holders(key: String, stage: String) -> Dictionary:
	var holders := {}
	var talkers: Dictionary = Dressing.STORIES[key].get("talkers", {}) if Index.story_on() and Dressing.STORIES.has(key) else {}
	for id: String in talkers:
		var spots: Variant = talkers[id].get(stage)
		var holds: Array = spots.filter(func(spot: Dictionary) -> bool: return spot.has("wraps") and spot.has("items")) if spots is Array else []
		if not holds.is_empty(): holders[id] = holds[0]
	return holders

## The item inside something comes out where nobody talks (a later play, a hard run, a friend's replay) as it is taken, is back
## inside when that turn is tried again, and is not there once its talk was had.
func _given(world: Node3D, key: String, id: String, holds: Dictionary) -> void:
	var item := str(holds.wraps.item)
	var part := str(holds.wraps.part)
	var lies: Dictionary = world._seat_state.duplicate(true)
	var taken: Dictionary = lies.duplicate(true)
	taken.mechanisms.items[item].merge({"holder": "p0", "spot": ""}, true)
	var shows := func() -> Array: return [world.talkers[id].shows(part), world._item_pieces[item].root.visible]
	_check(shows.call() == [true, false], "%s: %s shows the %s, and the item is out of sight" % [key, id, item])
	world.present(taken, false)
	_check(shows.call() == [false, true] and world.talkers[id].acting(), "%s: taken, the item shows and %s acts" % [key, id])
	world.present(lies, true)
	_check(shows.call() == [true, false] and not world.talkers[id].acting(), "%s: a turn tried again puts it back" % key)
	world.talks_ahead = [str(holds.get("unless", ""))]
	world.talks_ahead = []
	_check(shows.call() == [false, true], "%s: after its talk only the item shows" % key)

func _places(film: String) -> Dictionary:
	var props: Dictionary = load(ENDINGS + film + ".gd").DATA.get("props", {})
	var placed := {}
	for id: String in props:
		if str(props[id].get("shape", "")) == "placed": placed[id] = props[id]
	return placed

func _shown_somewhere() -> void:
	# The films only a story shows wait for it (tests/test_story_on.gd), its own endings too.
	var waiting: Array = Array(DirAccess.get_files_at("res://content/story/")).filter(func(file: String) -> bool: return file.ends_with(".gd")).map(func(file: String) -> String:
		return str(load("res://content/story/" + file).get_script_constant_map().get("DATA", {}).get("ending", "")))
	for file: String in DirAccess.get_files_at(ENDINGS):
		var film := file.trim_suffix(".gd")
		if not file.ends_with(".gd") or _places(film).is_empty(): continue
		if not Index.story_on() and (load(ENDINGS + file).DATA.get("film", false) or film in waiting): continue
		_check(seen.has(film), "%s moves a level's props, so a level shows it" % film)
