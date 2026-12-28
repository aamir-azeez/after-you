extends RefCounted
## World kit: the mark under a pip in the air (a jump, a fall), straight below it on whatever it would come down on: a filled disc in the
## pip's colour with a dark edge, so it is never taken for the thin ring round a pip's feet or a goal's. Wider the higher the pip is,
## closing in as it comes down to the ring's own size, where the ring takes over. One flat square a pip and one small shader;
## kit/low_hops.gd says where. Visual only.
const SHADER = preload("res://presentation/kit/landing_mark.gdshader")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
## Marks its node, so picture mode can put it away.
const PART := &"landing_mark"
## How quickly (a second) it widens.
const FOLLOW := 22.0
## Its dark edge's width (m), and how much lighter than its fill the line inside that is.
const EDGE := 0.055
const LIGHTER := 0.6

var root: MeshInstance3D
var _look: ShaderMaterial
var _radius := 0.0

static func on(parent: Node3D, color: Color) -> RefCounted:
	var mark := new()
	mark._look = ShaderMaterial.new()
	mark._look.shader = SHADER
	mark._look.render_priority = 1
	mark._look.set_shader_parameter("tint", color)
	mark._look.set_shader_parameter("line", color.lightened(LIGHTER))
	mark.root = MeshInstance3D.new()
	mark.root.name = "LandingMark"
	mark.root.set_meta(PART, true)
	mark.root.mesh = ContactShadows.pip_quad(1.0)
	mark.root.material_override = mark._look
	mark.root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader sizes the square.
	mark.root.custom_aabb = AABB(Vector3(-1.2, -0.3, -1.2), Vector3(2.4, 0.6, 2.4))
	mark.root.visible = false
	parent.add_child(mark.root)
	return mark

## One frame: it lies at `at` (the parent's space), its size going toward `radius` (m), drawn `lift` m toward the camera.
func show(at: Vector3, radius: float, lift: float, delta: float, reduced: bool) -> void:
	root.position = at
	# It grows smoothly and shrinks at once: still wide from the floor, it would hang over a small top.
	_radius = radius if reduced or not root.visible or radius < _radius else lerpf(_radius, radius, 1.0 - exp(-FOLLOW * delta))
	root.visible = true
	_look.set_shader_parameter("lift", lift)
	_look.set_shader_parameter("form", Vector2(_radius, EDGE))

## Gone at once: the pip is down, or there is nothing under it.
func leave() -> void: root.visible = false

func size() -> float: return _radius

func release() -> void:
	if is_instance_valid(root): root.queue_free()
