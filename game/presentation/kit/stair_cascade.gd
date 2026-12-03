extends RefCounted
## World kit: a stair the river runs down. A stair a water control keeps shut
## (the Falls' mill steps and old riverbed, which the mill's sluice sends the
## race down one at a time) shows its cause instead of a chain: a dam. A stone
## wall across the stair's head holds a pond on the floor above, the sluice gate
## stands in the wall, and the pond sits full while the gate is shut. Opening
## the gate drops the pond and the river runs down the steps tread to tread, with
## a small fall and foam at each riser, and stops again when the gate shuts.
## The gate stands at the water's source, so no pipe or rope runs to it.
##
## The pond is fed from the cliff side: behind it a rock outcrop (a Blender
## model, assets/models/water_gate.glb) holds a stone trough, and the stream in
## the trough pours off the rock's front edge, wide, into the pond. A trough
## runs to the outcrop from the nearest higher water (a pool or a gorge trickle,
## kit/gorge.gd) over the water, round the floors, on stone piers (feed()). Where
## there is no higher water within reach the outcrop stands alone with the stream
## coming out of its top.
##
## The chapter's dressing lists the stairs ("flooded_stairs": [stair ids]);
## water_world builds, presents and advances this kit, so a new level needs
## no code of its own.
##
## Presentation only: shown from the snapshot's open routes, so live play, the
## memory and every replay agree. The dam, the pond and the feed stand
## whatever the route; the water on the steps, the pond's level and the gate's
## plank follow it.
const Props = preload("res://presentation/kit/props.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const Models = preload("res://presentation/kit/models.gd")
const Gorge = preload("res://presentation/kit/gorge.gd")
const MODEL := "res://assets/models/water_gate.glb"
## The water lies this far over the treads' slope (m), and spans the stair's width less this on each side.
const LIFT := 0.14
const SIDE_GAP := 0.06
## The gate stands this far down the stair from its head (m); its plank lifts this far when it lets the water through.
const GATE_IN := 0.2
const GATE_LIFT := 0.5
## How fast the water rises or drains (full depth a second).
const RATE := 1.8
## Under this much of it, the water is not drawn.
const GONE := 0.02
## The dam's wall stands WALL_H over the stair's head, the pond DEPTH long and the pond's water POND_ABOVE over the head,
## sinking POND_DROP while the gate lets the river run.
const WALL_H := 0.76
const POND_ABOVE := 0.66
const POND_DROP := 0.5
const DEPTH := 2.1
const STONE_WALL := Color("b9ad98")
const STONE_CAP := Color("8d8168")
const WET_STONE := Color("8f866f")
## The outcrop (as modelled 1.6 m deep and 2.4 m across, 1 m tall): its depth stretch, how far over the floor the trough's bed
## rides (m, at least), how high over the pond it stands at most (m) and a stand-alone one's height over the floor.
const ROCK_STRETCH := 1.25
## The cap's height (m, as modelled).
const CAP := 0.5
## The trough's entry on the rock's top is this far in from its pond-side edge (m).
const ROCK_ENTRY := 1.3
const ROCK_LOW := 0.9
## The rock's top stands at least this far over the pond's water (m), so the pour reads.
const ROCK_OVER := 0.45
const ROCK_HIGH := 1.5
const ROCK_ALONE := 1.7
## The stream's width in the trough and over the lip (m).
const TROUGH_WIDE := 0.9
const FALL_WIDE := 1.3
## Piers stand at most this far apart (m); the trough keeps this far from every floor (m).
const PIER_EVERY := 2.4
const KEEP_OFF := 0.3
## The route's grid (m) and its search ends at this many metres of trough.
const CELL := 0.5
const REACH_MAX := 44.0
## A source farther than this from the outcrop (m) is not tried.
const SOURCE_NEAR := 22.0
## Cells this near the outcrop's entry are free whatever floor lies under them (m).
const NEAR_ENTRY := 1.8
## The trough may cross a floor that stands at least CLEAR under its bed (m), at OVER_COST extra a cell.
const CLEAR := 1.2
const OVER_COST := 3.0
const TURN_COST := 7.0
## The feed named in the environment (prototype switch for the owner's pick): "ledge" from the nearest higher water, "cliff" from a gorge trickle.
const FEED_ENV := "AY_WATER_FEED"

## stair id -> {pivot, water, foam, plank, pond, fall, shown (0 to 1), target (0 or 1), top, full, edge, ...}
var _sheets: Dictionary = {}

## Lays a dam, its gate and its water on each of `ids` found in `view.stairs`, under
## `parent`. `river` gives the water material for a stair's rect (cm).
func build(parent: Node3D, view: Dictionary, ids: Array, river: Callable) -> void:
	clear()
	for stair: Dictionary in view.get("stairs", []):
		if str(stair.id) not in ids: continue
		var r: Array = stair.rect_cm
		var along_x: bool = str(stair.axis) == "x"
		var foot_at := Vector2(float(r[0]), (float(r[1]) + float(r[3])) * 0.5) if along_x else Vector2((float(r[0]) + float(r[2])) * 0.5, float(r[1]))
		var head_at := Vector2(float(r[2]), foot_at.y) if along_x else Vector2(foot_at.x, float(r[3]))
		var foot := Vector3(foot_at.x, float(stair.from_height_cm), foot_at.y) / 100.0
		var head := Vector3(head_at.x, float(stair.get("to_height_cm", stair.from_height_cm)), head_at.y) / 100.0
		var width := (float(r[3]) - float(r[1]) if along_x else float(r[2]) - float(r[0])) / 100.0 - SIDE_GAP * 2.0
		var rise := head - foot
		var flat := Vector3(rise.x, 0, rise.z).normalized()
		var pivot := Node3D.new()
		pivot.name = "StairCascade_" + str(stair.id)
		pivot.position = foot
		pivot.rotation.y = atan2(-flat.z, flat.x)
		parent.add_child(pivot)
		var sheet := {"pivot": pivot, "shown": 0.0, "target": 0.0, "id": str(stair.id)}
		_dam(sheet, pivot, Vector2(rise.x, rise.z).length(), rise.y, width, river.call(r))
		_sheets[str(stair.id)] = sheet
		_apply(sheet, 0.0)

## One flat quad lying at height y, both ways round.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, upright: bool) -> void:
	var pts := [a, b, c, d]
	for order: Array in [[0, 1, 2, 0, 2, 3], [0, 2, 1, 0, 3, 2]]:
		for i: int in order:
			var v: Vector3 = pts[i]
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v.x + v.z, v.y) if upright else Vector2(v.x, v.z))
			st.add_vertex(v)

