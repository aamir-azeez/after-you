extends RefCounted
## World kit: the track a level's carts roll on (kit/pieces/cart.gd), read from the level alone: a sunk strip of wet mud with two runs
## of old boards on sleepers, low ground on its near side, timber or earth holding up the floors beside it, and a dip wherever a move of
## a cart waits for water (kit/pieces/dip.gd). Mud is brown everywhere, so blue always means water.
##
## The ground is one mesh: a grid of heights with its colours on its corners. The boards and timbers are plain boxes, which fold.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const Models = preload("res://presentation/kit/models.gd")
const Yard = preload("res://content/space/set_40.gd")
const YARD := Yard.MODEL
## The top of the boards, and how far under it the mud lies.
const BED := -1.0
const MUD_UNDER := 0.22
## How deep a dip goes, how long its slopes are.
const DEEP := 0.72
const SLOPE := 1.15
## How far a cart reaches ahead of and behind its place (m), which its dips keep clear of, and how wide the water is round a floor
## standing in it.
const AHEAD := 1.3
const BEHIND := 1.85
const POOL := 1.0
## How far the track goes past its carts' first and last place, and the ground past that.
const PAST := 5.0
const GROUND_PAST := 16.0
## The far side of the mud, its near edge, the near ground's height and how far that goes.
const FAR := -0.95
const NEAR := 1.35
const LOW := -0.90
const NEAR_TO := 13.0
const STEP := 0.55
## The mud runs this far back, under every floor set back from the track.
const UNDER := -3.0
## Clumps of grass on the near ground: one in this many metres of track, and its blades.
const CLUMP := 1.15
const BLADES := 6
const RAIL_Z := 0.63
## The room past the middle of the near boards that what follows the cart takes up, turning about.
const BESIDE := 0.55
const BOARD := 2.2
## The short boards that go down a dip's slopes.
const SHORT := 0.55
const MUD := Color("5f4a35")
## How far a pip goes into the mud (m): it sticks there.
const STUCK := 0.20
const WET := Color("4b3a2a")
const SILT := Color("8a7356")
const GREENS := [Color("809f58"), Color("86a65b"), Color("7c9a54")]
const GRASS := Color("5f7f45")
const EARTH := Color("8e6d4c")
const EARTH_DARK := Color("745739")
const BOARDS := [Color("9b7653"), Color("ab8359"), Color("8a6848")]
const TIMBER := Color("6b4f3a")
## A raised floor ending short of this (m) has reeds at its foot, these shares of the way along it.
const WET_FROM := -1.5
const REEDS := [0.1, 0.4, 0.7]
## A floor this low is held up by boards, a higher one by earth.
const BOARDED_CM := 60

## {"from", "to" (m, the track's ends), "dips": [Rect2 (m)], "sinks": [[from, to] (m)], where the track itself goes down, "walk": the
## joints() of the near run of boards}, {} for a level with no cart.
static func plan(level: Dictionary) -> Dictionary:
	var bridges := {}
	for bridge: Dictionary in level.get("bridges", []): bridges[str(bridge.id)] = bridge
	var places: Array = []
	var found: Array = []
	var sinks: Array = []
	for stage: Dictionary in level.get("stages", []):
		for platform: Dictionary in stage.get("platforms", []):
			for stop: String in platform.get("cart_cm", {}): places.append(float(platform.cart_cm[stop][0]) / 100.0)
			for dip: Dictionary in dips(platform, stage.get("controls", []), level.get("islands", []), bridges):
				found.append(dip.rect)
				sinks.append(dip.sinks)
	if places.is_empty(): return {}
	var from: float = places.min() - PAST
	var to: float = places.max() + PAST
	return {"from": from, "to": to, "dips": found, "sinks": sinks, "walk": joints(from, to, sinks, RAIL_Z)}

