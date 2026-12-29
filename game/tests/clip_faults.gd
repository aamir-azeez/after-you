extends RefCounted
## Clipping: meshes that pass through each other in a built world, found from
## the world's own meshes (no per-level data), so every chapter gets it.
##
## A solid is one opaque mesh with a real thickness, as an oriented box in the
## terrain's space: its own box for a box, shrunk inside for round shapes (a
## cylinder's box is a square of its circle, a sphere's a smaller cube) so a
## corner that is empty air never counts. A model (any other mesh) is read by
## its own vertices instead, against the other solid's box; two models are never
## compared. Rings (torus), flat quads
## and anything thinner than FLAT (decals, shadows, floor lines) are skipped,
## and so is whatever is see-through (water, glass, fog).
##
## Two solids clip when their boxes overlap by more than MIN_DEPTH along the
## way out that is shortest, by more than MIN_VOLUME of overlap and by at least
## MIN_SHARE of the smaller one. Two things never count: a prop planted in the
## ground (its feet sink up to PLANT below the top of what it stands in) and a
## piece that only joins its own parent's other parts at a seam
## (JOINT_VOLUME and below). Pieces that move are checked wherever they are
## when sampled (a sweep samples a whole turn's play, see test_clipping.gd), so
## the swept volume is the union of what the samples find.
##
## A pip is an ellipsoid round its body (PIP_HALF, PIP_LIFT over its feet);
## pip_faults() lists every solid more than PIP_SHARE of it lies inside.
## Overlap along the shortest way out beyond this (m) is a clip.
const MIN_DEPTH := 0.035
## Overlap volume beyond this (m3) is a clip; a seam between parts is smaller.
const MIN_VOLUME := 0.0007
## Share of the smaller solid's volume the overlap must reach.
const MIN_SHARE := 0.12
## A model clips with at least this many of its sampled vertices inside the other solid.
const MIN_VERTICES := 6
const VERTEX_SAMPLES := 400
## Parts of one container overlapping by up to this (m3) are a joint, not a clip.
const JOINT_VOLUME := 0.0016
## A solid thinner than this (m) in any direction is a decal.
const FLAT := 0.02
## A prop sunk up to this (m) into what it stands in is planted, not clipping.
const PLANT := 0.25
## Cells of the broad phase (m); a solid across more than BIG_CELLS cells is tested against all.
const CELL := 1.0
const BIG_CELLS := 300
## Sample points a side inside the smaller solid for the overlap volume.
const SAMPLES := 6
## How a round shape's box shrinks (the share of its half sizes kept).
const ROUND_CYLINDER := 0.8
const ROUND_SPHERE := 0.62
## A pip's body: half sizes of its ellipsoid and how high its middle is over its feet.
const PIP_HALF := Vector3(0.26, 0.30, 0.24)
const PIP_LIFT := 0.40
## The share of a pip's ellipsoid inside one solid beyond which the pip clips it.
const PIP_SHARE := 0.18
## Nodes (names) never read: flat shadows, the baked rope and pipe meshes (their box is not their shape), folded batches, a bell's clapper (it hangs inside the hollow bell).
const SKIP_NAMES := ["ContactShadow", "Shadow", "Baked", "Links", "StaticBatch", "BellClapper"]

## Every solid of `world` in the terrain's space: {node, id, name, group, c (centre),
## u (unit axes), h (half sizes along them), lo, hi (world box), vol, moving}.
## `skip`: nodes (and what lies under them) that never count: pips, carried items.
static func solids(world: Node3D, skip: Array) -> Array:
	var found: Array = []
	var to_local: Transform3D = world.terrain.global_transform.affine_inverse()
	for node: Node in world.find_children("*", "MeshInstance3D", true, false):
		var solid := solid_of(node as MeshInstance3D, to_local, world, skip)
		if not solid.is_empty(): found.append(solid)
	return found

