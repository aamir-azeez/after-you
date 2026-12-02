extends "res://presentation/kit/pieces/piece.gd"
## World kit: a pull-up rope ladder (rules 20's rope_ladder block: a stair
## with "one_way": "up"), in one of its styles (content/dressing/
## prop_styles.gd "ladder"; piece_styles.gd picks which, by the stair's id).
##
##   "rope": two side ropes and timber rungs along the stair's slope, from
##       its foot up to two iron hooks on its head. While no pip is near its
##       foot it is pulled up: rolled into a bundle on the hooks at the head,
##       so a pip at the top sees it cannot come down that way.
##   "wheel": the wheel ride (rules 20's wheel_ride): a big timber wheel under
##       the stair, its rim running from the foot round to the head, and the
##       paddle boards that circle on it, the top run lying along the stair
##       where the pip stands and rides up (hand rails along both sides). The
##       hub and spokes turn and the boards circle while the stair is open
##       (set_turning) and stand still otherwise; it only ever turns upward,
##       so nobody rides it down.
##
## Hung or rolled is presentation only (set_pulled), shown from where the
## pips stand; the rule itself (no step down it) is the simulation's.
const STYLES := ["rope", "wheel"]
## The paddle boards circle this fast (m/s) while open; the spokes turn with them.
const BELT_SPEED := 0.7
## The wheel's hub hangs this far under the stair's middle (m), the paddle
## boards stand this far apart along the loop (m), the rim is cut into this
## many bars and the hub has this many spokes each side.
const HUB_DEPTH := 0.95
## The wheel's pit in the higher floor it runs under: a stone-lined slot round
## the wheel's turning, PIT_GAP all round its rim (m), the axle ending on
## stone bearing blocks BEARING_GAP either side of its ends.
const PIT_GAP := 0.14
const BEARING_GAP := 0.12
const AXLE_EXTRA := 0.2
const WALL := 0.1
const SLAB := 0.2
const BOARD_GAP := 0.42
const RIM_BARS := 18
const SPOKES := 6
const ROPE := Color("c9b48a")
const RUNG := Color("9b7653")
const RUNGS := 8
## The posts the head's beam hangs from stand this high over the upper floor (m).
const POST_HEIGHT := 0.55

var _hung: Node3D
var _rolled: Node3D
var _wheel: Node3D
var _turning := false
## The wheel's paddle boards ride a loop: the stair's slope (foot to head), then
## round the lower rim; _loop holds its numbers in the wheel's frame (x along
## the stair, y up) and _phase how far the boards have gone round.
var _belt: Node3D
var _boards: Array[Node3D] = []
var _loop: Dictionary = {}
var _phase := 0.0
## How fast the boards go round, m a second along the slope.
var _speed := BELT_SPEED

## A ladder in `style` on `stair` (its plan rect in metres as a Rect2, its
## foot and head heights in metres, along x when `along_x`, rising toward +
## when `rising`) under `parent`, hung.
static func build(ladder_style: String, rect: Rect2, foot: float, head: float, along_x: bool, rising: bool, parent: Node3D) -> RefCounted:
	var piece: RefCounted = load("res://presentation/kit/pieces/rope_ladder.gd").new()
	piece._make(ladder_style if ladder_style in STYLES else "rope", rect, foot, head, along_x, rising, parent)
	return piece

## Pulled up (rolled at the head) or let down (hung along the stair).
func set_pulled(pulled: bool, _immediate: bool = false) -> void:
	if _wheel != null: return
	_hung.visible = not pulled
	_rolled.visible = pulled

## A wheel ride turns while its stair is open.
func set_turning(on: bool) -> void:
	_turning = on and _wheel != null

## The boards go up the slope as fast as the stair carries a pip standing on
## it: `cm_a_tick` along the plan (PiecesRules.WHEEL_CARRY_CM), 30 ticks a second.
func carry(cm_a_tick: float) -> void:
	if _wheel == null or cm_a_tick <= 0.0: return
	_speed = cm_a_tick * 30.0 / 100.0 * float(_loop.length) / maxf(float(_loop.run), 0.01)

func moving() -> bool:
	return _turning

func advance(delta: float) -> void:
	if not _turning: return
	_phase += maxf(delta, 0.0) * _speed
	_wheel.rotate_object_local(Vector3.FORWARD, maxf(delta, 0.0) * _speed / float(_loop.radius))
	_lay_boards()

func moving_parts() -> Array[Node3D]:
	return [_wheel, _belt] if _wheel != null else [_hung, _rolled]

