extends RefCounted
## World kit: something big and round high over a space level (space_world.gd SIGHTS "passing_shade"). As a stage is finished
## its shadow slides over the floors and stays there, and whoever has a plate holds it up to it. "tossed" throws a small one
## up as the stage opens: it turns over and over, gets smaller and is gone, and does not come back. Show only.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Models = preload("res://presentation/kit/models.gd")
const Lively = preload("res://presentation/kit/lively.gd")
const SHADER := "res://presentation/kit/passing_shade.gdshader"
## Over a floor's top (m), so its own patches stay under it.
const OVER := 0.025
## How long it takes to slide in (s), and how far it still drifts once it is there (m).
const SLIDE := 2.6
const DRIFT := 0.12
## The toss: when it starts, how fast it goes up (m/s), how fast that wears off, its flips a second and how long it is seen (s).
const TOSS := 0.5
const UP := 6.0
const SLOWS := 1.3
const FLIPS := 1.6
const GONE := 1.9

var root: Node3D
var _look: ShaderMaterial
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _radius := 5.0
var _finished := false
## Seconds since the stage was finished; far past when it was finished already.
var _age := 0.0
var _crowd: Array[Node3D] = []
var _tossed: Node3D
var _hand := Vector3.ZERO
var _size := 1.0
var _toss := 1000.0
var _cue := ""
## Sounds it (space_world.gd play_cue).
var _play := Callable()
var _floors: Array = []

## `spec`: "floors" [[x0, z0, x1, z1, height] cm, ...], "from" and "to" [x, z] m its middle as it comes and as it stays, "radius" m,
## "bite" true for one with a bite out of it, "tossed" {"model", "part", "colors", "at" [x, height, z] m, "cue" (what it sounds like as it goes)}.
static func build(spec: Dictionary, parent: Node3D) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/passing_shade.gd").new()
	piece._make(spec, parent)
	return piece

func _make(spec: Dictionary, parent: Node3D) -> void:
	root = Node3D.new()
	root.name = "PassingShade"
	parent.add_child(root)
	_from = Vector2(spec.from[0], spec.from[1])
	_to = Vector2(spec.to[0], spec.to[1])
	_radius = float(spec.radius)
	_floors = spec.floors
	_look = ShaderMaterial.new()
	_look.shader = LazyScripts.fetch(SHADER)
	_look.set_shader_parameter("radius", _radius)
	_look.set_shader_parameter("bite", 1.0 if spec.get("bite", false) else 0.0)
	var ground := MeshInstance3D.new()
	ground.mesh = _ground()
	ground.material_override = _look
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ground)
	for node: Node3D in Lively.found(parent):
		if str(node.get_meta(Lively.META).move) == "raise": _crowd.append(node)
	if spec.has("tossed"):
		var colors := {}
		for slot: String in spec.tossed.colors: colors[slot] = Color(str(spec.tossed.colors[slot]))
		_hand = Vector3(spec.tossed.at[0], spec.tossed.at[1], spec.tossed.at[2])
		_tossed = Node3D.new()
		root.add_child(_tossed)
		_size = float(spec.tossed.get("size", 1.0))
		_cue = str(spec.tossed.get("cue", ""))
		Models.moving(str(spec.tossed.model), str(spec.tossed.part), colors, _tossed)
	_pose(0.0)

## Every floor's top as one mesh: UV runs from -1 to 1 across a floor, UV2 is half its size (m).
func _ground() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for floor_row: Array in _floors:
		var half := Vector2(float(floor_row[2]) - float(floor_row[0]), float(floor_row[3]) - float(floor_row[1])) * 0.005
		var middle := Vector3(float(floor_row[0]) * 0.01 + half.x, float(floor_row[4]) * 0.01 + OVER, float(floor_row[1]) * 0.01 + half.y)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			tool.set_uv(corner)
			tool.set_uv2(half)
			tool.set_normal(Vector3.UP)
			tool.add_vertex(middle + Vector3(corner.x * half.x, 0, corner.y * half.y))
	return tool.commit()

## Before or after the stage is finished; `immediate` (a seek, a retry, reduced motion) without the sliding.
func present(finished: bool, immediate: bool) -> void:
	if finished == _finished and not immediate: return
	_finished = finished
	_age = 1000.0 if immediate else 0.0

func advance(delta: float, clock: float, _pips: PackedVector3Array, still: bool) -> void:
	_age = 1000.0 if still else _age + delta
	if not still and _play.is_valid() and _toss < TOSS and _toss + delta >= TOSS: _play.call(_cue)
	_toss = 1000.0 if still else _toss + delta
	for node: Node3D in _crowd: Lively.hold(node, _finished or _toss < TOSS + GONE + 0.8, clock)
	_pose(0.0 if still else clock)

## The stage opens: up it goes.
func rise(play: Callable = Callable()) -> void:
	_toss = 0.0
	_play = play if not _cue.is_empty() else Callable()

func _pose(clock: float) -> void:
	var there := 1.0 - pow(1.0 - clampf(_age / SLIDE, 0.0, 1.0), 3.0) if _finished else 0.0
	var middle := _from.lerp(_to, there) + Vector2(sin(clock * 0.5), cos(clock * 0.37)) * DRIFT
	root.visible = _finished or _toss < TOSS + GONE
	_look.set_shader_parameter("middle", middle)
	_look.set_shader_parameter("dark", minf(there * 3.0, 1.0))
	if _tossed == null: return
	var flown := _toss - TOSS
	_tossed.visible = _toss < TOSS + GONE
	if not _tossed.visible: return
	_tossed.scale = Vector3.ONE * _size * (1.0 - 0.45 * clampf(flown / GONE, 0.0, 1.0))
	_tossed.position = _hand + Vector3(0, UP * (1.0 - exp(-SLOWS * maxf(flown, 0.0))) / SLOWS * 1.6 - 0.18 * sin(clampf(_toss / TOSS, 0.0, 1.0) * PI), 0)
	_tossed.rotation = Vector3(TAU * FLIPS * maxf(flown, 0.0), 0.3, 0)
