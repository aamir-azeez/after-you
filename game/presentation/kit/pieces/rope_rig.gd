extends RefCounted
## World kit: the rope bridge's lines drawn as smooth round ropes: per side one hand rope on the posts, one
## foot rope along the planks' ends, and a thin upright every so often between them. All of one side are
## one mesh (vertex colours, the models' palette look), so a bridge is one draw with its planks once it
## stands still (kit/pieces/taut_bridge.gd merges it).
##
## A rope is a tube along sampled points with rounded ends, its cross-section carried level along the
## points, so it bends without joins or cut ends. The points come from `place`, a Callable
## (along, up, side, droop) -> deck-space point: kit/pieces/deck.gd lays them taut; taut_bridge.gd
## gives the hung, half-pulled or raised ones, so every rope follows the planks as they unroll.
## rig = {across_x, low, high (m along the crossing), reach (m, the ropes' distance from the middle),
## rail, foot (m over the walk), strands: [m along], colors: {hand, foot, strand}}, and maybe ties: {side (-1 or 1): where that
## side's hand rope is made fast at the high end (deck space)}: it leaves the planks' line for it over the last TIE_RUN,
## its uprights' tops with it, and none hangs within TIE_CLEAR of that post.
const HAND := 0.024
const FOOT := 0.012
const UPRIGHT := 0.011
## A rope's cross-section: a corner up, so it has no flat top to flicker against a floor.
const SIDES := 6
const UPRIGHT_SIDES := 5
## Each stretch between two uprights (or an upright and a post) is cut into at least STEPS rings, and the
## whole rope into at least RINGS_LEAST of them.
const STEPS := 3
const RINGS_LEAST := 8
## How far (m) the hand rope sags between two uprights even pulled taut, a share of the gap, at the most SAG_MOST:
## it is a rope, not a rail. The uprights tie it where it does not sag.
const SAG_SHARE := 0.06
const SAG_MOST := 0.05
const TIE_RUN := 1.1
const TIE_CLEAR := 0.2
## A rounded end: two rings shrinking to a point.
const CAPS := [[0.5, 0.87], [0.87, 0.5]]

## The place Callable of a deck laid taut.
static func laid(across_x: bool) -> Callable:
	return func(along: float, up: float, side: float, _droop: float) -> Vector3:
		return Vector3(along, up, side) if across_x else Vector3(side, up, along)

## Draws `rig` into `mesh` (cleared first) with points from `place`; returns `mesh`.
static func build(rig: Dictionary, place: Callable, mesh: ArrayMesh) -> ArrayMesh:
	var data := {"verts": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray(), "index": PackedInt32Array()}
	var across_x: bool = rig.across_x
	var lateral := Vector3.BACK if across_x else Vector3.RIGHT
	var low: float = rig.low
	var high: float = rig.high
	# The stops along the rope: the posts and every upright, each stretch between cut into rings.
	var stops: Array[float] = [low]
	for along: float in rig.strands:
		if along > stops[-1] + 0.01 and along < high - 0.01: stops.append(along)
	stops.append(high)
	var steps := maxi(STEPS, ceili(float(RINGS_LEAST) / float(stops.size() - 1)))
	var sampled: Array[Array] = []
	for stop in range(stops.size() - 1):
		var gap: float = stops[stop + 1] - stops[stop]
		for step in range(steps):
			var share := float(step) / float(steps)
			sampled.append([stops[stop] + gap * share, minf(gap * SAG_SHARE, SAG_MOST) * 4.0 * share * (1.0 - share)])
	sampled.append([high, 0.0])
	for side: int in [-1, 1]:
		var reach := float(side) * float(rig.reach)
		var hand := PackedVector3Array()
		var foot := PackedVector3Array()
		var tie: Vector3 = rig.get("ties", {}).get(side, _end(rig, reach)) - _end(rig, reach)
		for point: Array in sampled:
			hand.append(place.call(point[0], float(rig.rail) - float(point[1]), reach, 1.0) + tie * _tied(point[0], high))
			foot.append(place.call(point[0], rig.foot, reach, 0.0))
		_tube(data, hand, lateral, HAND, SIDES, rig.colors.hand, true)
		_tube(data, foot, lateral, FOOT, UPRIGHT_SIDES, rig.colors.foot, true)
		for along: float in rig.strands:
			if tie != Vector3.ZERO and along > high - TIE_CLEAR: continue
			var line := PackedVector3Array([place.call(along, rig.foot, reach, 0.0), place.call(along, rig.rail, reach, 1.0) + tie * _tied(along, high)])
			_tube(data, line, lateral, UPRIGHT, UPRIGHT_SIDES, rig.colors.strand, false)
	mesh.clear_surfaces()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data.verts
	arrays[Mesh.ARRAY_NORMAL] = data.normals
	arrays[Mesh.ARRAY_COLOR] = data.colors
	arrays[Mesh.ARRAY_INDEX] = data.index
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## Where a hand rope ends at the high end on the planks' own line (deck space).
static func _end(rig: Dictionary, reach: float) -> Vector3:
	return laid(rig.across_x).call(rig.high, rig.rail, reach, 1.0)

