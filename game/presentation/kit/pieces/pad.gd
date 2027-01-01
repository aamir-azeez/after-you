extends "res://presentation/kit/pieces/piece.gd"
## World kit: a pressure pad, in one of its styles (content/dressing/
## prop_styles.gd "pad"; content/dressing/piece_styles.gd picks which).
##
##   "board": the one pad look (every level and version): a flat timber
##       board of four planks, square or (options "size") any rectangle, its
##       rim a square-cornered frame just inside its edge that the world
##       lights, in the owner's colour. Held, it sinks a little into the floor.
##   "crank_board": the board with a windlass beside it (a crank board that
##       keeps a rope bridge tight): its drum turns over while held, or, with
##       the option "driven" or once a hoist takes it (drive()), as far as its
##       owner winds it (wind(), Home's cranks turn with the bridge they pull,
##       a hoist's with its sack).
##   "crank": the board with a hand winch standing beside it (the lift's own,
##       Parts.hand_winch): the rope up to what it pulls is a real one, drawn
##       by that piece (the lift, kit/pieces/lift.gd, turns the stand to face
##       its tower, runs the rope from rope_point() and spins the drum with the
##       ride), so no pipe link is needed. Held, the pad dips like a board's and
##       a drum no lift drives (drive()) turns a quarter.
##   "plate_crank": the "crank" pad's winch alone, off the edge of the goal plate that
##       winds it (the plate is the board).
##   "bellows": the Lighthouse's lamp feeder (assets/models/lamp_feeder.glb): a
##       low treadle board a pip stands on, a push bar along the floor to a leather
##       bellows standing west of the pad (clear of its radius) and a nozzle collar
##       the lamp's link plugs into. Held, the treadle sinks, the bar tilts and the
##       bellows squash. The pad draws only its small lit rim (BELLOWS_RIM of its radius).
##   "pan": a weight lift's pan (rules 20's weight_lift block): a wide brass
##       dish on a timber cradle, nothing over it (a pip stands in it). Held
##       (something heavy in it), it sinks down its cradle.
##
##   a space set's kind (content/space/sets.gd "pad"): the board with that model beside it, which works while it is held.
##
## Pressed, the part that sinks (a board or a dish) dips DIP further and
## springs back to its held place (Motion.arrival), unless the call was
## immediate (a seek, a retry, reduced motion). A board's top stays above the
## floor at the bottom of its dip, so a pad never vanishes under a pip.
##
## A ball pad (heavy) is a low floor-level model from assets/models/ball_pads.glb,
## in the style the "ball_pad" slot picks (content/dressing/prop_styles.gd): a
## "stone_ring", a "woven_mat" (the fallback) or a "tile_dish". Its lip stays under
## BALL_LIP, so the push-ball can still be pushed up and off, and it never sinks.
## No spirit stands on it. The world lights the pad's `rim`, a thin ring on the
## lip, while it is held (the snapshot's hold_pads, the simulation's own rule).
##
## Cost: the board's planks fold into one batch under the part that sinks
## (kit/static_batch.gd), so a board draws its planks and its rim.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const StaticBatch = preload("res://presentation/kit/static_batch.gd")
const Squircle = preload("res://presentation/kit/squircle.gd")
const Models = preload("res://presentation/kit/models.gd")
const Way = preload("res://services/ending_way.gd")
const SpaceSet = preload("res://presentation/kit/space_set.gd")
const Sets = preload("res://content/space/sets.gd")
const SetWorks = preload("res://presentation/kit/pieces/set_works.gd")
const STYLES := ["board", "crank_board", "crank", "plate_crank", "pan", "bellows"]
## How far off its plate's edge a "plate_crank" stands (m).
const PLATE_CRANK_GAP := 0.36
## The bellows' model, its slot colours, how far it squashes and how far its rod tilts while held.
const BELLOWS_MODEL := "res://assets/models/lamp_feeder.glb"
const BELLOWS_COLORS := {"wood": Parts.TIMBER, "leather": Color("8c6a4a"), "iron": Parts.IRON, "brass": Color("b8914f")}
## The lit rim is a small frame round the treadle: the pad draws about half of its radius, so a goal plate can lie close.
const BELLOWS_RIM_SCALE := 0.5
const BELLOWS_RIM := 0.57
## The lit rim sits low enough to be stepped over (under STEP_ON).
const BELLOWS_RIM_Y := 0.12
const BELLOWS_SQUASH := 0.7
const BELLOWS_ROD_TILT := -0.09
## The bellows' treadle top over its floor and the bellows' reach north of the pad's centre (m).
const BELLOWS_TOP := 0.133
const DEFAULT_STYLE := "board"
## A ball pad's styles (the "ball_pad" slot), its model and slot colours, and the lit ring
## each lays on its lip: {radius, height of its middle, tube} (m).
const BALL_STYLES := ["woven_mat", "stone_ring", "tile_dish"]
const BALL_MODEL := "res://assets/models/ball_pads.glb"
const BALL_COLORS := {"stone": Color("a8a79b"), "brass": Color("d5b876"), "wood": Color("8a6a4a"), "rope": Parts.ROPE_PALE, "bowl": Color("c9a76f"), "moss": Color("7fa878")}
const BALL_RIMS := {"stone_ring": [0.28, 0.04, 0.01], "woven_mat": [0.245, 0.034, 0.01], "tile_dish": [0.245, 0.032, 0.01]}
## A "crank" pad's stand: how far from the pad's centre it stands (m), just
## off the board's edge.
const CRANK_OFFSET := 0.54
## Board: its planks' top over the floor, and how far it sinks while held.
## Every pad's root a spirit can stand on, with its piece (footing()), and how
## far under a pad's top (m) a spirit's feet may be and still step up onto it
## (a goal's pads stand on its disc).
const FOOTING_GROUP := &"spirit_footing"
const FOOTING_META := &"spirit_footing_piece"
const FOOTING_UNDER := 0.2
## Past a top's edge a spirit still stands on it: a goal's centre lies on the
## seam of its two halves, and neither may round it out.
const FOOTING_SLACK := 0.02
const BOARD_TOP := 0.06
const BOARD_SINK := 0.025
## Board: its rim's middle height on the board, the frame's height, and the
## gap between the frame's outer edge and the board's (m).
const BOARD_RIM := 0.07
const RIM_HEIGHT := 0.05
const RIM_EDGE := 0.005
## A rim's tube: half its width across (m), a pan's ring's; on a small board
## at most this share of the board's shorter half side.
const RIM_TUBE := 0.025
const RIM_TUBE_SHARE := 0.2
## Pan: how far the dish sinks while held (m).
const PAN_SINK := 0.06
const PAN_RIM := 0.1
## How much further a pressed pad dips before it springs back (m).
const DIP := 0.01
## Pan: its dish's middle over the floor and its thickness (m). An item set
## down on a pad rests on its dish or its board's planks (top()).
const DISH_Y := 0.075
const DISH_THICK := 0.035

