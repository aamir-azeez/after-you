extends RefCounted
## The stamp keeper's ink, one violet for all of it (INK: prints, pads, the
## knob, what is stamped on paper, his footprints). Dressing data rows:
##   {"kind": "ink_circle", "at": [x, z], "y": cm, "radius": cm, "tilt": degrees,
##    "rot": degrees, "variant": n, "pad": a colour under it, where ink alone would hardly show}
##   {"kind": "ink_steps", "points": [[x, z], [x, z], ...], "y": cm}
## (a row with "at" and no points is a short walk on from there)
## "tilt" stands a print up: 0 lies flat facing up, 90 faces +z (a front face);
## "rot" turns it about the up axis afterwards. "variant" shifts where the print
## is heavy and where it misses. A flat one sits a hair proud of the floor it is
## stamped on; one on a thing is laid onto it and goes along with it (stamp()), and so is a picture stamp's print (picture(),
## the "stamp_print" rows).
## A steps row is footprints left and right of its points in turn, in one mesh.

const Primitives = preload("res://presentation/kit/primitives.gd")
## His one ink. keeper_build.py bakes it into his model from this line.
const INK_HEX := "6a4bb5"
const INK := Color(INK_HEX)
const STEPS := 40
## One laid on a thing: finer, so it follows the curve, from how far off the thing it is pressed on, how far proud of it the ink
## stands (metres), and how much a face may turn away from the stamp and still take ink (1 faces it).
const LAID_STEPS := 72
const LAID_BANDS := 4
## A picture's print laid on a thing is a sheet of this many squares a side.
const LAID_SQUARES := 14
const PRESS := 0.12
const PROUD := 0.003
## The patch of a print with a "pad": how much wider than the print, how finely it is laid, and how much of that height it lies at.
const PAD_WIDER := 1.24
const PAD_STEPS := 56
const PAD_BANDS := 9
const PAD_LOW := 0.5
const TURNED := 0.12
const LAID := &"ink"
## The kinds of prop (kit/props.gd) that are one print.
const PRINTS := ["ink_circle", "stamp_print"]
## In that mark's variant's place: it is the patch under a print.
const PAD := -1
## The print's line, as a share of its radius, before the uneven pressure.
const LINE := 0.32
const DEFAULT_RADIUS_CM := 6.0
## Wet ink: a little shine.
const WET := 0.3
## A footprint: its length, how far apart along the walk and how far either side
## of it they fall (metres), how far it turns out, how wide it is for its length
## and its corners.
const FOOT := 0.085
const STRIDE := 0.15
const TRAIL_APART := 0.058
const TURNS_OUT := 0.14
const FOOT_WIDE := 0.7
const FOOT_CORNERS := 16
const STEPS_ALL := 1 << 30
## Metres a steps row with no points walks.
const SHORT_WALK := 0.4
## The ink that pops up where a stamp slams: rings, how long they are about and how far they fly (metres).
const POPS := 5
const POP_TIME := 0.6
const POP_REACH := 0.11

static func radius_of(spec: Dictionary) -> float:
	return float(spec.get("radius", DEFAULT_RADIUS_CM)) / 100.0 * float(spec.get("size", 1.0))

static func build(root: Node3D, spec: Dictionary) -> MeshInstance3D:
	var radius := radius_of(spec)
	var mark := _ink(mesh(radius, int(spec.get("variant", 0))), spec, root)
	mark.rotation.x = deg_to_rad(float(spec.get("tilt", 0.0)))
	mark.set_meta(LAID, [radius, int(spec.get("variant", 0))])
	if spec.has("pad"):
		var flat := PackedVector3Array()
		var faces := PackedInt32Array()
		_disc(flat, faces, radius * PAD_WIDER)
		var pad := _ink(_flat(flat, faces), {"color": spec.pad}, root)
		pad.transform = mark.transform
		pad.position -= mark.basis.y * PROUD * (1.0 - PAD_LOW)
		pad.set_meta(LAID, [radius * PAD_WIDER, PAD])
	return mark

## A picture stamp's print, `look` its ink: lying face up, `side` metres square.
static func picture(root: Node3D, look: Material, side: float) -> MeshInstance3D:
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE * side
	var mark := Primitives.mesh_node(flat, look, Vector3.ZERO, root)
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.set_meta(LAID, [side])
	return mark

