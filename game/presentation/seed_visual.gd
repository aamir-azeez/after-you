extends RefCounted
## The one seed every world draws, shaped like the seed in the app icon: a
## rounded cream pebble, a short curved stem and one leaf to the side, with a
## soft glow around the body. Callers keep their own size, colour states and
## emission; only this builder decides the shape.
const Primitives = preload("res://presentation/kit/primitives.gd")
const LEAF := Color("a2bd81")
const WHITE := Color("f6f4ea")
const META := "seed_visual"
const LEAF_COUNT := 1
## A lean seed's body and leaf facets round (half as many rings).
const LEAN_SEGMENTS := 10
## Icon proportions in keepsake units: the body is 0.576 tall and a little narrower.
const BODY_HALF_HEIGHT := 0.288
const BODY_RADIUS := 0.27
const STEM := {"radius": 0.024, "height": 0.2, "at": Vector3(-0.015, 0.36, 0), "tilt": 0.2}
const LEAF_RADIUS := 0.16
const LEAF_AT := Vector3(0.12, 0.5, 0)
const LEAF_SCALE := Vector3(1.0, 0.45, 0.35)
const LEAF_TILT := 0.45
## The glow is a soft camera-facing halo behind the body; it follows the body colour.
const GLOW_SIZE := 3.6
const GLOW_ALPHA := 0.7

## Returns the seed body. `radius` is its vertical half extent, so a carried,
## resting or flying seed sits where the old round seed of that radius sat.
## The body owns its material (callers tint and light it); the stem and leaf
## show the kit's shared looks and are never changed in place; the glow has
## its own. `lean` draws a seed that is only ever shown as it is, small on
## Home (the Bell Arch keepsake's): no glow, the kit's shared look for its
## colour and about a quarter of the faces.
static func create(radius: float, color: Color, at: Vector3, parent: Node3D, lean: bool = false) -> MeshInstance3D:
	var scale := radius / BODY_HALF_HEIGHT
	var shape := SphereMesh.new()
	shape.radius = BODY_RADIUS * scale
	shape.height = BODY_HALF_HEIGHT * 2.0 * scale
	shape.radial_segments = LEAN_SEGMENTS if lean else 16
	shape.rings = LEAN_SEGMENTS / 2 if lean else 8
	var body: MeshInstance3D = Primitives.mesh_node(shape, Primitives.shared_material(color), at, parent)
	# Carried, thrown and planted seeds are tinted and lit in place.
	if not lean: Primitives.own_material(body)
	body.name = "Seed"
	body.set_meta(META, true)
	var stem: MeshInstance3D = Primitives.mesh_node(Primitives.cached_shape(Primitives.cylinder_mesh(STEM.radius * scale, STEM.height * scale, -1.0, 6 if lean else 24)), Primitives.shared_material(LEAF), STEM.at * scale, body)
	stem.name = "SeedStem"
	stem.rotation.z = STEM.tilt
	var leaf: MeshInstance3D = Primitives.mesh_node(Primitives.cached_shape(_leaf_mesh(LEAF_RADIUS * scale, lean)), Primitives.shared_material(LEAF), LEAF_AT * scale, body)
	leaf.name = "SeedLeaf0"
	leaf.scale = LEAF_SCALE
	leaf.rotation.z = LEAF_TILT
	if lean: return body
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * shape.radius * GLOW_SIZE
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var texture := GradientTexture2D.new()
	texture.gradient = fade
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 64
	texture.height = 64
	var glow := MeshInstance3D.new()
	glow.name = "SeedGlow"
	glow.mesh = quad
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow_material := StandardMaterial3D.new()
	glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow_material.no_depth_test = false
	glow_material.render_priority = -1
	glow_material.albedo_texture = texture
	glow_material.albedo_color = Color(color, GLOW_ALPHA)
	glow.material_override = glow_material
	body.add_child(glow)
	return body

static func _leaf_mesh(radius: float, lean: bool) -> SphereMesh:
	var shape := Primitives.sphere_mesh(radius)
	if lean:
		shape.radial_segments = 8
		shape.rings = 4
	return shape

static func leaves(body: Node) -> Array[Node]:
	var found: Array[Node] = []
	if body == null: return found
	for child: Node in body.get_children():
		if child.name.begins_with("SeedLeaf"): found.append(child)
	return found

## Tints the glow to match the body after a carry colour change.
static func tint_glow(body: Node, color: Color) -> void:
	var glow := body.get_node_or_null("SeedGlow") as MeshInstance3D if body != null else null
	if glow != null: (glow.material_override as StandardMaterial3D).albedo_color = Color(color, GLOW_ALPHA)
