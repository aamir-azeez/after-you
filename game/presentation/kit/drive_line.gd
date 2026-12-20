extends RefCounted
## World kit: a drive line, the long link for a control that turns a wheel far off (the dressing's
## "drives", read by kit/new_pieces.gd). An old mill's line shaft in timber: a wooden shaft laid in one
## straight run from a bearing post at the control's pad to the wheel's axle, on bearing posts where it
## is long, with at most one bend (two peg cogs at a right angle, a bearing post on each run, where the
## run must turn to meet the axle: the axle points at the camera, the pad is off to one side). On the
## axle a big peg gear takes the shaft's small pinion, and a rope spool on its far side winds the hoist
## rope, which runs straight to its own sheave on the hoist's post and drops to a toggle. All of it is
## Blender parts (assets/models/drive_line.glb, tools/blender/models/drive_line.py) in the colours of
## the wheel's timber and iron (the "link" look's "drive" palette, kit/control_links.gd LOOKS), so
## another level picks another look by picking another "link" look.
##
## One drive in the dressing:
##   {"from": pad id, "axle": the wheel ride's platform id,
##    "feed": waypoints from the pad's end to the gear's line, "pulley": the hoist post's sheave,
##    "long": why a reach over REACH_MAX is allowed (the guard lists it)}
## A feed waypoint is [x_cm, z_cm], or with a third word "post" (a bearing post the run goes through)
## or "bend" (the one turn, the last waypoint). A z of "gear" is the axle gear's own line (z), so the
## last run meets the pinion. The first waypoint is the line's start at the pad's end. Every post is an edge
## stanchion (SADDLE_OUT), so the data lays the shaft just outside a floor's edge, on its lip, where nobody
## walks: no part stands on a floor a pip can walk (the test guards it).
## The pulley is [x_cm, z_cm, up_m]: the hoist post's axis and the sheave's height over the floor the
## pad stands on. The route is data, laid hugging edges and never across open floor (a run stands HI,
## higher than a pip); the kit lays the posts, runs, cogs and rope, and nothing here moves a pip or
## feeds the simulation.
##
## The shafts, cogs and gears turn with the wheel's own shown turn (set_turn: the line runs RATIO times
## as fast as the wheel, the pinion's size against the gear's; the rope's sheave the spool's radius
## against its own), so the line turns exactly while the wheel does, in play, in the memory and in a
## replay, and never otherwise. A run is one mesh (its tiles baked end to end) that turns about its own
## length; the posts, bracket and toggle are still parts and fold into the scenery.
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")

const MODEL := "res://assets/models/drive_line.glb"
## The shaft's height over the floor (the axle's own height there), a pip's head under it.
const HI := 0.8
## The gear's and the pinion's reach from their apex to the end of their hubs, and the turns the line
## makes per turn of the wheel (model drive_line.py).
const GEAR_REACH := 0.27
const PINION_REACH := 0.42
const RATIO := 3.0
## A bend's cog body reaches this far back from its apex, and the post by the run coming in stands this far from it.
const CORNER_REACH := 0.30
const CORNER_POST := 0.40
## The shaft's end reaches this far (m) past its first post, and the pad's yoke stands this far along it from the end.
const TAIL := 0.45
const YOKE_AT := 0.15
## The yoke's eye stands this far (m) toward the pad from the shaft's axis, the pad arm's eye this far in from its edge,
## and the tie rod's radius (model drive_line.py).
const YOKE_EYE := 0.34
const ARM_EYE := 0.03
const ARM_HEIGHT := 0.8
const TIE_R := 0.028
## A post's saddle stands this far (m) out of its leg, toward the side its model faces (model drive_line.py).
const SADDLE_OUT := 0.08
## One shaft tile laid per this many metres (the model is one metre, stretched to fit).
const TILE := 2.0
## The farthest (m) from the control's post to the axle gear a drive reaches without saying why ("long").
const REACH_MAX := 6.0
## The longest bare run (m) between supports.
const SPAN_MAX := 3.4
## The spool's coil radius, the sheave's radius, where the coil's middle stands out of the apex (+z of
## the gear's part), the bracket's arm length, and the rope's drop under the sheave and its radius (m).
const COIL_R := 0.15
const SHEAVE_R := 0.1
const COIL_OUT := 0.22
const ARM := 0.30
const DROP := 0.9
const ROPE_R := 0.02
## The longest the hoist rope runs (m), bare and straight from the spool to the sheave.
const ROPE_MAX := 12.0