## The print in `holder` (what build() or picture() made is in it) is stamped on `onto`, a thing and all its parts: pressed straight on from
## where it stands, it takes the shape of what is there, and rides on that part from then on. Built this once. Gives back how much of the
## print found something to be on (0 to 1). `alone`: on `onto` itself, not on what is part of it.
static func stamp(holder: Node3D, onto: Node3D, alone := false) -> float:
	var laid := {"on": null, "share": 1.0}
	for found: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		if not found.has_meta(LAID): continue
		var now := lay(found, onto, alone)
		laid = {"on": now.on, "share": minf(laid.share, now.share)}
	if laid.on == null: return 0.0
	var place := _whole(laid.on).affine_inverse() * _whole(holder)
	if holder.get_parent() != null: holder.get_parent().remove_child(holder)
	laid.on.add_child(holder)
	holder.transform = place
	return laid.share

## Gives the print `mark` the shape of what of `onto` it is pressed on, where it stands now: {"on": the part that has most of it (null: it
## hit nothing, and stays flat), "share": how much of it is on something}.
static func lay(mark: MeshInstance3D, onto: Node3D, alone := false) -> Dictionary:
	var made: Array = mark.get_meta(LAID)
	var is_pad := made.size() > 1 and int(made[1]) == PAD
	var frame := _whole(mark)
	var parts: Array = []
	for part: MeshInstance3D in [onto] if alone else _drawn(onto):
		var way := _whole(part).affine_inverse() * frame
		parts.append({"node": part, "faces": (part.mesh as Mesh).generate_triangle_mesh(), "way": way, "back": way.affine_inverse(), "hits": 0})
	var print_at := PackedVector3Array()
	var spare := PackedInt32Array()
	var on_sheet := PackedVector2Array()
	var ring := made.size() > 1 and not is_pad
	if ring: _ring(print_at, spare, float(made[0]), float(made[0]) * LINE, float(made[1]) * 2.4, -1, LAID_STEPS, LAID_BANDS)
	elif is_pad: _disc(print_at, spare, float(made[0]))
	else: _sheet(print_at, spare, on_sheet, float(made[0]))
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var held: Array[bool] = []
	for point in print_at:
		var best := Vector3(point.x, -PRESS, point.z)
		var normal := Vector3.UP
		var on: Dictionary = {}
		for part: Dictionary in parts:
			if part.faces == null: continue
			var hit: Dictionary = part.faces.intersect_ray(part.way * (point + Vector3.UP * PRESS), (part.way.basis * Vector3.DOWN).normalized())
			if hit.is_empty(): continue
			var at: Vector3 = part.back * hit.position
			if at.y <= best.y: continue
			best = at
			normal = ((part.way as Transform3D).basis.transposed() * (hit.normal as Vector3)).normalized()
			on = part
		if normal.y < 0.0: normal = -normal
		if not on.is_empty(): on.hits += 1
		held.append(not on.is_empty() and normal.y > TURNED)
		vertices.append(best + normal * PROUD * (PAD_LOW if is_pad else 1.0))
		normals.append(normal)
	parts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.hits > b.hits)
	if parts.is_empty() or parts[0].hits == 0: return {"on": null, "share": 0.0}
	var gap := posmod(7 + int(made[1]) * 11, STEPS) * LAID_STEPS / STEPS if ring else -2
	var indices := PackedInt32Array()
	for index in range(0, spare.size(), 3):
		if (index / (6 * LAID_BANDS)) in [gap, gap + 1]: continue
		if held[spare[index]] and held[spare[index + 1]] and held[spare[index + 2]]: indices.append_array(spare.slice(index, index + 3))
	mark.mesh = _shape(vertices, normals, indices, on_sheet)
	return {"on": parts[0].node, "share": float(held.count(true)) / float(held.size())}

## What is drawn of a thing itself: no other print on it, and nobody who rides on it (island_world.gd _seat_riders()).
static func _drawn(thing: Node) -> Array:
	var found: Array = [thing] if thing is MeshInstance3D and thing.mesh != null else []
	for part: Node in thing.get_children():
		if part is Node3D and part.visible and not part.has_meta(LAID) and not part.has_meta(&"rider"): found.append_array(_drawn(part))
	return found