## The outline the world lights while the pad is held.
var rim: MeshInstance3D
## The pad's floor point (parent space) and radius (m): where it counts a pip.
var at := Vector3.ZERO
var radius := 0.0
## A board's half extents (x, z; m); zero for a pan.
var half_size := Vector2.ZERO
## A squircle half's shape (option "squircle"): {half (the whole squircle's
## half extents), side (-1 west, 1 east), offset (the squircle's centre from
## the pad's, x, z)}; empty for a rectangle. The hit test follows it (covers).
var shape: Dictionary = {}
## A pan's dish or a board's top, which sinks while held; a crank board's drum.
var _dish: Node3D
var _drum: Node3D
## A "crank" pad's winch frame, turned to face what it pulls (face).
var _stand: Node3D
## Whether the winch has been turned to face what it pulls.
var faced := false
## Whether the winch frame stays out of the static fold, so an ending can fly it away with its pad (a winch a level aims itself).
var loose := false
## A bellows pad's squashing bellows and tilting rod.
var _bellows: Node3D
var _rod: Node3D
var _held := false
## Whether a crank board's rope goes up a mast over its windlass before it runs to its hoist (kit/pieces/current.gd).
var masted := false
## A space set's model beside the board (kit/pieces/set_works.gd).
var _works: RefCounted
## Whether the drum follows wind() and not the held pad.
var _driven := false
## How far (radians) an undriven drum is to turn and has: a quarter while the pad is held.
var _drum_to := 0.0
var _drum_at := 0.0
## How many turns a driven crank makes while its bridge pulls taut.
const CRANK_TURNS := 1.5
## An undriven drum's quarter turn while its pad is held, and the seconds it takes.
const QUARTER := PI * 0.5
const QUARTER_SECONDS := 0.3
## A crank board's windlass (m): its drum's middle over the floor and behind the board's edge, the drum's radius,
## how far each of its two posts stands to the side of its middle, and how tall they are. It stands far enough back
## that a pip on the board, turned any way, keeps its head off the rope that rises from the drum's front.
const WINDLASS_UP := 0.36
const WINDLASS_BACK := 0.25
const WINDLASS_DRUM := 0.07
const WINDLASS_POST := 0.165
const WINDLASS_TALL := 0.42
## How far any winch here reaches round its middle (m), for whoever walks by.
const WINCH_REACH := 0.2
## The drum's timber staves, how thick each is (m), and the gap between two.
const STAVES := 8
const STAVE := 0.02
const STAVE_GAP := 0.011
## The turns of rope lying on the drum, how far apart they lie, and the rope's radius (m). They turn with the drum, and
## both ends go down between the staves (COIL_TUCK steps of COIL_STEPS a turn).
const COIL := 5
const COIL_PITCH := 0.026
const COIL_STEPS := 12
const COIL_TUCK := 2
const COIL_ROPE := 0.012
## How far the turns reach along the drum, each way from its middle (m).
const COIL_HALF := COIL * COIL_PITCH / 2.0
## How big a space set's pad is built.
var _set_size := 1.0
## The dipping part's held height, which its dip springs back to.
var _dip_rest := 0.0
## The rim's height over the floor while the pad is free.
var _rim_rest := 0.0

