extends SceneTree
## The film parts of an ending (services/ending_scene.gd "actor", "hurrah", "talk" and "film"), in First Steps' world with a
## stand-in character (code-built, stand_in.json beside it) standing in it: each step at its start, its middle, its end and skipped; what it refuses; a thing handed from a
## character to a pip; the hurrah the same on a scene's clock and in play, clear over every hat; a talk the scene
## waits for, with a stand-in for the talk player; a film played
## over a talk or as a level opens, that leaves all as it was; and the goal's sign put away until the last of them is over.
const Badges = preload("res://presentation/kit/badges.gd")
const TalkCamera = preload("res://presentation/talk/talk_camera.gd")
const EndingScene = preload("res://services/ending_scene.gd")
const ViewFit = preload("res://presentation/kit/view_fit.gd")
const EndingPlayer = preload("res://presentation/ending_player.gd")
const EndingFlow = preload("res://presentation/ending_flow.gd")
const EndingSeen = preload("res://services/ending_seen.gd")
const AbilityTurn = preload("res://presentation/ability_turn.gd")
const FishingCast = preload("res://presentation/kit/fishing_cast.gd")
const Abilities = preload("res://core/physical/abilities.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const Spirit = preload("res://presentation/spirit_visual.gd")
const Outfit = preload("res://services/outfit.gd")
const Cosmetics = preload("res://services/cosmetic_catalog.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const Talker = preload("res://presentation/kit/talker.gd")
const Props = preload("res://presentation/kit/props.gd")
const StoryStream = preload("res://presentation/kit/story_stream.gd")
const ClipFaults = preload("res://tests/clip_faults.gd")
const TalkCurtain = preload("res://presentation/talk/talk_curtain.gd")
const KEY := "first-steps@2"
## The stand-in, as a character's id (kit/talker.gd path()).
const STAND_IN := "../../tests/fixtures/stand_in"
const FRAME := 1.0 / 30.0
## A real character with a walk that has its own speed.
const VISITOR := "crab"
const CAST := {"holds": "", "fallback": "p0"}
const PROPS := {
	"keeper": {"shape": "placed", "talker": STAND_IN},
	"guest": {"shape": "actor", "character": STAND_IN, "at": [2, 0, 0], "rot": [0, 90, 0], "shown": false},
	"book": {"shape": "item", "style": "pipsport", "at": [0, 0.4, 1]},
}
const HURRAH := {"cast": CAST, "bars": false, "props": PROPS, "steps": [{"do": "hurrah", "who": "carrier", "item": "book", "for": 1.6}, {"do": "wait", "time": 2.0}]}

var checks := 0
var failures := 0
var directory := ""

class Run extends RefCounted:
	var on := {}
	func line() -> Dictionary: return on

## The talk player as the scene sees it: a talk starts by its id and `then` comes once, when it ends or is skipped.
class Talk extends RefCounted:
	signal picture_due(look: Variant, done: Callable, taken: Array)
	var asked: Array = []
	var then := Callable()
	var view: Object = null
	var shot: Object = null
	var screened := false
	var settled := 0
	var run := Run.new()
	func settle() -> void: settled += 1
	func talking() -> bool: return then.is_valid()
	func scene_line(_id: String) -> void: pass
	func tell(id: String, go_on: Callable) -> void:
		asked.append(id)
		then = go_on
	func closing(go_on: Callable) -> void: tell("closing", go_on)
	var unheard: Array = []
	func due(id: String) -> bool: return id in unheard
	func over() -> void:
		var go_on := then
		then = Callable()
		go_on.call()

class Draft extends RefCounted:
	var held := {}
	func draft() -> Dictionary: return held

class Host extends Node:
	var chapter := {}
	var chapter_key := KEY
	var world: Node3D
	var sim: RefCounted
	var overlay := Control.new()
	var hud := Control.new()
	var soundscape: Node = null
	var settings := {"reduced_motion": false}
	var controls: Node = null
	var mode := "ready"
	var online_session: RefCounted = null
	var role := "a"
	var checkpoint := {"stage_index": 0}
	var journey := Draft.new()
	var level_talk := Talk.new()
	var again := Callable()
	func _hard_on() -> bool: return false
	func show_ending_fall(_slot: String, retry: Callable) -> void: again = retry

## A film of its own, not one of the game's files.
class Flow extends EndingFlow:
	var films := {}
	func _read(name: String) -> Dictionary: return films.get(name, {})

## A talk's own camera, as presentation/talk/talk_camera.gd has it.
class Lens extends Camera3D:
	var now := {"tall": 1.0, "aim": Vector3.ZERO}
	var went: Array = []
	func of_ortho(own: Camera3D) -> Dictionary: return {"tall": own.size}
	func cut(state: Dictionary) -> void: now = state
	func go(state: Dictionary, _seconds: float) -> void: went.append(state)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	directory = "user://film-parts-%s" % Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_recursive_absolute(directory)
	var body := _stand_in()
	_refusals()
	_paths()
	_hands()
	_in_front()
	_hops()
	var setup := _world()
	_actors(setup)
	_carried(setup)
	_held(setup)
	_hurrah(setup)
	_in_play()
	_lick(setup)
	_close_shot(setup)
	_every_look()
	_clear_of_head()
	_talks(setup)
	_kit(setup)
	_stays_there(setup)
	_left_behind(setup)
	_sits_on(setup)
	_drawn_by_the_scene(setup)
	_stream()
	await _flows(setup)
	await _films(setup)
	_signs(setup)
	for filename: String in DirAccess.get_files_at(directory): DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	print("FILM PARTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition: return
	failures += 1
	printerr("FAIL: %s" % message)

func _data(steps: Array, more: Dictionary = {}) -> Dictionary:
	return {"cast": CAST, "bars": false, "props": PROPS, "steps": steps}.merged(more, true)

func _at() -> Dictionary:
	return {"carrier": Vector3(1, 0, 0), "other": Vector3(-1, 0, 0), "origin": Vector3(10, 0, 0), "camera": Vector3.ZERO, "camera_size": 12.0,
		"stands": {"keeper": {"at": Vector3(12, 0.5, 3), "yaw": PI / 2.0}}}

func _refusals() -> void:
	for steps: Array in [
		[{"do": "actor", "id": "book", "to": [0, 0, 0]}], [{"do": "actor", "id": "nobody"}], [{"do": "actor", "id": "keeper", "gait": "swim"}],
		[{"do": "actor", "id": "keeper", "steps": "jelly"}], [{"do": "actor", "id": "keeper", "path": [[0, 0]]}], [{"do": "actor", "id": "keeper", "speed": 0}], [{"do": "actor", "id": "keeper", "toward": "door"}],
		[{"do": "hurrah"}], [{"do": "lick"}], [{"do": "lick", "who": "both"}], [{"do": "hurrah", "who": "keeper"}], [{"do": "hurrah", "who": "both", "item": "book"}], [{"do": "hurrah", "who": "other", "item": "hat"}],
		[{"do": "talk"}], [{"do": "talk_on"}], [{"do": "talk_on"}, {"do": "talk", "id": "desk"}], [{"do": "prop", "id": "book", "follow": "nobody"}],
	]: _check(not EndingScene.check(_data(steps + [{"do": "wait", "time": 1.0}])).is_empty(), "Refused: %s" % str(steps[0]))
	_check(not EndingScene.check(_data([{"do": "wait", "time": 1.0}], {"props": {"a": {"shape": "actor", "character": "nobody"}}})).is_empty(), "A character needs its model")
	for spec: Variant in [null, {}, {"kind": "rock", "at": [0, 0]}]:
		_check(not EndingScene.check(_data([{"do": "wait", "time": 1.0}], {"props": {"a": {"shape": "kit", "spec": spec}}})).is_empty(), "No row of a dressing: %s" % [spec])
	var walk := {"do": "walk", "who": "carrier", "to": [3, 0, 0]}
	_check(EndingScene.check(_data([walk, {"do": "walk", "who": "carrier", "to": "home"}], {"film": true})).is_empty(), "A film with both pips home again is fine")
	_check(not EndingScene.check(_data([walk], {"film": true})).is_empty(), "A film may not leave a pip somewhere else")
	_check(not EndingScene.check(_data([{"do": "tint", "color": "000000", "alpha": 1.0, "time": 0.5}], {"film": true})).is_empty(), "A film may not leave the screen dark")

## The timeline alone: a character goes along its path in the scene's metres, at its gait's pace, facing where it goes.
func _paths() -> void:
	var run := {"do": "actor", "id": "keeper", "path": [[2, 0.5, 5], [4, 0.5, 5]], "gait": "run", "clip": "wave", "for": 1.0, "toward": [4, 0.5, 9]}
	var film := EndingScene.compile(_data([run, {"do": "mark", "id": "there"}]), _at())
	var pace: float = EndingScene.GAITS.run.speed
	_check(is_equal_approx(film.marks.there, 4.0 / pace), "It takes as long as the way takes")
	_check(EndingScene.stands_at(film, "keeper", 0.0).is_equal_approx(Vector3(12, 0.5, 3)), "It sets off from where it stands")
	_check(EndingScene.stands_at(film, "keeper", 1.0 / pace).is_equal_approx(Vector3(12, 0.5, 4)), "A metre on after a metre's time")
	_check(EndingScene.stands_at(film, "keeper", 3.0 / pace).is_equal_approx(Vector3(13, 0.5, 5)), "Then along the next leg")
	_check(EndingScene.stands_at(film, "keeper", film.duration).is_equal_approx(Vector3(14, 0.5, 5)), "And there at the end")
	var prop: Dictionary = film.props.keeper
	for row: Array in [[0.0, PI / 2.0], [1.0 / pace, 0.0], [3.5 / pace, PI / 2.0], [film.duration, 0.0]]:
		_check(absf(angle_difference(EndingScene._faces(prop, row[0]), row[1])) < 0.02, "At %.2f s it faces %.2f, not %.2f" % [row[0], row[1], EndingScene._faces(prop, row[0])])
	_check(EndingScene.state(film, 1.0).props.keeper.act.clips == EndingScene.GAITS.run.clips and EndingScene.state(film, film.marks.there + 0.5).props.keeper.act.clips == ["wave"] and EndingScene.state(film, film.duration).props.keeper.act == null, "It runs, waves there, and is done")
	var heard := EndingScene.compile(_data([run.merged({"steps": "wood"})]), _at())
	var feet: Array = heard.events.filter(func(event: Dictionary) -> bool: return event.kind == "footfall" and event.ground == "wood" and event.at < 4.0 / pace)
	_check(feet.size() == int(4.0 / pace / EndingScene.FOOTFALLS.run) and film.events.is_empty(), "Its feet are heard on what it goes over, when the film says what that is (%d)" % feet.size())
	_check(EndingScene.cast({"cast": {"fallback": "live"}}, {"active_slot": "p1"}) == {"carrier": "p1", "other": "p0"}, "A film may be about whoever's turn it is")
	var climb := EndingScene.compile(_data([{"do": "actor", "id": "keeper", "to": [2, 2.5, 3], "gait": "climb"}]), _at())
	_check(is_zero_approx(EndingScene._yaw(climb.props.keeper, climb.duration)), "Straight up it keeps facing the ladder")
	var come := EndingScene.compile(_data([{"do": "actor", "id": "guest", "arrive": true, "to": [4, 0, 0]}, {"do": "wait", "time": 1.0}, {"do": "actor", "id": "guest", "to": [2, 0, 0], "leave": true, "together": true}, {"do": "wait", "time": 3.0}]), _at())
	var first: Dictionary = EndingScene.state(come, 0.0).props.guest
	var last: Dictionary = EndingScene.state(come, come.duration).props.guest
	_check(first.shown and is_zero_approx(first.alpha) and is_equal_approx(EndingScene.state(come, 1.5).props.guest.alpha, 1.0) and not last.shown and is_zero_approx(last.alpha), "It fades in as it comes and out as it leaves")

## A thing changes hands: with the character, over to the pip in a curve, and never a jump on the way.
func _hands() -> void:
	var data := _data([{"do": "prop", "id": "book", "follow": "keeper", "hold": [0, 0.5, 0.3]}, {"do": "actor", "id": "keeper", "to": [2, 0.5, 5]}, {"do": "mark", "id": "give"},
		{"do": "prop", "id": "book", "follow": "carrier", "time": 0.6, "arc": 0.2}, {"do": "wait", "time": 1.0}, {"do": "actor", "id": "keeper", "toward": [9, 0, 5]}, {"do": "wait", "time": 1.0}])
	_check(EndingScene.check(data).is_empty(), "A character may hold a thing")
	var film := EndingScene.compile(data, _at())
	var give: float = film.marks.give
	_check(EndingScene.prop_position(film, "book", 0.0).is_equal_approx(Vector3(12.3, 1.0, 3)), "In its hands, ahead of it")
	_check(EndingScene.prop_position(film, "book", give).is_equal_approx(Vector3(12, 1.0, 5.3)), "Still there where it has walked")
	_check(EndingScene.prop_position(film, "book", give + 0.6).is_equal_approx(Vector3(1, EndingScene.FOLLOW_LIFT, 0)), "Then over the pip's head")
	var most := 0.0
	var t := give - 0.1
	while t < give + 0.8:
		most = maxf(most, EndingScene.prop_position(film, "book", t).distance_to(EndingScene.prop_position(film, "book", t + 0.01)))
		t += 0.01
	_check(most < 0.5, "It is never in two places from one moment to the next (%.2f m)" % most)
	var turned := float(EndingScene.state(film, give + 0.8).props.book.spin)
	_check(absf(turned) > 1.0 and is_equal_approx(turned, float(EndingScene.state(film, film.duration).props.book.spin)), "It turned with the character while that one had it, and not after")
	# What rides on it turns with it, also when it tilts by itself (a lid): never left askew on it.
	data = data.duplicate(true)
	data.props.lid = {"shape": "box", "size": [0.2, 0.05, 0.2], "ride": "book", "at": [data.props.book.at[0], data.props.book.at[1] + 0.2, data.props.book.at[2]]}
	for tilts: bool in [false, true]:
		if tilts: data.steps.append({"do": "prop", "id": "lid", "tilt": [-40, 0], "time": 0.1})
		var ridden := EndingScene.compile(data, _at())
		var now: Dictionary = EndingScene.state(ridden, give + 0.8).props
		var yaw: float = (now.lid.basis as Basis).get_euler().y if now.lid.posed else float(now.lid.spin)
		_check(is_equal_approx(angle_difference(yaw, float(now.book.spin)), 0.0), "A lid turns with what it is on (tilts %s)" % tilts)

## What a pip has in front of it: ahead of it and turned its way, and there it stays, turned so, once it is put down.
func _in_front() -> void:
	var data := _data([{"do": "prop", "id": "book", "follow": "keeper", "hold": [0, 0.3, 0.3]}, {"do": "face", "who": "carrier", "toward": [9, 0, 0]}, {"do": "mark", "id": "give"},
		{"do": "prop", "id": "book", "follow": "carrier", "hold": [0, 0.24, 0.5], "time": 1.0}, {"do": "wait", "time": 1.2}, {"do": "mark", "id": "down"}, {"do": "prop", "id": "book", "to": [1.6, 0, 0], "time": 0.5}, {"do": "wait", "time": 1.0}])
	var film := EndingScene.compile(data, _at())
	var give: float = film.marks.give
	var down: float = film.marks.down
	var feet := EndingScene.position_of(film, "carrier", down)
	_check(EndingScene.prop_position(film, "book", down).distance_to(feet + Vector3(0.5, 0.24, 0.0)) < 0.01, "It has it in front of it (%s)" % EndingScene.prop_position(film, "book", down))
	var most := 0.0
	var highest := 0.0
	var turned := 0.0
	for step in 230:
		var t := give + step * 0.01
		highest = maxf(highest, EndingScene.prop_position(film, "book", t).y)
		most = maxf(most, EndingScene.prop_position(film, "book", t).distance_to(EndingScene.prop_position(film, "book", t + 0.01)))
		turned = maxf(turned, absf(angle_difference(float(EndingScene.state(film, t).props.book.spin), float(EndingScene.state(film, t + 0.01).props.book.spin))))
	_check(most < 0.5 and highest < EndingScene.FOLLOW_LIFT * 0.8 and turned < 0.12, "with no jump, low all the way, and no sudden turn (%.2f m, %.2f m high, %.2f rad)" % [most, highest, turned])
	var held: Dictionary = EndingScene.state(film, down - 0.01).props.book
	_check(EndingScene.held_by(film, "book", down - 0.01).role == "carrier" and absf(angle_difference(float(held.spin), PI / 2.0)) < 0.02, "turned the way the pip faces")
	# The level's own thing, that lies somewhere as the scene starts, comes from there.
	data = _data([{"do": "prop", "id": "book", "follow": "carrier"}, {"do": "wait", "time": 1.0}])
	var lies := Vector3(2, 0.5, 1)
	film = EndingScene.compile(data, _at().merged({"lies": {"book": lies}}))
	_check(EndingScene.prop_position(film, "book", 0.0).is_equal_approx(lies) and is_equal_approx(EndingScene.prop_position(film, "book", 1.0).y, EndingScene.FOLLOW_LIFT), "It goes over the pip's head from where it lay")
	film = EndingScene.compile(data, _at().merged({"lies": {"book": EndingScene.position_of(film, "carrier", 0.0) + Vector3(0, 1, 0)}}))
	_check(is_equal_approx(EndingScene.prop_position(film, "book", 0.0).y, EndingScene.FOLLOW_LIFT), "and one it carried stays there")

## A character hops to a spot: up and over on its way there, and it neither turns nor walks.
func _hops() -> void:
	var film := EndingScene.compile(_data([{"do": "actor", "id": "keeper", "to": [0, 0.5, 2], "arc": 0.4, "speed": 2.0}, {"do": "wait", "time": 1.0}]), _at())
	var stood := EndingScene.stands_at(film, "keeper", 0.0)
	var lands := EndingScene.stands_at(film, "keeper", film.duration)
	var most := 0.0
	for step in range(61): most = maxf(most, EndingScene.stands_at(film, "keeper", film.duration * float(step) / 60.0).y)
	_check(not stood.is_equal_approx(lands) and most > maxf(stood.y, lands.y) + 0.2 and film.props.keeper.acts.is_empty() and film.props.keeper.turns.is_empty(), "A character's hop goes up and over, its own clip going on")

## A character with the parts and clips a scene asks for, under the path its model would have. Held while the test runs.
func _stand_in() -> PackedScene:
	var body := Node3D.new()
	var spots := {"Head": Vector3(0, 0.6, 0), "EyeL": Vector3(-0.06, 0.62, 0.2), "EyeR": Vector3(0.06, 0.62, 0.2), "Stick": Vector3(0.3, 0.3, 0)}
	for part: String in spots:
		var mesh := MeshInstance3D.new()
		mesh.name = part
		mesh.mesh = SphereMesh.new()
		mesh.position = spots[part]
		body.add_child(mesh)
		mesh.owner = body
	var clips := AnimationLibrary.new()
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Talker.path(STAND_IN).get_basename() + ".json"))
	for clip: String in info.clips:
		var motion := Animation.new()
		motion.length = float(info.clips[clip].length)
		clips.add_animation(clip, motion)
	var player := AnimationPlayer.new()
	player.add_animation_library("", clips)
	body.add_child(player)
	player.owner = body
	var packed := PackedScene.new()
	packed.pack(body)
	body.free()
	packed.take_over_path(Talker.path(STAND_IN))
	return packed

func _world() -> Dictionary:
	var level := Registry.definition(KEY)
	var world: Node3D = Registry.world_script(KEY).new()
	root.add_child(world)
	world.load_level(level)
	var stage: Dictionary = level.stages[0]
	world.show_stage(stage)
	world.dressing = world.dressing.merged({"talkers": {STAND_IN: {"*": {"at": [150, 100], "yaw": 30}}}}, true)
	world._stand_talkers()
	var checkpoint := Catalog.initial_checkpoint(level)
	world.present_history(checkpoint)
	var sim := Simulation.new()
	_check(sim.reset(level, str(stage.id), checkpoint), "The level's first stage starts for the films' world")
	world.present(sim.snapshot(), true)
	world.set_process(false)
	_check(world.talkers.has(STAND_IN), "The character stands in it")
	return {"world": world, "sim": sim}

func _player(setup: Dictionary, data: Dictionary, reduced := false, overlay: Control = null) -> Node:
	var player: Node = EndingPlayer.new()
	player.skippable = true
	player.reduced_motion = reduced
	root.add_child(player)
	player.set_process(false)
	_check(player.start(setup.world, data, setup.sim.snapshot(), overlay), "The scene starts")
	return player

func _done(setup: Dictionary, player: Node) -> void:
	player.free()
	setup.world.present(setup.sim.snapshot(), true)

## What a player sees of the pips, the characters and the book.
func _seen(setup: Dictionary, player: Node) -> Array:
	var found: Array = []
	for node: Node3D in setup.world.actors.values() + player._placed.values() + player._props.values(): found.append([node.global_position.snappedf(0.001), node.visible])
	for role: String in EndingScene.ROLES: found.append(snappedf(wrapf(setup.world.actors[player.slots[role]].facing_target, -PI, PI), 0.001))
	for node: Node3D in player._placed.values(): found.append(snappedf(wrapf(node.rotation.y, -PI, PI), 0.001))
	return found

func _play_to(player: Node, t: float, step: float = FRAME) -> void:
	while player.playing and player.t < t - 0.0001: player.advance(minf(step, t - player.t))

## In the world: walked there or skipped there, everyone is in the same place, facing the same way.
func _actors(setup: Dictionary) -> void:
	var keeper: Node3D = setup.world.talkers[STAND_IN]
	var stood := keeper.transform
	var data := _data([
		{"do": "walk", "who": "other", "to": [1.0, 0, 1.0], "together": true},
		{"do": "actor", "id": "guest", "arrive": true, "path": [[2, 0, 1], [3, 0, 1]], "together": true},
		{"do": "actor", "id": "keeper", "to": [1.5, 0, 0.5], "parts": {"Stick": false}},
		{"do": "actor", "id": "guest", "to": [2, 0, 0], "gait": "run", "leave": true},
		{"do": "actor", "id": "keeper", "clip": "wave", "for": 1.0, "toward": "carrier"},
		{"do": "wait", "time": 1.2},
	])
	for reduced: bool in [false, true]:
		var ends: Array = []
		for step: float in [FRAME, 0.041, 0.0]:
			var player := _player(setup, data, reduced)
			var guest: Node3D = player._placed.guest
			_check(not guest.visible or player._item_fades.has("guest"), "Whoever arrives is not there before")
			var length: float = player.duration()
			if step > 0.0:
				_play_to(player, length * 0.4, step)
				_check(guest.visible and keeper._clip == "walk", "The keeper walks and the guest is here (%s)" % keeper._clip)
				_play_to(player, length - 0.0002, step)
			player.t = length
			player._turned.clear()
			player._apply(EndingScene.state(player.compiled, length), 0.0 if step == 0.0 else 0.0001, step == 0.0)
			ends.append(_seen(setup, player))
			_check(not keeper.find_child("Stick", true, false).visible and keeper._clip == "idle", "Its stick is put away and it stands still at the end")
			keeper.show_parts({"Stick": true})
			_check(not guest.visible, "The guest has left")
			_done(setup, player)
			_check(setup.world.talkers.size() == 1 and keeper.position.is_equal_approx(stood.origin) and keeper.visible, "The keeper is back where the level has it, and nobody else")
		_check(ends[0] == ends[1] and ends[0] == ends[2], "The last frame is one frame, however it is reached: %s" % str(ends))

## A pip holds a thing where it is told to, never over its head on the way: there it goes with the body, and it takes it up and lets go in no jump.
func _held(setup: Dictionary) -> void:
	var hold := [0.0, 0.4, 0.4]
	var under: Array = PROPS.book.at
	var props := PROPS.merged({"rider": (PROPS.book as Dictionary).merged({"ride": "book", "at": [under[0], float(under[1]) + 0.1, float(under[2]) + 0.2]}, true)})
	var data := _data([{"do": "face", "who": "carrier", "toward": [9, 0, 0]}, {"do": "wait", "time": 0.5}, {"do": "prop", "id": "book", "follow": "carrier", "hold": hold, "time": 0.4},
		{"do": "wait", "time": 1.0}, {"do": "walk", "who": "carrier", "to": [1.0, 0, 1.0]}, {"do": "prop", "id": "book", "to": [0, 0, 0], "time": 0.4}, {"do": "wait", "time": 0.6}], {"props": props})
	var player := _player(setup, data)
	var book: Node3D = player._props.book
	var rider: Node3D = player._props.rider
	player.advance(FRAME)
	var sits: Vector3 = book.transform.affine_inverse() * rider.position
	var left := 0.0
	var pip: Node3D = setup.world.actors[player.slots.carrier]
	var was := book.global_position
	var most := 0.0
	var off := 0.0
	while player.playing and player.t < player.duration() - FRAME:
		player.advance(FRAME)
		most = maxf(most, book.global_position.distance_to(was))
		was = book.global_position
		if player.t < 2.0: left = maxf(left, (book.transform.affine_inverse() * rider.position).distance_to(sits))
		if player.t > 1.0 and player.t < 1.4: off = maxf(off, was.distance_to(pip.upper_body.to_global(EndingScene._point(hold))))
	_check(off < 0.001, "It is at its hold on the pip (%.3f m off)" % off)
	_check(left < 0.01, "What rides on it stays on it as it is taken and turned (%.3f m off)" % left)
	_check(most < 0.5, "It never jumps there or back (%.2f m)" % most)
	_check(EndingScene.carried_by(player.compiled, "book", 1.2).role == "", "A thing at a hold of its own is not the one carried over the head")
	_done(setup, player)

## What a character carries (content/story/seats.gd "carries") is one more part of that one, and no prop of the stage.
func _carried(setup: Dictionary) -> void:
	var keeper: Node3D = setup.world.talkers[STAND_IN]
	setup.world._hand(keeper, "Lunch", [{"kind": "crate", "at": [40, 0]}])
	var lunch: Node3D = keeper.find_child("Lunch", true, false)
	_check(keeper.shows("Lunch") and lunch.find_children("*", "MeshInstance3D", true, false).size() > 0, "What it carries is there")
	_check(lunch.find_children("*", "Node3D", true, false).all(func(node: Node) -> bool: return not node.has_meta("dressing_kind")), "and is none of the stage's dressing")
	_check(keeper.show_parts({"Lunch": false}) and not keeper.shows("Lunch"), "It can be put away like any part")
	lunch.free()

## The drifting lights are left out of a film's close shot, and are back for a wider one and after it; an ending keeps them.
func _close_shot(setup: Dictionary) -> void:
	var light := MultiMeshInstance3D.new()
	light.multimesh = MultiMesh.new()
	setup.world.add_child(light)
	setup.world._fireflies.append(light)
	var near := {"do": "camera", "at": [1, 0, 1], "size": 1.0, "time": 0.0}
	var player := _player(setup, _data([near, {"do": "wait", "time": 0.5}, near.merged({"size": 3.0}, true), {"do": "wait", "time": 0.5}, near, {"do": "wait", "time": 0.5}]).merged({"film": true}))
	_play_to(player, 0.3)
	_check(not light.visible, "No light drifts across a close shot")
	_play_to(player, 0.8)
	_check(light.visible, "They are there in a wider one")
	_play_to(player, 1.3)
	_check(not light.visible, "and gone in the next close one")
	_done(setup, player)
	_check(light.visible, "They are back after the film")
	player = _player(setup, _data([near, {"do": "wait", "time": 0.5}]))
	_play_to(player, 0.3)
	_check(not light.visible, "An ending is no other than a film in that")
	_done(setup, player)
	setup.world._fireflies.erase(light)
	light.free()

func _hurrah(setup: Dictionary) -> void:
	var pip: Node3D = setup.world.actors.p0
	var player := _player(setup, HURRAH)
	var book: Node3D = player._props.book
	_check(pip.hurrah_pose().x == 0.0, "Nothing is held up as it begins")
	var rest: float = pip.facing.position.y
	_play_to(player, 0.27)
	_check(pip.hurrah_pose().x > 0.99 and pip.facing.position.y > rest + 0.1, "The book is up and the pip is off the ground")
	_play_to(player, 1.0)
	var over: Vector3 = setup.world.to_global(pip.position + pip.carry_anchor_position())
	_check(absf(book.global_position.x - over.x) < 0.2 and absf(book.global_position.y - over.y) < 0.35 and book.global_position.y > pip.global_position.y + 0.9, "The book is held up over its head")
	var up: float = pip.carry_anchor_position().y
	pip.set_hurrah(-1.0, 1.6, true)
	_check(up >= pip.carry_height(0.0) + pip.HURRAH_GAP, "Held up clearly over its head (%.3f)" % up)
	_play_to(player, 1.7)
	_check(not pip.hurrahing(), "And it is over")
	_done(setup, player)
	# Skipped into the middle of one, it is in it.
	var held := HURRAH.duplicate(true)
	held.steps = [{"do": "wait", "time": 0.5}, {"do": "hurrah", "who": "both", "for": 9.0}, {"do": "wait", "time": 1.0}]
	held.steps[1].erase("item")
	player = _player(setup, held)
	player.t = 1.5
	player.compiled.duration = 1.5
	player._apply(EndingScene.state(player.compiled, 1.5), 0.0, true)
	var still: Vector3 = pip.hurrah_pose()
	_check(still.x == 1.0 and setup.world.actors.p1.hurrah_pose().x == 1.0, "A scene that ends in a hurrah ends in it when skipped too")
	_done(setup, player)
	player = _player(setup, HURRAH, true)
	_play_to(player, 0.3)
	_check(pip.hurrah_pose() == Vector3(1, 0, 0) and is_zero_approx(pip.facing.position.y), "Reduce motion holds it up and stays on the ground")
	_done(setup, player)

## A lick: the tongue is out only in the middle of it, on a scene's clock and in play alike, and Reduce motion keeps the pip upright.
func _lick(setup: Dictionary) -> void:
	var pip: Node3D = setup.world.actors.p1
	var player := _player(setup, {"cast": CAST, "bars": false, "props": PROPS, "steps": [{"do": "lick", "who": "other"}, {"do": "wait", "time": 1.5}]})
	_check(pip._tongue == null, "No tongue before the first lick")
	_play_to(player, Spirit.LICK_DURATION * Spirit.LICK_TOUCH)
	_check(pip._tongue.visible and pip.lick_pose().y > 0.95 and pip.lick_pose().x > 0.95 and setup.world.actors.p0._tongue == null, "The one asked has its tongue out")
	_play_to(player, 1.1)
	_check(not pip._tongue.visible and pip.lick_pose() == Vector2.ZERO, "And away again")
	_done(setup, player)
	for reduced: bool in [false, true]:
		var own: Node3D = Spirit.new()
		root.add_child(own)
		own.play_lick()
		for frame: int in range(19): own.advance_motion(Vector3.ZERO, 1.0 / 60.0, reduced)
		_check(own._tongue.visible and (own.upper_body.rotation.x > 0.15) != reduced, "In play it licks alike, upright with Reduce motion (%s)" % reduced)
		for frame: int in range(40): own.advance_motion(Vector3.ZERO, 1.0 / 60.0, reduced)
		_check(not own._tongue.visible, "It is over by itself")
		own.play_lick()
		own.advance_motion(Vector3.ZERO, 0.3, reduced)
		own.reset_motion()
		_check(not own._tongue.visible, "A reset puts the tongue away")
		own.queue_free()

## In play the pip's own clock runs it, the same shape at every frame rate; the event of a back item starts it.
func _in_play() -> void:
	for step: float in [1.0 / 30.0, 1.0 / 60.0]:
		var pip: Node3D = Spirit.new()
		root.add_child(pip)
		pip.play_hurrah(false)
		var other: Node3D = Spirit.new()
		root.add_child(other)
		for frame: int in range(roundi(0.8 / step)): pip.advance_motion(Vector3.ZERO, step, false)
		other.set_hurrah(0.8)
		_check(pip.hurrah_pose().is_equal_approx(other.hurrah_pose()) and pip.expression_target() == &"yay", "On its own clock it stands as on a scene's")
		for frame: int in range(roundi(1.0 / step)): pip.advance_motion(Vector3.ZERO, step, false)
		_check(not pip.hurrahing() and pip.expression_target() != &"yay", "It is over by itself")
		var thing := MeshInstance3D.new()
		thing.mesh = SphereMesh.new()
		thing.mesh.radius = 0.13
		thing.mesh.height = 0.26
		pip.play_hurrah(false, thing)
		for frame: int in range(roundi(0.3 / step)): pip.advance_motion(Vector3.ZERO, step, false)
		_check(thing.get_parent() == pip and thing.position.y > 1.0, "A catch goes up over its head")
		var tag: Label3D = Badges.make(pip)
		tag._process(0.1)
		_check(tag.position.y > pip.held_up_top(), "Its name stands clear of the catch")
		tag.free()
		pip.reset_motion()
		_check(not pip.hurrahing() and thing.is_queued_for_deletion(), "And is put away with it")
		pip.free()
		other.free()
	var host := Host.new()
	host.world = _Actors.new()
	host.world.actors = {"p0": Spirit.new(), "p1": Spirit.new()}
	for pip: Node3D in host.world.actors.values(): host.world.add_child(pip)
	root.add_child(host.world)
	host.sim = RefCounted.new()
	var turn: RefCounted = AbilityTurn.new(host)
	turn.ability_effects({"events": ["caught:p1:2", "hurrah:p1"]}, {"p0": Vector3.ZERO})
	_check(host.world.actors.p1.hurrahing() and not host.world.actors.p0.hurrahing(), "A catch's hurrah is that pip's")
	host.world.free()
	_free_host(host)

class _Actors extends Node3D:
	var actors := {}

func _free_host(host: Host) -> void:
	for part: Control in [host.overlay, host.hud]:
		if is_instance_valid(part) and part.get_parent() == null: part.free()
	host.free()

## Over every hat, a flat thing held up floats a gap over it that shows from the game camera: never sunk into it, never far off.
func _every_look() -> void:
	var looks: Array = [{}]
	for id: String in Cosmetics.ids():
		if Cosmetics.slot(id) == "hat": looks.append(Outfit.of(id, true))
	Outfit.show_unreleased = true
	var bad: Array = []
	for look: Dictionary in looks:
		var pip: Node3D = Spirit.new()
		root.add_child(pip)
		pip.wear(look)
		var thing := MeshInstance3D.new()
		thing.mesh = BoxMesh.new()
		thing.mesh.size = Vector3(0.3, 0.08, 0.2)
		pip.play_hurrah(true, thing)
		pip.advance_motion(Vector3.ZERO, 0.5, true)
		var gap := thing.position.y - 0.04 * thing.scale.y - _top(pip, thing)
		if gap < 0.38 or gap > 0.56: bad.append("%s %.3f" % [look.get("hat", "none"), gap])
		pip.free()
	Outfit.show_unreleased = false
	_check(looks.size() > 12 and bad.is_empty(), "%d looks hold a thing up clear, all but %s" % [looks.size(), str(bad)])

## Pips have no arms: what a hurrah holds up floats clearly over the head, bigger than it is, and never passes through it,
## from the first frame to the last, hops and all: a catch, and a carried thing (a pipsport) raised from where it is carried.
func _clear_of_head() -> void:
	var bad: Array = []
	for index: int in range(Abilities.catches().size()):
		for reduced: bool in [false, true]:
			var pip: Node3D = Spirit.new()
			root.add_child(pip)
			var thing: Node3D = FishingCast.catch_model(index)
			var box: AABB = Primitives.bounds(thing)
			pip.play_hurrah(reduced, thing)
			var frames := 0
			var biggest := 0.0
			while pip.hurrahing():
				var head: AABB = pip.head.global_transform * pip.head.mesh.get_aabb()
				var shown: AABB = thing.global_transform * box
				if thing.visible:
					biggest = maxf(biggest, shown.size.y / box.size.y)
					if shown.position.y - head.end.y < 0.1: bad.append("catch %d reduced %s frame %d" % [index, reduced, frames])
				pip.advance_motion(Vector3.ZERO, 1.0 / 60.0, reduced)
				frames += 1
			if biggest < 1.45: bad.append("catch %d only %.2f its size" % [index, biggest])
			pip.free()
	var carrier: Node3D = Spirit.new()
	root.add_child(carrier)
	var biggest_carried := 0.0
	carrier.play_hurrah(false)
	while carrier.hurrahing():
		var size: float = carrier.hold_overhead(0.13, 0.2)
		biggest_carried = maxf(biggest_carried, size)
		var head_box: AABB = carrier.head.global_transform * carrier.head.mesh.get_aabb()
		if carrier.carry_point().y - 0.1 * size < head_box.end.y: bad.append("carried at %.2f" % carrier.carry_point().y)
		carrier.advance_motion(Vector3.ZERO, 1.0 / 60.0, false)
	if biggest_carried < 1.45: bad.append("carried only %.2f its size" % biggest_carried)
	carrier.free()
	_check(bad.is_empty(), "Held up things float clear of the head, bigger: %d faults, first %s" % [bad.size(), str(bad.slice(0, 3))])

## How high the pip reaches under the middle of `thing` (m).
func _top(pip: Node3D, thing: Node3D) -> float:
	var top := 0.0
	for mesh: MeshInstance3D in pip.upper_body.find_children("*", "MeshInstance3D", true, false):
		if not mesh.is_visible_in_tree() or mesh.mesh == null: continue
		for point: Vector3 in mesh.mesh.get_faces():
			var at := pip.global_transform.affine_inverse() * mesh.global_transform * point
			if absf(at.x) < 0.12 and absf(at.z) < 0.1: top = maxf(top, at.y)
	return top

## The scene waits for a talk with its clock still, and goes on once.
func _talks(setup: Dictionary) -> void:
	var data := _data([{"do": "wait", "time": 0.5}, {"do": "talk", "id": "desk"}, {"do": "hurrah", "who": "other"}, {"do": "wait", "time": 0.5}])
	var player := _player(setup, data)
	_play_to(player, 1.0)
	_check(not player.talking(), "With nobody to talk it goes straight on")
	_done(setup, player)
	var parent := Control.new()
	var overlay := Control.new()
	parent.add_child(overlay)
	root.add_child(parent)
	player = _player(setup, data, false, overlay)
	var due: Array = []
	player.talk_due.connect(func(id: String, then: Callable) -> void: due.append([id, then]))
	for frame: int in range(60): player.advance(FRAME)
	_check(due.size() == 1 and due[0][0] == "desk" and player.talking() and is_equal_approx(player.t, 0.5), "It stops where the talk is and asks for it once")
	_check(not setup.world.actors[player.slots.other].hurrahing(), "Nothing after the talk has begun")
	_check(player._layer.get_parent() == parent and player._layer.get_index() < overlay.get_index() and player._layer.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Its bars lie under the talk and take no touch")
	# The talk's own screen comes up now, and stays through whatever the scene draws for it.
	var shown := Control.new()
	shown.add_to_group(TalkCamera.SCREEN)
	overlay.add_sibling(shown)
	parent.move_child(shown, overlay.get_index())
	player._layer_under(false)
	player._stand_for("desk")
	_check(player._layer.get_index() < shown.get_index() and shown.get_index() < overlay.get_index(), "and stay under it after a picture of the scene's own")
	_check(not player.skip() and player.playing, "The talk's own Skip is the only one meanwhile")
	due[0][1].call()
	due[0][1].call()
	_check(not player.talking() and player._layer.get_parent() == overlay, "The talk over, it goes on")
	player.advance(0.1)
	_check(setup.world.actors[player.slots.other].hurrahing() and due.size() == 1, "With what comes next, and the talk is not had again")
	player.skip()
	due[0][1].call()
	_check(not player.playing, "A late answer changes nothing")
	_done(setup, player)
	player = _player(setup, data)
	player.talk_due.connect(func(_id: String, then: Callable) -> void: then.call())
	_play_to(player, 0.9)
	_check(player.t > 0.8 and not player.talking(), "A talk that is over at once holds nothing up")
	_done(setup, player)
	parent.free()

## Any prop of a dressing plays in a film, and footprints land one after another.
func _kit(setup: Dictionary) -> void:
	var data := {"cast": CAST, "bars": false, "props": {"prints": {"shape": "kit", "spec": {"kind": "ink_steps", "points": [[0, 0], [130, 0]]}, "at": [1, 0, 2], "level": 0.0, "stays": true}, "stone": {"shape": "kit", "spec": {"kind": "rock"}, "shown": false}},
		"steps": [{"do": "prop", "id": "prints", "level": 1.0, "time": 1.0}, {"do": "wait", "time": 1.0}, {"do": "prop", "id": "stone", "show": true}, {"do": "wait", "time": 0.5}]}
	_check(EndingScene.check(data).is_empty(), "A film may use a dressing's props: %s" % EndingScene.check(data))
	var player := _player(setup, data)
	var mark: MeshInstance3D = player._props.prints.find_children("*", "MeshInstance3D", true, false)[0]
	var drawn := func() -> int: return mark.mesh.get_faces().size() if mark.mesh.get_surface_count() > 0 else 0
	_check(drawn.call() == 0 and not player._props.stone.visible, "None at first")
	_play_to(player, 0.45)
	var half: int = drawn.call()
	var same := mark.mesh
	player.advance(0.001)
	_check(half > 0 and mark.mesh == same, "Drawn again only when one more lands")
	_play_to(player, 1.2)
	_check(drawn.call() > half and player._props.stone.visible, "All of them at the end (%d, %d)" % [half, drawn.call()])
	player.skip()
	_done(setup, player)
	var left := func() -> int: return setup.world.terrain.get_children().filter(func(node: Node) -> bool: return node.has_meta(EndingPlayer.LEFT_META)).size()
	_check(left.call() == 1 and mark.is_visible_in_tree(), "They stay in the level after it")
	player = _player(setup, data)
	_check(left.call() == 0, "and the scene played again makes its own")
	player.skip()
	_done(setup, player)

## Somebody brought in who stays is in the level after it, at what the film says, and once only; a walk keeps its feet to the ground covered.
func _stays_there(setup: Dictionary) -> void:
	var world: Node3D = setup.world
	var data := {"cast": CAST, "bars": false, "props": {"guest": {"shape": "actor", "character": VISITOR, "at": [1, 0, 1], "stays": true, "does": "sleep", "floats": "flat"}},
		"steps": [{"do": "actor", "id": "guest", "to": [2, 0, 1], "speed": 0.4}, {"do": "wait", "time": 0.2}]}
	_check(EndingScene.check(data).is_empty(), "A film may leave somebody there: %s" % EndingScene.check(data))
	for _time in 2:
		var player := _player(setup, data)
		var guest: Node3D = player._placed.guest
		_play_to(player, 1.0)
		var own := float(guest._meta.clips.walk.get("speed", 0.0))
		_check(own > 0.0 and is_equal_approx(guest._pace, 0.4 / own), "Its feet go as fast as it does (%.2f)" % guest._pace)
		_play_to(player, 2.6)
		_check(guest._clip == "sleep", "Nothing asked of it, it does what it does (%s)" % guest._clip)
		player.skip()
		_done(setup, player)
		_check(world.talkers.get(VISITOR) == guest and guest.is_visible_in_tree() and guest._own == "sleep" and guest.get_parent() == world.terrain, "It stays in the level, at its own thing")
	_check(world.terrain.get_children().filter(func(node: Node) -> bool: return node.get_script() == Talker).size() == 2, "and the scene played again leaves no second one")
	world._seat(VISITOR, {})
	_check(not world.talkers.has(VISITOR) and world.talkers.has(STAND_IN), "A stage built again is without it")

## Whom one film of a talk leaves sitting sits through the next and after it, until the talk is over.
func _sits_on(setup: Dictionary) -> void:
	var pip: Node3D = setup.world.actors.p0
	var player := _player(setup, _data([{"do": "pose", "who": "carrier", "rest": "sit"}, {"do": "wait", "time": 0.3}]).merged({"film": true, "perch": {"carrier": "sit"}}))
	player.skip()
	_done(setup, player)
	_check(pip.pose() == &"sit", "It stays sitting after its film")
	player = _player(setup, _data([{"do": "wait", "time": 0.5}]).merged({"film": true}))
	_play_to(player, 0.3)
	_check(pip.pose() == &"sit", "and in the next one")
	player.skip()
	_done(setup, player)
	_check(pip.pose() == &"sit", "and after that")
	# Up on something it has no shadow round it, from the moment it is down again it has its own.
	var ground := pip.position
	# A film's points are from the middle between the pips.
	var over := func(up: float) -> Array:
		var spot: Vector3 = ground + Vector3.UP * up - (pip.position + setup.world.actors.p1.position) * 0.5
		return [spot.x, spot.y, spot.z]
	player = _player(setup, _data([{"do": "move", "who": "carrier", "to": over.call(0.5), "time": 0.1, "carried": true}, {"do": "wait", "time": 0.2}]).merged({"film": true, "perch": {"carrier": "sit"}}))
	player.skip()
	player.free()
	_check(pip.position.y > ground.y + 0.4 and not pip.ground_shadow.visible, "Left up on something it has no shadow (%.2f m up)" % (pip.position.y - ground.y))
	player = _player(setup, _data([{"do": "move", "who": "carrier", "to": over.call(0.0), "time": 0.2}, {"do": "wait", "time": 0.4}]).merged({"film": true, "perch": {"carrier": ""}}))
	_play_to(player, 0.05)
	_check(not pip.ground_shadow.visible, "nor on its way down")
	_play_to(player, 0.4)
	_check(pip.ground_shadow.visible, "and back on the ground it has one, while the film goes on")
	player.skip()
	_done(setup, player)
	EndingPlayer.restore_talk_left(self)
	pip.set_pose(&"rest", {}, true)

## A prop that stays is in the level or on its pip after the scene, whatever its shape, and once only however often the scene
## plays. A model part's colours may be text or a Color.
func _left_behind(setup: Dictionary) -> void:
	var data := {"cast": CAST, "bars": false, "props": {
		"fruit": {"shape": "model", "model": "res://assets/models/story_bits.glb", "part": "apple", "colors": {"apple": "d9574a", "wood": "7d5e45", "leaf": "7fa36a"}, "at": [1, 0, 1], "stays": true},
		"worn": {"shape": "kit", "spec": {"kind": "rock"}, "stays": "carrier", "on": [0, 0.2, -0.2]},
		"handle": {"shape": "cylinder", "size": [0.05, 0.16], "at": [2, 0.6, 1], "stays": true},
		"cord": {"shape": "rope", "from": [2, 1.4, 1], "to": "handle", "length": 1.0, "stays": true},
		"goes": {"shape": "sphere", "size": [0.1, 0.1], "at": [2, 0, 1]},
	}, "steps": [{"do": "wait", "time": 0.5}]}
	_check(EndingScene.check(data).is_empty(), "A film may leave a model part behind: %s" % EndingScene.check(data))
	var homes: Array = [setup.world.terrain, setup.world.actors.p0.upper_body]
	var left := func(at: int, id: String) -> Array: return homes[at].get_children().filter(func(node: Node) -> bool: return node.get_meta(EndingPlayer.LEFT_META, "") == id)
	for time in 2:
		var player := _player(setup, data)
		player.skip()
		_done(setup, player)
		var there: Array = [left.call(0, "fruit"), left.call(1, "worn")]
		_check(there[0].size() == 1 and there[0][0].is_visible_in_tree(), "The model part is still there, once (time %d: %d)" % [time + 1, there[0].size()])
		_check(there[1].size() == 1, "The pip wears one (time %d: %d)" % [time + 1, there[1].size()])
		for id: String in ["handle", "cord"]: _check(left.call(0, id).size() == 1 and left.call(0, id)[0].is_visible_in_tree(), "The %s is still there, once (time %d)" % [id, time + 1])
		_check(left.call(0, "goes").is_empty(), "One that does not stay is gone")
	for id: String in ["fruit", "handle", "cord"]: left.call(0, id)[0].free()
	left.call(1, "worn")[0].free()
	# Each look is painted once and kept, so one colour is one mesh.
	var painted := func(apple: Variant) -> Mesh:
		data.props = {"fruit": {"shape": "model", "model": "res://assets/models/story_bits.glb", "part": "apple", "colors": {"apple": apple, "wood": "7d5e45", "leaf": "7fa36a"}}}
		var player := _player(setup, data)
		var mesh: Mesh = player._props.fruit.find_children("*", "MeshInstance3D", true, false)[0].mesh
		player.skip()
		_done(setup, player)
		return mesh
	_check(painted.call(Color("d9574a")) == painted.call("d9574a"), "A Color paints as its text does")
	_check(painted.call(Color("d9574a")) != painted.call("000000"), "and not as another colour")

## The stream is at its island's height and past its edge, clear of a pip there, on the terrain and on the island's own node alike.
func _stream_place() -> void:
	var site := {"z": 2.0, "floor": 1.6, "edge": 5.0, "bank": "blocks", "rim": "bcae90", "top": "c4b89d", "rock": [[0.4, 0.9, "9a8d76"]], "deep": [1.5, 1.0, 0.7, "9a8d76"], "tuck": 0.2}
	var stands: Array = []
	for up: float in [0.0, 1.6]:
		var island := Node3D.new()
		root.add_child(island)
		island.position.y = up
		var prop := Props.build({"kind": "stream", "at": [900, 100], "y": 20, "site": site}, island, 1.6 - up, false)
		var stream: Node3D = prop.find_child("Stream", true, false)
		stands.append(stream.global_position)
		island.free()
	_check(stands.all(func(at: Vector3) -> bool: return at.length() < 0.001), "The stream is laid in the terrain's metres wherever its prop hangs (%s)" % [stands])
	_check(StoryStream.plan(site).position.x >= 5.0 + ClipFaults.PIP_HALF.x, "Its spout is clear of a pip on the island's edge")

## The stream does its work only where it is seen, and moves what floats only while it floats.
func _stream() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 12.0
	holder.add_child(camera)
	camera.make_current()
	var prop := Node3D.new()
	holder.add_child(prop)
	Props.build({"kind": "stream", "site": {"z": 0.0, "floor": 0.0, "edge": -1.11, "bank": "blocks", "rim": "bcae90", "top": "c4b89d", "rock": [[0.4, 0.9, "9a8d76"]], "deep": [1.5, 1.0, 0.7, "9a8d76"], "tuck": 0.2}}, prop, 0.0, false)
	var stream: Node3D = prop.find_child("Stream", true, false)
	_stream_place()
	stream.set_process(false)
	var water: ShaderMaterial = stream.find_children("*", "MeshInstance3D", true, false).filter(func(node: MeshInstance3D) -> bool: return node.material_override is ShaderMaterial)[0].material_override
	var floats: Node3D = stream.find_child("Float", true, false)
	var clock := func() -> float: return float(water.get_shader_parameter("clock"))
	camera.position = Vector3(500, 10, 500)
	camera.rotation_degrees = Vector3(-90, 0, 0)
	var was: float = clock.call()
	stream._process(0.1)
	_check(is_equal_approx(clock.call(), was), "Off screen it does nothing")
	camera.position = Vector3(2.5, 10, 1.0)
	floats.position = Vector3.ONE * 50.0
	stream._process(0.1)
	_check(clock.call() > was and floats.position == Vector3.ONE * 50.0 and not floats.visible, "Seen, its water runs, and with nothing afloat nothing is moved")
	stream.act(["book"], 3.0)
	stream._process(0.1)
	_check(floats.position != Vector3.ONE * 50.0, "Sent off, it floats")
	camera.position = Vector3(500, 10, 500)
	var at := floats.position
	for _time in 500: stream._process(0.1)
	_check(floats.position == at, "Off screen what floats is not moved either")
	camera.position = Vector3(2.5, 10, 1.0)
	stream._process(0.1)
	_check(not floats.visible, "and it is gone by the time it is looked at again")
	holder.free()

## The scene draws the pictures of its own talk: the clock runs on to each while the talk waits. Skipped, all of it plays after.
func _drawn_by_the_scene(setup: Dictionary) -> void:
	var host := _host(setup)
	host.chapter = {"ending": "ink"}
	var flow := _flow(host)
	flow.films.ink = _data([{"do": "talk", "id": "desk"}, {"do": "wait", "time": 0.5}, {"do": "talk_on"}, {"do": "camera", "at": [1, 0, 1], "size": 1.5, "time": 0.0}, {"do": "wait", "time": 0.4}, {"do": "talk_on"}, {"do": "wait", "time": 0.3}, {"do": "talk", "id": "after"}, {"do": "wait", "time": 0.3}, {"do": "talk_on"}, {"do": "wait", "time": 0.2}])
	_check(EndingScene.check(flow.films.ink).is_empty(), "A scene may draw its talk's pictures")
	var over: Array = []
	var goes: Array = []
	flow.play(func() -> void: over.append(true))
	_pass_time(flow, 0.1)
	host.mode = "talk"
	host.overlay.visible = false
	var ask := func(look: Variant) -> bool:
		var taken := [false]
		flow.picture(look, func() -> void: goes.append(flow._player.t), taken)
		return taken[0]
	_check(ask.call({"kind": "", "look": ""}) and flow.playing() and flow._player.talking() and host.overlay.visible and not flow.back(), "A picture nobody else draws is the scene's")
	_check(not ask.call({}), "one at a time")
	_pass_time(flow, 0.3)
	_check(goes.is_empty() and flow._player.t > 0.2, "The scene plays on under the talk")
	_pass_time(flow, 0.4)
	_check(goes.size() == 1 and not host.overlay.visible and host.mode == "talk" and is_equal_approx(flow._player.t, goes[0]), "until the talk goes on, the scene standing still again")
	var wide: float = setup.world.camera.size
	_check(ask.call({}), "Its next picture is the next beat")
	_check(setup.world.camera.size < wide * 0.9, "and the view goes straight to where that one opens (%.2f from %.2f)" % [setup.world.camera.size, wide])
	_pass_time(flow, 0.6)
	_check(goes.size() == 2 and not ask.call({}), "and with none left before the next talk nobody draws it")
	host.level_talk.over()
	_pass_time(flow, 0.5)
	_check(host.level_talk.asked == ["desk", "after"], "The scene goes on to its next talk")
	host.level_talk.over()
	_pass_time(flow, 2.0)
	_check(over.size() == 1, "Skipped there, its picture plays and the scene ends the same")
	_free_host(host)
	# A picture only some answers come to: not asked for, its stretch is left out; a talk still to draw it keeps it.
	var asked := _data([{"do": "talk", "id": "desk"}, {"do": "wait", "time": 0.5}, {"do": "talk_on"}, {"do": "wait", "time": 2.0}, {"do": "talk_on", "asked": true}, {"do": "wait", "time": 0.2}])
	_check(EndingScene.without_asked(asked, 0).steps.size() == 4 and EndingScene.without_asked(asked, 1).steps.size() == 4, "A stretch drawn when asked for can be left out")
	var two := _data([{"do": "talk", "id": "desk"}, {"do": "talk_on"}, {"do": "wait", "time": 1.0}, {"do": "talk_on"}, {"do": "talk_on", "asked": true}, {"do": "talk", "id": "after"}, {"do": "talk_on", "asked": true}])
	_check(EndingScene.without_asked(two, 0).steps.size() == 6 and EndingScene.without_asked(two, 3).steps.size() == 6 and EndingScene.without_asked(_data([{"do": "talk", "id": "desk"}, {"do": "talk_on"}]), 0).is_empty(), "also behind pictures that are not, up to the next talk")
	host = _host(setup)
	host.chapter = {"ending": "ink"}
	flow = _flow(host)
	flow.films.ink = asked
	flow.play(func() -> void: pass)
	_pass_time(flow, 0.1)
	var whole: float = flow._player.duration()
	host.mode = "talk"
	var drawn := [false]
	flow.picture({}, func() -> void: pass, drawn)
	_check(drawn[0], "The first picture is drawn")
	_pass_time(flow, 0.7)
	host.level_talk.over()
	_check(flow._player.duration() < whole - 1.5, "A talk over without asking leaves that stretch out")
	_free_host(host)
	# The talk over before any of its pictures: the plain ones still play, the one asked for does not.
	host = _host(setup)
	host.chapter = {"ending": "ink"}
	flow = _flow(host)
	flow.films.ink = _data([{"do": "talk", "id": "desk"}, {"do": "wait", "time": 0.5}, {"do": "talk_on"}, {"do": "wait", "time": 0.5}, {"do": "talk_on"}, {"do": "wait", "time": 2.0}, {"do": "talk_on", "asked": true}, {"do": "wait", "time": 0.2}])
	flow.play(func() -> void: pass)
	_pass_time(flow, 0.1)
	host.level_talk.over()
	var left: int = flow._player.compiled.talk_ons.size()
	_check(left == 2, "Left early, the plain pictures stay and the asked one goes (%d)" % left)
	_free_host(host)
	# A film that draws its talk's pictures puts back at its end what was up before it.
	host = _host(setup)
	flow = _flow(host)
	flow.films.ink = _data([{"do": "talk", "id": "desk"}, {"do": "wait", "time": 0.5}, {"do": "talk_on"}, {"do": "wait", "time": 0.5}], {"film": true})
	var ended: Array = []
	flow.play_film("ink", func() -> void: ended.append(true))
	_pass_time(flow, 0.1)
	_check(not host.hud.visible, "The film puts the HUD by")
	flow.picture({}, func() -> void: pass, [false])
	_pass_time(flow, 0.7)
	host.level_talk.over()
	_pass_time(flow, 2.0)
	_check(ended.size() == 1 and host.hud.visible, "The HUD is back after a film that drew a picture of its talk")
	_free_host(host)

func _host(setup: Dictionary) -> Host:
	var host := Host.new()
	host.world = setup.world
	host.sim = setup.sim
	root.add_child(host)
	host.add_child(host.hud)
	host.add_child(host.overlay)
	return host

func _flow(host: Host) -> Flow:
	var flow := Flow.new(host)
	flow.seen = EndingSeen.new(directory.path_join("seen-%d.json" % checks))
	return flow

func _pass_time(flow: Flow, seconds: float) -> void:
	var left := seconds
	while left > 0.0 and flow.playing():
		flow._player.set_process(false)
		flow._player.advance(FRAME)
		left -= FRAME

## On the chapter's screen: a missed jump plays the scene again without the talk; watched again it is all there.
func _flows(setup: Dictionary) -> void:
	var host := _host(setup)
	host.chapter = {"ending": "jump"}
	var flow := _flow(host)
	flow.films.jump = _data([{"do": "talk", "id": "desk"}, {"do": "talk", "id": "done"}, {"do": "wait", "time": 0.2}, {"do": "hold", "id": "leap", "window": 0.5, "miss": "miss"},
		{"do": "wait", "time": 0.2}, {"do": "stop"}, {"do": "mark", "id": "miss"}, {"do": "wait", "time": 0.2}, {"do": "fail"}])
	_check(EndingScene.check(flow.films.jump).is_empty() and flow.has_talk("desk") and not flow.has_talk("open"), "The scene says which talks it has")
	var over: Array = []
	_check(flow.play(func() -> void: over.append(true)), "It plays")
	_pass_time(flow, 0.2)
	_check(host.level_talk.asked == ["desk"] and not flow.back() and flow.playing(), "Back during the talk is the talk's")
	host.level_talk.over()
	_pass_time(flow, 0.2)
	_check(host.level_talk.asked == ["desk", "closing"], "The level's closing talk is asked for as that")
	host.level_talk.over()
	_pass_time(flow, 3.0)
	_check(host.again.is_valid() and not flow.playing(), "The jump is missed")
	host.again.call()
	_pass_time(flow, 0.35)
	_check(host.level_talk.asked.size() == 2 and flow._player.holding(), "Played again it goes to the jump without the talk")
	flow._player.answer()
	_pass_time(flow, 1.0)
	_check(over.size() == 1 and flow.seen.seen(KEY.get_slice("@", 0)), "Then it is watched")
	flow.play(func() -> void: pass)
	_pass_time(flow, 0.2)
	_check(host.level_talk.asked == ["desk", "closing", "desk"], "Watched once more, it has its talk")
	host.level_talk.unheard = ["done"]
	host.level_talk.over()
	_pass_time(flow, 0.2)
	_check(host.level_talk.asked[-1] == "closing", "A closing talk never heard is told in it for good, so it is not told again after")
	host.level_talk.over()
	flow._player.skip()
	await process_frame
	_free_host(host)

## A film: over a talk as its picture, and once as the level opens; the camera and everything else is back after.
func _films(setup: Dictionary) -> void:
	var host := _host(setup)
	host.chapter = {"opening": "wave"}
	var flow := _flow(host)
	flow.films.wave = _data([{"do": "camera", "who": "other", "size": 3.0, "time": 0.4}, {"do": "actor", "id": "keeper", "clip": "wave", "for": 0.8}, {"do": "wait", "time": 0.8}], {"film": true})
	_check(EndingScene.check(flow.films.wave).is_empty(), "The film is a good one: %s" % EndingScene.check(flow.films.wave))
	var card := Control.new()
	host.overlay.add_child(card)
	host.hud.visible = false
	var camera: Camera3D = setup.world.camera
	var was := [camera.transform, camera.size]
	var over: Array = []
	_check(flow.opens(), "The level opens with it")
	flow.opening(func() -> void: over.append("open"))
	_check(flow.playing() and flow._player.skippable and not card.visible and host.mode == EndingFlow.MODE, "It plays with Skip, the cards put by")
	_pass_time(flow, 0.6)
	_check(not is_equal_approx(camera.size, was[1]), "The camera has gone closer")
	var before: float = flow._player.duration()
	_check(is_equal_approx(before, 0.8 + EndingScene.FILM_BACK), "Its last wait counts once: %s" % before)
	var last := EndingScene.state(flow._player.compiled, before)
	_check(is_equal_approx(last.camera.size, flow._player.compiled.camera.start_size) and last.camera.center.is_equal_approx(flow._player.compiled.camera.start), "It goes back by itself")
	_pass_time(flow, 5.0)
	_check(over == ["open"] and card.visible and host.mode == "ready" and not host.hud.visible and camera.transform.is_equal_approx(was[0]) and is_equal_approx(camera.size, was[1]), "And all is as it was")
	_check(flow.opens(), "Left before what belongs to it is over, it comes again")
	flow.opened()
	_check(not flow.opens(), "else once on this phone")
	# As a talk's picture: behind black from the talk's own camera, and back to it behind black.
	var lens := Lens.new()
	setup.world.add_child(lens)
	lens.current = true
	host.mode = "talk"
	host.level_talk.then = func() -> void: pass
	var taken := [false]
	host.level_talk.picture_due.emit("bell.3", func() -> void: over.append("no"), taken)
	host.level_talk.picture_due.emit({"kind": "window", "look": "wave"}, func() -> void: over.append("no"), taken)
	_check(not taken[0] and not flow.playing(), "Any other picture is somebody else's")
	host.level_talk.picture_due.emit({"kind": "film", "look": "wave"}, func() -> void: over.append("picture"), taken)
	var talk: Talk = host.level_talk
	var curtain: Control = flow._curtain
	curtain.advance(TalkCurtain.SHUT * 0.5)
	_check(taken[0] and flow.playing() and flow._player == null and lens.current and talk.screened, "A film is taken, and the screen goes black over the talk's own view first")
	_check(not flow.back(), "Back is the talk's until then")
	flow.uncurtain()
	_check(not flow.playing() and not talk.screened, "Paused as it goes black, it is light again")
	host.level_talk.picture_due.emit({"kind": "film", "look": "wave"}, func() -> void: over.append("picture"), taken)
	curtain = flow._curtain
	curtain.advance(TalkCurtain.SHUT * 0.5)
	_check(flow._player == null and talk.screened and lens.current, "and the film comes from the top")
	curtain.advance(TalkCurtain.SHUT)
	_check(flow._player != null and camera.current and talk.settled == 1 and lens.went.is_empty(), "Then it starts, with nobody seeing the camera go")
	var opens: Dictionary = EndingScene.state(flow._player.compiled, 0.0).camera
	_check(is_equal_approx(opens.size, 3.0) and is_equal_approx(flow._player.duration(), 0.8), "It is on its own first view at once, and ends where its last step leaves it")
	curtain.advance(TalkCurtain.LIFT)
	_pass_time(flow, 0.3)
	flow._player.skip()
	_check(flow.playing() and over == ["open"], "Skipped, it stays until the screen is black")
	curtain.advance(TalkCurtain.SHUT)
	_check(over == ["open", "picture"] and lens.current and lens.went.is_empty() and lens.now == {"tall": 1.0, "aim": Vector3.ZERO} and host.mode == "talk", "Then the talk has its camera and its turn back")
	_check(talk.settled == 2 and talk.screened and not flow.playing(), "with its air as it will be, and no word yet")
	curtain.advance(TalkCurtain.LIFT)
	_check(not talk.screened, "The talk goes on in the light")
	host.level_talk.picture_due.emit({"kind": "sound", "look": "raspberry_1"}, func() -> void: over.append("heard"), taken)
	_check(taken[0] and over.back() != "heard" and flow._heard != null, "A sound picture is heard out before the words go on")
	flow._heard.custom_step(5.0)
	_check(over.back() == "heard", "and then they do")
	host.level_talk.picture_due.emit({"kind": "sound", "look": "raspberry_1"}, func() -> void: over.append("late"), taken)
	host.level_talk.run.on = {}
	flow._heard.custom_step(5.0)
	_check(over.back() == "heard", "A talk that has moved on is not moved on again")
	lens.current = false
	lens.free()
	camera.current = true
	await process_frame
	_free_host(host)

## The goal's sign is away from the first scene or talk that asks until the last is done.
func _signs(setup: Dictionary) -> void:
	var world: Node3D = setup.world
	world.show_stage(Registry.definition(KEY).stages[-1])
	var sign: Node3D = world._goal_piece.needs.sign_root
	# One label of the level's that is up, and one that is away for a reason of its own.
	var labels: Array = [Node3D.new(), Node3D.new()]
	labels[1].visible = false
	for label: Node3D in labels: world.add_child(label)
	world._bubbles.append_array(labels)
	var shown: Array = [sign.visible]
	var left: Array = [labels.map(func(label: Node3D) -> bool: return label.visible)]
	# A scene, a talk in it, and both over.
	for step: Array in [[true, false], [true, true], [false, true], [false, false]]:
		world.set_ending_quiet(step[0], step[1])
		shown.append(sign.visible)
		left.append(labels.map(func(label: Node3D) -> bool: return label.visible))
	for label: Node3D in labels:
		world._bubbles.erase(label)
		label.free()
	_check(shown == [true, false, false, false, true], "A film inside a talk keeps the sign away till the talk is over: %s" % str(shown))
	_check(left == [[true, false], [true, false], [false, false], [false, false], [true, false]], "and a talk every label: %s" % str(left))
