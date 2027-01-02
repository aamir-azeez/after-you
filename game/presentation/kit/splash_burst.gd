extends RefCounted
## World kit: what happens at the water when something drops into it (an
## ending's EndingScene "splash" step; any scene or world that wants a drop
## calls `start`). One short burst, all of it soft:
##   - a crown of drops thrown up and falling back, each its own size;
##   - a few foam patches that spread out from the spot and fade;
##   - three ripple rings that spread from it one after another, sized to the
##     thing that fell in (`size`, its width in metres), their edges soft by
##     construction (a ring texture that fades to nothing on both sides), the
##     last of them gone with the foam.
## It is only a drop: the rings that go on spreading from a float or a pip
## standing in the water stay the water kit's (kit/water_look.gd
## ripple_from), and nothing here is a flat disc left lying on the water.
## Everything follows the golden angle, so a burst is the same every time and
## draws with no randomness. Reduce motion draws the rings alone, still, fading.
## Visual only; the scene's clock never waits for it.

const Motion = preload("res://presentation/kit/motion.gd")

const DROPS := 12
const FOAM := 6
const RINGS := 3
## Seconds between one ring and the next, a ring's life, the foam's life, a drop's longest life.
const RING_GAP := 0.2
const RING_LIFE := 1.15
const FOAM_LIFE := 0.9
const DROP_LIFE := 0.9
## A drop falls under this pull (m/s squared), thrown up at this much (m/s) and out at this much times the size.
const GRAVITY := 7.0
const DROP_UP := Vector2(1.5, 1.0)
const DROP_OUT := 1.6
## A ring starts at this many times the size, spreads to the other, and is this strong (alpha) at its start.
const RING_FROM := 0.5
const RING_TO := 2.4
const RING_ALPHA := 0.5
## Where the foam starts and ends as shares of the size, and its alpha at the start.
const FOAM_FROM := 0.3
const FOAM_TO := 0.9
const FOAM_ALPHA := 0.55
## Lifted over the water, so no sheet shares the water's own plane.
const LIFT := 0.018

var root: Node3D
var _age := 0.0
var _size := 0.5
var _reduced := false
var _drops: Array[MeshInstance3D] = []
var _foam: Array[MeshInstance3D] = []
var _rings: Array[MeshInstance3D] = []
var look: StandardMaterial3D
var _tint := Color.WHITE
const CLIP := preload("res://presentation/kit/splash_clip.gdshader")

## Starts a burst under `parent` at `at` (parent's space, the water's surface),
## for a thing `size` m across, `tint` the colour of what it drops into. Returns it; its advance() says while it lasts.
static func start(parent: Node3D, at: Vector3, size: float, reduced: bool, tint := Color.WHITE) -> RefCounted:
	var burst := new()
	burst._tint = tint
	burst._build(parent, at, maxf(size, 0.1), reduced)
	return burst

## Draws nothing of the burst outside `box` (min x, min z, max x, max z) in
## `frame`'s own plan: a splash into a walled pool stays in it. Call before the
## first advance(); returns the looks it draws with (for the GL warm-up).
func keep_inside(frame: Node3D, box: Vector4) -> Array[Material]:
	var looks: Array[Material] = []
	var shared: ShaderMaterial
	for part: Node in root.get_children():
		var mesh := part as MeshInstance3D
		var source := mesh.material_override as StandardMaterial3D
		var clipped := shared if source == look else null
		if clipped == null:
			clipped = ShaderMaterial.new()
			clipped.shader = CLIP
			clipped.set_shader_parameter("into_frame", (frame.global_transform if frame.is_inside_tree() else Transform3D.IDENTITY).affine_inverse())
			clipped.set_shader_parameter("box", box)
			if source.albedo_texture != null: clipped.set_shader_parameter("shape", source.albedo_texture)
			clipped.set_shader_parameter("alpha", source.albedo_color.a)
			if source == look: shared = clipped
			looks.append(clipped)
		mesh.material_override = clipped
	return looks

## The drops, for a caller that throws them its own way: each flies from its
## "from" meta at its "velocity" meta.
func drops() -> Array[MeshInstance3D]:
	return _drops

## Sets how strongly a piece is drawn.
func _alpha(part: MeshInstance3D, value: float) -> void:
	var clipped := part.material_override as ShaderMaterial
	if clipped != null: clipped.set_shader_parameter("alpha", value)
	else: (part.material_override as StandardMaterial3D).albedo_color.a = value

## One frame of `delta` seconds. True while any of it is still showing.
func advance(delta: float) -> bool:
	_age += maxf(delta, 0.0)
	var live := false
	for index in range(_rings.size()):
		var life := (_age - float(index) * RING_GAP) / RING_LIFE
		var ring := _rings[index]
		ring.visible = life >= 0.0 and life < 1.0
		if not ring.visible: continue
		live = true
		var grown: float = 1.0 if _reduced else Motion.ease("out", life)
		var width := _size * lerpf(RING_FROM, RING_TO, grown)
		ring.scale = Vector3(width, width, 1.0)
		_alpha(ring, RING_ALPHA * (1.0 - life) * (1.0 - life * 0.5))
	if not _reduced:
		live = _fly_drops() or live
		live = _spread_foam() or live
	if not live and is_instance_valid(root): root.queue_free()
	return live