var root: Node3D
## The longest reach this drive has (m), the pad to the gear.
var reach := 0.0
## The longest bare run of shaft (m) between two supports.
var longest_run := 0.0
## How many turns the shaft makes (0 or 1).
var bends := 0
## The hoist rope's length (m), the spool to the sheave.
var rope_length := 0.0
## Where each part stands, in the drive's own space: {"name", "rect" (its footprint, Rect2 over x and z,
## m), "low" and "high" (the part's lowest and highest point, m)}. The test checks the ones that reach
## the floor against where pips walk.
var stands: Array[Dictionary] = []
## What turns: {"node": the part, "axis": "x" or "z", "rate": turns of the part per turn of the wheel}.
var _spin: Array[Dictionary] = []
var _last := NAN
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
	var line: RefCounted = load("res://presentation/kit/drive_line.gd").new()
	line._make(data, ctx, parent, colors)
	return line

func _make(data: Dictionary, ctx: Dictionary, parent: Node3D, colors: Dictionary) -> void:
	_colors = colors
	root = Node3D.new()
	root.name = "Drive_%s" % str(data.get("from", ""))
	parent.add_child(root)
	var pad: Vector3 = ctx.pad
	_base = pad.y
	var half: float = ctx.pad_half
	var mount: Dictionary = ctx.mount
	var out: Vector3 = mount.out
	var apex: Vector3 = (mount.at as Vector3) + out * GEAR_REACH
	_part("drive_gear", apex, _yaw(-out), "z", 1.0)
	var feed := _nodes(data.get("feed", []), apex)
	if feed.size() < 2: return
	var last: Dictionary = feed[feed.size() - 1]
	var into := _axis(feed[feed.size() - 2].p, last.p)
	var onward := _axis(last.p, apex)
	var east := -onward
	var turn: Vector3 = last.p
	# Where the first run's far end is: the bend's cog, or the pinion on a straight feed.
	var run_end := apex + east * PINION_REACH
	var onward_start := Vector3.ZERO
	if last.kind == "bend":
		# The bend: two cogs at a right angle at the corner, a bearing post on each run.
		bends = 1
		var back := -into
		_part("drive_cog", turn, _yaw(back), "z", RATIO)
		_part("drive_cog", turn, _yaw(onward), "z", RATIO)
		_post(turn + back * CORNER_POST, into)
		run_end = turn + back * CORNER_REACH
		onward_start = turn + onward * CORNER_REACH
	# The runs, each between two supports; the posts under them.
	var supports: Array[Vector3] = []
	for node: Dictionary in feed:
		if node.kind != "bend": supports.append(node.p)
	supports.append(run_end)
	for index: int in range(supports.size() - 1):
		_run(supports[index], supports[index + 1])
		_post(supports[index], _axis(supports[index], supports[index + 1]))
	# The pinion on the gear's line, and the last run into it, which carries on the cogs' and the pinion's own
	# bearings (no post stands on the floor out there).
	_part("drive_pinion", apex, _yaw(east), "z", RATIO)
	if last.kind == "bend": _run(onward_start, apex + east * PINION_REACH)
	_pad_link(supports[0], _axis(supports[0], supports[1]), pad, half)
	reach = maxf(reach, Vector2(apex.x, apex.z).distance_to(Vector2(pad.x, pad.z)))
	if data.has("pulley"): _rope(data.pulley, apex, out)

## The pad's link to the line: its own lever on the board's frame edge (inside the board's footprint), an upright rod
## from it and a tie rod overhead to a yoke on the shaft's end, which reaches a little past the first post. Press the pad
## and the arm pulls the line.
func _pad_link(first: Vector3, dir: Vector3, pad: Vector3, half: float) -> void:
	var toward := _axis(first, pad)
	var out := -toward
	var tail := first - dir * TAIL
	_run(tail, first)
	var yoke_at := tail + dir * YOKE_AT
	var yoke := Models.still(MODEL, "drive_yoke", _colors, root, false)
	yoke.transform = Transform3D(Basis(Vector3.UP, atan2(toward.x, toward.z)), yoke_at)
	_note("drive_yoke", yoke)
	# The arm stands on the frame edge level with the yoke (kept off the board's corners).
	var slide := clampf((yoke_at - pad).dot(dir), -(half - 0.06), half - 0.06)
	var edge := Vector3(pad.x, _base, pad.z) + dir * slide + out * half
	var arm := Models.still(MODEL, "drive_pad_arm", _colors, root, false)
	arm.transform = Transform3D(Basis(Vector3.UP, atan2(-out.z, out.x)), edge)
	_note("drive_pad_arm", arm)
	_stick("DriveTie", edge - out * ARM_EYE + Vector3(0, ARM_HEIGHT, 0), yoke_at + toward * YOKE_EYE, _colors.wood, TIE_R)

## The feed's waypoints as nodes {"kind": "post", "bend" or "start", "p": where}, at the shaft's height.
func _nodes(points: Array, apex: Vector3) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for point: Variant in points:
		var word := str((point as Array)[2]) if (point as Array).size() > 2 else ""
		found.append({"kind": word if not word.is_empty() else "start", "p": Vector3(float(point[0]) / 100.0, _base + HI, apex.z if str(point[1]) == "gear" else float(point[1]) / 100.0)})
	return found

