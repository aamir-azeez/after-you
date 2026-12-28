extends RefCounted
## World kit: a hose run, the "hose" style of the landmark slot (kind
## "hose_run", content/dressing/prop_styles.gd). An odd chunky pipe of damp
## dark wooden staves with iron bands, a little moss on top, riding the water on
## stakes with a slight sag between them and dipping out of sight where something
## stands in its way. A run is laid from the dressing's points like a fence is laid
## from its ends: one baked mesh in one shader (hose_run.gdshader), its steam in a
## second (hose_steam.gdshader) and its glow halos and drips in a third
## (hose_fx.gdshader, added light): five nodes however long it is (the unseen "Feet" marker for the water kit included).
##
## Spec fields: "at" [x, z] cm, "pts" [[dx, dz, y]...] cm from "at" (y above the
## floor level, negative under the water; smoothed through a curve),
## "radius" cm (22), "glow" 0 to 1.2 (how strongly it seeps and pulses; the
## world scales every run by a stage gain), "windows" (sight glasses with bubbles every
## so far, each with a halo), "vents" [{"at": 0..1 along it, "height": cm, optional "steam": 0..1.2}].
##
## Visual only: no collision, nothing a simulation, recording or fingerprint
## reads. Run toward the way it leads: a bright pulse and the bubbles travel from
## the first point to the last, the pulse thinning into the fog as it goes. Steam and pulse run on the owning world's clock
## (fog_marsh_world.gd), so Reduce motion holds them still. Under a fog cover it fogs like any
## prop: the pipe is solid, and its steam and glow draw at the look's "glow_order" (the spec's,
## island_world.gd), under the cover as a lamp's light on the ground does.

