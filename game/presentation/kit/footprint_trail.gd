extends Node3D
## Footprints: a pip's steps leave a small print on the ground it walks on,
## which fades out over a few seconds. One per world (island_world.gd), one
## MultiMesh in a fixed pool (the oldest print is reused when it is full), one
## draw call; nothing is made while pips walk.
##
## Where: under every step a pip takes, on any surface it walks on (floor,
## bridge, plank deck, stepping stone), at the pip's own height and tilted to
## the slope it walks up or down, so a print never floats or sinks. No level
## and no registered ground decides.
##
## When: the pip's own `stepped` signal, the same contact the footstep sound
## plays on, so a replay or a memory prints exactly as a live pip does.
## A pip that has stepped in wet paint (`wet`) leaves its next few prints in that colour.
## Presentation only: nothing here feeds the simulation, a recording or a
## checkpoint.
##
## Cost: the fade is in the shader from each print's birth time, so the CPU
## only writes a print when it is stamped and sets the clock TICK_HZ times a
## second while a print is live (asleep otherwise). Low keeps a smaller pool.
## Tests: test_footprint_trail.

const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const PlaybackPace = preload("res://presentation/playback_pace.gd")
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
## A print tilts to the surface a pip walks up or down: from its last step, if
## that was between MIN_RUN and MAX_RUN metres away (a step, not a placement),
## never more than MAX_PITCH radians. The pip's last foot is kept on the pip.
const LAST_FOOT_META := &"footprint_last_foot"
const MIN_RUN := 0.05
const MAX_RUN := 1.0
const MAX_PITCH := 0.5
## Birth time of an unused slot: long gone. GL Compatibility keeps a
## MultiMesh's custom data at half precision (16-bit floats, at most 65504), so
## this stays well inside it: -1e6 reached the shader as -Inf, which a phone's
## GPU turned into NaN and drew a stale slot as a black quad.
const NEVER := -1.0e4
## The clock goes back to 0 once no print is left, and once it passes this many
## seconds while prints live (every birth moved with it), so a birth stays
## small and exact at half precision however long a level has been walked.
const REBASE_AFTER := 60.0
## An empty slot's place: no area, so it never draws, whatever its buffer held
## before (a phone may hand a new pool an old one's memory).
const GONE := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
## Where marks may lie: bounds no level is outside of.
const BOUNDS := AABB(Vector3(-60, -2, -60), Vector3(120, 8, 120))

var _many: MultiMesh
var _look: ShaderMaterial
var _pool := POOL
var _clock := 0.0
var _carry := 0.0
var _next := 0
var _births := PackedFloat32Array()
var _paints := PackedColorArray()
## Spots of wet paint: [{"at" (world space), "radius" m, "color"}].
var wet: Array = []
## How many prints one step in paint colours; the pip carries [colour, prints left].
const PAINTED := 12
const PAINT_META := &"footprint_paint"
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
	draw.custom_aabb = BOUNDS
	add_child(draw)
	_resize(_pool)
	set_process(false)

## Low keeps half the pool.
func set_quality(quality: String) -> void:
	_resize(POOL_LOW if GraphicsPolicy.short_trails(quality) else POOL)

func _resize(size: int) -> void:
	_pool = size
	if _many == null: return
	_many.instance_count = size
	_births.resize(size)
	_births.fill(NEVER)
	_paints.resize(size)
	_next = 0
	for index in range(size):
		_many.set_instance_transform(index, GONE)
		_many.set_instance_custom_data(index, Color(NEVER, 0, 0, 0))

func _process(delta: float) -> void:
	advance(delta * PlaybackPace.of(get_parent()))

## Moves the clock on `delta` seconds; the fade shows at most TICK_HZ times a
## second, and the trail sleeps once every print has gone.
func advance(delta: float) -> void:
	_clock += delta
	_carry += delta
	if _carry < 1.0 / TICK_HZ: return
	_carry = 0.0
	var showing := live()
	if showing == 0 or _clock >= REBASE_AFTER: _rebase()
	_show_clock()
	if showing == 0: set_process(false)

## Moves the clock back to 0 and every live print's birth with it (their ages
## stay as they were); a gone print's slot is emptied.
func _rebase() -> void:
	var shift := _clock
	_clock = 0.0
	for index in range(_births.size()):
		if _births[index] == NEVER: continue
		var born := _births[index] - shift
		var gone := -born >= LIFE
		_births[index] = NEVER if gone else born
		if _many == null: continue
		if gone: _many.set_instance_transform(index, GONE)
		_many.set_instance_custom_data(index, _data(index))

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

