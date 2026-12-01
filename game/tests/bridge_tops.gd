extends RefCounted
## Test helper: how clear a crossing's deck stays of the floor tops it overlaps (the z-fight guard
## for kit/pieces/taut_bridge.gd). Every up-facing triangle of the deck's shown meshes (its own
## parts, the bent lengths, the baked mesh) is held against every up-facing triangle of the world's
## other shown meshes that it overlaps from above (floor tops, folded or not): the planes' vertical
## distance at the corners of the overlap is the margin (0 where the planes cross); a pair under CLEAR would flicker.
## CLEAR (m) is the margin every sampled step must keep: Home's deck flickered on its banks at 1.3 to 1.8 mm,
## so 1 mm is too thin to call clear.
const CLEAR := 0.003
## Faces this close to up (the normal's y) count as tops.
const UP := 0.9
## Only floors within this height (m) of a deck top are looked at.
const BAND := 0.12
## An overlap smaller than this (m^2, about 2 cm square) is a tilted board's edge brushing a flush floor, not a lying-on.
const AREA_MIN := 4.0e-4

## Every up-facing triangle of the shown meshes under `root` that are not under any of `skip`,
## in world space (Godot draws clockwise faces, so the outward normal is (c - a) x (b - a)): [{a, b, c (Vector3), name (the mesh's node name)}].
static func tops(root: Node, skip: Array = []) -> Array:
	var found: Array = []
	for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
		if not (node as Node3D).is_visible_in_tree(): continue
		var hidden := false
		for out: Node in skip:
			if out != null and out.is_ancestor_of(node): hidden = true
		if hidden: continue
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			_add(found, (node as MeshInstance3D).mesh, (node as Node3D).global_transform, "%s<%s<%s" % [node.name, node.get_parent().name, node.get_parent().get_parent().name])
		elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
			var multi := (node as MultiMeshInstance3D).multimesh
			if multi.mesh == null: continue
			for index in range(multi.visible_instance_count if multi.visible_instance_count >= 0 else multi.instance_count):
				_add(found, multi.mesh, (node as Node3D).global_transform * multi.get_instance_transform(index), "%s<%s<%s" % [node.name, node.get_parent().name, node.get_parent().get_parent().name])
	return found

static func _add(found: Array, mesh: Mesh, at: Transform3D, label: String) -> void:
	for surface in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(surface)
		if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null: continue
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var count := indices.size() if not indices.is_empty() else points.size()
		for at_index in range(0, count - 2, 3):
			var a: Vector3 = at * points[indices[at_index] if not indices.is_empty() else at_index]
			var b: Vector3 = at * points[indices[at_index + 1] if not indices.is_empty() else at_index + 1]
			var c: Vector3 = at * points[indices[at_index + 2] if not indices.is_empty() else at_index + 2]
			var normal := (c - a).cross(b - a)
			if normal.length() < 1.0e-9 or normal.normalized().y < UP: continue
			found.append({"a": a, "b": b, "c": c, "name": label})

## The tightest overlap between a deck's tops and the floor's (`deck` and `floors` from tops()):
## {gap (m, the least vertical distance at an overlap's corners, INF with none), deck, floor (the
## mesh names), at (Vector3)}.
static func tightest(deck: Array, floors: Array) -> Dictionary:
	var worst := {"gap": INF, "deck": "", "floor": "", "at": Vector3.ZERO}
	for d: Dictionary in deck:
		var top := maxf(d.a.y, maxf(d.b.y, d.c.y))
		var low := minf(d.a.y, minf(d.b.y, d.c.y))
		var shape := PackedVector2Array([Vector2(d.a.x, d.a.z), Vector2(d.b.x, d.b.z), Vector2(d.c.x, d.c.z)])
		for f: Dictionary in floors:
			var level := maxf(f.a.y, maxf(f.b.y, f.c.y))
			if level > top + BAND or level < low - BAND: continue
			if maxf(f.a.x, maxf(f.b.x, f.c.x)) < minf(d.a.x, minf(d.b.x, d.c.x)) or minf(f.a.x, minf(f.b.x, f.c.x)) > maxf(d.a.x, maxf(d.b.x, d.c.x)): continue
			if maxf(f.a.z, maxf(f.b.z, f.c.z)) < minf(d.a.z, minf(d.b.z, d.c.z)) or minf(f.a.z, minf(f.b.z, f.c.z)) > maxf(d.a.z, maxf(d.b.z, d.c.z)): continue
			var flat := PackedVector2Array([Vector2(f.a.x, f.a.z), Vector2(f.b.x, f.b.z), Vector2(f.c.x, f.c.z)])
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(shape, flat):
				if absf(_area(piece)) < AREA_MIN: continue
				# The planes' signed distance at the overlap's corners: a pair whose planes cross inside it
				# (a deck dipping through a floor's top) meets along a line, so its gap is 0.
				var least := INF
				var most := -INF
				var where := Vector3.ZERO
				for corner: Vector2 in piece:
					var apart := _plane_y(d, corner) - _plane_y(f, corner)
					if absf(apart) < absf(least) or least == INF: where = Vector3(corner.x, _plane_y(d, corner), corner.y)
					least = minf(least, apart)
					most = maxf(most, apart)
				var gap := 0.0 if least <= 0.0 and most >= 0.0 else minf(absf(least), absf(most))
				if gap < float(worst.gap): worst = {"gap": gap, "deck": d.name, "floor": f.name, "at": where}
	return worst

static func _area(polygon: PackedVector2Array) -> float:
	var sum := 0.0
	for index in range(polygon.size()):
		var next := polygon[(index + 1) % polygon.size()]
		sum += polygon[index].x * next.y - next.x * polygon[index].y
	return sum * 0.5

## The height of triangle `t`'s plane at ground point `p`.
static func _plane_y(t: Dictionary, p: Vector2) -> float:
	var normal: Vector3 = (t.c - t.a).cross(t.b - t.a)
	if absf(normal.y) < 1.0e-12: return t.a.y
	return t.a.y - (normal.x * (p.x - t.a.x) + normal.z * (p.y - t.a.z)) / normal.y
