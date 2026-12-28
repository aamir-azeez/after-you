extends SceneTree
## The one waterline foam (presentation/kit/waterline_foam.gd), proved once for everything that meets water:
## - a FLOAT: a hull's ring lies on the surface all through its bob (Floats.keel), and a raft, a carried item and
##   a current's raft all take it from the one component;
## - a SINK: a sinking part's foam shows only while its top breaks the surface, and a row of stones (a tide's logs,
##   the falls' stones) and a gate plank take it from the same component;
## - the one draw (one shader, one multimesh a piece), nothing built until a cut shows, nothing allocated while a
##   piece moves, and the one switch (set_enabled) the Effects setting will call;
## - the bridge deck keeps its own measured checks in test_piece_styles.gd (foam within 2 cm of the planks).
const WaterlineFoam = preload("res://presentation/kit/waterline_foam.gd")
const HullOutline = preload("res://presentation/kit/hull_outline.gd")
const Floats = preload("res://presentation/kit/floats.gd")
const Raft = preload("res://presentation/kit/pieces/raft.gd")
const CarriedItem = preload("res://presentation/kit/pieces/carried_item.gd")
const Current = preload("res://presentation/kit/pieces/current.gd")
const HopRow = preload("res://presentation/kit/hop_row.gd")
const Deck = preload("res://presentation/kit/pieces/deck.gd")
const TautBridge = preload("res://presentation/kit/pieces/taut_bridge.gd")
const Registry = preload("res://services/chapter_registry.gd")
## How close (m) the ring must lie to the surface.
## The crossing the stone row is laid over (cm: the simulation's rect).
const ROW_CM := [-100, 0, 100, 100]
const SLACK := WaterlineFoam.LIFT_STEP + 0.0002
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_component()
	_hull_outline()
	_float()
	_ride()
	_sink()
	_switch()
	_pieces()
	_one_draw()
	await _worlds()
	_cost()
	print("WATERLINE FOAM: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## What a piece sees of the component: nothing until a cut shows, then one multimesh, a line and a ring told apart.
func _component() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var foam: RefCounted = WaterlineFoam.build(host)
	foam.commit()
	_check(foam.node == null and host.get_child_count() == 0, "No cut, nothing built")
	foam.line(Vector3(0.0, 0.1, 0.0), 0.5, 1.0)
	foam.ring(Vector3(1.0, 0.1, 0.0), Vector2(0.8, 0.6), 0.5, 0.5, 0.3)
	foam.commit()
	var instances: MultiMesh = foam.node.multimesh
	_check(host.get_child_count() == 1 and foam.node.name == &"Waterline" and instances.visible_instance_count == 2 and foam.node.is_in_group(WaterlineFoam.GROUP), "Two cuts, one multimesh in the foam group")
	_check(foam.shape[0] < 0.0 and foam.shape[1] >= 0.0 and foam._colour(0).a >= 0.5 and foam._colour(1).a < 0.5, "A line and a ring are told apart")
	_check(instances.mesh.material is ShaderMaterial and (instances.mesh.material as ShaderMaterial).shader == preload("res://presentation/kit/waterline_foam.gdshader"), "It draws with the shared shader")
	foam.clear()
	foam.commit()
	_check(instances.visible_instance_count == 0, "A cleared set draws nothing")
	host.free()

## The OUTLINE: a ring hugs its piece's real cut at the water line (a box's corners, a cylinder's even edge, a prism's point),
## worked out once per mesh and slice, and falls back to the rounded box where there is nothing to cut.
func _hull_outline() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var boxy := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.8, 0.2, 0.4)
	boxy.mesh = box
	host.add_child(boxy)
	var round_one := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.3
	cylinder.bottom_radius = 0.3
	cylinder.height = 0.2
	cylinder.radial_segments = 48
	round_one.mesh = cylinder
	host.add_child(round_one)
	var cut: Dictionary = HullOutline.of(boxy, 0.0)
	var again: Dictionary = HullOutline.of(boxy, 0.0)
	_check(not cut.is_empty() and cut.row == again.row and cut.size.is_equal_approx(Vector2(0.8, 0.4)), "A box is cut once (cached) and measured: its cut is its footprint")
	_check(absf(_reach(cut.row, 0) - 0.5) < 0.01 and absf(_reach(cut.row, HullOutline.BINS / 8) - 0.5 * sqrt(2.0)) < 0.02, "A box's outline reaches its sides at half its size and its corners further")
	var curved: Dictionary = HullOutline.of(round_one, 0.0)
	var low := 1.0
	var high := 0.0
	for bin in HullOutline.BINS:
		low = minf(low, _reach(curved.row, bin))
		high = maxf(high, _reach(curved.row, bin))
	_check(not curved.is_empty() and high - low < 0.03, "A cylinder's outline is even all round")
	var foam: RefCounted = WaterlineFoam.afloat(boxy, Vector2(0.9, 0.5), 0.3, Vector2.ZERO, 0.0)
	_check(foam.shape[0] >= WaterlineFoam.HULL and foam._colour(0).a < 0.5 and foam.size[0].is_equal_approx(Vector2(0.8, 0.4)), "A float with a mesh hugs its outline")
	var flat := MeshInstance3D.new()
	flat.mesh = PlaneMesh.new()
	var bare: RefCounted = WaterlineFoam.afloat(flat, Vector2(0.9, 0.5), 0.3, Vector2.ZERO, 0.0)
	_check(bare.shape[0] < WaterlineFoam.HULL and bare.size[0] == Vector2(0.9, 0.5), "A mesh with nothing to cut falls back to the rounded box")
	flat.free()
	var empty := Node3D.new()
	var none: RefCounted = WaterlineFoam.afloat(empty, Vector2(0.9, 0.5), 0.3, Vector2.ZERO, 0.0)
	empty.free()
	_check(is_equal_approx(none.shape[0], 0.3), "A float with no mesh keeps the rounded box")
	host.free()
	HullOutline.release_cached()