func _make(ladder_style: String, rect: Rect2, foot: float, head: float, along_x: bool, rising: bool, parent: Node3D) -> void:
	style = ladder_style
	var center := Vector3(rect.get_center().x, foot, rect.get_center().y)
	_root("RopeLadder_" + ladder_style, center, parent, false)
	anchor = root
	var run := rect.size.x if along_x else rect.size.y
	var across := rect.size.y if along_x else rect.size.x
	var sign := 1.0 if rising else -1.0
	var bottom := Vector3(-sign * run * 0.5, 0.02, 0) if along_x else Vector3(0, 0.02, -sign * run * 0.5)
	var top := Vector3(sign * run * 0.5, head - foot + 0.02, 0) if along_x else Vector3(0, head - foot + 0.02, sign * run * 0.5)
	var side := Vector3(0, 0, across * 0.32) if along_x else Vector3(across * 0.32, 0, 0)
	if ladder_style == "wheel":
		_make_wheel(bottom, top, side, along_x)
		return
	_hung = Node3D.new()
	_hung.name = "Hung"
	root.add_child(_hung)
	for edge: float in [-1.0, 1.0]: _bar(bottom + side * edge, top + side * edge, 0.022, ROPE, _hung)
	for index in range(RUNGS):
		var at := bottom.lerp(top, (float(index) + 0.5) / float(RUNGS))
		_bar(at - side * 1.1, at + side * 1.1, 0.03, RUNG, _hung)
	for edge: float in [-1.0, 1.0]: Parts.box(Vector3(0.04, 0.08, 0.04), Parts.IRON, top + side * edge + Vector3(0, 0.03, 0), root)
	# It hangs from the higher floor's edge: two short posts on that floor and a
	# beam across them, a rope from the beam to each side rope's hook.
	var onward := Vector3(sign, 0, 0) if along_x else Vector3(0, 0, sign)
	var beam_at := top + onward * 0.12 + Vector3(0, POST_HEIGHT, 0)
	for edge: float in [-1.0, 1.0]:
		var post := top + onward * 0.12 + side * edge * 1.35
		Parts.box(Vector3(0.06, POST_HEIGHT, 0.06), Parts.TIMBER, post + Vector3(0, POST_HEIGHT * 0.5 - 0.02, 0), root)
		_bar(top + side * edge + Vector3(0, 0.06, 0), beam_at + side * edge, 0.02, ROPE, root)
	_bar(beam_at - side * 1.4, beam_at + side * 1.4, 0.05, Parts.TIMBER_DARK, root)
	_rolled = Node3D.new()
	_rolled.name = "Rolled"
	_rolled.visible = false
	root.add_child(_rolled)
	var roll := Parts.rod(0.09, across * 0.8, RUNG, top + Vector3(0, 0.1, 0), _rolled)
	if along_x: roll.rotation = Vector3(PI / 2.0, 0, 0)
	for edge: float in [-1.0, 1.0]: Parts.torus(0.095, 0.015, ROPE, top + Vector3(0, 0.1, 0) + side * edge * 0.8, _rolled).rotation = Vector3(PI / 2.0, 0, 0) if along_x else Vector3(0, 0, PI / 2.0)

## The wheel's numbers (m) for a stair `run` long (plan) rising `rise`, `across`
## wide: the rim's radius, the hub's place from the foot (along the run, up),
## the wheel's width between its rims, and the axle's half length.
static func wheel_numbers(run: float, rise: float, across: float) -> Dictionary:
	var chord := Vector2(run, rise)
	var normal := Vector2(-chord.y, chord.x).normalized()
	var hub := chord * 0.5 - normal * HUB_DEPTH
	var width := across * 0.8
	return {"radius": hub.length(), "hub": hub, "width": width, "axle": (width + AXLE_EXTRA) * 0.5}

## The pit (cm, [x0, z0, x1, z1]) a carrying stair's wheel turns in under the
## floor at its head: from a hand's breadth short of the head's edge on, past
## the rim along the run (PIT_GAP, then the stone lining) and past the axle ends
## across it (BEARING_GAP, then the lining). The pool's rock block is cut away
## there (kit/gorge.gd). `drawn` is the stair's drawn rect (cm).
## [] for a stair that is not drawn as a wheel.
static func pit_cm(stair: Dictionary, drawn: Array) -> Array:
	if not stair.has("carry_cm"): return []
	var along_x: bool = str(stair.axis) == "x"
	var axis := 0 if along_x else 1
	var rising := int(stair.to_height_cm) >= int(stair.from_height_cm)
	var low := float(drawn[axis]) / 100.0
	var high := float(drawn[axis + 2]) / 100.0
	var numbers := wheel_numbers(high - low, absf(float(stair.to_height_cm - stair.from_height_cm)) / 100.0, (float(drawn[3 - axis]) - float(drawn[1 - axis])) / 100.0)
	# Forward is toward the head: +axis when it rises that way, else -axis.
	var sign := 1.0 if rising else -1.0
	var foot := low if rising else high
	var head := high if rising else low
	# Out past the stone lining (its outer faces stand WALL beyond the gap, and the cut a little further, so no face lies in another's plane).
	var reach := foot + sign * (float(numbers.hub.x) + float(numbers.radius) + PIT_GAP + WALL + 0.02)
	var middle := (float(drawn[1 - axis]) + float(drawn[3 - axis])) * 0.005
	var half := float(numbers.axle) + BEARING_GAP + WALL + 0.02
	# From a hand's breadth short of the head, so no sliver of the floor's edge stands before it.
	var start := head - sign * 0.06
	var along := [minf(start, reach), maxf(start, reach)]
	var across := [middle - half, middle + half]
	var rect := [along[0], across[0], along[1], across[1]] if along_x else [across[0], along[0], across[1], along[1]]
	return rect.map(func(value: float) -> int: return roundi(value * 100.0))

