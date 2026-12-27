extends RefCounted
## World kit: a world's moving water, built from the chapter's water block
## (the descriptor's "water" file under content/water/). Everything a body of
## water needs comes from that data and the chapter definition: the water
## itself, the parapets on every floor edge that faces it, the sea walls where
## it ends in view, the walls round every crossing it can stand over while
## open (with a flood in a walled stub while it is shut), and the locks
## (kit/water_locks.gd) at every opening, from the same plan. Visual only:
## nothing here feeds back into a simulation, a recording or a checkpoint.
## How the water looks (ripples, the seabed, rings, glints) is its
## `look` (kit/water_look.gd), driven from these same steps.
##
## Each body is one mesh of its surface and the outer faces of its sides
## (none where it ends inside a floor, a wall or a pit standing in it), under a
## root that moves and stretches with the level, so the water always
## reaches down to the seabed. No face stands inside the water, where it would
## show through the surface as a band. Meshes and wall layouts depend only on
## the definition and the block, so they are worked out once per definition and
## shared (kit/definition_geometry.gd).
##
## The kit is a helper the world holds, never a node, and has no _process:
## everything it builds sits under the world's terrain, and the world calls it
## from its own build, present and frame steps, in this order:
##   start(stage, block, standing)  before the shared stage build (crossings read walled)
##   await build_bodies()       after the floors
##   await build_walls()        parapets, sea walls, walled crossings and floods
##   holds_water(node)          any wall of the world's own that holds water back:
##                              a basin's walls are the world's to build, before the locks
##   await build_locks(path)    last: the doors, spillways and walls at openings
##   present_controls(...)      each snapshot: where each body is going
##   show_floods(open)          each snapshot, once the crossings open or shut
##   occupy(spirits, routes)    each snapshot: walls fade, doors dip
##   advance(delta)             each frame: water, then doors, then fading walls
## A staged build gives the frame back through the world's _build_step.
## The world presentation/water_world.gd makes these calls; a world on the
## water extends it. A body whose "selector" is "" is still water: it rests at
## its one level whatever the controls show.
const Primitives = preload("res://presentation/kit/primitives.gd")
const DefinitionGeometry = preload("res://presentation/kit/definition_geometry.gd")
const WaterLocks = preload("res://presentation/kit/water_locks.gd")
const WallFade = preload("res://presentation/kit/wall_fade.gd")
const WaterLook = preload("res://presentation/kit/water_look.gd")
const WalkReach = preload("res://presentation/kit/walk_reach.gd")
const BigChange = preload("res://presentation/kit/big_change.gd")
const Surfaces = preload("res://presentation/kit/surfaces.gd")
## Water grid lines worked out between two build steps.
const LINES_PER_STEP := 8
## Wall layout samples (4 cm apart) worked out between two build steps.
const WALL_SAMPLES_PER_STEP := 48
## The shortest parapet run built (cm): anything shorter is a sliver past a corner.
const MIN_RUN_CM := 6.0
## How far (cm) the water runs in under a floor's edge where it never rises
## over that floor: past the wall a world stands a centimetre in under it, so
## it meets the floor's slab and wall at every level with no strip between.
## Where it can rise over the floor the water stops at the edge as at any hole
## (the inset short on the west and north): a parapet holds it there
## (_parapet_strips), or a crossing lands there, its deck over the edge and
## the locks' doors on the floor's side of it.
const UNDER_FLOOR_CM := 3
## How far (cm) the water stops short of a basin's west and north sides: inside
## the walls a world stands centred on its edge (at least 6 cm thick).
const BASIN_INSET_CM := 2
## How far (cm) the water runs out under a sea wall (which stands 1.5 cm past
## the water's end, 12 cm thick), less the block's inset on the sides toward
## the camera: it ends inside the wall on every side.
const UNDER_SEA_WALL_CM := 7
## How far (cm) a sea wall runs on past a corner of its water, to meet the wall
## along the next side (it stands 1.5 cm out, 12 cm thick).
const SEA_WALL_CORNER_CM := 13.5

## The world that holds the kit: its terrain, chapter_definition,
## reduced_motion and _build_step.
var host: Node3D
## The chapter's water block; {} when it has none.
var water: Dictionary = {}
## Each body's root by body id, built for the shown stage. Its metas: "target"
## (the level it is going to), "shown" (where it stands this frame) and, while
## a closing crossing paces it, "rate".
var bodies: Dictionary = {}
## Crossings that may be open while their water stands above the deck: walled
## and kept out of the water, a sealed pit that stays dry (a walled stub floods
## while shut). Worked out by start(), before the shared stage build.
var walled: Array[String] = []
## Of those, the crossings walled only because they can be kept (entered while
## open, so walked later even when the water covers them).
var kept_walled: Array[String] = []
## Walled stubs read covered while shut: id -> {"node" (a unit box of the water
## it sits in, stretched from the seabed to that water's level), "body" (that
## water's root), "water" (its body id), "key" (its pit's area id in the plan)}.
var floods: Dictionary = {}
## Every wall built to hold water back (terrain space), for the locks' plan.
var walls: Array[AABB] = []
## What holds the water at each opening in the shown stage.
var locks: WaterLocks
## Clears the walls in front of a spirit on a walled stub.
var fade: WallFade
var _stage: Dictionary = {}
## Crossings that stand in the water as they are, never walled (stepping
## stones, under water when it rises over them).
var _standing: Array = []
## The levels the locks read, refilled in place (lock_levels).
var _lock_targets: Dictionary = {}
var _lock_shown: Dictionary = {}
## Things that ride a body's level: [body id, Callable(level)].
var _riders: Array = []
## How the water looks: its materials, seabed, edge maps, rings and glints.
var look: WaterLook

## Goes up each time any water is shown at a new level: what stands in it at rest needs no look until it does.
var moves := 0
## Whether any body may still have a way to go to its level, and whether a closing crossing last set its pace.
var _flowing := true
var _paced := false

func _init(world: Node3D) -> void:
	host = world
	look = WaterLook.new(world)

# --- Data ---

## Starts a stage: forgets the last stage's water and works out which
## crossings it walls. `standing`: crossings that stand in the water as they
## are (stepping stones), never walled. Call before the shared stage build,
## which reads walled.
func start(stage: Dictionary, block: Dictionary, standing: Array = []) -> void:
	water = block
	_stage = stage
	_standing = standing
	bodies.clear()
	moves += 1
	_flowing = true
	floods.clear()
	walls.clear()
	_riders.clear()
	locks = null
	fade = WallFade.new()
	_lock_targets.clear()
	_lock_shown.clear()
	walled.clear()
	kept_walled.clear()
	look.start(block)
	if water.is_empty(): return
	walled = _walled_routes(stage)
	kept_walled = _keepable_routes(stage, walled)
	walled.append_array(kept_walled)

func seabed() -> float:
	return float(water.get("seabed", 0.0))

## Body `id`'s own floor (m): its "bed", else the block's seabed. A climb of
## pools (The Falls) gives each pool its own, so a high pool is not water
## all the way down to the lowest pool's floor: its pebbles, the walls of the
## floors standing in it and the water's depth all stop there.
func bed(id: String) -> float:
	for body: Dictionary in water.get("bodies", []):
		if str(body.id) == id: return float(body.get("bed", seabed()))
	return seabed()

## The floor water body `id` reads as standing on (WaterLook.floor_of): deep
## under water whose level moves.
func deep_floor(id: String) -> float:
	return WaterLook.floor_of(body_data(id), seabed()) if not body_data(id).is_empty() else seabed()

## The floor under plan point `at` (cm): the bed of the first body whose
## rects hold it, else the seabed.
func bed_at(at: Vector2) -> float:
	return bed_in(water, at)

## The body whose rects hold plan point `at` (cm), or "" over no water.
func body_under(at: Vector2) -> String:
	return body_in(water, at)

## bed_at() of a water block (the scenery placer reads it before any world).
static func bed_in(block: Dictionary, at: Vector2) -> float:
	for body: Dictionary in block.get("bodies", []):
		if not body.has("bed"): continue
		for r: Array in body.get("rects", []):
			if at.x >= float(r[0]) and at.x <= float(r[2]) and at.y >= float(r[1]) and at.y <= float(r[3]): return float(body.bed)
	return float(block.get("seabed", 0.0))

