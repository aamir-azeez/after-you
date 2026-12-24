extends RefCounted
## World kit: a drive line, the long link for a control that turns a wheel far off (the dressing's
## "drives", read by kit/new_pieces.gd). An old mill's line shaft in timber: a wooden shaft laid in one
## straight run along a floor's lip, on bearing posts, from the control's pad to a bend of two peg cogs. There
## an upright shaft goes down through the lip and the line crosses under the floor, out of sight, to a second
## upright that comes up through the lip beside the wheel and turns the big peg gear on the wheel's hub with a
## pinion. Where an upright goes through the floor stands a plate with the collar it turns in (drive_collar):
## nothing lies across the floor between them, and nothing of the line stands where a pip can walk. Round the
## gear's edge the wheel winds the hoist rope, which runs straight, over the pips' heads, to its own sheave on
## the hoist's post and drops to a toggle. All of it is
## Blender parts (assets/models/drive_line.glb, tools/blender/models/drive_line.py) in the colours of
## the wheel's timber and iron (the "link" look's "drive" palette, kit/control_links.gd LOOKS), so
## another level picks another look by picking another "link" look.
##
## One drive in the dressing:
##   {"from": pad id, "axle": the wheel ride's platform id,
##    "feed": waypoints from the pad's end to the bend, "pulley": the hoist post's sheave,
##    "long": why a reach over REACH_MAX is allowed (the guard lists it)}
## A feed waypoint is [x_cm, z_cm]: the line's start at the pad's end, the posts on the way, and last the bend
## (which has its own post). Every post is an edge stanchion (SADDLE_OUT), so the data lays the shaft just
## outside a floor's edge, on its lip, where nobody walks (the test guards it).
## The pulley is [x_cm, z_cm, up_m]: the hoist post's axis and the sheave's height over the floor the
## pad stands on. The kit lays the posts, runs, cogs and rope, and nothing here moves a pip or
## feeds the simulation.
##
## The shafts, cogs and gears turn with the wheel's own shown turn (set_turn: the line runs RATIO times
## as fast as the wheel, the pinion's pegs against the gear's; the rope's sheave the winding's radius
## against its own), so the line turns exactly while the wheel does, in play, in the memory and in a
## replay. The pad's crank takes the line a few degrees with it as the pad sinks (set_press), so it starts at
## once. Meshing gears turn opposite ways, and an upright turns with the cog on its top. A run is one mesh
## (its tiles baked end to end) that turns about its own length; the still parts fold into the scenery.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")

const MODEL := "res://assets/models/drive_line.glb"
## The shaft's height over the floor (the axle's own height there), a pip's head under it.
const HI := 0.8
## The wheel's gear against an upright's pinion (model drive_line.py): the pegs' distance from the axle, how far the
## upright's axis stands out from the wheel's middle, the pinion's reach down from its pegs, and the turns the line
## makes per turn of the wheel.
const GEAR_R := 0.38
const UPRIGHT_OUT := 0.313
const PINION_REACH := 0.10
const RATIO := 4.0
## An upright ends this far (m) under the floor, in the box under its collar.
const FOOT_UNDER := 0.03
## A bend's cog body reaches this far back from its apex, and the post by the run coming in stands this far from it.
const CORNER_REACH := 0.30
const CORNER_POST := 0.40
## Half a tooth of a bend's cog (8 pegs): one of the two stands turned by it, so their pegs pass between each other.
const HALF_TOOTH := PI / 8.0
## The shaft's end reaches this far (m) past its first post, and the pad's crank stands this far along it from the end.
const TAIL := 0.45
const CRANK_AT := 0.12
## The pad's link: a rod slides in a shallow channel flush in the floor, from the hood against the pad's frame to the
## floor's lip, where a crank hangs from the shaft's tail and its pin takes the rod's eye. The rod rides this high (m)
## and the crank's arm is ARM long from the shaft's axis to its pin; the pad's lever pivots this far in from its frame's
## edge and up (the model's hinge), the rod's pad-end eye rests this far out of the edge, the hood is this long, and the
## channel stops this far short of the shaft (the lip's edge).
const ROD_Y := 0.02
const ARM := 0.79
const LEVER_IN := 0.03
const LEVER_UP := 0.07
const ROD_START := 0.08
const HOOD_LEN := 0.26
const LIP_GAP := 0.12
## The crank hangs leaning in, its pin LEAN (m) from under the shaft, so the rod ends over the floor's lip. Pressed all
## the way down, the pad pulls the rod SLIDE (m) toward itself, the crank and the shaft turn by the angle that takes, and
## the pad's lever dips by LEVER_TILT (radians).
const LEAN := 0.13
const SLIDE := 0.06
const LEVER_TILT := 0.113
## Half the width (m) of the strip of floor the channel lies in: no seam or trim is laid there (floor_slot).
const SLOT_HALF := 0.08
## No channel, hood or collar stands higher over the floor than this (m): they are flush, pips walk over them.
const FLUSH := 0.03
## A post's saddle stands this far (m) out of its leg, toward the side its model faces (model drive_line.py).
const SADDLE_OUT := 0.08
## One shaft tile laid per this many metres (the model is one metre, stretched to fit).
const TILE := 1.0
## The farthest (m) from the control's post to the axle gear a drive reaches without saying why ("long").
const REACH_MAX := 6.0
## The longest bare run (m) between supports.
const SPAN_MAX := 3.4
## The winding's radius round the gear, the sheave's radius, how far out from the wheel's middle the winding is,
## the bracket's arm length, and the rope's drop under the sheave and its radius (m).
const COIL_R := 0.437
const SHEAVE_R := 0.1
const COIL_OUT := 0.222
const BRACKET_ARM := 0.30
const DROP := 0.9
const ROPE_R := 0.02
## The longest the hoist rope runs (m), bare and straight from the spool to the sheave.
const ROPE_MAX := 12.0

