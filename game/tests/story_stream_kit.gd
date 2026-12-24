extends RefCounted
## Concept only (never landed): the one stream piece the pink pipsport floats
## on, sized from its path, in Turn of the Tide's water. SITES is all a level
## gives: its floor, its colours and where the water runs.

const Primitives = preload("res://presentation/kit/primitives.gd")
const WaterLook = preload("res://presentation/kit/water_look.gd")
const WaterlineFoam = preload("res://presentation/kit/waterline_foam.gd")
const FallsWater := preload("res://presentation/kit/falls_water.gdshader")
const CarriedItem = preload("res://presentation/kit/pieces/carried_item.gd")

const SPEED := 0.4
const RADIUS := 2.2
const HALF := 0.4
## Out from the water's edge and up from the water: one bank, outside to bed.
const BANK := [[0.22, -0.26], [0.22, 0.02], [0.15, 0.11], [0.03, 0.09], [-0.03, -0.14]]

## floor: the island's top (m); edge: the island's right side (m), the water
## leaves it there; a: the run's corners, spring first; b: the pool's middle.
const SITES := {
	"conservatory": {"floor": 1.6, "edge": 6.72, "water": Color(0.19, 0.46, 0.56, 0.97),
		"rim": Color("b8684a"), "cap": Color("d68c62"),
		"a": [[6.25, -3.55], [11.4, -3.55], [11.4, -1.05]], "b": [6.08, -3.65]},
	"well": {"floor": 1.6, "edge": 23.36, "water": Color(0.21, 0.35, 0.45, 0.97),
		"rim": Color("908a80"), "cap": Color("b5ad9e"),
		"a": [[22.95, -0.55], [26.6, -0.55], [26.6, 1.95]], "b": [22.85, -0.5]},
}

class Ticker extends Node3D:
	var tick: Callable
	var world: Node3D
	func _process(_delta: float) -> void:
		var now: Variant = world.get("time")
		tick.call(float(now) if now != null else 0.0)

static func build(world: Node3D, holder: Node3D, key: String, option: String) -> void:
	var site: Dictionary = SITES["conservatory" if key.begins_with("conservatory") else "well"]
	var piece := Ticker.new()
	piece.world = world
	piece.process_mode = Node.PROCESS_MODE_ALWAYS
	holder.add_child(piece)
	var solid := SurfaceTool.new()
	solid.begin(Mesh.PRIMITIVE_TRIANGLES)
	var level: float = site.floor + 0.17  # over the glasshouse side rib (15 cm), so it runs under the water
	var book: RefCounted = CarriedItem.build("pipsport", Vector3.ZERO, piece)
	book.root.scale = Vector3.ONE * 1.75
	_pink(book.root)
	# It floats and moves: no floor shadow left behind where it was built.
	CarriedItem.ContactShadows.set_off(book.root, true)
	var updates: Array[Callable] = []
	if option == "a":
		var path: Array = []
		for p: Array in site.a: path.append(Vector2(p[0], p[1]))
		var run := _channel(world, piece, solid, site, level, path, true, updates)
		var line := _dense(path)
		updates.append(func(t: float, water: ShaderMaterial) -> void:
			var d := 1.0 + fposmod(1.3 + t * SPEED, run - 1.6)
			var here := _at(line, d)
			book.root.position = Vector3(here[0].x, level + 0.07, here[0].y)
			book.root.rotation = Vector3(0.5, -0.35 + 0.18 * sin(t * 1.3), 0.06 * sin(t * 2.0))
			water.set_shader_parameter("wake", Vector3(d, 0.0, 1.0)))
	else:
		var centre := Vector2(site.b[0], site.b[1])
		var out: float = site.edge + 0.16
		var water := _pool(world, piece, solid, site, level, centre, updates)
		updates.append(func(t: float, _unused: ShaderMaterial) -> void:
			var a := 2.3 + t * SPEED / 0.27
			book.root.position = Vector3(centre.x + cos(a) * 0.19, level + 0.07, centre.y + sin(a) * 0.19)
			book.root.rotation = Vector3(0.5, -0.35 + 0.25 * sin(a), 0.0)
			water.set_shader_parameter("wake", Vector3(book.root.position.x, book.root.position.z, 0.9)))
		_channel(world, piece, solid, site, level, [centre + Vector2(0.44, 0), Vector2(out, centre.y)], false, updates, 0.19)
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
		if book.root.is_ancestor_of(node) or node == book.root: continue
		if node is MeshInstance3D: triangles += (node as MeshInstance3D).mesh.get_faces().size() / 3
		elif node is MultiMeshInstance3D: triangles += (node as MultiMeshInstance3D).multimesh.instance_count * 2
	print("KIT stream %s %s triangles=%d" % [key, option, triangles])

static func _pink(root: Node) -> void:
	load("res://tests/story_places_kit.gd")._pink(root)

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

