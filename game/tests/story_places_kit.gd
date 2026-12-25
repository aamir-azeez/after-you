extends RefCounted
## Concept only (train/story-places-proto, never landed): the places the story
## script names that no level shows yet, built onto a level for one capture
## shot (capture preset "level", field "kit"). kit.what: "ropes", "stream",
## "sea" or "pink".

const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const WaterLook = preload("res://presentation/kit/water_look.gd")

const SCHOOL := "res://assets/models/school_house.glb"
const ROPE_COLORS := {"rope": Color("a87b45"), "trim": Color("c9664a")}
const ROPE_X := 0.53
const ROPE_TOP := 1.56
const ROPE_END := 0.78
const CarriedItem = preload("res://presentation/kit/pieces/carried_item.gd")
const PINK := Color("e2779c")

static func capture(world: Node3D, key: String, _stage_id: String, kit: Dictionary) -> Node:
	# A runner keeps one world for neighbouring shots: drop the last shot's piece.
	for old: Node in world.terrain.get_children():
		if old.has_meta("story_places"): old.free()
	var holder := Node3D.new()
	holder.set_meta("story_places", true)
	holder.name = "StoryPlaces"
	world.terrain.add_child(holder)
	print("KIT camera %s %.3f m tall" % [key, world.get_viewport().get_camera_3d().size])
	match str(kit.what):
		"ropes": _ropes(world)
		"stream": load("res://tests/story_stream_kit.gd").build(world, holder, key, float(kit.get("time", -1.0)))
		"sea": _sea(holder)
		"pink": _pink(world)
	return holder

static func _ropes(world: Node3D) -> void:
	var found: Array = world.terrain.find_children("CourtBell*", "Node3D", true, false)
	print("KIT ropes on %d bells" % found.size())
	for bell: Node3D in found:
		for side: float in [-1.0, 1.0]:
			var rope := Models.moving(SCHOOL, "school_rope", ROPE_COLORS, bell)
			rope.position = Vector3(side * ROPE_X, ROPE_TOP, 0.0)
			rope.scale = Vector3(1.5, (ROPE_TOP - ROPE_END) / 2.1, 2.0)

## The pink of the book: every navy part of a pipsport under `root`.
static func _pink(root: Node) -> void:
	var count := 0
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var material: Material = mesh.material_override
		if material == null and mesh.mesh != null: material = mesh.get_active_material(0)
		if not material is StandardMaterial3D: continue
		var color := (material as StandardMaterial3D).albedo_color
		for pair: Array in [[CarriedItem.NAVY, PINK], [CarriedItem.NAVY.lightened(0.25), PINK.lightened(0.3)]]:
			if color.is_equal_approx(pair[0]):
				var made := (material as StandardMaterial3D).duplicate() as StandardMaterial3D
				made.albedo_color = pair[1]
				mesh.material_override = made
				count += 1
	print("KIT pink parts %d" % count)

static func _water(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = WaterLook.SHADER
	material.render_priority = -2
	material.set_shader_parameter("base_color", color)
	material.set_shader_parameter("ripples", WaterLook.ripple_texture())
	material.set_shader_parameter("edges", WaterLook.open_texture())
	material.set_shader_parameter("floor_on", 0.0)
	material.set_shader_parameter("clock", 3.0)
	return material

static func _sea(holder: Node3D) -> void:
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := -1.5
	var a := Vector3(-40, y, -34)
	var b := Vector3(52, y, -34)
	var c := Vector3(-40, y, 30)
	var d := Vector3(52, y, 30)
	for v: Vector3 in [a, b, c, b, d, c]:
		shape.set_normal(Vector3.UP)
		shape.add_vertex(v)
	var node := MeshInstance3D.new()
	node.mesh = shape.commit()
	node.material_override = _water(Color(0.075, 0.185, 0.27, 1.0))
	holder.add_child(node)