## How far a tied hand rope has gone over to its tie at `along` (0 to 1), eased out of the planks' line.
static func _tied(along: float, high: float) -> float:
	return pow(clampf((along - high) / TIE_RUN + 1.0, 0.0, 1.0), 2.0)

## Appends a tube of `radius` along `points` (every point in one plane with `lateral` its normal) to `data`.
static func _tube(data: Dictionary, points: PackedVector3Array, lateral: Vector3, radius: float, sides: int, color: Color, rounded: bool) -> void:
	var verts: PackedVector3Array = data.verts
	var normals: PackedVector3Array = data.normals
	var colors: PackedColorArray = data.colors
	var index: PackedInt32Array = data.index
	var count := points.size()
	var first := verts.size()
	# Each ring: its centre, its two axes and its radius; the caps add rings at the ends.
	var rings: Array = []
	for at in range(count):
		var tangent := (points[mini(at + 1, count - 1)] - points[maxi(at - 1, 0)]).normalized()
		var up := lateral.cross(tangent)
		if up.y < 0.0 or (is_zero_approx(up.y) and up.dot(Vector3.BACK) < 0.0): up = -up
		rings.append([points[at], lateral, up, radius, tangent])
	if rounded:
		var head: Array = rings[0]
		var tail: Array = rings[count - 1]
		var before: Array = []
		var after: Array = []
		for cap: Array in CAPS:
			before.append([head[0] - head[4] * radius * float(cap[0]), lateral, head[2], radius * float(cap[1]), head[4]])
			after.append([tail[0] + tail[4] * radius * float(cap[0]), lateral, tail[2], radius * float(cap[1]), tail[4]])
		before.reverse()
		rings = before + rings + after
	for ring: Array in rings:
		for corner in range(sides):
			var angle := TAU * float(corner) / float(sides) + PI * 0.5
			var out: Vector3 = (ring[1] as Vector3) * cos(angle) + (ring[2] as Vector3) * sin(angle)
			verts.append((ring[0] as Vector3) + out * float(ring[3]))
			normals.append(out)
			colors.append(color)
	var total := rings.size()
	var tips: Array = []
	if rounded:
		var head_tip: Array = rings[0]
		var tail_tip: Array = rings[total - 1]
		tips = [[0, (head_tip[0] as Vector3) - (head_tip[4] as Vector3) * radius * 0.2, -(head_tip[4] as Vector3)], [total - 1, (tail_tip[0] as Vector3) + (tail_tip[4] as Vector3) * radius * 0.2, tail_tip[4]]]
	# Quads between neighbouring rings, wound so the outside faces the camera (Godot: clockwise).
	var flip := _flipped(rings, sides, lateral)
	for ring in range(total - 1):
		for corner in range(sides):
			var a := first + ring * sides + corner
			var b := first + ring * sides + (corner + 1) % sides
			var c := a + sides
			var d := b + sides
			if flip: index.append_array(PackedInt32Array([a, b, c, b, d, c]))
			else: index.append_array(PackedInt32Array([a, c, b, b, c, d]))
	# The ends: a fan to the tip, closing the last ring.
	for tip: Array in tips:
		var apex := verts.size()
		verts.append(tip[1])
		normals.append(tip[2])
		colors.append(color)
		var base := first + int(tip[0]) * sides
		# Written (a, b, apex) when that faces the way the tip points (Godot: outward normal is (c - a) x (b - a)), else the other way.
		var pointing := ((verts[apex] - verts[base]).cross(verts[base + 1] - verts[base])).dot(tip[2] as Vector3) > 0.0
		for corner in range(sides):
			var a := base + corner
			var b := base + (corner + 1) % sides
			if pointing: index.append_array(PackedInt32Array([a, b, apex]))
			else: index.append_array(PackedInt32Array([a, apex, b]))
	data.verts = verts
	data.normals = normals
	data.colors = colors
	data.index = index

## Whether the first quad's winding, as written, faces inward (so the caller writes the other way).
static func _flipped(rings: Array, sides: int, lateral: Vector3) -> bool:
	var ring: Array = rings[0]
	var next: Array = rings[1]
	var angle0 := PI * 0.5
	var angle1 := TAU / float(sides) + PI * 0.5
	var a: Vector3 = (ring[0] as Vector3) + ((ring[1] as Vector3) * cos(angle0) + (ring[2] as Vector3) * sin(angle0)) * float(ring[3])
	var b: Vector3 = (ring[0] as Vector3) + ((ring[1] as Vector3) * cos(angle1) + (ring[2] as Vector3) * sin(angle1)) * float(ring[3])
	var c: Vector3 = (next[0] as Vector3) + ((next[1] as Vector3) * cos(angle0) + (next[2] as Vector3) * sin(angle0)) * float(next[3])
	var outward: Vector3 = (a - (ring[0] as Vector3)) + (b - (ring[0] as Vector3))
	# Written (a, c, b), its outward normal by Godot's rule ((c - a) x (b - a) for (a, b, c)) is (b - a) x (c - a).
	var normal := (b - a).cross(c - a)
	return normal.dot(outward) < 0.0