## Where `node` stands, in a tree or not.
static func _whole(node: Node3D) -> Transform3D:
	var place := node.transform
	var over := node.get_parent()
	while over is Node3D and not node.top_level:
		place = (over as Node3D).transform * place
		over = over.get_parent()
	return place

## The points of a steps row in floor metres.
static func points(spec: Dictionary) -> PackedVector2Array:
	var found := PackedVector2Array()
	for point: Array in spec.get("points", []): found.append(Vector2(float(point[0]), float(point[1])) / 100.0)
	if found.size() < 2:
		var at: Array = spec.get("at", [0, 0])
		var from := Vector2(float(at[0]), float(at[1])) / 100.0
		found = PackedVector2Array([from, from + Vector2(0.0, SHORT_WALK)])
	return found

## The walk's footprints along the row's points, which are floor coordinates: root
## stands at the floor's origin, or at "at" if given.
static func build_steps(root: Node3D, spec: Dictionary) -> MeshInstance3D:
	var mark := _ink(steps_mesh(points(spec)), spec, root)
	mark.position = -Vector3(root.position.x, 0.0, root.position.z)
	return mark

## The first `share` of a steps row's footprints, on what build_steps() made: drawn again only as another one lands.
static func walk_so_far(mark: MeshInstance3D, spec: Dictionary, share: float) -> void:
	var path := points(spec)
	var length := 0.0
	for leg in range(path.size() - 1): length += path[leg].distance_to(path[leg + 1])
	var printed := floori(length * clampf(share, 0.0, 1.0) / STRIDE + 0.5)
	if int(mark.get_meta(&"printed", -1)) == printed: return
	mark.set_meta(&"printed", printed)
	mark.mesh = steps_mesh(path, printed)

## The footprints along `path`, or only the first `most` of them.
static func steps_mesh(path: PackedVector2Array, most: int = STEPS_ALL) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	# Metres walked to the next print, carried round each corner.
	var next := STRIDE * 0.5
	var walked := 0.0
	var step := 0
	for leg in range(path.size() - 1):
		var span := path[leg + 1] - path[leg]
		var length := span.length()
		if length <= 0.0: continue
		var ahead := span / length
		while next <= walked + length and step < most:
			var side := 1.0 if step % 2 == 0 else -1.0
			var across := Vector2(ahead.y, -ahead.x)
			_foot(vertices, indices, path[leg] + ahead * (next - walked) + across * TRAIL_APART * side, ahead.rotated(-TURNS_OUT * side))
			step += 1
			next += STRIDE
		walked += length
	return _flat(vertices, indices)

## One footprint flat on the floor, its middle at `at`, pointing `ahead`: a plain oval, as a mushroom's foot leaves.
static func _foot(vertices: PackedVector3Array, indices: PackedInt32Array, at: Vector2, ahead: Vector2) -> void:
	var across := Vector2(ahead.y, -ahead.x)
	var base := vertices.size()
	for corner in range(FOOT_CORNERS):
		var way := Vector2.from_angle(TAU * float(corner) / float(FOOT_CORNERS)) * FOOT * 0.5
		var out := at + across * way.x * FOOT_WIDE + ahead * way.y
		vertices.append(Vector3(out.x, 0.0, out.y))
	_fan(indices, base, FOOT_CORNERS)

## The rings a slam throws up, hidden until pose_pops() moves them, as children of `root` at its origin.
static func pops(root: Node3D, radius: float) -> Array[MeshInstance3D]:
	var made: Array[MeshInstance3D] = []
	for pop in range(POPS):
		made.append(_ink(mesh(radius, pop), {}, root))
		made[pop].visible = false
	return made

## `age` seconds after the hit (before 0, not yet): each ring flies out from `from` in a small arc and is gone.
static func pose_pops(made: Array[MeshInstance3D], from: Vector3, age: float) -> void:
	var share := age / POP_TIME
	for pop in range(made.size()):
		made[pop].visible = share >= 0.0 and share < 1.0
		if not made[pop].visible: continue
		var way := Vector2.from_angle(TAU * (float(pop) + 0.3 * sin(float(pop) * 2.1)) / float(made.size()))
		var out := 1.0 - (1.0 - share) * (1.0 - share)
		made[pop].position = from + Vector3(way.x, 0.0, way.y) * POP_REACH * (0.5 + out) + Vector3.UP * POP_REACH * 1.6 * sin(PI * share * 0.8)
		made[pop].scale = Vector3.ONE * minf(0.5 + share * 3.0, 1.0) * minf((1.0 - share) * 3.0, 1.0)
		# leaning out, so each shows its hole to a camera looking down
		made[pop].rotation = Vector3(way.y * 0.5, 0.0, -way.x * 0.5)

