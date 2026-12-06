extends RefCounted
## World kit: where a control's link pipe runs (kit/control_links.gd draws it).
## Pure routing, no nodes: it works from a plan of the stage's surfaces and
## finds a path that lies ON them: along a floor's top, an elbow over its
## edge, straight down the wall (clear of the floor's lip), across the water
## just under its surface, and up the next wall and over its lip. It never
## runs through a floor, deck, wall, rail or prop, and never lies on a crossing
## (a crossing may be shut): water runs pass round crossings, and under their
## decks only when nothing else is left (allow_under).
##
## The plan (metres, x across and z down the map), then prepare():
##   floors:    [{id, y, pieces: [Rect2], bounds: Rect2}] the drawn shapes
##   crossings: [{rect: Rect2, y, low}] bridges and stairs (a stair: y its highest)
##   blocks:    [{rect: Rect2} or {centre: Vector2, radius}], each with an
##              optional "y" (only floors within SAME_FLOOR of it), "owner"
##              (the control it belongs to: its own pipe starts inside it),
##              "low"/"high" (a drawn mesh: only at the pipe's own height),
##              "wet" (a raft's footprint: water runs only, never a floor's)
##   water:     Callable(Vector2) -> {low (lowest level), bed} or {} (none)
## Blocks are already grown by the caller's own margins; this file grows only
## by the pipe's radius, FOOT and EDGE.
##
## Presentation only: built from the hashed stage; nothing here feeds the
## simulation, a recording or a checkpoint.

const CELL := 0.2
## A pipe on a floor lies this far over its walking surface (the floor's own
## trims rise 14 mm and a ground shade 24 mm) plus its radius.
const ROOF := 0.03
## What a floor's edge carries outward: its skirt (kit/surfaces.gd) and, over
## water, a parapet's coping or a fender (kit/water_bodies.gd): the widest of them.
const COLUMN := 0.15
## Water runs keep this far from every floor's drawn edge.
const FOOT := 0.2
## A floor run keeps this far inside the drawn edge, except where it goes over.
const EDGE := 0.03
## The pipe's top stays this far under the lowest water level.
const SUBMERGE := 0.04
## Things this near in height share a floor.
const SAME_FLOOR := 0.3
## A water run stays this far above the bed.
const BED_CLEAR := 0.06
## The most cells a search expands before it gives up.
const BUDGET := 40000
## An end counts as reached this near (metres).
const GOAL_REACH := 0.5
## How far past its ends the search may wander (metres).
const WANDER := 8.0
## Water runs and ways down walls keep this far from a crossing's rectangle
## (a shut one hangs slack below its deck).
const CROSS_AWAY := 0.3
## A drawn mesh this near the control (m) is part of it, not an obstacle to
## its own pipe.
const OWN_REACH := 0.3
## The height a pipe takes up over a floor, and under water (m); a drawn mesh
## whose top is under STANDS over the surface is flat ground, no obstacle.
const DRY_SPAN := 0.15
const WET_SPAN := 0.14
const STANDS := 0.035
## The lookup grid's cell (metres).
const BUCKET := 2.0
## A floor this much higher over another (m) leaves the lower one room for a pipe beneath it.
const HEADROOM := 1.2
## A floor's ways are found once a search comes this near it (m).
const NEAR_FLOOR := 1.2
## The void run lies this far under the lowest floor's top (m).
const VOID_DROP := 0.6
## A pipe on a floor keeps within HUG of a wall, an edge or something standing on the floor; a stretch of floor with
## none that near is open floor, and a step over it costs OPEN_COST times a step along a wall (a pipe runs along walls
## or under water, never across the open floor, unless there is no other way).
const HUG := 0.45
const OPEN_COST := 12.0
## What a step over open floor costs for this router: 1 (no preference) unless the stage asks for OPEN_COST.
var open_cost := 1.0

var floors: Array = []
var crossings: Array = []
var blocks: Array = []
## The boxes (AABB, plan space) of walls, parapets and fenders a pipe may not
## enter: it goes over a low one at the edge, down outside it.
var walls: Array = []
var water: Callable = Callable()
var r := 0.045
var allow_under := false
## Where no water lies between two floors (rooms apart on dry ground), the
## pipe goes down one wall, across under the floors and up the other: the
## last resort, after the water and under-deck runs.
var allow_void := false
## An end counts as reached this near (m); the last pass takes a wider one.
var goal_reach := GOAL_REACH
## What the last route() did, for a test to read.
var stats: Dictionary = {}
## Time spent so far (ms): finding the ways, searching, building lines; and searches made.
var spent := {"portals": 0, "search": 0, "build": 0, "searches": 0}

