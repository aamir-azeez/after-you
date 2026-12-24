extends "res://presentation/kit/pieces/piece.gd"
## World kit: a crossing's deck that is a table folded up flat against the higher floor's side (a space set's "fold",
## content/space/sets.gd). Opening, it drops onto its two struts with a clap and settles; shut, it folds back up.
## Shut, the struts are tucked between it and the cliff. Where a lever lets it down, a rope runs from the lever's foot to
## the table's top edge (stay).
## The world drives it as it does a pulled deck (light_world.gd _present_crossings, kit/pieces/taut_bridge.gd): it only
## shows the snapshot, and an immediate call snaps.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Models = preload("res://presentation/kit/models.gd")
const SpaceSet = preload("res://presentation/kit/space_set.gd")
const Sets = preload("res://content/space/sets.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const SECONDS := 0.45
## How far the struts swing out from the cliff (radians).
const STRUT := 1.0
## The overshoot it settles from (a share of the way).
const CLAP := 0.05
## The struts' size folded away, so they end under the standing table's edge.
const TUCK := 0.88
## The rope (m): its thickness, how far in from the table's side it is tied, how far out from the control's middle it
## leaves its foot and how high, and how far it clears the floor's edge it runs over.
const ROPE := 0.03
const TIED_IN := 0.09
const FOOT_OUT := 0.16
const FOOT_UP := 0.09
const LIP := 0.035

var deck: Node3D
var _across_x := true
var _span := Vector2(0, 1)
var _table: Node3D
var _strut: Node3D
var _open := false
var _way := 0.0
var _size := Vector2.ONE
var _stay: Node3D
var _lengths: Array[MeshInstance3D] = []
var _knot: MeshInstance3D
var _foot := Vector3.ZERO
var _way_on := Vector3.ZERO

## The floor of `islands` that `crossing` hangs on: the one over its height whose edge it touches, as [it, the way the
## table points out from it], or [] for none.
static func hung_from(crossing: Dictionary, islands: Array) -> Array:
	var r: Array = crossing.rect_cm
	for island: Dictionary in islands:
		if int(island.height_cm) <= int(crossing.height_cm): continue
		var f: Array = island.rect_cm
		if r[0] < f[2] and r[2] > f[0]:
			if int(r[1]) == int(f[3]): return [island, Vector3.BACK]
			if int(r[3]) == int(f[1]): return [island, Vector3.FORWARD]
		if r[1] < f[3] and r[3] > f[1]:
			if int(r[0]) == int(f[2]): return [island, Vector3.RIGHT]
			if int(r[2]) == int(f[0]): return [island, Vector3.LEFT]
	return []

## The table of set kind `kind` in `pulled` (the crossing's deck node), hinged at `hinge` (its hinge's middle, deck-local m), pointing `out`,
## `size` m along the hinge and out from it. `across_x`, `low` and `high` are the crossing's own run, as a pulled deck's.
static func build(kind: String, pulled: Node3D, hinge: Vector3, out: Vector3, size: Vector2, across_x: bool, low: float, high: float) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/fold_table.gd").new()
	piece._make(kind, pulled, hinge, out, size, across_x, low, high)
	return piece

func _make(kind: String, pulled: Node3D, hinge: Vector3, out: Vector3, size: Vector2, across_x: bool, low: float, high: float) -> void:
	style = kind
	var own := Sets.of(kind)
	var fold: Dictionary = Sets.row(kind).fold
	deck = pulled
	# Its table is the crossing's own deck: it marks that deck's shadow itself, below.
	_root("FoldTable", Vector3.ZERO, pulled, false)
	anchor = pulled
	_across_x = across_x
	_span = Vector2(low, high)
	_size = Vector2(float(fold.size[0]), float(fold.size[1]))
	var frame := Node3D.new()
	frame.name = "Hinge"
	frame.position = hinge
	frame.basis = Basis(Vector3.UP, atan2(out.x, out.z)) * Basis.from_scale(Vector3(size.x / float(fold.size[0]), 1.0, size.y / float(fold.size[1])))
	root.add_child(frame)
	_table = Node3D.new()
	frame.add_child(_table)
	SpaceSet.build(_table, {"kind": kind, "whole": true}, 1.0, true)
	(_table.get_child(0) as Node3D).position.z += float(fold.size[1]) * 0.5
	_strut = Node3D.new()
	_strut.position = Vector3(0, float(fold.foot[0]), float(fold.foot[1]))
	frame.add_child(_strut)
	Models.moving(own.MODEL, str(fold.strut), own.COLORS, _strut)
	ContactShadows.mark(pulled, true)
	_stay = Node3D.new()
	_stay.name = "Stay"
	root.add_child(_stay)
	_pose()

## Ties the table to the control standing at `at` (deck-local m, on its floor); pips step onto it from the floor whose
## middle is `way_on`, so the rope takes the other side.
func stay(at: Vector3, way_on: Vector3) -> void:
	_foot = at
	_way_on = way_on
	for index in range(2): _lengths.append(Primitives.mesh_node(Primitives.cylinder_mesh(ROPE, 1.0, ROPE, 8), Primitives.shared_material(Parts.ROPE_TAN), Vector3.ZERO, _stay))
	_knot = Primitives.mesh_node(Primitives.cylinder_mesh(ROPE * 2.2, ROPE * 2.2, ROPE * 2.2, 10), Primitives.shared_material(Parts.TIMBER_DARK), Vector3.ZERO, _stay)
	_pose()

func runs_along_x() -> bool: return _across_x

func span() -> Vector2: return _span

func is_open() -> bool: return _open

## The middles of its two banks (global), where it lands; none out of the tree.
func ends() -> Array:
	if not is_instance_valid(deck) or not deck.is_inside_tree(): return []
	return [_span.x, _span.y].map(func(along: float) -> Vector3: return deck.to_global(Vector3(along, 0, 0) if _across_x else Vector3(0, 0, along)))

func progress() -> float: return _way

func set_open(on: bool, immediate: bool = false) -> void:
	_open = on
	deck.visible = true
	if immediate or reduced_motion:
		_way = 1.0 if on else 0.0
		_arrival_age = -1.0
	_pose()

func moving() -> bool: return _way != (1.0 if _open else 0.0) or _arrival_age >= 0.0

func advance(delta: float) -> void:
	var goal := 1.0 if _open else 0.0
	if _way != goal:
		_way = move_toward(_way, goal, delta / SECONDS)
		if _way == goal and _open: _arrival_age = 0.0
	elif _arrival_age >= 0.0:
		_arrival_age += delta
		if _arrival_age >= Motion.ARRIVAL_SECONDS: _arrival_age = -1.0
	_pose()

func moving_parts() -> Array[Node3D]: return [_table, _strut, _stay]

func _pose() -> void:
	# It falls, faster and faster, and claps down.
	var fallen := _way * _way
	if _arrival_age >= 0.0: fallen += absf(Motion.arrival(_arrival_age, CLAP)) * -1.0
	_table.rotation.x = -PI * 0.5 * (1.0 - fallen)
	_strut.rotation.x = -STRUT * (1.0 - fallen)
	# Shut, their feet ride up to the hinge, so nothing hangs under the table.
	_strut.position.y = float(Sets.row(style).fold.foot[0]) * clampf(fallen, 0.0, 1.0)
	_strut.scale = Vector3.ONE * lerpf(TUCK, 1.0, clampf(fallen, 0.0, 1.0))
	if _knot != null: _run_stay()

## The rope from the control's foot to the knot on the table's top edge, over the floor's edge once the knot drops below it.
func _run_stay() -> void:
	var frame := _table.get_parent() as Node3D
	var from := frame.transform.affine_inverse() * _foot
	var side := -1.0 if (frame.transform.affine_inverse() * _way_on).x > 0.0 else 1.0
	var knot := frame.transform * (_table.transform * Vector3(side * (_size.x * 0.5 - TIED_IN), -0.02, _size.y))
	var flat := Vector3(knot.x - _foot.x, 0, knot.z - _foot.z).normalized()
	var start := _foot + flat * FOOT_OUT + Vector3(0, FOOT_UP, 0)
	var points: Array[Vector3] = [start, knot]
	var a := frame.transform.affine_inverse() * start
	var b := frame.transform.affine_inverse() * knot
	if a.z < 0.0 and b.z > LIP:
		var share := -a.z / (b.z - a.z)
		if lerpf(a.y, b.y, share) < from.y + LIP: points.insert(1, frame.transform * Vector3(lerpf(a.x, b.x, share), from.y + LIP, LIP))
	for index in range(_lengths.size()):
		_lengths[index].visible = index < points.size() - 1
		if not _lengths[index].visible: continue
		var run := points[index + 1] - points[index]
		var turn := Basis(Quaternion(Vector3.UP, run.normalized())) if run.length() > 0.001 else Basis.IDENTITY
		_lengths[index].transform = Transform3D(turn.scaled_local(Vector3(1.0, run.length(), 1.0)), points[index] + run * 0.5)
	_knot.position = knot
