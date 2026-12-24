extends RefCounted
## Concept only (never landed): the one stream piece the pink pipsport floats
## on, sized from its path, in Turn of the Tide's water. SITES is all a level
## gives: its floor, its colours and where the water runs.

const Primitives = preload("res://presentation/kit/primitives.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const WaterLook = preload("res://presentation/kit/water_look.gd")
const WaterlineFoam = preload("res://presentation/kit/waterline_foam.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Props = preload("res://presentation/kit/props.gd")

const SPEED := 0.4
const RADIUS := 2.2
const HALF := 0.38
const WIDEST := 0.47  # half width in the middle of the bend
const BOOK_PINK := Color("f79ab0")
const CREAM := Color("fbf0d2")
## Out from the water's edge and up from the water: one bank, outside to bed.
const BANK := [[0.22, -0.26], [0.22, 0.02], [0.15, 0.11], [0.03, 0.09], [-0.03, -0.14]]

## floor: the island's top (m); edge: the island's right side (m), the water
## leaves it there; run: the run's corners, spring first.
const SITES := {
	"conservatory": {"floor": 1.6, "edge": 6.72, "water": Color(0.19, 0.46, 0.56, 0.97),
		"rim": Color("b8684a"), "cap": Color("d68c62"),
		"run": [[6.25, -3.55], [11.4, -3.55], [11.4, -1.05]]},
	"well": {"floor": 1.6, "edge": 23.36, "water": Color(0.21, 0.35, 0.45, 0.97),
		"rim": Color("908a80"), "cap": Color("b5ad9e"),
		"run": [[22.95, -0.55], [26.6, -0.55], [26.6, 1.95]]},
}

class Ticker extends Node3D:
	var tick: Callable
	var world: Node3D
	func _process(_delta: float) -> void:
		var now: Variant = world.get("time")
		tick.call(float(now) if now != null else 0.0)

static func build(world: Node3D, holder: Node3D, key: String) -> void:
	var site: Dictionary = SITES["conservatory" if key.begins_with("conservatory") else "well"]
	var piece := Ticker.new()
	piece.world = world
	piece.process_mode = Node.PROCESS_MODE_ALWAYS
	holder.add_child(piece)
	var solid := SurfaceTool.new()
	solid.begin(Mesh.PRIMITIVE_TRIANGLES)
	var level: float = site.floor + 0.17  # over the glasshouse side rib (15 cm), so it runs under the water
	var book := _booklet(piece)
	var updates: Array[Callable] = []
	var path: Array = []
	for p: Array in site.run: path.append(Vector2(p[0], p[1]))
	var run := _channel(world, piece, solid, site, level, path, updates)
	var line := _dense(path)
	updates.append(func(t: float, water: ShaderMaterial) -> void:
		var d := 1.0 + fposmod(1.3 + t * SPEED, run - 1.6)
		var here := _at(line, d)
		book.position = Vector3(here[0].x, level + 0.085 + 0.025 * sin(t * 1.6), here[0].y)
		book.rotation = Vector3(0.42 + 0.05 * sin(t * 1.6 + 1.0), -0.35 + 0.5 * sin(t * 0.7), 0.07 * sin(t * 1.1))
		water.set_shader_parameter("wake", Vector3(d, 0.0, 1.0)))
	var mesh := MeshInstance3D.new()
	mesh.mesh = solid.commit()
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.95
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = paint
	piece.add_child(mesh)
	piece.tick = func(t: float) -> void:
		for one: Callable in updates:
			one.call(3.0 + t, piece.get_meta("water", null))
	piece.tick.call(0.0)
	var triangles := 0
	for node: Node in piece.find_children("*", "GeometryInstance3D", true, false):
		if node is MeshInstance3D: triangles += (node as MeshInstance3D).mesh.get_faces().size() / 3
		elif node is MultiMeshInstance3D: triangles += (node as MultiMeshInstance3D).multimesh.instance_count * 2
	print("KIT stream %s triangles=%d" % [key, triangles])

## The pink booklet: two covers, cream pages showing on three sides, a spine
## and a plain round emblem. 1.3 times the last board's size.
static func _booklet(piece: Node3D) -> Node3D:
	var root := Node3D.new()
	root.scale = Vector3.ONE * 2.28
	piece.add_child(root)
	Parts.box(Vector3(0.16, 0.01, 0.22), BOOK_PINK, Vector3(0, 0.006, 0), root)
	Parts.box(Vector3(0.148, 0.022, 0.204), CREAM, Vector3(0.001, 0.022, 0), root)
	Parts.box(Vector3(0.16, 0.01, 0.22), BOOK_PINK, Vector3(0, 0.038, 0), root)
	Parts.box(Vector3(0.016, 0.042, 0.22), BOOK_PINK.darkened(0.08), Vector3(-0.077, 0.022, 0), root)
	for ring: Array in [[0.052, 0.0445, CREAM], [0.033, 0.047, Color("f2b84b")]]:
		var disc := MeshInstance3D.new()
		disc.mesh = Primitives.cylinder_mesh(ring[0], 0.004, -1.0, 14)
		var paint := StandardMaterial3D.new()
		paint.albedo_color = ring[2]
		disc.material_override = paint
		disc.position = Vector3(0.006, ring[1], -0.01)
		root.add_child(disc)
	# It floats and moves: no floor shadow left behind where it was built.
	ContactShadows.set_off(root, true)
	return root

## A run of water from the first corner to the last, its corners rounded:
## [point, along] every few centimetres.
static func _dense(corners: Array) -> Array:
	var points: Array = [corners[0]]
	for i in range(1, corners.size() - 1):
		var before: Vector2 = (corners[i] - corners[i - 1]).normalized()
		var after: Vector2 = (corners[i + 1] - corners[i]).normalized()
		var turn := before.angle_to(after)
		var start: Vector2 = corners[i] - before * RADIUS * tan(absf(turn) * 0.5)
		var middle := start + before.rotated(signf(turn) * PI * 0.5) * RADIUS
		for k in range(13): points.append(middle + (start - middle).rotated(turn * k / 12.0))
	points.append(corners.back())
	return points

## [point, direction] at `d` metres along.
static func _at(line: Array, d: float) -> Array:
	for i in range(line.size() - 1):
		var step: float = line[i].distance_to(line[i + 1])
		if step > 0.001 and (d <= step or i == line.size() - 2):
			return [line[i].lerp(line[i + 1], d / step), (line[i + 1] - line[i]) / step]
		d -= step
	return [line.back(), Vector2.RIGHT]

static func _length(line: Array) -> float:
	var total := 0.0
	for i in range(line.size() - 1): total += line[i].distance_to(line[i + 1])
	return total

static func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)

static func _tri(solid: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for v: Vector3 in [a, b, c]:
		solid.set_color(color)
		solid.set_normal(normal)
		solid.add_vertex(v)

static func _quad(solid: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(solid, a, b, c, color)
	_tri(solid, b, d, c, color)

static func _stone(solid: SurfaceTool, at: Vector3, size: float, color: Color) -> void:
	var ball := SphereMesh.new()
	ball.radial_segments = 6
	ball.rings = 2
	ball.radius = size * 0.5
	ball.height = size * 0.72
	var faces := ball.get_faces()
	for i in range(0, faces.size(), 3):
		_tri(solid, at + faces[i], at + faces[i + 1], at + faces[i + 2], color)

## Half the water's width `d` metres along: widest in the bend.
static func _half(d: float, bend: float) -> float:
	var near := maxf(1.0 - absf(d - bend) / 2.6, 0.0)
	return lerpf(HALF, WIDEST, near * near * (3.0 - 2.0 * near))

## The channel: banks, bed, the earth under whatever hangs off the island, and
## one water sheet that runs on over the lip. Returns the run's length.
static func _channel(world: Node3D, piece: Node3D, solid: SurfaceTool, site: Dictionary, level: float, corners: Array, updates: Array[Callable]) -> float:
	var line := _dense(corners)
	var run := _length(line)
	var off := 0.0
	while off < run and _at(line, off)[0].x < site.edge: off += 0.02
	var joint := minf(off + 0.4, run - 0.6)
	# Where the bend starts and ends, along the run.
	var turns: Array = []
	var s := 0.0
	while s < run:
		var way: Vector2 = _at(line, s)[1]
		if absf(way.x) < 0.995 and absf(way.y) < 0.995: turns.append(s)
		s += 0.05
	var from: float = turns.front()
	var to: float = turns.back()
	var middle := (from + to) * 0.5
	var cuts: Array = [0.0, off, joint]
	var d := joint + 0.5
	while d < run - 0.55:
		cuts.append(d)
		d += 0.29 if d > from - 0.2 and d < to else 0.7
	for t: float in [0.5, 0.3, 0.14, 0.0]: cuts.append(maxf(run - t, off))
	cuts.sort()
	var rows: Array = []
	for at: float in cuts:
		if not rows.is_empty() and at - float(rows.back().d) < 0.08: continue
		var here := _at(line, at)
		var across: Vector2 = (here[1] as Vector2).rotated(PI * 0.5)
		var t := clampf((at - (run - 0.5)) / 0.5, 0.0, 1.0)
		var round_off := sqrt(maxf(1.0 - t * t, 0.0))
		var half := _half(at, middle)
		var on_island: bool = at <= off + 0.001
		var sides: Array = []
		for side: float in [-1.0, 1.0]:
			# Each bank swells and thins on its own.
			var wide := 1.0 if at <= joint + 0.001 else 1.05 + 0.4 * sin(at * 2.1 + side * 1.9) + 0.15 * sin(at * 4.7 + side)
			var points: Array = []
			for k in range(BANK.size()):
				var out: float = BANK[k][0]
				var up: float = BANK[k][1]
				if k < 4 and k > 0: up = lerpf(-0.03, up, round_off)
				if out > 0.0: out *= lerpf(0.35, 1.0, round_off) * wide
				if k == 0 and on_island: up = site.floor - level - 0.01
				points.append(_v((here[0] as Vector2) + across * side * (half + out), level + up))
			sides.append(points)
		rows.append({"d": at, "p": here[0], "across": across, "half": half, "sides": sides})
	# The outer bank takes every cut; the inner one and the underside every other
	# one in the bend. The path turns right, so side -1 is the outer one.
	var coarse: Array = []
	for i in range(rows.size()):
		var bending: bool = float(rows[i].d) > from and float(rows[i].d) < to
		if not bending or i == rows.size() - 1 or i % 2 == 0: coarse.append(rows[i])
	var earth := Color("8c6a4b")
	for s_i in range(2):
		var list: Array = rows if s_i == 0 else coarse
		for i in range(list.size() - 1):
			var one: Dictionary = list[i]
			var two: Dictionary = list[i + 1]
			var looks: Array = [site.rim, site.cap, site.cap, site.rim] if float(two.d) <= joint + 0.001 else [earth, Color("566c37"), Color("66803f"), Color("66803f")]
			for k in range(BANK.size() - 1):
				_quad(solid, one.sides[s_i][k], two.sides[s_i][k], one.sides[s_i][k + 1], two.sides[s_i][k + 1], looks[k])
	var shades: Array = [Color("8c6a4b"), Color("6f5440"), Color("6f5440"), Color("8c6a4b")]
	var keels: Array = []
	for row: Dictionary in coarse:
		if float(row.d) < off - 0.001: continue
		var share := clampf((float(row.d) - off) / maxf(run - off, 0.1), 0.0, 1.0)
		var deep := lerpf(1.1, 0.8, share) * (1.0 + 0.22 * sin(float(row.d) * 3.3)) if share < 0.999 else 0.55
		var left: Vector3 = row.sides[0][0]
		var right: Vector3 = row.sides[1][0]
		var under := _v(row.p, level - deep)
		var reach: Vector3 = (right - left) * 0.5
		var drop := Vector3.DOWN * (deep * 0.55 - 0.26)
		keels.append([left, left + reach * 0.12 + drop, under + reach * 0.15 * sin(float(row.d) * 2.0), right - reach * 0.12 + drop, right])
	for i in range(keels.size() - 1):
		for k in range(4):
			_quad(solid, keels[i][k], keels[i + 1][k], keels[i][k + 1], keels[i + 1][k + 1], shades[k])
	for k in range(1, 4): _tri(solid, keels.back()[0], keels.back()[k], keels.back()[k + 1], Color("7d5d42"))
	# Both bank ends closed.
	for s_i in range(2):
		var tip: Array = rows.back().sides[s_i]
		for k in range(1, BANK.size() - 1): _tri(solid, tip[0], tip[k], tip[k + 1], earth)
	var last: Dictionary = rows.back()
	var forward: Vector2 = _at(line, run)[1]
	var across_end: Vector2 = last.across
	var lip_half: float = last.half
	# Rocks in the water's edge, each with its own lick of foam.
	var rocks: Array = [[joint + 0.55, 1.0, 0.15], [middle + 0.5, -1.0, 0.17], [run - 1.0, 1.0, 0.13]]
	for rock: Array in rocks:
		var here := _at(line, rock[0])
		var n: Vector2 = (here[1] as Vector2).rotated(PI * 0.5) * float(rock[1])
		var half := _half(rock[0], middle)
		_stone(solid, _v(here[0] + n * (half + 0.01), level + 0.05), rock[2], Color("b7ae96"))
		_stone(solid, _v(here[0] + n * (half + 0.07) + (here[1] as Vector2) * 0.11, level + 0.08), float(rock[2]) * 0.6, Color("8e8a7c"))
	for rock: Array in [[1.0, 0.1, 0.19], [-1.0, 0.1, 0.17]]:
		_stone(solid, _v((last.p as Vector2) + across_end * float(rock[0]) * (lip_half + 0.06) - forward * float(rock[1]), level + 0.02), rock[2], Color("a89f89"))
	_spring(piece, solid, site, level, line, corners, updates)
	# The water: down the run, then on over the lip in one sheet, curving as it
	# goes and fading only low down. [left, right, along, alpha]
	var sheet_rows: Array = []
	var wet: Array[Rect2] = []
	for row: Dictionary in rows:
		var w: Vector2 = row.across * (float(row.half) + 0.01)
		sheet_rows.append([_v((row.p as Vector2) - w, level), _v((row.p as Vector2) + w, level), row.d, 1.0])
	var along := run
	var before := _v(last.p, level)
	for u: float in [0.07, 0.14, 0.22, 0.32, 0.45, 0.6, 0.72, 0.86, 1.0]:
		var centre := _v((last.p as Vector2) + forward * (0.04 + 0.7 * u), level - 3.8 * u * u)
		along += before.distance_to(centre)
		before = centre
		var w := _v(across_end * (lip_half + 0.01) * lerpf(1.0, 0.82, u), 0.0)
		sheet_rows.append([centre - w, centre + w, along, 1.0 - smoothstep(0.68, 1.0, u)])
	var z_dense := 0.0
	while z_dense < run + 0.8:
		var p: Vector2 = _at(line, minf(z_dense, run))[0] + forward * maxf(z_dense - run, 0.0)
		var half := _half(minf(z_dense, run), middle) + 0.04
		var z := -half
		while z < half:
			var x := sqrt(maxf(half * half - z * z, 0.0))
			wet.append(Rect2(p.x - x, p.y + z, x * 2.0, 0.04))
			z += 0.04
		z_dense += 0.08
	var sheet := SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(sheet_rows.size() - 1):
		for v: Array in [[i, 0], [i + 1, 0], [i, 1], [i + 1, 0], [i + 1, 1], [i, 1]]:
			var row: Array = sheet_rows[v[0]]
			var point: Vector3 = row[v[1]]
			var half: float = (row[0] as Vector3).distance_to(row[1]) * 0.5
			sheet.set_normal(Vector3.UP)
			sheet.set_color(Color(1, 1, 1, row[3]))
			sheet.set_uv(Vector2(row[2], half if v[1] == 1 else -half))
			sheet.add_vertex(point)
	var node := MeshInstance3D.new()
	node.mesh = sheet.commit()
	piece.add_child(node)
	var water := _water(world, node, site, level, wet)
	water.set_shader_parameter("stream_length", along)
	piece.set_meta("water", water)
	var splash: Vector2 = corners[0] + _at(line, 0.0)[1] * 0.26
	water.set_shader_parameter("rings", PackedVector4Array([Vector4(splash.x, splash.y, 0.0, 0.5)]))
	water.set_shader_parameter("ring_count", 1)
	# Foam only at the rocks, round the outside of the bend and at the lip.
	var foam: RefCounted = WaterlineFoam.build(node, "StreamFoam")
	var cut := func(start: float, side: float, length: float, share: float) -> void:
		var a_at := _at(line, start)
		var b_at := _at(line, start + length)
		var a: Vector2 = (a_at[0] as Vector2) + (a_at[1] as Vector2).rotated(PI * 0.5) * side * (_half(start, middle) - 0.03)
		var b: Vector2 = (b_at[0] as Vector2) + (b_at[1] as Vector2).rotated(PI * 0.5) * side * (_half(start + length, middle) - 0.03)
		foam.line(_v((a + b) * 0.5, level + WaterlineFoam.FOAM_LIFT), a.distance_to(b), share, 0.0, atan2(-(b - a).y, (b - a).x))
	for rock: Array in rocks: cut.call(float(rock[0]) - 0.11, rock[1], 0.22, 0.7)
	var bank := from + 0.25
	while bank < to - 0.25:
		cut.call(bank, -1.0, 0.17, 0.55)
		bank += 0.42
	for k in range(4):
		var q: Vector2 = (last.p as Vector2) + across_end * lip_half * (k - 1.5) * 0.52 + forward * (0.02 + 0.03 * (k % 2))
		foam.line(_v(q, level + WaterlineFoam.FOAM_LIFT), lip_half * 0.4, 0.7, 0.0, atan2(-across_end.y, across_end.x))
	foam.commit()
	_greenery(piece, level, line, middle, run)
	updates.append(func(t: float, _w: ShaderMaterial) -> void:
		water.set_shader_parameter("clock", t)
		foam.set_clock(t))
	return run

## Sleeping Lighthouse's own flowers and grass tufts on the banks:
## [along, side, size, flowers].
static func _greenery(piece: Node3D, level: float, line: Array, middle: float, run: float) -> void:
	for one: Array in [[middle - 0.7, -1.0, 0.5, true], [middle + 1.25, -1.0, 1.6, false], [run - 1.5, -1.0, 1.3, false]]:
		var here := _at(line, one[0])
		var n: Vector2 = (here[1] as Vector2).rotated(PI * 0.5) * float(one[1])
		var root := Node3D.new()
		root.position = _v(here[0] + n * (_half(one[0], middle) + 0.13), level + 0.09)
		piece.add_child(root)
		if one[3]: Props._flowers(root, one[2], {"at": [one[0] * 100.0, 0]})
		else: Props._tuft(root, one[2])

## The spring at the head: a block with a pipe pouring over the water.
static func _spring(piece: Node3D, solid: SurfaceTool, site: Dictionary, level: float, line: Array, corners: Array, updates: Array[Callable]) -> void:
	# The spring: a block at the head with a pipe over the water.
	var head: Vector2 = _at(line, 0.0)[1]
	var back: Vector2 = corners[0] - head * 0.14
	var wide: Vector2 = head.rotated(PI * 0.5) * (HALF + 0.19)
	var block: Array = []
	for y: float in [float(site.floor), level + 0.34]:
		for q: Vector2 in [back - head * 0.14 - wide, back + head * 0.14 - wide, back - head * 0.14 + wide, back + head * 0.14 + wide]:
			block.append(_v(q, y))
	_quad(solid, block[4], block[5], block[6], block[7], site.cap)
	for f: Array in [[0, 1, 4, 5], [2, 3, 6, 7], [0, 2, 4, 6], [1, 3, 5, 7]]:
		_quad(solid, block[f[0]], block[f[1]], block[f[2]], block[f[3]], site.rim)
	var mouth: Vector2 = corners[0] + head * 0.22
	var side: Vector2 = head.rotated(PI * 0.5)
	for k in range(8):
		var a := TAU * k / 8.0
		var b := TAU * (k + 1) / 8.0
		var ra := _v(side * cos(a) * 0.11, sin(a) * 0.11)
		var rb := _v(side * cos(b) * 0.11, sin(b) * 0.11)
		var from := _v(back + head * 0.1, level + 0.26)
		var to := _v(mouth, level + 0.26)
		_quad(solid, from + ra, to + ra, from + rb, to + rb, Color("b57a4c"))
		_tri(solid, to, to + rb, to + ra, Color("3c2c24"))
	# The pour from the pipe: a short tongue of the same water.
	var pour := SurfaceTool.new()
	pour.begin(Mesh.PRIMITIVE_TRIANGLES)
	var drops: Array = []
	for u: float in [0.0, 0.35, 0.7, 1.0]:
		drops.append([_v(mouth + head * 0.12 * u, level + 0.24 - 0.23 * u * u), _v(side * 0.075, 0.0)])
	for i in range(3):
		_quad(pour, drops[i][0] - drops[i][1], drops[i + 1][0] - drops[i + 1][1], drops[i][0] + drops[i][1], drops[i + 1][0] + drops[i + 1][1], Color.WHITE)
	var node := MeshInstance3D.new()
	node.mesh = pour.commit()
	var clear := StandardMaterial3D.new()
	clear.albedo_color = Color(0.68, 0.86, 0.86, 0.85)
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = clear
	piece.add_child(node)

## Turn of the Tide's harbour water (content/water/turn_of_the_tide_v3.gd).
static func _water(world: Node3D, sheet: MeshInstance3D, site: Dictionary, level: float, wet: Array[Rect2]) -> ShaderMaterial:
	var look := WaterLook.new(world)
	look.start({})
	look.dress("stream", {"color": site.water, "bed": level - 1.7, "floor": false}, sheet, [])
	look.show_level("stream", level)
	var water := sheet.material_override as ShaderMaterial
	var map: Dictionary = WaterLook._edge_map(WaterLook._map_rect(wet), wet, [], [])
	water.set_shader_parameter("edges", map.texture)
	water.set_shader_parameter("edge_rect", map.rect)
	water.set_shader_parameter("stream", SPEED)
	water.set_shader_parameter("ring_count", 0)
	water.set_shader_parameter("sparkles", 0.0)
	return water
