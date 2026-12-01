extends RefCounted
## World kit: a hose run, the "hose" style of the landmark slot (kind
## "hose_run", content/dressing/prop_styles.gd). An odd weathered pipe of damp
## wooden staves, mossy on top, lashed with rope, lying low across the water on
## stakes and dipping out of sight where something stands in its way. A run is
## laid from the dressing's points like a fence is laid from its ends: one baked
## mesh in one shader (hose_run.gdshader), with its steam in a second
## (hose_steam.gdshader), three nodes however long it is.
##
## Spec fields: "at" [x, z] cm, "pts" [[dx, dz, y]...] cm from "at" (y above the
## floor level, negative under the water; smoothed through a curve),
## "radius" cm (11), "glow" 0 to 1.2 (how strongly it seeps and pulses; the
## world scales every run by a stage gain), "windows" (sight glasses with bubbles every
## so far), "vents" [{"at": 0..1 along it, "height": cm, optional "steam": 0..1.2}].
##
## Visual only: no collision, nothing a simulation, recording or fingerprint
## reads. Run toward the way it leads: the pulse and the bubbles travel from the
## first point to the last. Steam and pulse run on the owning world's clock
## (fog_marsh_world.gd), so Reduce motion holds them still.

const SessionRelease = preload("res://presentation/kit/session_release.gd")
const SHADER := preload("res://presentation/kit/hose_run.gdshader")
const STEAM_SHADER := preload("res://presentation/kit/hose_steam.gdshader")

## The pipe's radius (cm) and the sides (staves) it is round.
const RADIUS := 11.0
const STAVES := 8
## Metres between rings, and between the curve's samples.
const RING_STEP := 0.3
const CURVE_STEP := 0.12
## The rope lashings: every so far along, this wide (m) and this much thicker.
const LASH_EVERY := 1.3
const LASH_WIDTH := 0.08
const LASH_GROW := 1.16
## A sight glass: every so far, centred this far in, this long (m).
const WINDOW_EVERY := 4.6
const WINDOW_FIRST := 2.6
const WINDOW_LENGTH := 0.8
## Stakes under the pipe: every so far, down to this depth (m, the marsh's bed).
const STAKE_EVERY := 3.1
const STAKE_BED := -1.05
## A vent's riser: its radius (m) and the puffs each vent lets off.
const RISER_RADIUS := 0.07
const PUFFS := 4
## The wood, the moss, the slime under the waterline, the rope and the glass.
const WOOD := Color("5d4b38")
const WOOD_PALE := Color("7b6a52")
const MOSS := Color("6f8f4e")
const SLIME := Color("46603f")
const ROPE := Color("b09868")
const GLASS := Color("35564f")
## The clock a held world (Reduce motion) shows.
const REST_CLOCK := 2.3

static var _look: ShaderMaterial
static var _steam_look: ShaderMaterial

## Footprint of a run for the dressing's own checks: the box of its points.
static func extent(spec: Dictionary) -> Dictionary:
	var origin: Array = spec.get("at", [0, 0])
	var at := Vector2(float(origin[0]), float(origin[1])) / 100.0
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	var floor_y := INF
	var top_y := -INF
	for point: Array in spec.get("pts", [[0, 0, 0]]):
		var spot := at + Vector2(float(point[0]), float(point[1])) / 100.0
		low = low.min(spot)
		high = high.max(spot)
		floor_y = minf(floor_y, float(point[2]) / 100.0)
		top_y = maxf(top_y, float(point[2]) / 100.0)
	var reach := float(spec.get("radius", RADIUS)) / 100.0
	return {"rect": Rect2(low, high - low).grow(reach), "height": top_y - floor_y + reach * 2.0, "base": floor_y - reach, "flat": false}

