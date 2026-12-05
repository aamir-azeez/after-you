extends RefCounted
## World kit: sockets, where a link plugs into a model. A pipe, rope or chain
## (kit/control_links.gd) never ends in the air beside a control or at the
## middle of a crossing's footprint: each end is a socket, a point on the
## drawn surface of the control's or the crossing's own model, on the side
## facing the link. Found from the real drawn triangles, so every piece style,
## kit model and theme gets one with no code per level:
##   find(): from a probe point outside the model the link comes from, the
##       first triangle a ray toward the model's middle hits (the side facing
##       the link), else the nearest point of any triangle (a model lower than
##       the link, a pad's rim).
##   A floor's own top and sides are no model (triangles that stay within
##       FLAT of a floor top inside its rectangles), so a socket is always on a
##       piece, a post, a deck, a rim, never on the ground.
## Every piece, Blender model and theme gets its socket from the surface it
## draws, so a new piece or model needs no socket code; a model that needs the
## link at one exact spot only has to draw a collar, flange or ring there.
## Presentation only: nothing here feeds the simulation.

## A triangle whose top is within this (m) of a floor's top, inside the floor's
## rectangles, is the floor, no model.
const FLAT := 0.012
## A socket found by ray is where the ray's segment first meets a triangle, the
## segment this long (m) from the probe toward the model's middle.
const RAY := 3.0
## How far past a footprint or rectangle (m) a model's triangles are looked for.
const GROW := 0.12
## A link end this near (m) a triangle's plane counts as on the model's surface.
const ON := 0.02

## The triangles ({mesh, xf} entries in `meshes`) inside `region`, floors left
## out, as one flat vertex list in world space, three per triangle. `faces`
## caches each mesh's faces (a Dictionary the caller keeps for one build).
static func triangles(meshes: Array, region: AABB, floors: Array, faces: Dictionary) -> PackedVector3Array:
	var found := PackedVector3Array()
	for entry: Dictionary in meshes:
		var mesh: Mesh = entry.mesh
		var xf: Transform3D = entry.xf
		if not (xf * mesh.get_aabb()).intersects(region): continue
		var key := mesh.get_instance_id()
		if not faces.has(key): faces[key] = mesh.get_faces()
		var all: PackedVector3Array = faces[key]
		for index in range(0, all.size(), 3):
			var a := xf * all[index]
			var b := xf * all[index + 1]
			var c := xf * all[index + 2]
			var low := a.min(b).min(c)
			var high := a.max(b).max(c)
			if not region.intersects(AABB(low, high - low)): continue
			if is_floor(floors, low, high): continue
			found.append_array([a, b, c])
	return found

## Whether a triangle with these corners lies in a floor: its top within FLAT
## of a floor's top and its middle inside one of the floor's rectangles.
static func is_floor(floors: Array, low: Vector3, high: Vector3) -> bool:
	var middle := Vector2((low.x + high.x) * 0.5, (low.z + high.z) * 0.5)
	for floor: Dictionary in floors:
		if high.y > float(floor.y) + FLAT: continue
		for piece: Rect2 in floor.pieces:
			if piece.grow(0.02).has_point(middle): return true
	return false

## The socket on `tris` (see triangles) for a link coming from `probe`, toward
## `middle`: {"pos", "normal", "hit" (by ray, else by nearest point)}; empty when
## there are no triangles.
static func find(tris: PackedVector3Array, probe: Vector3, middle: Vector3, reach := RAY) -> Dictionary:
	if tris.is_empty(): return {}
	var aim := (middle - probe)
	var span := minf(aim.length(), reach)
	var along := aim.normalized() if aim.length() > 0.0001 else Vector3.DOWN
	var best := INF
	var at := Vector3.ZERO
	var normal := Vector3.UP
	for index in range(0, tris.size(), 3):
		var t := _ray(probe, along, tris[index], tris[index + 1], tris[index + 2])
		if t >= 0.0 and t <= span and t < best:
			best = t
			at = probe + along * t
			normal = _normal(tris[index], tris[index + 1], tris[index + 2], along)
	if best < INF: return {"pos": at, "normal": normal, "hit": true}
	var near := INF
	for index in range(0, tris.size(), 3):
		var p := closest_on_triangle(probe, tris[index], tris[index + 1], tris[index + 2])
		var d := p.distance_squared_to(probe)
		if d < near:
			near = d
			at = p
			normal = _normal(tris[index], tris[index + 1], tris[index + 2], probe - p)
	return {"pos": at, "normal": normal, "hit": false}

## The distance (m) from `p` to the nearest triangle of `tris`; INF for none.
static func distance(tris: PackedVector3Array, p: Vector3) -> float:
	var near := INF
	for index in range(0, tris.size(), 3):
		var d := closest_on_triangle(p, tris[index], tris[index + 1], tris[index + 2]).distance_to(p)
		if d < near: near = d
	return near

## A triangle's unit normal turned to face against `dir`.
static func _normal(a: Vector3, b: Vector3, c: Vector3, dir: Vector3) -> Vector3:
	var n := (b - a).cross(c - a).normalized()
	return n if n.dot(dir) <= 0.0 else -n

## Where the ray from `o` along unit `d` meets triangle a b c (distance), or -1.
static func _ray(o: Vector3, d: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var e1 := b - a
	var e2 := c - a
	var h := d.cross(e2)
	var det := e1.dot(h)
	if absf(det) < 0.0000001: return -1.0
	var inv := 1.0 / det
	var s := o - a
	var u := inv * s.dot(h)
	if u < 0.0 or u > 1.0: return -1.0
	var q := s.cross(e1)
	var v := inv * d.dot(q)
	if v < 0.0 or u + v > 1.0: return -1.0
	var t := inv * e2.dot(q)
	return t if t > 0.0001 else -1.0

## The point of triangle a b c nearest to `p` (Ericson, Real-Time Collision Detection).
static func closest_on_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0: return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3: return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0: return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6: return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0: return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denom := 1.0 / (va + vb + vc)
	return a + ab * (vb * denom) + ac * (vc * denom)
