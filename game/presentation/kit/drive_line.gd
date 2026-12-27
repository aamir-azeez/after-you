extends RefCounted
## World kit: a drive line, the long link for a control that turns a wheel far off (the dressing's
## "drives", read by kit/new_pieces.gd). An old mill's line shaft in timber, joined up in the open from end to end: a
## wooden shaft laid in one straight run along a floor's lip, on bearing posts, from the control's pad to a bend of two
## peg cogs. There an upright takes it up to an overhead shaft, over the pips' heads and across to the wheel, where a
## second upright comes down to a pinion on the big peg gear on the wheel's hub. The pad does not turn the line: the
## running wheel does, and the pad lets it. A toothed collar on the shaft's tail is held by a pawl; the pad's lever pulls
## a rod that runs under the floor to the lip and draws the pawl out of the teeth. Where the rod goes through the floor
## stands an iron edged plate (drive_collar), and one flush cover joins the two, for pips to walk over: nothing of the line
## stands where a pip can walk. The wheel lifts a hoist's load too, through that hoist's own windlass (a crank board's,
## its "winder"): a pair of cogs on the overhead shaft turns a branch that runs straight to the wheel on the windlass's
## mast, the one the hoist's rope goes over. A disc on the branch's end slides up against the disc on that wheel while
## the pad is held, and the rope runs to the load; the water wheel turns on past its ride's end till it lands
## (kit/pieces/lift.gd turn_on). Let go, the disc stands clear, so the windlass winds by its own board with the water
## wheel standing still. All of it is Blender parts (assets/models/drive_line.glb) in the colours of the wheel's timber
## and iron (the "link" look's "drive" palette, kit/control_links.gd LOOKS), so another level picks another look by
## picking another "link" look; only the legs that carry the bearings are sized by the level.
##
## One drive in the dressing:
##   {"from": pad id, "axle": the wheel ride's platform id,
##    "feed": waypoints from the pad's end to the bend, "over": the overhead shaft's height over the pad's floor (cm),
##    level with the mast's wheel of its winder, "winder": the crank board whose windlass it turns too,
##    "long": why a reach over REACH_MAX is allowed (the guard lists it)}
## A feed waypoint is [x_cm, z_cm]: the line's start at the pad's end, the posts on the way, and last the bend
## (which has its own post). Every post is an edge stanchion (SADDLE_OUT), so the data lays the shaft
## out past a floor's drawn edge, clear of the head of a pip standing at it (the test guards it).
## The kit lays the posts, runs and cogs, and nothing here moves a pip or feeds the simulation.
##
## The shafts, cogs and gears turn with the wheel's own shown turn (set_turn: the line runs RATIO times
## as fast as the wheel, the pinion's pegs against the gear's), so the line turns exactly while the wheel does, in play, in the memory and in a
## replay. The pawl shows the pad (set_press): held, it stands clear; let go, its tooth rides over the
## collar's teeth as the wheel runs back and catches against them the other way. Meshing gears turn
## opposite ways, and an upright turns with the cog on its top. A run is one mesh
## (its tiles baked end to end) that turns about its own length; the still parts fold into the scenery.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")

