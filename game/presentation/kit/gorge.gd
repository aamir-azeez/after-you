extends RefCounted
## World kit: a gorge round a water world's floors, from its dressing's
## "gorge" (presentation only; nothing reaches the simulation):
##   "wall": {"from": x_cm, "to": x_cm, "front": z_cm, "rise": cm,
##            "open": [[x0_cm, x1_cm], ...]}
##       the back wall, a layered cliff (assets/models/gorge_strata.glb): each
##       run between openings is cut into stacks of rock courses, every stack
##       standing on the lowest bed of the pools behind it (WaterBodies.bed_at) and
##       rising `rise` above the highest floor near it, so every tier has rock
##       behind it; left open where a waterfall pours through (`open`). A few
##       wide stacks have a trickle: one narrow stream out of the notch in the top
##       ledge, spilling over each ledge below into its notch with a heap of foam
##       and ending in foam where the cliff meets the water or the floor, in the
##       falls' own running-water look (kit/props.gd _stream_material).
##   "base": true
##       solid rock under every pool that has its own bed above the block's
##       seabed (the water kit's "bed"), from the seabed up to that bed, so a
##       climb of pools stands on rock seen from any zoom, not on hollow water.
##   "rainbows": [{"at": [x_cm, y_cm, z_cm], "radius": cm}]
##       soft arcs in a falls' spray, turned to face the world's camera
##       (camera_from), so they read from the level's own angle.
## The rock folds into the scenery batches (Models.still), so it costs no
## draw call of its own; a trickle and a rainbow are one mesh each.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Models = preload("res://presentation/kit/models.gd")
const Props = preload("res://presentation/kit/props.gd")
const WalkReach = preload("res://presentation/kit/walk_reach.gd")
const STRATA := "res://assets/models/gorge_strata.glb"
## The courses of broken, leaning chunks (name, length in m as modelled); a
## course is 0.9 m tall and sets back STEP from the one below it.
const COURSES := [["ledge_a", 4.2], ["ledge_b", 3.6], ["ledge_c", 4.8], ["ledge_d", 4.0]]
const COURSE := 0.9
const STEP := 0.5
## Widths of the stacks the wall is cut into (m, cycled) and how many courses
## each one stops short of its tallest (cycled), so the skyline steps.
const STACKS := [5.2, 7.0, 4.4, 6.2, 5.6, 4.8, 6.6]
const DIPS := [0, 2, 0, 3, 1, 0, 2]
## A floor counts for the wall within this reach of it (m).
const WALL_WIDE := 4.0
## A trickle: the second of every TRICKLE_EVERY stacks, on stacks at least
## TRICKLE_STACK wide (m), a stream TRICKLE_WIDE across (m). The wet course
## ("ledge_wet") is WET_WIDE long, with a notch in its lip WET_NOTCH deep that
## its ledge top slopes down to over the last WET_RUN: the stream lies in it.
const TRICKLE_EVERY := 3
const TRICKLE_STACK := 5.2
const TRICKLE_WIDE := 0.28
const WET_WIDE := 2.4
const WET_NOTCH := 0.06
const WET_RUN := 0.5
const BANDS := [Color(0.95, 0.42, 0.38), Color(0.98, 0.72, 0.36), Color(0.98, 0.93, 0.48), Color(0.52, 0.86, 0.52), Color(0.45, 0.66, 0.95), Color(0.62, 0.48, 0.88)]
## How see-through a rainbow is at its brightest.
const RAINBOW_ALPHA := 0.42
## How far (m) a rainbow stands out from the wall toward the camera.
const RAINBOW_CLEAR := 0.6

## Builds the dressing's gorge under the world's terrain.
## Await it: the build pauses between stacks (world._build_step).
static func build(world: Node3D, data: Dictionary) -> void:
	if data.is_empty(): return
	var holder := Node3D.new()
	holder.name = "Gorge"
	world.terrain.add_child(holder)
	if data.has("wall"): await _wall(world, data.wall, holder)
	if bool(data.get("base", false)):
		_base(world, holder)
		await world._build_step()
	for rainbow: Dictionary in data.get("rainbows", []):
		var at: Array = rainbow.at
		_rainbow(holder, Vector3(float(at[0]), float(at[1]), float(at[2])) / 100.0, float(rainbow.radius) / 100.0, world.camera_from())

