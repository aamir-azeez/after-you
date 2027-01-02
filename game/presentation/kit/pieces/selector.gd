extends "res://presentation/kit/pieces/piece.gd"
## World kit: a selector, in one of its styles (content/dressing/prop_styles.gd
## "selector"; content/dressing/piece_styles.gd picks which).
##
##   "plain", "brass": the lever of the same style (lever.gd), its handle
##       over at the first value and back at any other.
##   "valve": a valve wheel. A flat wheel on a tall cast-iron pedestal, over a
##       spirit's head so one standing at it never hides it, above a dial plate
##       whose marks (outside the rim) name its values; the wheel's arrow turns
##       to the value chosen. A post behind it holds a sign plate the world
##       fills (sign_point), higher still.
##   "lamp_post": the plain lever with a lamp post beside it whose glass globe
##       shows the value's colour (LAMP_COLORS; any other value is dark).
##   "gate_arch": the plain lever with an open timber arch beside it (over the walk west of it, or
##       the doorway's own arch where the world passes "arch"), a lantern on one post showing the
##       value's colour.
##   "shutter": the plain lever with a shutter board in a frame beside it,
##       slid down for the value "down" and up for any other.
##   "rope_wheel": a raft's rope wheel (rules 20's rope_raft block), the
##       control itself: a spoked wheel on a timber post, facing the camera,
##       rope wound on its drum and a handle knob in the owner's colour on its
##       rim; it turns a half turn to each next value.
##   "ribbon_reel": a fat reel of ribbon (or floss) on a stand, facing the camera, turning a third of the way on at each next value and
##       never back; the level lays its ribbon ("space": {"ribbons"}, presentation/space_world.gd).
##   "tiller": a swing span's control (kit/pieces/swing_span.gd): nothing drawn, the span's
##       capstan is it. Only an anchor over the post for the bubble's tail; the world builds
##       it for a platform's "tiller", never from a pin.
##
## The bubble over a selector lists its values left to right on screen, so a
## lever's handle (and a rope wheel's knob) leans to the side of the first pill
## at the first value, whatever its frame's turn or the world's camera:
## `handle_side` projects the real handle through the journey view and the
## piece mirrors itself when that is not the left (set_value, every call).
##
## Every style stands on its control's own spot. A valve's arrow and a rope
## wheel turn at VALVE_RATE and snap on their first value, overshooting a
## little (VALVE_OVER) as they stop; the rest snap, a lever's handle settling
## as a lever's does.
## The world passes
## "values" (the selector's values in order) and, for a valve, "marks": per
## value, how many bands mark it on the dial (0: a bar).
const Track = preload("res://presentation/kit/cart_track.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Models = preload("res://presentation/kit/models.gd")
const Sets = preload("res://content/space/sets.gd")
const Lever = preload("res://presentation/kit/pieces/lever.gd")
const SwingSpan = preload("res://presentation/kit/pieces/swing_span.gd")
const LabelBubble = preload("res://presentation/kit/label_bubble.gd")
const LEVER_STYLES := ["plain", "brass"]
## Styles that stand a prop beside a plain lever.
const PROPS := ["lamp_post", "gate_arch", "shutter"]
## Styles that are a turning wheel, the control itself, with no lever.
const WHEELS := ["valve", "rope_wheel", "ribbon_reel"]
## The ones no line leaves and whose knob needs no side of its own.
const FREE_WHEELS := ["ribbon_reel"]
## The style of a swing span's tiller (kit/pieces/swing_span.gd): nothing drawn, the span's
## capstan is the control. Not a slot style; the world builds it for the platform's tiller.
const TILLER := "tiller"
## A pull of a cart (kit/new_pieces.gd pull_way): a post with a rope loop on it and an arrow board the way it goes.
const PULL := "pull"
## The middle of a pull's wheel over the floor and its groove's radius, how far out from the spot the post stands and the rope
## goes over the edge, and how far and long a tug takes its end.
const PULL_ARM := 0.62
const PULL_WHEEL := 0.27
const PULL_IN := 0.16
const PULL_EDGE := 0.64
const TUG := 0.2
const TUG_TIGHT := 0.05
const TUG_SECONDS := 0.5
const REACH := Lever.REACH
## Valve: where a bubble's tail lands (its top, m over its spot); its wheel's
## height; the sweep of its marks either side of straight back (radians, the
## first value west); how fast its arrow turns (radians a second); the sign
## plate's centre (behind the wheel, just in front of its post).
const VALVE_TOP := 0.97
const VALVE_Y := 0.94
const VALVE_SWEEP := 0.95
const VALVE_RATE := 3.0
## How far past its value the arrow swings as it stops (radians).
const VALVE_OVER := 0.08
const SIGN_AT := Vector3(0.10, 1.16, -0.19)
## A lamp's glass for each value it shows; any other value is dark ("off").
const LAMP_MODEL := "res://assets/models/lamp_post.glb"
const LAMP_DARK := Color("4a4038")
const LAMP_COLORS := {"off": LAMP_DARK, "shut": LAMP_DARK, "rose": Color("e8607e"), "moss": Color("6fae3c")}
const LAMP_GLOW := 0.9
## Every prop stands on a timber footing the lever shares, joined to the lever's
## housing by an iron rod or strap, so the two are one piece. The footing is
## SILL_H thick (an odd millimetre, clear of the floor's own edges).
const SILL_H := 0.031
const IRON_BAR := Parts.IRON
## Lamp post: its foot east of the spot (clear of the handle's sweep); an iron
## conduit runs from the housing into its foot.
const LAMP_BASE := Vector3(0.42, 0, 0)
## Gate arch: west of the spot (away from the garden door's doorway and its
## pulley post), its two posts north and south of it. A plank
## leads from the lever to the arch's sill rail, a latch rod lying along it.
const ARCH_X := -0.62
const ARCH_POSTS := [-0.60, 0.28]
## How far each post stands from the arch's middle.
const ARCH_HALF := 0.44
## Shutter: its frame stands just behind the lever, the left post right behind
## the housing (a strap clamps the two), the board's centre over the frame's
## middle, down and up. A lift rod rises from the strap along the board's edge.
const SHUTTER_AT := Vector3(0.23, 0, -0.14)
const SHUTTER_DOWN := 0.30
const SHUTTER_UP := 0.86
## Rope wheel: the wheel's centre over its spot (just in front of its post),
## its radius, where a bubble's tail lands (its rim's top, m over its spot),
## and the rope on its drum.
const ROPE_WHEEL_AT := Vector3(0, 0.66, 0.02)
const WHEEL_R := 0.26
const ROPE_TOP := 1.02
const ROPE := Parts.ROPE_TAN
## Ribbon reel: its axle over its spot, its cream sides' radius and how wide the ribbon is.
const REEL_AT := Vector3(0, 0.40, 0)
const REEL_R := 0.30
const REEL_WIDE := 0.20
const REEL_TOP := 0.86
const RIBBON := Color("7fd3b8")

var _lever: RefCounted
var _values: Array = []
var _shown := 0.0
var _target := 0.0
var _count := 1
var _placed := false
var _index := 0
var _over := 0.0
var _wheel: Node3D
var _lamp: MeshInstance3D
var _shutter: Node3D
var _rope_wheel: Node3D
## A rope wheel's turn added so its knob starts on the left at the first value.
var _knob_turn := 0.0
## A pull's rope end, and the seconds left and depth of the tug on it.
var _tug: Node3D
var _tug_left := 0.0
var _tug_deep := 0.0

## A selector in `style` on the spot `at` (parent space) under `parent`.
## `options`: "owner" ("p0"/"p1"), "values" (its values in order), "marks"
## (a valve's bands per value), "id" (names a lamp "Lamp_<id>").
static func build(selector_style: String, at: Vector3, parent: Node3D, options: Dictionary = {}) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/selector.gd").new()
	piece._make(selector_style if selector_style in LEVER_STYLES + PROPS + WHEELS + [TILLER, PULL] or Sets.fits("selector", selector_style) else "plain", at, parent, options)
	return piece

## Shows value `index` (of its values): a valve's arrow or a rope wheel eased
## there from where it points, or at once; every other style at once.
func set_value(index: int, immediate: bool = false) -> void:
	_face_first_pill()
	if _lever != null: _lever.set_value(index, immediate)
	if index < 0: return
	var value := str(_values[index]) if index < _values.size() else ""
	match style:
		"ribbon_reel":
			# On by as many values as it moved, wherever the last one was, so it never winds back.
			_target += TAU / 3.0 * float(posmod(index - _index, maxi(_values.size(), 1)))
			_index = index
			if immediate or not _placed:
				_placed = true
				_shown = _target
				_pose()
		"valve", "rope_wheel":
			var target := value_angle(index, _count) if style == "valve" else PI * float(index) + _knob_turn
			if target != _target or immediate:
				_stop_arrival()
				_over = 0.0
			_target = target
			if immediate or not _placed:
				_placed = true
				_shown = _target
				_pose()
		"lamp_post", "gate_arch": light_lamp(_lamp, value)
		"shutter":
			_shutter.position.y = SHUTTER_DOWN if value == "down" else SHUTTER_UP
			_shutter.set_meta("down", value == "down")

## Which way (screen x, negative left) a handle pointing along `direction` (in
## the frame `basis` stands in) leans on the journey view `view`.
static func handle_side(direction: Vector3, basis: Basis, view: Vector3) -> float:
	return LabelBubble.plane_point(basis * direction, view).x

## Mirrors a lever handle, or turns a rope wheel's knob, so the first value
## leans left on screen, as the first pill of its bubble stands.
func _face_first_pill() -> void:
	if _lever != null:
		var frame := _frame(anchor.get_parent())
		# A handle at the first value leans over by -TILT about z.
		var pulled := Vector3(sin(Lever.TILT), cos(Lever.TILT), 0.0)
		_lever.set_mirror(-1.0 if handle_side(pulled, frame, LabelBubble.world_view(anchor)) > 0.0 else 1.0)
	elif is_instance_valid(_rope_wheel) and style not in FREE_WHEELS:
		var knob := Vector3.RIGHT
		var turn := PI if handle_side(knob, _frame(_rope_wheel.get_parent()), LabelBubble.world_view(_rope_wheel)) > 0.0 else 0.0
		_knob_turn = turn

## A node's turn in the world (identity before it stands in a tree).
static func _frame(node: Node) -> Basis:
	return (node as Node3D).global_basis if node is Node3D and node.is_inside_tree() else Basis.IDENTITY

## The arrow's turn (radians about up) for value `index` of `count`: from
## VALVE_SWEEP (the first, west) to -VALVE_SWEEP (the last, east).
static func value_angle(index: int, count: int) -> float:
	return lerpf(VALVE_SWEEP, -VALVE_SWEEP, float(index) / float(maxi(count - 1, 1)))

## Shows `value`'s colour in a lamp's globe, lit, or dark for a value it has
## no colour for. A world's own lantern that follows a selector uses it too.
static func light_lamp(globe: MeshInstance3D, value: String) -> void:
	var color: Color = LAMP_COLORS.get(value, LAMP_COLORS.off)
	Parts.Primitives.own_material(globe).albedo_color = color
	Parts.glow(globe, color, LAMP_GLOW if value in LAMP_COLORS and color != LAMP_COLORS.off else 0.0)
	globe.set_meta("value", value)

func moving() -> bool:
	return _shown != _target or _arriving() or _tug_left > 0.0 or (_lever != null and _lever.moving())

func advance(delta: float) -> void:
	if _tug_left > 0.0:
		_tug_left = maxf(0.0, _tug_left - maxf(delta, 0.0))
		_pose_tug()
	if _lever != null and _lever.moving(): _lever.advance(delta)
	if _shown != _target:
		var was := _shown
		_shown = move_toward(_shown, _target, maxf(delta, 0.0) * VALVE_RATE)
		if _shown == _target: _arrive(VALVE_OVER * signf(_shown - was))
	elif _arriving():
		_over = _arrival_step(delta)
	else: return
	_pose()

func anchor_rest() -> Transform3D:
	return _lever.anchor_rest() if _lever != null else anchor.transform

## How high the anchor stands over the spot.
func anchor_lift() -> float:
	match style:
		"valve": return VALVE_TOP - Lever.KNOB_REACH
		"rope_wheel": return ROPE_TOP - Lever.KNOB_REACH
		"ribbon_reel": return REEL_TOP - Lever.KNOB_REACH
		"tiller": return SwingSpan.TILLER_TOP - Lever.KNOB_REACH
		PULL: return 1.1 - Lever.KNOB_REACH
	return _lever.anchor_lift()

## Whether what stands beside its lever shows by itself what it moves, so no pipe is drawn.
func shows_link() -> bool:
	return _lever != null and _lever.shows_link()

## Where a valve's sign plate goes (parent space), for the world to fill.
func sign_point() -> Vector3:
	return root.position + SIGN_AT

## The node a valve turns (its wheel and arrow), else null.
func wheel() -> Node3D:
	return _wheel

## A selector's lamp globe, else null.
func lamp() -> MeshInstance3D:
	return _lamp

func shown() -> float:
	return _shown

## A rope wheel's rope leaves its rim; a lever selector's, its lever's drum.
func pull_part() -> Node3D:
	if is_instance_valid(_rope_wheel) and style not in FREE_WHEELS: return _rope_wheel
	return _lever.pull_part() if _lever != null else null

func pull_line() -> String:
	if is_instance_valid(_rope_wheel) and style not in FREE_WHEELS: return "rope"
	return _lever.pull_line() if _lever != null else "rope"

func moving_parts() -> Array[Node3D]:
	var parts: Array[Node3D] = []
	if _lever != null: parts.append_array(_lever.moving_parts())
	if is_instance_valid(_wheel): parts.append(_wheel)
	if is_instance_valid(_lamp): parts.append(_lamp)
	if is_instance_valid(_shutter): parts.append(_shutter)
	if is_instance_valid(_rope_wheel): parts.append(_rope_wheel)
	if is_instance_valid(_tug): parts.append(_tug)
	return parts

func _make(selector_style: String, at: Vector3, parent: Node3D, options: Dictionary) -> void:
	style = selector_style
	_values = Array(options.get("values", []))
	if style in [TILLER, PULL]:
		if style == TILLER: _root("Selector_" + style, at, parent, false)
		else:
			_root("Selector_" + style, at, parent)
			_make_pull(int(options.get("way", 1)), float(options.get("post", 0.0)), float(options.get("drop", 1.0)), options.get("sinks", []))
		anchor = Node3D.new()
		anchor.name = "LeverAnchor"
		anchor.position = at + Vector3(0, anchor_lift(), 0)
		parent.add_child(anchor)
		return
	if style in WHEELS:
		_root("Selector_" + style, at, parent)
		anchor = Node3D.new()
		anchor.name = "LeverAnchor"
		anchor.position = at + Vector3(0, anchor_lift(), 0)
		parent.add_child(anchor)
		var knob := Parts.owner_color(str(options.get("owner", "p0")))
		if style == "valve": _make_valve(knob, Array(options.get("marks", [])))
		elif style == "ribbon_reel": _make_ribbon_reel(knob)
		else: _make_rope_wheel(knob)
		_pose()
		if _rope_wheel != null: ContactShadows.raised(_rope_wheel)
		return
	_lever = Lever.build(style if style == "brass" or Sets.fits("selector", style) else "plain", at, parent, options)
	root = _lever.root
	root.name = "Selector_" + style
	anchor = _lever.anchor
	match style:
		"lamp_post": _make_lamp_post(str(options.get("id", "")))
		"gate_arch": _make_gate_arch(str(options.get("id", "")), options.get("arch", {}))
		"shutter": _make_shutter()

## One side of a pull: a rope with a red grip that a pip tugs, run over the wheel of the post it shares with the other way's, which
## stands `post` metres along x from here (0: a post of its own), and on over the edge, `drop` metres down to the rope along the
## track's foot (kit/cart_track.gd). The board on the post points the way each rope pulls. The back pull draws
## the post and what lies over its wheel (assets/models/track_yard.glb).
func _make_pull(way: int, post: float, drop: float, sinks: Array) -> void:
	var Cart: GDScript = LazyScripts.fetch("res://presentation/kit/pieces/cart.gd")
	var at := Vector3(post, 0, PULL_IN)
	var side := at + Vector3(PULL_WHEEL * (way if post != 0.0 else 1), 0, 0)
	_tug = Node3D.new()
	_tug.name = "PullRope"
	root.add_child(_tug)
	var high := side + Vector3(0, PULL_ARM, 0)
	var low := side + Vector3(0, 0.44, PULL_EDGE - PULL_IN)
	Cart.lay(Cart.rope(_tug), high, low)
	var grip := Models.moving(Track.YARD, "haul_grip", Track.Yard.COLORS, _tug, false)
	grip.transform = Transform3D(Basis(Quaternion(Vector3.UP, (high - low).normalized())).scaled(Vector3.ONE * 1.25), high.lerp(low, 0.45))
	# The rope along the foot goes down with the track.
	Cart.lay(Cart.rope(root), low, Vector3(low.x, 0.12 - drop + Track.sunk(root.position.x + low.x, sinks), low.z + 0.02))
	if post != 0.0 and way > 0: return
	Models.still(Track.YARD, "haul_post", Track.Yard.COLORS, root, false).position = at
	# Both ropes go over the edge through one iron guide on it.
	Parts.box(Vector3(PULL_WHEEL * 2.0 + 0.30, 0.09, 0.17), Track.Yard.COLORS.metal, Vector3(post, 0.05, PULL_EDGE - 0.01), root)
	for step: int in 4:
		var ends: Array = [step, step + 1].map(func(each: int) -> Vector3: return at + Vector3(PULL_WHEEL * cos(PI * each / 4.0), PULL_ARM + PULL_WHEEL * sin(PI * each / 4.0), 0))
		Cart.lay(Cart.rope(root), ends[0], ends[1])

## A pip has pulled: the rope end dips and comes back, or hardly gives when nothing moves (`tight`).
func tug(tight: bool) -> void:
	if _tug == null: return
	_tug_left = TUG_SECONDS
	_tug_deep = TUG_TIGHT if tight else TUG

func _pose_tug() -> void:
	var gone := 1.0 - _tug_left / TUG_SECONDS
	# A tight rope jerks twice, one that runs dips once.
	_tug.position.y = -_tug_deep * absf(sin(PI * gone * (2.0 if _tug_deep == TUG_TIGHT else 1.0)))

## Two cream sides with the ribbon wound between them, on a low stand, and a handle knob in the owner's colour.
func _make_ribbon_reel(knob: Color) -> void:
	for side: float in [-1.0, 1.0]:
		for lean: float in [-1.0, 1.0]:
			var leg := Parts.box(Vector3(0.05, REEL_AT.y + 0.06, 0.04), Parts.TIMBER, Vector3(lean * 0.09, REEL_AT.y * 0.5, side * (REEL_WIDE * 0.5 + 0.075)), root)
			leg.rotation.z = lean * 0.42
	_rope_wheel = Node3D.new()
	_rope_wheel.name = "RibbonReel"
	_rope_wheel.position = REEL_AT
	root.add_child(_rope_wheel)
	Parts.disc(REEL_R * 0.80, REEL_WIDE, RIBBON, Vector3.ZERO, _rope_wheel, -1.0, 24).rotation.x = PI / 2.0
	for side: float in [-1.0, 1.0]:
		var face := side * (REEL_WIDE * 0.5 + 0.016)
		Parts.disc(REEL_R, 0.032, Parts.CREAM, Vector3(0, 0, face), _rope_wheel, -1.0, 24).rotation.x = PI / 2.0
		for spoke in range(3): Parts.disc(0.05, 0.012, RIBBON, Vector3(cos(float(spoke) * TAU / 3.0), sin(float(spoke) * TAU / 3.0), 0) * REEL_R * 0.58 + Vector3(0, 0, side * (REEL_WIDE * 0.5 + 0.036)), _rope_wheel, -1.0, 12).rotation.x = PI / 2.0
	Parts.disc(0.03, REEL_WIDE + 0.20, Parts.BRASS, Vector3.ZERO, _rope_wheel).rotation.x = PI / 2.0
	Parts.ball(0.05, knob, Vector3(REEL_R * 0.72, 0, REEL_WIDE * 0.5 + 0.09), _rope_wheel)

## A timber post on a plank foot holding a spoked wheel (turning about the
## north-south axis, so it faces the camera) with rope wound on its drum and
## a handle knob in the owner's colour on its rim.
func _make_rope_wheel(knob: Color) -> void:
	var post_height := ROPE_WHEEL_AT.y + 0.06
	Parts.box(Vector3(0.30, 0.04, 0.16), Parts.TIMBER_DARK, Vector3(0, 0.02, -0.06), root)
	Parts.box(Vector3(0.09, post_height, 0.09), Parts.TIMBER_DARK, Vector3(0, post_height * 0.5, -0.07), root)
	_rope_wheel = Node3D.new()
	_rope_wheel.name = "RopeWheel"
	_rope_wheel.position = ROPE_WHEEL_AT
	root.add_child(_rope_wheel)
	var rim := Parts.torus(WHEEL_R, 0.024, Parts.TIMBER, Vector3.ZERO, _rope_wheel)
	rim.rotation.x = PI / 2.0
	for spoke in range(4):
		var bar := Parts.box(Vector3(0.03, WHEEL_R * 2.0, 0.03), Parts.TIMBER_LIGHT, Vector3.ZERO, _rope_wheel)
		bar.rotation.z = float(spoke) * PI / 4.0
	var drum := Parts.disc(0.08, 0.10, ROPE, Vector3(0, 0, 0.03), _rope_wheel)
	drum.rotation.x = PI / 2.0
	var handle := Parts.cylinder(0.018, 0.10, Parts.TIMBER_LIGHT, Vector3(WHEEL_R, 0, 0.06), _rope_wheel)
	handle.rotation.x = PI / 2.0
	Parts.ball(0.035, knob, Vector3(WHEEL_R, 0, 0.11), _rope_wheel)

## The kit's street lamp (assets/models/lamp_post.glb, its glass the value's
## colour) on a footing it shares with the lever, an iron conduit running from
## the housing into its foot.
func _make_lamp_post(id: String) -> void:
	var base := LAMP_BASE + Vector3(0, SILL_H, 0)
	Parts.box(Vector3(0.78, SILL_H, 0.26), Parts.TIMBER_DARK, Vector3(0.22, SILL_H * 0.5, 0), root)
	Parts.rod(0.02, 0.30, IRON_BAR, Vector3(0.24, SILL_H + 0.044, 0), root)
	Models.still(LAMP_MODEL, "lamp_post", {"base": Parts.TIMBER_DARK, "iron": Parts.POST}, root).position = base
	_lamp = Models.leaf(LAMP_MODEL, "lamp_post_glass", {"glass": LAMP_COLORS.off}, root, base)
	_lamp.name = "Lamp_" + id

## An open timber arch over the walk, on a sill rail a plank joins to the lever's footing, a
## latch rod lying along the plank from the housing to the rail; its lantern hangs from an arm
## on one post, below where the bubble floats. `arch` ({"at": Vector2 (the arch's middle, m from
## the lever's spot), "axis": "x" or "z" (the way its beam runs), "half": the posts' distance from
## the middle}) puts it where a doorway already stands, so the gate is that doorway's own arch
## (the world's _lever_options); with none it stands west of the spot over the walk.
func _make_gate_arch(id: String, arch: Dictionary) -> void:
	var middle: Vector2 = arch.get("at", Vector2(ARCH_X, (float(ARCH_POSTS[0]) + float(ARCH_POSTS[1])) * 0.5))
	var along_x: bool = str(arch.get("axis", "z")) == "x"
	var half: float = float(arch.get("half", ARCH_HALF))
	var beam := Vector3(2.0 * half + 0.14, 0.08, 0.12) if along_x else Vector3(0.12, 0.08, 2.0 * half + 0.14)
	var rail := Vector3(2.0 * half + 0.18, SILL_H, 0.14) if along_x else Vector3(0.14, SILL_H, 2.0 * half + 0.18)
	Parts.box(rail, Parts.TIMBER_DARK, Vector3(middle.x, SILL_H * 0.5, middle.y), root)
	# The footing plank runs from the housing to the nearest point of the rail.
	var near := Vector2(clampf(0.0, middle.x - rail.x * 0.5, middle.x + rail.x * 0.5), clampf(0.0, middle.y - rail.z * 0.5, middle.y + rail.z * 0.5))
	var reach := maxf(near.length(), 0.2)
	var turn := atan2(-near.y, near.x)
	var plank := Parts.box(Vector3(reach + 0.12, SILL_H, 0.16), Parts.TIMBER_DARK, Vector3(near.x * 0.5, SILL_H * 0.5, near.y * 0.5), root)
	plank.rotation.y = turn
	var latch := Parts.rod(0.016, maxf(reach - 0.10, 0.1), IRON_BAR, Vector3(near.x * 0.5, SILL_H + 0.044, near.y * 0.5), root)
	latch.rotation = Vector3(0.0, turn, PI / 2.0)
	var posts: Array[Vector3] = []
	for side: float in [-1.0, 1.0]:
		var post := Vector3(middle.x + (side * half if along_x else 0.0), 0.0, middle.y + (0.0 if along_x else side * half))
		posts.append(post)
		Parts.box(Vector3(0.09, 1.30, 0.09), Parts.POST, post + Vector3(0, SILL_H + 0.65, 0), root)
	Parts.box(beam, Parts.POST, Vector3(middle.x, 1.32, middle.y), root)
	var front := posts[1]
	if along_x:
		Parts.box(Vector3(0.04, 0.04, 0.22), Parts.POST, front + Vector3(0, 0.96, 0.15), root)
		Parts.cylinder(0.008, 0.10, IRON_BAR, front + Vector3(0, 0.89, 0.24), root)
		_lamp = Parts.sphere(0.12, LAMP_COLORS.shut, front + Vector3(0, 0.78, 0.24), root)
	else:
		Parts.box(Vector3(0.22, 0.04, 0.04), Parts.POST, front + Vector3(0.15, 0.96, 0), root)
		Parts.cylinder(0.008, 0.10, IRON_BAR, front + Vector3(0.24, 0.89, 0), root)
		_lamp = Parts.sphere(0.12, LAMP_COLORS.shut, front + Vector3(0.24, 0.78, 0), root)
	_lamp.name = "Lamp_" + id

## A shutter board between two posts under a head rail, the frame's left post
## clamped to the lever's housing by a strap; a lift rod rises from the strap
## along the board's edge and the board rides it in a clip.
func _make_shutter() -> void:
	var at := SHUTTER_AT
	Parts.box(Vector3(0.82, SILL_H, 0.34), Parts.TIMBER_DARK, Vector3(0.22, SILL_H * 0.5, -0.05), root)
	for side: int in [-1, 1]: Parts.box(Vector3(0.06, 1.10, 0.06), Parts.POST, at + Vector3(float(side) * 0.23, SILL_H + 0.55, 0), root)
	Parts.box(Vector3(0.56, 0.05, 0.08), Parts.POST, at + Vector3(0, 1.14, 0), root)
	Parts.box(Vector3(0.09, 0.06, 0.05), IRON_BAR, Vector3(0, 0.12, -0.105), root)
	Parts.cylinder(0.012, 0.98, IRON_BAR, Vector3(0.05, 0.60, at.z), root)
	_shutter = Node3D.new()
	_shutter.name = "PorchShutterBoard"
	_shutter.position = at + Vector3(0, SHUTTER_UP, 0)
	root.add_child(_shutter)
	Parts.box(Vector3(0.38, 0.40, 0.04), Parts.BOARD, Vector3.ZERO, _shutter)
	for y: float in [-0.10, 0.10]: Parts.box(Vector3(0.32, 0.035, 0.02), Parts.CREAM, Vector3(0, y, 0.025), _shutter)
	Parts.box(Vector3(0.03, 0.06, 0.07), IRON_BAR, Vector3(-0.18, 0, 0), _shutter)

## A tall cast-iron pedestal on a round foot, brass at its foot and its neck,
## four brass bolt heads on the foot; a dial plate with marks for the values
## round its edge, outside the rim; a five-spoked wheel with a rim, hub, knob
## and arrow head in the owner's colour and spokes a touch lighter, clear
## against the dark dial; and behind it a timber post with a brass bracket for
## the sign.
func _make_valve(knob: Color, marks: Array) -> void:
	_count = maxi(marks.size(), 1)
	Parts.disc(0.17, 0.05, Parts.IRON, Vector3(0, 0.025, 0), root)
	Parts.disc(0.115, 0.024, Parts.BRASS, Vector3(0, 0.061, 0), root)
	for index in range(4):
		var turn := PI / 4.0 + float(index) * PI / 2.0
		Parts.box(Vector3(0.026, 0.016, 0.026), Parts.BRASS, Vector3(sin(turn), 0, cos(turn)) * 0.142 + Vector3(0, 0.057, 0), root)
	Parts.disc(0.05, 0.776, Parts.IRON, Vector3(0, 0.462, 0), root, 0.04)
	Parts.disc(0.066, 0.026, Parts.BRASS, Vector3(0, 0.86, 0), root)
	# The dial: a dark iron plate with a mark per value round its back edge,
	# outside the wheel's rim so the rim never hides one.
	Parts.disc(0.275, 0.018, Parts.IRON, Vector3(0, 0.88, 0), root, -1.0, 16)
	for index in range(_count):
		var turn := value_angle(index, _count)
		var bands := int(marks[index]) if index < marks.size() else 1
		var along := Vector3(-sin(turn), 0, -cos(turn))
		var across := Vector3(-along.z, 0, along.x)
		var at := along * 0.235 + Vector3(0, 0.895, 0)
		if bands <= 0:
			Parts.box(Vector3(0.07, 0.014, 0.02), Parts.MARK, at, root).rotation.y = turn
		for band in range(bands):
			Parts.box(Vector3(0.016, 0.014, 0.032), Parts.MARK, at + across * (float(band) - float(bands - 1) * 0.5) * 0.03, root).rotation.y = turn
	_wheel = Node3D.new()
	_wheel.name = "ValveWheel"
	_wheel.position = Vector3(0, VALVE_Y, 0)
	root.add_child(_wheel)
	Parts.torus(0.19, 0.021, knob, Vector3.ZERO, _wheel).name = "ValveRim"
	for spoke in range(5):
		var turn := float(spoke) * TAU / 5.0 + PI / 5.0
		var bar := Parts.box(Vector3(0.028, 0.02, 0.17), knob.lightened(0.1), Vector3(sin(turn), 0, cos(turn)) * 0.095, _wheel)
		bar.rotation.y = turn
		bar.name = "ValveSpoke"
	Parts.disc(0.042, 0.04, knob.darkened(0.15), Vector3.ZERO, _wheel)
	# The arrow from the hub out past the rim onto the dark dial, where it reads
	# against the light spokes and touches the mark it points at; its head in
	# the owner's colour, and a handle knob on the rim to turn it by.
	Parts.box(Vector3(0.044, 0.016, 0.21), Parts.MARK, Vector3(0, 0.024, -0.105), _wheel).name = "WheelPointer"
	Parts.box(Vector3(0.05, 0.018, 0.05), knob, Vector3(0, 0.028, -0.212), _wheel).rotation.y = PI / 4.0
	Parts.ball(0.03, knob.lightened(0.15), Vector3(0.19, 0.03, 0.0), _wheel)
	# The sign's post and bracket, behind and east of the wheel.
	Parts.box(Vector3(0.04, 1.12, 0.04), Parts.TIMBER_DARK, Vector3(SIGN_AT.x, 0.56, SIGN_AT.z - 0.035), root)
	Parts.box(Vector3(0.05, 0.03, 0.06), Parts.BRASS, Vector3(SIGN_AT.x, 1.133, SIGN_AT.z - 0.035), root)

func _pose() -> void:
	if is_instance_valid(_wheel): _wheel.rotation.y = _shown + _over
	if is_instance_valid(_rope_wheel): _rope_wheel.rotation = Vector3(0, 0, _shown + _over)