const MODEL := "res://assets/models/drive_line.glb"
## The shaft's height over the floor (the axle's own height there), a pip's head under it.
const HI := 0.8
## The wheel's gear against an upright's pinion (model drive_line.py): the pegs' distance from the axle, how far the
## upright's axis stands out from the wheel's middle, the pinion's reach up from its pegs, and the turns the line
## makes per turn of the wheel.
const GEAR_R := 0.46
const UPRIGHT_OUT := 0.33
const PINION_REACH := 0.10
const RATIO := 6.0
## A rod ends this far (m) under the floor, in the box under its plate.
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
## The pad's lever pivots this far out from its frame's edge and up (the model's hinge), its short arm in under the
## board's rim, which presses it down; its tail's eye is LEVER_TAIL out from the pivot, over the plate its rod goes down through; a held pad tilts it by LEVER_TILT (radians).
const LEVER_OUT := 0.045
const LEVER_UP := 0.045
const LEVER_TAIL := 0.11
const LEVER_TILT := 0.35
## No plate stands higher over the floor than this (m): they are flush, pips walk over them.
const FLUSH := 0.03
## A plate runs on this far (m) past its rod's hole; the cover between two plates laps under each end by COVER_LAP.
const PLATE_REACH := 0.3
const COVER_LAP := 0.02
const COVER_WIDE := 0.16
const COVER_EDGE := 0.02
const COVER_HIGH := 0.02
## A post's saddle stands this far (m) out of its leg, toward the side its model faces (model drive_line.py).
const SADDLE_OUT := 0.14
## One shaft tile laid per this many metres (the model is one metre, stretched to fit).
const TILE := 1.0
## The farthest (m) from the control's post to the axle gear a drive reaches without saying why ("long").
const REACH_MAX := 6.0
## The longest bare run (m) between supports.
const SPAN_MAX := 3.4
## The branch's disc (model drive_disc, on the mast's wheel too) is DISC_THICK thick and hangs DISC_CLEAR off the wheel's
## when the pad is up; the branch's last bearing stands BRANCH_END short of the wheel, under an arm ARM_OVER over it.
const DISC_R := 0.11
const DISC_THICK := 0.04
const DISC_CLEAR := 0.045
const BRANCH_END := 0.24
const ARM_OVER := 0.24
## A bearing's block ends this far (m) from the shaft (model drive_head), and a leg of the overhead line is LEG across; the
## step the wheel's upright turns on is STEP thick. A
## leg stands LEG_ASIDE from the upright it holds and LEG_OUT from the shaft away from the floor, on the lip's last edge.
const HEAD_REACH := 0.14
const UPRIGHT_SHARE := 0.79
const LEG := 0.07
const LEG_ASIDE := 0.40
const STEP := 0.05
const LEG_OUT := 0.05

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
## The branch's disc (none without a winder), which way along the branch it slides, and its place clear of the wheel.
var _disc: Node3D
var _disc_way := Vector3.ZERO
var _disc_at := Vector3.ZERO
## The overhead shaft: its corner over the wheel, the way it runs from there, and the way in to the wheel's floor side.
var _over := Vector3.ZERO
var _over_way := Vector3.ZERO
var _out := Vector3.ZERO
var _line_rate := 0.0
## The longest reach this drive has (m), the pad to the gear.
var reach := 0.0
## The longest bare run of shaft (m) between two supports.
var longest_run := 0.0
## Where each part stands, in the drive's own space: {"name", "rect" (its footprint, Rect2 over x and z,
## m), "low" and "high" (the part's lowest and highest point, m)}. The test checks the ones that reach
## the floor against where pips walk.
var stands: Array[Dictionary] = []
## What turns: {"part": its model part, "node": it, "axis": "x", "y" or "z", "rate": turns of the part per turn of the wheel, "rest": its angle
## (radians) while the wheel's is 0}.
var _spin: Array[Dictionary] = []
var _turn := NAN
var _colors: Dictionary = {}
var _base := 0.0

## The colours of the model's slots from a "link" look (kit/control_links.gd LOOKS): its "drive" palette
## (the wheel's timber and iron).
static func colors_of(look: Dictionary) -> Dictionary:
	return look.drive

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
	_home = ctx.mount.rest
	var feed: Array[Vector3] = []
	for point: Array in data.get("feed", []): feed.append(Vector3(float(point[0]) / 100.0, _base + HI, float(point[1]) / 100.0))
	if feed.size() < 2: return
	var turn: Vector3 = feed.pop_back()
	# The bend stands level with the wheel's upright, so the overhead run between them is one straight shaft.
	turn += out * (hub + out * UPRIGHT_OUT - turn).dot(out)
	var into := _axis(feed[-1], turn)
	# The gear turns with the wheel; its top pegs push the pinion round. Two cogs at a bend turn opposite ways, each seen
	# along its own body, so `rate` (about up) runs on: up the wheel's upright, across, down the other, back along the lip.
	_part("drive_gear", hub, _facing(-out), "z", out.z)
	var rate := RATIO * out.z
	var pinion := hub + out * UPRIGHT_OUT + Vector3.UP * GEAR_R
	_part("drive_pinion", pinion, _facing(Vector3.UP), "z", -rate)
	_over = Vector3(pinion.x, _base + float(data.over) / 100.0, pinion.z)
	var corner := Vector3(turn.x, _over.y, turn.z)
	_over_way = _axis(_over, corner)
	_out = out
	_line_rate = rate
	_run(pinion + Vector3.UP * PINION_REACH, _over + Vector3.DOWN * CORNER_REACH, rate, "drive_upright")
	_bend(_over, Vector3.DOWN, _over_way, -rate)
	_run(_over + _over_way * CORNER_REACH, corner - _over_way * CORNER_REACH, rate)
	_bend(corner, -_over_way, Vector3.DOWN, -rate)
	_run(turn + Vector3.UP * CORNER_REACH, corner + Vector3.DOWN * CORNER_REACH, -rate, "drive_upright")
	_bend(turn, Vector3.UP, -into, -rate)
	_post(turn - into * CORNER_POST, into, pad)
	# The wheel's upright turns on an arm on top of the wheel's own axle post; the other has a leg by it on the floor's lip,
	# with a bearing round the upright and one under the overhead shaft.
	var post: Vector3 = ctx.mount.post
	var under := pinion.y - PINION_REACH / 2.0
	_note("drive_step", Parts.box(Vector3(LEG, under - post.y, STEP), _colors.wood_dark, Vector3(post.x, (under + post.y) / 2.0, post.z), root))
	_note("drive_step", Parts.box(Vector3(absf(pinion.x - post.x) + LEG * 2.0, STEP, STEP), _colors.wood_dark, Vector3((pinion.x + post.x) / 2.0, under - STEP / 2.0, post.z), root))
	var side := _axis_across(into, pad - turn)
	_leg(corner + side * LEG_ASIDE, lerpf(turn.y, corner.y, 0.5), side)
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