var _memo: Dictionary = {}
var _open_memo: Dictionary = {}
var _portals: Dictionary = {}
var _forced: Dictionary = {}
var _start_id := -1
var _start_at := Vector2.ZERO
var _origin := Vector2.ZERO
var _width := 0
var _height := 0
var _layers := 0
var _floor_grid: Dictionary = {}
var _cross_grid: Dictionary = {}
var _block_grid: Dictionary = {}
var _wall_grid: Dictionary = {}
var _portals_for := -1
var _done: Dictionary = {}
var _ensured: Dictionary = {}
var _near_grid: Dictionary = {}
## The ways, the cells' validity and the edge counts of each pass (_key()), kept
## so a stage's pairs do not find them again each time the pass changes.
var _passes: Dictionary = {}
var _void_low := 0.0
## Per floor, why its edges gave no way (for a test to read): {floor index: {reason: count}}.
var _why: Dictionary = {}

## How far out from a drawn edge the pipe's centre runs down a wall.
func column_out() -> float:
	return COLUMN + r + 0.02

## Indexes the plan: call once after setting floors, crossings and blocks.
func prepare() -> void:
	_layers = floors.size() + 1
	var box := Rect2()
	var first := true
	for floor: Dictionary in floors:
		box = (floor.bounds as Rect2) if first else box.merge(floor.bounds)
		first = false
	box = box.grow(WANDER)
	_origin = box.position
	_width = maxi(1, int(ceilf(box.size.x / CELL)))
	_height = maxi(1, int(ceilf(box.size.y / CELL)))
	_floor_grid.clear()
	_near_grid.clear()
	_cross_grid.clear()
	_block_grid.clear()
	_wall_grid.clear()
	for wall: AABB in walls: _bucket(_wall_grid, Rect2(Vector2(wall.position.x, wall.position.z), Vector2(wall.size.x, wall.size.z)).grow(0.05), wall)
	for k in range(floors.size()):
		for piece: Rect2 in floors[k].pieces:
			_bucket(_floor_grid, piece.grow(FOOT + 0.05), [k, piece])
			_bucket(_near_grid, piece.grow(NEAR_FLOOR), k)
	for crossing: Dictionary in crossings: _bucket(_cross_grid, (crossing.rect as Rect2).grow(CROSS_AWAY + 0.1), crossing)
	for block: Dictionary in blocks:
		if block.has("rect"): _bucket(_block_grid, block.rect, block)
		else: _bucket(_block_grid, Rect2(block.centre - Vector2.ONE * float(block.radius), Vector2.ONE * float(block.radius) * 2.0), block)
	_memo = {}
	_open_memo = {}
	_portals = {}
	_done = {}
	_ensured = {}
	_passes.clear()
	_portals_for = -1
	_void_low = (floors[0].y if not floors.is_empty() else 0.0) - VOID_DROP
	for floor: Dictionary in floors: _void_low = minf(_void_low, float(floor.y) - VOID_DROP)

static func _bucket(grid: Dictionary, rect: Rect2, item: Variant) -> void:
	for ix in range(int(floorf(rect.position.x / BUCKET)), int(floorf(rect.end.x / BUCKET)) + 1):
		for iz in range(int(floorf(rect.position.y / BUCKET)), int(floorf(rect.end.y / BUCKET)) + 1):
			var key := Vector2i(ix, iz)
			if not grid.has(key): grid[key] = []
			grid[key].append(item)

static func _at(grid: Dictionary, p: Vector2) -> Array:
	return grid.get(Vector2i(int(floorf(p.x / BUCKET)), int(floorf(p.y / BUCKET))), [])

# --- Cells ---------------------------------------------------------------

func low_cell_centre(p: Vector2) -> Vector2:
	var cell := low_cell(p)
	return _centre(cell.x, cell.y)

func _centre(ix: int, iz: int) -> Vector2:
	return _origin + Vector2((float(ix) + 0.5) * CELL, (float(iz) + 0.5) * CELL)

func _centre_of(id: int) -> Vector2:
	var cell := _cell_of(id)
	return _centre(cell.x, cell.y)

func _cell_of(id: int) -> Vector2i:
	@warning_ignore("integer_division")
	var cell := id / _layers
	@warning_ignore("integer_division")
	return Vector2i(cell % _width, cell / _width)

func _id(cell: Vector2i, layer: int) -> int:
	return (cell.y * _width + cell.x) * _layers + layer

func low_cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int((p.x - _origin.x) / CELL), 0, _width - 1), clampi(int((p.y - _origin.y) / CELL), 0, _height - 1))

