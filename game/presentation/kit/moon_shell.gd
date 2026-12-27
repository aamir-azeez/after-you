extends RefCounted
## The body under a floating floor in a space level's ground style (kit/surfaces.gd "shell"): the floor's top runs on into a
## soft wavy lip that rolls over like icing, drips a little and sits on a lumpy little moon that tapers away below, with
## craters or cheese holes in its sides. It is sized from the floor's drawn shape, so any level gets it with no work, and it
## draws in close wherever a crossing or another floor meets the edge, so nothing pokes through a deck. One mesh and one draw
## call a floor; the craters are model parts that fold with the scenery.
##
## paint() lays the flat marks on a floor's top the same way: soft patches of another tone and painted craters, so no floor
## is one bare colour. They are flat, under every seam and mark, and never in a pip's way.
const Primitives = preload("res://presentation/kit/primitives.gd")
const Models = preload("res://presentation/kit/models.gd")
const BITS := "res://assets/models/space_bits.glb"
## A sample of the edge every this many metres.
const STEP := 0.22
## The lip draws in over this distance (m) from a crossing or another floor.
const GIVE_WAY := 0.45
## Heights of the flat marks over the floor's top (m), each clear of the one under it and all under a seam's top.
const PATCH_TOP := 0.0025
const RIM_TOP := 0.0045
const DISH_TOP := 0.0060

## Builds the body under `shape` (cm rects) in `style`, clear of `near` (cm rects: crossings and other floors).
static func build(shape: Array, style: Dictionary, near: Array, parent: Node3D) -> void:
	var points := _edge(shape)
	if points.is_empty(): return
	var bounds := _bounds(shape)
	var low := bounds.position
	var high := bounds.end
	var half := minf(bounds.size.x, bounds.size.y) * 0.5
	var core := Rect2(low + Vector2.ONE * half * 0.98, bounds.size - Vector2.ONE * half * 1.96)
	var tall := clampf(half * 0.85, 0.55, 1.55)
	var salt := float(int(absf(low.x * 37.0 + low.y * 91.0)) % 100)
	var total: float = points[-1].run + 0.0001
	var rings: Array[PackedVector3Array] = []
	for _ring in range(11): rings.append(PackedVector3Array())
	for point: Dictionary in points:
		var p: Vector2 = point.at
		var n: Vector2 = point.out
		var turn: float = TAU * float(point.run) / total
		var free := _free(p, near)
		var wave := 0.5 + 0.5 * (0.55 * sin(turn * roundf(total / 1.9) + salt) + 0.45 * sin(turn * roundf(total / 0.83) + salt * 2.0))
		var lump := 0.6 * sin(turn * roundf(total / 1.4) + salt * 3.0) + 0.4 * sin(turn * roundf(total / 0.6) + salt)
		var reach := lerpf(0.012, float(style.get("lip", 0.26)) * (0.58 + 0.42 * wave) * float(point.share), free)
		var drip := lerpf(0.02, 0.05 + 0.15 * (0.5 + 0.5 * sin(turn * roundf(total / 0.52) + salt * 1.7)) * (0.4 + 0.6 * wave), free)
		var into := (Vector2(clampf(p.x, core.position.x, core.end.x), clampf(p.y, core.position.y, core.end.y)) - p)
		var out_and_down := [[p - n * 0.10, lerpf(-0.06, -0.010, free)], [p + n * reach * 0.62, lerpf(-0.06, -0.016, free)], [p + n * reach * 0.92, lerpf(-0.09, -0.052, free)], [p + n * reach, -0.115], [p + n * reach * 0.96, -0.17 - drip], [p + n * reach * 0.86, -0.19 - drip],
			[p + n * reach * 0.74, -0.18 - drip], [p + n * (reach * 0.92 + 0.05 * lump * free) + into * 0.03, -0.42 * tall - 0.12], [p + into * (0.24 + 0.07 * lump), -0.72 * tall - 0.12], [p + into * (0.58 + 0.08 * lump), -(1.0 + 0.10 * lump) * tall - 0.12], [p + into * 0.86, -(1.16 + 0.05 * lump) * tall - 0.12]]
		for ring in range(rings.size()): rings[ring].append(Vector3(out_and_down[ring][0].x, out_and_down[ring][1], out_and_down[ring][0].y))
	var lip: Color = style.top
	var rock: Color = style.rock
	var under: Color = style.get("underside", rock.darkened(0.3))
	# The top's colour rolls over the edge and deepens in the drips; the rock starts new under them.
	var tints: Array[Color] = [lip, lip, lip.lerp(style.skirt, 0.25), lip.lerp(style.skirt, 0.75), style.skirt, style.skirt, rock.darkened(0.18), rock, rock.lerp(under, 0.35), rock.lerp(under, 0.8), under]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	var count := points.size() - 1
	for ring in range(rings.size() - 1):
		# The lip and the rock are two skins: nothing joins the drips' foot to the rock behind it.
		if ring == 5: continue
		for index in range(count):
			_quad(tool, rings[ring][index], rings[ring][index + 1], rings[ring + 1][index + 1], rings[ring + 1][index], tints[ring], tints[ring + 1])
	var foot := Vector3(bounds.get_center().x, -1.24 * tall - 0.12, bounds.get_center().y)
	for index in range(count):
		for corner: Vector3 in [rings[10][index], rings[10][index + 1], foot]:
			tool.set_color(under)
			tool.add_vertex(corner)
	tool.generate_normals()
	tool.index()
	var body := MeshInstance3D.new()
	body.name = "MoonShell"
	body.mesh = tool.commit()
	body.material_override = Primitives.palette_material(Primitives.shared_material(Color.WHITE))
	parent.add_child(body)
	var dent := str(style.get("dents", ""))
	if not dent.is_empty(): _dents(points, rings, near, dent, style, salt, parent)

