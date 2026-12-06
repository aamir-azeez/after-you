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
## A ladder that is let down by something (the well's winch, which hangs it
## from its drum) shows itself from its head down with set_amount; every other
## ladder always stands.
## Presentation only.
const Models = preload("res://presentation/kit/models.gd")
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
const COLORS := {"wood": Color("9b7653"), "wood_dark": Color("5f4a38"), "wood_light": Color("b99a72")}

## {node, at}: every rung and rail tile, `at` how far from its head the part
## stands, 0 to 1 over the slope (a tile counts by its head end).
var _parts: Array[Dictionary] = []
## A pull-up ladder's bundle at its head, shown while it is pulled up.
var _rolled: Node3D

## A ladder on a stair (its plan rect in metres as a Rect2, its foot and head
## heights in metres, along x when `along_x`, rising toward + when `rising`)
## under `parent`; the rails run `overrun` m past the head (a ladder hung from a
## drum stands no higher than it).
static func build(rect: Rect2, foot: float, head: float, along_x: bool, rising: bool, parent: Node3D, overrun: float = OVERRUN, edge_to_edge: bool = false, pull_up: bool = false) -> RefCounted:
	var piece: RefCounted = load("res://presentation/kit/pieces/ladder.gd").new()
	piece._make(rect, foot, head, along_x, rising, parent, overrun, edge_to_edge, pull_up)
	return piece

## A pull-up ladder rolled up at its head (`pulled`) or let down along its stair.
func set_pulled(pulled: bool, _immediate: bool = false) -> void:
	if _rolled == null: return
	set_amount(0.0 if pulled else 1.0)
	_rolled.visible = pulled

## Lets the ladder down to `amount` (0 to 1) from its head: 0 nothing shows,
## 1 all of it.
func set_amount(amount: float) -> void:
	for part: Dictionary in _parts:
		(part.node as Node3D).visible = amount > 0.0 and float(part.at) <= amount + 0.0001

## Every rail tile and rung: a ladder let down shows and hides them one by one
## (set_amount), so the static fold keeps each whole.
func moving_parts() -> Array[Node3D]:
	var parts: Array[Node3D] = []
	for part: Dictionary in _parts: parts.append(part.node as Node3D)
	if _rolled != null: parts.append(_rolled)
	return parts

func _make(rect: Rect2, foot: float, head: float, along_x: bool, rising: bool, parent: Node3D, overrun: float, edge_to_edge: bool, pull_up: bool) -> void:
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
			_parts.append({"node": rail, "at": clampf(1.0 - (from + tile) / length, 0.0, 1.0)})
	var count := maxi(3, int(round(length / RUNG_GAP)))
	for index in range(count):
		var along := (float(index) + 0.5) / float(count)
		var rung := Models.still(MODEL, "ladder_rung", COLORS, root, false)
		rung.transform = Transform3D(frame.scaled_local(Vector3(half * 2.0 + RAIL_WIDTH, 1.0, 1.0)), bottom + slope * (along * length) - Vector3(0, 0.03, 0))
		_parts.append({"node": rung, "at": 1.0 - along})
	if pull_up:
		# Rolled up it is a bundle lying across the head, on the rails' top, held by two ropes.
		_rolled = Node3D.new()
		_rolled.name = "Rolled"
		_rolled.visible = false
		root.add_child(_rolled)
		var at := top + Vector3(0, 0.1, 0)
		var roll := Parts.rod(0.09, half * 2.0 + RAIL_WIDTH, COLORS.wood_light, at, _rolled)
		if along_x: roll.rotation = Vector3(PI / 2.0, 0, 0)
		for edge: float in [-1.0, 1.0]:
			var tie := Parts.torus(0.095, 0.015, COLORS.wood_dark, at + frame.x * half * edge * 0.8, _rolled)
			tie.rotation = Vector3(PI / 2.0, 0, 0) if along_x else Vector3(0, 0, PI / 2.0)
		# Until the world shows who stands at its foot, nobody does: it starts pulled up.
		set_pulled(true)
