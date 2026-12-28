extends SceneTree
## Stepping stones as they are played: the real chapter screen (relay_preview.gd)
## with its real world, driven through its own input path (the stick, turned by
## the camera, one physics tick, two drawn frames a tick), across every hop row
## of every chapter that has one, along the lane's middle and both edges (holding
## straight on and pushing out over the side) and in from the bank's corners on a
## slant, both ways. test_hop_path checks the rule on a made-up level; this checks
## what a player meets (owner, 2026-12-04: "walking along the edge of the stepping
## stones still allows you to just walk", and the hop was over in a blink):
## - no tick leaves a pip over the water between stones without hopping, and
##   every run gets across, so none of these passes by standing still;
## - the drawn stones stand exactly where the simulation keeps pips (they were
##   laid over a shorter span than the crossing, so every drawn gap sat over a
##   stone the pip walked on and the drawn hops were stones the pip walked over);
## - the drawn leap lasts the simulation's flight (frames lifted against air
##   ticks), the body squats on the rim first, and a pip never rises off a stone
##   or its bank unless it hops.
## Each run starts the turn again (a retry) and opens the row (setup only).
const Preview = preload("res://relay_preview.gd")
const HopPath = preload("res://core/physical/hop_path.gd")
const Registry = preload("res://services/chapter_registry.gd")
const RADIUS := 12
## The chapters with hop rows, each played on its first stage.
const KEYS := ["turn-of-the-tide@3", "the-falls@1", "fog-marsh@1", "pip-school@1"]
const SETTINGS := {"haptics": false, "reduced_motion": false, "assistance": true, "photo_prompts": false, "left_handed": false}
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var found: Array = []
	for key: String in Registry.keys():
		if not HopPath.rows_for(Registry.definition(key), key).is_empty(): found.append(key)
	found.sort()
	var expected := KEYS.duplicate()
	expected.sort()
	_check(found == expected, "Every chapter with stepping stones is played here: %s" % [found])
	# Every crossing any chapter draws as stepping stones (its piece style, or a sinking stone) is a hop row.
	for key: String in Registry.keys():
		var level := Registry.definition(key)
		var styles: Dictionary = Registry.descriptor(key).get("piece_styles", {})
		var hops := {}
		for row: Dictionary in HopPath.rows_for(level, key): hops[str(row.id)] = true
		for bridge: Dictionary in level.get("bridges", []):
			if str(styles.get(str(bridge.id), "")) == "stones": _check(hops.has(str(bridge.id)), "%s %s is drawn as stepping stones but walked as a plank: mark it \"hop\"" % [key, bridge.id])
		for stage: Dictionary in level.stages:
			for id: Variant in stage.get("sinking", []): _check(hops.has(str(id)), "%s sinking stone %s is a hop row" % [key, id])
	for key: String in KEYS: await _chapter(key)
	print("HOP PLAY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _chapter(key: String) -> void:
	var app: Node = Preview.new()
	app.chapter_key = key
	app.settings = SETTINGS.duplicate()
	root.add_child(app)
	var started := Time.get_ticks_msec()
	while (app.building() or app.mode != "ready" and not app.level_talk.talking()) and Time.get_ticks_msec() - started < 120000:
		await process_frame
	# A level that opens in a talk: the walk starts once it is put away.
	if app.level_talk.talking():
		app.level_talk.abandon()
		app.mode = "ready"
	_check(app.mode == "ready", "%s opens (mode %s)" % [key, app.mode])
	if app.mode != "ready":
		app.queue_free()
		return
	# From here the test steps it by hand (its loading needed its own frames: the journal loads in _process).
	app.set_physics_process(false)
	app.set_process(false)
	app.world.set_process(false)
	var rows: Array = HopPath.rows_for(app.definition, app.sim._level_digest())
	for row: Dictionary in rows: _drawn(key, app.world, row)
	# And the world draws stones only on hop rows.
	var ids := rows.map(func(row: Dictionary) -> String: return str(row.id))
	for id: String in app.world._decks:
		var deck: Node = app.world._decks[id]
		if not deck.find_children("HopStone*", "", true, false).is_empty() or not deck.find_children("SteppingStone*", "", true, false).is_empty(): _check(id in ids, "%s %s: drawn stones are a hop row" % [key, id])
	for chain: Dictionary in _chains(rows):
		for run: Dictionary in _runs(app.definition, chain): _cross(key, app, chain, run)
	print("%s: %d rows played in %.1f s" % [key, rows.size(), float(Time.get_ticks_msec() - started) / 1000.0])
	app.queue_free()
	await process_frame

## The drawn stones of `row` (kit/pieces/deck.gd's HopStone, tide_world's SteppingStone) against the simulation's.
func _drawn(key: String, world: Node3D, row: Dictionary) -> void:
	var axis := int(row.axis)
	var deck: Node3D = world._decks.get(str(row.id))
	var drawn: Array = []
	for child: Node in deck.get_children():
		var node := child as Node3D
		if node == null: continue
		var width := 0.0
		if "HopStone" in str(child.name): width = node.scale.x
		elif "SteppingStone" in str(child.name): width = (node as MeshInstance3D).get_aabb().size[0 if axis == 0 else 2]
		else: continue
		var middle: float = (deck.position + node.position)[0 if axis == 0 else 2]
		drawn.append([roundi((middle - width * 0.5) * 100.0), roundi((middle + width * 0.5) * 100.0)])
	drawn.sort()
	var same: bool = drawn.size() == row.stones.size()
	for index in range(mini(drawn.size(), row.stones.size())):
		same = same and absi(int(drawn[index][0]) - int(row.stones[index][0])) <= 1 and absi(int(drawn[index][1]) - int(row.stones[index][1])) <= 1
	_check(same, "%s %s: the drawn stones stand where the simulation keeps pips: drawn %s, simulation %s" % [key, row.id, drawn, row.stones])

## Rows laid end to end (the falls' four sinking stones) are one crossing from bank to bank: {"id", "ids",
## "rect", "axis", "stones"} like a row.
func _chains(rows: Array) -> Array:
	var found: Array = []
	for row: Dictionary in rows:
		var axis := int(row.axis)
		var joined := false
		for chain: Dictionary in found:
			var r: Array = chain.rect
			if int(chain.axis) != axis or int(r[1 - axis]) != int(row.rect[1 - axis]) or int(r[3 - axis]) != int(row.rect[3 - axis]): continue
			if int(r[axis + 2]) == int(row.rect[axis]):
				r[axis + 2] = int(row.rect[axis + 2])
			elif int(r[axis]) == int(row.rect[axis + 2]):
				r[axis] = int(row.rect[axis])
			else: continue
			chain.ids.append(str(row.id))
			chain.stones.append_array(row.stones)
			chain.stones.sort()
			chain.id = "+".join(chain.ids)
			joined = true
			break
		if not joined: found.append({"id": str(row.id), "ids": [str(row.id)], "rect": (row.rect as Array).duplicate(), "axis": axis, "stones": (row.stones as Array).duplicate(true)})
	return found

## The runs across `row`: the lane's middle and both edges straight on and pushing out over the side, and in
## from either corner of the bank on a slant, both ways.
func _runs(level: Dictionary, row: Dictionary) -> Array:
	var axis := int(row.axis)
	var rect: Array = row.rect
	var low := int(rect[1 - axis])
	var high := int(rect[3 - axis])
	var middle := (low + high) / 2
	var reach := (high - low) / 2 - RADIUS - 1
	var found: Array = []
	for way: int in [1, -1]:
		found.append({"way": way, "cross": middle, "slant": 0.0})
		for side: int in [-1, 1]: found.append({"way": way, "cross": middle + side * reach, "slant": 0.0})
		# Down one edge pushing out over the side, and in from the bank beside the other edge on a slant.
		found.append({"way": way, "cross": middle + way * reach, "slant": 0.5 * way})
		found.append({"way": way, "cross": middle - way * (reach + 30), "slant": 0.6 * way, "corner": true})
	return found

func _cross(key: String, app: Node, row: Dictionary, run: Dictionary) -> void:
	var axis := int(row.axis)
	var rect: Array = row.rect
	var way: int = run.way
	var label := "%s %s way %d across %d slant %.1f" % [key, row.id, way, run.cross, run.slant]
	var height := int(_route(app.definition, str(row.ids[0])).height_cm)
	var start_along := int(rect[axis]) - 30 if way > 0 else int(rect[axis + 2]) + 30
	var end_along := int(rect[axis + 2]) + 20 if way > 0 else int(rect[axis]) - 20
	var start := [start_along, int(run.cross)] if axis == 0 else [int(run.cross), start_along]
	var bank := _bank(app.definition, start[0], start[1], height)
	if bank.is_empty():
		_check(run.has("corner"), "%s: a bank stands before the lane" % label)
		return
	app._begin()
	var sim: RefCounted = app.sim
	var slot: String = sim.active_slot
	for id: String in row.ids:
		if id not in sim._mechanisms.latched_bridges: sim._mechanisms.latched_bridges.append(id)
	sim._refresh_routes()
	sim._players[slot] = {"x": start[0], "z": start[1], "height": height, "surface_id": bank}
	app.world.present(sim.snapshot(), true)
	var actor: Node3D = app.world.actors[slot]
	var walked := 0
	var ticks := 0
	var arrived := false
	var air_ticks := 0
	var lifted_frames := 0
	var squat_frames := 0
	var hops := 0
	var risen_walking := 0
	var since_hop := 99
	# What the player hears: a hop sound for each landing (by the piece's kind), and no footstep between the first
	# take-off and the last landing (owner, 2026-12-11: logs only made footsteps).
	var heard: Array = []
	var on_row := [false]
	var hear_hop := func(who: String, kind: String) -> void: heard.append(["hop", kind, who])
	var hear_step := func(who: String, _surface: String) -> void: heard.append(["step", "row" if on_row[0] else "bank", who])
	app.world.hopped.connect(hear_hop)
	app.world.footstep.connect(hear_step)
	while ticks < 1200 and app.running and app.mode == "play":
		var player: Dictionary = sim._players[slot]
		var along := int(player.x if axis == 0 else player.z)
		var across := int(player.z if axis == 0 else player.x)
		if (along - end_along) * way >= 0:
			arrived = true
			break
		var want := Vector2.ZERO
		want[axis] = float(way)
		var steer := float(run.slant)
		var on_lane := along >= int(rect[axis]) and along <= int(rect[axis + 2])
		# A run down an edge or the middle holds its line on the bank, so it meets the lane where it means to, and
		# one that pushes out over the side starts pushing on the lane; one from the corner slants in until it is in line.
		if run.has("corner"):
			if absi(across - int(run.cross)) > 30 + RADIUS: steer = 0.0
		elif steer == 0.0 or not on_lane: steer = clampf(float(int(run.cross) - across) / 20.0, -0.5, 0.5)
		want[1 - axis] = steer
		app.stick.value = _stick(app.world, want.normalized())
		app._physics_process(1.0 / 30.0)
		ticks += 1
		player = sim._players[slot]
		along = int(player.x if axis == 0 else player.z)
		var hop: Variant = player.get("hop")
		on_row[0] = hop != null
		var over_water: bool = not HopPath.row_at([row], int(player.x), int(player.z)).is_empty() and str(player.surface_id) in row.ids and not HopPath.on_stone(row, along)
		if hop == null and over_water: walked += 1
		if hop != null:
			since_hop = 0
			if int(hop[2]) == 0: hops += 1
			if int(hop[2]) >= HopPath.SQUAT_TICKS: air_ticks += 1
		else: since_hop += 1
		for frame in range(2):
			app.world._process(1.0 / 60.0)
			if actor.hop_lift > 0.01: lifted_frames += 1
			if actor.hop_squat: squat_frames += 1
			# Off a hop (its drawn tail eases out within a few frames) the body stays on the ground.
			if since_hop > 8 and actor.hop_lift > 0.0: risen_walking += 1
	app.stick.value = Vector2.ZERO
	app.world.hopped.disconnect(hear_hop)
	app.world.footstep.disconnect(hear_step)
	var kind := str(_route(app.definition, str(row.ids[0])).get("hop", "stone"))
	var landings: Array = heard.filter(func(h: Array) -> bool: return h[0] == "hop")
	var wrong: Array = landings.filter(func(h: Array) -> bool: return h[1] != kind)
	var stepped_mid: Array = heard.filter(func(h: Array) -> bool: return h[0] == "step" and h[1] == "row")
	_check(landings.size() == hops, "%s: one hop sound for each landing (%d heard, %d hops)" % [label, landings.size(), hops])
	_check(wrong.is_empty(), "%s: every landing sounds as a %s (%s)" % [label, kind, wrong])
	_check(stepped_mid.is_empty(), "%s: no footstep while hopping (%d)" % [label, stepped_mid.size()])
	_check(walked == 0, "%s: never over the water without hopping (%d ticks walked over it)" % [label, walked])
	_check(arrived, "%s: gets across (%d ticks, at %s)" % [label, ticks, [sim._players[slot].x, sim._players[slot].z, sim._players[slot].surface_id]])
	_check(hops >= row.stones.size() and hops <= row.stones.size() + 2, "%s: hops stone to stone (%d hops, %d stones)" % [label, hops, row.stones.size()])
	_check(lifted_frames >= air_ticks * 2 - 4 * hops and lifted_frames <= air_ticks * 2 + 12 * hops, "%s: the drawn leaps last the flights (%d frames lifted over 1 cm, %d air ticks)" % [label, lifted_frames, air_ticks])
	_check(squat_frames >= hops * (HopPath.SQUAT_TICKS * 2 - 2), "%s: each hop squats on the rim first (%d frames)" % [label, squat_frames])
	_check(risen_walking == 0, "%s: the body never rises while the pip walks (%d frames)" % [label, risen_walking])

func _route(level: Dictionary, id: String) -> Dictionary:
	for bridge: Dictionary in level.bridges:
		if str(bridge.id) == id: return bridge
	return {}

## The island at (x, z) cm at `height`, whose edge leaves room for the pip, or "".
func _bank(level: Dictionary, x: int, z: int, height: int) -> String:
	for island: Dictionary in level.islands:
		var r: Array = island.rect_cm
		if x >= int(r[0]) + RADIUS and x <= int(r[2]) - RADIUS and z >= int(r[1]) + RADIUS and z <= int(r[3]) - RADIUS and absi(int(island.height_cm) - height) <= 2: return str(island.id)
	return ""

## The stick whose camera-turned direction (relay_preview.gd _physics_process) is `want` (x, z).
func _stick(world: Node3D, want: Vector2) -> Vector2:
	var right: Vector3 = world.camera.global_basis.x
	var forward: Vector3 = world.camera.global_basis.z
	var turn := Transform2D(Vector2(right.x, right.z).normalized(), Vector2(forward.x, forward.z).normalized(), Vector2.ZERO)
	return (turn.affine_inverse() * want).limit_length(1.0)

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