## body_under() of a water block.
static func body_in(block: Dictionary, at: Vector2) -> String:
	for body: Dictionary in block.get("bodies", []):
		for r: Array in body.get("rects", []):
			if at.x >= float(r[0]) and at.x <= float(r[2]) and at.y >= float(r[1]) and at.y <= float(r[3]): return str(body.id)
	return ""

func wall_top() -> float:
	return float(water.get("wall_top", 0.0))

func body_data(id: String) -> Dictionary:
	for body: Dictionary in water.get("bodies", []):
		if str(body.id) == id: return body
	return {}

## A body's levels by value, as the block gives them.
func levels_of(id: String) -> Dictionary:
	return body_data(id).get("levels", {})

## The level a body rests at while no control moves it.
func rest_level(id: String) -> float:
	var body := body_data(id)
	return float(body.levels[body.rest])

## The levels the walls carry marks for: the first body's.
func mark_levels() -> Dictionary:
	var all: Array = water.get("bodies", [])
	return {} if all.is_empty() else all[0].levels

## The highest any body ever stands.
func highest() -> float:
	var top := -INF
	for body: Dictionary in water.get("bodies", []):
		for level: float in body.levels.values(): top = maxf(top, level)
	return top

## Rectangles of the bodies that stand in walls of their own (a basin): cut
## out of every other body, and never walled by parapets.
func basin_rects() -> Array:
	var found: Array = []
	for body: Dictionary in water.get("bodies", []):
		if bool(body.get("basin", false)): found.append_array(body.rects)
	return found

## The first body's id: the water a thing off every body's rectangles rides.
func first_body() -> String:
	var all: Array = water.get("bodies", [])
	return "" if all.is_empty() else str(all[0].id)

## The bodies that are not basins, in block order.
func open_bodies() -> Array:
	return water.get("bodies", []).filter(func(body: Dictionary) -> bool: return not bool(body.get("basin", false)))

## The body (never a basin) a rectangle's centre lies strictly inside: its id,
## or "" when none.
func body_of(rect: Array) -> String:
	return body_at(water, rect)

## body_of for a water block.
static func body_at(block: Dictionary, rect: Array) -> String:
	var x := float(rect[0] + rect[2]) * 0.5
	var z := float(rect[1] + rect[3]) * 0.5
	for body: Dictionary in block.get("bodies", []):
		if bool(body.get("basin", false)): continue
		for region: Array in body.rects:
			if _inside([x, z], region): return str(body.id)
	return ""

## Every height each body can stand at in the shown stage: each value of the
## control that moves it, or where it rests while no control here does.
## {body id: {value: level}}.
func water_levels() -> Dictionary:
	var controls: Array = []
	for control: Dictionary in _stage.get("controls", []): controls.append(str(control.get("id", "")))
	var found := {}
	for body: Dictionary in water.get("bodies", []):
		found[str(body.id)] = body.levels if str(body.selector) in controls else {str(body.rest): body.levels[body.rest]}
	return found

static func _inside(at: Array, rect: Array) -> bool:
	return float(at[0]) > float(rect[0]) and float(at[0]) < float(rect[2]) and float(at[1]) > float(rect[1]) and float(at[1]) < float(rect[3])

## Whether a point (cm) lies in one of `regions`, edges included.
static func covered(x: float, z: float, regions: Array) -> bool:
	for region: Array in regions:
		if x >= region[0] and x <= region[2] and z >= region[1] and z <= region[3]: return true
	return false

## Which of the points `at` (cm along x, rising) on the line at `z` lie in one of `rects`, their
## `edges` counted or not: a whole row of a big stage's cells at once (see covered).
static func _row_in(at: PackedFloat64Array, z: float, rects: Array, edges: bool) -> PackedByteArray:
	var found := PackedByteArray()
	found.resize(at.size())
	for rect: Array in rects:
		if z < rect[1] or z > rect[3] or (not edges and (z == rect[1] or z == rect[3])): continue
		for index in range(at.bsearch(rect[0], edges), at.bsearch(rect[2], not edges)): found[index] = 1
	return found

static func low_cm(route: Dictionary) -> int:
	if route.has("axis"): return mini(int(route.from_height_cm), int(route.to_height_cm))
	return int(route.get("height_cm", 0))

static func is_stub(route: Dictionary) -> bool:
	return str(route.get("to_surface", "")) == str(route.get("id", ""))

static func gate_for_stage(stage: Dictionary, id: String) -> Dictionary:
	for item: Dictionary in stage.get("gates", []):
		if item.route_id == id: return item
	return {}

## Values a predicate needs outright (through "all" only) of one control.
static func control_marks(predicate: Dictionary, control: String) -> Array:
	var found: Array = []
	if str(predicate.get("control_id", "")) == control: found.append(str(predicate.get("value", "")))
	for child: Dictionary in predicate.get("all", []):
		for value: String in control_marks(child, control):
			if value not in found: found.append(value)
	return found

func _route(id: String) -> Dictionary:
	var definition: Dictionary = host.chapter_definition
	for route: Dictionary in definition.get("bridges", []) + definition.get("stairs", []):
		if route.id == id: return route
	return {}

func _stands_in_water(route: Dictionary) -> bool:
	return str(route.id) in _standing