## The run's centre line in metres, in the prop's own space (from "at"): the
## smoothed curve the pipe lies along. The clearance test reads it.
static func line(spec: Dictionary) -> PackedVector3Array:
	var points: Array = spec.get("pts", [])
	var control: Array[Vector3] = []
	for point: Array in points: control.append(Vector3(float(point[0]), float(point[2]), float(point[1])) / 100.0)
	return _curve(control)

## Builds the run under `root` (its foot at the prop's origin).
static func build(root: Node3D, spec: Dictionary) -> void:
	var path := line(spec)
	if path.size() < 2: return
	var seed := absi(hash("%s,%s" % [spec.get("at", [0, 0])[0], spec.get("at", [0, 0])[1]]))
	var radius := float(spec.get("radius", RADIUS)) / 100.0
	var glow := float(spec.get("glow", 0.5))
	var stations := _stations(path, radius, seed, bool(spec.get("windows", true)))
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tube(body, stations, glow, seed)
	_stakes(body, stations, seed)
	var vents: Array = spec.get("vents", [])
	var length: float = stations.back().u
	var mouths: Array = []
	for vent: Dictionary in vents:
		mouths.append(_riser(body, stations, float(vent.get("at", 0.5)) * length, float(vent.get("height", 60)) / 100.0, seed))
	var run := MeshInstance3D.new()
	run.name = "Hose"
	run.mesh = body.commit()
	run.material_override = look()
	run.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(run)
	if mouths.is_empty(): return
	var steam := SurfaceTool.new()
	steam.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(mouths.size()):
		_puffs(steam, mouths[index], float((vents[index] as Dictionary).get("steam", glow)), seed + index * 31)
	var wisps := MeshInstance3D.new()
	wisps.name = "Steam"
	wisps.mesh = steam.commit()
	wisps.material_override = steam_look()
	wisps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(wisps)

## The pipe's look, shared by every run as built. A world that moves it (its
## clock, its gain) takes its own copy first (Primitives.own_material's rule).
static func look() -> ShaderMaterial:
	if _look != null: return _look
	_look = ShaderMaterial.new()
	_look.shader = SHADER
	SessionRelease.on_exit(Callable(load("res://presentation/kit/hose_run.gd"), "release"))
	return _look

## The steam's look: it draws with the haze, over the fog sheet.
static func steam_look() -> ShaderMaterial:
	if _steam_look != null: return _steam_look
	_steam_look = ShaderMaterial.new()
	_steam_look.shader = STEAM_SHADER
	_steam_look.render_priority = 1
	SessionRelease.on_exit(Callable(load("res://presentation/kit/hose_run.gd"), "release"))
	return _steam_look

## Lets go of the shared looks (SessionRelease, at shutdown).
static func release() -> void:
	_look = null
	_steam_look = null

# --- The line -----------------------------------------------------------------

## Catmull-Rom through the control points, sampled every CURVE_STEP metres.
static func _curve(control: Array[Vector3]) -> PackedVector3Array:
	var result := PackedVector3Array()
	if control.size() < 2: return result
	for index in range(control.size() - 1):
		var before: Vector3 = control[maxi(index - 1, 0)]
		var from: Vector3 = control[index]
		var to: Vector3 = control[index + 1]
		var after: Vector3 = control[mini(index + 2, control.size() - 1)]
		var count := maxi(1, ceili(from.distance_to(to) / CURVE_STEP))
		for step in range(count):
			var t := float(step) / float(count)
			result.append(0.5 * ((2.0 * from) + (-before + to) * t + (2.0 * before - 5.0 * from + 4.0 * to - after) * t * t + (-before + 3.0 * from - 3.0 * to + after) * t * t * t))
	result.append(control.back())
	return result

