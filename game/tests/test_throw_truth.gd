extends "res://tests/ability_witness.gd"
## The Throw's aim is the throw (the owner, 2026-12-20: "throwing still doesn't make the
## object land where it looks like it will land"):
## - in every stage of every latest chapter with items, from the middle and the corners of
##   every floor and the ends of every crossing, many ways and powers: the item's place on
##   every tick of the real throw is the aim's flight (simulation.gd throw_path) to the cm,
##   and it rests where that flight ends (lost exactly when the flight says lost);
## - on screen (journey_world.gd throw_path_points, presentation/throw_aim.gd): the marker is
##   within MARKER_PX of where the landed item is drawn and each tick of the drawn flight on
##   the arc, also when the pip's drawn body still eases after a walk, on the owner's Go On
##   Ahead throw from the well floor toward the tower;
## - a 1 degree sweep never sticks: where the arc comes down moves on with the aim, and never
##   stands still for STALL_STEPS steps then jumps (the marker on the tower's edge), unless it
##   meets a prop or a wall there; and more power never brings it down more than BACK_CM nearer
##   (a throw off a high floor fell short on main);
## - the pip stands still while it aims and on its throw's tick, and the aim goes with it
##   when the world carries it; Throw tapped with nothing in hand says why in a toast;
## - a turn a 0.9.0 build recorded with a throw (fixtures/throw_flight_0_9_0.json, made on
##   origin/main 50420595e) replays, proves and re-records exactly as it was played, tick by tick.
const World = preload("res://presentation/journey_world.gd")
## How far (screen px) the marker may sit from the landed item it shows, seen from 8 m.
const MARKER_PX := 1.0
## How far (m) a drawn tick of the flight may sit from the arc's point for it.
const FLIGHT_M := 0.002
## A run of this many 1 degree steps with the landing standing still (under 1 cm) while the aim
## moved on is a stall.
const STALL_STEPS := 3
## How much nearer (cm) the arc may come down for 5 more power: only where a prop or a wall stops it.
const BACK_CM := 30

func _suite() -> String:
	return "throw_truth"

func _run() -> void:
	level = Level.definition()
	start = Level.initial_checkpoint(level)
	proof = Proof.new(Level, Simulation, RULES, Simulation.CURRENT_SIMULATION_VERSION)
	var clock := Time.get_ticks_msec()
	for part: String in ["_old_turns_play_as_played", "_flights_follow_the_path", "_sweep_never_sticks", "_marker_is_where_it_lands", "_aim_follows_the_pip", "_empty_hands_toast"]:
		await call(part)
		print("PART %s %.1f s" % [part, float(Time.get_ticks_msec() - clock) / 1000.0])
		clock = Time.get_ticks_msec()
	print("ABILITY %s: %d checks, %d failures" % [_suite().to_upper(), checks, failures])
	quit(1 if failures else 0)

# --- Old turns: a 0.9.0 throw replays as it was played -------------------------------

## The 0.9.0 turn played again from the stage's start: the pipsport's place after each tick
## from the throw's on, as many as `ticks`.
func _flight_of(record: Dictionary, ticks: int) -> Array:
	var sim := _sim(level)
	var thrown := int(str(record[Abilities.RECORD_KEY].uses).get_slice(":", 0))
	var seen: Array = []
	var frames: Array = Simulation.expand_recording_inputs(record)
	for index in range(frames.size()):
		sim.step(frames[index])
		if index >= thrown and seen.size() < ticks: seen.append(_json(sim._mechanisms.items.pipsport))
	return seen

func _old_turns_play_as_played() -> void:
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/throw_flight_0_9_0.json"))
	var record: Dictionary = fixture.record
	var trace: Array = fixture.trace
	var checked := _replays(record)
	_check(checked.get("valid", false) and str(checked.snapshot.mechanisms.items.pipsport.spot) == "desk", "A 0.9.0 turn with a throw proves exactly as recorded, re-recorded the same, into the desk (%s)" % str(checked.get("error", "")))
	var flown := _flight_of(record, trace.size())
	_check(flown == trace, "and every tick of its throw is the flight 0.9.0 flew (%s)" % str(flown.slice(0, 3)))
	# The same turn named the 0.9.1 way flies the new arc instead: the record picks the flight.
	var renamed := record.duplicate(true)
	renamed[Abilities.RECORD_KEY].code = Abilities.THROW_ARC_CODE
	_check(_flight_of(renamed, trace.size()) != trace, "while a 0.9.1 record of the same throw flies the new arc")