## How far from its centre a pad in `pad_style`, `radius_m` across, is drawn
## on its floor (metres): a board's corners, a crank board's windlass frame.
static func drawn_radius(pad_style: String, radius_m: float) -> float:
	var half := board_half(radius_m)
	match pad_style:
		"board": return half * sqrt(2.0)
		"crank_board": return maxf(half * sqrt(2.0), Vector2(0.205, half + WINDLASS_BACK + 0.025).length())
		"crank": return maxf(half * sqrt(2.0), CRANK_OFFSET + 0.25)
		"bellows": return radius_m * BELLOWS_RIM
	return radius_m

## Half the side of a board `radius_m` across (m).
static func board_half(radius_m: float) -> float:
	return radius_m * 0.8

## Half the width of the frame round a board of half extents `half` (m).
static func rim_tube(half: Vector2) -> float:
	return minf(RIM_TUBE, minf(half.x, half.y) * RIM_TUBE_SHARE)

## The half extents of the clear room inside the frame round a board of half
## extents `half` (m): the frame runs RIM_EDGE inside the board's edge.
static func frame_inside(half: Vector2) -> Vector2:
	return half - Vector2.ONE * (RIM_EDGE + rim_tube(half) * 2.0)

## The clear room inside a pad's outline (m): from its centre to the outline's
## inner edge, on a square board the middle of the frame's side, on a pan its
## ring's. The goal beacon's ring breathes inside it (kit/goal_beacon.gd).
static func rim_inside(pad_style: String, radius_m: float) -> float:
	if pad_style == "pan": return radius_m - RIM_TUBE
	return frame_inside(Vector2.ONE * board_half(radius_m)).x

## Whether `point` (parent space, m) stands over a pad at `spot`: within
## `slack` of a board's rectangle (half extents `half`), of a squircle half's
## `shape` (a pad's shape) when it has one, or of a pan's `radius_m` when
## `half` is zero, and within `height` above or below it.
static func covers(spot: Vector3, radius_m: float, half: Vector2, point: Vector3, slack: float, height: float, shape: Dictionary = {}) -> bool:
	if absf(point.y - spot.y) > height: return false
	var offset := Vector2(point.x - spot.x, point.z - spot.z)
	if not shape.is_empty(): return Squircle.inside_half(offset + shape.offset, shape.half, int(shape.side), slack)
	if half == Vector2.ZERO: return offset.length() <= radius_m + slack
	return absf(offset.x) <= half.x + slack and absf(offset.y) <= half.y + slack