## The dips of cart `platform`: between the two places of each of its pulls' moves that waits for a switch's value, from where the cart
## stands at one to where it stands at the other. A low floor over the track that the deck comes to there stands in the same water.
## The track goes on level past that floor, so the cart stands as high there as anywhere.
## [{"rect" (m), "sinks" [from, to] (m), "control", "value", "x" (its middle)}].
static func dips(platform: Dictionary, controls: Array, islands: Array, bridges: Dictionary) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if not platform.has("cart_cm"): return found
	var deck := _rect(bridges[str(platform.stops[0])].rect_cm)
	var half := deck.size.y * 0.5
	for control: Dictionary in controls:
		if str(control.get("deck", "")) != str(platform.id): continue
		for value: String in control.get("moves", {}):
			for move: Dictionary in control.moves[value]:
				for need: Dictionary in [move.get("when", {})] + Array(move.get("when", {}).get("all", [])):
					if not need.has("control_id") or found.any(func(dip: Dictionary) -> bool: return dip.control == str(need.control_id)): continue
					var ends: Array = [value, move.to].map(func(each: String) -> float: return float(platform.cart_cm["%s-%s" % [platform.id, each]][0]) / 100.0)
					var rect := Rect2(ends.min() + AHEAD, FAR, ends.max() - ends.min() - AHEAD - BEHIND, NEAR + 0.5 - FAR)
					var sinks := [rect.position.x, rect.end.x]
					for floor: Dictionary in islands:
						var over := _rect(floor.rect_cm)
						if over.position.y < half or not platform.stops.any(func(stop: Variant) -> bool: return bridges[str(stop)].rect_cm[3] == floor.rect_cm[1] and bridges[str(stop)].height_cm == floor.height_cm and _rect(bridges[str(stop)].rect_cm).grow(0.01).intersects(over)): continue
						rect = rect.merge(Rect2(over.position.x - POOL, FAR, over.size.x + 2.0 * POOL, over.end.y + POOL - FAR))
					found.append({"rect": rect, "sinks": sinks, "control": str(need.control_id), "value": need.value, "x": (ends[0] + ends[1]) * 0.5})
	return found

## How far under BED (0 or less) the boards are at `x`, for the `sinks` of a plan.
static func sunk(x: float, sinks: Array) -> float:
	var deep := 0.0
	for dip: Array in sinks:
		if x > dip[0] and x < dip[1]: deep = maxf(deep, smoothstep(dip[0], dip[0] + SLOPE, x) * (1.0 - smoothstep(dip[1] - SLOPE, dip[1], x)))
	return -DEEP * deep

## Where the boards of the run at `side` meet, as (x, height of their tops) (m), from one end of the track to the other.
static func joints(from: float, to: float, sinks: Array, side: float) -> PackedVector2Array:
	var found := PackedVector2Array()
	var x := from + (0.8 if side > 0.0 else 0.0)
	while x < to:
		found.append(Vector2(x, BED + sunk(x, sinks)))
		x += BOARD if _flat(x, sinks) else SHORT
	found.append(Vector2(x, BED + sunk(x, sinks)))
	return found

## Whether a long board lies level from `x` on.
static func _flat(x: float, sinks: Array) -> bool:
	return range(5).all(func(step: int) -> bool: return sunk(x + BOARD * step / 4.0, sinks) == 0.0)

## How high the top of the boards `walk` (joints()) is at `x`, BED past their ends.
static func top(x: float, walk: PackedVector2Array) -> float:
	var after := walk.bsearch(Vector2(x, -INF))
	if after <= 0 or after >= walk.size(): return BED
	return remap(x, walk[after - 1].x, walk[after].x, walk[after - 1].y, walk[after].y)

## The x's between `from` and `to` where something lying along the track bends to go down a dip and up again, in order.
static func bends(from: float, to: float, sinks: Array) -> Array[float]:
	var found: Array[float] = []
	for dip: Array in sinks:
		for step: int in 5:
			for x: float in [dip[0] + SLOPE * step / 4.0, dip[1] - SLOPE * step / 4.0]:
				if x > from and x < to: found.append(x)
	found.sort()
	return found

## The mud under `at` (terrain m): {"y", "sinks" (m): how far a pip goes in, "color"}, {} where there is none.
static func mud(at: Vector3, track: Dictionary) -> Dictionary:
	if at.x < track.from or at.x > track.to or at.z < UNDER or at.z > NEAR: return {}
	return {"y": BED - MUD_UNDER + sunk(at.x, track.sinks), "sinks": STUCK, "color": MUD.lightened(0.12)}