const LazyScripts = preload("res://services/lazy_scripts.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const DefinitionGeometry = preload("res://presentation/kit/definition_geometry.gd")
const SoftMist = preload("res://presentation/kit/soft_mist.gd")
const SHADER := preload("res://presentation/kit/hose_run.gdshader")
const STEAM_SHADER := preload("res://presentation/kit/hose_steam.gdshader")
const FX_SHADER := preload("res://presentation/kit/hose_fx.gdshader")

## On a run's mesh: its centre line. A talk's camera keeps it from behind a face (presentation/talk/talk_stock.gd).
const RUN_META := &"runs_along"
## The pipe's radius (cm) and the sides (staves) it is round.
const RADIUS := 22.0
const STAVES := 8
## Metres between rings, and between the curve's samples.
const RING_STEP := 0.3
const CURVE_STEP := 0.12
## The iron bands: every so far along, this wide (m) and this much thicker.
const LASH_EVERY := 1.7
const LASH_WIDTH := 0.13
const LASH_GROW := 1.1
## A sight glass: every so far, centred this far in, this long (m).
const WINDOW_EVERY := 5.2
const WINDOW_FIRST := 2.4
const WINDOW_LENGTH := 1.3
## Stakes under the pipe: every so far, down to this depth (m): a hand under the water's surface (-0.1), where the shader fades them and the water's foam rings each foot (foot_discs).
## The pipe rides LIFT (m) above the points the dressing gives, which keeps it
## clear of the water, and sags SAG (m) midway between two stakes.
const STAKE_EVERY := 3.2
const STAKE_BED := -0.22
## A stake foot's footprint disc radius (m; foot_discs).
const STAKE_FOOT := 0.09
const LIFT := 0.36
const SAG := 0.07
## Every end of a run goes under the water: at DIVE (m) the lift is gone and the pipe's top is under
## the water's surface (-0.1). An end the dressing leaves higher gets one more point past it, along
## its own way, DIVE_SLOPE metres out for each metre it drops, so no pipe ever stops in the air.
const DIVE := -0.36
const DIVE_SLOPE := 2.5
## A vent's riser: its radius (m) and the puffs each vent lets off. It ends in an iron rain cap, the
## steam escaping from under it.
const RISER_RADIUS := 0.11
const PUFFS := 3
## A pulse card's spacing and size (m), and a window halo's size.
const CARD_EVERY := 1.5
const CARD_SIZE := 0.55
const HALO_SIZE := 1.5
## A drip's size (m) and the share of the spans between stakes that drip.
const DRIP_SIZE := 0.035
const DRIP_SHARE := 0.6
## The wood, the moss, the slime under the waterline, the iron and the glass.
const WOOD := Color("3a2d22")
const WOOD_PALE := Color("52412e")
const MOSS := Color("4c6638")
const SLIME := Color("2b3a2b")
const IRON := Color("25292b")
const RUST := Color("6b3a24")
const GLASS := Color("3d7a6e")
## The marsh's glowing fluid, the one green every glow of its pipes draws in and the Fog Marsh ending's fuel (tank, hoses, gauge) takes too.
const FLUID_HEX := "9edb7a"
const FLUID := Color(FLUID_HEX)
## The clock a held world (Reduce motion) shows.
const REST_CLOCK := 2.3
## Steam drift (m) and thickness are packed into 8-bit vertex colour: drift from -DRIFT_MIN over DRIFT_SPAN, thickness up to STEAM_MAX.
const DRIFT_MIN := 0.15
const DRIFT_SPAN := 0.5
const STEAM_MAX := 1.2
## The glow and steam meshes only hold their anchor points: their shaders move the cards, so the box is grown to match.
const CARD_MARGIN := 1.5

static var _look: ShaderMaterial
static var _steam_looks: Dictionary = {}
static var _fx_looks: Dictionary = {}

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
## smoothed curve the pipe lies along, lifted clear of the water and sagging between its stakes. The clearance test reads it.
static func line(spec: Dictionary) -> PackedVector3Array:
	var points: Array = spec.get("pts", [])
	var control: Array[Vector3] = []
	for point: Array in points: control.append(Vector3(float(point[0]), float(point[2]), float(point[1])) / 100.0)
	if control.size() >= 2: _dive(control)
	return _riding(_curve(control))

## Takes each end of `control` under the water (DIVE), past where it stops if it stops higher.
static func _dive(control: Array[Vector3]) -> void:
	for end: int in [control.size() - 1, 0]:
		var at := control[end]
		if at.y <= DIVE + 0.001: continue
		var inward := control[1] if end == 0 else control[end - 1]
		var away := Vector3(at.x - inward.x, 0.0, at.z - inward.z).normalized()
		var past := at + away * maxf(0.15, (at.y - DIVE) * DIVE_SLOPE)
		past.y = DIVE
		if end == 0: control.push_front(past)
		else: control.append(past)

## Builds the run under `root` (its foot at the prop's origin). Its meshes are kept for the
## session: a level shows most of its runs again on every later stage.
static func build(root: Node3D, spec: Dictionary) -> void:
	var key := ["hose", spec.get("at"), spec.get("pts"), spec.get("radius"), spec.get("glow"), spec.get("windows"), spec.get("vents")]
	var made: Dictionary = DefinitionGeometry.kept(key) if DefinitionGeometry.has(key) else DefinitionGeometry.keep(key.duplicate(true), _meshes(spec))
	if made.is_empty(): return
	_add(root, "Hose", made.hose, look())
	foot_discs(root, made.feet)
	_add(root, "Fx", made.fx, fx_look(spec.get("glow_order")))
	if made.has("steam"): _add(root, "Steam", made.steam, steam_look(spec.get("glow_order")))

## A run's meshes: {"hose", "feet" (its stakes' foot_discs), "fx", "steam" (with a vent)}; {} for a run of no length.
static func _meshes(spec: Dictionary) -> Dictionary:
	var path := line(spec)
	if path.size() < 2: return {}
	var cumulative := _cumulative(path)
	var seed := absi(hash("%s,%s" % [spec.get("at", [0, 0])[0], spec.get("at", [0, 0])[1]]))
	var radius := float(spec.get("radius", RADIUS)) / 100.0
	var glow := float(spec.get("glow", 0.5))
	var stations := _stations(path, cumulative, radius, seed, bool(spec.get("windows", true)))
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tube(body, stations, glow, seed)
	var feet := _stakes(body, path, cumulative, radius, seed)
	var vents: Array = spec.get("vents", [])
	var length: float = stations.back().u
	var mouths: Array = []
	for vent: Dictionary in vents:
		mouths.append(_riser(body, stations, float(vent.get("at", 0.5)) * length, float(vent.get("height", 60)) / 100.0, seed))
	var marks: Array = []
	for foot: Vector3 in feet: marks.append(Vector3(foot.x, foot.z, STAKE_FOOT))
	var fx := SurfaceTool.new()
	fx.begin(Mesh.PRIMITIVE_TRIANGLES)
	_fx(fx, path, cumulative, stations, radius, glow, seed)
	var hose := body.commit()
	hose.set_meta(RUN_META, path)
	var made := {"hose": hose, "feet": marks, "fx": fx.commit()}
	if mouths.is_empty(): return made
	var steam := SurfaceTool.new()
	steam.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(mouths.size()):
		_puffs(steam, mouths[index], float((vents[index] as Dictionary).get("steam", glow)), seed + index * 31)
	made["steam"] = steam.commit()
	return made

## A puff of steam off a stack: one "Steam" node under `root` with its vent at `mouth`
## (the owning world gives it the steam look's clock and gain, as for a run's own vents).
static func steam_at(root: Node3D, mouth: Vector3, strength: float, seed: int, billow := 1.0, order: Variant = null) -> void:
	var steam := SurfaceTool.new()
	steam.begin(Mesh.PRIMITIVE_TRIANGLES)
	_puffs(steam, mouth, strength, seed, billow)
	_add(root, "Steam", steam.commit(), steam_look(order))

static func _add(root: Node3D, node_name: String, mesh: ArrayMesh, material: ShaderMaterial) -> void:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if node_name != "Hose": node.extra_cull_margin = CARD_MARGIN
	root.add_child(node)

## The pipe's look, shared by every run as built. A world that moves it (its
## clock, its gain) takes its own copy first (Primitives.own_material's rule).
static func look() -> ShaderMaterial:
	if _look != null: return _look
	_look = ShaderMaterial.new()
	_look.shader = SHADER
	SessionRelease.on_exit(Callable(LazyScripts.fetch("res://presentation/kit/hose_run.gd"), "release"))
	return _look

## The steam's look and the glow's (added light: halos, pulse and drips), one shared copy for
## each draw order: `order` is the spec's "glow_order" (a world's look under a fog cover, so
## the fog lies over them as over the pipe), or with the haze when there is none.
static func steam_look(order: Variant = null) -> ShaderMaterial:
	return _shared(_steam_looks, STEAM_SHADER, order)

static func fx_look(order: Variant = null) -> ShaderMaterial:
	return _shared(_fx_looks, FX_SHADER, order)

static func _shared(looks: Dictionary, shader: Shader, order: Variant) -> ShaderMaterial:
	var priority := SoftMist.GLOW_ORDER if order == null else int(order)
	if not looks.has(priority):
		var look := ShaderMaterial.new()
		look.shader = shader
		look.render_priority = priority
		if shader == FX_SHADER: look.set_shader_parameter("glow_color", FLUID)
		SessionRelease.on_exit(Callable(LazyScripts.fetch("res://presentation/kit/hose_run.gd"), "release"))
		looks[priority] = look
	return looks[priority]

## Lets go of the shared looks (SessionRelease, at shutdown).
static func release() -> void:
	_look = null
	_steam_looks.clear()
	_fx_looks.clear()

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

## The curve as the pipe rides it: lifted clear of the water and sagging midway
## between stakes (a dive stays under: it is lifted by how dry it is).
static func _riding(path: PackedVector3Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	var u := 0.0
	for index in range(path.size()):
		if index > 0: u += path[index].distance_to(path[index - 1])
		var spot := path[index]
		var dry := clampf((spot.y * 100.0 + 30.0) / 28.0, 0.0, 1.0)
		spot.y += (LIFT - SAG * sin(PI * fposmod(u / STAKE_EVERY, 1.0))) * dry
		result.append(spot)
	return result

static func _cumulative(path: PackedVector3Array) -> PackedFloat32Array:
	var cumulative := PackedFloat32Array([0.0])
	for index in range(1, path.size()): cumulative.append(cumulative[index - 1] + path[index].distance_to(path[index - 1]))
	return cumulative

## Where the stakes stand (m along): every STAKE_EVERY, wherever the pipe rides clear of the water.
static func _stake_spots(path: PackedVector3Array, cumulative: PackedFloat32Array, radius: float) -> PackedFloat32Array:
	var spots := PackedFloat32Array()
	var length := cumulative[cumulative.size() - 1]
	var at := STAKE_EVERY
	while at < length - 0.3:
		if _at(path, cumulative, at).pos.y > radius * 0.5: spots.append(at)
		at += STAKE_EVERY
	return spots

## The rings of the pipe: {u (m along), pos, along (unit), radius, color kind}.
## A lashing or a window is two rings at one spot with different radii.
static func _stations(path: PackedVector3Array, cumulative: PackedFloat32Array, radius: float, seed: int, windows: bool) -> Array[Dictionary]:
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
			if spot.pos.y > radius * 0.5:
				marks = marks.filter(func(mark: Dictionary) -> bool: return absf(float(mark.u) - at) > WINDOW_LENGTH + 0.2)
				marks.append({"u": at, "kind": "window"})
			at += WINDOW_EVERY
	# An iron band where each stake holds the pipe (a lashing close to it goes).
	for stake in _stake_spots(path, cumulative, radius):
		if marks.any(func(mark: Dictionary) -> bool: return mark.kind == "window" and absf(float(mark.u) - stake) < WINDOW_LENGTH * 0.5 + 0.2): continue
		marks = marks.filter(func(mark: Dictionary) -> bool: return mark.kind != "lash" or absf(float(mark.u) - stake) > 0.45)
		marks.append({"u": stake, "kind": "lash"})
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
			result.append(_ring(path, cumulative, start, radius * LASH_GROW, "iron"))
			result.append(_ring(path, cumulative, stop, radius * LASH_GROW, "iron"))
			result.append(_ring(path, cumulative, stop, radius, "wood"))
		else:
			# Iron collars round the glass, the glass itself a touch narrower.
			result.append(_ring(path, cumulative, start, radius, "wood"))
			result.append(_ring(path, cumulative, start, radius * LASH_GROW, "iron"))
			result.append(_ring(path, cumulative, start + LASH_WIDTH, radius * LASH_GROW, "iron"))
			result.append(_ring(path, cumulative, start + LASH_WIDTH, radius * 0.96, "glass"))
			result.append(_ring(path, cumulative, stop - LASH_WIDTH, radius * 0.96, "glass"))
			result.append(_ring(path, cumulative, stop - LASH_WIDTH, radius * LASH_GROW, "iron"))
			result.append(_ring(path, cumulative, stop, radius * LASH_GROW, "iron"))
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
	# UV2.x: 10 in a window, plus this run's own share of the pulse's cycle (0 to 1).
	var offset := _seeded(seed, 77) * 0.99
	for station: Dictionary in stations: rings.append(_ring_points(station, seed))
	for index in range(stations.size() - 1):
		var a: Dictionary = stations[index]
		var b: Dictionary = stations[index + 1]
		var window := 10.0 if a.kind == "glass" and b.kind == "glass" else 0.0
		var from: _Ring = rings[index]
		var to: _Ring = rings[index + 1]
		for stave in range(STAVES):
			for half in range(2):
				var near := stave * 3 + half
				var far := near + 1
				_ring_vertex(surface, from, near, window + offset, glow)
				_ring_vertex(surface, from, far, window + offset, glow)
				_ring_vertex(surface, to, far, window + offset, glow)
				_ring_vertex(surface, from, near, window + offset, glow)
				_ring_vertex(surface, to, far, window + offset, glow)
				_ring_vertex(surface, to, near, window + offset, glow)

static func _ring_vertex(surface: SurfaceTool, ring: _Ring, column: int, share: float, glow: float) -> void:
	surface.set_color(ring.colors[column])
	surface.set_uv(ring.uvs[column])
	surface.set_uv2(Vector2(share, glow if ring.glows else 0.0))
	surface.set_normal(ring.normals[column])
	surface.add_vertex(ring.spots[column])

## The points round one ring, three a stave (its two edges and middle).
class _Ring:
	var spots := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var glows := false

static func _ring_points(station: Dictionary, seed: int) -> _Ring:
	var frame := _frame(station.along)
	var right := frame[0]
	var up := frame[1]
	var ring := _Ring.new()
	var kind: String = station.kind
	var centre: Vector3 = station.pos
	var radius := float(station.radius)
	var u := float(station.u)
	ring.glows = kind != "iron"
	for stave in range(STAVES):
		var tone := _tone(kind, stave, u, seed)
		var moss := _moss(stave, u, seed) if kind == "wood" else 0.0
		for part in range(3):
			# Each stave is a touch rounder in the middle than at its edges.
			var across := float(stave) + (0.0 if part == 0 else 0.5 if part == 1 else 1.0)
			var angle := TAU * across / float(STAVES)
			var out := right * cos(angle) + up * sin(angle)
			var push := 1.04 if part == 1 and kind == "wood" else 1.0
			var pos := centre + out * radius * push
			var shade := tone
			# Moss creeps over the top of the wood, slime lies under the waterline.
			if kind == "wood":
				shade = shade.lerp(MOSS, clampf(smoothstep(0.0, 0.8, out.y) * moss, 0.0, 0.8))
				if pos.y < -0.02: shade = shade.lerp(SLIME, 0.7)
			shade.a = 1.0
			ring.spots.append(pos)
			ring.normals.append(out)
			ring.colors.append(shade.srgb_to_linear())
			ring.uvs.append(Vector2(u, across / float(STAVES)))
	return ring

## A stave's own tone at `u` metres along: every board of the wood is its own length and shade.
static func _tone(kind: String, stave: int, u: float, seed: int) -> Color:
	match kind:
		"iron": return IRON.lerp(RUST, 0.4 * _seeded(seed, int(u * 40.0) + stave))
		"glass": return GLASS
	return WOOD.lerp(WOOD_PALE, 0.55 * _seeded(seed + stave * 7, int(u / 1.7)))

## How thick the moss may grow on a stave's top at `u` metres along.
static func _moss(stave: int, u: float, seed: int) -> float:
	var patch := _seeded(seed, int(u * 2.5) * 13 + stave) * 0.7 + 0.3 * sin(u * 0.8 + float(stave))
	return 0.3 + patch * 0.6

# --- Stakes, risers and steam -------------------------------------------------

## Leaning stakes under the pipe wherever it rides above the water, each capped with iron.
static func _stakes(surface: SurfaceTool, path: PackedVector3Array, cumulative: PackedFloat32Array, radius: float, seed: int) -> Array[Vector3]:
	var feet: Array[Vector3] = []
	for at in _stake_spots(path, cumulative, radius):
		var pos: Vector3 = _at(path, cumulative, at).pos
		var lean := Vector3(_seeded(seed, int(at * 7.0)) - 0.5, 0.0, _seeded(seed, int(at * 5.0)) - 0.5) * 0.12
		var top := pos - Vector3(0, radius * 0.85, 0)
		_prism(surface, top, Vector3(top.x + lean.x, STAKE_BED, top.z + lean.z), 0.085, 0.06, Color("33291f"), Color("4c6638"))
		_prism(surface, top + Vector3(0, 0.04, 0), top - Vector3(0, 0.05, 0), 0.105, 0.105, IRON, IRON)
		feet.append(Vector3(top.x + lean.x, 0.0, top.z + lean.z))
	return feet

## Round footprints for the water kit (water_look.gd `_standing_boxes`): one unseen node under
## `root` (draw layers 0, so nothing renders it) holding every foot as [x, z, radius] in its
## "water_feet" meta. The water meets each foot as it meets a post: its foam rings it. The baked
## meshes here carry no footprint of their own (a shader mesh is skipped there), so the stakes,
## legs and pipe ends mark their own, all in one node however many there are.
static func foot_discs(root: Node3D, feet: Array) -> void:
	if feet.is_empty(): return
	var node := MeshInstance3D.new()
	node.name = "Feet"
	var marker := BoxMesh.new()
	marker.size = Vector3.ONE * 0.01
	node.mesh = marker
	node.layers = 0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta(&"water_feet", feet)
	root.add_child(node)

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
	var stops := [[0.0, RISER_RADIUS, "wood"], [height * 0.45, RISER_RADIUS, "wood"], [height * 0.45, RISER_RADIUS * LASH_GROW, "iron"], [height * 0.45 + LASH_WIDTH, RISER_RADIUS * LASH_GROW, "iron"], [height * 0.45 + LASH_WIDTH, RISER_RADIUS, "wood"], [height - 0.1, RISER_RADIUS, "wood"], [height - 0.1, RISER_RADIUS * 1.5, "iron"], [height - 0.04, RISER_RADIUS * 1.5, "iron"], [height - 0.04, RISER_RADIUS * 0.7, "iron"], [height + 0.04, RISER_RADIUS * 0.7, "iron"], [height + 0.04, RISER_RADIUS * 2.4, "iron"], [height + 0.13, RISER_RADIUS * 0.35, "iron"], [height + 0.14, 0.0, "iron"]]
	for stop: Array in stops:
		rings.append({"u": 0.0, "pos": base + Vector3(0, float(stop[0]) + radius * 0.5, 0), "along": Vector3.UP, "radius": float(stop[1]), "kind": stop[2]})
	_tube(surface, rings, 0.0, seed + 5)
	return base + Vector3(0, height + radius * 0.5, 0)

## Puffs of steam over `mouth`, staggered through their rise.
static func _puffs(surface: SurfaceTool, mouth: Vector3, strength: float, seed: int, billow := 1.0) -> void:
	for puff in range(PUFFS):
		var phase := float(puff) / float(PUFFS) + 0.08 * _seeded(seed, puff)
		var size := (0.3 + 0.1 * _seeded(seed, puff + 9)) * billow
		var drift := (_seeded(seed, puff + 17) - 0.3) * 0.5
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			# Vertex colours are 8-bit 0..1: drift and strength are packed into that range (hose_steam.gdshader unpacks them).
			surface.set_color(Color(phase, size, (drift + DRIFT_MIN) / DRIFT_SPAN, clampf(strength / STEAM_MAX, 0.0, 1.0)))
			surface.set_uv(corner)
			surface.set_normal(Vector3.BACK)
			surface.add_vertex(mouth)

## The glow's cards (hose_fx.gdshader): a halo round each window, a soft card
## every CARD_EVERY metres that lights as the pulse goes by, and a drip under the
## sag between stakes. The shader's vertex data is in _card.
static func _fx(surface: SurfaceTool, path: PackedVector3Array, cumulative: PackedFloat32Array, stations: Array[Dictionary], radius: float, glow: float, seed: int) -> void:
	var share := _seeded(seed, 77) * 0.99
	var length := cumulative[cumulative.size() - 1]
	for index in range(stations.size() - 1):
		var a: Dictionary = stations[index]
		var b: Dictionary = stations[index + 1]
		if a.kind == "glass" and b.kind == "glass": _card(surface, ((a.pos as Vector3) + (b.pos as Vector3)) * 0.5, share, HALO_SIZE, 0.5, glow, (float(a.u) + float(b.u)) * 0.5, 0.0)
	var at := CARD_EVERY * 0.5
	while at < length - 0.3:
		var spot: Vector3 = _at(path, cumulative, at).pos
		if spot.y > radius * 0.5: _card(surface, spot, share, CARD_SIZE, 0.0, glow, at, 0.0)
		at += CARD_EVERY
	var span := 0
	while (float(span) + 0.5) * STAKE_EVERY < length - 0.3:
		var mid := (float(span) + 0.5) * STAKE_EVERY
		var spot: Vector3 = _at(path, cumulative, mid).pos
		if _seeded(seed, span + 30) <= DRIP_SHARE and spot.y > radius + 0.1:
			_card(surface, spot - Vector3(0, radius * 0.98, 0), _seeded(seed, span + 40), DRIP_SIZE, 1.0, glow, mid, spot.y - radius * 0.98)
		span += 1

## One camera-facing card at `spot` (the shader lifts its corners). COLOR (8 bits a
## channel): r `share` of the pulse cycle, g `size` m over 2, b `bright` on its own,
## a `glow` over 1.2; UV the corner; UV2 `along` m and `fall` m (more than 0 makes it a drip).
static func _card(surface: SurfaceTool, spot: Vector3, share: float, size: float, bright: float, glow: float, along: float, fall: float) -> void:
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		surface.set_color(Color(share, size / 2.0, bright, glow / 1.2))
		surface.set_uv(corner)
		surface.set_uv2(Vector2(along, fall))
		surface.set_normal(Vector3.BACK)
		surface.add_vertex(spot)

static func _seeded(seed: int, salt: int) -> float:
	var mixed := absi(hash("%d:%d" % [seed, salt]))
	return float(mixed % 1000) / 999.0
