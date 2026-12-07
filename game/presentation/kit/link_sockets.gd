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
## A bend: turns of a line closer than BEND_RUN (m) to each other along it make
## one bend, which counts when they turn BEND_MIN degrees or more in all. One bend
## that folds back over HAIRPIN degrees is a hairpin; one whose turns undo each
## other by over ZIGZAG degrees (in, out, in again) is a zigzag.
const BEND_MIN := 12.0
const BEND_RUN := 0.45
const HAIRPIN := 120.0
const ZIGZAG := 30.0
## What sits round a link where it plugs in (a pipe's collar, an eye's plate, a
## rope's band) lies on its model: each point of its rim, moved back this far (m)
## off the face, meets the model again within this much past the face.
const RIM_BACK := 0.08
const RIM_DEPTH := 0.04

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

## Whether `node` is the overlay a floor draws over its whole top (kit/contact_shadows.gd
## ground(): "Shade" under "Ground"), which reaches past the floor's walkable edge: floor, no model.
static func is_ground(node: Variant) -> bool:
	return is_instance_valid(node) and node is Node and (node as Node).name == &"Shade" and (node as Node).get_parent() != null and (node as Node).get_parent().name == &"Ground"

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

## The bends of a drawn line: {"count", "hairpin", "zigzag", "at" (where the
## worst bend lies), "turn" (its degrees)}. Each turn is where the line changes
## direction; turns within BEND_RUN of the last make one bend (a smoothed corner,
## an elbow over an edge), which counts from BEND_MIN degrees.
static func bends(line: PackedVector3Array) -> Dictionary:
	var found := {"count": 0, "hairpin": false, "zigzag": false, "at": Vector3.INF, "turn": 0.0}
	var groups: Array = []
	var run := 0.0
	var last_at := -INF
	for index in range(1, line.size() - 1):
		var into := line[index] - line[index - 1]
		var out := line[index + 1] - line[index]
		run += into.length()
		if into.length() < 0.0005 or out.length() < 0.0005: continue
		var angle := rad_to_deg(into.angle_to(out))
		if angle < 0.5: continue
		var axis := into.cross(out)
		var turn := axis.normalized() * angle if axis.length() > 0.0000001 else Vector3.ZERO
		if run - last_at > BEND_RUN or groups.is_empty(): groups.append({"total": 0.0, "net": Vector3.ZERO, "at": line[index]})
		var group: Dictionary = groups[groups.size() - 1]
		group.total = float(group.total) + angle
		group.net = (group.net as Vector3) + turn
		last_at = run
	for group: Dictionary in groups:
		var total: float = group.total
		if total < BEND_MIN: continue
		found.count = int(found.count) + 1
		var net := (group.net as Vector3).length()
		if net > HAIRPIN: found.hairpin = true
		if total - net > ZIGZAG: found.zigzag = true
		if total > float(found.turn):
			found.turn = total
			found.at = group.at
	return found

## Whether what sits round a link end at `pos` (its rim `rim` m round, square to
## `into`, the way into the model) lies on the model of `tris` (each [a, b, c, ...]):
## every point of the rim, RIM_BACK off the face, meets a triangle within RIM_DEPTH
## past it. A post thinner than a pipe's collar leaves the collar's far side in
## the air, poking past the post.
static func covers(tris: Array, pos: Vector3, into: Vector3, rim: float) -> bool:
	var d := into.normalized()
	var side := d.cross(Vector3.UP)
	if side.length() < 0.001: side = d.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := d.cross(side).normalized()
	for k in range(8):
		var angle := TAU * float(k) / 8.0
		var from := pos + (side * cos(angle) + up * sin(angle)) * rim - d * RIM_BACK
		var hit := false
		# Only a triangle whose box meets the ray's short run can be hit (a rope bridge has thousands of them).
		var reach := from + d * (RIM_BACK + RIM_DEPTH)
		var low := from.min(reach)
		var run := AABB(low, from.max(reach) - low).grow(0.002)
		for tri: Array in tris:
			if tri.size() > 8 and not run.intersects(tri[8]): continue
			var t := ray(from, d, tri[0], tri[1], tri[2])
			if t >= 0.0 and t <= RIM_BACK + RIM_DEPTH:
				hit = true
				break
		if not hit: return false
	return true