## Level `level`'s track under `parent`, `track` its plan(). It is long, so `pace` (island_world._build_step) is awaited
## between its parts.
static func build(level: Dictionary, track: Dictionary, parent: Node3D, pace: Callable) -> void:
	_ground(track, parent)
	await pace.call()
	for side: float in [-RAIL_Z, RAIL_Z]:
		_boards(track, side, parent)
		await pace.call()
	for floor: Dictionary in level.islands:
		_foot(floor, track, parent)
		await pace.call()
	# The rope's way back lies along the foot of the banks, down each dip, up over each pair of pulls (kit/pieces/selector.gd).
	var Cart: GDScript = LazyScripts.fetch("res://presentation/kit/pieces/cart.gd")
	var knots := bends(track.from, track.to, track.sinks)
	for step: int in ceili((track.to - track.from) / 4.0) + 1: knots.append(minf(track.from + 4.0 * step, track.to))
	knots.sort()
	var ends := knots.map(func(x: float) -> Vector3: return Vector3(x, BED + 0.10 + sunk(x, track.sinks), -0.66))
	for index: int in ends.size() - 1:
		if ends[index + 1].x - ends[index].x > 0.01: Cart.lay(Cart.rope(parent), ends[index], ends[index + 1])
	for x: float in [track.from, track.to]:
		var stop := Models.still(YARD, "haul_end", Yard.COLORS, parent, false)
		stop.position = Vector3(x, BED - 0.42, 0)
		stop.scale = Vector3(0.62, 1, 0.62)

static func _rough(x: float, z: float) -> float:
	return sin(x * 1.31 + z * 0.7) * 0.5 + sin(x * 0.53 - z * 1.9 + 1.3) * 0.5

static func _height(x: float, z: float, track: Dictionary) -> float:
	var edge := NEAR + 0.14 * _rough(x, 0.0)
	var mud := BED - MUD_UNDER + sunk(x, track.sinks) + 0.02 * _rough(x * 3.0, z * 3.0)
	var ground := LOW + 0.07 * _rough(x * 0.6, z * 0.8) * smoothstep(edge, edge + 2.0, z)
	var height := lerpf(mud, ground, smoothstep(edge - 0.12, edge + 0.22, z))
	for dip: Rect2 in track.dips:
		# Across the near ground its shore wanders; across the mud a low bank keeps the water in.
		var shore := 0.0 if z < edge else 0.14 + 0.16 * _rough(z * 1.7, dip.position.x)
		var inside := minf(minf(x - dip.position.x, dip.end.x - x) - shore, dip.end.y + 0.1 * _rough(x, 3.0) - z)
		# Under the boards it is only as deep as they go down.
		if z < edge: inside = minf(inside, maxf(z - edge + 0.3, track.sinks.map(func(sink: Array) -> float: return minf(x - sink[0], sink[1] - x)).max()))
		if inside > -0.3: height = minf(height, lerpf(height, BED - MUD_UNDER - DEEP, smoothstep(-0.25, 0.55, inside)))
		if z < edge and z >= FAR: height = lerpf(height, BED - 0.015, 1.0 - smoothstep(0.05, 0.42, minf(absf(x - dip.position.x + 0.12), absf(x - dip.end.x - 0.12))))
	return height

static func _tint(x: float, z: float, height: float, track: Dictionary) -> Color:
	var edge := NEAR + 0.14 * _rough(x, 0.0)
	if height < BED - MUD_UNDER - 0.12: return SILT
	if z < edge + 0.1: return MUD.lerp(WET, clampf(0.5 + 0.8 * _rough(x * 2.3, z * 4.0), 0.0, 1.0))
	return GREENS[int(absf(floorf(_rough(x * 0.37, z * 0.31) * 3.0))) % 3]