## Whether `p` is within `rect` grown by `grow` (negative shrinks it; a
## rectangle thinner than that holds nothing).
static func _within(rect: Rect2, p: Vector2, grow: float) -> bool:
	return p.x >= rect.position.x - grow and p.x <= rect.end.x + grow and p.y >= rect.position.y - grow and p.y <= rect.end.y + grow

func _in_pieces(k: int, p: Vector2, grow: float) -> bool:
	for piece: Rect2 in floors[k].pieces:
		if _within(piece, p, grow): return true
	return false

func _in_any_floor(p: Vector2, grow: float) -> bool:
	for entry: Array in _at(_floor_grid, p):
		if _within(entry[1] as Rect2, p, grow): return true
	return false

func _blocked(p: Vector2, y: float, wet: bool) -> bool:
	for block: Dictionary in _at(_block_grid, p):
		if block.has("wet") and not wet: continue
		if block.has("y") and not wet and absf(float(block.y) - y) > SAME_FLOOR: continue
		if block.has("high") and (wet or not _stands(block, y, false)): continue
		if block.has("rect"):
			if (block.rect as Rect2).has_point(p): return true
		elif p.distance_to(block.centre) < float(block.radius): return true
	return false

## Whether a drawn mesh block ("high", "low") stands in the pipe's own height
## (a dry pipe rests on `y`, a wet one lies just under it).
static func _stands(block: Dictionary, y: float, wet: bool) -> bool:
	var span_low := y - WET_SPAN if wet else y
	var span_high := y if wet else y + DRY_SPAN
	return float(block.high) >= span_low + STANDS and float(block.low) <= span_high

## Whether a drawn mesh the control does not stand in (the start's own meshes
## are left to its pipe) or a wall on the deck is at `p` on a floor at `y`.
func _in_the_way(p: Vector2, y: float) -> bool:
	for block: Dictionary in _at(_block_grid, p):
		if not block.has("high") or not (block.rect as Rect2).has_point(p): continue
		if _stands(block, y, false) and not (block.rect as Rect2).grow(OWN_REACH).has_point(_start_at): return true
	return _on_wall(p, y)

func _in_crossing(p: Vector2, grow: float, y: float, wet: bool) -> bool:
	for crossing: Dictionary in _at(_cross_grid, p):
		if not (crossing.rect as Rect2).grow(grow).has_point(p): continue
		if wet or absf(float(crossing.y) - y) < SAME_FLOOR or (float(crossing.y) > y and float(crossing.low) < y + 2.0): return true
	return false

## Whether a pipe may lie on layer `layer` (a floor index, or floors.size()
## for water) at plan point `p`.
func _ok(layer: int, p: Vector2, with_walls: bool = true, inset: float = EDGE) -> bool:
	if layer < floors.size():
		var y: float = floors[layer].y
		if not _in_pieces(layer, p, -inset): return false
		for j in range(floors.size()):
			if j != layer and float(floors[j].y) > y + 0.06 and float(floors[j].y) < y + HEADROOM and _in_pieces(j, p, 0.1): return false
		return not _blocked(p, y, false) and not _in_crossing(p, 0.1, y, false) and not (with_walls and _on_wall(p, y))
	if _in_any_floor(p, FOOT): return false
	var sea := _sea(p)
	if sea.is_empty(): return false
	if _blocked(p, float(sea.low), true): return false
	if _in_wall_wet(p, float(sea.low) - SUBMERGE - r) or _in_mesh_wet(p, float(sea.low) - SUBMERGE - r): return false
	if not allow_under and _in_crossing(p, CROSS_AWAY, float(sea.low), true): return false
	return float(sea.low) - SUBMERGE - 2.0 * r > float(sea.bed) + BED_CLEAR

## Whether the floor cell `id` is open floor: nothing within HUG of it (all eight ways) stops a pipe.
func _open(id: int) -> bool:
	if _open_memo.has(id): return _open_memo[id]
	var layer := id % _layers
	var found := layer < floors.size()
	if found:
		var here := _centre_of(id)
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				if (dx != 0 or dz != 0) and not _ok(layer, here + Vector2(dx, dz).normalized() * HUG, true, -0.02):
					found = false
					break
			if not found: break
	_open_memo[id] = found
	return found

## What a step into cell `next` costs: its length, dearer over open floor.
func _step(next: int, length: float) -> float:
	return length * (open_cost if open_cost > 1.0 and _open(next) else 1.0)

func _key() -> int:
	return (1 if allow_under else 0) + (2 if allow_void else 0)

## The water at `p`: {low, bed}, or with allow_void the dry void's level.
func _sea(p: Vector2) -> Dictionary:
	var sea: Dictionary = water.call(p) if water.is_valid() else {}
	if sea.is_empty() and allow_void: return {"low": _void_low, "bed": _void_low - 1.0}
	return sea