## Crossings in this stage that can stand open while their water rises above
## the deck: every always-open crossing below the water's highest level, and
## every gated one whose gate does not tie it to values of its water's control
## that leave its deck dry. Never one standing in the water.
func _walled_routes(stage: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var definition: Dictionary = host.chapter_definition
	for route: Dictionary in definition.get("bridges", []) + definition.get("stairs", []):
		if _stands_in_water(route): continue
		var body := body_data(body_of(route.rect_cm))
		if body.is_empty(): continue
		var levels: Dictionary = body.levels
		var low := float(low_cm(route)) / 100.0
		var top := -INF
		for level: float in levels.values(): top = maxf(top, level)
		if low >= top: continue
		var gate := gate_for_stage(stage, str(route.id))
		if gate.is_empty(): continue
		var marks := control_marks(gate.get("when", {}), str(body.selector))
		var dry := not marks.is_empty()
		for value: String in marks:
			if float(levels[value]) >= low: dry = false
		if not dry: result.append(str(route.id))
	return result

## Crossings that can be kept (entered while open in this stage or an earlier
## one, so walked later even when the water covers them) whose deck this
## stage's water can stand over, not already walled: walled too, so a kept one
## walked under the water's level stays dry behind its walls.
func _keepable_routes(stage: Dictionary, already: Array[String]) -> Array[String]:
	var definition: Dictionary = host.chapter_definition
	var latched: Array = []
	for earlier: Dictionary in definition.get("stages", []):
		latched.append_array(earlier.get("entry_latch_routes", []))
		if str(earlier.get("id", "")) == str(stage.get("id", "")): break
	# The water this stage can show: a body moves only if its control is here.
	var controls: Array = []
	for control: Dictionary in stage.get("controls", []): controls.append(str(control.id))
	var result: Array[String] = []
	for route: Dictionary in definition.get("bridges", []):
		var id := str(route.id)
		if id in already or id not in latched or _stands_in_water(route): continue
		var body := body_data(body_of(route.rect_cm))
		var gate := gate_for_stage(stage, id)
		if body.is_empty() or (not gate.is_empty() and gate.get("when", {}).is_empty()): continue
		var shown: Array = body.levels.values() if str(body.selector) in controls else [body.levels[body.rest]]
		var high := -INF
		for level: float in shown: high = maxf(high, level)
		if high > float(low_cm(route)) / 100.0: result.append(id)
	return result

# --- Bodies ---

## Every body of the block, in its order, each at the level it rests at. A
## body that is not a basin leaves out every island, every basin and every
## walled crossing; a basin leaves out only the islands. Await it.
func build_bodies() -> void:
	var floors: Array = []
	var piers: Array = []
	var cut: Array = []
	for id: String in walled: cut.append(crossing_rect(_route(id)))
	# What stands beside a floor that is not water: the pits, basins and floors.
	var dry: Array = cut + basin_rects()
	for island: Dictionary in host.chapter_definition.get("islands", []): dry.append_array(host.drawn_pieces(island))
	for island: Dictionary in host.chapter_definition.get("islands", []):
		if str(island.id) in water.get("piers", []): piers.append_array(host.drawn_pieces(island))
		else: floors.append_array(_floor_holes(island, dry))
	var layout: Dictionary = await _wall_layout()
	floors.append_array(_parapet_strips(layout.parapets))
	var basins: Array = basin_rects().map(func(r: Array) -> Array: return [int(r[0]) - BASIN_INSET_CM, int(r[1]) - BASIN_INSET_CM, r[2], r[3]])
	for body: Dictionary in water.get("bodies", []):
		var basin := bool(body.get("basin", false))
		# A basin runs on past its east and south ends as far as the block's inset
		# less BASIN_INSET_CM, so it too ends inside the walls round it.
		var regions: Array = body.rects.map(func(r: Array) -> Array: return [r[0], r[1], int(r[2]) + int(water.get("inset", 0)) - BASIN_INSET_CM, int(r[3]) + int(water.get("inset", 0)) - BASIN_INSET_CM]) if basin else body.rects + _under_sea_walls(body.rects, layout.sea_walls)
		var root := await build_body(str(body.node), regions, ([] if basin else cut) + piers, body.color, floors + ([] if basin else basins), piers)
		var sheet := root.get_node_or_null("Water") as MeshInstance3D
		if sheet != null: look.dress(str(body.id), body, sheet, [] if bool(body.get("basin", false)) else basin_rects())
		# Shown before it is listed: nothing rides a body while it is built.
		root.set_meta("target", rest_level(str(body.id)))
		_show(root, rest_level(str(body.id)))
		look.show_level(str(body.id), rest_level(str(body.id)))
		bodies[str(body.id)] = root
		moves += 1
		# What rode it before it stood (a current's marks) is placed on it now.
		for rider: Array in _riders:
			if rider[0] == str(body.id): (rider[1] as Callable).call(rest_level(str(body.id)))
		await host._build_step()

## One body of water named `name` over `regions` ([x0, z0, x1, z1] cm), minus
## every rectangle of `holes` and of `floors`, coloured `color`, under the
## world's terrain. The sides that face the camera (east and south) stop the
## block's "inset" short of each hole and of the end of the body: inside the
## wall that holds the water back, or behind the sea wall past it, and never
## on a wall's inner face, where the two would fight over the same pixels.
## `floors` are already placed where the water meets them (_floor_holes), so
## they are cut as they are. Where the water meets what stands in a hole it
## ends inside it, so it shows no side there, except at the `open` holes (a
## floor on piers, which the water is seen under). Returns its root. Await it.
func build_body(name: String, regions: Array, holes: Array, color: Color, floors: Array = [], open: Array = []) -> Node3D:
	var inset := int(water.get("inset", 0))
	var cut: Array = []
	var held: Array = []
	for rect: Array in holes:
		var moved := [int(rect[0]) - inset, int(rect[1]) - inset, rect[2], rect[3]]
		cut.append(moved)
		if rect not in open: held.append(moved)
	cut.append_array(floors)
	held.append_array(floors)
	var key := [&"water_surface", regions, cut, held, inset]
	if not DefinitionGeometry.has(key): DefinitionGeometry.keep(key, await _surface(regions, cut, inset, held))
	var mesh: Mesh = DefinitionGeometry.kept(key)
	var root := Node3D.new()
	root.name = name
	host.terrain.add_child(root)
	if mesh != null:
		var surface := Primitives.fresh_material(color, 0.35)
		# Labels, faded floors and the spout draw over the water, never under it.
		surface.render_priority = -2
		var sheet := Primitives.mesh_node(mesh, surface, Vector3.ZERO, root)
		sheet.name = "Water"
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root

## The mesh of a body's surface and outer sides (see build_body), or null when
## it has no face. A staged build gets the frame back between grid lines. Await it.
func _surface(regions: Array, holes: Array, inset: int, held: Array = []) -> Mesh:
	var xs: Array = []
	var zs: Array = []
	for rect: Array in regions + holes:
		for x: int in [rect[0], rect[2]]:
			if x not in xs: xs.append(x)
		for z: int in [rect[1], rect[3]]:
			if z not in zs: zs.append(z)
	for region: Array in regions:
		if int(region[2]) - inset not in xs: xs.append(int(region[2]) - inset)
		if int(region[3]) - inset not in zs: zs.append(int(region[3]) - inset)
	xs.sort()
	zs.sort()
	# wet[zi][xi]: whether the cell between those grid lines holds water. A cell
	# within `inset` of where the body ends to its east or south stays dry.
	var wet: Array = []
	# shut[zi][xi]: a dry cell where something stands that the water ends in.
	var shut: Array = []
	# Each cell's middle, and `inset` past its east side.
	var middles := PackedFloat64Array()
	var easts := PackedFloat64Array()
	for xi in range(xs.size() - 1):
		middles.append(float(xs[xi] + xs[xi + 1]) * 0.5)
		easts.append(float(xs[xi + 1] + inset))
	for zi in range(zs.size() - 1):
		if zi % LINES_PER_STEP == 0: await host._build_step()
		var south := float(zs[zi + 1] + inset)
		var z := float(zs[zi] + zs[zi + 1]) * 0.5
		var row := _row_in(middles, z, regions, false)
		var dry := _row_in(middles, z, holes, false)
		var on := [_row_in(easts, z, regions, true), _row_in(middles, south, regions, true), _row_in(easts, south, regions, true)]
		for xi in range(row.size()):
			if row[xi] and (dry[xi] or not (on[0][xi] and on[1][xi] and on[2][xi])): row[xi] = 0
		wet.append(row)
		shut.append(_row_in(middles, z, held, true))
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := 0
	# The surface, one quad per run of wet cells along a row, carried on down
	# the rows below while they hold the very same run: a grid line another
	# shape brings close by never splits open water into thin strips.
	# open_runs: [first xi, end xi] -> the row it started on.
	var open_runs: Dictionary = {}
	for zi in range(wet.size() + 1):
		if zi % LINES_PER_STEP == 0: await host._build_step()
		var runs: Dictionary = {}
		var start := -1
		for xi in range(xs.size() if zi < wet.size() else 0):
			var here: bool = xi < xs.size() - 1 and wet[zi][xi]
			if here and start < 0: start = xi
			if not here and start >= 0:
				runs[Vector2i(start, xi)] = true
				start = -1
		for run: Vector2i in open_runs.keys():
			if runs.has(run): continue
			var x0 := float(xs[run.x]) / 100.0
			var x1 := float(xs[run.y]) / 100.0
			var z0 := float(zs[open_runs[run]]) / 100.0
			var z1 := float(zs[zi]) / 100.0
			_quad(shape, [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)], Vector3.UP)
			faces += 1
			open_runs.erase(run)
		for run: Vector2i in runs:
			if not open_runs.has(run): open_runs[run] = zi
	# Sides only where water meets something else, merged along each grid line.
	for along_x: bool in [true, false]:
		var lines: Array = zs if along_x else xs
		var cells: Array = xs if along_x else zs
		for line in range(lines.size()):
			if line % LINES_PER_STEP == 0: await host._build_step()
			var start := 0
			var facing := 0
			for cell in range(cells.size()):
				var side := 0
				if cell < cells.size() - 1:
					var before: bool = line > 0 and (wet[line - 1][cell] if along_x else wet[cell][line - 1])
					var after: bool = line < lines.size() - 1 and (wet[line][cell] if along_x else wet[cell][line])
					var shut_before: bool = line > 0 and (shut[line - 1][cell] if along_x else shut[cell][line - 1])
					var shut_after: bool = line < lines.size() - 1 and (shut[line][cell] if along_x else shut[cell][line])
					side = 1 if before and not after and not shut_after else -1 if after and not before and not shut_before else 0
				if side == facing: continue
				if facing != 0:
					var at := float(lines[line]) / 100.0
					var a := float(cells[start]) / 100.0
					var b := float(cells[cell]) / 100.0
					if along_x: _quad(shape, [Vector3(a, -1, at), Vector3(b, -1, at), Vector3(b, 0, at), Vector3(a, 0, at)], Vector3(0, 0, facing))
					else: _quad(shape, [Vector3(at, -1, a), Vector3(at, -1, b), Vector3(at, 0, b), Vector3(at, 0, a)], Vector3(facing, 0, 0))
					faces += 1
				start = cell
				facing = side
	return shape.commit() if faces > 0 else null

