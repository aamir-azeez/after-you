extends SceneTree
## Turn of the Tide @3: each control, worked through the real simulation and the real world,
## moves what it moves over seconds, never in a single tick. Frames of 1/60 s are stepped through
## the world's own _process, and the ramp's angle and drum, the sluice pools' water height and
## the stones' wet sheen, and the crossings the line lever and the bollard pad open are
## sampled every tick: the measured durations are printed (MOTION lines) and no tick may
## jump more than a small step. Every winch's chain ends on the eye of what it hauls in every
## pose, the sluice's plank rises, the shut jetty lies wholly under its water and the bollard
## step's pad rides the step, and their chains' eyes go down with them, under the lip.
const World = preload("res://presentation/tide_world.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const KEY := "turn-of-the-tide@3"
const FRAME := 1.0 / 60.0
## The most a crossing's parts may move between two ticks (m).
const STEP_MAX := 0.06
var checks := 0
var failures := 0
var level: Dictionary
var start: Dictionary

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	level = Registry.definition(KEY)
	start = Registry.initial_checkpoint(KEY)
	await _winch()
	await _sluice()
	await _line()
	await _bollard_pad()
	await _chains()
	await _sunk_whole()
	print("TIDE CONTROL MOTION: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A world standing at `before`, then shown `after` and stepped for `seconds`; `sample` is called
## with the world each tick (and once before the first).
func _drive(before: Dictionary, after: Dictionary, seconds: float, sample: Callable) -> Node3D:
	var world: Node3D = World.new()
	root.add_child(world)
	world.reduced_motion = true
	world.set_process(false)
	world.load_level(level)
	await world.show_stage(level.stages[0])
	world.present_history(start)
	world.present(before, true)
	world.reduced_motion = false
	world.present(after)
	sample.call(world)
	for _tick in range(int(ceil(seconds / FRAME))):
		world._process(FRAME)
		sample.call(world)
	return world

func _snapshot(controls: Dictionary, levers: Dictionary, p0: Dictionary) -> Dictionary:
	var opening := start.duplicate(true)
	opening.mechanisms.controls.merge(controls, true)
	var held: Dictionary = opening.mechanisms.get_or_add("levers", {})
	for id: String in levers: held[id] = levers[id]
	if not p0.is_empty(): opening.players.p0 = p0
	var sim := Simulation.new()
	sim.simulation_version = 19
	sim._reset_trusted(level, "set-the-tide", opening, {}, "a")
	for _tick in range(40): sim.step({"move_x": 0.0, "move_z": 0.0, "interact": false})
	return sim.snapshot()

## A series of numbers sampled over the ticks: its biggest step between two ticks, its total
## travel, and the seconds from the first tick it changed to the last.
func _stats(series: Array) -> Dictionary:
	var biggest := 0.0
	var first := -1
	var last := -1
	for index in range(1, series.size()):
		var step := absf(float(series[index]) - float(series[index - 1]))
		biggest = maxf(biggest, step)
		if step > 0.00001:
			if first < 0: first = index
			last = index
	return {"step": biggest, "travel": absf(float(series[series.size() - 1]) - float(series[0])), "seconds": 0.0 if first < 0 else float(last - first + 1) * FRAME}

## Where every part under `node` stands: its position and whether it shows.
func _parts(node: Node) -> Array:
	var found: Array = []
	for each: Node in node.find_children("*", "Node3D", true, false):
		var part := each as Node3D
		found.append([part.global_position, part.visible and part.is_visible_in_tree()])
	return found

## Where the parts of crossing `id`'s piece stand (kit/pieces/taut_bridge.gd).
func _piece_pose(world: Node3D, id: String) -> Array:
	var found: Array = []
	for part: Node3D in world.crossing_pieces[id].moving_parts(): found.append([part.global_position, true])
	return found

## The most any part moved between two poses, and 1 when one appeared or vanished.
func _jump(a: Array, b: Array) -> float:
	var biggest := 0.0
	for index in range(mini(a.size(), b.size())):
		if bool(a[index][1]) != bool(b[index][1]): biggest = maxf(biggest, 1.0)
		elif bool(a[index][1]): biggest = maxf(biggest, (a[index][0] as Vector3).distance_to(b[index][0]))
	return biggest

func _winch() -> void:
	var step := {"x": 256, "z": -512, "height": 96, "surface_id": "wheel-step"}
	var stowed := _snapshot({"tide": "low", "winch": "stowed"}, {}, step)
	var slip := _snapshot({"tide": "low", "winch": "slip"}, {}, step)
	var angle: Array = []
	var drum: Array = []
	var rope_gap: Array = []
	var world := await _drive(stowed, slip, 2.5, func(w: Node3D) -> void:
		var hinge: Node3D = w._ramps.slipway
		angle.append(hinge.rotation.z)
		drum.append((w.terrain.find_child("RampDrum", false, false) as Node3D).rotation.z)
		# The rope always runs from the drum to the cleat on the ramp's lip.
		var rope: Node3D = w.terrain.find_child("RampRope", false, false)
		var lip: Vector3 = hinge.position + hinge.basis * (hinge.get_meta("lip") as Vector3)
		var cleat: Vector3 = (hinge.find_child("RampCleat", false, false) as Node3D).global_position
		var far_end: Vector3 = rope.global_position + rope.basis.z * 0.5
		var near_end: Vector3 = rope.global_position - rope.basis.z * 0.5
		rope_gap.append(maxf(minf(far_end.distance_to(lip), near_end.distance_to(lip)), cleat.distance_to(lip) - 0.06)))
	var a := _stats(angle)
	var d := _stats(drum)
	var g: float = rope_gap.max()
	print("MOTION winch ramp angle: %.2f s, %.2f rad, biggest tick %.4f rad; drum %.2f s, %.2f rad, biggest tick %.4f rad; rope end off the lip by at most %.3f m" % [a.seconds, a.travel, a.step, d.seconds, d.travel, d.step, g])
	_check(a.travel > 0.9 and a.seconds >= 1.0 and a.seconds <= 1.6, "The ramp swings over one to one and a half seconds, not at once (%.2f s)" % a.seconds)
	_check(a.step < 0.04, "The ramp never jumps between two ticks (%.4f rad)" % a.step)
	_check(d.travel > PI and d.step < 0.3, "The drum turns more than half a turn in step with the ramp, smoothly (%.2f rad, tick %.4f)" % [d.travel, d.step])
	_check(absf(float(d.seconds) - float(a.seconds)) < 0.1, "The drum turns for as long as the ramp swings")
	_check(g < 0.05, "The rope stays on the ramp's lip in every pose (%.3f m)" % g)
	world.queue_free()

func _sluice() -> void:
	var held := {"x": 330, "z": -300, "height": 96, "surface_id": "m-quay"}
	var flooded := _snapshot({"tide": "half"}, {"sluice": false}, held)
	var drained := _snapshot({"tide": "half"}, {"sluice": true}, held)
	var pools: Dictionary = {}
	var shown: Dictionary = {}
	var world := await _drive(flooded, drained, 4.0, func(w: Node3D) -> void:
		for pool: Dictionary in w._drain_pools:
			var id := str(pool.node.name)
			if not pools.has(id): pools[id] = {"level": [], "wet": [], "visible": []}
			pools[id].level.append(pool.level)
			pools[id].wet.append(pool.wet)
			pools[id].visible.append(1.0 if pool.node.visible else 0.0))
	_check(not pools.is_empty(), "The sluice has pools over the crossings it holds shut")
	for id: String in pools:
		var level := _stats(pools[id].level)
		var wet := _stats(pools[id].wet)
		var seen: Array = pools[id].visible
		var hidden_at := -1.0
		for index in range(seen.size()):
			if seen[index] < 0.5 and hidden_at < 0.0: hidden_at = float(index) * FRAME
		print("MOTION sluice %s: water falls %.2f s, %.2f m, biggest tick %.4f m; stones dry over %.2f s; water hidden at %.2f s" % [id, level.seconds, level.travel, level.step, wet.seconds, hidden_at])
		_check(level.seconds >= 1.5 and level.step < 0.02, "The sluice drains %s over seconds, not at once (%.2f s, tick %.4f m)" % [id, level.seconds, level.step])
		_check(hidden_at < 0.0 or absf(hidden_at - level.seconds) < 0.1 + FRAME * 3.0, "The water of %s goes only when it has finished draining (%.2f s of %.2f s)" % [id, hidden_at, level.seconds])
		_check(wet.seconds >= 1.5 and wet.step < 0.02, "The stones of %s dry over seconds after the water leaves (%.2f s)" % [id, wet.seconds])
		shown[id] = true
	world.queue_free()

## How a crossing's ropes wind in as its lever or pad is worked: the sag of its deck (m) every tick.
func _winding(id: String, before: Dictionary, after: Dictionary) -> Dictionary:
	var sag: Array = []
	var poses: Array = []
	var world := await _drive(before, after, 3.0, func(w: Node3D) -> void:
		sag.append(w.crossing_pieces[id].sag())
		poses.append(_piece_pose(w, id)))
	var biggest := 0.0
	for index in range(1, poses.size()): biggest = maxf(biggest, _jump(poses[index - 1], poses[index]))
	var found := _stats(sag)
	found.merge({"deck_step": biggest, "world": world})
	return found

func _line() -> void:
	var near := {"x": 400, "z": -455, "height": 96, "surface_id": "m-quay"}
	var found := await _winding("bollard-step", _snapshot({"tide": "high"}, {"line": false}, near), _snapshot({"tide": "high"}, {"line": true}, near))
	print("MOTION line: the bollard step's deck comes up over %.2f s, %.3f m, biggest tick %.4f m" % [found.seconds, found.travel, found.step])
	_check(found.travel > 0.02 and found.seconds >= 0.8 and found.step < 0.02 and found.deck_step < STEP_MAX, "The line lifts the bollard step into place over time, not at once (%.2f s, %.3f m, tick %.4f m)" % [found.seconds, found.travel, found.step])
	found.world.queue_free()

func _bollard_pad() -> void:
	var off := {"x": 330, "z": -300, "height": 96, "surface_id": "m-quay"}
	var on_pad := {"x": 384, "z": -512, "height": 96, "surface_id": "bollard-step"}
	var found := await _winding("jetty-3", _snapshot({"tide": "high"}, {"gangway": true}, off), _snapshot({"tide": "high"}, {"gangway": true}, on_pad))
	print("MOTION bollard pad: the jetty's deck comes up over %.2f s, %.3f m, biggest tick %.4f m" % [found.seconds, found.travel, found.step])
	_check(found.travel > 0.05 and found.seconds >= 0.8 and found.step < 0.02 and found.deck_step < STEP_MAX, "The jetty lets down over time, not at once (%.2f s, %.3f m, tick %.4f m)" % [found.seconds, found.travel, found.step])
	found.world.queue_free()

## Each winch worked from rest to pulled: its chain's last link stays on its eye every tick (the
## eye on the deck it hauls, or on the sluice's plank), and the sluice's plank comes up.
func _chains() -> void:
	var off := {"x": 330, "z": -300, "height": 96, "surface_id": "m-quay"}
	for lever: String in ["sluice", "line", "gangway", "stone-bar"]:
		var gap: Array = []
		var plank: Array = []
		var tide := "high" if lever in ["line", "gangway"] else "half"
		var before := {"sluice": lever == "stone-bar"}
		var after := before.duplicate()
		after[lever] = true
		# Sampled from the first drawn frame on (the snapshot presented before it has not been drawn).
		var drawn := [false]
		var world := await _drive(_snapshot({"tide": tide}, before, off), _snapshot({"tide": tide}, after, off), 2.0, func(w: Node3D) -> void:
			if not drawn[0]:
				drawn[0] = true
				return
			for tie: Dictionary in w._ties:
				if tie.piece != w._lever_pieces[lever]: continue
				var end: Vector3 = tie.piece.root.get_parent().to_global(tie.piece.chain_end())
				gap.append(end.distance_to(tie.eye.global_position))
			if w._sluices.has(lever): plank.append(w._sluices[lever].plank.position.y))
		_check(not gap.is_empty() and gap.max() < 0.01, "The %s winch's chain ends on the eye of what it hauls in every pose (%s m)" % [lever, gap.max() if not gap.is_empty() else -1.0])
		if lever == "sluice":
			var lift := _stats(plank)
			_check(lift.travel > 0.2 and lift.step < 0.02, "The sluice's plank comes up with its winch, smoothly (%.2f m, tick %.4f m)" % [lift.travel, lift.step])
		world.queue_free()

## Shut at high tide, every part of the gangway jetty stands under the harbour's water (no end plank
## or rail out of it), and the bollard step lies let down under the quay with its pad on it.
func _sunk_whole() -> void:
	var off := {"x": 330, "z": -300, "height": 96, "surface_id": "m-quay"}
	var shut := _snapshot({"tide": "high"}, {"gangway": false, "line": false}, off)
	var world := await _drive(shut, shut, 0.1, func(_w: Node3D) -> void: pass)
	var water: float = world.waters.bodies.harbour.position.y
	var highest := -INF
	for mesh: Node in world._decks["jetty-3"].find_children("*", "MeshInstance3D", true, false):
		var part := mesh as MeshInstance3D
		if not part.is_visible_in_tree() or part.mesh == null: continue
		highest = maxf(highest, (part.global_transform * part.get_aabb()).end.y)
	_check(highest < water, "The shut gangway jetty lies wholly under the water, rails and all (top %.2f m, water %.2f m)" % [highest, water])
	var pad: RefCounted = world.pad_pieces["bollard-pad"]
	_check(world.crossing_pieces["bollard-step"].sag() > 0.2 and absf(pad.root.global_position.y - (0.96 - world.crossing_pieces["bollard-step"].sag())) < 0.01, "The shut bollard step lies let down under the quay, its pad on it (%.2f m)" % pad.root.global_position.y)
	for tie: Dictionary in world._ties:
		if tie.piece != world._lever_pieces["line"] and tie.piece != world._lever_pieces["gangway"]: continue
		var lip: Vector3 = tie.lip
		_check(lip != Vector3.INF and tie.eye.global_position.y < lip.y - 0.15, "A let down deck's chain eye goes down with it, under the lip its chain runs over (eye %.2f m, lip %.2f m)" % [tie.eye.global_position.y, lip.y])
	world.queue_free()

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