# --- The rules: every tick of the throw is the aim's flight ---------------------------

## Every latest chapter with items: [key, definition].
func _item_chapters() -> Array:
	var found: Array = []
	for key: String in Registry.keys():
		if Registry.latest_key(key) != key or not Registry.is_journey(key): continue
		var whole := Registry.definition(key)
		if not whole.get("items", []).is_empty(): found.append([key, whole])
	return found

## A fresh live pip in `stage_id` of `whole` wearing Throw, at `spot` ([x, z, surface, height]),
## holding the chapter's first carriable item; null when that item can't be held there.
func _thrower(whole: Dictionary, stage_id: String, spot: Array) -> RefCounted:
	var sim := Simulation.new()
	sim.simulation_version = int(whole.simulation_version)
	sim.packed_recordings = true
	sim._reset_trusted(whole, stage_id, JourneyCatalog.initial_checkpoint(whole), {}, "a", [])
	_wear(sim, Catalog.THROW, 1)
	var slot := str(sim.active_slot)
	(sim._players[slot] as Dictionary).merge({"x": int(spot[0]), "z": int(spot[1]), "surface_id": str(spot[2]), "height": int(spot[3])}, true)
	for item: Dictionary in whole.items:
		if CarriedItems.carriable(CarriedItems.item(sim.level, str(item.id))):
			sim._mechanisms.items[str(item.id)] = CarriedItems.held(slot)
			return sim
	return null

## Where a pip may stand in `here` to throw: each floor's middle and `corners` (up to four) spots
## 30 cm in from its corners, and each open crossing's two ends on their floors.
func _stands(here: Dictionary, corners: int = 2) -> Array:
	var spots: Array = []
	for island: Dictionary in here.get("islands", []):
		var rect: Array = island.rect_cm
		var x0 := mini(int(rect[0]), int(rect[2]))
		var x1 := maxi(int(rect[0]), int(rect[2]))
		var z0 := mini(int(rect[1]), int(rect[3]))
		var z1 := maxi(int(rect[1]), int(rect[3]))
		var inset := mini(30, mini((x1 - x0) / 2, (z1 - z0) / 2))
		for at: Vector2i in [Vector2i((x0 + x1) / 2, (z0 + z1) / 2), Vector2i(x0 + inset, z0 + inset), Vector2i(x1 - inset, z1 - inset), Vector2i(x1 - inset, z0 + inset), Vector2i(x0 + inset, z1 - inset)].slice(0, 1 + corners):
			spots.append([at.x, at.y, str(island.id), int(island.height_cm)])
	for route: Dictionary in here.get("bridges", []) + here.get("stairs", []):
		var ends := CarriedItems.route_ends(route)
		var floors := CarriedItems.end_floors(here, route, ends)
		for index in range(2):
			for island: Dictionary in here.get("islands", []):
				if str(island.id) == str(floors[index]): spots.append([int(ends[index].x), int(ends[index].z), str(island.id), int(island.height_cm)])
	return spots

## The item's state as {x, z, height}.
static func _place(state: Dictionary) -> Vector3i:
	return Vector3i(int(state.x), int(state.height), int(state.z))

