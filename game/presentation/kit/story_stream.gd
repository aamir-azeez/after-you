extends Node3D
## World kit: a stream, dressing kind "stream". It rises from a spout built onto an island's edge, clear of
## everybody who walks up to that edge, runs between banks and pours off. The water is Turn of the Tide's own (kit/water_look.gd, the harbour's tint), the
## pour and the fall are The Falls' own (kit/falls_water.gdshader). A row gives only where it stands and what it is built of:
##   "site": {"z": m, "floor": the island's top m, "edge": the x its floor ends at (all in the terrain's metres), "bank": "edging" (a planter's
##   two rims round soil) or "blocks" (cut stones), "rim" and "top": colours, "rock": [[m under the floor, share of the width,
##   colour]] bands under it, "deep": [m at the island, m at the lip, share, colour] of the last band, "tuck": how far back
##   under the island each metre of depth starts}.
## The float waits inside the spout until a film sends it off (an act, as a talker is told): one trip down the run and over
## the lip. Nothing is worked out for it off screen.

const LazyScripts = preload("res://services/lazy_scripts.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const WaterLook = preload("res://presentation/kit/water_look.gd")
const Tide = preload("res://content/water/turn_of_the_tide_v3.gd")
const Looks = preload("res://content/water/looks.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Props = preload("res://presentation/kit/props.gd")
const StoryBits = preload("res://presentation/kit/story_bits.gd")

## The run on the plan from the spring (m), and half the water's width along it
## [share of the run, m]: narrow at the pipe, a pool in the bend, narrow at the lip.
const PATH := [Vector2(0, 0), Vector2(1.4, 0), Vector2(2.9, 0.05), Vector2(4.3, 0.65), Vector2(5.2, 1.75), Vector2(5.4, 2.5)]
const WIDTHS := [[0.0, 0.40], [0.2, 0.47], [0.5, 0.82], [0.8, 0.5], [1.0, 0.43]]
const STEP := 0.52
const LIFT := 0.2  # water over the floor
## The float: a carried item's look, only its size and pose are this kit's.
const BOOK_SIZE := 2.4
const COVER: Color = StoryBits.COLORS.book
const PAGES := Color("fff2d4")
const LOOP := 12.0  # the current's own loop (s)
const BED := Color("26343c")  # dark under the water, as Turn of the Tide's deep harbour reads
## The float's trip (s): it sets off from inside the spout, reaches the lip,
## and has gone into the distance TUMBLE later.
const SET_OFF := 0.3
const AT_LIP := 9.3
const TUMBLE := 1.8
## How long after it is sent off it may still set off again (s).
const AGAIN := 30.0
const HIDDEN := -0.42  # m along the run: wholly inside the spout
const LANDS := 0.33

## How far past the island's edge the spout's back is (m): half a pip, who may stand right on that edge, and is not hidden by it there.
const STANDS_OFF := 0.32
## From the spout's back to the spring (m).
const DEEP := SPOUT_DEEP + 0.05

## What of it stands up beside the island (m): the spout. The run past it is in the air.
static func plan(site: Dictionary) -> Rect2:
	return Rect2(float(site.edge) + STANDS_OFF, float(site.z) - 0.75, DEEP, 1.5)

static func _site(data: Dictionary) -> Dictionary:
	var deep: Array = data.deep
	return {"floor": float(data.floor), "edge": float(data.edge), "spring": Vector2(float(data.edge) + STANDS_OFF + DEEP, float(data.z)), "bank": str(data.bank),
		"rim": Color(str(data.rim)), "top": Color(str(data.top)), "tuck": float(data.tuck), "deep": [float(deep[0]), float(deep[1]), float(deep[2]), Color(str(deep[3]))],
		"rock": (data.rock as Array).map(func(band: Array) -> Array: return [float(band[0]), float(band[1]), Color(str(band[2]))])}

var _tick: Callable
var _clock := 0.0
## Seconds into the float's trip; 0 while it waits in the spout.
var _trip := 0.0
## For how much longer it sets off again each time it has gone (s).
var _again := 0.0
## Its float was last drawn under way, so it has still to be put away.
var _afloat := true
## Points along it (in its own metres): it is seen while the camera has one of them in view.
var _in_view := PackedVector3Array()

## Under `root`, a prop standing its "y" over the site's floor, on the terrain or on the island's own node: the piece itself is
## laid in the terrain's own metres.
static func build(root: Node3D, spec: Dictionary) -> void:
	var piece: Node3D = LazyScripts.fetch("res://presentation/kit/story_stream.gd").new()
	piece.name = "Stream"
	var site := _site(spec.site)
	piece.position = -Vector3(root.position.x, site.floor + float(spec.get("y", 0)) / 100.0, root.position.z)
	root.add_child(piece)
	piece._draw_run(site)

## A film's act sends it off (`since`: already that far into the trip), trip after trip for AGAIN seconds, on its own
## clock: the scene does not wait for it. Anything else leaves it be. (The signature is a talker's: a scene calls them alike.)
func act(clips: Array, _seconds: float, _pace: float = 1.0, since: float = -1.0, _speed: float = 0.0) -> void:
	if not clips.has("book"): return
	_trip = SET_OFF + maxf(since, 0.0)
	_again = AGAIN - maxf(since, 0.0)

## The end of a scene that keeps what it changed: nothing to keep.
func stand() -> void:
	pass

func _draw_run(site: Dictionary) -> void:
	var level: float = site.floor + LIFT
	var line := _dense(site.spring)
	var run := _length(line)
	var rows := _rows(line, run)
	var solid := SurfaceTool.new()
	solid.begin(Mesh.PRIMITIVE_TRIANGLES)
	_bed(solid, rows, level)
	if site.bank == "blocks": _blocks(solid, rows, level, site)
	else: _edging(solid, rows, level, site)
	_rock(solid, rows, run, level, site)
	_spring(solid, line, level, site)
	_lip(solid, rows, level, site)
	var mesh := MeshInstance3D.new()
	mesh.mesh = solid.commit()
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.95
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = paint
	add_child(mesh)
	_dressing(self, line, run, level, site)
	var water := _water(self, rows, line, run, level)
	var falls := _falls(self, line, run, level)
	var marks := _marks(self, DRIFT.size() + 4, false)
	var drops := _marks(self, SPLASH_DROPS + FALL_DROPS, true)
	var book := _booklet(self)
	var lands := _landing(run)
	for i in range(ceili(run / SEEN_EVERY) + 1):
		var here := _walk(line, minf(i * SEEN_EVERY, run))
		_in_view.append(Vector3(here.x, level, here.y))
	_in_view.append(_in_view[_in_view.size() - 1] + Vector3(0.0, float(DOWN.back()[1]), 0.0))
	_tick = func() -> void:
		water.set_shader_parameter("clock", 20.0 + _clock)
		falls.set_shader_parameter("clock", 20.0 + _clock)
		_drift(marks, line, run, level, _clock)
		_pour_drops(drops, line, run, level, _clock)
		if _trip <= 0.0 and not _afloat: return
		_afloat = _trip > 0.0
		_float_marks(marks, line, run, level, _trip, lands, _float_book(book, line, run, level, _trip, lands))
		_splash_drops(drops, line, level, _trip - lands)
		if not _afloat: book.visible = false
	_tick.call()

func _process(delta: float) -> void:
	if _trip <= 0.0 and not _afloat and WaterLook.stands_still(self): return
	_clock += delta
	_again -= delta
	if _trip > 0.0:
		_trip += delta
		if _trip > AT_LIP + TUMBLE: _trip = SET_OFF if _again > 0.0 else 0.0
	if _seen(): _tick.call()

func _seen() -> bool:
	if not is_visible_in_tree(): return false
	var camera := get_viewport().get_camera_3d()
	if camera == null: return true
	for point: Vector3 in _in_view:
		if camera.is_position_in_frustum(to_global(point)): return true
	return false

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
	var here := _walk(line, d)
	return [Vector2(here.x, here.y), Vector2(here.z, here.w)]

## The same as one value (point x, y, direction x, y), for what is asked every frame.
static func _walk(line: Array, d: float) -> Vector4:
	for i in range(line.size() - 1):
		var step: float = line[i].distance_to(line[i + 1])
		if step > 0.001 and (d <= step or i == line.size() - 2):
			var way: Vector2 = (line[i + 1] - line[i]) / step
			var at: Vector2 = line[i] + way * d
			return Vector4(at.x, at.y, way.x, way.y)
		d -= step
	return Vector4(line.back().x, line.back().y, 1.0, 0.0)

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

## Each cut across the run: where, its sides and the banks' widths. Side -1 is the far (outer) bank, +1 the near one.
static func _rows(line: Array, run: float) -> Array:
	var cuts: Array = []
	var count := roundi(run / STEP)
	for i in range(count): cuts.append(run * i / count)
	cuts.append_array([run - 0.2, run])
	var rows: Array = []
	for d: float in cuts:
		var here := _at(line, d)
		var widths: Array = []
		for side: float in [-1.0, 1.0]:
			var wide := 0.27 + 0.10 * sin(d * 1.9 + side * 2.2) + 0.05 * sin(d * 5.1 + side)
			# The far bank swells round the pool; both round off into the lip.
			if side < 0.0: wide += 0.22 * exp(-pow((d / run - 0.6) / 0.16, 2.0))
			widths.append(0.17 if d == 0.0 else maxf(wide, 0.17) * lerpf(0.4, 1.0, sqrt(clampf((run - d) / 0.4, 0.0, 1.0))))
		rows.append({"d": d, "p": here[0], "way": here[1], "across": (here[1] as Vector2).rotated(PI * 0.5), "half": _half(d / run), "wide": widths})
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

## A _quad with a colour at each corner.
static func _shaded(solid: SurfaceTool, corners: Array, colors: Array) -> void:
	for tri: Array in [[0, 1, 2], [1, 3, 2]]:
		var normal: Vector3 = (corners[tri[2]] - corners[tri[0]]).cross(corners[tri[1]] - corners[tri[0]]).normalized()
		for k: int in tri:
			solid.set_color(colors[k])
			solid.set_normal(normal)
			solid.add_vertex(corners[k])

static func _quad(solid: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(solid, a, b, c, color)
	_tri(solid, b, d, c, color)

## The bed: just under the water in the mouth, deep in the pool, up again at the lip.
static func _bed(solid: SurfaceTool, rows: Array, level: float) -> void:
	var line: Array = []
	for i in range(rows.size()):
		var y := level - (0.012 if i == 0 else 0.05 if i == rows.size() - 1 else 0.15)
		line.append([_side(rows[i], 0, 0.02, y), _side(rows[i], 1, 0.02, y)])
	for i in range(rows.size() - 1): _quad(solid, line[i][0], line[i + 1][0], line[i][1], line[i + 1][1], BED)

## How far under the water's top a bank's outer face goes: just over the top of the rock (m).
const SKIRT := 0.24

## A planter's edging: a rim at the water, soil, a rim outside.
static func _edging(solid: SurfaceTool, rows: Array, level: float, site: Dictionary) -> void:
	for s in range(2):
		var lines: Array = []
		for row: Dictionary in rows:
			var wide: float = row.wide[s]
			var rim := minf(0.055, wide * 0.5)
			lines.append([_side(row, s, 0.0, level - 0.15), _side(row, s, 0.0, level + 0.07), _side(row, s, rim, level + 0.07),
				_side(row, s, wide - rim, level + 0.07), _side(row, s, wide, level + 0.07), _side(row, s, wide, level - SKIRT)])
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
			var next := gap if i < rows.size() - 2 else Vector3.ZERO  # the last one runs out to the lip
			var top := level + 0.075 + 0.055 * fposmod(sin(i * 12.9 + s * 4.1) * 43.7, 1.0)
			var wide: float = (float(a.wide[s]) + float(b.wide[s])) * 0.5 + 0.05 * sin(i * 2.6 + s)
			var p: Array = [_side(a, s, 0.0, 0.0) + gap, _side(b, s, 0.0, 0.0) - next, _side(a, s, wide, 0.0) + gap, _side(b, s, wide, 0.0) - next]
			var up := Vector3.UP * top
			var foot := Vector3.UP * (level - 0.15)
			if i == rows.size() - 2: up = Vector3.UP * (level + 0.05)
			var skirt := Vector3.UP * (level - SKIRT)
			var shade: Color = (site.top as Color).darkened(0.05 * fposmod(i * 0.618 + s * 0.4, 1.0))
			_quad(solid, p[0] + up, p[1] + up, p[2] + up, p[3] + up, shade)
			_quad(solid, p[0] + up, p[1] + up, p[0] + foot, p[1] + foot, site.rim)
			_quad(solid, p[2] + up, p[3] + up, p[2] + skirt, p[3] + skirt, site.rim)
			_quad(solid, p[0] + up, p[2] + up, p[0] + foot, p[2] + skirt, site.rim)
			_quad(solid, p[1] + up, p[3] + up, p[1] + foot, p[3] + skirt, site.rim)

## The rock under it, as deep as the island's own where it leaves it, under the spout and rising
## to the lip, its front leaning back under the fall.
static func _rock(solid: SurfaceTool, rows: Array, run: float, level: float, site: Dictionary) -> void:
	var first: Dictionary = rows[0]
	var wide := _spout_half() - float(first.half) + TUCKED
	var coarse: Array = [first.merged({"p": (first.p as Vector2) - (first.way as Vector2) * (DEEP + STANDS_OFF), "wide": [wide, wide]}, true)]
	for i in range(rows.size()):
		if i % 2 == 0 or i == rows.size() - 1: coarse.append(rows[i])
	var bands: Array = site.rock + [site.deep]
	var rings: Array = []
	for row: Dictionary in coarse:
		var share := float(row.d) / run
		# Clear inside the banks' outer faces, and under the lip clear of the fall.
		var back := _v(-(row.way as Vector2) * (0.16 if row == coarse.back() else 0.0), level - 0.2)
		var ring: Array = [[_side(row, 0, float(row.wide[0]) - TUCKED, 0.0) + back, _side(row, 1, float(row.wide[1]) - TUCKED, 0.0) + back]]
		for k in range(bands.size()):
			var last: bool = k == bands.size() - 1
			var deep: float = lerpf(site.deep[0], site.deep[1], pow(share, 0.8)) if last else float(bands[k][0])
			var keep: float = site.deep[2] if last else float(bands[k][1])
			if site.bank == "edging": deep *= 1.0 + 0.14 * sin(float(row.d) * 3.1 + k)
			# Thin under the lip, so the rounded stone and the fall are all that shows there.
			deep *= lerpf(0.2, 1.0, smoothstep(0.0, 1.7, run - float(row.d)))
			# Back under the island at the start, back from the fall at the lip.
			var slide := Vector2.ZERO
			if row == coarse[0]: slide = -(row.way as Vector2) * deep * float(site.tuck)
			elif row == coarse.back(): slide = -(row.way as Vector2) * (0.2 + deep * 0.3)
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

## Half the spout's width (m).
static func _spout_half() -> float:
	return _half(0.0) + 0.21

## The spring: a wall on a slab out from the island's edge, with a mouth half the channel wide, deep
## enough to hold the float before it comes out.
static func _spring(solid: SurfaceTool, line: Array, level: float, site: Dictionary) -> void:
	var head: Vector2 = _at(line, 0.0)[1]
	var side := head.rotated(PI * 0.5)
	var at: Vector2 = line[0]
	var outer := _spout_half()
	var top := level + 0.52
	var sill := level + 0.02
	var floor_y := float(site.floor)
	var face: Color = site.rim
	var cap: Color = site.top if site.bank == "blocks" else (site.rim as Color).lightened(0.15)
	var dark := Color("2b2230")
	var p := func(along: float, across: float, y: float) -> Vector3: return _v(at + head * along + side * across, y)
	var box := func(a0: float, a1: float, s0: float, s1: float, y0: float, y1: float, color: Color, lid: Color) -> void:
		_quad(solid, p.call(a0, s0, y1), p.call(a1, s0, y1), p.call(a0, s1, y1), p.call(a1, s1, y1), lid)
		for f: Array in [[a0, s0, a1, s0], [a0, s1, a1, s1], [a0, s0, a0, s1], [a1, s0, a1, s1]]:
			_quad(solid, p.call(f[0], f[1], y1), p.call(f[2], f[3], y1), p.call(f[0], f[1], y0), p.call(f[2], f[3], y0), color)
	var spring := level + 0.08  # where the arch starts
	for s: float in [-1.0, 1.0]:
		box.call(-SPOUT_DEEP, 0.0, s * MOUTH, s * outer, floor_y, top, face, cap)
	box.call(-SPOUT_DEEP, 0.0, -MOUTH, MOUTH, spring + MOUTH, top, face, cap)
	# A clay arch standing out of the wall over the mouth.
	var clay := Color("a9552f")
	var arch := func(along: float, k: int, radius: float) -> Vector3:
		var a := PI * k / 7.0
		return p.call(along, cos(a) * radius, spring + sin(a) * radius)
	for k in range(7):
		var shade := clay.lightened(0.2 * sin(PI * (k + 0.5) / 7.0))
		_quad(solid, arch.call(-0.02, k, OUTER), arch.call(HOOD, k, OUTER), arch.call(-0.02, k + 1, OUTER), arch.call(HOOD, k + 1, OUTER), shade)
		_quad(solid, arch.call(HOOD, k, OUTER), arch.call(HOOD, k, MOUTH), arch.call(HOOD, k + 1, OUTER), arch.call(HOOD, k + 1, MOUTH), clay.lightened(0.35))
		_quad(solid, arch.call(-0.02, k, MOUTH), arch.call(HOOD, k, MOUTH), arch.call(-0.02, k + 1, MOUTH), arch.call(HOOD, k + 1, MOUTH), dark)
	for s: float in [-1.0, 1.0]:
		box.call(-0.02, HOOD, s * MOUTH, s * OUTER, floor_y, spring, clay, clay.lightened(0.3))
	box.call(-SPOUT_DEEP, 0.04, -MOUTH, MOUTH, floor_y, sill, face, dark)
	box.call(-DEEP, -SPOUT_DEEP, -outer, outer, floor_y, top, face, cap)
	box.call(-DEEP - STANDS_OFF, 0.04, -outer - 0.04, outer + 0.04, floor_y - 0.14, floor_y - 0.01, face, cap)
	_quad(solid, p.call(-SPOUT_DEEP + 0.01, -MOUTH, spring + MOUTH), p.call(-SPOUT_DEEP + 0.01, MOUTH, spring + MOUTH), p.call(-SPOUT_DEEP + 0.01, -MOUTH, sill), p.call(-SPOUT_DEEP + 0.01, MOUTH, sill), dark)

## The rounded stone nose the water goes over, as wide as channel and banks.
## [m past the run's end, m from the water's top]
const NOSE := [[-0.24, -0.006], [0.0, -0.006], [0.1, -0.06], [0.17, -0.125], [0.19, -0.22], [0.15, -0.32], [0.03, -0.39], [-0.24, -0.42]]
static func _lip(solid: SurfaceTool, rows: Array, level: float, site: Dictionary) -> void:
	var end: Dictionary = rows.back()
	var way: Vector2 = end.way
	var stone: Color = site.rim if site.bank == "edging" else site.top
	# Cuts across it: [which bank, m past that bank's middle, profile's size]; the ends round off.
	var cuts: Array = []
	for one: Array in [[0, 0.19, 0.55], [0, 0.11, 1.0], [1, 0.11, 1.0], [1, 0.19, 0.55]]:
		var points: Array = []
		for corner: Array in NOSE: points.append(_side(end, one[0], float(end.wide[one[0]]) + float(one[1]), level - 0.2 + (float(corner[1]) + 0.2) * float(one[2])) + _v(way * float(corner[0]) * float(one[2]), 0.0))
		cuts.append(points)
	var shade := func(i: int) -> Color: return stone.lightened(maxf(0.22 - 0.09 * i, 0.0)).darkened(maxf(0.09 * i - 0.22, 0.0))
	for c: int in [0, 2]:
		for i in range(NOSE.size() - 1):
			_quad(solid, cuts[c][i], cuts[c][i + 1], cuts[c + 1][i], cuts[c + 1][i + 1], shade.call(i))
	# Between them the water goes over: the bed's dark is carried under it, all
	# of it up to the lip, then fading out round the bend and towards its sides.
	var half: float = end.half
	var far: float = half + float(end.wide[0]) + 0.11
	var near: float = half + float(end.wide[1]) + 0.11
	for i in range(NOSE.size() - 1):
		# Flat on top the dark is as wide as the bed; further down its sides fade.
		var across: Array = [-far, -half - 0.02, -half - 0.02 if i == 0 else -half * 0.5, half + 0.02 if i == 0 else half * 0.5, half + 0.02, near]
		for k in range(across.size() - 1):
			var corners: Array = []
			var colors: Array = []
			for x: int in [k, k + 1]:
				for j: int in [i, i + 1]:
					corners.append(_v((end.p as Vector2) + (end.across as Vector2) * float(across[x]) + way * float(NOSE[j][0]), level + float(NOSE[j][1])))
					var dark: float = UNDER[j] if x == 2 or x == 3 else 0.0
					colors.append((shade.call(i) as Color).lerp(BED, dark))
			if corners[0] != corners[2]: _shaded(solid, corners, colors)
	for i in range(1, NOSE.size() - 1):
		for c: int in [0, cuts.size() - 1]: _tri(solid, cuts[c][0], cuts[c][i], cuts[c][i + 1], stone.darkened(0.08))

## How much of the bed's dark each of NOSE's corners keeps under the water.
const UNDER := [1.0, 1.0, 0.65, 0.35, 0.12, 0.0, 0.0, 0.0]
const TUCKED := 0.09  # the rock starts this far inside the banks' outer faces
const MOUTH := 0.23  # half the mouth: about half the channel across
const SPOUT_DEEP := 0.78
const OUTER := 0.33
const HOOD := 0.3

## Ferns in the planter's soil; the stone banks stand bare.
static func _dressing(piece: Node3D, line: Array, run: float, level: float, site: Dictionary) -> void:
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
static func _water(piece: Node3D, rows: Array, line: Array, run: float, level: float) -> ShaderMaterial:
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
	var look := WaterLook.new(null)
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
	water.set_shader_parameter("ring_count", 0)
	return water

## The Falls' own running water: the pour out of the mouth, and one sheet as
## wide as the channel, over the rounded nose and down until it breaks up, with
## mist where it does.
const DOWN := [[0.0, 0.006], [0.11, -0.02], [0.2, -0.095], [0.23, -0.21], [0.26, -0.4], [0.28, -0.62], [0.33, -0.95], [0.38, -1.35], [0.43, -1.8], [0.47, -2.2]]
static func _falls(piece: Node3D, line: Array, run: float, level: float) -> ShaderMaterial:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var head: Vector2 = _at(line, 0.0)[1]
	var pour: Array = []
	for one: Array in [[-0.2, 0.035, 0.0], [0.04, 0.035, 0.0], [0.04, 0.035, 0.6], [0.11, 0.025, 1.0], [0.18, 0.008, 0.6], [0.32, 0.004, 0.0]]:
		pour.append([_v((line[0] as Vector2) + head * float(one[0]), level + float(one[1])), head.rotated(PI * 0.5), MOUTH * 2.0, one[2], 0.0])
	_strip(surface, pour, 0.8, 1.6)
	var end := _at(line, run)
	var way: Vector2 = end[1]
	var across := way.rotated(PI * 0.5)
	var wide := _half(1.0) * 2.08
	var main: Array = []
	for d: float in [run - 0.7, run - 0.35]:
		var here := _at(line, d)
		main.append([_v(here[0], level + 0.006), (here[1] as Vector2).rotated(PI * 0.5), _half(d / run) * 2.06, 0.0, 0.0])
	for i in range(DOWN.size()):
		main.append([_v((end[0] as Vector2) + way * float(DOWN[i][0]), level + float(DOWN[i][1])), across, wide * lerpf(1.0, 0.86, i / float(DOWN.size() - 1)), clampf(i / 6.0, 0.0, 1.0), smoothstep(2.0, 7.0, float(i))])
	_strip(surface, main, 0.0, 0.0)
	for i in range(9):
		var x := (i % 5) / 4.0 - 0.5 + (0.11 if i >= 5 else 0.0)
		var y := -1.75 - 0.3 * (i % 3)
		_drop(surface, _v((end[0] as Vector2) + way * 0.46 + across * x * wide, level + y), fposmod(i * 0.618, 1.0), 0.3, 0.24, Vector2(0.3, 0.12))
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The Falls' look in the harbour's tint, as the tide water shows it.
	var look := Props._stream_material().duplicate() as ShaderMaterial
	var tint: Color = (Tide.DATA.bodies[0].color as Color).lerp(Looks.PASTEL_TINT, Looks.PASTEL)
	look.set_shader_parameter("water_color", Color(tint.r * 0.72, tint.g * 0.74, tint.b * 0.74, 0.94))
	look.set_shader_parameter("foam_color", Color(0.6, 0.76, 0.78))
	look.set_shader_parameter("edge_reach", 0.14)
	look.set_shader_parameter("edge_wave", 0.6)
	node.material_override = look
	piece.add_child(node)
	return look

## A droplet (alpha 0.6) or a puff of mist (0.3) of falls_water.gdshader's.
static func _drop(surface: SurfaceTool, at: Vector3, phase: float, kind: float, size: float, rise: Vector2) -> void:
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		surface.set_color(Color(0, phase, size, kind))
		surface.set_uv(corner)
		surface.set_uv2(rise)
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

## Soft pale spots in one draw each: flat ones on the water (the current's
## streaks, the lip's foam, the float's wake and its splash), and drops facing the
## camera (the splash's and the ones the fall breaks into).
## [start share of the trip, across (share of half the width), strength]
const DRIFT := [[0.02, -0.5, 0.34], [0.1, 0.3, 0.26], [0.19, -0.05, 0.3], [0.27, 0.55, 0.32], [0.35, -0.6, 0.24], [0.43, 0.1, 0.34], [0.52, -0.3, 0.3],
	[0.6, 0.45, 0.24], [0.68, -0.55, 0.3], [0.76, 0.0, 0.26], [0.85, 0.4, 0.34], [0.93, -0.25, 0.3]]
const SPLASH_DROPS := 9
const FALL_DROPS := 12
## The wake's three strokes: left, middle, right.
const WAKE := [-1.0, 0.0, 1.0]
## How far apart the points are by which it is seen (m).
const SEEN_EVERY := 0.6
static func _marks(piece: Node3D, count: int, facing: bool) -> MultiMesh:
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
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.render_priority = 1
	var shape: PrimitiveMesh
	if facing:
		shape = QuadMesh.new()
		look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		look.billboard_keep_scale = true
	else: shape = PlaneMesh.new()
	shape.set("size", Vector2.ONE)
	shape.material = look
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = shape
	many.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.add_child(node)
	return many

static func _spot_flat(many: MultiMesh, i: int, at: Vector3, way: Vector2, length: float, width: float, strength: float) -> void:
	var basis := Basis(_v(way, 0.0) * length, Vector3.UP, _v(way.rotated(PI * 0.5), 0.0) * width)
	many.set_instance_transform(i, Transform3D(basis, at))
	many.set_instance_color(i, Color(0.86, 0.95, 0.94, strength))

## How far the float has slid `d` m along: it quickens toward the lip.
static func _along(run: float, t: float) -> float:
	var u := clampf((t - SET_OFF) / (AT_LIP - SET_OFF), 0.0, 1.0)
	return lerpf(HIDDEN, run, 0.7 * u + 0.3 * u * u * u)

static func _landing(run: float) -> float:
	var t := SET_OFF
	while _along(run, t) < LANDS and t < AT_LIP: t += 0.02
	return t

## The current's streaks, the first DRIFT.size() marks.
static func _drift(many: MultiMesh, line: Array, run: float, level: float, now: float) -> void:
	var i := 0
	for one: Array in DRIFT:
		# Twice down the run a loop, slow by the spout and quick at the lip.
		var share := fposmod(float(one[0]) + 2.0 * now / LOOP, 1.0)
		var d := lerpf(0.25, run - 0.05, pow(share, 1.7))
		var here := _walk(line, d)
		var way := Vector2(here.z, here.w)
		var at := Vector2(here.x, here.y) + way.rotated(PI * 0.5) * float(one[1]) * _half(d / run)
		_spot_flat(many, i, _v(at, level + 0.012), way, lerpf(0.22, 0.75, pow(share, 1.5)), 0.045,
			float(one[2]) * smoothstep(0.0, 0.15, share) * (1.0 - smoothstep(0.9, 1.0, share)))
		i += 1

## The float's own marks, after the current's.
static func _float_marks(many: MultiMesh, line: Array, run: float, level: float, t: float, lands: float, afloat_at: Vector3) -> void:
	var i := DRIFT.size()
	# The one splash: a patch of foam that spreads and goes.
	var splash := _walk(line, LANDS + 0.2)
	var since := t - lands
	var spread := clampf(since / 0.7, 0.0, 1.0)
	_spot_flat(many, i, Vector3(splash.x, level + 0.018, splash.y), Vector2(splash.z, splash.w), 0.7 + 0.7 * spread, 0.55 + 0.45 * spread, 1.0 - spread * spread if since >= 0.0 else 0.0)
	i += 1
	# The wake: a short faint V behind it.
	var d := afloat_at.z
	for side: float in WAKE:
		var back := d - (0.42 if side != 0.0 else 0.5)
		var here := _walk(line, back)
		var way := Vector2(here.z, here.w)
		var at: Vector2 = Vector2(afloat_at.x, afloat_at.y) - way * (d - back) + way.rotated(PI * 0.5) * side * 0.17
		var strength := smoothstep(0.55, 1.1, back) * (1.0 - smoothstep(run - 0.3, run, d))
		_spot_flat(many, i, _v(at, level + 0.015), way.rotated(-side * 0.35), 0.36, 0.05, (0.5 if side != 0.0 else 0.28) * strength)
		i += 1

## The splash's drops, `since` seconds after it landed.
static func _splash_drops(many: MultiMesh, line: Array, level: float, since: float) -> void:
	var head := _walk(line, LANDS + 0.2)
	for i in range(SPLASH_DROPS):
		var angle := TAU * i / SPLASH_DROPS + 0.3
		var life := clampf(since / (0.5 + 0.2 * fposmod(i * 0.618, 1.0)), 0.0, 1.0)
		var out := 0.28 + 0.45 * life
		var at := Vector2(head.x, head.y) + Vector2(cos(angle), sin(angle)) * out
		var up := (0.28 + 0.2 * fposmod(i * 0.37, 1.0)) * 4.0 * life * (1.0 - life)
		var size := lerpf(0.22, 0.1, life) if since >= 0.0 and life < 1.0 else 0.0
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), _v(at, level + 0.04 + up)))
		many.set_instance_color(i, Color(0.92, 0.98, 1.0, 0.95 * (1.0 - life * life)))