## A pad in `style` on the spot `at` (parent space) under `parent`, `radius_m`
## across. `options`: "owner" ("p0"/"p1"), "heavy" (a ball pad), "id",
## "size": a board's size (Vector2, x and z; square, 2 board_half across, by
## default),
## "squircle": {"half": the whole squircle's half extents, "side": -1 or 1, "color": its board's}
## makes the board that half of a squircle (kit/squircle.gd), its straight edge
## on the pad's own side of the squircle's centre line; its size is then ignored,
## "driven": true for a crank board whose drum follows wind(), not the held pad,
## "shadow": false for no contact shadow (a pad on a goal's disc); a board
## never casts one.
static func build(pad_style: String, at: Vector3, radius_m: float, parent: Node3D, options: Dictionary = {}) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/pad.gd").new()
	var heavy := bool(options.get("heavy", false))
	var made := pad_style if pad_style in BALL_STYLES else "woven_mat"
	piece._make(made if heavy else (pad_style if pad_style in STYLES or Sets.fits("pad", pad_style) else DEFAULT_STYLE), at, radius_m, parent, options, heavy)
	return piece

## A space set's "pad" row for `pad_style` (content/space/sets.gd), {} for every other style.
static func _set_row(pad_style: String) -> Dictionary:
	return Sets.row(pad_style).get("pad", {})

func set_held(on: bool, immediate: bool = false) -> void:
	if on == _held and not immediate: return
	var pressed := on and not _held
	_held = on
	if _arriving(): _dip(0.0)
	_stop_arrival()
	_dish.position.y = -(PAN_SINK if style == "pan" else BOARD_SINK) if on and style not in BALL_STYLES else 0.0
	if _drum != null and not _driven:
		_drum_to = QUARTER if on else 0.0
		if immediate: _turn_drum(_drum_to)
	if _works != null: _works.set_on(on, immediate)
	if _bellows != null:
		_bellows.scale.y = BELLOWS_SQUASH if on else 1.0
		_rod.rotation.x = BELLOWS_ROD_TILT if on else 0.0
	_dip_rest = _dish.position.y
	if pressed and not immediate and style not in BALL_STYLES: _arrive(-DIP)

## What this crank winds turns its drum from then on (a lift by spin(), a hoist by
## wind(), its rope wound in as the hoist goes); any other crank turns a quarter while it is held.
func drive() -> void:
	_driven = true

## Turns a driven crank board's drum to `share` (0 to 1) of its way round.
func wind(share: float) -> void:
	if _drum != null and _driven: _drum.rotation.x = wound(share)

## A driven drum's turn (radians) at `share` of its way.
static func wound(share: float) -> float:
	return clampf(share, 0.0, 1.0) * CRANK_TURNS * TAU

## Whether the pad shows held.
func held() -> bool:
	return _held

## The rim's centre while the pad is free, in global space: what lays out
## around the pad holds still while a pip steps on and off.
func rest_rim() -> Vector3:
	return root.to_global(Vector3(0, _rim_rest, 0))

## How high over its floor an item set down on the pad rests now (m): on top
## of its board or dish, sunk with it while held, so it never sinks into the
## pad.
func top() -> float:
	return _dish.position.y + (DISH_Y + DISH_THICK / 2.0 if style == "pan" else BELLOWS_TOP if style == "bellows" else 0.0 if style in BALL_STYLES else float(_set_row(style).top) * _set_size if _set_row(style).has("top") else BOARD_TOP)

## How far a spirit whose feet are at `point` (global) is lifted to stand on
## this pad's top as it is now (sunk while held): 0 off the pad, under its
## floor or on a deck over it (FOOTING_UNDER).
func footing(point: Vector3) -> float:
	if not root.is_visible_in_tree(): return 0.0
	var local := root.global_transform.affine_inverse() * point
	var height := top()
	if local.y < height - FOOTING_UNDER or local.y >= height: return 0.0
	if not covers(Vector3.ZERO, radius, half_size, Vector3(local.x, 0, local.z), FOOTING_SLACK, 1.0, shape): return 0.0
	return maxf((root.global_transform * Vector3(local.x, height, local.z)).y - point.y, 0.0)