static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, over: Color, under: Color) -> void:
	for corner: Array in [[a, over], [c, under], [b, over], [a, over], [d, under], [c, under]]:
		tool.set_color(corner[1])
		tool.add_vertex(corner[0])

## Craters or holes in the rock, on the sides the camera sees, folded with the scenery.
static func _dents(points: Array, rings: Array[PackedVector3Array], near: Array, part: String, style: Dictionary, salt: float, parent: Node3D) -> void:
	var colors := {"rock_light": (style.rock as Color).lightened(0.18), "rock_dark": (style.rock as Color).darkened(0.24), "cheese_dark": (style.rock as Color).darkened(0.2)}
	var since := 0.6
	for index in range(1, points.size() - 1):
		var gap: float = points[index].run - points[index - 1].run
		since -= gap
		var n: Vector2 = points[index].out
		if since > 0.0 or n.dot(Vector2(0.35, 0.94)) < 0.25 or _free(points[index].at, near) < 0.9: continue
		var roll := absf(sin(float(index) * 12.9898 + salt))
		since = 0.55 + 1.1 * roll
		var down := fmod(roll * 7.0, 1.0)
		var at := rings[7][index].lerp(rings[8][index], down * 0.7)
		var way := (rings[7][index + 1] - rings[7][index - 1]).cross(rings[8][index] - rings[7][index])
		if way.dot(Vector3(n.x, 0, n.y)) < 0.0: way = -way
		var size := 0.10 + 0.15 * fmod(roll * 3.0, 1.0)
		var holder := Models.still(BITS, part, colors, parent, false)
		var up := way.normalized()
		var side := up.cross(Vector3.UP).normalized()
		holder.transform = Transform3D(Basis(side, up, side.cross(up)).scaled_local(Vector3.ONE * size), at + up * 0.012)

## How free the edge is at `p` (m): 0 where a crossing or another floor meets it, 1 clear of them.
static func _free(p: Vector2, near: Array) -> float:
	var found := 1.0
	for r: Array in near:
		var off := Vector2(maxf(maxf(float(r[0]) / 100.0 - p.x, p.x - float(r[2]) / 100.0), 0.0), maxf(maxf(float(r[1]) / 100.0 - p.y, p.y - float(r[3]) / 100.0), 0.0)).length()
		found = minf(found, smoothstep(0.10, GIVE_WAY, off))
	return found

static func _bounds(shape: Array) -> Rect2:
	var found := Rect2(Vector2(shape[0][0], shape[0][1]) / 100.0, Vector2.ZERO)
	for r: Array in shape: found = found.expand(Vector2(r[0], r[1]) / 100.0).expand(Vector2(r[2], r[3]) / 100.0)
	return found