## One mesh as a solid, {} when it is not one.
static func solid_of(node: MeshInstance3D, to_local: Transform3D, world: Node3D, skip: Array) -> Dictionary:
	if node.mesh == null or not node.is_visible_in_tree() or _under_any(node, skip): return {}
	var mesh := node.mesh
	if mesh is TorusMesh or mesh is QuadMesh or mesh is PlaneMesh or mesh is PointMesh or mesh is TextMesh: return {}
	if not _opaque(node): return {}
	for word: String in SKIP_NAMES:
		if str(node.name).contains(word) or str(node.get_parent().name).contains(word): return {}
	var aabb := mesh.get_aabb()
	var keep := Vector3.ONE
	var soft := true
	if mesh is BoxMesh: soft = false
	elif mesh is CylinderMesh:
		keep = Vector3(ROUND_CYLINDER, 1.0, ROUND_CYLINDER)
		soft = false
	elif mesh is SphereMesh or mesh is CapsuleMesh:
		keep = Vector3.ONE * ROUND_SPHERE
		soft = false
	var placed: Transform3D = to_local * node.global_transform
	var axes: Array = []
	var half := Vector3.ZERO
	for index in range(3):
		var column: Vector3 = placed.basis[index]
		var length := column.length()
		if length < 0.0001: return {}
		axes.append(column / length)
		half[index] = aabb.size[index] * 0.5 * keep[index] * length
	if minf(half.x, minf(half.y, half.z)) * 2.0 < FLAT: return {}
	var centre: Vector3 = placed * aabb.get_center()
	var reach := Vector3.ZERO
	for index in range(3):
		reach[index] = absf(axes[0][index]) * half.x + absf(axes[1][index]) * half.y + absf(axes[2][index]) * half.z
	var group: Node = node
	while group.get_parent() != null and group.get_parent() != world.terrain and group.get_parent() != world: group = group.get_parent()
	return {"node": node, "id": node.get_instance_id(), "name": label(node, centre), "group": group.get_instance_id(), "group_name": str(group.name),
		"parent": node.get_parent().get_instance_id(), "soft": soft, "xf": placed, "round": mesh is CylinderMesh, "c": centre, "u": axes, "h": half, "lo": centre - reach, "hi": centre + reach, "vol": 8.0 * half.x * half.y * half.z}

## Recomputes where a solid's node is now (a mover), keeping its shape.
static func refresh(solid: Dictionary, to_local: Transform3D) -> void:
	var node := solid.node as MeshInstance3D
	var aabb := node.mesh.get_aabb()
	var placed: Transform3D = to_local * node.global_transform
	var axes: Array = []
	var half: Vector3 = solid.h
	for index in range(3):
		var column: Vector3 = placed.basis[index]
		axes.append(column / maxf(column.length(), 0.0001))
	var centre: Vector3 = placed * aabb.get_center()
	var reach := Vector3.ZERO
	for index in range(3):
		reach[index] = absf(axes[0][index]) * half.x + absf(axes[1][index]) * half.y + absf(axes[2][index]) * half.z
	solid.c = centre
	solid.xf = placed
	solid.u = axes
	solid.lo = centre - reach
	solid.hi = centre + reach

## Whether a node's place or turn differs from where the solid was recorded.
static func moved(solid: Dictionary, to_local: Transform3D) -> bool:
	var node := solid.node as MeshInstance3D
	var placed: Transform3D = to_local * node.global_transform
	var centre: Vector3 = placed * node.mesh.get_aabb().get_center()
	if (centre - (solid.c as Vector3)).length_squared() > 0.000001: return true
	return absf((placed.basis[0].normalized() as Vector3).dot(solid.u[0])) < 0.99999 or absf((placed.basis[1].normalized() as Vector3).dot(solid.u[1])) < 0.99999

## The clips among `solids`, where one of the pair is in `movers` (indices) or, with none named, any pair:
## [{a, b, depth, volume, share, key}] (a and b are solid dictionaries).
static func faults(list: Array, movers: Array = []) -> Array:
	var grid: Dictionary = {}
	var big: Array = []
	for index in range(list.size()):
		var cells := _cells(list[index])
		if cells.size() > BIG_CELLS: big.append(index)
		else:
			for cell: Vector3i in cells:
				if not grid.has(cell): grid[cell] = []
				grid[cell].append(index)
	var found: Array = []
	var seen: Dictionary = {}
	var firsts: Array = movers if not movers.is_empty() else range(list.size())
	for index: int in firsts:
		var mine: Dictionary = list[index]
		var near: Array = big.duplicate()
		var cells := _cells(mine)
		if cells.size() > BIG_CELLS: near = range(list.size())
		else:
			for cell: Vector3i in cells: near.append_array(grid.get(cell, []))
		for other_index: int in near:
			if other_index == index: continue
			var pair_key := mini(index, other_index) * 1000003 + maxi(index, other_index)
			if seen.has(pair_key): continue
			seen[pair_key] = true
			var other: Dictionary = list[other_index]
			if not _boxes_meet(mine, other): continue
			var hit := pair_fault(mine, other)
			if not hit.is_empty(): found.append(hit)
	return found