## The drops the fall breaks into, after the splash's.
static func _pour_drops(many: MultiMesh, line: Array, run: float, level: float, now: float) -> void:
	var end := _walk(line, run)
	var way := Vector2(end.z, end.w)
	var across := way.rotated(PI * 0.5)
	for i in range(FALL_DROPS):
		# A whole number of falls a loop, so the clip joins up.
		var life := fposmod(now * 14.0 / LOOP + _hash(i), 1.0)
		var side := (_hash(i + 40) - 0.5) * _half(1.0) * 1.9
		var at := Vector2(end.x, end.y) + way * (0.3 + 0.3 * life + 0.14 * _hash(i + 80)) + across * side * (1.0 + 0.2 * life)
		var size := lerpf(0.085, 0.04, life)
		many.set_instance_transform(SPLASH_DROPS + i, Transform3D(Basis.from_scale(Vector3(size * 0.7, size * 1.5, size * 0.7)), _v(at, level - 0.8 - 0.6 * _hash(i + 120) - 1.3 * life * life - 0.2 * life)))
		many.set_instance_color(SPLASH_DROPS + i, Color(0.82, 0.93, 0.95, 0.85 * smoothstep(0.0, 0.15, life) * (1.0 - smoothstep(0.6, 1.0, life))))

static func _hash(i: int) -> float:
	return fposmod(sin(i * 12.9898) * 43758.5453, 1.0)

