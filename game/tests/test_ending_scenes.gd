extends SceneTree
## Ending scenes: every scene file is valid and every descriptor's "ending"
## names one; the timeline is a function of time alone, so a scene plays the
## same at any frame rate, fires each cue once in the same order, and a skip
## lands where playing through does; the first viewing cannot be skipped and
## later ones can; the cast follows the pipsport's holder; and the world gets
## its frame, camera and processing back with nothing of the scene left in it.
## The "back" and "bounce" eases start at 0 and end at 1 (back runs past it,
## bounce never does), and a Blender model prop (shape "model") checks, builds
## as its painted part at its scale, fades and moves like any prop. Letterbox
## bars slide in and out, a tint washes the screen, the camera circles its
## point and stays turned, and bad bars or tints are refused. A tracking
## camera follows a moving pip and hands on without a jump, a frame fits both
## pips on a narrow and a wide screen, a shake sways the view only while it
## runs and never with Reduce motion or Haptics off, and bad camera and shake
## steps are refused.
const EndingScene = preload("res://services/ending_scene.gd")
const Soundscape = preload("res://services/soundscape.gd")
const EndingWay = preload("res://services/ending_way.gd")
const EndingSeen = preload("res://services/ending_seen.gd")
const EndingPlayer = preload("res://presentation/ending_player.gd")
const EndingFlow = preload("res://presentation/ending_flow.gd")
const TalkCorner = preload("res://presentation/talk/talk_corner.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const StoryBits = preload("res://presentation/kit/story_bits.gd")
const WaterlineFoam = preload("res://presentation/kit/waterline_foam.gd")
const ViewFit = preload("res://presentation/kit/view_fit.gd")
const BigChange = preload("res://presentation/kit/big_change.gd")
const Backdrop = preload("res://presentation/kit/space_backdrop.gd")
const KEY := "turn-of-the-tide@3"
const SCENES := ["the_falls", "fog_marsh"]
## Where the character stands before Pip School's ending, from the schoolhouse (content/dressing/pip_school.gd).
const LUNCH_FROM := Vector3(-4.0, 0.0, 0.9)
## Frame patterns a scene is played with: 30 and 60 a second, and uneven ones.
const PATTERNS := [[1.0 / 30.0], [1.0 / 60.0], [0.011, 0.047, 0.023, 0.1, 0.004, 0.033]]

var checks := 0
var failures := 0
var directory := ""

class Host extends Node:
	var chapter := {}
	var chapter_key := "the-falls@1"
	var world: Node3D
	var sim: RefCounted
	var overlay := Control.new()
	var hud := Control.new()
	var soundscape: Node = null
	var settings := {"reduced_motion": false}
	var controls: Node = null
	var mode := "complete"
	var hard := false
	var falls: Array = []
	func _hard_on() -> bool: return hard
	func _room_id() -> String: return ""
	var held := 0
	func _hold_finale() -> void: held += 1
	func show_ending_fall(slot: String, again: Callable) -> void: falls.append({"slot": slot, "again": again})

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	directory = "user://ending-scenes-%s" % Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_recursive_absolute(directory)
	_files()
	_descriptors()
	_borrows()
	_seats()
	_timeline()
	_poses()
	_cast()
	_never_through()
	var setup := _world()
	for name: String in SCENES:
		_frame_rates(setup, name)
		_skips(setup, name)
	_handover(setup)
	_hold(setup)
	_skip_button(setup)
	_walk_ride(setup)
	_marsh_paths()
	_kit(setup)
	_float_foam(setup)
	_screen(setup)
	_camera(setup)
	_walk()
	_falls_clearance()
	_long_frame(setup)
	_need_sign(setup)
	await _flow(setup)
	_seen_store()
	setup.world.free()
	for filename: String in DirAccess.get_files_at(directory): DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	print("ENDING SCENES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

static func _data(name: String) -> Dictionary:
	return load("res://content/endings/%s.gd" % name).DATA

## Pip School's ending sends each pip to its own side: wherever the two finished on the last ring, neither is ever inside the other, the
## bench or the character; and what is held shows by the clock.
func _never_through() -> void:
	var data := _data("pip_school")
	var ring := Vector3(1.6, -0.14, 5.04)
	# The bench and the basket on it, with a pip's own half width round them.
	var bench := Rect2(-1.2, 6.0, 0.0, 0.0).grow_individual(0.62, 0.37, 0.62, 0.33)
	var closest := INF
	var elder := INF
	var crossed := 0
	for degrees in range(0, 360, 15):
		for apart: float in [0.55, 0.9]:
			var half := Vector3(cos(deg_to_rad(degrees)), 0.0, sin(deg_to_rad(degrees))) * apart * 0.5
			var players := {"p0": {"x": (ring + half).x * 100.0, "z": (ring + half).z * 100.0}, "p1": {"x": (ring - half).x * 100.0, "z": (ring - half).z * 100.0}}
			var cast := EndingScene.cast(data, {"players": players})
			var places := {"p0": ring + half, "p1": ring - half}
			var compiled := EndingScene.compile(data, {"carrier": places[cast.carrier], "other": places[cast.other], "origin": Vector3.ZERO, "camera": Vector3.ZERO, "camera_size": 12.0, "way": EndingWay.new()})
			for tick in range(0, int(compiled.duration * 30.0) + 1):
				var t := tick / 30.0
				var pips: Array = [EndingScene.position_of(compiled, "carrier", t), EndingScene.position_of(compiled, "other", t)]
				closest = minf(closest, pips[0].distance_to(pips[1]))
				for pip: Vector3 in pips:
					elder = minf(elder, pip.distance_to(LUNCH_FROM + EndingScene.prop_position(compiled, "elder", t)))
					if bench.has_point(Vector2(pip.x, pip.z)): crossed += 1
	_check(closest >= 0.45, "The two pips never walk through each other going there or home (closest %.2f m)" % closest)
	_check(crossed == 0, "They go round the bench (%d moments on it)" % crossed)
	_check(elder >= 0.7, "Nor do they walk through the character there (closest %.2f m)" % elder)
	var lunch := EndingScene.compile(data, _start_at())
	var shown := func(t: float) -> Array: return ["Biscuit", "BiscuitHalf", "Crumbs"].map(func(part: String) -> bool: return bool(EndingScene.state(lunch, t).props.elder.parts[part]))
	var seen: Array = []
	for tick in range(0, int(lunch.duration * 30.0) + 1):
		if seen.is_empty() or seen.back() != shown.call(tick / 30.0): seen.append(shown.call(tick / 30.0))
	_check(seen == [[false, false, false], [true, false, false], [false, true, true], [false, false, true]], "What he holds shows by the clock, each part in its turn: %s" % [seen])
	_check(is_equal_approx((EndingScene.state(lunch, lunch.duration).props.lid.basis as Basis).get_euler().x, deg_to_rad(-75.0)), "A part the scene leaves turned stays so")

## Every file in content/endings is a valid scene, and both chapters' are there.
func _files() -> void:
	var found: Array = []
	for filename: String in DirAccess.get_files_at("res://content/endings"):
		if not filename.ends_with(".gd"): continue
		found.append(filename.get_basename())
		var problem := EndingScene.check(load("res://content/endings/" + filename).DATA)
		_check(problem.is_empty(), "The ending %s is a valid scene: %s" % [filename, problem])
	for name: String in SCENES: _check(name in found, "The %s ending exists" % name)
	_check(not EndingScene.check({"cast": {"fallback": "p0"}, "steps": [{"do": "sound", "cue": "spirit_drowned"}]}).is_empty(), "A scene plays fixed cues only, never a turn's")
	var splashes: Array = EndingScene.compile({"cast": {"fallback": "p0"}, "steps": [{"do": "sound", "cue": "ending_splash"}, {"do": "sound", "cue": "ending_splash"}, {"do": "sound", "cue": "ending_splash"}]}, _start_at()).events.map(func(event: Dictionary) -> float: return Soundscape.fixed_pitch(event.cue, event.variant))
	_check(splashes.size() == 3 and splashes[0] != splashes[1] and splashes[1] != splashes[2], "A scene's repeats of one cue walk its pitch span: %s" % [splashes])
	_check(not EndingScene.check({"cast": {"fallback": "p0"}, "steps": [{"do": "pose", "who": "carrier", "face": "nope"}]}).is_empty(), "A scene's faces are the pips' own")
	_check(EndingScene.check({"cast": {"fallback": "p0"}, "steps": [{"do": "wait", "time": EndingScene.LONGEST * 2.0}]}).is_empty(), "A scene's length is never refused when it is played, only swept by tests/test_ending_reach.gd")

## A descriptor's "ending" names a valid scene file.
func _descriptors() -> void:
	for key: String in Index.keys():
		var name := str(Index.data(key).get("ending", ""))
		if name.is_empty(): continue
		var path := "res://content/endings/%s.gd" % name
		_check(ResourceLoader.exists(path) and EndingScene.check(load(path).DATA).is_empty(), "%s's ending %s is a valid scene" % [key, name])

## A pip that sits down on something gets that seat, stands at its foot and faces the way it does; every film names one that is a seat.
func _seats() -> void:
	var data := {"film": true, "cast": {"fallback": "p0"}, "props": {"chair": {"shape": "placed", "node": "Chair"}},
		"steps": [{"do": "wait", "time": 0.5}, {"do": "pose", "who": "carrier", "rest": "sit", "on": "chair"}, {"do": "wait", "time": 0.5}]}
	_check(EndingScene.check(data) == "", "a pip may sit on a placed prop (%s)" % EndingScene.check(data))
	var seat := {"at": Vector3(2, 0.4, 1), "radius": 0.1}
	var compiled := EndingScene.compile(data, _start_at().merged({"stands": {"chair": {"at": Vector3(2, 0, 1), "yaw": PI / 2, "seat": seat}}}))
	var sat: Dictionary = EndingScene.state(compiled, 0.9).actors.carrier
	_check(EndingScene.state(compiled, 0.4).actors.carrier.seat == {} and sat.seat == seat and sat.rest == &"sit", "it has the seat once it sits")
	_check((sat.position as Vector3).is_equal_approx(Vector3(2, 0, 1)) and absf(float(sat.facing) - PI / 2) < 0.01, "it sits there, facing out (%s, %s)" % [sat.position, sat.facing])
	var still := EndingScene.compile({"film": true, "cast": {"fallback": "p0"}, "steps": [{"do": "wait", "time": 1.0}, {"do": "move", "who": "carrier", "to": [1, 0, 0], "time": 0.5}]}, _start_at().merged({"rests": {"carrier": {"rest": &"sit", "on": seat}}}))
	sat = EndingScene.state(still, 0.5).actors.carrier
	_check(sat.rest == &"sit" and sat.seat == seat and EndingScene.state(still, 0.5).actors.other.seat == {}, "left sitting by one film, it still sits in the next")
	sat = EndingScene.state(still, 1.2).actors.carrier
	_check(sat.rest == &"rest" and sat.seat == {}, "and gets up when it goes somewhere")
	data.steps[1].on = "stool"
	_check(EndingScene.check(data) != "", "nobody sits on what is not there")
	var parts := {}
	for file: String in DirAccess.get_files_at("res://content/story/"):
		var story: Variant = load("res://content/story/" + file).get_script_constant_map().get("DATA", {}) if file.ends_with(".gd") else {}
		for stage: String in (story.get("props", {}) if story is Dictionary else {}):
			for spec: Dictionary in story.props[stage]: parts[str(spec.get("name", ""))] = str(spec.get("part", ""))
	for file: String in DirAccess.get_files_at("res://content/endings/"):
		if not file.ends_with(".gd"): continue
		var film: Dictionary = load("res://content/endings/" + file).get_script_constant_map().get("DATA", {})
		for step: Dictionary in film.get("steps", []):
			if str(step.get("do", "")) != "pose" or not step.has("on"): continue
			_check(StoryBits.SEATS.has(parts.get(str(film.props[step.on].get("node", "")), "")), "%s: somebody sits on %s, a seat" % [file, step.on])

## A stretch of another scene goes in where its "scene" step stands, with the props it needs, and that scene stays as it is.
func _borrows() -> void:
	var other: Dictionary = _data("fog_marsh")
	var length: int = other.steps.size()
	var from: Dictionary = {"do": "mark", "id": "pump_on"}
	var until: Dictionary = {"do": "mark", "id": "pump_off"}
	var own := {"shape": "sphere", "size": [1, 1], "at": [0, 0, 0]}
	var data := {"cast": {"fallback": "p0"}, "props": {"tank": own}, "steps": [{"do": "wait", "time": 1.0}, {"do": "scene", "of": "fog_marsh", "from": from, "until": until}, {"do": "wait", "time": 2.0}]}
	var made := EndingScene.whole(data)
	var stretch: Array = other.steps.slice(other.steps.find(from), other.steps.find(until))
	_check(made.steps == [data.steps[0]] + stretch + [data.steps[2]], "A borrowed stretch goes where its step stands, from its first to before its last")
	_check(made.props.tank == own and made.props.rocket == other.props.rocket, "It brings the props this scene has none of")
	_check(data.steps.size() == 3 and other.steps.size() == length and EndingScene.whole(other) == other, "and neither scene is changed")
	var spared := data.duplicate(true)
	spared.steps[1] = {"do": "scene", "of": "fog_marsh", "without": ["tank", "rocket"]}
	spared.props = {}
	var left := EndingScene.whole(spared)
	_check(not left.props.has("rocket") and left.steps.all(func(step: Dictionary) -> bool: return str(step.get("id", "")) not in ["tank", "rocket"]), "A stretch can leave props out, with their steps")
	_check(EndingScene.check({"cast": {"fallback": "p0"}, "steps": data.steps}).is_empty(), "A scene with one is a scene")
	for gone: Dictionary in [{"of": "nothing", "from": from}, {"of": "fog_marsh", "from": {"do": "mark", "id": "gone"}}, {"of": "fog_marsh", "from": until, "until": from}]:
		_check(not EndingScene.check({"cast": {"fallback": "p0"}, "steps": [{"do": "scene"}.merged(gone)]}).is_empty(), "A stretch that isn't there is refused: %s" % [gone])

## state() is a function of t alone; the events between two times are each fired once.
func _timeline() -> void:
	for name: String in SCENES:
		var compiled := EndingScene.compile(_data(name), _start_at())
		var duration := float(compiled.duration)
		_check(duration > 5.0 and duration < EndingScene.LONGEST, "%s lasts a short scene: %.1f s" % [name, duration])
		for pattern: Array in PATTERNS:
			var fired: Array = []
			var t := 0.0
			var before := -1.0
			var index := 0
			while t < duration:
				t = minf(duration, t + float(pattern[index % pattern.size()]))
				index += 1
				fired.append_array(EndingScene.events_between(compiled, before, t))
				before = t
			_check(fired == compiled.events, "%s fires every event once, in order, at %s" % [name, pattern])
		_check(EndingScene.state(compiled, duration * 0.37) == EndingScene.state(EndingScene.compile(_data(name), _start_at()), duration * 0.37), "%s's state is the same each time it is worked out" % name)

## A prop that tilts, sways, squashes and bends its path: its lean and stretch are closed-form, a rider takes them round the parent's origin,
## and a pose may ask for sparkles.
func _poses() -> void:
	var data := {"cast": {"holds": "pipsport", "fallback": "p0"}, "origin": "pips", "props": {
		"a": {"shape": "box", "size": [1, 1, 1], "at": [0, 0, 0]},
		"b": {"shape": "box", "size": [1, 1, 1], "at": [0, 2, 0], "ride": "a"},
		"c": {"shape": "box", "size": [1, 1, 1], "at": [3, 0, 0]},
		"d": {"shape": "box", "size": [1, 1, 1], "scale": 0.8, "at": [0, 3, 0], "ride": "b"}},
		"steps": [{"do": "prop", "id": "a", "tilt": [0, 30], "squash": 0.5, "turn": 90.0, "scale": 0.25, "time": 1.0, "ease": "linear"},
			{"do": "prop", "id": "c", "to": [3, 0, 4], "bend": [2, 0, 0], "time": 1.0, "ease": "linear"},
			{"do": "pose", "who": "carrier", "sparkle": true}, {"do": "wait", "time": 1.0}]}
	_check(EndingScene.check(data).is_empty(), "tilt, squash, bend and sparkle are valid")
	var compiled := EndingScene.compile(data, _start_at())
	var now := EndingScene.state(compiled, 1.0)
	_check(now.props.a.posed and now.props.b.posed and not now.props.c.posed, "a tilted prop and its rider are posed")
	_check(is_equal_approx((now.props.a.stretch as Vector3).y, 0.5) and is_equal_approx((now.props.b.stretch as Vector3).y, 0.5), "a squash presses the rider too")
	_check((now.props.b.position as Vector3).distance_to((now.props.a.position as Vector3)) < 2.0, "the squashed, leaning rider sits nearer its parent")
	# A prop that shrinks as it flies off (the Fog Marsh rocket) takes what rides it along at the same share of its size, through a chain.
	_check(is_equal_approx(float(now.props.b.scale), 0.25) and is_equal_approx(float(now.props.d.scale), 0.2), "a rider shrinks with its parent, a rider's rider too: %.3f, %.3f" % [float(now.props.b.scale), float(now.props.d.scale)])
	_check((now.props.d.position as Vector3).distance_to((now.props.b.position as Vector3)) < 0.5, "and sits as near it as it shrank")
	var mid := EndingScene.state(compiled, 0.5)
	_check(absf((mid.props.c.position as Vector3).x - 3.0 - 2.0) < 0.01, "a bend bulges the path sideways at its middle")
	_check(EndingScene.state(compiled, 0.5) == mid, "a pose is the same each time it is worked out")
	_check(not EndingScene.events_between(compiled, -1.0, 2.0).filter(func(e: Dictionary) -> bool: return e.kind == "sparkle").is_empty(), "a sparkle pose makes an event")
	var bad := data.duplicate(true)
	bad.steps[0].squash = 0.0
	_check(not EndingScene.check(bad).is_empty(), "a squash of zero is refused")

func _start_at() -> Dictionary:
	return {"carrier": Vector3(1, 0, 0), "other": Vector3(-1, 0, 0.5), "origin": Vector3(0, 0, 0.25), "camera": Vector3.ZERO, "camera_size": 12.0}

## The carrier is the pipsport's holder in the final snapshot, else the fallback.
func _cast() -> void:
	var data := _data("the_falls")
	_check(EndingScene.cast(data, {"players": {"p0": {"carrying": ""}, "p1": {"carrying": "pipsport"}}}) == {"carrier": "p1", "other": "p0"}, "Teal carrying the pipsport is the one who slips")
	_check(EndingScene.cast(data, {"players": {"p0": {"carrying": "pipsport"}, "p1": {"carrying": ""}}}) == {"carrier": "p0", "other": "p1"}, "Gold carrying it is the one who slips")
	_check(EndingScene.cast(data, {}) == {"carrier": "p0", "other": "p1"}, "With no pipsport held, the fallback slot carries")
	var apart := {"cast": {"fallback": "left"}, "steps": [{"do": "move", "who": "carrier", "to": "home", "by": [-1, 0, 0], "time": 1.0}, {"do": "move", "who": "other", "to": "home", "by": [1, 0, 0], "time": 1.0}, {"do": "wait", "time": 1.0}]}
	_check(EndingScene.cast(apart, {"players": {"p0": {"x": 50, "z": 0}, "p1": {"x": -50, "z": 0}}}) == {"carrier": "p1", "other": "p0"}, "Sent one each way, the pip on the left is the first")
	var went := EndingScene.compile(apart, _start_at())
	_check(EndingScene.position_of(went, "carrier", 1.0).is_equal_approx(_start_at().carrier + Vector3.LEFT), "A move may be told from where the pip stood")
	_check(EndingScene.check(apart).is_empty() and not EndingScene.check({"cast": {"fallback": "p0"}, "steps": [{"do": "move", "who": "carrier", "to": [0, 0, 0], "by": [1, 0, 0]}]}).is_empty(), "and only from there")

func _world() -> Dictionary:
	var level := Registry.definition(KEY)
	var world: Node3D = Registry.world_script(KEY).new()
	root.add_child(world)
	world.reduced_motion = true
	world.load_level(level)
	var stage: Dictionary = level.stages[0]
	world.show_stage(stage)
	var checkpoint := Catalog.initial_checkpoint(level)
	world.present_history(checkpoint)
	var sim := Simulation.new()
	_check(sim.reset(level, str(stage.id), checkpoint), "Tide's first stage starts for the scene's world")
	world.present(sim.snapshot(), true)
	world.set_process(true)
	return {"world": world, "sim": sim}

func _player(setup: Dictionary, data: Dictionary, skippable: bool) -> Node:
	var player: Node = EndingPlayer.new()
	player.skippable = skippable
	root.add_child(player)
	player.set_process(false)
	_check(player.start(setup.world, data, setup.sim.snapshot()), "The scene starts in Tide's world")
	return player

func _done(setup: Dictionary, player: Node) -> void:
	player.free()
	_check(setup.world.is_processing() and not setup.world.camera_exploration.manual, "A scene freed mid-play still hands the world back")
	setup.world.present(setup.sim.snapshot(), true)

## At every frame rate the pips stand where state(t) puts them, and they end
## in the same places.
func _frame_rates(setup: Dictionary, name: String) -> void:
	var data := _data(name)
	var ends: Array = []
	for pattern: Array in PATTERNS:
		var player := _player(setup, data, false)
		var exact := true
		var index := 0
		while player.playing:
			if player.holding(): player.answer()
			player.advance(float(pattern[index % pattern.size()]))
			index += 1
			if not player.playing: break
			var now := EndingScene.state(player.compiled, player.t)
			for role: String in EndingScene.ROLES:
				var actor: Node3D = setup.world.actors[player.slots[role]]
				if not setup.world.to_local(actor.global_position).is_equal_approx(now.actors[role].position): exact = false
		_check(exact, "%s puts the pips where the timeline says on every frame at %s" % [name, pattern])
		ends.append(_end_places(player))
		_done(setup, player)
	_check(ends[0] == ends[1] and ends[1] == ends[2], "%s ends the same at 30, 60 and uneven frame rates" % name)

func _end_places(player: Node) -> Array:
	var now := EndingScene.state(player.compiled, player.duration())
	return [now.actors.carrier.position.snapped(Vector3.ONE * 0.0001), now.actors.other.position.snapped(Vector3.ONE * 0.0001), now.camera.center.snapped(Vector3.ONE * 0.0001)]

## The goal's need sign (kit/goal_needs.gd) is away while a scene plays, and back after it.
func _need_sign(setup: Dictionary) -> void:
	var sign := Node3D.new()
	sign.name = "GoalNeedSign"
	setup.world.add_child(sign)
	var player := _player(setup, _data("fog_marsh"), false)
	_check(not sign.visible, "No need sign stands in front of a scene")
	_done(setup, player)
	_check(sign.visible, "The sign is back once the scene is gone")
	sign.free()

## A long frame moves a scene on by at most a tenth of a second.
func _long_frame(setup: Dictionary) -> void:
	var player := _player(setup, _data("fog_marsh"), false)
	player.set_process(true)
	player._process(30.0)
	_check(player.playing and is_equal_approx(player.t, EndingPlayer.LONGEST_FRAME), "A hitch never jumps a must-watch scene to its end")
	_done(setup, player)

## A must-watch scene refuses a skip and holds taps; a seen one skips to the
## very end it would have played to.
func _skips(setup: Dictionary, name: String) -> void:
	var data := _data(name)
	var player := _player(setup, data, false)
	var results: Array = []
	player.finished.connect(func(watched: bool) -> void: results.append(watched))
	player.advance(0.5)
	_check(not player.skip() and player.playing, "%s cannot be skipped the first time" % name)
	_check(player._skip_button == null, "%s has no Skip button the first time" % name)
	_done(setup, player)
	player = _player(setup, data, true)
	player.finished.connect(func(watched: bool) -> void: results.append(watched))
	player.advance(0.5)
	_check(player.skip() and not player.playing and results == [true], "A seen %s skips, and counts as watched" % name)
	var skipped := {}
	for role: String in EndingScene.ROLES: skipped[role] = setup.world.to_local(setup.world.actors[player.slots[role]].global_position)
	var end := EndingScene.state(player.compiled, player.duration())
	_check(skipped.carrier.is_equal_approx(end.actors.carrier.position) and skipped.other.is_equal_approx(end.actors.other.position), "A skipped %s ends where it plays to" % name)
	_done(setup, player)

## A hold stops the scene's clock for a one-button prompt: a tap plays on, a
## window that runs out plays the miss steps and goes back to the hold, the
## pip that is not asked acts by itself, and a skip ends at the stop.
func _hold(setup: Dictionary) -> void:
	var data := {"cast": {"fallback": "p0"}, "props": {"ring": {"shape": "ring", "size": [0.3], "alpha": 0.0}, "seat": {"shape": "outline", "style": "pipsport"}},
		"steps": [{"do": "move", "who": "carrier", "to": [1, 0, 0], "time": 1.0}, {"do": "wait", "time": 1.0}, {"do": "mark", "id": "ready"}, {"do": "hold", "id": "jump", "window": 2.0, "miss": "miss"},
			{"do": "move", "who": "carrier", "to": [2, 0, 0], "time": 1.0}, {"do": "wait", "time": 1.0}, {"do": "stop"},
			{"do": "mark", "id": "miss"}, {"do": "restore", "id": "ready"}, {"do": "move", "who": "carrier", "to": [1, 0, 1], "time": 0.5}, {"do": "wait", "time": 0.5}, {"do": "fail"}]}
	_check(EndingScene.check(data).is_empty(), "a scene with a hold checks: %s" % EndingScene.check(data))
	_check(not EndingScene.check({"cast": {"fallback": "p0"}, "steps": [{"do": "hold", "id": "a", "window": 1.0, "miss": "gone"}]}).is_empty(), "a hold names a miss mark that exists")
	var player := _prompted(setup, data, true)
	var fell: Array = []
	var ended: Array = []
	player.failed.connect(func(slot: String) -> void: fell.append(slot))
	player.finished.connect(func(watched: bool) -> void: ended.append(watched))
	player.advance(1.05)
	_check(player.holding() and is_equal_approx(player.t, 1.0), "the clock stops at the hold")
	player.advance(1.0)
	_check(player.holding() and is_equal_approx(player.t, 1.0) and player._jump.visible, "it waits there with the pill up")
	player.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	player.advance(5.0)
	_check(player.holding() and player.playing, "the window does not run while the app has no focus")
	player.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	player.advance(1.1)
	_check(not player.holding() and player.playing and not player._jump.visible and is_equal_approx(player.t, 2.0), "a window that runs out plays the miss, the pill gone")
	var back := 0
	while player.playing and back < 40:
		player.advance(0.1)
		back += 1
	_check(not player.playing and not player.holding() and fell == [player.slots.carrier] and ended.is_empty(), "the miss plays out and fails, once, naming the pip that fell, and the scene is not finished")
	_check(setup.world.is_processing(), "a failed scene hands the world back")
	player.free()
	setup.world.present(setup.sim.snapshot(), true)
	player = _prompted(setup, data, true)
	player.advance(1.05)
	_check(player.answer() and not player.holding(), "a tap answers the hold")
	player.advance(0.5)
	_check(player.t > 1.0 and player.t < 2.0 and player.playing, "play goes on from the hold")
	player.advance(1.0)
	_check(not player.playing, "it ends at the stop, not at the miss steps")
	player.free()
	setup.world.present(setup.sim.snapshot(), true)
	player = _prompted(setup, data, false)
	player.advance(1.05)
	_check(player.holding() and not player._jump.visible, "a pip that is not asked has no pill")
	for step in range(30): player.advance(0.1)
	_check(player.t > 1.0 and not player.holding(), "and acts by itself")
	player.free()
	setup.world.present(setup.sim.snapshot(), true)

## A walk takes the time its path needs at its speed from wherever the pip
## starts, a rider keeps its offset from the prop it rides on, a pip can go
## indoors, a prop's scale eases, and a cloud builds and fades as one prop.
func _walk_ride(setup: Dictionary) -> void:
	var data := {"cast": {"fallback": "p0"}, "props": {"a": {"shape": "box", "size": [0.2, 0.2, 0.2], "at": [0, 0, 0]},
		"b": {"shape": "cloud", "size": [0.5], "count": 4, "spread": [1.0, 0.5, 1.0], "at": [0, 1, 0], "ride": "a", "alpha": 0.8}},
		"steps": [{"do": "walk", "who": "carrier", "via": [[3, 0, 0]], "to": [3, 0, 4], "speed": 2.0}, {"do": "pose", "who": "carrier", "hidden": true},
			{"do": "prop", "id": "a", "to": [0, 5, 0], "scale": 2.0, "time": 1.0}, {"do": "wait", "time": 1.0}]}
	_check(EndingScene.check(data).is_empty(), "a scene with a walk, a rider and a cloud checks: %s" % EndingScene.check(data))
	var compiled := EndingScene.compile(data, _start_at())
	var walk := (Vector2(2.0, 0.25).length() + 4.0) / 2.0
	_check(is_equal_approx(float(compiled.duration), walk + 2.0), "a walk lasts its path over its speed: %.3f s" % float(compiled.duration))
	_check(EndingScene.state(compiled, walk * 0.5).actors.carrier.position.x > 1.0 and EndingScene.position_of(compiled, "carrier", walk).is_equal_approx(Vector3(3, 0, 4.25)), "the pip walks from where it stood to the last point")
	_check(not EndingScene.state(compiled, walk * 0.5).actors.carrier.hidden and EndingScene.state(compiled, walk + 0.5).actors.carrier.hidden, "a pip is hidden from its step on")
	var end := EndingScene.state(compiled, float(compiled.duration))
	_check(end.props.b.position.is_equal_approx(Vector3(0, 7, 0.25)) and is_equal_approx(float(end.props.a.scale), 2.0), "a rider keeps its offset and a prop's scale eases")
	_check(is_equal_approx(float(end.props.b.scale), 2.0) and is_equal_approx(float(EndingScene.state(compiled, walk + 0.5).props.b.scale), float(EndingScene.state(compiled, walk + 0.5).props.a.scale)), "a rider grows with the prop it rides, all the way: %.3f" % float(end.props.b.scale))
	var player := _player(setup, data, false)
	player.advance(0.5)
	_check(player._props.b.visible and player._props.b.get_child_count() == 4 and setup.world.actors[player.slots.carrier].visible, "a cloud is one prop of its puffs, drawn while it has alpha")
	player.advance(walk + 0.5)
	var pip: Node3D = setup.world.actors[player.slots.carrier]
	_check(not pip.visible, "a hidden pip is not drawn")
	_done(setup, player)
	_check(pip.visible, "and is drawn again when the scene ends")
	for bad: Dictionary in [{"do": "walk", "who": "carrier"}, {"do": "walk", "who": "carrier", "to": "there"}, {"do": "walk", "who": "carrier", "to": [0, 0, 0], "speed": 0.0}]:
		_check(not EndingScene.check({"cast": {"fallback": "p0"}, "steps": [bad]}).is_empty(), "a bad walk is refused: %s" % [bad])
	_check(not EndingScene.check({"cast": {"fallback": "p0"}, "props": {"a": {"shape": "box", "size": [1, 1, 1], "ride": "gone"}}, "steps": [{"do": "wait", "time": 1.0}]}).is_empty(), "a rider needs the prop it rides on")
	var two_loop := {"a": {"shape": "box", "size": [1, 1, 1], "ride": "b"}, "b": {"shape": "box", "size": [1, 1, 1], "ride": "a"}}
	var three_loop := {"a": {"shape": "box", "size": [1, 1, 1], "ride": "b"}, "b": {"shape": "box", "size": [1, 1, 1], "ride": "c"}, "c": {"shape": "box", "size": [1, 1, 1], "ride": "a"}}
	for loop: Dictionary in [two_loop, three_loop]:
		var verdict := EndingScene.check({"cast": {"fallback": "p0"}, "props": loop, "steps": [{"do": "wait", "time": 1.0}]})
		_check(verdict == "props ride each other in a loop", "props that ride each other in a loop are refused: %s" % verdict)

## Fog Marsh's pips, sampled every 20 ms from where the level leaves them (the
## goal on the north deck, as metres from the stamp desk), stand only on floor
## (the deck, the bridge, the office, the gangway, the rocket's landing, all
## from the level's own rects) and never inside the desk or the rocket's hull;
## the rocket's landing stands clear of the office with the gangway across.
func _marsh_paths() -> void:
	var data := _data("fog_marsh")
	var rocket: Vector3 = Vector3(data.props.rocket.at[0], data.props.rocket.at[1], data.props.rocket.at[2])
	var size := float(data.props.pad.scale)
	var half := 4.2 * size
	var floor_rects := [Rect2(-1.1, -11.7, 4.5, 5.6), Rect2(0.64, -6.1, 0.96, 2.8), Rect2(-1.1, -3.3, 4.5, 4.2), Rect2(3.1, -3.3, 1.2, 0.9),
		Rect2(rocket.x - half, rocket.z - half, half * 2.0, half * 2.0)]
	_check(rocket.x - half - 3.4 >= 0.3, "the rocket's landing stands clear of the office: %.2f m of water between" % (rocket.x - half - 3.4))
	var hull := 1.26 * size + 0.3 - 0.02
	var compiled := EndingScene.compile(data, {"carrier": Vector3(-0.4, 0, -9.7), "other": Vector3(0.05, 0, -9.25), "origin": Vector3.ZERO, "camera": Vector3.ZERO, "camera_size": 12.0})
	var off_floor := 0
	var inside := 0
	var worst := ""
	var t := 0.0
	while t <= float(compiled.duration):
		var now := EndingScene.state(compiled, t)
		for role: String in EndingScene.ROLES:
			if now.actors[role].hidden: continue
			var at: Vector3 = now.actors[role].position
			var flat := Vector2(at.x, at.z)
			var on_floor := false
			for rect: Rect2 in floor_rects: on_floor = on_floor or rect.grow(0.02).has_point(flat)
			if not on_floor:
				off_floor += 1
				worst = "%s at %.2f s (%.2f, %.2f)" % [role, t, at.x, at.z]
			# Only the hatch lane (the door's width, from its front plane in) is the way in: a pip goes in there, fading.
			var hatch := absf(at.x - rocket.x) < 0.3 and at.z <= rocket.z + 1.35 * size + 0.22
			if flat.length() < 0.6 or (flat.distance_to(Vector2(rocket.x, rocket.z)) < hull and not hatch): 
				inside += 1
				worst = "%s at %.2f s (%.2f, %.2f) in a keep-out" % [role, t, at.x, at.z]
		t += 0.02
	_check(off_floor == 0, "the pips only ever stand on floor: %s" % worst)
	_check(inside == 0, "and never inside the desk or the rocket's hull but at its hatch: %s" % worst)

## A player with its screen layer (and so its Jump pill); `asked` is asked_of.
func _prompted(setup: Dictionary, data: Dictionary, asked: bool) -> Node:
	var overlay := Control.new()
	root.add_child(overlay)
	var player: Node = EndingPlayer.new()
	player.asked_of = {"carrier": asked, "other": asked}
	# No bridge is pulled taut first (the lead), so the holds stand at the times their steps give.
	player.reduced_motion = true
	root.add_child(player)
	player.set_process(false)
	_check(player.start(setup.world, data, setup.sim.snapshot(), overlay), "the prompted scene starts")
	return player

## The world's own frame, camera, pan and zoom come back; the props go.
func _handover(setup: Dictionary) -> void:
	var world: Node3D = setup.world
	var camera: Camera3D = world.camera
	var transform := camera.transform
	var size := camera.size
	var player := _player(setup, _data("the_falls"), true)
	_check(not world.is_processing() and world.camera_exploration.manual, "The scene holds the world's frame and its pan and zoom")
	_check(player._badges.is_empty() or player._badges.all(func(badge: Node3D) -> bool: return not badge.visible), "The pips' role badges are hidden while the scene plays")
	_check(player._root.get_parent() == world and player._root.get_child_count() == _data("the_falls").props.values().filter(func(p: Dictionary) -> bool: return not bool(p.get("standing", false))).size(), "The scene builds its placeholder props when it starts, and none of the level's standing ones")
	player.advance(3.0)
	_check(not camera.transform.is_equal_approx(transform), "The scene moves the world's camera")
	player.stop()
	_check(world.is_processing() and not world.camera_exploration.manual, "The world gets its frame back")
	_check(player._badges.is_empty(), "The role badges come back")
	_check(camera.transform.is_equal_approx(transform) and is_equal_approx(camera.size, size), "The world gets its camera back")
	player.free()
	_check(world.get_node_or_null("EndingScene") == null or world.get_node("EndingScene").is_queued_for_deletion(), "Nothing of the scene stays in the world")

## A missed prompt: the fell-in-the-water card, nothing marked seen or recorded, and its Try again plays the ending over from
## its start (the pips where they started, the first prompt again).
func _flow_miss(setup: Dictionary, host: Host, flow: RefCounted) -> void:
	var seen_before: bool = flow.seen.seen("the-falls")
	var files_before: Array = _files_under(directory)
	var calls: Array = []
	_check(flow.play(func() -> void: calls.append("card")), "the ending plays to be missed")
	var player: Node = flow._player
	var starts: Dictionary = {}
	for role: String in EndingScene.ROLES: starts[role] = setup.world.actors[player.slots[role]].global_position
	var guard := 0
	while flow.playing() and guard < 4000:
		player.advance(0.25)
		if player.holding(): player.advance(float(player._hold.window) + 0.1)
		guard += 1
	_check(not flow.playing() and host.falls.size() == 1 and calls.is_empty(), "a missed prompt shows the fall card, not the finished card")
	_check(host.falls[0].slot == player.slots.carrier or host.falls[0].slot == player.slots.other, "it names the pip that fell")
	_check(flow.seen.seen("the-falls") == seen_before and _files_under(directory) == files_before, "a miss marks and saves nothing")
	host.falls[0].again.call()
	_check(flow.playing() and flow._player.t == 0.0 and calls.is_empty(), "Try again plays the ending from its start")
	var again: Node = flow._player
	var same := true
	for role: String in EndingScene.ROLES:
		if not setup.world.actors[again.slots[role]].global_position.is_equal_approx(starts[role]): same = false
	_check(same, "both pips are back at their start positions")
	again.advance(0.1)
	while flow.playing():
		if flow._player.holding(): flow._player.answer()
		flow._player.advance(0.25)
	_check(calls == ["card"] and host.falls.size() == 1, "a full run of hits after a miss reaches the end and its card")
	host.falls.clear()
	await process_frame

## The files under `path` with their sizes (a miss must not write any).
func _files_under(path: String) -> Array:
	var found: Array = []
	for name: String in DirAccess.get_files_at(path):
		var file := FileAccess.open(path.path_join(name), FileAccess.READ)
		found.append([name, file.get_length() if file != null else -1])
	return found

## Only the Skip button skips, never a tap elsewhere: it sits in the safe area's top right, clear of the Jump card, and a
## must-watch scene has none.
func _skip_button(setup: Dictionary) -> void:
	var falls: Dictionary = _data("the_falls")
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(overlay)
	var player: Node = EndingPlayer.new()
	player.skippable = true
	root.add_child(player)
	player.set_process(false)
	_check(player.start(setup.world, falls, setup.sim.snapshot(), overlay), "a seen scene starts with its layer")
	var results: Array = []
	player.finished.connect(func(watched: bool) -> void: results.append(watched))
	var button: Button = player._skip_button
	_check(button != null and button.is_visible_in_tree(), "a seen scene has a Skip button")
	var safe := Rect2(Vector2.ZERO, Vector2(root.size))
	var box := button.get_global_rect()
	_check(safe.encloses(box) and box.end.x > safe.size.x * 0.75 and box.position.y < 40.0, "it sits at the top right of the screen (%s)" % box)
	var talk := Control.new()
	talk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(talk)
	var own := [TalkCorner.skip(func() -> void: pass), TalkCorner.skip(func() -> void: pass)]
	TalkCorner.stand(talk, own[0], own[1])
	_check(own[1].text == button.text and own[1].get_global_rect().is_equal_approx(box), "a talk's own Skip stands in the same place (%s, %s)" % [own[1].get_global_rect(), box])
	talk.queue_free()
	var taps: Array = []
	for event: InputEvent in [InputEventMouseButton.new(), InputEventScreenTouch.new()]:
		event.pressed = true
		player._layer.gui_input.emit(event)
	player.advance(0.5)
	_check(player.playing and results.is_empty(), "a tap or click anywhere does not skip")
	var guard := 0
	while player.playing and not player.holding() and guard < 4000:
		player.advance(1.0 / 30.0)
		guard += 1
	player.advance(0.5)
	_check(player.holding() and player._jump.visible and not player._jump.get_global_rect().intersects(button.get_global_rect()), "the Jump card never covers the Skip button")
	_check(player._layer.mouse_filter == Control.MOUSE_FILTER_STOP, "taps are still held, so nothing under the scene is pressed")
	button.pressed.emit()
	_check(not player.playing and results == [true], "the Skip button skips, and counts as watched")
	player.free()
	overlay.free()
	setup.world.present(setup.sim.snapshot(), true)

## The flow: a first viewing is a must-watch and is marked seen only when it
## ends; then it skips. Hard runs and chapters without an ending play none.
func _flow(setup: Dictionary) -> void:
	var host := Host.new()
	# The descriptor the chapter screen reads, so a field it drops is caught here.
	host.chapter = Registry.descriptor(host.chapter_key)
	host.world = setup.world
	host.sim = setup.sim
	host.add_child(host.overlay)
	host.add_child(host.hud)
	root.add_child(host)
	var flow: RefCounted = EndingFlow.new(host)
	flow.seen = EndingSeen.new(directory.path_join("seen.json"))
	var calls: Array = []
	# Android Back while the finale is owed leaves it owed: the page holds it, and what was to follow does not run.
	var owing: RefCounted = EndingFlow.new(host)
	owing.seen = EndingSeen.new(directory.path_join("owed.json"))
	owing.owe()
	_check(owing.play(func() -> void: calls.append("card")) and owing.back(), "Back in an owed first viewing")
	_check(host.held == 1 and calls.is_empty() and owing.owed(), "The finale is still owed and nothing went on: %s %s" % [host.held, calls])
	owing.abandon()
	host.mode = "complete"
	await process_frame
	_check(flow.offered(), "A chapter with an ending offers it on its card")
	_check(flow.play_once(func() -> void: calls.append("card")), "A finished chapter plays its ending")
	_check(host.mode == EndingFlow.MODE and not flow._player.skippable, "The first viewing is a must-watch")
	_check(flow.back() and calls == ["card"] and host.mode == "complete" and not flow.seen.seen("the-falls"), "Back ends it at once and shows the card, still unseen")
	await process_frame
	_check(not flow.play_once(func() -> void: calls.append("card")) and calls == ["card"], "A card drawn again does not start the ending by itself again")
	_check(flow.play(func() -> void: calls.append("card")), "The ending plays again from the card")
	while flow.playing():
		if flow._player.holding(): flow._player.answer()
		flow._player.advance(0.25)
	_check(calls == ["card", "card"] and flow.seen.seen("the-falls"), "Watched to the end, it is seen")
	await process_frame
	await _flow_miss(setup, host, flow)
	_check(flow.play(func() -> void: pass) and flow._player.skippable, "A seen ending can be skipped")
	flow._player.skip()
	await process_frame
	host.hard = true
	_check(not flow.offered() and not flow.play(func() -> void: pass), "A hard run plays no ending")
	host.hard = false
	host.chapter = {}
	_check(not flow.offered() and not flow.play(func() -> void: pass), "A chapter without an ending plays none")
	host.free()

func _seen_store() -> void:
	var path := directory.path_join("store.json")
	var store := EndingSeen.new(path)
	_check(store.levels().is_empty(), "No file: nothing seen")
	_check(store.mark("fog-marsh") and store.mark("fog-marsh") and store.levels() == ["fog-marsh"], "A level is kept once")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("not json")
	file.close()
	_check(EndingSeen.new(path).levels().is_empty(), "A broken file reads as nothing seen")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
		print("FAIL: " + message)

## The motion kit's eases and Blender model props (tests/fixtures/models).
func _kit(setup: Dictionary) -> void:
	for ease: String in ["back", "bounce"]:
		_check(absf(EndingScene._eased(ease, 0.0)) < 0.0001 and absf(EndingScene._eased(ease, 1.0) - 1.0) < 0.0001, "%s starts at 0 and ends at 1" % ease)
	var most := 0.0
	var low := 1.0
	var high := 0.0
	for step in range(101):
		most = maxf(most, EndingScene._eased("back", step / 100.0))
		low = minf(low, EndingScene._eased("bounce", step / 100.0))
		high = maxf(high, EndingScene._eased("bounce", step / 100.0))
	_check(most > 1.05, "back runs past the end before it settles: %.3f" % most)
	_check(low >= 0.0 and high <= 1.0001, "bounce stays between start and end")
	var data := {"cast": {"fallback": "p0"},
		"props": {"wheel": {"shape": "model", "model": "res://tests/fixtures/models/kit_sample.glb", "part": "sample_rim",
			"colors": {"wood": "8a6b4e", "metal": "4f5458"}, "at": [0, 1, 0], "scale": 2.0, "alpha": 0.5}},
		"steps": [{"do": "prop", "id": "wheel", "to": [1, 1, 0], "time": 1.0, "ease": "back", "spin": 90}, {"do": "wait", "time": 1.2}]}
	_check(EndingScene.check(data).is_empty(), "a model prop scene checks: %s" % EndingScene.check(data))
	var broken := data.duplicate(true)
	broken.props.wheel.model = "res://tests/fixtures/models/missing.glb"
	_check(not EndingScene.check(broken).is_empty(), "a model prop with no model file is refused")
	var player := _player(setup, data, true)
	var wheel: Variant = player._props.get("wheel")
	# The prop is a plain container (its place, turn and size, and its contact shadow) holding the painted part.
	var wheel_mesh: Variant = (wheel as Node3D).get_child(0) if wheel is Node3D and (wheel as Node3D).get_child_count() > 0 else null
	_check(wheel is Node3D and wheel_mesh is MeshInstance3D and (wheel_mesh as MeshInstance3D).mesh != null, "the model prop is built as its painted part")
	if wheel_mesh is MeshInstance3D:
		_check((wheel as Node3D).scale.is_equal_approx(Vector3.ONE * 2.0), "the model prop stands at its scale")
		_check(((wheel_mesh as MeshInstance3D).material_override as StandardMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "a fading model prop gets its own see-through look")
		var start: Vector3 = (wheel as Node3D).position
		player.advance(1.0)
		var placed: Vector3 = EndingScene.prop_position(player.compiled, "wheel", player.t)
		_check((wheel as Node3D).position.distance_to(placed) < 0.01 and placed.distance_to(start) > 0.9, "the model prop moves like any prop")
	_done(setup, player)
	# A solid prop stays opaque even when a restore branch holds its alpha, so the water tints what stands under it as in the level.
	var solid := {"cast": {"fallback": "p0"},
		"props": {"rock": {"shape": "model", "model": "res://tests/fixtures/models/kit_sample.glb", "part": "sample_rim", "colors": {"wood": "8a6b4e", "metal": "4f5458"}, "at": [0, -0.2, 0]},
			"foam": {"shape": "cylinder", "size": [0.3, 0.01], "color": "ffffff", "at": [0, 0.01, 0], "alpha": 0.3}},
		"steps": [{"do": "mark", "id": "again"}, {"do": "wait", "time": 1.0}, {"do": "stop"}, {"do": "restore", "id": "again"}, {"do": "wait", "time": 0.5}]}
	var solid_player := _player(setup, solid, true)
	_check(((solid_player._props.rock as Node3D).get_child(0) as MeshInstance3D).material_override.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "a solid prop stays opaque beside a restore branch, so the water tints it")
	_check((solid_player._props.foam as MeshInstance3D).material_override.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "a see-through prop still draws see-through")
	_done(setup, solid_player)

## A floating prop's hull foam shows only while it floats and no pip carries it, lies on the surface it settles at (not where it
## started), and it sends no rings.
func _float_foam(setup: Dictionary) -> void:
	var data := {"cast": {"fallback": "p0"},
		"props": {"drop": {"shape": "item", "style": "pipsport", "at": [0, 1.2, 0], "floats": "flat"},
			"held": {"shape": "item", "style": "pipsport", "at": [1, 0.1, 0], "floats": "flat", "afloat": true},
			"hull": {"shape": "model", "model": "res://tests/fixtures/models/kit_sample.glb", "part": "sample_rim", "colors": {"wood": "8a6b4e", "metal": "4f5458"}, "at": [2, 0.1, 0], "floats": "flat", "afloat": true}},
		"steps": [{"do": "prop", "id": "held", "follow": "carrier"}, {"do": "prop", "id": "drop", "to": [0, 0.2, 0], "time": 0.5, "ease": "in"}, {"do": "wait", "time": 0.5},
			{"do": "prop", "id": "drop", "afloat": true}, {"do": "wait", "time": 1.0}]}
	_check(EndingScene.check(data).is_empty(), "a floating scene checks: %s" % EndingScene.check(data))
	var player := _player(setup, data, true)
	var hull_foam: RefCounted = player._hull_foam.get("hull")
	_check(hull_foam != null, "a prop afloat from the start has its hull foam")
	if hull_foam != null:
		player.advance(0.25)
		_check(player._hull_foam.get("drop") == null, "a prop in the air, not yet afloat, has no foam")
		_check(player._hull_foam.get("held") == null, "a prop a pip carries has no foam, though it floats once put down")
		_check(is_equal_approx(hull_foam.shown[0], 1.0), "a prop afloat and carried by none shows its foam")
		player.advance(1.25)
		var drop_foam: RefCounted = player._hull_foam.get("drop")
		var node: Node3D = player._props.drop
		var origin: Vector3 = player.compiled.origin_point
		var surface := origin.y + 0.2 + 0.03 + WaterlineFoam.FOAM_LIFT
		_check(is_equal_approx(drop_foam.shown[0], 1.0) and absf(node.position.y + drop_foam.at[0].y * node.scale.y - surface) < 0.002, "a dropped prop's foam lies on the surface it settled at, not where it started (%.3f)" % (node.position.y + drop_foam.at[0].y * node.scale.y - surface))
		var waters: Variant = setup.world.get("waters")
		if waters != null:
			for source: Array in waters.look._sources: _check(source[0] not in player._props.values(), "a float's foam is all it draws on the water: no rings")
	_done(setup, player)

## A tracking camera, a framed one and a shake.
## A walk takes the pip from wherever it stands to the point at its own pace,
## through its via points, in its walking animation, and the scene goes on once
## it has arrived (unless it walks together with what follows).
func _walk() -> void:
	var walking := {"cast": {"fallback": "p0"}, "steps": [
		{"do": "walk", "who": "other", "to": [-1, 0, 3], "speed": 1.2, "together": true},
		{"do": "walk", "who": "carrier", "to": [4, 0, 0], "via": [[1, 0, 2]]},
		{"do": "move", "who": "carrier", "to": [0, 0, 0], "time": 1.0}]}
	_check(EndingScene.check(walking).is_empty(), "a walk checks: %s" % EndingScene.check(walking))
	var begin := _start_at()
	var compiled := EndingScene.compile(walking, begin)
	var leg := (Vector3(0, 0, 0.25) + Vector3(1, 0, 2)).distance_to(begin.carrier) / EndingScene.WALK_SPEED
	var full := leg + Vector3(1, 0, 2).distance_to(Vector3(4, 0, 0)) / EndingScene.WALK_SPEED
	_check(EndingScene.position_of(compiled, "carrier", leg * 0.999).distance_to(begin.origin + Vector3(1, 0, 2)) < 0.05, "a walk goes through its via point")
	_check(EndingScene.position_of(compiled, "carrier", full + 0.001).is_equal_approx(begin.origin + Vector3(4, 0, 0)) and not EndingScene.state(compiled, full * 0.5).actors.carrier.carried, "a walk arrives on its point and walks, not glides")
	var other: Dictionary = EndingScene.state(compiled, 0.5).actors.other
	_check(other.position.distance_to(begin.other) > 0.5 and other.position.distance_to(begin.other) < 0.7 and not other.carried, "a walk's speed is metres a second")
	var next_at := EndingScene.position_of(compiled, "carrier", full + 0.5)
	_check(next_at.distance_to(begin.origin + Vector3(4, 0, 0)) > 0.5, "the cursor waits for a walk, so the next step starts when it arrived")
	_check(float(compiled.duration) >= full + 1.0 and EndingScene.position_of(compiled, "other", 1.0).distance_to(begin.other) > 1.0, "a together walk lets the scene go on while it walks")
	var bad := walking.duplicate(true)
	bad.steps[1].speed = 0.0
	_check(not EndingScene.check(bad).is_empty(), "a walk with no pace is refused")
	bad.steps[1].speed = 2.0
	bad.steps[1].via = [[1, 0]]
	_check(not EndingScene.check(bad).is_empty(), "a walk's bad via point is refused")
	# A hopping walk and a carried move face the way they travel, whatever frame rate plays them.
	var hopping := {"cast": {"fallback": "p0"}, "steps": [
		{"do": "walk", "who": "carrier", "to": [-3, 0, 0], "hop": 0.1},
		{"do": "move", "who": "carrier", "to": [-3, 0, 4], "time": 1.0, "arc": 0.3, "carried": true}]}
	var hopped := EndingScene.compile(hopping, begin)
	var aim: Vector3 = begin.origin + Vector3(-3, 0, 0) - (begin.carrier as Vector3)
	var west: Variant = EndingScene.state(hopped, 0.2).actors.carrier.facing
	_check(west != null and absf(angle_difference(float(west), atan2(aim.x, aim.z))) < 0.01, "a hop faces the way it goes")
	var run_end := float(hopped.duration)
	var south: Variant = EndingScene.state(hopped, run_end - 0.5).actors.carrier.facing
	_check(south != null and absf(angle_difference(float(south), 0.0)) < 0.01, "a carried move faces the way it goes")

## The Falls' ending, played from the lookout's far side: no pip is ever inside
## one of its rocks, the raft keeps clear of every rock and of the falls' own
## rock, from the start to the end of every branch, and the scene finishes
## where the play left the pips (so nothing jumps when the world takes over).
func _falls_clearance() -> void:
	var data := _data("the_falls")
	var begin := {"carrier": Vector3(-10.1, 0.4, 2.5), "other": Vector3(-9.5, 0.4, 3.3), "origin": Vector3.ZERO, "camera": Vector3.ZERO, "camera_size": 12.0}
	var compiled := EndingScene.compile(data, begin)
	var rocks: Array = []
	for id: String in data.props:
		var spec: Dictionary = data.props[id]
		if id.begins_with("rock_"):
			var scale := float(spec.scale)
			rocks.append({"id": id, "at": EndingScene._point(spec.at), "radius": (0.5375 if "rock_big" in str(spec.part) else 0.28) * scale, "top": float(spec.at[1]) + 0.16 * scale})
	_check(rocks.size() >= 6, "the Falls' ending stands rocks in the pool")
	var inside := 0
	var crowded := 0
	var cliff := 0
	var dropped := 0
	var t := 0.0
	while t <= float(compiled.duration):
		for role: String in EndingScene.ROLES:
			var pip := EndingScene.position_of(compiled, role, t)
			for rock: Dictionary in rocks:
				if Vector2(pip.x - rock.at.x, pip.z - rock.at.z).length() < float(rock.radius) * 0.92 and pip.y < float(rock.top) - 0.04: inside += 1
		var raft := EndingScene.prop_position(compiled, "raft", t)
		for rock: Dictionary in rocks:
			if Vector2(raft.x - rock.at.x, raft.z - rock.at.z).length() < float(rock.radius) + 0.5: crowded += 1
		if raft.z - 0.45 < 1.1 + 0.5: cliff += 1
		t += 0.05
	_check(inside == 0, "no pip clips into a rock in the Falls' ending (%d samples)" % inside)
	_check(crowded == 0, "the raft never overlaps a rock (%d samples)" % crowded)
	_check(cliff == 0, "the raft keeps clear of the falls' rock (%d samples)" % cliff)
	for role: String in EndingScene.ROLES:
		_check(EndingScene.position_of(compiled, role, float(compiled.stop)).is_equal_approx(begin[role]), "the Falls' ending sends %s back to where the play left it" % role)

func _camera(setup: Dictionary) -> void:
	var tracking := {"cast": {"fallback": "p0"}, "steps": [
		{"do": "camera", "who": "carrier", "track": true, "size": 6.0, "time": 0.5}, {"do": "move", "who": "carrier", "to": [4, 0, 0], "time": 2.0},
		{"do": "wait", "time": 2.0}, {"do": "camera", "at": [0, 0, 0], "size": 6.0, "time": 1.0}, {"do": "wait", "time": 1.0}]}
	_check(EndingScene.check(tracking).is_empty(), "a tracking camera checks: %s" % EndingScene.check(tracking))
	var tracked := EndingScene.compile(tracking, _start_at())
	var mid := EndingScene.state(tracked, 1.2)
	_check(mid.camera.center.is_equal_approx(EndingScene.position_of(tracked, "carrier", 1.2)) and mid.camera.center.distance_to(_start_at().carrier) > 0.5, "a tracking camera follows its pip as it moves")
	var handed: Vector3 = EndingScene.state(tracked, 2.0).camera.center
	_check(handed.is_equal_approx(EndingScene.position_of(tracked, "carrier", 2.0)) and EndingScene.state(tracked, 2.001).camera.center.distance_to(handed) < 0.01, "the next camera step starts where the track left off")
	var aimed := tracking.duplicate(true)
	aimed.steps[0].erase("track")
	_check(EndingScene.state(EndingScene.compile(aimed, _start_at()), 1.2).camera.center.is_equal_approx(_start_at().carrier), "without track the camera stays where the pip stood")
	var framing := {"cast": {"fallback": "p0"}, "steps": [{"do": "camera", "frame": ["carrier", "other"], "margin": 0.5, "time": 1.0}, {"do": "wait", "time": 1.0}]}
	_check(EndingScene.check(framing).is_empty(), "a framing camera checks: %s" % EndingScene.check(framing))
	var apart := _start_at()
	apart.carrier = Vector3(6, 0, 0)
	apart.other = Vector3(-6, 0, 2)
	# The game's own angle, then a level's lower one (Fog Marsh's): a frame fits what that camera sees.
	var angles := [ViewFit.CAMERA_FROM, Vector3(6, 12, 20)]
	for aspect: float in [4.0 / 3.0, 20.0 / 9.0, 4.0 / 3.0 + 1.0]:
		var angle: Vector3 = angles[0] if aspect < 2.0 else angles[1]
		var axes := EndingScene.view_axes(0.0, angle)
		apart.aspect = aspect
		apart.view = angle
		var framed := EndingScene.compile(framing, apart)
		var end := EndingScene.state(framed, float(framed.duration))
		var high := ViewFit.fit(float(end.camera.size), aspect) * 0.5
		var wide := high * aspect
		var inside := true
		var most := Vector2.ZERO
		for role: String in EndingScene.ROLES:
			for lift: float in [0.0, EndingScene.FOLLOW_LIFT]:
				var away: Vector3 = apart[role] + Vector3.UP * lift - end.camera.center
				var flat := Vector2(absf(axes.x.dot(away)), absf(axes.y.dot(away)))
				most = Vector2(maxf(most.x, flat.x), maxf(most.y, flat.y))
				if flat.x > wide - 0.5 + 0.001 or flat.y > high - 0.5 + 0.001: inside = false
		_check(inside, "a frame keeps both pips and its margin on screen at %.2f" % aspect)
		_check(absf(most.x - (wide - 0.5)) < 0.001 or absf(most.y - (high - 0.5)) < 0.001, "a frame is snug on its tighter side at %.2f" % aspect)
	var shaking := {"cast": {"fallback": "p0"}, "steps": [{"do": "shake", "amount": 2.0, "for": 0.6}]}
	_check(EndingScene.check(shaking).is_empty(), "a shake checks: %s" % EndingScene.check(shaking))
	var shook := EndingScene.compile(shaking, _start_at())
	_check(is_equal_approx(float(shook.duration), 0.6), "a scene lasts until its shake ends")
	_check(EndingScene.state(shook, 0.3).camera.shake != Vector2.ZERO and EndingScene.state(shook, 0.6).camera.shake == Vector2.ZERO, "a shake sways while it runs and is gone when its time ends")
	_check(EndingScene.state(shook, 0.3).camera.shake.is_equal_approx(BigChange.offset(0.3, 0.6) * 2.0), "a shake is the big change's, times its amount")
	shaking.steps.append({"do": "wait", "time": 1.0})
	var camera: Camera3D = setup.world.camera
	# The world's frame is paused, yet the space behind it follows the scene's camera.
	var sky: ShaderMaterial = setup.world.environment.sky.sky_material
	var follow := _player(setup, tracking, true)
	var opening: Vector2 = sky.get_shader_parameter(Backdrop.PARALLAX)
	follow.advance(1.2)
	var followed: Vector2 = sky.get_shader_parameter(Backdrop.PARALLAX)
	_check(followed.is_equal_approx(Backdrop.pan_shift(camera)) and not followed.is_equal_approx(opening), "the space backdrop moves with an ending's camera")
	_done(setup, follow)
	var places: Array = []
	for setting: Array in [[false, true, [0.3]], [false, true, [0.1, 0.1, 0.1]], [true, true, [0.3]], [false, false, [0.3]], [false, true, [0.3, 0.4]]]:
		setup.world.big_change_shake = setting[1]
		var player := _player(setup, shaking, true)
		player.reduced_motion = setting[0]
		for step: float in setting[2]: player.advance(step)
		var now := EndingScene.state(player.compiled, player.t)
		places.append(camera.position.distance_to(now.camera.center + ViewFit.CAMERA_FROM))
		_done(setup, player)
	setup.world.big_change_shake = true
	_check(places[0] > 0.001 and absf(places[0] - places[1]) < 0.0001, "a shake sways the view the same at any frame rate")
	_check(places[2] < 0.0001 and places[3] < 0.0001, "Reduce motion or Haptics off keeps the view still")
	_check(places[4] < 0.0001, "the view is still once the shake ends")
	for bad: Dictionary in [{"do": "camera", "track": true, "size": 5.0}, {"do": "camera", "frame": []}, {"do": "camera", "frame": ["nobody"]}, {"do": "camera", "frame": [[1, 2]]},
			{"do": "camera", "frame": ["carrier"], "margin": -1.0}, {"do": "camera", "frame": ["carrier"], "who": "other"}, {"do": "shake", "amount": 0.0, "for": 0.5},
			{"do": "shake", "for": 0.0}, {"do": "shake", "for": 5.0}]:
		_check(not EndingScene.check({"cast": {"fallback": "p0"}, "steps": [bad, {"do": "wait", "time": 1.0}]}).is_empty(), "a bad step is refused: %s" % bad)

## Letterbox bars, a colour wash and a slow camera circle.
func _screen(setup: Dictionary) -> void:
	var data := {"cast": {"fallback": "p0"}, "steps": [
		{"do": "bars", "show": true, "time": 0.5}, {"do": "tint", "color": "ffcc88", "alpha": 0.4, "time": 0.5},
		{"do": "camera", "at": [0, 0, 0], "size": 8.0, "time": 1.0, "orbit": 30}, {"do": "wait", "time": 1.0},
		{"do": "bars", "show": false, "time": 0.5}, {"do": "tint", "color": "000000", "alpha": 1.0, "time": 0.5}, {"do": "wait", "time": 0.5}]}
	_check(EndingScene.check(data).is_empty(), "a scene with bars, a tint and an orbit checks: %s" % EndingScene.check(data))
	var compiled := EndingScene.compile(data, _start_at())
	var mid := EndingScene.state(compiled, 0.25)
	var held := EndingScene.state(compiled, 0.9)
	var end := EndingScene.state(compiled, float(compiled.duration))
	_check(float(mid.screen.bars) > 0.1 and float(mid.screen.bars) < 0.9 and is_equal_approx(float(held.screen.bars), 1.0) and is_equal_approx(float(end.screen.bars), 0.0), "the bars slide in, stay, then slide out")
	_check(is_equal_approx(float(held.screen.tint_alpha), 0.4) and held.screen.tint == Color("ffcc88") and is_equal_approx(float(end.screen.tint_alpha), 1.0) and end.screen.tint == Color.BLACK, "the tint washes warm, then fades to black")
	_check(float(held.camera.orbit) > 25.0 and is_equal_approx(float(end.camera.orbit), 30.0) and float(mid.camera.orbit) > 0.0, "the camera circles 30 degrees and stays turned")
	var homing := {"cast": {"fallback": "p0"}, "steps": [{"do": "camera", "at": [1, 0, 1], "size": 4.0, "time": 1.0, "orbit": 40}, {"do": "wait", "time": 1.0}, {"do": "camera", "home": true, "time": 1.0}, {"do": "wait", "time": 1.0}]}
	_check(EndingScene.check(homing).is_empty(), "a camera going home checks: %s" % EndingScene.check(homing))
	var homed := EndingScene.compile(homing, _start_at())
	var back := EndingScene.state(homed, float(homed.duration))
	var away := EndingScene.state(homed, 1.0)
	_check(back.camera.center == _start_at().camera and is_equal_approx(float(back.camera.size), float(_start_at().camera_size)) and is_equal_approx(float(back.camera.orbit), 0.0), "the camera glides home: the game's own view, unturned")
	_check(float(away.camera.orbit) > 30.0 and float(away.camera.size) < 5.0, "it was away before it went home")
	var low := EndingScene.compile({"cast": {"fallback": "p0"}, "steps": [{"do": "camera", "at": [1, 0, 1], "size": 4.0, "time": 1.0, "tilt": 30}, {"do": "wait", "time": 1.0}, {"do": "camera", "home": true, "time": 1.0}, {"do": "wait", "time": 1.0}]}, _start_at())
	var game := Vector3(3, 13, 10)
	var lower := EndingScene.view_from(game, 0.0, float(EndingScene.state(low, 1.0).camera.tilt))
	_check(is_equal_approx(lower.length(), game.length()) and is_equal_approx(rad_to_deg(game.angle_to(lower)), 30.0) and lower.y < game.y, "a tilt brings the view 30 degrees down, as far off as before")
	_check(is_zero_approx(float(EndingScene.state(low, float(low.duration)).camera.tilt)), "home takes the tilt off again")
	for bad: Dictionary in [{"do": "bars", "time": 0.5}, {"do": "tint", "color": "nope", "alpha": 0.5}, {"do": "tint", "color": "ffffff", "alpha": 2.0}]:
		_check(not EndingScene.check({"cast": {"fallback": "p0"}, "steps": [bad, {"do": "wait", "time": 1.0}]}).is_empty(), "a bad %s step is refused" % bad.do)
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(overlay)
	var player: Node = EndingPlayer.new()
	player.skippable = true
	root.add_child(player)
	player.set_process(false)
	_check(player.start(setup.world, data, setup.sim.snapshot(), overlay), "the screen scene starts")
	player.advance(1.0)
	var top: ColorRect = player._bars[0]
	_check(top.visible and is_equal_approx(top.anchor_bottom, player.BAR_SHARE), "the top bar covers its share of the screen")
	_check(player._tint.visible and is_equal_approx(player._tint.color.a, 0.4), "the wash is drawn at its alpha")
	_done(setup, player)
	overlay.free()