static func _boxes_meet(a: Dictionary, b: Dictionary) -> bool:
	var lo_a: Vector3 = a.lo
	var hi_a: Vector3 = a.hi
	var lo_b: Vector3 = b.lo
	var hi_b: Vector3 = b.hi
	return lo_a.x < hi_b.x and hi_a.x > lo_b.x and lo_a.y < hi_b.y and hi_a.y > lo_b.y and lo_a.z < hi_b.z and hi_a.z > lo_b.z

static func _cells(solid: Dictionary) -> Array:
	var lo: Vector3 = solid.lo
	var hi: Vector3 = solid.hi
	var cells: Array = []
	var x0 := int(floor(lo.x / CELL))
	var x1 := int(floor(hi.x / CELL))
	var y0 := int(floor(lo.y / CELL))
	var y1 := int(floor(hi.y / CELL))
	var z0 := int(floor(lo.z / CELL))
	var z1 := int(floor(hi.z / CELL))
	if (x1 - x0 + 1) * (y1 - y0 + 1) * (z1 - z0 + 1) > BIG_CELLS: return range(BIG_CELLS + 1)
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			for z in range(z0, z1 + 1): cells.append(Vector3i(x, y, z))
	return cells

## One pair: {} unless it clips. Two boxes, cylinders and spheres are tested as
## their boxes; a model (anything else) as its own vertices inside the other
## solid's box, so a model's empty corners never count; two models never are
## (a kit model's parts are drawn to fit, tools/blender props check).
static func pair_fault(a: Dictionary, b: Dictionary) -> Dictionary:
	if a.soft and b.soft: return {}
	# A floor's own rock blocks (and a rock tier's next to it) are solid through and through.
	if str(a.group_name).begins_with("Rock_") and str(b.group_name).begins_with("Rock_"): return {}
	if _coaxial(a, b) or planted(a, b) or planted(b, a): return {}
	var meet := _meet(a, b)
	if meet.is_empty(): return {}
	var depth: float = meet.depth
	var share := 0.0
	var volume := 0.0
	if a.soft or b.soft:
		var soft: Dictionary = a if a.soft else b
		var hard: Dictionary = b if a.soft else a
		var seen := _vertices_in(soft, hard)
		if int(seen.count) < MIN_VERTICES: return {}
		depth = float(seen.depth)
		share = float(seen.count) / float(seen.total)
		volume = share * float(soft.vol)
	else:
		var small: Dictionary = a if float(a.vol) <= float(b.vol) else b
		var large: Dictionary = b if small == a else a
		var inside := 0
		var offsets: Array = []
		for step in range(SAMPLES): offsets.append((float(step) + 0.5) / float(SAMPLES) * 2.0 - 1.0)
		for i: float in offsets:
			for j: float in offsets:
				for k: float in offsets:
					var point: Vector3 = small.c + small.u[0] * (float(small.h.x) * i) + small.u[1] * (float(small.h.y) * j) + small.u[2] * (float(small.h.z) * k)
					if contains(large, point): inside += 1
		share = float(inside) / float(SAMPLES * SAMPLES * SAMPLES)
		volume = share * float(small.vol)
		if volume <= JOINT_VOLUME and a.parent == b.parent: return {}
	if depth < MIN_DEPTH or volume < MIN_VOLUME or share < MIN_SHARE: return {}
	return {"a": a, "b": b, "depth": depth, "volume": volume, "share": share}

## How many of a model's vertices (an even sample of VERTEX_SAMPLES) lie in `hard`'s box,
## and the deepest of them: {count, total, depth}.
static func _vertices_in(soft: Dictionary, hard: Dictionary) -> Dictionary:
	var points := _vertex_sample((soft.node as MeshInstance3D).mesh)
	var count := 0
	var deepest := 0.0
	var xf: Transform3D = soft.xf
	for local: Vector3 in points:
		var point: Vector3 = xf * local
		var d: Vector3 = point - (hard.c as Vector3)
		var in_x: float = float(hard.h.x) - absf(d.dot(hard.u[0]))
		var in_y: float = float(hard.h.y) - absf(d.dot(hard.u[1]))
		var in_z: float = float(hard.h.z) - absf(d.dot(hard.u[2]))
		if in_x >= 0.0 and in_y >= 0.0 and in_z >= 0.0:
			count += 1
			deepest = maxf(deepest, minf(in_x, minf(in_y, in_z)))
	return {"count": count, "total": maxi(points.size(), 1), "depth": deepest}