var root: Node3D
## The pad's lever, the sliding rod and the crank on the shaft's tail, and how far the pad is pressed (0 to 1).
var _lever: Node3D
var _rod: Node3D
var _crank: Node3D
var _rod_len := 1.0
var _pressed := 0.0
var _movers: Array[Node3D] = []
## The longest reach this drive has (m), the pad to the gear.
var reach := 0.0
## The longest bare run of shaft (m) between two supports.
var longest_run := 0.0
## The hoist rope's length (m), the spool to the sheave.
var rope_length := 0.0
## Where each part stands, in the drive's own space: {"name", "rect" (its footprint, Rect2 over x and z,
## m), "low" and "high" (the part's lowest and highest point, m)}. The test checks the ones that reach
## the floor against where pips walk.
var stands: Array[Dictionary] = []
## What turns: {"part": its model part, "node": it, "axis": "x" or "z", "rate": turns of the part per turn of the wheel, "rest": its angle
## (radians) while the wheel's is 0, "line": it is on the shaft's line, which the pad's crank turns}.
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
	var feed: Array[Vector3] = []
	for point: Array in data.get("feed", []): feed.append(Vector3(float(point[0]) / 100.0, _base + HI, float(point[1]) / 100.0))
	if feed.size() < 2: return
	var turn: Vector3 = feed.pop_back()
	var into := _axis(feed[-1], turn)
	# The gear turns with the wheel. Its bottom pegs push the pinion the opposite way round, and the whole line turns
	# with that: both uprights `rate` about up, the lip's shaft the way its cog meshes with the first upright's.
	_part("drive_gear", hub, _about(_yaw(-out)), "z", out.z, false)
	var rate := -RATIO * out.z
	# A peg cog's body turned to run down from its apex: its own axis (z) points up.
	var down := Basis(Vector3.RIGHT, -PI / 2.0)
	var pinion := hub + out * UPRIGHT_OUT + Vector3.DOWN * GEAR_R
	_part("drive_pinion", pinion, down, "z", rate)
	_upright(pinion + Vector3.DOWN * PINION_REACH, rate, out)
	# The bend: two cogs at a right angle off the floor's lip, one turning the line down, a post before them.
	_part("drive_cog", turn, _about(_yaw(-into)), "z", -rate)
	_part("drive_cog", turn, down, "z", rate, true, HALF_TOOTH)
	_upright(turn + Vector3.DOWN * CORNER_REACH, rate, _axis_across(into, pad - turn))
	_post(turn - into * CORNER_POST, into)
	# The runs along the lip, each between two supports; the posts under them.
	var supports: Array[Vector3] = feed.duplicate()
	supports.append(turn - into * CORNER_REACH)
	for index: int in range(supports.size() - 1):
		_run(supports[index], supports[index + 1], -rate)
		_post(supports[index], into)
	_run(supports[0] - into * TAIL, supports[0], -rate)
	_pad_link(_pad_run(data, pad, ctx.pad_half))
	reach = Vector2(hub.x, hub.z).distance_to(Vector2(pad.x, pad.z))
	if data.has("pulley"): _rope(data.pulley, hub, out)