## The outline's reach (box units) at `bin` of `row`, as the shader decodes it.
func _reach(row: int, bin: int) -> float:
	var pixel := HullOutline._image.get_pixel(bin, row)
	return (pixel.r8 * 256.0 + pixel.g8) / 65535.0

## A FLOAT: the ring lies on the surface as the hull bobs, at every clock and every water level.
func _float() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var foam: RefCounted = WaterlineFoam.afloat(host, Vector2(0.8, 0.72))
	var worst := 0.0
	for kind: String in ["raft", "rowboat", "flat"]:
		for level: float in [-0.36, 0.0, 1.45]:
			for step in range(40):
				var clock := float(step) * 0.17
				host.position.y = Floats.keel(kind, level, clock, 0.4, false)
				foam.lift_to(0, level - host.position.y + WaterlineFoam.FOAM_LIFT)
				worst = maxf(worst, absf(host.position.y + foam.at[0].y - (level + WaterlineFoam.FOAM_LIFT)))
	_check(worst < SLACK, "A hull's ring stays on the surface all through its bob (worst %.4f m)" % worst)
	_check(foam.count == 1 and foam.node.multimesh.visible_instance_count == 1 and foam.shown[0] == 1.0, "A float's foam is one ring, whole")
	host.free()

## A float that goes under: its foam is whole while its top is out, fades as the top goes under, is gone under water
## and clear of it, and is back when it comes up. A part named as the body is all the outline is cut from.
func _ride() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var body := MeshInstance3D.new()
	body.name = "Body"
	var box := BoxMesh.new()
	box.size = Vector3(0.4, 0.1, 0.2)
	body.mesh = box
	body.position.y = 0.05
	host.add_child(body)
	var leg := MeshInstance3D.new()
	leg.name = "Leg"
	leg.mesh = box
	leg.position = Vector3(1.0, 0.05, 0.0)
	host.add_child(leg)
	var foam: RefCounted = WaterlineFoam.afloat(host, Vector2(0.4, 0.2), 0.2, Vector2.ZERO, 0.03, ["Body"])
	_check(foam.size[0].is_equal_approx(Vector2(0.4, 0.2)) and is_equal_approx(foam.top, 0.1) and is_zero_approx(foam.foot), "The outline is the body's alone, its height measured")
	var seen: Array[float] = []
	# The hull's keel (m) against water at 0: above it, afloat, its top just under, gone under, and back up.
	for keel: float in [0.3, -0.03, -0.095, -0.3, -0.03]:
		host.position.y = keel
		foam.ride(-keel)
		seen.append(foam.shown[0])
		_check(absf(host.position.y + foam.at[0].y - WaterlineFoam.FOAM_LIFT) < SLACK, "The ring stays on the surface (keel %.3f)" % keel)
	_check(seen[0] == 0.0 and seen[1] == 1.0 and seen[2] > 0.0 and seen[2] < 1.0 and seen[3] == 0.0 and seen[4] == 1.0, "Above, afloat, half under, under, up again: %s" % str(seen))
	# A thin thing with a small mark on top, asked for a cut up at the mark, is still cut through its own body.
	var mark := MeshInstance3D.new()
	var dot := BoxMesh.new()
	dot.size = Vector3(0.05, 0.02, 0.05)
	mark.mesh = dot
	mark.position.y = 0.11
	body.add_child(mark)
	mark.position.y = 0.06
	var low: RefCounted = WaterlineFoam.afloat(host, Vector2(0.4, 0.2), 0.2, Vector2.ZERO, 0.11, ["Body"])
	_check(low.size[0].is_equal_approx(Vector2(0.4, 0.2)), "A cut asked over the hull's middle is taken at its middle: %s" % low.size[0])
	# A limb has its own ring, which goes where the limb goes and only while it is in the water.
	host.position = Vector3.ZERO
	var limbed: RefCounted = WaterlineFoam.afloat(host, Vector2(0.4, 0.2), 0.2, Vector2.ZERO, 0.03, ["Body", ["Leg"]])
	limbed.ride(0.03)
	var rested: Vector3 = limbed.at[1]
	_check(limbed.count == 2 and limbed.shown[1] == 1.0, "A limb in the water has a ring of its own")
	leg.position = Vector3(1.1, 0.3, 0.0)
	limbed.ride(0.03)
	_check(limbed.shown[1] == 0.0 and is_equal_approx(limbed.at[1].x, rested.x + 0.1), "The limb's ring follows it, and goes as it lifts clear")
	# The booklet rides high enough that bobbing never takes its cover (0.0375 m over its keel) near the water.
	var booklet := Floats.kind("pipsport")
	_check(0.0375 - float(booklet.draft) - float(booklet.bob) >= WaterlineFoam.FLOAT_FADE and Floats.keeps_rule("pipsport"), "A bobbing pipsport keeps its whole foam")
	host.free()