## A "crank" pad's stand turns to face `to` (parent space): its rope leaves
## the drum towards it.
func face(to: Vector3) -> void:
	if _stand == null: return
	faced = true
	var toward := Vector3(to.x - at.x, 0, to.z - at.z).normalized()
	_stand.position = toward * (CRANK_OFFSET if style == "crank" else radius + PLATE_CRANK_GAP)
	_stand.rotation.y = atan2(toward.x, toward.z)

## Where a crank pad's rope leaves its drum (parent space); a "crank" pad after face().
func rope_point() -> Vector3:
	# A crank board's windlass sits behind its north edge; its rope lies on the drum.
	if _stand == null: return windlass() + Vector3(0, coil_radius(), 0)
	return at + _stand.position + Vector3(0, Parts.WINCH_TOP, 0)

## What stands up beside the pad, its winch, for kit/goes_round.gd: [[where (parent space), how far it reaches]], never so far
## that a pip in the middle of the pad is moved off it.
func winches() -> Array:
	if style not in ["crank", "crank_board", "plate_crank"]: return []
	var foot := _stand.position if _stand != null else Vector3(0, 0, -half_size.y - WINDLASS_BACK)
	return [[at + foot, minf(WINCH_REACH, foot.length() - Way.PIP - 0.01)]]

## The middle of a crank board's drum (parent space); it lies along x.
func windlass() -> Vector3:
	return at + Vector3(0, WINDLASS_UP, -half_size.y - WINDLASS_BACK)

## The one rope every "crank" pad ties to what it pulls (a lift's wheel, a folding
## stair's eye, a crane's mast): its look and width (m), and the brass eye a
## rope may end in.
const ROPE_COLOR := Parts.ROPE_TAN
const ROPE_WIDTH := 0.03
const ROPE_EYE := 0.05

## A "crank" pad ties its rope to `to` (parent space): the stand turns to face
## it and the rope runs from the drum to it, `width` thick, ending in a brass
## eye when `eye`. The bar comes back for relay_rope, should `to` move.
func tie_rope(to: Vector3, parent: Node3D, width: float = ROPE_WIDTH, eye: bool = false) -> MeshInstance3D:
	face(to)
	var from := rope_point()
	var length := maxf(from.distance_to(to), 0.001)
	var bar := Parts.Primitives.bar_between(from, from + Vector3(0, 0, length), width, Parts.Primitives.shared_material(ROPE_COLOR), parent)
	bar.set_meta("rope_length", length)
	relay_rope(bar, to)
	ContactShadows.rope(bar, PackedVector3Array([Vector3(0, 0, -length * 0.5), Vector3(0, 0, length * 0.5)]))
	if eye: Parts.ball(ROPE_EYE, Parts.BRASS, to, parent)
	return bar

## Lays a tie_rope bar from the drum to `to` again, longer or shorter as it now runs.
func relay_rope(bar: MeshInstance3D, to: Vector3) -> void:
	var from := rope_point()
	var along := to - from
	bar.position = (from + to) * 0.5
	if along.length() < 0.001: return
	# Basis.looking_at cannot face straight up.
	var up := Vector3.RIGHT if absf(along.normalized().y) > 0.99 else Vector3.UP
	bar.basis = Basis.looking_at(along, up) * Basis.from_scale(Vector3(1.0, 1.0, along.length() / float(bar.get_meta("rope_length"))))

## Turns a "crank" pad's drum to `angle` (radians), as the lift's own drum turns.
func spin(angle: float) -> void:
	if _drum != null: _drum.rotation.x = angle

func moving() -> bool:
	return _arriving() or (not _driven and _drum_at != _drum_to) or (_works != null and _works.moving())

func advance(delta: float) -> void:
	if _arriving(): _dip(_arrival_step(delta))
	if _drum != null and not _driven: _turn_drum(move_toward(_drum_at, _drum_to, maxf(delta, 0.0) * QUARTER / QUARTER_SECONDS))
	if _works != null: _works.advance(delta)