static var _samples: Dictionary = {}

static func _vertex_sample(mesh: Mesh) -> PackedVector3Array:
	var id := mesh.get_instance_id()
	if _samples.has(id): return _samples[id]
	var all := PackedVector3Array()
	for surface in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(surface)
		if arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array: all.append_array(arrays[Mesh.ARRAY_VERTEX])
	var stride := maxi(1, all.size() / VERTEX_SAMPLES)
	var picked := PackedVector3Array()
	for index in range(0, all.size(), stride): picked.append(all[index])
	_samples[id] = picked
	return picked

## Two cylinders on one axis (a band round a drum): drawn to wrap, not to clip.
static func _coaxial(a: Dictionary, b: Dictionary) -> bool:
	if not (a.round and b.round): return false
	var ua: Vector3 = a.u[1]
	var ub: Vector3 = b.u[1]
	if absf(ua.dot(ub)) < 0.999: return false
	var apart: Vector3 = (b.c as Vector3) - (a.c as Vector3)
	apart -= ua * apart.dot(ua)
	return apart.length() < 0.02

## Whether `point` lies inside solid `s`.
static func contains(s: Dictionary, point: Vector3) -> bool:
	var d: Vector3 = point - (s.c as Vector3)
	return absf(d.dot(s.u[0])) <= float(s.h.x) and absf(d.dot(s.u[1])) <= float(s.h.y) and absf(d.dot(s.u[2])) <= float(s.h.z)

## Whether `point` lies in what solid `s` is made of: a model's own skin says so, so nobody in a hollow one (a bucket, a
## bail's arch) is inside it. Up from `point` the first face met is seen from behind when `point` is within.
static func within(s: Dictionary, point: Vector3) -> bool:
	if not contains(s, point): return false
	if not bool(s.soft): return true
	var mesh: Mesh = (s.node as MeshInstance3D).mesh
	if not _skins.has(mesh): _skins[mesh] = [mesh.generate_triangle_mesh(), mesh.get_faces()]
	var skin: TriangleMesh = _skins[mesh][0]
	if skin == null: return true
	var back := (s.xf as Transform3D).affine_inverse()
	var up := (back.basis * Vector3.UP).normalized()
	var hit := skin.intersect_ray(back * point, up)
	if hit.is_empty(): return false
	# The hit's own normal always looks back at the ray, so the face's corners say which way it looks.
	var faces: PackedVector3Array = _skins[mesh][1]
	var first := int(hit.face_index) * 3
	return Plane(faces[first], faces[first + 1], faces[first + 2]).normal.dot(up) > 0.0
static var _skins: Dictionary = {}

## Whether `p` stands in `ground` from above: its bottom sinks no more than PLANT
## into it, and it rises over it.
static func planted(p: Dictionary, ground: Dictionary) -> bool:
	var top: float = ground.hi.y
	var foot: float = p.lo.y
	return foot >= top - PLANT and foot <= top + 0.01 and float(p.hi.y) > top + 0.02 and _flat_enough(ground)

## A thing worth standing in: its top is a horizontal face (a slab, a block), not a tilted bar.
static func _flat_enough(ground: Dictionary) -> bool:
	return absf((ground.u[1] as Vector3).y) > 0.98

## Separating-axis test of two oriented boxes: {} when they miss, else the depth
## along the shortest way out.
static func _meet(a: Dictionary, b: Dictionary) -> Dictionary:
	var d: Vector3 = (b.c as Vector3) - (a.c as Vector3)
	var best := INF
	var axes: Array = []
	for index in range(3): axes.append(a.u[index])
	for index in range(3): axes.append(b.u[index])
	for i in range(3):
		for j in range(3):
			var cross: Vector3 = (a.u[i] as Vector3).cross(b.u[j])
			if cross.length_squared() > 0.0001: axes.append(cross.normalized())
	for axis: Vector3 in axes:
		var ra: float = absf((a.u[0] as Vector3).dot(axis)) * float(a.h.x) + absf((a.u[1] as Vector3).dot(axis)) * float(a.h.y) + absf((a.u[2] as Vector3).dot(axis)) * float(a.h.z)
		var rb: float = absf((b.u[0] as Vector3).dot(axis)) * float(b.h.x) + absf((b.u[1] as Vector3).dot(axis)) * float(b.h.y) + absf((b.u[2] as Vector3).dot(axis)) * float(b.h.z)
		var overlap := ra + rb - absf(d.dot(axis))
		if overlap <= 0.0: return {}
		best = minf(best, overlap)
	return {"depth": best}