## The hoist rope: from the spool's top straight to its own sheave on the hoist post, over it and down
## to a toggle. The bracket stands on the post's side that faces the wheel.
func _rope(pulley: Array, apex: Vector3, out: Vector3) -> void:
	var post := Vector3(float(pulley[0]) / 100.0, _base + float(pulley[2]), float(pulley[1]) / 100.0)
	var toward := Vector3(apex.x - post.x, 0.0, apex.z - post.z).normalized()
	var yaw := atan2(-toward.z, toward.x)
	var bracket := Models.still(MODEL, "drive_bracket", _colors, root, false)
	bracket.transform = Transform3D(Basis(Vector3.UP, yaw), post)
	_note("drive_bracket", bracket)
	var pin := post + toward * ARM
	_part("drive_sheave", pin, yaw, "z", COIL_R / SHEAVE_R)
	var from_p := apex + out * COIL_OUT + Vector3(0, COIL_R, 0)
	var to_p := pin + Vector3(0, SHEAVE_R - 0.005, 0)
	rope_length = from_p.distance_to(to_p)
	_stick("DriveRope", from_p, to_p)
	var down := pin - toward * (SHEAVE_R - 0.005)
	_stick("DriveRopeDrop", down, down - Vector3(0, DROP, 0))
	var toggle := Models.still(MODEL, "drive_toggle", _colors, root, false)
	toggle.position = down - Vector3(0, DROP, 0)
	_note("drive_toggle", toggle)

## A straight rope (or, with a colour and radius, a rod) from `a` to `b`.
func _stick(node_name: String, a: Vector3, b: Vector3, color: Color = Color.TRANSPARENT, radius: float = ROPE_R) -> void:
	var span := b - a
	var rope := Primitives.mesh_node(Primitives.shared_mesh("cylinder", radius, span.length(), radius), Primitives.shared_material(color if color.a > 0.0 else _colors.rope), a + span / 2.0, root)
	rope.name = node_name
	rope.basis = Basis(Quaternion(Vector3.UP, span.normalized()))
	_note(node_name, rope)

## A bearing post by a run along `dir` at `at` (the shaft's own line). It is an edge stanchion: its foot stands
## SADDLE_OUT back from the shaft, on the east side's lip for a run along z, so the data lays the shaft just
## outside a floor's edge and every foot lands off the walkable floor.
func _post(at: Vector3, dir: Vector3) -> void:
	var post := Models.still(MODEL, "drive_post", _colors, root, false)
	var basis := Basis(Vector3.UP, 0.0 if absf(dir.x) > 0.5 else PI / 2.0)
	post.transform = Transform3D(basis, Vector3(at.x, _base, at.z) - basis * Vector3.BACK * SADDLE_OUT)
	_note("drive_post", post)

## One run of shaft from `a` to `b`: the model's tile laid end to end as one mesh, turning about its length.
func _run(a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	if length < 0.04: return
	longest_run = maxf(longest_run, length)
	var dir := (b - a) / length
	var count := maxi(1, roundi(length / TILE))
	var stretch := length / float(count)
	var tile := Models.painted(MODEL, "drive_shaft", _colors)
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
	_note("drive_shaft", pivot)
	_spin.append({"node": node, "axis": "x", "rate": RATIO})

## A turning model part (a gear, a cog, a sheave) at `at`, its pivot turned `yaw`.
func _part(part: String, at: Vector3, yaw: float, axis: String, rate: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = part
	pivot.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	root.add_child(pivot)
	var node := Models.moving(MODEL, part, _colors, pivot, false)
	_spin.append({"node": node, "axis": axis, "rate": rate})
	_note(part, pivot)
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
	if is_equal_approx(turn, _last): return
	_last = turn
	for spin: Dictionary in _spin:
		var node: Node3D = spin.node
		var angle: float = turn * float(spin.rate)
		if spin.axis == "x": node.rotation = Vector3(angle, 0, 0)
		else: node.rotation = Vector3(0, 0, angle)

## Every node that turns, kept whole by the static fold.
func moving_parts() -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	for spin: Dictionary in _spin: nodes.append(spin.node)
	return nodes

## The unit step of the level's axis from `a` toward `b` (a run is along one axis).
func _axis(a: Vector3, b: Vector3) -> Vector3:
	var d := b - a
	var best := Vector3.RIGHT if absf(d.x) >= absf(d.z) else Vector3.BACK
	if Vector2(d.x, d.z).length() < 0.01: best = Vector3.UP
	return best * signf(d.dot(best))

## The turn about up that points a part's -z at `dir` (a gear's body runs back along -z).
func _yaw(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)

## A basis whose x runs along `dir`.
func _along(dir: Vector3) -> Basis:
	if dir.is_equal_approx(Vector3.LEFT): return Basis(Vector3.UP, PI)
	return Basis(Quaternion(Vector3.RIGHT, dir))
