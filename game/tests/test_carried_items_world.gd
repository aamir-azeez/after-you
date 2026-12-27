extends SceneTree
## Rules 20's looks in the journey world (presentation/journey_world.gd
## _build_items, _present_items) on the witness level (tests/carried_items_level.gd),
## from the real engine's snapshots:
## - each item in its style (a pin by id, the slot's default, a float as a raft),
##   every style of both slots built (kit/pieces/carried_item.gd, current.gd);
## - picked up, the item is held over the carrier's head, its middle on the
##   spirit's carry point as the seed and the lens are; put down, it rests at its
##   place; a float rests on the water by the float rule (kit/floats.gd): its
##   keel its draft under the surface, its deck clear of it;
## - the both-hands ladder wears rungs, so a carrier's drop there has its cause;
## - the current's legs are bright while their wheel shows their value;
## - set down on a pad (a pan, a board, a floor button), the item rests on top
##   of it, sunk with it while held, never hidden inside it; every pad style
##   says how high its standing part stands (kit/pieces/pad.gd top);
## - what moves is kept whole by the static fold.
const World = preload("res://presentation/journey_world.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const Level = preload("res://tests/carried_items_level.gd")
const CarriedItemKit = preload("res://presentation/kit/pieces/carried_item.gd")
const Floats = preload("res://presentation/kit/floats.gd")
const CurrentKit = preload("res://presentation/kit/pieces/current.gd")
const Styles = preload("res://content/dressing/prop_styles.gd")
const IslandWorld = preload("res://presentation/island_world.gd")
const PadKit = preload("res://presentation/kit/pieces/pad.gd")
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var holder := IslandWorld.new()
	root.add_child(holder)
	for style: String in Styles.SLOTS.carried_item:
		var piece: RefCounted = CarriedItemKit.build(style, Vector3.ZERO, holder, {"id": style, "world": holder})
		_check(piece.style == style and _meshes(piece.root) > 0 and piece.moving_parts() == [piece.root], "Carried item %s builds and keeps its root moving" % style)
	_check(CarriedItemKit.build("teapot", Vector3.ZERO, holder).style == "parcel", "An unknown item style builds the parcel")
	_check(CurrentKit.MARKS.all(func(style: String) -> bool: return style in Styles.SLOTS.current) and Styles.SLOTS.current.has("bucket"), "The current slot offers the marks styles and the hoist")
	for style: String in CurrentKit.MARKS:
		var piece: RefCounted = CurrentKit.build(style, [{"from": Vector3.ZERO, "to": Vector3(2, 0, 0), "control_id": "c", "value": "v"}], holder)
		_check(piece.style == style and piece.moving_parts().size() == 2 and _meshes(piece.root) == 2 and (piece.moving_parts()[0].get_child(0) as MeshInstance3D).mesh.get_faces().size() >= 6 * 36, "Current %s lays its marks in a bright row and a faint one, one mesh a row" % style)
	_hoist(holder)
	_drift_raft(holder)
	for style: String in PadKit.STYLES:
		# Its goal plate is what a pip stands on (pad.gd).
		if style == "plate_crank": continue
		for held: bool in [false, true]:
			var pad: RefCounted = PadKit.build(style, Vector3(1, 0.5, 2), 0.3, holder)
			pad.set_held(held, true)
			var surface := _standing_top(pad)
			_check(pad.top() >= surface - 0.001 and pad.top() <= surface + 0.001, "A %s pad%s says its standing part's top (%.4f, meshes %.4f)" % [style, " held" if held else "", pad.top(), surface])
	holder.free()
	await _world()
	print("CARRIED ITEMS WORLD: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _world() -> void:
	var level := Level.definition()
	var start := Level.initial_checkpoint(level)
	var world: Node3D = World.new()
	world.descriptor_override = {"piece_styles": {"pipsport": "pipsport"}}
	root.add_child(world)
	world.reduced_motion = true
	world.set_process(false)
	await world.load_level(level)
	var pieces: Dictionary = world._item_pieces
	_check(pieces.has("pipsport") and pieces.pipsport.style == "pipsport" and pieces.raft.style == "raft", "The pipsport wears its pinned style and the float is a raft")
	_check(world._current_piece == null, "A stage with no current legs builds none")
	_check(_meshes_within(world.terrain, Rect2(-1.0, -0.32, 1.0, 0.64)) >= 8, "The both-hands ladder wears rungs")
	var keep: Array = world._static_keep()
	_check(keep.has(pieces.pipsport.root) and keep.has(pieces.raft.root), "Items are kept whole by the static fold")
	var sim := Simulation.new()
	sim.simulation_version = int(level.simulation_version)
	sim._reset_trusted(level, "hand-up", start, {}, "a")
	world.present(sim.snapshot(), true)
	_check(pieces.pipsport.root.get_parent() == world.terrain and pieces.pipsport.root.position.is_equal_approx(world._at({"position_cm": [-350, 80], "surface_id": "dock"})), "At first the pipsport rests in the post box")
	_check(pieces.raft.root.get_parent() == world.terrain and pieces.raft.moving(), "The raft floats at its mooring")
	var surface: float = world._item_point(sim.snapshot().mechanisms.items.raft).y
	_check(is_equal_approx(pieces.raft.root.position.y, surface - float(Floats.kind("raft").draft)), "The raft sits its draft deep, its deck over the water")
	_walk(sim, [-350, 60])
	sim.step({})
	sim.step({"interact": true})
	world.present(sim.snapshot(), true)
	var held: Node3D = pieces.pipsport.root
	var p0: Node3D = world.actors.get("p0")
	_check(p0 != null and pieces.pipsport.holder == p0 and held.get_parent() == world.terrain and (held.position + held.basis * pieces.pipsport.middle).is_equal_approx(p0.carry_point()), "Picked up, it is held over the carrier's head, on the carry point")
	_check(p0 != null and p0.carrying_seed and is_equal_approx(p0.carried_radius, pieces.pipsport.radius) and held.scale.is_equal_approx(Vector3.ONE), "The pip carries it at its own size, as it carries the seed")
	_walk(sim, [-250, 0])
	sim.step({})
	sim.step({"interact": true})
	world.present(sim.snapshot(), true)
	_check(pieces.pipsport.root.get_parent() == world.terrain and pieces.pipsport.root.position.is_equal_approx(world._at({"position_cm": [-250, 0], "surface_id": "dock"})) and pieces.pipsport.holder == null and not p0.carrying_seed, "Put down, it rests where the pip stood, and the pip's head is free")
	await world.show_stage(level.stages[1])
	var current: RefCounted = world._current_piece
	_check(current != null and current.style == "ripples" and current._legs.size() == 2, "The drift stage lays its two legs in the default style")
	var state: Dictionary = sim.snapshot()
	state.stage_id = "drift"
	state.controls = {"current": "south"}
	world.present(state, true)
	_check(current._legs.all(func(leg: Dictionary) -> bool: return not leg.live.visible and leg.faint.visible), "With the wheel south both legs are faint")
	state.controls = {"current": "north"}
	world.present(state, true)
	_check(current._legs.all(func(leg: Dictionary) -> bool: return leg.live.visible and not leg.faint.visible), "Turned north, both legs run bright")
	_check(world._static_keep().has(current._legs[0].live), "The current's rows are kept whole by the static fold")
	var board: RefCounted = world.pad_pieces.get("sluice-board")
	var floor_y: float = world._at({"position_cm": [-350, 300], "surface_id": "quay"}).y
	state.mechanisms = state.mechanisms.duplicate(true)
	state.mechanisms.items.pipsport = {"holder": "", "spot": "", "x": -350, "z": 300, "height": 0, "surface_id": "quay"}
	for pressed: bool in [false, true]:
		state.hold_pads = {"sluice-board": pressed}
		world.present(state, true)
		var y: float = pieces.pipsport.root.position.y
		_check(board != null and pieces.pipsport.root.visible and is_equal_approx(y, floor_y + board.top()) and y > floor_y + 0.02, "Set down on the board%s, the pipsport rests on top of it (%.3f over the floor)" % [" held" if pressed else "", y - floor_y])
	world.queue_free()
	await process_frame

## The raft: an item at a leg's end spot rides a raft that glides to the other
## end along the leg, frame by frame and never in one jump, and an immediate
## present snaps it there (the memory and a replay).
func _drift_raft(holder: Node3D) -> void:
	var start := Vector3(1, 0.5, 1)
	var end := Vector3(1, 0.5, -3)
	var piece: RefCounted = CurrentKit.build("chevrons", [{"from": start, "to": end, "control_id": "pool", "value": "HIGH", "from_id": "a", "to_id": "b"}], holder)
	piece.add_rafts(["pipsport"], holder)
	piece.reduced_motion = true
	_check(piece.carry("pipsport", "elsewhere") == null and not piece.moving(), "An item off the current's spots rides no raft")
	var seat: Vector3 = piece.carry("pipsport", "a", true)
	_check(seat.is_equal_approx(Vector3(start.x, start.y - 0.075 + 0.169, start.z)) and not piece.moving(), "At a leg's start the item sits on the raft's deck, the raft still")
	piece.carry("pipsport", "b")
	_check(piece.moving() and (piece.seat("pipsport") as Vector3).is_equal_approx(seat), "Sent to the end, the raft sets off from where it was")
	var last := (piece.seat("pipsport") as Vector3).z
	var biggest := 0.0
	for _frame in range(600):
		if not piece.moving(): break
		piece.advance(1.0 / 60.0)
		var z := (piece.seat("pipsport") as Vector3).z
		biggest = maxf(biggest, last - z)
		_check(z <= last + 0.0001, "The raft never turns back")
		last = z
	_check(is_equal_approx(last, end.z) and biggest <= CurrentKit.RAFT_SPEED / 60.0 + 0.001 and biggest > 0.01, "It drifts the whole leg in small steps of at most the raft's speed (%.3f m a frame)" % biggest)
	piece.carry("pipsport", "a", true)
	_check((piece.seat("pipsport") as Vector3).is_equal_approx(seat) and not piece.moving(), "An immediate present snaps it to its end")
	piece.carry("pipsport", "")
	_check(piece.seat("pipsport") == null, "Held, the item leaves the raft")
	piece.reduced_motion = false
	piece.carry("pipsport", "a", true)
	piece.carry("pipsport", "b")
	for _frame in range(10): piece.advance(1.0 / 60.0)
	var raft_root: Node3D = piece._rafts.pipsport.piece.root
	piece.carry("pipsport", "")
	_check(piece.seat("pipsport") == null and piece.moving() and raft_root.visible, "Picked up mid-glide, the item leaves and the empty raft sails on")
	for _frame in range(600):
		if not piece.moving(): break
		piece.advance(1.0 / 60.0)
		if not raft_root.visible: break
	_check(raft_root.visible and (piece._rafts.pipsport.at as Vector3).is_equal_approx(end), "The empty raft finishes its glide and rests moored there, still drawn")
	_there_and_back(piece, raft_root, start, end)

## A raft sent there and back stays drawn on every frame, whole (never faded),
## on the water at its bob, and moves in steps of at most its speed: it never
## pops in or out, nor jumps, at a mooring or on the way.
func _there_and_back(piece: RefCounted, raft_root: Node3D, start: Vector3, end: Vector3) -> void:
	var seen := 0
	var jumps := 0
	var last := Vector3.INF
	var fader: RefCounted = piece._rafts.pipsport.fader
	for leg: Array in [["b", "a"], ["a", "b"], ["b", "a"]]:
		piece.carry("pipsport", str(leg[0]), true)
		piece.carry("pipsport", str(leg[1]))
		for _frame in range(600):
			if (piece._rafts.pipsport.at as Vector3).is_equal_approx(piece._rafts.pipsport.target): break
			piece.advance(1.0 / 60.0)
			seen += 1
			var at: Vector3 = piece._rafts.pipsport.at
			if not raft_root.visible or not is_equal_approx(fader.strength, 1.0): jumps += 1
			if last != Vector3.INF and last.distance_to(at) > CurrentKit.RAFT_SPEED / 60.0 + 0.001: jumps += 1
			last = at
		piece.advance(1.0 / 60.0)
		if not raft_root.visible: jumps += 1
	_check(seen > 100 and jumps == 0, "Sent there and back and there again, the raft is drawn whole on all %d frames and never jumps (%d breaks)" % [seen, jumps])
	piece.carry("pipsport", "")
	_check(raft_root.visible, "Picked up at a mooring, the empty raft stays moored in view")

## The hoist: a bucket at the leg's start goes up off it, across and down onto
## the end while its wheel shows the leg's value (snapped on an immediate
## present, run on at its own speed otherwise), back down when the wheel
## turns, and an item in it rides on its floor; one already at the end when
## the leg starts to run waits there until the bucket arrives.
func _hoist(holder: Node3D) -> void:
	var start := Vector3(1, 0, 1)
	var end := Vector3(1.4, 1.2, -3)
	var piece: RefCounted = CurrentKit.build("bucket", [{"from": start, "to": end, "control_id": "pool", "value": "HIGH", "from_id": "bucket", "to_id": "bucket-top"}], holder)
	var bucket: Node3D = piece._legs[0].bucket
	_check(piece.style == "bucket" and piece.moving_parts().size() == 3 and bucket.position.is_equal_approx(start) and not piece.moving(), "The hoist builds its trolley, rope and bucket as its moving parts, the bucket at the start")
	_check(piece.carry("pipsport", "bucket") is Vector3 and (piece.carry("pipsport", "bucket") as Vector3).is_equal_approx(start + Vector3(0, CurrentKit.SEAT, 0)), "An item resting at the start sits on the bucket's floor")
	piece.present({"controls": {"pool": "HIGH"}}, true)
	_check(bucket.position.is_equal_approx(end) and not piece.moving(), "Presented at once with the wheel right, the bucket stands at the end")
	piece.present({"controls": {"pool": "LOW"}})
	_check(piece.moving() and bucket.position.is_equal_approx(end), "Turned back, it starts down from where it stood")
	piece.advance(0.02)
	_check(bucket.position.x == end.x and bucket.position.y > end.y + 0.01 and bucket.position.y <= end.y + CurrentKit.TRAVEL_OVER + 0.001, "It lifts off the end first, over the higher floor")
	for _frame in range(600):
		if not piece.moving(): break
		piece.advance(1.0 / 60.0)
	_check(bucket.position.is_equal_approx(start) and not piece.moving(), "Then it runs back across and sets down at the start")
	var line := float(piece._legs[0].line)
	var rope: Node3D = piece._legs[0].rope
	_check(is_equal_approx(rope.position.y + rope.scale.y / 2.0, line - CurrentKit.HOOK) and is_equal_approx(rope.position.y - rope.scale.y / 2.0, start.y + CurrentKit.BAIL_TOP), "Its rope runs from the trolley's hook down to the bail")
	piece.carry("pipsport", "bucket")
	piece.present({"controls": {"pool": "HIGH"}})
	var midway := false
	for _frame in range(600):
		if not piece.moving(): break
		piece.advance(1.0 / 60.0)
		var seat: Variant = piece.carry("pipsport", "bucket-top")
		midway = midway or (seat is Vector3 and (seat as Vector3).y > start.y + 0.5 and (seat as Vector3).z < start.z - 0.5)
	_check(midway and (piece.carry("pipsport", "bucket-top") as Vector3).is_equal_approx(end + Vector3(0, CurrentKit.SEAT, 0)), "Sent up with an item in it, the item rides the bucket all the way to the end")
	piece.present({"controls": {"pool": "LOW"}}, true)
	_check(piece.carry("pipsport", "bucket-top") == null, "Back down, the item stays on the floor at the end")
	piece.present({"controls": {"pool": "HIGH"}})
	_check(piece.carry("pipsport", "bucket-top") == null, "An item already at the end waits there while the bucket comes up")
	var board: RefCounted = CurrentKit.build("bucket", [{"from": start, "to": end, "control_id": "", "value": "", "from_id": "bucket", "to_id": "bucket-top", "ticks": 40, "when": {"pad_id": "winding-board"}}], holder, Callable(), {"pressure_pads": [{"id": "winding-board", "surface_id": "deck", "position_cm": [0, 0], "height_cm": 0, "radius_cm": 32, "owner_slot": ""}]})
	var standing := {"p0": {"x": 0, "z": 0, "height": 0, "surface_id": "deck"}, "p1": {"x": 500, "z": 500, "height": 0, "surface_id": "deck"}}
	board.present({"controls": {}, "players": standing, "mechanisms": {"controls": {}, "levers": {}, "items": {}}, "hoists": {"bucket": 40}})
	_check((board._legs[0].bucket as Node3D).position.is_equal_approx(end) and not board.moving(), "A leg wound from a board stands where the sim's hoists have it, at once: at the end")
	board.present({"controls": {}, "players": standing, "mechanisms": {"controls": {}, "levers": {}, "items": {}}, "hoists": {"bucket": 20}})
	_check(is_equal_approx(float(board._legs[0].shown), 0.5) and not board.moving(), "halfway along at half its ticks")
	standing.p0.x = 300
	board.present({"controls": {}, "players": standing, "mechanisms": {"controls": {}, "levers": {}, "items": {}}, "hoists": {"bucket": 0}})
	_check((board._legs[0].bucket as Node3D).position.is_equal_approx(start), "and back at its start at 0")

func _walk(sim: RefCounted, target: Array) -> void:
	for axis: String in ["x", "z"]:
		for _step in range(300):
			var distance := int(target[0 if axis == "x" else 1]) - int(sim._players[sim.active_slot][axis])
			if absi(distance) <= 1: break
			sim.step({"move_" + axis: clampf(float(distance) / 8.0, -1.0, 1.0)})

## The top of a pad's standing part over its floor: its wide meshes (the
## disc, the dish, the planks), not its rim ring, its mark or a windlass.
func _standing_top(pad: RefCounted) -> float:
	var part: Node3D = pad._dish
	var floor_y: float = pad.root.global_position.y
	var top := -INF
	for found: Node in part.find_children("*", "MeshInstance3D", false, false):
		var mesh := found as MeshInstance3D
		if mesh == pad.rim: continue
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		if box.size.x >= 0.3: top = maxf(top, box.end.y - floor_y)
	return top

func _meshes(node: Node) -> int:
	return node.find_children("*", "MeshInstance3D", true, false).size() + (1 if node is MeshInstance3D else 0)

## Meshes whose centre stands inside `rect` (x, z in metres) under `node`.
func _meshes_within(node: Node3D, rect: Rect2) -> int:
	var count := 0
	for mesh: Node in node.find_children("*", "MeshInstance3D", true, false):
		var at: Vector3 = node.to_local((mesh as Node3D).global_position)
		if rect.has_point(Vector2(at.x, at.z)): count += 1
	return count

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL: " + message)