func _flights_follow_the_path() -> void:
	var seen := 0
	var slid := 0
	var lost := 0
	var spread := 0
	var wrong: Array = []
	for chapter: Array in _item_chapters():
		var whole: Dictionary = chapter[1]
		for stage: Dictionary in whole.stages:
			var probe := Simulation.new()
			probe.simulation_version = int(whole.simulation_version)
			probe._reset_trusted(whole, str(stage.id), JourneyCatalog.initial_checkpoint(whole), {}, "a", [])
			for spot: Array in _stands(probe.level, 1):
				var sim := _thrower(whole, str(stage.id), spot)
				if sim == null: continue
				spread += 1
				for turn in range(2):
					var dir := (spread * 37 + turn * 180) % 360
					for power in [0, 100]:
						if sim == null or sim.finished or int(sim.tick) > 1500: sim = _thrower(whole, str(stage.id), spot)
						var slot := str(sim.active_slot)
						var player: Dictionary = sim._players[slot]
						player.merge({"x": int(spot[0]), "z": int(spot[1]), "surface_id": str(spot[2]), "height": int(spot[3])}, true)
						var id := ""
						for item: Dictionary in whole.items:
							if id.is_empty() and CarriedItems.carriable(CarriedItems.item(sim.level, str(item.id))): id = str(item.id)
						sim._mechanisms.items[id] = CarriedItems.held(slot)
						sim._abilities[slot].cool = 0
						if not sim.has_method("throw_path"):
							wrong.append("no flight path to draw")
							break
						var path: Dictionary = sim.throw_path(slot, power, dir)
						if not _use(sim, [power, dir]):
							wrong.append("%s %s %s p%d %d: not thrown" % [chapter[0], stage.id, str(spot), power, dir])
							continue
						seen += 1
						var points: Array = path.points
						if points.size() - 1 > int(path.touch): slid += 1
						var off := ""
						for index in range(1, points.size()):
							var now: Dictionary = sim._mechanisms.items[id]
							if index < points.size() - 1:
								if not CarriedItems.in_flight(now) or _place(now) != _place(points[index]): off = "tick %d at %s, the aim had %s" % [index, str(now), str(points[index])]
							elif bool(path.lost):
								if not CarriedItems.is_away(now) or not sim.finished: off = "the aim said lost, it is %s" % str(now)
							# A current that takes what lands at its mooring on that same tick (Fog Marsh's bend) carries it on.
							elif now != path.rest and not (("item_landed:" + id) in sim._events and not str(path.rest.get("spot", "")).is_empty() and not str(now.get("spot", "")).is_empty()): off = "rests %s, the aim had %s" % [str(now), str(path.rest)]
							if not off.is_empty(): break
							if index < points.size() - 1: sim.step({})
						if bool(path.lost): lost += 1
						if not off.is_empty(): wrong.append("%s %s from %s p%d %d: %s" % [chapter[0], stage.id, str(spot), power, dir, off])
	_check(seen > 200 and slid > 0 and lost > 0 and wrong.is_empty(), "In every latest chapter with items, every tick of a throw is the aim's flight and it rests where that ends (%d throws, %d slide on, %d lost; %s)" % [seen, slid, lost, str(wrong.slice(0, 4))])

# --- The sweep: where the arc comes down never sticks ---------------------------------

## Where the aim says the arc comes down for (power, dir): the flight's touch point, or, on a
## build without a flight, its marker.
## A throw a prop or a wall stops (its "bonk") comes back as Vector3i(x, z, 1), else (x, z, 0).
static func _comes_down(sim: RefCounted, slot: String, power: int, dir: int) -> Vector3i:
	if sim.has_method("throw_path"):
		var path: Dictionary = sim.throw_path(slot, power, dir)
		var touch: Dictionary = path.points[int(path.touch)]
		return Vector3i(int(touch.x), int(touch.z), 1 if bool(path.get("bonk", false)) else 0)
	var landing: Dictionary = sim.throw_landing(slot, power, dir)
	return Vector3i(int(landing.x), int(landing.z), 0)

## The stalls of a sweep across the whole cone round `facing` at `power` from where `sim`'s pip
## stands: runs of STALL_STEPS or more 1 degree steps where the aim moved on at least 3 cm a
## step and the landing stood still.
func _stalls(sim: RefCounted, power: int, facing: int) -> Array:
	var slot := str(sim.active_slot)
	var player: Dictionary = sim._players[slot]
	var found: Array = []
	var run := 0
	var before := Vector2i.ZERO
	var aimed_before := Vector2i.ZERO
	for offset in range(-Abilities.THROW_CONE_DEG, Abilities.THROW_CONE_DEG + 1):
		var dir := posmod(facing + offset, 360)
		var met := _comes_down(sim, slot, power, dir)
		var down := Vector2i(met.x, met.y)
		var aimed := Abilities.throw_target(int(player.x), int(player.z), power, dir)
		if offset > -Abilities.THROW_CONE_DEG:
			if met.z == 0 and down.distance_to(before) < 1.0 and aimed.distance_to(aimed_before) >= 3.0: run += 1
			else:
				if run >= STALL_STEPS: found.append([power, dir - run, dir - 1, before])
				run = 0
		before = down
		aimed_before = aimed
	if run >= STALL_STEPS: found.append([power, "to the cone's edge", before])
	return found