## The wheel ride: its frame has x along the stair toward its head, y up and z
## across. The hub hangs HUB_DEPTH under the stair's middle and the rim passes
## through the foot and the head, so the paddle boards that run along the
## stair (the belt's top) are what the pip stands on, and the boards come back
## down round the lower rim. The rim, rails and posts are still (folded with
## the scenery); the hub with its spokes turns and the boards circle.
func _make_wheel(bottom: Vector3, top: Vector3, side: Vector3, _along_x: bool) -> void:
	var run := top - bottom
	var forward := Vector3(run.x, 0, run.z).normalized()
	var width := side.length() / 0.32 * 0.8
	var frame := Basis(forward, Vector3.UP, forward.cross(Vector3.UP))
	var chord := Vector2(Vector2(run.x, run.z).length(), run.y)
	var normal := Vector2(-chord.y, chord.x).normalized()
	var hub2 := chord * 0.5 - normal * HUB_DEPTH
	var radius := hub2.length()
	var hub := (bottom + top) * 0.5 + frame * Vector3(-normal.x * HUB_DEPTH, -normal.y * HUB_DEPTH, 0)
	var foot_a := atan2(-hub2.y, -hub2.x)
	var head_a := atan2(chord.y - hub2.y, chord.x - hub2.x)
	var sweep := head_a - (foot_a - TAU)
	_loop = {"foot": -hub2, "head": chord - hub2, "radius": radius, "head_angle": head_a, "sweep": sweep, "length": chord.length(), "run": chord.x}
	var origin := Node3D.new()
	origin.name = "RideFrame"
	origin.transform = Transform3D(frame, hub)
	root.add_child(origin)
	# The posts stop 1.5 cm under each rail (the rail's bottom dips with the slope),
	# so no two parts in the same side plane share a face.
	var post_top := 0.34 - 0.0225 - 0.015 - 0.025 * absf(chord.y / maxf(chord.x, 0.01))
	# The still lower rim, a bar each side, and the rails along the stair.
	for edge: float in [-1.0, 1.0]:
		var z := edge * width * 0.5
		for index in range(RIM_BARS):
			var a0 := head_a - sweep * float(index) / float(RIM_BARS)
			var a1 := head_a - sweep * float(index + 1) / float(RIM_BARS)
			var p0 := Vector3(cos(a0), sin(a0), 0) * radius + Vector3(0, 0, z)
			var p1 := Vector3(cos(a1), sin(a1), 0) * radius + Vector3(0, 0, z)
			_bar_in(p0, p1, 0.07, Parts.TIMBER_DARK, origin)
		var foot_p := Vector3(_loop.foot.x, _loop.foot.y, z)
		var head_p := Vector3(_loop.head.x, _loop.head.y, z)
		_bar_in(foot_p + Vector3(0, 0.34, 0), head_p + Vector3(0, 0.34, 0), 0.045, Parts.TIMBER, origin)
		for t: float in [0.0, 0.5, 1.0]:
			Parts.box(Vector3(0.05, post_top + 0.01, 0.05), Parts.TIMBER_DARK, foot_p.lerp(head_p, t) + Vector3(0, (post_top - 0.01) * 0.5, 0), origin)
	# The turning hub with its axle and spokes.
	_wheel = Node3D.new()
	_wheel.name = "RideWheel"
	origin.add_child(_wheel)
	Parts.rod(0.07, width + 0.2, Parts.IRON, Vector3.ZERO, _wheel).rotation = Vector3(PI / 2.0, 0, 0)
	for index in range(SPOKES):
		var turn := TAU * float(index) / float(SPOKES)
		for edge: float in [-1.0, 1.0]:
			# Set 6.25 cm in from the rails: rail half (2.25) + 1.5 cm gap + spoke half (2.5).
			var spoke := Parts.box(Vector3(radius * 0.92, 0.05, 0.05), Parts.TIMBER_DARK, Vector3(cos(turn), sin(turn), 0) * radius * 0.46 + Vector3(0, 0, edge * (width * 0.5 - 0.0625)), _wheel)
			spoke.rotation.z = turn
	_belt = Node3D.new()
	_belt.name = "RideBoards"
	origin.add_child(_belt)
	var length := float(_loop.length) + radius * sweep
	var count := maxi(int(round(length / BOARD_GAP)), 4)
	_loop.gap = length / float(count)
	for index in range(count):
		_boards.append(Parts.box(Vector3(0.3, 0.05, width), Parts.TIMBER_LIGHT.darkened(0.05 * float(index % 2)), Vector3.ZERO, _belt))
	_lay_boards()
	_hung = _wheel
	_rolled = _wheel
	_make_pit(origin, chord - hub2, radius, width)