# --- the float ---

## A small book, its cover parted in two
## so cream pages show between, under a darker spine. Never see-through.
static func _booklet(piece: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "Float"
	piece.add_child(root)
	Parts.box(Vector3(0.16, 0.013, 0.22), COVER.darkened(0.08), Vector3(0, 0.0065, 0), root)
	Parts.box(Vector3(0.152, 0.04, 0.21), PAGES, Vector3(0.0, 0.033, 0), root)
	Parts.box(Vector3(0.16, 0.012, 0.22), COVER.lightened(0.08), Vector3(0, 0.059, 0), root)
	Parts.box(Vector3(0.028, 0.069, 0.224), COVER.darkened(0.3), Vector3(-0.072, 0.0335, 0), root)
	Parts.disc(0.035, 0.008, Parts.GOLD, Vector3(0.014, 0.068, -0.02), root)
	# It floats and moves: no floor shadow left behind where it was built.
	ContactShadows.set_off(root, true)
	return root

## Puts the float where it is `t` seconds into the loop: out of the mouth, a
## splash, down the run, nose first over the lip, tumbling away until it is too
## small to see. Returns where it floats (plan x and z) and how far along.
static func _float_book(book: Node3D, line: Array, run: float, level: float, t: float, lands: float) -> Vector3:
	var d := _along(run, t)
	var tau := maxf(t - AT_LIP, 0.0)
	var here := _walk(line, maxf(d, 0.0))
	var way := Vector2(here.z, here.w)
	var at := Vector2(here.x, here.y) + way * minf(d, 0.0)
	at += way.rotated(PI * 0.5) * 0.11 * sin(d * 1.4) * smoothstep(1.0, 2.2, d) * smoothstep(0.0, 1.2, run - d)
	var afloat := smoothstep(LANDS - 0.2, LANDS + 0.35, d)
	# It leaves the sill, dips as it lands and then bobs and rolls a little.
	var since := t - lands
	var dip := -0.07 * sin(clampf(since / 0.5, 0.0, 1.0) * PI)
	var bob := 0.016 * sin(TAU * 5.0 * t / LOOP) * afloat
	var near := smoothstep(run - 0.45, run, d)
	var y := level + lerpf(0.055, -0.03, afloat) + dip + bob + 0.07 * near
	var nose := 0.22 * sin(clampf((d - 0.0) / (LANDS + 0.25), 0.0, 1.0) * PI) + 0.42 * near + 3.4 * tau
	var yaw := atan2(way.x, way.y) + PI + 0.45 + afloat * 0.18 * sin(TAU * 2.0 * t / LOOP) + 1.3 * tau
	var roll := 0.09 * sin(TAU * 4.0 * t / LOOP) * afloat + 1.1 * tau
	var across := Vector3.UP.cross(_v(way, 0.0)).normalized()
	var turn := Basis(across, nose) * Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, -roll)
	var size := BOOK_SIZE * (1.0 - smoothstep(0.35, TUMBLE, tau))
	var middle := _v(at + way * (0.7 * tau), y - 0.35 * tau - 0.85 * tau * tau) + Vector3.UP * 0.031 * BOOK_SIZE
	book.visible = size > 0.05
	book.basis = turn.scaled(Vector3.ONE * maxf(size, 0.05))
	book.position = middle - book.basis * Vector3(0, 0.031, 0)
	return Vector3(at.x, at.y, d)
