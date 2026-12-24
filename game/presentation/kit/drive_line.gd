extends RefCounted
## World kit: a drive line, the long link for a control that turns a wheel far off (the dressing's
## "drives", read by kit/new_pieces.gd). An old mill's line shaft in timber: a wooden shaft laid in one
## straight run along a floor's lip, on bearing posts, from the control's pad to a bend of two peg cogs. There
## an upright shaft goes down through the lip and the line crosses under the floor, out of sight, to a second
## upright that comes up through the lip beside the wheel and turns the big peg gear on the wheel's hub with a
## pinion. The pad does not turn the line: the running wheel does, and the pad lets it. A toothed collar on the
## shaft's tail is held by a pawl; the pad's lever pulls a rod that runs under the floor to the lip and draws
## the pawl out of the teeth. Wherever the line or the rod goes through the floor stands the same iron edged
## plate (drive_collar): nothing lies across the floor between them, and nothing of the line stands where a pip
## can walk. Round the gear's edge the wheel winds the hoist's rope: up from the gear's side, over a sheave
## carried by the wheel's axle post, and straight, over the pips' heads, onto the hoist's own line at the wheel
## the sack starts under (tie_hoist), so the sack lifts because the wheel turns. All of it is Blender parts
## (assets/models/drive_line.glb, tools/blender/models/drive_line.py) in the colours of the wheel's timber and
## iron (the "link" look's "drive" palette, kit/control_links.gd LOOKS), so another level picks another look
## by picking another "link" look.
##
## One drive in the dressing:
##   {"from": pad id, "axle": the wheel ride's platform id,
##    "feed": waypoints from the pad's end to the bend, "hoist": the item spot the hoist leg starts at,
##    "long": why a reach over REACH_MAX is allowed (the guard lists it)}
## A feed waypoint is [x_cm, z_cm]: the line's start at the pad's end, the posts on the way, and last the bend
## (which has its own post). Every post is an edge stanchion (SADDLE_OUT), so the data lays the shaft
## out past a floor's drawn edge, clear of the head of a pip standing at it (the test guards it).
## The kit lays the posts, runs, cogs and rope, and nothing here moves a pip or feeds the simulation.
##
## The shafts, cogs and gears turn with the wheel's own shown turn (set_turn: the line runs RATIO times
## as fast as the wheel, the pinion's pegs against the gear's; the rope's sheave the winding's radius
## against its own), so the line turns exactly while the wheel does, in play, in the memory and in a
## replay. The pawl shows the pad (set_press): held, it stands clear; let go, its tooth rides over the
## collar's teeth as the wheel runs back and catches against them the other way. Meshing gears turn
## opposite ways, and an upright turns with the cog on its top. A run is one mesh
## (its tiles baked end to end) that turns about its own length; the still parts fold into the scenery.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")