static func _ground(track: Dictionary, parent: Node3D) -> void:
	var rows: Array[float] = [UNDER, -2.0, FAR, -0.5, 0.0, 0.5, 0.95, 1.2, 1.42, 1.62, 1.95, 2.4, 3.1, 3.9, 4.8, 5.6, 6.6, 8.2, 10.4, NEAR_TO]
	var from: float = track.from - GROUND_PAST
	# A column every STEP, and close ones over the two ends of each dip and of its track, where the ground breaks off.
	var columns: Array[float] = []
	for column: int in ceili((track.to + GROUND_PAST - from) / STEP) + 1: columns.append(from + column * STEP)
	var edges := {}
	for dip: Array in track.dips.map(func(rect: Rect2) -> Array: return [rect.position.x, rect.end.x]) + track.sinks: edges.merge({dip[0]: 1.0, dip[1]: -1.0})
	for edge: float in edges:
		var into: float = edges[edge]
		columns = columns.filter(func(x: float) -> bool: return (x - edge) * into < -0.34 or (x - edge) * into > 0.66)
		for step: int in 9: columns.append(edge + into * (-0.30 + 0.115 * step))
	columns.sort()
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x: float in columns:
		for z: float in rows:
			var y := _height(x, z, track)
			made.set_color(_tint(x, z, y, track))
			# The near ground is one flat light, its greens the only change in it; the mud shows its lumps.
			if z > NEAR + 0.5: made.set_normal(Vector3.UP)
			else: made.set_normal(Vector3(_height(x - 0.2, z, track) - _height(x + 0.2, z, track), 0.4, _height(x, z - 0.2, track) - _height(x, z + 0.2, track)).normalized())
			made.add_vertex(Vector3(x, y, z))
	var wide := rows.size()
	for column: int in columns.size() - 1:
		for row: int in wide - 1:
			var at := column * wide + row
			for corner: int in [at, at + wide, at + 1, at + 1, at + wide, at + wide + 1]: made.add_index(corner)
	_grass(made, columns.size() * wide, track)
	var node := Primitives.mesh_node(made.commit(), Primitives.palette_material(Primitives.shared_material(Color.WHITE)), Vector3.ZERO, parent)
	node.name = "TrackGround"
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Clumps of grass on the near ground, in the ground's own mesh from corner `next` on: thin blades, both sides drawn.
static func _grass(made: SurfaceTool, next: int, track: Dictionary) -> void:
	var x: float = track.from - GROUND_PAST * 0.5
	var index := 0
	while x < track.to + GROUND_PAST * 0.5:
		x += CLUMP * (1.0 + 0.5 * _rough(index * 2.7, 1.0))
		index += 1
		var z := 2.3 + 2.6 * absf(_rough(index * 1.9, 4.0)) + (1.9 if index % 3 == 0 else 0.0)
		if track.dips.any(func(dip: Rect2) -> bool: return dip.grow(0.5).has_point(Vector2(x, z))): continue
		for blade: int in BLADES:
			var way := Vector2.from_angle(TAU * blade / BLADES + index)
			var foot := Vector3(x + way.x * 0.07, _height(x, z, track) - 0.02, z + way.y * 0.07)
			var side := Vector3(-way.y, 0, way.x) * 0.032
			var tip := foot + Vector3(way.x * 0.11, 0.24 + 0.05 * (blade % 3), way.y * 0.11)
			made.set_normal(Vector3.UP)
			for corner: Array in [[foot - side, GRASS], [foot + side, GRASS], [tip, GRASS.lightened(0.14)]]:
				made.set_color(corner[1])
				made.add_vertex(corner[0])
			for corner: int in [0, 1, 2, 0, 2, 1]: made.add_index(next + corner)
			next += 3

## One of the two runs of boards laid end to end at z `side`, no two quite in line, a sleeper under each joint; short ones down
## a dip's slopes.
static func _boards(track: Dictionary, side: float, parent: Node3D) -> void:
	var ends := joints(track.from, track.to, track.sinks, side)
	var index := 0 if side > 0.0 else 1
	for joint: int in ends.size() - 1:
		var x := ends[joint].x
		var level_here := _flat(x, track.sinks)
		var long := BOARD if level_here else SHORT
		var a := ends[joint].y
		var b := ends[joint + 1].y
		var lean := atan2(b - a, long)
		var board := Parts.box(Vector3(snappedf(long / cos(lean), 0.01) - (0.05 if level_here else (0.01 if absf(b - a) < 0.001 else -0.02)), 0.09, 0.30), BOARDS[index % 3], Vector3(x + long * 0.5, (a + b) * 0.5 - 0.05, side + 0.012 * (index % 2)), parent)
		board.rotation = Vector3(0, 0.011 * _rough(x * 2.0, side) if level_here else 0.0, lean)
		if level_here: Parts.box(Vector3(0.22, 0.14, 0.42), TIMBER, Vector3(x, a - 0.15, side), parent)
		index += 1