## An upright shaft from `top` down through the floor's lip, turning `rate` about up, in its collar; `inland` is the
## level way from it to the floor.
func _upright(top: Vector3, rate: float, inland: Vector3) -> void:
	_run(top, Vector3(top.x, _base - FOOT_UNDER, top.z), -rate, "drive_upright")
	var collar := Models.still(MODEL, "drive_collar", _colors, root, false)
	collar.transform = Transform3D(_flat(inland), Vector3(top.x, _base, top.z))
	_note("drive_collar", collar)

## Where the pad's link runs: {"edge": the frame's edge point level with the crank (kept off the board's corners), "out":
## the way from it to the shaft, "dir": the way the shaft runs on, "axis": the crank's place on the shaft, "gap": from the
## edge to under the shaft (m)}.
static func _pad_run(data: Dictionary, pad: Vector3, half: float) -> Dictionary:
	var first := Vector3(float(data.feed[0][0]) / 100.0, pad.y, float(data.feed[0][1]) / 100.0)
	var dir := _axis(first, Vector3(float(data.feed[1][0]) / 100.0, pad.y, float(data.feed[1][1]) / 100.0))
	var out := -_axis_across(dir, pad - first)
	var slide := clampf((first - dir * (TAIL - CRANK_AT) - pad).dot(dir), -(half - 0.06), half - 0.06)
	var edge := pad + dir * slide + out * half
	var gap := (first - edge).dot(out)
	return {"edge": edge, "out": out, "dir": dir, "axis": edge + out * gap + Vector3.UP * HI, "gap": gap}

## The strip of floor (cm rect) the pad's channel lies in, out over the lip: the floor lays no seam or trim across it
## (kit/surfaces.gd "slots").
static func floor_slot(data: Dictionary, pad: Vector3, half: float) -> Array:
	var run := _pad_run(data, pad, half)
	var far: Vector3 = run.edge + run.out * run.gap
	var box := Rect2(run.edge.x, run.edge.z, 0, 0).expand(Vector2(far.x, far.z)).grow_individual(absf(run.dir.x) * SLOT_HALF, absf(run.dir.z) * SLOT_HALF, absf(run.dir.x) * SLOT_HALF, absf(run.dir.z) * SLOT_HALF)
	return [box.position.x * 100.0, box.position.y * 100.0, box.end.x * 100.0, box.end.y * 100.0]

## The flush channel's trough from `from` along `out` for `length` metres, laid as stretched one-metre tiles.
func _channel(from: Vector3, out: Vector3, length: float) -> void:
	if length <= 0.3: return
	var count := ceili(length)
	var stretch := length / float(count)
	for index: int in range(count):
		var tile := Models.still(MODEL, "drive_channel", _colors, root, false)
		tile.transform = Transform3D(_flat(out) * Basis.from_scale(Vector3(stretch, 1.0, 1.0)), from + out * (float(index) + 0.5) * stretch)
		_note("drive_channel", tile)

## The pad's link to the line, along `run` (_pad_run): its own lever on the board's frame edge, whose tab goes into a hood
## at the frame's edge; a rod slides out of the hood along a shallow channel flush in the floor (nothing stands on the
## floor) to the lip, where a crank hangs from the shaft's tail and takes the rod's eye on its pin, off the shaft's axis, so
## the pull can turn it. Press the pad and the lever dips, the rod slides in and the crank and the shaft turn (set_press).
func _pad_link(run: Dictionary) -> void:
	var edge: Vector3 = run.edge
	var out: Vector3 = run.out
	var dir: Vector3 = run.dir
	var yaw := _flat(out)
	for part: String in ["drive_hood", "drive_pad_hinge"]:
		var still := Models.still(MODEL, part, _colors, root, false)
		still.transform = Transform3D(yaw, edge)
		_note(part, still)
	# The channel, from the hood to the lip.
	_channel(edge + out * HOOD_LEN, out, float(run.gap) - LIP_GAP - HOOD_LEN)
	# The lever, turning about its pin on the hinge (lever_in).
	_lever = _mover("drive_pad_lever", Transform3D(yaw, edge - out * LEVER_IN + Vector3(0, LEVER_UP, 0)))
	_note("drive_pad_lever", _lever.get_parent())
	# The rod, its pad-end eye in the hood and its crank-end eye on the crank's pin.
	_rod_len = float(run.gap) - LEAN - ROD_START
	_rod = _mover("drive_rod", Transform3D(yaw, edge + out * ROD_START + Vector3(0, ROD_Y, 0)))
	# The crank, hung on the shaft's tail: x along the shaft, y up, z away from the pad.
	var along := dir if out.cross(dir).y > 0.0 else -dir
	_crank = _mover("drive_crank", Transform3D(Basis(along, out.cross(along), out), run.axis))
	set_press(0.0, true)
	_note("drive_rod", _rod.get_parent())
	_note("drive_crank", _crank.get_parent())