## Power 0 to 100 in steps of 5 toward `dir` from where `sim`'s pip stands: the first step where
## the arc comes down more than BACK_CM nearer the pip with no prop or wall to stop it, as
## [power, from cm, to cm], else [].
func _backward(sim: RefCounted, dir: int) -> Array:
	var slot := str(sim.active_slot)
	var feet := Vector2i(int(sim._players[slot].x), int(sim._players[slot].z))
	var reach := -1.0
	for power in range(0, 101, 5):
		var met := _comes_down(sim, slot, power, dir)
		var now := Vector2i(met.x, met.y).distance_to(feet)
		if met.z == 0 and reach - now > BACK_CM: return [power, int(reach), int(now)]
		reach = now
	return []

func _sweep_never_sticks() -> void:
	# The owner's (2026-12-20): from the well floor at the foot of the rope bridge, toward the
	# tower. Every aim that came down on the bridge rested on the tower's edge, so the marker
	# stood there while the sweep went on, then jumped.
	var owner := _well_at(1190, 16, "well-floor", 0)
	var stuck: Array = []
	for power in [40, 60, 80, 100]: stuck.append_array(_stalls(owner, power, 0))
	_check(stuck.is_empty(), "From the well floor toward the tower, where the arc comes down moves on with every degree of the sweep (%s)" % str(stuck.slice(0, 4)))
	# Every latest chapter with items, from every floor's middle and corners, eight ways, three powers.
	var sweeps := 0
	var spread := 0
	var all: Array = []
	var lines := 0
	var nearer: Array = []
	for chapter: Array in _item_chapters():
		var whole: Dictionary = chapter[1]
		for stage: Dictionary in whole.stages:
			var probe := Simulation.new()
			probe.simulation_version = int(whole.simulation_version)
			probe._reset_trusted(whole, str(stage.id), JourneyCatalog.initial_checkpoint(whole), {}, "a", [])
			for spot: Array in _stands(probe.level, 1):
				var sim := _thrower(whole, str(stage.id), spot)
				if sim == null: continue
				spread += 1
				if spread % 2 == 1: continue
				var facing := (spread * 53) % 360
				for power in [30, 90]:
					sweeps += 1
					for stall: Array in _stalls(sim, power, facing): all.append([chapter[0], stage.id, spot.slice(0, 3)] + stall)
				if spread % 4 == 0:
					lines += 1
					var back := _backward(sim, facing)
					if not back.is_empty(): nearer.append([chapter[0], stage.id, spot.slice(0, 3), facing] + back)
	_check(sweeps > 150 and all.is_empty(), "In every latest chapter, no 1 degree sweep has the landing stand still while the aim moves on (%d sweeps; %s)" % [sweeps, str(all.slice(0, 4))])
	_check(lines > 50 and nearer.is_empty(), "In every latest chapter, more power never brings the arc down more than %d cm nearer unless a prop or a wall stops it (%d lines; %s)" % [BACK_CM, lines, str(nearer.slice(0, 4))])
	# The aim's own dot on the band (throw_aim.gd) turns exactly with the sweep, a degree a step.
	var even := true
	var from := Vector2(1190, 16)
	for offset in range(-Abilities.THROW_CONE_DEG, Abilities.THROW_CONE_DEG):
		var a := Vector2(ThrowAim._offset_at(offset, 480.0).x, ThrowAim._offset_at(offset, 480.0).z)
		var b := Vector2(ThrowAim._offset_at(offset + 1, 480.0).x, ThrowAim._offset_at(offset + 1, 480.0).z)
		if absf(a.distance_to(b) - 4.8 * deg_to_rad(1.0)) > 0.0005: even = false
	_check(even and from != Vector2.ZERO, "The aim's dot on the band moves the same small step for every degree")

# --- On screen: the marker is where the item lands ------------------------------------

## The well's latest key.
func _well_key() -> String:
	for key: String in Registry.keys():
		if Registry.latest_key(key) == key and str(Registry.definition(key).get("id", "")) == "the-wishing-well": return key
	return ""

## The chapter's world for `key`, built and showing `sim`, with a camera 8 m off looking at the pip.
func _world_for(key: String, sim: RefCounted) -> Array:
	var whole := Registry.definition(key)
	var world: Node3D = Registry.world_script(key).new()
	world.descriptor_override = Registry.descriptor(key)
	root.add_child(world)
	world.set_process(false)
	await world.load_level(whole)
	world.show_stage(whole.stages.filter(func(stage: Dictionary) -> bool: return str(stage.id) == str(sim.stage.id))[0])
	world.present_history(JourneyCatalog.initial_checkpoint(whole))
	world.present(sim.snapshot(), true)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	return [world, camera]

