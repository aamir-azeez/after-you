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
const ENDINGS := "res://content/endings/"
## A real level for the rule itself, and a model with a part to move and one to leave standing.
const KEY := "first-steps@2"
const MODEL := "res://tests/fixtures/models/kit_sample.glb"
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	await _rule()
	await _films()
	await _given()
	await _stand_ins()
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
	var first: Dictionary = chain.pairs[index].a
	var world: Node3D = Registry.world_script(key).new()
	root.add_child(world)
	world.process_mode = Node.PROCESS_MODE_DISABLED
	world.load_level(level)
	await world.show_stage(level.stages[index])
	# The characters its talk file adds (presentation/level_talk.gd stands them).
	var talk: Variant = JSON.parse_string(FileAccess.get_file_as_string(Registry.talk(key))) if not Registry.talk(key).is_empty() else null
	if talk is Dictionary and "talk_cast" in world: world.talk_cast = talk.get("cast", {})
	world.present_history(chain.checkpoints[index])
	var sim: RefCounted = Registry.simulation_script(key).new()
	_check(Registry.reset_simulation(sim, key, level, str(first.stage_id), chain.checkpoints[index], {}, str(first.role), first), "%s stage %d starts" % [key, index + 1])
	world.present(sim.snapshot(), true)
	return world

func _fold(world: Node3D) -> int:
	world.fold_over_frames = false
	return int(world._fold_static_scenery().get("folded", 0))

## The corners of all the triangles `node` draws.
func _drawn(node: Node3D) -> int:
	var count := 0
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false) + ([node] if node is MeshInstance3D else []):
		if mesh.mesh != null: count += mesh.mesh.get_faces().size()
	return count

## What is wrong with the "placed" props of `specs` once `world` has folded, one line each.
func _lost(world: Node3D, specs: Dictionary) -> Array[String]:
	var lost: Array[String] = []
	var drew := {}
	for id: String in specs:
		if str(specs[id].shape) != "placed": continue
		var node := EndingPlayer.standing(world, specs[id])
		drew[id] = _drawn(node) if node != null else 0
	var folded := _fold(world)
	_check(folded > 0 or not world._folds_static_scenery(), "The scenery folds")
	for id: String in drew:
		var node := EndingPlayer.standing(world, specs[id])
		if node == null or int(drew[id]) == 0: lost.append("%s is not there" % id)
		elif _drawn(node) != int(drew[id]): lost.append("%s is folded into the scenery" % id)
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
	var lost := ", ".join(_lost(world, specs))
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
			shown.append({"film": str(picture.look), "stage": stage_of(talk, story, level)})
	return shown.filter(func(each: Dictionary) -> bool: return not str(each.film).is_empty())

## The index of the stage a talk is told in.
static func stage_of(talk: String, story: Dictionary, level: Dictionary) -> int:
	var when: Dictionary = story.get("places", {}).get(talk, TalkScript.cue(talk))
	var ids: Array = level.stages.map(func(stage: Dictionary) -> String: return str(stage.id))
	var at := ids.find(str(when.get("stage", "")))
	return at if at >= 0 else 0 if str(when.on) == "open" else ids.size() - 1

## Whoever holds an item inside something (content/story/seats.gd "wraps") gives it away where nobody talks (a later play, a
## hard run, a friend's replay) as it is taken, has it back when that turn is tried again, and not once its talk was had.
func _given() -> void:
	for key: String in Dressing.STORIES if Index.story_on() else {}:
		var level := Registry.definition(key)
		var talkers: Dictionary = Dressing.STORIES[key].get("talkers", {})
		for id: String in talkers:
			for index in level.stages.size():
				var spots: Variant = talkers[id].get(str(level.stages[index].id))
				var holds: Array = spots.filter(func(spot: Dictionary) -> bool: return spot.has("wraps") and spot.has("items")) if spots is Array else []
				if holds.is_empty(): continue
				var item := str(holds[0].wraps.item)
				var part := str(holds[0].wraps.part)
				var world := await _world(key, index)
				var lies: Dictionary = world._seat_state.duplicate(true)
				var taken: Dictionary = lies.duplicate(true)
				taken.mechanisms.items[item].merge({"holder": "p0", "spot": ""}, true)
				var seen := func() -> Array: return [world.talkers[id].shows(part), world._item_pieces[item].root.visible]
				_check(seen.call() == [true, false], "%s: %s holds the %s, which nobody else sees" % [key, id, item])
				world.present(taken, false)
				_check(seen.call() == [false, true] and world.talkers[id].acting(), "%s: taken, it is out, and %s hands it over" % [key, id])
				world.present(lies, true)
				_check(seen.call() == [true, false] and not world.talkers[id].acting(), "%s: a turn tried again gives it back" % key)
				world.talks_ahead = [str(holds[0].get("unless", ""))]
				world.talks_ahead = []
				_check(seen.call() == [false, true], "%s: after its talk it lies there by itself" % key)
				world.free()

## A dressing prop that a scene plays with its own double of keeps all it draws under itself once the world has folded, so
## putting it away leaves nothing behind.
func _stand_ins() -> void:
	for key: String in Dressing.STORIES if Index.story_on() else {}:
		var level := Registry.definition(key)
		for index in level.stages.size():
			var world := await _world(key, index)
			var props: Array = world.terrain.find_children("Prop_*", "Node3D", true, false).filter(func(prop: Node) -> bool: return prop.get_meta("dressing_spec", {}).has("stands_for"))
			var drew: Array = props.map(_drawn)
			if not props.is_empty(): _fold(world)
			for at in props.size():
				_check(drew[at] > 0 and _drawn(props[at]) == drew[at], "%s stage %d: %s folds under itself (%d of %d)" % [key, index + 1, props[at].name, _drawn(props[at]), drew[at]])
			world.free()

func _places(film: String) -> Dictionary:
	var props: Dictionary = load(ENDINGS + film + ".gd").DATA.get("props", {})
	var placed := {}
	for id: String in props:
		if str(props[id].get("shape", "")) == "placed": placed[id] = props[id]
	return placed

func _films() -> void:
	var seen := {}
	for key: String in Registry.keys():
		for each: Dictionary in _shown(key, Registry.definition(key)):
			seen[each.film] = true
			var placed := _places(each.film)
			if placed.is_empty(): continue
			var world := await _world(key, each.stage)
			var lost := _lost(world, placed)
			_check(lost.is_empty(), "%s in %s stage %d: %s" % [each.film, key, int(each.stage) + 1, ", ".join(lost)])
			world.free()
	# The films only a story shows wait for it (tests/test_story_on.gd), its own endings too.
	var waiting: Array = Array(DirAccess.get_files_at("res://content/story/")).filter(func(file: String) -> bool: return file.ends_with(".gd")).map(func(file: String) -> String:
		return str(load("res://content/story/" + file).get_script_constant_map().get("DATA", {}).get("ending", "")))
	for file: String in DirAccess.get_files_at(ENDINGS):
		var film := file.trim_suffix(".gd")
		if not file.ends_with(".gd") or _places(film).is_empty(): continue
		if (load(ENDINGS + file).DATA.get("film", false) or film in waiting) and not Index.story_on(): continue
		_check(seen.has(film), "%s moves a level's props, so a level shows it" % film)
