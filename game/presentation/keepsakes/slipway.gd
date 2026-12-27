extends "res://presentation/keepsakes/keepsake_builder.gd"
## The Turn of the Tide keepsake: a slipway into a walled harbour pool. The pip
## hops into the rowboat at its foot, the hand winch hauls them up, the hook
## slips and they run down into the water with a splash; the pip hops out over
## the wall and the empty boat drifts back to the slip. A tap runs the boat
## alone. Together: an empty mint boat rocks in the splash. Hard: a much taller
## slip. Together Hard: a harbour lantern and its string of lamps light.
##
## The whole run is posed by time alone (_drive()). The boat's foam is cut from
## its real hull wherever it meets the water (kit/hull_outline.gd live()).
const P = preload("res://presentation/keepsakes/keepsake_parts.gd")
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const PipWearKit = preload("res://presentation/kit/pip_wear_kit.gd")
const WaterLook = preload("res://presentation/kit/water_look.gd")
const Looks = preload("res://content/water/looks.gd")
const Foam = preload("res://presentation/kit/waterline_foam.gd")
const HullOutline = preload("res://presentation/kit/hull_outline.gd")
const Floats = preload("res://presentation/kit/floats.gd")
const SplashBurst = preload("res://presentation/kit/splash_burst.gd")
const Goal = preload("res://presentation/kit/pieces/goal.gd")
const ROWBOAT := "res://assets/models/rowboat.glb"
const BITS := "res://assets/models/harbour_bits.glb"
const WINCH := "res://assets/models/winch.glb"

const SAND := Color("f4ddb0")
const PEACH := Color("f0a57c")
const COPING := Color("f2d3a6")
const WALL := Color("c99f7c")
const BED := Color("9b8a6c")
const TIMBER := Color("a97c55")
const TIMBER_DARK := Color("6e5038")
const TIMBER_LIGHT := Color("cfa876")
const ROPE := Color("dcc494")
const IRON := Color("536979")
const BRASS := Color("c9a24a")
const HARBOUR := Color(0.25, 0.42, 0.47, 0.9)
## The harbour lamps: dark until lit, then warm yellow with a soft glow.
const LAMP_DARK := Color("6f6558")
const GLASS_DARK := Color("4c4a46")
const PANE_DARK := Color(0.32, 0.36, 0.38, 0.6)
const LAMP_LIT := Color("ffc23d")
const STRING_LAMPS := 7
const LANTERN_Z := 0.1
const BOAT := {"hull": Color("96704f"), "strake": Color("c48a5c"), "inside": Color("8a6848"), "rim": Color("eecb94"), "seat": Color("e2bd8a"), "oar": Color("eed9ab")}
const MINT_BOAT := {"hull": Color("5fae9c"), "strake": Color("91d6c6"), "inside": Color("cfa876"), "rim": Color("fff0cf"), "seat": Color("e2bd8a"), "oar": Color("eed9ab")}

## The pool's plan and its water.
const POOL := Rect2(-0.1, -1.38, 2.2, 2.33)
const WATER := 0.25
const BACK_WALL := 0.40
const FRONT_WALL := 0.27
## The slip's foot, and its head's height plain and on Hard.
const FOOT := Vector3(-0.1, 0.20, 0.2)
const HEAD_X := -1.35
const HIGH := 0.72
const TALL := 1.38
const SIZE := 1.32
const STERN := Vector3(-0.76, 0.33, 0)
## The empty mint boat: small and well back, so the pip never covers it, and
## clear of the right wall as it rocks.
const MATE := 0.8
const MATE_AT := Vector3(1.48, 0.0, -1.06)
const MATE_YAW := PI - 0.15
## Where the pip boards from, sits, and hops out to, over the front wall.
const START := Vector3(-0.4, 0, 1.25)
const SEAT := Vector3(-0.26, 0.2, 0)
const LOOK := Vector3(0.9, 0, 0.45)
const HAULED_LOOK := Vector3(0, 0, 1)
const OUT_Z := 1.35
## The run, in seconds: aboard, hauled up, the hook slips, the splash, the pip
## out, and the empty boat drifting back to the slip.
const BOARD_FROM := 0.15
const BOARDED := 0.55
const HAUL := Vector2(0.7, 2.25)
const SLIP := 2.65
const WET := 3.15
const SPLASH := 3.25
const ROCKS := 3.55
const OUT := 3.85
const OUT_TIME := 0.45
const DRIFT := Vector2(4.3, 5.2)
const END := 5.25
## The upgrades happen during the ride, so their beats only fill it up to END.
const UPGRADE_TIMES := {"together": 0.35, "hard": 0.2, "top": 0.25}
## The way to the Home camera in the keepsake's frame, for the drops' aim.
const TOWARD := Vector3(0, 0.67, 0.74)

