extends SceneTree
## A cart's rolling deck as the world shows it (presentation/kit/new_pieces.gd, kit/pieces/cart.gd, dip.gd, edge_rail.gd,
## selector.gd's pulls), on level-next@1, whose every stage has one:
## - one cart: each stage's stands where the last stage left it until play runs, then rolls to its first place before
##   anybody can be at it, its painted wheels the right way up; a later turn, a snap or Reduce motion finds it there;
## - the water in a dip comes and goes with its switch, but waits while the cart is on its way;
## - a rail runs along each floor beside the track, with a gate at each place the deck comes to, open only while it stands
##   there;
## - what follows the cart walks the near boards, down into a dry dip and up again, swims where a dip holds water and comes
##   down as it drains, and the ropes lie along the track, clear of it;
## - a bank's two pulls share one post, and each rope goes over the edge beside it;
## - a pull takes the camera along with the cart till it stops, and a touch hands it back;
## - a pull that moves nothing says why once, through the screen's own note, and jolts a held cart.
const Registry = preload("res://services/chapter_registry.gd")
const ChapterChain = preload("res://tests/chapter_chain.gd")
const NewPieces = preload("res://presentation/kit/new_pieces.gd")
const EdgeRail = preload("res://presentation/kit/pieces/edge_rail.gd")
const Refusals = preload("res://presentation/barrier_refusals.gd")
const SoundMap = preload("res://services/chapter_sound_map.gd")
const RouteBarriers = preload("res://presentation/kit/route_barriers.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Track = preload("res://presentation/kit/cart_track.gd")
const LabelBubble = preload("res://presentation/kit/label_bubble.gd")
const KEY := "level-next@1"
const FRAME := 1.0 / 30.0
var checks := 0
var failures := 0
var level: Dictionary
var chain: Dictionary

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	chain = ChapterChain.read(KEY)
	level = chain.definition
	_spans()
	var world := await _world(false)
	await _roll_in(world)
	await _water(world)
	await _followers(world)
	await _gates(world)
	await _seen_past(world)
	await _soft_falls(world)
	await _made_fast(world)
	await _posts(world)
	await _follow(world)
	await _refused(world)
	world.queue_free()
	var still := await _world(true)
	await still.show_stage(level.stages[1])
	still.present(_sim(1).snapshot(), true)
	_check(_cart(still).left_at().cart == _cart(still)._carts[0] and not _cart(still).moving(), "Reduce motion finds the cart at its first place")
	still.queue_free()
	await process_frame
	print("ROLLING DECK WORLD: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _world(reduced: bool) -> Node3D:
	var world: Node3D = Registry.world_script(KEY).new()
	root.add_child(world)
	world.reduced_motion = reduced
	world.set_process(false)
	await world.load_level(level)
	return world

func _sim(index: int) -> RefCounted:
	var sim: RefCounted = Registry.simulation_script(KEY).new()
	Registry.reset_simulation(sim, KEY, level, str(level.stages[index].id), chain.checkpoints[index], {}, "a", chain.pairs[index].turns[0], [])
	return sim

static func _cart(world: Node3D) -> RefCounted:
	return world.new_pieces.platforms().filter(func(entry: Dictionary) -> bool: return entry.piece.style == "cart")[0].piece

func _pass(world: Node3D, seconds: float) -> void:
	for _frame in range(ceili(seconds / FRAME)):
		world.new_pieces.advance(FRAME)
		world.drowning.advance(FRAME)

## Every floor edge along the track is railed or gated from end to end, and every place the deck meets it has a gate.
func _spans() -> void:
	var spans := EdgeRail.spans(level)
	var beside := {}
	for stage: Dictionary in level.stages:
		for platform: Dictionary in stage.platforms:
			for stop: String in platform.cart_cm: beside[stop] = true
	for span: Dictionary in spans:
		var covered := 0
		for run: Array in span.runs:
			if run[0][1] == run[1][1]: covered += int(run[1][0]) - int(run[0][0])
		for gate: Dictionary in span.gates: covered += int(gate.to[0]) - int(gate.from[0])
		_check(covered == int(span.ends[1]) - int(span.ends[0]), "%s is railed from end to end: %d of %d" % [span.floor, covered, int(span.ends[1]) - int(span.ends[0])])
	_check(spans.size() == level.islands.size(), "Every floor of this level lies by the track: %d of %d" % [spans.size(), level.islands.size()])
	_check(EdgeRail.spans(Registry.definition(Registry.RELAY)).is_empty(), "A level with no cart has no rails")

func _roll_in(world: Node3D) -> void:
	await world.show_stage(level.stages[0])
	_check(not _cart(world).moving() and NewPieces.cart_before(level.stages, level.bridges, str(level.stages[0].id), null).is_empty(), "The first stage's cart has come from nowhere")
	for index in range(1, level.stages.size()):
		var name := str(level.stages[index].id)
		# The stage before, played to its end.
		world.present(_played(index - 1), true)
		var left: Dictionary = _cart(world).left_at()
		await world.show_stage(level.stages[index])
		var sim := _sim(index)
		var state: Dictionary = sim.snapshot()
		world.present(state, true)
		var cart := _cart(world)
		_pass(world, 0.5)
		_check(cart.root.position.distance_to(left.deck) < 0.01, "%s: the cart waits where %s left it: %s, %s" % [name, level.stages[index - 1].id, cart.root.position, left.deck])
		var seconds := 0.0
		while cart.moving() or seconds == 0.0:
			world.present(sim.step({}), false)
			world.new_pieces.advance(FRAME)
			seconds += FRAME
			if seconds > 20.0: break
		_check(cart.root.position.distance_to(cart._stops[0]) < 0.001 and cart._stops.size() == level.stages[index].platforms[0].stops.size(), "%s: then it rolls to its first place" % name)
		_check(is_equal_approx(cart._turn, 0.0 if cart._up[0] else PI), "%s: with its wheels the right way up" % name)
		var soonest := _soonest(index)
		_check(seconds < soonest, "%s: it is there (%.1f s) before a pip can be (%.1f s)" % [name, seconds, soonest])
	# A turn joined later, and a pull before it has come all the way.
	await world.show_stage(level.stages[1])
	var late: Dictionary = _sim(1).snapshot()
	late.role = "b"
	world.present(late, true)
	_check(not _cart(world).moving() and _cart(world)._coming.is_empty(), "A later turn finds it at its place")

## The final state of stage `index`'s last recorded turn.
func _played(index: int) -> Dictionary:
	var turns: Array = chain.pairs[index].turns
	var engine: Script = Registry.simulation_script(KEY)
	var sim: RefCounted = engine.new()
	Registry.reset_simulation(sim, KEY, level, str(level.stages[index].id), chain.checkpoints[index], turns[-2], str(turns[-1].role), turns[-1], turns.slice(0, turns.size() - 2))
	var state: Dictionary = {}
	for input: Dictionary in engine.expand_recording_inputs(turns[-1]): state = sim.step(input)
	return state

## The soonest (s) a pip of stage `index` could walk straight to the middle of the deck's first place.
func _soonest(index: int) -> float:
	var stop: Dictionary = level.bridges.filter(func(bridge: Dictionary) -> bool: return str(bridge.id) == str(level.stages[index].platforms[0].stops[0]))[0]
	var nearest := INF
	for slot: String in ["p0", "p1"]:
		var at: Dictionary = chain.checkpoints[index].players[slot]
		nearest = minf(nearest, Vector2(float(at.x), float(at.z)).distance_to(Vector2(float(stop.rect_cm[0] + stop.rect_cm[2]), float(stop.rect_cm[1] + stop.rect_cm[3])) * 0.5))
	return nearest / 8.0 / 30.0

func _water(world: Node3D) -> void:
	await world.show_stage(level.stages[1])
	var sim := _sim(1)
	var state: Dictionary = sim.snapshot()
	state.role = "b"
	world.present(state, true)
	_check(world.new_pieces._dips.size() == 1 and world.new_pieces._dips[0].piece._level == 1.0, "The dip starts full")
	# The cart sets off, and the switch lets the water out under it.
	world.present(_pulled(sim, "up-1"), false)
	_pass(world, 0.3)
	sim._mechanisms.controls[world.new_pieces._dips[0].control] = "OUT"
	state = sim.step({})
	world.present(state, false)
	_pass(world, 0.3)
	_check(_cart(world).rolling() and world.new_pieces._dips[0].piece._level == 1.0, "The water waits under a cart on its way")
	_pass(world, 8.0)
	world.present(state, false)
	_pass(world, 2.0)
	_check(not _cart(world).rolling() and world.new_pieces._dips[0].piece._level == 0.0 and not world.new_pieces._dips[0].piece.moving(), "And goes once it is across")

## No follower stands in the earth of a floor across the boards from the banks, however it has turned to look about.
func _clear_of_footings(cart: RefCounted, label: String) -> void:
	var across: Array = level.islands.filter(func(floor: Dictionary) -> bool: return int(floor.height_cm) <= Track.BOARDED_CM and int(floor.rect_cm[1]) > 0)
	_check(not across.is_empty(), "A floor stands across the near boards")
	var was: float = cart._seconds
	var inside: Array[String] = []
	for moment: int in 40:
		cart._seconds = 0.37 * moment
		cart._pose_followers()
		for one: Node3D in cart._followers:
			var meshes: Array = one.find_children("*", "MeshInstance3D", true, false)
			if one is MeshInstance3D: meshes.append(one)
			for mesh: MeshInstance3D in meshes:
				var box: AABB = (one.transform * (one.global_transform.affine_inverse() * mesh.global_transform)) * mesh.get_aabb()
				for floor: Dictionary in across:
					var under := Track.footing(Track._rect(floor.rect_cm))
					if under.intersects(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)): inside.append("x %.2f z %.2f" % [one.position.x, box.end.z])
	cart._seconds = was
	cart._pose_followers()
	_check(inside.is_empty(), "%s: followers keep clear of the footing: %s" % [label, inside.slice(0, 3)])

func _followers(world: Node3D) -> void:
	var track := Track.plan(level)
	var swum := 0
	var walked_down := 0
	for index in range(level.stages.size()):
		await world.show_stage(level.stages[index])
		world.present(_sim(index).snapshot(), true)
		var cart := _cart(world)
		cart.end_roll_in()
		var waters: Array = world.new_pieces._dips.map(func(dip: Dictionary) -> RefCounted: return dip.piece)
		for stop in range(cart._stops.size()):
			for wet: bool in [true, false]:
				for water: RefCounted in waters: water.set_held(wet, true)
				cart.set_value(stop, true)
				for one: Node3D in cart._followers:
					var at := one.position
					var ground := Track.top(at.x, track.walk)
					var swim := -INF
					for water: RefCounted in waters: swim = maxf(swim, water.surface(at) - cart.DRAUGHT)
					_check(absf(at.y - maxf(ground, swim)) < 0.001, "Stage %d, stop %d, wet %s: a follower at %.2f stands on the boards or swims: %.3f, not %.3f" % [index + 1, stop, wet, at.x, at.y, maxf(ground, swim)])
					_check(absf(at.z - Track.RAIL_Z) < 0.05, "A follower keeps to the near boards: z %.2f" % at.z)
					if swim > ground: swum += 1
					if not wet and ground < Track.BED - 0.3: walked_down += 1
				_clear_of_footings(cart, "Stage %d, stop %d, wet %s" % [index + 1, stop, wet])
				for side in 2:
					var points: Array[Vector3] = cart.haul_points(side)
					_check(points.slice(0, -1).all(func(point: Vector3) -> bool: return absf(point.y - Track.BED - cart.ROPE_UP - Track.sunk(point.x, track.sinks)) < 0.001 and point.z == 0.0), "Stage %d, stop %d: rope %d lies along the track" % [index + 1, stop, side])
	_check(swum > 0 and walked_down > 0, "Followers were seen both swimming (%d) and down in a dry dip (%d)" % [swum, walked_down])
	# The water goes out from under one: it comes down with it.
	await world.show_stage(level.stages[1])
	world.present(_sim(1).snapshot(), true)
	var cart := _cart(world)
	cart.end_roll_in()
	var water: RefCounted = world.new_pieces._dips[0].piece
	water.set_held(true, true)
	# Its far place, where the first follower is over the dip.
	var places: Array = cart._carts.map(func(place: Vector3) -> float: return place.x)
	cart.set_value(places.find(places.max()), true)
	var one: Node3D = cart._followers[0]
	var full := one.position.y
	water.set_held(false)
	_pass(world, water.FILL * 0.5)
	var half := one.position.y
	_pass(world, water.FILL)
	_check(full > half and half > one.position.y and absf(one.position.y - Track.top(one.position.x, track.walk)) < 0.001, "A follower comes down as its dip drains: %.3f, %.3f, %.3f" % [full, half, one.position.y])

## The state as the cart sets off for `value`.
func _pulled(sim: RefCounted, value: String) -> Dictionary:
	for control: Dictionary in sim.stage.controls:
		if control.has("moves"): sim._mechanisms.controls[control.id] = value
	return sim.step({})

func _gates(world: Node3D) -> void:
	await world.show_stage(level.stages[0])
	var sim := _sim(0)
	world.present(sim.snapshot(), true)
	_check(_open(world) == [], "Up over the low bank no gate is open: %s" % [_open(world)])
	world.present(_pulled(sim, "down-1"), false)
	_pass(world, 0.5)
	_check(_open(world) == [], "Nor while the cart rolls")
	world.new_pieces.platforms()[0].piece.set_value(1, true)
	_pass(world, 1.0)
	_check(_open(world) == [], "Nor while it has only been drawn there ahead of the rules")
	_arrive(world, sim)
	_check(_open(world) == ["low-1"], "Down beside it, its gate is: %s" % [_open(world)])
	world.present(_pulled(sim, "up-2"), false)
	_pass(world, 0.5)
	_check(_open(world) == [], "It shuts as the cart leaves")
	_arrive(world, sim)
	_check(_open(world) == ["high-1"], "And the high bank's opens: %s" % [_open(world)])
	for span: Dictionary in EdgeRail.spans(level):
		for rail: RefCounted in world.new_pieces._rails:
			if str(rail.root.name) != "EdgeRail_" + str(span.floor): continue
			rail.set_open(span.gates.reduce(func(all: Array, gate: Dictionary) -> Array: return all + gate.stops, []), true)
			for gate: Dictionary in rail._gates:
				for leaf: Node3D in gate.leaves:
					var box: AABB = leaf.transform * (leaf as MeshInstance3D).mesh.get_aabb()
					_check(box.position.x >= float(span.ends[0]) / 100.0 - 0.1 and box.end.x <= float(span.ends[1]) / 100.0 + 0.1 and signf(box.get_center().z - leaf.position.z) == float(span["in"]), "%s: an open leaf stands over its own floor: %s" % [span.floor, box])

## The cart goes all its way, in the rules and as it is drawn.
func _arrive(world: Node3D, sim: RefCounted) -> void:
	while not sim._decks.is_empty(): sim.step({})
	_pass(world, 8.0)
	world.present(sim.step({}), false)
	_pass(world, 1.0)

## The floors with a gate standing wide open.
func _open(world: Node3D) -> Array:
	var open: Array = []
	for rail: RefCounted in world.new_pieces._rails:
		for gate: Dictionary in rail._gates:
			if gate.shown == 1.0: open.append(str(rail.root.name).trim_prefix("EdgeRail_"))
	return open

## A fall onto the track ends in its mud with a splash in the mud's colour, or in a full dip's water.
func _soft_falls(world: Node3D) -> void:
	await world.show_stage(level.stages[1])
	var track := Track.plan(level)
	var dip: Rect2 = world.new_pieces._dips[0].piece._rect
	for at: Array in [[26.0, Track.BED - Track.MUD_UNDER - Track.STUCK, false], [dip.get_center().x, world.new_pieces.Dip.FULL - world.drowning.DEPTH, true]]:
		var state: Dictionary = _sim(1).snapshot().duplicate(true)
		state.players.p0.merge({"x": roundi(float(at[0]) * 100.0), "z": 0, "height": 0}, true)
		state["drowned"] = {"slot": "p0", "route": "low-2", "tick": 1, "fell": true, "sky": true}
		world.present(state, false)
		var burst: RefCounted
		for step: int in 60:
			_pass(world, FRAME)
			world.present(state, false)
			if world.drowning._burst != null: burst = world.drowning._burst
		_check(is_equal_approx(world.actor_targets.p0.y, float(at[1])), "A fall at %s ends at %s: %s" % [at[0], at[1], world.actor_targets.p0.y])
		_check(burst != null and (burst._tint == Color.WHITE) == bool(at[2]), "With a splash in the colour of what is there")
		world.present(_sim(1).snapshot(), true)
	_check(world.soft_ground(Vector3(track.from - 1.0, 0, 0)).is_empty() and world.soft_ground(Vector3(26, 0, 5)).is_empty(), "No mud past the track")

## The line on the deck's front is made fast where the dressing says once the last stage is played to its end, and hangs free before.
func _made_fast(world: Node3D) -> void:
	var last: int = level.stages.size() - 1
	await world.show_stage(level.stages[last])
	world.present(_sim(last).snapshot(), true)
	_check(not _cart(world)._tie.visible and _cart(world)._line_end.visible, "The front line hangs free as the last stage starts")
	world.present(_played(last), true)
	_check(_cart(world)._tie.visible and not _cart(world)._line_end.visible, "It is made fast at the end of it")
	# A film's lift goes the same way up whichever way the cart last came to where it stands, and back to where it was.
	var cart := _cart(world)
	var down: Vector3 = cart.root.position
	cart._lift.position.y = cart.RISE * 0.5
	var leans: Array = []
	for way: float in [-1.0, 1.0]:
		cart._way = way
		cart._pose()
		leans.append(cart._arm.rotation.z)
	_check(is_equal_approx(leans[0], leans[1]), "A half lifted deck leans the same after a roll either way: %s" % [leans])
	cart._lift.position.y = 0.0
	_check(cart.root.position.is_equal_approx(down), "It is back where it was after the film")

## The raised deck goes faint over a pip it hides, and over nobody else.
func _seen_past(world: Node3D) -> void:
	await world.show_stage(level.stages[1])
	var sim := _sim(1)
	var state: Dictionary = sim.snapshot().duplicate(true)
	# A later turn finds the cart at its place.
	state.role = "b"
	var cart := _cart(world)
	world.present(state, true)
	_check(cart._whole == 1.0, "The raised deck is whole with nobody behind it")
	var back := LabelBubble.world_view(cart.root).normalized()
	var at: Vector3 = cart.root.position - back * (cart.root.position.y / back.y)
	state.players.p1.merge({"x": roundi(at.x * 100.0), "z": roundi(at.z * 100.0), "height": 0}, true)
	world.present(state, true)
	_check(cart._whole == cart.SEEN_THROUGH, "It is seen through over the pip behind it")
	state.players.p1.x += 400
	world.present(state, true)
	_check(cart._whole == 1.0, "And whole again once the pip has gone")

func _posts(world: Node3D) -> void:
	for stage: Dictionary in level.stages:
		await world.show_stage(stage)
		var pulls: Array = stage.controls.filter(func(control: Dictionary) -> bool: return control.has("moves"))
		var posts := {}
		for pull: Dictionary in pulls:
			var post := snappedf(float(pull.position_cm[0]) / 100.0 + world.new_pieces.pull_post(pull), 0.01)
			posts["%s %.2f" % [pull.surface_id, post]] = posts.get("%s %.2f" % [pull.surface_id, post], 0) + 1
			_check(world.new_pieces.pulled_by(pull) == str(pull.deck), "%s: %s pulls the cart" % [stage.id, pull.id])
			var floor: Dictionary = level.islands.filter(func(each: Dictionary) -> bool: return each.id == pull.surface_id)[0]
			_check(int(floor.rect_cm[3]) - int(pull.position_cm[1]) <= 62, "%s: %s's rope goes straight over the edge" % [stage.id, pull.id])
		_check(posts.values().all(func(count: int) -> bool: return count == 2), "%s: one post a bank, pulled from either side: %s" % [stage.id, posts])

func _follow(world: Node3D) -> void:
	await world.show_stage(level.stages[0])
	var sim := _sim(0)
	world.present(sim.snapshot(), true)
	var on: String = level.stages[0].controls.filter(func(control: Dictionary) -> bool: return control.has("moves"))[0].id
	for handed: bool in [false, true]:
		var state := _pulled(sim, "up-2" if handed else "down-1")
		state.events = ["selector:" + on]
		world.present(state, false)
		_check(world.drift_following() == str(level.stages[0].platforms[0].id), "The camera goes with the cart: '%s'" % world.drift_following())
		var seconds := 0.0
		while world.drifting() and seconds < 12.0:
			world.new_pieces.advance(FRAME)
			world._advance_camera(FRAME)
			seconds += FRAME
			if handed and seconds > 0.5: world.end_drift()
		if handed: _check(seconds < 0.7, "A touch hands it back at once")
		else: _check(seconds > 3.0 and seconds < world.PULL_FOLLOW and not _cart(world).moving(), "It comes back once the cart has stopped (%.1f s)" % seconds)
		_pass(world, 8.0)
		for step in range(240): sim.step({})

func _refused(world: Node3D) -> void:
	await world.show_stage(level.stages[0])
	var sim := _sim(0)
	world.present(sim.snapshot(), true)
	var pulls: Array = level.stages[0].controls.filter(func(control: Dictionary) -> bool: return control.has("moves") and control.surface_id == "low-1")
	for pull: Dictionary in pulls:
		var why := "end" if world.new_pieces.pull_way(pull) < 0 else "held"
		sim._players.p0 = {"x": int(pull.position_cm[0]), "z": int(pull.position_cm[1]) - 52, "height": 0, "surface_id": "low-1"}
		var refusals := Refusals.new()
		refusals.begin(KEY, level, sim.snapshot(), {})
		var state: Dictionary = refusals.annotate(sim.step({"interact": true}), {"interact": true})
		var said: Array = state.refused.filter(func(event: Dictionary) -> bool: return event.has("why"))
		_check(said.size() == 1 and said[0].why == why and said[0].slot == "p0", "A press on %s is refused once: %s" % [pull.id, state.refused])
		if said.is_empty(): continue
		_check(world.refusal_note(state, said[0]) == PlayerCopy.PULL_REFUSED[why], "And the screen has a note for it")
		world.present(state, false)
		_check((_cart(world)._knock > 0.0) == (why == "held"), "Only a cart that something holds jolts (%s)" % why)
		_check(world._lever_pieces[str(pull.id)].moving(), "The rope goes tight")
		_pass(world, 1.0)
		sim.step({})
	# A throw with nothing to come down on is shown and sounded the same way.
	var finder := Refusals.new()
	finder.begin(KEY, level, sim.snapshot(), {})
	var tick: Dictionary = sim.snapshot()
	tick.events = ["throw_refused:p0:parcel:away"]
	var thrown: Dictionary = finder.annotate(tick)
	var told: Array = thrown.get("refused", []).filter(func(event: Dictionary) -> bool: return event.kind == RouteBarriers.THROW)
	_check(told.size() == 1 and told[0].slot == "p0" and world.refusal_note(thrown, told[0]) == PlayerCopy.THROW_REFUSED.away, "A refused throw has a note: %s" % [thrown.get("refused", [])])
	var heard: Array = SoundMap.cues(KEY, thrown, {}).cues
	_check(heard.has("control_locked") and not heard.has("barrier_rattle"), "And the clunk of a pull: %s" % [heard])
	_check(PlayerCopy.PULL_REFUSED.keys().all(func(why: String) -> bool: return not str(PlayerCopy.PULL_REFUSED[why]).is_empty()), "Every reason has a note")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	print("FAIL ", what)