const MODEL := "res://assets/models/drive_line.glb"
## The shaft's height over the floor (the axle's own height there), a pip's head under it.
const HI := 0.8
## The wheel's gear against an upright's pinion (model drive_line.py): the pegs' distance from the axle, how far the
## upright's axis stands out from the wheel's middle, the pinion's reach down from its pegs, and the turns the line
## makes per turn of the wheel.
const GEAR_R := 0.46
const UPRIGHT_OUT := 0.293
const PINION_REACH := 0.10
const RATIO := 6.0
## An upright ends this far (m) under the floor, in the box under its collar.
const FOOT_UNDER := 0.03
## A bend's cog body reaches this far back from its apex, and the post by the run coming in stands this far from it.
const CORNER_REACH := 0.30
const CORNER_POST := 0.40
## Half a tooth of a bend's cog (8 pegs): one of the two stands turned by it, so their pegs pass between each other.
const HALF_TOOTH := PI / 8.0
## The shaft's end reaches this far (m) past its first post, and the toothed collar sits this far along it from the end.
const TAIL := 0.45
const CATCH_AT := 0.12
## The toothed collar (model drive_ratchet): its teeth and the radius (m) each rises from and to. The pawl's nose
## rests NOSE_R from the shaft's axis, inside the teeth, straight under it.
const TOOTH := TAU / 8.0
const TOOTH_R0 := 0.105
const TOOTH_R1 := 0.145
const NOSE_R := 0.112
## Where the wheel rests (its low stop) the pawl's nose sits this share of a tooth past the tooth's steep face.
const SEATED := 0.08
## The pawl's pivot, this far (m) in from under the shaft (toward the pad) and below its axis; the pull rod takes
## it in the eye PAWL_ROD out from the pivot and PAWL_EYE under it; a held pad turns it by PAWL_PULL (radians), its
## nose clear of the teeth.
const PAWL_IN := 0.15
const PAWL_DOWN := 0.17
const PAWL_ROD := 0.13
const PAWL_EYE := 0.015
const PAWL_PULL := 0.28
## The pad's lever pivots this far in from its frame's edge and up (the model's hinge); its tail's eye is LEVER_TAIL
## out from the pivot, over the plate its rod goes down through; a held pad tilts it by LEVER_TILT (radians).
const LEVER_IN := 0.03
const LEVER_UP := 0.07
const LEVER_TAIL := 0.13
const LEVER_TILT := 0.113
## No plate stands higher over the floor than this (m): they are flush, pips walk over them.
const FLUSH := 0.03
## A post's saddle stands this far (m) out of its leg, toward the side its model faces (model drive_line.py).
const SADDLE_OUT := 0.14
## One shaft tile laid per this many metres (the model is one metre, stretched to fit).
const TILE := 1.0
## The farthest (m) from the control's post to the axle gear a drive reaches without saying why ("long").
const REACH_MAX := 6.0
## The longest bare run (m) between supports.
const SPAN_MAX := 3.4
## The winding's radius round the gear, the sheave's radius, how far out from the wheel's middle the winding is,
## and how much farther out the sheave stands (clear of the wheel's fins), and the rope's radius (m).
const COIL_R := 0.517
const SHEAVE_R := 0.1
const COIL_OUT := 0.219
const SHEAVE_LEAN := 0.06
## The sheave's yoke hangs from an arm this high (m) over its pin; the wheel's axle post is slim up to MAST_LOW
## (over the floor, a pip's head past it; model ride_wheel.py) and the rope's square mast goes on above.
const YOKE_UP := 0.17
const MAST_LOW := 1.05
const ROPE_R := 0.02
## The longest the hoist rope runs (m), bare and straight from the spool to the sheave.
const ROPE_MAX := 12.0

var root: Node3D
## The pad's lever and its rod, the pawl and its rod, the floor's height under each, and how far the pad is pressed (0 to 1).
var _lever: Node3D
var _lever_rod: Node3D
var _pawl: Node3D
var _pawl_rod: Node3D
var _pressed := 0.0
var _movers: Array[Node3D] = []
## The toothed collar's entry in _spin, and the wheel's turn at its low stop.
var _ratchet: Dictionary = {}
var _home := 0.0
## The wheel's middle and the way its axle points, and the foot of the axle post's leg (axle_mount).
var _hub := Vector3.ZERO
var _out := Vector3.BACK
var _post_foot := Vector3.ZERO
## The longest reach this drive has (m), the pad to the gear.
var reach := 0.0
## The longest bare run of shaft (m) between two supports.
var longest_run := 0.0
## The hoist rope's length (m), the gear to the hoist's line.
var rope_length := 0.0
## Where each part stands, in the drive's own space: {"name", "rect" (its footprint, Rect2 over x and z,
## m), "low" and "high" (the part's lowest and highest point, m)}. The test checks the ones that reach
## the floor against where pips walk.
var stands: Array[Dictionary] = []
## What turns: {"part": its model part, "node": it, "axis": "x" or "z", "rate": turns of the part per turn of the wheel, "rest": its angle
## (radians) while the wheel's is 0}.
var _spin: Array[Dictionary] = []
var _turn := NAN
var _colors: Dictionary = {}
var _base := 0.0

## The colours of the model's slots from a "link" look (kit/control_links.gd LOOKS): its "drive" palette
## (the wheel's timber and iron) and its rope.
static func colors_of(look: Dictionary) -> Dictionary:
	var colors: Dictionary = (look.drive as Dictionary).duplicate()
	# A shade darker than the hoist cable, so the two read apart at the post.
	colors["rope"] = (look.rope as Color).darkened(0.25)
	return colors

## A drive laid from `data` under `parent`. `ctx`: "pad" (the pad's floor point), "pad_half" (half its board, m), "mount" (the wheel's axle_mount()).
static func build(data: Dictionary, ctx: Dictionary, parent: Node3D, colors: Dictionary) -> RefCounted:
	var line: RefCounted = LazyScripts.fetch("res://presentation/kit/drive_line.gd").new()
	line._make(data, ctx, parent, colors)
	return line