## Looks the camera at `at` from 8 m up and back.
static func _look(camera: Camera3D, at: Vector3) -> void:
	camera.look_at_from_position(at + Vector3(0, 6, 5.3), at, Vector3.UP)

## An aim on `world`'s pip for `slot`, wired as the screen wires it (relay_preview.gd).
func _aim_for(app: Node, world: Node3D, camera: Camera3D, slot: String) -> Control:
	var aim := ThrowAim.new()
	root.add_child(aim)
	if app.has_method("_throw_path"): aim.path_of = app._throw_path.bind(slot)
	else: aim.set("landing_of", app._throw_landing_offset.bind(slot))
	aim.start(world, camera, world.actors[slot], 0)
	return aim

## The marker against the landed item, and the drawn flight against the arc, for a throw of
## (power, dir) from `sim` now, on `world` (showing `sim`); "" when they agree, else what differs.
func _throw_on_screen(world: Node3D, camera: Camera3D, sim: RefCounted, power: int, dir: int) -> String:
	var slot := str(sim.active_slot)
	var app := Preview.new()
	app.sim = sim
	app.world = world
	var aim := _aim_for(app, world, camera, slot)
	aim._phase = "aim"
	aim._power = power
	var shown: Dictionary = aim.landing(power, dir)
	var path: Dictionary = aim._flight(power, dir) if aim.has_method("_flight") else {}
	aim.close()
	aim.free()
	app.free()
	var id := CarriedItems.held_by(sim._mechanisms.items, slot)
	var piece: RefCounted = world._item_pieces[id]
	if not _use(sim, [power, dir]): return "not thrown"
	var problem := ""
	var points: PackedVector3Array = path.get("points", PackedVector3Array())
	var index := 1
	while true:
		world.present(sim.snapshot(), false)
		world._process(1.0 / 30.0)
		var state: Dictionary = sim._mechanisms.items[id]
		if not CarriedItems.in_flight(state): break
		if index < points.size() - 1 and (piece.root.global_position as Vector3).distance_to(points[index]) > FLIGHT_M and problem.is_empty(): problem = "tick %d drawn at %s, the arc had %s" % [index, str(piece.root.global_position), str(points[index])]
		index += 1
		sim.step({})
	if CarriedItems.is_away(sim._mechanisms.items[id]): return problem if bool(shown.lost) else "lost, the marker said dry"
	if bool(shown.lost): return "landed, the marker said lost"
	var drawn := camera.unproject_position((piece.root.global_position as Vector3) + Vector3(0, ThrowAim.LIFT, 0))
	if drawn.distance_to(shown.point) > MARKER_PX: problem = "marker %s, landed item drawn at %s (%.1f px)" % [str(shown.point), str(drawn), drawn.distance_to(shown.point)]
	if path.is_empty() and problem.is_empty(): problem = "no flight to draw"
	return problem

func _marker_is_where_it_lands() -> void:
	var key := _well_key()
	_check(not key.is_empty(), "The Wishing Well is a latest chapter")
	var wrong: Array = []
	var seen := 0
	var made: Array = await _world_for(key, _well_at(-300, 220, "garden", 0))
	var world: Node3D = made[0]
	var camera: Camera3D = made[1]
	world.reduced_motion = true
	# Thrown at once after a short walk (the pip's drawn body still easing after it), and again
	# standing, from the well floor at the foot of the rope bridge, the cliff top and the garden:
	# toward the tower, the bridge, the terrace and the water, each power.
	for case: Array in [[1150, 0, "well-floor", 0, 0], [1190, 16, "well-floor", 0, 0], [600, -150, "cliff", WishingWell.CLIFF, 0], [1180, -120, "cliff", WishingWell.CLIFF, 330], [-300, 220, "garden", 0, 0]]:
		for walked: bool in [true, false]:
			for turn in [-20, -4, 3, 30]:
				var dir := posmod(int(case[4]) + turn, 360)
				for power in [10, 45, 60, 80, 100]:
					var sim := _well_at(int(case[0]), int(case[1]) - (40 if walked else 0), str(case[2]), int(case[3]))
					var slot := str(sim.active_slot)
					world.present(sim.snapshot(), true)
					if walked:
						# A few ticks' walk back to the spot, drawn at 60 frames a second, so the body lags.
						for _tick in range(8):
							sim.step({"move_z": 1.0})
							world.present(sim.snapshot(), false)
							world._process(1.0 / 60.0)
					var player: Dictionary = sim._players[slot]
					_look(camera, world.terrain.global_transform * Vector3(float(player.x) / 100.0, float(player.height) / 100.0, float(player.z) / 100.0))
					var problem := _throw_on_screen(world, camera, sim, power, dir)
					seen += 1
					if not problem.is_empty(): wrong.append("%s%s p%d %d: %s" % [str(case.slice(0, 3)), " walked" if walked else "", power, dir, problem])
	world.free()
	camera.free()
	_check(seen >= 200 and wrong.is_empty(), "On screen the marker is where the item lands and the arc is its flight, also just after a walk (%d throws, %d differ; %s)" % [seen, wrong.size(), str(wrong.slice(0, 4))])

