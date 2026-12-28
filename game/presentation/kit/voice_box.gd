extends Node3D
## World kit: what somebody who isn't there speaks out of (a telephone). A scene's prop has it by its "voice"
## (services/ending_scene.gd): with every word of theirs the thing rattles a little and a ring of sound flies out of its mouth.
const Primitives = preload("res://presentation/kit/primitives.gd")
const COLOR := Color("fff1cf")
## The rings that fly at once, how long one takes, how far it goes and how wide it gets (metres).
const RINGS := 3
const FLIES := 0.55
const FAR := 0.34
const WIDE := 0.13
const LINE := 0.012
## A word's rattle: its seconds, its height (m) and lean (radians).
const RATTLE := 0.22
const HOP := 0.018
const LEAN := 0.035

var _thing: Node3D
var _rest := Transform3D.IDENTITY
var _mouth := Vector3.ZERO
var _rings: Array[MeshInstance3D] = []
var _ages: Array[float] = []
var _next := 0
var _rattled := INF

static func group(id: String) -> StringName:
	return StringName("voice_" + id)

## What `id` speaks out of just now, null for nothing.
static func of(id: String) -> Node:
	return (Engine.get_main_loop() as SceneTree).get_first_node_in_group(group(id))

## `thing` is what rattles, and `mouth` where in this node's space its sound comes out, going +z.
func setup(id: String, thing: Node3D, mouth: Vector3) -> void:
	name = "Voice"
	_thing = thing
	_rest = thing.transform
	_mouth = mouth
	add_to_group(group(id))
	var ring := TorusMesh.new()
	ring.inner_radius = 1.0 - LINE / WIDE
	ring.outer_radius = 1.0
	ring.rings = 20
	ring.ring_segments = 4
	for index in range(RINGS):
		var look := Primitives.fresh_material(COLOR)
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var made := MeshInstance3D.new()
		made.mesh = ring
		made.material_override = look
		made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		made.rotation.x = PI / 2.0
		made.visible = false
		add_child(made)
		_rings.append(made)
		_ages.append(INF)
	set_process(false)

func say_word() -> void:
	_rattled = 0.0
	_ages[_next] = 0.0
	_next = (_next + 1) % RINGS
	set_process(true)

func _process(delta: float) -> void:
	_rattled += delta
	var share := clampf(_rattled / RATTLE, 0.0, 1.0)
	var lift := sin(share * PI)
	_thing.transform = _rest * Transform3D(Basis(Vector3.BACK, sin(share * TAU * 2.0) * LEAN * (1.0 - share)), Vector3.UP * HOP * lift)
	var flying := share < 1.0
	for index in range(RINGS):
		_ages[index] += delta
		var gone := _ages[index] / FLIES
		_rings[index].visible = gone < 1.0
		if gone >= 1.0: continue
		flying = true
		var out := 1.0 - (1.0 - gone) * (1.0 - gone)
		_rings[index].position = _mouth + Vector3(0, 0, FAR * out)
		_rings[index].scale = Vector3.ONE * WIDE * (0.45 + 0.55 * out)
		(_rings[index].material_override as StandardMaterial3D).albedo_color.a = 1.0 - gone * gone
	set_process(flying)