## The ground (m) a low floor `rect`'s earth stands on. A floor across the near boards from the banks keeps its earth back
## under its top, clear of what follows the cart along them.
static func footing(rect: Rect2) -> Rect2:
	var under := Rect2(rect.position.x + 0.01, rect.position.y + 0.04, rect.size.x - 0.02, rect.size.y - 0.14)
	if rect.position.y > 0.0: under = Rect2(under.position.x, RAIL_Z + BESIDE, under.size.x, under.end.y - (RAIL_Z + BESIDE))
	return under

## What holds floor `floor` up, from under its top to below the mud: boards between stakes for a low one, earth with a darker
## foot for a high one.
static func _foot(floor: Dictionary, track: Dictionary, parent: Node3D) -> void:
	var rect := _rect(floor.rect_cm)
	var top := float(floor.height_cm) / 100.0
	var deep := BED - MUD_UNDER - DEEP - 0.1
	var middle := rect.get_center()
	if int(floor.height_cm) > BOARDED_CM:
		var body := Rect2(rect.position, rect.size).grow_individual(0, 0, 0, -0.03)
		Parts.box(Vector3(body.size.x, top - 0.3 - deep, body.size.y), EARTH, Vector3(body.get_center().x, (top - 0.3 + deep) * 0.5, body.get_center().y), parent)
		# Steps of earth showing in the face, so a wall of it is never one flat colour.
		var x := rect.position.x
		var index := 0
		while x < rect.end.x - 0.05:
			var long := minf(0.9 + 0.5 * absf(_rough(x * 1.7, top)), rect.end.x - x)
			var tall := 1.15 + 0.5 * _rough(x * 0.9, 2.0)
			Parts.box(Vector3(long, tall - deep, 0.03), EARTH_DARK.lightened(0.05 * (index % 2)), Vector3(x + long * 0.5, (tall + deep) * 0.5 - 0.6, rect.end.y - 0.015), parent)
			x += long
			index += 1
		if rect.end.y < WET_FROM: _reeds(rect, parent)
		return
	var under := footing(rect)
	Parts.box(Vector3(under.size.x, top - 0.12 - deep, under.size.y), SILT, Vector3(under.get_center().x, (top - 0.12 + deep) * 0.5, under.get_center().y), parent)
	var face := rect.end.y
	for board: int in 5: Parts.box(Vector3(rect.size.x, 0.27, 0.05), BOARDS[board % 3].darkened(0.08 * board), Vector3(middle.x, top - 0.26 - 0.29 * board, face - 0.045), parent)
	var stakes := maxi(2, roundi(rect.size.x / 1.5))
	for stake: int in stakes + 1: Parts.box(Vector3(0.13, 1.5, 0.08), TIMBER, Vector3(lerpf(rect.position.x + 0.07, rect.end.x - 0.07, float(stake) / stakes), top - 0.86, face + 0.0), parent)

## Reeds in the wet between the track and a raised floor set back from it.
static func _reeds(rect: Rect2, parent: Node3D) -> void:
	var Props: GDScript = LazyScripts.fetch("res://presentation/kit/props.gd")
	for index: int in REEDS.size():
		var bed := Models.still(Props.LANDMARKS + "reed_bed.glb", "reed_bed", Props.LANDMARK_COLORS, parent)
		bed.position = Vector3(rect.position.x + rect.size.x * REEDS[index], BED, (rect.end.y + FAR) * 0.5)
		bed.rotation.y = index * 1.3
		bed.scale = Vector3.ONE * 0.9

static func _rect(cm: Array) -> Rect2:
	return Rect2(float(cm[0]) / 100.0, float(cm[1]) / 100.0, float(int(cm[2]) - int(cm[0])) / 100.0, float(int(cm[3]) - int(cm[1])) / 100.0)
