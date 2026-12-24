extends RefCounted
## World kit: a paper crocodile standing on the upright page of a pop-up book, in flat layers one behind the other. He is
## nervous: his eyes follow whichever pip is nearest, he blinks and flinches when a page turns, and he holds a tiny teddy.
## How far he stands up out of the page and how wide his mouth is are given ("stand" and "open", 0 to 1), once for the stage
## and once for when it is finished ("after"), so a level brings out more of him each time. With "kept", a last scene follows
## the finish: he waits in "after" with his gap, and stands in "kept" with his tooth once the scene is over. A pip that walks
## right up to him sends him behind his teddy. Show only.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Paper = preload("res://presentation/kit/paper.gd")
const Motion = preload("res://presentation/kit/motion.gd")
const SLOT := preload("res://presentation/kit/paper_slot.gdshader")
const GREEN := Color("86c37a")
const GREEN_DARK := Color("5d9f62")
const GREEN_LIGHT := Color("a9d894")
const MOUTH := Color("8f3148")
const TONGUE := Color("ef8f97")
const TOOTH := Color("fffaf0")
const INK := Color("33303a")
const TEDDY := Color("c99462")
## How far (m at size 1) he goes down behind the page, and how far his top jaw lifts.
const DEEP := 3.3
const LIFT := 1.25
## The foot of the page he comes up through (m at size 1): what is under it is not drawn.
const FOOT := -0.9
const EYES := [Vector3(-1.05, 4.05, 0), Vector3(1.05, 4.05, 0)]
static var PUPIL := [[INK, Paper.oval(0, 0, 0.22, 0.25)], [Paper.CUT, Paper.oval(0.07, 0.09, 0.07, 0.08), true]]
static var LIDS := [[GREEN, Paper.oval(-1.05, 4.05, 0.60, 0.64)], [GREEN, Paper.oval(1.05, 4.05, 0.60, 0.64)], [GREEN_DARK, Paper.card(-1.55, 3.86, -0.55, 3.93, 0.03), true], [GREEN_DARK, Paper.card(0.55, 3.86, 1.55, 3.93, 0.03), true]]
## The top teeth by index from the left: the one that is out, and the two that open like doors.
const GRIN_GAP := 4
const DOORS := [2, 4]
const LOOK_REACH := 0.26
## A pip nearer than this (m at size 1) sends him behind his teddy.
const SHY := 2.6
const BLINK_EVERY := 4.3
## Seconds he takes to stand up or open wide, and to flinch.
const RISE := 1.5
## Seconds into a turning page before he comes up from under it.
const RISE_WAIT := 1.1
const FLINCH := 0.5

var root: Node3D
var _all: Node3D
var _top: Node3D
var _pupils: Array[Node3D] = []
var _lids: Node3D
var _teddy: Node3D
var _slots: Array[ShaderMaterial] = []
var _new_tooth: Node3D
var _poses: Array = [{}, {}]
var _from := {"stand": 1.0, "open": 0.0}
var _now := {"stand": 1.0, "open": 0.0}
var _goal := {"stand": 1.0, "open": 0.0}
var _age := RISE
var _finished := false
var _waits := false
var _shy := 0.0
var _flinch := FLINCH

## `spec`: "at" [x, height, z] m, "size", "stand", "open", "gap" (the top tooth he is missing, from 0), "after" {"stand",
## "open"}.
static func build(spec: Dictionary, parent: Node3D) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/paper_croc.gd").new()
	piece._make(spec, parent)
	return piece

func _make(spec: Dictionary, parent: Node3D) -> void:
	root = Node3D.new()
	root.name = "PaperCroc"
	parent.add_child(root)
	root.position = Vector3(spec.at[0], spec.at[1], spec.at[2])
	root.scale = Vector3.ONE * float(spec.get("size", 1.0))
	_poses = [{"stand": float(spec.get("stand", 1.0)), "open": float(spec.get("open", 0.0))}]
	_poses.append(_poses[0].merged(spec.get("after", {}), true))
	_poses.append(_poses[1].merged(spec.get("kept", {}), true))
	_waits = spec.has("kept")
	_layer(root, -0.5, _page(), 0.09)
	_all = _node(root, "Croc", Vector3.ZERO)
	_layer(_all, -0.30, _body())
	_top = _node(_all, "TopJaw", Vector3.ZERO)
	_layer(_top, -0.16, _head())
	for eye: Vector3 in EYES:
		var pupil := _node(_top, "Pupil", eye)
		_layer(pupil, -0.12, PUPIL, 0.0)
		_pupils.append(pupil)
	_lids = _layer(_top, -0.10, LIDS, 0.0)
	_lids.visible = false
	_layer(_all, 0.0, _mouth())
	_layer(_all, 0.14, _jaw())
	_layer(_top, 0.30, _snout([int(spec.gap)] if spec.has("gap") else []))
	if spec.has("gap"):
		_new_tooth = _layer(_top, 0.306, [[TOOTH, _tooth(_tooth_at(int(spec.gap)), 1.62, 0.95)]])
		_new_tooth.visible = false
	_teddy = _node(_all, "Teddy", Vector3.ZERO)
	_layer(_teddy, 0.46, _arms())
	for part: Node3D in [_pupils[0], _pupils[1], _teddy, _top, _all]:
		var slot := ShaderMaterial.new()
		slot.shader = SLOT
		_slots.append(slot)
		for sheet: Node in part.find_children("CrocLayer*", "MeshInstance3D", true, false):
			if not (sheet as MeshInstance3D).material_override is ShaderMaterial: (sheet as MeshInstance3D).material_override = slot
	_from = _poses[0].duplicate()
	_now = _poses[0].duplicate()
	_goal = _poses[0].duplicate()
	_pose()