## One flat quad of water, its corners in order round it, wound to face along
## `normal` (Godot draws a triangle a, b, c whose (a - c) x (a - b) faces the eye).
static func _quad(shape: SurfaceTool, corners: Array, normal: Vector3) -> void:
	var a: Vector3 = corners[0]
	var b: Vector3 = corners[1]
	var c: Vector3 = corners[2]
	if (a - c).cross(a - b).dot(normal) < 0.0: corners.reverse()
	for index: int in [0, 1, 2, 0, 2, 3]:
		shape.set_normal(normal)
		shape.add_vertex(corners[index])

## A floor's drawn pieces as the water cuts round them: each outer side that
## water stands beside (not only `dry` rectangles: a pit, a basin, a floor)
## and never rises over moved in to where the water meets that floor at
## every level (UNDER_FLOOR_CM). Where a parapet stands, _parapet_strips cut
## the water back out to inside it.
func _floor_holes(island: Dictionary, dry: Array) -> Array:
	var shape: Array = host.drawn_pieces(island)
	var height := float(island.get("height_cm", 0)) / 100.0
	var inset := int(water.get("inset", 0))
	var found: Array = []
	for piece: Array in shape:
		var outer := Surfaces.outer_sides(piece, shape)
		var moved: Array = piece.duplicate()
		for side in range(4):
			if not outer[side] or not _water_beside(piece, side, dry): continue
			var inward := 1 if side < 2 else -1
			# Where it can rise over the floor, as every hole: the inset short on
			# the sides toward the camera (build_body).
			moved[side] = int(piece[side]) + inward * (-inset if inward > 0 else 0) if _rises_over(piece, side, height) else int(piece[side]) + inward * UNDER_FLOOR_CM
		found.append(moved)
	return found

## Whether water stands just outside side `side` of floor piece `piece`
## (cm) anywhere along it, past the `dry` rectangles.
func _water_beside(piece: Array, side: int, dry: Array) -> bool:
	var line := float(piece[side]) + (-2.0 if side < 2 else 2.0)
	var along_x := side % 2 == 1
	var wet: Array = []
	for body: Dictionary in water.get("bodies", []): wet.append_array(_spans_on_line(body.rects, along_x, line))
	var blocked := _spans_on_line(dry, along_x, line)
	var t := float(piece[0 if along_x else 1]) + 2.0
	while t < float(piece[2 if along_x else 3]):
		if _in_spans(t, wet) and not _in_spans(t, blocked): return true
		t += 4.0
	return false

## Whether the water beside side `side` (0 west, 1 north, 2 east, 3 south)
## of floor piece `piece` (cm) ever stands over the floor's `height`, read just
## outside that side: a basin's water where a basin holds it, else the open
## water's.
func _rises_over(piece: Array, side: int, height: float) -> bool:
	var line := float(piece[side]) + (-6.0 if side < 2 else 6.0)
	var along_x := side % 2 == 1
	var tops := {false: -INF, true: -INF}
	for body: Dictionary in water.get("bodies", []):
		for span: Array in _spans_on_line(body.rects, along_x, line):
			if float(span[0]) < float(piece[2 if along_x else 3]) and float(span[1]) > float(piece[0 if along_x else 1]):
				var basin := bool(body.get("basin", false))
				for level: float in body.levels.values(): tops[basin] = maxf(tops[basin], level)
	return height < (tops[true] if tops[true] > -INF else tops[false])

## Where a parapet stands (_build_parapets' rule), the water ends inside it:
## a strip from the floor's edge out to the block's inset past it.
func _parapet_strips(parapets: Array) -> Array:
	var found: Array = []
	var inset := float(water.get("inset", 0))
	for wall: Array in parapets:
		var height: float = wall[4]
		if height >= float(wall[5]) or height - 0.20 >= wall_top(): continue
		var run: Array = wall[0]
		var edge: float = wall[1]
		var outward: float = wall[2]
		var b := edge + outward * inset
		var near := int(minf(edge, b))
		var far := int(maxf(edge, b))
		found.append([int(run[0]), near, int(run[1]), far] if wall[3] else [near, int(run[0]), far, int(run[1])])
	return found

## The strips a body's water runs out under the sea walls along its own
## `rects` (_wall_layout's sea_walls), so it ends inside each wall.
func _under_sea_walls(rects: Array, sea_walls: Array) -> Array:
	var found: Array = []
	for wall: Array in sea_walls:
		var run: Array = wall[0]
		var edge: float = wall[1]
		var outward: float = wall[2]
		var along_x: bool = wall[3]
		var inside := edge - outward * 2.0
		var middle := (float(run[0]) + float(run[1])) * 0.5
		if not covered(middle if along_x else inside, inside if along_x else middle, rects): continue
		var out := edge + outward * UNDER_SEA_WALL_CM
		var near := int(minf(edge, out))
		var far := int(maxf(edge, out))
		# On past each end as far (the wall itself runs on round a corner), so
		# the water's last cells by an end stay wet, under the walls.
		var reach: Array = (wall[4] as Array).map(func(corner: bool) -> float: return UNDER_SEA_WALL_CM - SEA_WALL_CORNER_CM if corner else float(UNDER_SEA_WALL_CM))
		var from := int(float(run[0]) - reach[0])
		var to := int(float(run[1]) + reach[1])
		found.append([from, near, to, far] if along_x else [near, from, far, to])
	return found

# --- Levels ---

## Calls `follow` with a body's level whenever its shown level changes: a
## boat that rides the water, a mast that keeps clear of it. Riders last until
## the next start(). A rider that `sways` (a boat bobbing) is also called by
## bob() each frame the world animates. A rider that floats on it (a boat)
## passes its node as `floats`, so rings spread from it. A rider is placed at
## its body's shown level at once, before any present.
func ride(body: String, follow: Callable, sways: bool = false, floats: Node3D = null) -> void:
	_riders.append([body, follow, sways])
	if floats != null: look.ripple_from(floats)
	var root: Node3D = bodies.get(body)
	if is_instance_valid(root) and root.has_meta("shown"): follow.call(float(root.get_meta("shown")))

## Rings spread from `node` while it stands at the water (a float, a pip):
## the one way anything asks for rings (WaterLook.ripple_from).
func ripple_from(node: Node3D, strength: float = 1.0, centre: Vector3 = Vector3.ZERO) -> void:
	look.ripple_from(node, strength, WaterLook.Looks.FLOAT_HEIGHT, centre)

## Moves the rings to where their sources stand now. A snapshot does it (occupy); a scene that moves things on its own clock between
## snapshots (an ending) calls this each frame. Writes nothing while no source moved.
func follow_rings() -> void:
	look.present()

## Calls every swaying rider with its body's shown level.
func bob() -> void:
	for rider: Array in _riders:
		if not rider[2]: continue
		var root: Node3D = bodies.get(rider[0])
		if is_instance_valid(root): (rider[1] as Callable).call(float(root.get_meta("shown")))

## Where each body heads from a snapshot's controls: the level of its
## control's value, or where it rests while no control names one.
func present_controls(controls: Dictionary, immediate: bool) -> void:
	for body: Dictionary in water.get("bodies", []):
		var levels: Dictionary = body.levels
		set_level(str(body.id), float(levels.get(str(controls.get(str(body.selector), str(body.rest))), levels[body.rest])), immediate)

func set_level(id: String, level: float, immediate: bool) -> void:
	var root: Node3D = bodies.get(id)
	if not is_instance_valid(root): return
	# A level on its way somewhere new is a big change; a metre of it is one of full size.
	var rise := level - float(root.get_meta("target", level))
	if not immediate and not is_zero_approx(rise) and host.has_method("note_big_change"):
		host.note_big_change("water_level", absf(rise) / maxf(float(water.get("rate", 1.0)), 0.01), id, 1 if rise > 0.0 else -1, "", absf(rise) * BigChange.REF_SIZE)
	root.set_meta("target", level)
	if level != float(root.get_meta("shown", NAN)): _flowing = true
	if immediate or host.reduced_motion: _show(root, level)

func _show(root: Node3D, level: float) -> void:
	var id := ""
	for key: String in bodies:
		if bodies[key] == root: id = key
	if float(root.get_meta("shown", NAN)) != level: moves += 1
	root.set_meta("shown", level)
	root.position.y = level
	root.scale.y = maxf(level - bed(id), 0.02)
	for rider: Array in _riders:
		if rider[0] == id: (rider[1] as Callable).call(level)
	for flood: String in floods:
		if floods[flood].body == root: _fill(floods[flood], level)
	look.show_level(id, level)

