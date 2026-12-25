extends RefCounted
## Concept only (never landed): the one stream the pink pipsport floats on. The
## water is Turn of the Tide's own (kit/water_look.gd, the harbour's tint), the
## pour and the fall are The Falls' own (kit/falls_water.gdshader), the book is the
## game's own pipsport. Both levels share PATH and every line here; SITES gives
## only where it stands and what its banks and rock are made of.

const Primitives = preload("res://presentation/kit/primitives.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const WaterLook = preload("res://presentation/kit/water_look.gd")
const Tide = preload("res://content/water/turn_of_the_tide_v3.gd")
const Looks = preload("res://content/water/looks.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Props = preload("res://presentation/kit/props.gd")
const Surfaces = preload("res://presentation/kit/surfaces.gd")
const CarriedItem = preload("res://presentation/kit/pieces/carried_item.gd")
const WellScenery = preload("res://presentation/wishing_well_scenery.gd")

## The run on the plan from the spring (m), and half the water's width along it
## [share of the run, m]: narrow at the pipe, a pool in the bend, narrow at the lip.
const PATH := [Vector2(0, 0), Vector2(1.4, 0), Vector2(2.9, 0.05), Vector2(4.3, 0.65), Vector2(5.2, 1.75), Vector2(5.4, 2.5)]
const WIDTHS := [[0.0, 0.36], [0.2, 0.38], [0.5, 0.82], [0.8, 0.5], [1.0, 0.43]]
const STEP := 0.52
const LIFT := 0.17  # water over the floor: it clears the glasshouse's side rib (15 cm)
## The book: the game's pipsport, only its size and pose are this kit's.
const BOOK_SIZE := 3.2
const PINK := Color("e2779c")
const LOOP := 12.0
const FALL_TIME := 1.0
const BED := Color("26343c")  # dark under the water, as Turn of the Tide's deep harbour reads
const EMPTY := 0.7  # the water runs on alone before the book comes up again
const BOOK_FROM := 0.8
const ARC := 1.9  # the fall drops ARC times the square of how far out it is

static func _tile() -> Dictionary: return Surfaces.STYLES["tile"]

## bank: "edging" (a planter's two rims round soil) or "blocks" (cut stones).
## rock: [m under the floor, share of the width, colour] bands; deep: how far the
## last band goes down at the island and at the lip, and its share of the width;
## tuck: how far back under the island each metre of depth starts.
static func _site(key: String) -> Dictionary:
	if key.begins_with("conservatory"):
		return {"floor": 1.6, "edge": 6.72, "spring": Vector2(6.25, -3.55), "bank": "edging",
			"rim": Color("b97b5a"), "top": Color("6b5240"),
			"rock": [[0.30, 0.97, Color("b07a55")], [0.95, 0.90, Color("b49a76").darkened(0.12)]],
			"deep": [1.75, 1.4, 0.52, Color("b49a76").darkened(0.2)], "tuck": 1.1}
	return {"floor": 1.6, "edge": 23.36, "spring": Vector2(22.95, -0.55), "bank": "blocks",
		"rim": WellScenery.STONE_LIGHT, "top": WellScenery.STONE_LIGHT.lightened(0.12),
		"rock": [[0.44, 0.98, WellScenery.STONE], [0.465, 0.98, WellScenery.STONE_DARK], [0.84, 0.95, WellScenery.STONE], [0.865, 0.95, WellScenery.STONE_DARK]],
		"deep": [3.05, 1.35, 0.72, WellScenery.STONE], "tuck": 0.2}

class Ticker extends Node3D:
	var tick: Callable
	var world: Node3D
	var held := -1.0
	func _process(_delta: float) -> void:
		var now: Variant = world.get("time")
		tick.call(held if held >= 0.0 else float(now) if now != null else 0.0)

## `held`: the second of the loop a still shows; under 0 the world's own clock.
static func build(world: Node3D, holder: Node3D, key: String, held: float = -1.0) -> void:
	var site := _site(key)
	var piece := Ticker.new()
	piece.world = world
	piece.held = held
	piece.process_mode = Node.PROCESS_MODE_ALWAYS
	holder.add_child(piece)
	var level: float = site.floor + LIFT
	var line := _dense(site.spring)
	var run := _length(line)
	var rows := _rows(line, run, level, site)
	var solid := SurfaceTool.new()
	solid.begin(Mesh.PRIMITIVE_TRIANGLES)
	_bed(solid, rows, level)
	if site.bank == "blocks": _blocks(solid, rows, level, site)
	else: _edging(solid, rows, level, site)
	_rock(solid, rows, line, run, level, site)
	_spring(solid, line, level, site)
	var mesh := MeshInstance3D.new()
	mesh.mesh = solid.commit()
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.95
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = paint
	piece.add_child(mesh)
	_dressing(piece, line, run, level, site)
	var water := _water(world, piece, rows, line, run, level)
	var falls := _falls(piece, line, run, level)
	var marks := _marks(piece)
	var book := _booklet(piece)
	piece.tick = func(t: float) -> void:
		water.set_shader_parameter("clock", 20.0 + t)
		falls.set_shader_parameter("clock", 20.0 + t)
		_float_marks(marks, line, run, level, t)
		var at := _float_book(book, line, run, level, fposmod(t, LOOP))
		var splash: Vector2 = _at(line, 0.36)[0]
		water.set_shader_parameter("rings", PackedVector4Array([Vector4(at.x, at.y, 0.0, at.z), Vector4(splash.x, splash.y, 0.4, 0.45)]))
	piece.tick.call(maxf(held, 0.0))
	var triangles := 0
	for node: Node in piece.find_children("*", "GeometryInstance3D", true, false):
		if node is MeshInstance3D: triangles += (node as MeshInstance3D).mesh.get_faces().size() / 3
		elif node is MultiMeshInstance3D: triangles += (node as MultiMeshInstance3D).multimesh.instance_count * 2
	print("KIT stream %s triangles=%d run=%.2f solid=%d" % [key, triangles, run, mesh.mesh.get_faces().size() / 3])

# --- the run ---

## PATH from `spring`, rounded (Catmull-Rom), a point every few centimetres.
static func _dense(spring: Vector2) -> Array:
	var points: Array = []
	for i in range(PATH.size() - 1):
		var a: Vector2 = PATH[maxi(i - 1, 0)]
		var d: Vector2 = PATH[mini(i + 2, PATH.size() - 1)]
		for k in range(12): points.append(spring + (PATH[i] as Vector2).cubic_interpolate(PATH[i + 1], a, d, k / 12.0))
	points.append(spring + PATH.back())
	return points

## [point, direction] at `d` metres along; straight on past the end.
static func _at(line: Array, d: float) -> Array:
	for i in range(line.size() - 1):
		var step: float = line[i].distance_to(line[i + 1])
		if step > 0.001 and (d <= step or i == line.size() - 2):
			return [line[i] + (line[i + 1] - line[i]) * (d / step), (line[i + 1] - line[i]) / step]
		d -= step
	return [line.back(), Vector2.RIGHT]

static func _length(line: Array) -> float:
	var total := 0.0
	for i in range(line.size() - 1): total += line[i].distance_to(line[i + 1])
	return total

## Half the water's width `share` along the run, a little uneven away from its ends.
static func _half(share: float) -> float:
	for i in range(WIDTHS.size() - 1):
		if share <= WIDTHS[i + 1][0]:
			var u := smoothstep(float(WIDTHS[i][0]), float(WIDTHS[i + 1][0]), share)
			return lerpf(WIDTHS[i][1], WIDTHS[i + 1][1], u) + 0.03 * sin(share * 31.0) * sin(clampf(share, 0.0, 1.0) * PI)
	return WIDTHS.back()[1]

## Each cut across the run: where, its sides, the banks' widths, and whether it
## stands on the island's floor. Side -1 is the far (outer) bank, +1 the near one.
static func _rows(line: Array, run: float, _level: float, site: Dictionary) -> Array:
	var off := 0.0
	while off < run and _at(line, off)[0].x < site.edge: off += 0.02
	var cuts: Array = [0.0, off]
	var count := roundi((run - off) / STEP)
	for i in range(1, count): cuts.append(off + (run - off) * i / count)
	cuts.append_array([run - 0.2, run])
	var rows: Array = []
	for d: float in cuts:
		var here := _at(line, d)
		var widths: Array = []
		for side: float in [-1.0, 1.0]:
			var wide := 0.27 + 0.10 * sin(d * 1.9 + side * 2.2) + 0.05 * sin(d * 5.1 + side)
			# The far bank swells round the pool; both round off into the lip.
			if side < 0.0: wide += 0.22 * exp(-pow((d / run - 0.6) / 0.16, 2.0))
			widths.append(0.17 if d <= off + 0.001 else maxf(wide, 0.17) * lerpf(0.4, 1.0, sqrt(clampf((run - d) / 0.4, 0.0, 1.0))))
		rows.append({"d": d, "p": here[0], "way": here[1], "across": (here[1] as Vector2).rotated(PI * 0.5), "half": _half(d / run), "wide": widths, "island": d <= off + 0.001, "off": off})
	return rows

## A point on `row`'s side `s` (0 far, 1 near), `out` m past the water's edge.
static func _side(row: Dictionary, s: int, out: float, y: float) -> Vector3:
	return _v((row.p as Vector2) + (row.across as Vector2) * (-1.0 if s == 0 else 1.0) * (float(row.half) + out), y)

# --- what is solid ---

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

## The bed: just under the water where the glasshouse's side rib crosses it, deep
## in the pool, up again at the lip.
static func _bed(solid: SurfaceTool, rows: Array, level: float) -> void:
	var line: Array = []
	for i in range(rows.size()):
		var y := level - (0.012 if i <= 2 else 0.05 if i == rows.size() - 1 else 0.15)
		line.append([_side(rows[i], 0, 0.02, y), _side(rows[i], 1, 0.02, y)])
	for i in range(rows.size() - 1): _quad(solid, line[i][0], line[i + 1][0], line[i][1], line[i + 1][1], BED)

## How far down a bank's outer face goes: to the floor on the island, else just
## over the top of the rock.
static func _skirt(row: Dictionary, level: float, site: Dictionary) -> float:
	return float(site.floor) if row.island else level - 0.24

## A planter's edging: a rim at the water, soil, a rim outside.
static func _edging(solid: SurfaceTool, rows: Array, level: float, site: Dictionary) -> void:
	for s in range(2):
		var lines: Array = []
		for row: Dictionary in rows:
			var wide: float = row.wide[s]
			lines.append([_side(row, s, 0.0, level - 0.15), _side(row, s, 0.0, level + 0.07), _side(row, s, 0.055, level + 0.07),
				_side(row, s, wide - 0.055, level + 0.07), _side(row, s, wide, level + 0.07), _side(row, s, wide, _skirt(row, level, site))])
		var looks: Array = [site.rim, (site.rim as Color).lightened(0.15), site.top, (site.rim as Color).lightened(0.15), site.rim]
		for i in range(rows.size() - 1):
			for k in range(5): _quad(solid, lines[i][k], lines[i + 1][k], lines[i][k + 1], lines[i + 1][k + 1], looks[k])
		var tip: Array = lines.back()
		_quad(solid, tip[0], tip[1], tip[5], tip[4], site.rim)

## Cut stones along the water, no two as wide or as tall.
static func _blocks(solid: SurfaceTool, rows: Array, level: float, site: Dictionary) -> void:
	for s in range(2):
		for i in range(rows.size() - 1):
			var a: Dictionary = rows[i]
			var b: Dictionary = rows[i + 1]
			var way: Vector2 = (b.p - a.p).normalized() * 0.012
			var gap := _v(way, 0.0)
			var top := level + 0.075 + 0.055 * fposmod(sin(i * 12.9 + s * 4.1) * 43.7, 1.0)
			var wide: float = (float(a.wide[s]) + float(b.wide[s])) * 0.5 + 0.05 * sin(i * 2.6 + s)
			var p: Array = [_side(a, s, 0.0, 0.0) + gap, _side(b, s, 0.0, 0.0) - gap, _side(a, s, wide, 0.0) + gap, _side(b, s, wide, 0.0) - gap]
			var up := Vector3.UP * top
			var foot := Vector3.UP * (level - 0.15)
			if i == rows.size() - 2: up = Vector3.UP * (level + 0.05)
			var skirt := Vector3.UP * _skirt(b if not a.island or i > 0 else a, level, site)
			var shade: Color = (site.top as Color).darkened(0.05 * fposmod(i * 0.618 + s * 0.4, 1.0))
			_quad(solid, p[0] + up, p[1] + up, p[2] + up, p[3] + up, shade)
			_quad(solid, p[0] + up, p[1] + up, p[0] + foot, p[1] + foot, site.rim)
			_quad(solid, p[2] + up, p[3] + up, p[2] + skirt, p[3] + skirt, site.rim)
			_quad(solid, p[0] + up, p[2] + up, p[0] + foot, p[2] + skirt, site.rim)
			_quad(solid, p[1] + up, p[3] + up, p[1] + foot, p[3] + skirt, site.rim)

## The rock under it, as deep as the island's own where it leaves it and rising
## to the lip, its front leaning back under the fall.
static func _rock(solid: SurfaceTool, rows: Array, line: Array, run: float, level: float, site: Dictionary) -> void:
	var off: float = rows[0].off
	var coarse: Array = []
	for i in range(1, rows.size()):
		if i % 2 == 1 or i == rows.size() - 1: coarse.append(rows[i])
	var bands: Array = site.rock + [site.deep]
	var rings: Array = []
	for row: Dictionary in coarse:
		var share := clampf((float(row.d) - off) / (run - off), 0.0, 1.0)
		# Clear inside the banks' outer faces, and under the lip clear of the fall.
		var back := _v(-(row.way as Vector2) * (0.16 if row == coarse.back() else 0.0), level - 0.2)
		var ring: Array = [[_side(row, 0, float(row.wide[0]) - TUCKED, 0.0) + back, _side(row, 1, float(row.wide[1]) - TUCKED, 0.0) + back]]
		for k in range(bands.size()):
			var last: bool = k == bands.size() - 1
			var deep: float = lerpf(site.deep[0], site.deep[1], pow(share, 0.8)) if last else float(bands[k][0])
			var keep: float = site.deep[2] if last else float(bands[k][1])
			if site.bank == "edging": deep *= 1.0 + 0.14 * sin(float(row.d) * 3.1 + k)
			# Back under the island at the start, back from the fall at the lip.
			var slide := Vector2.ZERO
			if row == coarse[0]: slide = -(row.way as Vector2) * deep * float(site.tuck)
			elif row == coarse.back(): slide = -(row.way as Vector2) * (0.16 + deep * 0.3)
			var pair: Array = []
			for s in range(2):
				var reach: float = (float(row.half) + float(row.wide[s]) - TUCKED) * keep
				pair.append(_v((row.p as Vector2) + (row.across as Vector2) * (-1.0 if s == 0 else 1.0) * reach + slide, float(site.floor) - deep))
			ring.append(pair)
		rings.append(ring)
	for i in range(rings.size() - 1):
		for k in range(bands.size()):
			var look: Color = bands[k][3] if k == bands.size() - 1 else bands[k][2]
			if site.bank == "edging": look = look.lightened(0.04 * float((i + k) % 3))
			for s in range(2): _quad(solid, rings[i][k][s], rings[i + 1][k][s], rings[i][k + 1][s], rings[i + 1][k + 1][s], look)
		_quad(solid, rings[i].back()[0], rings[i + 1].back()[0], rings[i].back()[1], rings[i + 1].back()[1], (site.deep[3] as Color).darkened(0.25))
	var front: Array = rings.back()
	var end: Dictionary = rows.back()
	_quad(solid, _side(end, 0, 0.02, level - 0.05), _side(end, 1, 0.02, level - 0.05), front[0][0], front[0][1], BED)
	for k in range(bands.size()):
		_quad(solid, front[k][0], front[k][1], front[k + 1][0], front[k + 1][1], ((bands[k][3] if k == bands.size() - 1 else bands[k][2]) as Color).darkened(0.4))  # wet

## The spring: a block at the head and a wide pipe out of it.
static func _spring(solid: SurfaceTool, line: Array, level: float, site: Dictionary) -> void:
	var head: Vector2 = _at(line, 0.0)[1]
	var side := head.rotated(PI * 0.5)
	var at: Vector2 = line[0]
	var wide := side * (_half(0.0) + 0.21)
	var plan: Array = [at - head * 0.32 - wide, at - wide, at - head * 0.32 + wide, at + wide]
	var top := level + 0.56
	_quad(solid, _v(plan[0], top), _v(plan[1], top), _v(plan[2], top), _v(plan[3], top), (site.top if site.bank == "blocks" else (site.rim as Color).lightened(0.15)))
	for f: Array in [[0, 1], [2, 3], [0, 2], [1, 3]]:
		_quad(solid, _v(plan[f[0]], top), _v(plan[f[1]], top), _v(plan[f[0]], site.floor), _v(plan[f[1]], site.floor), site.rim)
	var clay := Color("b5673f")
	var middle := level + PIPE_UP
	# [radius, along, radius, along, colour]: barrel, collar's back, collar, rim, inside, the dark.
	for part: Array in [[0.155, 0.0, 0.155, 0.2, clay], [0.155, 0.2, 0.2, 0.2, clay], [0.2, 0.2, 0.2, PIPE_OUT, clay.lightened(0.08)], [0.2, PIPE_OUT, 0.135, PIPE_OUT, clay.lightened(0.16)],
		[0.135, PIPE_OUT, 0.135, 0.08, Color("5a3a2a")], [0.135, 0.08, 0.0, 0.08, Color("33241d")]]:
		for k in range(8):
			var points: Array = []
			for ring: int in [0, 2]:
				for turn: int in [k, k + 1]:
					var a := TAU * turn / 8.0
					points.append(_v(at + head * float(part[ring + 1]) + side * cos(a) * float(part[ring]), middle + sin(a) * float(part[ring])))
			if part[2] == 0.0: _tri(solid, points[0], points[1], points[2], part[4])
			else: _quad(solid, points[0], points[1], points[2], points[3], part[4])

const TUCKED := 0.09  # the rock starts this far inside the banks' outer faces
const PIPE_UP := 0.30
const PIPE_OUT := 0.3

## Few things on the banks: ferns in the planter's soil, the game's grey rocks
## by the lip and in the bend.
static func _dressing(piece: Node3D, line: Array, run: float, level: float, site: Dictionary) -> void:
	var grey := {"stone": Color("7d8079"), "stone_light": Color("a3a59c")}
	var rocks: Array = [[0.93, -1.0, 0.7], [0.36, 1.0, 0.5]] if site.bank == "blocks" else [[0.93, -1.0, 0.7]]
	for one: Array in rocks:
		var node := Props._model(_spot(piece, line, run, level - 0.02, one[0], one[1], -0.06), "wild_bits", "rock", grey, Vector3.ONE * float(one[2]))
		node.rotation.y = float(one[0]) * 9.0
	if site.bank == "blocks": return
	for one: Array in [[0.5, -1.0, 1.0], [0.68, -1.0, 0.85]]:
		Props._fern(_spot(piece, line, run, level + 0.05, one[0], one[1], 0.22), one[2], false)

static func _spot(piece: Node3D, line: Array, run: float, y: float, share: float, side: float, out: float) -> Node3D:
	var here := _at(line, share * run)
	var node := Node3D.new()
	node.position = _v(here[0] + (here[1] as Vector2).rotated(PI * 0.5) * side * (_half(share) + out), y)
	piece.add_child(node)
	return node

# --- the water ---

## The flat run: a plain sheet in Turn of the Tide's harbour water, tint, ripples,
## rings, glints and all.
static func _water(world: Node3D, piece: Node3D, rows: Array, line: Array, run: float, level: float) -> ShaderMaterial:
	var sheet := SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(rows.size() - 1):
		var points: Array = [_side(rows[i], 0, 0.02, level), _side(rows[i + 1], 0, 0.02, level), _side(rows[i], 1, 0.02, level), _side(rows[i + 1], 1, 0.02, level)]
		# Wound to face up: the game's water draws its top side only.
		for k: int in [0, 1, 2, 1, 3, 2]:
			sheet.set_normal(Vector3.UP)
			sheet.add_vertex(points[k])
	var node := MeshInstance3D.new()
	node.mesh = sheet.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.add_child(node)
	var look := WaterLook.new(world)
	look.start({})
	look.dress("stream", {"color": Tide.DATA.bodies[0].color, "bed": level - 1.4, "floor": false}, node, [])
	look.show_level("stream", level)
	piece.set_meta("look", look)
	var wet: Array[Rect2] = []
	var d := 0.0
	while d < run + 0.6:
		var p: Vector2 = _at(line, d)[0]
		var half := _half(minf(d / run, 1.0))
		var z := -half
		while z < half:
			var x := sqrt(maxf(half * half - z * z, 0.0))
			wet.append(Rect2(p.x - x, p.y + z, x * 2.0, 0.04))
			z += 0.04
		d += 0.08
	var water := node.material_override as ShaderMaterial
	var map: Dictionary = WaterLook._edge_map(WaterLook._map_rect(wet), wet, [], [])
	water.set_shader_parameter("edges", map.texture)
	water.set_shader_parameter("edge_rect", map.rect)
	water.set_shader_parameter("ring_count", 2)
	return water

## The Falls' own running water: the pour from the pipe with its splash, and the
## fall, which draws in and breaks into strands as it drops.
static func _falls(piece: Node3D, line: Array, run: float, level: float) -> ShaderMaterial:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var head: Vector2 = _at(line, 0.0)[1]
	var pour: Array = []
	for one: Array in [[0.12, 0.0, 0.2, 0.0], [PIPE_OUT, 0.0, 0.22, 0.0], [PIPE_OUT, 0.0, 0.22, 1.0], [PIPE_OUT + 0.05, 0.03, 0.23, 1.0], [PIPE_OUT + 0.1, 0.1, 0.25, 1.0], [PIPE_OUT + 0.14, 0.2, 0.28, 1.0], [PIPE_OUT + 0.16, PIPE_UP - 0.06, 0.32, 1.0]]:
		pour.append([_v((line[0] as Vector2) + head * float(one[0]), level + PIPE_UP - 0.06 - float(one[1])), head.rotated(PI * 0.5), one[2], one[3], 0.0])
	_strip(surface, pour, 0.8, 1.6)
	var splash := _v((line[0] as Vector2) + head * (PIPE_OUT + 0.17), level + 0.014)
	Props._falls_foam(surface, splash, Vector2(0.26, 0.26))
	for i in range(6): _drop(surface, splash + Vector3(0.1 * cos(i * 2.4), 0.0, 0.1 * sin(i * 2.4)), fposmod(i * 0.618, 1.0))
	# The fall: on the run's last stretch it fades in over the tide water, then
	# goes over the lip on one curve.
	var end := _at(line, run)
	var way: Vector2 = end[1]
	var across := way.rotated(PI * 0.5)
	var half := _half(1.0)
	var main: Array = []
	for d: float in [run - 0.7, run - 0.35, run]:
		var here := _at(line, d)
		main.append([_v(here[0], level + 0.006), (here[1] as Vector2).rotated(PI * 0.5), (_half(d / run)) * 2.06, 0.0, 0.0])
	# The flat row and the first falling one lie on the same line, so the crest
	# never draws as a white stripe.
	for x: float in [0.0, 0.14, 0.27, 0.41, 0.55, 0.69, 0.82]:
		main.append([_v((end[0] as Vector2) + way * x, level + 0.006 - ARC * x * x), across, half * lerpf(2.06, 1.2, x / 0.82), 1.0, lerpf(0.15, 0.9, x / 0.82)])
	_strip(surface, main, 0.0, 0.0)
	for strand: Array in [[-0.2, 0.17, 0.95], [0.03, 0.22, 1.04], [0.23, 0.13, 0.9]]:
		var points: Array = []
		for k in range(5):
			var x := lerpf(0.42, float(strand[2]), k / 4.0)
			points.append([_v((end[0] as Vector2) + way * (x + 0.012) + across * float(strand[0]) * lerpf(1.0, 0.8, k / 4.0), level - ARC * x * x), across, lerpf(strand[1], float(strand[1]) * 0.45, k / 4.0), 1.0, 1.0])
		_strip(surface, points, 0.0, 0.0)
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The Falls' look in the harbour's tint, as the tide water shows it.
	var look := Props._stream_material().duplicate() as ShaderMaterial
	var tint: Color = (Tide.DATA.bodies[0].color as Color).lerp(Looks.PASTEL_TINT, Looks.PASTEL)
	look.set_shader_parameter("water_color", Color(tint.r * 0.72, tint.g * 0.74, tint.b * 0.74, 0.94))
	look.set_shader_parameter("foam_color", Color(0.76, 0.88, 0.89))
	look.set_shader_parameter("edge_reach", 0.14)
	look.set_shader_parameter("edge_wave", 0.6)
	node.material_override = look
	piece.add_child(node)
	return look

## A droplet thrown up off the splash (falls_water.gdshader's), wound to face the
## camera so it is lit as white as the foam under it.
static func _drop(surface: SurfaceTool, at: Vector3, phase: float) -> void:
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		surface.set_color(Color(0, phase, 0.03, 0.6))
		surface.set_uv(corner)
		surface.set_uv2(Vector2(0.18, 0.12))
		surface.set_normal(Vector3.UP)
		surface.add_vertex(at)

## Running water in falls_water.gdshader's terms down `rows` of [middle, across
## (plan), width, falling, sheet]. `from`: metres it has already run (it fades in
## over its first 0.8), `tail`: metres it would still run (it dissolves over its last 1.1).
static func _strip(surface: SurfaceTool, rows: Array, from: float, tail: float) -> void:
	var along: Array = [from]
	for i in range(1, rows.size()): along.append(float(along.back()) + (rows[i][0] as Vector3).distance_to(rows[i - 1][0]))
	var length: float = float(along.back()) + tail
	for i in range(rows.size() - 1):
		for corner: Array in [[i, 0.0], [i + 1, 0.0], [i, 1.0], [i + 1, 0.0], [i + 1, 1.0], [i, 1.0]]:
			var row: Array = rows[corner[0]]
			surface.set_color(Color(1.0, row[3], row[4], 1.0))
			surface.set_uv(Vector2(corner[1], along[corner[0]]))
			surface.set_uv2(Vector2(row[2], length))
			surface.set_normal(Vector3.UP)
			surface.add_vertex((row[0] as Vector3) + _v(row[1], 0.0) * (float(corner[1]) - 0.5) * float(row[2]))

## A few soft pale marks, one draw: three short ones carried down the run (tide
## water stands still, so these are what shows it moving) and broken foam at the lip.
const DRIFT := [[0.10, -0.16, 0.30], [0.43, 0.24, 0.36], [0.77, -0.06, 0.28]]
const LIP_FOAM := [[-0.02, -0.33, 0.26, 0.10], [0.02, -0.09, 0.17, 0.07], [-0.05, 0.12, 0.30, 0.11], [0.01, 0.34, 0.16, 0.09]]
static func _marks(piece: Node3D) -> MultiMesh:
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var blot := GradientTexture2D.new()
	blot.gradient = fade
	blot.width = 32
	blot.height = 32
	blot.fill = GradientTexture2D.FILL_RADIAL
	blot.fill_from = Vector2(0.5, 0.5)
	blot.fill_to = Vector2(1.0, 0.5)
	var look := StandardMaterial3D.new()
	look.albedo_texture = blot
	look.vertex_color_use_as_albedo = true
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.render_priority = 1
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE
	flat.material = look
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = flat
	many.instance_count = DRIFT.size() + LIP_FOAM.size()
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.add_child(node)
	return many

static func _float_marks(many: MultiMesh, line: Array, run: float, level: float, t: float) -> void:
	for i in range(many.instance_count):
		var drifts := i < DRIFT.size()
		var one: Array = DRIFT[i] if drifts else LIP_FOAM[i - DRIFT.size()]
		var share: float = fposmod(float(one[0]) + t / LOOP, 1.0) if drifts else 0.0
		var d: float = lerpf(0.9, run - 0.4, share) if drifts else run + float(one[0]) + 0.02 * sin(t * 1.7 + i * 2.0)
		var here := _at(line, d)
		var way: Vector2 = here[1]
		var at: Vector2 = here[0] + way.rotated(PI * 0.5) * float(one[1])
		# Drawn out along the current; at the lip, along the edge.
		var wide := Vector2(one[2], 0.05) if drifts else Vector2(float(one[3]) * 1.5, float(one[2]))
		var basis := Basis(_v(way, 0.0) * wide.x, Vector3.UP, _v(way.rotated(PI * 0.5), 0.0) * wide.y)
		many.set_instance_transform(i, Transform3D(basis, _v(at, level + 0.012)))
		var strength: float = 0.4 * smoothstep(0.0, 0.2, share) * (1.0 - smoothstep(0.8, 1.0, share)) if drifts else 0.55 + 0.2 * sin(t * 1.3 + i * 1.9)
		many.set_instance_color(i, Color(0.86, 0.95, 0.94, strength))

# --- the book ---

static func _booklet(piece: Node3D) -> Node3D:
	var item: RefCounted = CarriedItem.build("pipsport", Vector3.ZERO, piece)
	var root: Node3D = item.root
	root.set_meta("item", item)
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var look := (part.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		# The story's pink edition: navy to pink, its lighter spine to light pink.
		if look.albedo_color.is_equal_approx(CarriedItem.NAVY): look.albedo_color = PINK
		elif look.albedo_color.is_equal_approx(CarriedItem.NAVY.lightened(0.25)): look.albedo_color = PINK.lightened(0.45)
		look.render_priority = 2
		part.material_override = look
	# It floats and moves: no floor shadow left behind where it was built.
	ContactShadows.set_off(root, true)
	return root

## Puts the book where it is `t` seconds into the loop: up out of the spring's
## pool, down the run, over the lip, down with the fall, faded, gone. Returns where
## its rings spread (plan x and z) and how strongly.
static func _float_book(book: Node3D, line: Array, run: float, level: float, t: float) -> Vector3:
	var travel := LOOP - FALL_TIME - EMPTY
	var share := t / travel
	var d := lerpf(BOOK_FROM, run, minf(share, 1.0))
	var speed := (run - BOOK_FROM) / travel
	var tau := maxf(t - travel, 0.0)
	var out := speed * tau + (1.05 - speed) * tau * tau
	var here := _at(line, d)
	var way: Vector2 = here[1]
	var settled := smoothstep(0.0, 0.9, t)
	var sway := 0.13 * sin(d * 1.5) * smoothstep(0.0, 1.5, run - d)
	var at: Vector2 = here[0] + way.rotated(PI * 0.5) * sway + way * out
	var bob := 0.015 * sin(t * 2.1) * smoothstep(0.0, 1.0, run - d)
	var lean := atan(2.0 * ARC * out) + 0.3 * smoothstep(0.3, 0.0, run - d)
	var yaw := Basis(Vector3.UP, 2.75 + 0.3 * sin(t * 0.55) + 0.5 * out)
	var rock := Basis(Vector3.RIGHT, 0.1 + 0.05 * sin(t * 1.7)) * Basis(Vector3.BACK, 0.05 * sin(t * 1.25))
	var tip := Basis(Vector3.UP.cross(_v(way, 0.0)).normalized(), lean)
	book.basis = (tip * rock * yaw).scaled(Vector3.ONE * BOOK_SIZE)
	book.position = _v(at, level - 0.03 + bob - 0.22 * (1.0 - settled) - ARC * out * out) + tip * Vector3.UP * 0.05 * smoothstep(0.3, 0.0, run - d)
	var clear := smoothstep(0.1, 0.6, t) * (1.0 - smoothstep(0.55, 1.0, out))
	book.visible = clear > 0.01
	for part: Node in book.find_children("*", "MeshInstance3D", true, false):
		var look := (part as MeshInstance3D).material_override as StandardMaterial3D
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS if clear < 0.99 else BaseMaterial3D.TRANSPARENCY_DISABLED
		look.albedo_color.a = clear
	return Vector3(at.x, at.y, settled * smoothstep(0.1, 0.9, run - d))
