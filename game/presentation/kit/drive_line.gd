extends RefCounted
## World kit: a drive line, the long link for a control that turns something far off
## (the dressing's "drives", read by kit/new_pieces.gd). It is a real line shaft: iron shafts
## laid in straight runs between gearboxes at every turn, on posts where a run is long, from
## a gearbox against the control's pad to a bevel pinion on the wheel's axle gear, and on from a
## second pinion to a drum at the end (a winder). All of it is Blender parts
## (assets/models/drive_line.glb, tools/blender/models/drive_line.py).
##
## One drive in the dressing:
##   {"from": pad id, "axle": the wheel ride's platform id,
##    "feed": waypoints from the pad's gearbox to the gear's line, "carry": from the gear's
##    line to the drum, "long": why a reach over REACH_MAX is allowed (the guard lists it)}
## A waypoint is [x_cm, z_cm, up_m] over the floor the pad stands on, or with a fourth word:
## "post" (the run goes straight through on a bearing post) or "drum" (the run's end: the
## winder stands there, its axis along the last run). A z of "gear" is the axle gear's own line
## (z), so the runs meet the pinions. Two waypoints one over the other are a riser (the low and
## high gearbox joined, RISE apart). The route is data, laid hugging edges and never across open
## floor (a run over a walk stands HI, higher than a pip); the kit lays the boxes, runs, posts
## and gears, and nothing here moves a pip or feeds the simulation.
##
## The shafts and gears turn with the wheel's own shown turn (set_turn: the line runs RATIO
## times as fast as the wheel, the pinion's size against the gear's), so the line turns exactly
## while the wheel does, in play, in the memory and in a replay, and never otherwise. A run is
## one mesh (its tiles baked end to end) that turns about its own length; the boxes, posts and
## stand are still parts and fold into the scenery.
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")

const MODEL := "res://assets/models/drive_line.glb"
## The two axis heights over the floor the model has boxes and posts for, and the riser's rise.
const HI := 0.8
const LO := 0.3
const RISE := 0.5
## A gearbox's half side, the gear's and the pinion's reach from their apex to the end of their
## hubs (model drive_line.py), and the turns the line makes per turn of the wheel.
const BOX_HALF := 0.15
const GEAR_REACH := 0.27
const PINION_REACH := 0.42
const RATIO := 3.0
## One shaft tile laid per this many metres (the model is one metre, stretched to fit), so couplings stand about 2 m apart.
const TILE := 2.0
## The drum stand's bearings stand this far (m) each side of the drum's middle (outer face).
const STAND_REACH := 0.32
## The farthest (m) from the control's gearbox to the axle gear, and from the gear to the drum,
## a drive reaches without saying why ("long").
const REACH_MAX := 6.0
## The longest bare run (m) between supports.
const SPAN_MAX := 3.4

var root: Node3D
## The longest reach this drive has (m), the pad to the gear or the gear to its end.
var reach := 0.0
## The longest bare run of shaft (m) between two supports.
var longest_run := 0.0
## What turns: {"node": the part, "axis": "x" or "z", "rate": turns of the part per turn of the wheel}.
var _spin: Array[Dictionary] = []
var _last := NAN
var _colors: Dictionary = {}
var _base := 0.0

## The colours of the model's slots from a "link" look (kit/control_links.gd LOOKS).
static func colors_of(look: Dictionary) -> Dictionary:
	return {"iron": look.iron, "steel": (look.iron as Color).lightened(0.3), "wood": look.timber, "brass": look.brass, "rope": look.rope}

