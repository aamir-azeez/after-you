extends Node3D
## Footprints: a pip's steps leave a small print on the ground it walks on,
## which fades out over a few seconds. One per world (island_world.gd), one
## MultiMesh in a fixed pool (the oldest print is reused when it is full), one
## draw call; nothing is made while pips walk.
##
## Where: only on a ground registered with ContactShadows.ground (sand, grass,
## dirt, tile and every indoor floor), inside its drawn top by EDGE, at the
## print's own height. Never on a crossing, a plank deck (a style with
## "prints": false, kit/surfaces.gd), water or a stepping stone: none of those
## registers a ground, so the surface info decides, never a level.
##
## When: the pip's own `stepped` signal, the same contact the footstep sound
## plays on, so a replay or a memory prints exactly as a live pip does.
## Presentation only: nothing here feeds the simulation, a recording or a
## checkpoint.
##
## Cost: the fade is in the shader from each print's birth time, so the CPU
## only writes a print when it is stamped and sets the clock TICK_HZ times a
## second while a print is live (asleep otherwise). Low keeps a smaller pool.
## Tests: test_footprint_trail.

const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Look = preload("res://presentation/spirit_look.gd")
const SpiritVisual = preload("res://presentation/spirit_visual.gd")
const SHADER = preload("res://presentation/kit/footprint.gdshader")
const NODE_NAME := "FootprintTrail"
## Seconds a print takes to fade out.
const LIFE := 6.0
## Prints at most on screen (a pool), by graphics quality: two walking pips
## step about six times a second each, so a pool holds a whole life of both
## (2 x 6 x LIFE = 72) before the oldest print is reused.
const POOL := 72
const POOL_LOW := 36
## Clock updates a second (the fps cap of the fade).
const TICK_HZ := 20.0
## A print's size (m) across and along the step, how far each foot sits off the pip's line (the
## drawn feet's own spread) and how far ahead of the pip a foot comes down at a full walk.
const SIZE := Vector2(0.075, 0.13)
const SIDE := Look.FOOT_SPREAD
const AHEAD := Look.FOOT_REST.z + SpiritVisual.STRIDE_LENGTH / 4.0
## Over the floor, just over the ground shade (kit/contact_shadows.gd SHADE_TOP).
const LIFT := ContactShadows.SHADE_TOP + 0.004
## How far a pip's feet may be from a ground's top (m) and how far inside its edge a print stays.
const LEVEL := 0.06
const EDGE := 0.08
## Birth time of an unused slot: long gone.
const NEVER := -1.0e6

var _many: MultiMesh
var _look: ShaderMaterial
var _pool := POOL
var _clock := 0.0
var _carry := 0.0
var _next := 0
var _births := PackedFloat32Array()
## Where the last print went (world space).
var last_spot := Vector3.ZERO

func _init() -> void:
	name = NODE_NAME

func _ready() -> void:
	_look = ShaderMaterial.new()
	_look.shader = SHADER
	_look.set_shader_parameter("life", LIFE)
	_many = MultiMesh.new()
	_many.transform_format = MultiMesh.TRANSFORM_3D
	_many.use_custom_data = true
	var quad := PlaneMesh.new()
	quad.size = SIZE
	_many.mesh = quad
	var draw := MultiMeshInstance3D.new()
	draw.name = "Prints"
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draw.material_override = _look
	draw.multimesh = _many
	draw.custom_aabb = AABB(Vector3(-60, -2, -60), Vector3(120, 8, 120))
	add_child(draw)
	_resize(_pool)
	set_process(false)

## Low keeps half the pool.
func set_quality(quality: String) -> void:
	_resize(POOL_LOW if quality == "low" else POOL)

func _resize(size: int) -> void:
	_pool = size
	if _many == null: return
	_many.instance_count = size
	_births.resize(size)
	_births.fill(NEVER)
	_next = 0
	for index in range(size):
		_many.set_instance_custom_data(index, Color(NEVER, 0, 0, 0))

func _process(delta: float) -> void:
	advance(delta)

## Moves the clock on `delta` seconds; the fade shows at most TICK_HZ times a
## second, and the trail sleeps once every print has gone.
func advance(delta: float) -> void:
	_clock += delta
	_carry += delta
	if _carry < 1.0 / TICK_HZ: return
	_carry = 0.0
	_show_clock()
	if live() == 0: set_process(false)

func _show_clock() -> void:
	if _look != null: _look.set_shader_parameter("now", _clock)

## How many prints are still showing.
func live() -> int:
	var count := 0
	for born: float in _births:
		if _clock - born < LIFE: count += 1
	return count

## The age of print `index` as a share of its life (1 or more: gone).
func age_of(index: int) -> float:
	return (_clock - _births[index]) / LIFE

func pool_size() -> int:
	return _pool

## The registered ground `at` (world space) stands on that keeps footprints, or
## null: the one whose top is at its height and whose drawn pieces hold the
## point, EDGE inside their sides.
static func ground_at(grounds: Array, at: Vector3) -> Node3D:
	for ground: Node3D in grounds:
		if not is_instance_valid(ground) or not ground.is_inside_tree(): continue
		if not bool(ground.get_meta(ContactShadows.GROUND_PRINTS_META, true)): continue
		if absf(at.y - ground.global_position.y) > LEVEL: continue
		var local := ground.to_local(at)
		for piece: Rect2 in ground.get_meta(ContactShadows.GROUND_PIECES_META):
			if local.x >= piece.position.x + EDGE and local.x <= piece.end.x - EDGE and local.z >= piece.position.y + EDGE and local.z <= piece.end.y - EDGE: return ground
	return null

## A step by `pip` (a SpiritVisual's `stepped`): alternate feet, facing where
## it walks. False when it prints nothing.
func step(pip: Node3D) -> bool:
	if not is_instance_valid(pip) or not pip.visible: return false
	var turned: Node3D = pip.get("facing") if pip.get("facing") is Node3D else pip
	var yaw := turned.global_transform.basis.get_euler().y
	# The foot that just came down is the pip's own (spirit_visual.gd: the left foot plants as the
	# stride phase passes PI, the right as it wraps), so a print lands under the foot that made it.
	var phase := float(pip.get("step_phase")) if pip.get("step_phase") != null else 0.0
	var side := -1 if phase >= PI else 1
	var swing := float(pip.get("motion_blend")) if pip.get("motion_blend") != null else 1.0
	return stamp(pip.global_position, yaw, side, AHEAD * swing)

## Prints one foot at `at` (world space, the pip's feet) heading `yaw`, `side` 1
## right or -1 left, `ahead` m forward of `at`; false when it stands on no ground that keeps prints.
func stamp(at: Vector3, yaw: float, side: int, ahead_by: float = 0.0) -> bool:
	if _many == null or not is_inside_tree(): return false
	var ground := ground_at(get_tree().get_nodes_in_group(ContactShadows.GROUND_GROUP), at)
	if ground == null: return false
	var ahead := Vector3(sin(yaw), 0, cos(yaw))
	var right := Vector3(ahead.z, 0, -ahead.x)
	var spot := Vector3(at.x, ground.global_position.y + LIFT, at.z) + right * SIDE * side + ahead * ahead_by
	last_spot = spot
	_many.set_instance_transform(_next, Transform3D(Basis(Vector3.UP, yaw), to_local(spot)))
	_many.set_instance_custom_data(_next, Color(_clock, 0, 0, 0))
	_births[_next] = _clock
	_next = (_next + 1) % _pool
	_show_clock()
	set_process(true)
	return true