func _node(parent: Node3D, name: String, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = name
	node.position = at
	parent.add_child(node)
	return node

func _layer(parent: Node3D, z: float, shapes: Array, edge := 0.055) -> MeshInstance3D:
	var paper := Paper.new()
	paper.cut_out(shapes, 0.0, edge)
	var node := paper.done(parent, "CrocLayer")
	node.position.z = z
	return node

## His paper by name (kit/paper_art.gd "croc_..."), for a last scene that moves the layers itself (services/ending_scene.gd "paper").
static func part(name: String) -> Array:
	match name:
		"croc_page": return _page()
		"croc_page_back": return _page_back()
		"croc_body": return _body()
		"croc_head": return _head()
		"croc_pupil": return PUPIL
		"croc_lids": return LIDS
		"croc_mouth": return _mouth()
		"croc_jaw": return _jaw()
		"croc_snout": return _snout([])
		"croc_snout_gap": return _snout([GRIN_GAP])
		"croc_snout_doors": return _snout(DOORS)
		"croc_new_tooth": return [[TOOTH, _tooth(0.0, 0.0, -0.67)]]
		# A tooth that opens like a door: it hangs from its left edge.
		"croc_door": return [[TOOTH, _tooth(0.24, 0.0, -0.67)], [Color("e3d8c0"), Paper.oval(0.36, -0.34, 0.03, 0.04), true]]
		"croc_door_right": return [[TOOTH, _tooth(-0.24, 0.0, -0.67)], [Color("e3d8c0"), Paper.oval(-0.36, -0.34, 0.03, 0.04), true]]
		# Eyes shut with joy, and the corners of a grin.
		"croc_joy": return [LIDS[0], LIDS[1], [GREEN_DARK, _arch(-1.05, 3.92, 0.40, 0.34), true], [GREEN_DARK, _arch(1.05, 3.92, 0.40, 0.34), true]]
		"croc_grin": return [[GREEN_DARK, _arch(-2.05, 1.75, 0.30, -0.26), true], [GREEN_DARK, _arch(2.05, 1.75, 0.30, -0.26), true]]
		"croc_teddy": return _arms()
	return []

## The page he stands on, upright behind him, with sun rays printed on it.
static func _page() -> Array:
	var shapes: Array = [[Color("ffd9a0"), Paper.card(-3.2, -0.9, 3.2, 5.35, 0.12)]]
	for ray in range(0, 13, 2):
		var a := Vector2.from_angle(PI * (float(ray) - 0.0) / 13.0)
		var b := Vector2.from_angle(PI * (float(ray) + 1.0) / 13.0)
		var far := PackedVector2Array([Vector2(0, 1.6), Vector2(0, 1.6) + a * 9.0, Vector2(0, 1.6) + b * 9.0])
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(far, Paper.card(-3.05, -0.75, 3.05, 5.2, 0.05)): shapes.append([Color("ffe6bd"), piece, true])
	return shapes

## The far side of that page, which is up while it lies on the floor: the next page's own print, a big tooth in a frame.
static func _page_back() -> Array:
	var tooth := PackedVector2Array()
	for point: Vector2 in Paper.points([-0.17, 0.40, -0.19, 0.24, -0.13, 0.0, -0.07, 0.0, 0.0, 0.13, 0.07, 0.0, 0.13, 0.0, 0.19, 0.24, 0.17, 0.40, 0.08, 0.43, 0.0, 0.40, -0.08, 0.43]): tooth.append((point - Vector2(0, 0.215)) * 7.0 + Vector2(0, 2.2))
	return [[Color("9ed9c3"), Paper.card(-3.12, -0.82, 3.12, 5.27, 0.12)], [Color("c4e8d8"), Paper.card(-2.8, -0.5, 2.8, 4.95, 0.2), true], [Color("9ed9c3"), Paper.card(-2.68, -0.38, 2.68, 4.83, 0.16), true], [TOOTH, tooth, true]]

static func _body() -> Array:
	var shapes: Array = [[GREEN_DARK, Paper.oval(0, 0.7, 2.25, 2.1, 0.0, 28)]]
	for index in range(4): shapes.append([GREEN_LIGHT, Paper.card(-1.1 + 0.1 * index, 0.95 - 0.38 * index, 1.1 - 0.1 * index, 1.17 - 0.38 * index, 0.1), true])
	return shapes

static func _head() -> Array:
	return [[GREEN, Paper.oval(0, 2.9, 2.3, 1.25, 0.0, 28)], [GREEN, Paper.oval(-1.05, 3.95, 0.80, 0.86)], [GREEN, Paper.oval(1.05, 3.95, 0.80, 0.86)],
		[TOOTH, Paper.oval(-1.05, 4.05, 0.57, 0.61), true], [TOOTH, Paper.oval(1.05, 4.05, 0.57, 0.61), true],
		# Brows that tip up in the middle: he would rather be anywhere else.
		[GREEN_DARK, Paper.points([-1.72, 4.62, -1.66, 4.76, -0.62, 5.06, -0.60, 4.90])], [GREEN_DARK, Paper.points([1.72, 4.62, 0.60, 4.90, 0.62, 5.06, 1.66, 4.76])],
		[Color("9fd4ec"), Paper.points([2.0, 4.42, 1.86, 4.14, 1.90, 3.98, 2.0, 3.92, 2.10, 3.98, 2.14, 4.14])]]

static func _mouth() -> Array:
	return [[MOUTH, Paper.card(-2.1, 0.9, 2.1, 2.62, 0.3)], [TONGUE, Paper.oval(0, 1.35, 1.25, 0.55, 0.0, 24), true], [Color("dd7780"), Paper.card(-0.04, 1.2, 0.04, 1.75, 0.04), true]]

## A thick curved line, `up` high in its middle (down when under 0).
static func _arch(x: float, y: float, half: float, up: float) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for side in range(2):
		for step in range(9):
			var u := float(step if side == 0 else 8 - step) / 8.0
			outline.append(Vector2(x - half + 2.0 * half * u, y + sin(PI * u) * up + (0.08 if side == 0 else 0.0)))
	return outline

static func _tooth_at(index: int) -> float: return -2.0 + 4.0 * (float(index) + 0.5) / 7.0

static func _tooth(x: float, root_y: float, tip_y: float) -> PackedVector2Array:
	var side := signf(tip_y - root_y)
	var outline := PackedVector2Array([Vector2(x - 0.24, root_y), Vector2(x + 0.24, root_y), Vector2(x + 0.20, tip_y - side * 0.22), Vector2(x + 0.08, tip_y), Vector2(x - 0.08, tip_y), Vector2(x - 0.20, tip_y - side * 0.22)])
	return outline

static func _jaw() -> Array:
	var shapes: Array = []
	for index in range(6): shapes.append([TOOTH, _tooth(-1.72 + 3.44 * float(index) / 5.0, 1.30, 1.86)])
	return shapes + [[GREEN, Paper.card(-2.35, 0.2, 2.35, 1.42, 0.55)], [GREEN_LIGHT, Paper.card(-1.9, 0.36, 1.9, 0.80, 0.2), true]]

static func _snout(gaps: Array) -> Array:
	var shapes: Array = []
	for index in range(7):
		if index not in gaps: shapes.append([TOOTH, _tooth(_tooth_at(index), 1.62, 0.95)])
	return shapes + [[GREEN_LIGHT, Paper.card(-2.45, 1.48, 2.45, 2.80, 0.6)], [GREEN_LIGHT, Paper.oval(-0.55, 2.78, 0.42, 0.28)], [GREEN_LIGHT, Paper.oval(0.55, 2.78, 0.42, 0.28)],
		[GREEN_DARK, Paper.oval(-0.55, 2.80, 0.15, 0.10), true], [GREEN_DARK, Paper.oval(0.55, 2.80, 0.15, 0.10), true], [GREEN, Paper.oval(-1.9, 2.2, 0.16, 0.16), true], [GREEN, Paper.oval(-1.55, 2.42, 0.10, 0.10), true], [GREEN, Paper.oval(1.75, 2.35, 0.14, 0.14), true]]

## The teddy, held tight against his chin.
static func _arms() -> Array:
	return [[TEDDY, Paper.oval(1.12, 1.20, 0.12, 0.12)], [TEDDY, Paper.oval(1.52, 1.20, 0.12, 0.12)], [TEDDY, Paper.oval(1.32, 0.42, 0.33, 0.40)], [TEDDY, Paper.oval(1.32, 0.98, 0.30, 0.27)], [Color("f0d2a8"), Paper.oval(1.32, 0.90, 0.14, 0.11), true],
		[INK, Paper.oval(1.21, 1.04, 0.035, 0.04), true], [INK, Paper.oval(1.43, 1.04, 0.035, 0.04), true], [INK, Paper.oval(1.32, 0.94, 0.04, 0.03), true],
		[GREEN_DARK, Paper.oval(0.90, 0.42, 0.36, 0.19, -18.0)], [GREEN_DARK, Paper.oval(1.76, 0.38, 0.36, 0.19, 16.0)], [GREEN_LIGHT, Paper.oval(0.66, 0.52, 0.05, 0.05), true]]

## Shows him before or after the stage is finished; `immediate` (a seek, a retry, reduced motion) without the move.
func present(finished: bool, immediate: bool) -> void:
	if finished == _finished and not immediate: return
	_finished = finished
	_from = _now.duplicate()
	_goal = _poses[(2 if immediate else 1) if finished else 0].duplicate()
	_age = RISE if immediate else 0.0
	if _new_tooth != null: _new_tooth.visible = finished and (immediate or not _waits)
	if immediate:
		_now = _goal.duplicate()
		_flinch = FLINCH
		_pose()

## Folded flat, then up as the page over him turns.
func rise(_play: Callable = Callable()) -> void:
	_from = {"stand": -0.6, "open": 0.0}
	_now = _from.duplicate()
	_goal = _poses[0].duplicate()
	_age = -RISE_WAIT
	_pose()

## The corners of what he takes up standing, for a view that holds him.
func corners() -> Array:
	var stand := float(_poses[1].stand)
	return [Vector3(-2.5, 0, 0), Vector3(2.5, 0, 0), Vector3(-2.0, 5.2 - (1.0 - stand) * DEEP, 0), Vector3(2.0, 5.2 - (1.0 - stand) * DEEP, 0)].map(func(spot: Vector3) -> Vector3: return root.transform * spot)

## A page turned.
func flinch() -> void:
	_flinch = 0.0

## `pips`: where they stand (world space). `clock` runs his blink.
func advance(delta: float, clock: float, pips: PackedVector3Array, still: bool) -> void:
	if _age < RISE:
		_age = RISE if still else minf(_age + delta, RISE)
		var share := maxf(_age, 0.0) / RISE
		var eased := 1.0 - pow(1.0 - share, 3.0) * cos(share * 7.0)
		for key: String in _now: _now[key] = lerpf(float(_from[key]), float(_goal[key]), eased)
	_flinch = minf(_flinch + delta, FLINCH)
	_lids.visible = not still and (fposmod(clock, BLINK_EVERY) < 0.13 or _flinch < 0.22)
	if not still: _look(pips, delta)
	_pose()

func _look(pips: PackedVector3Array, delta: float) -> void:
	if pips.is_empty(): return
	var close := false
	for pip: Vector3 in pips: close = close or Vector2(pip.x - root.global_position.x, pip.z - root.global_position.z).length() < SHY * root.scale.x
	_shy = move_toward(_shy, 1.0 if close else 0.0, delta * 3.0)
	var near := pips[0]
	for pip: Vector3 in pips:
		if pip.distance_squared_to(root.global_position) < near.distance_squared_to(root.global_position): near = pip
	for index in range(_pupils.size()):
		var eye := _top.to_global(EYES[index])
		# The camera looks down on him, so a pip nearer it is lower on screen too.
		var way := Vector2(near.x - eye.x, (near.y - eye.y) - (near.z - eye.z) * 0.55)
		var to := way.normalized() * LOOK_REACH * clampf(way.length() / 2.0, 0.0, 1.0)
		_pupils[index].position = _pupils[index].position.lerp(EYES[index] + Vector3(to.x, to.y, 0), 1.0 - exp(-delta * 7.0))

func _pose() -> void:
	var jolt := sin(_flinch / FLINCH * PI * 3.0) * (1.0 - _flinch / FLINCH)
	_all.position = Vector3(0, -(1.0 - float(_now.stand)) * DEEP - absf(jolt) * 0.06, 0)
	_top.position.y = LIFT * float(_now.open)
	_top.rotation.z = jolt * 0.012
	var hide := smoothstep(0.0, 1.0, _shy)
	_teddy.position = Vector3(-1.32 * hide, jolt * 0.05 + (2.7 + LIFT * float(_now.open)) * hide, 0.0)
	# What is still under the page he comes up through is not drawn, however far each part has moved.
	var up := _all.position.y - FOOT
	for index in range(2): _slots[index].set_shader_parameter("height", up + _top.position.y + _pupils[index].position.y)
	_slots[2].set_shader_parameter("height", up + _teddy.position.y)
	_slots[3].set_shader_parameter("height", up + _top.position.y)
	_slots[4].set_shader_parameter("height", up)

## Every node that moves, for the static fold to keep.
func moving_parts() -> Array[Node]:
	return [root]