func _make(data: Dictionary, ctx: Dictionary, parent: Node3D, colors: Dictionary) -> void:
	_colors = colors
	root = Node3D.new()
	root.name = "Drive_%s" % str(data.get("from", ""))
	parent.add_child(root)
	var pad: Vector3 = ctx.pad
	_base = pad.y
	var out: Vector3 = ctx.mount.out
	var hub: Vector3 = ctx.mount.at
	_hub = hub
	_out = out
	_post_foot = ctx.mount.post
	_home = ctx.mount.rest
	var feed: Array[Vector3] = []
	for point: Array in data.get("feed", []): feed.append(Vector3(float(point[0]) / 100.0, _base + HI, float(point[1]) / 100.0))
	if feed.size() < 2: return
	var turn: Vector3 = feed.pop_back()
	var into := _axis(feed[-1], turn)
	# The gear turns with the wheel. Its bottom pegs push the pinion the opposite way round, and the whole line turns
	# with that: both uprights `rate` about up, the lip's shaft the way its cog meshes with the first upright's.
	_part("drive_gear", hub, _about(_yaw(-out)), "z", out.z)
	var rate := -RATIO * out.z
	# A peg cog's body turned to run down from its apex: its own axis (z) points up.
	var down := Basis(Vector3.RIGHT, -PI / 2.0)
	var pinion := hub + out * UPRIGHT_OUT + Vector3.DOWN * GEAR_R
	_part("drive_pinion", pinion, down, "z", rate)
	_upright(pinion + Vector3.DOWN * PINION_REACH, rate, out)
	# The bend: two cogs at a right angle off the floor's lip, one turning the line down, a post before them.
	_part("drive_cog", turn, _about(_yaw(-into)), "z", -rate)
	_part("drive_cog", turn, down, "z", rate, HALF_TOOTH)
	_upright(turn + Vector3.DOWN * CORNER_REACH, rate, _axis_across(into, pad - turn))
	_post(turn - into * CORNER_POST, into, pad)
	# The runs along the lip, each between two supports; the posts under them.
	var supports: Array[Vector3] = feed.duplicate()
	supports.append(turn - into * CORNER_REACH)
	for index: int in range(supports.size() - 1):
		_run(supports[index], supports[index + 1], -rate)
		_post(supports[index], into, pad)
	_run(supports[0] - into * TAIL, supports[0], -rate)
	_catch(_pad_run(data, pad, ctx.pad_half), -rate)
	reach = Vector2(hub.x, hub.z).distance_to(Vector2(pad.x, pad.z))
	ContactShadows.raised(root)

## An upright shaft from `top` down through the floor's lip, turning `rate` about up, in its collar; `inland` is the
## level way from it to the floor.
func _upright(top: Vector3, rate: float, inland: Vector3) -> void:
	_run(top, Vector3(top.x, _base - FOOT_UNDER, top.z), -rate, "drive_upright")
	var collar := Models.still(MODEL, "drive_collar", _colors, root, false)
	collar.transform = Transform3D(_flat(inland), Vector3(top.x, _base, top.z))
	_note("drive_collar", collar)

## Where the pad's link runs: {"edge": the frame's edge point level with the collar (kept off the board's corners), "out":
## the way from it to the shaft, "dir": the way the shaft runs on, "axis": the toothed collar's place on the shaft}.
static func _pad_run(data: Dictionary, pad: Vector3, half: float) -> Dictionary:
	var first := Vector3(float(data.feed[0][0]) / 100.0, pad.y, float(data.feed[0][1]) / 100.0)
	var dir := _axis(first, Vector3(float(data.feed[1][0]) / 100.0, pad.y, float(data.feed[1][1]) / 100.0))
	var out := -_axis_across(dir, pad - first)
	var at := first - dir * (TAIL - CATCH_AT)
	var slide := clampf((at - pad).dot(dir), -(half - 0.06), half - 0.06)
	return {"edge": pad + dir * slide + out * half, "out": out, "dir": dir, "axis": at + Vector3.UP * HI}