## A drive laid from `data` under `parent`. `ctx`: "pad" (the pad's floor point), "pad_half"
## (half its board, m), "mount" (the wheel's axle_mount()).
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
	var mount: Dictionary = ctx.mount
	var out: Vector3 = mount.out
	var apex: Vector3 = (mount.at as Vector3) + out * GEAR_REACH
	_part("drive_gear", apex, _yaw(-out), "z", 1.0)
	var feed := _nodes(data.get("feed", []), apex)
	var carry := _nodes(data.get("carry", []), apex)
	if feed.size() < 1 or carry.size() < 1: return
	# The control's gearbox stands against its pad's board, on the side the feed sets off to.
	var first: Dictionary = feed[0]
	var toward_pad := _axis(first.p, pad)
	first.p = Vector3(pad.x, first.p.y, pad.z) - toward_pad * (float(ctx.pad_half) + BOX_HALF + 0.03)
	first.q = first.p
	first.kind = "box"
	# Its bracket's arm lies over the pad's board, so box and pad stand as one piece.
	var clamp := Models.still(MODEL, "drive_clamp", _colors, root, false)
	clamp.transform = Transform3D(Basis(Vector3.UP, atan2(-toward_pad.z, toward_pad.x)), Vector3(first.p.x, _base, first.p.z))
	# Each end meets a pinion on the gear's line.
	var east: Vector3 = _axis(apex, feed[feed.size() - 1].p)
	var west: Vector3 = _axis(apex, carry[0].p)
	_part("drive_pinion", apex, _yaw(east), "z", RATIO)
	_part("drive_pinion", apex, _yaw(west), "z", RATIO)
	feed.append({"kind": "end", "p": apex + east * PINION_REACH, "q": apex + east * PINION_REACH})
	carry.push_front({"kind": "end", "p": apex + west * PINION_REACH, "q": apex + west * PINION_REACH})
	# A drum ends the carry: its stand's bearing takes the last run.
	var last: Dictionary = carry[carry.size() - 1]
	if last.kind == "drum":
		var run_dir: Vector3 = _axis(carry[carry.size() - 2].q, last.p)
		var drum: Vector3 = last.p
		last.p = drum - run_dir * STAND_REACH
		last.q = last.p
		last.kind = "end"
		var floor_at := Vector3(drum.x, _base, drum.z)
		var stand := Models.still(MODEL, "drive_drum_stand", _colors, root, false)
		stand.transform = Transform3D(Basis(Vector3.UP, atan2(run_dir.x, run_dir.z)), floor_at)
		_part("drive_drum", drum, atan2(run_dir.x, run_dir.z), "z", RATIO)
		# Its rope winds up from the drum over the hoist's pulley (the rope the sack hangs from).
		if data.has("rope_to"):
			var top := Vector3(float(data.rope_to[0]) / 100.0, _base + float(data.rope_to[2]), float(data.rope_to[1]) / 100.0)
			var from_p := drum + Vector3(0, 0.15, 0)
			var span := top - from_p
			var rope := Primitives.mesh_node(Primitives.shared_mesh("cylinder", 0.02, span.length(), 0.02), Primitives.shared_material(_colors.rope), from_p + span / 2.0, root)
			rope.name = "DriveRope"
			rope.basis = Basis(Quaternion(Vector3.UP, span.normalized()))
		reach = maxf(reach, Vector2(apex.x, apex.z).distance_to(Vector2(drum.x, drum.z)))
	reach = maxf(reach, Vector2(apex.x, apex.z).distance_to(Vector2(pad.x, pad.z)))
	_lay(feed)
	_lay(carry)

## The waypoints as nodes {"kind": "box", "post", "end" or "riser", "p": where its run comes
## in, "q": where the next leaves (the riser's high box)}.
func _nodes(points: Array, apex: Vector3) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for point: Variant in points:
		var at := Vector3(float(point[0]) / 100.0, _base + float(point[2]), apex.z if str(point[1]) == "gear" else float(point[1]) / 100.0)
		var word := str(point[3]) if (point as Array).size() > 3 else ""
		if not found.is_empty():
			var before: Dictionary = found[found.size() - 1]
			if absf(before.q.x - at.x) < 0.01 and absf(before.q.z - at.z) < 0.01 and absf(before.q.y - at.y) > 0.01:
				before.kind = "riser"
				before.q = at
				continue
		found.append({"kind": "post" if word == "post" else ("drum" if word == "drum" else "box"), "p": at, "q": at})
	return found

## The runs, boxes and posts between consecutive nodes.
func _lay(nodes: Array[Dictionary]) -> void:
	for index: int in range(nodes.size()):
		var node: Dictionary = nodes[index]
		match str(node.kind):
			"box": _box(node.p, "drive_box_hi" if absf(node.p.y - _base - HI) < 0.05 else "drive_box_lo")
			"riser": _riser(node.p)
			"post":
				var next: Vector3 = nodes[index + 1].p if index + 1 < nodes.size() else node.p + Vector3.RIGHT
				_post(node.p, _axis(node.p, next))
		if index + 1 >= nodes.size(): continue
		var from_p: Vector3 = node.q
		var to_p: Vector3 = nodes[index + 1].p
		var dir := _axis(from_p, to_p)
		var from_off := BOX_HALF if node.kind in ["box", "riser"] else 0.0
		var to_off := BOX_HALF if nodes[index + 1].kind in ["box", "riser"] else 0.0
		_run(from_p + dir * from_off, to_p - dir * to_off)

## A gearbox (a closed case: it turns a run through a right angle) centred at `at`.
func _box(at: Vector3, part: String) -> void:
	var box := Models.still(MODEL, part, _colors, root, false)
	box.position = at

## A riser: a low box and a high one joined by a casing, a run in at the low one and out at the high.
func _riser(at: Vector3) -> void:
	var box := Models.still(MODEL, "drive_riser", _colors, root, false)
	box.position = at

## A bearing post under a run along `dir` at `at` (its centre line's height).
func _post(at: Vector3, dir: Vector3) -> void:
	var post := Models.still(MODEL, "drive_post_hi" if absf(at.y - _base - HI) < 0.05 else "drive_post_lo", _colors, root, false)
	post.transform = Transform3D(Basis(Vector3.UP, 0.0 if absf(dir.x) > 0.5 else PI / 2.0), Vector3(at.x, _base, at.z))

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
	_spin.append({"node": node, "axis": "x", "rate": RATIO})

## A turning model part (a gear, a pinion, the drum) at `at`, its pivot turned `yaw`.
func _part(part: String, at: Vector3, yaw: float, axis: String, rate: float) -> void:
	var pivot := Node3D.new()
	pivot.name = part
	pivot.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	root.add_child(pivot)
	var node := Models.moving(MODEL, part, _colors, pivot, false)
	_spin.append({"node": node, "axis": axis, "rate": rate})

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