## The wall as stacks of courses, sized from the wall itself. Each run of wall
## between openings is cut into stacks of 4 to 7 m. A stack is a foot course and
## then courses up to the wall's top (their count and height come from the
## stack's own height, each set back a little), and neighbouring stacks stop at
## different heights, so the skyline steps. A course is whole modules laid along
## the stack, each stretched a little to fit, the lengths in turn and offset by
## course so joints don't line up. A fern sits on the lower of two stacks of
## different height where they meet; some wide stacks have a trickle.
static func _wall(world: Node3D, wall: Dictionary, holder: Node3D) -> void:
	var front := float(wall.front) / 100.0
	var rise := float(wall.get("rise", 500)) / 100.0
	var opens: Array = (wall.get("open", []) as Array).duplicate()
	opens.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var runs: Array = []
	var at := float(wall.from) / 100.0
	for gap: Array in opens:
		if float(gap[0]) / 100.0 > at: runs.append([at, float(gap[0]) / 100.0])
		at = maxf(at, float(gap[1]) / 100.0)
	if at < float(wall.to) / 100.0: runs.append([at, float(wall.to) / 100.0])
	var ground := Node3D.new()
	ground.name = "Strata"
	holder.add_child(ground)
	var number := 0
	var meets := 0
	for run: Array in runs:
		var stacks: Array = []
		var x: float = run[0]
		while x < float(run[1]) - 0.1:
			var wide: float = STACKS[number % STACKS.size()]
			if float(run[1]) - x - wide < 3.2: wide = float(run[1]) - x
			var cx := x + wide * 0.5
			var foot := _foot(world, x, x + wide)
			var height := maxf(_floor_top(world, cx) + rise - foot, 2.2)
			var count := clampi(roundi(height / 1.0), 2, 11)
			var stack := {"x0": x, "x1": x + wide, "cx": cx, "foot": foot, "lift": height / (float(count) * COURSE),
				"level": maxi(2, count - int(DIPS[number % DIPS.size()])), "wet": -1, "tx": cx, "land": 0.0}
			if wide >= TRICKLE_STACK and stacks.size() % TRICKLE_EVERY == 1: _plan_trickle(world, stack, front)
			stacks.append(stack)
			x += wide
			number += 1
		for i in range(stacks.size()):
			var s: Dictionary = stacks[i]
			for k in range(int(s.level)):
				var z := front - STEP * float(k)
				var y: float = s.foot + float(k) * COURSE * s.lift
				var spans: Array = [[s.x0, s.x1]]
				if int(s.wet) >= 0 and k >= int(s.wet):
					spans = [[s.x0, s.tx - WET_WIDE * 0.5], [s.tx + WET_WIDE * 0.5, s.x1]]
					_place(ground, "ledge_wet", Vector3(s.tx, y, z), Vector3(1.0, s.lift, 1.0))
				for span: Array in spans:
					_course(ground, s, i, k, span, y, z)
			if int(s.wet) >= 0: _trickle(ground, s, front)
			if i + 1 < stacks.size() and int(stacks[i + 1].level) != int(s.level):
				meets += 1
				if meets % 2 == 1:
					var low: Dictionary = s if int(s.level) < int(stacks[i + 1].level) else stacks[i + 1]
					var dir := -1.0 if low == s else 1.0
					_place(ground, "fern", Vector3(s.x1 + dir * 1.1, low.foot + float(low.level) * COURSE * low.lift + 0.1, front - STEP * float(int(low.level) - 1) - 0.55), Vector3.ONE * 1.2)
			await world._build_step()

## The lowest bed under a stack's width (x0 to x1, m): a stack across two pools
## stands on the lower one's bed, so no gap is left under its foot where the bed
## steps up.
static func _foot(world: Node3D, x0: float, x1: float) -> float:
	var foot := INF
	for x: float in [x0 + 0.01, (x0 + x1) * 0.5, x1 - 0.01]: foot = minf(foot, world.waters.bed_at(Vector2(x * 100.0, 0.0)))
	return foot

## Course `k` of stack `s` (number `i`) over `span` (x0, x1 in m), at height y and depth z.
static func _course(ground: Node3D, s: Dictionary, i: int, k: int, span: Array, y: float, z: float) -> void:
	var length: float = span[1] - span[0]
	if length < 0.5: return
	# Each course cuts the stack into its own number of modules, so seams never line up.
	var modules := maxi(1, roundi(length / (3.2 + 1.6 * float((i * 7 + k * 13) % 5) / 4.0)))
	var each := length / float(modules)
	for m in range(modules):
		var pick: Array = COURSES[(i * 2 + k * 3 + m) % COURSES.size()]
		var part: String = "ledge_foot" if k == 0 else pick[0]
		var width: float = 4.0 if k == 0 else pick[1]
		_place(ground, part, Vector3(span[0] + (float(m) + 0.5) * each, y, z), Vector3(each / width, s.lift, 1.0))

