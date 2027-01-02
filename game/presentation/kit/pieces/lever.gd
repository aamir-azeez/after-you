extends "res://presentation/kit/pieces/piece.gd"
## World kit: a lever, in one of its styles (content/dressing/prop_styles.gd
## "lever"; content/dressing/piece_styles.gd picks which).
##
##   "plain": a grey stone housing and a cream handle whose knob is the owner's
##       colour; the handle tilts over when pulled.
##   "brass": the plain lever in a warm brass housing under a timber collar.
##   "winch": a hand winch. A crank on a timber frame turns an iron drum; the
##       chain runs off the drum down through a hawse ring in the sill. Pulled,
##       the crank turns over, the drum fills with chain and the chain comes up
##       taut; let go, it pays out into a slack loop. What joins it to what it
##       hauls is drawn by kit/control_links.gd, off pull_part and pull_line.
##   "bolt": a sliding bolt. A round iron bolt with a knob lies in two staples
##       on a timber block. Pulled, it slides home into the iron catch; let go,
##       it draws back.
##   "lantern": the fog lantern pump (rules 20's fog_lantern block). A lantern
##       hangs from the arm of a timber post over a squat iron pump; pulled,
##       the pump handle comes down and the lantern glows, let go it goes dark.
##       The world clears the fog round a lit one (kit/fog.gd).
##
##   a space set's kind (content/space/sets.gd "lever"): the plain lever with that model beside it, which works while
##       it is pulled (a barrier's arm goes up).
##
## A handle style's anchor is its tilting pivot (the knob at journey_world
## KNOB); a machine's is a fixed point anchor_lift() over its spot. Every
## style stands within REACH every way, inside the circle a solid hand
## control keeps a pip's body out of (core/solid_footprint.gd HAND: 32 cm),
## so a pip working it stands beside it and never hides its pull. A machine
## keeps its east side no further than the plain housing (EAST_SIDE), so a
## mark a world stands beside a lever stays clear.
## A machine eases over PULL_SECONDS; a handle snaps. Either then overshoots
## its stop a little and settles (HANDLE_OVER, MACHINE_OVER) unless the call
## was immediate. Every part's place follows from the shown value and that
## overshoot alone, and no frame allocates.

const LazyScripts = preload("res://services/lazy_scripts.gd")
const Sets = preload("res://content/space/sets.gd")
const SetWorks = preload("res://presentation/kit/pieces/set_works.gd")
## Styles that tilt a handle, and machines that move their own parts.
const HANDLES := ["plain", "brass"]
const Models = preload("res://presentation/kit/models.gd")
const MODEL := "res://assets/models/lever.glb"
const MACHINES := ["winch", "bolt", "lantern"]
const REACH := 0.28
const EAST_SIDE := 0.16
const PULL_SECONDS := 0.45
## A handle's tilt (radians about z): pulled, and let go.
const TILT := 0.6
## How far past its stop a thrown handle swings (radians), and a machine's
## parts run (a share of their whole travel), before settling.
const HANDLE_OVER := 0.12
const MACHINE_OVER := 0.05
## The plain housing's stone.
const HOUSING := Color("728788")
## The handle's knob, the model's "knob" slot (lever_handle in MODEL, its
## origin the pivot): its centre over the pivot and its radius, m.
const KNOB_CENTRE := 0.3969
const KNOB_RADIUS := 0.0877
## Where a bubble's tail lands on each machine (its top on its axis, m over
## its spot), and how far over its anchor that is: the knob's top.
const TOPS := {"winch": 0.63, "bolt": 0.63, "lantern": 0.90}
const KNOB_REACH := KNOB_CENTRE + KNOB_RADIUS
## Winch: drum height and its coil's radius, slack and wound; turns of the crank.
const DRUM_Y := 0.50
const DRUM_X := -0.03
const COIL_SLACK := 0.052
const COIL_WOUND := 0.078
const CRANK_TURNS := 1.5
const LINKS := 7
## Bolt: its centre drawn back and slid home (x, m).
const BOLT_BACK := 0.02
const BOLT_HOME := -0.10
## Lantern: its glass, how bright it burns lit, and the pump handle's tilt
## (radians about z) let go and pulled.
const LANTERN_GLASS := Color("f6d488")
const LANTERN_DARK := Color("6b6252")
const LANTERN_GLOW := 1.4
const PUMP_UP := 0.55
const PUMP_DOWN := -0.25

