extends RefCounted
## World kit: the meshes a cart builds in code (kit/pieces/cart.gd), kept once. Apart from the cart's own script, since a
## script that extends another must keep no static var (tests/test_subclass_statics.gd).
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const StaticBatch = preload("res://presentation/kit/static_batch.gd")
static var _blot: ArrayMesh
static var _blot_look: StandardMaterial3D
static var _line: ArrayMesh

## A metre of rope along x, five sided.
static func line() -> ArrayMesh:
	if _line == null:
		var made := SurfaceTool.new()
		made.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side: int in 5:
			var a := Vector3(0, cos(TAU * side / 5.0), sin(TAU * side / 5.0))
			var b := Vector3(0, cos(TAU * (side + 1) / 5.0), sin(TAU * (side + 1) / 5.0))
			for corner: Array in [[0.0, a], [0.0, b], [1.0, b], [0.0, a], [1.0, b], [1.0, a]]:
				made.set_normal(corner[1])
				made.add_vertex(Vector3(corner[0], 0, 0) + corner[1] * 0.042)
		# Numbered corners, as every mesh it folds with has.
		made.index()
		_line = made.commit()
		_line.resource_name = "CartRope"
		_line.set_meta(StaticBatch.MODEL_MESH_META, "cart_rope")
		SessionRelease.on_exit(Callable(LazyScripts.fetch("res://presentation/kit/cart_meshes.gd"), "release_cached"))
	return _line

## A soft dark blot `size` (half, m) under something that stands on no floor, in the contact shadows' warm dark.
static func shade(parent: Node3D, at: Vector3, size: Vector2) -> MeshInstance3D:
	if _blot == null:
		var made := SurfaceTool.new()
		made.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side: int in 20:
			for step: Array in [[0.0, side], [1.0, side], [1.0, side + 1]]:
				made.set_color(Color(0.12, 0.08, 0.05, 0.42 * (1.0 - step[0])))
				made.set_normal(Vector3.UP)
				made.add_vertex(Vector3(cos(TAU * step[1] / 20.0), 0, sin(TAU * step[1] / 20.0)) * step[0])
		_blot = made.commit()
		var look := StandardMaterial3D.new()
		look.vertex_color_use_as_albedo = true
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.cull_mode = BaseMaterial3D.CULL_DISABLED
		_blot_look = look
		SessionRelease.on_exit(Callable(LazyScripts.fetch("res://presentation/kit/cart_meshes.gd"), "release_cached"))
	var node := Primitives.mesh_node(_blot, _blot_look, at, parent)
	node.scale = Vector3(size.x, 1, size.y)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

## Lets go of the kept meshes and look (SessionRelease calls this).
static func release_cached() -> void:
	_blot = null
	_blot_look = null
	_line = null