## A face of the gorge's own rock courses from `foot` up to `top` (m), `x0` to
## `x1` along `parent`, its front standing at `front` (parent z) and each course
## above set back `step` (m): the broken, leaning chunks with their moss skirts,
## for a rock mass that must read as the same cliff (a shelf's ends and back).
## Turn `parent` to face it. `index` (any whole number) varies the chunk rhythm.
static func rock_face(parent: Node3D, x0: float, x1: float, foot: float, top: float, front: float, step: float, index: int) -> void:
	var count := maxi(2, ceili((top - foot) / COURSE))
	var stack := {"lift": (top - foot) / (float(count) * COURSE)}
	for k in range(count):
		_course(parent, stack, index, k, [x0, x1], foot + float(k) * COURSE * float(stack.lift), front - step * float(k))

static func _place(parent: Node3D, part: String, at: Vector3, scale: Vector3) -> void:
	var node := Models.still(STRATA, part, Props.FALLS_COLORS, parent)
	node.position = at
	node.scale = scale

## Where stack `s` gets a trickle: sets s.tx (clear of both ends) and s.wet, the
## lowest wet course. The stream ends on the ledge of the lowest course whose top
## is not under the pool's lowest water or the highest floor in front, and needs
## two ledges at least to spill over.
static func _plan_trickle(world: Node3D, s: Dictionary, front: float) -> void:
	var tx := clampf(s.cx, s.x0 + WET_WIDE * 0.5 + 1.4, s.x1 - WET_WIDE * 0.5 - 1.4)
	var low := INF
	var id: String = world.waters.body_under(Vector2(tx * 100.0, 0.0))
	for body: Dictionary in world.waters.water.get("bodies", []):
		if body.id != id: continue
		for level: float in (body.levels as Dictionary).values(): low = minf(low, level)
	if low == INF: low = s.foot
	for island: Dictionary in world.current_level.get("islands", []):
		var r: Array = island.rect_cm
		if float(r[0]) / 100.0 <= tx and float(r[2]) / 100.0 >= tx and float(r[1]) / 100.0 < front + 4.0:
			low = maxf(low, float(island.get("height_cm", 0)) / 100.0)
	var end := maxi(0, ceili((low - 0.3 - s.foot) / (COURSE * s.lift)) - 1)
	if int(s.level) - 1 - end < 2: return
	s.tx = tx
	s.wet = end
	s.land = low

## The trickle of stack `s`: one strip of the falls' running water that comes out
## of the notch in the top course's ledge and runs down the wet courses. On each
## ledge it lies in the notch, rolls over the lip, drops down the face (a little
## proud of the rock) and lands in the notch of the ledge below, in a small heap
## of foam lying on it. The lowest ledge's water drops on down to the pool (or
## the floor) and its foam lies on that surface, joined to it. The wet course's
## model is flat at its origin, so the path is exact. It widens a little as it falls.
static func _trickle(parent: Node3D, s: Dictionary, front: float) -> void:
	var top := int(s.level) - 1
	var last := int(s.wet)
	var land: float = s.land
	# A lowest ledge that the pool covers has nothing to drop from: end on the one above.
	if _notch(s, last, 0.0) < land + 0.1 and last < top: last += 1
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points: Array = []
	var falling: Array = []
	var widths: Array = []
	for k in range(top, last - 1, -1):
		var z := front - STEP * float(k)
		var sway: float = s.tx + 0.02 * sin(float(k) * 2.1 + float(s.x0))
		if k == top:
			points.append(Vector3(sway, _notch(s, k, -WET_RUN), z - WET_RUN * 2.2))
			falling.append(0.0)
			widths.append(TRICKLE_WIDE)
		for row: Array in [[-0.25, 0.0, 1.0], [-0.04, 0.3, 1.05]]:
			points.append(Vector3(sway, _notch(s, k, row[0]), z + float(row[0])))
			falling.append(row[1])
			widths.append(TRICKLE_WIDE * row[2])
		# Over the lip and down the face to the notch of the ledge below (its
		# front stands STEP further out), or to the pool for the last one.
		var below: float = land if k == last else _notch(s, k - 1, 0.05 - STEP)
		points.append(Vector3(sway, _notch(s, k, 0.0) - 0.04, z + 0.04))
		falling.append(0.9)
		widths.append(TRICKLE_WIDE * 1.1)
		points.append(Vector3(sway, lerpf(_notch(s, k, 0.0), below, 0.5), z + 0.05))
		falling.append(1.0)
		widths.append(TRICKLE_WIDE * 1.2)
		points.append(Vector3(sway, below, z + 0.05))
		falling.append(0.8)
		widths.append(TRICKLE_WIDE * 1.3)
		Props._falls_foam(tool, Vector3(sway, below + 0.005, z + 0.1), Vector2(0.22, 0.14))
	Props._falls_strip(tool, TRICKLE_WIDE, points, falling, [], 0.0, widths)
	var flow := MeshInstance3D.new()
	flow.name = "Trickle"
	flow.mesh = tool.commit()
	flow.material_override = Props._stream_material()
	flow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(flow)