# --- The pip while it aims, and an empty-handed tap -----------------------------------

func _aim_follows_the_pip() -> void:
	var app: Node = Preview.new()
	_check(app.has_method("_throw_still"), "The screen has one rule for the stick while a throw is aimed")
	if app.has_method("_throw_still"):
		app._ability_press = [50, 0]
		_check(app._throw_still(Vector2(1, 0)) == Vector2.ZERO, "On the tick it throws, the pip stands still, so the throw leaves from where the aim was drawn")
		app._ability_press = null
		_check(app._throw_still(Vector2(1, 0)) == Vector2(1, 0), "and walks again after")
	app.free()
	# Carried mid-aim (a deck, a shove): the aim is asked again each frame from where the pip stands
	# in the rules, so its feet and marker move with it, and the throw then leaves from there.
	var key := _well_key()
	var sim := _well_at(-300, 220, "garden", 0)
	var made: Array = await _world_for(key, sim)
	var world: Node3D = made[0]
	var camera: Camera3D = made[1]
	var slot := str(sim.active_slot)
	_look(camera, world.terrain.global_transform * Vector3(-3.0, 0.0, 2.2))
	var screen := Preview.new()
	screen.sim = sim
	screen.world = world
	var aim := _aim_for(screen, world, camera, slot)
	aim._phase = "aim"
	aim._power = 50
	aim._process(0.0)
	aim._offset = 0
	var before: Vector2 = aim.landing(50, 0).point
	var feet_before: Vector3 = aim._feet() if aim.has_method("_feet") else Vector3.ZERO
	(sim._players[slot] as Dictionary).z = int(sim._players[slot].z) - 40
	aim._process(1.0 / 60.0)
	var after: Vector2 = aim.landing(50, 0).point
	var feet_after: Vector3 = aim._feet() if aim.has_method("_feet") else Vector3.ZERO
	var path: Dictionary = sim.throw_path(slot, 50, 0) if sim.has_method("throw_path") else {}
	var want: Vector2 = camera.unproject_position((world.throw_path_points(path).points as PackedVector3Array)[-1] + Vector3(0, ThrowAim.LIFT, 0)) if not path.is_empty() else Vector2.INF
	_check(is_equal_approx(feet_before.distance_to(feet_after), 0.4) and after.distance_to(want) < MARKER_PX and before.distance_to(after) > 5.0, "Carried 40 cm mid-aim, the aim's feet and marker go with the pip (%s to %s, wanted %s)" % [str(before), str(after), str(want)])
	aim.free()
	screen.free()
	world.free()
	camera.free()

## The player copy as a loaded script, so a build without a line reads as "" (never a parse error).
static func _copy() -> Script:
	return load("res://presentation/player_copy.gd")

func _empty_hands_toast() -> void:
	var sim := _sim(level)
	_wear(sim, Catalog.THROW, 1)
	var stub := GDScript.new()
	stub.source_code = "extends CanvasLayer\nvar throw_aim: Control\nvar hinted := 0\nfunc hint_item(_reduced: bool) -> void:\n\thinted += 1\n"
	stub.reload()
	var app := Preview.new()
	app.sim = sim
	app.controls = stub.new()
	var refused: bool = app._refuse_without_item()
	var toast: Variant = app.get("_toast_line")
	var said := str((toast as Node).get("_current").get("text", "")) if toast is Node and is_instance_valid(toast) else ""
	_check(refused and app.controls.hinted == 1 and said == str(_copy().get_script_constant_map().get("ABILITY_NEEDS_ITEM", "")) and not said.is_empty(), "Throw tapped with nothing in hand says why in the screen's toast (%s)" % said)
	_fetch(sim)
	_check(not app._refuse_without_item(), "Holding the pipsport, the tap is not refused")
	app.controls.free()
	app.free()