static func _mesh(parent: Node3D, st: SurfaceTool, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

static func _flat(parent: Node3D, x0: float, x1: float, y: float, hw: float, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(st, Vector3(x0, y, -hw), Vector3(x1, y, -hw), Vector3(x1, y, hw), Vector3(x0, y, hw), false)
	_mesh(parent, st, material)

## Stepped water: a thin sheet over each tread and a falling sheet down each riser,
## so the water hugs the stair and drops tread to tread, with foam where it lands.
## `start` is the x the water begins at (the gate), `top_y` the height it leaves from.
static func _stepped(pivot: Node3D, length: float, h: float, w: float, material: Material, start: float, top_y: float) -> Array:
	var s := length / 10.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foam := SurfaceTool.new()
	foam.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := w * 0.5
	var tops: Array = []
	for i: int in range(10): tops.append(maxf(h * float(i + 1) / 10.0, 0.02) + 0.03)
	for i: int in range(10):
		var x0 := float(i) * s + 0.02
		var x1 := minf(float(i + 1) * s - 0.02, start)
		if x1 <= x0: continue
		_quad(st, Vector3(x0, tops[i], -hw), Vector3(x1, tops[i], -hw), Vector3(x1, tops[i], hw), Vector3(x0, tops[i], hw), false)
		var xe := float(i) * s - 0.012
		var low: float = tops[i - 1] if i > 0 else 0.02
		_quad(st, Vector3(xe, low, -hw), Vector3(xe, tops[i], -hw), Vector3(xe, tops[i], hw), Vector3(xe, low, hw), true)
		Props._falls_foam(foam, Vector3(xe + 0.1, low + 0.012, 0), Vector2(0.14, hw - 0.03))
	if top_y > h + 0.1:
		var top_tread: float = tops[9]
		var xs := start - 0.04
		_quad(st, Vector3(xs, top_tread, -hw + 0.04), Vector3(xs, top_y, -hw + 0.04), Vector3(xs, top_y, hw - 0.04), Vector3(xs, top_tread, hw - 0.04), true)
		Props._falls_foam(foam, Vector3(xs - 0.1, top_tread + 0.012, 0), Vector2(0.16, hw - 0.1))
	return [_mesh(pivot, st, material), _mesh(pivot, foam, Props._falls_material())]

## The dam: a stone wall across the stair's head holds a pond on the floor above and the gate stands in the wall.
## The pond stands near the wall's rim while the gate is shut and sinks POND_DROP while it runs; the stepped water
## runs from the gate down the treads. Behind the pond stands the outcrop (_rock) the stream pours off.
func _dam(sheet: Dictionary, pivot: Node3D, length: float, h: float, w: float, material: Material) -> void:
	var hw := w * 0.5 + 0.5
	var dx := length + 0.1
	var seg := hw - w * 0.5
	var full := h + POND_ABOVE
	for sz: float in [-1.0, 1.0]:
		Parts.box(Vector3(0.28, WALL_H, seg), STONE_WALL, Vector3(dx, h + WALL_H * 0.5, sz * (w * 0.5 + seg * 0.5)), pivot)
		Parts.box(Vector3(0.32, 0.06, seg + 0.04), STONE_CAP, Vector3(dx, h + WALL_H + 0.03, sz * (w * 0.5 + seg * 0.5)), pivot)
		Parts.box(Vector3(DEPTH, WALL_H, 0.2), STONE_WALL, Vector3(dx + DEPTH * 0.5, h + WALL_H * 0.5, sz * hw), pivot)
		Parts.box(Vector3(DEPTH + 0.04, 0.06, 0.26), STONE_CAP, Vector3(dx + DEPTH * 0.5, h + WALL_H + 0.03, sz * hw), pivot)
	# The stone the water has wetted, showing where the pond sinks from.
	for sz: float in [-1.0, 1.0]:
		Parts.box(Vector3(DEPTH - 0.1, POND_DROP - 0.02, 0.02), WET_STONE, Vector3(dx + DEPTH * 0.5, full - POND_DROP * 0.5 - 0.02, sz * (hw - 0.115)), pivot)
	var pond := Node3D.new()
	pivot.add_child(pond)
	_flat(pond, dx + 0.12, dx + DEPTH - 0.08, full, hw - 0.1, material)
	var gate := Node3D.new()
	gate.position = Vector3(dx - 0.02, h, 0)
	gate.rotation.y = PI * 0.5
	pivot.add_child(gate)
	sheet.plank = Parts.sluice_gate(w, Vector3.ZERO, gate)
	var made := _stepped(pivot, length, h, w, material, dx - 0.12, h)
	sheet.water = made[0]
	sheet.foam = made[1]
	sheet.pond = pond
	sheet.h = h
	sheet.full = full
	sheet.hw = hw
	sheet.dx = dx
	sheet.index = _sheets.size()

## The pond's three free sides as rigs: {n (outward, local xz), at (local, on the pond's edge), span (m along the side)}.
static func _sides(sheet: Dictionary) -> Array:
	var dx: float = sheet.dx
	var hw: float = sheet.hw
	return [
		{"n": Vector2(1, 0), "at": Vector3(dx + DEPTH + 0.12, 0, 0), "span": hw * 2.0 + 0.4},
		{"n": Vector2(0, 1), "at": Vector3(dx + DEPTH * 0.5, 0, hw + 0.12), "span": DEPTH + 0.4},
		{"n": Vector2(0, -1), "at": Vector3(dx + DEPTH * 0.5, 0, -hw - 0.12), "span": DEPTH + 0.4},
	]

## The side the rock should stand on: the one facing away from the camera, so the pour falls toward it.
static func _side_for(sheet: Dictionary, yaw: float, camera: Vector3) -> Dictionary:
	var basis := Basis(Vector3.UP, yaw)
	var best: Dictionary = {}
	var low := INF
	for side: Dictionary in _sides(sheet):
		var n: Vector2 = side.n
		var out := basis * Vector3(n.x, 0, n.y)
		var facing := out.x * camera.x + out.z * camera.z
		if facing < low:
			low = facing
			best = side
	return best

## Stands the rock on `side` of `sheet`'s pond: the gorge's own courses from `foot` (local y) up to `top` - CAP,
## a Blender cap on them, and the stream's pour over the pond-side edge into the pond.
func _outcrop(sheet: Dictionary, side: Dictionary, foot: float, top: float) -> void:
	var pivot: Node3D = sheet.pivot
	var n: Vector2 = side.n
	var rig := Node3D.new()
	rig.name = "Outcrop"
	rig.position = side.at
	rig.rotation.y = atan2(-n.y, n.x)
	pivot.add_child(rig)
	var span: float = side.span
	var body := Node3D.new()
	body.rotation.y = -PI * 0.5
	body.position = Vector3(0, foot, 0)
	rig.add_child(body)
	Gorge.rock_face(body, -span * 0.5, span * 0.5, 0.0, top - CAP - foot, 0.0, 0.12, int(sheet.index))
	var cap := Models.still(MODEL, "gate_rock", Props.FALLS_COLORS, rig)
	cap.position = Vector3(0.8 * ROCK_STRETCH, top - CAP - 0.04, 0)
	cap.scale = Vector3(ROCK_STRETCH, 1.0, span / 2.4)
	sheet.top = top
	# The pour: a wide sheet that leaves the trough's end, rounds the lip and falls to the pond.
	var fall := Node3D.new()
	fall.position = Vector3(-0.02, top + LIFT, 0)
	fall.rotation.y = -PI * 0.5
	rig.add_child(fall)
	var crest := Props._falls_crest(Vector3(0, 0.0, -0.5), 0.0, 0.0, float(sheet.full) - top - LIFT, 0.42, 0.14, 0.14)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	Props._falls_strip(surface, FALL_WIDE, crest[0], crest[1], [], 1.0)
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.material_override = Props._falls_material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fall.add_child(node)
	sheet.fall = fall
	var foam := SurfaceTool.new()
	foam.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at: Vector3 = side.at
	var landing := Vector3(at.x - n.x * 0.45, float(sheet.full) + 0.02, at.z - n.y * 0.45)
	Props._falls_foam(foam, landing, Vector2(0.5, FALL_WIDE * 0.5 + 0.1) if absf(n.x) > 0.5 else Vector2(FALL_WIDE * 0.5 + 0.1, 0.5))
	_mesh(sheet.pond, foam, Props._falls_material())

func clear() -> void:
	_sheets.clear()

func is_empty() -> bool:
	return _sheets.is_empty()

## Sets where each gate and its water go from the snapshot's open routes: shut
## means the gate is up and the water runs. `immediate` (a seek, a retry,
## reduced motion) jumps there.
func present(state: Dictionary, immediate: bool) -> void:
	var routes: Dictionary = state.get("bridges", {})
	for id: String in _sheets:
		var sheet: Dictionary = _sheets[id]
		sheet.target = 0.0 if bool(routes.get(id, false)) else 1.0
		if immediate: _apply(sheet, sheet.target)

## Drains or fills the water that is on its way; nothing once it rests.
func advance(delta: float) -> void:
	for id: String in _sheets:
		var sheet: Dictionary = _sheets[id]
		if is_equal_approx(float(sheet.shown), float(sheet.target)): continue
		_apply(sheet, move_toward(float(sheet.shown), float(sheet.target), RATE * delta))

## Whether any water is still moving.
func moving() -> bool:
	for sheet: Dictionary in _sheets.values():
		if not is_equal_approx(float(sheet.shown), float(sheet.target)): return true
	return false

## The river's level `shown` (0 drained, 1 running): the water on the steps rises
## from nothing about the foot, the gate's plank lifts and the pond sinks, so the
## pour into it falls that much further.
func _apply(sheet: Dictionary, shown: float) -> void:
	sheet.shown = shown
	var water := sheet.water as Node3D
	if not is_instance_valid(water): return
	water.visible = shown > GONE
	(sheet.foam as Node3D).visible = shown > GONE
	water.scale = Vector3(1.0, maxf(shown, 0.001), 1.0)
	(sheet.plank as Node3D).position.y = Parts.SLUICE_SHUT + GATE_LIFT * shown
	(sheet.pond as Node3D).position.y = -POND_DROP * shown
	if sheet.has("fall"):
		var drop := float(sheet.top) + LIFT - float(sheet.full)
		(sheet.fall as Node3D).scale = Vector3(1.0, (drop + POND_DROP * shown) / drop, 1.0)

# ---- the feed: a trough from the nearest higher water to the outcrop ----

## Builds the outcrop behind each pond and the trough that feeds it, once the world's water, floors
## and gorge stand. `world` gives the chapter definition, the water bodies and the terrain.
func feed(world: Node3D) -> void:
	for id: String in _sheets:
		_feed_one(world, _sheets[id])

func _feed_one(world: Node3D, sheet: Dictionary) -> void:
	var pivot: Node3D = sheet.pivot
	var yaw := pivot.rotation.y
	var basis := Basis(Vector3.UP, yaw)
	var h: float = sheet.h
	var side := _side_for(sheet, yaw, world.camera_from())
	var n: Vector2 = side.n
	var at: Vector3 = side.at
	# The trough's last run goes from its entry on the rock's top, ROCK_ENTRY from the edge, straight to the pour.
	var entry_world := pivot.position + basis * (at + Vector3(n.x, 0, n.y) * ROCK_ENTRY)
	var lip_world := pivot.position + basis * at
	var min_bed := maxf(pivot.position.y + h + ROCK_LOW, pivot.position.y + float(sheet.full) + ROCK_OVER)
	var sources := _sources(world, Vector2(entry_world.x, entry_world.z), min_bed)
	var route: Array = []
	var picked: Dictionary = {}
	var blocked := _blocked(world)
	for source: Dictionary in sources:
		var bed_try := minf(float(source.bed), pivot.position.y + float(sheet.full) + ROCK_HIGH)
		var route_now := _route(Vector2(source.at.x, source.at.y), Vector2(entry_world.x, entry_world.z), blocked, bed_try, world)
		if route_now.size() >= 2:
			route = route_now
			picked = source
			break
	# Where the rock stands: on the floor it overlaps, else down to the water's bed.
	var centre := pivot.position + basis * (at + Vector3(n.x, 0, n.y) * 0.8)
	var floor_y := pivot.position.y + h
	var foot_abs: float = floor_y if _over_floor(world, Vector2(centre.x, centre.z)) else minf(floor_y, world.waters.bed_at(Vector2(centre.x, centre.z) * 100.0))
	if route.is_empty():
		_outcrop(sheet, side, h, h + ROCK_ALONE)
		return
	var bed := minf(float(picked.bed), pivot.position.y + float(sheet.full) + ROCK_HIGH)
	_outcrop(sheet, side, foot_abs - pivot.position.y, bed - pivot.position.y)
	var holder := Node3D.new()
	holder.name = "StairFeed_" + str(sheet.id)
	world.terrain.add_child(holder)
	var points: Array = route.duplicate()
	points.append(Vector2(lip_world.x, lip_world.z))
	_trough(world, holder, _tidy(points), bed, picked, sheet)

## Where the stream could come from, nearest first: {at (xz, m), bed (the trough's height, m), kind}.
func _sources(world: Node3D, from: Vector2, min_bed: float) -> Array:
	var found: Array = []
	var option := OS.get_environment(FEED_ENV)
	if option != "ledge":
		var gorge: Node = world.terrain.get_node_or_null("Gorge")
		if gorge != null:
			for foot: Vector3 in gorge.get_meta("trickles", []):
				if foot.y - 0.1 >= min_bed:
					found.append({"at": Vector2(foot.x, maxf(foot.z + 0.9, _wall_front(world) + 1.0)), "bed": foot.y - 0.1, "kind": "cliff"})
	if option != "cliff":
		for body: Dictionary in world.waters.water.get("bodies", []):
			var levels: Dictionary = body.levels
			var level := float(levels.get(body.get("rest", ""), levels.values().max()))
			if level - 0.35 < min_bed: continue
			var best := Vector2.ZERO
			var near := INF
			for rect: Array in body.rects:
				var spot := Vector2(clampf(from.x, float(rect[0]) / 100.0, float(rect[2]) / 100.0), clampf(from.y, float(rect[1]) / 100.0, float(rect[3]) / 100.0))
				if spot.distance_to(from) < near:
					near = spot.distance_to(from)
					best = spot
			if near < INF: found.append({"at": best, "bed": level - 0.35, "kind": "ledge", "level": level})
	found = found.filter(func(source: Dictionary) -> bool: return (source.at as Vector2).distance_to(from) < SOURCE_NEAR)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.at as Vector2).distance_to(from) < (b.at as Vector2).distance_to(from))
	return found