## A SINK: the foam shows by how far the part's top breaks the surface; a part that never touches the water builds nothing.
func _sink() -> void:
	var level := 0.5
	_check(WaterlineFoam.broke(level + 0.2, level - 1.0, level) == 1.0, "A part standing out of the water foams whole")
	_check(WaterlineFoam.broke(level - 0.1, level - 1.0, level) == 0.0, "A part sunk under the water has none")
	_check(WaterlineFoam.broke(level + 0.2, level + 0.1, level) == 0.0, "A part held over the water has none")
	var through := 0.0
	var last := -1.0
	var rises := true
	for step in range(21):
		var top := level + 0.1 - float(step) * 0.01
		var how := WaterlineFoam.broke(top, level - 1.0, level)
		through += 1.0 if how > 0.0 and how < 1.0 else 0.0
		if how > last + 0.0001 and last >= 0.0: rises = false
		last = how
	_check(through >= 2.0 and rises, "Sinking through the surface fades the foam out, never up (%d steps between)" % int(through))
	var host := Node3D.new()
	root.add_child(host)
	var foam: RefCounted = WaterlineFoam.build(host, "StoneFoam")
	foam.ring(Vector3(0.0, 0.0, 0.0), Vector2(0.5, 0.5), 0.9, 0.0)
	foam.surface(0.0, -0.2, -1.0)
	_check(foam.node == null, "A part under the water builds no foam")
	foam.surface(0.0, 0.1, -1.0)
	_check(foam.node != null and foam.shown[0] == 1.0 and is_equal_approx(foam.at[0].y, WaterlineFoam.FOAM_LIFT), "A part breaking the surface shows its ring on it")
	foam.surface(0.0, -0.015, -1.0)
	var half: float = foam.shown[0]
	_check(half > 0.0 and half < 1.0, "A part going under fades it (%.2f)" % half)
	foam.surface(0.0, -0.2, -1.0)
	_check(foam.shown[0] == 0.0, "A part gone under has none")
	foam.surface(0.3, 0.1, -1.0)
	_check(foam.shown[0] == 0.0 and is_equal_approx(foam.at[0].y, 0.3 + WaterlineFoam.FOAM_LIFT), "Water rising over a standing part takes the foam off it, and the ring follows the water")
	host.free()