## The channel: banks, bed, the earth under whatever hangs off the island, the
## water with its foam, and the fall off the far end. Returns its length.
static func _channel(world: Node3D, piece: Node3D, solid: SurfaceTool, site: Dictionary, level: float, corners: Array, sprung: bool, updates: Array[Callable], half: float = HALF) -> float:
	var line := _dense(corners)
	var run := _length(line)
	var off := 0.0
	while off < run and _at(line, off)[0].x < site.edge: off += 0.02
	var joint := maxf(minf(off + (0.4 if sprung else 0.0), run - 0.6), 0.0)
	var cuts: Array = [0.0, off, joint]
	var d := joint + 0.4
	while d < run - 0.55:
		cuts.append(d)
		d += 0.6
	for t: float in [0.5, 0.3, 0.14, 0.0]: cuts.append(maxf(run - t, off))
	cuts.sort()
	var rows: Array = []
	for at: float in cuts:
		if not rows.is_empty() and at - float(rows.back().d) < 0.03: continue
		var here := _at(line, at)
		var across: Vector2 = (here[1] as Vector2).rotated(PI * 0.5)
		var t := clampf((at - (run - 0.5)) / 0.5, 0.0, 1.0)
		var round_off := sqrt(maxf(1.0 - t * t, 0.0))
		var on_island: bool = at <= off + 0.001
		var sides: Array = []
		for side: float in [-1.0, 1.0]:
			var points: Array = []
			for k in range(BANK.size()):
				var out: float = BANK[k][0]
				var up: float = BANK[k][1]
				if k < 4 and k > 0: up = lerpf(-0.03, up, round_off)
				if out > 0.0: out *= lerpf(0.35, 1.0, round_off) * (1.0 if sprung else 0.5)
				if k == 0 and on_island: up = site.floor - level - 0.01
				points.append(_v((here[0] as Vector2) + across * side * (half + out), level + up))
			sides.append(points)
		rows.append({"d": at, "p": here[0], "across": across, "sides": sides, "bend": absf((here[1] as Vector2).x) < 0.995 and absf((here[1] as Vector2).y) < 0.995})
	var earth := Color("8c6a4b")
	for i in range(rows.size() - 1):
		var one: Dictionary = rows[i]
		var two: Dictionary = rows[i + 1]
		var island: bool = not sprung or float(two.d) <= joint + 0.001
		var sand := Color("66803f")
		var looks: Array = [site.rim, site.cap, site.cap, site.rim] if island else [earth, Color("566c37"), Color("66803f"), sand]
		for s in range(2):
			for k in range(BANK.size() - 1):
				_quad(solid, one.sides[s][k], two.sides[s][k], one.sides[s][k + 1], two.sides[s][k + 1], looks[k])
		_quad(solid, one.sides[0][4], two.sides[0][4], one.sides[1][4], two.sides[1][4], Color("4d5a4e"))
		if float(two.d) <= off + 0.001: continue
		var keels: Array = []
		for row: Dictionary in [one, two]:
			var share := clampf((float(row.d) - off) / maxf(run - off, 0.1), 0.0, 1.0)
			var deep := lerpf(1.15, 0.85, share) if share < 0.999 else 0.6
			var mid: Vector2 = row.p
			var left: Vector3 = row.sides[0][0]
			var right: Vector3 = row.sides[1][0]
			var under := _v(mid, level - deep)
			var reach: Vector3 = (right - left) * 0.5
			var drop := Vector3.DOWN * (deep * 0.55 - 0.26)
			keels.append([left, left + reach * 0.08 + drop, under - reach * 0.5 + Vector3.UP * 0.08, under, under + reach * 0.5 + Vector3.UP * 0.08, right - reach * 0.08 + drop, right])
		var shades: Array = [Color("8c6a4b"), Color("6f5440"), Color("5f4938"), Color("5f4938"), Color("6f5440"), Color("8c6a4b")]
		for k in range(6):
			_quad(solid, keels[0][k], keels[1][k], keels[0][k + 1], keels[1][k + 1], shades[k])
		if i == rows.size() - 2:
			for k in range(1, 6): _tri(solid, keels[1][0], keels[1][k], keels[1][k + 1], Color("7d5d42"))
	# Both bank ends closed, rounded by the rows before them.
	for s in range(2):
		var tip: Array = rows.back().sides[s]
		for k in range(1, BANK.size() - 1): _tri(solid, tip[0], tip[k], tip[k + 1], earth)
	# Where an underside starts, it meets the island's side.
	var last: Dictionary = rows.back()
	var forward: Vector2 = _at(line, run)[1]
	var across_end: Vector2 = last.across
	if sprung:
		for at: float in [1.1, 2.9, 4.3]:
			if at > run - 0.7: continue
			var here := _at(line, maxf(at, off + 0.2))
			var n: Vector2 = (here[1] as Vector2).rotated(PI * 0.5) * (1.0 if fposmod(at, 2.0) < 1.0 else -1.0)
			_stone(solid, _v(here[0] + n * (half + 0.11), level + 0.11), 0.13, Color("b7ae96"))
			_stone(solid, _v(here[0] + n * (half + 0.14) + (here[1] as Vector2) * 0.11, level + 0.1), 0.08, Color("8e8a7c"))
		# The spring: a block at the head with a pipe over the water.
		var head: Vector2 = _at(line, 0.0)[1]
		var back: Vector2 = corners[0] - head * 0.14
		var wide: Vector2 = head.rotated(PI * 0.5) * (half + 0.17)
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
		_fall(piece, _v(mouth - side * 0.09, level + 0.2), _v(mouth + side * 0.09, level + 0.2), head, 0.16, 0.23, updates, 0.03)
	# Two or three rocks at the lip and a thin foam line along it.
	for rock: Array in ([[1.0, 0.1, 0.19], [-1.0, 0.1, 0.17], [-1.0, 0.27, 0.11]] if sprung else [[1.0, 0.06, 0.16], [-1.0, 0.06, 0.15]]):
		_stone(solid, _v((last.p as Vector2) + across_end * float(rock[0]) * (half + 0.06) - forward * float(rock[1]), level + 0.02), float(rock[2]), Color("a89f89") if float(rock[2]) > 0.15 else Color("8e8a7c"))
	var lip: Vector2 = (last.p as Vector2) + forward * 0.15
	# The water, 15 cm past the bed.
	var sheet := SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wet: Array[Rect2] = []
	var strip: Array = []
	for row: Dictionary in rows: strip.append([row.p, row.across, row.d])
	strip.append([lip, across_end, run + 0.15])
	for i in range(strip.size() - 1):
		for v: Array in [[i, -1.0], [i + 1, -1.0], [i, 1.0], [i + 1, -1.0], [i + 1, 1.0], [i, 1.0]]:
			var row: Array = strip[v[0]]
			sheet.set_normal(Vector3.UP)
			sheet.set_uv(Vector2(row[2], float(v[1]) * half))
			sheet.add_vertex(_v((row[0] as Vector2) + (row[1] as Vector2) * float(v[1]) * (half + 0.01), level))
	var z_dense := 0.0
	while z_dense < run + 0.2:
		var p: Vector2 = _at(line, z_dense)[0]
		var z := -half
		while z < half:
			var x := sqrt(maxf(half * half - z * z, 0.0))
			wet.append(Rect2(p.x - x, p.y + z, x * 2.0, 0.04))
			z += 0.04
		z_dense += 0.08
	var node := MeshInstance3D.new()
	node.mesh = sheet.commit()
	piece.add_child(node)
	var water := _water(world, node, site, level, wet)
	water.set_shader_parameter("stream_length", run + 0.15)
	if sprung: piece.set_meta("water", water)
	# The shared foam, a short cut every 20 cm down each bank.
	var foam: RefCounted = WaterlineFoam.build(node, "StreamFoam")
	for side: float in [-1.0, 1.0]:
		var at := 0.25 if sprung else 0.0
		while at < run - 0.1:
			var one := _at(line, at)
			var two := _at(line, at + 0.2)
			var a: Vector2 = (one[0] as Vector2) + (one[1] as Vector2).rotated(PI * 0.5) * side * (half - 0.015)
			var b: Vector2 = (two[0] as Vector2) + (two[1] as Vector2).rotated(PI * 0.5) * side * (half - 0.015)
			foam.line(_v((a + b) * 0.5, level + WaterlineFoam.FOAM_LIFT), a.distance_to(b), 0.8, 0.0, atan2(-(b - a).y, (b - a).x))
			at += 0.2
	# Broken foam where it tips over, and where the spring lands.
	for k in range(5):
		var q := lip + across_end * half * (k - 2) * 0.38 - forward * (0.03 + 0.03 * (k % 2))
		foam.line(_v(q, level + WaterlineFoam.FOAM_LIFT), half * 0.55, 1.0, 0.0, atan2(-across_end.y, across_end.x))
	if sprung:
		var splash: Vector2 = corners[0] + _at(line, 0.0)[1] * 0.26
		water.set_shader_parameter("rings", PackedVector4Array([Vector4(splash.x, splash.y, 0.0, 0.6)]))
		water.set_shader_parameter("ring_count", 1)
	foam.commit()
	var fall_half := across_end * (half - 0.02)
	_fall(piece, _v(lip - fall_half, level), _v(lip + fall_half, level), forward, 0.32, 1.7, updates)
	updates.append(func(t: float, _w: ShaderMaterial) -> void:
		water.set_shader_parameter("clock", t)
		foam.set_clock(t))
	return run