## The rings of the pipe: {u (m along), pos, along (unit), radius, color kind}.
## A lashing or a window is two rings at one spot with different radii.
static func _stations(path: PackedVector3Array, radius: float, seed: int, windows: bool) -> Array[Dictionary]:
	var cumulative := PackedFloat32Array([0.0])
	for index in range(1, path.size()): cumulative.append(cumulative[index - 1] + path[index].distance_to(path[index - 1]))
	var length := cumulative[cumulative.size() - 1]
	var marks: Array[Dictionary] = []
	var lash := LASH_EVERY * (0.6 + 0.4 * _seeded(seed, 1))
	while lash < length - 0.3:
		marks.append({"u": lash, "kind": "lash"})
		lash += LASH_EVERY * (0.85 + 0.3 * _seeded(seed, int(lash * 10.0)))
	if windows:
		var at := WINDOW_FIRST + 1.5 * _seeded(seed, 9)
		while at < length - 0.8:
			var spot := _at(path, cumulative, at)
			# A window under the water would never be seen.
			if spot.pos.y > -0.02:
				marks = marks.filter(func(mark: Dictionary) -> bool: return absf(float(mark.u) - at) > WINDOW_LENGTH + 0.2)
				marks.append({"u": at, "kind": "window"})
			at += WINDOW_EVERY
	marks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.u) < float(b.u))
	var result: Array[Dictionary] = []
	var u := 0.0
	var next := 0
	while u <= length:
		var cut := INF
		if next < marks.size(): cut = float(marks[next].u) - (LASH_WIDTH if marks[next].kind == "lash" else WINDOW_LENGTH) * 0.5
		if u < cut:
			result.append(_ring(path, cumulative, u, radius, "wood"))
			u += RING_STEP
			continue
		var mark: Dictionary = marks[next]
		next += 1
		var half := (LASH_WIDTH if mark.kind == "lash" else WINDOW_LENGTH) * 0.5
		var start := maxf(float(mark.u) - half, 0.0)
		var stop := minf(float(mark.u) + half, length)
		if mark.kind == "lash":
			result.append(_ring(path, cumulative, start, radius, "wood"))
			result.append(_ring(path, cumulative, start, radius * LASH_GROW, "rope"))
			result.append(_ring(path, cumulative, stop, radius * LASH_GROW, "rope"))
			result.append(_ring(path, cumulative, stop, radius, "wood"))
		else:
			# Rope collars round the glass, the glass itself a touch narrower.
			result.append(_ring(path, cumulative, start, radius, "wood"))
			result.append(_ring(path, cumulative, start, radius * LASH_GROW, "rope"))
			result.append(_ring(path, cumulative, start + LASH_WIDTH, radius * LASH_GROW, "rope"))
			result.append(_ring(path, cumulative, start + LASH_WIDTH, radius * 0.96, "glass"))
			result.append(_ring(path, cumulative, stop - LASH_WIDTH, radius * 0.96, "glass"))
			result.append(_ring(path, cumulative, stop - LASH_WIDTH, radius * LASH_GROW, "rope"))
			result.append(_ring(path, cumulative, stop, radius * LASH_GROW, "rope"))
			result.append(_ring(path, cumulative, stop, radius, "wood"))
		u = stop + 0.001
	result.append(_ring(path, cumulative, length, radius, "wood"))
	return result

static func _at(path: PackedVector3Array, cumulative: PackedFloat32Array, u: float) -> Dictionary:
	var index := 1
	while index < cumulative.size() - 1 and cumulative[index] < u: index += 1
	var span := maxf(cumulative[index] - cumulative[index - 1], 0.0001)
	var t := clampf((u - cumulative[index - 1]) / span, 0.0, 1.0)
	var pos := path[index - 1].lerp(path[index], t)
	var along := (path[index] - path[index - 1]).normalized()
	return {"pos": pos, "along": along}

static func _ring(path: PackedVector3Array, cumulative: PackedFloat32Array, u: float, radius: float, kind: String) -> Dictionary:
	var spot := _at(path, cumulative, u)
	return {"u": u, "pos": spot.pos, "along": spot.along, "radius": radius, "kind": kind}

# --- The pipe -----------------------------------------------------------------

