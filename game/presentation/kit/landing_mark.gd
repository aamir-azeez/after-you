extends RefCounted
## World kit: the mark under a jumping pip, where it would come down if it dropped now: a filled disc in the pip's colour with a dark
## edge, so it is never taken for the thin ring round a pip's feet or a goal's. It lies on whatever is right under the pip, closing in
## as it falls, and stays, softer, under a pip that stands on a thing (a friend's head, a tree, a crate). One flat square a pip and one
## small shader; kit/low_hops.gd says where. Visual only.
const SHADER = preload("res://presentation/kit/landing_mark.gdshader")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Motion = preload("res://presentation/kit/motion.gd")
## How quickly (a second) its size follows, and it shows or fades.
const FOLLOW := 22.0
const FADE := 9.0
## Its dark edge's width (m), and how much lighter than its fill the line inside that is.
const EDGE := 0.055
const LIGHTER := 0.6
## How far it springs out as the pip lands on its thing (a share of its size), and for how long (s).
const SPRING := 0.22
const SPRING_SECONDS := 0.5

var root: MeshInstance3D
var _look: ShaderMaterial
var _radius := 0.0
var _shown := 0.0
var _spring := SPRING_SECONDS

static func on(parent: Node3D, color: Color) -> RefCounted:
	var mark := new()
	mark._look = ShaderMaterial.new()
	mark._look.shader = SHADER
	mark._look.render_priority = 1
	mark._look.set_shader_parameter("tint", color)
	mark._look.set_shader_parameter("line", color.lightened(LIGHTER))
	mark.root = MeshInstance3D.new()
	mark.root.name = "LandingMark"
	mark.root.mesh = ContactShadows.pip_quad(1.0)
	mark.root.material_override = mark._look
	mark.root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader sizes the square.
	mark.root.custom_aabb = AABB(Vector3(-1.2, -0.3, -1.2), Vector3(2.4, 0.6, 2.4))
	mark.root.visible = false
	parent.add_child(mark.root)
	return mark

## One frame: it lies at `at` (the parent's space), its size going toward `radius` (m) and `strength` 0 to 1, over a bumpy top by
## `lift` m.
func show(at: Vector3, radius: float, strength: float, lift: float, delta: float, reduced: bool) -> void:
	root.position = at
	# It grows smoothly and shrinks at once: still wide from the floor, it would hang over a small top.
	_radius = radius if reduced or _shown < 0.02 or radius < _radius else lerpf(_radius, radius, 1.0 - exp(-FOLLOW * delta))
	_look.set_shader_parameter("lift", lift)
	_draw(strength, delta, reduced)

## One frame with nothing to mark: it fades where it is.
func fade(delta: float, reduced: bool) -> void:
	if _shown > 0.0: _draw(0.0, delta, reduced)

## Gone at once: there is nothing under the pip.
func leave() -> void:
	_shown = 0.0
	root.visible = false

## The pip is down on the thing it marks.
func land() -> void: _spring = 0.0

func shown() -> float: return _shown

func size() -> float: return _radius

func release() -> void:
	if is_instance_valid(root): root.queue_free()

func _draw(strength: float, delta: float, reduced: bool) -> void:
	_shown = strength if reduced else move_toward(_shown, strength, FADE * delta)
	_spring = minf(_spring + delta, SPRING_SECONDS)
	root.visible = _shown > 0.0
	if not root.visible: return
	var out := 0.0 if reduced or _spring >= SPRING_SECONDS else Motion.settle(_spring, SPRING, 2.0, 7.0)
	_look.set_shader_parameter("form", Vector2(_radius * (1.0 + out), EDGE))
	_look.set_shader_parameter("strength", _shown)
