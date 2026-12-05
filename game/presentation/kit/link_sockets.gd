extends RefCounted
## World kit: sockets, where a link plugs into a model. A pipe, rope or chain
## (kit/control_links.gd _dock) never ends in the air beside a control or at the
## middle of a crossing's footprint: each end is a socket, a point on a visible
## triangle of the control's or the crossing's own drawn model (the world's
## link_models), on the side facing the link (front), reached by a last leg at
## least MIN_END long that keeps clear of everything else. Found from the real
## drawn triangles, so every piece style, kit model and theme gets one with no
## code per level; a model that wants the link at one exact spot only has to
## draw a collar, flange or ring there. A floor's own top (is_floor) is never
## a model. These are the shared geometry helpers.
## Presentation only: nothing here feeds the simulation.

## A triangle whose top is within this (m) of a floor's top, inside the floor's
## rectangles, is the floor, no model.
const FLAT := 0.012
## A link end this near (m) a triangle's plane counts as on the model's surface.
const ON := 0.02
## A link's last segment into a socket is at least this long (m): shorter, the
## tube folds into a pinch at its collar.
const MIN_END := 0.1

## A triangle's outward unit normal, the side Godot draws (front faces wind clockwise).
static func front(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	return (c - a).cross(b - a).normalized()

## Whether every surface of `node` draws both sides of its triangles (no back
## faces culled), so either side of a triangle is its visible face.
static func two_sided(node: MeshInstance3D) -> bool:
	for surface in range(node.mesh.get_surface_count()):
		var material := node.get_active_material(surface) as BaseMaterial3D
		if material == null or material.cull_mode != BaseMaterial3D.CULL_DISABLED: return false
	return node.mesh.get_surface_count() > 0

## Whether a triangle with these corners lies in a floor: its top within FLAT
## of a floor's top and its middle inside one of the floor's rectangles.
static func is_floor(floors: Array, low: Vector3, high: Vector3) -> bool:
	var middle := Vector2((low.x + high.x) * 0.5, (low.z + high.z) * 0.5)
	for floor: Dictionary in floors:
		if high.y > float(floor.y) + FLAT: continue
		for piece: Rect2 in floor.pieces:
			if piece.grow(0.02).has_point(middle): return true
	return false

## Where the ray from `o` along unit `d` meets triangle a b c (distance), or -1.
static func ray(o: Vector3, d: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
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
	# A sliver (a cap's fan, two corners as one) is only its edges.
	if ab.cross(ac).length_squared() < 1e-14:
		var best := Geometry3D.get_closest_point_to_segment(p, a, b)
		for edge: Vector3 in [Geometry3D.get_closest_point_to_segment(p, b, c), Geometry3D.get_closest_point_to_segment(p, c, a)]:
			if p.distance_squared_to(edge) < p.distance_squared_to(best): best = edge
		return best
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