## The one switch: every foam hides and shows together, and one built later follows it.
func _switch() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var foam: RefCounted = WaterlineFoam.afloat(host, Vector2(0.4, 0.4))
	WaterlineFoam.set_enabled(false)
	var later: RefCounted = WaterlineFoam.afloat(host, Vector2(0.4, 0.4))
	_check(not foam.node.visible and not later.node.visible, "Switched off, every foam hides, those built later too")
	WaterlineFoam.set_enabled(true)
	_check(foam.node.visible and later.node.visible, "Switched on, every foam shows again")
	host.free()

## The kit's pieces take the foam from the component: a raft told its water, a current's raft, a deck's stones, a gate.
func _pieces() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var stops: Array[Vector3] = [Vector3(0, 0, 0), Vector3(2, 0, 0)]
	var raft: RefCounted = Raft.build("logs", stops, Vector2(1.2, 0.9), host)
	_check(raft.root.get_node_or_null("Waterline") == null, "A raft told no water has no foam")
	raft.set_level(-0.1)
	var ring := raft.root.get_node_or_null("Waterline") as MultiMeshInstance3D
	_check(ring != null and ring.multimesh.visible_instance_count == 1, "A raft told its water foams at its hull")
	_check(absf(raft.root.position.y + raft._waterline.at[0].y - (-0.1 + WaterlineFoam.FOAM_LIFT)) < SLACK, "A raft's ring is on its water")
	raft.set_value(1, true)
	_check(absf(raft.root.position.x - 2.0) < 0.001 and absf(raft.root.position.y + raft._waterline.at[0].y - (-0.1 + WaterlineFoam.FOAM_LIFT)) < SLACK, "It stays on the water where the raft stops")
	var item: RefCounted = CarriedItem.build("raft", Vector3.ZERO, host, {"id": "x"})
	_check(item.root.get_node_or_null("Waterline") == null, "An item on land has no foam")
	item.rest(Vector3(0, 0.5, 0), host, true)
	var worst := 0.0
	for step in range(30):
		item.advance(0.1)
		worst = maxf(worst, absf(item.root.position.y + item._waterline.at[0].y - (0.5 + WaterlineFoam.FOAM_LIFT)))
	_check(item.root.get_node_or_null("Waterline") != null and worst < SLACK, "A floating item's hull foam stays on the surface as it bobs (%.4f)" % worst)
	var deck := Node3D.new()
	host.add_child(deck)
	Deck.lay("stones", deck, 1.0, 1.0, true, -1.0, 1.0, Deck.STONE_DROP, 0.0, ROW_CM)
	var rings: int = (deck.get_meta(WaterlineFoam.META) as RefCounted).count if deck.has_meta(WaterlineFoam.META) else -1
	var holders := HopRow.plan(ROW_CM, true, 0.0, 1.0).size()
	_check(rings > 0 and rings == holders, "A row of stones has a ring a stone (%d rings, %d stones)" % [rings, holders])
	host.free()

## One shader, one component: no piece draws foam of its own.
func _one_draw() -> void:
	var found: Array = []
	_scan("res://presentation", found)
	_check(found == ["res://presentation/kit/waterline_foam.gd"], "Only the shared component draws the waterline foam shader: %s" % [found])
	var shaders: Array = []
	_scan_shaders("res://presentation/kit", shaders)
	_check(not shaders.any(func(path: String) -> bool: return "foam" in path and not path.ends_with("waterline_foam.gdshader") and not path.ends_with("falls_foam.gdshader")), "No second foam shader sits beside it: %s" % [shaders])

func _scan(path: String, found: Array) -> void:
	for name: String in DirAccess.get_directories_at(path): _scan(path.path_join(name), found)
	for name: String in DirAccess.get_files_at(path):
		if name.ends_with(".gd") and "waterline_foam.gdshader" in FileAccess.get_file_as_string(path.path_join(name)): found.append(path.path_join(name))

func _scan_shaders(path: String, found: Array) -> void:
	for name: String in DirAccess.get_files_at(path):
		if name.ends_with(".gdshader"): found.append(path.path_join(name))