static func _ink(shape: Mesh, spec: Dictionary, root: Node3D) -> MeshInstance3D:
	var mark := Primitives.mesh_node(shape, Primitives.shared_material(Color(spec.get("color", INK)), WET), Vector3.ZERO, root)
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mark

## A flat ring in the xz plane, facing up: a heavier side, a lighter side and
## one small gap, as a rubbed rubber edge leaves it.
static func mesh(radius: float, variant: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	_ring(vertices, indices, radius, radius * LINE, float(variant) * 2.4, posmod(7 + variant * 11, STEPS))
	return _flat(vertices, indices)

static func _ring(vertices: PackedVector3Array, indices: PackedInt32Array, radius: float, line: float, turn: float, gap: int, steps: int = STEPS, bands: int = 1) -> void:
	var base := vertices.size()
	for step in range(steps + 1):
		var angle := TAU * float(step) / float(steps)
		var width := line * (0.85 + 0.35 * sin(angle + turn) + 0.12 * sin(3.0 * angle + turn * 2.0))
		var out := Vector3(cos(angle), 0.0, sin(angle))
		for band in range(bands + 1): vertices.append(out * (radius - width * float(band) / float(bands)))
	_strips(indices, base, steps, bands, gap)

## A round patch in the xz plane, facing up.
static func _disc(vertices: PackedVector3Array, indices: PackedInt32Array, radius: float) -> void:
	for step in range(PAD_STEPS + 1):
		var out := Vector3(cos(TAU * float(step) / PAD_STEPS), 0.0, sin(TAU * float(step) / PAD_STEPS))
		for band in range(PAD_BANDS + 1): vertices.append(out * radius * (1.0 - float(band) / PAD_BANDS))
	_strips(indices, 0, PAD_STEPS, PAD_BANDS)

## The faces between `steps` + 1 spokes of `bands` + 1 points each, from `base` on; none at the step `gap`.
static func _strips(indices: PackedInt32Array, base: int, steps: int, bands: int, gap := -1) -> void:
	for step in range(steps):
		if step == gap: continue
		for band in range(bands):
			var at := base + step * (bands + 1) + band
			indices.append_array(PackedInt32Array([at, at + bands + 1, at + 1, at + 1, at + bands + 1, at + bands + 2]))

## A square sheet in the xz plane, facing up, and where each of its points is on its picture.
static func _sheet(vertices: PackedVector3Array, indices: PackedInt32Array, on_sheet: PackedVector2Array, side: float) -> void:
	for down in range(LAID_SQUARES + 1):
		for across in range(LAID_SQUARES + 1):
			var at := Vector2(across, down) / LAID_SQUARES
			on_sheet.append(at)
			vertices.append(Vector3(at.x - 0.5, 0.0, at.y - 0.5) * side)
			if across == LAID_SQUARES or down == LAID_SQUARES: continue
			var first := down * (LAID_SQUARES + 1) + across
			var below := first + LAID_SQUARES + 1
			indices.append_array(PackedInt32Array([first, first + 1, below, below, first + 1, below + 1]))

## The triangles of a flat shape whose corners go round it from `base`, wound to face up.
static func _fan(indices: PackedInt32Array, base: int, corners: int) -> void:
	for corner in range(1, corners - 1): indices.append_array(PackedInt32Array([base, base + corner, base + corner + 1]))

static func _flat(vertices: PackedVector3Array, indices: PackedInt32Array) -> ArrayMesh:
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	return _shape(vertices, normals, indices)

static func _shape(vertices: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array, on_sheet := PackedVector2Array()) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	if not on_sheet.is_empty(): arrays[Mesh.ARRAY_TEX_UV] = on_sheet
	var made := ArrayMesh.new()
	# A walk shorter than a step has nothing to draw.
	if indices.is_empty(): return made
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made