## The catch the pad works, along `run` (_pad_run): the toothed collar on the shaft's tail (turning `rate` about the
## run's way, with it), the pawl under it on its own stake, the rod from the pawl down through a plate at the lip, and
## at the pad its lever, whose tail takes the same rod's other end through a plate beside the frame. Between the plates
## the rod runs under the floor. The collar is turned so that the lifting wheel drives its steep faces at the pawl.
func _catch(run: Dictionary, rate: float) -> void:
	var edge: Vector3 = run.edge
	var out: Vector3 = run.out
	var axis: Vector3 = run.axis
	var dir: Vector3 = run.dir * signf(rate)
	_part("drive_ratchet", axis, _along(dir), "x", absf(rate), -SEATED * TOOTH - absf(rate) * _home)
	_ratchet = _spin.back()
	# The lever, turning about its pin on the hinge.
	var yaw := _flat(out)
	var hinge := Models.still(MODEL, "drive_pad_hinge", _colors, root, false)
	hinge.transform = Transform3D(yaw, edge)
	_note("drive_pad_hinge", hinge)
	_lever = _mover("drive_pad_lever", Transform3D(yaw, edge - out * LEVER_IN + Vector3(0, LEVER_UP, 0)))
	_note("drive_pad_lever", _lever.get_parent())
	# The two plates the rod goes through, each running on from its hole: away from the board, and in to the lip.
	var at_pad := edge + out * (LEVER_TAIL - LEVER_IN)
	var at_lip := Vector3(axis.x, _base, axis.z) - out * (PAWL_IN - PAWL_ROD)
	_plate(at_pad, out)
	_plate(at_lip, -out)
	_lever_rod = _mover("drive_pull", Transform3D(yaw, at_pad - Vector3(0, FOOT_UNDER, 0)))
	_pawl_rod = _mover("drive_pull", Transform3D(yaw, at_lip - Vector3(0, FOOT_UNDER, 0)))
	# The pawl (x along the shaft, z out from the pad) on its stake, which stands on the lip's plate.
	var along := out.cross(Vector3.UP)
	var basis := Basis(along, Vector3.UP, out)
	var pivot := axis - out * PAWL_IN - Vector3(0, PAWL_DOWN, 0)
	var stake := Models.still(MODEL, "drive_catch", _colors, root, false)
	stake.transform = Transform3D(basis, Vector3(pivot.x, _base, pivot.z))
	_note("drive_catch", stake)
	_pawl = _mover("drive_pawl", Transform3D(basis, pivot))
	set_press(0.0, true)
	# The rods are noted at their laid length.
	_note("drive_pull", _lever_rod.get_parent())
	_note("drive_pull", _pawl_rod.get_parent())
	_note("drive_pawl", _pawl.get_parent())

## A floor plate at `at`, running on from its hole the level way `toward`.
func _plate(at: Vector3, toward: Vector3) -> void:
	var plate := Models.still(MODEL, "drive_collar", _colors, root, false)
	plate.transform = Transform3D(_flat(toward), at)
	_note("drive_collar", plate)

## A model part that moves on its own (the lever, the pawl, their rods): its inner node placed at `at`, kept whole by the fold.
func _mover(part: String, at: Transform3D) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = part
	pivot.transform = at
	root.add_child(pivot)
	var node := Models.moving(MODEL, part, _colors, pivot, false)
	_movers.append(node)
	return node

## The pad is pressed `share` (0 up, 1 down) of the way: the lever dips and lifts its tail, and the rod under the floor
## draws the pawl out of the collar's teeth.
func set_press(share: float, force: bool = false) -> void:
	share = clampf(share, 0.0, 1.0)
	if is_equal_approx(share, _pressed) and not force: return
	_pressed = share
	if _lever == null: return
	_lever.rotation = Vector3(0, 0, LEVER_TILT * share)
	_lever_rod.scale = Vector3(1, FOOT_UNDER + LEVER_UP + LEVER_TAIL * sin(LEVER_TILT * share), 1)
	_pose_pawl()

## The pawl at the pad's share and the collar's turn: clear of the teeth while held, else resting in them and
## lifted over each as the wheel runs back.
func _pose_pawl() -> void:
	if _pawl == null: return
	var turn := _home if is_nan(_turn) else _turn
	var past := fposmod((_home - turn) * absf(float(_ratchet.rate)) / TOOTH + SEATED, 1.0)
	var ride := maxf(0.0, lerpf(TOOTH_R0, TOOTH_R1, past) - NOSE_R) / PAWL_IN
	var angle := maxf(ride, PAWL_PULL * _pressed)
	_pawl.rotation = Vector3(angle, 0, 0)
	# The rod's top stays in the eye as the pawl turns: the rod leans in and drops with it.
	var pivot := _pawl.get_parent() as Node3D
	var eye := Basis(Vector3.RIGHT, angle) * Vector3(0, -PAWL_EYE, PAWL_ROD)
	var rod := _pawl_rod.get_parent() as Node3D
	rod.position = Vector3(pivot.position.x, rod.position.y, pivot.position.z) + pivot.basis.z * eye.z
	_pawl_rod.scale = Vector3(1, FOOT_UNDER + HI - PAWL_DOWN + eye.y, 1)