## A step by `pip` (a SpiritVisual's `stepped`): alternate feet, facing where
## it walks, on whatever it walks on (a bridge, deck or stone too; the pip's own
## height is the surface's). A pip wearing a trail drops that mark on the same
## spot instead (kit/trail_kit.gd). False when it leaves nothing.
func step(pip: Node3D) -> bool:
	if not is_instance_valid(pip) or not pip.visible: return false
	var turned: Node3D = pip.get("facing") if pip.get("facing") is Node3D else pip
	var yaw := turned.global_transform.basis.get_euler().y
	# The foot that just came down is the pip's own (spirit_visual.gd: the left foot plants as the
	# stride phase passes PI, the right as it wraps), so a print lands under the foot that made it.
	var phase := float(pip.get("step_phase")) if pip.get("step_phase") != null else 0.0
	var side := -1 if phase >= PI else 1
	var swing := float(pip.get("motion_blend")) if pip.get("motion_blend") != null else 1.0
	var at := pip.global_position
	var pitch := _pitch_of(pip, at)
	var walk: Variant = pip.trail_walk() if pip.has_method("trail_walk") else null
	if walk != null: return walk.drop(foot_spot(at, yaw, side, AHEAD * swing, pitch), yaw, pitch)
	return stamp(at, yaw, side, AHEAD * swing, pitch, _paint_of(pip, at))

## The paint under `pip`'s feet at `at`, black when they are dry.
func _paint_of(pip: Node3D, at: Vector3) -> Color:
	for spot: Dictionary in wet:
		if absf(spot.at.y - at.y) < 0.1 and Vector2(spot.at.x - at.x, spot.at.z - at.z).length() < spot.radius: pip.set_meta(PAINT_META, [spot.color, PAINTED])
	if not pip.has_meta(PAINT_META): return Color.BLACK
	var had: Array = pip.get_meta(PAINT_META)
	if had[1] <= 1: pip.remove_meta(PAINT_META)
	else: pip.set_meta(PAINT_META, [had[0], had[1] - 1])
	return had[0]

func _data(index: int) -> Color:
	var paint := _paints[index]
	return Color(_births[index], paint.r, paint.g, paint.b)

## Where one foot's print sits: at `at` (the pip's feet), `side` 1 right or -1
## left, `ahead_by` m forward along `yaw`, on a surface rising `pitch` radians
## that way, a hair over it.
static func foot_spot(at: Vector3, yaw: float, side: int, ahead_by: float, pitch: float) -> Vector3:
	var ahead := Vector3(sin(yaw), 0, cos(yaw))
	var right := Vector3(ahead.z, 0, -ahead.x)
	return Vector3(at.x, at.y + LIFT + ahead_by * tan(pitch), at.z) + right * SIDE * side + ahead * ahead_by

## How steeply the surface under `pip` rises along its walk (radians), from its
## last step: a ramp or a slope tilts the print to lie on it, a stair or a
## jump between steps does not, and the tilt is capped.
func _pitch_of(pip: Node3D, at: Vector3) -> float:
	var had := pip.has_meta(LAST_FOOT_META)
	var last: Vector3 = pip.get_meta(LAST_FOOT_META) if had else at
	pip.set_meta(LAST_FOOT_META, at)
	if not had: return 0.0
	var run := Vector2(at.x - last.x, at.z - last.z).length()
	if run < MIN_RUN or run > MAX_RUN: return 0.0
	return clampf(atan2(at.y - last.y, run), -MAX_PITCH, MAX_PITCH)

## Prints one foot at `at` (world space, the pip's feet) heading `yaw`, `side` 1
## right or -1 left, `ahead` m forward of `at`, on a surface rising `pitch`
## radians along the heading, in `paint` (black: plain); false with no pool yet.
func stamp(at: Vector3, yaw: float, side: int, ahead_by: float = 0.0, pitch: float = 0.0, paint := Color.BLACK) -> bool:
	if _many == null or not is_inside_tree(): return false
	var spot := foot_spot(at, yaw, side, ahead_by, pitch)
	last_spot = spot
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var basis := Basis(right, -pitch) * Basis(Vector3.UP, yaw)
	_many.set_instance_transform(_next, Transform3D(basis, to_local(spot)))
	_births[_next] = _clock
	_paints[_next] = paint
	_many.set_instance_custom_data(_next, _data(_next))
	_next = (_next + 1) % _pool
	_show_clock()
	set_process(true)
	return true