var _shown := 0.0
var _target := 0.0
## 1 leans a handle as built (pulled over to the right of its own frame), -1
## mirrors it: a selector sets this so its first value's handle leans to the
## same screen side as the first pill of its bubble (kit/pieces/selector.gd).
var mirror := 1.0
## The overshoot past the stop now, in the shown value's units (a handle's
## in radians).
var _over := 0.0
var _crank: Node3D
var _drum: Node3D
var _coil: Node3D
var _links: Array[MeshInstance3D] = []
var _hawse: MeshInstance3D
var _bolt: Node3D
var _glass: MeshInstance3D
var _pump: Node3D
## A space set's model beside the lever (kit/pieces/set_works.gd).
var _works: RefCounted

## A lever in `style` on the spot `at` (parent space) under `parent`, shown let
## go. `options`: "owner" ("p0"/"p1") colours its knob. An unknown style is plain.
static func build(lever_style: String, at: Vector3, parent: Node3D, options: Dictionary = {}) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/lever.gd").new()
	piece._make(lever_style if lever_style in HANDLES + MACHINES else "plain", at, parent, Parts.owner_color(str(options.get("owner", "p0"))))
	if Sets.fits("lever", lever_style):
		var row: Dictionary = Sets.row(lever_style).lever
		piece._works = SetWorks.new(lever_style, row.beside, piece.root)
		if row.get("bare", false):
			for part: Node in piece.anchor.get_children() + piece.root.get_children():
				if part is Node3D and part != piece._works.model: part.visible = false
	return piece

## Shows the lever pulled or let go: eased from here, or at once.
func set_pulled(pulled: bool, immediate: bool = false) -> void:
	var target := 1.0 if pulled else 0.0
	var thrown := target != _target
	_target = target
	if _works != null: _works.set_on(pulled, immediate)
	if thrown or immediate:
		_stop_arrival()
		_over = 0.0
	if immediate or style in HANDLES:
		var was := _shown
		_shown = _target
		if not immediate and was != _shown: _arrive(-HANDLE_OVER if pulled else HANDLE_OVER)
		_pose()

## A handle shown as a selector's switch: over to the pulled side at the
## first value, back for any other (or none).
func set_value(index: int, immediate: bool = false) -> void:
	if style in HANDLES: set_pulled(index == 0, immediate)

## Mirrors a handle's lean (see `mirror`), at once.
func set_mirror(side: float) -> void:
	if side == mirror: return
	mirror = side
	if style in HANDLES: _pose()

func moving() -> bool:
	return _shown != _target or _arriving() or (_works != null and _works.moving())

## Whether what stands beside the lever shows by itself what it moves, so no pipe is drawn.
func shows_link() -> bool:
	return _works != null

func advance(delta: float) -> void:
	if not moving(): return
	if _works != null: _works.advance(delta)
	if _shown != _target:
		_shown = move_toward(_shown, _target, maxf(delta, 0.0) / PULL_SECONDS)
		if _shown == _target: _arrive(MACHINE_OVER if _target > 0.5 else -MACHINE_OVER)
	else:
		_over = _arrival_step(delta)
	_pose()

func anchor_rest() -> Transform3D:
	if style not in HANDLES: return anchor.transform
	return Transform3D(Basis(Vector3.BACK, mirror * (-TILT if _shown >= 0.5 else TILT)), anchor.position)

## How high a machine's anchor stands over its spot (a handle's pivot: 0.2).
func anchor_lift() -> float:
	return float(TOPS[style]) - KNOB_REACH if TOPS.has(style) else 0.2

func moving_parts() -> Array[Node3D]:
	var parts: Array[Node3D] = []
	match style:
		"winch":
			parts.append_array([_drum, _crank])
			for link: MeshInstance3D in _links: parts.append(link)
		"bolt": parts.append(_bolt)
		"lantern": parts.append_array([_glass, _pump])
		_: parts.append(anchor)
	if _works != null: parts.append_array(_works.parts())
	return parts

## A winch's chain leaves the coil wound on its drum, which turns in place about its axle.
func pull_part() -> Node3D:
	return _coil if style == "winch" else null

func pull_line() -> String:
	return "chain" if style == "winch" else "rope"

## How far the shown pose is from let go (0) to pulled (1), for tests.
func shown() -> float:
	return _shown

func _make(lever_style: String, at: Vector3, parent: Node3D, knob: Color) -> void:
	style = lever_style
	_root("Lever_" + lever_style, at, parent)
	# The anchor stands in the parent's own space, so its transform is where
	# the knob is for a bubble laid out there.
	anchor = Node3D.new()
	anchor.name = "LeverAnchor"
	anchor.position = at + Vector3(0, anchor_lift(), 0)
	parent.add_child(anchor)
	match lever_style:
		"winch": _make_winch(knob)
		"bolt": _make_bolt(knob)
		"lantern": _make_lantern(knob)
		_: _make_handle(knob)
	_pose()
	# What throws, turns or slides casts its own shadow, following it.
	for part: Node in anchor.get_children() + [_drum, _crank, _bolt]:
		if part is Node3D: ContactShadows.raised(part)