## Stretches a flood from its water's bed to its `level`, as _show does a body.
func _fill(flood: Dictionary, level: float) -> void:
	(flood.node as Node3D).position.y = level
	(flood.node as Node3D).scale.y = maxf(level - bed(str(flood.water)), 0.02)

## While a crossing closes under the journey's closing rules (route id ->
## ticks left before it shuts, from the snapshot), the water still moving slows to reach its new level as
## the crossing shuts, so the warning is the water rising over it; nothing
## closing, it moves at the block's rate.
func pace_closing(closing: Dictionary) -> void:
	if closing.is_empty() and not _paced: return
	_paced = not closing.is_empty()
	for root: Node3D in bodies.values():
		if not is_instance_valid(root): continue
		var shown := float(root.get_meta("shown"))
		var target := float(root.get_meta("target"))
		var rate := INF
		for id: String in closing:
			var deck := float(_route(id).get("height_cm", 0)) / 100.0
			if shown < deck and deck <= target: rate = minf(rate, (deck - shown) / (maxf(float(closing[id]), 1.0) / 30.0))
		if rate < INF: root.set_meta("rate", maxf(rate, 0.01))
		elif root.has_meta("rate"): root.remove_meta("rate")

## Moves every body toward its target, then the doors against the water shown
## this frame, and the look's clock. Returns whether any water flowed. Water
## at rest with its doors still only moves its ripples' clock (one float a
## body), and nothing here allocates.
func advance(delta: float) -> bool:
	# Water at rest is only looked at again once something sends it to another level (set_level, start).
	if _flowing: _flowing = _flow(delta)
	look.advance(delta)
	# The doors move after the water, against the water shown this frame.
	if is_instance_valid(locks) and (_flowing or locks.moving()): locks.advance(delta, lock_levels("shown"))
	return _flowing

## Moves each body on toward its target; whether any still had a way to go.
func _flow(delta: float) -> bool:
	var flowing := false
	for id: String in bodies:
		var held: Variant = bodies[id]
		if not is_instance_valid(held): continue
		var root: Node3D = held
		var target := float(root.get_meta("target"))
		var shown := float(root.get_meta("shown"))
		if not is_equal_approx(shown, target):
			_show(root, move_toward(shown, target, float(root.get_meta("rate", float(water.get("rate", 1.0)))) * maxf(delta, 0.0)))
			flowing = true
		elif root.has_meta("rate"): root.remove_meta("rate")
	return flowing

## Fading walls ease toward their targets (call it each frame, after the water).
func advance_fade(delta: float) -> void:
	if fade != null and fade.moving(): fade.advance(delta)

# --- Walls ---

## Parapets on every floor edge that faces water, sea walls where water ends in
## view, then the walls round every walled crossing. Await it.
func build_walls() -> void:
	if water.is_empty(): return
	await _build_parapets()
	await host._build_step()
	await _build_sea_walls()
	await host._build_step()
	await _build_route_walls()

## A wall that holds water back, for the locks' plan. Every wall's parent sits
## at the terrain's origin, so its own transform places it.
func holds_water(wall: MeshInstance3D) -> void:
	walls.append(wall.transform * wall.get_aabb())

## Every wall built so far and the locks' stones (terrain space): what can
## hide what stands behind it from the camera.
func standing_walls() -> Array[AABB]:
	var found: Array[AABB] = walls.duplicate()
	if locks != null: found.append_array(locks.stones)
	return found

func _box(size: Vector3, color: Color, at: Vector3, parent: Node3D) -> MeshInstance3D:
	return Primitives.mesh_node(Primitives.cached_box(size), Primitives.shared_material(color), at, parent)

## Bands at every water mark between `bottom` and `top` (world heights) around a
## wall block of `footprint` (metres) centred at `center` (world), under
## `parent` whose origin is `origin_y` above the ground. A wall run along x (or
## z) keeps its bands a centimetre short of its own ends, clear of the walls it
## meets and of the water's sides, which stop the block's "inset" short of
## where a wall's run ends.
func mark_bands(center: Vector3, footprint: Vector2, bottom: float, top: float, parent: Node3D, origin_y: float = 0.0, run_along: int = -1) -> void:
	# Round a wall run, three and a half centimetres proud of each face: clear
	# of its coping's overhang, of a parapet's trimmed end beside it and of
	# the wall and water of a crossing across a narrow gap.
	var across := 0.05 if run_along < 0 else 0.07
	var grow := Vector2(-0.02 if run_along == 0 else across, -0.02 if run_along == 1 else across)
	var levels := mark_levels()
	var colors: Dictionary = water.get("marks", {})
	for value: String in colors:
		var level: float = levels[value]
		if level <= bottom + 0.03 or level >= top - 0.03: continue
		var band := _box(Vector3(footprint.x + grow.x, 0.036, footprint.y + grow.y), colors[value], Vector3(center.x, level - 0.012 - origin_y, center.z), parent)
		band.name = "WaterMark_" + value
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## A wall piece along one edge: [from, to] in cm along the edge, short of
## each end by `trim` cm so it never shares a face with what it meets.
func _edge_box(run: Array, edge: float, outward: float, along_x: bool, thickness: float, bottom: float, top: float, color: Color, parent: Node3D, trim: float = 0.0) -> MeshInstance3D:
	var length := float(run[1] - run[0] - 2.0 * trim) / 100.0
	var middle := float(run[0] + run[1]) / 200.0
	var off := edge / 100.0 + outward * thickness * 0.5
	var size := Vector3(length, top - bottom, thickness) if along_x else Vector3(thickness, top - bottom, length)
	var at := Vector3(middle, (top + bottom) * 0.5, off) if along_x else Vector3(off, (top + bottom) * 0.5, middle)
	return _box(size, color, at, parent)

## A stone wall from `bottom` to the block's wall top with a coping stone,
## both holding water, and the water marks along it.
func _capped_wall(run: Array, edge: float, outward: float, along_x: bool, thickness: float, bottom: float, parent: Node3D, trim: float, name: String, coping_name: String) -> Array[MeshInstance3D]:
	var top := wall_top()
	var wall := _edge_box(run, edge, outward, along_x, thickness, bottom, top, water.stone, parent, trim)
	wall.name = name
	var coping := _edge_box(run, edge, outward, along_x, thickness + 0.05, top, top + 0.05, water.coping, parent, trim)
	coping.position += (Vector3(0, 0, -outward * 0.025) if along_x else Vector3(-outward * 0.025, 0, 0))
	coping.name = coping_name
	holds_water(wall)
	holds_water(coping)
	return [wall, coping]

## Every beach and terrace edge that faces water that can rise over it gets a
## parapet to just above the highest water, on a foot down to the bed, with a
## coping stone; crossing
## mouths stay open, so a flooded crossing shows as water in the gap. A floor
## edge whose water never reaches its floor (the pool it faces tops out under
## it) gets a timber fender instead: a wall there would hold nothing and stand
## up through a pip at the edge. Await it.
func _build_parapets() -> void:
	var root := Node3D.new()
	root.name = "Parapets"
	host.terrain.add_child(root)
	for wall: Array in (await _wall_layout()).parapets:
		var run: Array = wall[0]
		var edge: float = wall[1]
		var outward: float = wall[2]
		var along_x: bool = wall[3]
		var height: float = wall[4]
		# A floor over the highest its own water reaches, or standing above the
		# walls' top (a tier of a climb of pools), is a quay: a fender, no parapet.
		if height >= float(wall[5]) or height - 0.20 >= wall_top(): _edge_box(run, edge, outward, along_x, 0.10, height - 0.16, height - 0.03, water.fender, root, 0.6).name = "QuayFender"
		else:
			var pieces := _capped_wall(run, edge, outward, along_x, 0.09, height - 0.20, root, 0.6, "Parapet", "ParapetCoping")
			var size := (pieces[0].mesh as BoxMesh).size
			mark_bands(pieces[0].position, Vector2(size.x, size.z), height - 0.20, wall_top(), root, 0.0, 0 if along_x else 1)
			# Its foot, down to the bed of the water it holds, so the water
			# meets its face at every level (the water ends inside it:
			# _parapet_strips). Its inner face 1.1 cm out from the floor's edge,
			# clear of the floor's lips and course standing out of it there.
			var middle := (float(run[0]) + float(run[1])) * 0.5
			var outside := edge + outward * 6.0
			var bottom := bed_at(Vector2(middle, outside) if along_x else Vector2(outside, middle))
			if bottom < height - 0.20:
				var foot := _edge_box(run, edge, outward, along_x, 0.079, bottom, height - 0.20, water.stone, root, 1.0)
				foot.position += Vector3(0, 0, outward * 0.011) if along_x else Vector3(outward * 0.011, 0, 0)
				foot.name = "WallFoot"
				holds_water(foot)
		await host._build_step()