## The worlds: Tide's logs and the Falls' stones are one sinking path, Fog Marsh's raft and current take their foam from
## the same component, and a stone sinking foams only while it breaks the water.
func _worlds() -> void:
	var seen := {}
	for key: String in ["turn-of-the-tide@3", "the-falls@1", "fog-marsh@1"]:
		var level := Registry.definition(key)
		var script: Script = Registry.world_script(key)
		var checkpoint := Registry.initial_checkpoint(key)
		for stage: Dictionary in level.stages:
			var world: Node3D = script.new()
			root.add_child(world)
			world.reduced_motion = true
			world.set_process(false)
			await world.load_level(level)
			await world.show_stage(stage)
			world.present_history(checkpoint)
			if not world._stones.is_empty():
				for stone: Dictionary in world._stones.values():
					if stone.foam == null: continue
					seen[key + " stones"] = true
					_sunk_stone(world, stone, key)
					break
			if world.new_pieces != null:
				for entry: Dictionary in world.new_pieces._platforms:
					if entry.piece.get_script() == Raft and entry.piece._waterline != null: seen[key + " raft"] = true
			for piece: RefCounted in world.crossing_pieces.values():
				if piece.get_script() == TautBridge: seen[key + " bridge"] = true
			# No foam where the surface is not seen: a deck in a walled pit that is not flooded draws no cuts.
			for id: String in world.get("_sunk") if world.get("_sunk") != null else {}:
				if not world._deck_wet(id): _check((world._sunk[id].piece as RefCounted).waterline_cuts().is_empty(), "%s %s: a deck in a dry walled pit has no foam" % [key, id])
			var current: Variant = world.get("_current_piece")
			if current != null:
				for leg: Dictionary in current._legs:
					if leg.has("foam"): seen[key + " gate"] = true
				for raft: Dictionary in current._rafts.values():
					if raft.piece._waterline != null: seen[key + " item raft"] = true
			world.free()
	for need: String in ["turn-of-the-tide@3 stones", "the-falls@1 stones", "fog-marsh@1 raft"]: _check(seen.has(need), "%s foam from the shared component" % need)

## A stone sinks in steps: its ring shows while its top is over the surface, fades as it goes under, and is gone sunk;
## standing again it shows once more.
func _sunk_stone(world: Node3D, stone: Dictionary, key: String) -> void:
	var foam: RefCounted = stone.foam
	stone.down = false
	stone.tall = false
	world.reduced_motion = false
	stone.y = stone.rest
	world._stones_rest = -1
	world._sink_stones(0.0)
	var standing: float = foam.shown[0] if foam.count > 0 else -1.0
	var water: float = world._stone_level(stone)
	stone.down = true
	world._stones_rest = -1
	var between := 0
	for step in range(400):
		world._sink_stones(0.02)
		var how: float = foam.shown[0]
		if how > 0.0 and how < 1.0: between += 1
	var sunk: float = foam.shown[0]
	stone.down = false
	world._stones_rest = -1
	for step in range(400): world._sink_stones(0.02)
	var back: float = foam.shown[0]
	var over: bool = float(stone.rest) > water
	if over:
		_check(standing == 1.0 and sunk == 0.0 and back == 1.0, "%s: a stone over its water foams, sunk it does not, risen again it does (%.2f %.2f %.2f)" % [key, standing, sunk, back])
		_check(between >= 1, "%s: a stone foams out as it goes under (%d steps)" % [key, between])
	world.reduced_motion = true

## Cost: nothing allocated while a piece moves, and one compare at rest.
func _cost() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var foam: RefCounted = WaterlineFoam.afloat(host, Vector2(0.8, 0.7))
	var stones: RefCounted = WaterlineFoam.build(host, "StoneFoam")
	for index in range(4): stones.ring(Vector3(float(index), 0.0, 0.0), Vector2(0.6, 0.6), 0.9, 0.0)
	stones.surface(0.0, 0.1, -1.0)
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	var sizes := [foam.at.size(), stones.at.size()]
	var at_rest := Time.get_ticks_usec()
	for frame in range(2000): stones.surface(0.0, 0.1, -1.0)
	at_rest = Time.get_ticks_usec() - at_rest
	var moving := Time.get_ticks_usec()
	for frame in range(2000):
		var y := sin(float(frame) * 0.1) * 0.02
		foam.lift_to(0, y)
		stones.surface(y, 0.0, -1.0)
	moving = Time.get_ticks_usec() - moving
	_check(Performance.get_monitor(Performance.OBJECT_COUNT) == objects and sizes == [foam.at.size(), stones.at.size()], "Moving a float and a row of stones creates no object and grows no buffer")
	print("WATERLINE FOAM cost: %.2f us a frame at rest (4 stones), %.2f us a frame moving (a float and 4 stones)" % [float(at_rest) / 2000.0, float(moving) / 2000.0])
	host.free()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