func _turn_drum(turn: float) -> void:
	_drum_at = turn
	_drum.rotation.x = turn

## Whether what stands beside the board shows by itself what the board moves, so no pipe is drawn.
func shows_link() -> bool:
	return _works != null

func _dip(offset: float) -> void:
	_dish.position.y = _dip_rest + offset

## A crank's rope leaves its drum.
func pull_part() -> Node3D:
	return _drum if style in ["crank", "crank_board"] else null

func pull_coil() -> Dictionary:
	if style != "crank_board": return {}
	return {"node": _drum, "turn": coil_radius(), "half": COIL_HALF, "rope": COIL_ROPE}

func moving_parts() -> Array[Node3D]:
	var parts: Array[Node3D] = [rim, _dish]
	if _drum != null: parts.append(_drum)
	if loose and _stand != null: parts.append(_stand)
	if _bellows != null: parts.append_array([_bellows, _rod])
	if _works != null: parts.append_array(_works.parts())
	return parts

func _make(pad_style: String, at_point: Vector3, radius_m: float, parent: Node3D, options: Dictionary, heavy: bool) -> void:
	style = pad_style
	at = at_point
	radius = radius_m
	var color := Parts.GOLD if heavy else Parts.owner_color(str(options.get("owner", "p0")))
	# A board lies flat on the floor and sinks into it: no contact shadow.
	if pad_style != "board" and pad_style not in BALL_STYLES and bool(options.get("shadow", true)): _root("Pad_" + pad_style, at_point, parent)
	else: _root("Pad_" + pad_style, at_point, parent, false)
	anchor = root
	# A spirit over a pad stands on it (footing()); a ball pad holds a ball, never a spirit.
	if pad_style not in BALL_STYLES:
		root.add_to_group(FOOTING_GROUP)
		root.set_meta(FOOTING_META, self)
	_driven = bool(options.get("driven", false))
	if pad_style in BALL_STYLES: _make_ball_pad(pad_style, color)
	elif pad_style == "pan": _make_pan(radius_m, color)
	elif pad_style == "bellows": _make_bellows(options.get("size", Vector2.ONE * board_half(radius_m) * 2.0), color)
	elif _set_row(pad_style).has("wide"): _make_set_pad(options.get("size", Vector2.ONE * board_half(radius_m) * 2.0), color)
	elif options.has("squircle"): _make_squircle_board(options.squircle, color)
	elif pad_style == "plate_crank": _make_plate_crank(radius_m)
	else: _make_board(options.get("size", Vector2.ONE * board_half(radius_m) * 2.0), color)
	if _set_row(pad_style).has("beside"): _works = SetWorks.new(pad_style, _set_row(pad_style).beside, root)
	_rim_rest = rim.position.y
	# The planks (or the dish) draw as one batch under the part that sinks.
	StaticBatch.fold(_dish, [self])

## A space set's pad: its model at the size that makes its head the board's, the pad's lit rim round the head's top.
func _make_set_pad(size: Vector2, color: Color) -> void:
	var how: Dictionary = Sets.row(style).pad
	half_size = size * 0.5
	_set_size = size.x / float(how.wide)
	_dish = Node3D.new()
	root.add_child(_dish)
	SpaceSet.build(_dish, {"kind": style, "whole": true}, _set_size, true)
	var frame := (half_size - Vector2.ONE * RIM_EDGE) * 2.0
	rim = Parts.Primitives.mesh_node(Parts.Primitives.frame_mesh(frame, rim_tube(half_size) * 2.0, RIM_HEIGHT), Parts.Primitives.shared_material(color), Vector3(0, top() + 0.01, 0), _dish)

## Where a lift's line ties on (parent space): a set pad's "line", else the middle of its top.
func line_point() -> Vector3:
	var tie: Array = _set_row(style).get("line", [0, BOARD_TOP, 0])
	return at + Vector3(tie[0], tie[1], tie[2]) * _set_size