## Height of the water lying in the notch of wet course `k` of stack `s`, `dz` m
## out from its face: the ledge top slopes down WET_NOTCH over the last WET_RUN
## to the lip, and the water lies 2 cm over it.
static func _notch(s: Dictionary, k: int, dz: float) -> float:
	var depth := WET_NOTCH * (1.0 + clampf(dz / WET_RUN, -1.0, 0.0))
	return s.foot + float(k) * COURSE * float(s.lift) + float(s.lift) * (COURSE - depth) + 0.02

## Rock from the seabed up to each raised pool's own bed, under its rects.
static func _base(world: Node3D, holder: Node3D) -> void:
	var seabed: float = world.waters.seabed()
	var Primitives: Script = LazyScripts.fetch("res://presentation/kit/primitives.gd")
	for body: Dictionary in world.waters.water.get("bodies", []):
		var bed := float(body.get("bed", seabed))
		if bed <= seabed + 0.05: continue
		# Under a floor with a wheel's pit, the rock stands round the pit.
		var blocks: Array = body.get("rects", [])
		if world.has_method("wheel_pits"):
			for pit: Array in world.wheel_pits(world.current_level): blocks = blocks.reduce(func(found: Array, block: Array) -> Array: return found + WalkReach.minus(block, pit), [])
		for r: Array in blocks:
			var size := Vector3(float(r[2] - r[0]) / 100.0, bed - 0.02 - seabed, float(r[3] - r[1]) / 100.0)
			var at := Vector3(float(r[0] + r[2]) / 200.0, seabed + size.y * 0.5, float(r[1] + r[3]) / 200.0)
			Primitives.mesh_node(Primitives.box_mesh(size), Primitives.shared_material(Props.FALLS_COLORS.stone_dark), at, holder).name = "PoolBase"

## The highest floor (m) within a stretch of wall either side of `x` (m).
static func _floor_top(world: Node3D, x: float) -> float:
	var top := 0.0
	for island: Dictionary in world.current_level.get("islands", []):
		var r: Array = island.rect_cm
		if float(r[0]) / 100.0 - WALL_WIDE < x and float(r[2]) / 100.0 + WALL_WIDE > x: top = maxf(top, float(island.get("height_cm", 0)) / 100.0)
	return top

## A soft rainbow arc of `radius` (m) standing at `centre`, facing `from`.
static func _rainbow(parent: Node3D, centre: Vector3, radius: float, from: Vector3) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var width := radius * 0.035
	var segments := 28
	for band in range(BANDS.size()):
		var r0 := radius - width * band
		var r1 := r0 - width
		var color: Color = BANDS[band]
		for index in range(segments):
			var a0 := PI * (0.1 + 0.8 * float(index) / segments)
			var a1 := PI * (0.1 + 0.8 * float(index + 1) / segments)
			var fade0 := sin((float(index) / segments) * PI) * RAINBOW_ALPHA
			var fade1 := sin((float(index + 1) / segments) * PI) * RAINBOW_ALPHA
			var quad := [Vector3(cos(a0) * r0, sin(a0) * r0, 0), Vector3(cos(a1) * r0, sin(a1) * r0, 0), Vector3(cos(a1) * r1, sin(a1) * r1, 0), Vector3(cos(a0) * r1, sin(a0) * r1, 0)]
			var fades := [fade0, fade1, fade1, fade0]
			for corner: int in [0, 1, 2, 0, 2, 3]:
				tool.set_color(Color(color.r, color.g, color.b, fades[corner]))
				tool.add_vertex(quad[corner])
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 2
	var arc := MeshInstance3D.new()
	arc.name = "Rainbow"
	arc.mesh = tool.commit()
	arc.material_override = mat
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arc.position = centre
	# Turned to the camera across and standing upright: the arc's face (+z)
	# points back toward where the camera stands. A tipped arc cut through the
	# wall's rocks and the fall's ghost stones (hard steps in its bands), so it
	# stands flat and a little clear of the wall, still behind the water.
	var toward := Vector3(from.x, 0.0, from.z).normalized()
	arc.basis = Basis.looking_at(-toward, Vector3.UP)
	arc.position += toward * RAINBOW_CLEAR
	parent.add_child(arc)
