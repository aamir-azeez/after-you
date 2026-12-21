extends "res://presentation/kit/pieces/piece.gd"
## World kit: the ladder, the one look for every climb that needs both hands
## (a stair with "hands": true that is not one way: the Falls' island and
## west ladders, the Wishing Well's well ladder; core/physical/carried_items.gd:
## a pip that steps on carrying something drops it, so nothing is ever carried
## up one). Two wooden rails with rounded rungs between them, modelled in
## Blender (tools/blender/models/ladder.py: a metre of rail and a metre of
## rung), laid along the stair's own slope and sized from the level: the rail
## is tiled foot to head (and a little past it, as a real ladder stands over
## its top), a rung every RUNG_GAP, the rungs as wide as the stair allows.
## So a level writes nothing: the stair's rect and heights are all it needs.
##
## A plank crossing that needs both hands (a leap, a "hands" bridge that is not
## a rope bridge or a hop row) gets the same ladder laid flat across its gap as
## its deck (kit/pieces/deck.gd "ladder"), and a one way "hands" stair (a pull-up
## ladder) the same ladder rolled into a bundle at its head while nobody is at
## its foot (set_pulled), so every both-hands crossing reads the same way: the
## dressing's "leap" slot (content/dressing/prop_styles.gd) picks it by default.
##
## A pull-up ladder unrolls smoothly from its bundle (set_pulled, advance) and rolls back
## up. With `plate` (the dressing's "ladder_pull" slot, style "plate") it is let down by a
## pressure plate on the landing at its foot, joined to the roller at the head by one
## straight cord; the plate is only the look of the rule (a pip at the foot or on the
## ladder lets it down, new_pieces.gd), it feeds nothing back.
##
## A ladder that is let down by something (the well's winch, which hangs it
## from its drum) shows itself from its head down with set_amount; every other
## ladder always stands.
## Presentation only.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Models = preload("res://presentation/kit/models.gd")
const Pad = preload("res://presentation/kit/pieces/pad.gd")
const MODEL := "res://assets/models/ladder.glb"
const STYLE := "timber"
## One rung every this far along the slope (m).
const RUNG_GAP := 0.32
## The rails run this far past the head (m), so the top stands over the upper floor's edge.
const OVERRUN := 0.4
## A ladder laid flat as a walkway (kit/pieces/deck.gd "ladder") sits this far under the
## walk (m), so the rails' tops are level with it.
const LAID_DROP := 0.1
## The rails stand this far in from the stair's long edges (m) at the most, and no closer
## than MIN_HALF to the middle: half the ladder's width is clamped to these.
const MAX_HALF := 0.4
const MIN_HALF := 0.2
const EDGE_IN := 0.04
## The rung model is a metre long and its pegs end flush with the rails' outer faces:
## the rung is scaled to the rails' spacing plus the rail's width.
const RAIL_WIDTH := 0.07
## The plate at a pull-up ladder's foot: how far along the climb and across it (m), and its gap from the foot.
const PLATE_RUN := 0.76
const PLATE_ACROSS := 0.95
const PLATE_GAP := 0.06
## The brass eyes the cord ties to: their size, how far along the plate from the ladder's end the lower one
## stands and how high over the floor (m), on the plate's rim.
const EYE := 0.045
const EYE_ALONG := 0.1
const EYE_HEIGHT := 0.14
## The roller the bundle winds on: its thickness, how far it stands past the rails and how far
## the brackets that hold it stand in from the rails' outer faces (m).
const AXLE_RADIUS := 0.03
const AXLE_OVER := 0.08
## The cord runs along this side of the ladder (+1 or -1 across it).
const CORD_SIDE := 1.0
## How long the unrolling and the rolling up take (s), the bundle's smallest share of its size, and how far
## below the front a rung grows to full size (m).
const UNROLL_SECONDS := 1.0
const ROLL_UP_SECONDS := 0.7
const ROLL_MIN := 0.0
const RUNG_POP := 0.12
const COLORS := {"wood": Color("9b7653"), "wood_dark": Color("5f4a38"), "wood_light": Color("b99a72")}

## {node, at}: every rung and rail tile, `at` how far from its head the part
## stands, 0 to 1 over the slope (a tile counts by its head end).
var _parts: Array[Dictionary] = []
## A pull-up ladder's bundle at its head, shown while it is pulled up (its root sits on the roller).
var _rolled: Node3D
## A pull-up ladder unrolls: how much of it is let down (0 rolled, 1 down) and where it is going.
var _smooth := false
var _amount := 0.0
var _goal := 0.0
## The slope's geometry for the unrolling: its length, the rails' length past the head, the bundle's turn.
var _slope := Vector3.ZERO
var _length := 0.0
var _total := 0.0
var _overrun_len := 0.0
var _along_x := false
## The pressure plate at the foot (kit/pieces/pad.gd), when the ladder has one.
var _plate: RefCounted