## Two peg cogs meeting at `at`: one on a shaft lying `a` of it, turning `rate` about that way, and one on a shaft lying
## `b` of it, turned by it the other way about its own.
func _bend(at: Vector3, a: Vector3, b: Vector3, rate: float) -> void:
	_part("drive_cog", at, _facing(a), "z", -rate)
	_part("drive_cog", at, _facing(b), "z", rate, HALF_TOOTH)

## The basis of a part whose body runs back along its -z, turned so that lies along `way`.
func _facing(way: Vector3) -> Basis:
	if absf(way.y) > 0.5: return Basis(Vector3.RIGHT, PI / 2.0 * signf(way.y))
	return _about(_yaw(way))

## A leg from the floor's lip up to the overhead shaft at `under`, a bearing under that and one at height `at` round the
## upright that stands LEG_ASIDE against `side` of it, on an arm.
func _leg(under: Vector3, at: float, side: Vector3) -> void:
	var foot := Vector3(under.x, _base, under.z) - _out * LEG_OUT
	var tall := under.y - HEAD_REACH - _base
	_note("drive_leg", Parts.box(Vector3(LEG, tall, LEG), _colors.wood_dark, foot + Vector3.UP * tall / 2.0, root))
	_note("drive_leg", Parts.box(Vector3(LEG * 2.2, 0.04, LEG * 1.3), _colors.wood_dark, foot + Vector3.UP * 0.02, root))
	_head(under, _over_way, Vector3.UP)
	var held := Vector3(under.x, at, under.z) - side * LEG_ASIDE
	var arm := LEG_ASIDE - HEAD_REACH * UPRIGHT_SHARE
	_note("drive_arm", Parts.box(Vector3(LEG, LEG, LEG) + side.abs() * (arm - LEG), _colors.wood_dark, held + side * (LEG_ASIDE - arm / 2.0), root))
	_head(held, Vector3.UP, -side)

## A bearing round a run along `along` at `at`, its block on the side it is held from (against `toward`).
func _head(at: Vector3, along: Vector3, toward: Vector3) -> void:
	var head := Models.still(MODEL, "drive_head", _colors, root, false)
	head.transform = Transform3D(Basis(along, toward, along.cross(toward)), at)
	# Snugger round an upright's slimmer shaft.
	if absf(along.y) > 0.5: head.scale = Vector3.ONE * UPRIGHT_SHARE
	_note("drive_head", head)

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
	_lever = _mover("drive_pad_lever", Transform3D(yaw, edge + out * LEVER_OUT + Vector3(0, LEVER_UP, 0)))
	_note("drive_pad_lever", _lever.get_parent())
	# The two plates the rod goes through, each running on from its hole: away from the board, and in to the lip.
	var at_pad := edge + out * (LEVER_TAIL + LEVER_OUT)
	var at_lip := Vector3(axis.x, _base, axis.z) - out * (PAWL_IN - PAWL_ROD)
	_plate(at_pad, out)
	_plate(at_lip, -out)
	_cover(at_pad, at_lip)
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