## The hoist rope: from the gear's side that goes down as the wheel lifts (so it winds the rope in), straight up to a
## sheave the axle post carries, over it and straight onto the hoist's line at its wheel `at`, where the line leaves it.
func tie_hoist(at: Vector3) -> void:
	var side := _hub + _out * COIL_OUT + Vector3(-COIL_R, 0, 0)
	var radius := SHEAVE_R - 0.005
	var top := Vector3(side.x, at.y - radius, _hub.z + _out.z * (COIL_OUT + SHEAVE_LEAN))
	var toward := Vector3(at.x - top.x, 0.0, at.z - top.z).normalized()
	var pin := top + toward * radius
	_part("drive_sheave", pin, _about(atan2(toward.z, -toward.x)), "z", -COIL_R / radius)
	var yoke := Models.still(MODEL, "drive_yoke", _colors, root, false)
	yoke.transform = Transform3D(_about(atan2(toward.z, -toward.x)), pin)
	_note("drive_yoke", yoke)
	# The mast on the axle post, from just under its top (MAST_LOW, past a pip's head) to the arm the yoke hangs from.
	var head := Vector3(_post_foot.x, pin.y + YOKE_UP, _post_foot.z)
	_beam(_post_foot + Vector3(0, MAST_LOW - 0.01, 0), head)
	_beam(head, Vector3(pin.x, head.y, pin.z))
	_stick("DriveRope", side, top)
	# Over the sheave, from its side to its top.
	var last := top
	for step: int in range(1, 4):
		var angle := PI / 6.0 * step
		var next := pin - toward * radius * cos(angle) + Vector3(0, radius * sin(angle), 0)
		_stick("DriveRopeArc%d" % step, last, next)
		last = next
	_stick("DriveRopeRun", last, at)
	rope_length = side.distance_to(top) + last.distance_to(at)
	# The mast, yoke and rope cast with the rest of the line.
	ContactShadows.raised(root)
	_turn_parts()

## A square timber from `a` to `b`.
func _beam(a: Vector3, b: Vector3) -> void:
	var beam := Models.still(MODEL, "drive_beam", _colors, root, false)
	beam.transform = Transform3D(_along((b - a).normalized()) * Basis.from_scale(Vector3(a.distance_to(b), 1, 1)), (a + b) / 2.0)
	_note("drive_beam", beam)

## A straight rope from `a` to `b`.
func _stick(node_name: String, a: Vector3, b: Vector3) -> void:
	var span := b - a
	var rope := Primitives.mesh_node(Primitives.shared_mesh("cylinder", ROPE_R, span.length(), ROPE_R), Primitives.shared_material(_colors.rope), a + span / 2.0, root)
	rope.name = node_name
	rope.basis = Basis(Quaternion(Vector3.UP, span.normalized()))
	_note(node_name, rope)

## A bearing post by a run along `dir` at `at` (the shaft's own line). It is an edge stanchion: its foot stands
## SADDLE_OUT back from the shaft toward the floor (the side `floor_at` lies on), so the data lays the shaft just
## outside a floor's edge and every foot lands on its lip, off the walkable floor.
func _post(at: Vector3, dir: Vector3, floor_at: Vector3) -> void:
	var post := Models.still(MODEL, "drive_post", _colors, root, false)
	var out := -_axis_across(dir, floor_at - at)
	var basis := Basis(Vector3.UP, atan2(out.x, out.z))
	post.transform = Transform3D(basis, Vector3(at.x, _base, at.z) - basis * Vector3.BACK * SADDLE_OUT)
	_note("drive_post", post)