## A ladder on a stair (its plan rect in metres as a Rect2, its foot and head
## heights in metres, along x when `along_x`, rising toward + when `rising`)
## under `parent`; the rails run `overrun` m past the head (a ladder hung from a
## drum stands no higher than it).
static func build(rect: Rect2, foot: float, head: float, along_x: bool, rising: bool, parent: Node3D, overrun: float = OVERRUN, edge_to_edge: bool = false, pull_up: bool = false, plate: bool = false) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/ladder.gd").new()
	piece._make(rect, foot, head, along_x, rising, parent, overrun, edge_to_edge, pull_up, plate)
	return piece

## A pull-up ladder rolled up at its head (`pulled`) or let down along its stair: it unrolls
## and rolls back up over a second, and its plate (if any) is down while it hangs. An
## immediate call (a seek, a retry) or reduced motion snaps.
func set_pulled(pulled: bool, immediate: bool = false) -> void:
	if _rolled == null: return
	_goal = 0.0 if pulled else 1.0
	if _plate != null:
		_plate.reduced_motion = reduced_motion
		_plate.set_held(not pulled, immediate or reduced_motion)
	if immediate or reduced_motion:
		_amount = _goal
		_unroll()

## How much of a pull-up ladder is let down now (0 rolled up, 1 all down).
func unrolled() -> float:
	return _amount

## The plate at the foot, or null.
func plate() -> RefCounted:
	return _plate

func moving() -> bool:
	return (_smooth and not is_equal_approx(_amount, _goal)) or (_plate != null and _plate.moving())

func advance(delta: float) -> void:
	if _smooth and not is_equal_approx(_amount, _goal):
		_amount = move_toward(_amount, _goal, maxf(delta, 0.0) / (UNROLL_SECONDS if _goal > _amount else ROLL_UP_SECONDS))
		_unroll()
	if _plate != null and _plate.moving(): _plate.advance(delta)

## Draws the ladder `_amount` let down: the front eases out of the bundle, each rail tile
## grows from its upper end, each rung grows as the front passes it, the bundle shrinks.
func _unroll() -> void:
	var eased := _amount * _amount * (3.0 - 2.0 * _amount)
	var reach := eased * _length
	# The rails' length let out from their top end (the part past the head comes out first).
	var out := reach + _overrun_len * minf(1.0, reach / maxf(_overrun_len, 0.001))
	for part: Dictionary in _parts:
		var node := part.node as Node3D
		var full: Transform3D = part.full
		if part.has("tile"):
			var tile := float(part.tile)
			var seen := clampf(out - float(part.u), 0.0, tile)
			node.visible = seen > 0.001
			if node.visible: node.transform = Transform3D(full.basis.scaled_local(Vector3(1, 1, seen / tile)), full.origin + _slope * (tile - seen) * 0.5)
		else:
			var grown := clampf((out - float(part.u)) / RUNG_POP, 0.0, 1.0)
			node.visible = grown > 0.0
			if node.visible: node.transform = Transform3D(full.basis.scaled_local(Vector3(1, grown, grown)), full.origin)
	_rolled.visible = _amount < 1.0
	var share := maxf(ROLL_MIN + (1.0 - ROLL_MIN) * sqrt(1.0 - eased), 0.001)
	_rolled.scale = Vector3(share, share, 1.0) if _along_x else Vector3(1.0, share, share)

## Lets the ladder down to `amount` (0 to 1) from its head: 0 nothing shows,
## 1 all of it.
func set_amount(amount: float) -> void:
	for part: Dictionary in _parts:
		(part.node as Node3D).visible = amount > 0.0 and float(part.at) <= amount + 0.0001

## Every rail tile and rung: a ladder let down shows and hides them one by one
## (set_amount), so the static fold keeps each whole. A pull-up ladder adds its
## bundle and its plate's moving parts.
func moving_parts() -> Array[Node3D]:
	var parts: Array[Node3D] = []
	for part: Dictionary in _parts: parts.append(part.node as Node3D)
	if _rolled != null: parts.append(_rolled)
	if _plate != null: parts.append_array(_plate.moving_parts())
	return parts