## The cover over the rod's slot between the two plates: a board between two iron strips, flush in the floor as they are,
## so the pad and the shaft are seen to be joined.
func _cover(at_pad: Vector3, at_lip: Vector3) -> void:
	var way := at_lip - at_pad
	var bare := way.length() - (PLATE_REACH - COVER_LAP) * 2.0
	if bare <= COVER_LAP * 2.0: return
	var cover := Node3D.new()
	cover.name = "drive_cover"
	cover.transform = Transform3D(_flat(way.normalized()), (at_pad + at_lip) * 0.5)
	root.add_child(cover)
	Parts.box(Vector3(bare, COVER_HIGH, COVER_WIDE), _colors.wood, Vector3(0, COVER_HIGH * 0.5, 0), cover)
	for side: float in [-0.5, 0.5]: Parts.box(Vector3(bare, COVER_HIGH + 0.003, COVER_EDGE), _colors.metal, Vector3(0, (COVER_HIGH + 0.003) * 0.5, side * COVER_WIDE), cover)
	_note("drive_cover", cover)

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
	_pose_disc()
	if _lever == null: return
	_lever.rotation = Vector3(0, 0, LEVER_TILT * share)
	_lever_rod.scale = Vector3(1, FOOT_UNDER + LEVER_UP + LEVER_TAIL * sin(LEVER_TILT * share), 1)
	# Its top stays in the eye as that swings in a little.
	_lever_rod.position.x = LEVER_TAIL * (cos(LEVER_TILT * share) - 1.0)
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

## The branch to the windlass of `winder` (kit/pieces/pad.gd, a crank board) of the hoist `hoist` (kit/pieces/current.gd
## join): from a pair of cogs on the overhead shaft straight to the wheel on the windlass's mast, held near it by an arm
## off the mast. Returns whether there is a wheel for it to turn.
func tie_windlass(winder: RefCounted, hoist: Dictionary) -> bool:
	if hoist.mast == null: return false
	var wheel: Vector3 = hoist.mast.position
	var from := _over + _over_way * (wheel - _over).dot(_over_way)
	var way := _axis(from, wheel)
	# The wheel's top runs away from the load, and so the branch turns about its own way.
	var turn := signf(way.cross(Vector3.UP).dot(Vector3(-float(hoist.way), 0, 0)))
	var body := _over_way * -turn * signf(_line_rate)
	_bend(from, body, way, -turn * absf(_line_rate))
	var bearing := wheel - way * BRANCH_END
	_run(from + way * CORNER_REACH, wheel - way * (DISC_THICK * 1.5 + DISC_CLEAR), turn * absf(_line_rate))
	# The arm from the mast, out over its wheel to the branch's last bearing.
	var mast: Vector3 = Vector3(wheel.x, 0, winder.windlass().z)
	var arm := bearing.y + ARM_OVER
	var length := absf((bearing - mast).dot(way)) + LEG
	_note("drive_arm", Parts.box(Vector3(LEG, LEG, length) if absf(way.z) > 0.5 else Vector3(length, LEG, LEG), _colors.wood_dark, Vector3((mast.x + bearing.x) / 2.0, arm, (mast.z + bearing.z) / 2.0), root))
	_note("drive_arm", Parts.box(Vector3(LEG, ARM_OVER - HEAD_REACH, LEG), _colors.wood_dark, Vector3(bearing.x, arm - (ARM_OVER - HEAD_REACH) / 2.0, bearing.z), root))
	_head(bearing, way, Vector3.DOWN)
	# The two discs, face to face.
	Models.moving(MODEL, "drive_disc", _colors, hoist.mast, false).rotation.y = PI / 2.0
	ContactShadows.raised(hoist.mast, true)
	_disc_way = way
	_disc_at = wheel - way * (DISC_THICK + DISC_CLEAR)
	_disc = _part("drive_disc", _disc_at, _along(way), "x", turn * absf(_line_rate))
	_movers.append(_disc.get_parent())
	ContactShadows.raised(root)
	_pose_disc()
	return true

## The branch's disc up against the mast wheel's while the pad is held, else standing clear.
func _pose_disc() -> void:
	if _disc != null: (_disc.get_parent() as Node3D).position = _disc_at + _disc_way * DISC_CLEAR * _pressed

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

## A turning model part (a gear, a cog) at `at`, its pivot turned by `basis`; `rest` as in _spin.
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
		spin.node.rotation = {"x": Vector3(angle, 0, 0), "y": Vector3(0, angle, 0), "z": Vector3(0, 0, angle)}[spin.axis]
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