## The solids a pip standing at `at` (terrain space, its feet) sinks into by more than PIP_SHARE of its body:
## [{solid, share}].
static func pip_faults(at: Vector3, list: Array) -> Array:
	var centre := at + Vector3(0, PIP_LIFT, 0)
	var lo := centre - PIP_HALF
	var hi := centre + PIP_HALF
	var points: Array = []
	for i in range(-2, 3):
		for j in range(-3, 4):
			for k in range(-2, 3):
				var offset := Vector3(float(i) / 2.0, float(j) / 3.0, float(k) / 2.0)
				if offset.length_squared() <= 1.0: points.append(centre + offset * PIP_HALF)
	var found: Array = []
	for solid: Dictionary in list:
		var s_lo: Vector3 = solid.lo
		var s_hi: Vector3 = solid.hi
		if s_lo.x > hi.x or s_hi.x < lo.x or s_lo.y > hi.y or s_hi.y < lo.y or s_lo.z > hi.z or s_hi.z < lo.z: continue
		var inside := 0
		for point: Vector3 in points:
			if within(solid, point): inside += 1
		var share := float(inside) / float(points.size())
		if share >= PIP_SHARE: found.append({"solid": solid, "share": share})
	return found

## The throw marks (kit/throw_mark.gd icons) with a solid standing over them, as
## the world is now: [{"mark": the icon's name, "solid": what covers it, "points": of 7}].
## A mark under a bucket, a rug or a prop cannot be seen, so nobody finds where to throw.
static func covered_marks(world: Node3D, list: Array) -> Array:
	var found: Array = []
	var to_local: Transform3D = world.terrain.global_transform.affine_inverse()
	for node: Node in world.find_children("ThrowIcon_*", "MeshInstance3D", true, false):
		var icon := node as MeshInstance3D
		if not icon.is_visible_in_tree(): continue
		var at: Vector3 = to_local * icon.global_position + Vector3(0, 0.01, 0)
		var reach: float = icon.global_transform.basis.get_scale().x * 0.5
		var points: Array = [at]
		for step in range(6): points.append(at + Vector3(cos(TAU * float(step) / 6.0), 0, sin(TAU * float(step) / 6.0)) * reach)
		for solid: Dictionary in list:
			var covered := 0
			for point: Vector3 in points:
				if within(solid, point): covered += 1
			if covered >= 3: found.append({"mark": str(icon.name), "solid": solid, "points": covered})
	return found

## Whether a mesh draws opaque: no see-through look and no shader writing alpha.
static func _opaque(node: MeshInstance3D) -> bool:
	var material: Material = node.material_override
	if material == null and node.mesh.get_surface_count() > 0: material = node.mesh.surface_get_material(0)
	if material == null: return true
	if material is ShaderMaterial: return false
	if material is BaseMaterial3D:
		var base := material as BaseMaterial3D
		return base.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and base.albedo_color.a >= 1.0
	return true

static func _under_any(node: Node, roots: Array) -> bool:
	for candidate: Variant in roots:
		if is_instance_valid(candidate) and (candidate == node or (candidate as Node).is_ancestor_of(node)): return true
	return false

## A readable name for a solid: its container, its own name, its box and where it stands.
static func label(node: MeshInstance3D, at: Vector3) -> String:
	var parent := node.get_parent()
	var mesh := node.mesh
	var size := mesh.get_aabb().size * node.scale
	var shape := "box" if mesh is BoxMesh else "cylinder" if mesh is CylinderMesh else "sphere" if mesh is SphereMesh else "model"
	return "%s/%s %s %.2fx%.2fx%.2f at (%.2f, %.2f, %.2f)" % [_part(parent), _part(node), shape, size.x, size.y, size.z, at.x, at.y, at.z]

static func _part(node: Node) -> String:
	if node == null: return ""
	return "~" if str(node.name).begins_with("@") else str(node.name)

## One line for a finding.
static func describe(hit: Dictionary) -> String:
	return "%s  X  %s  (depth %.0f cm, %.0f cm3 = %.0f%% of the smaller)" % [hit.a.name, hit.b.name, float(hit.depth) * 100.0, float(hit.volume) * 1000000.0, float(hit.share) * 100.0]