func _make(rect: Rect2, foot: float, head: float, along_x: bool, rising: bool, parent: Node3D, overrun: float, edge_to_edge: bool, pull_up: bool, plate: bool) -> void:
	style = STYLE
	var low := minf(foot, head)
	var high := maxf(foot, head)
	_root("Ladder", Vector3(rect.get_center().x, low, rect.get_center().y), parent, false)
	anchor = root
	var run := rect.size.x if along_x else rect.size.y
	var across := rect.size.y if along_x else rect.size.x
	var sign := 1.0 if rising else -1.0
	var bottom := Vector3(-sign * run * 0.5, 0.07, 0) if along_x else Vector3(0, 0.07, -sign * run * 0.5)
	var top := Vector3(sign * run * 0.5, high - low + 0.07, 0) if along_x else Vector3(0, high - low + 0.07, sign * run * 0.5)
	var slope := (top - bottom).normalized()
	var length := (top - bottom).length()
	# A laid walkway (edge_to_edge) is as wide as the crossing, its rails' outer faces on its edges.
	var half := across * 0.5 - RAIL_WIDTH * 0.5 if edge_to_edge else clampf(across * 0.5 - EDGE_IN, MIN_HALF, MAX_HALF)
	# The frame whose z runs along the slope and x across it.
	var frame := Basis.looking_at(slope, Vector3.UP)
	var side := frame.x * half
	var total := length + overrun
	var tiles := maxi(1, int(round(total)))
	var tile := total / float(tiles)
	for edge: float in [-1.0, 1.0]:
		for index in range(tiles):
			var from := float(index) * tile
			var rail := Models.still(MODEL, "ladder_rail", COLORS, root, false)
			rail.transform = Transform3D(frame.scaled_local(Vector3(1.0, 1.0, tile)), bottom + slope * (from + tile * 0.5) + side * edge)
			# `u`: how far its upper end is from the rails' top end, `tile` its length (the unrolling).
			_parts.append({"node": rail, "at": clampf(1.0 - (from + tile) / length, 0.0, 1.0), "tile": tile, "u": total - (from + tile), "full": rail.transform})
	var count := maxi(3, int(round(length / RUNG_GAP)))
	for index in range(count):
		var along := (float(index) + 0.5) / float(count)
		var rung := Models.still(MODEL, "ladder_rung", COLORS, root, false)
		rung.transform = Transform3D(frame.scaled_local(Vector3(half * 2.0 + RAIL_WIDTH, 1.0, 1.0)), bottom + slope * (along * length) - Vector3(0, 0.03, 0))
		_parts.append({"node": rung, "at": 1.0 - along, "u": total - along * length, "full": rung.transform})
	if pull_up:
		_smooth = true
		_along_x = along_x
		_slope = slope
		_length = length
		_total = total
		_overrun_len = overrun
		# Rolled up it is a bundle lying across the head, on the rails' top, wound on a roller.
		_rolled = Node3D.new()
		_rolled.name = "Rolled"
		_rolled.visible = false
		var at := top + Vector3(0, 0.1, 0)
		_rolled.position = at
		root.add_child(_rolled)
		var roll := Parts.rod(0.09, half * 2.0 + RAIL_WIDTH, COLORS.wood_light, Vector3.ZERO, _rolled)
		if along_x: roll.rotation = Vector3(PI / 2.0, 0, 0)
		for edge: float in [-1.0, 1.0]:
			var tie := Parts.torus(0.095, 0.015, COLORS.wood_dark, frame.x * half * edge * 0.8, _rolled)
			tie.rotation = Vector3(PI / 2.0, 0, 0) if along_x else Vector3(0, 0, PI / 2.0)
		if plate: _make_plate(frame.x * CORD_SIDE, half, bottom, top, sign, along_x, high - low)
		# Until the world shows who stands at its foot, nobody does: it starts pulled up.
		set_pulled(true, true)

## The pressure plate on the landing at the foot, the roller the bundle winds on (an axle on
## two brackets that stand on the upper floor), and the one cord from an eye on the plate's rim to
## the roller's end, tied to a brass eye at each. `across` is the horizontal unit across
## the ladder on the cord's side.
func _make_plate(across: Vector3, half: float, bottom: Vector3, top: Vector3, sign: float, along_x: bool, rise: float) -> void:
	var lay := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	# Away from the ladder, along the climb.
	var out := lay * -sign
	var foot_at := Vector3(bottom.x, 0, bottom.z)
	var size := Vector2(PLATE_RUN, PLATE_ACROSS) if along_x else Vector2(PLATE_ACROSS, PLATE_RUN)
	_plate = Pad.build("board", foot_at + out * (PLATE_RUN * 0.5 + PLATE_GAP), PLATE_ACROSS * 0.5, root, {"owner": "", "size": size})
	var reach := half + RAIL_WIDTH * 0.5 + AXLE_OVER
	var axle_at := top + Vector3(0, 0.1, 0)
	var axle := Parts.rod(AXLE_RADIUS, reach * 2.0, Parts.IRON, axle_at, root)
	if along_x: axle.rotation = Vector3(PI / 2.0, 0, 0)
	# Two short brackets on the upper floor, just outside the rails, hold the axle's ends.
	var bracket_at := Vector3(top.x, rise, top.z) + lay * sign * 0.04
	var upper := top.y + 0.1 - AXLE_RADIUS - rise
	var wide := Vector3(0.09, upper, 0.06) if along_x else Vector3(0.06, upper, 0.09)
	for edge: float in [-1.0, 1.0]:
		Parts.box(wide, Parts.TIMBER_DARK, bracket_at + across * edge * (reach - 0.035) + Vector3(0, upper * 0.5, 0), root)
	# The cord leaves an eye on the plate's rim at its ladder end and runs straight to the axle's end,
	# the same distance outside the rails all the way.
	var from := foot_at + out * EYE_ALONG + across * reach + Vector3(0, EYE_HEIGHT, 0)
	var to := axle_at + across * reach
	Parts.ball(EYE, Parts.BRASS, from, root)
	Parts.ball(EYE, Parts.BRASS, to, root)
	Parts.Primitives.bar_between(from, to, Pad.ROPE_WIDTH, Parts.Primitives.shared_material(Pad.ROPE_COLOR), root)
