extends SceneTree
## The drive line (kit/drive_line.gd, the dressing's "drives"): The Falls' old mill board lets the mill wheel turn
## one timber line shaft, and the wheel's axle turns the sack lift's windlass. Checks it is built from the dressing's data
## (posts, runs, the bend, the uprights in their plates, the pinion, the gear, the catch, the windlass's disc and lifter), that
## its shafts and gears turn exactly with the wheel's own shown turn (the line RATIO times as fast, and the same
## angle at the same height, so a replay shows the same), that meshing gears turn opposite ways with their pegs
## clear and each upright turns with the cog on its top, that the pawl holds the toothed collar while the pad is up
## (rides its teeth as the wheel runs back, never through them) and stands clear while it is held, without turning
## the line, that no run goes bare further than SPAN_MAX, that the windlass's drum turns just while the sack moves
## whichever board lifts it, the lifter turning with it while the gate board is held, that its one rope runs up its
## mast and onto the hoist's line, over the pips' heads and clear of the goal's stand on screen, that a drive reaching further than REACH_MAX says
## why and is on the list below, that nothing but floor plates lies on the floor, and that no part of it, nor the
## wheel's own axle post, stands where a pip can walk (it has no collision: the published level's simulation must
## not change).
const Registry = preload("res://services/chapter_registry.gd")
const Catalog = preload("res://core/journey/the_falls_catalog.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
const DriveLine = preload("res://presentation/kit/drive_line.gd")
const Placement = preload("res://content/dressing/placement.gd")
const PropRules = preload("res://presentation/kit/prop_rules.gd")
const LevelLayout = preload("res://services/level_layout.gd")
const Pad = preload("res://presentation/kit/pieces/pad.gd")
const CurrentKit = preload("res://presentation/kit/pieces/current.gd")
const Runtime = preload("res://core/physical/runtime.gd")
const Look = preload("res://presentation/spirit_look.gd")
const Lift = preload("res://presentation/kit/pieces/lift.gd")
## Half the width (m) of a pip's body, under its head (kit/walk_reach.gd).
const BODY_HALF := 0.24
## A part lower than this (m) over a floor is in a pip's way: the top of its head leaf (spirit_look.gd).
const PIP_TOP := 1.0
## The drives allowed to reach past DriveLine.REACH_MAX (pad id -> why). An entry no drive matches fails.
const LONG_ALLOWED := {
	"gate-board": "the old mill's one line shaft: the board is 8.6 m from the wheel, with the pad and the wheel both fixed by the layout",
}
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	MemoryTrace.enabled = false
	root.size = Vector2i(1280, 720)
	var level: Dictionary = Catalog.definition()
	var world: Node3D = Registry.world_script("the-falls@1").new()
	root.add_child(world)
	world.reduced_motion = true
	world.load_level(level)
	for stage: Dictionary in level.stages:
		if stage.id == "the-old-mill": await world.show_stage(stage)
	world.set_process(false)
	var pieces: RefCounted = world.new_pieces
	var drives: Array = world.dressing.get("drives", [])
	_check(drives.size() == 1 and pieces._drives.size() == 1, "The old mill builds its one drive from the dressing")
	var line: RefCounted = pieces._drives[0].line
	var lift: RefCounted = pieces._drives[0].lift
	var data: Dictionary = drives[0]
	# Parts: the gear, the pinion, the bend's two cogs, the lip's runs and the two uprights.
	var gears := 0
	var runs := 0
	for spin: Dictionary in line._spin:
		if spin.axis == "z": gears += 1
		elif spin.part == "drive_shaft": runs += 1
	_check(gears == 4 and runs >= 4, "The drive has a gear, a pinion and a bend's two cogs (%d turning parts) and its shaft runs (%d)" % [gears, runs])
	_check(pieces.moving_nodes().has(line._spin[0].node), "Its turning parts are kept whole by the static fold")
	_check(world.new_pieces.shown_links().any(func(pair: Array) -> bool: return pair == ["gate-board", "current:hook"]), "The drive is the pad's shown link to the hoist: no pipe is drawn for it")
	# Reach: past REACH_MAX only with a reason, on the list.
	if line.reach > DriveLine.REACH_MAX:
		_check(LONG_ALLOWED.has(str(data.from)) and not str(data.get("long", "")).is_empty(), "A drive reaching %.1f m (most %.1f) names why in its data and is on LONG_ALLOWED" % [line.reach, DriveLine.REACH_MAX])
	for id: String in LONG_ALLOWED:
		_check(drives.any(func(entry: Dictionary) -> bool: return str(entry.from) == id and line.reach > DriveLine.REACH_MAX), "LONG_ALLOWED %s still matches a drive that reaches that far" % id)
	_check(line.longest_run <= DriveLine.SPAN_MAX, "No run goes bare further than %.1f m (longest %.2f)" % [DriveLine.SPAN_MAX, line.longest_run])
	_check_off_the_floor(line, level)
	# The line turns with the wheel, RATIO times as fast, and always the same at the same height.
	var shaft: Node3D = _turning(line, "drive_shaft")[0]
	var angles: Dictionary = {}
	for height: float in [3.2, 3.8, 4.4, 3.2]:
		_stand(lift, pieces, height)
		if not angles.has(height): angles[height] = shaft.rotation.x
		_check(is_equal_approx(absf(shaft.rotation.x), absf(lift.rim_turn()) * DriveLine.RATIO), "At %.1f m the shaft stands at %.1f times the wheel's turn" % [height, DriveLine.RATIO])
	_check(not is_equal_approx(float(angles[3.2]), float(angles[4.4])), "The shaft has turned between the wheel's two stops")
	_check(is_equal_approx(shaft.rotation.x, float(angles[3.2])), "Back at the first stop the shaft is where it was")
	# A wheel that does not move leaves the line still.
	var held := shaft.rotation.x
	pieces._turn_drives()
	pieces._turn_drives()
	_check(shaft.rotation.x == held, "A line whose wheel stands still does not move")
	_check_meshing(line, lift, pieces)
	_check_catch(line, lift, pieces, shaft)
	_check_windlass(world, line, lift, pieces)
	_check_rope(world, level)
	_check_axle_post(line, lift, pieces, level)
	_check_floor(line)
	print("DRIVE LINE: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	quit(1 if failures else 0)

## The wheel ride stood at `height`, the drives turned with it.
func _stand(lift: RefCounted, pieces: RefCounted, height: float) -> void:
	lift.set_height(height)
	lift.arrive(0.0)
	pieces._turn_drives()

## The turning parts of model part `part`, as their nodes.
func _turning(line: RefCounted, part: String) -> Array:
	return line._spin.filter(func(spin: Dictionary) -> bool: return spin.part == part).map(func(spin: Dictionary) -> Node3D: return spin.node)

## Meshing gears move the same way where they touch (so they turn opposite ways), an upright turns with the cog on its
## own top, both uprights turn together, and through the whole ride no peg of one bend cog comes nearer another's than a peg is thick.
func _check_meshing(line: RefCounted, lift: RefCounted, pieces: RefCounted) -> void:
	var cogs := _turning(line, "drive_cog")
	var gear: Node3D = _turning(line, "drive_gear")[0]
	var pinion: Node3D = _turning(line, "drive_pinion")[0]
	var uprights := _turning(line, "drive_upright")
	_check(cogs.size() == 2 and uprights.size() == 2, "The bend has two cogs and the line two uprights (%d, %d)" % [cogs.size(), uprights.size()])
	if cogs.size() != 2 or uprights.size() != 2: return
	var near: Node3D = uprights[0] if uprights[0].global_position.distance_to(pinion.global_position) < uprights[1].global_position.distance_to(pinion.global_position) else uprights[1]
	var far: Node3D = uprights[1] if near == uprights[0] else uprights[0]
	var bend: Vector3 = cogs[0].global_position
	var level: Vector3 = -cogs[0].get_parent().global_basis.z
	# Where the bend's cogs touch, and where the gear's bottom pegs meet the pinion's.
	var touches := {"bend": [cogs[0], cogs[1], bend + (level + Vector3.DOWN) * 0.145], "gear": [gear, pinion, pinion.global_position + (gear.global_position - pinion.global_position) * Vector3(1, 0, 1) * 0.262]}
	_stand(lift, pieces, 3.8)
	var before := {}
	for node: Node3D in [cogs[0], cogs[1], gear, pinion, near, far]: before[node] = node.global_transform
	_stand(lift, pieces, 3.81)
	var turned := func(node: Node3D, at: Vector3) -> Vector3: return node.global_transform * ((before[node] as Transform3D).affine_inverse() * at) - at
	for id: String in touches:
		var a: Vector3 = turned.call(touches[id][0], touches[id][2])
		var b: Vector3 = turned.call(touches[id][1], touches[id][2])
		_check(a.length() > 0.001 and a.distance_to(b) < a.length() * 0.1, "The %s's two gears move together where they mesh (%s, %s)" % [id, a, b])
	var side := func(node: Node3D) -> Vector3: return turned.call(node, node.global_position + Vector3(0.1, 0, 0))
	for pair: Array in [["far upright", far, "cog", cogs[1]], ["near upright", near, "pinion", pinion], ["near upright", near, "far upright", far]]:
		var a: Vector3 = side.call(pair[1])
		_check(a.length() > 0.001 and a.distance_to(side.call(pair[3])) < a.length() * 0.05, "The %s turns with the %s" % [pair[0], pair[2]])
	var closest := INF
	for step: int in range(121):
		_stand(lift, pieces, 3.2 + 0.01 * step)
		for one: int in range(8):
			for other: int in range(8): closest = minf(closest, _peg(cogs[0], one).distance_to(_peg(cogs[1], other)))
	_check(closest > 0.036, "The bend's pegs pass between each other (nearest %.3f m, a peg is 0.036 m thick)" % closest)
	_stand(lift, pieces, 3.2)

## The middle of a bend cog's peg `index` (model drive_line.py drive_cog).
func _peg(cog: Node3D, index: int) -> Vector3:
	var angle := TAU * index / 8.0
	return cog.global_transform * Vector3(cos(angle) * 0.145, sin(angle) * 0.145, -0.15)

## The catch: a pad let go leaves the pawl in the collar's teeth, riding them as the wheel runs and never through one;
## held, the lever lifts its tail and the pawl stands clear. The pad itself turns nothing, and each rod meets its eye.
func _check_catch(line: RefCounted, lift: RefCounted, pieces: RefCounted, shaft: Node3D) -> void:
	var collar: Node3D = line._ratchet.node
	var saw := func(angle: float) -> float: return lerpf(DriveLine.TOOTH_R0, DriveLine.TOOTH_R1, fposmod(angle / DriveLine.TOOTH, 1.0))
	# The model's teeth are the ones the pawl is posed by.
	var off := 0
	var toothed := 0
	for mesh: MeshInstance3D in ([collar] if collar is MeshInstance3D else []) + collar.find_children("*", "MeshInstance3D", true, false):
		for at: Vector3 in mesh.mesh.get_faces():
			var local: Vector3 = collar.global_transform.affine_inverse() * (mesh.global_transform * at)
			var radius := Vector2(local.y, local.z).length()
			if radius < DriveLine.TOOTH_R0 - 0.003: continue
			toothed += 1
			var angle := atan2(local.z, local.y)
			if absf(radius - float(saw.call(angle))) > 0.002 and absf(radius - DriveLine.TOOTH_R1) > 0.002 and absf(radius - DriveLine.TOOTH_R0) > 0.002: off += 1
	_check(toothed > 20 and off == 0, "The collar's saw teeth are where the pawl is posed for them (%d points, %d off)" % [toothed, off])
	# The nose's tip from the shaft's axis, and how far inside the tooth under it that is.
	var tip := func() -> Vector3: return line._pawl.global_transform * Vector3(0, DriveLine.PAWL_DOWN - DriveLine.NOSE_R, DriveLine.PAWL_IN)
	var clear := func() -> float:
		var local: Vector3 = collar.global_transform.affine_inverse() * (tip.call() as Vector3)
		return Vector2(local.y, local.z).length() - float(saw.call(atan2(local.z, local.y)))
	var reach := func() -> float:
		var from: Vector3 = (tip.call() as Vector3) - collar.global_position
		return Vector2(from.y, Vector2(from.x, from.z).length()).length()
	var lowest := 9.0
	var rides := 0.0
	var shallowest := 9.0
	for step: int in range(241):
		_stand(lift, pieces, 3.2 + 0.005 * step)
		lowest = minf(lowest, clear.call())
		rides = maxf(rides, float(reach.call()) - DriveLine.NOSE_R)
		shallowest = minf(shallowest, reach.call())
	_check(lowest > -0.008, "A let go pawl rides the teeth, never through one (%.3f m)" % lowest)
	_check(rides > 0.015 and shallowest < DriveLine.TOOTH_R0 + 0.012, "It lifts over each tooth and drops back into the next (%.3f, %.3f)" % [rides, shallowest])
	_stand(lift, pieces, 3.2)
	_check(float(reach.call()) < DriveLine.TOOTH_R1 - 0.02, "At the wheel's rest the pawl sits in the teeth (%.3f m from the axis)" % reach.call())
	var turn: float = lift.rim_turn()
	line.set_turn(turn + DriveLine.SEATED * DriveLine.TOOTH / DriveLine.RATIO + 0.002)
	_check(float(reach.call()) > DriveLine.TOOTH_R1 - 0.008, "The lifting way drives a tooth's steep face into the pawl (%.3f m)" % reach.call())
	line.set_turn(turn)
	var rest_lever: float = line._lever.rotation.z
	var rest_shaft := shaft.rotation.x
	var rest_collar := collar.rotation.x
	for share: float in [0.0, 1.0]:
		line.set_press(share)
		var tail: Vector3 = line._lever.global_transform * Vector3(DriveLine.LEVER_TAIL, 0, 0)
		var top: Vector3 = line._lever_rod.global_transform * Vector3.UP
		_check(top.distance_to(tail) < 0.005, "Pressed %.0f, the lever's rod meets its tail (%s, %s)" % [share, top, tail])
		var eye: Vector3 = line._pawl.global_transform * Vector3(0, -DriveLine.PAWL_EYE, DriveLine.PAWL_ROD)
		top = line._pawl_rod.global_transform * Vector3.UP
		_check(top.distance_to(eye) < 0.005, "Pressed %.0f, the pawl's rod meets its eye (%s, %s)" % [share, top, eye])
	_check(float(reach.call()) > DriveLine.TOOTH_R1 + 0.006, "A held pad draws the pawl clear of the teeth (%.3f m from the axis)" % reach.call())
	_check(line._lever.rotation.z > rest_lever + 0.05, "A pressed pad dips the lever")
	_check(shaft.rotation.x == rest_shaft and collar.rotation.x == rest_collar, "The pad itself turns neither the shaft nor its collar")
	line.set_press(0.0)

## The windlass's drum turns just as the sack does, whichever board is held, and so does the wheel on its mast, the way
## its rope runs; the lifter is up against its disc while the gate board is held and turns with it until the sack lands,
## past the wheel's own stop; the winding board alone leaves the wheel still. The sack starts quickly and coasts, and its
## stone rises as it goes.
func _check_windlass(world: Node3D, line: RefCounted, lift: RefCounted, pieces: RefCounted) -> void:
	var drum: Node3D = world.pad_pieces["winding-board"].pull_part()
	var leg: Dictionary = world._current_piece._legs[0]
	var disc: Node3D = drum.find_child("drive_disc", true, false)
	var lifter: Node3D = line._lifter
	_check(lifter != null and disc != null and leg.has("mast") and leg.has("weight"), "The windlass has its disc, its lifter, its mast's wheel and its stone")
	if lifter == null or disc == null or not leg.has("mast") or not leg.has("weight"): return
	var mast: Node3D = leg.mast.node
	var stone: Node3D = leg.weight.stone
	_check(mast.find_child("drive_disc", true, false) != null, "The mast's wheel is the drum's own disc")
	var gap := func() -> float: return disc.global_position.y - DriveLine.DISC_R - lifter.global_position.y
	var sack := func(share: float) -> Vector3:
		world._current_piece.present({"hoists": {"hook": roundi(share * int(leg.ticks))}})
		return leg.bucket.position
	# The winding board: the sack and the drum go together, the wheel and the lifter stand still and clear.
	_stand(lift, pieces, 3.2)
	line.set_press(0.0)
	var wheel: float = lift.rim_turn()
	var under := lifter.rotation.y
	var was: Vector3 = sack.call(0.0)
	var turned := drum.rotation.x
	var apart := 0
	var mast_was := mast.rotation.z
	var stone_was := stone.position.y
	var quick := 0.0
	for step: int in range(1, 41):
		var at: Vector3 = sack.call(step / 40.0)
		if (at.distance_to(was) > 0.0005) != (drum.rotation.x - turned > 0.0005): apart += 1
		# Winding in, the top of the mast's wheel goes back from the hoist, as its rope does, and as far.
		var rolled := (mast.rotation.z - mast_was) * CurrentKit.MAST_ROLL * signf(leg.end.x - drum.global_position.x)
		if absf(rolled - (drum.rotation.x - turned) * Pad.coil_radius()) > 0.0005 or stone.position.y <= stone_was: apart += 1
		mast_was = mast.rotation.z
		stone_was = stone.position.y
		was = at
		turned = drum.rotation.x
		if step == 20: quick = turned
	_check(apart == 0 and drum.rotation.x > TAU, "The drum, the mast's wheel and the stone go on just while the sack moves (%d steps apart, %.2f turns)" % [apart, drum.rotation.x / TAU])
	_check(quick > drum.rotation.x * 0.65, "Halfway through its time the sack is well past half its way (%.2f)" % (quick / drum.rotation.x))
	_check(lift.rim_turn() == wheel and lifter.rotation.y == under and float(gap.call()) > 0.03, "Wound by its own board, the wheel stands still and the lifter hangs clear (%.3f m)" % gap.call())
	sack.call(1.0)
	var full := drum.rotation.x
	world.pad_pieces["winding-board"].set_held(true)
	world.pad_pieces["winding-board"].set_held(false)
	_check(drum.rotation.x == full, "The pad itself does not turn the drum")
	# The gate board: up against the disc and turning with it, on past the wheel's stop, until the sack lands.
	sack.call(0.2)
	world.pad_pieces["gate-board"].set_held(true, true)
	_stand(lift, pieces, 3.8)
	_check(absf(gap.call()) < 0.002, "While the gate board's wheel turns the lifter stands against the disc (%.3f m)" % gap.call())
	var touch := Vector3(lifter.global_position.x + (disc.global_position.x - lifter.global_position.x), lifter.global_position.y, lifter.global_position.z)
	var on_disc := disc.global_transform.affine_inverse() * touch
	var on_lifter := lifter.global_transform.affine_inverse() * touch
	sack.call(0.21)
	_stand(lift, pieces, 3.81)
	var a: Vector3 = disc.global_transform * on_disc - touch
	var b: Vector3 = lifter.global_transform * on_lifter - touch
	_check(a.z * b.z > 0.0 and absf(b.x) < absf(b.z), "The lifter rubs the disc the way the drum winds in (%s, %s)" % [a, b])
	_stand(lift, pieces, 4.4)
	for share: float in [0.5, 0.75, 1.0]:
		var lifter_was := lifter.rotation.y
		sack.call(share)
		_check(absf(gap.call()) < 0.002 and not is_equal_approx(lifter.rotation.y, lifter_was), "With the wheel at its stop the lifter still turns with the drum, %.2f of the way (%.3f m)" % [share, gap.call()])
	world.pad_pieces["gate-board"].set_held(false, true)
	_stand(lift, pieces, 4.4)
	_check(float(gap.call()) > 0.03, "Let go, it drops clear (%.3f m)" % gap.call())
	sack.call(0.0)
	_check(is_zero_approx(drum.rotation.x), "Back down, the drum has unwound")
	_stand(lift, pieces, 3.2)

## The sack's one rope: off the windlass's drum, up its mast, over the pips' heads and onto the hoist's line; on screen it
## crosses neither the goal's stand nor the item outline over it.
func _check_rope(world: Node3D, level: Dictionary) -> void:
	var ropes: Array = world._current_piece.root.find_children("WinderRope_*", "MeshInstance3D", true, false)
	_check(ropes.size() == 1, "One rope lifts the sack (%d)" % ropes.size())
	if ropes.size() != 1: return
	var points: PackedVector3Array = (ropes[0] as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var leg: Dictionary = world._current_piece._legs[0]
	var line_end := Vector3(leg.end.x, float(leg.line), leg.end.z)
	var drum: Vector3 = world.pad_pieces["winding-board"].windlass()
	var near := func(at: Vector3) -> float: return Array(points).map(func(point: Vector3) -> float: return point.distance_to(at)).min()
	_check(float(near.call(line_end)) < 0.02, "It runs onto the hoist's line (%.3f m)" % near.call(line_end))
	_check(float(near.call(drum + Vector3(0, 0, 0.08))) < 0.13, "It leaves the drum's side (%.3f m)" % near.call(drum))
	var view := Placement.stage_view("the-falls@1", "the-old-mill", level)
	for index: int in range(1, points.size()):
		var a := points[index - 1]
		var b := points[index]
		if maxf(absf(a.x - drum.x), absf(b.x - drum.x)) < 0.3: continue
		for space: Dictionary in PropRules.walkable(view):
			if (space.rect as Rect2).grow(0.3).has_point(Vector2(b.x, b.z)) and minf(a.y, b.y) < float(space.y) + float(space.rise) + PIP_TOP and b.y > float(space.y): _check(false, "The rope at %s passes over a pip's head on %s" % [b, space.name])
	# On screen, along the camera's right and up.
	var camera: Camera3D = world.get_viewport().get_camera_3d()
	var seen := func(at: Vector3) -> Vector2: return Vector2(camera.global_basis.x.dot(at), camera.global_basis.y.dot(at))
	# The stand and the outline on it: from the goal's floor to just over the outline, as wide as the stand.
	var goal := Vector2(51.2, -4.9)
	var outlines: Array = world._spot_outlines.values().filter(func(node: Node3D) -> bool: return Vector2(_place(world, node).x, _place(world, node).z).distance_to(goal) < 1.2)
	_check(outlines.size() == 1, "The goal's stand has its item outline (%d)" % outlines.size())
	if outlines.size() != 1: return
	var middle := _place(world, outlines[0])
	var stand := Rect2(seen.call(middle), Vector2.ZERO)
	for x: float in [-0.35, 0.35]:
		for z: float in [-0.35, 0.35]:
			for y: float in [4.4, middle.y + 0.1]: stand = stand.expand(seen.call(Vector3(middle.x + x, y, middle.z + z)))
	var low := INF
	for step: int in range(201):
		var at: Vector2 = seen.call(Vector3(lerpf(line_end.x, drum.x, step / 200.0), float(leg.line), drum.z + 0.08))
		if at.x > stand.position.x - 0.05 and at.x < stand.end.x + 0.05: low = minf(low, at.y - stand.end.y)
	_check(stand.size.x > 0.3 and low < INF and low > 0.1, "On screen the rope passes %.2f m over the goal's stand and its outline (%s)" % [low, stand])

## Where `node` is in the terrain's space.
func _place(world: Node3D, node: Node3D) -> Vector3:
	return world.terrain.global_transform.affine_inverse() * node.global_position

## The wheel's own axle post stands on the lip beyond where a pip reaches, with room beside the pinion's upright.
func _check_axle_post(line: RefCounted, lift: RefCounted, pieces: RefCounted, level: Dictionary) -> void:
	var entry: Dictionary = pieces._platforms.filter(func(platform: Dictionary) -> bool: return platform.id == "wheel")[0]
	var centre := Vector2(lift.root.position.x, lift.root.position.z)
	var holder := Node3D.new()
	root.add_child(holder)
	Lift.build("wheel", Rect2(centre - entry.half, entry.half * 2.0), lift._bottom, lift._top, holder, {"toward": -lift._axle_out.z})
	var corners := _corners(holder.find_child("ride_post", true, false))
	var view := Placement.stage_view("the-falls@1", "the-old-mill", level)
	var hit: Array = []
	for space: Dictionary in PropRules.walkable(view):
		hit.append_array(corners.filter(func(at: Vector3) -> bool: return at.y > float(space.y) + 0.04 and at.y < float(space.y) + float(space.rise) + PIP_TOP and _reached(space, at.y, at.y).grow(-0.001).has_point(Vector2(at.x, at.z))))
	_check(corners.size() > 100 and hit.is_empty(), "The wheel's axle post stands clear of a pip (%d points, %s)" % [corners.size(), hit.slice(0, 3)])
	var upright: Vector3 = _turning(line, "drive_pinion")[0].global_position
	var near := corners.filter(func(at: Vector3) -> bool: return at.y > line._base and at.y < upright.y + 0.05 and Vector2(at.x - upright.x, at.z - upright.z).length() < 0.095)
	_check(near.is_empty(), "The post leaves the pinion's upright room (%s)" % [near.slice(0, 3)])
	holder.queue_free()

## Nothing of the drive lies along the floor: the plates it goes down through are all there is on it.
func _check_floor(line: RefCounted) -> void:
	var plates: Array = line.stands.filter(func(part: Dictionary) -> bool: return part.name == "drive_collar")
	_check(plates.size() == 5, "A plate at each upright, at the lip, at the pad and at the windlass (%d)" % plates.size())
	for part: Dictionary in line.stands:
		var rect: Rect2 = part.rect
		if float(part.high) <= line._base + 0.1 and part.name != "drive_collar": _check(maxf(rect.size.x, rect.size.y) < 0.5, "%s at %s does not run along the floor" % [part.name, rect])

## No part of the drive stands where a pip can walk: the footprint of every part (the gear and the uprights too) that
## reaches a walkable floor (wheel platform and decks too, and whatever crosses one below a pip's height) is clear of the drawn pip, head and body, wherever it can stand on every walking space of the stage (PropRules.walkable, the plan's
## floors, crossings and stairs the movement code runs on, its middle Runtime.PLAYER_RADIUS inside them).
## The drive is dressing with no collision, so a post there would be walked through.
func _check_off_the_floor(line: RefCounted, level: Dictionary) -> void:
	var view := Placement.stage_view("the-falls@1", "the-old-mill", level)
	# The pad's own board is floor pips already step on: its lever may lie inside that footprint, nothing else may.
	var board := Rect2()
	for spot: Dictionary in LevelLayout.spots(view):
		if str(spot.id) == "gate-board":
			var half := Pad.board_half(float(spot.radius_cm) / 100.0)
			board = Rect2(Vector2(float(spot.position_cm[0]), float(spot.position_cm[1])) / 100.0 - Vector2.ONE * half, Vector2.ONE * half * 2.0)
	var stood := 0
	var on_board := 0
	var flush := 0
	for part: Dictionary in line.stands:
		var rect: Rect2 = part.rect
		if part.name in ["drive_pad_lever", "drive_pad_hinge", "drive_pull"] and board.grow(0.18).intersects(rect):
			# The pad's own link hugs its frame: the lever reaches in under the board and its tail and rod reach just past it.
			if part.name == "drive_pad_lever": on_board += 1
			_check(board.grow(0.18).encloses(rect) and float(part.high) <= line._base + 0.12, "The pad's %s stays low against its frame %s (%s)" % [part.name, board, rect])
			continue
		if part.name == "drive_collar":
			# The plates are sunk flush in the floor: nothing of them stands higher than a hair over it.
			flush += 1
			var over: float = float(part.high) - (line._base if float(part.high) < line._base + 0.5 else 4.4)
			_check(over <= DriveLine.FLUSH, "%s lies flush in the floor (%.3f m over it, most %.2f)" % [part.name, over, DriveLine.FLUSH])
			continue
		if part.name == "drive_lifter":
			# It stands in the windlass's own row, behind the board, where a pip working the board does not reach.
			var row: Vector3 = line._lifter_at
			_check(Rect2(row.x - 0.12, row.z - 0.12, 0.24, 0.24).encloses(rect), "The lifter stays in the windlass's row (%s)" % rect)
			continue
		for space: Dictionary in PropRules.walkable(view):
			var top := float(space.y) + float(space.rise)
			if float(part.low) > top + PIP_TOP or float(part.high) < float(space.y): continue
			stood += 1
			_check(not _reached(space, float(part.low), float(part.high)).intersects(rect.grow(-0.001)), "%s at %s stands clear of a pip on %s" % [part.name, rect, space.name])
	# The pawl, let go and drawn, by its own corners: it swings, so a level box round it says too much.
	for share: float in [0.0, 1.0]:
		line.set_press(share)
		var corners := _corners(line._pawl)
		for space: Dictionary in PropRules.walkable(view):
			var hit := corners.filter(func(at: Vector3) -> bool: return at.y > float(space.y) + 0.04 and at.y < float(space.y) + float(space.rise) + PIP_TOP and _reached(space, at.y, at.y).grow(-0.001).has_point(Vector2(at.x, at.z)))
			_check(hit.is_empty(), "The pawl, pressed %.0f, stands clear of a pip on %s (%s)" % [share, space.name, hit.slice(0, 3)])
	line.set_press(0.0)
	_check(on_board == 1, "The pad has its own lever on its board")
	_check(flush == 5, "The five plates were found (%d) and lie flush" % flush)
	_check(stood >= 4, "The drive's floor posts were found (%d) to be checked" % stood)

## What the drawn pip reaches (m) between heights `low` and `high` wherever it can stand on `space`: its middle stays
## Runtime.PLAYER_RADIUS inside, its body is BODY_HALF wide and its head a rounded block (presentation/spirit_look.gd).
func _reached(space: Dictionary, low: float, high: float) -> Rect2:
	var half := 0.0
	for step: int in range(21):
		var up := clampf(lerpf(low, high, step / 20.0) - float(space.y), 0.0, float(space.rise) + PIP_TOP) if float(space.rise) == 0.0 else Look.HEAD_CENTER.y
		var off := absf(up - Look.HEAD_CENTER.y) / Look.HEAD_HALF.y
		half = maxf(half, maxf(BODY_HALF if up < Look.HEAD_CENTER.y else 0.0, Look.HEAD_HALF.x * pow(maxf(0.0, 1.0 - pow(off, Look.HEAD_POWER)), 1.0 / Look.HEAD_POWER)))
	return (space.rect as Rect2).grow(half - float(Runtime.PLAYER_RADIUS) / 100.0)

## Every corner of the meshes under `node`, in the world.
func _corners(node: Node3D) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for mesh: MeshInstance3D in [node] + node.find_children("*", "MeshInstance3D", true, false) if node is MeshInstance3D else node.find_children("*", "MeshInstance3D", true, false):
		for corner: Vector3 in mesh.mesh.get_faces():
			found.append(mesh.global_transform * corner)
	return found

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", what)