## The gorge wall's front (z, m), or far away when there is none.
static func _wall_front(world: Node3D) -> float:
	var gorge: Dictionary = world.dressing.get("gorge", {})
	return float((gorge.get("wall", {}) as Dictionary).get("front", -100000)) / 100.0

## Every floor, bridge and stair as [rect (m, grown by KEEP_OFF), top (its highest walking height, m)].
func _blocked(world: Node3D) -> Array:
	var rects: Array = []
	var level: Dictionary = world.chapter_definition
	for kind: String in ["islands", "bridges", "stairs"]:
		for item: Dictionary in level.get(kind, []):
			var r: Array = item.rect_cm
			var top := maxf(float(item.get("height_cm", item.get("from_height_cm", 0))), float(item.get("to_height_cm", 0))) / 100.0
			rects.append([Rect2(float(r[0]) / 100.0, float(r[1]) / 100.0, float(r[2] - r[0]) / 100.0, float(r[3] - r[1]) / 100.0).grow(KEEP_OFF), top])
	return rects

## The shortest trough from `from` to `to` (xz, m) over free cells, turning as little as it can: corner points, [] if none within
## REACH_MAX. A grid walk (CELL m) whose cost is a step and a turn's penalty; cells over floors are free only close to `to`.
func _route(from: Vector2, to: Vector2, blocked: Array, bed: float, world: Node3D) -> Array:
	var wall_z := _wall_front(world)
	var lo := Vector2(minf(from.x, to.x) - 6.0, maxf(minf(from.y, to.y) - 8.0, wall_z + 0.9))
	var hi := Vector2(maxf(from.x, to.x) + 6.0, maxf(from.y, to.y) + 6.0)
	var cols := int(ceil((hi.x - lo.x) / CELL)) + 1
	var rows := int(ceil((hi.y - lo.y) / CELL)) + 1
	var free := PackedByteArray()
	free.resize(cols * rows)
	for j in range(rows):
		for i in range(cols):
			var at := lo + Vector2(i, j) * CELL
			var kind := 1 if at.y > wall_z + 0.7 else 0
			if kind == 1:
				for item: Array in blocked:
					if (item[0] as Rect2).has_point(at):
						kind = 2 if bed - float(item[1]) >= CLEAR else 0
						if kind == 0: break
			free[j * cols + i] = kind if kind != 0 else (1 if at.distance_to(to) < NEAR_ENTRY else 0)
	var start := _cell(from, lo, cols, rows)
	var goal := _cell(to, lo, cols, rows)
	if start.x < 0 or goal.x < 0: return []
	# The start may sit in a blocked margin: take the nearest free cell.
	start = _nearest_free(start, free, cols, rows)
	if start.x < 0: return []
	var dirs := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
	var cost := {}
	var came := {}
	var open: Array = []
	for d in range(4):
		var key := _key(start, d, cols)
		cost[key] = 0.0
		open.append([0.0, key])
	var done_key := -1
	while not open.is_empty():
		var low_at := 0
		for n in range(1, open.size()):
			if float(open[n][0]) < float(open[low_at][0]): low_at = n
		var top: Array = open[low_at]
		open[low_at] = open.back()
		open.pop_back()
		var key: int = top[1]
		if float(top[0]) > float(cost.get(key, INF)): continue
		var d := key % 4
		var cell := _cell_of(key >> 2, cols)
		if cell == goal:
			done_key = key
			break
		if float(top[0]) > REACH_MAX / CELL * 3.0: continue
		for turn in [0, 1, 3]:
			var nd: int = (d + int(turn)) % 4
			var nxt: Vector2i = cell + dirs[nd]
			if nxt.x < 0 or nxt.y < 0 or nxt.x >= cols or nxt.y >= rows: continue
			if free[nxt.y * cols + nxt.x] == 0: continue
			var nk := _key(nxt, nd, cols)
			var nc := float(top[0]) + 1.0 + (TURN_COST if turn != 0 else 0.0) + (OVER_COST if free[nxt.y * cols + nxt.x] == 2 else 0.0)
			if nc < float(cost.get(nk, INF)):
				cost[nk] = nc
				came[nk] = key
				open.append([nc, nk])
	if done_key < 0: return []
	var cells: Array = []
	var walk := done_key
	while true:
		cells.push_front(lo + Vector2(_cell_of(walk >> 2, cols)) * CELL)
		if not came.has(walk): break
		walk = came[walk]
	return cells

