extends RefCounted
## World kit: ground that is no floor (a dressing's "land" prop): the field behind a hedge, the beach behind a walk, a bank between two
## floors. {"kind": "land", "rect": [x0, z0, x1, z1] cm, "y": its top, "down": how deep its sides go, "top", "side": colours,
## "rough": how far its back and its two ends wander (cm), "furrows": [from, to] z cm, ploughed earth across it}. One mesh.
## "slope": how far (cm) its sides run out as they go down, a beach going under or a low rise, in place of the sheer face and its
## lip. "water": the surface the slope goes into (cm): wet sand ("wet") below a band just over it, and the shared waterline foam.
const Primitives = preload("res://presentation/kit/primitives.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const STEP := 1.3
const LIP := 0.10
const PLOUGHED := [Color("7d5f42"), Color("6d5239")]
const FURROW := 0.62
const WaterlineFoam = preload("res://presentation/kit/waterline_foam.gd")
## How far over the water the sand is still wet (m).
const WET := 0.07

static func extent(spec: Dictionary) -> Dictionary:
	var rect: Array = spec.rect
	return {"rect": Rect2(float(rect[0]) / 100.0, float(rect[1]) / 100.0, float(rect[2] - rect[0]) / 100.0, float(rect[3] - rect[1]) / 100.0), "height": 0.0, "base": float(spec.get("y", 0)) / 100.0, "flat": true}

static func build(root: Node3D, spec: Dictionary) -> void:
	var rect: Rect2 = extent(spec).rect
	var rough := float(spec.get("rough", 0)) / 100.0
	var down := float(spec.get("down", 150)) / 100.0
	var top := Color(str(spec.get("top", "86a65b")))
	var side := Color(str(spec.get("side", "8e6d4c")))
	var ring := PackedVector2Array([rect.position + Vector2(0, rect.size.y), rect.end])
	for corner: Array in [[rect.end, Vector2(rect.end.x, rect.position.y)], [Vector2(rect.end.x, rect.position.y), rect.position], [rect.position, rect.position + Vector2(0, rect.size.y)]]:
		var from: Vector2 = corner[0]
		var to: Vector2 = corner[1]
		var steps := maxi(1, roundi(from.distance_to(to) / STEP))
		var out := (to - from).normalized().orthogonal()
		for index: int in range(1, steps + 1):
			var at := from.lerp(to, float(index) / steps)
			if index < steps or corner[1] != rect.position + Vector2(0, rect.size.y): ring.append(at + out * rough * sin(at.x * 2.1 + at.y * 1.7))
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	made.set_normal(Vector3.UP)
	made.set_color(top)
	var corners := Geometry2D.triangulate_polygon(ring)
	for index: int in range(0, corners.size(), 3):
		var three := [corners[index], corners[index + 1], corners[index + 2]]
		if (ring[three[1]] - ring[three[0]]).cross(ring[three[2]] - ring[three[0]]) < 0.0: three.reverse()
		for corner: int in three: made.add_vertex(Vector3(ring[corner].x, 0, ring[corner].y))
	var slope := float(spec.get("slope", 0)) / 100.0
	if slope > 0.0: _slope(root, made, ring, spec, slope, down, side)
	for index: int in (0 if slope > 0.0 else ring.size()):
		var a := ring[index]
		var b := ring[(index + 1) % ring.size()]
		var out := (b - a).normalized().orthogonal()
		for band: Array in [[0.0, LIP, top.darkened(0.10), 0.0], [LIP, down, side, 0.02]]:
			made.set_color(band[2])
			made.set_normal(Vector3(out.x, 0, out.y))
			var set_in: Vector2 = out * float(band[3])
			var high := [Vector3(a.x - set_in.x, -band[0], a.y - set_in.y), Vector3(b.x - set_in.x, -band[0], b.y - set_in.y)]
			var low := [high[0] + Vector3(0, band[0] - band[1], 0), high[1] + Vector3(0, band[0] - band[1], 0)]
			for corner: Vector3 in [high[0], high[1], low[1], high[0], low[1], low[0]]: made.add_vertex(corner)
	var look: StandardMaterial3D = Primitives.palette_material(Primitives.shared_material(Color.WHITE))
	Primitives.mesh_node(made.commit(), look, Vector3.ZERO, root).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not spec.has("furrows"): return
	var z := float(spec.furrows[1]) / 100.0
	var row := 0
	while z > float(spec.furrows[0]) / 100.0:
		Parts.box(Vector3(snappedf(rect.size.x - 0.5, 0.01), 0.12, 0.50), PLOUGHED[row % 2], Vector3(rect.get_center().x, 0.02, z), root)
		z -= FURROW
		row += 1

## The sides of a sloping piece: out and down from its top's edge to its foot, and where that goes into water, the wet band and foam.
static func _slope(root: Node3D, made: SurfaceTool, ring: PackedVector2Array, spec: Dictionary, slope: float, down: float, side: Color) -> void:
	var outs := PackedVector2Array()
	for index: int in ring.size():
		var before := (ring[index] - ring[index - 1]).normalized().orthogonal()
		var after := (ring[(index + 1) % ring.size()] - ring[index]).normalized().orthogonal()
		outs.append(-(before + after).normalized())  # orthogonal() turns inward on this ring
	var wet := spec.has("water")
	var surface := float(spec.get("water", 0)) / 100.0 - float(spec.get("y", 0)) / 100.0
	var bands: Array = [[0.0, down, side]]
	if wet:
		var split := clampf(-surface - WET, 0.0, down)
		bands = [[0.0, split, side], [split, down, Color(str(spec.get("wet", "a8906a")))]]
	var point := func(index: int, depth: float) -> Vector3:
		var at := ring[index] + outs[index] * slope * depth / down
		return Vector3(at.x, -depth, at.y)
	for index: int in ring.size():
		var next := (index + 1) % ring.size()
		for band: Array in bands:
			var corners: Array[Vector3] = [point.call(index, band[0]), point.call(next, band[0]), point.call(next, band[1]), point.call(index, band[1])]
			var normal := (corners[3] - corners[0]).cross(corners[1] - corners[0]).normalized()
			if normal.y < 0.0: normal = -normal
			made.set_color(band[2])
			made.set_normal(normal)
			for corner: int in [0, 1, 2, 0, 2, 3]: made.add_vertex(corners[corner])
	if not wet: return
	var foam: RefCounted = WaterlineFoam.build(root)
	for index: int in ring.size():
		var a: Vector3 = point.call(index, -surface)
		var b: Vector3 = point.call((index + 1) % ring.size(), -surface)
		var run := b - a
		foam.line(Vector3((a.x + b.x) * 0.5, surface + WaterlineFoam.FOAM_LIFT, (a.z + b.z) * 0.5), run.length(), 1.0, index * 0.7, atan2(-run.z, run.x))
	foam.commit()
	foam.set_clock(NAN)