func _make_handle(knob: Color) -> void:
	var brass := style == "brass"
	Models.still(MODEL, "lever_base", {"housing": Parts.BRASS if brass else HOUSING, "band": Parts.TIMBER if brass else HOUSING, "slit": (Parts.TIMBER if brass else HOUSING).darkened(0.45)}, root)
	Models.moving(MODEL, "lever_handle", {"handle": Parts.CREAM, "knob": knob}, anchor, false)

## One chain link (a flattened ring), cached by the kit like every shape.
static func _link(parent: Node3D) -> MeshInstance3D:
	return Parts.torus(0.0175, 0.0065, Parts.IRON, Vector3.ZERO, parent, 8, 5)

func _make_winch(knob: Color) -> void:
	Parts.box(Vector3(0.36, 0.05, 0.22), Parts.TIMBER, Vector3(DRUM_X, 0.025, 0), root)
	for x: float in [-0.14, 0.11]:
		Parts.box(Vector3(0.05, 0.60, 0.07), Parts.TIMBER_DARK, Vector3(x, 0.30, 0), root)
		Parts.box(Vector3(0.07, 0.03, 0.09), Parts.BRASS, Vector3(x, 0.615, 0), root)
	# Every face stands a centimetre or more off its neighbours' (the dressing
	# lint's coplanar rule): the axle ends inside the east post and the crank.
	Parts.rod(0.016, 0.30, Parts.IRON, Vector3(DRUM_X - 0.005, DRUM_Y, 0), root)
	_drum = Node3D.new()
	_drum.position = Vector3(DRUM_X, DRUM_Y, 0)
	root.add_child(_drum)
	for x: float in [-0.07, 0.07]: Parts.rod(0.085, 0.018, Parts.IRON, Vector3(x, 0, 0), _drum)
	# A brass stud on the east flange shows the drum turning.
	Parts.box(Vector3(0.024, 0.026, 0.026), Parts.BRASS, Vector3(0.095, 0.06, 0), _drum)
	# The chain wound on the drum: a coil of unit radius, scaled across the
	# axle (never along it) as it fills, banded where the turns lie.
	_coil = Node3D.new()
	_drum.add_child(_coil)
	Parts.rod(1.0, 0.11, Parts.IRON_LIGHT, Vector3.ZERO, _coil)
	for index in range(4): Parts.rod(1.07, 0.012, Parts.IRON, Vector3(-0.04 + float(index) * 0.0267, 0, 0), _coil)
	_crank = Node3D.new()
	_crank.position = Vector3(-0.18, DRUM_Y, 0)
	root.add_child(_crank)
	Parts.box(Vector3(0.025, 0.12, 0.03), Parts.IRON, Vector3(0, 0.05, 0), _crank)
	Parts.rod(0.016, 0.04, Parts.IRON, Vector3(-0.02, 0.11, 0), _crank)
	Parts.ball(0.032, knob, Vector3(-0.04, 0.11, 0), _crank)
	# The hawse the chain runs down through, in the sill's front.
	_hawse = _link(root)
	_hawse.position = Vector3(DRUM_X, 0.055, 0.075)
	_hawse.scale = Vector3(1.8, 1.0, 1.8)
	for index in range(LINKS): _links.append(_link(root))

func _make_bolt(knob: Color) -> void:
	Parts.box(Vector3(0.36, 0.44, 0.18), Parts.TIMBER, Vector3(-0.04, 0.22, 0), root)
	Parts.box(Vector3(0.40, 0.03, 0.22), Parts.TIMBER_LIGHT, Vector3(-0.04, 0.455, 0), root)
	for x: float in [-0.14, 0.08]: Parts.box(Vector3(0.03, 0.40, 0.012), Parts.IRON, Vector3(x, 0.22, 0.094), root)
	# Two staples the bolt lies in, west of where its knob travels.
	for x: float in [-0.14, -0.05]:
		for z: float in [-0.045, 0.045]: Parts.box(Vector3(0.025, 0.08, 0.02), Parts.IRON, Vector3(x, 0.50, z), root)
		Parts.box(Vector3(0.025, 0.02, 0.11), Parts.IRON, Vector3(x, 0.545, 0), root)
	Parts.box(Vector3(0.06, 0.10, 0.11), Parts.IRON, Vector3(-0.21, 0.52, 0), root)
	_bolt = Node3D.new()
	_bolt.position = Vector3(BOLT_BACK, 0.51, 0)
	root.add_child(_bolt)
	Parts.rod(0.026, 0.26, Parts.IRON_LIGHT, Vector3.ZERO, _bolt)
	Parts.box(Vector3(0.02, 0.07, 0.02), Parts.IRON, Vector3(0.09, 0.04, 0), _bolt)
	Parts.ball(0.036, knob, Vector3(0.09, 0.085, 0), _bolt)