## One run of shaft from `a` to `b`: the model's tile (`part`) laid end to end as one mesh, turning `rate` about the way
## from `a` to `b`.
func _run(a: Vector3, b: Vector3, rate: float, part: String = "drive_shaft") -> void:
	var length := a.distance_to(b)
	if length < 0.04: return
	longest_run = maxf(longest_run, length)
	var dir := (b - a) / length
	var count := maxi(1, roundi(length / TILE))
	var stretch := length / float(count)
	var tile := Models.painted(MODEL, part, _colors)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index: int in range(count):
		var offset := -length / 2.0 + (float(index) + 0.5) * stretch
		tool.append_from(tile, 0, Transform3D(Basis.from_scale(Vector3(stretch, 1.0, 1.0)), Vector3(offset, 0, 0)))
	var pivot := Node3D.new()
	pivot.name = "Run"
	pivot.transform = Transform3D(_along(dir), (a + b) / 2.0)
	root.add_child(pivot)
	var node := MeshInstance3D.new()
	node.name = "Shaft"
	node.mesh = tool.commit()
	node.material_override = Primitives.palette_material(Primitives.shared_material(Color.WHITE))
	pivot.add_child(node)
	_note(part, pivot)
	_spin.append({"part": part, "node": node, "axis": "x", "rate": rate, "rest": 0.0})

## A turning model part (a gear, a cog, a sheave) at `at`, its pivot turned by `basis`; `rest` as in _spin.
func _part(part: String, at: Vector3, basis: Basis, axis: String, rate: float, rest: float = 0.0) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = part
	pivot.transform = Transform3D(basis, at)
	root.add_child(pivot)
	var node := Models.moving(MODEL, part, _colors, pivot, false)
	_spin.append({"part": part, "node": node, "axis": axis, "rate": rate, "rest": rest})
	_note(part, pivot)
	# A gear or cog casts as the disc it turns in.
	if axis == "z": ContactShadows.raised(pivot, true)
	return node

## Notes where `node` (placed under the drive's root) stands: the box its meshes fill.
func _note(part: String, node: Node3D) -> void:
	var box := _bounds(node, node.transform)
	if box.size == Vector3.ZERO and box.position == Vector3.ZERO: return
	stands.append({"name": part, "rect": Rect2(box.position.x, box.position.z, box.size.x, box.size.z), "low": box.position.y, "high": box.end.y})

## The box in the drive's space that the meshes under `node` fill, `to_root` being the node's place there.
func _bounds(node: Node3D, to_root: Transform3D) -> AABB:
	var box := AABB()
	var first := true
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		box = to_root * (node as MeshInstance3D).get_aabb()
		first = false
	for child: Node in node.get_children():
		if not child is Node3D: continue
		var inner := _bounds(child as Node3D, to_root * (child as Node3D).transform)
		if inner.size == Vector3.ZERO and inner.position == Vector3.ZERO: continue
		box = inner if first else box.merge(inner)
		first = false
	return box

## The wheel has turned to `turn` (radians): every shaft and gear follows, only when it changed.
func set_turn(turn: float) -> void:
	if is_equal_approx(turn, _turn): return
	_turn = turn
	_turn_parts()

## Every turning part at the wheel's turn, and the pawl on the collar's teeth.
func _turn_parts() -> void:
	if is_nan(_turn): return
	for spin: Dictionary in _spin:
		var angle: float = float(spin.rest) + _turn * float(spin.rate)
		spin.node.rotation = Vector3(angle, 0, 0) if spin.axis == "x" else Vector3(0, 0, angle)
	_pose_pawl()

## Every node that turns, kept whole by the static fold.
func moving_parts() -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	for spin: Dictionary in _spin: nodes.append(spin.node)
	nodes.append_array(_movers)
	return nodes

## The unit step of the level's axis from `a` toward `b` (a run is along one axis).
static func _axis(a: Vector3, b: Vector3) -> Vector3:
	var d := b - a
	var best := Vector3.RIGHT if absf(d.x) >= absf(d.z) else Vector3.BACK
	return best * signf(d.dot(best))

## The level's axis across `along` that points the way `toward` does.
static func _axis_across(along: Vector3, toward: Vector3) -> Vector3:
	var across := Vector3(absf(along.z), 0, absf(along.x))
	return across * signf(toward.dot(across))

## The turn about up that points a part's -z at `dir` (a gear's body runs back along -z).
func _yaw(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)

## The turn about up by `yaw`.
func _about(yaw: float) -> Basis:
	return Basis(Vector3.UP, yaw)

## The turn about up that points a part's x along the level `dir`.
func _flat(dir: Vector3) -> Basis:
	return Basis(Vector3.UP, atan2(-dir.z, dir.x))

## A basis whose x runs along `dir`.
func _along(dir: Vector3) -> Basis:
	if dir.is_equal_approx(Vector3.LEFT): return Basis(Vector3.UP, PI)
	return Basis(Quaternion(Vector3.RIGHT, dir))