## The pit the wheel turns in under the higher floor (frame as _make_wheel's):
## a stone-lined slot PIT_GAP clear of the rim all round, a side wall each side,
## a back wall and a floor, up to the floor's slab; the axle ends rest on a
## stone bearing block jutting from each side wall. The world cuts the floor's
## rock and the water walls away from the same rectangle (pit_cm).
func _make_pit(origin: Node3D, head: Vector2, radius: float, width: float) -> void:
	var axle := (width + AXLE_EXTRA) * 0.5
	var inner := axle + BEARING_GAP
	var far := radius + PIT_GAP
	var top := head.y - 0.02 - SLAB + 0.01
	var bottom := -far - WALL
	var near := head.x + 0.03
	var tall := top - bottom
	var long := far + WALL - near
	var liner := Parts.STONE.darkened(0.3)
	var pit := Node3D.new()
	pit.name = "WheelPit"
	origin.add_child(pit)
	for edge: float in [-1.0, 1.0]:
		Parts.box(Vector3(long, tall, WALL), liner, Vector3(near + long * 0.5, bottom + tall * 0.5, edge * (inner + WALL * 0.5)), pit)
		# The bearing block under the axle's end, jutting from the side wall.
		var block := inner - axle + 0.06
		Parts.box(Vector3(0.34, 0.3, block), Parts.STONE, Vector3(0, -0.035 - 0.15, edge * (inner - block * 0.5)), pit)
	Parts.box(Vector3(WALL, tall, (inner + WALL) * 2.0), liner, Vector3(far + WALL * 0.5, bottom + tall * 0.5, 0), pit)
	Parts.box(Vector3(long, WALL, inner * 2.0), liner, Vector3(near + long * 0.5, bottom + WALL * 0.5, 0), pit)

## Puts each paddle board where the belt has it: along the stair's slope while
## it is on the top run, then round the lower rim back to the foot.
func _lay_boards() -> void:
	var length := float(_loop.length)
	var round_trip := length + float(_loop.radius) * float(_loop.sweep)
	var slope := atan2(float(_loop.head.y) - float(_loop.foot.y), float(_loop.head.x) - float(_loop.foot.x))
	for index in range(_boards.size()):
		var s := fposmod(float(index) * float(_loop.gap) + _phase, round_trip)
		var board := _boards[index]
		if s < length:
			var at: Vector2 = (_loop.foot as Vector2).lerp(_loop.head as Vector2, s / length)
			board.position = Vector3(at.x, at.y - 0.025, 0)
			board.rotation = Vector3(0, 0, slope)
		else:
			var angle := float(_loop.head_angle) - (s - length) / float(_loop.radius)
			board.position = Vector3(cos(angle), sin(angle), 0) * float(_loop.radius)
			board.rotation = Vector3(0, 0, angle - PI / 2.0)

## A box from `from` to `to` in a frame (z across), `thick` square.
static func _bar_in(from: Vector3, to: Vector3, thick: float, color: Color, parent: Node3D) -> void:
	var line := to - from
	var bar := Parts.box(Vector3(line.length() + thick * 0.5, thick, thick), color, (from + to) * 0.5, parent)
	bar.rotation.z = atan2(line.y, line.x)

## A box from `from` to `to`, `thick` square.
static func _bar(from: Vector3, to: Vector3, thick: float, color: Color, parent: Node3D) -> void:
	var line := to - from
	var bar := Parts.box(Vector3(thick, thick, line.length()), color, (from + to) * 0.5, parent)
	if line.length() > 0.001: bar.basis = Basis.looking_at(line.normalized(), Vector3.UP if absf(line.normalized().y) < 0.99 else Vector3.RIGHT)