func _make_lantern(knob: Color) -> void:
	Parts.disc(0.15, 0.07, Parts.STONE, Vector3(0, 0.035, 0), root)
	# The pump: a squat iron barrel on the base, its handle on a pivot.
	Parts.disc(0.07, 0.22, Parts.IRON, Vector3(0.04, 0.18, 0), root)
	Parts.disc(0.085, 0.03, Parts.IRON_LIGHT, Vector3(0.04, 0.305, 0), root)
	_pump = Node3D.new()
	_pump.position = Vector3(0.04, 0.33, 0)
	root.add_child(_pump)
	Parts.box(Vector3(0.20, 0.025, 0.025), Parts.IRON, Vector3(-0.10, 0, 0), _pump)
	Parts.ball(0.03, knob, Vector3(-0.20, 0, 0), _pump)
	# The post and its arm, the lantern hanging east of the post.
	# The post stops inside the arm, so their tops never share a face.
	Parts.box(Vector3(0.05, 0.84, 0.05), Parts.TIMBER_DARK, Vector3(-0.09, 0.46, -0.06), root)
	Parts.box(Vector3(0.24, 0.04, 0.04), Parts.TIMBER, Vector3(0.01, 0.88, -0.06), root)
	Parts.box(Vector3(0.012, 0.08, 0.012), Parts.IRON, Vector3(0.09, 0.82, -0.06), root)
	Parts.disc(0.06, 0.03, Parts.BRASS, Vector3(0.09, 0.765, -0.06), root, 0.035)
	_glass = Parts.box(Vector3(0.085, 0.12, 0.085), LANTERN_DARK, Vector3(0.09, 0.69, -0.06), root)
	Parts.box(Vector3(0.10, 0.02, 0.10), Parts.BRASS, Vector3(0.09, 0.62, -0.06), root)

## Places every moving part for the shown pose.
func _pose() -> void:
	if style in HANDLES:
		anchor.rotation.z = mirror * ((-TILT if _shown >= 0.5 else TILT) + _over)
		return
	var t := smoothstep(0.0, 1.0, _shown) + _over
	if style == "winch":
		var turn := -t * CRANK_TURNS * TAU
		_crank.rotation.x = turn
		_drum.rotation.x = turn
		var coil := lerpf(COIL_SLACK, COIL_WOUND, t)
		_coil.scale = Vector3(1.0, coil, coil)
		# Off the drum's front, down to the hawse: a slack loop let go, taut pulled.
		var from := Vector3(DRUM_X, DRUM_Y - coil * 0.3, coil)
		var to := Vector3(DRUM_X, 0.07, 0.075)
		var bend := (from + to) * 0.5 + Vector3(0, -0.06, 0.13).lerp(Vector3.ZERO, t)
		for index in range(LINKS):
			var s := (float(index) + 0.5) / float(LINKS)
			var at := from.lerp(bend, s).lerp(bend.lerp(to, s), s)
			var along := (bend - from).lerp(to - bend, s).normalized()
			# Square to the run: every other link turned a quarter.
			var axis := Vector3(1, 0, 0) if absf(along.x) < 0.9 else Vector3(0, 1, 0)
			var flat := (axis - along * along.dot(axis)).normalized()
			var across := flat if index % 2 == 0 else along.cross(flat).normalized()
			_links[index].basis = Basis(along * 1.5, across, along.cross(across).normalized())
			_links[index].position = at
	elif style == "lantern":
		_pump.rotation.z = lerpf(PUMP_UP, PUMP_DOWN, t)
		var lit := t >= 0.5
		Parts.Primitives.own_material(_glass).albedo_color = LANTERN_GLASS if lit else LANTERN_DARK
		Parts.glow(_glass, LANTERN_GLASS, LANTERN_GLOW * t if lit else 0.0)
	elif is_instance_valid(_bolt):
		_bolt.position.x = lerpf(BOLT_BACK, BOLT_HOME, t)