## The crank's lean (radians) from straight down with the pad pressed `share` of the way.
static func crank_lean(share: float) -> float:
	return asin((LEAN + SLIDE * share) / ARM)

## A model part that moves on its own (the lever, the rod, the crank): its inner node placed at `at`, kept whole by the fold.
func _mover(part: String, at: Transform3D) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = part
	pivot.transform = at
	root.add_child(pivot)
	var node := Models.moving(MODEL, part, _colors, pivot, false)
	_movers.append(node)
	return node

## The pad is pressed `share` (0 up, 1 down) of the way: the lever dips, the rod slides in to the pad, its far eye on the
## crank's pin, and the crank turns, taking the shaft's line with it.
func set_press(share: float, force: bool = false) -> void:
	share = clampf(share, 0.0, 1.0)
	if is_equal_approx(share, _pressed) and not force: return
	_pressed = share
	if _lever == null: return
	_lever.rotation = Vector3(0, 0, LEVER_TILT * share)
	var pin_up := HI - ARM * cos(crank_lean(share)) - ROD_Y
	_rod.transform = Transform3D(Basis(Vector3(_rod_len, pin_up, 0), Vector3.UP, Vector3.BACK), Vector3(-SLIDE * share, 0, 0))
	_crank.rotation = Vector3(crank_lean(share), 0, 0)
	_turn_parts()

## The hoist rope: from the top of its winding round the gear straight to its own sheave on the hoist post, over it and down
## to a toggle. The bracket stands on the post's side that faces the wheel.
func _rope(pulley: Array, hub: Vector3, out: Vector3) -> void:
	var post := Vector3(float(pulley[0]) / 100.0, _base + float(pulley[2]), float(pulley[1]) / 100.0)
	var toward := Vector3(hub.x - post.x, 0.0, hub.z - post.z).normalized()
	var yaw := atan2(-toward.z, toward.x)
	var bracket := Models.still(MODEL, "drive_bracket", _colors, root, false)
	bracket.transform = Transform3D(Basis(Vector3.UP, yaw), post)
	_note("drive_bracket", bracket)
	var pin := post + toward * BRACKET_ARM
	_part("drive_sheave", pin, _about(yaw), "z", COIL_R / SHEAVE_R, false)
	var from_p := hub + out * COIL_OUT + Vector3(0, COIL_R, 0)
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
	_spin.append({"part": part, "node": node, "axis": "x", "rate": rate, "rest": 0.0, "line": true})

## A turning model part (a gear, a cog, a sheave) at `at`, its pivot turned by `basis`; `line` and `rest` as in _spin.
func _part(part: String, at: Vector3, basis: Basis, axis: String, rate: float, line: bool = true, rest: float = 0.0) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = part
	pivot.transform = Transform3D(basis, at)
	root.add_child(pivot)
	var node := Models.moving(MODEL, part, _colors, pivot, false)
	_spin.append({"part": part, "node": node, "axis": axis, "rate": rate, "rest": rest, "line": line})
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
	if is_equal_approx(turn, _turn): return
	_turn = turn
	_turn_parts()

## Every turning part at the wheel's turn, the line's own on by what the pad's crank has turned it.
func _turn_parts() -> void:
	if is_nan(_turn): return
	var pulled := crank_lean(_pressed) - crank_lean(0.0)
	for spin: Dictionary in _spin:
		var angle: float = float(spin.rest) + _turn * float(spin.rate) + (pulled * signf(spin.rate) if spin.line else 0.0)
		spin.node.rotation = Vector3(angle, 0, 0) if spin.axis == "x" else Vector3(0, 0, angle)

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