## Round vectors at a ring: right and up of the pipe's direction.
static func _frame(along: Vector3) -> Array[Vector3]:
	var right := along.cross(Vector3.UP)
	if right.length() < 0.01: right = along.cross(Vector3.RIGHT)
	right = right.normalized()
	var up := right.cross(along).normalized()
	return [right, up]

## The staves: each has three columns (its two edges and a middle pushed out a
## touch), so the pipe reads as boards, with a crack between each pair.
static func _tube(surface: SurfaceTool, stations: Array[Dictionary], glow: float, seed: int) -> void:
	var rings: Array = []
	for station: Dictionary in stations: rings.append(_ring_points(station, seed))
	for index in range(stations.size() - 1):
		var a: Dictionary = stations[index]
		var b: Dictionary = stations[index + 1]
		var window := 1.0 if a.kind == "glass" and b.kind == "glass" else 0.0
		for stave in range(STAVES):
			for half in range(2):
				var near := stave * 3 + half
				var far := near + 1
				var quad: Array = [rings[index][near], rings[index][far], rings[index + 1][far], rings[index + 1][near]]
				for corner: int in [0, 1, 2, 0, 2, 3]:
					var vertex: Dictionary = quad[corner]
					surface.set_color(vertex.color)
					surface.set_uv(Vector2(float(vertex.u), float(vertex.v)))
					surface.set_uv2(Vector2(window, glow if vertex.glows else 0.0))
					surface.set_normal(vertex.normal)
					surface.add_vertex(vertex.pos)

## The points round one ring: [{pos, normal, color, u, v, glows}], three a
## stave (its two edges and middle).
static func _ring_points(station: Dictionary, seed: int) -> Array:
	var frame := _frame(station.along)
	var points: Array = []
	var kind: String = station.kind
	for column in range(STAVES * 3):
		var stave := column / 3
		var part := column - stave * 3
		# Each stave is a touch rounder in the middle than at its edges.
		var across := float(stave) + (0.0 if part == 0 else 0.5 if part == 1 else 1.0)
		var angle := TAU * across / float(STAVES)
		var out: Vector3 = frame[0] * cos(angle) + frame[1] * sin(angle)
		var push := 1.04 if part == 1 and kind == "wood" else 1.0
		var pos: Vector3 = station.pos + out * float(station.radius) * push
		points.append({"pos": pos, "normal": out, "color": _color(kind, stave, float(station.u), out.y, pos.y, seed), "u": station.u, "v": across / float(STAVES), "glows": kind != "rope"})
	return points

## The vertex colour of the wood: each stave its own tone and length, moss
## creeping over the top, slime under the waterline.
static func _color(kind: String, stave: int, u: float, top: float, y: float, seed: int) -> Color:
	var shade: Color
	match kind:
		"rope": shade = ROPE * (0.88 + 0.12 * _seeded(seed, int(u * 40.0) + stave))
		"glass": shade = GLASS
		_:
			shade = WOOD.lerp(WOOD_PALE, 0.55 * _seeded(seed + stave * 7, int(u / 1.7)))
			var patch := _seeded(seed, int(u * 2.5) * 13 + stave) * 0.7 + 0.3 * sin(u * 0.8 + float(stave))
			shade = shade.lerp(MOSS, clampf(smoothstep(0.0, 0.8, top) * (0.55 + patch), 0.0, 0.95))
			if y < -0.02: shade = shade.lerp(SLIME, 0.7)
	shade.a = 1.0
	return shade.srgb_to_linear()

# --- Stakes, risers and steam -------------------------------------------------