func _valid(id: int) -> bool:
	if id == _start_id: return true
	# The cells round the control are open to its pipe, but not over what stands
	# beside it that is not its own.
	if _forced.has(id): return id % _layers >= floors.size() or not _in_the_way(_centre_of(id), float(floors[id % _layers].y))
	if _memo.has(id): return _memo[id]
	var found := _ok(id % _layers, _centre_of(id))
	_memo[id] = found
	return found

## Whether the floor cell `id` just inside an edge is open to a pipe that goes
## over the edge there: the wall at the edge is gone over (lift_at), so it
## does not count against the cell.
func _valid_at_edge(id: int) -> bool:
	if _forced.has(id) or id == _start_id or id % _layers >= floors.size(): return _valid(id)
	return _ok(id % _layers, _centre_of(id), false)

## Whether a way down at `edge` going out `n` leaves the pipe clear: no other
## floor, crossing or block within its reach.
func column_ok(k: int, edge: Vector2, n: Vector2) -> bool:
	var out := column_out()
	var y: float = floors[k].y
	var across := Vector2(-n.y, n.x)
	for step in range(4):
		var p := edge + n * (out * float(step) / 3.0 + 0.01)
		if step > 0 and _in_any_floor(p, -FOOT) and not _in_pieces(k, p, 0.0): return false
	var column := edge + n * out
	for side in [-1.0, 0.0, 1.0]:
		var p2: Vector2 = column + across * float(side) * (r + 0.06)
		if _in_crossing(p2, CROSS_AWAY, y - 0.5, true) or _blocked(p2, y, true) or _blocked(p2, y, false) or _in_wall(p2, y, r + 0.03): return false
		if _in_any_floor(p2, 0.0) and not _in_pieces(k, p2, 0.0): return false
	return true

## Whether a way up the face of floor `k` (over the lower floor `j` beside it)
## at `edge` going out `n` leaves the pipe clear.
func column_ok_step(k: int, j: int, edge: Vector2, n: Vector2) -> bool:
	var column := edge + n * column_out()
	var across := Vector2(-n.y, n.x)
	var y: float = floors[j].y
	for side in [-1.0, 0.0, 1.0]:
		var p: Vector2 = column + across * float(side) * (r + 0.06)
		if not _in_pieces(j, p, 0.0) or _in_crossing(p, 0.1, y, false) or _blocked(p, y, false) or _in_wall(p, y, r + 0.03): return false
		for m in range(floors.size()):
			if m != j and m != k and float(floors[m].y) > y + 0.06 and _in_pieces(m, p, 0.0): return false
	return true

## Whether a wall box (clear of the floor's own edge) is within `reach` of `p`.
func _in_wall(p: Vector2, y: float, reach: float) -> bool:
	for box: AABB in _at(_wall_grid, p):
		if box.end.y < y - 3.0 or box.position.y > y + 1.0: continue
		if Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)).grow(reach).has_point(p): return true
	return false

## Whether a wall box (a sea wall, a fender) is within the pipe's reach of
## `p` at the height `y` of a run under water.
func _in_wall_wet(p: Vector2, y: float) -> bool:
	for box: AABB in _at(_wall_grid, p):
		if box.end.y < y - r - 0.03 or box.position.y > y + r + 0.03: continue
		if Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)).grow(r + 0.06).has_point(p): return true
	return false

## Whether a drawn mesh stands in the height of a pipe under water at `p`.
func _in_mesh_wet(p: Vector2, y: float) -> bool:
	for block: Dictionary in _at(_block_grid, p):
		if not block.has("high") or not (block.rect as Rect2).has_point(p): continue
		if float(block.high) >= y - r and float(block.low) <= y + r: return true
	return false

## Why a floor cell is closed to a pipe, for a test to read.
func _closed_by(layer: int, p: Vector2) -> String:
	var y: float = floors[layer].y
	if not _in_pieces(layer, p, -EDGE): return "off"
	for j in range(floors.size()):
		if j != layer and float(floors[j].y) > y + 0.06 and float(floors[j].y) < y + HEADROOM and _in_pieces(j, p, 0.1): return "higher"
	if _blocked(p, y, false): return "blocked"
	if _in_crossing(p, 0.1, y, false): return "crossing"
	return "open"

## Whether a wall box that stands over the floor's top is within the pipe's
## reach of `p` (a parapet or fence on the deck).
func _on_wall(p: Vector2, y: float) -> bool:
	for box: AABB in _at(_wall_grid, p):
		if box.end.y < y + STANDS or box.position.y > y + DRY_SPAN: continue
		if Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)).grow(r + 0.06).has_point(p): return true
	return false