## A board that is the `squircle` half (see build): one timber slab, its rim a
## frame along its curved and straight edges, lit while held.
func _make_squircle_board(squircle: Dictionary, color: Color) -> void:
	var whole: Vector2 = squircle.half
	var side := int(squircle.side)
	half_size = Vector2(whole.x * 0.5, whole.y)
	shape = {"half": whole, "side": side, "offset": Vector2(float(side) * whole.x * 0.5, 0)}
	_dish = Node3D.new()
	root.add_child(_dish)
	# The squircle's centre line is the pad's own edge: shift the meshes there.
	var shift := Vector3(-float(side) * whole.x * 0.5, 0, 0)
	var slab := Parts.Primitives.mesh_node(Squircle.half_slab(whole, BOARD_TOP, side), Parts.Primitives.shared_material(squircle.get("color", Parts.TIMBER_LIGHT)), shift, _dish)
	slab.name = "SquircleBoard"
	var tube := rim_tube(half_size)
	rim = Parts.Primitives.mesh_node(Squircle.half_frame(whole - Vector2.ONE * RIM_EDGE, tube * 2.0, RIM_HEIGHT, side), Parts.Primitives.shared_material(color), shift + Vector3(0, BOARD_RIM - RIM_HEIGHT * 0.5, 0), _dish)

## The lamp feeder (BELLOWS_MODEL): the treadle is the board that sinks (with the
## pad's lit rim over it); the frame, bellows, rod and nozzle collar stand round it.
func _make_bellows(size: Vector2, color: Color) -> void:
	half_size = size * 0.5 * BELLOWS_RIM_SCALE
	# The model's machine runs north (-z), its link pipe on to the tower's inlet collar (the level lays the pad that far south of the wall).
	var feeder := Node3D.new()
	root.add_child(feeder)
	_dish = Node3D.new()
	feeder.add_child(_dish)
	Models.still(BELLOWS_MODEL, "treadle", BELLOWS_COLORS, _dish)
	for part: String in ["frame", "machine", "nozzle_mark", "link"]: Models.still(BELLOWS_MODEL, part, BELLOWS_COLORS, feeder)
	_bellows = Models.moving(BELLOWS_MODEL, "bellows", BELLOWS_COLORS, feeder)
	_rod = Models.moving(BELLOWS_MODEL, "rod", BELLOWS_COLORS, feeder)
	var frame := (half_size - Vector2.ONE * RIM_EDGE) * 2.0
	rim = Parts.Primitives.mesh_node(Parts.Primitives.frame_mesh(frame, rim_tube(half_size) * 2.0, RIM_HEIGHT), Parts.Primitives.shared_material(color), Vector3(0, BELLOWS_RIM_Y, 0), _dish)

## The pan: a timber cradle ring on the floor, the dish in it (its rim the
## ring the world lights). Every part stays within the pad's radius and under
## a step, so a spirit standing in it stands in the dish.
func _make_pan(radius_m: float, color: Color) -> void:
	Parts.disc(radius_m, 0.05, Parts.TIMBER_DARK, Vector3(0, 0.025, 0), root)
	_dish = Node3D.new()
	root.add_child(_dish)
	Parts.disc(radius_m * 0.8, DISH_THICK, Parts.BRASS, Vector3(0, DISH_Y, 0), _dish, radius_m * 0.86)
	rim = Parts.ring(radius_m, color, Vector3(0, PAN_RIM, 0), _dish)

## A ball pad: its model part (ball_pads.glb, the pad's radius is the model's own 0.36 m)
## and a thin ring laid on its lip that the world lights while the ball is on it.
func _make_ball_pad(ball_style: String, color: Color) -> void:
	_dish = Node3D.new()
	root.add_child(_dish)
	Models.still(BALL_MODEL, ball_style, BALL_COLORS, _dish)
	var lit: Array = BALL_RIMS[ball_style]
	rim = Parts.torus(float(lit[0]), float(lit[2]), color, Vector3(0, float(lit[1]), 0), _dish, 24, 6)

## A goal plate's winch: nothing sinks or lights here, the plate does both.
func _make_plate_crank(radius_m: float) -> void:
	_dish = Node3D.new()
	root.add_child(_dish)
	half_size = Vector2.ONE * board_half(radius_m)
	rim = Parts.Primitives.mesh_node(Parts.Primitives.frame_mesh((half_size - Vector2.ONE * RIM_EDGE) * 2.0, rim_tube(half_size) * 2.0, RIM_HEIGHT), Parts.Primitives.shared_material(Parts.CREAM), Vector3.ZERO, _dish)
	rim.visible = false
	var winch := Parts.hand_winch(Vector3(0, 0, radius_m + PLATE_CRANK_GAP), Vector3(0, 0, 1), root)
	_stand = winch.frame
	_drum = winch.drum

