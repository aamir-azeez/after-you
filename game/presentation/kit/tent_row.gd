extends RefCounted
## World kit: a tent as long as a street beside a space level's floors (space_world.gd SIGHTS "tent_row"): `lengths` of it end
## to end on a strip of ground, the first `up` standing and the rest a heap of canvas. A finished stage pulls more of them up
## for good ("after": {"up"}), one after the other, and the canvas behind them ripples. Something about the size of a sheep
## walks around under the next heap; when that goes up, it is a sheep. Show only: no pip gets there.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const SpaceSet = preload("res://presentation/kit/space_set.gd")
## One length (m at size 1), and how flat a heap is when its poles take it over.
const LONG := 6.0
const FLAT := 0.2
const RISE := 1.7
const GAP := 0.45
const GROUND := Color("93ad72")
const ROCK := Color("8d86a3")
const LUMP := Color("f0914a")
const WALK := 0.45
## The opening of a stage whose next length still has to be thrown out ("thrown"): how long the canvas floats down (s) and from
## how high (m at size 1).
const FLOAT := 2.7
const THROWN := 3.4

var root: Node3D
## Its canvas and what is under it, apart from the ground: what a last scene puts away while its own goes up.
var canvas: Node3D
var _heaps: Array[Node3D] = []
var _tents: Array[Node3D] = []
var _counts := [0, 0]
## From one length to the next (m at size 1), left or right.
var _long := LONG
var _rise := 0.0
var _finished := false
## Seconds since the stage was finished; far past when it was finished already.
var _age := 0.0
var _thrown := false
## Seconds since the canvas was thrown out.
var _drop := FLOAT
var _late := 0.0
var _lump: Node3D
var _sheep: Node3D

## `spec`: "at" [x, height, z] m, the middle of the first length; "way" -1 for a row that runs left from it; "rise" how much higher each length stands than the last (m at size 1); "size"; "lengths"; "up"; "after"
## {"up", "late": seconds it waits, for a stage whose last scene does it instead}; "sheep" false for none; "thrown" true for a first heap that floats down as the stage opens.
static func build(spec: Dictionary, parent: Node3D) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/tent_row.gd").new()
	piece._make(spec, parent)
	return piece

func _make(spec: Dictionary, parent: Node3D) -> void:
	root = Node3D.new()
	root.name = "TentRow"
	parent.add_child(root)
	root.position = Vector3(spec.at[0], spec.at[1], spec.at[2])
	canvas = Node3D.new()
	root.add_child(canvas)
	_late = float(spec.get("after", {}).get("late", 0.0))
	_long = LONG * float(spec.get("way", 1))
	_rise = float(spec.get("rise", 0.0))
	root.scale = Vector3.ONE * float(spec.get("size", 1.0))
	var lengths := int(spec.get("lengths", 3))
	_counts = [int(spec.get("up", 0)), int(spec.get("after", {}).get("up", spec.get("up", 0)))]
	_thrown = bool(spec.get("thrown", false)) and _counts[0] < lengths
	for index in range(lengths):
		_ball(GROUND, _place(index) + Vector3(0, -0.5, 0), Vector3(4.6, 0.52, 2.7))
		_ball(ROCK, _place(index) + Vector3(0, -1.75, 0), Vector3(3.9, 1.55, 1.9))
		_heaps.append(_length("05_tent_heap", index))
		_tents.append(_length("05_tent" if index == (0 if _long < 0.0 else lengths - 1) else "05_tent_length", index))
	if bool(spec.get("sheep", true)) and _counts[0] < lengths:
		_lump = _ball(LUMP, _place(_counts[0]) + Vector3(0, 0.2, 0.35), Vector3(0.36, 0.3, 0.3))
		_lump.reparent(canvas, false)
		_sheep = Node3D.new()
		canvas.add_child(_sheep)
		_sheep.position = _place(_counts[0]) + Vector3(0.6, 0, 1.75)
		SpaceSet.build(_sheep, {"kind": "05_sheep", "whole": true}, 0.62, true)
	_pose(0.0, true)

func _length(kind: String, index: int) -> Node3D:
	var node := Node3D.new()
	canvas.add_child(node)
	node.position = _place(index)
	SpaceSet.build(node, {"kind": kind, "whole": true}, 1.0, true)
	return node