## What a wall standing at the floor's edge there asks of the pipe: {top, in}:
## the height it goes over at (the floor's own top when no wall rises) and how
## far inside the edge it comes down to the floor (clear of the wall's inner
## face, walls often stand inside the edge).
func lift_at(k: int, edge: Vector2, n: Vector2) -> Dictionary:
	var y: float = floors[k].y
	var top: float = y + ROOF + r
	var inward := r + 0.06
	var s := -0.3
	while s <= column_out() + r + 0.04:
		var p := edge + n * s
		for block: Dictionary in _at(_block_grid, p):
			if block.has("high") and (block.rect as Rect2).has_point(p) and _stands(block, y, false):
				top = maxf(top, float(block.high) + r + 0.06)
		for box: AABB in _at(_wall_grid, p):
			if box.end.y < y + 0.01 or box.position.y > y + 3.0: continue
			if Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)).grow(r + 0.02).has_point(p):
				top = maxf(top, box.end.y + r + 0.03)
				if s < 0.0: inward = maxf(inward, 0.03 - s)
		s += 0.03
	return {"top": top, "in": inward}

func _add_portal(a: int, b: int, way: Dictionary) -> void:
	for pair: Array in [[a, b], [b, a]]:
		if not _portals.has(pair[0]): _portals[pair[0]] = {}
		if not (_portals[pair[0]] as Dictionary).has(pair[1]): _portals[pair[0]][pair[1]] = way

## The ways between floors and water: for every outer edge of every floor,
## every half cell along it, the floor cell just inside and the water cell
## just outside, with the edge point and the outward direction the pipe goes
## over. {id: {other id: way}}, both ways round.
## Finds the ways over the edges of floor `k` (once per pass), as a search
## comes near it. The cells they read are the same whatever search asks.
func _ensure_floor(k: int) -> void:
	if _done.has(k): return
	_done[k] = true
	var held_forced := _forced
	var held_start := _start_id
	_forced = {}
	_start_id = -1
	var began := Time.get_ticks_msec()
	var wet := floors.size()
	var reach := FOOT + 0.1
	for piece: Rect2 in floors[k].pieces:
		for side in range(4):
			var n := [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)][side] as Vector2
			var length := piece.size.y if n.x != 0.0 else piece.size.x
			var origin := piece.position + (Vector2.ZERO if n.x < 0.0 or n.y < 0.0 else piece.size * Vector2(absf(n.x), absf(n.y)))
			if n.x != 0.0: origin.y = piece.position.y
			else: origin.x = piece.position.x
			var run := Vector2(0, 1) if n.x != 0.0 else Vector2(1, 0)
			var steps := int(floorf((length - 0.2) / CELL))
			for step in range(maxi(steps, 0) + 1):
				var edge: Vector2 = origin + run * (0.1 + float(step) * CELL)
				if _in_pieces(k, edge + n * 0.03, 0.0): continue
				var floor_id := -1
				for inset in [0.1, 0.06, 0.15, 0.2]:
					var candidate := _id(low_cell(edge - n * float(inset)), k)
					if _valid_at_edge(candidate):
						floor_id = candidate
						break
				if not _why.has(k): _why[k] = {"edges": 0, "inside": 0, "wet": 0, "column": 0, "step": 0, "ways": 0}
				_why[k].edges += 1
				if floor_id < 0:
					_why[k].inside += 1
					var reason := _closed_by(k, low_cell_centre(edge - n * 0.1))
					_why[k][reason] = int(_why[k].get(reason, 0)) + 1
					continue
				var wet_id := -1
				for outset in [reach, reach + 0.08, reach + 0.16, reach + 0.3]:
					var candidate := _id(low_cell(edge + n * float(outset)), wet)
					if _valid(candidate):
						wet_id = candidate
						break
				if wet_id < 0: _why[k].wet += 1
				elif column_ok(k, edge, n):
					var lift := lift_at(k, edge, n)
					_why[k].ways += 1
					_add_portal(floor_id, wet_id, {"edge": edge, "n": n, "k": k, "lift": lift.top, "in": lift.in})
					continue
				else: _why[k].column += 1
				# A lower floor close by outside the edge: up its face.
				for entry: int in _floors_near(edge):
					var j := entry
					if j == k or float(floors[j].y) > float(floors[k].y) - 0.06: continue
					var low_id := -1
					for outset in [0.3, 0.4, 0.5, 0.6]:
						var candidate := _id(low_cell(edge + n * float(outset)), j)
						if _valid(candidate):
							low_id = candidate
							break
					if low_id < 0 or not column_ok_step(k, j, edge, n): continue
					_why[k].step += 1
					var lift2 := lift_at(k, edge, n)
					_add_portal(floor_id, low_id, {"edge": edge, "n": n, "k": k, "lift": lift2.top, "in": lift2.in, "step": true, "low": j})
					break
	_forced = held_forced
	_start_id = held_start
	spent.portals += Time.get_ticks_msec() - began