func _fly_drops() -> bool:
	var live := false
	var fade := clampf(1.0 - (_age - DROP_LIFE * 0.55) / (DROP_LIFE * 0.45), 0.0, 1.0)
	look.albedo_color.a = 0.85 * fade
	if not _drops.is_empty(): _alpha(_drops[0], look.albedo_color.a)
	for index in range(_drops.size()):
		var drop := _drops[index]
		var velocity: Vector3 = drop.get_meta("velocity")
		var height := velocity.y * _age - 0.5 * GRAVITY * _age * _age
		drop.visible = _age < DROP_LIFE and height > -0.01
		if not drop.visible: continue
		live = true
		drop.position = (drop.get_meta("from") as Vector3) + Vector3(velocity.x * _age, height, velocity.z * _age)
	return live

func _spread_foam() -> bool:
	var live := false
	for patch in _foam:
		var life := (_age - float(patch.get_meta("delay"))) / FOAM_LIFE
		patch.visible = life >= 0.0 and life < 1.0
		if not patch.visible: continue
		live = true
		var spread: float = Motion.ease("out", life)
		var angle: float = patch.get_meta("angle")
		var out := _size * lerpf(FOAM_FROM, FOAM_TO, spread)
		patch.position = (patch.get_meta("from") as Vector3) + Vector3(cos(angle) * out, 0.0, sin(angle) * out)
		var width := _size * float(patch.get_meta("width")) * lerpf(0.7, 1.3, spread)
		patch.scale = Vector3(width, width, 1.0)
		_alpha(patch, FOAM_ALPHA * (1.0 - life) * (1.0 - life))
	return live

func _build(parent: Node3D, at: Vector3, size: float, reduced: bool) -> void:
	_size = size
	_reduced = reduced
	root = Node3D.new()
	root.name = "SplashBurst"
	root.position = at
	parent.add_child(root)
	var ring_texture := _texture([0.0, 0.58, 0.8, 0.93, 1.0], [0.0, 0.0, 0.8, 0.12, 0.0])
	for index in range(RINGS):
		var ring := _sheet(ring_texture, "SplashRing")
		ring.visible = false
		_rings.append(ring)
	if reduced:
		advance(0.0)
		return
	var foam_texture := _texture([0.0, 0.5, 1.0], [0.9, 0.45, 0.0])
	for index in range(FOAM):
		var turn := float(index) * 2.399963
		var patch := _sheet(foam_texture, "SplashFoam")
		patch.set_meta("angle", turn)
		patch.set_meta("from", Vector3(0.0, LIFT * 1.5, 0.0))
		patch.set_meta("delay", 0.02 * float(index % 3))
		patch.set_meta("width", 0.34 + 0.16 * fposmod(float(index) * 0.618034, 1.0))
		patch.visible = false
		_foam.append(patch)
	look = StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(_tint, 0.85)
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 4
	for index in range(DROPS):
		var turn := float(index) * 2.399963
		var vary := fposmod(float(index) * 0.618034, 1.0)
		var drop := MeshInstance3D.new()
		drop.name = "SplashDrop"
		drop.mesh = mesh
		drop.material_override = look
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		drop.scale = Vector3.ONE * size * (0.05 + 0.045 * vary)
		var out := size * DROP_OUT * (0.35 + 0.65 * fposmod(float(index) * 0.381966, 1.0))
		drop.set_meta("velocity", Vector3(cos(turn) * out, lerpf(DROP_UP.x, DROP_UP.y, vary) + 0.4, sin(turn) * out))
		drop.set_meta("from", Vector3(cos(turn), 0.0, sin(turn)) * size * 0.2)
		drop.visible = false
		root.add_child(drop)
		_drops.append(drop)
	advance(0.0)

## A flat quad lying on the water with `texture` (its own material, so its alpha is its own).
func _sheet(texture: Texture2D, label: String) -> MeshInstance3D:
	var sheet := MeshInstance3D.new()
	sheet.name = label
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	sheet.mesh = quad
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	material.albedo_color = Color(_tint, 0.0)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_receive_shadows = true
	sheet.material_override = material
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.rotation.x = -PI * 0.5
	sheet.position = Vector3(0.0, LIFT, 0.0)
	root.add_child(sheet)
	return sheet

## A round white texture whose alpha follows `alphas` at `offsets` from its middle to its rim.
static func _texture(offsets: Array, alphas: Array) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array(offsets)
	var colors := PackedColorArray()
	for alpha: float in alphas: colors.append(Color(1, 1, 1, alpha))
	gradient.colors = colors
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 128
	texture.height = 128
	return texture

