extends RefCounted
## Piece kit: the path behind the falls (the "falls_path" deck). A rock shelf
## stands along the path's back edge for good: a mossy cliff face with a round
## lip over the path, and behind it a stream bed running back between banks to
## springs in the rock. While the path is shut the springs run: each bubbles up
## in a ring of foam, its stream fans out over the bed (a moving surface, its
## streaks running toward the lip), the streams meet at the lip, bend over its
## round crest in one thick curtain and fall over the path, thinning and
## breaking up, to land in foam, splash, mist and rings on the pool in front.
## So the water is always fed by water you can see run, and a shut path reads
## as "behind the falls". The curtain's water stays within the path's own
## length, a little short of each end, so a pip on the floor beside it is never
## covered. A path along x pours toward +z; one along z toward +x.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Models = preload("res://presentation/kit/models.gd")
const SoftMist = preload("res://presentation/kit/soft_mist.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
## The lip's top over the path (m), and how deep the shelf runs back behind it.
const LIP_TOP := 1.5
const SHELF := 4.2
## How far short of each end of the path the water stops (m).
const INSET := 0.3
## Where the water lands when the world gives no pool: this far under the path (m).
const POOL := -0.85
## How far past the path's front edge the curtain lands, and how far its foam spreads (m).
const LAND := 0.9
const FOAM := 0.9
## One spring for about this much of the path's length (m); each stream fans out
## from about SPRING_WIDE across.
const SPRING_EVERY := 6.5
const SPRING_WIDE := 1.0
## The stream over the shelf and its curtain meet a little over each other (m).
const OVERLAP := 0.4
const MIST := Color(0.97, 0.99, 0.99, 0.45)
const SHELF_STONE := Color("7f8371")
## The rock's courses (the gorge's) stand round a core set this far inside, each
## a little back from the one under it, and stop this far under the bed's top.
const CORE_INSET := 0.7
const FACE_STEP := 0.25
const COURSES_UNDER := 0.35
## The bed model is this wide across (m); its streams are drawn in this many rows.
const BED_WIDE := 2.3
const BED_ROWS := 40

## The plan rectangle (m) the shelf and its falling water stand in, for path `rect`: no line goes in there (kit/open_edge.gd).
static func stands(rect: Rect2) -> Rect2:
	var along_x := rect.size.x >= rect.size.y
	var front := LAND + FOAM
	return rect.grow_individual(0.0 if along_x else SHELF, SHELF if along_x else 0.0, 0.0 if along_x else front, front if along_x else 0.0)

## The shelf (static) and the curtain (returned: shown while the path is shut)
## for path `rect` (m, plan) at `height` (m, in `parent`'s space: the deck's
## own, so the world's lift of the deck lifts it too), under `parent`. `pool` is
## where the water lands, relative to the path (m, negative).
static func build(rect: Rect2, height: float, parent: Node3D, pool: float = POOL) -> Node3D:
	var long := rect.size.x >= rect.size.y
	var span := rect.size.x if long else rect.size.y
	var deep := rect.size.y if long else rect.size.x
	var place := Node3D.new()
	place.name = "FallsPath"
	place.position = Vector3(rect.get_center().x, height, rect.get_center().y)
	if not long: place.rotation.y = PI * 0.5
	parent.add_child(place)
	var back := -deep * 0.5
	var Props: Script = LazyScripts.fetch("res://presentation/kit/props.gd")
	var k: float = LIP_TOP / float(Props.FALLS_LIP_TOP)
	var lip_depth: float = float(Props.FALLS_LIP) * k
	# --- The rock, for good ---
	# What stands on the path's level (the wall and its cheeks) is marked for the
	# contact shadow, so the shelf sits on the ledge instead of lying pasted on it.
	var face_root := Node3D.new()
	face_root.name = "ShelfFace"
	place.add_child(face_root)
	ContactShadows.mark(face_root)
	# The wall across the whole shelf, its moss laid again unstretched, and a
	# layered cliff at each end that closes it off (the falls' own cheeks).
	Props.falls_back_across(face_root, Vector3(0, 0, back), span / float(Props.FALLS_LIP_WIDE), k)
	for side: float in [-1.0, 1.0]:
		var cheek := Models.still(Props.FALLS_MODEL, "falls_cheek_" + ("left" if side < 0.0 else "right"), Props.FALLS_COLORS, face_root)
		cheek.position = Vector3(side * (span * 0.5 - 0.7), 0, back - 0.45)
		cheek.scale = Vector3.ONE * k
	var crown := Vector3(0, LIP_TOP, back - lip_depth)
	var reach := SHELF - lip_depth
	var bed := Models.still(Props.FALLS_MODEL, "falls_bed", Props.FALLS_COLORS, place)
	bed.position = crown
	bed.scale = Vector3(span / BED_WIDE, k, reach / 2.6)
	# The rock under the bed, down into the gorge's water, so nothing floats: the
	# gorge's own courses of broken, mossy chunks round its ends and back, over a
	# plain core set well inside them.
	var bottom := pool - 0.4
	var under := Node3D.new()
	under.name = "ShelfRock"
	place.add_child(under)
	var core := LIP_TOP - 0.14 - bottom
	var core_deep := SHELF - 0.02 - CORE_INSET
	Primitives.mesh_node(Primitives.box_mesh(Vector3(span - CORE_INSET * 2.0, core, core_deep)), Primitives.shared_material(SHELF_STONE), Vector3(0, bottom + core * 0.5, back - 0.02 - core_deep * 0.5), under)
	var Gorge: Script = LazyScripts.fetch("res://presentation/kit/gorge.gd")
	var faces := [[Vector3(0, 0, back - SHELF), PI, span], [Vector3(-span * 0.5, 0, back - SHELF * 0.5), -PI * 0.5, SHELF], [Vector3(span * 0.5, 0, back - SHELF * 0.5), PI * 0.5, SHELF]]
	for index in range(faces.size()):
		var holder := Node3D.new()
		holder.name = "ShelfCourses%d" % index
		holder.position = faces[index][0]
		holder.rotation.y = faces[index][1]
		under.add_child(holder)
		var half: float = float(faces[index][2]) * 0.5
		Gorge.rock_face(holder, -half, half, bottom, LIP_TOP - COURSES_UNDER, 0.0, FACE_STEP, index)
	for side: float in [-1.0, 1.0]:
		var bank := Models.still(Props.FALLS_MODEL, "falls_bank_" + ("left" if side < 0.0 else "right"), Props.FALLS_COLORS, place)
		bank.position = crown + Vector3(side * (span * 0.5 - 0.5), 0, lip_depth)
		bank.scale = Vector3.ONE * k
		# Never stretched to the shelf's depth (its moss would smear): more banks, end to end.
		for more in range(1, ceili(reach / (float(Props.FALLS_BANKS) * k)) ):
			var next := Models.still(Props.FALLS_MODEL, "falls_bank_" + ("left" if side < 0.0 else "right"), Props.FALLS_COLORS, place)
			next.position = bank.position - Vector3(0, 0, float(more) * float(Props.FALLS_BANKS) * k * 0.85)
			next.scale = Vector3.ONE * k
	# --- The springs and their streams ---
	var wide := maxf(span - INSET * 2.0, 0.4)
	var count := clampi(roundi(wide / SPRING_EVERY), 1, 6)
	var seg := wide / float(count)
	var head_z := back - SHELF + 0.9
	var curtain := Node3D.new()
	curtain.name = "FallsCurtain"
	place.add_child(curtain)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var land_z := back + deep + LAND
	var foot := pool + 0.04
	var blots: Array = []
	for index in range(count):
		var x := ((float(index) + 0.5) / float(count) - 0.5) * wide
		for side: float in [-1.0, 1.0]:
			var rocks := Models.still(Props.FALLS_MODEL, "falls_rocks_" + ("left" if side < 0.0 else "right"), Props.FALLS_COLORS, place)
			rocks.position = Vector3(x + side * SPRING_WIDE * 0.5, LIP_TOP - 0.06, head_z - 0.2)
			rocks.scale = Vector3.ONE * 0.5
		# The stream: from the spring over the bed, widening to its share of the
		# lip, over the crest and down.
		var full := seg + OVERLAP
		var run: Array = Props._falls_crest(Vector3(x, LIP_TOP + 0.05, back - lip_depth - 0.6), LIP_TOP + 0.06, back + 0.02 * k, foot, land_z, 0.3 * k, 0.12 * k)
		var points: Array = []
		var falling: Array = []
		var widths: Array = []
		var bed_rows := BED_ROWS
		for step in range(bed_rows):
			var t := float(step) / float(bed_rows)
			points.append(Vector3(x, LIP_TOP + 0.05, lerpf(head_z + 0.2, back - lip_depth - 0.6, t)))
			falling.append(0.0)
			widths.append(lerpf(SPRING_WIDE, full, smoothstep(0.0, 1.0, t)))
		for row in range((run[0] as Array).size()):
			var point: Vector3 = run[0][row]
			points.append(Vector3(x, point.y, point.z))
			falling.append(run[1][row])
			widths.append(full)
		Props._falls_strip(tool, full, points, falling, [], 0.7, widths, full)
		# The spring bubbling up: a ring spreading out and a few drops.
		Props._falls_foam(tool, Vector3(x, LIP_TOP + 0.07, head_z + 0.2), Vector2(SPRING_WIDE * 0.7, SPRING_WIDE * 0.7))
		Props._falls_spray(tool, Vector3(x, LIP_TOP + 0.08, head_z + 0.2), SPRING_WIDE * 0.8, 0.0)
		# Where it lands: foam heaped along the landing, rings out over the pool,
		# splash and mist.
		Props._falls_foam(tool, Vector3(x, pool + 0.03, land_z - 0.1), Vector2(full * 0.5 + 0.3, FOAM))
		Props._falls_spray(tool, Vector3(x, foot + 0.02, land_z), full, -pool + LIP_TOP)
		blots.append([Vector3(x, pool + 0.25, land_z + 0.1), Vector2(minf(2.8, full * 1.1), 0.8), "front"])
	var flow := MeshInstance3D.new()
	flow.name = "Flow"
	flow.mesh = tool.commit()
	flow.material_override = Props._falls_material()
	flow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	curtain.add_child(flow)
	SoftMist.build(blots, MIST, curtain)
	return curtain