@warning_ignore("integer_division")
static func _cell_of(index: int, cols: int) -> Vector2i:
	return Vector2i(index % cols, index / cols)

static func _key(cell: Vector2i, d: int, cols: int) -> int:
	return (cell.y * cols + cell.x) * 4 + d

static func _cell(at: Vector2, lo: Vector2, cols: int, rows: int) -> Vector2i:
	var cell := Vector2i(roundi((at.x - lo.x) / CELL), roundi((at.y - lo.y) / CELL))
	return cell if cell.x >= 0 and cell.y >= 0 and cell.x < cols and cell.y < rows else Vector2i(-1, -1)

static func _nearest_free(cell: Vector2i, free: PackedByteArray, cols: int, rows: int) -> Vector2i:
	for ring in range(0, 8):
		for j in range(-ring, ring + 1):
			for i in range(-ring, ring + 1):
				var c := cell + Vector2i(i, j)
				if c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows: continue
				if free[c.y * cols + c.x] != 0: return c
	return Vector2i(-1, -1)

## The route's points with the grid's collinear ones dropped.
static func _tidy(points: Array) -> Array:
	var out: Array = []
	for p: Vector2 in points:
		if out.size() >= 2:
			var a: Vector2 = out[out.size() - 2]
			var b: Vector2 = out.back()
			if (b - a).normalized().distance_to((p - b).normalized()) < 0.01:
				out[out.size() - 1] = p
				continue
		if out.size() >= 1 and (out.back() as Vector2).distance_to(p) < 0.05: continue
		out.append(p)
	return out