## The floors whose ways a cell at `p` may use: those within NEAR_FLOOR of it.
func _floors_near(p: Vector2) -> Array:
	return _at(_near_grid, p)

# --- Search --------------------------------------------------------------

## A path from `start` (Vector3, on floor `start_layer`) to any of `ends`
## ({pos: Vector3, layer}), as {pts: PackedVector3Array, walls: [...]} or {}
## when there is none. `pts` is the pipe's centre line: floors' tops with ROOF
## and the radius over them, columns down walls, water runs. A wall is {edge,
## n (outward), column, top, bottom}. `own` is the control's disc: its cells
## are open to the pipe that starts in it.
func route(start: Vector3, start_layer: int, ends: Array, own: float = 0.0) -> Dictionary:
	var clock := Time.get_ticks_msec()
	var found := _route(start, start_layer, ends, own)
	spent.search += Time.get_ticks_msec() - clock
	spent.searches += 1
	return found

func _route(start: Vector3, start_layer: int, ends: Array, own: float = 0.0) -> Dictionary:
	_forced.clear()
	_start_id = -1
	if _portals_for != _key():
		if not _passes.has(_key()): _passes[_key()] = {"portals": {}, "memo": {}, "why": {}, "done": {}, "ensured": {}}
		var pass_: Dictionary = _passes[_key()]
		_portals = pass_.portals
		_memo = pass_.memo
		_why = pass_.why
		_done = pass_.done
		_ensured = pass_.ensured
		_portals_for = _key()
	var here := Vector2(start.x, start.z)
	var start_cell := low_cell(here)
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var cell := start_cell + Vector2i(dx, dz)
			if cell.x < 0 or cell.y < 0 or cell.x >= _width or cell.y >= _height: continue
			var centre := _centre(cell.x, cell.y)
			if centre.distance_to(here) <= own + CELL and (_in_pieces(start_layer, centre, -EDGE) if start_layer < floors.size() else not _in_any_floor(centre, 0.0)): _forced[_id(cell, start_layer)] = true
	var start_id := _id(start_cell, start_layer)
	_forced[start_id] = true
	_start_id = start_id
	_start_at = here
	var low := here
	var high := here
	var goals := {}
	for end: Dictionary in ends:
		var p := Vector2((end.pos as Vector3).x, (end.pos as Vector3).z)
		low = low.min(p)
		high = high.max(p)
		goals[int(end.layer)] = goals.get(int(end.layer), []) + [p]
	var lo := low_cell(low - Vector2(WANDER, WANDER))
	var hi := low_cell(high + Vector2(WANDER, WANDER))
	var open: Array = [[0.0, start_id]]
	var best := {start_id: 0.0}
	var from := {start_id: -1}
	var found := -1
	var spent := 0
	var reached := {}
	while not open.is_empty() and spent < BUDGET:
		var node: Array = _pop(open)
		var id: int = node[1]
		if float(node[0]) > float(best.get(id, INF)) + _h(id, goals) + 0.0001: continue
		spent += 1
		var layer := id % _layers
		reached[layer] = true
		var cell := _cell_of(id)
		var centre := _centre(cell.x, cell.y)
		if goals.has(layer):
			var done := false
			for goal: Vector2 in goals[layer]:
				if centre.distance_to(goal) <= goal_reach: done = true
			if done:
				found = id
				break
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				if dx == 0 and dz == 0: continue
				var nx: int = cell.x + dx
				var nz: int = cell.y + dz
				if nx < lo.x or nz < lo.y or nx > hi.x or nz > hi.y: continue
				# A move round a corner touches both cells it passes.
				if dx != 0 and dz != 0 and not (_valid(_id(Vector2i(nx, cell.y), layer)) and _valid(_id(Vector2i(cell.x, nz), layer))): continue
				var next := _id(Vector2i(nx, nz), layer)
				if _valid(next): _relax(open, best, from, id, next, float(best[id]) + _step(next, CELL * (1.41421 if dx != 0 and dz != 0 else 1.0)), goals)
		# Over an edge, between a floor and the water beside it.
		var bucket := Vector2i(int(floorf(centre.x / BUCKET)), int(floorf(centre.y / BUCKET)))
		if not _ensured.has(bucket):
			_ensured[bucket] = true
			for near: int in _floors_near(centre): _ensure_floor(near)
		if layer < floors.size(): _ensure_floor(layer)
		for other: int in _portals.get(id, {}):
			var way: Dictionary = _portals[id][other]
			var there := _centre_of(other)
			_relax(open, best, from, id, other, float(best[id]) + centre.distance_to(there) + _wall_cost(int(way.k), there), goals)
	stats = {"portals": _portals.size(), "visited": spent, "edges": _why.get(start_layer, {}), "reached": reached.keys().map(func(l: int) -> String: return str(floors[l].id) if l < floors.size() else "water")}
	if found < 0: return {}
	var chain: Array = []
	var walk := found
	while walk != -1:
		chain.push_front(walk)
		walk = from[walk]
	return _build(start, chain)