## Where a body of water ends in view against open air or another water, a
## sea wall to above the highest water holds it: no water ever shows a bare
## face. Between two waters the earlier body's side builds it. Await it.
func _build_sea_walls() -> void:
	var root := Node3D.new()
	root.name = "SeaWalls"
	host.terrain.add_child(root)
	for wall: Array in (await _wall_layout()).sea_walls:
		var run: Array = wall[0]
		var edge: float = wall[1]
		var outward: float = wall[2]
		var along_x: bool = wall[3]
		var out := Vector3(0, 0, outward * 0.015) if along_x else Vector3(outward * 0.015, 0, 0)
		var piece := _edge_box(run, edge, outward, along_x, 0.12, seabed(), wall_top(), water.stone, root, 0.6)
		piece.position += out
		piece.name = "SeaWall"
		var coping := _edge_box(run, edge, outward, along_x, 0.17, wall_top(), wall_top() + 0.05, water.coping, root, 0.6)
		coping.position += out + (Vector3(0, 0, -outward * 0.025) if along_x else Vector3(-outward * 0.025, 0, 0))
		holds_water(piece)
		holds_water(coping)
		var size := (piece.mesh as BoxMesh).size
		mark_bands(piece.position, Vector2(size.x, size.z), seabed(), wall_top(), root, 0.0, 0 if along_x else 1)
		await host._build_step()

## A crossing's rectangle (cm) as the water sees it: a walled crossing's
## walls stand REACH_CM past its walkable edge (WalkReach wall_rect), flush
## with a floor's cut round it, so no sliver of water lies between; any other
## crossing as drawn.
func crossing_rect(route: Dictionary) -> Array:
	return host.wall_rect(route) if str(route.id) in walled else host.drawn_rect(route)

## Every parapet and sea-wall run, in build order: {"parapets": [[run, edge,
## outward, along_x, height, top (the highest the water it faces stands)]],
## "sea_walls": [[run, edge, outward, along_x, [corner at its start, at its
## end]]]}.
## Worked out once per definition and block, an island at a time (a staged
## build gives the frame back between islands). Await it.
func _wall_layout() -> Dictionary:
	var definition: Dictionary = host.chapter_definition
	var islands: Array = definition.get("islands", [])
	var routes: Array = definition.get("bridges", []) + definition.get("stairs", [])
	# Walls stand at the floors' and crossings' drawn edges (kit/walk_reach.gd).
	var drawn: Array = islands.map(func(island: Dictionary) -> Array: return host.drawn_pieces(island))
	var route_rects: Array = routes.map(crossing_rect)
	var key := [&"water_wall_layout", islands, routes, drawn, route_rects, water]
	if DefinitionGeometry.has(key): return DefinitionGeometry.kept(key)
	var holes: Array = basin_rects()
	for shape: Array in drawn: holes.append_array(shape)
	var found: Array = []
	for index in range(islands.size()):
		found.append_array(await _island_parapet_runs(islands[index], drawn[index], holes, route_rects))
		await host._build_step()
	var sea_walls: Array = await _sea_wall_runs(holes)
	await host._build_step()
	return DefinitionGeometry.keep(key, {"parapets": found, "sea_walls": sea_walls})

## One island's parapet runs, in _wall_layout order, an edge at a time, along
## the outer edges of `shape`, the rectangles it is drawn as (WalkReach
## outline); `route_rects` are the crossings' drawn rectangles. An island on
## piers, or inside a basin, has none. Await it.
func _island_parapet_runs(island: Dictionary, shape: Array, holes: Array, route_rects: Array) -> Array:
	var found: Array = []
	if str(island.id) in water.get("piers", []): return found
	var a: Array = island.rect_cm
	for basin: Array in basin_rects():
		if a[0] >= basin[0] and a[1] >= basin[1] and a[2] <= basin[2] and a[3] <= basin[3]: return found
	var height := float(island.get("height_cm", 0)) / 100.0
	var waters: Array = []
	# Each open body's rects with the highest it ever stands.
	var tops: Array = []
	for body: Dictionary in open_bodies():
		waters.append_array(body.rects)
		var top := -INF
		for level: float in body.levels.values(): top = maxf(top, level)
		tops.append([body.rects, top])
	for outer: Array in WalkReach.outline(shape):
		var along_x: bool = outer[3]
		var edge := float(outer[1])
		var outward := float(outer[2])
		# Past each end to meet the walls beside it, except where the floor
		# itself carries on round the corner (a cut in it).
		var start := float(outer[0][0]) - (0.0 if _floor_beyond(shape, along_x, edge, outward, float(outer[0][0]) - 1.0) else 8.0)
		var finish := float(outer[0][1]) + (0.0 if _floor_beyond(shape, along_x, edge, outward, float(outer[0][1]) + 1.0) else 8.0)
		# Every sample lies on one line beside the edge: only the rectangles
		# that line crosses can hold a sample, so only their spans along it
		# are tested (the same strict test as _inside).
		var line := edge + outward * 6.0
		var mouths := _spans_on_line(route_rects, along_x, line)
		var wet := _spans_on_line(waters, along_x, line)
		var dry := _spans_on_line(holes, along_x, line)
		var faced: Array = tops.map(func(body: Array) -> Array: return [_spans_on_line(body[0], along_x, line), body[1]])
		var edges := _edges_of([mouths, wet, dry] + faced.map(func(body: Array) -> Array: return body[0]))
		var runs: Array = []
		var t := start + 2.0
		while t <= finish - 2.0:
			var kind := "dry"
			# The highest any water beside this stretch stands.
			var top := -INF
			# A sample on the seam between two rects of the water carries on the
			# wall it is in, rather than leaving a gap in it.
			if not runs.is_empty() and runs[-1][2] == "wall" and not _in_spans(t, wet) and _in_spans(t - 1.0, wet) and _in_spans(t + 1.0, wet) and not _in_spans(t, mouths) and not _in_spans(t, dry):
				runs[-1][1] = t + 2.0
				t += 4.0
				continue
			if _in_spans(t, mouths): kind = "mouth"
			elif _in_spans(t, wet) and not _in_spans(t, dry):
				kind = "wall"
				for body: Array in faced:
					if _in_spans(t, body[0]): top = maxf(top, float(body[1]))
			if runs.is_empty() or runs[-1][2] != kind or runs[-1][3] != top: runs.append([t - 2.0, t + 2.0, kind, top])
			else: runs[-1][1] = t + 2.0
			t = _along(runs[-1], t, minf(finish - 2.0, _next_edge(t, edges) - 1.0)) + 4.0
		for run: Array in runs:
			if run[2] != "wall": continue
			var clear := _clear_of_mouths(run, mouths)
			# A sliver left past a corner holds nothing.
			if float(clear[1]) - float(clear[0]) >= MIN_RUN_CM: found.append([clear, edge, outward, along_x, height, run[3]])
		await host._build_step()
	return found

## Whether `shape` carries on just inside an edge on `line` (outward
## `outward`), at `at` along it: the edge ends at an inside corner there.
static func _floor_beyond(shape: Array, along_x: bool, line: float, outward: float, at: float) -> bool:
	var point := Vector2(at, line - outward) if along_x else Vector2(line - outward, at)
	for piece: Array in shape:
		if point.x > float(piece[0]) and point.x < float(piece[2]) and point.y > float(piece[1]) and point.y < float(piece[3]): return true
	return false