## Lays the trough along `points` (xz, m, the last at the lip) at height `bed`: straight pieces between bends, piers or the
## cliff's rock under it over the water, the stream on top, and the little fall where it leaves its source.
func _trough(world: Node3D, holder: Node3D, points: Array, bed: float, source: Dictionary, sheet: Dictionary) -> void:
	var colors: Dictionary = Props.FALLS_COLORS
	var pivot: Node3D = sheet.pivot
	var stream := SurfaceTool.new()
	stream.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array = []
	var falling: Array = []
	var across: Array = []
	var count := points.size()
	for k in range(count - 1):
		var a: Vector2 = points[k]
		var b: Vector2 = points[k + 1]
		var d := (b - a).normalized()
		var length := a.distance_to(b)
		var cut_a := 0.6 if k > 0 else 0.0
		var cut_b := 0.6 if k < count - 2 else 0.0
		var run := length - cut_a - cut_b
		var yaw := atan2(-d.y, d.x)
		if run > 0.1:
			var pieces := maxi(1, roundi(run))
			for n in range(pieces):
				var mid := a + d * (cut_a + (float(n) + 0.5) * run / float(pieces))
				var piece := Models.still(MODEL, "stone_trough", colors, holder)
				piece.position = Vector3(mid.x, bed, mid.y)
				piece.rotation.y = yaw
				piece.scale = Vector3(run / float(pieces), 1.0, 1.0)
		# Water: one row at each end of the straight, across to the side.
		var side := Vector3(-d.y, 0, d.x) * -1.0
		for end: Array in [[a + d * cut_a, 0.0], [b - d * cut_b, 0.0]]:
			var spot: Vector2 = end[0]
			rows.append(Vector3(spot.x, bed + 0.14, spot.y))
			falling.append(0.0)
			across.append(side)
		# Supports under the straight, where it stands over water.
		var steps := maxi(1, ceili(length / PIER_EVERY))
		for n in range(steps + 1):
			var at := a + d * (length * float(n) / float(steps))
			if _over_floor(world, at): continue
			var foot: float = world.waters.bed_at(at * 100.0)
			if bed - foot < 0.3: continue
			var pier := Models.still(MODEL, "trough_pier", colors, holder)
			pier.position = Vector3(at.x, foot, at.y)
			pier.scale = Vector3(1.0, bed - foot - 0.0, 1.0)
	# The bends.
	for k in range(1, count - 1):
		var into: Vector2 = ((points[k - 1] as Vector2) - (points[k] as Vector2)).normalized()
		var out: Vector2 = ((points[k + 1] as Vector2) - (points[k] as Vector2)).normalized()
		var bend := Models.still(MODEL, "trough_bend", colors, holder)
		bend.position = Vector3(points[k].x, bed, points[k].y)
		bend.rotation.y = _bend_yaw(into, out)
	# The little fall into the trough where it leaves its source water.
	if source.kind == "ledge":
		var first: Vector2 = points[0]
		var dir := ((points[1] as Vector2) - first).normalized()
		var fall := SurfaceTool.new()
		fall.begin(Mesh.PRIMITIVE_TRIANGLES)
		var level: float = source.level
		var side := Vector3(-dir.y, 0, dir.x)
		var strip := [first_v(first, level, -0.6, dir), first_v(first, level, 0.0, dir), first_v(first, bed + 0.14, 0.35, dir)]
		Props._falls_strip(fall, TROUGH_WIDE, strip, [0.0, 0.7, 1.0], [side, side, side], 1.0)
		var node := MeshInstance3D.new()
		node.mesh = fall.commit()
		node.material_override = Props._stream_material()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(node)
	Props._falls_strip(stream, TROUGH_WIDE, rows, falling, across, 0.0)
	var flow := MeshInstance3D.new()
	flow.name = "Stream"
	flow.mesh = stream.commit()
	flow.material_override = Props._stream_material()
	flow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(flow)

