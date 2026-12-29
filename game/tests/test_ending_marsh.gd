extends SceneTree
## The Fog Marsh ending's fixes, and the shared ending code behind them:
## - the bridges the pips walk are pulled taut before they set off (a slack
##   crossing on the route; no pip has moved until every one is taut);
## - an item keeps the size it is carried at, held and put down (the pipsport
##   and a wide raft), and a scene may not scale an item;
## - nothing is made visible mid-scene: the rocket and its landing are there
##   from the first frame, and a pip fades into the rocket before it goes;
## - the hatch shuts to exactly 0 (a turn is an angle, not a spin's drift);
## - the rocket shrinks into the sky whole, every part and its flame with it;
## - the pips walk, no hops, in the walk to the rocket;
## - the gangway meets the office deck and the landing flush;
## - the Falls' Jump prompt (the one shared prompt of every tap moment) is one big
##   button centred on the screen that stays up for its whole window;
## - a pip turns to where it goes on a hopping walk, as it does on a plain one.
const SoundCues = preload("res://services/sound_cues.gd")
const EndingScene = preload("res://services/ending_scene.gd")
const EndingPlayer = preload("res://presentation/ending_player.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const EndingCrossings = preload("res://presentation/ending_crossings.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const BridgeTops = preload("res://tests/bridge_tops.gd")
const KEY := "fog-marsh@1"

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var data: Dictionary = load("res://content/endings/fog_marsh.gd").DATA
	_scene_rules(data)
	_rocket_cues()
	_item_rules()
	var setup := _world()
	_bridges(setup, data)
	_items(setup, data)
	_flush(setup, data)
	_shadows(setup, data)
	_climb_view(setup, data)
	_fuel_timing(data)
	_fuel_motes(setup, data)
	await _prompt(setup)
	_facing(setup)
	setup.world.free()
	print("ENDING MARSH: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## The rocket is loud on cues of its own: the endings that share its clips keep their levels.
func _rocket_cues() -> void:
	for clip: String in ["ignite", "liftoff"]:
		var own: Dictionary = SoundCues.CUES["ending_rocket_" + clip]
		var shared: Dictionary = SoundCues.CUES["ending_" + clip]
		_check(own.clip == shared.clip and float(own.db) > float(shared.db), "the rocket's %s is louder than the shared cue" % clip)
	_check(SoundCues.CUES.ending_ignite.db == -3.0 and SoundCues.CUES.ending_liftoff.db == -1.0, "the shared cues keep their levels")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
		print("FAIL: " + message)

func _start_at() -> Dictionary:
	return {"carrier": Vector3(-0.4, 0, -9.7), "other": Vector3(0.05, 0, -9.25), "origin": Vector3.ZERO, "camera": Vector3.ZERO, "camera_size": 12.0}

## What the scene file itself promises, from its timeline alone.
func _scene_rules(data: Dictionary) -> void:
	var compiled := EndingScene.compile(data, _start_at())
	# Nothing is made visible mid-scene: every prop is shown from the first frame, and one that fades in rises from 0.
	for id: String in compiled.props:
		_check(compiled.props[id].shows.size() == 1 and compiled.props[id].shows[0][1], "%s is there from the start, never shown mid-scene" % id)
	var was := {}
	var popped: Array = []
	var t := 0.0
	while t <= float(compiled.duration):
		var now := EndingScene.state(compiled, t)
		for id: String in now.props:
			var seen: bool = now.props[id].shown and float(now.props[id].alpha) > 0.0
			if seen and not was.get(id, seen) and float(now.props[id].alpha) > 0.25: popped.append("%s at %.2f s" % [id, t])
			was[id] = seen
		t += 0.02
	_check(popped.is_empty(), "no prop appears at more than a quarter strength: %s" % [popped])
	# A pip goes into the rocket by fading to nothing, then hides: it is never hidden while it can still be seen.
	for role: String in EndingScene.ROLES:
		var hidden_at := -1.0
		t = 0.0
		while t <= float(compiled.duration):
			var now := EndingScene.state(compiled, t)
			if now.actors[role].hidden and hidden_at < 0.0:
				hidden_at = t
				_check(float(now.actors[role].alpha) < 0.01, "the %s is faded out (%.3f) when it goes into the rocket at %.2f s" % [role, now.actors[role].alpha, t])
			t += 0.02
		_check(hidden_at > 0.0, "the %s goes into the rocket" % role)
	# The hatch opens wide and shuts to exactly its built angle.
	var widest := 0.0
	t = 0.0
	while t <= float(compiled.duration):
		widest = maxf(widest, absf(float(EndingScene.state(compiled, t).props.door.spin)))
		t += 0.02
	_check(widest > deg_to_rad(100.0), "the hatch opens wide: %.1f degrees" % rad_to_deg(widest))
	_check(is_zero_approx(float(EndingScene.state(compiled, float(compiled.duration)).props.door.spin)), "the hatch is fully shut at the end: %.3f degrees" % rad_to_deg(float(EndingScene.state(compiled, float(compiled.duration)).props.door.spin)))
	var shut_after := -1.0
	for step: Dictionary in data.steps:
		if str(step.get("do", "")) == "prop" and str(step.get("id", "")) == "door" and is_zero_approx(float(step.get("turn", 1.0))): shut_after = 0.0
	_check(shut_after == 0.0, "the hatch is shut by a turn back to 0, not a spin")
	# The rocket flies off whole and at its built size (the camera is close and floats in front of it, so it must not shrink): its fins,
	# hatch, windows, beacon and gauge keep their built share of its size all the way, and its flame stays as built.
	var riders: Array = []
	for id: String in data.props:
		if str(data.props[id].get("ride", "")) == "rocket": riders.append(id)
	_check(riders.size() >= 6, "the rocket's parts ride it: %s" % [riders])
	var off_size: Array = []
	var shrank := false
	var flame_shrank := false
	var liftoff := -1.0
	for event: Dictionary in compiled.events:
		if event.kind == "sound" and event.cue == "ending_rocket_liftoff": liftoff = float(event.at)
	var flat: Array = []
	var last_y := -INF
	var top_y := -INF
	var pad: Array = data.props.rocket.at
	t = 0.0
	while t <= float(compiled.duration):
		var now := EndingScene.state(compiled, t)
		var share := float(now.props.rocket.scale) / float(data.props.rocket.scale)
		if not is_equal_approx(share, 1.0): shrank = true
		for id: String in riders:
			if str(data.props[id].shape) != "model": continue
			var expected := float(data.props[id].scale) * share
			if absf(float(now.props[id].scale) - expected) > 0.001 and off_size.size() < 4: off_size.append("%s %.3f, not %.3f, at %.2f s" % [id, now.props[id].scale, expected, t])
		if t > liftoff and float(now.props.flame_out.alpha) > 0.0 and float(now.props.flame_out.scale) < 0.5 * float(data.props.flame_out.scale): flame_shrank = true
		# Once the engine's shiver has died away (1.4 s into the climb) the path is a straight line up: the same x and z all the way and a
		# height that never drops.
		if t > liftoff + 1.5:
			var at: Vector3 = now.props.rocket.position
			if (absf(at.x - float(pad[0])) > 0.05 or absf(at.z - float(pad[2])) > 0.05) and flat.size() < 4: flat.append("(%.2f, %.2f) at %.2f s" % [at.x, at.z, t])
			if at.y < last_y - 0.001 and flat.size() < 4: flat.append("down to %.2f at %.2f s" % [at.y, t])
			last_y = at.y
			top_y = maxf(top_y, at.y)
		t += 0.02
	_check(liftoff > 0.0 and not shrank, "the rocket keeps its built size from the pad to the sky")
	_check(not flame_shrank, "the flame keeps its size as it flies off")
	_check(off_size.is_empty(), "every part of the rocket keeps its share of the rocket's size: %s" % [off_size])
	_check(flat.is_empty() and top_y > float(pad[1]) + 15.0, "the rocket climbs in a straight vertical line (top %.1f): %s" % [top_y, flat])
	# The pips walk to the rocket and in: no walk of the scene hops.
	for step: Dictionary in data.steps:
		if str(step.get("do", "")) == "walk": _check(not step.has("hop") and not step.has("stride"), "a walk of the marsh ending is a plain walk: %s" % [step])

## The scene refuses what would size an item differently held and put down.
func _item_rules() -> void:
	var base := {"cast": {"fallback": "p0"}, "props": {"box": {"shape": "item", "style": "pipsport"}}, "steps": [{"do": "wait", "time": 1.0}]}
	_check(EndingScene.check(base).is_empty(), "an item prop with no scale is a scene")
	var scaled := base.duplicate(true)
	scaled.props.box.scale = 2.4
	_check(not EndingScene.check(scaled).is_empty(), "an item prop with a scale is refused")
	var stepped := base.duplicate(true)
	stepped.steps.append({"do": "prop", "id": "box", "scale": 2.4, "time": 0.5})
	_check(not EndingScene.check(stepped).is_empty(), "a step that scales an item is refused")
	var faded := {"cast": {"fallback": "p0"}, "props": {}, "steps": [{"do": "pose", "who": "carrier", "fade": 1.5, "time": 0.5}]}
	_check(not EndingScene.check(faded).is_empty(), "a fade past 1 is refused")

## The real Fog Marsh world on its last stage, the pips at the goal on the north deck, every bridge shut.
func _world() -> Dictionary:
	var level := Registry.definition(KEY)
	var world: Node3D = Registry.world_script(KEY).new()
	root.add_child(world)
	world.reduced_motion = true
	world.load_level(level)
	var stage: Dictionary = level.stages[-1]
	world.show_stage(stage)
	var checkpoint := Catalog.initial_checkpoint(level)
	world.present_history(checkpoint)
	return {"world": world, "snapshot": {"players": {"p0": {"carrying": ""}, "p1": {"carrying": "pipsport"}}}}

func _at_goal(world: Node3D) -> void:
	world.actors["p0"].global_position = world.to_global(world._floor_point([11110, -420], "jetty-3"))
	world.actors["p1"].global_position = world.to_global(world._floor_point([11170, -420], "jetty-3"))

func _player(setup: Dictionary, data: Dictionary) -> Node:
	_at_goal(setup.world)
	var player: Node = EndingPlayer.new()
	root.add_child(player)
	player.set_process(false)
	_check(player.start(setup.world, data, setup.snapshot), "the marsh ending starts in its world")
	return player

func _finish(setup: Dictionary, player: Node) -> void:
	player.free()

## The fuelling (the tank's pump, rattle and flow), from the timeline alone: it starts as the fog lifts and the tank is full when the happy
## beat begins; the sight glass drains while the hull's strip fills; the tank shakes a little; the streams show only while it pumps.
func _fuel_timing(data: Dictionary) -> void:
	var compiled := EndingScene.compile(data, _start_at())
	var on := float(compiled.marks.pump_on)
	var off := float(compiled.marks.pump_off)
	_check(absf((off - on) - float(load("res://content/endings/fog_marsh.gd").PUMP_FOR)) < 0.05, "the pump runs PUMP_FOR seconds (%.2f)" % (off - on))
	var level := func(id: String, t: float) -> float: return float(EndingScene.state(compiled, t).props[id].level)
	_check(is_equal_approx(level.call("tank_fluid", on), 1.0) and level.call("tank_fluid", off) < 0.15, "the sight glass starts full and is nearly drained at the end")
	_check(level.call("gauge", on) < 0.1 and level.call("gauge", off) > 0.97, "the hull's strip starts nearly empty and is full at the end")
	_check(level.call("gauge", on + 3.0) < level.call("gauge", on + 6.0) and level.call("tank_fluid", on + 3.0) > level.call("tank_fluid", on + 6.0), "the strip fills and the glass drains steadily")
	var alpha := func(id: String, t: float) -> float: return float(EndingScene.state(compiled, t).props[id].alpha)
	for id: String in ["flow_a", "flow_b", "tank_bubbles"]:
		_check(alpha.call(id, on - 1.0) == 0.0 and alpha.call(id, on + 3.0) > 0.8 and alpha.call(id, off + 1.0) == 0.0, "%s shows only while it pumps" % id)
	_check(alpha.call("tank_burp", on + 3.0) == 0.0 and alpha.call("tank_burp", off + 0.2) > 0.5 and alpha.call("tank_burp", off + 2.0) == 0.0, "the happy burp pops once, when the rocket is full")
	# A small, cute rattle: the tank moves, but never more than a few centimetres while pumping.
	var rest: Vector3 = EndingScene.state(compiled, on - 1.0).props.tank.position
	var most := 0.0
	var t := on
	while t < off:
		most = maxf(most, (EndingScene.state(compiled, t).props.tank.position as Vector3).distance_to(rest))
		t += 0.02
	_check(most > 0.01 and most < 0.06, "the tank rattles a little (%.3f m at most)" % most)
	# What the tank carries shakes with it.
	var moved := (EndingScene.state(compiled, on + 1.0).props.tank_cap.position as Vector3) - (EndingScene.state(compiled, on + 1.0).props.tank.position as Vector3)
	var still := (EndingScene.state(compiled, on - 1.0).props.tank_cap.position as Vector3) - rest
	_check(moved.distance_to(still) < 0.001, "the lid rides the tank, shaking with it")
	_check(absf(float(EndingScene.state(compiled, on + 1.0).props.valve.spin) - float(EndingScene.state(compiled, on + 2.0).props.valve.spin)) > 1.0, "the valve wheel spins while it pumps")
	_check(is_equal_approx(float(EndingScene.state(compiled, off + 1.0).props.valve.spin), float(EndingScene.state(compiled, off + 3.0).props.valve.spin)), "the valve wheel stops when the rocket is full")

## The fluid's colour is the level's own glow; the blobs follow the real hoses and end at their couplings; motes are a pure function of
## the clock (same moment, same place); the player draws them from it and a drained glass keeps bubbles low.
func _fuel_motes(setup: Dictionary, data: Dictionary) -> void:
	var Motes := load("res://presentation/kit/motes.gd")
	var HoseRun := load("res://presentation/kit/hose_run.gd")
	var scene := load("res://content/endings/fog_marsh.gd")
	_check(data.props.tank_fluid.glow_color == HoseRun.FLUID_HEX and data.props.tank.colors.fuel == HoseRun.FLUID_HEX, "the fuel is the marsh's glowing fluid, not a colour of its own")
	var look: ShaderMaterial = HoseRun.fx_look(null)
	_check((look.get_shader_parameter("glow_color") as Color).is_equal_approx(HoseRun.FLUID), "the pipes glow in that same fluid colour")
	for pair: Array in [["flow_a", scene.COLLAR_A, scene.HOSE_A], ["flow_b", scene.COLLAR_B, scene.HOSE_B]]:
		var spec: Dictionary = data.props[pair[0]]
		var prepared: Dictionary = Motes.prepare(spec)
		var last: Vector3 = (prepared.points as PackedVector3Array)[(prepared.points as PackedVector3Array).size() - 1]
		var yaw := Basis(Vector3.UP, deg_to_rad(float(spec.rot[1])))
		var end := Vector3(pair[2][0], pair[2][1], pair[2][2]) + yaw * (last * float(spec.scale))
		var collar := Vector3(pair[1][0], pair[1][1], pair[1][2])
		_check(end.distance_to(collar) < 0.15, "%s ends at its brass coupling (%.3f m off)" % [pair[0], end.distance_to(collar)])
		var first: Dictionary = Motes.place(prepared, 0, 0.0)
		_check(is_zero_approx(float(first.size)), "a blob is born from the nozzle at no size")
		var again: Dictionary = Motes.place(prepared, 0, 3.7)
		_check(again.offset == Motes.place(prepared, 0, 3.7).offset and again.size == Motes.place(prepared, 0, 3.7).size, "a mote is a pure function of the clock")
		var along := 0.0
		for index in range(int(prepared.count)):
			var mote: Dictionary = Motes.place(prepared, index, 1.3)
			along = maxf(along, float((mote.offset as Vector3).x * -1.0))
		_check(along <= absf(float(spec.path[spec.path.size() - 1][0])) + 0.05, "blobs stay on the hose's run")
	var bubbles: Dictionary = Motes.prepare(data.props.tank_bubbles)
	var top := 0.0
	for index in range(int(bubbles.count)):
		for step in range(40):
			top = maxf(top, float((Motes.place(bubbles, index, float(step) * 0.05, 0.3).offset as Vector3).y))
	_check(top <= float(bubbles.height) * 0.3 + 0.001, "bubbles in a drained glass rise only to the fluid")
	_check(is_zero_approx(float(Motes.place(bubbles, 0, 1.0, 0.0).size)), "no fluid, no bubbles")
	_check(Motes.problem({"mode": "path", "size": [0.1], "path": [[0, 0, 0]]}) != "", "a path of one point is refused")
	# The player draws them: sprites appear while it pumps and none before.
	var player := _player(setup, data)
	_check((player._props.flow_a as Node3D).get_child_count() == 4 and (player._props.tank_bubbles as Node3D).get_child_count() == 7, "a motes prop is one sprite a mote")
	var on := float(player.compiled.marks.pump_on)
	while player.playing and player.t < on + 4.0: player.advance(0.5)
	var shown := 0
	for sprite: Node3D in (player._props.flow_a as Node3D).get_children():
		if sprite.visible: shown += 1
	_check(shown > 0 and (player._props.flow_a as Node3D).visible, "blobs are drawn along the hose while it pumps")
	var gauge := player._props.gauge as Node3D
	_check(gauge.scale.y < gauge.scale.x * 0.99 or player.t < on + 0.5, "the hull's strip is drawn lower than full part-way through")
	player.free()

## The rocket rises straight up at its own size and leaves the frame through the top bar, not before the last third of the climb:
## from liftoff until then its foot and beacon stay between the letterbox bars, and once one is out it is above them and stays out.
func _climb_view(setup: Dictionary, data: Dictionary) -> void:
	var player := _player(setup, data)
	var liftoff := -1.0
	for event: Dictionary in player.compiled.events:
		if event.kind == "sound" and event.cue == "ending_rocket_liftoff": liftoff = float(event.at)
	_check(liftoff > 0.0, "the rocket lifts off")
	var camera: Camera3D = setup.world.camera
	var size := Vector2(root.size)
	var band := Rect2(0.0, size.y * EndingPlayer.BAR_SHARE, size.x, size.y * (1.0 - 2.0 * EndingPlayer.BAR_SHARE))
	var out: Array = []
	var gone := {}
	var climb := float(load("res://content/endings/fog_marsh.gd").CLIMB)
	var early: Array = []
	# The beacon (the rocket's top) may go out at about half the climb, its foot not before the last third.
	var stays := {"beacon": 0.4, "rocket": 0.7}
	var built := float(data.props.rocket.scale)
	while player.playing and player.t < liftoff: player.advance(0.5)
	var resized := false
	while player.playing:
		for id: String in ["rocket", "beacon"]:
			var node := player._props[id] as Node3D
			var at := camera.unproject_position(node.global_position)
			if id == "rocket" and player.t > liftoff + 1.5 and not is_equal_approx(node.scale.x, built): resized = true
			if band.has_point(at):
				if gone.has(id) and out.size() < 4: out.append("%s is back in the frame at %.2f s" % [id, player.t])
			else:
				if at.y > band.position.y and out.size() < 4: out.append("%s leaves by the side or bottom, %s at %.2f s" % [id, at, player.t])
				if not gone.has(id) and player.t < liftoff + float(stays[id]) * climb: early.append("%s at %.2f s of %.2f" % [id, player.t - liftoff, climb])
				gone[id] = true
		player.advance(0.1)
	_check(out.is_empty(), "the climbing rocket only ever leaves through the top bar: %s" % [out])
	_check(early.is_empty(), "the camera keeps the rocket in frame long enough: %s" % [early])
	_check(gone.has("rocket") and gone.has("beacon"), "the rocket is out of the top of the frame by the end")
	_check(not resized, "the rocket is drawn at one size all the way up")
	_finish(setup, player)

## Every bridge on the route is pulled taut before a pip moves.
func _bridges(setup: Dictionary, data: Dictionary) -> void:
	var world: Node3D = setup.world
	_at_goal(world)
	var probe := EndingPlayer.new()
	root.add_child(probe)
	var player := _player(setup, data)
	var shut: Array = player._pulled.keys()
	_check("door" in shut, "the door bridge, hung slack at the end of the level, is on the route and pulled: %s" % [shut])
	for id: String in shut: _check(world.crossing_pieces[id].is_open() and world.crossing_pieces[id].progress() < 1.0, "%s starts to be pulled as the scene begins" % id)
	var lead := float(EndingCrossings.lead(shut.size()))
	var start: Array = [world.to_local(world.actors["p0"].global_position), world.to_local(world.actors["p1"].global_position)]
	var moved_early := false
	var cues := 0
	for event: Dictionary in player.compiled.events:
		if event.kind == "sound" and event.cue == "bridge_opened" and is_zero_approx(float(event.at)): cues += 1
	_check(cues == 1, "the bridge's own sound plays once as they are pulled")
	var tick := 1.0 / 30.0
	var taut_at := -1.0
	var first_step := -1.0
	while player.playing and player.t < lead + 0.5:
		player.advance(tick)
		var pulled := true
		for id: String in shut: pulled = pulled and world.crossing_pieces[id].progress() >= 1.0
		if pulled and taut_at < 0.0: taut_at = player.t
		var moved: bool = not world.to_local(world.actors["p0"].global_position).is_equal_approx(start[0]) or not world.to_local(world.actors["p1"].global_position).is_equal_approx(start[1])
		if moved and first_step < 0.0: first_step = player.t
	_check(taut_at > 0.0 and first_step > 0.0 and taut_at <= first_step, "every bridge on the route is taut (%.2f s) before a pip sets off (%.2f s)" % [taut_at, first_step])
	_finish(setup, player)
	probe.free()
	for id: String in shut: _check(not world.crossing_pieces[id].is_open(), "%s hangs slack again once the scene is over" % id)
	# Reduce motion snaps them at once and waits for nothing.
	_at_goal(world)
	var quick := EndingPlayer.new()
	quick.reduced_motion = true
	root.add_child(quick)
	quick.set_process(false)
	quick.start(world, data, setup.snapshot)
	_check(is_zero_approx(float(quick.compiled.camera.moves[0].at)) and world.crossing_pieces["door"].progress() >= 1.0, "under Reduce motion the bridges are taut at once, with no lead")
	_finish(setup, quick)

## An item is the same size carried and put down: the pipsport on the desk, and a raft wider than a carry.
func _items(setup: Dictionary, data: Dictionary) -> void:
	var player := _player(setup, data)
	var compiled: Dictionary = player.compiled
	var carried := -1.0
	var placed := -1.0
	var released := -1.0
	var t := 0.0
	var duration := float(compiled.duration)
	while t < duration and placed < 0.0:
		var state := EndingScene.state(compiled, t)
		var held: Dictionary = state.props.pipsport
		if carried < 0.0 and str(held.carried_by) != "" and t > float(held.carried.since) + 0.5:
			player.t = t
			player._apply(state, 0.0, true)
			carried = (player._props["pipsport"] as Node3D).scale.x
		elif carried > 0.0 and str(held.carried_by) == "":
			if released < 0.0: released = t
			if t > released + 0.8:
				player.t = t
				player._apply(state, 0.0, true)
				placed = (player._props["pipsport"] as Node3D).scale.x
				_check((player._props["mark"] as Node3D).scale.x > 0.0 and is_equal_approx((player._props["mark"] as Node3D).scale.x, float(data.props.mark.scale)), "the print on the placed pipsport keeps its own size (%.2f)" % (player._props["mark"] as Node3D).scale.x)
		t += 0.02
	_check(carried > 0.0 and placed > 0.0 and is_equal_approx(carried, placed), "the pipsport is %.3f carried and %.3f on the desk" % [carried, placed])
	_finish(setup, player)
	# A raft is wider than a pip carries: it is drawn smaller held, and keeps that size put down.
	var raft := {"cast": {"fallback": "p0"}, "props": {"raft": {"shape": "item", "style": "raft", "at": [0, 1, 0]}},
		"steps": [{"do": "prop", "id": "raft", "follow": "carrier"}, {"do": "wait", "time": 1.0}, {"do": "prop", "id": "raft", "follow": ""},
			{"do": "prop", "id": "raft", "to": [1, 0.2, 1], "time": 0.5}, {"do": "wait", "time": 1.0}]}
	_at_goal(setup.world)
	var wide: Node = EndingPlayer.new()
	root.add_child(wide)
	wide.set_process(false)
	_check(wide.start(setup.world, raft, setup.snapshot), "a scene with a raft item starts")
	wide.t = 0.9
	wide._apply(EndingScene.state(wide.compiled, 0.9), 0.0, true)
	var held_scale: float = (wide._props["raft"] as Node3D).scale.x
	wide.t = 2.4
	wide._apply(EndingScene.state(wide.compiled, 2.4), 0.0, true)
	var down_scale: float = (wide._props["raft"] as Node3D).scale.x
	_check(held_scale < 0.99 and is_equal_approx(held_scale, down_scale), "a raft is %.3f held and %.3f put down" % [held_scale, down_scale])
	_finish(setup, wide)
## The top surface (m over the desk's foot) of `tops` (BridgeTops.tops) at the point (x, z) metres from the desk: the highest face
## under `cap`, or NAN where there is none.
func _height(tops: Array, world: Node3D, anchor: Vector3, x: float, z: float, cap: float) -> float:
	var best := NAN
	for top: Dictionary in tops:
		var a: Vector3 = world.to_local(top.a) - anchor
		var b: Vector3 = world.to_local(top.b) - anchor
		var c: Vector3 = world.to_local(top.c) - anchor
		var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(d) < 1.0e-9: continue
		var u := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d
		var v := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d
		if u < -1.0e-6 or v < -1.0e-6 or u + v > 1.0 + 1.0e-6: continue
		var y := u * a.y + v * b.y + (1.0 - u - v) * c.y
		if y <= cap and (is_nan(best) or y > best): best = y
	return best

## The gangway's boards meet the office deck's top at its edge and the landing's boards at the other end, with no gap or step,
## and the pips' own walk runs along them.
## The rocket stands on its pad a little over its origin (its base is 0.16 m up): it still has the contact shadow its tank has,
## and so do its fins (they ride it), but not what hangs on its hull.
func _shadows(setup: Dictionary, data: Dictionary) -> void:
	var player := _player(setup, data)
	for id: String in ["rocket", "fins", "tank"]:
		var holder: Node3D = player._props[id]
		_check(holder.is_in_group(ContactShadows.GROUP), "%s is marked for a contact shadow" % id)
		_check(not ContactShadows.feet(holder).is_empty(), "%s has a foot on its ground" % id)
	for id: String in ["door", "window", "beacon", "gauge", "ports"]:
		_check(not (player._props[id] as Node3D).is_in_group(ContactShadows.GROUP), "%s hangs on the hull and has no contact shadow" % id)
	player.queue_free()

func _flush(setup: Dictionary, data: Dictionary) -> void:
	var world: Node3D = setup.world
	var player := _player(setup, data)
	var anchor: Vector3 = world.ending_anchor("stamp_desk")
	var landing: float = data.props.pad.at[1]
	var lane := -2.85
	var edge := 3.3
	var foot := 4.8
	var boards := BridgeTops.tops(player._root, [])
	var floors := BridgeTops.tops(world.terrain, [])
	var deck := _height(floors, world, anchor, edge - 0.1, lane, 0.1)
	_check(not is_nan(deck) and deck >= 0.0 and deck <= 0.03, "the office deck's top is drawn at the walk's height: %.3f m" % deck)
	var worst := 0.0
	var gaps := 0
	var x := edge - 0.1
	while x <= foot - 0.1:
		var top := _plank_top(boards, world, anchor, x, lane)
		if is_nan(top):
			gaps += 1
		else:
			worst = maxf(worst, absf(top - _walk_height(data, x)))
		x += 0.05
	_check(gaps == 0, "the gangway has boards from the deck's edge to the landing, no gap (%d gaps)" % gaps)
	_check(worst <= 0.012, "the pips' walk runs on the boards: at most %.3f m off" % worst)
	var at_edge := _plank_top(boards, world, anchor, edge + 0.02, lane)
	_check(not is_nan(at_edge) and absf(at_edge - deck - 0.04) <= 0.012, "the gangway's flat boards lie on the deck, one board thick (4 cm): %.3f m over" % (at_edge - deck))
	var at_foot := _plank_top(boards, world, anchor, foot, lane)
	_check(not is_nan(at_foot) and absf(at_foot - landing) <= 0.012, "the gangway reaches the landing level with it: %.3f m over" % (at_foot - landing))
	_finish(setup, player)

## The planks lie 2 cm apart: the top at x is the highest of the samples a plank gap's width either side.
func _plank_top(tops: Array, world: Node3D, anchor: Vector3, x: float, z: float) -> float:
	var best := NAN
	for dx: float in [-0.012, 0.0, 0.012]:
		var y := _height(tops, world, anchor, x + dx, z, 0.1)
		if not is_nan(y) and (is_nan(best) or y > best): best = y
	return best

## Where the marsh ending's walk stands at metres `x` along the gangway (the carrier's via points).
func _walk_height(data: Dictionary, x: float) -> float:
	for step: Dictionary in data.steps:
		if str(step.get("do", "")) != "walk" or not step.has("via"): continue
		var points: Array = step.via
		for index in range(points.size() - 1):
			var a: Array = points[index]
			var b: Array = points[index + 1]
			if float(a[0]) <= x and x <= float(b[0]) and absf(float(a[2]) - -2.85) < 0.1 and absf(float(b[2]) - -2.85) < 0.1:
				return lerpf(float(a[1]), float(b[1]), (x - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001))
	return NAN

## A player with the screen layer an ending plays in: a full-rect overlay on the screen (as the chapter's own), `asked` its asked_of.
func _screen_player(setup: Dictionary, data: Dictionary, asked: bool, overlay: Control) -> Node:
	_at_goal(setup.world)
	var player: Node = EndingPlayer.new()
	player.asked_of = {"carrier": asked, "other": asked}
	root.add_child(player)
	player.set_process(false)
	_check(player.start(setup.world, data, setup.snapshot, overlay), "a scene with a prompt starts")
	return player

## The Jump prompt is one big button low on the screen, under the pips, and stays up through the whole of its window, frame by frame
## (it once hid a frame after it showed: bottom-right anchors with a position set from the top left put it off the screen).
func _prompt(setup: Dictionary) -> void:
	var falls: Dictionary = load("res://content/endings/the_falls.gd").DATA
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(overlay)
	await process_frame
	var screen := Rect2(Vector2.ZERO, Vector2(root.size))
	var player := _screen_player(setup, falls, true, overlay)
	var guard := 0
	while player.playing and not player.holding() and guard < 4000:
		player.advance(1.0 / 30.0)
		guard += 1
	_check(player.holding(), "the Falls ending stops at its Jump")
	# Whatever the hint says, it wraps inside the card and the card stays on the screen.
	var plain: String = player._jump.tooltip_text
	for hint: String in [plain, "Hop across to the raft, then wait for your friend to catch up before you carry on along the shore, slowly.", "Supercalifragilisticexpialidocious"]:
		player._jump.tooltip_text = hint
		player._draw_prompt()
		var card := Rect2(Vector2.ZERO, player._jump.size)
		var words := Rect2(player._hint.position, player._hint.size)
		_check(card.grow(-2.0).encloses(words), "the hint \"%s\" sits inside the card (%s in %s)" % [hint.left(14), words, card])
		_check(player._jump.size.x <= float(root.size.x) * player.PROMPT_MAX_WIDTH + 0.5, "the card stays inside the screen, wrapping the hint to fit")
	player._jump.tooltip_text = plain
	player._draw_prompt()
	var window := float(player.compiled.holds[0].window)
	var frames := 0
	var hidden_at := -1.0
	var off_screen := -1.0
	var misplaced := -1.0
	var smallest := INF
	var sizes: Array = []
	while player.holding() and frames < 1000:
		player.advance(1.0 / 60.0)
		frames += 1
		if not player.holding(): break
		var button: Button = player._jump
		if not button.visible and hidden_at < 0.0: hidden_at = player._waited
		var box := button.get_global_rect()
		var shown := Rect2(box.position + box.size * (Vector2.ONE - button.scale) * 0.5, box.size * button.scale)
		if not screen.encloses(shown) and off_screen < 0.0: off_screen = player._waited
		if player._waited > 0.5 and (absf(shown.get_center().x - screen.get_center().x) > 2.0 or shown.position.y < screen.get_center().y) and misplaced < 0.0: misplaced = player._waited
		if player._waited > 0.5:
			smallest = minf(smallest, shown.size.y)
			sizes.append(button.scale.x)
	_check(hidden_at < 0.0, "the Jump prompt stays up for its whole window of %.1f s (gone at %.2f s)" % [window, hidden_at])
	_check(frames >= int(window * 60.0) - 2, "and the window runs its full length: %d frames" % frames)
	_check(off_screen < 0.0, "the prompt is on the screen throughout (off it at %.2f s)" % off_screen)
	_check(misplaced < 0.0, "the prompt is centred below the middle, clear of the pips (not at %.2f s)" % misplaced)
	_check(smallest >= 100.0, "the prompt is a big button: %.0f px tall" % smallest)
	_check(player._jump.get_meta("action_id") == "jump", "it is the shared Jump action's button")
	_check(sizes.size() > 0 and float(sizes.max()) > float(sizes.min()), "the prompt breathes gently")
	player.free()
	overlay.free()

## A pip on a hopping walk turns to where it goes, and a plain walk still does.
func _facing(setup: Dictionary) -> void:
	for hop: float in [0.1, 0.0]:
		_at_goal(setup.world)
		var data := {"cast": {"fallback": "p0"}, "props": {}, "steps": [{"do": "walk", "who": "carrier", "to": [3.0, 0.0, 0.0], "hop": hop}, {"do": "wait", "time": 0.1}]}
		if hop <= 0.0: data.steps[0].erase("hop")
		var player: Node = EndingPlayer.new()
		root.add_child(player)
		player.set_process(false)
		player.start(setup.world, data, setup.snapshot)
		var actor: Node3D = setup.world.actors[player.slots.carrier]
		actor.facing.rotation.y = PI
		actor.facing_target = PI
		# Its last leg's: the way may go round something.
		var legs: Array = player.compiled.actors.carrier.moves
		var way: Vector3 = legs[-1].to - legs[-1].from
		var heading := atan2(way.x, way.z)
		for step in range(45): player.advance(1.0 / 30.0)
		_check(absf(angle_difference(actor.facing.rotation.y, heading)) < 0.2, "a pip on a walk with hop %.1f faces its way (%.2f, wanted %.2f)" % [hop, actor.facing.rotation.y, heading])
		player.free()