## Every sea-wall run, in _wall_layout order, giving a staged build the frame
## back every WALL_SAMPLES_PER_STEP samples. Only inside the block's bounds.
## Await it.
func _sea_wall_runs(holes: Array) -> Array:
	var bounds: Array = water.bounds
	var found: Array = []
	var earlier: Array = []
	var sampled := 0
	for each: Dictionary in open_bodies():
		var body: Array = each.rects
		for region: Array in body:
			for side in range(4):
				var along_x := side < 2
				var edge := float(region[1] if side == 0 else region[3] if side == 1 else region[0] if side == 2 else region[2])
				var outward := -1.0 if side == 0 or side == 2 else 1.0
				var start := float(region[0] if along_x else region[1])
				var finish := float(region[2] if along_x else region[3])
				var runs: Array = []
				# Inside and outside samples each lie on one line beside the edge
				# (see _spans_on_line): the same tests on the rectangles it crosses.
				var inner := edge - outward * 2.0
				var outer := edge + outward * 2.0
				var wet_in := _spans_on_line(body, along_x, inner)
				var dry_in := _spans_on_line(holes, along_x, inner)
				var blocked: Array = _spans_on_line(body, along_x, outer) + _spans_on_line(holes, along_x, outer)
				# An earlier body's side builds the wall between the two waters.
				if not earlier.is_empty(): blocked += _spans_on_line(earlier, along_x, outer)
				var edges := _edges_of([wet_in, dry_in, blocked, [[float(bounds[0 if along_x else 1]), float(bounds[2 if along_x else 3])]]])
				var t := start + 2.0
				while t <= finish - 2.0:
					var wall := _in_spans(t, wet_in) and not _in_spans(t, dry_in) and not _in_spans(t, blocked)
					var view: Array = [t, edge] if along_x else [edge, t]
					if float(view[0]) < float(bounds[0]) or float(view[0]) > float(bounds[2]) or float(view[1]) < float(bounds[1]) or float(view[1]) > float(bounds[3]): wall = false
					if wall and not runs.is_empty() and float(runs[-1][1]) >= t - 2.0: runs[-1][1] = t + 2.0
					elif wall: runs.append([t - 2.0, t + 2.0])
					t = _along(runs[-1] if wall else [], t, minf(finish - 2.0, _next_edge(t, edges) - 1.0)) + 4.0
					sampled += 1
					if sampled % WALL_SAMPLES_PER_STEP == 0: await host._build_step()
				for run: Array in runs:
					# Round a corner of the water, past the end to meet the wall
					# along the next side, so the corner stands closed.
					var corners: Array[bool] = [false, false]
					for end in range(2):
						var past := float(run[end]) + (-2.0 if end == 0 else 2.0)
						var beyond := edge - outward * 2.0
						corners[end] = not covered(past if along_x else beyond, beyond if along_x else past, body)
						if corners[end]: run[end] = float(run[end]) + (-SEA_WALL_CORNER_CM if end == 0 else SEA_WALL_CORNER_CM)
					found.append([run, edge, outward, along_x, corners])
		earlier.append_array(body)
	return found

## The spans, along a line of constant z (along_x) or x at `line` cm, of the
## rectangles [x0, z0, x1, z1] that line passes strictly inside, as [from, to]
## along it: a point t on the line is inside such a rectangle exactly when
## from < t < to (as _inside).
static func _spans_on_line(rects: Array, along_x: bool, line: float) -> Array:
	var spans: Array = []
	for rect: Array in rects:
		if along_x and line > float(rect[1]) and line < float(rect[3]): spans.append([float(rect[0]), float(rect[2])])
		elif not along_x and line > float(rect[0]) and line < float(rect[2]): spans.append([float(rect[1]), float(rect[3])])
	return spans

## A wall run cut back to the edge of any crossing mouth it reaches into. The
## samples are 4 cm apart, so a mouth whose edge falls on a sample would leave
## the run up to 2 cm inside the mouth, its end face on the crossing's own.
static func _clear_of_mouths(run: Array, mouths: Array) -> Array:
	var cut := run.duplicate()
	for span: Array in mouths:
		if cut[0] >= span[1] or cut[1] <= span[0]: continue
		if cut[0] < span[0]: cut[1] = minf(cut[1], span[0])
		else: cut[0] = maxf(cut[0], span[1])
	return cut

## Every end of the spans in `lists`, rising. Between two of them nothing changes along the line.
static func _edges_of(lists: Array) -> PackedFloat64Array:
	var edges := PackedFloat64Array()
	for spans: Array in lists:
		for span: Array in spans: edges.append_array([span[0], span[1]])
	edges.sort()
	return edges

static func _next_edge(t: float, edges: PackedFloat64Array) -> float:
	var index := edges.bsearch(t)
	return edges[index] if index < edges.size() else INF

## The last sample from `t`, 4 cm at a time, short of `stop`; `run` (when there is one) reaches 2 cm past it.
static func _along(run: Array, t: float, stop: float) -> float:
	while t + 4.0 < stop: t += 4.0
	if not run.is_empty(): run[1] = t + 2.0
	return t

static func _in_spans(t: float, spans: Array) -> bool:
	for span: Array in spans:
		if t > span[0] and t < span[1]: return true
	return false

## Walled crossings: masonry along the sides that do not meet their floors, a
## floor in the pit and a plinth under each stair. The pit is sealed (walls,
## and floors at its mouths), so the water round it never stands in it; only a
## walled stub fills, with its own flood while shut. The sides toward the
## camera (east and south) of a walled stub fade while a spirit stands on it.
## Await it.
func _build_route_walls() -> void:
	var definition: Dictionary = host.chapter_definition
	var root := Node3D.new()
	root.name = "WalledCrossings"
	host.terrain.add_child(root)
	for id: String in walled:
		await host._build_step()
		var route := _route(id)
		# Walls stand along the crossing's drawn sides (kit/walk_reach.gd);
		# where it meets its floors is read from the walkable rectangles.
		var a: Array = route.rect_cm
		var r := crossing_rect(route)
		var stub := is_stub(route)
		var floors: Array = []
		var front: Array = []
		for surface: Variant in [route.get("from_surface", ""), route.get("to_surface", "")]:
			if str(surface) == id: continue
			for item: Dictionary in definition.get("islands", []) + definition.get("bridges", []):
				if item.id == surface: floors.append([item.rect_cm, host.drawn_pieces(item) if item in definition.get("islands", []) else [host.drawn_rect(item)]])
		for side in range(4):
			var along_x := side < 2
			var edge := float(r[1] if side == 0 else r[3] if side == 1 else r[0] if side == 2 else r[2])
			var walk_edge := float(a[1] if side == 0 else a[3] if side == 1 else a[0] if side == 2 else a[2])
			var outward := -1.0 if side == 0 or side == 2 else 1.0
			var mouth := false
			for pair: Array in floors:
				var floor: Array = pair[0]
				var touches := absf(float(floor[3] if outward < 0 else floor[1]) - walk_edge) <= 2.0 if along_x else absf(float(floor[2] if outward < 0 else floor[0]) - walk_edge) <= 2.0
				var overlaps := float(floor[0]) < float(a[2]) and float(floor[2]) > float(a[0]) if along_x else float(floor[1]) < float(a[3]) and float(floor[3]) > float(a[1])
				if touches and overlaps: mouth = true
			if mouth: continue
			# Past each end of the crossing to meet the walls beside it, but
			# never onto a floor it lands on (as drawn), where a pip walks.
			var run: Array = [float(r[0]) - 9.0, float(r[2]) + 9.0] if along_x else [float(r[1]) - 9.0, float(r[3]) + 9.0]
			for pair: Array in floors:
				var floor: Array = pair[0]
				# Each piece the floor is drawn as that the wall's own strip,
				# outside the crossing's edge, lies on.
				for shown: Array in pair[1]:
					var across: Array = [float(shown[1]), float(shown[3])] if along_x else [float(shown[0]), float(shown[2])]
					var strip: Array = [edge, edge + 9.0] if outward > 0.0 else [edge - 9.0, edge]
					if strip[1] <= across[0] or strip[0] >= across[1]: continue
					if float(floor[2] if along_x else floor[3]) <= float(a[0] if along_x else a[1]) + 2.0: run[0] = maxf(run[0], float(shown[2] if along_x else shown[3]))
					if float(floor[0] if along_x else floor[1]) >= float(a[2] if along_x else a[3]) - 2.0: run[1] = minf(run[1], float(shown[0] if along_x else shown[1]))
			var pieces := _capped_wall(run, edge, outward, along_x, 0.09, seabed(), root, 0.6, "CrossingWall_" + id, "CrossingCoping")
			var size := (pieces[0].mesh as BoxMesh).size
			var before := root.get_child_count()
			mark_bands(pieces[0].position, Vector2(size.x, size.z), seabed(), wall_top(), root, 0.0, 0 if along_x else 1)
			# The sides toward the camera stand in front of a spirit on a
			# walled stub: those fade while one stands there.
			if outward > 0.0 and stub:
				var nodes: Array = [pieces[0], pieces[1]]
				for index in range(before, root.get_child_count()): nodes.append(root.get_child(index))
				front.append_array(nodes)
		var center := Vector3(float(r[0] + r[2]) * 0.5 / 100.0, 0, float(r[1] + r[3]) * 0.5 / 100.0)
		var width := float(r[2] - r[0]) / 100.0
		var depth := float(r[3] - r[1]) / 100.0
		_box(Vector3(width, 0.04, depth), (water.pit_floor as Color).darkened(0.2), center + Vector3(0, seabed() + 0.02, 0), root).name = "PitFloor"
		if stub:
			_build_flood(id, route, center, width, depth)
			# A spirit on it stands below its coping: the walls toward the camera
			# fade while one stands there. A wall across the gap to a neighbour
			# never hides it from the follow camera's height.
			fade.add(a, front)
		if route.has("axis"):
			var top := float(low_cm(route)) / 100.0 - 0.12
			var plinth := _box(Vector3(width - 0.04, top - seabed(), depth - 0.04), (water.plinth as Color).darkened(0.08), center + Vector3(0, (top + seabed()) * 0.5, 0), root)
			plinth.name = "StairPlinth"
			holds_water(plinth)

