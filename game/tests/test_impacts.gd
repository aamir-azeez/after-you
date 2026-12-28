extends SceneTree
## How moments land (presentation/kit/impacts.gd), in one place for every level: the named impacts, the
## events they answer, how distance, a memory, Haptics, Reduce motion and a pause change them, the view's
## cap, that nothing runs or allocates nodes at rest, and that every chapter's world lands its crossings
## and its goal with no code of its own.
const Registry = preload("res://services/chapter_registry.gd")
const Feel = preload("res://tests/space/feel.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const Impacts = preload("res://presentation/kit/impacts.gd")
const BigChange = preload("res://presentation/kit/big_change.gd")
const ControlFeels = preload("res://presentation/control_feels.gd")
const FRAME := 1.0 / 60.0
var checks := 0
var failures := 0
var buzzes: Array = []

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_tables()
	_falloff()
	_owns()
	var world := await _world("first-steps@2")
	_plain_impact(world)
	_strengths(world)
	_settings(world)
	_events(world)
	_jumps(world)
	_end_sounds(world)
	_rest(world)
	world.get_parent().free()
	await _every_chapter()
	print("IMPACTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _tables() -> void:
	for name: StringName in Impacts.FEELS:
		var feel: Dictionary = Impacts.FEELS[name]
		_check(_peak(feel) <= float(BigChange.SHAKE.most) and float(feel.seconds) <= 1.0 and int(feel.ms) <= 50 and float(feel.amplitude) <= 0.5, "%s stays small and quick" % name)
	_check(float(BigChange.SHAKE.most) <= _peak(Impacts.FEELS.slam) * 1.01, "Impacts close together sway no more than one slam: %s" % _peak(Impacts.FEELS.slam))
	_check(Impacts.FEELS.soft.shake < Impacts.FEELS.thud.shake and Impacts.FEELS.thud.shake < Impacts.FEELS.slam.shake, "A slam is more than a thud, a thud more than a soft one")
	for event: String in Impacts.EVENTS:
		var row: Dictionary = Impacts.EVENTS[event]
		_check(Impacts.FEELS.has(row.feel) and str(row.at) in ["item", "pip", "live", "victim", "friend"] and float(row.strength) > 0.0 and float(row.strength) <= 1.0, "%s lands as a named impact" % event)

## The most one impact of `feel` sways the view at full strength (view heights).
func _peak(feel: Dictionary) -> float:
	var most := 0.0
	for seed in 16:
		for step in 500: most = maxf(most, BigChange.kick(float(step) * 0.001, float(feel.seconds), float(feel.shake), seed).length())
	return most

func _falloff() -> void:
	_check(Impacts.share(0.0, 0.2) == 1.0 and Impacts.share(Impacts.NEAR, 0.2) == 1.0, "In the middle of the view an impact is whole")
	_check(is_equal_approx(Impacts.share(Impacts.FAR, 0.2), 0.2) and is_equal_approx(Impacts.share(99.0, 0.0), 0.0), "Far off only its far share is left")
	var last := 1.0
	for step in range(40):
		var now := Impacts.share(float(step) * 0.05, 0.0)
		_check(now <= last, "An impact never grows with distance")
		last = now

func _owns() -> void:
	var feels := ControlFeels.new()
	var beside := {"tick": 100, "players": {"p0": {"ghost": true}, "p1": {"x": 0, "z": 0}}, "active_slot": "p1", "events": []}
	_check(not feels.owns(beside), "A piece that moves while the live pip did nothing is the memory's")
	_check(feels.owns({"tick": 100, "players": {"p0": {}, "p1": {}}}), "With no memory everything is the live pip's")
	var press := beside.duplicate()
	press.events = ["bell"]
	feels.tick(press, null, {}, true)
	_check(feels.owns(beside), "A piece the live pip just worked is its own")
	beside.tick = 100 + Impacts.OWN_TICKS + 1
	_check(not feels.owns(beside), "and is the memory's again a while later")

func _world(key: String) -> Node3D:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 540)
	root.add_child(viewport)
	var world: Node3D = Registry.world_script(key).new()
	viewport.add_child(world)
	world.set_process(false)
	world.camera_exploration.set_process(false)
	world.configure_camera_exploration(func() -> bool: return true, func(_point: Vector2) -> bool: return true)
	world.big_change_haptic = func(ms: int, amplitude: float) -> void: buzzes.append([ms, amplitude])
	world.load_level(Registry.definition(key))
	world.present(_start(key), true)
	await process_frame
	_settle(world)
	return world

func _start(key: String) -> Dictionary:
	var level := Registry.definition(key)
	var sim: RefCounted = Registry.simulation_script(key).new()
	Registry.reset_simulation(sim, key, level, str(level.stages[0].id), Registry.initial_checkpoint(key), {}, "a")
	return sim.snapshot()

## Until nothing is due, shaking, puffing or giving.
func _settle(world: Node3D) -> void:
	for _frame in range(600):
		if not world.impacts.moving() and not world.camera_exploration.shaking(): break
		world.impacts.advance(FRAME)
		world.camera_exploration._process(FRAME)
	world.camera_exploration.restore_frame()
	buzzes.clear()

## One frame; how far the view sways at most over the next half second (view heights).
func _sway(world: Node3D) -> float:
	var most := 0.0
	for _frame in range(30):
		world.impacts.advance(FRAME)
		world.camera_exploration._process(FRAME)
		most = maxf(most, world.camera_exploration._sway().length())
	return most

func _middle(world: Node3D) -> Vector3:
	return world.actors.p0.global_position

func _puffs(world: Node3D) -> int:
	return world.impacts._puffs.filter(func(puff: RefCounted) -> bool: return puff.busy and puff.root.visible and puff.root.get_parent() == world.terrain).size()

func _plain_impact(world: Node3D) -> void:
	var at := _middle(world)
	world.camera.global_position += at - world.camera.global_position + world.camera.global_basis.z * 20.0
	var body := Node3D.new()
	world.terrain.add_child(body)
	world.impacts.play(&"slam", at, 1.0, {"body": [body], "seed": 3})
	_check(buzzes.is_empty() and not world.camera_exploration.shaking(), "An impact waits for the frame")
	world.impacts.advance(FRAME)
	_check(buzzes == [[28, 0.5]] and world.camera_exploration.shaking() and _puffs(world) == 1, "One call shakes, buzzes and puffs: %s, %d" % [buzzes, _puffs(world)])
	world.impacts.advance(FRAME)
	_check(body.scale.y < 1.0 and body.scale.x > 1.0, "and the body gives: %s" % body.scale)
	_settle(world)
	_check(body.scale == Vector3.ONE and _puffs(world) == 0, "It settles where it was")
	# Taken up in the middle of it, its holder's size stands.
	world.impacts.play(&"slam", at, 1.0, {"body": [body]})
	world.impacts.advance(FRAME)
	world.impacts.advance(FRAME)
	body.scale = Vector3.ONE * 0.7
	_settle(world)
	_check(body.scale == Vector3.ONE * 0.7, "A thing picked up as it gives keeps its holder's size")
	body.free()
	# However many land, the view stays under its cap and the puffs few.
	var before: int = world.terrain.get_child_count()
	for index in range(12): world.impacts.play(&"slam", at, 1.0, {"seed": index})
	world.impacts.advance(FRAME)
	_check(buzzes.size() == 1, "A frame buzzes once")
	_check(_puffs(world) <= Impacts.PUFFS, "Few puffs show at once")
	var most := _sway(world)
	_check(most > 0.0 and most <= float(BigChange.SHAKE.most) * 1.0001, "Shakes never stack past the cap: %s" % most)
	_settle(world)
	_check(world.terrain.get_child_count() <= before + Impacts.PUFFS, "The puffs are kept and played again")

func _strengths(world: Node3D) -> void:
	var at := _middle(world)
	var sways := {}
	for name: String in ["own", "memory", "watched", "far"]:
		world.impacts.note({"players": {"p0": {"ghost": name == "memory"}, "p1": {}}}, true, name == "watched")
		world.impacts.play(&"soft", at + (world.camera.global_basis.x * world.camera.size * 3.0 if name == "far" else Vector3.ZERO), 1.0, {"slot": "p0", "seed": 5})
		sways[name] = _sway(world)
		_settle(world)
	_check(sways.own > 0.0 and is_equal_approx(sways.memory, sways.own * Impacts.MEMORY) and is_equal_approx(sways.watched, sways.memory), "A memory's impact is weaker than yours: %s" % sways)
	_check(sways.far == 0.0, "A small one far off screen is not felt")
	# A piece that moved in the tick is settled by note().
	var pieces: Array = []
	for own: bool in [true, false]:
		world.note_big_change("drawbridge", 0.2, "bridge", 1, "", 0.0, [at])
		world.impacts.note({"players": {}}, own)
		pieces.append(_sway(world))
		_settle(world)
	_check(is_equal_approx(pieces[1], pieces[0] * Impacts.MEMORY), "A piece the memory moved lands weaker: %s" % [pieces])
	world.impacts.note({}, true)

func _settings(world: Node3D) -> void:
	var at := _middle(world)
	world.big_change_shake = false
	world.impacts.play(&"slam", at)
	_check(_sway(world) == 0.0, "With Haptics off nothing shakes")
	world.big_change_shake = true
	_settle(world)
	world.reduced_motion = true
	world.impacts.play(&"slam", at, 1.0, {"body": [world.actors.p0]})
	_check(_sway(world) == 0.0 and buzzes.size() == 1 and world.actors.p0.landing_squash() == 0.0, "Reduce motion takes the shake and the squash, not the buzz")
	world.reduced_motion = false
	_settle(world)
	# A pause (the view neither explored nor running) stops a shake at once.
	var rig: Node = world.camera_exploration
	world.impacts.play(&"slam", at)
	world.impacts.advance(FRAME)
	_check(rig.shaking(), "It shakes")
	rig.active = func() -> bool: return false
	rig._process(FRAME)
	_check(not rig.shaking() and not rig.takes_kicks(), "A pause stops the shake")
	world.impacts.play(&"slam", at)
	world.impacts.advance(FRAME)
	_check(not rig.shaking() and buzzes.size() == 1, "and nothing lands under a card")
	# A fall's own beat is not explored, but it still sways, off the world's own frame.
	rig.running = func() -> bool: return true
	var framed: Vector3 = world.camera.position
	world.impacts.play(&"slam", at, 1.0, {"seed": 3})
	world.impacts.advance(FRAME)
	rig._process(0.03)
	_check(world.camera.position != framed, "A fall's beat still sways the view")
	rig.restore_frame()
	_check(world.camera.position == framed, "and gives it back exactly")
	rig.running = Callable()
	rig.active = func() -> bool: return true
	_settle(world)
	world.impacts.begin(true)
	world.impacts.play(&"slam", at)
	world.impacts.advance(FRAME)
	_check(not rig.shaking(), "Placing things (a retry, a seek) lands nothing")
	_settle(world)

## A big piece's end sounds by the weight that shakes, one a frame, the heaviest; a pip's feeling sounds as it starts.
func _end_sounds(world: Node3D) -> void:
	var heard: Array = []
	var hear := func(cue: String, _variant: int, _at: Variant) -> void: heard.append(cue)
	world.sounded.connect(hear)
	for gain: float in [BigChange.SLAM_HEFT - 0.1, BigChange.SLAM_HEFT]:
		world.impacts.big_change("gate", "probe", 1, gain, 0.0, [])
		_settle(world)
	_check(heard == ["end_soft", "end_heavy"], "A light piece ends softly, a heavy one heavily: %s" % [heard])
	heard.clear()
	world.big_change_shake = false
	for gain: float in [1.0, 0.3, 0.3]: world.impacts.big_change("gate", "probe", 1, gain, 0.0, [])
	_settle(world)
	_check(heard == ["end_heavy"], "Ends in one frame are one sound, shaking or not: %s" % [heard])
	world.big_change_shake = true
	heard.clear()
	for line in 2: world.actors.p0.feel("mad", 1.0, true, true)
	world.actors.p0.feel("startled", 1.0, true, true)
	_check(heard == ["feel_mad", "feel_startled"], "A feeling sounds once as it starts: %s" % [heard])
	world.sounded.disconnect(hear)

func _events(world: Node3D) -> void:
	var state := {"active_slot": "p0", "players": {"p0": {"height": 0}, "p1": {"height": 0}}, "events": ["drop"]}
	world.impacts.note(state, true)
	_check(world.impacts._due.size() == 1 and world.impacts._due[0].feel == &"thud", "A drop lands as a thud")
	world.impacts.advance(FRAME)
	_check(buzzes.size() == 1, "and buzzes")
	_settle(world)
	world.impacts.note(state, true, false, true)
	world.impacts.advance(FRAME)
	_check(buzzes.is_empty(), "unless the tick's press or cue buzzes already")
	_settle(world)
	world._cheer("")
	world.impacts.note({"players": state.players, "events": []}, true, false, true)
	world.impacts.advance(FRAME)
	_check(buzzes.is_empty() and world.camera_exploration.shaking(), "The goal's own buzz is not cut off by the cheer")
	_settle(world)
	state.events = ["bridge_opened:x", "swing_creak:y", "chat:p0:1", "item_put:z", "lever"]
	world.impacts.note(state, true)
	_check(world.impacts._due.is_empty(), "Small things land nothing of their own")

## Low gravity's events (core/physical/low_gravity.gd): a landing and one on the friend's head.
func _jumps(world: Node3D) -> void:
	# What the rules add to a snapshot's player, from them, so a renamed key fails here.
	var said: Dictionary = LowGravity.landing(Feel.scene({"target": "friend"}, Feel.MID, Vector2.RIGHT).sim, "p1")
	var still := said.merged({"height": 0})
	var up := {"active_slot": "p0", "players": {"p0": said.merged({"height": 60, "air": [4]}), "p1": still}, "events": []}
	var down := {"active_slot": "p0", "players": {"p0": still, "p1": still}, "events": ["landed:p0"]}
	world.impacts.note(up, true)
	world.impacts.note(down, true)
	_check(world.impacts._due.size() == 1 and world.impacts._due[0].feel == &"soft", "A jump lands softly")
	# As its feet come down where it is drawn, a tick on.
	world.impacts.advance(Impacts.TICK)
	_check(_puffs(world) == 1 and world.actors.p0.landing_squash() > 0.0 and not world.camera_exploration.shaking() and buzzes.is_empty(), "with dust and a squash, no shake and no buzz: %d puffs, squash %s, shaking %s, %s" % [_puffs(world), world.actors.p0.landing_squash(), world.camera_exploration.shaking(), buzzes])
	_settle(world)
	world.impacts.note({"active_slot": "p0", "players": up.players, "events": ["jump:p0", "leapt:p0"]}, true)
	world.impacts.advance(FRAME)
	_check(_puffs(world) == 1 and not world.camera_exploration.shaking() and buzzes.is_empty(), "A press puffs dust as it leaves the ground, and nothing else")
	_settle(world)
	up.players.p0.height = 320
	world.impacts.note(up, true)
	world.impacts.note(down, true)
	_check(world.impacts._due.size() == 1 and world.impacts._due[0].feel == &"thud", "A long way down is a thud")
	_settle(world)
	down.events = ["landed:p0", "on_head:p0"]
	world.impacts.note(up, true)
	world.impacts.note(down, true)
	var due: Array = world.impacts._due
	_check(due.size() == 2 and due[0].extra.dust == false and due[1].extra.body == [world.actors.p1], "On the friend's head the friend gives and no dust flies")
	_settle(world)
	world.impacts.note(up, true)
	world.impacts.note({"active_slot": "p0", "players": up.players, "events": ["boosted:p0"]}, true)
	_check(world.impacts._due.size() == 1 and world.impacts._due[0].feel == &"thud" and world.impacts._due[0].extra.body == [world.actors.p1], "A jump off a friend in the air pushes the friend down: %s" % [world.impacts._due])
	_settle(world)

func _rest(world: Node3D) -> void:
	var puff := Impacts.AbilityFx.kept_dust(world.terrain, Vector3.ZERO, 0.5, false)
	_check(puff.root.get_children().all(func(dot: Node3D) -> bool: return dot.scale.x < 0.5), "A new puff's first frame is already small")
	puff.root.free()
	_check(not world.impacts.moving(), "At rest nothing runs")
	var nodes: int = world.get_tree().get_node_count()
	for _tick in range(30): world.impacts.note({"players": {"p0": {}, "p1": {}}, "events": []}, true)
	_check(not world.impacts.moving() and world.get_tree().get_node_count() == nodes, "Ticks with no event leave it at rest")
	world.impacts.play(&"slam", _middle(world))
	world.impacts.advance(FRAME)
	world.impacts._puffs.filter(func(puff: RefCounted) -> bool: return puff.busy)[0].root.free()
	_settle(world)
	_check(not world.impacts.moving(), "A puff freed with its stage stops too")

## Every chapter: its first crossing opening lands at its end, and its goal is a cheer.
func _every_chapter() -> void:
	for key: String in Registry.keys():
		var world := await _world(key)
		var state := _start(key)
		var moved := false
		for id: String in state.get("bridges", {}):
			if moved or bool(state.bridges[id]) or not (world.crossing_pieces.has(id)): continue
			moved = true
			var open := state.duplicate(true)
			open.bridges[id] = true
			world.present(open)
			var end: Array = world.impacts._due.filter(func(entry: Dictionary) -> bool: return entry.feel in [&"thud", &"slam"])
			_check(end.size() >= 1 and end[0].left > 0.0 and end[0].points.size() == 2, "%s: crossing %s lands at its banks when it gets there" % [key, id])
		_settle(world)
		var done := state.duplicate(true)
		done.complete = true
		done.objective_done = true
		world.present(done)
		_check(world.impacts._due.any(func(entry: Dictionary) -> bool: return entry.feel == &"cheer" and entry.points.size() == 2), "%s: both pips home is a cheer" % key)
		world.present(done)
		_check(world.impacts._due.filter(func(entry: Dictionary) -> bool: return entry.feel == &"cheer").size() == 1, "%s: once" % key)
		world.present(state, true)
		world.present(done, true)
		_check(world.impacts._due.is_empty(), "%s: a finish only placed is no cheer" % key)
		world.get_parent().free()
		await process_frame

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