## Leaning stakes under the pipe wherever it rides above the water.
static func _stakes(surface: SurfaceTool, stations: Array[Dictionary], seed: int) -> void:
	var next := STAKE_EVERY * 0.5
	for station: Dictionary in stations:
		if float(station.u) < next or station.kind != "wood": continue
		next += STAKE_EVERY * (0.85 + 0.3 * _seeded(seed, int(station.u * 10.0)))
		var pos: Vector3 = station.pos
		if pos.y < 0.0: continue
		var lean := Vector3(_seeded(seed, int(station.u * 7.0)) - 0.5, 0.0, _seeded(seed, int(station.u * 5.0)) - 0.5) * 0.12
		var top := pos - Vector3(0, float(station.radius) * 0.75, 0)
		_prism(surface, top, Vector3(top.x + lean.x, STAKE_BED, top.z + lean.z), 0.05, 0.034, Color("4a3b2c"), Color("6f8f4e"))

## A five-sided post from `top` down to `foot`, mossy at its head.
static func _prism(surface: SurfaceTool, top: Vector3, foot: Vector3, wide: float, narrow: float, wood: Color, moss: Color) -> void:
	var sides := 5
	for side in range(sides):
		var a0 := TAU * float(side) / float(sides)
		var a1 := TAU * float(side + 1) / float(sides)
		var corners: Array[Vector3] = [
			top + Vector3(cos(a0), 0, sin(a0)) * wide, top + Vector3(cos(a1), 0, sin(a1)) * wide,
			foot + Vector3(cos(a1), 0, sin(a1)) * narrow, foot + Vector3(cos(a0), 0, sin(a0)) * narrow]
		var normal := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		var tints: Array[Color] = [moss.lerp(wood, 0.3), moss.lerp(wood, 0.3), wood, wood]
		for corner: int in [0, 2, 1, 0, 3, 2]:
			surface.set_color(tints[corner].srgb_to_linear())
			surface.set_uv(Vector2.ZERO)
			surface.set_uv2(Vector2.ZERO)
			surface.set_normal(normal)
			surface.add_vertex(corners[corner])

## A short upright pipe off the run at `u` metres, `height` metres tall, with a
## flared mossy cap; returns its mouth. The run's rings are cut straight up.
static func _riser(surface: SurfaceTool, stations: Array[Dictionary], u: float, height: float, seed: int) -> Vector3:
	var base := stations[0].pos as Vector3
	var radius := float(stations[0].radius)
	for station: Dictionary in stations:
		if float(station.u) >= u:
			base = station.pos
			radius = float(station.radius)
			break
	var rings: Array[Dictionary] = []
	var stops := [[0.0, RISER_RADIUS, "wood"], [height * 0.45, RISER_RADIUS, "wood"], [height * 0.45, RISER_RADIUS * LASH_GROW, "rope"], [height * 0.45 + LASH_WIDTH, RISER_RADIUS * LASH_GROW, "rope"], [height * 0.45 + LASH_WIDTH, RISER_RADIUS, "wood"], [height - 0.1, RISER_RADIUS, "wood"], [height - 0.1, RISER_RADIUS * 1.5, "wood"], [height, RISER_RADIUS * 1.35, "wood"]]
	for stop: Array in stops:
		rings.append({"u": 0.0, "pos": base + Vector3(0, float(stop[0]) + radius * 0.5, 0), "along": Vector3.UP, "radius": float(stop[1]), "kind": stop[2]})
	_tube(surface, rings, 0.0, seed + 5)
	return base + Vector3(0, height + radius * 0.5, 0)

## Puffs of steam over `mouth`, staggered through their rise.
static func _puffs(surface: SurfaceTool, mouth: Vector3, strength: float, seed: int) -> void:
	for puff in range(PUFFS):
		var phase := float(puff) / float(PUFFS) + 0.08 * _seeded(seed, puff)
		var size := 0.3 + 0.1 * _seeded(seed, puff + 9)
		var drift := (_seeded(seed, puff + 17) - 0.3) * 0.5
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			surface.set_color(Color(phase, size, drift, strength))
			surface.set_uv(corner)
			surface.set_normal(Vector3.BACK)
			surface.add_vertex(mouth)

static func _seeded(seed: int, salt: int) -> float:
	var mixed := absi(hash("%d:%d" % [seed, salt]))
	return float(mixed % 1000) / 999.0