## The shape's outer edge as samples {at, out (its outward normal), run (m along it), share (how far the lip may reach)},
## the first again at the end, with rounded corners.
static func _edge(shape: Array) -> Array:
	var outline := PackedVector2Array()
	for r: Array in shape:
		# A hair larger, so pieces that only touch join into one outline.
		var box := PackedVector2Array([Vector2(r[0] - 0.5, r[1] - 0.5) / 100.0, Vector2(r[2] + 0.5, r[1] - 0.5) / 100.0, Vector2(r[2] + 0.5, r[3] + 0.5) / 100.0, Vector2(r[0] - 0.5, r[3] + 0.5) / 100.0])
		if outline.is_empty(): outline = box
		else:
			for merged: PackedVector2Array in Geometry2D.merge_polygons(outline, box):
				if not Geometry2D.is_polygon_clockwise(merged): outline = merged
	if Geometry2D.is_polygon_clockwise(outline): outline.reverse()
	var points: Array = []
	var run := 0.0
	var count := outline.size()
	for index in range(count):
		var before := outline[(index + count - 1) % count]
		var here := outline[index]
		var next := outline[(index + 1) % count]
		var from := (here - before).normalized()
		var to := (next - here).normalized()
		var out_from := Vector2(from.y, -from.x)
		var out_to := Vector2(to.y, -to.x)
		if from.cross(to) > 0.0:
			for turn in range(5):
				points.append({"at": here, "out": out_from.slerp(out_to, turn / 4.0), "run": run, "share": 1.0})
				run += 0.07
		else: points.append({"at": here, "out": (out_from + out_to).normalized(), "run": run, "share": 0.35})
		var length := here.distance_to(next)
		var steps := maxi(1, roundi(length / STEP))
		for step in range(1, steps):
			points.append({"at": here.lerp(next, float(step) / steps), "out": out_to, "run": run + length * step / steps, "share": 1.0})
		run += length
	points.append(points[0].merged({"run": run}, true))
	return points

# --- flat marks on a floor ---------------------------------------------------------

## Lays `style`'s marks on the drawn `shape` (cm rects): "patches" tones, and "craters" (how many of ten marks are one).
static func paint(shape: Array, style: Dictionary, parent: Node3D) -> void:
	var tones: Array = style.get("patches", [])
	if tones.is_empty(): return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var every := float(style.get("patch_every", 1.45))
	var any := false
	for r: Array in shape:
		var low := Vector2(r[0], r[1]) / 100.0
		var high := Vector2(r[2], r[3]) / 100.0
		var cells := Vector2i(maxi(1, roundi((high.x - low.x) / every)), maxi(1, roundi((high.y - low.y) / every)))
		for column in range(cells.x):
			for row in range(cells.y):
				var seed := float(column * 17 + row * 31) + absf(low.x * 3.0 + low.y * 5.0)
				var h: Array[float] = [_roll(seed), _roll(seed + 1.3), _roll(seed + 2.7), _roll(seed + 4.1)]
				var crater: bool = h[3] < float(style.get("craters", 0.0)) / 10.0
				var radius: float = (0.20 + 0.22 * h[2]) if crater else (0.34 + 0.46 * h[2]) * minf(every / 1.45, 1.4)
				var at := low + (high - low) * Vector2((column + 0.25 + 0.5 * h[0]) / cells.x, (row + 0.25 + 0.5 * h[1]) / cells.y)
				radius = minf(radius, minf(minf(at.x - low.x, high.x - at.x), minf(at.y - low.y, high.y - at.y)) - 0.03)
				if radius < 0.12: continue
				any = true
				if crater:
					_mark(tool, at, radius, RIM_TOP, style.get("crater_rim", (style.top as Color).lightened(0.25)), seed, 0.05)
					_mark(tool, at + Vector2(0.02, 0.025), radius * 0.76, DISH_TOP, style.get("crater_dish", (style.top as Color).darkened(0.16)), seed, 0.05)
				else: _mark(tool, at, radius, PATCH_TOP, tones[int(h[3] * 97.0) % tones.size()], seed, 0.16)
	if not any: return
	tool.generate_normals()
	var marks := MeshInstance3D.new()
	marks.name = "GroundMarks"
	marks.mesh = tool.commit()
	marks.material_override = Primitives.palette_material(Primitives.shared_material(Color.WHITE))
	parent.add_child(marks)

static func _roll(seed: float) -> float:
	return fposmod(sin(seed * 12.9898) * 43758.5453, 1.0)

## A soft-edged blot `radius` across at height `top`.
static func _mark(tool: SurfaceTool, at: Vector2, radius: float, top: float, color: Color, seed: float, wobble: float) -> void:
	var sides := 22
	var ring: Array[Vector3] = []
	for index in range(sides):
		var a := TAU * index / sides
		var r := radius * (1.0 - wobble + wobble * (0.6 * sin(a * 2.0 + seed) + 0.4 * sin(a * 3.0 + seed * 2.0)))
		ring.append(Vector3(at.x + cos(a) * r, top, at.y + sin(a) * r))
	for index in range(sides):
		for corner: Vector3 in [Vector3(at.x, top, at.y), ring[index], ring[(index + 1) % sides]]:
			tool.set_color(color)
			tool.add_vertex(corner)