## What a way over an edge costs: the bends and the wall's height.
func _wall_cost(k: int, wet: Vector2) -> float:
	var sea := _sea(wet)
	return 1.2 + maxf(0.0, float(floors[k].y) - float(sea.get("low", floors[k].y))) * 0.5

func _h(id: int, goals: Dictionary) -> float:
	var here := _centre_of(id)
	var nearest := INF
	for layer: int in goals:
		for goal: Vector2 in goals[layer]: nearest = minf(nearest, here.distance_to(goal))
	return maxf(0.0, nearest - goal_reach)

func _relax(open: Array, best: Dictionary, from: Dictionary, id: int, next: int, cost: float, goals: Dictionary) -> void:
	if cost >= float(best.get(next, INF)): return
	best[next] = cost
	from[next] = id
	_push(open, [cost + _h(next, goals), next])

static func _push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		@warning_ignore("integer_division")
		var parent := (i - 1) / 2
		if float(heap[parent][0]) <= float(heap[i][0]): break
		var swap: Array = heap[parent]
		heap[parent] = heap[i]
		heap[i] = swap
		i = parent

static func _pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if not heap.is_empty():
		heap[0] = last
		var i := 0
		while true:
			var a := i * 2 + 1
			var b := a + 1
			var small := i
			if a < heap.size() and float(heap[a][0]) < float(heap[small][0]): small = a
			if b < heap.size() and float(heap[b][0]) < float(heap[small][0]): small = b
			if small == i: break
			var swap: Array = heap[small]
			heap[small] = heap[i]
			heap[i] = swap
			i = small
	return top

# --- Building the line ---------------------------------------------------

## The runs of a chain of cell ids: [{layer, pts: [Vector2]}].
func _runs(chain: Array, start: Vector3) -> Array:
	var runs: Array = []
	for id: int in chain:
		var layer := id % _layers
		if runs.is_empty() or int(runs[-1].layer) != layer: runs.append({"layer": layer, "pts": []})
		runs[-1].pts.append(_centre_of(id))
	# The first run begins exactly at the control.
	runs[0].pts[0] = Vector2(start.x, start.z)
	return runs

## Line of sight from `a` to `b` on `layer` (every half cell valid).
func _sees(layer: int, a: Vector2, b: Vector2) -> bool:
	var steps := maxi(1, int(ceilf(a.distance_to(b) / (CELL * 0.5))))
	for s in range(1, steps):
		if not _valid(_id(low_cell(a.lerp(b, float(s) / float(steps))), layer)): return false
	return true

## How many half cells of the straight line from `a` to `b` on `layer` are open floor.
func _open_along(layer: int, a: Vector2, b: Vector2) -> int:
	var steps := maxi(1, int(ceilf(a.distance_to(b) / (CELL * 0.5))))
	var count := 0
	for s in range(0, steps + 1):
		if _open(_id(low_cell(a.lerp(b, float(s) / float(steps))), layer)): count += 1
	return count

## The open half cells along the path `pts` from point `i` to point `j`.
func _open_over(layer: int, pts: Array, i: int, j: int) -> int:
	var count := 0
	for k in range(i, j): count += _open_along(layer, pts[k], pts[k + 1])
	return count

func _pull(layer: int, pts: Array) -> Array:
	var out: Array = [pts[0]]
	var i := 0
	while i < pts.size() - 1:
		var j := pts.size() - 1
		while j > i + 1 and not (_sees(layer, pts[i], pts[j]) and (open_cost <= 1.0 or _open_along(layer, pts[i], pts[j]) <= _open_over(layer, pts, i, j))): j -= 1
		out.append(pts[j])
		i = j
	return out