## A walled stub still reads covered while its gate is shut, as it would
## standing in the open water: its pit fills to the level of the water round
## it, and empties while it is open (show_floods). The locks' plan gives its
## pit that water while flooded, so a door at its mouth holds the flood off
## the floor beside it.
func _build_flood(id: String, route: Dictionary, center: Vector3, width: float, depth: float) -> void:
	var body_id := body_of(route.rect_cm)
	var body: Node3D = bodies.get(body_id)
	if not is_instance_valid(body): return
	var sheet := body.get_node_or_null("Water") as MeshInstance3D
	var flood := Node3D.new()
	flood.name = "FloodedStub_" + id
	flood.position = Vector3(center.x, 0, center.z)
	flood.visible = false
	host.terrain.add_child(flood)
	# Its sides toward the camera stand 3 cm inside the pit, clear of the faces
	# of its frame and pit floor.
	var surface: Material = look.flood_material(body_id, Vector2(center.x - 0.015, center.z - 0.015))
	if surface == null: surface = sheet.material_override if sheet != null else Primitives.fresh_material(body_data(body_id).color)
	var fill := Primitives.mesh_node(Primitives.box_mesh(Vector3(width - 0.03, 1.0, depth - 0.03)), surface, Vector3(-0.015, -0.5, -0.015), flood)
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floods[id] = {"node": flood, "body": body, "water": body_id, "key": "crossing:" + id}
	_fill(floods[id], float(body.get_meta("shown")))

## A walled stub's flood shows while its crossing is shut: `open` says, by
## crossing id, whether it stands open.
func show_floods(open: Callable) -> void:
	for id: String in floods:
		floods[id].node.visible = not bool(open.call(id))

# --- Locks ---

## Places the doors, spillways and walls from this stage's water, over three
## build steps: the plan, the runs (from the stage's bake at `bake_path`),
## then the pieces. Await it.
func build_locks(bake_path: String) -> void:
	if water.is_empty(): return
	var stage_plan := plan()
	await host._build_step()
	WaterLocks.load_runs(stage_plan, bake_path)
	await host._build_step()
	locks = WaterLocks.new()
	# The dressing's spillway look ("falls" makes each spillway a waterfall).
	var dressing: Variant = host.get("dressing")
	if dressing is Dictionary: locks.spill_style = str(dressing.get("spillway", "trickle"))
	locks.build(stage_plan, host.terrain)
	await host._build_step()
	# Everything that holds the water or stands in it is built: the rings' edges.
	var flooded: Array = []
	for flood: Dictionary in floods.values(): flooded.append(flood.node)
	await look.build_edges(bodies, flooded)

## This stage's water for the locks kit: every floor, sunken crossing (a pit
## sealed by its walls, dry in every state but a walled stub's, flooded with
## its water in a copy of each) and body of water (basins first, as the first
## matching area wins), the walkways, the walls built to hold water, and every
## set of levels the controls can show.
func plan() -> Dictionary:
	if water.is_empty(): return {}
	var definition: Dictionary = host.chapter_definition
	var areas: Array = []
	# Floors, pits and walkways as drawn (kit/walk_reach.gd): what holds the
	# water stands at their drawn edges.
	for island: Dictionary in definition.get("islands", []):
		areas.append({"id": "island:" + str(island.id), "kind": "floor", "rects": host.drawn_pieces(island), "height": float(island.get("height_cm", 0)) / 100.0})
	for id: String in walled: areas.append({"id": "crossing:" + id, "kind": "pit", "rects": [crossing_rect(_route(id))]})
	var all: Array = water.get("bodies", [])
	for body: Dictionary in all.filter(func(each: Dictionary) -> bool: return bool(each.get("basin", false))) + open_bodies():
		areas.append({"id": str(body.id), "kind": "water", "rects": body.rects})
	var mouths: Array = []
	for route: Dictionary in definition.get("bridges", []) + definition.get("stairs", []):
		mouths.append({"id": str(route.id), "rect": crossing_rect(route)})
	var states: Array = []
	_states(water_levels(), all, 0, {}, states)
	var found := {"areas": areas, "bounds": water.bounds, "mouths": mouths, "walls": walls.duplicate(), "states": states, "seabed": seabed(), "wall_top": wall_top()}
	# Each pool's own floor, for a block that gives any (bed()).
	var beds := {}
	for body: Dictionary in water.get("bodies", []):
		if body.has("bed"): beds[str(body.id)] = float(body.bed)
	if not beds.is_empty(): found["beds"] = beds
	return found

## Every combination of the bodies' levels, the first body outermost; after
## each, the same levels with every walled stub shut and flooded.
func _states(levels: Dictionary, all: Array, index: int, dry: Dictionary, states: Array) -> void:
	if index == all.size():
		var state := dry.duplicate()
		states.append(state)
		if floods.is_empty(): return
		var flooded := state.duplicate()
		for id: String in floods: flooded[floods[id].key] = state[floods[id].water]
		states.append(flooded)
		return
	var id := str(all[index].id)
	for level: float in (levels[id] as Dictionary).values():
		dry[id] = level
		_states(levels, all, index + 1, dry, states)
	dry.erase(id)

## The levels for the locks, from each body's "target" (where it is going) or
## "shown" (where it stands this frame) meta; a flooded walled stub stands at
## its water's, a dry one at the seabed (dry to the locks), every other walled
## crossing stays dry. Refills one dictionary per meta with the same keys in
## the same order, so it allocates nothing and equal levels hash the same.
func lock_levels(meta: String) -> Dictionary:
	var levels: Dictionary = _lock_targets if meta == "target" else _lock_shown
	for body: String in bodies: levels[body] = float(bodies[body].get_meta(meta))
	for id: String in floods:
		levels[floods[id].key] = levels[floods[id].water] if (floods[id].node as Node3D).visible else seabed()
	return levels

## Where the spirits stand (plan cm) and which crossings are open, from the
## snapshot: the walls in front of a spirit on a walled stub fade, and a door
## dips while one stands in its mouth. Immediate snaps.
func occupy(spirits: PackedVector2Array, routes: Dictionary, immediate: bool) -> void:
	if fade != null: fade.occupy(spirits, immediate)
	look.present()
	if not is_instance_valid(locks): return
	locks.present(lock_levels("target"), immediate)
	locks.occupy(spirits, routes, immediate)
	# A door that must rise stands clear of the water shown now at once.
	if locks.moving(): locks.advance(0.0, lock_levels("shown"))

## The kit's nodes that move, stretch, show, hide or fade: never folded.
func moving_nodes() -> Array:
	var found: Array = bodies.values()
	for flood: Dictionary in floods.values(): found.append(flood.node)
	if fade != null: found.append_array(fade.meshes())
	return found