## The spring pool: a round brick or stone rim, open toward the spill.
static func _pool(world: Node3D, piece: Node3D, solid: SurfaceTool, site: Dictionary, level: float, centre: Vector2, updates: Array[Callable]) -> ShaderMaterial:
	var radius := 0.47
	var sides := 16
	for k in range(sides):
		var a := TAU * (k - 0.5) / sides
		var b := TAU * (k + 0.5) / sides
		var one := Vector2(cos(a), sin(a))
		var two := Vector2(cos(b), sin(b))
		var ring: Array = [[radius + 0.16, float(site.floor)], [radius + 0.14, level + 0.1], [radius + 0.02, level + 0.1], [radius - 0.01, level - 0.08]]
		if k != 0 and k != 1 and k != sides - 1:
			for j in range(3):
				var color: Color = [site.rim, site.cap, site.rim][j]
				_quad(solid, _v(centre + one * float(ring[j][0]), ring[j][1]), _v(centre + two * float(ring[j][0]), ring[j][1]),
					_v(centre + one * float(ring[j + 1][0]), ring[j + 1][1]), _v(centre + two * float(ring[j + 1][0]), ring[j + 1][1]), color if k % 2 == 0 else color.darkened(0.07))
	for stone: Array in [[-2.3, 0.19], [-2.0, 0.12], [1.9, 0.14]]:
		_stone(solid, _v(centre + Vector2.from_angle(stone[0]) * (radius + 0.09), level + 0.13), float(stone[1]), Color("a89f89"))
	var sheet := SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(sides):
		for p: Vector2 in [centre, centre + Vector2.from_angle(TAU * k / sides) * radius, centre + Vector2.from_angle(TAU * (k + 1) / sides) * radius]:
			sheet.set_normal(Vector3.UP)
			sheet.set_uv(Vector2.ZERO)
			sheet.add_vertex(_v(p, level - 0.002))
	var wet: Array[Rect2] = []
	var z := -radius
	while z < radius:
		var x := sqrt(maxf(radius * radius - z * z, 0.0))
		wet.append(Rect2(centre.x - x, centre.y + z, x * 2.0, 0.04))
		z += 0.04
	wet.append(Rect2(centre.x, centre.y - 0.2, 1.0, 0.4))
	var node := MeshInstance3D.new()
	node.mesh = sheet.commit()
	piece.add_child(node)
	var water := _water(world, node, site, level, wet)
	water.set_shader_parameter("depth_m", 0.75)
	# The spring welling up at the back, in the water's own rings.
	var well := centre + Vector2(-0.2, -0.12)
	water.set_shader_parameter("rings", PackedVector4Array([Vector4(well.x, well.y, 0.0, 0.45)]))
	water.set_shader_parameter("ring_count", 1)
	water.set_shader_parameter("pool", Vector4(centre.x, centre.y, radius, 1.0))
	piece.set_meta("water", water)
	updates.append(func(t: float, _w: ShaderMaterial) -> void:
		water.set_shader_parameter("clock", t))
	return water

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
	return water