## Where length `index` stands (m at size 1).
func _place(index: int) -> Vector3: return Vector3(index * _long, index * _rise, 0)

func _ball(color: Color, at: Vector3, half: Vector3) -> Node3D:
	var ball := Primitives.mesh_node(Primitives.shared_mesh("sphere", 1.0, 2.0), Primitives.shared_material(color, 0.95), at, root)
	ball.scale = half
	return ball

## Before or after the stage is finished; `immediate` (a seek, a retry, reduced motion) without the pulling up.
func present(finished: bool, immediate: bool) -> void:
	if finished == _finished and not immediate: return
	_finished = finished
	_age = 1000.0 if immediate else -_late

func advance(delta: float, clock: float, _pips: PackedVector3Array, still: bool) -> void:
	_age = 1000.0 if still else _age + delta
	_drop = FLOAT if still else minf(_drop + delta, FLOAT)
	_pose(clock, still)

## The stage opens: the canvas is still in the air.
func rise(_play: Callable = Callable()) -> void:
	if _thrown: _drop = 0.0

## The corners of what goes up on this stage, and of canvas still to come down, for a view that holds it.
func corners() -> Array:
	var found: Array = []
	for index in range(_counts[0], maxi(_counts[1], _counts[0] + 1)):
		for corner: Vector3 in [Vector3(-3, 0, 1.2), Vector3(3, 0, 1.2), Vector3(-3, 2.3, 0), Vector3(3, 2.3, 0)]: found.append(root.transform * (corner + _place(index)))
	if _thrown:
		for x: float in [-3.0, 3.0]: found.append(root.transform * (Vector3(x, THROWN + 1.3, 0) + _place(_counts[0])))
	return found

func _pose(clock: float, still: bool) -> void:
	for index in range(_tents.size()):
		var up := 1.0 if index < _counts[0] else 0.0
		if _finished and index >= _counts[0] and index < _counts[1]: up = _raised(_age - (index - _counts[0]) * GAP)
		_heaps[index].visible = up <= 0.0
		_tents[index].visible = up > 0.0
		var breath := 0.0 if still else sin(clock * 0.8 - index * 0.9) * 0.012
		var ripple := sin(_age * 7.0 - index * 1.4) * exp(-_age * 1.3) * 0.05 if _finished and _age > 0.0 and up >= 1.0 else 0.0
		_tents[index].scale = Vector3(1.0, maxf(up, FLAT) * (1.0 + breath + ripple), 1.0)
	var first: int = _counts[0]
	if first < _heaps.size():
		# It sinks in slow swoops, like a sheet over a bed.
		var left := 1.0 - _drop / FLOAT
		_heaps[first].position.y = _place(first).y + THROWN * left * left
		_heaps[first].rotation.z = sin(_drop * 3.4) * 0.16 * left
		_heaps[first].scale.y = 1.0 + 1.6 * left
	if _lump == null: return
	var out: bool = _finished and _counts[1] > _counts[0] and _age > RISE * 0.5
	var bare := _drop < FLOAT * 0.86
	_lump.visible = not out and not bare and not (_finished and _age > 0.2 and _counts[1] > _counts[0])
	_sheep.visible = out or bare
	if still: return
	# Along, a stop to think, and back.
	var way := sin(clock * WALK) + 0.35 * sin(clock * WALK * 2.3)
	var base := _place(first)
	_lump.position.x = base.x + way * 1.5
	_sheep.position = base + Vector3(0.6, 0, 1.75) if out else Vector3(_lump.position.x, base.y, 0.35)
	_lump.position.y = base.y + 0.2 + absf(sin(clock * 5.0)) * 0.03 * clampf(absf(cos(clock * WALK)) * 2.0, 0.0, 1.0)

## How far up (0 to 1, a little over on the way) a length is `age` seconds after its poles start.
static func _raised(age: float) -> float:
	if age <= 0.0: return 0.0
	if age >= RISE * 1.8: return 1.0
	var share := age / RISE
	return maxf(0.001, 1.0 - exp(-share * 4.5) * cos(share * 7.5))