static func first_v(at: Vector2, y: float, along: float, dir: Vector2) -> Vector3:
	return Vector3(at.x + dir.x * along, y, at.y + dir.y * along)

## The yaw that turns the bend model (open at -x and +z) so its openings face `into` and `out` (unit xz directions).
static func _bend_yaw(into: Vector2, out: Vector2) -> float:
	for quarter in range(4):
		var yaw := float(quarter) * PI * 0.5
		var a := _turned(Vector2(-1, 0), yaw)
		var b := _turned(Vector2(0, 1), yaw)
		if (a.distance_to(into) < 0.1 and b.distance_to(out) < 0.1) or (a.distance_to(out) < 0.1 and b.distance_to(into) < 0.1): return yaw
	return 0.0

static func _turned(v: Vector2, yaw: float) -> Vector2:
	return Vector2(v.x * cos(yaw) + v.y * sin(yaw), -v.x * sin(yaw) + v.y * cos(yaw))

static func _over_floor(world: Node3D, at: Vector2) -> bool:
	for item: Dictionary in world.chapter_definition.get("islands", []):
		var r: Array = item.rect_cm
		if at.x * 100.0 > float(r[0]) - 20.0 and at.x * 100.0 < float(r[2]) + 20.0 and at.y * 100.0 > float(r[1]) - 20.0 and at.y * 100.0 < float(r[3]) + 20.0: return true
	return false