func _build(start: Vector3, chain: Array) -> Dictionary:
	var runs := _runs(chain, start)
	for run: Dictionary in runs: run.pts = _pull(int(run.layer), run.pts)
	# How each pair of neighbouring runs meets: over the edge of the floor one.
	var ways: Array = []
	for index in range(runs.size() - 1):
		if int(runs[index].layer) < floors.size() and int(runs[index + 1].layer) < floors.size():
			var step: Dictionary = _portals.get(_id(low_cell(runs[index].pts[-1]), int(runs[index].layer)), {}).get(_id(low_cell(runs[index + 1].pts[0]), int(runs[index + 1].layer)), {})
			if step.is_empty():
				stats["why"] = "no step in run %d of %d" % [index, runs.size()]
				return {}
			ways.append({"k": step.k, "down": false, "step": true, "edge": step.edge, "n": step.n, "column": (step.edge as Vector2) + (step.n as Vector2) * column_out(), "top": float(step.lift), "in": float(step["in"]), "bottom": float(floors[step.low].y) + ROOF + r})
			continue
		var down: bool = int(runs[index].layer) < floors.size()
		var k: int = int(runs[index].layer) if down else int(runs[index + 1].layer)
		var on: Vector2 = runs[index].pts[-1] if down else runs[index + 1].pts[0]
		var off: Vector2 = runs[index + 1].pts[0] if down else runs[index].pts[-1]
		var way: Dictionary = _portals.get(_id(low_cell(on), k), {}).get(_id(low_cell(off), floors.size()), {})
		if way.is_empty():
			stats["why"] = "no portal in run %d of %d" % [index, runs.size()]
			return {}
		ways.append({"k": k, "down": down, "edge": way.edge, "n": way.n, "column": (way.edge as Vector2) + (way.n as Vector2) * column_out(), "top": float(way.lift), "in": float(way["in"]), "bottom": 0.0})
	var line := PackedVector3Array()
	for index in range(runs.size()):
		var run: Dictionary = runs[index]
		var layer: int = run.layer
		var before: Dictionary = ways[index - 1] if index > 0 else {}
		var after: Dictionary = ways[index] if index < ways.size() else {}
		if layer < floors.size():
			var y: float = float(floors[layer].y) + ROOF + r
			if not before.is_empty() and before.get("step", false) and layer != int(before.k):
				line.append(Vector3(before.column.x, y, before.column.y))
			elif not before.is_empty():
				var inside: Vector2 = (before.edge as Vector2) - (before.n as Vector2) * float(before["in"])
				line.append(Vector3(before.column.x, before.top, before.column.y))
				if float(before.top) > y + 0.001:
					line.append(Vector3(inside.x, before.top, inside.y))
					line.append(Vector3(inside.x, y, inside.y))
				else: line.append(Vector3(before.edge.x, y, before.edge.y))
			for p: Vector2 in run.pts: line.append(Vector3(p.x, y, p.y))
			if not after.is_empty() and after.get("step", false) and layer != int(after.k):
				line.append(Vector3(after.column.x, y, after.column.y))
			elif not after.is_empty():
				var inside2: Vector2 = (after.edge as Vector2) - (after.n as Vector2) * float(after["in"])
				if float(after.top) > y + 0.001:
					line.append(Vector3(inside2.x, y, inside2.y))
					line.append(Vector3(inside2.x, after.top, inside2.y))
				else: line.append(Vector3(after.edge.x, y, after.edge.y))
				line.append(Vector3(after.column.x, after.top, after.column.y))
		else:
			var level := _water_y(run.pts)
			if level == INF:
				stats["why"] = "water run too shallow"
				return {}
			if not before.is_empty(): before.bottom = level
			if not after.is_empty(): after.bottom = level
			if not before.is_empty(): line.append(Vector3(before.column.x, level, before.column.y))
			for p: Vector2 in run.pts: line.append(Vector3(p.x, level, p.y))
			if not after.is_empty(): line.append(Vector3(after.column.x, level, after.column.y))
	return {"pts": _clean(line), "walls": ways}

## The y a water run lies at: under the lowest level along it.
func _water_y(pts: Array) -> float:
	var low := INF
	var bed := -INF
	for index in range(pts.size()):
		var steps := 1 if index == 0 else maxi(1, int(ceilf((pts[index - 1] as Vector2).distance_to(pts[index]) / 0.25)))
		for s in range(steps + 1):
			var p: Vector2 = pts[index] if index == 0 else (pts[index - 1] as Vector2).lerp(pts[index], float(s) / float(steps))
			var sea := _sea(p)
			if sea.is_empty(): return INF
			low = minf(low, float(sea.low))
			bed = maxf(bed, float(sea.bed))
	var y := low - SUBMERGE - r
	return y if y - r > bed + BED_CLEAR else INF

## The line without repeated points.
static func _clean(line: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p: Vector3 in line:
		if out.is_empty() or out[-1].distance_to(p) > 0.002: out.append(p)
	return out