## A timber board `size` across (x, z), four thick planks standing on the
## floor that sink into it as one while held, its square-cornered rim (one
## frame mesh, Primitives.frame_mesh) lit while held; a crank board adds a windlass on a frame
## at its north edge.
func _make_board(size: Vector2, color: Color) -> void:
	half_size = size * 0.5
	_dish = Node3D.new()
	root.add_child(_dish)
	for index in range(4):
		Parts.box(Vector3(size.x, BOARD_TOP, size.y / 4.0 - 0.012), Parts.TIMBER_LIGHT.darkened(0.06 * float(index % 2)), Vector3(0, BOARD_TOP * 0.5, -size.y * 0.5 + (float(index) + 0.5) * size.y / 4.0), _dish)
	var frame := (half_size - Vector2.ONE * RIM_EDGE) * 2.0
	rim = Parts.Primitives.mesh_node(Parts.Primitives.frame_mesh(frame, rim_tube(half_size) * 2.0, RIM_HEIGHT), Parts.Primitives.shared_material(color), Vector3(0, BOARD_RIM, 0), _dish)
	if style == "crank":
		var winch := Parts.hand_winch(Vector3(0, 0, CRANK_OFFSET), Vector3(0, 0, 1), root)
		_stand = winch.frame
		_drum = winch.drum
		return
	if style != "crank_board": return
	var frame_z := -size.y * 0.5 - WINDLASS_BACK
	# The posts stand 1.5 cm in, so their outer faces clear the deck's planks.
	for x: float in [-WINDLASS_POST, WINDLASS_POST]: Parts.box(Vector3(0.05, WINDLASS_TALL, 0.05), Parts.TIMBER_DARK, Vector3(x, WINDLASS_TALL / 2.0, frame_z), root)
	_drum = Node3D.new()
	_drum.position = Vector3(0, WINDLASS_UP, frame_z)
	root.add_child(_drum)
	_make_drum()

## A crank board's drum: dark staves round a darker core, as one mesh, and the rope's turns lying on them.
func _make_drum() -> void:
	Parts.rod(WINDLASS_DRUM - STAVE, 0.30, Parts.TIMBER_DARK.darkened(0.45), Vector3.ZERO, _drum)
	var wide := TAU * WINDLASS_DRUM / STAVES - STAVE_GAP
	for index: int in range(STAVES):
		var turn := Basis(Vector3.RIGHT, TAU * index / STAVES)
		Parts.box(Vector3(0.30, STAVE, wide), Parts.TIMBER_DARK.darkened(0.12 * float(index % 2)), turn * Vector3(0, WINDLASS_DRUM - STAVE / 2.0, 0), _drum).basis = turn
	StaticBatch.fold(_drum, [])
	var points := PackedVector3Array()
	var last := COIL * COIL_STEPS
	for step: int in range(-COIL_TUCK, last + COIL_TUCK + 1):
		var angle := TAU * step / COIL_STEPS
		var tucked := float(maxi(-step, step - last)) / COIL_TUCK
		points.append(Vector3(COIL_PITCH * (clampi(step, 0, last) / float(COIL_STEPS) - COIL / 2.0), 0, 0) + Vector3(0, -sin(angle), cos(angle)) * coil_radius(tucked))
	Parts.Primitives.mesh_node(LazyScripts.fetch("res://presentation/kit/control_links.gd").rope_mesh(points, COIL_ROPE), Parts.Primitives.shared_material(Parts.ROPE_PALE), Vector3.ZERO, _drum).name = "Coil"

## How far the rope's middle lies from the drum's, `tucked` (0 on the staves to 1 down between them) of the way in (m).
static func coil_radius(tucked: float = 0.0) -> float:
	return WINDLASS_DRUM + COIL_ROPE - maxf(tucked, 0.0) * (STAVE + COIL_ROPE)