func build(root: Node3D, state: Dictionary) -> Dictionary:
	var hard: bool = state.get("hard", false)
	var high := TALL if hard else HIGH
	_pool(root)
	_terrace(root, high, hard)
	var tilt := atan2(high - FOOT.y, FOOT.x - HEAD_X)
	# The winch, and the rope it hauls by.
	var winch := P.pivot(root, Vector3(-1.77, high + 0.08, -0.03), "Winch")
	winch.scale = Vector3.ONE * 1.2
	var colors := {"stone": P.STONE, "wood": TIMBER, "metal": IRON, "wood_dark": TIMBER_DARK, "rope": ROPE}
	Models.still(WINCH, "winch_frame", colors, winch)
	var drum := P.pivot(winch, Vector3(0, 0.42, -0.15), "Drum")
	Models.moving(WINCH, "winch_drum", colors, drum, false)
	var rope := P.pivot(root, Vector3.ZERO, "Rope")
	# The rope's stretches (over the terrace's lip, down the boards, onto the
	# water), then the hook's ring.
	var stretches: Array[MeshInstance3D] = []
	for index in range(4): stretches.append(Primitives.mesh_node(Primitives.cached_box(Vector3(0.028, 0.028, 1.0)), P.mat(ROPE), Vector3.ZERO, rope))
	var hook := P.ring(rope, 0.045, 0.018, BRASS, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	for part: MeshInstance3D in stretches + [hook]:
		part.set_meta("rope", true)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ship := P.pivot(root, FOOT, "Boat")
	_boat(ship, SIZE, BOAT)
	var meshes := HullOutline.meshes_of(ship)
	_dry(ship, meshes, SIZE)
	var box := AABB()
	for entry: Array in meshes: box = box.merge((entry[1] as Transform3D) * (entry[0] as Mesh).get_aabb())
	var geo := {"high": high, "tilt": tilt, "reach": box.end.x, "wide": box.end.z, "meshes": meshes, "hard": hard, "together": bool(state.get("together", false))}
	# The boat's foam, two stretches laid a little apart so it reads thick.
	var wake := P.pivot(root, Vector3.ZERO, "Wake")
	var wet := Foam.build(wake)
	for index in range(2): wet.ring(Vector3.ZERO, Vector2(0.4, 0.4), 0.85, 1.0)
	wet.commit()
	geo["wet"] = wet
	var parts := {"ship": ship, "rope": rope, "drum": drum, "wake": wake, "water": _water(root), "geo": geo}
	if geo.together: _mate(root, parts, geo)
	if state.get("top", false): _lamps(root, parts)
	# A barrel and a bollard from the foreshore.
	Models.still(BITS, "barrel", {"stave": TIMBER_LIGHT, "hoop": TIMBER_DARK, "lid": TIMBER}, P.pivot(root, Vector3(-1.65, 0.06, 1.0), "Barrel"))
	Models.still(BITS, "bollard", {"iron": IRON, "rope": ROPE}, P.pivot(root, Vector3(-1.1, 0.06, 1.05), "Bollard"))
	_drive(parts, 0.0)
	return parts

# --- the still harbour ---------------------------------------------------------

func _pool(root: Node3D) -> void:
	var a := POOL.position
	var b := POOL.end
	var mid := POOL.get_center()
	# Inside the walls' outer faces, so the two never flicker.
	P.box(root, Vector3(POOL.size.x - 0.06, 0.05, POOL.size.y - 0.06), BED, Vector3(mid.x, 0.025, mid.y))
	_wall(root, Vector2(a.x, a.y), Vector2(b.x, a.y), BACK_WALL)
	_wall(root, Vector2(b.x, a.y), Vector2(b.x, b.y), BACK_WALL)
	_wall(root, Vector2(a.x, b.y), Vector2(b.x, b.y), FRONT_WALL)
	# The open side, either way of the slip.
	_wall(root, Vector2(a.x, a.y), Vector2(a.x, -0.27), BACK_WALL)
	_wall(root, Vector2(a.x, 0.67), Vector2(a.x, b.y), FRONT_WALL)
	# Foam along the inside of the walls.
	var rim := Foam.build(root, "PoolFoam")
	var near := a + Vector2(0.09, 0.09)
	var far := b - Vector2(0.09, 0.09)
	rim.line(Vector3(mid.x, WATER, near.y), far.x - near.x, 0.8, 0.0)
	rim.line(Vector3(mid.x, WATER, far.y), far.x - near.x, 0.8, 1.0)
	rim.line(Vector3(near.x, WATER, mid.y), far.y - near.y, 0.8, 2.0, PI / 2)
	rim.line(Vector3(far.x, WATER, mid.y), far.y - near.y, 0.8, 3.0, PI / 2)
	rim.commit()

## A cream harbour wall along x or z with its coping stones.
func _wall(root: Node3D, from: Vector2, to: Vector2, high: float) -> void:
	var thick := 0.14
	var mid := (from + to) * 0.5
	var long := from.distance_to(to)
	var across := absf(to.x - from.x) > absf(to.y - from.y)
	# Where two walls cross at a corner, one tops out a hair lower.
	if not across: high -= 0.02
	P.box(root, Vector3(long, high, thick) if across else Vector3(thick, high, long), WALL, Vector3(mid.x, high * 0.5, mid.y))
	var count := maxi(1, roundi(long / 0.34))
	for index in range(count):
		var at := from.lerp(to, (index + 0.5) / count)
		var size := Vector3(long / count, 0.07, thick + 0.05) if across else Vector3(thick + 0.05, 0.07, long / count)
		P.box(root, size, COPING.darkened(0.03 * (index % 2)), Vector3(at.x, high + 0.035, at.y))

## The beach, the peach terrace at the slip's head and the slip down under the water.
func _terrace(root: Node3D, high: float, hard: bool) -> void:
	P.box(root, Vector3(1.71, 0.06, 1.55), SAND, Vector3(-0.97, 0.03, 0.2))
	var head := P.pivot(root, Vector3.ZERO, "Footing" if hard else "Terrace")
	P.box(head, Vector3(0.55, high, 1.2), WALL, Vector3(-1.65, high * 0.5, 0.2))
	P.box(head, Vector3(0.62, 0.08, 1.27), COPING, Vector3(-1.65, high + 0.02, 0.2))
	P.box(head, Vector3(0.5, 0.03, 1.15), PEACH, Vector3(-1.65, high + 0.07, 0.2))
	var lip := Vector3(-1.37, high, 0.2)
	var under := FOOT + (FOOT - lip).normalized() * 0.45
	var long := lip.distance_to(under)
	var slip := P.pivot(root, (lip + under) * 0.5 + Vector3(0, -0.06, 0), "Slip")
	slip.rotation.z = -atan2(high - FOOT.y, FOOT.x - HEAD_X)
	for index in range(9):
		P.box(slip, Vector3(long / 9.0 - 0.014, 0.06, 0.82), TIMBER.lightened(0.1 * (index % 2)), Vector3((index + 0.5) / 9.0 * long - long * 0.5, 0, 0))
	for side: float in [-0.43, 0.43]: P.box(slip, Vector3(long, 0.09, 0.07), TIMBER_DARK, Vector3(0, 0.03, side))
	for x: float in [-1.1, -0.7]:
		var top: float = high + (FOOT.y - high) * (x - HEAD_X) / (FOOT.x - HEAD_X) - 0.1
		for z: float in [-0.19, 0.59]: P.cyl(root, 0.06, top, TIMBER_DARK, Vector3(x, top * 0.5, z))
		# The tall slip's trestle is cross-braced.
		if hard: P.bar(root, Vector3(x, 0.08, -0.19), Vector3(x, top - 0.08, 0.59), 0.05, TIMBER_DARK)

## The levels' own water (kit/water_surface.gdshader) as one sheet, its rings
## in the keepsake's own plan.
func _water(root: Node3D) -> MeshInstance3D:
	var look := ShaderMaterial.new()
	look.shader = WaterLook.SHADER
	look.render_priority = -2
	var tint := HARBOUR.lerp(Looks.PASTEL_TINT, Looks.PASTEL)
	tint.a = HARBOUR.a
	var middle := POOL.get_center()
	look.set_shader_parameter("base_color", tint)
	look.set_shader_parameter("ripples", WaterLook.ripple_texture())
	look.set_shader_parameter("edges", WaterLook.open_texture())
	look.set_shader_parameter("floor_on", 0.0)
	look.set_shader_parameter("depth_m", 0.45)
	look.set_shader_parameter("offset_xz", middle)
	var plane := PlaneMesh.new()
	plane.size = POOL.size - Vector2(0.14, 0.14)
	var sheet := P.node(root, plane, look, Vector3(middle.x, WATER, middle.y))
	sheet.name = "Water"
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sheet

## A rowboat (bow toward +x), keel at `holder`.
func _boat(holder: Node3D, size: float, colors: Dictionary) -> void:
	Models.moving(ROWBOAT, "rowboat", colors, holder, false).scale = Vector3.ONE * size

## No water inside a boat, however it lies: an unseen lid just under its rim,
## drawn before the water, so water, foam and rings never show in it.
func _dry(holder: Node3D, meshes: Array, size: float) -> void:
	var rim := 0.115 * size
	var ring := HullOutline.ring_of(meshes, rim)
	if ring.is_empty(): return
	var centre := Vector2.ZERO
	for index in range(ring.size() - 1): centre += ring[index] / float(ring.size() - 1)
	var points := PackedVector3Array()
	for index in range(ring.size() - 1):
		for point: Vector2 in [centre, centre.lerp(ring[index], 0.93), centre.lerp(ring[index + 1], 0.93)]:
			points.append(Vector3(point.x, rim, point.y))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(0, 0, 0, 0)
	look.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.render_priority = -3
	var lid := P.node(holder, mesh, look, Vector3.ZERO)
	lid.set_meta("lid", true)
	lid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Together: the empty mint boat with its flag, and its foam level on the water.
func _mate(root: Node3D, parts: Dictionary, geo: Dictionary) -> void:
	var mate := P.pivot(root, Vector3.ZERO, "Mate")
	var holder := P.pivot(mate, MATE_AT + Vector3(0, _keel(MATE), 0), "MintBoat")
	holder.rotation.y = MATE_YAW
	_boat(holder, MATE, MINT_BOAT)
	var meshes := HullOutline.meshes_of(holder)
	var draft := float(Floats.kind("rowboat").draft) * MATE
	var follower := P.pivot(mate, Vector3(MATE_AT.x, WATER, MATE_AT.z), "MintFoam")
	follower.rotation.y = MATE_YAW
	var outline := HullOutline.of(holder, draft)
	var wet := Foam.build(follower)
	if not outline.is_empty():
		var size: Vector2 = outline.size
		for grown: Vector2 in [Vector2.ONE, (size + Vector2(0.026, 0.026)) / size]: wet.hull(Vector3(0, Foam.FOAM_LIFT, 0), outline, grown, 0.0, 1.0)
	wet.commit()
	_dry(holder, meshes, MATE)
	P.cyl(holder, 0.012, 0.36, TIMBER_DARK, Vector3(0, 0.26, 0))
	P.box(holder, Vector3(0.17, 0.1, 0.012), P.MINT, Vector3(0.085, 0.39, 0))
	geo["mate_wet"] = wet
	parts["mate"] = mate

## Together Hard: the harbour's lantern on the pool's right wall and a string of
## lamps from it to a post on the pool's left wall. Both stand well forward, so
## nothing crosses the neighbours behind.
func _lamps(root: Node3D, parts: Dictionary) -> void:
	var lamps := P.pivot(root, Vector3.ZERO, "Lamps")
	var corner := Vector3(2.03, 0.0, LANTERN_Z)
	P.cyl(lamps, 0.17, 0.5, WALL, corner + Vector3(0, 0.25, 0))
	var holder := P.pivot(lamps, corner + Vector3(0, 0.5, 0), "Lantern")
	holder.scale = Vector3.ONE * 0.62
	var glass := Goal.harbour_post(holder, Vector3.ZERO)
	glass.material_override = P.mat(GLASS_DARK)
	glass.set_meta("lamp", 0)
	var panes: Array = holder.find_children("LanternPane*", "MeshInstance3D", true, false)
	for pane: MeshInstance3D in panes:
		pane.material_override = P.clear(PANE_DARK, PANE_DARK.a)
		pane.set_meta("lamp", 0)
	var post := Vector3(-0.1, 1.7, -0.36)
	P.cyl(lamps, 0.03, post.y - BACK_WALL, TIMBER_DARK, Vector3(post.x, (post.y + BACK_WALL) * 0.5, post.z))
	var string := P.lamp_string(lamps, corner + Vector3(-0.02, 1.65, 0), post, STRING_LAMPS, TIMBER_DARK)
	for bead: MeshInstance3D in string: bead.material_override = P.mat(LAMP_DARK)
	parts["lamps"] = lamps
	parts["glass"] = glass
	parts["lantern"] = holder
	parts.geo["glass"] = glass
	parts.geo["panes"] = panes
	parts.geo["string"] = string

## Lights the lantern and then each lamp along the string, from `at` seconds into
## the tap: warm yellow, each in its own soft glow (kit/pip_wear_kit.gd halo).
func _light(anim: RefCounted, geo: Dictionary, at: float) -> void:
	var lit := P.glow(LAMP_LIT, 1.8)
	var glass: Node3D = geo.glass
	anim.set_at(glass, "material_override", lit, at)
	for pane: MeshInstance3D in geo.panes: anim.set_at(pane, "material_override", P.clear(LAMP_LIT, 0.45, 1.2), at)
	var lantern := Vector3(2.03, 0.5 + 1.78 * 0.62, LANTERN_Z)
	_glow(anim, lantern, 0.95, 0.55, at)
	var string: Array = geo.string
	for index in range(string.size()):
		var bead: MeshInstance3D = string[index]
		var when := at + index * 0.07
		anim.set_at(bead, "material_override", lit, when)
		_glow(anim, bead.position, 0.26, 0.35, when)

func _glow(anim: RefCounted, spot: Vector3, size: float, strength: float, at: float) -> void:
	var halo := PipWearKit.halo(size, LAMP_LIT, strength)
	var shown: MeshInstance3D = anim.spawn(anim.fx, halo.mesh, halo.material_override, spot)
	halo.free()
	anim.set_at(shown, "visible", true, at)

static func _keel(size: float) -> float:
	return WATER - float(Floats.kind("rowboat").draft) * size

# --- the run, by time ----------------------------------------------------------

static func _ramp(t: float, a: float, b: float) -> float:
	return smoothstep(0.0, 1.0, _part(t, a, b))

static func _part(t: float, a: float, b: float) -> float:
	return clampf((t - a) / (b - a), 0.0, 1.0)

## Where the boat is at time `t` (its bow downhill). It starts afloat at the foot
## of the slip; hauled up, its stern rides the slip and its bow floats, so the
## nose never digs under; loose, it runs on out and later drifts back.
static func _ship(geo: Dictionary, t: float) -> Transform3D:
	var tilt: float = geo.tilt
	var reach: float = geo.reach
	var afloat := _keel(SIZE)
	var rest := FOOT.x + 0.02
	var top := HEAD_X + 0.1
	var x := lerpf(rest, top, _ramp(t, HAUL.x, HAUL.y))
	if t > SLIP:
		var down := _part(t, SLIP, WET)
		x = lerpf(top, rest, down * down)
	var since := t - WET
	# Its nose stops short of the far wall.
	if since > 0.0:
		x = lerpf(rest, 1.95 - 2.0 * reach, 1.0 - pow(1.0 - _part(since, 0.0, 0.35), 2.0))
		x = lerpf(x, rest, _ramp(t, DRIFT.x, DRIFT.y))
	var y := maxf(FOOT.y + (FOOT.x - x) * tan(tilt) + 0.02, afloat)
	if since > 0.0: y = afloat
	var lean := minf(tilt, asin(clampf((y - afloat) / (2.0 * reach), 0.0, 1.0)))
	var at := Vector3(x + reach * cos(lean), y - reach * sin(lean), FOOT.z)
	if since > 0.0:
		var still := 1.0 - _ramp(t, DRIFT.x, DRIFT.y)
		at.y += -0.035 * sin(since * 11.0) * exp(-since * 2.6) * still
		lean += -0.1 * sin(since * 7.5) * exp(-since * 1.6) * still
	elif t > HAUL.y and t < SLIP:
		at.x += 0.012 * sin((t - HAUL.y) * 45.0) * (1.0 - _part(t, HAUL.y, SLIP))
	return Transform3D(Basis(Vector3.BACK, -lean), at)

## How high the loose rope lies at `x`: on the terrace, on the slip's boards,
## then floating.
static func _bed(geo: Dictionary, x: float) -> float:
	return clampf(FOOT.y + (FOOT.x - x) * tan(float(geo.tilt)) + 0.005, WATER + 0.015, float(geo.high) + 0.1)

## The rope from the winch's `pin` to its `end`: taut while hooked on the boat,
## and as far as it is `loose`, lying over the lip, down the boards and out on
## the water.
func _lay(rope: Node3D, geo: Dictionary, pin: Vector3, end: Vector3, loose: float) -> void:
	var wet_x := FOOT.x - (WATER + 0.01 - FOOT.y) / tan(float(geo.tilt))
	var points: Array[Vector3] = [pin]
	for x: float in [HEAD_X + 0.01, HEAD_X + 0.16, wet_x]:
		var at := end
		if x < end.x: at = Vector3(x, _bed(geo, x), FOOT.z)
		if x == HEAD_X + 0.01 and x < end.x: at.y = float(geo.high) + 0.1
		var share := clampf((at.x - pin.x) / maxf(end.x - pin.x, 0.01), 0.0, 1.0)
		points.append(pin.lerp(end, share).lerp(at, loose))
	points.append(end)
	for index in range(4):
		var stretch := rope.get_child(index) as Node3D
		var way := points[index + 1] - points[index]
		stretch.visible = way.length() > 0.004
		if stretch.visible: stretch.transform = Transform3D(Basis.looking_at(way, Vector3.UP).scaled_local(Vector3(1, 1, way.length())), points[index] + way * 0.5)
	var hook := rope.get_child(4) as Node3D
	hook.position = end
	hook.rotation.x = PI / 2 * (1.0 - loose)

## Puts the boat, its rope, drum, foam and the water's rings at time `t`.
func _drive(parts: Dictionary, t: float) -> void:
	var geo: Dictionary = parts.geo
	var ship: Node3D = parts.ship
	var now := _ship(geo, t)
	ship.transform = now
	# The hook slips off the stern, the drum reels the rope up the boards, and
	# pays it out again, down them and over the water, to the boat.
	var drum: Node3D = parts.drum
	drum.rotation.x = 0.0
	drum.rotation.z = -TAU * 3.0 * _ramp(t, HAUL.x, HAUL.y) - TAU * 1.5 * _ramp(t, SLIP, 3.4) + TAU * 1.5 * _ramp(t, DRIFT.x, DRIFT.y)
	var winch := drum.get_parent() as Node3D
	var pin := winch.position + Vector3(0.05, 0.63, -0.18)
	var end := now * STERN
	var loose := 0.0
	if t > SLIP:
		var free := _ship(geo, SLIP) * STERN
		var up := Vector3(HEAD_X + 0.3, _bed(geo, HEAD_X + 0.3), FOOT.z)
		var reeled := free.lerp(up, _ramp(t, SLIP, 3.4))
		var out := _ramp(t, DRIFT.x, DRIFT.y)
		var x := lerpf(reeled.x, end.x, out)
		# Down on the boards and the water until the hook climbs to the stern.
		var y := lerpf(reeled.y if out <= 0.0 else _bed(geo, x), end.y, smoothstep(0.8, 1.0, out))
		end = Vector3(x, y, FOOT.z)
		loose = _ramp(t, SLIP, SLIP + 0.3) * (1.0 - smoothstep(0.8, 1.0, out))
	_lay(parts.rope, geo, pin, end, loose)
	_cut_foam(geo, now)
	var wet: RefCounted = geo.wet
	wet.set_clock(t)
	var moving := _part(t, 3.1, 3.3) * (1.0 - _part(t, 4.3, END))
	var spots: Array = [[now.origin, moving]]
	if parts.has("mate"):
		# The splash's wave reaches the empty boat a moment later: it rocks, harder
		# off the tall slip, and settles.
		var since := t - ROCKS
		var rock := sin(since * 7.0) * exp(-since * 1.5) * (1.0 - _part(t, DRIFT.x, END)) if since > 0.0 else 0.0
		var big := 1.7 if geo.hard else 1.0
		var mate: Node3D = (parts.mate as Node3D).get_child(0)
		mate.position.y = _keel(MATE) + 0.05 * big * rock
		mate.rotation = Vector3(0.17 * big * rock, MATE_YAW, 0.06 * big * rock)
		(geo.mate_wet as RefCounted).set_clock(t)
		spots.append([mate.position, clampf(absf(rock) * 2.5, 0.0, 1.0)])
	_ripple(parts.water, spots, t)

## Foam right round the part of the hull that is in the water. The boat only
## moves along x, so its outline is cut again only when its height or lean does.
func _cut_foam(geo: Dictionary, now: Transform3D) -> void:
	var wet: RefCounted = geo.wet
	var lean := asin(clampf(-now.basis.x.y, -1.0, 1.0))
	# Hauled up with its bow in the air, only a loose dab would be left: it fades.
	var shown := 1.0 - smoothstep(0.1, 0.22, lean)
	if shown > 0.0:
		var pose := Vector2(snappedf(now.origin.y, 0.005), snappedf(lean, 0.01))
		if pose != geo.get("cut_pose"):
			var meshes: Array = (geo.meshes as Array).map(func(entry: Array) -> Array: return [entry[0], now * (entry[1] as Transform3D)])
			geo["cut_pose"] = pose
			geo["cut"] = HullOutline.live("slipway", meshes, WATER)
			geo["cut_x"] = now.origin.x
		var outline: Dictionary = geo.cut
		if outline.is_empty(): shown = 0.0
		else:
			var centre: Vector2 = (outline.centre as Vector2) + Vector2(now.origin.x - float(geo.cut_x), 0.0)
			var at := Vector3(0, WATER + Foam.FOAM_LIFT, 0)
			for index in range(2): wet.rehull(index, at, {"row": outline.row, "centre": centre, "size": (outline.size as Vector2) + Vector2.ONE * 0.026 * index})
	for index in range(2): wet.show_cut(index, shown)

## The water kit's spreading rings round what moves: each spot is [place, strength].
func _ripple(sheet: MeshInstance3D, spots: Array, t: float) -> void:
	var look := sheet.material_override as ShaderMaterial
	var drawn := PackedVector4Array()
	drawn.resize(8)
	var count := 0
	for index in range(spots.size()):
		var at: Vector3 = spots[index][0]
		if float(spots[index][1]) <= 0.01: continue
		drawn[count] = Vector4(at.x, at.z, index * 0.37, float(spots[index][1]))
		count += 1
	look.set_shader_parameter("rings", drawn)
	look.set_shader_parameter("ring_count", count)
	look.set_shader_parameter("clock", t)

# --- the splash ----------------------------------------------------------------

## The game's own splash (kit/splash_burst.gd), kept inside the pool: the nose's
## first, then the hull's two sides. Returns [{"burst", "from"}].
func _splashes(anim: RefCounted, geo: Dictionary) -> Array:
	var big := 0.8 if geo.hard else 0.55
	var made: Array = []
	var box := POOL.grow(-0.07)
	for each: Array in [[Vector3(1.8, WATER, 0.2), big, SPLASH], [Vector3(0.9, WATER, 0.6), big, SPLASH + 0.15], [Vector3(0.7, WATER, -0.22), big * 0.8, SPLASH + 0.15]]:
		var burst := SplashBurst.start(anim.fx, each[0], each[1], false)
		anim.looks.append_array(burst.keep_inside(anim.fx, Vector4(box.position.x, box.position.y, box.end.x, box.end.y)))
		_aim(burst, geo, each[0], each[2], made.size())
		burst.root.visible = false
		made.append({"burst": burst, "root": burst.root, "from": each[2], "age": 0.0})
	return made

static func _step_splashes(made: Array, t: float) -> void:
	for splash: Dictionary in made:
		var age := t - float(splash.from)
		if age < float(splash.age) or not is_instance_valid(splash.root): continue
		(splash.root as Node3D).visible = true
		(splash.burst as RefCounted).advance(age - float(splash.age))
		splash.age = age

## Gives each drop a start just off the hull and a way out from it. A way that
## would draw the drop over either boat's inside, as the camera sees it, is
## passed over for a lower or wider one; a drop with no clean way is not thrown.
## Worked out once for each splash and look (keepsake_parts.gd keeps it).
func _aim(burst: RefCounted, geo: Dictionary, at: Vector3, began: float, which: int) -> void:
	var drops: Array[MeshInstance3D] = burst.drops()
	var key := "%s|%s|%d" % [geo.hard, geo.together, which]
	if not P.drop_throws.has(key):
		var throws: Array = []
		var centre := _ship(geo, began + 0.2).origin
		var half := Vector2(geo.reach, geo.wide)
		for index in range(drops.size()):
			var found: Array = [Vector3(0, -50, 0), Vector3.ZERO]
			for attempt in range(24):
				var angle := TAU * (float(index * 3 + which) / float(drops.size() * 3)) + 0.26 * attempt
				var way := Vector2(cos(angle), sin(angle))
				var from := Vector2(centre.x, centre.z) + way * (half + Vector2(0.1, 0.1))
				var out := 0.3 + 0.1 * (index % 3)
				var up: float = (1.7 if geo.hard else 1.35) - 0.2 * (index % 4) - 0.25 * floorf(attempt / 8.0)
				var start := Vector3(from.x, WATER, from.y)
				var speed := Vector3(way.x * out, up, way.y * out)
				if not _clean(geo, start, speed, began, drops[index].scale.x * 0.5): continue
				# The burst places a drop from its own spot.
				found = [start - at, speed]
				break
			throws.append(found)
		P.drop_throws[key] = throws
	for index in range(drops.size()):
		drops[index].set_meta("from", P.drop_throws[key][index][0])
		drops[index].set_meta("velocity", P.drop_throws[key][index][1])

func _clean(geo: Dictionary, start: Vector3, speed: Vector3, began: float, radius: float) -> bool:
	var toward := TOWARD.normalized()
	var pool := POOL.grow(-0.07)
	var age := 0.0
	while age < SplashBurst.DROP_LIFE:
		var height := speed.y * age - 0.5 * SplashBurst.GRAVITY * age * age
		if height < -0.01: break
		var at := start + Vector3(speed.x * age, height, speed.z * age)
		# The pool clips what passes its walls.
		if not pool.has_point(Vector2(at.x, at.z)): return false
		var boats: Array = [[_ship(geo, began + age), SIZE]]
		if geo.together:
			for rock: float in [-0.09, 0.09]:
				boats.append([Transform3D(Basis(Vector3.UP, MATE_YAW), MATE_AT + Vector3(0, _keel(MATE) + rock * 0.6, 0)), MATE])
		for one: Array in boats:
			var into := (one[0] as Transform3D).affine_inverse()
			var here := into * at
			var look := into.basis * toward
			var size: float = one[1]
			# Where the line of sight through the drop meets the boat's rim.
			var seen := here - look * ((here.y - 0.115 * size) / look.y)
			var room := Vector2(geo.reach, geo.wide) * (size / SIZE) + Vector2.ONE * (radius + 0.02)
			if Vector2(seen.x / room.x, seen.z / room.y).length() < 1.0: return false
		age += 1.0 / 48.0
	return true

# --- the tap -------------------------------------------------------------------

## The base beat runs the whole ride and the boat's way home, less what the
## upgrades' beats add after it.
func beats(state: Dictionary) -> Array:
	var later := 0.0
	for beat: String in UPGRADES:
		if state.get(beat, false): later += float(UPGRADE_TIMES[beat])
	var result: Array = [{"beat": "base", "time": ceilf(maxf(OUT + OUT_TIME / Anim.HOP_CONTACT, END - later) * 20.0) / 20.0}]
	for beat: String in UPGRADES:
		if state.get(beat, false): result.append({"beat": beat, "time": UPGRADE_TIMES[beat]})
	return result

## The upgrades' moments are the splash's, not their beat's: their cues are
## timed from the tap's start.
func play(beat: String, anim: RefCounted, parts: Dictionary, state: Dictionary) -> void:
	var sounds: Dictionary = state.get("sounds", {})
	match beat:
		"base": _play_run(anim, parts, str(sounds.get("base", "")))
		"together": anim.sound(str(sounds.get("together", "")), ROCKS - anim.start)
		"hard": anim.sound(str(sounds.get("hard", "")), SLIP - anim.start)
		"top":
			_light(anim, parts.geo, SPLASH - anim.start)
			anim.sound(str(sounds.get("top", "")), SPLASH - anim.start)

func _play_run(anim: RefCounted, parts: Dictionary, cue: String) -> void:
	var geo: Dictionary = parts.geo
	var ship: Node3D = parts.ship
	var splashes: Array = [] if anim.reduced else _splashes(anim, geo)
	for part: String in ["ship", "rope", "drum", "water", "wake", "mate"]:
		if parts.has(part): anim.touched[parts[part]] = true
	if not anim.reduced and anim.tween != null:
		anim.tween.tween_method(func(t: float) -> void:
			if not is_instance_valid(ship): return
			_drive(parts, t)
			_step_splashes(splashes, t), 0.0, END, END).set_delay(anim.start)
	anim.sound(cue, HAUL.x)
	anim.sound("slosh", WET)
	var where := func(t: float) -> Transform3D: return _ship(geo, t)
	var aboard := _ship(geo, BOARDED) * SEAT
	anim.turn_to(aboard - START, 0.0, BOARD_FROM)
	anim.ride_face(&"joy", SLIP + Anim.FACE_LEAD)
	anim.rider_call(&"play_hop", [BOARDED - BOARD_FROM, 1.0], BOARD_FROM)
	var from: Vector3 = anim.rider_from
	anim.carry(Anim.arc(from, aboard, 0.55), BOARD_FROM, BOARDED - BOARD_FROM)
	var seated: float = OUT - BOARDED
	anim.ride_seat(func(u: float) -> Transform3D: return where.call(BOARDED + u * seated), SEAT, HAULED_LOOK, BOARDED, seated)
	anim.turn_to(LOOK, SLIP, 0.3)
	# Out over the front wall onto the grass, standing up as it goes.
	var sat := _ship(geo, OUT) * SEAT
	var down := Vector3(sat.x, 0, OUT_Z)
	var whole := OUT_TIME / Anim.HOP_CONTACT
	anim.turn_to(Vector3(0.3, 0, 1), OUT, 0.2)
	anim.sit(1.0, 0.0, OUT, 0.15)
	anim.rider_call(&"play_hop", [whole, Anim.HOP_CONTACT], OUT)
	anim.carry(Anim.hop_leg(sat, down, 0.55), OUT, whole, func(_u: float) -> Basis: return Basis.IDENTITY)
	anim.cheer(OUT + OUT_TIME)
	# Its shadow: on the ground while it is off the boat, none while it sits.
	anim.ride_ground(func(_here: Vector3, u: float) -> float:
		var at := u * END
		return INF if at >= BOARDED and at < OUT + OUT_TIME * 0.6 else 0.0, 0.0, END)

## Puts the boat's foam and the water's rings back at rest: the layer restores
## only the parts' own transforms.
func rest(parts: Dictionary) -> void:
	if is_instance_valid(parts.get("ship")): _drive(parts, 0.0)

## At the foot of the slip, in front of the pool.
func trigger() -> Dictionary:
	return {"area": Rect2(START.x - 0.3, START.z - 0.2, 0.6, 0.45)}

func ride_start(_state: Dictionary, from: Vector3) -> Variant:
	return start_in(trigger().area, from)

## The pool, the slip with its terrace, the barrel and the bollard.
func solids(_state: Dictionary) -> Array[Rect2]:
	var result: Array[Rect2] = [Rect2(-0.17, -1.45, 2.34, 2.47), Rect2(-1.93, -0.45, 2.95, 1.3), Rect2(-1.82, 0.85, 0.84, 0.32)]
	return result

func footprint() -> Rect2:
	return Rect2(-2.05, -1.55, 4.3, 3.1)