## The Falls' running water over a lip, at full strength from the first
## centimetre (the shader fades in over its first 0.8 m, so UV starts there).
static func _fall(piece: Node3D, left: Vector3, right: Vector3, forward: Vector2, reach: float, drop: float, updates: Array[Callable], soft: float = 0.18) -> void:
	var lip := (left + right) * 0.5
	var width := left.distance_to(right)
	var half := (right - left) * 0.5
	var rows: Array = []
	var along := 0.8
	var last := lip
	for i in range(9):
		var t := i / 8.0
		var centre := lip + _v(forward, 0.0) * reach * sqrt(t) + Vector3.DOWN * drop * t * t
		along += last.distance_to(centre)
		last = centre
		var span := half * lerpf(1.0, 0.6, t)
		rows.append([centre - span, centre + span, along, clampf(t * 3.0, 0.0, 1.0)])
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(8):
		for v: Array in [[i, 0], [i + 1, 0], [i, 1], [i + 1, 0], [i + 1, 1], [i, 1]]:
			var row: Array = rows[v[0]]
			shape.set_color(Color(1.0, row[3], 1.0, 1.0))
			shape.set_uv(Vector2(v[1], row[2]))
			shape.set_uv2(Vector2(width, along))
			shape.set_normal(Vector3.UP)
			shape.add_vertex(row[v[1]])
	var node := MeshInstance3D.new()
	node.mesh = shape.commit()
	var material := ShaderMaterial.new()
	material.shader = FallsWater
	material.set_shader_parameter("edge_reach", soft)
	material.set_shader_parameter("water_color", Color(0.45, 0.68, 0.71, 1.0))
	node.material_override = material
	piece.add_child(node)
	updates.append(func(t: float, _w: ShaderMaterial) -> void:
		material.set_shader_parameter("clock", t))
